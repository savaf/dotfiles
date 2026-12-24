-- Shared by every Omarchy Machine: a rule for a monitor that is not connected does nothing.

-- This file decides, not the choices saved by the monitor panel in the bar.
omarchy_monitor_panel_settings = false

hl.env("GDK_SCALE", "1")
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

-- The monitor of `andrea` prefers 60 Hz, so its mode is explicit. Keep the whole description, serial
-- included: with part of it Hyprland once lost the screen.
hl.monitor({ output = "desc:Acer Technologies EI322QUR TJBAA0033V01", mode = "2560x1440@165", position = "auto", scale = 1 })
