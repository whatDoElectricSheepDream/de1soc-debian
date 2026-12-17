# Changelog

## Unreleased

- `build.sh` sets the executable bits of the scripts itself, so a checkout
  that lost them (GitHub web upload, zip download) still builds working
  images. Run it as `sudo bash build.sh`.
- README: clone address of the GitHub repository.

## 2026.12.15

New kernel `7.3.8-de1soc-20261215` (same Linux 7.3.8 and patches, more
options); U-Boot unchanged. Updating installs the new kernel and keeps
`7.3.8-de1soc-20261213` as the `previous` boot entry.

- Kernel: TUN device, policy routing (IPv4 and IPv6), nftables with
  connection tracking, NAT and masquerading, and the x_tables matches that
  iptables-nft uses, all as modules. Tailscale and other VPNs now run with
  their normal kernel networking.
- Hardware watchdog: systemd pings the HPS watchdog; a system hung for
  30 s resets itself (`/etc/systemd/system.conf.d/10-watchdog.conf`).
- Docs: installing Tailscale.

## 2026.12.14

Same kernel as 2026.12.13 (`7.3.8-de1soc-20261213`) and same U-Boot; updating
from 2026.12.13 changes only the board scripts and settings.

- Ethernet PHY detection: `de1soc-phy` reads the PHY's ID at boot and boots
  the matching device tree (KSZ9021 or KSZ9031), rebooting once if it had to
  switch. `de1soc-update` chooses the device tree the same way (`FDT=` to
  override).
- The kernel build has its own tag (`KERNEL_TAG`) instead of following the
  release version. `de1soc-update` leaves an already installed kernel, its
  modules and the `previous` boot entry alone.
- `de1soc-update` hands over to the updater inside the bundle, so every release
  installs with its own updater. Boards on 2026.12.13 run the bundle's copy by
  hand once: `sudo ./de1soc-update-2026.12.14/de1soc-update de1soc-update-2026.12.14.tar`.
- Serial console: `TERM=xterm-256color` on ttyS0, so htop, less and vim
  restore the screen when they exit and get full colours.
- `man fpga-load`; `fpga-load --help`.

## 2026.12.13

First release.

- U-Boot 2026.10 with DE1-SoC fixes: SPL loads U-Boot proper from the right
  sector, automatic boot, `uEnv.txt` import, FPGA programming from
  `fpga/default.rbf` before Linux (MSEL 01010, compressed `.rbf`).
- Linux 7.3.8 (`7.3.8-de1soc-20261213`): DE1-SoC device trees for the KSZ9021
  and KSZ9031 Ethernet PHYs, reboot clock fix and configfs device-tree overlays
  from Altera's linux-socfpga, HPS_KEY as power key, zram, systemd options.
- Debian 13.8 "trixie" armhf with SSH, mDNS (`de1soc.local`), fixed MAC address,
  zram swap, automatic security updates, development tools, SDR tools and an
  `rtl_tcp` service.
- `de1soc-update`: in-place updates of bootloader, kernel, modules and board
  settings, with a `previous` boot menu entry; `fpga-load` for loading designs
  from Linux.
