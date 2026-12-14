# Shared settings for the de1soc-debian build scripts. Sourced, not run.
# Override any of these from the environment, e.g. VERSION=2027.01.05 ./build.sh

set -euo pipefail

TOP=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BUILD=${BUILD:-$TOP/build}          # everything generated goes here
OUT=$BUILD/out                      # final image, bundle, U-Boot binary

# Release version of the image and update bundle
VERSION=${VERSION:-2026.12.14}
# Kernel build tag: the kernel is named 7.3.8-de1soc-<KERNEL_TAG>. Change it
# only when the kernel changes (patches, config, LINUX_TAG); a release with
# the same tag reuses the kernel and boards updating to it keep theirs.
KERNEL_TAG=${KERNEL_TAG:-20261213}
KLV=-$KERNEL_TAG

# Pinned sources
LINUX_REPO=${LINUX_REPO:-https://github.com/gregkh/linux.git}   # stable tree mirror
LINUX_TAG=${LINUX_TAG:-v7.3.8}
UBOOT_REPO=${UBOOT_REPO:-https://github.com/u-boot/u-boot.git}
UBOOT_TAG=${UBOOT_TAG:-v2026.10}
DEBIAN_SUITE=${DEBIAN_SUITE:-trixie}
DEBIAN_MIRROR=${DEBIAN_MIRROR:-https://deb.debian.org/debian}

# Image settings
TIMEZONE=${TIMEZONE:-Etc/UTC}
LOCALE=${LOCALE:-en_US.UTF-8}
DEFAULT_USER=${DEFAULT_USER:-debian}      # password = user name, changed at first login

CROSS_COMPILE=${CROSS_COMPILE:-arm-linux-gnueabihf-}
JOBS=${JOBS:-$(nproc)}
export ARCH=arm CROSS_COMPILE

KSRC=$BUILD/linux
USRC=$BUILD/u-boot
ROOTFS=$BUILD/rootfs

say() { printf '\n==> %s\n' "$*"; }
die() { echo "error: $*" >&2; exit 1; }
need_root() { [ "$(id -u)" -eq 0 ] || die "$(basename "$0") must run as root (sudo)"; }

# git am needs an identity; use a neutral one for applying patches
git_am() { git -c user.name="de1soc-debian build" -c user.email="build@localhost" am -q "$@"; }

kernel_release() { make -s -C "$KSRC" LOCALVERSION="$KLV" kernelrelease; }

mkdir -p "$BUILD" "$OUT"
