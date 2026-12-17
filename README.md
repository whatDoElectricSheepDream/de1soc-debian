# de1soc-debian

Debian 13 for the **Terasic DE1-SoC** (Intel/Altera Cyclone V SoC) with a current
kernel and bootloader, built entirely from upstream source.

| | This project | Terasic's last image (2016) |
| --- | --- | --- |
| Bootloader | U-Boot 2026.10 + 3 patches | Altera preloader + U-Boot 2013 |
| Kernel | Linux 7.3.8 + 4 patches | Linux 4.5 (console card: 3.9) |
| System | Debian 13.8 "trixie", armhf, `apt` | Ubuntu 16.04 / Poky 8.0 |
| Updates | `apt` + in-place board updates (`de1soc-update`) | none |

Tested on a DE1-SoC with the KSZ9021 Ethernet PHY: boots unattended, Ethernet
at 1 Gbps, SSH, `apt`, zram swap, reboot, and in-place updates.

## Features

- **FPGA at boot, the Terasic way**: U-Boot programs `fpga/default.rbf` from the
  boot partition and enables the HPS-to-FPGA bridges before Linux starts.
- **FPGA from Linux**: `sudo fpga-load design.rbf` (device-tree overlays through
  configfs), plus `fpga/default.dtbo` to register a design's soft IP at boot.
- **Updates without removing the card**: `sudo de1soc-update de1soc-update-<version>.tar`
  updates U-Boot, kernel, modules and board settings, keeps your data, and leaves the
  previous kernel in the boot menu.
- **Headless comforts**: `ssh debian@de1soc.local` (mDNS), fixed MAC address,
  HPS_KEY as a clean-shutdown button, zram swap, automatic security updates,
  serial console that sizes itself to the terminal, hardware watchdog.
- **VPN ready**: TUN, policy routing and nftables/NAT in the kernel, so
  Tailscale installs with its own script (see the docs).
- **Both Ethernet PHY revisions**: device trees for the KSZ9021 (older boards) and
  KSZ9031 (rev F); the board detects its PHY and boots the right one.
- **SDR ready**: `rtl-sdr`, `rtl_tcp` service, SoapySDR; no DVB drivers grabbing the dongle.

## Quick start

1. Download `de1soc-debian13-<version>.zip` from the
   [Releases](../../releases) page and write the `.img` to a microSD card
   (2 GB or more) with balenaEtcher, Rufus (DD mode) or `dd`.
2. Connect the mini-USB UART (115200 8N1) and Ethernet, power on.
3. Log in as `debian` / `debian` (a new password is required), or
   `ssh debian@de1soc.local`.

Full documentation: [docs/README.md](docs/README.md): boot process and card
layout, FPGA loading, MSEL settings, updating, SDR, troubleshooting.

## Updating a board in place

```
scp de1soc-update-<version>.tar debian@de1soc.local:
ssh debian@de1soc.local
sudo de1soc-update de1soc-update-<version>.tar && sudo reboot
```

A board that predates `de1soc-update` runs the copy inside the bundle once:
`tar xf de1soc-update-<version>.tar && sudo ./de1soc-update-<version>/de1soc-update de1soc-update-<version>.tar`.

## Building from source

Host: x86-64 Ubuntu 24.04 or Debian 12/13 with `sudo`, about 15 GB free and
internet access (GitHub and deb.debian.org).

```
git clone https://github.com/whatDoElectricSheepDream/de1soc-debian.git
cd de1soc-debian
sudo bash build.sh
```

Results in `build/out/`:

| File | What |
| --- | --- |
| `de1soc-debian13-<version>.img` / `.zip` | SD card image |
| `de1soc-update-<version>.tar` | in-place update bundle |
| `u-boot-with-spl.sfp` | bootloader (goes to the a2 partition at sector 512) |

The steps can also run one at a time (`sudo bash scripts/10-uboot.sh` ... `scripts/50-bundle.sh`).
`VERSION` names a release; `KERNEL_TAG` names the kernel build and changes only
when the kernel does, so a release with the same tag leaves the boards' kernel
alone. These, `TIMEZONE` and the pinned source versions are in
[`scripts/common.sh`](scripts/common.sh) and can be overridden from the
environment: `sudo TIMEZONE=Europe/Athens bash build.sh`.

`tests/test-updater.sh` runs `de1soc-update` against a disk image instead of
a board and checks the result.

## Repository layout

```
build.sh                  full build
scripts/                  build steps (U-Boot, kernel, rootfs, image, bundle)
patches/u-boot/           U-Boot 2026.10 patches (git format-patch)
patches/linux/            Linux 7.3.8 patches (git format-patch)
config/linux-de1soc.config  kernel options added to socfpga_defconfig
rootfs/packages-*.txt     Debian packages (base = debootstrap, extra = apt)
rootfs/overlay/           files installed on the image AND by every update
rootfs/image-only/        files only for new images (fstab, hostname, first boot)
rootfs/bootfs/            extra files for the FAT boot partition
tests/                    updater test
docs/                     user documentation
```

## Patches

| Patch | Purpose |
| --- | --- |
| u-boot 0001 | fix SPL reading U-Boot proper from the wrong sector on Cyclone V (`mmc block read error`) |
| u-boot 0002 | boot automatically (the DE1-SoC defconfig has no boot command) |
| u-boot 0003 | import `uEnv.txt`, program `fpga/default.rbf` and enable bridges before boot |
| linux 0001 | DE1-SoC device tree (mainline has none) |
| linux 0002 | KSZ9031 default tree + KSZ9021 variant |
| linux 0003 | reboot clock fix and device-tree overlays via configfs, taken from Altera's `linux-socfpga` (socfpga-6.18.53-lts) |
| linux 0004 | HPS_KEY as power key |

## License

GPL-2.0 (see [LICENSE](LICENSE)), the license of the Linux kernel and U-Boot
that the patches apply to. Patch linux 0003 contains code from Altera's
[linux-socfpga](https://github.com/altera-fpga/linux-socfpga) (GPL-2.0).
Debian packages in the image keep their own licenses. Terasic and DE1-SoC are
trademarks of Terasic Inc.; this project is not affiliated with Terasic or Intel/Altera.
