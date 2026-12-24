-- The bar also shows the layout, and a click there switches it.
o.bind("SUPER + SHIFT + ALT + K", "Switch keyboard layout", "hyprctl switchxkblayout all next")

-- With two screens, 1 is always the main one and 2 the secondary one, whichever has the focus.
-- The other numbers, and all of them with a single screen, stay as in Omarchy.
local workspaces = o.workspaces

-- Omarchy gives the laptop's own screen the first block of workspaces, so the lowest block is the main screen.
local function screen(slot)
  local screens = {}
  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror then
      screens[#screens + 1] = { name = monitor.name, monitor = monitor, first = workspaces.workspace_id(monitor, 1) }
    end
  end
  table.sort(screens, function(left, right) return left.first < right.first end)
  return #screens > 1 and screens[slot] or nil
end

-- Reachable from `o` because Omarchy's keybindings menu runs a binding by its expression.
o.screens = {}

local function action(name, slot, run)
  local function dispatch() run(slot, screen(slot)) end
  o.bind_expressions[dispatch] = "o.screens." .. name .. "(" .. slot .. ")"
  return dispatch
end

function o.screens.focus(slot)
  return action("focus", slot, function(_, target)
    workspaces.focus(slot, target and target.name)()
  end)
end

local function move(slot, target, follow)
  local window, from = hl.get_active_window(), hl.get_active_monitor()
  if not target or not window or not from or from.name == target.name then
    return workspaces.move_window(slot, follow)()
  end
  -- Going there first creates the workspace on its own screen.
  workspaces.focus(slot, target.name)()
  local id = tostring(workspaces.workspace_id(target.monitor, slot))
  hl.dispatch(hl.dsp.window.move({ workspace = id, follow = follow, window = "address:" .. window.address }))
  if not follow then
    hl.dispatch(hl.dsp.focus({ monitor = from.name }))
  end
end

function o.screens.move_window(slot)
  return action("move_window", slot, function(_, target) move(slot, target, true) end)
end

function o.screens.move_window_silently(slot)
  return action("move_window_silently", slot, function(_, target) move(slot, target, false) end)
end

for slot = 1, 2 do
  local key = "code:" .. slot + 9
  o.rebind("SUPER + " .. key, "Switch to workspace " .. slot, o.screens.focus(slot))
  o.rebind("SUPER + SHIFT + " .. key, "Move window to workspace " .. slot, o.screens.move_window(slot))
  o.rebind("SUPER + SHIFT + ALT + " .. key, "Move window silently to workspace " .. slot, o.screens.move_window_silently(slot))
end

-- The secondary screen starts on 2, unless something is already open on its 1.
local function start_on_two()
  local target, focused = screen(2), hl.get_active_monitor()
  local active = target and target.monitor.active_workspace
  if active and active.id == target.first and (active.windows or 0) == 0 then
    workspaces.focus(2, target.name)()
    if focused then
      hl.dispatch(hl.dsp.focus({ monitor = focused.name }))
    end
  end
end

hl.on("hyprland.start", start_on_two)
hl.on("monitor.added", start_on_two)
