# DE1-SoC Debian 13 SD card image

## Overview

This SD card image runs Debian 13.8 on the Terasic DE1-SoC with a current kernel and bootloader, and replaces every part of Terasic's 2013 card. It boots unattended, can program the FPGA before Linux starts, and can be updated in place over the network.

| Part | On this image | Replaces (Terasic 2013 console card) |
| --- | --- | --- |
| Bootloader | U-Boot 2026.10 + 3 DE1-SoC patches | Altera preloader + U-Boot 2013.01 |
| Kernel | Linux 7.3.8 stable, release name `7.3.8-de1soc-20261215` | Linux 3.9.0 |
| Device tree | DE1-SoC tree, two Ethernet PHY variants, chosen automatically | generic socfpga tree |
| Operating system | Debian 13.8 "trixie", armhf, systemd 257 | Poky 8.0 (Yocto 1.3), no package manager |
| Updates | `apt` for Debian, `de1soc-update` for boot parts | none |

Tested on a DE1-SoC with the KSZ9021 Ethernet PHY. Nothing from the 2013 card is reused: no old bootloader, kernel, modules, device tree or root filesystem files.

## Quick start

Write the image, power on, and log in as `debian` / `debian`; you must pick a new password at the first login.

1. Download `de1soc-debian13-<version>.zip` from the GitHub release, unzip it and write `de1soc-debian13-<version>.img` to a microSD card of 2 GB or more with balenaEtcher, Rufus (DD mode) or Win32DiskImager. This erases the card.
2. Set the MSEL switches (SW10) to `01010` if you will load an FPGA design from the card (see FPGA). For Linux alone the setting does not matter.
3. Connect the mini-USB UART port to your PC (115200 baud, 8N1) and an Ethernet cable, then power on.
4. First boot takes about a minute longer: the root partition grows to fill the card, and the card gets its own SSH host keys and machine ID.
5. Log in on the serial console, or over SSH once the board has an address:

```
ssh debian@de1soc.local
```

The address also shows with `ip -4 a` on the serial console. Root login is disabled; use `sudo`. The boot menu waits 3 s on the serial console, then starts Debian.

## Boot process and card layout

The board boots in six stages, from the chip's own boot ROM to Debian, and the FPGA is configured in the third, before Linux.

```mermaid
flowchart TD
    A["1 · Boot ROM (inside the Cyclone V)<br/>finds the a2 partition, loads U-Boot SPL from sector 512"] --> B
    B["2 · U-Boot SPL<br/>sets up the 1 GB DDR3, loads U-Boot proper from sector 1024"] --> C
    C["3 · U-Boot 2026.10<br/>imports uEnv.txt (MAC address); if fpga/default.rbf exists,<br/>programs the FPGA and enables the bridges"] --> D
    C -. "no default.rbf, or programming fails:<br/>FPGA left alone, boot continues" .-> D
    D["4 · Boot menu (extlinux/extlinux.conf, 3 s)<br/>debian: current kernel · previous: kernel kept by the last update"] --> E
    E["5 · Linux 7.3.8<br/>device tree with the stored MAC; clk_ignore_unused keeps FPGA clocks running"] --> F
    F["6 · Debian 13 (systemd)<br/>mounts /boot/firmware, applies fpga/default.dtbo, stores the MAC on first boot, starts network and SSH"]
    style C stroke-width:3px
```

Only stage 3 depends on files you change: `uEnv.txt` and `fpga/default.rbf` on the boot partition.

| Partition | Type | Sectors (512 B) | Holds |
| --- | --- | --- | --- |
| p3 | a2 (raw) | 512 to 2047 | U-Boot SPL (four copies) and U-Boot proper; U-Boot's saved settings sit just before it, at byte 0x4400 |
| p1 | FAT32, label BOOT | 4096 to 528383 (256 MiB) | `zImage`, `dtbs/`, `extlinux/extlinux.conf`, `uEnv.txt`, `fpga/`; mounted at `/boot/firmware` |
| p2 | ext4, label rootfs | from 528384 to the end of the card | Debian; grows to fill the card on first boot |

The partition numbers do not follow the order on the card: the boot ROM looks for the a2 type, not for a number, and U-Boot's boot scan reads partition 1.

## Board specifics

### Ethernet PHY and device tree

DE1-SoC boards were built with two Micrel Ethernet PHYs that need different RGMII timing, so the card carries two device trees. The board picks the right one itself: at every boot `de1soc-phy` reads the PHY's ID (which works with either tree) and, if `extlinux.conf` names the other tree, switches it and reboots once. A KSZ9031 board therefore reboots one extra time on its first start. `de1soc-phy --show` prints the PHY and the tree in use.

| PHY in the boot log | Device tree to boot | Timing (rxc / txc skew) |
| --- | --- | --- |
| KSZ9021 (older boards) | `dtbs/socfpga_cyclone5_de1_soc_ksz9021.dtb` (default) | 3000 / 3000 ps |
| KSZ9031 (rev F) | `dtbs/socfpga_cyclone5_de1_soc.dtb` | 1680 / 1860 ps |

With the wrong tree the link still comes up, but slowly and with little or no traffic. To choose the tree by hand, put `DE1SOC_PHY_AUTO=no` in `/etc/default/de1soc-phy`, edit the `fdt` lines in `/boot/firmware/extlinux/extlinux.conf` and reboot.

### Fixed MAC address

The board has no factory MAC address, so the first boot stores the one it is using in `/boot/firmware/uEnv.txt` as `ethaddr=…`. U-Boot reads that file on every boot and hands the address to Linux, so the router keeps giving the board the same IP. The file survives `de1soc-update`; after rewriting the card on a PC, copy your old `uEnv.txt` back to keep the address. Any U-Boot setting can go in `uEnv.txt`, one `name=value` per line.

### HPS button and LED

- **HPS\_KEY** (the one push button wired to the processor) is a power button: one press shuts Linux down cleanly. When the HPS LED stops blinking, it is safe to unplug. KEY0-KEY3 belong to the FPGA, and HPS\_RESET / HPS\_WARM\_RST reset the chip without warning Linux.
- **HPS LED** blinks a heartbeat while Linux runs.
- `sudo reboot` restarts the board without a power cycle.

## FPGA

Put a compressed `.rbf` at `fpga/default.rbf` on the boot partition and U-Boot programs it into the FPGA before Linux starts, then enables the HPS-to-FPGA bridges, as Terasic's own images do. Without that file the FPGA is left alone.

### Requirements

- **MSEL switches (SW10) = `01010`**: fast passive parallel x32 with compression, the mode in which the processor configures the FPGA. The factory setting (AS mode) loads the FPGA from the EPCQ flash instead.
- **A compressed `.rbf`**: MSEL `01010` rejects uncompressed files. From a Quartus command prompt:

```
quartus_cpf -c -o bitstream_compression=on design.sof default.rbf
```

In the Quartus GUI the same is File > Convert Programming Files, type Raw Binary File (.rbf), with Compression turned on under the .sof's Properties.

### Default design at boot

1. Copy `default.rbf` to the `fpga` folder of the boot partition: from Windows with the card in a reader, or on the board to `/boot/firmware/fpga/`.
2. Reboot. The serial console shows `Programming FPGA from fpga/default.rbf`, then `FPGA configured, bridges enabled`.
3. On `FPGA programming failed`, check the MSEL switches and compression; Linux still boots.

The kernel is started with `clk_ignore_unused`, so clocks the FPGA design uses from the HPS stay running after Linux starts.

### Devices in the default design

If the design has soft IP for Linux to drive (a UART, PIO, I2C core from Platform Designer), describe it in a device-tree overlay saved as `fpga/default.dtbo`. It is applied once Linux is up, without reprogramming the FPGA, and must contain `external-fpga-config;`. A worked example (an Altera PIO at the start of the lightweight bridge, `0xff200000`) is on the board at `/usr/local/share/de1soc/default-dtbo-example.dts`; build it with `dtc -@ -I dts -O dtb -o default.dtbo default-dtbo-example.dts`.

### Changing the design while Linux runs

| Command | Does |
| --- | --- |
| `sudo fpga-load design.rbf` | programs the FPGA through a device-tree overlay, then enables the bridges |
| `sudo fpga-load -s` | shows the FPGA manager state |
| `sudo fpga-load -r` | removes that overlay (the FPGA keeps running its design) |

`man fpga-load` covers the options, the compressed `.rbf` requirement and how it relates to the boot-time bitstream.

The same MSEL and compression rules apply. Software can also reach FPGA registers by mapping `/dev/mem` at the bridge addresses (`0xff200000` lightweight, `0xc0000000` full), as in Terasic's demos.

## Software and maintenance

Debian packages install and update with `apt` as on any Debian system, and security updates install by themselves overnight.

### Installed on top of a minimal Debian

| Area | Packages |
| --- | --- |
| Remote access | openssh-server, sudo, tmux |
| Editing and files | nano, vim, less, rsync, ncdu, file, man-db |
| Monitoring | htop, procps, lm-sensors |
| Network | iproute2, iputils-ping, curl, wget, ca-certificates |
| Development | build-essential (gcc, make), git, cmake, gdb, python3-venv |
| Board tools | device-tree-compiler (dtc), u-boot-tools, i2c-tools, usbutils |
| SDR | rtl-sdr, soapysdr-tools, soapysdr-module-rtlsdr |
| System | unattended-upgrades, systemd-zram-generator, cloud-guest-utils, whiptail |

### What runs in the background

| Feature | Setting | Where to change it |
| --- | --- | --- |
| Automatic security updates | daily | `/etc/apt/apt.conf.d/20auto-upgrades` |
| Compressed swap in RAM (zram) | half of RAM, zstd | `/etc/systemd/zram-generator.conf` |
| System log size on the card | 64 MB at most | `/etc/systemd/journald.conf.d/10-de1soc.conf` |
| Network | DHCP on Ethernet, name `de1soc.local` (mDNS) | `/etc/systemd/network/20-wired.network` |
| Ethernet device tree check | every boot; reboots once if it had to switch | `DE1SOC_PHY_AUTO=no` in `/etc/default/de1soc-phy` |
| Hardware watchdog | resets the board if Linux hangs for 30 s | `/etc/systemd/system.conf.d/10-watchdog.conf` |
| Clock | network time; time zone Etc/UTC (set `TIMEZONE=` when building) | `sudo timedatectl set-timezone <zone>` |

The board has no battery-backed clock, so the time is right only after the network time sync, a few seconds into boot.

### Serial console

A serial line does not report the terminal window's size, so the login asks the terminal for it once. After resizing the PuTTY window, type `resize`. The console announces itself as `xterm-256color`, so full-screen programs such as htop restore the screen when they exit. Kernel messages appear on the console only for errors once the system is up; everything is in `dmesg` and `journalctl`.

### Tailscale and other VPNs

The kernel has what VPN software needs: the TUN device, policy routing, and nftables with connection tracking and NAT (iptables works through its nft back end, the Debian 13 default). Tailscale publishes packages for 32-bit ARM Debian 13, so it installs with its own script:

```
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```

`tailscale up` prints a link to sign the board in to your tailnet. After that the board is reachable by its Tailscale name from your other devices, also over SSH. Tailscale is not part of the image; remove it with `sudo apt purge tailscale`.

## Updating in place

A new build arrives as an update bundle, `de1soc-update-<version>.tar`, which the board installs over the network with `de1soc-update`; the card stays in the board. Debian packages keep updating through `apt` as usual.

| Updated by the bundle | Kept as it is |
| --- | --- |
| U-Boot (written last, read back and verified) | your files, users, passwords, SSH host keys |
| Kernel, device trees, kernel modules | packages you installed, network settings |
| DE1-SoC scripts and settings | `uEnv.txt` (MAC address) and `fpga/` (default design) |
| Debian packages a new version adds | the kernel and the `previous` entry, when the bundle carries the kernel already installed |

### Steps

1. On your PC, copy the bundle to the board (Windows PowerShell has `scp` built in):

```
scp de1soc-update-<version>.tar debian@de1soc.local:
```

2. On the board, check it, then install it:

```
sudo de1soc-update --check de1soc-update-<version>.tar
sudo de1soc-update de1soc-update-<version>.tar
sudo reboot
```

The check verifies the bundle's checksums and the card layout and changes nothing. The installed version is in `/etc/de1soc-version`; `man de1soc-update` and `de1soc-update --help` describe the tool.

The installed `de1soc-update` always hands the work over to the copy inside the bundle, so each release installs with its own, current updater. Two kinds of boards have to start that copy by hand, once: a board running an image from before 2026.12.13 (it has no `de1soc-update` yet), and a board on 2026.12.13 (its updater predates the handover):

```
tar xf de1soc-update-<version>.tar
sudo ./de1soc-update-<version>/de1soc-update de1soc-update-<version>.tar
sudo reboot
```

### If the new kernel does not start

The kernel and device trees that were running before the update stay on the card. Watch the serial console at power-on: the boot menu shows `debian` and `previous` for 3 s; type `2` and Enter to start the previous kernel. The bootloader has no such fallback, which is why it is verified before the update finishes; if a board ever stops before the menu, rewrite the card on a PC.

U-Boot settings saved at its `=>` prompt with `saveenv` are cleared by an update so the new defaults apply. Put lasting U-Boot settings in `uEnv.txt` instead.

## SDR

An RTL-SDR dongle in the board's USB port works with the `rtl-sdr` tools straight away, and `rtl_tcp` can stream it to SDR software on your PC. The kernel's DVB TV-tuner drivers are left out on purpose, so nothing claims the dongle first and no blacklisting is needed. The `debian` user is in the `plugdev` group, which may open the dongle.

| Task | Command |
| --- | --- |
| Check the dongle | `rtl_test -t` |
| Stream to SDR#, GQRX, SDR++ on the PC | `sudo systemctl start rtl_tcp`, then connect to `de1soc.local:1234` |
| Stream at every boot | `sudo systemctl enable --now rtl_tcp` |
| Sample rate, gain, port | `RTL_TCP_OPTS` in `/etc/default/rtl_tcp`, e.g. `-s 2048000 -g 30` |
| List SoapySDR devices | `SoapySDRUtil --find` |

`rtl_tcp` is off by default because anyone on your network could use the dongle while it runs.

## Troubleshooting

Most problems show on the serial console (mini-USB UART, 115200 8N1); keep a log of the boot when asking for help.

| What you see | Cause | What to do |
| --- | --- | --- |
| Nothing at all on the serial console | card not read, or wrong COM port | check the COM port in Device Manager; rewrite the card |
| `mmc block read error` after `U-Boot SPL` | bootloader not where SPL looks for it | rewrite the card; do not repartition it by hand |
| U-Boot stops at the `=>` prompt | boot command missing (settings saved with `saveenv` on an old card) | type `env default -a; saveenv; boot` |
| `FPGA programming failed` | MSEL not `01010`, or `.rbf` not compressed | see FPGA; Linux still boots |
| Kernel starts, then stops at `Waiting for root device` | root partition not found | check the card in a PC; rewrite it |
| Ethernet link up late (about 20 s) or no traffic | wrong PHY device tree | `de1soc-phy --show`; see Board specifics, Ethernet PHY |
| `de1soc.local` not found from the PC | mDNS blocked on the PC or network | use the IP from `ip -4 a`; check the PC's firewall |
| `Login incorrect` with characters like `^[[85;317R` | the terminal answered a size query at the prompt | press Enter for a fresh prompt and log in again |
| htop and editors use only part of the window | serial line cannot report the window size | type `resize` |
| htop's last screen stays after quitting | console type `vt220` on images before 2026.12.14 | update to 2026.12.14 or later |
| Board restarts by itself, no shutdown messages | the watchdog reset a hung system | `journalctl -b -1 -e` shows the end of the boot before |
| `reboot: command not found` | system commands need root | `sudo reboot` |
| Clock shows a 2026-04 date | network time not synced yet | wait for the network; `timedatectl` shows the state |
| New kernel does not boot after an update | a fault in the new kernel or device tree | pick `previous` in the boot menu (Updating in place) |

## Build reference

Release 2026.12.15 is upstream source plus 7 patches, all in `patches/` of this repository; nothing comes from Terasic or Altera binaries. The kernel's name ends in its own build tag (20261215), which changes only when the kernel does; a release with the same tag leaves the boards' kernel as it is.

| Component | Version | Source | Changes |
| --- | --- | --- | --- |
| U-Boot | 2026.10-00003 | v2026.10 release (github.com/u-boot/u-boot) | 3 patches, below |
| Linux kernel | 7.3.8-de1soc-20261215 | v7.3.8 stable tag (Greg Kroah-Hartman's stable tree) | 4 patches + `de1soc.config` on top of `socfpga_defconfig` |
| Debian | 13.8 "trixie", armhf | deb.debian.org, built with debootstrap (minbase) | packages and settings listed under Software and maintenance |
| Compiler | GCC 13.3 (arm-linux-gnueabihf) | Ubuntu 24.04 cross toolchain |  |

### U-Boot patches

| Patch | Why |
| --- | --- |
| 0001 fix raw-sector offset guard | In 2026.10 the Cyclone V offset code depends on a config name that no longer exists, so SPL reads its own copy instead of U-Boot proper and stops with `mmc block read error`. |
| 0002 boot automatically | The DE1-SoC configuration has no boot command and stops at the `=>` prompt. |
| 0003 uEnv.txt and FPGA load | Imports `uEnv.txt`, programs `fpga/default.rbf` and enables the bridges before booting, as Terasic's images do. |

### Kernel patches

| Patch | Why |
| --- | --- |
| 0001 add Terasic DE1-SoC device tree | Mainline has none for this board. |
| 0002 KSZ9031 default, KSZ9021 variant | Two PHY generations need different RGMII skews. |
| 0003 reboot clock fix and configfs overlays | From Altera's socfpga-6.18.53-lts kernel: reboot without a hang, and device-tree overlays loadable from user space. |
| 0004 HPS\_KEY as power key | The HPS button shuts the system down cleanly. |

Notable settings in `de1soc.config`: all 1 GB as low memory (`VMSPLIT_2G`), FPGA manager, bridges and regions, zram with zstd, the options systemd 257 needs, TUN and policy routing for VPNs, nftables with conntrack and NAT (as modules), the HPS watchdog, and no DVB/media drivers so RTL-SDR dongles stay free.

### Not covered

No graphical desktop and no VGA output from Linux; Terasic's framebuffer designs need the Altera VIP driver, which is not in this kernel.
