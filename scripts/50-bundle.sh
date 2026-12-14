#!/bin/bash
# Build the in-place update bundle $OUT/de1soc-update-$VERSION.tar from the
# same parts as the image (run after 40-image.sh).
. "$(dirname "$0")/common.sh"
[ -d "$BUILD/bootfs" ] || die "run scripts/40-image.sh first"

KREL=$(kernel_release)
UBV=$(strings "$OUT/u-boot-with-spl.sfp" | sed -n 's/^U-Boot SPL \([^ ]*\) .*/\1/p' | sort -u | sed -n 1p)
NAME=de1soc-update-$VERSION
S=$BUILD/bundle/$NAME
rm -rf "$BUILD/bundle"; mkdir -p "$S/bootloader" "$S/boot/dtbs" "$S/boot/fpga" "$S/modules" "$S/rootfs-overlay"

cp "$OUT/u-boot-with-spl.sfp" "$S/bootloader/"
cp "$BUILD/bootfs/zImage" "$BUILD/bootfs/config-$KREL" "$S/boot/"
cp "$BUILD"/bootfs/dtbs/*.dtb "$S/boot/dtbs/"
cp "$BUILD/bootfs/fpga/README.txt" "$S/boot/fpga/"
cp "$BUILD/bootfs/extlinux/extlinux.conf" "$S/boot/extlinux.conf.in"
cp -a "$ROOTFS/usr/lib/modules/$KREL" "$S/modules/"
cp -a "$TOP/rootfs/overlay/." "$S/rootfs-overlay/"
cp "$TOP/rootfs/packages-extra.txt" "$S/packages.txt"
cp "$TOP/rootfs/enable-units.txt" "$S/"
cp "$TOP/rootfs/overlay/usr/local/sbin/de1soc-update" "$S/"
cat > "$S/MANIFEST" <<EOF
VERSION=$VERSION
KERNEL_RELEASE=$KREL
UBOOT_VERSION=$UBV
DEBIAN=13
EOF
cat > "$S/README.txt" <<EOF
DE1-SoC update bundle $VERSION  (kernel $KREL, U-Boot $UBV)

On the board:
  sudo de1soc-update --check $NAME.tar     # verify only
  sudo de1soc-update $NAME.tar             # install
  sudo reboot
First time (board without de1soc-update yet):
  tar xf $NAME.tar
  sudo ./$NAME/de1soc-update $NAME.tar
EOF
(cd "$S" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
(cd "$BUILD/bundle" && tar --owner=0 --group=0 -cf "$OUT/$NAME.tar" "$NAME")
ls -la "$OUT/$NAME.tar"
echo "bundle $NAME: kernel $KREL, U-Boot $UBV"
