return {
  {
    'lewis6991/gitsigns.nvim',
    event = "VeryLazy",
    dependencies = { 'nvim-lua/plenary.nvim' },
    opts = {
      on_attach = function(bufnr)
        local gitsigns = require('gitsigns')

        local function map(mode, l, r, opts)
          opts = opts or {}
          opts.buffer = bufnr
          vim.keymap.set(mode, l, r, opts)
        end

        -- Navigation
        map('n', ']g', function()
          if vim.wo.diff then
            vim.cmd.normal({ ']c', bang = true })
          else
            gitsigns.nav_hunk('next', { target = 'all' })
          end
        end, { desc = 'Next hunk' })

        map('n', '[g', function()
          if vim.wo.diff then
            vim.cmd.normal({ '[c', bang = true })
          else
            gitsigns.nav_hunk('prev', { target = 'all' })
          end
        end, { desc = 'Previous hunk' })
      end,
    },
  },

  -- git
  { 'tpope/vim-fugitive' },
  { 'tpope/vim-rhubarb' },
  {
    "pwntester/octo.nvim",
    cmd = "Octo",
    -- Load on octo:// buffers. octo:// URIs aren't real files, so BufRead never
    -- fires for them; BufReadCmd is the event octo itself hooks to populate the
    -- buffer, and lazy re-fires it after loading the plugin.
    event = "BufReadCmd octo://*",
    opts = {
      -- or "fzf-lua" or "snacks" or "default"
      picker = "telescope",
      -- bare Octo command opens picker of commands
      enable_builtin = true,
      default_remote = { "upstream", "origin", "isovalent" },
      mappings = {
        review_diff = {
          toggle_viewed = { lhs = "<c-space>", desc = "toggle viewer viewed state" },
          mark_viewed_and_next = { lhs = "<localleader>n", desc = "mark viewed and go to next unviewed file" },
        },
        file_panel = {
          toggle_viewed = { lhs = "<c-space>", desc = "toggle viewer viewed state" },
          mark_viewed_and_next = { lhs = "<localleader>n", desc = "mark viewed and go to next unviewed file" },
        },
      },
    },
    config = function(_, opts)
      -- mark_viewed_and_next is ours, not octo's. Register it before setup so
      -- octo resolves the action name when it applies the review mappings.
      require("plugins.helpers.octo").register_mappings()
      require("octo").setup(opts)
    end,
    keys = {
      {
        "<leader>oi",
        "<CMD>Octo issue list<CR>",
        desc = "List GitHub Issues",
      },
      {
        "<leader>op",
        "<CMD>Octo pr list<CR>",
        desc = "List GitHub PullRequests",
      },
      {
        "<leader>od",
        "<CMD>Octo discussion list<CR>",
        desc = "List GitHub Discussions",
      },
      {
        "<leader>on",
        "<CMD>Octo notification list<CR>",
        desc = "List GitHub Notifications",
      },
      {
        "<leader>os",
        function()
          require("octo.utils").create_base_search_command { include_current_repo = true }
        end,
        desc = "Search GitHub",
      },
      {
        "<leader>or",
        "<CMD>Octo review<CR>",
        desc = "Review current PR",
      },
    },
    dependencies = {
      "nvim-lua/plenary.nvim",
      "nvim-telescope/telescope.nvim",
      "nvim-tree/nvim-web-devicons", -- optional if file_panel.icons is a function
    },
  },
  {
    "georgeguimaraes/review.nvim",
    version = "*",
    dependencies = {
      "esmuellert/codediff.nvim",
      "MunifTanjim/nui.nvim",
    },
    event = "VeryLazy",
    keys = {
      { "<leader>rr", "<cmd>Review<cr>",         desc = "Review working tree" },
      { "<leader>rc", "<cmd>Review commits<cr>", desc = "Review commits" },
      { "<leader>rb", "<cmd>Review branch<cr>",  desc = "Review branch" },
      { "<leader>rn", ":Review note<cr>",        mode = { "n", "v" },            desc = "Review: note here" },
      { "<leader>re", "<cmd>Review edit<cr>",    desc = "Review: edit comment" },
      { "<leader>rd", "<cmd>Review delete<cr>",  desc = "Review: delete comment" },
      { "<leader>rx", "<cmd>Review export<cr>",  desc = "Review: export" },
    },
    opts = {},
  },
  {
    "chancez/gr",
    dir = "~/projects/gr",
    opts = {
      picker = "telescope",
    },
    lazy = false,
    keys = {
      { "<leader>gc", ":Gr comment<cr>",          mode = { "n", "x" },                              desc = "gr: comment on the line or selection" },
      { "<leader>gC", "<cmd>Gr comment file<cr>", desc = "gr: comment on the file" },
      { "<leader>gt", "<cmd>Gr thread<cr>",       desc = "gr: show the thread here" },
      { "<leader>gr", "<cmd>Gr reply<cr>",        desc = "gr: reply to the thread here" },
      { "<leader>gR", "<cmd>Gr resolve<cr>",      desc = "gr: resolve the thread here" },
      { "<leader>ga", "<cmd>Gr address<cr>",      desc = "gr: mark the thread here addressed" },
      { "<leader>gf", "<cmd>Gr fold<cr>",         desc = "gr: fold the thread here, or unfold it" },
      { "<leader>ge", "<cmd>Gr expand<cr>",       desc = "gr: show all of the thread here, or less" },
      { "<leader>gT", "<cmd>Gr threads<cr>",      desc = "gr: unresolved threads to quickfix" },
      { "<leader>gh", "<cmd>Gr toggle<cr>",       desc = "gr: show or hide comments" },
      { "<leader>gw", "<cmd>Gr wrap<cr>",         desc = "gr: wrap comments, or not" },
      { "<leader>gd", "<cmd>Gr diff<cr>",         desc = "gr: the change's diff" },
      { "<leader>gm", "<cmd>Gr mark<cr>",         desc = "gr: mark the file reviewed" },
      { "<leader>gS", "<cmd>Gr submit<cr>",       desc = "gr: submit the review" },
      { "]t",         "<cmd>Gr next<cr>",         desc = "gr: next thread" },
      { "[t",         "<cmd>Gr prev<cr>",         desc = "gr: previous thread" },
    },
  },
}
