#!/bin/bash
# Assemble the SD card image $OUT/de1soc-debian13-$VERSION.img from the
# U-Boot, kernel and rootfs builds. Needs root (file ownership in the ext4).
#
# Card layout (512-byte sectors):
#   p3  type a2  512..2047     U-Boot SPL x4 + U-Boot proper (raw). SPL reads
#                              U-Boot proper at sector 0x200 + 0x200 = 1024.
#   p1  FAT32    4096..        256 MiB boot partition (/boot/firmware)
#   p2  ext4     after boot    root, grown to the whole card on first boot
#   U-Boot keeps its saved settings at byte 0x4400 (sectors 34..49).
. "$(dirname "$0")/common.sh"
need_root
[ -f "$OUT/u-boot-with-spl.sfp" ] || die "run scripts/10-uboot.sh first"
[ -f "$KSRC/arch/arm/boot/zImage" ] || die "run scripts/20-kernel.sh first"
[ -e "$ROOTFS/etc/debian_version" ] || die "run scripts/30-rootfs.sh first"

KREL=$(kernel_release)
IMG=$OUT/de1soc-debian13-$VERSION.img
DTS=$KSRC/arch/arm/boot/dts/intel/socfpga

say "Kernel modules $KREL into the rootfs"
mkdir -p "$ROOTFS/usr/lib/modules"
find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
make -s -C "$KSRC" LOCALVERSION="$KLV" INSTALL_MOD_PATH="$ROOTFS/usr" INSTALL_MOD_STRIP=1 modules_install
rm -f "$ROOTFS/usr/lib/modules/$KREL/build" "$ROOTFS/usr/lib/modules/$KREL/source"
chroot "$ROOTFS" depmod -a "$KREL"
echo "$VERSION" > "$ROOTFS/etc/de1soc-version"

say "Boot partition contents"
B=$BUILD/bootfs
rm -rf "$B"; mkdir -p "$B/extlinux" "$B/dtbs"
cp "$KSRC/arch/arm/boot/zImage" "$B/"
cp "$DTS/socfpga_cyclone5_de1_soc.dtb" "$DTS/socfpga_cyclone5_de1_soc_ksz9021.dtb" "$B/dtbs/"
cp "$KSRC/.config" "$B/config-$KREL"
cp -a "$TOP/rootfs/bootfs/." "$B/"
cat > "$B/extlinux/extlinux.conf" <<EOF
# Read by U-Boot (distro boot) from the FAT boot partition.
# The fdt line selects the Ethernet PHY variant:
#   socfpga_cyclone5_de1_soc_ksz9021.dtb  boards with the KSZ9021 PHY
#   socfpga_cyclone5_de1_soc.dtb          rev F boards with the KSZ9031 PHY
default debian
timeout 3
menu title DE1-SoC

label debian
    menu label Debian 13 - Linux $KREL
    kernel /zImage
    fdt /dtbs/socfpga_cyclone5_de1_soc_ksz9021.dtb
    append console=ttyS0,115200 root=/dev/mmcblk0p2 rootfstype=ext4 rw rootwait clk_ignore_unused
EOF

say "Disk image"
BOOT_START=4096; BOOT_SIZE=$((256 * 2048))
ROOT_START=$((BOOT_START + BOOT_SIZE))
ROOT_MB=${ROOT_MB:-1536}
ROOT_SIZE=$((ROOT_MB * 2048))
rm -f "$IMG"; truncate -s $(( (ROOT_START + ROOT_SIZE) * 512 )) "$IMG"
sfdisk -q "$IMG" <<EOF
label: dos
unit: sectors
1 : start=$BOOT_START, size=$BOOT_SIZE, type=b, bootable
2 : start=$ROOT_START, size=$ROOT_SIZE, type=83
3 : start=512, size=1536, type=a2
EOF
dd if="$OUT/u-boot-with-spl.sfp" of="$IMG" bs=512 seek=512 conv=notrunc status=none

rm -f "$BUILD/boot.vfat"; truncate -s $((BOOT_SIZE * 512)) "$BUILD/boot.vfat"
mkfs.vfat -F 32 -n BOOT "$BUILD/boot.vfat" >/dev/null
mcopy -s -i "$BUILD/boot.vfat" "$B"/* ::
dd if="$BUILD/boot.vfat" of="$IMG" bs=512 seek=$BOOT_START conv=notrunc status=none

rm -f "$BUILD/root.ext4"
mkfs.ext4 -q -L rootfs -E root_owner=0:0 -d "$ROOTFS" "$BUILD/root.ext4" $((ROOT_SIZE / 2))K
e2fsck -fy "$BUILD/root.ext4" >/dev/null || true
e2fsck -fn "$BUILD/root.ext4" >/dev/null || die "root filesystem check failed"
dd if="$BUILD/root.ext4" of="$IMG" bs=512 seek=$ROOT_START conv=notrunc status=none

say "Checks"
[ "$(dd if="$IMG" bs=1 skip=$((1024 * 512)) count=4 status=none | od -An -tx1 | tr -d ' ')" = 27051956 ] \
    || die "U-Boot proper not found at sector 1024"
grep -q root= <(mtype -i "$BUILD/boot.vfat" ::/extlinux/extlinux.conf) || die "extlinux.conf has no root="
echo "image: $IMG ($(du -h --apparent-size "$IMG" | cut -f1)), kernel $KREL"

say "Release zip"
Z=$OUT/de1soc-debian13-$VERSION.zip
rm -f "$Z"
(cd "$OUT" && zip -q -9 "$(basename "$Z")" "$(basename "$IMG")")
ls -la "$Z"
