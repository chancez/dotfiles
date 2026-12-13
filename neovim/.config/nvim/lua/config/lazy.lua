-- Read the lockfile before setup: installing missing plugins on startup
-- rewrites it with whatever commits are checked out on disk.
local lockfile = vim.fn.stdpath("config") .. "/lazy-lock.json"
local function read_lockfile()
  local f = io.open(lockfile, "r")
  if not f then
    return nil
  end
  local data = f:read("*a")
  f:close()
  return data
end
local lock_snapshot = read_lockfile()

require("lazy").setup("plugins", {
  -- do not automatically check for plugin updates
  checker = {
    enabled = false
  },
  rocks = {
    enabled = false
  },
  change_detection = {
    enabled = true,
    notify = false,
  },
  dev = {
    path = "~/projects",
    patterns = {
      "chancez",
      "telescope-hierarchy",
      -- "agentic.nvim",
    },
    fallback = true, -- Fallback to git when local plugin doesn't exist
  },
})

local function restore()
  require("lazy.manage").restore({ show = false }):wait(function()
    vim.notify("Restored plugins to lockfile. Restart to load them.", vim.log.levels.INFO)
  end)
end

-- Show drifted plugins in a float and restore them on confirmation.
local function prompt_restore(drifted)
  local lines = { " Plugins differ from lazy-lock.json:", "" }
  for _, d in ipairs(drifted) do
    table.insert(lines, ("   %s  %s -> %s"):format(d.name, d.from:sub(1, 7), d.to:sub(1, 7)))
  end
  vim.list_extend(lines, { "", " [y] restore   [n] skip" })
  local width = 0
  for _, l in ipairs(lines) do
    width = math.max(width, #l + 1)
  end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = #lines,
    row = math.floor((vim.o.lines - #lines) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " lazy.nvim ",
  })

  local function answer(yes)
    return function()
      vim.api.nvim_win_close(win, true)
      if yes then
        restore()
      end
    end
  end
  for _, key in ipairs({ "y", "<CR>" }) do
    vim.keymap.set("n", key, answer(true), { buffer = buf, nowait = true })
  end
  for _, key in ipairs({ "n", "q", "<Esc>" }) do
    vim.keymap.set("n", key, answer(false), { buffer = buf, nowait = true })
  end
end

-- Offer to restore plugins to the lockfile when their checkouts drift from it,
-- such as after pulling a lockfile updated on another machine.
local function restore_drifted()
  if not lock_snapshot then
    return
  end
  local ok, lock = pcall(vim.json.decode, lock_snapshot)
  if not ok then
    return
  end
  local Git = require("lazy.manage.git")
  local drifted = {}
  for _, plugin in pairs(require("lazy.core.config").plugins) do
    local want = lock[plugin.name]
    if want and plugin._.installed and not plugin._.is_local then
      local info = Git.info(plugin.dir)
      if not info or info.commit ~= want.commit then
        table.insert(drifted, {
          name = plugin.name,
          from = info and info.commit or "missing",
          to = want.commit,
        })
      end
    end
  end
  if #drifted == 0 then
    return
  end
  if read_lockfile() ~= lock_snapshot then
    local f = assert(io.open(lockfile, "wb"))
    f:write(lock_snapshot)
    f:close()
    require("lazy.manage.lock")._loaded = false
  end
  table.sort(drifted, function(a, b) return a.name < b.name end)
  if vim.v.vim_did_enter == 1 then
    prompt_restore(drifted)
  else
    vim.api.nvim_create_autocmd("VimEnter", {
      once = true,
      callback = vim.schedule_wrap(function() prompt_restore(drifted) end),
    })
  end
end
restore_drifted()
