local util = require('config.util')

-- Open help in a new tab
vim.api.nvim_create_user_command('HelpTab', ':help <args> | wincmd T', { nargs = 1, complete = 'help' })
vim.api.nvim_create_user_command('HelpVert', ':vert botright help <args>', { nargs = 1, complete = 'help' })

-- Quit all buffers and delete the current session
vim.api.nvim_create_user_command('Qas', function(opts)
  vim.cmd(':silent AutoSession delete')
  vim.cmd(':silent AutoSession disable')
  local quit_cmd = opts.bang and ':qa!' or ':qa'
  vim.cmd(quit_cmd)
end, {
  bang = true,
})

-- Runs a command on the buffer, visual selection (characterwise or linewise), or whole buffer.
local function run_filter_command(binary, cmd)
  local args = cmd.fargs or {}
  if #args == 0 then
    args = { '.' }
  end
  if cmd.range == 2 then
    local mode = vim.fn.visualmode()
    if mode == 'v' then
      -- Characterwise visual selection
      local start_pos = vim.fn.getpos("'<")
      local end_pos = vim.fn.getpos("'>")
      local start_row = start_pos[2] - 1
      local start_col = start_pos[3] - 1
      local end_row = end_pos[2] - 1
      local end_col = end_pos[3]
      -- Clamp end_col to actual line length for end-of-line selections
      local end_line = vim.api.nvim_buf_get_lines(0, end_row, end_row + 1, false)[1] or ''
      if end_col > #end_line then
        end_col = #end_line
      end
      util.ReplaceTextWithCommandOutput(binary, args, start_row, start_col, end_row, end_col)
    else
      -- Linewise visual selection
      local input = vim.api.nvim_buf_get_lines(0, cmd.line1 - 1, cmd.line2, false)
      util.ReplaceRangeWithCommandOutput(binary, args, input, cmd.line1, cmd.line2)
    end
  else
    local input = util.GetBufferLines()
    util.ReplaceBufferWithCommandOutput(binary, args, input)
  end
end

-- JQ formats JSON in the current buffer or visual selection
vim.api.nvim_create_user_command('JQ', function(cmd)
  run_filter_command('jq', cmd)
end, { nargs = '*', bang = true, range = true })

-- YQ formats YAML in the current buffer or visual selection
vim.api.nvim_create_user_command('YQ', function(cmd)
  run_filter_command('yq', cmd)
end, { nargs = '*', bang = true, range = true })

-- Replace the current buffer with the output of a shell command
vim.api.nvim_create_user_command('Cmd', function(cmd)
  local input = util.GetBufferLines()
  local args = cmd.fargs or {}
  util.ReplaceBufferWithCommandOutput(args[1], vim.list_slice(args, 2), input)
end, { nargs = '+', complete = 'shellcmdline' })

vim.api.nvim_create_user_command('DiagnosticsOpen', function() vim.diagnostic.open_float() end, {})

-- Trace commands/keymaps live in plugins/trace.lua (the trace.nvim lazy spec).

-- Reverse the lines of the selection in visual mode
vim.api.nvim_create_user_command('ReverseLines', function()
  local start_line = vim.fn.line("'<")
  local end_line = vim.fn.line("'>")
  local lines = vim.api.nvim_buf_get_lines(0, start_line - 1, end_line, false)

  -- Reverse the lines
  local reversed_lines = {}
  for i = #lines, 1, -1 do
    table.insert(reversed_lines, lines[i])
  end

  -- Set the reversed lines back to the buffer
  vim.api.nvim_buf_set_lines(0, start_line - 1, end_line, false, reversed_lines)
end, { range = true })

-- Toggle diagnostics on and off for the current buffer
vim.api.nvim_create_user_command('ToggleDiagnostics', function()
  vim.diagnostic.enable(not vim.diagnostic.is_enabled(), { bufnr = 0 })
end, {})

-- Send diagnostics to quickfix list
vim.api.nvim_create_user_command('DiagnosticsQF', function()
  vim.diagnostic.setqflist()
  vim.cmd('copen')
end, {})

-- Clear the quickfix list and close the quickfix window
vim.api.nvim_create_user_command('ClearQF', function()
  vim.fn.setqflist({})
  vim.cmd('cclose')
end, { desc = "Clear the quickfix list and close the quickfix window" })

-- Close all buffers and tabs
vim.api.nvim_create_user_command('WipeSession', function()
  -- Close all other tabs
  vim.cmd(':silent tabonly')
  -- Close all buffers
  vim.cmd(':silent %bd')
  vim.cmd(':silent AutoSession delete')
  -- Deleting the current session disables auto-session, so re-enable it after
  -- deleting the session
  vim.cmd(':silent AutoSession enable')
end, { desc = "Close all open tabs and buffers and delete the current session." })

-- Open :messages output in a scratch buffer (floating popup) for copy/paste
vim.api.nvim_create_user_command('Messages', function()
  local output = vim.api.nvim_exec2('messages', { output = true }).output
  local lines = vim.split(output, '\n', { plain = true })

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].filetype = 'messages'

  local width = math.floor(vim.o.columns * 0.8)
  local height = math.floor(vim.o.lines * 0.8)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = 'editor',
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = 'minimal',
    border = 'rounded',
    title = ' :messages ',
    title_pos = 'center',
  })

  -- Close with q or <Esc>
  for _, key in ipairs({ 'q', '<Esc>' }) do
    vim.keymap.set('n', key, function()
      vim.api.nvim_win_close(win, true)
    end, { buffer = buf, nowait = true, silent = true })
  end
end, { desc = "Open :messages in a floating scratch buffer for copy/paste" })

-- Yank the :messages output to the clipboard
vim.api.nvim_create_user_command('YankMessages', function()
  local output = vim.api.nvim_exec2('messages', { output = true }).output
  vim.fn.setreg('+', output)
  print('Yanked :messages output')
end, { desc = "Yank the :messages output to the clipboard" })

-- Yank current file path to clipboard
vim.api.nvim_create_user_command('YankFilePath', function()
  local file_path = vim.fn.expand('%:p')
  vim.fn.setreg('+', file_path)
  print('Yanked file path: ' .. file_path)
end, { desc = "Yank the current file's absolute path to the clipboard." })

-- Yank current file to clipboard as a file (like Finder cmd+c), so apps paste it as an attachment
vim.api.nvim_create_user_command('YankFileObject', function()
  local file_path = vim.fn.expand('%:p')
  if file_path == '' then return end
  local res = vim.system({
    'osascript',
    '-e', 'on run argv',
    '-e', 'set the clipboard to POSIX file (item 1 of argv)',
    '-e', 'end run',
    file_path,
  }, { text = true }):wait()
  if res.code ~= 0 then
    vim.notify('YankFileObject failed: ' .. res.stderr, vim.log.levels.ERROR)
    return
  end
  print('Yanked file object: ' .. file_path)
end, { desc = "Yank the current file as a file object to the clipboard" })

-- Yank YAML value at cursor with its full key path
vim.api.nvim_create_user_command('YankYAMLText', function()
  require('config.yaml').yank_yaml_text('+')
end, { desc = "Yank the YAML value at cursor with its full key path" })

-- Yank dot-separated YAML key path at cursor (e.g. foo.bar.baz)
vim.api.nvim_create_user_command('YankYAMLKeyPath', function()
  require('config.yaml').yank_key_path('+')
end, { desc = "Yank the dot-separated YAML key path at cursor" })

-- Print YAML value at cursor with its full key path
vim.api.nvim_create_user_command('PrintYAMLText', function()
  local text = require('config.yaml').get_yaml_text()
  if text then
    print(text)
  end
end, { desc = "Print the YAML value at cursor with its full key path" })

-- Print dot-separated YAML key path at cursor
vim.api.nvim_create_user_command('PrintYAMLKeyPath', function()
  local path = require('config.yaml').get_key_path()
  if path then
    print(path)
  end
end, { desc = "Print the dot-separated YAML key path at cursor" })

-- Render the mermaid block under the cursor to SVG and open it externally, optionally with
-- the given viewer command (e.g. :MermaidOpen open -a Safari)
vim.api.nvim_create_user_command('MermaidOpen', function(cmd)
  require('config.mermaid').open(#cmd.fargs > 0 and cmd.fargs or nil)
end, { nargs = '*', complete = 'shellcmd', desc = "Render the mermaid block under the cursor and open it externally" })

-- Re-render the mermaid block under the cursor over its SVG without opening it
vim.api.nvim_create_user_command('MermaidRender', function()
  require('config.mermaid').render()
end, { desc = "Re-render the mermaid block under the cursor without opening it" })
