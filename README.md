<div align="center">

<img src="docs/images/banner.svg" alt="TravelWrt: a travel-router interface for OpenWrt, and a ready image for the GL.iNet GL-MG1300 (Mango 2)" width="720">

# TravelWrt

**TravelWrt is an add-on that turns your OpenWrt router into a capable travel router**, with simple Wi-Fi uplink, multiple tunnel types, a kill switch, physical switch support, guest Wi-Fi and automatic failover.

[![Release](https://img.shields.io/github/v/release/AIMutant/travelwrt?display_name=tag&sort=semver)](https://github.com/AIMutant/travelwrt/releases)
[![Build](https://github.com/AIMutant/travelwrt/actions/workflows/build.yml/badge.svg)](https://github.com/AIMutant/travelwrt/actions/workflows/build.yml)
[![Tests](https://github.com/AIMutant/travelwrt/actions/workflows/test.yml/badge.svg)](https://github.com/AIMutant/travelwrt/actions/workflows/test.yml)
[![OpenWrt](https://img.shields.io/badge/OpenWrt-25.12.7-00b5e2)](https://openwrt.org/)
[![License](https://img.shields.io/badge/license-GPL--2.0-blue)](LICENSE)

[**Features**](#features) ·
[**Installation**](#installation) ·
[**Documentation**](docs/README.md) ·
[**Releases**](https://github.com/AIMutant/travelwrt/releases) ·
[**FAQ**](docs/05-faq.md)

<br>

<img src="docs/images/tour.gif" alt="Tour through every page of the menu TravelWrt: start page, Wi-Fi uplink, VPN, slide switch, devices, network map, guest Wi-Fi, my Wi-Fi, more functions, diagnose, capture, updates" width="960">

</div>

## Features

- **[Wi-Fi uplink](docs/19-internet.md#travelmate-hotel-and-airport-wi-fi)** for hotels, trains and airports, with help for [login pages](docs/19-internet.md#login-pages)
- **[Tunnels](docs/23-tunnels.md)** with several profiles: [WireGuard](docs/08-slide-switch.md#vpn-setup), [OpenVPN, OpenConnect, IKEv2, ZeroTier](docs/23-tunnels.md#packages) and [Tor](docs/22-tor.md)
- **[Kill switch](docs/08-slide-switch.md#kill-switch-and-hotel-login)** that keeps your devices off the internet without the VPN
- **[Slide switch](docs/08-slide-switch.md)** on the router turns the VPN or [another function](docs/08-slide-switch.md#other-functions-of-the-switch) on and off
- **[Automatic failover](docs/19-internet.md#fallback-order-and-failover-wired-tethering-wi-fi)** between cable, [phone](docs/19-internet.md#usb-tethering) and Wi-Fi
- **[USB storage](docs/17-more-functions.md#usb-storage)**: a drive as network share and with upload in the browser (optional package)
- **[Guest Wi-Fi](docs/17-more-functions.md#guest-wi-fi)** with a QR code, separated from your own network
- **[Devices](docs/17-more-functions.md#devices)**: names, traffic, internet times and blocking per device
- **[More functions](docs/17-more-functions.md#more-functions)**: [schedules](docs/17-more-functions.md#schedule), [VPN exceptions](docs/17-more-functions.md#vpn-exceptions), [WireGuard server](docs/17-more-functions.md#wireguard-server), [dynamic DNS](docs/17-more-functions.md#dynamic-dns)
- **[Network map](docs/17-more-functions.md#network-map)** and **[Diagnose](docs/17-more-functions.md#diagnose)** show where the connection has a problem

[All functions with their defaults](docs/06-tweaks.md#all-functions) · [Every page explained](docs/20-screens.md)

## Installation

> [!WARNING]
> Flashing replaces the firmware of your router. Always make the backup first: the `factory` partition with the Wi-Fi calibration cannot be recreated.

**On a GL.iNet GL-MG1300 (Mango 2):**

1. **[Back up](docs/01-backup.md)** the original firmware.
2. **[Download](docs/02-download.md)** the image `mango2-travelwrt-<version>.bin` and check its signature.
3. **[Flash](docs/03-flash.md)** it without keeping the old settings.
4. **[Set up](docs/06-tweaks.md#first-things-after-the-flash)** the admin password and your Wi-Fi.
5. **[Test](docs/04-test.md)** the router with `mg1300-selftest`.

**On another router with OpenWrt 25.12:**

1. **Back up** your settings under *System ➔ Backup / Flash Firmware*.
2. **Read the [notes for other routers](docs/03-flash.md#on-other-travel-routers).** Some functions depend on the hardware, such as the slide switch and the LEDs.
3. **Run the [installer](docs/03-flash.md#way-a-the-installer)** over SSH:

   ```sh
   wget -O /tmp/install.sh https://aimutant.github.io/travelwrt/install.sh && sh /tmp/install.sh
   ```

   During the installation you can select the relevant packages. The installer shows how much memory they need and how much is available.

**Updates:** `apk update && apk upgrade` installs new versions of TravelWrt. A new OpenWrt release needs a new image. [More about updates](docs/03-flash.md#updating-an-installed-system)

## Documentation

[Documentation](docs/README.md) · [FAQ and troubleshooting](docs/05-faq.md) · [Changes to OpenWrt](docs/00-changes-from-openwrt.md) · [Changelog](CHANGELOG.md) · [Tested on hardware](CHANGELOG.md#verified-on-hardware)

## Breaking changes

| Release | Change |
|---|---|
| `v25.12.7-travelwrt.7` | The internal names `mg1300` are `travelwrt`; releases are tagged `-travelwrt.N`. Your settings move by themselves ([what changes](docs/03-flash.md#the-rename-from-mg1300-to-travelwrt)) |
| `v25.12.7-mg1300.6` | The first Wi-Fi after a flash is called `TravelWrt-XXXX` instead of `Mango2-XXXX` |
| `v25.12.7-mg1300.5` | The page *VPN* is replaced by *Tunnels*; `mg1300.switch.interface` names the active tunnel; the first Wi-Fi has the password `TravelWrt` |
| `v25.12.7-mg1300.3` | The packages are called `travelwrt-*` instead of `mango2-*` |

## Background

Travel routers live in hotel rooms, trains and airports: networks with login pages, weak signals and nobody you would trust with your traffic. GL.iNet's firmware handles this well, but on the GL-MG1300 it is based on OpenWrt 22.03 ([what the firmware contains](docs/21-stock-firmware-analysis.md)), and upstream OpenWrt has no image for this router.

The project began with the work of Kovasky Buezo, who brought plain OpenWrt to the router and wrote about it: [Vanilla OpenWrt on the GL.iNet Mango 2](https://kovasky.me/blogs/glinet_mango2_vanilla_openwrt/). The travel functions were then written from scratch on top of it, without any code of GL.iNet. Today there are two projects:

- **[openwrt-mango2](https://github.com/AIMutant/openwrt-mango2)** is OpenWrt for the Mango 2: the device support and the images.
- **TravelWrt** (formerly *mango2wrt-plus*) is the interface and its functions, as apk packages for any router with OpenWrt 25.12.

Sources:

- [OpenWrt](https://openwrt.org/) and its web interface [LuCI](https://github.com/openwrt/luci)
- [Travelmate](https://github.com/openwrt/packages/tree/master/net/travelmate) for the Wi-Fi uplink, [mwan3](https://github.com/openwrt/packages/tree/master/net/mwan3) for the failover
- [Original repository of the device support](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300) (GPL-2.0)

## Contributing

Help is welcome, with or without code:

- **Test on real hardware.** This helps most: run `mg1300-selftest`, pick a point of the [field test](../../issues/80) and post the result.
- **Report a bug or suggest a function** with one of the [issue forms](../../issues/new/choose). Remove passwords, keys and MAC addresses first.
- **Improve code or documentation.** [CONTRIBUTING.md](CONTRIBUTING.md) explains the way to a pull request, [Building, CI and tests](docs/12-building-ci-tests.md) the technical side.
- **Report security problems** privately, as described in [SECURITY.md](SECURITY.md).

### Credits

- **Kovasky Buezo**: device tree, NAND image, TX power patch for mt76, and the analysis of GL.iNet's firmware. His commits are kept in openwrt-mango2. Many thanks!
- **The OpenWrt and LuCI projects**, which all of this is built on.
- **The authors of Travelmate, mwan3** and the other packages that TravelWrt brings together.

## Disclaimer

This is an independent community project, not affiliated with GL.iNet or OpenWrt. Much of it was written with AI assistance. Flashing firmware can make a router unusable: use it at your own risk, without any warranty.

It might also kill your cat, take over the world or run off with your wife. None of this has been observed in testing so far. 😉

## License

GPL-2.0, see [LICENSE](LICENSE).
