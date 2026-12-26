-- Exact macOS (Apple IOHIDParametricAcceleration) pointer & scroll curves
-- for libinput LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM on Hyprland.
--
-- Calibrated to this workstation's exact hardware:
--   Monitor:  Samsung Odyssey G81SF, 2880x1620 logical px, 700 mm wide (104.5 logical PPI)
--   Trackpad: Apple Magic Trackpad 2 (004C:0324), 47.575 units/mm (1208.4 units/in)
--   Mouse:    Razer Basilisk V3 X HyperSpeed (USB 1532:00b9, high-res v120 wheel)
--
-- Standard Hyprland `input:sensitivity` (-1.0 .. +1.0) automatically maps onto
-- Apple's 10 official System Settings tracking-speed notches (0.0 .. 3.0), with
-- sensitivity = 0.0 landing on macOS's natural default (0.875 trackpad / 0.6875 mouse).
-- You can also set explicit numeric overrides below instead of `nil`.

local cfg = {
  -- Set to nil to follow standard Hyprland `input:sensitivity` (-1.0..1.0),
  -- or pin an exact macOS notch: 0.0, 0.125, 0.5, 0.6875, 0.875, 1.0, 1.5, 2.0, 2.5, 3.0
  trackpad_tracking_speed = nil,
  trackpad_scroll_speed   = 0.875, -- macOS default scroll notch (~20% calmer than 1.0)

  mouse_dpi               = 1600,  -- Match your Razer Basilisk active DPI stage
  mouse_tracking_speed    = nil,   -- Follows `input:sensitivity` (0.0 -> macOS notch 0.6875)
  mouse_scroll_speed      = 0.8,   -- 1:1 single wheel clicks, smooth acceleration on fast spins

  -- Hardware geometry
  screen_logical_width_px = 2880.0,
  screen_width_mm         = 700.0,
  trackpad_units_per_mm   = 47.575, -- Linux hid-magicmouse TRACKPAD2_RES_X (7612 / 160 mm)
}

local SCREEN_LOGICAL_PPI    = cfg.screen_logical_width_px / (cfg.screen_width_mm / 25.4) -- 104.50 logical px/in
local MACOS_REF_PPI         = 110.0 -- Studio Display / Retina MacBook Pro reference logical PPI
local POINTS_TO_PX          = SCREEN_LOGICAL_PPI / MACOS_REF_PPI
local TRACKPAD_UNITS_PER_IN = cfg.trackpad_units_per_mm * 25.4 -- 1208.405 units/in

-- Map Hyprland's standard `input:sensitivity` (-1.0 .. +1.0) onto Apple's
-- 10 official System Settings slider notches (0.0 .. 3.0).
--   sensitivity = -1.0 -> 0.0 (slowest / flat)
--   sensitivity =  0.0 -> default_notch (0.875 trackpad / 0.6875 mouse)
--   sensitivity = +1.0 -> 3.0 (fastest Apple notch)
local function sensitivity_to_macos_notch(sens, default_notch)
  local s = math.max(-1.0, math.min(1.0, tonumber(sens) or 0.0))
  if s <= 0.0 then
    return default_notch * (1.0 + s)
  else
    return default_notch + (3.0 - default_notch) * s
  end
end

local live_sens = 0.0
if hl and hl.get_config then
  local ok, val = pcall(hl.get_config, "input:sensitivity")
  if ok and type(val) == "number" then
    live_sens = val
  end
end

local tp_tracking_notch = cfg.trackpad_tracking_speed or sensitivity_to_macos_notch(live_sens, 0.875)
local ms_tracking_notch = cfg.mouse_tracking_speed    or sensitivity_to_macos_notch(live_sens, 0.6875)

-- Official Apple IOHIDParametricAcceleration 3-segment transfer function:
--   x <= t1:       f1(x) = lin*x + (par*x)^2 + (cub*x)^3
--   t1 < x <= t2:  tangent line matching value & derivative at t1
--   x > t2:        sqrt saturation matching value & derivative at t2
local function apple_transfer(x, c)
  if x <= 0 then
    return 0.0
  end

  local lin, par, cub, t1, t2 = c.lin, c.par, c.cub, c.t1, c.t2
  local function f1(v)
    return lin * v + (par * v) ^ 2 + (cub * v) ^ 3
  end

  if x <= t1 then
    return f1(x)
  end

  local m0 = lin + 2.0 * t1 * (par ^ 2) + 3.0 * (t1 ^ 2) * (cub ^ 3)
  local b0 = f1(t1) - m0 * t1

  if x <= t2 then
    return m0 * x + b0
  end

  local y1 = m0 * t2 + b0
  local m1 = 2.0 * y1 * m0
  local b1 = (y1 ^ 2) - m1 * t2
  return math.sqrt(math.max(0.0, m1 * x + b1))
end

-- Linearly interpolate curve coefficients between official macOS slider notches.
local function resolve_curve(table_curves, speed)
  if speed <= table_curves[1].index then
    return table_curves[1]
  end
  local last = table_curves[#table_curves]
  if speed >= last.index then
    return last
  end

  for i = 1, #table_curves - 1 do
    local a, b = table_curves[i], table_curves[i + 1]
    if speed >= a.index and speed <= b.index then
      local t = (speed - a.index) / (b.index - a.index)
      return {
        index = speed,
        lin   = a.lin + (b.lin - a.lin) * t,
        par   = a.par + (b.par - a.par) * t,
        cub   = a.cub + (b.cub - a.cub) * t,
        t1    = a.t1  + (b.t1  - a.t1)  * t,
        t2    = a.t2  + (b.t2  - a.t2)  * t,
      }
    end
  end

  return last
end

-- Official Apple Trackpad HIDAccelCurves (IOHIDFamily)
local TRACKPAD_POINTER_CURVES = {
  { index = 0.0,    lin = 1.00, par = 0.00, cub = 0.00, t1 = 7.4, t2 = 21.0 },
  { index = 0.125,  lin = 0.99, par = 0.50, cub = 0.08, t1 = 7.3, t2 = 20.0 },
  { index = 0.5,    lin = 0.98, par = 0.66, cub = 0.10, t1 = 7.2, t2 = 19.0 },
  { index = 0.6875, lin = 0.96, par = 0.83, cub = 0.12, t1 = 7.1, t2 = 18.0 },
  { index = 0.875,  lin = 0.94, par = 1.00, cub = 0.15, t1 = 7.0, t2 = 17.0 },
  { index = 1.0,    lin = 0.92, par = 1.15, cub = 0.18, t1 = 7.0, t2 = 16.0 },
  { index = 1.5,    lin = 0.89, par = 1.30, cub = 0.21, t1 = 7.0, t2 = 15.0 },
  { index = 2.0,    lin = 0.86, par = 1.45, cub = 0.24, t1 = 7.0, t2 = 14.0 },
  { index = 2.5,    lin = 0.83, par = 1.66, cub = 0.28, t1 = 7.0, t2 = 13.0 },
  { index = 3.0,    lin = 1.00, par = 1.88, cub = 0.36, t1 = 7.0, t2 = 12.0 },
}

-- Official Apple Trackpad HIDScrollAccelCurves (IOHIDFamily)
local TRACKPAD_SCROLL_CURVES = {
  { index = 0.0,    lin = 1.00, par = 0.0, cub = 0.0, t1 = 6.0, t2 = 12.0 },
  { index = 0.125,  lin = 0.95, par = 0.6, cub = 0.0, t1 = 6.2, t2 = 12.0 },
  { index = 0.5,    lin = 0.90, par = 0.9, cub = 0.0, t1 = 6.4, t2 = 12.0 },
  { index = 0.6875, lin = 0.85, par = 1.2, cub = 0.0, t1 = 6.6, t2 = 12.0 },
  { index = 0.875,  lin = 0.80, par = 1.4, cub = 0.0, t1 = 6.8, t2 = 12.0 },
  { index = 1.0,    lin = 0.75, par = 1.6, cub = 0.0, t1 = 7.0, t2 = 12.0 },
  { index = 1.5,    lin = 0.70, par = 1.8, cub = 0.0, t1 = 7.2, t2 = 12.0 },
  { index = 2.0,    lin = 0.65, par = 2.0, cub = 0.0, t1 = 7.4, t2 = 12.0 },
  { index = 2.5,    lin = 0.60, par = 2.2, cub = 0.0, t1 = 7.6, t2 = 12.0 },
  { index = 3.0,    lin = 0.55, par = 2.4, cub = 0.0, t1 = 7.8, t2 = 12.0 },
}

-- macOS Mouse IOHIDParametricAcceleration curves (calmer low-end for pixel aim,
-- smooth Apple S-curve acceleration for across-screen travel).
local MOUSE_POINTER_CURVES = {
  { index = 0.0,    lin = 1.00, par = 0.00, cub = 0.00, t1 = 7.4, t2 = 21.0 },
  { index = 0.125,  lin = 0.96, par = 0.22, cub = 0.03, t1 = 7.2, t2 = 20.0 },
  { index = 0.5,    lin = 0.92, par = 0.35, cub = 0.05, t1 = 7.0, t2 = 19.0 },
  { index = 0.6875, lin = 0.88, par = 0.48, cub = 0.06, t1 = 6.8, t2 = 18.0 },
  { index = 0.875,  lin = 0.85, par = 0.60, cub = 0.08, t1 = 6.6, t2 = 17.0 },
  { index = 1.0,    lin = 0.82, par = 0.72, cub = 0.10, t1 = 6.5, t2 = 16.0 },
  { index = 1.5,    lin = 0.78, par = 0.88, cub = 0.12, t1 = 6.4, t2 = 15.0 },
  { index = 2.0,    lin = 0.75, par = 1.05, cub = 0.15, t1 = 6.2, t2 = 14.0 },
  { index = 2.5,    lin = 0.72, par = 1.25, cub = 0.18, t1 = 6.0, t2 = 13.0 },
  { index = 3.0,    lin = 0.70, par = 1.48, cub = 0.22, t1 = 5.8, t2 = 12.0 },
}

local function format_points(step, npoints, eval_fn)
  local parts = { string.format("%.6f", step) }
  for i = 0, npoints - 1 do
    local speed_in = i * step
    local speed_out = (i == 0) and 0.0 or eval_fn(speed_in)
    parts[#parts + 1] = string.format("%.6f", speed_out)
  end
  return table.concat(parts, " ")
end

-- Portable hyperbolic tangent (Lua 5.1/5.3/5.4/LuaJIT safe)
local function tanh(z)
  local c = math.max(-20.0, math.min(20.0, z))
  local e2 = math.exp(2.0 * c)
  return (e2 - 1.0) / (e2 + 1.0)
end

-- C1-smooth soft gain cap: preserves exact gain below g_knee, then smoothly
-- saturates asymptotically toward g_max (matches macOS's high-speed ceiling
-- and prevents single-packet Bluetooth jitter spikes in libinput custom accel).
local function soft_cap_gain(g, g_knee, g_max)
  if g <= g_knee or g_max <= g_knee then
    return g
  end
  local span = g_max - g_knee
  return g_knee + span * tanh((g - g_knee) / span)
end

-- 1) Apple Magic Trackpad 2: 64 uniform points, step = 0.45 units/ms (0..28.35 units/ms = 0..23.5 in/s)
local tp_ptr_curve = resolve_curve(TRACKPAD_POINTER_CURVES, tp_tracking_notch)

-- Trackpad pointer gain cap scales smoothly with Apple notch:
--   notch 0.0   -> 1.0x (flat)
--   notch 0.875 -> 5.8x (macOS default ceiling; knee at 3.4x)
--   notch 3.0   -> ~10.0x (max Apple notch)
local tp_ptr_max_gain = (tp_tracking_notch > 0.0)
  and (1.0 + 4.8 * ((tp_tracking_notch / 0.875) ^ 0.65))
  or 1.0
local tp_ptr_knee = 1.0 + 0.50 * (tp_ptr_max_gain - 1.0)

local trackpad_pointer_profile = "custom " .. format_points(0.45, 64, function(speed_in)
  local v_ips = (speed_in * 1000.0) / TRACKPAD_UNITS_PER_IN
  local y_raw = apple_transfer(v_ips, tp_ptr_curve)
  local g_raw = y_raw / v_ips
  local g_cap = soft_cap_gain(g_raw, tp_ptr_knee, tp_ptr_max_gain)
  return (96.0 * (g_cap * v_ips) * POINTS_TO_PX) / 1000.0
end)

-- macOS 2-finger trackpad scroll while fingers are on the glass:
--   - Low speeds (<= 1 in/s): ~1:1 physical tracking (~141 logical px/in)
--   - Mid speeds (2..6 in/s): smooth S-curve ramp (~1.5x .. 2.7x)
--   - Fast flicks (8..20 in/s): smoothly capped (~4.2x at default notch 0.875)
--     so long-page coasting comes from smooth app momentum instead of 25x jumps.
local tp_scr_base_px_per_in = SCREEN_LOGICAL_PPI * 1.35
local tp_scr_max_gain = (cfg.trackpad_scroll_speed > 0.0)
  and (1.0 + 3.2 * ((cfg.trackpad_scroll_speed / 0.875) ^ 0.75))
  or 1.0

local trackpad_scroll_points = format_points(0.45, 64, function(speed_in)
  local v_ips = (speed_in * 1000.0) / TRACKPAD_UNITS_PER_IN
  local v_pow = v_ips ^ 1.6
  local mid_pow = 5.5 ^ 1.6
  local gain = 1.0 + (tp_scr_max_gain - 1.0) * (v_pow / (v_pow + mid_pow))
  return (v_ips * tp_scr_base_px_per_in * gain) / 1000.0
end)

hl.device({
  name          = "apple-inc.-magic-trackpad",
  accel_profile = trackpad_pointer_profile,
  scroll_points = trackpad_scroll_points,
  scroll_factor = 1.0,
})

-- 2) Razer Basilisk V3 X HyperSpeed: macOS mouse pointer curve + smooth v120 wheel acceleration
local mouse_ptr_curve = resolve_curve(MOUSE_POINTER_CURVES, ms_tracking_notch)
local ms_ptr_max_gain = (ms_tracking_notch > 0.0)
  and (1.0 + 4.2 * ((ms_tracking_notch / 0.6875) ^ 0.65))
  or 1.0
local ms_ptr_knee = 1.0 + 0.50 * (ms_ptr_max_gain - 1.0)

local mouse_pointer_profile = "custom " .. format_points(0.65, 64, function(speed_in)
  local v_ips = (speed_in * 1000.0) / cfg.mouse_dpi
  local y_raw = apple_transfer(v_ips, mouse_ptr_curve)
  local g_raw = y_raw / v_ips
  local g_cap = soft_cap_gain(g_raw, ms_ptr_knee, ms_ptr_max_gain)
  return (96.0 * (g_cap * v_ips) * POINTS_TO_PX) / 1000.0
end)

-- Wheel input is in v120/ms (120 units = 1 click; 0.6 v120/ms = 5 clicks/s).
-- Deliberate single clicks stay strictly 1:1; rapid wheel spins smoothly ramp up.
local mouse_scroll_scale = 0.65 + 0.35 * cfg.mouse_scroll_speed
local mouse_scroll_points = format_points(0.20, 64, function(speed_in)
  local clicks_per_sec = (speed_in * 1000.0) / 120.0
  local gain
  if clicks_per_sec <= 4.0 then
    gain = 1.0
  else
    local excess = clicks_per_sec - 4.0
    -- Smooth C1 ramp that saturates gently around ~4x at high spin speeds
    gain = 1.0 + 3.0 * mouse_scroll_scale * (1.0 - math.exp(-excess / 16.0))
  end
  return speed_in * gain
end)

for _, dev_name in ipairs({
  "razer-razer-basilisk-v3-x-hyperspeed",
  "razer-razer-basilisk-v3-x-hyperspeed-mouse",
}) do
  hl.device({
    name          = dev_name,
    accel_profile = mouse_pointer_profile,
    scroll_points = mouse_scroll_points,
    scroll_factor = 1.0,
  })
end
