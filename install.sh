#!/usr/bin/env bash
set -euo pipefail

# Installs tracked configs from this repository into $HOME.
# Copies files (rather than symlinking) so Qt FileView and Hyprland inotify
# watchers stay reliable, backing up any overwritten file first.

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
if [[ "${1:-}" == "--dry-run" || "${1:-}" == "-n" ]]; then
  DRY_RUN=1
fi

STAMP="$(date +%s)"

install_tree() {
  local src_root="$1"
  local dst_root="$2"
  [[ -d "$src_root" ]] || return 0

  while IFS= read -r -d '' file; do
    local rel="${file#"$src_root/"}"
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

if (( ! DRY_RUN )); then
  echo "Done. Reload Hyprland / systemd user daemon as needed."
fi
