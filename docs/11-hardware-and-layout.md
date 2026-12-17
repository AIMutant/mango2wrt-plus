# Hardware, related devices and layout of this repository

## The board

The dumps in `dumps/` were taken from a running unit on GL firmware 4.x with `scripts/collect-dumps.sh`. The Mango 2 shares its MT7621 SoC and MT7615E radio with the GL-MT1300 (Beryl), and the factory partition uses the same layout: radio calibration at `0x0` and the base MAC at `0x4000`, with WAN on the base MAC and LAN on base + 1. The radio runs in DBDC mode, so one MT7615 serves both 2.4 GHz and 5 GHz.

The flash is where it differs. The Beryl boots from 32 MB of SPI-NOR, while the Mango 2 has a 2 MB SPI-NOR (1 MB partitioned for U-Boot, its environment, the factory data and two GL partitions `log` and `CFG`), plus a 128 MB SPI-NAND on the second chip select that is one big UBI device. GL's firmware already uses the standard OpenWrt UBI layout (`kernel`, `rootfs`, `rootfs_data` volumes) with an LZMA uImage in the `kernel` volume, which is exactly what `$(Device/nand)` with `KERNEL_IN_UBI` produces, so GL's U-Boot boots it as is. The LEDs are active low on this board, unlike the Beryl, and GPIO 12 has to be driven high to power the USB port.

Every partition on the NOR is marked read-only in the device tree. The image only ever writes to the UBI device, so U-Boot and the factory data stay untouched.


## Related devices and links

| Device | Link | How it relates |
|---|---|---|
| **Mango 2 (GL-MG1300)**, this board | [GL.iNet product page](https://www.gl-inet.com/products/gl-mg1300), [GL.iNet user guide](https://docs.gl-inet.com/router/en/4/user_guide/gl-mg1300/) | I found no page for it in the OpenWrt Table of Hardware yet; this repository carries the device support. |
| **Beryl (GL-MT1300)** | [OpenWrt Table of Hardware: GL-MT1300 v1](https://openwrt.org/toh/gl.inet/gl-mt1300_v1) | Same MT7621A SoC and MT7615 radio, officially supported by OpenWrt. The Mango 2's factory data layout follows it; the flash differs (Beryl: 32 MB NOR, Mango 2: 2 MB NOR plus 128 MB NAND). |
| **Mango (GL-MT300N-V2)** | [OpenWrt Table of Hardware: GL-MT300N V2](https://openwrt.org/toh/gl.inet/gl-mt300n_v2) | The older Mango that the Mango 2 replaces. Different hardware (MT7628, 2.4 GHz only, 100 Mbit/s Ethernet), so its images do not fit. |
| **Beryl AX (GL-MT3000)** | [OpenWrt Table of Hardware: GL-MT3000](https://openwrt.org/toh/gl.inet/gl-mt3000) | A different platform (MT7981B), mentioned because it is the usual example of running vanilla OpenWrt on a GL.iNet travel router. |

Do not flash images of these devices on the Mango 2.


## Comparison with GL.iNet's upstream device tree

GL.iNet submitted its own support to OpenWrt as [openwrt/openwrt#24886](https://github.com/openwrt/openwrt/pull/24886) (compared at commit `e507084`, open, targets OpenWrt `main` with kernel 6.18). Our `files/mt7621_glinet_gl-mg1300.dts` agrees with it on the parts that decide whether the board works, and differs in the details below. Nothing here was tried on hardware.

| Item | This repository | GL.iNet PR | Note |
|---|---|---|---|
| Compatible, LEDs, reset and switch key (GPIO 14, 13, 18, 16) | same | same | |
| MAC layout (base at `factory` 0x4000: WAN +0, LAN +1, 2.4 GHz +2, 5 GHz +3) | same | same | confirms the revert of the 5 GHz MAC change (#15, #22) |
| NOR layout (u-boot, u-boot-env, factory, log, CFG) and NAND `ubi` | same | same | UBI `reg` is `0x8000000` here, `0x0 0x0` there; both mean the whole chip |
| USB power, GPIO 12 | `gpio-export` named `usb_power`, starts high (was a `gpio-hog` up to rc2) | `gpio-export` named `usb_power`, starts high | same as upstream; `mg1300-usb-power off/on/cycle` switches the port ([#26](../../../issues/26)) |
| `usb-control` input, GPIO 15 | logged as `BTN_1`; on GL's firmware it signals "device plugged in" (#8) | not described | only here |
| SPI-NOR clock | 25 MHz, `num-cs = <2>` | 50 MHz, no `num-cs` | 25 MHz is the conservative value; 50 MHz should be tested before adopting |
| `log` and `CFG` partitions | read-only | writable | read-only protects GL's data in `CFG` |
| `IMAGE_SIZE` | 122880k | 129024k | ours leaves more room for bad blocks |
| Kernel patch for the EON EN25QE16A NOR chip | none | adds a named entry for the chip | the flash is read through its JEDEC/SFDP data without it; not checked whether 6.12 needs the patch |
| Wi-Fi chip name | MT7615E | "MT7615D" | the same `mt7615e` driver either way |

Open follow-ups are in [#11](../../../issues/11) and [#26](../../../issues/26).

## board.json in RAM

OpenWrt's `wifi-detect` rewrote `/etc/board.json` on flash at least twice on every boot, and a power cut during such a write could leave an empty file, after which Wi-Fi no longer came up. For a travel router that is often just unplugged this matters. The image carries the two upstream commits that fix it (`patches/0100` and `0101`, from openwrt/openwrt `220bdab34e25` and `0a91f73d5336`, not yet in 25.12): the board data lives in `/etc/board-base.json`, `/etc/board.json` is a link to `/tmp/sysinfo/board.json` in RAM, and only the RAM copy is rewritten. `mg1300-selftest` checks it. `board.json` and `board-base.json` are not kept across a sysupgrade, they are made again at the first boot. The patches go away when the image moves to a release that has the commits ([docs/12](12-building-ci-tests.md#staying-in-sync-with-the-original)).

## USB port power and GPIO 15

Measured on GL's firmware 4.11.2 ([#8](../../../issues/8)): GPIO 15 (`usb-control`, input, active low) reads `hi` with nothing plugged in and `lo` as soon as something is connected. That includes a cable that only carries power (no USB device shows up in the USB tree). GL's `usb-control` driver reacts to the edge: it sets the power GPIO 12 (`usb_power`) to 0 right after the unplug and back to 1 about four seconds after the plug-in, and a hotplug script then reloads the USB 3 setting. It is a presence signal, not an over-current flag.

This image switches GPIO 12 on at boot and leaves it on; it does not switch it by itself and only logs GPIO 15 as `BTN_1`. `mg1300-usb-power off`, `on` and `cycle [seconds]` switch the port by hand, for instance to reset a hung USB device (unmount storage first). Not measured yet: how a high load behaves (the first attempts were made with a weak power source and a bad cable, which caused unrelated reboots). If you power an NVMe case or a similar load from the port, use a proper power supply.

## Layout

The device support lives in **[mango2wrt](https://github.com/AIMutant/mango2wrt)**: the OpenWrt source tree of the release with the commits the Mango 2 needs (image definition, device tree, the board.json backport, the mt76 patches) and three small packages (`mg1300-selftest`, `mg1300-hwtest`, `mg1300-usb-power`; the online upgrade `gl-upgrade` with its LuCI page). `git log v25.12.6..` there lists every change to OpenWrt; the commits are in the shape upstream expects.

This repository, **mango2wrt-plus**, holds only the travel-router additions. `build.sh` clones mango2wrt (into `openwrt/`, or `OPENWRT_DIR` when set), checks out the pinned commit (`MANGO2WRT_REF`), checks that it is the OpenWrt release named in `OPENWRT_REF`, copies `rootfs/` over it and builds the `glinet_gl-mg1300` image with the package lists in `configs/`. Every run resets the tree to that commit first. The `mango2wrt-release` package (where mango2wrt's own releases are and their key) is left out; `rootfs/etc/gl-upgrade.conf` and `rootfs/etc/gl-upgrade.d/` point to the releases of this repository. The self-test of mango2wrt runs this image's checks from `rootfs/usr/share/mg1300/selftest.d/`.

A fix to the device support goes to mango2wrt first; here `MANGO2WRT_REF` is moved to the new commit.

`scripts/collect-dumps.sh`. The Mango 2 shares its MT7621 SoC and MT7615E radio with the GL-MT1300 (Beryl), and the factory partition uses the same layout: radio calibration at `0x0` and the base MAC at `0x4000`, with WAN on the base MAC and LAN on base + 1. The radio runs in DBDC mode, so one MT7615 serves both 2.4 GHz and 5 GHz.

The flash is where it differs. The Beryl boots from 32 MB of SPI-NOR, while the Mango 2 has a 2 MB SPI-NOR (1 MB partitioned for U-Boot, its environment, the factory data and two GL partitions `log` and `CFG`), plus a 128 MB SPI-NAND on the second chip select that is one big UBI device. GL's firmware already uses the standard OpenWrt UBI layout (`kernel`, `rootfs`, `rootfs_data` volumes) with an LZMA uImage in the `kernel` volume, which is exactly what `$(Device/nand)` with `KERNEL_IN_UBI` produces, so GL's U-Boot boots it as is. The LEDs are active low on this board, unlike the Beryl, and GPIO 12 has to be driven high to power the USB port.

Every partition on the NOR is marked read-only in the device tree. The image only ever writes to the UBI device, so U-Boot and the factory data stay untouched.


## Related devices and links

| Device | Link | How it relates |
|---|---|---|
| **Mango 2 (GL-MG1300)**, this board | [GL.iNet product page](https://www.gl-inet.com/products/gl-mg1300), [GL.iNet user guide](https://docs.gl-inet.com/router/en/4/user_guide/gl-mg1300/) | I found no page for it in the OpenWrt Table of Hardware yet; this repository carries the device support. |
| **Beryl (GL-MT1300)** | [OpenWrt Table of Hardware: GL-MT1300 v1](https://openwrt.org/toh/gl.inet/gl-mt1300_v1) | Same MT7621A SoC and MT7615 radio, officially supported by OpenWrt. The Mango 2's factory data layout follows it; the flash differs (Beryl: 32 MB NOR, Mango 2: 2 MB NOR plus 128 MB NAND). |
| **Mango (GL-MT300N-V2)** | [OpenWrt Table of Hardware: GL-MT300N V2](https://openwrt.org/toh/gl.inet/gl-mt300n_v2) | The older Mango that the Mango 2 replaces. Different hardware (MT7628, 2.4 GHz only, 100 Mbit/s Ethernet), so its images do not fit. |
| **Beryl AX (GL-MT3000)** | [OpenWrt Table of Hardware: GL-MT3000](https://openwrt.org/toh/gl.inet/gl-mt3000) | A different platform (MT7981B), mentioned because it is the usual example of running vanilla OpenWrt on a GL.iNet travel router. |

Do not flash images of these devices on the Mango 2.


## Comparison with GL.iNet's upstream device tree

GL.iNet submitted its own support to OpenWrt as [openwrt/openwrt#24886](https://github.com/openwrt/openwrt/pull/24886) (compared at commit `e507084`, open, targets OpenWrt `main` with kernel 6.18). Our `files/mt7621_glinet_gl-mg1300.dts` agrees with it on the parts that decide whether the board works, and differs in the details below. Nothing here was tried on hardware.

| Item | This repository | GL.iNet PR | Note |
|---|---|---|---|
| Compatible, LEDs, reset and switch key (GPIO 14, 13, 18, 16) | same | same | |
| MAC layout (base at `factory` 0x4000: WAN +0, LAN +1, 2.4 GHz +2, 5 GHz +3) | same | same | confirms the revert of the 5 GHz MAC change (#15, #22) |
| NOR layout (u-boot, u-boot-env, factory, log, CFG) and NAND `ubi` | same | same | UBI `reg` is `0x8000000` here, `0x0 0x0` there; both mean the whole chip |
| USB power, GPIO 12 | `gpio-export` named `usb_power`, starts high (was a `gpio-hog` up to rc2) | `gpio-export` named `usb_power`, starts high | same as upstream; `mg1300-usb-power off/on/cycle` switches the port ([#26](../../../issues/26)) |
| `usb-control` input, GPIO 15 | logged as `BTN_1`; on GL's firmware it signals "device plugged in" (#8) | not described | only here |
| SPI-NOR clock | 25 MHz, `num-cs = <2>` | 50 MHz, no `num-cs` | 25 MHz is the conservative value; 50 MHz should be tested before adopting |
| `log` and `CFG` partitions | read-only | writable | read-only protects GL's data in `CFG` |
| `IMAGE_SIZE` | 122880k | 129024k | ours leaves more room for bad blocks |
| Kernel patch for the EON EN25QE16A NOR chip | none | adds a named entry for the chip | the flash is read through its JEDEC/SFDP data without it; not checked whether 6.12 needs the patch |
| Wi-Fi chip name | MT7615E | "MT7615D" | the same `mt7615e` driver either way |

Open follow-ups are in [#11](../../../issues/11) and [#26](../../../issues/26).

## board.json in RAM

OpenWrt's `wifi-detect` rewrote `/etc/board.json` on flash at least twice on every boot, and a power cut during such a write could leave an empty file, after which Wi-Fi no longer came up. For a travel router that is often just unplugged this matters. The image carries the two upstream commits that fix it (`patches/0100` and `0101`, from openwrt/openwrt `220bdab34e25` and `0a91f73d5336`, not yet in 25.12): the board data lives in `/etc/board-base.json`, `/etc/board.json` is a link to `/tmp/sysinfo/board.json` in RAM, and only the RAM copy is rewritten. `mg1300-selftest` checks it. `board.json` and `board-base.json` are not kept across a sysupgrade, they are made again at the first boot. The patches go away when the image moves to a release that has the commits ([docs/12](12-building-ci-tests.md#staying-in-sync-with-the-original)).

## USB port power and GPIO 15

Measured on GL's firmware 4.11.2 ([#8](../../../issues/8)): GPIO 15 (`usb-control`, input, active low) reads `hi` with nothing plugged in and `lo` as soon as something is connected. That includes a cable that only carries power (no USB device shows up in the USB tree). GL's `usb-control` driver reacts to the edge: it sets the power GPIO 12 (`usb_power`) to 0 right after the unplug and back to 1 about four seconds after the plug-in, and a hotplug script then reloads the USB 3 setting. It is a presence signal, not an over-current flag.

This image switches GPIO 12 on at boot and leaves it on; it does not switch it by itself and only logs GPIO 15 as `BTN_1`. `mg1300-usb-power off`, `on` and `cycle [seconds]` switch the port by hand, for instance to reset a hung USB device (unmount storage first). Not measured yet: how a high load behaves (the first attempts were made with a weak power source and a bad cable, which caused unrelated reboots). If you power an NVMe case or a similar load from the port, use a proper power supply.

## Layout

`build.sh` clones OpenWrt (into `openwrt/`, or `OPENWRT_DIR` when set), checks out the pinned tag (`v25.12.6` by default, override with `OPENWRT_REF`), copies `files/*.dts` into the ramips target, applies `patches/*.patch` in order and builds the `glinet_gl-mg1300` image with LuCI and full `wpad-mbedtls` (802.11k/v/r). Every run resets the tree to the tag first, so a patch that stops applying after a version bump fails loudly instead of half applying.

`files/mt7621_glinet_gl-mg1300.dts` is the device tree. `patches/0001-ramips-add-support-for-GL.iNet-GL-MG1300.patch` adds the image definition, the `lan`/`wan` network defaults and the NAND sysupgrade entry. Together they are in the shape upstream expects, so sending them to OpenWrt later is mostly a matter of folding them into one commit.

`package/` is copied over the OpenWrt tree before the build, which is how package patches get in. `package/kernel/mt76/patches/900-mt7615-configurable-txpower-ceiling.patch` is the TX power change described below.

`scripts/collect-dumps.sh` pulls the board details off a running unit over SSH and only reads from it. The text dumps get committed (with unit MACs and SSIDs sanitized); the raw partitions go in `dumps/mtd/`, which is ignored because the `factory` partition holds the MAC addresses and radio calibration. Keep a copy of `dumps/mtd/` somewhere safe before flashing anything, since nothing else can replace it.
