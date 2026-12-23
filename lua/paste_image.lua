-- Paste the clipboard image into a blog post: saves it as site/files/<post>/<name>.<ext>
-- in the blog repo and inserts a markdown image that points to it.
-- An empty name at the prompt means a timestamp; <Esc> cancels.
local M = {}

local types = {
  { 'image/png', 'png' },
  { 'image/jpeg', 'jpg' },
  { 'image/webp', 'webp' },
  { 'image/gif', 'gif' },
}

local function fail(msg)
  vim.notify('PasteImage: ' .. msg, vim.log.levels.ERROR)
end

-- Put `text` in its own paragraph at `row` and return the row it ended up on.
local function insert_paragraph(buf, row, text)
  local function filled(r)
    local line = r >= 1 and vim.api.nvim_buf_get_lines(buf, r - 1, r, false)[1]
    return line and line:match('%S') ~= nil
  end
  local on_text = filled(row)
  local lines = { text }
  if on_text or filled(row - 1) then table.insert(lines, 1, '') end
  if filled(row + 1) then table.insert(lines, '') end
  -- a blank line is replaced; after a line of text we insert below it
  local first = on_text and row or row - 1
  vim.api.nvim_buf_set_lines(buf, first, row, false, lines)
  return first + (lines[1] == '' and 2 or 1)
end

function M.paste()
  local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  local post = vim.api.nvim_buf_get_name(buf)
  local root = post:match('^(.*)/site/posts/.+%.md$')
  if not root then return fail('not a post under site/posts/') end

  local offered = vim.system({ 'wl-paste', '--list-types' }, { text = true }):wait()
  local available = vim.split(offered.stdout or '', '\n', { trimempty = true })
  local mime, ext
  for _, t in ipairs(types) do
    if vim.tbl_contains(available, t[1]) then
      mime, ext = t[1], t[2]
      break
    end
  end
  if not mime then return fail('no image in the clipboard') end

  -- read it now, so copying something else while typing the name does no harm
  local image = vim.system({ 'wl-paste', '--no-newline', '--type', mime }):wait()
  if image.code ~= 0 or #image.stdout == 0 then return fail('could not read the clipboard') end

  vim.ui.input({ prompt = 'Image name (empty = timestamp): ' }, function(name)
    if not name then return end
    name = name:lower():gsub('%.%w+$', ''):gsub('[^%w]+', '-'):gsub('^%-+', ''):gsub('%-+$', '')
    if name == '' then name = os.date('%Y-%m-%d-%H-%M-%S') end

    local url_dir = '/files/' .. vim.fn.fnamemodify(post, ':t:r')
    local dir = root .. '/site' .. url_dir
    vim.fn.mkdir(dir, 'p')

    -- never overwrite: name.png, name-2.png, ...
    local file, n = name .. '.' .. ext, 2
    while vim.uv.fs_stat(dir .. '/' .. file) do
      file, n = ('%s-%d.%s'):format(name, n, ext), n + 1
    end
    local out, err = io.open(dir .. '/' .. file, 'wb')
    if not out then return fail(err) end
    out:write(image.stdout)
    out:close()

    local row = vim.api.nvim_win_get_cursor(win)[1]
    row = insert_paragraph(buf, row, ('![](%s/%s "")'):format(url_dir, file))
    vim.api.nvim_win_set_cursor(win, { row, 2 }) -- on the ], so `i` types the alt text
    vim.notify('Saved site' .. url_dir .. '/' .. file)
  end)
end

vim.api.nvim_create_user_command('PasteImage', M.paste, { desc = 'Paste clipboard image into a blog post' })
vim.keymap.set('n', '<leader>p', M.paste, { desc = 'Paste clipboard image into a blog post' })

return M
