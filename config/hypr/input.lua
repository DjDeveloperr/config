-- Control your input devices.
-- See https://wiki.hypr.land/Configuring/Basics/Variables/#input
hl.config({
  input = {
    -- Use multiple keyboard layouts and switch between them with Left Alt + Right Alt.
    -- kb_layout = "us,dk,eu",

    -- Use a specific keyboard variant if needed (e.g. intl for international keyboards).
    -- kb_variant = "intl",

    kb_layout = "us",
    kb_options = "compose:caps", -- ,grp:alts_toggle

    -- Change speed of keyboard repeat.
    repeat_rate = 40,
    repeat_delay = 250,

    -- Start with numlock on by default.
    numlock_by_default = true,

    -- Standard Hyprland sensitivity (-1.0 .. +1.0) maps directly onto Apple's
    -- 10 System Settings tracking notches inside hypr/macos-input.lua
    -- (0.0 = macOS natural default; 0.35 = ~150% faster tracking).
    sensitivity = 0.35,

    -- Turn off mouse acceleration (default: adaptive).
    -- accel_profile = "flat",

    touchpad = {
      -- Apple-style natural scrolling.
      natural_scroll = true,

      -- Apple-style tap and drag behavior.
      tap_to_click = true,
      tap_and_drag = true,
      drag_lock = 1,

      -- Use two-finger clicks for right-click instead of lower-right corner.
      clickfinger_behavior = true,

      -- Control the speed of your scrolling.
      -- macOS custom pointer & scroll curves are applied per-device in
      -- hypr/macos-input.lua; keep the global touchpad fallback neutral.
      scroll_factor = 1.0,

      -- Enable the touchpad while typing.
      disable_while_typing = false,

      -- Left-click-and-drag with three fingers.
      -- drag_3fg = 1,
    },
  },

  gestures = {
    -- macOS Spaces 4-finger workspace swipe calibration (for 2880px logical display)
    workspace_swipe_distance = 640,
    workspace_swipe_invert = true,
    workspace_swipe_min_speed_to_force = 18,
    workspace_swipe_cancel_ratio = 0.35,
    workspace_swipe_direction_lock = true,
    workspace_swipe_direction_lock_threshold = 8,
    workspace_swipe_create_new = true,
    workspace_swipe_forever = false,
  },
})

-- Exact macOS (IOHIDParametricAcceleration) pointer & scroll acceleration curves
-- for Apple Magic Trackpad 2 and Razer Basilisk V3 X HyperSpeed.
require("hypr.macos-input")

-- Scroll nicely in the terminal.
o.window("(Alacritty|kitty|foot)", { scroll_touchpad = 1.0 })
o.window("com.mitchellh.ghostty", { scroll_touchpad = 0.2 })

-- In scrolling layout, three-finger horizontal swipes continuously scroll the
-- window tape (scaled for 2880px logical width). Four-finger horizontal swipes
-- switch workspaces with macOS Spaces feel.
hl.gesture({ fingers = 3, direction = "horizontal", action = "scroll_move", scale = 2.1 })
hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace", scale = 1.0 })

-- In Chromium-family browsers, three-finger vertical swipes cycle tabs. The
-- gesture is intentionally a no-op in every other app so it cannot steal a
-- future app/menu gesture.
local function active_window_is_browser()
  local window = hl.get_active_window()
  if not window then
    return false
  end

  local class = tostring(window.class or window.initialClass or window.initial_class or ""):lower()
  return class:match("chrome") ~= nil or class:match("chromium") ~= nil or class:match("orion") ~= nil or class:match("dew") ~= nil or class:match("cirrus") ~= nil
end

local function send_browser_tab(mods)
  if not active_window_is_browser() then
    return
  end

  hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = "TAB", state = "down" }))
  hl.timer(function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = "TAB", state = "up" }))
  end, { timeout = 50, type = "oneshot" })
end

local function active_window_is_chatgpt()
  local window = hl.get_active_window()
  if not window then
    return false
  end

  local class = tostring(window.class or window.initialClass or window.initial_class or ""):lower()
  return class == "chatgpt" or class:match("chatgpt") ~= nil
end

local function send_chatgpt_chat(key)
  if not active_window_is_chatgpt() then
    return
  end

  hl.dispatch(hl.dsp.send_key_state({ mods = "CTRL SHIFT", key = key, state = "down" }))
  hl.timer(function()
    hl.dispatch(hl.dsp.send_key_state({ mods = "CTRL SHIFT", key = key, state = "up" }))
  end, { timeout = 50, type = "oneshot" })
end

hl.gesture({
  fingers = 3,
  direction = "up",
  action = function()
    if active_window_is_chatgpt() then
      send_chatgpt_chat("BRACKETRIGHT")
    else
      send_browser_tab("CTRL")
    end
  end,
})
hl.gesture({
  fingers = 3,
  direction = "down",
  action = function()
    if active_window_is_chatgpt() then
      send_chatgpt_chat("BRACKETLEFT")
    else
      send_browser_tab("CTRL SHIFT")
    end
  end,
})

-- Apple-style vertical gestures.
hl.gesture({
  fingers = 4,
  direction = "up",
  action = function() hl.exec_cmd("omarchy-menu toggle apps") end,
})
hl.gesture({
  fingers = 4,
  direction = "down",
  action = "special",
  workspace_name = "scratchpad",
})

-- BEGIN omarchy-mac-keybinding
-- The base Omarchy input configuration already provides these settings and
-- gestures. Keep this managed block empty to avoid duplicate registrations.
-- END omarchy-mac-keybinding
