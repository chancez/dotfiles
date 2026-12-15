local M = {}

M.config = {
  theme = 'dark',
  -- Solid so the dark theme's light text stays readable in a viewer with a white page.
  background = '#1e1e1e',
}

--- Source of the mermaid fenced code block under the cursor in a markdown buffer.
---@return string?
local function block_at_cursor()
  local ok, parser = pcall(vim.treesitter.get_parser, 0, 'markdown')
  if not ok or not parser then
    return nil
  end
  parser:parse()
  local node = vim.treesitter.get_node({ lang = 'markdown', ignore_injections = true })
  while node and node:type() ~= 'fenced_code_block' do
    node = node:parent()
  end
  if not node then
    return nil
  end
  local lang, content
  for child in node:iter_children() do
    if child:type() == 'info_string' then
      lang = vim.trim(vim.treesitter.get_node_text(child, 0))
    elseif child:type() == 'code_fence_content' then
      content = vim.treesitter.get_node_text(child, 0)
    end
  end
  if lang ~= 'mermaid' then
    return nil
  end
  return content
end

--- Render the mermaid diagram under the cursor (or the whole buffer for mermaid files) to SVG
--- and open it with the system viewer.
function M.open()
  local source
  if vim.bo.filetype == 'mermaid' then
    source = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
  else
    source = block_at_cursor()
  end
  if not source or vim.trim(source) == '' then
    vim.notify('No mermaid block under cursor', vim.log.levels.WARN)
    return
  end

  local dir = vim.fn.stdpath('cache') .. '/mermaid'
  vim.fn.mkdir(dir, 'p')
  local opts = M.config
  local base = dir .. '/' .. vim.fn.sha256(opts.theme .. opts.background .. source)
  local out = base .. '.svg'
  if vim.uv.fs_stat(out) then
    vim.ui.open(out)
    return
  end

  local input = base .. '.mmd'
  vim.fn.writefile(vim.split(source, '\n'), input)
  vim.notify('Rendering mermaid diagram...')
  vim.system(
    { 'mmdc', '--quiet', '-i', input, '-o', out, '-t', opts.theme, '-b', opts.background },
    { text = true },
    vim.schedule_wrap(function(res)
      os.remove(input)
      if res.code ~= 0 then
        vim.notify('mmdc failed:\n' .. res.stderr, vim.log.levels.ERROR)
        return
      end
      vim.ui.open(out)
    end)
  )
end

return M
