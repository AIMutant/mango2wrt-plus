# 21. GL.iNet's firmware, looked at from the dumps

What the backup of a Mango 2 with GL's firmware ([1. Back up](01-backup.md)) shows about the boot loader, the flash and GL's firmware, how it was read, and which of GL's ideas could come to this image. Done on 2026-12-19 with the dumps of one unit (GL firmware on OpenWrt 22.03.4, kernel 5.10.176), only by reading the files; nothing was run from them and nothing was written to a router. Not a copy of GL's code: names and sizes of files are facts, the ideas at the end are described in our own words and would be written from scratch.

> [!WARNING]
> **Never share the dumps.** Besides the MAC addresses and the radio calibration, the `factory` partition holds GL's identity of the device: text fields such as a device ID, a DDNS name and a serial number, and a **certificate with its private key** for GL's cloud. Whoever has the file can pose as your router towards GL's services. `scripts/collect-dumps.sh` keeps the raw partitions out of git for that reason; keep them only on your own disks, and nowhere else. This page names where things are, never their values.

## The flash at a glance

| Partition | Size | What the dump holds |
|---|---|---|
| `fip` / u-boot (NOR) | 512 KiB | MediaTek SPL (40 KB) and an LZMA-packed **U-Boot 2025.04-rc3** for mt7621, built by GL on 2026-08-10 |
| `u-boot-env` (NOR) | 64 KiB | only zeros: U-Boot runs on its built-in defaults |
| `factory` (NOR) | 64 KiB | radio calibration, MAC addresses, GL's device identity (below) |
| `log` (NOR) | 256 KiB | erased (all `0xff`); on GL's firmware the target of `kmod-mtdoops`, a crash log that survives a reboot |
| `CFG` (NOR) | 128 KiB | only zeros |
| `ubi` (NAND) | 128 MiB | volumes `kernel` (24 blocks), `rootfs` (270), `rootfs_data` (662); this dump stops after 374 of 1024 erase blocks |

The NOR layout agrees with our device tree and with GL's own pull request to OpenWrt ([11. Hardware](11-hardware-and-layout.md#comparison-with-glinets-upstream-device-tree)).

### factory

| Offset | Content |
|---|---|
| `0x0000`–`0x3fff` | MT7615 EEPROM: calibration of both bands, starts with the chip ID `7615` |
| `0x4000` | the MAC address of the board (WAN), the others derived from it |
| `0x4010`–`0x407f` | five text fields of GL's identity (by GL's tools: DDNS name, device ID, serial number and the like; only their lengths were looked at) |
| from `0x5000` | a PEM certificate and a PEM private key (GL's cloud) |

OpenWrt reads only the calibration and the MAC address; the partition is read-only in our device tree, so nothing of this image can change it.

## U-Boot

The boot loader is MediaTek's U-Boot for OpenWrt routers (the `mtk-openwrt` flavour) with a few GL additions. Found in the unpacked binary:

- **Web failsafe** on `http://192.168.1.1` (U-Boot's own address; it uses `192.168.1.2` as TFTP server). Pages: `upload.html`, `flashing.html`, `fail.html` for the firmware, `uboot.html` for **the boot loader itself**, `version`. How to reach it and use it: [3. U-Boot web recovery](03-flash.md#if-the-router-does-not-boot-u-boot-web-recovery). Do not use the boot loader page: a wrong file there makes the router a brick that only a SPI programmer revives.
- **Reset button at power-on:** the GL command `glbtn` checks it and starts the web failsafe.
- **Boot menu** on the serial console (115200 baud, `bootdelay` 2 s, the prompt says *Enter "gl" to stop autoboot*): start the system, upgrade firmware, upgrade boot loader, upgrade single image, load an image, start the web failsafe, change the boot configuration; also TFTP, Xmodem, Ymodem and Kermit.
- **Partitions** as U-Boot sees them: `nor0:512k(fip),64k(u-boot-env),64k(factory),256k(log),128k(CFG);spi-nand0:-(ubi)`. It attaches UBI and boots the volume `kernel`, which is what `KERNEL_IN_UBI` in our image definition produces.

Nothing here has to change for this image: it boots OpenWrt as it is, and the failsafe works whatever is on the NAND.

## GL's firmware from an incomplete dump

The NAND dump of this unit stops early: the `kernel` volume is not in it at all, the `rootfs` volume only with its last 23 of 270 blocks. That is enough for a file list. squashfs keeps its inode and directory tables at the end of the image, and both were complete. `scripts/stock-dump-files.py` puts the UBI blocks in order, finds the xz-packed metadata blocks, parses the inode table (block size 256 KiB) up to where it ends, takes the rest as the directory table and walks the tree:

```sh
$ python3 scripts/stock-dump-files.py GL-MG1300.mtd5-ubi.bin files.txt
volume 0 kernel: 0 logical blocks in the dump
volume 1 rootfs: 23 logical blocks in the dump
volume 2 rootfs_data: 27 logical blocks in the dump
block size 262144, 4574 inodes, 4573 paths
```

It needs the metadata xz-packed, as OpenWrt's and GL's images have it (single raw blocks are fine, a table stored all raw is not found), and keeps the newer of two copies of a UBI block. The result: every file with its size and every link, but no content (the data blocks are in the part of the volume that is missing). A complete dump, or GL's firmware file from [dl.gl-inet.com](https://dl.gl-inet.com/router/mg1300/stable), would give the contents too. `rootfs_data` (the owner's settings) was not looked at.

### What GL's firmware is made of

- OpenWrt 22.03.4, kernel 5.10.176, `opkg`; 450 packages, 148 of them kernel modules; about 100 MiB of files unpacked.
- **GL's SDK:** more than 100 packages `gl-sdk4-*` with a web interface of its own (`/www`, served by nginx with Lua, `oui`), and kernel modules of GL's own: `hw-info`, `usb-control` (GPIO 15), `repeater`, `kmwan` (multi-WAN), `mpflow_statistics` (traffic per device), `black_white_list`, `parental-control`, `dns-mark`, `tertf`.
- The three largest programs are Go binaries: `tailscaled` (19 MB), `dnscrypt-proxy` (13.5 MB), `dnsproxy` (12.3 MB). That is a large part of why GL's firmware needs the RAM it needs.
- **Wi-Fi firmware:** `mt7615_cr4.bin`, `mt7615_n9.bin`, `mt7615_rom_patch.bin` have exactly the sizes of the files OpenWrt and linux-firmware ship. Nothing newer to take over.
- **The slide switch** (`/etc/rc.button/switch`, `/etc/gl-switch.d/`): VPN, WireGuard, OpenVPN, repeater, Wi-Fi, LEDs and GL's GoodPAS.
- **Tuning** that GL adds on top of OpenWrt: zram swap (`/etc/init.d/zram`), IRQ and packet steering (`irq-smp-affinity`, `set-irq-affinity`, hotplug `20-smp-packet-steering`, `99-wireguard-irq`, `99-ovpn-irq`, `99-tethering-irq`), MediaTek hardware NAT (`mtk-hwnat-post`, `01-mtk-acceleration`), a USB 3 switch-off (`usb3_disable`, `check_usb3.sh`), a TX power setup (`gl-txpower-init`), random BSSIDs (`03_gl_random-bssid`), IPv6 off by default (`99-disable-ipv6.conf`), a crash log (`gl_crash_log`, `kmod-mtdoops`).
- The script `/etc/init.d/sysctl` is 114 bytes longer than OpenWrt 22.03's, which sets `vm.min_free_kbytes` to 16 MB on a 128 MB board. The official firmware file shows why: see below.

## What could come to mango2wrt-plus

Measured against what this image has. Each would be an issue of its own, written from scratch, generic for every user, and off by default where it changes behaviour.

| GL's idea | Here now | Assessment |
|---|---|---|
| zram swap: compressed swap in RAM | none | **worth testing** ([#200](../../../issues/200)) with [#198](../../../issues/198): OpenWrt has `zram-swap`; more usable memory for little CPU |
| Traffic per device (`mpflow_statistics`) | dashboard per uplink | **candidate** ([#201](../../../issues/201)): byte counters per MAC with nftables, shown on *Devices*; no kernel module needed |
| Random BSSID of the router's own Wi-Fi | fixed BSSID | **candidate, privacy** ([#202](../../../issues/202)): a travel router with a fixed address can be recognised from place to place |
| Wi-Fi on/off as a function of the slide switch | guest Wi-Fi, uplink, LEDs, VPN | **candidate, small** ([#203](../../../issues/203)): one more choice for **Function** |
| USB 3 off to protect 2.4 GHz | none | **worth testing** ([openwrt-mango2 #8](https://github.com/AIMutant/openwrt-mango2/issues/8)): USB 3 is known to disturb 2.4 GHz, and here the Wi-Fi uplink runs on 2.4 GHz; an option, measured with a stick plugged in |
| IRQ and packet steering for WireGuard | OpenWrt's default | **worth measuring** ([#204](../../../issues/204)): tunnel throughput with OpenWrt's `packet_steering` and IRQ affinity on the four threads of the MT7621 |
| Hardware NAT (MediaTek PPE) | off | **worth measuring** ([#205](../../../issues/205)): OpenWrt's `flow_offloading_hw`; has to work with the kill switch, the VPN exceptions and mwan3 first |
| DDNS for the WireGuard server | an address typed in | candidate ([#206](../../../issues/206)): OpenWrt's `ddns-scripts`, a field on the WireGuard server card |
| Crash log in the `log` partition | none | later ([openwrt-mango2 #9](https://github.com/AIMutant/openwrt-mango2/issues/9)): needs the partition writable in the device tree, a change to openwrt-mango2 |
| OpenVPN client (`ovpn-dco`) | WireGuard only | later ([#207](../../../issues/207)): many providers offer only OpenVPN; RAM and size to be checked |
| Internet times per device (parental control) | block by hand, schedule for Wi-Fi | candidate ([#208](../../../issues/208)): the schedule for single devices |
| USB stick as network share (`ksmbd`) | none | optional package, not built in ([#209](../../../issues/209)) |
| IPv6 off by default | OpenWrt's default (on) | no: OpenWrt's IPv6 works; the kill switch covers IPv6 |
| GL's cloud, `rtty`, P2P daemon, GoodPAS, `fullconenat`, `mptun` | – | no: GL services, or kernel parts that OpenWrt does not have |
| Tailscale, `dnscrypt-proxy`, `dnsproxy` | left out | no: Go binaries of 12–19 MB each; for Tailscale see [7. Packages](07-packages.md) |

## GL's official firmware file

GL publishes its firmware for the MG1300 on its download centre; the page is a web app, the list comes as JSON from GL's firmware API with a SHA256 for each file. Version 4.11.2 (November 2026, a security update) is a sysupgrade tar with `kernel` (2.9 MB) and `root` (a 34 MB squashfs), the same format as OpenWrt's. Its `root` ends byte for byte like the rootfs volume in the dump: the dumped unit ran 4.11.2, and the file list above is that version's. It is still OpenWrt 22.03.4 underneath.

Read locally, never copied; what the scripts do, in our words:

| Topic | What GL does on the MG1300 | Issue |
|---|---|---|
| Memory reserve | `vm.min_free_kbytes` = **4096** for this board (OpenWrt: 16384), about 12 MB more usable RAM | [#198](../../../issues/198) |
| zram | size half the RAM, lz4, both settable in `system` | [#200](../../../issues/200) |
| USB 3 off | no device tree change: the USB 3 root hub port is disabled in sysfs (`usbN-portM/disable`), a device then comes up as USB 2; on again with `0` and a power cycle of the port. Works on OpenWrt's 6.12 kernel as well, so it fits mango2wrt-plus | [openwrt-mango2 #8](https://github.com/AIMutant/openwrt-mango2/issues/8) |
| WireGuard and CPUs | only while a WireGuard interface is up: fixed receive steering (RPS) per interface, the tunnel on one CPU thread, the uplink on another; the two Wi-Fi IRQs on CPU 2 and 3 | [#204](../../../issues/204) |
| Random BSSID | a locally administered unicast address, drawn once at first boot, kept | [#202](../../../issues/202) |
| Slide switch | functions: VPN, WireGuard, OpenVPN, Wi-Fi, repeater, LED, GoodPAS | [#203](../../../issues/203) |

## How it was done

1. **U-Boot:** the u-boot partition holds two legacy uImages (`27 05 19 56`), the SPL and U-Boot compressed with LZMA; Python's `lzma` unpacks the second, `strings` does the rest.
2. **Environment, log, CFG:** checked for a valid CRC and for content: none.
3. **factory:** a map of the bytes that are not `0xff`, the chip ID at offset 0, text fields only by length and kind, PEM blocks only by their `BEGIN`/`END` lines.
4. **UBI and squashfs:** `scripts/stock-dump-files.py`, above. It prints nothing from `factory` and nothing from `rootfs_data`.
5. **Compared** with OpenWrt 22.03.4's `base-files`, with OpenWrt's MT7615 firmware files and with this image.
6. **The firmware file:** checked against GL's SHA256, the tar listed before unpacking (no absolute paths), `unsquashfs` on `root`; scripts only read, nothing run.

Open: the comparison with a running Mango 2 on this image (IRQs, offloading, memory).
