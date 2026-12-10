-- Amber is installed by mise (github:rawnly/amber); latest/ survives upgrades.
local mise_data = os.getenv("MISE_DATA_DIR")
    or (os.getenv("XDG_DATA_HOME") or (os.getenv("HOME") .. "/.local/share")) .. "/mise"
local amber_lua = mise_data .. "/installs/github-rawnly-amber/latest/amber.lua"

-- Without this check, a machine mise has not installed Amber on fails the whole config.
local amber_file = io.open(amber_lua)
if amber_file then
  amber_file:close()
  local amber = dofile(amber_lua)
  amber.setup({
    plugins = {
      -- { "rawnly/smart-splits-backend-rex", main = "smart-splits-rex", opts = { resize_amount = 3 } },
    },
  })
else
  rex.log("error", "amber: not installed at " .. amber_lua .. "; run mise install")
end

dofile(os.getenv("HOME") .. "/projects/kspaces/docs/rex/init.lua")

-- Session picker moves to cmd+p; cmd+k focuses the pane above, as in kitty.
rex.bind("cmd+p", "session.switch")

-- Tabs
rex.bind("cmd+9", "client.tab.goto", { index = 9 })
rex.bind("ctrl+shift+,", "client.tab.move", { direction = "backward" })
rex.bind("ctrl+shift+.", "client.tab.move", { direction = "forward" })
rex.bind("cmd+w", "client.tab.close")

-- Prompts
rex.bind("ctrl+cmd+p", "client.prompt.previous")
rex.bind("ctrl+cmd+n", "client.prompt.next")
rex.bind("ctrl+shift+p", "client.prompt.previous")
rex.bind("ctrl+shift+n", "client.prompt.next")

-- Windows and splits
rex.bind("cmd+n", "client.window.new")
rex.bind("cmd+enter", "pane.split", { direction = "down" })
rex.bind("cmd+o", "pane.split", { direction = "down" })
rex.bind("cmd+e", "pane.split", { direction = "right" })
rex.bind("shift+cmd+w", "pane.close")

-- Focus and move panes.
-- pane.focus always picks the nearest pane, so going down and back up can land on a
-- different pane than the one you left. focus_recent picks, among the panes touching
-- that side, the one this action last left or reached, and otherwise defers to Rex.
local focus_stamps, focus_clock = {}, 0
local function stamp(block_id)
  focus_clock = focus_clock + 1
  focus_stamps[block_id] = focus_clock
end

-- Panes in the tiled layer holding block_id, as block_id -> {x, y, w, h}.
local function tiled_rects(view, block_id)
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      if layer.kind == "tiled" then
        local rects = {}
        local function walk(node)
          if node.block_id then
            rects[node.block_id] = node.rect
          elseif node.split then
            walk(node.split.before)
            walk(node.split.after)
          end
        end
        walk(layer.layout)
        if rects[block_id] then return rects end
      end
    end
  end
end

local EPS = 1e-3
local function overlaps(a0, a1, b0, b1)
  return math.min(a1, b1) - math.max(a0, b0) > EPS
end

-- Whether pane b borders pane a on side dir.
local function touches(a, b, dir)
  local ax, ay, aw, ah = a[1], a[2], a[3], a[4]
  local bx, by, bw, bh = b[1], b[2], b[3], b[4]
  if dir == "up" then return math.abs(by + bh - ay) < EPS and overlaps(ax, ax + aw, bx, bx + bw) end
  if dir == "down" then return math.abs(ay + ah - by) < EPS and overlaps(ax, ax + aw, bx, bx + bw) end
  if dir == "left" then return math.abs(bx + bw - ax) < EPS and overlaps(ay, ay + ah, by, by + bh) end
  return math.abs(ax + aw - bx) < EPS and overlaps(ay, ay + ah, by, by + bh)
end

rex.action {
  name = "focus_recent",
  title = "Focus Pane, Returning to the Last One",
  args = { direction = "string" },
  run = function(ctx, args)
    local view = ctx.block_id and rex.session.view { session_id = ctx.session_id }
    local rects = view and tiled_rects(view, ctx.block_id)
    local best
    if rects then
      stamp(ctx.block_id)
      local current = rects[ctx.block_id]
      for id, rect in pairs(rects) do
        if id ~= ctx.block_id and focus_stamps[id] and touches(current, rect, args.direction)
            and (not best or focus_stamps[id] > focus_stamps[best]) then
          best = id
        end
      end
    end
    if best then
      rex.session.focus_block { session_id = ctx.session_id, block_id = best }
    else
      rex.session.focus_direction { session_id = ctx.session_id, direction = args.direction }
    end
    -- Record where focus landed, so coming back here prefers it.
    local after = rex.session.view { session_id = ctx.session_id }
    for _, window in ipairs(after and after.windows or {}) do
      if window.window_id == after.active_window_id and window.focused_block_id then
        stamp(window.focused_block_id)
      end
    end
  end,
}

rex.bind("cmd+h", "focus_recent", { direction = "left" })
rex.bind("cmd+j", "focus_recent", { direction = "down" })
rex.bind("cmd+k", "focus_recent", { direction = "up" })
rex.bind("cmd+l", "focus_recent", { direction = "right" })
rex.bind("shift+cmd+h", "pane.move", { direction = "left" })
rex.bind("shift+cmd+j", "pane.move", { direction = "down" })
rex.bind("shift+cmd+k", "pane.move", { direction = "up" })
rex.bind("shift+cmd+l", "pane.move", { direction = "right" })

-- Resize
rex.bind("ctrl+cmd+h", "pane.resize", { direction = "left" })
rex.bind("ctrl+cmd+j", "pane.resize", { direction = "down" })
rex.bind("ctrl+cmd+k", "pane.resize", { direction = "up" })
rex.bind("ctrl+cmd+l", "pane.resize", { direction = "right" })

rex.mode("resize", { exclusive = true })
rex.bind("cmd+r", "client.mode.enter", { name = "resize" })
rex.bind("resize/h", "pane.resize", { direction = "left" })
rex.bind("resize/j", "pane.resize", { direction = "down" })
rex.bind("resize/k", "pane.resize", { direction = "up" })
rex.bind("resize/l", "pane.resize", { direction = "right" })
rex.bind("resize/left", "pane.resize", { direction = "left" })
rex.bind("resize/down", "pane.resize", { direction = "down" })
rex.bind("resize/up", "pane.resize", { direction = "up" })
rex.bind("resize/right", "pane.resize", { direction = "right" })
rex.bind("resize/cmd+j", "pane.focus", { direction = "down" })
rex.bind("resize/cmd+k", "pane.focus", { direction = "up" })
rex.bind("resize/cmd+l", "pane.focus", { direction = "right" })
rex.bind("resize/esc", "client.mode.exit")
rex.bind("resize/enter", "client.mode.exit")
rex.bind("resize/q", "client.mode.exit")

-- Toggle between the two most recent panes by alternating back and forward.
-- local went_back = false
-- rex.action {
--   name = "navigate_toggle",
--   title = "Toggle Previous Pane",
--   run = function(ctx, args)
--     rex.client.queue(went_back and "client.navigate.forward" or "client.navigate.back")
--     went_back = not went_back
--   end,
-- }
-- rex.bind("alt+cmd+/", "navigate_toggle")

-- The bindings kspaces' kitty.conf suggests, in Rex's terms. cmd+p replaces Rex's own session picker.
rex.bind("f3", "kspaces_focus")
rex.bind("f4", "kspaces_toggle")
rex.bind("cmd+p", "kspaces_pick_windows")
rex.bind("cmd+shift+p", "kspaces_pick")
rex.bind("cmd+alt+[", "kspaces_prev")
rex.bind("cmd+alt+]", "kspaces_next")
rex.bind("cmd+alt+/", "kspaces_recent")
rex.bind("cmd+shift+n", "kspaces_new")
rex.bind("cmd+z", "kspaces_suspend")
rex.bind("cmd+shift+z", "kspaces_remove")
for _, k in ipairs({ "j", "k", "up", "down", "enter" }) do
  rex.bind("cmd+alt+" .. k, "kspaces_key", { key = k })
end

-- What Rex brings back after its server restarts, beside what reports for itself (see Rex's resume
-- rules). Each comes back in the pane it ran in.
local home = os.getenv("HOME")
-- gr with whatever it ran, up to three arguments, its flags anywhere among them. A subcommand comes back
-- too, should one be in the foreground when the server stops.
local gr_flags = {
  ["--author"] = { "keep", values = 1 }, ["--base"] = { "keep", values = 1 },
  ["-c"] = { "keep", values = 1 }, ["--change"] = { "keep", values = 1 },
  ["-C"] = { "keep", values = 1 }, ["--repo"] = { "keep", values = 1 },
  ["--db"] = { "keep", values = 1 }, ["--debug"] = "keep", ["--json"] = "keep",
}
for n = 0, 3 do
  local command = { "gr" }
  for _ = 1, n do command[#command + 1] = rex.match.any end
  rex.set("resume.trust.gr-" .. n, { command = command, flags = gr_flags, detect = true })
end
rex.set("resume.trust.vim", { command = { { "nvim", "vim" } }, detect = true })
rex.set("resume.trust.vim-file", { command = { { "nvim", "vim" }, rex.match.under(home) }, detect = true })
