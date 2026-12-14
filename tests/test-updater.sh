#!/bin/bash
# Run de1soc-update against a copy of an SD card image instead of a board.
#
#   sudo tests/test-updater.sh <old-image.img> <de1soc-update-x.tar>
#
# The old image plays the board: its boot and root partitions are unpacked to
# directories, a U-Boot "saveenv" is simulated, and the bundle's own updater
# runs with DISK/BOOT/ROOT pointing there (no apt). Then the result is checked.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "run as root" >&2; exit 1; }
OLD=$1; BUNDLE=$(readlink -f "$2")
T=$(mktemp -d /var/tmp/de1soc-test.XXXXXX)
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok   $*"; }

cp --sparse=always "$OLD" "$T/disk.img"
part() { sfdisk -d "$T/disk.img" | sed -n "s/.*img$1 : start= *\([0-9]*\), size= *\([0-9]*\).*/\1 \2/p"; }
read -r BS BN < <(part 1); read -r RS RN < <(part 2)
mkdir -p "$T/boot" "$T/root"
dd if="$T/disk.img" of="$T/boot.vfat" bs=512 skip="$BS" count="$BN" status=none
dd if="$T/disk.img" of="$T/root.ext4" bs=512 skip="$RS" count="$RN" status=none
mcopy -s -i "$T/boot.vfat" ::/* "$T/boot/"
debugfs -R "rdump / $T/root" "$T/root.ext4" >/dev/null 2>&1
OLD_REL=$(ls "$T/root/usr/lib/modules" | sed -n 1p)

# simulate a board where someone ran "saveenv" at the U-Boot prompt
printf 'bootcmd=run distro_bootcmd\nbootdelay=2\n' > "$T/env.txt"
mkenvimage -s 0x2000 -o "$T/env.bin" "$T/env.txt"
dd if="$T/env.bin" of="$T/disk.img" bs=512 seek=34 conv=notrunc status=none
# board files that must survive
printf 'ethaddr=02:11:22:33:44:55\n' > "$T/boot/uEnv.txt"
mkdir -p "$T/boot/fpga" && echo test-bitstream > "$T/boot/fpga/default.rbf"
mkdir -p "$T/root/home/debian" && echo my-work > "$T/root/home/debian/notes.txt"

export DISK="$T/disk.img" BOOT="$T/boot" ROOT="$T/root" NO_APT=1 BOOT_IS_DIR=1
tar xf "$BUNDLE" -C "$T"
NAME=$(basename "$BUNDLE" .tar)
. "$T/$NAME/MANIFEST"

echo "--- damaged bundle must be refused without changes"
cp "$BUNDLE" "$T/bad.tar"; printf X | dd of="$T/bad.tar" bs=1 seek=$(( $(stat -c %s "$BUNDLE") / 2 )) conv=notrunc status=none
SUM=$(sha256sum "$T/disk.img" | cut -c1-64)
if bash "$T/$NAME/de1soc-update" "$T/bad.tar" >/dev/null 2>&1; then fail "damaged bundle accepted"; fi
[ "$SUM" = "$(sha256sum "$T/disk.img" | cut -c1-64)" ] && ok "damaged bundle refused, disk unchanged"

echo "--- first install with the bundle's updater"
bash "$T/$NAME/de1soc-update" "$BUNDLE" | sed 's/^/     /'

SFP="$T/$NAME/bootloader/u-boot-with-spl.sfp"
cmp -s <(dd if="$DISK" bs=64k iflag=skip_bytes,count_bytes skip=$((512*512)) count=$(stat -c %s "$SFP") status=none) "$SFP" \
    && ok "bootloader $UBOOT_VERSION on disk" || fail "bootloader not written"
[ "$(dd if="$DISK" bs=512 skip=34 count=16 status=none | tr -d '\0' | wc -c)" = 0 ] && ok "saved U-Boot settings cleared" || fail "saved env not cleared"
grep -q "append .*root=/dev/mmcblk0p2" "$BOOT/extlinux/extlinux.conf" && ok "boot menu has the kernel command line" || fail "append line missing"
grep -q "label previous" "$BOOT/extlinux/extlinux.conf" && [ -f "$BOOT/previous/zImage" ] && ok "previous kernel kept" || fail "no previous entry"
[ -d "$ROOT/usr/lib/modules/$KERNEL_RELEASE" ] && [ -d "$ROOT/usr/lib/modules/$OLD_REL" ] && ok "modules: new $KERNEL_RELEASE and previous $OLD_REL" || fail "modules"
[ -f "$ROOT/usr/lib/modules/$KERNEL_RELEASE/modules.dep" ] && ok "depmod ran" || fail "no modules.dep"
grep -q 02:11:22:33:44:55 "$BOOT/uEnv.txt" && grep -q test-bitstream "$BOOT/fpga/default.rbf" && grep -q my-work "$ROOT/home/debian/notes.txt" \
    && ok "uEnv.txt, fpga/default.rbf and user files kept" || fail "user data changed"
[ "$(cat "$ROOT/etc/de1soc-version")" = "$VERSION" ] && ok "version $VERSION recorded" || fail "version"

echo "--- device-tree choice survives, second run is safe"
sed -i 's#fdt /dtbs/socfpga_cyclone5_de1_soc_ksz9021.dtb#fdt /dtbs/socfpga_cyclone5_de1_soc.dtb#' "$BOOT/extlinux/extlinux.conf"
bash "$ROOT/usr/local/sbin/de1soc-update" "$BUNDLE" > "$T/run2.log"
grep -q "Bootloader already up to date" "$T/run2.log" && ok "second run leaves the bootloader alone" || fail "second run"
grep -q "fdt /dtbs/socfpga_cyclone5_de1_soc.dtb" "$BOOT/extlinux/extlinux.conf" && ok "KSZ9031 device-tree choice kept" || fail "fdt choice lost"
grep -q "already installed" "$T/run2.log" && grep -q "menu label previous - Linux $OLD_REL" "$BOOT/extlinux/extlinux.conf" \
    && [ -d "$ROOT/usr/lib/modules/$OLD_REL" ] && ok "same kernel: not reinstalled, 'previous' still $OLD_REL" || fail "same-kernel run replaced 'previous'"
FDT=socfpga_cyclone5_de1_soc_ksz9021.dtb bash "$ROOT/usr/local/sbin/de1soc-update" "$BUNDLE" > /dev/null
[ "$(grep -c 'dtbs/socfpga_cyclone5_de1_soc_ksz9021.dtb' "$BOOT/extlinux/extlinux.conf")" = 2 ] && ok "FDT= sets the device tree for both entries" || fail "FDT override"
echo "--- an older installed updater hands over to the bundle's copy"
{ cat "$T/$NAME/de1soc-update"; echo "# older copy"; } > "$T/old-updater"
ls /var/tmp > "$T/tmp.before"
bash "$T/old-updater" "$BUNDLE" > "$T/run4.log"
grep -q "Handing over to the updater from the bundle" "$T/run4.log" && [ "$(grep -c "checksums OK" "$T/run4.log")" = 2 ] \
    && grep -q "^==> Done" "$T/run4.log" && ok "handover ran the bundle's updater to the end" || fail "handover"
ls /var/tmp > "$T/tmp.after"
diff -q "$T/tmp.before" "$T/tmp.after" >/dev/null && ok "no temporary files left in /var/tmp" || fail "leftovers: $(diff "$T/tmp.before" "$T/tmp.after" | tr '\n' ' ')"
echo "ALL TESTS PASSED"
