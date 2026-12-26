-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Omarchy default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Or disable only bindings for Omarchy's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- omarchy_preinstalled_bindings = false

-- Load Omarchy defaults.
-- Your own gestures replace Omarchy's defaults.
omarchy_default_gestures = false

require("default.hypr.omarchy")

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- About needs extra height when it uses the custom Fastfetch config.
o.window("org.omarchy.about", { size = { 920, 560 } })

-- Dedicated media players manage their own playback/fullscreen inhibit; avoid
-- blanket fullscreen inhibit on browsers so a paused/static fullscreen tab
-- cannot keep the OLED panel on overnight.
o.window("stremio", { idle_inhibit = "fullscreen" })
o.window("kodi", { idle_inhibit = "fullscreen" })

-- Lyra floating transparent lyrics overlay: floats above everything across all workspaces.
o.window({ class = "^lyra$", title = "^Lyra Lyrics$" }, {
  float = true,
  pin = true,
  border_size = 0,
  no_shadow = true,
  no_blur = true,
  no_initial_focus = true,
})

-- System-wide macOS-like FreeType stem darkening & smooth contrast curve
hl.env("FREETYPE_PROPERTIES", "cff:no-stem-darkening=0 type1:no-stem-darkening=0 t1cid:no-stem-darkening=0 autofitter:no-stem-darkening=0 cff:darkening-parameters=500,325,1000,250,1667,200,2333,0 autofitter:darkening-parameters=500,325,1000,250,1667,200,2333,0")
hl.env("FREETYPE_MACOS_DARKEN", "1.0")
hl.env("FREETYPE_MACOS_GAMMA", "1.0")
hl.env("CAIRO_MACOS_GAMMA", "1.45,0.90")
hl.env("CLEARSTEM_DARKEN", "1.0")
hl.env("CLEARSTEM_FT_GAMMA", "1.0")
hl.env("CLEARSTEM_CAIRO_GAMMA", "1.45,0.90")
hl.env("QML_DISABLE_DISTANCEFIELD", "1")
hl.env("QT_SCALE_FACTOR_ROUNDING_POLICY", "PassThrough")
hl.env("CLEARSTEM_GTK_GAMMA", "1.45,0.90")
