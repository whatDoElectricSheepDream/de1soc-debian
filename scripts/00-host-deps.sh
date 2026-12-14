#!/bin/bash
# Install the build host's tools (Ubuntu 24.04 or Debian 12/13, x86-64) and
# enable running armhf binaries through qemu (needed to configure the rootfs).
. "$(dirname "$0")/common.sh"
need_root

say "Installing host packages"
apt-get update -q
DEBIAN_FRONTEND=noninteractive apt-get install -y -q \
    git make bc bison flex libssl-dev libgnutls28-dev uuid-dev swig \
    python3-dev python3-setuptools python3-pyelftools \
    gcc-arm-linux-gnueabihf device-tree-compiler u-boot-tools kmod cpio \
    debootstrap debian-archive-keyring qemu-user-static binfmt-support \
    dosfstools mtools e2fsprogs fdisk zip xz-utils

say "Enabling armhf emulation (binfmt_misc)"
mountpoint -q /proc/sys/fs/binfmt_misc || mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
if [ ! -e /proc/sys/fs/binfmt_misc/qemu-arm ]; then
    if [ -f /usr/lib/binfmt.d/qemu-arm.conf ]; then
        cat /usr/lib/binfmt.d/qemu-arm.conf > /proc/sys/fs/binfmt_misc/register
    else
        update-binfmts --enable qemu-arm
    fi
fi
[ -e /proc/sys/fs/binfmt_misc/qemu-arm ] || die "could not register qemu-arm with binfmt_misc"
echo "host ready"
