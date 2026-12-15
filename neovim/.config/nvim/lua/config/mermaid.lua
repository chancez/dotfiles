local M = {}

M.config = {
  theme = 'dark',
  -- Solid so the dark theme's light text stays readable in a viewer with a white page.
  background = '#1e1e1e',
  -- Command to open the SVG with, the path is appended. nil uses vim.ui.open.
  ---@type string[]?
  viewer = nil,
  -- Re-render opened diagrams when their buffer is written.
  render_on_save = true,
  -- Passed to mmdc with -c. Without useMaxWidth = false the root <svg> gets width="100%"
  -- instead of pixel sizes, and some viewers (Gapplin) then refuse to zoom. Each diagram type
  -- has its own useMaxWidth, xyChart ignores it.
  mermaid = {},
}

for _, type in ipairs({
  'architecture', 'block', 'c4', 'class', 'er', 'flowchart', 'gantt', 'gitGraph', 'journey',
  'kanban', 'mindmap', 'packet', 'pie', 'quadrantChart', 'radar', 'requirement', 'sankey',
  'sequence', 'state', 'timeline', 'treeView', 'xyChart',
}) do
  M.config.mermaid[type] = { useMaxWidth = false }
end

---@class mermaid.Block
---@field index integer 1-based position among the buffer's mermaid blocks
---@field source string

--- Mermaid fenced code blocks in a markdown buffer, in order.
---@param bufnr integer
---@return { block: mermaid.Block, start_row: integer, end_row: integer }[]
local function markdown_blocks(bufnr)
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr, 'markdown')
  if not ok or not parser then
    return {}
  end
  local root = parser:parse()[1]:root()
  local query = vim.treesitter.query.parse('markdown', '(fenced_code_block) @block')
  local blocks = {}
  for _, node in query:iter_captures(root, bufnr) do
    local lang, content
    for child in node:iter_children() do
      if child:type() == 'info_string' then
        lang = vim.trim(vim.treesitter.get_node_text(child, bufnr))
      elseif child:type() == 'code_fence_content' then
        content = vim.treesitter.get_node_text(child, bufnr)
      end
    end
    if lang == 'mermaid' and content then
      local start_row, _, end_row, end_col = node:range()
      -- The range ends at column 0 of the next line unless the block ends at EOF.
      if end_col > 0 then
        end_row = end_row + 1
      end
      table.insert(blocks, {
        block = { index = #blocks + 1, source = content },
        start_row = start_row,
        end_row = end_row,
      })
    end
  end
  return blocks
end

--- All mermaid diagrams in the buffer. A mermaid buffer is a single diagram.
---@param bufnr integer
---@return { block: mermaid.Block, start_row: integer, end_row: integer }[]
local function buffer_blocks(bufnr)
  if vim.bo[bufnr].filetype == 'mermaid' then
    local source = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), '\n')
    return { { block = { index = 1, source = source }, start_row = 0, end_row = math.huge } }
  end
  return markdown_blocks(bufnr)
end

---@return mermaid.Block?
local function block_at_cursor()
  local row = vim.api.nvim_win_get_cursor(0)[1] - 1
  for _, b in ipairs(buffer_blocks(0)) do
    if row >= b.start_row and row < b.end_row then
      return b.block
    end
  end
end

--- Stable output path for a block, so a re-render overwrites the file a viewer has open.
---@param bufnr integer
---@param block mermaid.Block
---@return string
local function output_path(bufnr, block)
  local name = vim.api.nvim_buf_get_name(bufnr)
  local id = name ~= '' and name or ('buffer-' .. bufnr)
  local stem = name ~= '' and vim.fn.fnamemodify(name, ':t:r') or 'diagram'
  return string.format('%s/mermaid/%s-%s-%d.svg',
    vim.fn.stdpath('cache'), stem, vim.fn.sha256(id):sub(1, 8), block.index)
end

-- Per output path: source last rendered, and the newest source queued behind a running render.
---@type table<string, { rendered: string?, running: boolean, pending: string?, queued: fun()[] }>
local renders = {}

--- Render source to path. mmdc writes a temp file that is copied into path in one write,
--- keeping path's inode so viewers watching the open file see the update. Renders for the
--- same path run one at a time.
---@param source string
---@param path string
---@param on_done? fun()
local function render(source, path, on_done)
  local state = renders[path] or { queued = {} }
  renders[path] = state
  if state.running then
    state.pending = source
    if on_done then
      table.insert(state.queued, on_done)
    end
    return
  end
  if state.rendered == source and vim.uv.fs_stat(path) then
    if on_done then on_done() end
    return
  end

  state.running = true
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  local input = path .. '.mmd'
  local tmp = path .. '.tmp.svg'
  local config = path .. '.json'
  vim.fn.writefile(vim.split(source, '\n'), input)
  local opts = M.config
  vim.fn.writefile({ vim.json.encode(opts.mermaid) }, config)
  vim.system(
    { 'mmdc', '--quiet', '-i', input, '-o', tmp, '-t', opts.theme, '-b', opts.background, '-c', config },
    { text = true },
    vim.schedule_wrap(function(res)
      os.remove(input)
      os.remove(config)
      state.running = false
      if res.code ~= 0 then
        os.remove(tmp)
        vim.notify('mmdc failed:\n' .. res.stderr, vim.log.levels.ERROR)
      else
        local data = vim.fn.readblob(tmp)
        os.remove(tmp)
        local f = assert(io.open(path, 'wb'))
        f:write(data)
        f:close()
        state.rendered = source
        if on_done then on_done() end
      end
      local pending, queued = state.pending, state.queued
      state.pending, state.queued = nil, {}
      if pending then
        render(pending, path, function()
          for _, f in ipairs(queued) do f() end
        end)
      end
    end)
  )
end

--- Open path with cmd, the configured viewer, or vim.ui.open.
---@param path string
---@param cmd? string[]
local function view(path, cmd)
  cmd = cmd or M.config.viewer
  if cmd then
    vim.system(vim.list_extend(vim.deepcopy(cmd), { path }), { detach = true })
  else
    vim.ui.open(path)
  end
end

-- Buffers with a BufWritePost autocmd, mapped to the indexes of their opened blocks.
---@type table<integer, table<integer, true>>
local opened = {}

---@param bufnr integer
---@param index integer
local function track(bufnr, index)
  if opened[bufnr] then
    opened[bufnr][index] = true
    return
  end
  opened[bufnr] = { [index] = true }
  vim.api.nvim_create_autocmd('BufWritePost', {
    buffer = bufnr,
    group = vim.api.nvim_create_augroup('mermaid_render_' .. bufnr, { clear = true }),
    callback = function(args)
      if not M.config.render_on_save then
        return
      end
      for _, b in ipairs(buffer_blocks(args.buf)) do
        if opened[args.buf][b.block.index] then
          render(b.block.source, output_path(args.buf, b.block))
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd('BufWipeout', {
    buffer = bufnr,
    once = true,
    callback = function(args)
      opened[args.buf] = nil
    end,
  })
end

---@return mermaid.Block?
local function current_block()
  local block = block_at_cursor()
  if not block or vim.trim(block.source) == '' then
    vim.notify('No mermaid block under cursor', vim.log.levels.WARN)
    return nil
  end
  return block
end

--- Render the mermaid diagram under the cursor to SVG and open it.
---@param cmd? string[] viewer command overriding M.config.viewer
function M.open(cmd)
  local block = current_block()
  if not block then
    return
  end
  local bufnr = vim.api.nvim_get_current_buf()
  local path = output_path(bufnr, block)
  track(bufnr, block.index)
  render(block.source, path, function()
    view(path, cmd)
  end)
end

--- Re-render the mermaid diagram under the cursor over its SVG without opening it.
function M.render()
  local block = current_block()
  if not block then
    return
  end
  local bufnr = vim.api.nvim_get_current_buf()
  track(bufnr, block.index)
  render(block.source, output_path(bufnr, block), function()
    vim.notify('Rendered mermaid diagram')
  end)
end

return M
