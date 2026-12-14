Default FPGA design for the DE1-SoC
===================================

Put your design here as  default.rbf  and U-Boot programs it into the FPGA
before Linux starts, then enables the HPS<->FPGA bridges - the same flow as
Terasic's own SD card images. Without a default.rbf, the FPGA is left alone.
This folder is on the FAT boot partition, so you can change the design from
Windows with the card in a reader, or from Linux at /boot/firmware/fpga/.

1. MSEL switches (SW10) must be 01010 (MSEL[4:0]): FPP x32 with
   compression, the mode in which the HPS configures the FPGA.
   (The factory setting is AS mode, which configures the FPGA from the
   EPCQ flash instead.)

2. The .rbf must be COMPRESSED (MSEL 01010 rejects uncompressed files).
   From a Quartus command prompt:
       quartus_cpf -c -o bitstream_compression=on design.sof default.rbf
   or in Quartus: File > Convert Programming Files, Raw Binary File (.rbf),
   select the .sof, Properties > Compression on.

3. Copy default.rbf into this folder and reboot. The serial console shows
       Programming FPGA from fpga/default.rbf
       FPGA configured, bridges enabled
   If it says "FPGA programming failed", check 1 and 2; Linux still boots.

Optional: default.dtbo
----------------------
If the design has soft IP that Linux should drive (UART, GPIO, I2C ... in
Platform Designer), describe it in a device-tree overlay, compile it to
default.dtbo and put it here. It is applied at boot after Linux is up.
Because U-Boot already programmed the FPGA, the overlay must say so with
external-fpga-config; an example is /usr/local/share/de1soc/default-dtbo-example.dts
on the board.

Changing the design without rebooting: from Linux,  sudo fpga-load design.rbf
(same MSEL and compression rules).
