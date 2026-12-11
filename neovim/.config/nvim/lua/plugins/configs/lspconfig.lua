local util = require('config.util')

local M = {}

local auto_enable_servers = {
  clangd                 = {
    filetypes = { "c", "cpp", "objc", "objcpp", "cuda" }, -- remove proto, handled by bufls
  },
  rust_analyzer          = {},
  pyright                = {},
  ts_ls                  = {},
  bashls                 = {
    filetypes = { "bash", "sh", "zsh" },
    bashIde = {
      enableSourceErrorDiagnostics = true,
      shellcheckPath = "shellcheck",
    }
  },
  dockerls               = {},
  jsonnet_ls             = {},
  sqlls                  = {},
  terraformls            = {},
  esbonio                = {}, -- Sphinx/RestructuredText
  jdtls                  = {},
  lua_ls                 = {
    settings = {
      Lua = {
        -- Do not send telemetry data containing a randomized but unique identifier
        telemetry = {
          enable = false,
        },
      },
    },
  },
  gopls                  = {
    cmd = { "gopls", "serve" },
    settings = {
      gopls = {
        completeUnimported = true,
        analyses = {
          nilness = true,
          unusedparams = true,
          unusedwrite = true,
          shadow = true,
        },
        staticcheck = true,
        usePlaceholders = true,
        templateExtensions = { ".tpl" },
      },
    },
  },
  yamlls                 = {
    filetypes = { 'yaml', 'yaml.docker-compose', 'yaml.helm-values' },
    settings = {
      yaml = {
        validate = false,
        format = {
          enable = false,
        },
        schemas = {
          ["https://json.schemastore.org/github-workflow.json"] = "/.github/workflows/*",
          ["https://www.schemastore.org/openapi-3.X.json"] = {
            "*openapi*.{yml,yaml}",
            "*swagger*.{yml,yaml}",
          },
        },
      }
    },
  },
  jsonls                 = {},
  helm_ls                = {},
  buf_ls                 = {},
  kotlin_language_server = {},
  graphql                = {
    filetypes = { "typescript", "typescriptreact", "graphql" },
    settings = {
      ["graphql-config.load.legacy"] = true,
    }
  },
}


local function LspOrgImports()
  local cos = require("codeactions-on-save")
  cos.handle_write_pre({ "source.organizeImports" }, 0, 1000)
end

local function LspFixAll()
  local cos = require("codeactions-on-save")
  cos.handle_write_pre({ "source.fixAll" }, 0, 1000)
end

-- Add a toggle for autoformatting
vim.g.autoFormat = true
vim.b.autoFormat = nil

local function LspToggleAutoFormat()
  vim.g.autoFormat = not vim.g.autoFormat
  local status = vim.g.autoFormat and "enabled" or "disabled"
  print("Auto-formatting on save " .. status)
end

local function LspToggleAutoFormatBuffer()
  -- If buffer-specific setting is nil then it's the default value, so set to
  -- false as the default, normally is true.
  if vim.b.autoFormat == nil then
    vim.b.autoFormat = false
  else
    -- Subsequent toggles: just invert the buffer setting
    vim.b.autoFormat = not vim.b.autoFormat
  end
  local status = vim.b.autoFormat and "enabled" or "disabled"
  print("Auto-formatting on save for this buffer " .. status)
end

local function IsLspAutoFormatEnabled()
  -- Check if autoformatting is disabled for the filetype
  if vim.tbl_contains({ 'zsh' }, vim.bo.filetype) then
    return false
  end

  -- Check if autoformatting is disabled for the buffer
  if vim.b.autoFormat == nil then
    return vim.g.autoFormat
  else
    return vim.b.autoFormat
  end
end

-- Setup LSP commands and keymaps
--
---@param bufnr (integer) Buffer handle, or 0 for current
---@param client vim.lsp.Client client rpc object
local function lspAttach(bufnr, client)
  vim.bo[bufnr].formatexpr = nil
  vim.bo[bufnr].formatprg = nil

  util.map_and_define_user_command('LspRename', '<leader>rn', function() vim.lsp.buf.rename() end, bufnr)
  util.map_and_define_user_command('LspDeclaration', 'gD', function() vim.lsp.buf.declaration() end, bufnr)
  util.map_and_define_user_command('LspDefinition', 'gd', function()
    -- yamlls only resolves anchors, so follow $refs (e.g. OpenAPI) ourselves.
    if vim.bo[bufnr].filetype:match('^yaml') and require('config.yaml').goto_ref() then
      return
    end
    require("telescope.builtin").lsp_definitions({ fname_width = 75 })
  end, bufnr)
  util.map_and_define_user_command('LspTypeDefinition', '<leader>D',
    function() require("telescope.builtin").lsp_type_definitions() end, bufnr)
  util.map_and_define_user_command('LspReferences', 'gr',
    function() require("telescope.builtin").lsp_references({ fname_width = 75 }) end, bufnr)
  util.map_and_define_user_command('LspImplementation', 'gi',
    function() require("telescope.builtin").lsp_implementations() end, bufnr)

  util.map_and_define_user_command('LspCodeAction', '<leader>ca', function() vim.lsp.buf.code_action() end, bufnr)
  util.map_and_define_user_command('LspHover', 'K', function() vim.lsp.buf.hover() end, bufnr)
  util.map_and_define_user_command('LspSignatureHelp', '<C-k>', function() vim.lsp.buf.signature_help() end, bufnr)

  util.map_and_define_user_command('LspAddWorkspaceFolder', '<leader>wa',
    function() vim.lsp.buf.add_workspace_folder() end, bufnr)
  util.map_and_define_user_command('LspRemoveWorkspaceFolder', '<leader>wr',
    function() vim.lsp.buf.remove_workspace_folder() end, bufnr)
  util.map_and_define_user_command('LspListWorkspaceFolders', '<leader>wl',
    function() print(vim.inspect(vim.lsp.buf.list_workspace_folders())) end, bufnr)

  util.map_and_define_user_command('LspDocumentSymbols', '<m-O>',
    function() require("telescope.builtin").lsp_document_symbols() end, bufnr)
  util.map_and_define_user_command('LspWorkspaceSymbols', '<m-p>',
    function() require("telescope.builtin").lsp_dynamic_workspace_symbols() end, bufnr)
  vim.api.nvim_buf_create_user_command(bufnr, 'LspIncomingCalls',
    function() require("telescope.builtin").lsp_incoming_calls() end, {})
  vim.api.nvim_buf_create_user_command(bufnr, 'LspOutgoingCalls',
    function() require("telescope.builtin").lsp_outgoing_calls() end, {})
  vim.api.nvim_buf_create_user_command(bufnr, 'LspIncomingCallsTree',
    function() require('telescope').extensions.hierarchy.incoming_calls() end, {})
  vim.api.nvim_buf_create_user_command(bufnr, 'LspOutgoingCallsTree',
    function() require('telescope').extensions.hierarchy.outgoing_calls() end, {})
  vim.api.nvim_buf_create_user_command(bufnr, 'LspFixAll', function() LspFixAll() end, {})

  -- formatting
  if client.server_capabilities.documentFormattingProvider then
    vim.api.nvim_buf_create_user_command(bufnr, 'LspFormat', function() vim.lsp.buf.format() end, {})
    vim.api.nvim_buf_create_user_command(bufnr, 'LspOrgImports', function() LspOrgImports() end, {})
    vim.api.nvim_buf_create_user_command(bufnr, 'LspToggleAutoFormat', function() LspToggleAutoFormat() end, {})
    vim.api.nvim_buf_create_user_command(bufnr, 'LspToggleAutoFormatBuffer', function() LspToggleAutoFormatBuffer() end,
      {})

    vim.api.nvim_create_augroup('CodeFormat', { clear = false })
    vim.api.nvim_create_autocmd({ 'BufWritePre' }, {
      group = 'CodeFormat',
      buffer = bufnr,
      desc = 'Format code on save',
      callback = function()
        -- Check if autoformatting is enabled
        if not IsLspAutoFormatEnabled() then
          return
        end
        if client.server_capabilities.codeActionProvider then
          LspOrgImports()
        end
        vim.lsp.buf.format()
      end,
    })
  end
end

local ignored_filetypes = {
  'neotest-output-panel',
}

-- Buffers using a URI scheme other than file:// don't exist on disk, so
-- language servers reject requests for them. gopls answers with
-- "JSON RPC parse error: DocumentURI scheme is not 'file'", which surfaces as
-- errors from anything that makes automatic requests: lsp_signature.nvim, the
-- builtin folding_range provider, and so on.
--
-- Neovim's LSP autostart already skips buffers with a non-empty 'buftype', but
-- these buffers keep buftype="" so plugins can treat them like real files.
-- octo:// review diffs (the RIGHT side, the LEFT one already gets nofile from
-- octo) and fugitive:// blobs both do this.
--
-- Set buftype=nofile so that guard catches them. Detaching in LspAttach
-- instead is racy: the client attaches first, so requests already in flight
-- (folding_range) still error out.
--
-- Schemes some servers do understand, such as jdt:// from nvim-jdtls, would
-- need an exception here.
--
-- term:// is skipped too: termopen fires BufFilePost while buftype is still
-- "", and changing it there fails with E474. The buffer ends up with
-- buftype=terminal anyway.
local lsp_uri_scheme_allowlist = {
  file = true,
  term = true,
}

vim.api.nvim_create_autocmd({ 'BufNew', 'BufNewFile', 'BufReadPost', 'BufFilePost' }, {
  desc = 'Keep language servers off buffers that are not real files',
  callback = function(ev)
    local scheme = vim.api.nvim_buf_get_name(ev.buf):match('^([%w+.%-]+)://')
    if scheme and not lsp_uri_scheme_allowlist[scheme] and vim.bo[ev.buf].buftype == '' then
      vim.bo[ev.buf].buftype = 'nofile'
    end
  end,
})

-- Servers are installed by mise (see mise/.config/mise/config.toml) and found on $PATH.
-- mason-lspconfig's `ensure_installed` used to guarantee a binary existed before a server was
-- enabled; without it, enabling a server whose command is missing errors on every buffer that
-- matches its filetype. Not every server can be checked: ts_ls, yamlls and jsonls resolve
-- their own executable in a `cmd` function so they can prefer a project-local copy.
--
---@param server_name string
---@return boolean
local function server_is_installed(server_name)
  local cmd = vim.lsp.config[server_name].cmd
  if type(cmd) ~= "table" then
    return true
  end
  return vim.fn.executable(cmd[1]) == 1
end

M.setup = function()
  -- Suppress No code actions available message
  -- https://github.com/neovim/neovim/issues/17758#issuecomment-1704694075
  local original_vim_notify = vim.notify
  vim.notify = function(msg, level, opts)
    if msg == 'No code actions available' then
      return
    end
    original_vim_notify(msg, level, opts)
  end

  vim.api.nvim_create_autocmd("LspAttach", {
    callback = function(ev)
      local bufnr = ev.buf
      local client = vim.lsp.get_client_by_id(ev.data.client_id)
      if not client then
        return
      end
      local filetype = vim.bo[bufnr].filetype
      if vim.tbl_contains(ignored_filetypes, filetype) then
        return
      end
      lspAttach(bufnr, client)
    end
  })


  for server_name, server_specific_opts in pairs(auto_enable_servers) do
    local server_opts = {
      flags = {
        debounce_text_changes = 150,
      },
    }
    for k, v in pairs(server_specific_opts) do
      server_opts[k] = v
    end

    -- Server-specific settings. See `:help lsp-quickstart`
    vim.lsp.config(server_name, server_opts)
    if server_is_installed(server_name) then
      vim.lsp.enable(server_name)
    end
  end
end

return M
