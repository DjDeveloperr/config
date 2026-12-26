#!/usr/bin/env bash
set -euo pipefail

# Explicit allowlist sync: copies only curated, public-safe desktop configs
# from $HOME into this repository. Sensitive directories (gh, credstores,
# browsers, private aliases, tokens, keys) are never touched.

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

FILES=(
  # Hyprland (Omarchy Lua config)
  ".config/hypr/autostart.lua|config/hypr/autostart.lua"
  ".config/hypr/bindings.lua|config/hypr/bindings.lua"
  ".config/hypr/hyprland.lua|config/hypr/hyprland.lua"
  ".config/hypr/hyprsunset.conf|config/hypr/hyprsunset.conf"
  ".config/hypr/input.lua|config/hypr/input.lua"
  ".config/hypr/looknfeel.lua|config/hypr/looknfeel.lua"
  ".config/hypr/macos-input.lua|config/hypr/macos-input.lua"
  ".config/hypr/monitors.lua|config/hypr/monitors.lua"
  ".config/hypr/xdph.conf|config/hypr/xdph.conf"

  # Omarchy shell, theme, menu extensions, hooks
  ".config/omarchy/shell.toml|config/omarchy/shell.toml"
  ".config/omarchy/shell.json|config/omarchy/shell.json"
  ".config/omarchy/themes/matte-black/colors.toml|config/omarchy/themes/matte-black/colors.toml"
  ".config/omarchy/themes/matte-black/icons.theme|config/omarchy/themes/matte-black/icons.theme"
  ".config/omarchy/extensions/omarchy-menu.jsonc|config/omarchy/extensions/omarchy-menu.jsonc"
  ".config/omarchy/hooks/theme-set.d/10-owe-sync|config/omarchy/hooks/theme-set.d/10-owe-sync"

  # Quickshell OLED blackout overlay
  ".config/quickshell/omarchy-blackout/shell.qml|config/quickshell/omarchy-blackout/shell.qml"
  ".config/quickshell/omarchy-blackout/blackout.frag|config/quickshell/omarchy-blackout/blackout.frag"

  # Terminal, fonts, Clearstem env, GTK, Fastfetch, Starship
  ".config/foot/foot.ini|config/foot/foot.ini"
  ".config/fontconfig/fonts.conf|config/fontconfig/fonts.conf"
  ".config/fontconfig/conf.d/60-macos-fonts.conf|config/fontconfig/conf.d/60-macos-fonts.conf"
  ".config/environment.d/10-clearstem.conf|config/environment.d/10-clearstem.conf"
  ".config/environment.d/60-pods-path.conf|config/environment.d/60-pods-path.conf"
  ".config/gtk-3.0/settings.ini|config/gtk-3.0/settings.ini"
  ".config/gtk-4.0/settings.ini|config/gtk-4.0/settings.ini"
  ".config/fastfetch/config.jsonc|config/fastfetch/config.jsonc"
  ".config/starship.toml|config/starship.toml"

  # PipeWire AirPods Max FIR EQ for Sony WH-1000XM5
  ".config/pipewire/filter-chain.conf.d/airpods-eq.conf|config/pipewire/filter-chain.conf.d/airpods-eq.conf"
  ".config/pipewire/filter-chain.conf.d/airpods-max-xm5-48000.wav|config/pipewire/filter-chain.conf.d/airpods-max-xm5-48000.wav"

  # Spotlight providers
  ".config/spotlight/providers/apple-music.toml|config/spotlight/providers/apple-music.toml"

  # Desktop systemd user units (public-safe only)
  ".config/systemd/user/display-idle.service|config/systemd/user/display-idle.service"
  ".config/systemd/user/display-idle.service.d/lighting.conf|config/systemd/user/display-idle.service.d/lighting.conf"
  ".config/systemd/user/display-idle-now.service|config/systemd/user/display-idle-now.service"
  ".config/systemd/user/pc-case-lighting.service|config/systemd/user/pc-case-lighting.service"
  ".config/systemd/user/spotlight.service|config/systemd/user/spotlight.service"

  # Custom helper scripts
  ".local/bin/omarchy-black-overlay|local/bin/omarchy-black-overlay"
  ".local/bin/omarchy-toggle-layout|local/bin/omarchy-toggle-layout"
  ".local/bin/omarchy-menu-keybindings-mac|local/bin/omarchy-menu-keybindings-mac"
  ".local/libexec/pc-display-idle-lights|local/libexec/pc-display-idle-lights"

  # Custom Hyprland scrolling-workspace viewport clipper plugin source
  ".local/src/hypr-workspace-clip/hypr_workspace_clip.cpp|local/src/hypr-workspace-clip/hypr_workspace_clip.cpp"
  ".local/src/hypr-workspace-clip/Makefile|local/src/hypr-workspace-clip/Makefile"

  # Base shell rc (intentionally excludes private portable-settings.sh)
  ".bashrc|home/.bashrc"
  ".bash_profile|home/.bash_profile"
)

DIRS=(
  ".config/omarchy/plugins/dj.osd|config/omarchy/plugins/dj.osd"
  ".config/omarchy/plugins/dj.pods|config/omarchy/plugins/dj.pods"
  ".config/omarchy/plugins/io.github.djdeveloperr.system-stats|config/omarchy/plugins/io.github.djdeveloperr.system-stats"
)

copy_file() {
  local src="$HOME/$1"
  local dst="$REPO_DIR/$2"
  if [[ ! -f "$src" ]]; then
    echo "skip (missing): $1" >&2
    return 0
  fi
  mkdir -p "$(dirname "$dst")"
  cp -p "$src" "$dst"
}

sync_dir() {
  local src="$HOME/$1"
  local dst="$REPO_DIR/$2"
  if [[ ! -d "$src" ]]; then
    echo "skip (missing dir): $1" >&2
    return 0
  fi
  mkdir -p "$dst"
  rsync -a --delete \
    --exclude='*.bak' \
    --exclude='*.bak.*' \
    --exclude='*.so' \
    --exclude='*.o' \
    --exclude='__pycache__/' \
    "$src/" "$dst/"
}

for entry in "${FILES[@]}"; do
  src="${entry%%|*}"
  dst="${entry##*|}"
  copy_file "$src" "$dst"
done

for entry in "${DIRS[@]}"; do
  src="${entry%%|*}"
  dst="${entry##*|}"
  sync_dir "$src" "$dst"
done

# Sanity check for common secret patterns before committing.
if grep -rnI -E '(gh[pou]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{20,}|AIza[0-9A-Za-z\-_]{35}|BEGIN (RSA |EC |OPENSSH |PGP )?PRIVATE KEY)' \
  "$REPO_DIR/config" "$REPO_DIR/local" "$REPO_DIR/home" 2>/dev/null; then
  echo "ERROR: Potential secret detected! Review before committing." >&2
  exit 1
fi

echo "Synced allowlisted configs into $REPO_DIR"
git -C "$REPO_DIR" status -s
