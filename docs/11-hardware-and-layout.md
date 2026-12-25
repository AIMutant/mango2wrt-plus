# 11. Hardware and repository layout

## The board

The dumps in `dumps/` were taken from a running unit on GL firmware 4.x with `scripts/collect-dumps.sh`. The Mango 2 shares its MT7621 SoC and MT7615E radio with the GL-MT1300 (Beryl), and the factory partition uses the same layout: radio calibration at `0x0` and the base MAC at `0x4000`, with WAN on the base MAC and LAN on base + 1. The radio runs in DBDC mode, so one MT7615 serves both 2.4 GHz and 5 GHz.

The flash is where it differs. The Beryl boots from 32 MB of SPI-NOR, while the Mango 2 has a 2 MB SPI-NOR (1 MB partitioned for U-Boot, its environment, the factory data and two GL partitions `log` and `CFG`), plus a 128 MB SPI-NAND on the second chip select that is one big UBI device. GL's firmware already uses the standard OpenWrt UBI layout (`kernel`, `rootfs`, `rootfs_data` volumes) with an LZMA uImage in the `kernel` volume, which is exactly what `$(Device/nand)` with `KERNEL_IN_UBI` produces, so GL's U-Boot boots it as is. The LEDs are active low on this board, unlike the Beryl, and GPIO 12 has to be driven high to power the USB port.

Every partition on the NOR is marked read-only in the device tree. The image only ever writes to the UBI device, so U-Boot and the factory data stay untouched.


## Related devices and links

| Device | Link | How it relates |
|---|---|---|
| **Mango 2 (GL-MG1300)**, this board | [GL.iNet product page](https://www.gl-inet.com/products/gl-mg1300), [GL.iNet user guide](https://docs.gl-inet.com/router/en/4/user_guide/gl-mg1300/) | No page in the OpenWrt Table of Hardware yet; [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) carries the device support. |
| **Beryl (GL-MT1300)** | [OpenWrt Table of Hardware: GL-MT1300 v1](https://openwrt.org/toh/gl.inet/gl-mt1300_v1) | Same MT7621A SoC and MT7615 radio, officially supported by OpenWrt. The Mango 2's factory data layout follows it; the flash differs (Beryl: 32 MB NOR, Mango 2: 2 MB NOR plus 128 MB NAND). |
| **Mango (GL-MT300N-V2)** | [OpenWrt Table of Hardware: GL-MT300N V2](https://openwrt.org/toh/gl.inet/gl-mt300n_v2) | The older Mango that the Mango 2 replaces. Different hardware (MT7628, 2.4 GHz only, 100 Mbit/s Ethernet), so its images do not fit. |
| **Beryl AX (GL-MT3000)** | [OpenWrt Table of Hardware: GL-MT3000](https://openwrt.org/toh/gl.inet/gl-mt3000) | A different platform (MT7981B), mentioned because it is the usual example of running vanilla OpenWrt on a GL.iNet travel router. |

Do not flash images of these devices on the Mango 2.


## Comparison with GL.iNet's upstream device tree

GL.iNet submitted its own support to OpenWrt as [openwrt/openwrt#24886](https://github.com/openwrt/openwrt/pull/24886) (compared at commit `e507084`, open, targets OpenWrt `main` with kernel 6.18). The device tree of openwrt-mango2 ([`mt7621_glinet_gl-mg1300.dts`](https://github.com/AIMutant/openwrt-mango2/blob/main/target/linux/ramips/dts/mt7621_glinet_gl-mg1300.dts)) agrees with it on the parts that decide whether the board works, and differs in the details below. Nothing here was tried on hardware.

| Item | openwrt-mango2 | GL.iNet PR | Note |
|---|---|---|---|
| Compatible, LEDs, reset and switch key (GPIO 14, 13, 18, 16) | same | same | – |
| MAC layout (base at `factory` 0x4000: WAN +0, LAN +1, 2.4 GHz +2, 5 GHz +3) | same | same | confirms the revert of the 5 GHz MAC change (#15, #22) |
| NOR layout (u-boot, u-boot-env, factory, log, CFG) and NAND `ubi` | same | same | UBI `reg` is `0x8000000` here, `0x0 0x0` there; both mean the whole chip |
| USB power, GPIO 12 | `gpio-export` named `usb_power`, starts high | `gpio-export` named `usb_power`, starts high | same as upstream; `mg1300-usb-power off/on/cycle` switches the port ([#26](../../../issues/26)) |
| `usb-control` input, GPIO 15 | logged as `BTN_1`; on GL's firmware it signals "device plugged in" (#8) | not described | only here |
| SPI-NOR clock | 25 MHz, `num-cs = <2>` | 50 MHz, no `num-cs` | 25 MHz is the conservative value; 50 MHz should be tested before adopting |
| `log` and `CFG` partitions | read-only | writable | read-only protects GL's data in `CFG` |
| `IMAGE_SIZE` | 122880k | 129024k | ours leaves more room for bad blocks |
| Kernel patch for the EON EN25QE16A NOR chip | none | adds a named entry for the chip | the flash is read through its JEDEC/SFDP data without it; not checked whether 6.12 needs the patch |
| Wi-Fi chip name | MT7615E | "MT7615D" | the same `mt7615e` driver either way |

The follow-ups from this comparison are done ([#26](../../../issues/26)).

What the boot loader and GL's firmware contain, read from the dumps: [21. GL.iNet's firmware, looked at from the dumps](21-stock-firmware-analysis.md).

## board.json in RAM

OpenWrt's `wifi-detect` rewrote `/etc/board.json` on flash at least twice on every boot, and a power cut during such a write could leave an empty file, after which Wi-Fi no longer came up. For a travel router that is often just unplugged this matters. openwrt-mango2 carries the two upstream commits that fix it (from openwrt/openwrt `220bdab34e25` and `0a91f73d5336`, not in 25.12.7 yet), as commits of its tree: the board data lives in `/etc/board-base.json`, `/etc/board.json` is a link to `/tmp/sysinfo/board.json` in RAM, and only the RAM copy is rewritten. `mg1300-selftest` checks it. `board.json` and `board-base.json` are not kept across a sysupgrade, they are made again at the first boot. They go away when openwrt-mango2 moves to an OpenWrt release that has them.

## USB port power and GPIO 15

Measured on GL's firmware 4.11.2 ([#8](../../../issues/8)): GPIO 15 (`usb-control`, input, active low) reads `hi` with nothing plugged in and `lo` as soon as something is connected. That includes a cable that only carries power (no USB device shows up in the USB tree). GL's `usb-control` driver reacts to the edge: it sets the power GPIO 12 (`usb_power`) to 0 right after the unplug and back to 1 about four seconds after the plug-in, and a hotplug script then reloads the USB 3 setting. It is a presence signal, not an over-current flag.

This image switches GPIO 12 on at boot and leaves it on; it does not switch it by itself and only logs GPIO 15 as `BTN_1`. `mg1300-usb-power off`, `on` and `cycle [seconds]` switch the port by hand, for instance to reset a hung USB device (unmount storage first). Not measured yet: how a high load behaves (the first attempts were made with a weak power source and a bad cable, which caused unrelated reboots). If you power an NVMe case or a similar load from the port, use a proper power supply.

## Layout

The device support lives in **[openwrt-mango2](https://github.com/AIMutant/openwrt-mango2)**: the OpenWrt source tree of the release with the commits the Mango 2 needs (image definition, device tree, the board.json backport, the mt76 patches) and its packages `mango2-tools` (`mg1300-selftest`, `mg1300-hwtest`, `mg1300-usb-power`), `gl-upgrade` with its LuCI page, `mango2-feed` and `mango2-release`. Every release of it carries both images (plain and TravelWrt) and a small package feed; kernel modules come from OpenWrt's own feed.

This repository, **TravelWrt**, holds only the travel-router functions, as apk packages:

| Package | What |
|---|---|
| `travelwrt` | the services and commands (`travelwrt-*`), first-boot defaults, `/etc/config/travelwrt`; on any router with OpenWrt 25.12 |
| `luci-app-travelwrt` | start page, easy view, all pages of this image, dashboard cards |
| `luci-theme-controlroom` | the theme |
| `travelwrt-sniffer`, `luci-app-travelwrt-sniffer` | the capture helper and its page |
| `mango2-travel`, `luci-app-mango2`, `mango2-sniffer`, `luci-app-mango2-sniffer`, `mango2-plus` | empty transition packages with the [earlier names](18-packages-in-detail.md#earlier-package-names) |
| `travelwrt-mango2` | GL-MG1300 only: pulls in all of the above, the travel-router package set and the online upgrade (`gl-upgrade`, its check every 6 hours and its status card); points the online upgrade to the TravelWrt images of openwrt-mango2 and apk to this repository's feed, with their keys (instead of `mango2-release`) |

The files stay in one tree, `rootfs/`, as they are on the router (the tests use it); `packages/<name>/files.list` says which paths each package installs, and `tests/packages.sh` checks that every file is in exactly one package. `packages/plus.mk` gives them their version from the release tag (`v25.12.7-mg1300.1` becomes `25.12.7.1`, `v25.12.7-mg1300.2-rc1` becomes `25.12.7.2_rc1`, so apk upgrades in the right order, also across OpenWrt releases).

`install.sh` is the installer for routers with openwrt-mango2 ([way A](03-flash.md#way-a-the-installer)); every release copies it to the feed, `tests/install.sh` runs it against a fake root.

`build.sh` downloads OpenWrt's SDK of the release in `OPENWRT_REF` (checked against OpenWrt's `sha256sums`) and builds the packages with it: they hold only files, so any SDK of the release fits. No OpenWrt build, a few minutes. The images are made by openwrt-mango2 (`mango2/travelwrt.sh` there) with the ImageBuilder of its own build: `configs/packages.txt` and `configs/modules.txt` of this repository, `travelwrt-mango2` in place of `mango2-release`; packages that openwrt-mango2 does not carry come from the official OpenWrt feeds of the same release, TravelWrt's from its feed. A fix to the device support goes to openwrt-mango2.

`scripts/collect-dumps.sh` pulls the board details off a running unit over SSH and only reads from it. The text dumps get committed (with unit MACs and SSIDs sanitized); the raw partitions go in `dumps/mtd/`, which is ignored because the `factory` partition holds the MAC addresses and radio calibration. Keep a copy of `dumps/mtd/` somewhere safe before flashing anything, since nothing else can replace it.
