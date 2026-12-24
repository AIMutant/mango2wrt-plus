> [!WARNING]
> **Do not flash any openwrt-mango2 release for now, neither `mango2-travelwrt.bin` nor `mango2-openwrt.bin`, and do not use the online upgrade.** A GL-MG1300 was no longer reachable after flashing; this does not seem limited to the newest release. The cause is not known yet. An update follows, probably on 24 December 2026 or shortly after.

<div align="center">

<img src="docs/images/banner.svg" alt="TravelWrt: a travel-router interface for OpenWrt, and a ready image for the GL.iNet GL-MG1300 (Mango 2)" width="720">

# TravelWrt

**The travel-router experience you know from GL.iNet, rebuilt from scratch on stock OpenWrt.**

Start page · Wi-Fi uplink in three taps · WireGuard on the slide switch · kill switch · guest Wi-Fi · failover: on current OpenWrt 25.12, with every line of it open source.

[![Release](https://img.shields.io/github/v/release/AIMutant/travelwrt?display_name=tag&sort=semver)](https://github.com/AIMutant/travelwrt/releases)
[![Build](https://github.com/AIMutant/travelwrt/actions/workflows/build.yml/badge.svg)](https://github.com/AIMutant/travelwrt/actions/workflows/build.yml)
[![Tests](https://github.com/AIMutant/travelwrt/actions/workflows/test.yml/badge.svg)](https://github.com/AIMutant/travelwrt/actions/workflows/test.yml)
[![OpenWrt](https://img.shields.io/badge/OpenWrt-25.12.7-00b5e2)](https://openwrt.org/)
[![License](https://img.shields.io/badge/license-GPL--2.0-blue)](LICENSE)

[**Install**](#installation) ·
[**Features**](#what-you-get) ·
[**Screens**](docs/20-screens.md) ·
[**Documentation**](docs/README.md) ·
[**Changelog**](CHANGELOG.md) ·
[**FAQ**](docs/05-faq.md) ·
[**Contributing**](CONTRIBUTING.md)

<br>

<img src="docs/images/tour.gif" alt="Tour through every page of the menu TravelWrt: start page, Wi-Fi uplink, VPN, slide switch, devices, network map, guest Wi-Fi, my Wi-Fi, more functions, diagnose, capture, updates" width="960">

</div>

## Introduction

Travel routers live in hotel rooms, trains and airport lounges: networks with login pages, weak signals, shared addresses and nobody you would trust with your traffic. GL.iNet's firmware handles this well, but it ships a closed web interface on OpenWrt 22.03, years behind upstream.

**TravelWrt** (formerly *mango2wrt-plus*) brings that experience to current OpenWrt, written from scratch and without any code of GL.iNet:

- **A travel-router interface for LuCI.** A start page with big tiles, a short menu for the road, a Wi-Fi uplink page that scans, connects and explains, a Tunnels page with named profiles (WireGuard from a pasted configuration), and the full LuCI one click away.
- **The functions behind it.** Travelmate for hotel Wi-Fi, a WireGuard slide switch with kill switch, failover between cable, phone and Wi-Fi, guest Wi-Fi, per-device controls, schedules, a network map with trace route and a diagnose page.
- **Stock OpenWrt underneath.** Kernel, packages, LuCI and `apk` are upstream OpenWrt 25.12 with its security fixes. Everything this project adds is a set of apk packages that update with `apk upgrade`.

It started on the **GL.iNet GL-MG1300 (Mango 2)**, which has no image in upstream OpenWrt: for it, openwrt-mango2 makes a ready, signed image with all of TravelWrt. The packages also install on other travel routers that run OpenWrt 25.12.

| Repository | [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) | **TravelWrt** (this repository) |
|---|---|---|
| What | plain OpenWrt for the Mango 2: device support and nothing else | the travel-router interface and its functions |
| For | people who set up OpenWrt themselves | a travel router that works after the flash |
| LuCI | standard, `192.168.1.1` | start page, easy view, *Control Room* theme, `192.168.8.1` |
| Comes as | `mango2-openwrt.bin` in its releases | apk packages on a feed of their own, and `mango2-travelwrt.bin` in the releases of openwrt-mango2 (the same OpenWrt with these packages) |

## Installation

> [!WARNING]
> Flashing replaces your router's firmware. **[Back up the original firmware](docs/01-backup.md) first**, in particular the `factory` partition with the Wi-Fi calibration data and MAC addresses: it cannot be recreated.

Pick the way that fits your router.

### On a GL.iNet Mango 2: the TravelWrt image

1. **Back up** the original firmware: [MTD dump, keep `factory`](docs/01-backup.md).
2. **Download** `mango2-travelwrt-<version>.bin` of the [newest release of openwrt-mango2](https://github.com/AIMutant/openwrt-mango2/releases) and check its signature: [how](docs/02-download.md).
3. **Flash** it from GL's web interface or the U-Boot recovery page: [step by step](docs/03-flash.md).
4. **Connect** to the Wi-Fi `TravelWrt-XXXX` (password `TravelWrt`; [older images](docs/03-flash.md#first-flash-from-gls-firmware): `Mango2-XXXX`; for the first 15 minutes) or a cable, and open `http://192.168.8.1`.
5. **Set up** the admin password and your Wi-Fi in one step under *TravelWrt ➔ My Wi-Fi*. Then check the system over SSH:

   ```sh
   mg1300-selftest
   ```

### On openwrt-mango2 or another OpenWrt 25.12 router: the packages

The installer adds the package feed and asks what you want: everything, or only the theme, the start page or the capture page.

```sh
wget -O /tmp/install.sh https://aimutant.github.io/travelwrt/install.sh && sh /tmp/install.sh
```

Details, and what works on which router: [Flash ➔ the installer](docs/03-flash.md#way-a-the-installer), [other travel routers](docs/03-flash.md#on-other-travel-routers).

### Updates

| What changes | How |
|---|---|
| this project's functions and pages | `apk update && apk upgrade`, no new image needed |
| OpenWrt release or kernel | online upgrade under *TravelWrt ➔ Updates*, or flash a new image with *Keep settings* |

[Which one when](docs/03-flash.md#two-kinds-of-update) · [online upgrade](docs/10-online-upgrade.md) · [which boxes to tick when flashing](docs/03-flash.md#updating-an-installed-system)

## What you get

<table>
<tr>
<td width="50%"><img src="docs/images/screens/start.png" alt="Start page with tiles for internet, VPN, Wi-Fi with QR code, devices and router"></td>
<td width="50%"><img src="docs/images/screens/uplink.png" alt="Wi-Fi uplink with saved networks and networks in range"></td>
</tr>
<tr>
<td><b>Start page.</b> Internet, VPN, your Wi-Fi with a QR code to join, devices and the router at a glance; every tile leads on.</td>
<td><b>Wi-Fi uplink.</b> Scan, tap, password. Saved networks in your order, login pages detected, and a plain answer why a network does not connect.</td>
</tr>
<tr>
<td><img src="docs/images/screens/tunnels.png" alt="Tunnels page with the active tunnel, one tab per type and the profiles"></td>
<td><img src="docs/images/screens/devices.png" alt="Devices with names, addresses, traffic and internet switches"></td>
</tr>
<tr>
<td><b>VPN on the slide switch.</b> Paste a WireGuard configuration; the switch and the LEDs do the rest. The kill switch keeps devices off the internet without the tunnel, and opens for a hotel login.</td>
<td><b>Devices.</b> Who is connected, with names, traffic and online times; internet on and off per device, or past the VPN.</td>
</tr>
</table>

### Features

| Feature | What you get |
|---|---|
| **Hotel and airport Wi-Fi** | [Travelmate](docs/19-internet.md#travelmate-hotel-and-airport-wi-fi) set up for the road: login pages detected and opened, settings per network (MAC address, access point) |
| **Failover** | cable, USB tethering and Wi-Fi uplink are checked with pings; traffic and the tunnel move to one that works ([details](docs/19-internet.md#fallback-order-and-failover-wired-tethering-wi-fi)) |
| **WireGuard and kill switch** | the slide switch turns the tunnel on and off; the LEDs show its state; DNS follows the tunnel ([details](docs/08-slide-switch.md)) |
| **Your Wi-Fi** | name, password, WPA3 and country on one page, applied with LuCI's rollback; a random address (BSSID) so the router cannot be followed from place to place ([details](docs/20-screens.md#my-wi-fi)) |
| **Guest Wi-Fi** | a separate network with its own QR code ([details](docs/17-more-functions.md#guest-wi-fi)) |
| **More functions** | schedules for Wi-Fi, LEDs, single devices and restarts, VPN exceptions by device or domain, a WireGuard server with dynamic DNS, LEDs by state ([details](docs/17-more-functions.md)) |
| **Diagnose** | checks the way to the internet step by step and says where it hangs ([details](docs/17-more-functions.md#diagnose)) |
| **Safe changes** | risky settings wait under *Unsaved Changes*, as in OpenWrt, and after *Save & Apply* there they come back by themselves if the router is no longer reachable ([details](docs/16-control-room-theme.md)) |
| **Control Room theme** | dark, light and mono; an easy view for the road and the full LuCI menu one click away; works on a phone ([details](docs/16-control-room-theme.md)) |
| **Move from GL.iNet** | [export and import](docs/13-config-migration.md) of Wi-Fi, WireGuard and LAN settings, dry run first |
| **Capture** | `tcpdump`, monitor mode and a capture page, for **your own** network ([details](docs/14-sniffing.md)) |
| **USB** | phone tethering as an uplink, storage drivers built in, USB 2.0 mode against 2.4 GHz noise ([details](docs/07-packages.md)) |
| **Tunnel profiles** | several per type, on the start page with on/off; optional packages: OpenVPN, OpenConnect, IKEv2, ZeroTier ([details](docs/23-tunnels.md)) |
| **Tor** | optional package: all devices through the Tor network, everything else blocked; on the page or the slide switch, exit countries; slow ([details](docs/22-tor.md)) |
| **Optional** | ad blocking, encrypted DNS: installed, off by default ([details](docs/17-more-functions.md#ad-blocking)) |

Most functions are **off until you switch them on**. The image changes a few defaults of OpenWrt, such as the LAN address `192.168.8.1` (as on GL's firmware): **[every change, its default and how to undo it](docs/00-changes-from-openwrt.md)**.

<sub>Screenshots are taken from the real pages with made-up data (documentation addresses, invented names), not on a router: [how](docs/12-building-ci-tests.md#screenshots). [Every page with numbers and what is behind each point](docs/20-screens.md).</sub>

## Under the hood

- **Stock OpenWrt 25.12.7**, pinned. Kernel modules from OpenWrt's own feeds fit, `apk` installs from upstream as usual.
- **Seven apk packages**, each described in [the packages in detail](docs/18-packages-in-detail.md):
  - [`travelwrt`](docs/18-packages-in-detail.md#travelwrt): services, commands and defaults
  - [`luci-app-travelwrt`](docs/18-packages-in-detail.md#luci-app-travelwrt): the pages
  - [`luci-theme-controlroom`](docs/18-packages-in-detail.md#luci-theme-controlroom): the Control Room theme in three variants, dark, light and mono, or following the browser
  - [`travelwrt-sniffer`](docs/18-packages-in-detail.md#travelwrt-sniffer): the capture helper
  - [`luci-app-travelwrt-sniffer`](docs/18-packages-in-detail.md#luci-app-travelwrt-sniffer): the capture page
  - [`travelwrt-mango2`](docs/18-packages-in-detail.md#travelwrt-mango2): installs all of the above
  - [`travelwrt-tor`](docs/18-packages-in-detail.md#travelwrt-tor): optional, not in the image: Tor for all devices
  - [`travelwrt-openvpn`, `travelwrt-openconnect`, `travelwrt-ikev2`, `travelwrt-zerotier`](docs/23-tunnels.md): optional, not in the image
- **Built and tested in CI.** More than 1,900 tests run on every pull request; packages and images are built reproducibly with GitHub Actions; the feed is signed, the images with `usign`. [Building, CI and tests](docs/12-building-ci-tests.md).
- **Settings survive.** Upgrades with *Keep settings* keep what you changed; `apk upgrade` updates the functions in place.
- **Self-test on the router.** `mg1300-selftest` checks the installed system, `mg1300-hwtest` the hardware. [Test](docs/04-test.md).

## Documentation

**Get started**
- [Back up](docs/01-backup.md)
- [Download](docs/02-download.md)
- [Flash](docs/03-flash.md)
- [Test](docs/04-test.md)
- [FAQ](docs/05-faq.md)

**Use it**
- [First steps and tweaks](docs/06-tweaks.md)
- [Every page explained](docs/20-screens.md)
- [Internet and failover](docs/19-internet.md)
- [VPN and slide switch](docs/08-slide-switch.md)
- [Devices, guest Wi-Fi and more](docs/17-more-functions.md)
- [Control Room theme](docs/16-control-room-theme.md)
- [Online upgrade](docs/10-online-upgrade.md)

**Go further**
- [Changes to OpenWrt](docs/00-changes-from-openwrt.md)
- [Move GL.iNet settings](docs/13-config-migration.md)
- [Capture](docs/14-sniffing.md)
- [Tor](docs/22-tor.md)
- [Tunnels](docs/23-tunnels.md)
- [TX power](docs/09-tx-power.md)
- [LTE modem](docs/15-lte-modem.md)

**Reference**
- [Packages](docs/07-packages.md)
- [Packages in detail](docs/18-packages-in-detail.md)
- [Hardware](docs/11-hardware-and-layout.md)
- [Building, CI, tests](docs/12-building-ci-tests.md)
- [GL.iNet's firmware](docs/21-stock-firmware-analysis.md)

All pages: [`docs/README.md`](docs/README.md).

## Status

**Release: v25.12.7-mg1300.5** on OpenWrt 25.12.7. Running on a real GL-MG1300 every day.

Verified on hardware: boot, both radios, slide switch, LEDs and reset button; WireGuard on the switch; Wi-Fi uplink with Travelmate on both bands and behind a real captive portal; throughput as GL's firmware on 2.4 GHz and faster on 5 GHz; USB storage; online upgrade and `apk upgrade` with settings kept. The full list, and what changed in each release: **[CHANGELOG.md](CHANGELOG.md)**.

Still open on hardware, and reports are welcome: the [field test (#80)](../../issues/80) with captive portals, kill switch, failover and the newer functions, USB tethering, and connecting to one of several access points with the same name ([#174](../../issues/174); the scan tells them apart on the router). All open work is in the [issue tracker](../../issues).

## Contributing

Reports from real hardware help most right now: run `mg1300-selftest`, try one of the open test issues and post the result. Code and documentation are welcome too: see [CONTRIBUTING.md](CONTRIBUTING.md) and [Building, CI and tests](docs/12-building-ci-tests.md). Security problems: [SECURITY.md](SECURITY.md).

## Credits

The device support for this board is the work of **Kovasky Buezo**: the device tree, the NAND image definition, the mt76 TX power patch, the dumps and the analysis of GL.iNet's firmware. This project started from his repository; the CI moved to GitHub Actions and everything else was added on top. His commits are kept in [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2). Many thanks to him.

- Write-up: [Vanilla OpenWrt on the GL.iNet Mango 2](https://kovasky.me/blogs/glinet_mango2_vanilla_openwrt/)
- Original repository: [Agrajag.cloud/openwrt-gl-mg1300](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300) (GPL-2.0)
- Built on [OpenWrt](https://openwrt.org/), [LuCI](https://github.com/openwrt/luci) and [Travelmate](https://github.com/openwrt/packages/tree/master/net/travelmate)

## Disclaimer

This is an independent community project, not affiliated with GL.iNet or the OpenWrt project. Much of it was written with AI assistance; everything is tested in CI, but hardware behaviour is only known where the [changelog](CHANGELOG.md) says so. Flashing firmware can make a router unusable. Use it at your own risk; there is no warranty (see the [license](LICENSE)).

## License

GPL-2.0, see [LICENSE](LICENSE).
