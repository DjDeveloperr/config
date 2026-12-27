-- Change the default Omarchy look'n'feel.

-- https://wiki.hypr.land/Configuring/Basics/Variables/#general
hl.config({
  general = {
    -- Omadora ships 0/0 (no gaps at all). Give windows breathing room.
    gaps_in = 5,
    gaps_out = 10,
    gaps_workspaces = 48,
    border_size = 1,

    -- Crisp macOS-style 1px hairline glass borders (clearly visible on OLED black)
    col = {
      active_border = "rgba(ffffff4d)",
      inactive_border = "rgba(ffffff24)",
    },

    -- Start in scrolling layout when Hyprland loads this config.
    layout = "scrolling",
  },

  group = {
    col = {
      border_active = "rgba(ffffff4d)",
      border_inactive = "rgba(ffffff24)",
    },
  },

  scrolling = {
    -- Leave 20% on each side of the centered column for its neighbors.
    column_width = 0.6,
    fullscreen_on_one_column = false,
    -- Center the selected column after the gesture ends. This preserves the
    -- stable snap behavior; Hyprland's fit mode currently overscrolls edges.
    focus_fit_method = 0,
  },

  gestures = {
    scrolling = {
      -- Snap the pointer to the centered window when the tape stops.
      move_snap_cursor = true,
      move_snap_to_grid = true,
    },
  },

  cursor = {
    -- Hide the pointer after touch input until mouse input resumes.
    hide_on_touch = true,
  },

  misc = {
    -- Let a restarted Omarchy shell reclaim a compositor session lock. Without
    -- this, restarting the shell while locked strands Hyprland behind its
    -- lock fail-safe and every replacement shell is rejected by Wayland.
    allow_session_lock_restore = true,
  },
})

-- https://wiki.hypr.land/Configuring/Basics/Variables/#decoration
hl.config({
  decoration = {
    rounding = 12,
    rounding_power = 2.6,

    -- Blur what is behind translucent windows so the wallpaper reads through
    -- kitty without the text losing contrast. xray = false so the wallpaper
    -- (not just other windows) is what gets sampled.
    blur = {
      enabled = true,
      size = 8,
      passes = 3,
      noise = 0.0117,
      contrast = 0.9,
      brightness = 0.8,
      vibrancy = 0.1696,
      xray = false,
      popups = true,
    },

    shadow = {
      enabled = true,
      range = 16,
      render_power = 3,
      color = "rgba(00000055)",
    },
  },
})

-- https://wiki.hypr.land/Configuring/Basics/Variables/#animations
-- Critically-damped macOS spring curves (zeta ~= 1.0, zero bounce, instant response on release).
hl.curve("macWorkspaceSpring", { type = "spring", stiffness = 360, dampening = 38.0, mass = 1.0 })
hl.curve("macScrollSpring",    { type = "spring", stiffness = 460, dampening = 43.0, mass = 1.0 })
hl.curve("macWindowSpring",    { type = "spring", stiffness = 420, dampening = 41.0, mass = 1.0 })

-- Glide between workspaces and scrolling columns with native macOS spring physics.
hl.animation({ leaf = "workspaces",  enabled = true, speed = 4, spring = "macWorkspaceSpring", style = "slide" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4, spring = "macScrollSpring" })
hl.animation({ leaf = "windows",     enabled = true, speed = 4, spring = "macWindowSpring" })

-- hl.config({
--   animations = {
--     -- Disable all animations.
--     enabled = false,
--   },
-- })

-- Personal desktop policy, loaded last so theme/default opacity cannot win.
-- Normal windows stay opaque and unblurred; Spotlight renders its own GPU
-- Dual-Kawase blur and Liquid Glass shader directly.
hl.config({
  decoration = {
    active_opacity = 1,
    inactive_opacity = 1,
    fullscreen_opacity = 1,
    blur = {
      enabled = false,
    },
  },
})
o.window(".*", {
  name = "personal-opaque-windows",
  opacity = "1 override 1 override 1 override",
  opaque = true,
  no_blur = true,
})

-- Rust GPU Spotlight: floating pinned transparent xdg-toplevel so Hyprland
-- gives it immediate keyboard focus on Cmd+Space (regardless of cursor position)
-- while allowing full scrolling, clicking, and input on windows behind it.
o.window("^spotlight-rs$", {
  name = "spotlight-rs-window",
  float = true,
  pin = true,
  ["hyprbars:no_bar"] = true,
  opaque = false,
  opacity = "1 override 1 override 1 override",
  border_size = 0,
  rounding = 0,
  no_shadow = true,
  no_blur = true,
  no_anim = true,
  no_dim = true,
  size = { 1040, 660 },
  move = { "((monitor_w-1040)/2)", "(monitor_h*0.16-46)" },
})

-- Liquid Glass foot terminal: libliquid_glass.so renders real-time 240 Hz
-- GPU optical frost, Snell refraction, and Fresnel rim behind foot instead
-- of stock Hyprland blur.
o.window("^(foot|org\\.codeberg\\.dnkl\\.foot|footclient)$", {
  name = "foot-liquid-glass",
  opaque = false,
  opacity = "1 override 1 override 1 override",
  border_size = 0,
  no_blur = true,
  no_shadow = true,
})

-- Liquid Glass Lyra (Apple Music): libliquid_glass.so renders real-time 240 Hz
-- GPU optical frost and gentle refraction behind Lyra's transparent left/right
-- sidebars while the main content column remains 100% opaque.
o.window("^lyra$", {
  name = "lyra-liquid-glass",
  opaque = false,
  opacity = "1 override 1 override 1 override",
  no_blur = true,
})

-- Real-time 240 Hz Liquid Glass Cirrus sidebar & popovers: libglass_hypr.so renders
-- uniform-tint GPU optical frost + gentle outer refraction directly behind
-- Cirrus's transparent sidebar & popovers while the web viewport remains 100% opaque.
o.window("^(dev\\.djdeveloperr\\.(Cirrus|Dew)|com\\.doublone\\.Orion)(\\.native)?$", {
  name = "cirrus-liquid-glass",
  opaque = false,
  opacity = "1 override 1 override 1 override",
  no_blur = true,
})

-- Keep the desktop in SDR; switch the display to HDR only while a
-- fullscreen client (for example mpv with gpu-next) asks for HDR.
hl.config({
  render = {
    cm_auto_hdr = 1,
  },
})

-- Retina-style 2x supersampled fractional scaling (requires DjDeveloperr/hyprland-enhancements).
-- Guard with hl.get_config so stock Omarchy Hyprland loads cleanly without parse errors.
if hl.get_config("render.supersample_2x") ~= nil then
  hl.config({
    render = {
      supersample_2x = 1,
      supersample_filter = 0,
    },
  })
end

