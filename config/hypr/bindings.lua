-- The bar also shows the layout, and a click there switches it.
o.bind("SUPER + SHIFT + ALT + K", "Switch keyboard layout", "hyprctl switchxkblayout all next")

-- With two screens, 1 is always the main one and 2 the secondary one, whichever has the focus.
-- The other numbers, and all of them with a single screen, stay as in Omarchy.
local workspaces = o.workspaces

local function show(id)
  hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
end

-- The laptop's own screen is the main one. Without it, the one Omarchy gave the lowest workspaces.
local function screen(slot)
  local screens = {}
  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror then
      local laptop = monitor.name:match("^eDP") or monitor.name:match("^LVDS") or monitor.name:match("^DSI")
      screens[#screens + 1] = { monitor = monitor, order = laptop and 0 or workspaces.workspace_id(monitor, 1) }
    end
  end
  table.sort(screens, function(left, right) return left.order < right.order end)
  return #screens > 1 and screens[slot] and screens[slot].monitor or nil
end

-- Reachable from `o` because Omarchy's keybindings menu runs a binding by its expression.
o.screens = {}

function o.screens.focus(slot)
  local function run()
    local target = screen(slot)
    workspaces.focus(slot, target and target.name)()
  end
  o.bind_expressions[run] = "o.screens.focus(" .. slot .. ")"
  return run
end

function o.screens.move_window(slot, follow)
  local function run()
    local target, window, from = screen(slot), hl.get_active_window(), hl.get_active_monitor()
    if not target or not window or not from or from.name == target.name then
      return workspaces.move_window(slot, follow)()
    end

    -- Going there first creates the workspace on its own screen.
    local id, shown = workspaces.workspace_id(target, slot), target.active_workspace and target.active_workspace.id
    workspaces.focus(slot, target.name)()
    hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = follow ~= false, window = "address:" .. window.address }))
    if follow == false then
      if shown and shown ~= id then show(shown) end
      hl.dispatch(hl.dsp.focus({ monitor = from.name }))
    end
  end
  o.bind_expressions[run] = "o.screens.move_window(" .. slot .. (follow == false and ", false" or "") .. ")"
  return run
end

for slot = 1, 2 do
  local key = "code:" .. slot + 9
  o.rebind("SUPER + " .. key, "Switch to workspace " .. slot, o.screens.focus(slot))
  o.rebind("SUPER + SHIFT + " .. key, "Move window to workspace " .. slot, o.screens.move_window(slot))
  o.rebind("SUPER + SHIFT + ALT + " .. key, "Move window silently to workspace " .. slot, o.screens.move_window(slot, false))
end

-- The secondary screen starts on 2, unless something is already open on its 1.
local function start_on_two()
  local target, focused = screen(2), hl.get_active_monitor()
  local active = target and target.active_workspace
  if active and active.id == workspaces.workspace_id(target, 1) and (active.windows or 0) == 0 then
    workspaces.focus(2, target.name)()
    if focused then
      hl.dispatch(hl.dsp.focus({ monitor = focused.name }))
    end
  end
end

hl.on("hyprland.start", start_on_two)
hl.on("monitor.added", start_on_two)
