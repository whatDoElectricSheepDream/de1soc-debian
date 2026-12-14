#!/bin/bash
# Build Linux (zImage, device trees with overlay symbols, modules).
. "$(dirname "$0")/common.sh"

if [ ! -d "$KSRC/.git" ]; then
    say "Fetching Linux $LINUX_TAG"
    git clone -q --depth 1 --branch "$LINUX_TAG" "$LINUX_REPO" "$KSRC"
    (cd "$KSRC" && git_am "$TOP"/patches/linux/*.patch)
fi

say "Configuring Linux (socfpga_defconfig + config/linux-de1soc.config)"
cd "$KSRC"
make -s socfpga_defconfig
scripts/kconfig/merge_config.sh -m -O . .config "$TOP/config/linux-de1soc.config" >/dev/null
make -s LOCALVERSION="$KLV" olddefconfig
make -s LOCALVERSION="$KLV" syncconfig < /dev/null   # writes include/config/auto.conf, so kernel_release is right
# every option in the fragment must have survived (catches renamed symbols)
missing=0
while IFS= read -r line; do
    case "$line" in CONFIG_*=*) ;; *) continue ;; esac
    sym=${line%%=*}; val=${line#*=}
    if [ "$val" = n ]; then
        grep -q "^$sym=" .config && { echo "  not disabled: $sym"; missing=1; }
    else
        grep -qx "$sym=$val" .config || { echo "  not set: $line"; missing=1; }
    fi
done < "$TOP/config/linux-de1soc.config"
[ "$missing" = 0 ] || die "kernel config fragment not fully applied"

say "Building Linux $(kernel_release)"
make -s LOCALVERSION="$KLV" DTC_FLAGS=-@ -j"$JOBS" zImage dtbs modules
ls -la arch/arm/boot/zImage
