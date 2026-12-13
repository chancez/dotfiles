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

-- Restore plugins to the lockfile when their checkouts drift from it, such as
-- after pulling a lockfile updated on another machine.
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
        table.insert(drifted, plugin.name)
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
  table.sort(drifted)
  vim.notify("Restoring plugins to lockfile: " .. table.concat(drifted, ", "), vim.log.levels.INFO)
  require("lazy.manage").restore({ show = false }):wait(function()
    vim.notify("Restored plugins to lockfile. Restart to load them.", vim.log.levels.INFO)
  end)
end
restore_drifted()
