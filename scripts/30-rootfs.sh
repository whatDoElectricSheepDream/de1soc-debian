#!/bin/bash
# Build the Debian armhf root filesystem in $ROOTFS (needs root and qemu-arm
# registered with binfmt_misc: scripts/00-host-deps.sh does both).
. "$(dirname "$0")/common.sh"
need_root
[ -e /proc/sys/fs/binfmt_misc/qemu-arm ] || die "qemu-arm not registered; run scripts/00-host-deps.sh"

if [ -e "$ROOTFS/etc/debian_version" ]; then
    die "$ROOTFS already exists; remove it (rm -rf build/rootfs) to rebuild the root filesystem"
fi

say "debootstrap $DEBIAN_SUITE (armhf, minbase)"
debootstrap --arch=armhf --variant=minbase \
    --include="$(paste -sd, "$TOP/rootfs/packages-base.txt")" \
    --components=main "$DEBIAN_SUITE" "$ROOTFS" "$DEBIAN_MIRROR"

say "Installing DE1-SoC files"
# copied as root-owned files, keeping modes (the checkout may belong to any user)
cp -r --preserve=mode,timestamps "$TOP/rootfs/image-only/." "$ROOTFS/"
cp -r --preserve=mode,timestamps "$TOP/rootfs/overlay/." "$ROOTFS/"
rm -f "$ROOTFS/etc/apt/sources.list"
mkdir -p "$ROOTFS/boot/firmware" "$ROOTFS/usr/lib/firmware"

# --- chroot steps ---------------------------------------------------------
cleanup() {
    for m in dev/pts dev sys proc; do umount -l "$ROOTFS/$m" 2>/dev/null || true; done
    if [ -e "$ROOTFS/etc/resolv.conf.de1soc-build" ]; then
        rm -f "$ROOTFS/etc/resolv.conf"
        mv "$ROOTFS/etc/resolv.conf.de1soc-build" "$ROOTFS/etc/resolv.conf"
    fi
}
trap cleanup EXIT
for m in proc sys dev dev/pts; do mount --bind "/$m" "$ROOTFS/$m"; done
mv "$ROOTFS/etc/resolv.conf" "$ROOTFS/etc/resolv.conf.de1soc-build" 2>/dev/null || touch "$ROOTFS/etc/resolv.conf.de1soc-build"
cp /etc/resolv.conf "$ROOTFS/etc/resolv.conf"

in_chroot() { DEBIAN_FRONTEND=noninteractive LC_ALL=C chroot "$ROOTFS" "$@"; }

say "Updating and installing extra packages"
in_chroot apt-get update -q
in_chroot apt-get -y -q full-upgrade
in_chroot apt-get -y -q install $(cat "$TOP/rootfs/packages-extra.txt")

say "Locale, time zone, user"
sed -i "s/^# *$LOCALE/$LOCALE/" "$ROOTFS/etc/locale.gen"
in_chroot locale-gen
in_chroot update-locale LANG="$LOCALE"
ln -sf "/usr/share/zoneinfo/$TIMEZONE" "$ROOTFS/etc/localtime"
echo "$TIMEZONE" > "$ROOTFS/etc/timezone"
groups=sudo
for g in dialout plugdev i2c audio video; do in_chroot getent group "$g" >/dev/null && groups="$groups,$g"; done
in_chroot useradd -m -s /bin/bash -G "$groups" "$DEFAULT_USER"
echo "$DEFAULT_USER:$DEFAULT_USER" | in_chroot chpasswd
in_chroot chage -d 0 "$DEFAULT_USER"          # new password at first login
in_chroot passwd -l root

say "Enabling services"
in_chroot systemctl enable systemd-networkd systemd-resolved systemd-timesyncd ssh de1soc-firstboot
in_chroot systemctl disable ssh.socket 2>/dev/null || true
while read -r u; do [ -n "$u" ] && in_chroot systemctl enable "$u"; done < "$TOP/rootfs/enable-units.txt"
in_chroot apt-get clean

cleanup
trap - EXIT
# resolv.conf is managed by systemd-resolved on the board
rm -f "$ROOTFS/etc/resolv.conf"
ln -s ../run/systemd/resolve/stub-resolv.conf "$ROOTFS/etc/resolv.conf"

say "Clearing per-board identity (regenerated on first boot)"
find "$ROOTFS/var/lib/apt/lists" -mindepth 1 -delete
find "$ROOTFS/etc/ssh" -maxdepth 1 -name 'ssh_host_*' -delete
: > "$ROOTFS/etc/machine-id"
rm -f "$ROOTFS/var/lib/dbus/machine-id"
find "$ROOTFS/var/log/journal" "$ROOTFS/tmp" "$ROOTFS/var/tmp" -mindepth 1 -delete 2>/dev/null || true

echo "Debian $(cat "$ROOTFS/etc/debian_version") root filesystem ready: $(du -sh "$ROOTFS" | cut -f1)"
