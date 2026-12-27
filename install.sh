#!/usr/bin/env bash
set -euo pipefail

# Installs tracked configs from this repository into $HOME.
# Copies files (rather than symlinking) so Qt FileView and Hyprland inotify
# watchers stay reliable, backing up any overwritten file first.

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
PROFILE="auto"
BUILD_PLUGINS=0

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --profile <auto|desktop|laptop>  Machine profile (default: auto).
                                   'laptop' skips PC-only hardware units/EQ
                                   (openrgb case lighting, OLED idle sleep,
                                   Sony XM5 3.5mm PC convolver).
  --build-plugins                  Build local Hyprland plugins (hypr-workspace-clip)
                                   if Hyprland headers are installed.
  -n, --dry-run                    Print what would be installed without writing.
  -h, --help                       Show this help.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run|-n) DRY_RUN=1 ;;
    --profile)
      PROFILE="${2:?--profile requires auto, desktop, or laptop}"
      shift
      ;;
    --profile=*) PROFILE="${1#*=}" ;;
    --build-plugins) BUILD_PLUGINS=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

detect_profile() {
  # Apple Silicon DT or laptop chassis / battery -> laptop profile
  if [[ -r /proc/device-tree/compatible ]] && tr '\0' '\n' < /proc/device-tree/compatible | grep -qi '^apple,'; then
    echo "laptop"
    return
  fi
  if compgen -G "/sys/class/power_supply/BAT*" >/dev/null 2>&1 || compgen -G "/sys/class/power_supply/macsmc-battery*" >/dev/null 2>&1; then
    echo "laptop"
    return
  fi
  if [[ -r /sys/class/dmi/id/chassis_type ]]; then
    case "$(cat /sys/class/dmi/id/chassis_type 2>/dev/null || true)" in
      8|9|10|11|14|30|31|32) echo "laptop"; return ;;
    esac
  fi
  echo "desktop"
}

if [[ "$PROFILE" == "auto" ]]; then
  PROFILE="$(detect_profile)"
fi
case "$PROFILE" in
  desktop|laptop) ;;
  *) echo "Invalid profile: $PROFILE (expected auto, desktop, or laptop)" >&2; exit 2 ;;
esac

echo "Profile: $PROFILE"

# Files that only belong on the primary desktop PC (B850M OpenRGB, OLED idle
# sleep, Sony WH-1000XM5 3.5mm PC PipeWire convolver).
is_desktop_only() {
  local rel="$1"
  case "$rel" in
    systemd/user/pc-case-lighting.service|\
    systemd/user/display-idle.service|\
    systemd/user/display-idle.service.d/lighting.conf|\
    systemd/user/display-idle-now.service|\
    libexec/pc-display-idle-lights|\
    pipewire/filter-chain.conf.d/airpods-eq.conf|\
    pipewire/filter-chain.conf.d/airpods-max-xm5-48000.wav)
      return 0
      ;;
  esac
  return 1
}

STAMP="$(date +%s)"

install_tree() {
  local src_root="$1"
  local dst_root="$2"
  [[ -d "$src_root" ]] || return 0

  while IFS= read -r -d '' file; do
    local rel="${file#"$src_root/"}"
    if [[ "$PROFILE" == "laptop" ]] && is_desktop_only "$rel"; then
      if (( DRY_RUN )); then
        echo "[dry-run][skip:$PROFILE] $rel"
      fi
      continue
    fi

    local dst="$dst_root/$rel"

    if [[ -f "$dst" ]] && cmp -s "$file" "$dst"; then
      continue
    fi

    if (( DRY_RUN )); then
      echo "[dry-run] $file -> $dst"
      continue
    fi

    mkdir -p "$(dirname "$dst")"
    if [[ -f "$dst" ]]; then
      cp -p "$dst" "$dst.bak.$STAMP"
    fi
    cp -p "$file" "$dst"
    echo "installed: $dst"
  done < <(find "$src_root" -type f -print0 | sort -z)
}

install_tree "$REPO_DIR/config" "$HOME/.config"
install_tree "$REPO_DIR/local" "$HOME/.local"
install_tree "$REPO_DIR/home" "$HOME"

if (( BUILD_PLUGINS )); then
  plugin_dir="$HOME/.local/src/hypr-workspace-clip"
  if [[ -f "$plugin_dir/Makefile" ]]; then
    if (( DRY_RUN )); then
      echo "[dry-run] make -C $plugin_dir install"
    elif command -v pkg-config >/dev/null 2>&1 && pkg-config --exists hyprland 2>/dev/null; then
      echo "Building hypr-workspace-clip plugin..."
      make -C "$plugin_dir" clean all install || echo "warn: hypr-workspace-clip build skipped/failed (check hyprland headers)" >&2
    else
      echo "skip: hypr-workspace-clip (pkg-config hyprland not found)"
    fi
  fi
fi

if (( ! DRY_RUN )); then
  if command -v fc-cache >/dev/null 2>&1; then
    fc-cache -f >/dev/null 2>&1 || true
  fi
  echo "Done ($PROFILE). Reload Hyprland / systemd user daemon as needed."
fi
