<div align="center">

<img src="docs/images/banner.svg" alt="OpenWrt for the GL.iNet GL-MG1300 (Mango 2)" width="720">

### Current, unmodified OpenWrt for a travel router that upstream does not ship an image for

[![Release](https://img.shields.io/github/v/release/AIMutant/mg1300_vanilla-openwrt?display_name=tag&sort=semver)](https://github.com/AIMutant/mg1300_vanilla-openwrt/releases)
[![Build](https://github.com/AIMutant/mg1300_vanilla-openwrt/actions/workflows/build.yml/badge.svg)](https://github.com/AIMutant/mg1300_vanilla-openwrt/actions/workflows/build.yml)
[![Tests](https://github.com/AIMutant/mg1300_vanilla-openwrt/actions/workflows/test.yml/badge.svg)](https://github.com/AIMutant/mg1300_vanilla-openwrt/actions/workflows/test.yml)
[![OpenWrt](https://img.shields.io/badge/OpenWrt-25.12.6-00b5e2)](https://openwrt.org/)
[![License](https://img.shields.io/badge/license-GPL--2.0-blue)](LICENSE)
[![Issues](https://img.shields.io/github/issues/AIMutant/mg1300_vanilla-openwrt)](../../issues)

[**Quick start**](#quick-start) ·
[**Features**](#features) ·
[**Documentation**](docs/README.md) ·
[**Releases**](../../releases) ·
[**FAQ**](docs/05-faq.md) ·
[**Contributing**](CONTRIBUTING.md)

</div>

> [!WARNING]
> Flashing replaces the firmware of your router. Make the [backup of the original firmware](docs/01-backup.md) first, in particular the `factory` partition with the Wi-Fi calibration data and MAC addresses. Several features are **not yet verified on hardware**; the [status](#status) lists them.

## What is this?

The GL.iNet GL-MG1300 (Mango 2) has no image in upstream OpenWrt, and GL.iNet's own firmware stays on OpenWrt 22.03.4. This repository is a small overlay on a **pinned OpenWrt release**: it adds the device support (device tree, NAND image definition, mt76 TX power patch), a few travel-router additions and the tests, and builds the image with GitHub Actions. Everything else is stock OpenWrt, with `apk`, LuCI and current security fixes.

## Features

| | |
|---|---|
| **Vanilla OpenWrt 25.12** | pinned release, upstream kernel and packages, `apk` package manager |
| **Travel Wi-Fi** | [Travelmate](docs/06-tweaks.md) for hotel and airport networks, captive portal handling |
| **WireGuard on the slide switch** | the switch turns the tunnel on and off, the white LED shows its state ([docs](docs/08-slide-switch.md)) |
| **USB tethering** | phone tethering as an uplink ([docs](docs/07-packages.md)) |
| **Settings survive updates** | sysupgrade keep list, [online upgrade](docs/10-online-upgrade.md) from GitHub releases |
| **Move from GL.iNet firmware** | [export and import](docs/13-config-migration.md) of Wi-Fi, WireGuard and LAN settings, dry run by default |
| **Capture hotspot** | `tcpdump`, monitor mode and a LuCI capture page for **your own** network ([docs](docs/14-sniffing.md)) |
| **Ad blocking** | optional `adblock-fast`, off by default, small default lists ([docs](docs/06-tweaks.md#ad-blocking-optional)) |
| **LuCI themes** | Footstrap by default, plus the optional *controlroom* themes ([docs](docs/06-tweaks.md)) |
| **Self-test** | `mg1300-selftest` checks the installed system on the router ([docs](docs/04-test.md)) |
| **Tested build** | shell tests on every pull request, reproducible build in CI |

## Quick start

1. [Back up the old firmware](docs/01-backup.md) (MTD dump, keep the `factory` partition).
2. [Download the image and check it](docs/02-download.md).
3. [Flash it](docs/03-flash.md), the first time from GL's firmware, later as an update.
4. Test it on the router:

   ```sh
   mg1300-selftest
   ```

5. Read the [tweaks](docs/06-tweaks.md) and the [FAQ](docs/05-faq.md).

After the first boot the router answers on `192.168.8.1`, the same address as on GL's firmware (plain OpenWrt would use `192.168.1.1`, which many networks already use).

## Documentation

| | |
|---|---|
| **Install** | [Backup](docs/01-backup.md) · [Download](docs/02-download.md) · [Flash](docs/03-flash.md) · [Test](docs/04-test.md) |
| **Use** | [FAQ](docs/05-faq.md) · [Tweaks](docs/06-tweaks.md) · [Packages](docs/07-packages.md) · [Slide switch](docs/08-slide-switch.md) · [TX power](docs/09-tx-power.md) · [Online upgrade](docs/10-online-upgrade.md) |
| **Migrate and capture** | [GL.iNet settings](docs/13-config-migration.md) · [Capture hotspot](docs/14-sniffing.md) |
| **Develop** | [Hardware and layout](docs/11-hardware-and-layout.md) · [Building, CI, tests](docs/12-building-ci-tests.md) · [Contributing](CONTRIBUTING.md) |

The complete index is in [`docs/README.md`](docs/README.md).

## Status

Done and tested in CI:

- [x] Image builds against OpenWrt 25.12.6 in GitHub Actions; first release published
- [x] Boot test on hardware: both radios up, Wi-Fi MACs from the factory data, USB power on
- [x] Full `wpad` for 802.11v, 25 dBm TX power as an opt-in patch, TX power levels checked with `iw`
- [x] Config migration, capture page, themes, online upgrade: logic covered by tests with stand-ins

Waiting for a test on the device:

| Topic | Issue |
|---|---|
| Slide switch, WireGuard and Travelmate working together | [#7](../../issues/7) |
| Buttons and white LED (reference measured on GL's firmware) | [#6](../../issues/6) |
| `usb-control` GPIO 15 (a presence signal on GL's firmware; load test open) | [#8](../../issues/8) |
| Wi-Fi throughput compared with stock (stock numbers measured) | [#9](../../issues/9) |
| Capture page and monitor mode next to the access point | [#27](../../issues/27) |
| *controlroom* theme on real LuCI pages | [#29](../../issues/29) |

Planned: [signed releases](../../issues/4) with `usign`, a [backport](../../issues/32) of the upstream fix for Wi-Fi settings lost after a power cut, [release improvements](../../issues/34), an optional [LTE profile](../../issues/33) and the follow-ups to GL.iNet's [upstream pull request](../../issues/26). All open work is in the [issue tracker](../../issues).

## Contributing

Reports from real hardware are the most useful contribution right now: run `mg1300-selftest`, try one of the open test issues and post the result. Code and documentation changes are welcome too, see [CONTRIBUTING.md](CONTRIBUTING.md) and [Building, CI and tests](docs/12-building-ci-tests.md). Security problems: [SECURITY.md](SECURITY.md).

## Credits

All the hard work on this board is by **Kovasky Buezo**: the device tree, the NAND image definition, the mt76 TX power patch, the dumps and the analysis of GL.iNet's firmware. This repository started as a copy of his project, with the CI moved to GitHub Actions and additions on top. Without his work there would be no vanilla OpenWrt for the Mango 2. Thank you, Kovasky!

- Write-up: [Vanilla OpenWrt on the GL.iNet Mango 2](https://kovasky.me/blogs/glinet_mango2_vanilla_openwrt/)
- Original repository: [Agrajag.cloud/openwrt-gl-mg1300](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300) (GPL-2.0)
- [OpenWrt](https://openwrt.org/), whose ramips/mt7621 target and mt76 driver this builds on

> [!NOTE]
> This project was created with AI assistance. Everything is tested in CI, but hardware behaviour is only known where the [status](#status) says so. This is an independent community project and is not affiliated with GL.iNet or the OpenWrt project.

## License

GPL-2.0, see [LICENSE](LICENSE).
