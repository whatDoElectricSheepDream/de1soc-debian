#!/bin/bash
# Build everything: U-Boot, Linux, the Debian root filesystem, the SD card
# image and the in-place update bundle. Results go to build/out/.
#
#   sudo bash build.sh              full build (about an hour on 4 cores)
#   sudo bash build.sh --skip-deps  do not install host packages first
#
# Settings (version, time zone, sources) are in scripts/common.sh and can be
# overridden from the environment, e.g.  sudo TIMEZONE=Europe/Athens bash build.sh
set -euo pipefail
cd "$(dirname "$0")"
[ "$(id -u)" -eq 0 ] || { echo "run as root: sudo bash build.sh" >&2; exit 1; }

# A checkout can lose the executable bits (an upload through the GitHub web
# page, a zip download, a Windows copy). The scripts and the files installed
# into /usr/local/sbin need them, so set them here.
chmod 755 scripts/*.sh tests/*.sh rootfs/image-only/usr/local/sbin/* rootfs/overlay/usr/local/sbin/*

[ "${1:-}" = --skip-deps ] || scripts/00-host-deps.sh
scripts/10-uboot.sh
scripts/20-kernel.sh
[ -e build/rootfs/etc/debian_version ] || scripts/30-rootfs.sh
scripts/40-image.sh
scripts/50-bundle.sh

echo
echo "Done. build/out/:"
ls -la build/out/
