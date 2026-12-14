#!/bin/bash
# Build U-Boot (SPL + U-Boot proper) for the DE1-SoC: $OUT/u-boot-with-spl.sfp
. "$(dirname "$0")/common.sh"

if [ ! -d "$USRC/.git" ]; then
    say "Fetching U-Boot $UBOOT_TAG"
    git clone -q --depth 1 --branch "$UBOOT_TAG" "$UBOOT_REPO" "$USRC"
    (cd "$USRC" && git_am "$TOP"/patches/u-boot/*.patch)
fi

say "Building U-Boot"
cd "$USRC"
make -s socfpga_de1_soc_defconfig
make -s LOCALVERSION= -j"$JOBS"
cp u-boot-with-spl.sfp "$OUT/"
# the a2 partition holds 1536 sectors
[ "$(stat -c %s "$OUT/u-boot-with-spl.sfp")" -le $((1536 * 512)) ] || die "u-boot-with-spl.sfp too large"
strings "$OUT/u-boot-with-spl.sfp" | grep '^U-Boot SPL' | sort -u
