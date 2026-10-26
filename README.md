# openwrt-gl-mg1300

Vanilla OpenWrt for the GL.iNet GL-MG1300 (Mango 2). Upstream OpenWrt has no image for this board and GL.iNet's firmware is stuck on OpenWrt 22.03.4 (kernel 5.10.176), so this repo carries the device support as a small overlay on top of a pinned OpenWrt release instead of a full fork.

The board uses the same MediaTek MT7621 SoC and MT7615E radio as the GL-MT1300 (Beryl), which upstream does support. The Beryl device tree is kept in `reference/` as the starting point, but it is not flashed as is. Flash layout, LED and button GPIOs and the factory calibration offsets have to come from the Mango 2 itself, otherwise the radio can end up with the wrong calibration and perform worse than stock.

## Layout

`build.sh` clones OpenWrt into `openwrt/` (ignored by git), checks out the pinned tag (`v25.12.2` by default, override with `OPENWRT_REF`), copies `files/*.dts` into the ramips target, applies `patches/*.patch` in order and builds the `glinet_gl-mg1300` image. Every run resets the tree to the tag first, so a patch that stops applying after a version bump fails loudly instead of half applying.

`scripts/collect-dumps.sh` pulls the board details off a running Mango over SSH: the live device tree from `/sys/firmware/fdt`, `/proc/mtd`, `board.json`, LEDs, GPIOs, switch and radio info, plus a backup of every flash partition. It only reads from the device. The text dumps go in `dumps/` and get committed; the raw partitions go in `dumps/mtd/`, which is ignored because the `factory` partition holds the MAC addresses and radio calibration. Keep a copy of `dumps/mtd/` somewhere safe before flashing anything, since nothing else can replace it.

## Status

- [x] Build and collection scripts
- [ ] Collect dumps from the device (`scripts/collect-dumps.sh root@192.168.8.1`)
- [ ] Write `files/mt7621_glinet_gl-mg1300.dts` from `dumps/fdt.dts` and the Beryl reference
- [ ] Add the `Device/glinet_gl-mg1300` image definition and `board.d` entries as a patch
- [ ] Port the 25 dBm TX power change as a source patch for mt76
- [ ] Boot test, check Wi-Fi MACs and calibration, compare throughput with stock

## Building

The OpenWrt build system needs Linux with a case-sensitive filesystem, so run it in a Debian or Ubuntu VM or container rather than directly on macOS. Install the prerequisites from the OpenWrt build system guide, then:

```sh
./build.sh -j"$(nproc)"
```

Images land in `openwrt/bin/targets/ramips/mt7621/`.

## Recovery

GL.iNet's U-Boot has a web recovery mode: hold reset while powering on until the LED flashes, set a static IP on the same subnet and browse to `192.168.1.1` to flash a stock GL firmware image back. Test that it works on this unit before the first OpenWrt flash.
