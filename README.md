# config

Personal **Omarchy / Hyprland** desktop configuration — tuned for a 4K 240 Hz QD-OLED display, macOS-inspired ergonomics, and compositor-native 240 Hz Liquid Glass.

## Companion Projects

The custom compositor engines, font stack, and native apps referenced by these configs live in their own repositories:

- **[hyprland-enhancements](https://github.com/DjDeveloperr/hyprland-enhancements)** — Aquamarine & Hyprland patches for Retina-style 2× supersampled fractional scaling (hardware KMS plane scaler + 2-pass GPU shader) and macOS-style trackpad gesture physics.
- **[libglass](https://github.com/DjDeveloperr/libglass)** — Real-time 240 Hz Liquid Glass compositor plugin for Hyprland (`libglass_hypr.so`), SHM SDK, and wgpu toolkit (powers Quickshell surfaces, `foot`, Spotlight, Dew, Lyra, and OSD).
- **[clearstem](https://github.com/aurora-silicon/clearstem)** — Compositor-agnostic macOS CoreText-style text rendering (`freetype2-macos`, `cairo-macos`, `gtk4-clearstem`).
- **[kineticd](https://github.com/aurora-silicon/kineticd)** — Clean-room Rust daemon implementing smooth sigmoid pointer & scroll input physics.
- **[spotlight-rs](https://github.com/DjDeveloperr/spotlight-rs)** — Native Wayland GPU Spotlight launcher (`Cmd+Space`).
- **[dew](https://github.com/DjDeveloperr/dew)** — Liquid Glass WebKit browser with native iCloud Keychain & Passkeys.
- **[lyra](https://github.com/DjDeveloperr/lyra)** — Native Rust Apple Music client (Hi-Res Lossless) + Spotlight provider.
- **[iCloud-Keychain-for-Linux](https://github.com/DjDeveloperr/iCloud-Keychain-for-Linux)** — Apple Passwords integration for Linux.
- **[omasnap](https://github.com/DjDeveloperr/omasnap)** — Native Wayland screenshot and annotation editor.
- **[omarchy](https://github.com/DjDeveloperr/omarchy)** — Base desktop distribution fork.

## What's Tracked

- `config/hypr/` — Omarchy Hyprland Lua configuration:
  - Scrolling layout + macOS spring physics (`looknfeel.lua`)
  - Exact Apple `IOHIDParametricAcceleration` curves for Magic Trackpad 2 and Razer Basilisk (`macos-input.lua`)
  - Mac-style `Cmd` clipboard/navigation shortcuts and 3/4-finger touchpad gestures (`bindings.lua`, `input.lua`)
  - 4K 240 Hz 10-bit SDR + auto-HDR display setup (`monitors.lua`)
  - Plugin autoload for `libglass_hypr.so` and `hypr_workspace_clip.so` (`autostart.lua`)
- `config/omarchy/` — Monochrome silver/white Matte Black theme (`themes/matte-black/`), Liquid Glass specular borders (`shell.toml`), bar layout (`shell.json`), menu extensions, and custom Quickshell plugins (`dj.osd`, `dj.pods`, `io.github.djdeveloperr.system-stats`).
- `config/quickshell/omarchy-blackout/` & `local/bin/omarchy-black-overlay` — Instant-wake OLED blackout overlay (`Cmd+Shift+O` and 5-minute idle sleep) using an overlay surface + compositor screen shader + case lighting sync, with media/fullscreen playback detection so active movies/games aren't interrupted.
- `config/fontconfig/`, `config/environment.d/`, `config/gtk-{3.0,4.0}/` — Hintless grayscale AA (`Inter` / `Source Serif 4` / `GeistMono Nerd Font`) paired with Clearstem.
- `config/foot/foot.ini` — Transparent `foot` config backed by `libglass`.
- `config/pipewire/filter-chain.conf.d/` — Convolver FIR profile matching Sony WH-1000XM5 (3.5 mm analog) to an AirPods Max target curve.
- `config/systemd/user/` — Public-safe desktop user units (`display-idle`, `display-idle-now`, `pc-case-lighting`, `spotlight`).
- `local/src/hypr-workspace-clip/` — Custom Hyprland C++23 plugin that clips scrolling-layout workspace tape windows to their sliding viewport during workspace swipes.
- `home/` — Base `.bashrc` and `.bash_profile` (local-only private aliases live outside this repo).

## Usage

### Pull live edits into this repo

`sync.sh` uses a strict allowlist (and runs a secret-pattern check) so sensitive files in `$HOME` or `~/.config` are never copied:

```bash
./sync.sh
git diff
```

### Fresh machine one-command setup (Arch / Aurora ALARM Apple Silicon)

`bootstrap.sh` handles full desktop provisioning on new installs (including switching an Aurora ALARM Mac from KDE Plasma to Omarchy + Hyprland + Quickshell, verifying the Omarchy signing key against `omarchy-aurora/sources.lock.json`, keeping your existing bootloader, and applying the laptop/Mac profile automatically):

```bash
git clone https://github.com/DjDeveloperr/config.git ~/config
cd ~/config

# Preview first
./bootstrap.sh --from-kde --dry-run

# Remove KDE + install Omarchy / Hyprland / Quickshell + apply config
./bootstrap.sh --from-kde

# Optional: also clone & build companion repos (libglass, clearstem, kineticd, spotlight-rs, omasnap)
./bootstrap.sh --from-kde --companions
```

### Install configs only onto an existing Omarchy machine

```bash
./install.sh --dry-run
./install.sh                    # auto-detects desktop vs laptop/Mac profile
./install.sh --build-plugins    # also builds local/src/hypr-workspace-clip
```

Existing target files are backed up with a `.bak.<timestamp>` suffix before being replaced. Per-machine display overrides can be placed in untracked `~/.config/hypr/monitors_local.lua`.
