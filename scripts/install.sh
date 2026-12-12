#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_DIR"

if command -v lsusb >/dev/null 2>&1; then
  if lsusb | grep -q "138a:0097"; then
    printf 'Detected Validity 138a:0097 sensor.\n'
  else
    printf 'Warning: 138a:0097 not detected in lsusb; forcing VFS0097=1 build anyway.\n'
  fi
fi

printf 'Building libfprint-vfs009x-git with VFS0097=1...\n'
VFS0097=1 makepkg -sf

pkg_file="$(find "$REPO_DIR" -maxdepth 1 -type f -name 'libfprint-vfs009x-git-*.pkg.tar.zst' ! -name '*-debug-*' | sort | tail -n 1)"
if [[ -z "$pkg_file" ]]; then
  printf 'Error: Could not find built package archive.\n' >&2
  exit 1
fi

printf 'Installing %s...\n' "$(basename "$pkg_file")"
sudo pacman -U --needed "$pkg_file"

printf 'Restarting fprintd...\n'
sudo systemctl restart fprintd

cat <<'EOF'

Installation complete.
Next steps:
  1. If you paired the sensor in VirtualBox 7.x (with AutoSerialNumGen), run:
       ./scripts/configure-vbox-seed.sh
  2. Enroll fingers already saved on the sensor from Windows:
       fprintd-enroll "$USER"
  3. Verify matching:
       fprintd-verify "$USER"
EOF
