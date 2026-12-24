-- Shared by every Omarchy Machine: nothing here names a screen.

-- This file decides, not the choices saved by the monitor panel in the bar.
omarchy_monitor_panel_settings = false

hl.env("GDK_SCALE", "1")
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

-- The mode a screen prefers is often 60 Hz, even when it can do more. This keeps its resolution and takes the
-- highest refresh rate. Hyprland's own "highrr" would lower the resolution to get it.
local function fastest(monitor)
  local best
  for _, mode in ipairs(monitor.available_modes) do
    if mode.preferred then best = mode end
  end
  for _, mode in ipairs(best and monitor.available_modes or {}) do
    if mode.width == best.width and mode.height == best.height and mode.refresh_rate > best.refresh_rate then
      best = mode
    end
  end
  return best
end

local function use_fastest(monitor)
  local mode = fastest(monitor)
  if mode and not monitor.is_mirror then
    hl.monitor({
      output = monitor.name,
      mode = ("%dx%d@%.2f"):format(mode.width, mode.height, mode.refresh_rate),
      position = "auto",
      scale = 1,
    })
  end
end

-- When this file is read again the screens are already there; at login they come later.
for _, monitor in ipairs(hl.get_monitors()) do use_fastest(monitor) end
hl.on("monitor.added", use_fastest)
