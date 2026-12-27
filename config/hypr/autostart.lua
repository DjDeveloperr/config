-- Extra autostart processes.
-- o.launch_on_start("my-service")

local home = os.getenv("HOME") or "/home/dj"

-- Unified real-time 240 Hz compositor-native Liquid Glass engine (libglass)
-- Powers Spotlight, Orion sidebar, foot, Lyra, Omarchy OSD, and any libglass SHM client.
local libglass = home .. "/.local/lib/libglass/libglass_hypr.so"
local f = io.open(libglass, "r")
if f then
  f:close()
  hl.plugin.load(libglass)
end

-- Clip scrolling-layout workspaces to their viewport bounds during workspace swipes
-- so off-screen tape windows stay clipped like discrete workspaces.
local ws_clip = home .. "/.local/lib/hypr-workspace-clip/hypr_workspace_clip.so"
local f_ws = io.open(ws_clip, "r")
if f_ws then
  f_ws:close()
  hl.plugin.load(ws_clip)
end
