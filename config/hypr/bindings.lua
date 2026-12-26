-- Clear stock shortcuts before applying the personal bindings.
hl.unbind("SUPER + RETURN")
hl.unbind("SUPER + ALT + RETURN")
hl.unbind("SUPER + SHIFT + RETURN")
hl.unbind("SUPER + SHIFT + E")
hl.unbind("SUPER + ALT + SHIFT + E")
hl.unbind("SUPER + SHIFT + B")
hl.unbind("SUPER + SHIFT + ALT + B")
hl.unbind("SUPER + SHIFT + N")
hl.unbind("SUPER + SHIFT + O")
hl.unbind("SUPER + SHIFT + M")
hl.unbind("SUPER + SHIFT + A")
hl.unbind("SUPER + SHIFT + ALT + A")
hl.unbind("SUPER + SHIFT + Y")
hl.unbind("SUPER + SHIFT + R")
hl.unbind("SUPER + SHIFT + C")
hl.unbind("XF86MonBrightnessUp")
hl.unbind("XF86MonBrightnessDown")
hl.unbind("SHIFT + XF86MonBrightnessDown")
hl.unbind("XF86AudioRaiseVolume")
hl.unbind("XF86AudioLowerVolume")
hl.unbind("XF86AudioMute")
hl.unbind("SUPER + A")
hl.unbind("SUPER + T")
hl.unbind("SUPER + R")
hl.unbind("SUPER + C")
hl.unbind("SUPER + V")
hl.unbind("SUPER + X")
hl.unbind("SUPER + SHIFT + V")
hl.unbind("SUPER + H")
hl.unbind("SUPER + L")
hl.unbind("SUPER + K")
hl.unbind("SUPER + J")
hl.unbind("SUPER + SHIFT + H")
hl.unbind("SUPER + SHIFT + L")
hl.unbind("SUPER + SHIFT + K")
hl.unbind("SUPER + SHIFT + J")
hl.unbind("SUPER + Q")
hl.unbind("SUPER + CTRL + K")
hl.unbind("SUPER + CTRL + ALT + K")
hl.unbind("SUPER + ALT + V")
hl.unbind("SUPER + ALT + 3")
hl.unbind("SUPER + ALT + 0")
hl.unbind("SUPER + ALT + S")
hl.unbind("SUPER + F")
hl.unbind("SUPER + SHIFT + F")
hl.unbind("SUPER + ALT + L")
hl.unbind("SUPER + SPACE")
hl.unbind("SUPER + ALT + SPACE")
hl.unbind("SUPER + ESCAPE")
hl.unbind("SUPER + Z")
hl.unbind("SUPER + ALT + R")

-- Application bindings.
hl.unbind("SUPER + RETURN")
hl.unbind("SUPER + ALT + RETURN")
hl.unbind("SUPER + SHIFT + RETURN")
hl.unbind("SUPER + SHIFT + E")
hl.unbind("SUPER + ALT + SHIFT + E")
hl.unbind("SUPER + SHIFT + B")
hl.unbind("SUPER + SHIFT + ALT + B")
hl.unbind("SUPER + SHIFT + N")
o.bind("SUPER + RETURN", "Terminal", { omarchy = "terminal" })
o.bind("SUPER + ALT + RETURN", "Tmux", { omarchy = "terminal-tmux" })
o.bind("SUPER + SHIFT + RETURN", "Browser", { omarchy = "browser" })
o.bind("SUPER + SHIFT + E", "File Explorer", { omarchy = "nautilus" })
o.bind("SUPER + ALT + SHIFT + E", "File Explorer (cwd)", { omarchy = "nautilus-cwd" })
o.bind("SUPER + SHIFT + B", "Browser", { omarchy = "browser" })
o.bind("SUPER + SHIFT + ALT + B", "Browser (private)", { omarchy = "browser --private" })
o.bind("SUPER + SHIFT + N", "Editor", { omarchy = "editor" })
hl.unbind("SUPER + SHIFT + O")
o.bind(
  "SUPER + SHIFT + O",
  "Toggle black overlay on all displays",
  os.getenv("HOME") .. "/.local/bin/omadora-black-overlay",
  { locked = true }
)

-- Web app bindings.
o.bind("SUPER + SHIFT + M", "Google Maps", { webapp = "https://maps.google.com/", focus = true })
o.bind("SUPER + SHIFT + A", "ChatGPT", { webapp = "https://chatgpt.com" })
o.bind("SUPER + SHIFT + ALT + A", "Grok", { webapp = "https://grok.com" })
o.bind("SUPER + SHIFT + Y", "YouTube", { webapp = "https://youtube.com/" })

-- Screenshot shortcuts that leave Omarchy's Cmd+Shift+number workspace moves
-- untouched. Cmd+Shift+R selects a region; Cmd+Shift+C opens capture controls.
hl.unbind("SUPER + SHIFT + R")
hl.unbind("SUPER + SHIFT + C")
o.bind(
  "SUPER + SHIFT + R",
  "Screenshot region",
  "omarchy-capture-screenshot region"
)
o.bind(
  "SUPER + SHIFT + C",
  "Screenshot controls",
  "omarchy-menu toggle trigger.capture"
)

-- Use the active display's Omarchy brightness backend.
hl.unbind("XF86MonBrightnessUp")
hl.unbind("XF86MonBrightnessDown")
hl.unbind("SHIFT + XF86MonBrightnessDown")
o.bind("XF86MonBrightnessUp", "Brightness up", "omarchy-brightness-display +5%", { locked = true, repeating = true })
o.bind("XF86MonBrightnessDown", "Brightness down", "omarchy-brightness-display 5%-", { locked = true, repeating = true })
o.bind("SHIFT + XF86MonBrightnessDown", "Brightness minimum", "omarchy-brightness-display 1%", { locked = true })

-- Use Quattro's animated progress OSD for volume. Omadora's legacy helper
-- calls notify-send, which stacks a persistent notification on every repeat.
local omarchy_audio_volume = "omarchy-audio-output-volume"
hl.unbind("XF86AudioRaiseVolume")
hl.unbind("XF86AudioLowerVolume")
hl.unbind("XF86AudioMute")
o.bind(
  "XF86AudioRaiseVolume",
  "Volume up",
  omarchy_audio_volume .. " raise",
  { locked = true, repeating = true }
)
o.bind(
  "XF86AudioLowerVolume",
  "Volume down",
  omarchy_audio_volume .. " lower",
  { locked = true, repeating = true }
)
o.bind(
  "XF86AudioMute",
  "Mute",
  omarchy_audio_volume .. " mute-toggle",
  { locked = true }
)

-- Add/overwrite extra bindings below.
hl.unbind("SUPER + L")
hl.unbind("SUPER + K")
hl.unbind("SUPER + J")
hl.unbind("SUPER + W")
hl.unbind("SUPER + T")
hl.unbind("SUPER + F")
hl.unbind("SUPER + SHIFT + F")
hl.unbind("SUPER + ALT + K")
hl.unbind("SUPER + R")
hl.unbind("SUPER + T")
hl.unbind("SUPER + A")
hl.unbind("SUPER + C")
hl.unbind("SUPER + V")
hl.unbind("SUPER + X")
hl.unbind("SUPER + SHIFT + V")
hl.unbind("SUPER + ALT + V")

-- Mac-style clipboard shortcuts. Normal applications receive Ctrl chords;
-- terminals receive their native selection chords so Cmd+C never interrupts
-- a running command.
local function send_shortcut_once(mods, key)
  return function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))

    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

local function active_window_is_terminal()
  local window = hl.get_active_window()
  if not window then
    return false
  end

  for _, tag in ipairs(window.tags or {}) do
    if tostring(tag):gsub("%*$", "") == "terminal" then
      return true
    end
  end

  local class = tostring(window.class or window.initialClass or window.initial_class or "")
  return class:match("Alacritty")
    or class:match("kitty")
    or class:match("ghostty")
    or class:match("foot")
    or class:match("^org%.omarchy%.")
    or class:match("^TUI%.")
end

local function universal_clipboard_shortcut(default_mods, default_key, terminal_mods, terminal_key)
  return function()
    if active_window_is_terminal() then
      send_shortcut_once(terminal_mods, terminal_key)()
    else
      send_shortcut_once(default_mods, default_key)()
    end
  end
end

o.bind("SUPER + A", "Select all", send_shortcut_once("CTRL", "A"))
o.bind("SUPER + T", "Send Ctrl+T", send_shortcut_once("CTRL", "T"))
o.bind("SUPER + R", "Send Ctrl+R", send_shortcut_once("CTRL", "R"))
o.bind("SUPER + C", "Copy", universal_clipboard_shortcut("CTRL", "C", "CTRL", "Insert"))
o.bind("SUPER + V", "Paste", universal_clipboard_shortcut("CTRL", "V", "SHIFT", "Insert"))
o.bind("SUPER + X", "Cut", function()
  if not active_window_is_terminal() then
    send_shortcut_once("CTRL", "X")()
  end
end)
o.bind(
  "SUPER + SHIFT + V",
  "Clipboard history",
  "omarchy-menu-clipboard"
)

o.bind("SUPER + H", "Focus on left window", hl.dsp.focus({ direction = "l" }))
o.bind("SUPER + L", "Focus on right window", hl.dsp.focus({ direction = "r" }))
o.bind("SUPER + K", "Focus on above window", hl.dsp.focus({ direction = "u" }))
o.bind("SUPER + J", "Focus on below window", hl.dsp.focus({ direction = "d" }))
o.bind("SUPER + SHIFT + H", "Swap window to the left", hl.dsp.window.swap({ direction = "l" }))
o.bind("SUPER + SHIFT + L", "Swap window to the right", hl.dsp.window.swap({ direction = "r" }))
o.bind("SUPER + SHIFT + K", "Swap window up", hl.dsp.window.swap({ direction = "u" }))
o.bind("SUPER + SHIFT + J", "Swap window down", hl.dsp.window.swap({ direction = "d" }))

o.bind("SUPER + Q", "Close window", hl.dsp.window.close())
o.bind("SUPER + CTRL + K", "Show key bindings", "omarchy-menu-keybindings")
o.bind(
  "SUPER + CTRL + ALT + K",
  "Show Tmux key bindings",
  "omarchy-menu-tmux-keybindings"
)
o.bind("SUPER + ALT + V", "Toggle window split", hl.dsp.layout("togglesplit"))
o.bind(
  "SUPER + ALT + 3",
  "Three equal columns",
  "hyprctl eval 'hl.config({ general = { layout = \"scrolling\" }, scrolling = { column_width = 0.333, focus_fit_method = 0 } })'"
)
o.bind(
  "SUPER + ALT + 0",
  "Restore dwindle layout",
  "hyprctl eval 'hl.config({ general = { layout = \"dwindle\" } })'"
)
-- This conflicts with Omarchy's built-in "move window to scratchpad" binding.
hl.unbind("SUPER + ALT + S")
o.bind("SUPER + ALT + S", "Toggle scrolling layout", os.getenv("HOME") .. "/.local/bin/omadora-toggle-layout")
o.bind("SUPER + F", "Toggle window floating/tiling", hl.dsp.window.float({ action = "toggle" }))
o.bind("SUPER + SHIFT + F", "Full screen", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
o.bind(
  "SUPER + ALT + L",
  "Toggle workspace layout",
  "omarchy-hyprland-workspace-layout-toggle"
)

-- Cmd+Space toggles Rust GPU Spotlight (classic menus remain on
-- SUPER + ALT + SPACE, SUPER + ESCAPE, and inside Spotlight).
hl.unbind("SUPER + SPACE")
hl.unbind("SUPER + ALT + SPACE")
hl.unbind("SUPER + ESCAPE")
o.bind("SUPER + SPACE", "Spotlight", os.getenv("HOME") .. "/.local/bin/spotlight --toggle")
o.bind("SUPER + ALT + SPACE", "Apps menu", "omarchy-menu toggle apps")
o.bind("SUPER + ESCAPE", "System menu", "omarchy-menu toggle system")

-- BEGIN omarchy-mac-keybinding
-- Display MacBook modifier names in the keybindings menu. Display only:
-- Hyprland still receives Command as SUPER, Option as ALT, and Control as CTRL.
hl.unbind("SUPER + K")
o.bind("SUPER + K", "Keybindings", "~/.local/bin/omarchy-menu-keybindings-mac")

o.bind("SUPER + Z", "Undo", send_shortcut_once("CTRL", "Z"))
-- END omarchy-mac-keybinding

-- Send explicit, unmodified keys so physically held Cmd/Option cannot
-- turn the command's letters into shortcuts or drop characters.
local function resume_goal_command()
  local keys = { "slash", "g", "o", "a", "l", "space", "r", "e", "s", "u", "m", "e", "Return" }
  local index = 1
  local function send_next()
    local key = keys[index]
    if not key then return end
    hl.dispatch(hl.dsp.send_key_state({ mods = "", key = key, state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = "", key = key, state = "up" }))
      index = index + 1
      hl.timer(send_next, { timeout = 30, type = "oneshot" })
    end, { timeout = 30, type = "oneshot" })
  end
  send_next()
end

o.bind("SUPER + ALT + R", "Resume goal", resume_goal_command, { release = true })


-- This desktop does not use the session lock.
hl.unbind("SUPER + CTRL + L")

o.bind("SUPER + ALT + BackSpace", "Turn off display", "/usr/bin/systemctl --user start --no-block display-idle-now.service")
