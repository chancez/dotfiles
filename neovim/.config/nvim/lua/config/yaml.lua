local M = {}

--- Find the nearest block_mapping_pair ancestor of the given node.
---@param node TSNode
---@return TSNode?
local function find_block_mapping_pair(node)
  ---@type TSNode?
  local cur = node
  while cur and cur:type() ~= 'block_mapping_pair' do
    cur = cur:parent()
  end
  return cur
end

--- Collect the key names of all ancestor block_mapping_pairs, outermost first.
---@param pair TSNode
---@return string[]
local function collect_parent_keys(pair)
  local keys = {}
  local current = pair:parent()
  while current do
    if current:type() == 'block_mapping_pair' then
      local key_node = current:named_child(0)
      if key_node then
        table.insert(keys, 1, vim.treesitter.get_node_text(key_node, 0))
      end
    end
    current = current:parent()
  end
  return keys
end

--- Build a structured YAML string for the key-value pair including its ancestor path.
---@param pair TSNode
---@return string?
local function build_yaml_text(pair)
  local key_node = pair:named_child(0)
  local value_node = pair:named_child(1)
  if not key_node or not value_node then
    return nil
  end
  local key_text = vim.treesitter.get_node_text(key_node, 0)
  local value_text = vim.treesitter.get_node_text(value_node, 0)
  local parent_keys = collect_parent_keys(pair)

  local lines = {}
  local indent = ""
  for _, k in ipairs(parent_keys) do
    table.insert(lines, indent .. k .. ":")
    indent = indent .. "  "
  end

  local value_lines = vim.split(value_text, "\n", { plain = true })
  if #value_lines == 1 then
    table.insert(lines, indent .. key_text .. ": " .. value_text)
  else
    table.insert(lines, indent .. key_text .. ":")
    local min_indent = math.huge
    for _, line in ipairs(value_lines) do
      if line:match("%S") then
        min_indent = math.min(min_indent, #(line:match("^(%s*)") or ""))
      end
    end
    local child_indent = indent .. "  "
    for _, line in ipairs(value_lines) do
      if line:match("%S") then
        table.insert(lines, child_indent .. line:sub(min_indent + 1))
      else
        table.insert(lines, "")
      end
    end
  end

  return table.concat(lines, "\n")
end

--- Build a dot-separated key path (e.g. "foo.bar.baz") for the pair at the cursor.
---@param pair TSNode
---@return string?
local function build_key_path(pair)
  local key_node = pair:named_child(0)
  if not key_node then
    return nil
  end
  local parent_keys = collect_parent_keys(pair)
  table.insert(parent_keys, vim.treesitter.get_node_text(key_node, 0))
  return table.concat(parent_keys, ".")
end

--- Get the block_mapping_pair at the cursor, or nil with a warning.
---@return TSNode?
local function get_pair_at_cursor()
  local node = vim.treesitter.get_node()
  if not node then
    vim.notify("No treesitter node at cursor", vim.log.levels.WARN)
    return nil
  end
  local pair = find_block_mapping_pair(node)
  if not pair then
    vim.notify("Not inside a YAML key-value pair", vim.log.levels.WARN)
    return nil
  end
  return pair
end

--- Return the structured YAML text for the key-value pair at the cursor.
---@return string?
function M.get_yaml_text()
  local pair = get_pair_at_cursor()
  if not pair then
    return nil
  end
  return build_yaml_text(pair)
end

--- Return the dot-separated key path for the key at the cursor.
---@return string?
function M.get_key_path()
  local pair = get_pair_at_cursor()
  if not pair then
    return nil
  end
  return build_key_path(pair)
end

--- Yank the structured YAML text to the given register (default: unnamed).
---@param register string?
function M.yank_yaml_text(register)
  local text = M.get_yaml_text()
  if not text then
    return
  end
  register = register or '"'
  vim.fn.setreg(register, text)
  vim.notify("Yanked YAML path to register " .. register)
end

--- Yank the dot-separated key path to the given register (default: unnamed).
---@param register string?
function M.yank_key_path(register)
  local path = M.get_key_path()
  if not path then
    return
  end
  register = register or '"'
  vim.fn.setreg(register, path)
  vim.notify("Yanked key path to register " .. register)
end

--- Node text with surrounding quotes removed.
---@param node TSNode
---@param bufnr integer
---@return string
local function scalar_text(node, bufnr)
  local text = vim.treesitter.get_node_text(node, bufnr)
  return (text:gsub("^(['\"])(.*)%1$", "%2"))
end

local container_types = {
  block_mapping = true,
  flow_mapping = true,
  block_sequence = true,
  flow_sequence = true,
}

--- Descend through document/block_node/flow_node wrappers to a mapping or sequence.
---@param node TSNode?
---@return TSNode?
local function unwrap(node)
  while node and not container_types[node:type()] do
    local next
    for child in node:iter_children() do
      if child:named() and not vim.tbl_contains({ 'comment', 'anchor', 'tag' }, child:type()) then
        next = child
        break
      end
    end
    node = next
  end
  return node
end

--- Find the child of a mapping or sequence for one JSON pointer token.
--- Returns the node to jump to and the value node to descend into.
---@param container TSNode
---@param token string
---@param bufnr integer
---@return TSNode?, TSNode?
local function find_child(container, token, bufnr)
  local is_seq = container:type():match('sequence$')
  local index = tonumber(token)
  local i = 0
  for child in container:iter_children() do
    local t = child:type()
    if is_seq and (t == 'block_sequence_item' or t == 'flow_node') then
      if i == index then
        return child, t == 'flow_node' and child or child:named_child(0)
      end
      i = i + 1
    elseif not is_seq and (t == 'block_mapping_pair' or t == 'flow_pair') then
      local key = child:field('key')[1]
      if key and scalar_text(key, bufnr) == token then
        return child, child:field('value')[1]
      end
    end
  end
end

--- Return the $ref value at the cursor, or nil if the cursor is not on a $ref.
---@return string?
function M.ref_at_cursor()
  local ok, node = pcall(vim.treesitter.get_node)
  if not ok or not node then
    return nil
  end
  local pair = find_block_mapping_pair(node)
  local key = pair and pair:field('key')[1]
  local value = pair and pair:field('value')[1]
  if not key or not value or scalar_text(key, 0) ~= '$ref' then
    return nil
  end
  return scalar_text(value, 0)
end

--- Jump to the target of the $ref at the cursor (local or relative file refs).
--- Returns false if the cursor is not on a $ref.
---@return boolean
function M.goto_ref()
  local ref = M.ref_at_cursor()
  if not ref then
    return false
  end

  local file, pointer = ref:match('^([^#]*)#?(.*)$')
  local bufnr = vim.api.nvim_get_current_buf()
  if file ~= '' then
    local path = vim.fs.normalize(vim.fs.joinpath(vim.fs.dirname(vim.api.nvim_buf_get_name(0)), file))
    bufnr = vim.fn.bufadd(path)
    vim.fn.bufload(bufnr)
  end

  local parser = vim.treesitter.get_parser(bufnr, 'yaml')
  ---@type TSNode?
  local target = parser:parse()[1]:root()
  local node = target
  for token in pointer:gmatch('[^/]+') do
    token = token:gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end)
    token = token:gsub('~1', '/'):gsub('~0', '~')
    local container = unwrap(node)
    if container then
      target, node = find_child(container, token, bufnr)
    else
      target = nil
    end
    if not target then
      vim.notify("Unresolved $ref: " .. ref, vim.log.levels.WARN)
      return true
    end
  end

  vim.cmd("normal! m'")
  if bufnr ~= vim.api.nvim_get_current_buf() then
    vim.api.nvim_set_current_buf(bufnr)
  end
  local row, col = target:start()
  vim.api.nvim_win_set_cursor(0, { row + 1, col })
  return true
end

return M
