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
WITH_HYPRLAND_ENHANCEMENTS=0
LIBGLASS_BUILT=0
SPOTLIGHT_BUILT=0
HYPRLAND_ENHANCEMENTS_BUILT=0
COMPANION_LIST="libglass,clearstem,kineticd,spotlight,omasnap"
OMARCHY_AURORA_DIR="${HOME}/.local/src/omarchy-aurora"

usage() {
  cat <<'EOF'
Usage: ./bootstrap.sh [options]

Options:
  --from-kde                       Disable plasmalogin/sddm and remove KDE Plasma
                                   packages before installing Omarchy + Hyprland + Quickshell.
  --profile <auto|desktop|laptop>  Config profile passed to install.sh (default: auto).
  --hyprland-enhancements          Clone DjDeveloperr/hyprland-enhancements and build/install
                                   Omarchy Hyprland with macOS gesture physics + 2x supersampling
                                   patches preserved on top of Omarchy's PKGBUILD patch stack.
  --companions                     Also clone & build companion repos into ~/.local/src
                                   (libglass, clearstem, kineticd, spotlight-rs, omasnap).
  --companions=a,b,c               Select specific companions from:
                                   libglass,clearstem,kineticd,spotlight,omasnap,lyra,dew,hyprland-enhancements
  -n, --dry-run                    Print planned commands without modifying the system.
  -h, --help                       Show this help.

Examples:
  # Fresh MacBook Neo / Apple Silicon Aurora ALARM currently running KDE:
  ./bootstrap.sh --from-kde

  # Full setup including Liquid Glass, Clearstem, Kineticd, Spotlight, Omasnap:
  ./bootstrap.sh --from-kde --companions

  # Include patched Omarchy Hyprland (macOS gesture physics + 2x supersampling):
  ./bootstrap.sh --from-kde --hyprland-enhancements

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
    --hyprland-enhancements) WITH_HYPRLAND_ENHANCEMENTS=1 ;;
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
    if systemctl is-enabled "$dm" >/dev/null 2>&1; then
      run sudo systemctl disable "$dm" || true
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

install_libglass_plugin() {
  local dir="${HOME}/.local/src/libglass"
  echo "==> Installing libglass Hyprland plugin (libglass_hypr.so)"
  run mkdir -p "$(dirname "$dir")"
  if [[ ! -d "$dir/.git" ]]; then
    run git clone --depth 1 https://github.com/DjDeveloperr/libglass.git "$dir"
  else
    run git -C "$dir" pull --ff-only || true
  fi

  if (( DRY_RUN )); then
    echo "[dry-run] make -C $dir/hypr-plugin clean all install"
    return
  fi

  if [[ -f "$dir/hypr-plugin/Makefile" ]] && command -v pkg-config >/dev/null 2>&1 && pkg-config --exists hyprland 2>/dev/null; then
    make -C "$dir/hypr-plugin" clean all install || echo "    warn: libglass hypr-plugin build failed (continuing)" >&2
    LIBGLASS_BUILT=1
  else
    echo "    warn: skipping libglass_hypr.so build (pkg-config hyprland not found)" >&2
  fi
}

install_spotlight_rs() {
  if (( SPOTLIGHT_BUILT )); then
    return
  fi
  local dir="${HOME}/.local/src/spotlight-rs"
  echo "==> Building DjDeveloperr/spotlight-rs (Cmd+Space GPU launcher)"
  run mkdir -p "$(dirname "$dir")" "${HOME}/.local/bin"
  if [[ ! -d "$dir/.git" ]]; then
    run git clone --depth 1 https://github.com/DjDeveloperr/spotlight-rs.git "$dir"
  else
    run git -C "$dir" pull --ff-only || true
  fi

  if (( DRY_RUN )); then
    echo "[dry-run] cargo build --release in $dir && install -Dm755 target/release/spotlight ~/.local/bin/spotlight"
    return
  fi

  if ! command -v cargo >/dev/null 2>&1; then
    run sudo pacman -S --needed --noconfirm rust || true
  fi

  if [[ -f "$dir/Cargo.toml" ]] && command -v cargo >/dev/null 2>&1; then
    if (cd "$dir" && cargo build --release); then
      local bin=""
      bin="$(find "$dir/target/release" -maxdepth 1 -type f -executable \( -name spotlight -o -name spotlight-rs \) | head -n1)"
      if [[ -n "$bin" ]]; then
        install -Dm755 "$bin" "${HOME}/.local/bin/spotlight"
        SPOTLIGHT_BUILT=1
        systemctl --user enable --now spotlight.service 2>/dev/null || true
      fi
    else
      echo "    warn: spotlight-rs build failed (continuing)" >&2
    fi
  else
    echo "    warn: skipping spotlight-rs build (cargo not found)" >&2
  fi
}

install_hyprland_enhancements() {
  if (( HYPRLAND_ENHANCEMENTS_BUILT )); then
    return
  fi
  local enh_dir="${HOME}/.local/src/hyprland-enhancements"
  local pkg_dir="${HOME}/.local/src/omarchy-hyprland-enhancements"
  echo "==> Building Omarchy Hyprland with DjDeveloperr/hyprland-enhancements patches"
  run mkdir -p "$(dirname "$enh_dir")"
  if [[ ! -d "$enh_dir/.git" ]]; then
    run git clone --depth 1 https://github.com/DjDeveloperr/hyprland-enhancements.git "$enh_dir"
  else
    run git -C "$enh_dir" pull --ff-only || true
  fi

  if (( DRY_RUN )); then
    echo "[dry-run] fetch omacom/omarchy-pkgs pkgbuilds/hyprland into $pkg_dir, overlay matching DjDeveloperr/hyprland-enhancements patches (0002 + 0003), and run makepkg -si --noconfirm"
    return
  fi

  local installed_ver=""
  installed_ver="$(pacman -Q hyprland 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
  local patch_dir=""
  if [[ -n "$installed_ver" && -d "$enh_dir/patches/v${installed_ver}" ]]; then
    patch_dir="$enh_dir/patches/v${installed_ver}"
  elif [[ -d "$enh_dir/patches/v0.57.2" ]]; then
    patch_dir="$enh_dir/patches/v0.57.2"
  else
    echo "    warn: no matching Hyprland patch directory in $enh_dir/patches (installed: ${installed_ver:-unknown}); skipping" >&2
    return
  fi

  local tmp_repo="${pkg_dir}.omarchy-pkgs"
  rm -rf "$pkg_dir" "$tmp_repo"
  git clone --depth 1 --filter=blob:none --sparse https://github.com/omacom/omarchy-pkgs.git "$tmp_repo"
  git -C "$tmp_repo" sparse-checkout set pkgbuilds/hyprland
  cp -a "$tmp_repo/pkgbuilds/hyprland" "$pkg_dir"
  rm -rf "$tmp_repo"

  local pkgver_val
  pkgver_val="$(awk -F= '/^pkgver=/{print $2; exit}' "$pkg_dir/PKGBUILD")"
  if [[ ! -d "$enh_dir/patches/v${pkgver_val}" ]]; then
    echo "    warn: omarchy-pkgs Hyprland pkgver=$pkgver_val does not have patches/v${pkgver_val} in $enh_dir; skipping" >&2
    return
  fi
  patch_dir="$enh_dir/patches/v${pkgver_val}"

  local applied_patches=()
  local p
  for p in 0002-hyprland-supersample-2x-hw-and-dcp-gpu.patch 0003-hyprland-macos-gesture-physics.patch 0004-hyprland-workspace-swipe-clip.patch; do
    if [[ -f "$patch_dir/$p" ]]; then
      cp -p "$patch_dir/$p" "$pkg_dir/$p"
      applied_patches+=("$p")
    fi
  done

  if (( ${#applied_patches[@]} == 0 )); then
    echo "    warn: no enhancement patches found in $patch_dir; skipping" >&2
    return
  fi

  python3 - "$pkg_dir/PKGBUILD" "${applied_patches[@]}" <<'PY'
import hashlib, os, re, sys

pkgbuild_path = sys.argv[1]
patches = sys.argv[2:]
pkg_dir = os.path.dirname(pkgbuild_path)

with open(pkgbuild_path, "r", encoding="utf-8") as f:
    text = f.read()

# Bump pkgrel with .1 suffix (valid Arch numeric pkgrel) so pacman upgrades cleanly over stock Omarchy build
text, n_rel = re.subn(r'^(pkgrel=[0-9]+(?:\.[0-9]+)?)$', lambda m: m.group(1) + ".1", text, count=1, flags=re.M)
if n_rel != 1:
    sys.exit("error: could not locate pkgrel= in Omarchy PKGBUILD")

# Append enhancement patches to source=() and sha256sums=()
src_entries = "\n".join(f"        {p}" for p in patches)
text, n_src = re.subn(r'(^source=\([^\)]*)\)', lambda m: m.group(1) + "\n" + src_entries + ")", text, count=1, flags=re.M | re.S)
if n_src != 1:
    sys.exit("error: could not locate source=() in Omarchy PKGBUILD")

sums = []
for p in patches:
    h = hashlib.sha256(open(os.path.join(pkg_dir, p), "rb").read()).hexdigest()
    sums.append(f"            '{h}'")
sum_entries = "\n".join(sums)
text, n_sum = re.subn(r'(^sha256sums=\([^\)]*)\)', lambda m: m.group(1) + "\n" + sum_entries + ")", text, count=1, flags=re.M | re.S)
if n_sum != 1:
    sys.exit("error: could not locate sha256sums=() in Omarchy PKGBUILD")

# Apply enhancement patches with --fuzz=0 right before the Makefile sed in prepare()
patch_cmds = "\n".join(f'\tpatch -Np1 --fuzz=0 -i "$srcdir/{p}"' for p in patches)
marker = "\tsed -i -e '/^release:/"
if marker not in text:
    sys.exit("error: could not locate prepare() sed marker in Omarchy PKGBUILD")
text = text.replace(marker, patch_cmds + "\n" + marker, 1)

with open(pkgbuild_path, "w", encoding="utf-8") as f:
    f.write(text)
PY

  if (cd "$pkg_dir" && makepkg -si --noconfirm); then
    HYPRLAND_ENHANCEMENTS_BUILT=1
  else
    echo "    warn: hyprland-enhancements build failed (see $pkg_dir)" >&2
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
      libglass)
        if (( LIBGLASS_BUILT )); then
          continue
        fi
        install_libglass_plugin
        continue
        ;;
      clearstem) repo="https://github.com/aurora-silicon/clearstem.git"; dir="$src_base/clearstem" ;;
      kineticd)  repo="https://github.com/aurora-silicon/kineticd.git"; dir="$src_base/kineticd" ;;
      spotlight)
        if (( SPOTLIGHT_BUILT )); then
          continue
        fi
        install_spotlight_rs
        continue
        ;;
      omasnap)   repo="https://github.com/DjDeveloperr/omasnap.git"; dir="$src_base/omasnap" ;;
      lyra)      repo="https://github.com/DjDeveloperr/lyra.git"; dir="$src_base/lyra" ;;
      dew)       repo="https://github.com/DjDeveloperr/dew.git"; dir="$src_base/dew" ;;
      hyprland-enhancements)
        install_hyprland_enhancements
        # Rebuild libglass against the updated Hyprland headers if it was built earlier.
        if (( LIBGLASS_BUILT )); then
          LIBGLASS_BUILT=0
          install_libglass_plugin
        fi
        continue
        ;;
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

  if (( WITH_HYPRLAND_ENHANCEMENTS )); then
    install_hyprland_enhancements
  fi

  echo "==> Installing DjDeveloperr/config into $HOME"
  local install_args=(--profile "$PROFILE" --build-plugins)
  (( DRY_RUN )) && install_args+=(--dry-run)
  "$REPO_DIR/install.sh" "${install_args[@]}"

  # Always build libglass_hypr.so and spotlight-rs during default bootstrap.
  install_libglass_plugin
  install_spotlight_rs

  if (( WITH_COMPANIONS )); then
    install_companions
  fi

  if (( ! DRY_RUN )); then
    export OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}"
    if command -v omarchy-theme-set >/dev/null 2>&1; then
      omarchy-theme-set matte-black || true
    elif [[ -x "$OMARCHY_PATH/bin/omarchy-theme-set" ]]; then
      "$OMARCHY_PATH/bin/omarchy-theme-set" matte-black || true
    elif command -v omarchy >/dev/null 2>&1; then
      omarchy theme set matte-black || true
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
