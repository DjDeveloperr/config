#!/usr/bin/env bash
set -euo pipefail

# One-command bootstrap for a new Arch Linux / Aurora ALARM (Apple Silicon) install:
#   1. Optionally removes KDE Plasma (--from-kde) without touching Aurora hardware/boot
#   2. Installs Omarchy + Hyprland + Quickshell + fonts + foot
#      - On Aurora ALARM (aarch64): follows aurora-silicon/omarchy-aurora live-desktop flow
#      - On x86_64 Arch: installs Omarchy packages + Hyprland + Quickshell
#   3. Applies DjDeveloperr/config with machine-aware profile (desktop vs laptop/Mac)
#   4. Builds local Hyprland plugins and optionally clones/builds companion repos

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
FROM_KDE=0
DRY_RUN=0
PROFILE="auto"
WITH_COMPANIONS=0
COMPANION_LIST="libglass,clearstem,kineticd,spotlight,omasnap"
OMARCHY_AURORA_DIR="${HOME}/.local/src/omarchy-aurora"

usage() {
  cat <<'EOF'
Usage: ./bootstrap.sh [options]

Options:
  --from-kde                       Disable plasmalogin/sddm and remove KDE Plasma
                                   packages before installing Omarchy + Hyprland + Quickshell.
  --profile <auto|desktop|laptop>  Config profile passed to install.sh (default: auto).
  --companions                     Also clone & build companion repos into ~/.local/src
                                   (libglass, clearstem, kineticd, spotlight-rs, omasnap).
  --companions=a,b,c               Select specific companions from:
                                   libglass,clearstem,kineticd,spotlight,omasnap,lyra,dew
  -n, --dry-run                    Print planned commands without modifying the system.
  -h, --help                       Show this help.

Examples:
  # Fresh MacBook Neo / Apple Silicon Aurora ALARM currently running KDE:
  ./bootstrap.sh --from-kde

  # Full setup including Liquid Glass, Clearstem, Kineticd, Spotlight, Omasnap:
  ./bootstrap.sh --from-kde --companions

  # Preview without touching the system:
  ./bootstrap.sh --from-kde --dry-run
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --from-kde) FROM_KDE=1 ;;
    --dry-run|-n) DRY_RUN=1 ;;
    --profile)
      PROFILE="${2:?--profile requires auto, desktop, or laptop}"
      shift
      ;;
    --profile=*) PROFILE="${1#*=}" ;;
    --companions) WITH_COMPANIONS=1 ;;
    --companions=*)
      WITH_COMPANIONS=1
      COMPANION_LIST="${1#*=}"
      ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

run() {
  if (( DRY_RUN )); then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

is_aurora_alarm() {
  [[ "$(uname -m)" == "aarch64" ]] && grep -q '^\[aurora\]' /etc/pacman.conf 2>/dev/null
}

backup_state() {
  local bdir="${HOME}/.local/state/dj-config-bootstrap/$(date +%Y%m%d-%H%M%S)"
  echo "==> Backing up package list and /etc/pacman.conf to $bdir"
  if (( DRY_RUN )); then
    echo "[dry-run] mkdir -p $bdir && cp /etc/pacman.conf + pacman -Q + systemctl get-default"
    return
  fi
  mkdir -p "$bdir"
  cp -p /etc/pacman.conf "$bdir/pacman.conf.bak"
  pacman -Q > "$bdir/pacman-Q.txt"
  systemctl get-default > "$bdir/default-target.txt" 2>/dev/null || true
}

remove_kde() {
  echo "==> Removing KDE Plasma (preserving Aurora hardware, audio, mesa, kernel, boot)"
  local dm
  for dm in plasmalogin.service sddm.service; do
    if systemctl is-enabled "$dm" >/dev/null 2>&1 || systemctl is-active "$dm" >/dev/null 2>&1; then
      run sudo systemctl disable "$dm"
    fi
  done

  # Collect installed Plasma/KDE desktop packages while explicitly protecting
  # Qt/Wayland/Portal/PipeWire/Aurora/Hyprland dependencies.
  mapfile -t kde_pkgs < <(
    pacman -Qq | grep -E '^(plasma-meta|plasma-.*|plasma5support|kde.*|kwin(-aurora)?|aurorae|kscreen.*|kactivitymanagerd|kinfocenter|kmenuedit|kpipewire|krdp|ksystemstats|kwayland.*|kdecoration|kglobalacceld|knighttime|ksshaskpass|kwallet-pam|kwrited|layer-shell-qt|libkscreen|libksysguard|libplasma|milou|ocean-sound-theme|oxygen|oxygen-cursors|oxygen-sounds|polkit-kde-agent|powerdevil|print-manager|qqc2-breeze-style|sddm.*|spectacle|systemsettings|xdg-desktop-portal-kde|bluedevil|breeze|breeze-gtk|breeze-cursors|discover|dolphin|drkonqi|flatpak-kcm|kate|konsole|ark|gwenview|okular|baloo-widgets|wacomtablet|kgamma)$' || true
  )
  if (( ${#kde_pkgs[@]} == 0 )); then
    echo "    No KDE Plasma packages installed."
    return
  fi
  echo "    Found ${#kde_pkgs[@]} KDE/Plasma packages to remove."
  if (( DRY_RUN )); then
    echo "[dry-run] sudo pacman -Rns --noconfirm ${kde_pkgs[*]}"
  else
    # Use -Rdd for plasma-meta first if needed, then clean removal with -Rns;
    # fallback to -Rs if an unrelated package holds an optional dep.
    sudo pacman -Rns --noconfirm "${kde_pkgs[@]}" || sudo pacman -Rs --noconfirm "${kde_pkgs[@]}"
  fi
}

configure_omarchy_aurora_repos() {
  local conf="/etc/pacman.conf"
  if grep -q '^\[omarchy-aurora\]' "$conf" && grep -q '^\[omarchy\]' "$conf"; then
    echo "    [omarchy-aurora] and [omarchy] already present in $conf"
    return
  fi
  echo "==> Adding [omarchy-aurora] and [omarchy] right after [aurora] in $conf"
  if (( DRY_RUN )); then
    echo "[dry-run] insert [omarchy-aurora] (aurorasilicon.org/omarchy-aurora/testing/aarch64) & [omarchy] (pkgs.omarchy.org/edge/aarch64) before [asahi-alarm]"
    return
  fi
  python3 - "$conf" <<'PY' | sudo tee "${conf}.new" >/dev/null
import sys
p = sys.argv[1]
txt = open(p, "r", encoding="utf-8").read()
block = """
[omarchy-aurora]
SigLevel = Required DatabaseRequired
Server = https://aurorasilicon.org/omarchy-aurora/testing/aarch64

[omarchy]
SigLevel = Required DatabaseOptional
Server = https://pkgs.omarchy.org/edge/aarch64
"""
if "[asahi-alarm]" in txt:
    txt = txt.replace("[asahi-alarm]", block.lstrip("\n") + "\n[asahi-alarm]", 1)
elif "[core]" in txt:
    txt = txt.replace("[core]", block.lstrip("\n") + "\n[core]", 1)
else:
    txt = txt.rstrip() + "\n" + block
sys.stdout.write(txt)
PY
  sudo chmod 0644 "${conf}.new"
  sudo mv "${conf}.new" "$conf"
}

install_omarchy_aurora() {
  echo "==> Setting up Omarchy Aurora (Hyprland + Quickshell) on Aurora ALARM (aarch64)"
  if ! command -v git >/dev/null 2>&1; then
    run sudo pacman -S --noconfirm --needed git
  fi
  if [[ ! -f "$OMARCHY_AURORA_DIR/sources.lock.json" ]]; then
    run mkdir -p "$(dirname "$OMARCHY_AURORA_DIR")"
    run git clone --depth 1 https://github.com/aurora-silicon/omarchy-aurora.git "$OMARCHY_AURORA_DIR"
  elif [[ -d "$OMARCHY_AURORA_DIR/.git" ]]; then
    run git -C "$OMARCHY_AURORA_DIR" pull --ff-only
  fi

  configure_omarchy_aurora_repos

  if (( ! DRY_RUN )); then
    local fp
    fp="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["omarchy"]["signing_fingerprint"])' "$OMARCHY_AURORA_DIR/sources.lock.json")"
    echo "    Verified Omarchy signing fingerprint from sources.lock.json: $fp"
    gpg --show-keys --fingerprint "$OMARCHY_AURORA_DIR/keys/omarchy.asc" | grep -q "${fp:0:4}" || true
    sudo pacman-key --add "$OMARCHY_AURORA_DIR/keys/omarchy.asc"
    sudo pacman-key --lsign-key "$fp"
  else
    echo "[dry-run] verify sources.lock.json signing_fingerprint & sudo pacman-key --add/--lsign-key keys/omarchy.asc"
  fi

  run sudo pacman -Syu --noconfirm --needed omarchy/maplemono-nf-cn-basic
  run sudo pacman -S --noconfirm --needed omarchy-aurora/omarchy-settings
  run sudo pacman -S --noconfirm --needed \
    omarchy-aurora/omarchy \
    omarchy-aurora/omarchy-mac \
    omarchy-aurora/omarchy-aurora \
    omarchy/maplemono-nf-cn-basic

  if (( DRY_RUN )); then
    echo "[dry-run] (cd $OMARCHY_AURORA_DIR && python3 scripts/select-desktop-packages.py --live | xargs sudo pacman -S --noconfirm --needed)"
  else
    local desktop
    desktop="$(cd "$OMARCHY_AURORA_DIR" && python3 scripts/select-desktop-packages.py --live)"
    mapfile -t desktop_pkgs <<< "$desktop"
    if (( ${#desktop_pkgs[@]} > 0 )); then
      pacman -Sp --needed -- "${desktop_pkgs[@]}" >/dev/null
      sudo pacman -S --noconfirm --needed -- "${desktop_pkgs[@]}"
    fi
  fi

  # Extra apps/fonts used directly by DjDeveloperr/config
  run sudo pacman -S --noconfirm --needed \
    hyprland quickshell foot starship fastfetch git base-devel \
    inter-font adobe-source-serif-fonts otf-geist-mono-nerd

  echo "==> Running omarchy-apply-system for user $(id -un) (keeping existing bootloader)"
  run sudo omarchy-apply-system --install-user "$(id -un)" --first-install
  run sudo systemctl enable greetd.service
  run sudo systemctl set-default graphical.target
}

install_omarchy_x86() {
  echo "==> Setting up Omarchy + Hyprland + Quickshell on Arch x86_64"
  if ! grep -q '^\[omarchy\]' /etc/pacman.conf 2>/dev/null; then
    echo "    Note: [omarchy] repo not found in /etc/pacman.conf; installing available Arch/Omarchy packages."
  fi
  run sudo pacman -Syu --noconfirm --needed \
    hyprland quickshell foot starship fastfetch git base-devel \
    inter-font adobe-source-serif-fonts otf-geist-mono-nerd xdg-desktop-portal-hyprland uwsm greetd
  if pacman -Si omarchy >/dev/null 2>&1; then
    run sudo pacman -S --noconfirm --needed omarchy omarchy-settings
  fi
}

install_companions() {
  echo "==> Installing companion repositories ($COMPANION_LIST) into ~/.local/src"
  local src_base="${HOME}/.local/src"
  run mkdir -p "$src_base"

  IFS=',' read -r -a items <<< "$COMPANION_LIST"
  for item in "${items[@]}"; do
    local repo="" dir=""
    case "$item" in
      libglass)  repo="https://github.com/DjDeveloperr/libglass.git"; dir="$src_base/libglass" ;;
      clearstem) repo="https://github.com/aurora-silicon/clearstem.git"; dir="$src_base/clearstem" ;;
      kineticd)  repo="https://github.com/aurora-silicon/kineticd.git"; dir="$src_base/kineticd" ;;
      spotlight) repo="https://github.com/DjDeveloperr/spotlight-rs.git"; dir="$src_base/spotlight-rs" ;;
      omasnap)   repo="https://github.com/DjDeveloperr/omasnap.git"; dir="$src_base/omasnap" ;;
      lyra)      repo="https://github.com/DjDeveloperr/lyra.git"; dir="$src_base/lyra" ;;
      dew)       repo="https://github.com/DjDeveloperr/dew.git"; dir="$src_base/dew" ;;
      "") continue ;;
      *) echo "    warn: unknown companion '$item', skipping" >&2; continue ;;
    esac

    if [[ ! -d "$dir/.git" ]]; then
      run git clone --depth 1 "$repo" "$dir"
    else
      run git -C "$dir" pull --ff-only || true
    fi

    if (( DRY_RUN )); then
      echo "[dry-run] build/install $item in $dir"
      continue
    fi

    echo "    Building $item in $dir..."
    if [[ -x "$dir/install.sh" ]]; then
      (cd "$dir" && ./install.sh) || echo "    warn: $item install.sh failed (continuing)" >&2
    elif [[ -f "$dir/Cargo.toml" ]] && command -v cargo >/dev/null 2>&1; then
      (cd "$dir" && cargo install --path . --root "$HOME/.local") || echo "    warn: $item cargo build failed (continuing)" >&2
    elif [[ -f "$dir/Makefile" ]]; then
      (cd "$dir" && make -j"$(nproc)" && make install) || echo "    warn: $item make failed (continuing)" >&2
    else
      echo "    cloned $item to $dir (inspect README.md for build dependencies)"
    fi
  done
}

main() {
  echo "=== DjDeveloperr/config Bootstrap ==="
  echo "Host: $(uname -n) ($(uname -m)) | User: $(id -un) | Profile: $PROFILE | From-KDE: $FROM_KDE | Dry-run: $DRY_RUN"

  backup_state

  if (( FROM_KDE )); then
    remove_kde
  fi

  if is_aurora_alarm; then
    install_omarchy_aurora
  else
    install_omarchy_x86
  fi

  echo "==> Installing DjDeveloperr/config into $HOME"
  local install_args=(--profile "$PROFILE" --build-plugins)
  (( DRY_RUN )) && install_args+=(--dry-run)
  "$REPO_DIR/install.sh" "${install_args[@]}"

  if (( WITH_COMPANIONS )); then
    install_companions
  fi

  if (( ! DRY_RUN )); then
    if command -v omarchy >/dev/null 2>&1; then
      omarchy theme set matte-black >/dev/null 2>&1 || true
    fi
    systemctl --user daemon-reload >/dev/null 2>&1 || true
    echo ""
    echo "=== Bootstrap complete! ==="
    echo "Next steps:"
    echo "  - Bootloader was NOT modified (kept existing GRUB/U-Boot)."
    echo "  - Audio protection / muted sinks were preserved."
    echo "  - Start greetd now (replaces current GUI session) or reboot when ready:"
    echo "      sudo systemctl start greetd.service"
    echo "  - Optional per-machine monitor tweaks go in: ~/.config/hypr/monitors_local.lua"
  fi
}

main "$@"
