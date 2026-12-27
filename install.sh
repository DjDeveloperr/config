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

apply_laptop_overrides() {
  local shell_json="$HOME/.config/omarchy/shell.json"
  local looknfeel_lua="$HOME/.config/hypr/looknfeel.lua"
  local input_lua="$HOME/.config/hypr/input.lua"

  if (( DRY_RUN )); then
    echo "[dry-run][laptop] move omarchy.clock + centerEnd to bar.layout.left in $shell_json"
    echo "[dry-run][laptop] set column_width = 0.85, gaps_workspaces = 24 in $looknfeel_lua"
    echo "[dry-run][laptop] set workspace_swipe_distance = 340, scroll_move scale = 1.2 in $input_lua"
    return
  fi

  if [[ -f "$shell_json" ]]; then
    python3 - "$shell_json" <<'PY'
import json, sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)

layout = data.setdefault("bar", {}).setdefault("layout", {})
left = layout.setdefault("left", [])
center = layout.setdefault("center", [])
center_end = layout.setdefault("centerEnd", [])

left_ids = {item.get("id") for item in left if isinstance(item, dict)}

new_center = []
moved = []
for item in center:
    if isinstance(item, dict) and item.get("id") == "omarchy.clock":
        if item.get("id") not in left_ids:
            moved.append(item)
            left_ids.add(item.get("id"))
    else:
        new_center.append(item)

for item in center_end:
    item_id = item.get("id") if isinstance(item, dict) else None
    if item_id is None or item_id not in left_ids:
        moved.append(item)
        if item_id is not None:
            left_ids.add(item_id)

layout["center"] = new_center
layout["centerEnd"] = []
layout["left"] = left + moved

with open(path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
    f.write("\n")
PY
    echo "applied laptop override: $shell_json"
  fi

  if [[ -f "$looknfeel_lua" ]]; then
    python3 - "$looknfeel_lua" <<'PY'
import re, sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    text = f.read()

text = re.sub(r'(\bgaps_workspaces\s*=\s*)[0-9.]+', r'\g<1>24', text)
text = re.sub(r'(\bcolumn_width\s*=\s*)[0-9.]+', r'\g<1>0.85', text)

with open(path, "w", encoding="utf-8") as f:
    f.write(text)
PY
    echo "applied laptop override: $looknfeel_lua"
  fi

  if [[ -f "$input_lua" ]]; then
    python3 - "$input_lua" <<'PY'
import re, sys

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    text = f.read()

text = re.sub(r'(\bworkspace_swipe_distance\s*=\s*)[0-9.]+', r'\g<1>340', text)
text = re.sub(r'(action\s*=\s*"scroll_move"\s*,\s*scale\s*=\s*)[0-9.]+', r'\g<1>1.2', text)

with open(path, "w", encoding="utf-8") as f:
    f.write(text)
PY
    echo "applied laptop override: $input_lua"
  fi
}

install_tree "$REPO_DIR/config" "$HOME/.config"
install_tree "$REPO_DIR/local" "$HOME/.local"
install_tree "$REPO_DIR/home" "$HOME"

if [[ "$PROFILE" == "laptop" ]]; then
  apply_laptop_overrides
fi

if (( BUILD_PLUGINS )); then
  plugin_dir="$HOME/.local/src/hypr-workspace-clip"
  if [[ -f "$plugin_dir/Makefile" ]]; then
    if [[ "$(uname -m)" != "x86_64" ]]; then
      echo "skip: hypr-workspace-clip (Hyprland CFunctionHook requires x86_64; host is $(uname -m))"
    elif (( DRY_RUN )); then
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
