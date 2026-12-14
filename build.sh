#!/bin/bash
# Build everything: U-Boot, Linux, the Debian root filesystem, the SD card
# image and the in-place update bundle. Results go to build/out/.
#
#   sudo ./build.sh                 full build (about an hour on 4 cores)
#   sudo ./build.sh --skip-deps     do not install host packages first
#
# Settings (version, time zone, sources) are in scripts/common.sh and can be
# overridden from the environment, e.g.  sudo TIMEZONE=Europe/Athens ./build.sh
set -euo pipefail
cd "$(dirname "$0")"
[ "$(id -u)" -eq 0 ] || { echo "run as root: sudo ./build.sh" >&2; exit 1; }

[ "${1:-}" = --skip-deps ] || scripts/00-host-deps.sh
scripts/10-uboot.sh
scripts/20-kernel.sh
[ -e build/rootfs/etc/debian_version ] || scripts/30-rootfs.sh
scripts/40-image.sh
scripts/50-bundle.sh

echo
echo "Done. build/out/:"
ls -la build/out/
