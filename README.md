# openwrt-gl-mg1300

Vanilla OpenWrt 25.12 for the **GL.iNet GL-MG1300 (Mango 2)**: a travel router with Travelmate for hotel and airport Wi-Fi, WireGuard on the slide switch, USB tethering, and updates that keep your settings. Upstream OpenWrt has no image for this board and GL.iNet's firmware is stuck on OpenWrt 22.03.4, so this repository carries the device support as a small overlay on a pinned OpenWrt release, built by GitHub Actions.

## Credits

All the hard work on this board is by **Kovasky Buezo**: the device tree, the NAND image definition, the mt76 TX power patch, the dumps and the analysis of GL.iNet's firmware. This repository is a copy of his project with the CI moved to GitHub Actions and a few additions on top (travelmate/WireGuard/tethering packages, slide-switch handling, upgrade keep list, tests). Without his work there would be no vanilla OpenWrt for the Mango 2.

I am very glad I found this. The write-up on [kovasky.me](https://kovasky.me/blogs/glinet_mango2_vanilla_openwrt/) is clear, thorough and honest about what works and what does not, and the repository behind it is clean, well documented and easy to build on. Getting a board that upstream OpenWrt ignores onto a current release, with the dumps, the device tree and the reasoning laid out so that others can follow, is generous and excellent work. Thank you, Kovasky!

- Blog post and write-up: [Vanilla OpenWrt on the GL.iNet Mango 2](https://kovasky.me/blogs/glinet_mango2_vanilla_openwrt/)
- Original repository: [Agrajag.cloud/openwrt-gl-mg1300](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300) (GPL-2.0)
- Platform: [OpenWrt](https://openwrt.org/), whose ramips/mt7621 target and mt76 driver this builds on

> This project was created with AI assistance. Open work is tracked in [Issues](../../issues).

## Quick start

1. [Back up the old firmware](docs/01-backup.md) (MTD dump, keep the `factory` partition)
2. [Get the new firmware](docs/02-download.md) and check it
3. [Flash it](docs/03-flash.md), the first time from GL's firmware, later as an update
4. [Test it](docs/04-test.md) with `mg1300-selftest` on the router
5. [Tweaks](docs/06-tweaks.md) and the [FAQ](docs/05-faq.md)

## Documentation

All pages are in [`docs/`](docs/README.md): the five steps above, the FAQ and tweaks, and reference pages for [packages](docs/07-packages.md), the [slide switch](docs/08-slide-switch.md), [TX power](docs/09-tx-power.md), the [online upgrade](docs/10-online-upgrade.md), [hardware and related devices](docs/11-hardware-and-layout.md) (with links to the OpenWrt Table of Hardware), [building, CI and tests](docs/12-building-ci-tests.md) [moving your GL.iNet settings](docs/13-config-migration.md) and the [capture hotspot](docs/14-sniffing.md).

## Status

- [x] Build and collection scripts
- [x] Board dumps from the stock firmware
- [x] Device tree and image support patch
- [x] Image builds against 25.12.6
- [x] Gitea Actions build and release
- [x] GitHub Actions build ([#2](../../issues/2)); the first run built the image in 94 minutes, a tagged release has not been made yet
- [x] Boot test: boots from GL's U-Boot, both radios up, Wi-Fi MACs from the factory data, USB power on
- [ ] Check the buttons and the white LED ([#6](../../issues/6))
- [ ] Compare Wi-Fi throughput with stock ([#9](../../issues/9))
- [x] Port the 25 dBm TX power change as a source patch for mt76
- [x] Check the TX power levels with `iw` on hardware
- [x] Switch to full `wpad` for 802.11v (`bss_transition`), which `wpad-basic` does not support
- [ ] Find out what GL's `usb-control` GPIO 15 does ([#8](../../issues/8))

Planned in this repository:

- [x] OTA updates read this repository's GitHub releases ([#3](../../issues/3)); works only while the repository is public, see [Updating an installed system](docs/03-flash.md#updating-an-installed-system)
- [ ] Signed releases with `usign` ([#4](../../issues/4))
- [x] Slide switch toggles WireGuard, white LED shows the tunnel ([#7](../../issues/7)); logic tested with stand-ins, not on hardware yet
- [x] Travel-router packages in the image: Travelmate, WireGuard, USB tethering ([#10](../../issues/10)); built and tested only on the next Actions run, not on hardware
- [ ] Track the original repository and GL.iNet's upstream OpenWrt PR ([#11](../../issues/11))

## License

GPL-2.0, see [LICENSE](LICENSE).
