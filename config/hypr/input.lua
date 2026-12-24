-- Caps Lock composes accents, as in Caps Lock, ', a. No xkb option switches the layout: Omarchy's
-- suggestion, grp:alts_toggle, disables AltGr, which latam needs for @.
local options = "compose:caps"

hl.config({ input = { kb_layout = "us,latam", kb_variant = "", kb_options = options } })

-- The keyboard built into a laptop. The name is the same on almost every laptop, and desktops do not have it.
hl.device({ name = "at-translated-set-2-keyboard", kb_layout = "latam,us", kb_variant = "", kb_options = options })
