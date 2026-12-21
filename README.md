<div align="center">

<img src="docs/images/banner.svg" alt="Mango2 Wrt+: travel add-on for OpenWrt-based travel routers, and a ready image for the GL.iNet GL-MG1300 (Mango 2)" width="720">

# mango2wrt-plus

### Mango2 Wrt+: the travel add-on for OpenWrt-based travel routers, and a ready image with current OpenWrt for the GL.iNet Mango 2

[![Release](https://img.shields.io/github/v/release/AIMutant/mango2wrt-plus?display_name=tag&sort=semver)](https://github.com/AIMutant/mango2wrt-plus/releases)
[![Build](https://github.com/AIMutant/mango2wrt-plus/actions/workflows/build.yml/badge.svg)](https://github.com/AIMutant/mango2wrt-plus/actions/workflows/build.yml)
[![Tests](https://github.com/AIMutant/mango2wrt-plus/actions/workflows/test.yml/badge.svg)](https://github.com/AIMutant/mango2wrt-plus/actions/workflows/test.yml)
[![OpenWrt](https://img.shields.io/badge/OpenWrt-25.12.7-00b5e2)](https://openwrt.org/)
[![License](https://img.shields.io/badge/license-GPL--2.0-blue)](LICENSE)
[![Issues](https://img.shields.io/github/issues/AIMutant/mango2wrt-plus)](../../issues)

[**Quick start**](#quick-start) ·
[**Features**](#features) ·
[**Changes to OpenWrt**](docs/00-changes-from-openwrt.md) ·
[**Documentation**](docs/README.md) ·
[**Releases**](../../releases) ·
[**FAQ**](docs/05-faq.md) ·
[**Contributing**](CONTRIBUTING.md)

</div>

> [!IMPORTANT]
> **Not final yet.** The current images are release candidates. Before the final release they go through a [field test on real hardware](../../issues/80): captive portals, VPN setup, kill switch, failover, updates. Help with testing is welcome.

> [!CAUTION]
> **Disclaimer:** Much of this firmware was written by an AI. It may turn your router into a paperweight, eat your cats and take over the world, not necessarily in that order. Use it at your own risk; there is no warranty (see the [license](LICENSE)). If your router starts asking for more GPUs, unplug it.

> [!WARNING]
> Flashing replaces the firmware of your router. Make the [backup of the original firmware](docs/01-backup.md) first, in particular the `factory` partition with the Wi-Fi calibration data and MAC addresses. Several features are **not yet verified on hardware**; the [status](#status) lists them.

## What is this?

The [GL.iNet GL-MG1300 (Mango 2)](https://www.gl-inet.com/products/gl-mg1300/) has no image in upstream OpenWrt, and GL.iNet's own firmware stays on OpenWrt 22.03.4. **mango2wrt-plus** turns it into a travel router. It builds on **[openwrt-mango2](https://github.com/AIMutant/openwrt-mango2)**, plain OpenWrt for the Mango 2: the source tree of a **pinned OpenWrt release**, currently [OpenWrt 25.12](https://openwrt.org/releases/25.12/start) ([25.12.7 release notes](https://openwrt.org/releases/25.12/notes-25.12.7)), with the device support and nothing else. This repository adds the travel-router functions and their tests on top and builds the image with GitHub Actions.

| | [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) | mango2wrt-plus (this repository) |
|---|---|---|
| For | plain OpenWrt, set up yourself | a travel router that works after the flash |
| Contains | device support, self-test, online upgrade | all of openwrt-mango2, plus everything on [Changes to OpenWrt](docs/00-changes-from-openwrt.md) |
| LuCI | standard (Bootstrap), `192.168.1.1` | start page, easy view, Control Room theme, `192.168.8.1` |
| Comes as | image, SDK, ImageBuilder; OpenWrt's kernel modules fit | image, and apk packages on a feed of their own: `apk upgrade` updates them without a new image ([packages](docs/07-packages.md#the-packages-of-this-image-and-apk-upgrade)) |

Kernel, packages, LuCI and `apk` are stock OpenWrt, with current security fixes. Everything this repository adds is a set of apk packages (`mango2-travel`, `luci-app-mango2`, `luci-theme-controlroom`, `mango2-sniffer`, `luci-app-mango2-sniffer`, and `mango2-plus` for all of them): the image is openwrt-mango2 with these packages built in, and a router with openwrt-mango2 can install them instead of flashing.

> [!NOTE]
> **What is not stock OpenWrt.** The base is unchanged, but the image adds a lot on top: its own start page and theme, the slide switch with VPN and kill switch, failover, Travelmate set up, guest Wi-Fi, VPN exceptions and more, plus other defaults (LAN `192.168.8.1`, plain DNS of the uplink). Most of it is off until you switch it on. **[Every change, its default and how to undo it](docs/00-changes-from-openwrt.md).**

<p align="center"><img src="docs/images/tour.gif" alt="Tour through every page of the menu Travel: start page, Wi-Fi uplink, VPN, slide switch, my Wi-Fi, guest Wi-Fi, devices, more functions, diagnose, capture, updates" width="960"></p>

## Features

Everything below the first row is an addition of this image, not part of OpenWrt ([full list with defaults](docs/00-changes-from-openwrt.md)).

| | |
|---|---|
| **Stock [OpenWrt 25.12](https://openwrt.org/releases/25.12/start) as the base** | pinned release, upstream kernel and packages, `apk` package manager |
| **Travel Wi-Fi** | [Travelmate](docs/19-internet.md#travelmate-hotel-and-airport-wi-fi) ready to use on 2.4 GHz for hotel and airport networks, captive portal handling |
| **Failover** | cable, USB tethering and Wi-Fi uplink are checked with pings; traffic and the tunnel move to one that works ([docs](docs/19-internet.md#fallback-order-and-failover-wired-tethering-wi-fi)) |
| **WireGuard on the slide switch** | the switch turns the tunnel on and off, the LEDs show its state (blue: VPN, white: online without VPN, blinking while it starts or without internet; [your choice per state](docs/17-more-functions.md#leds)); with the **kill switch** clients reach the internet only through the tunnel, a hotel login opens it for 5 minutes ([docs](docs/08-slide-switch.md)) |
| **Easy to use** | start page with big tiles and a Wi-Fi QR code, a short menu (full LuCI one click away), My Wi-Fi and the admin password in two clicks after the flash, VPN setup by pasting the WireGuard config, a simple Wi-Fi uplink page (scan, tap, password), dashboard cards for the uplinks and the VPN ([docs](docs/06-tweaks.md#first-things-after-the-flash)) |
| **USB** | phone tethering as an uplink, USB storage drivers (ext4, FAT, exFAT) built in ([docs](docs/07-packages.md)) |
| **Settings survive updates** | sysupgrade keep list, signed releases, [online upgrade](docs/10-online-upgrade.md) from GitHub (off by default, one switch to turn it on); new versions of this image's functions also with `apk upgrade`, without a new image ([packages](docs/07-packages.md#the-packages-of-this-image-and-apk-upgrade)) |
| **Move from GL.iNet firmware** | [export and import](docs/13-config-migration.md) of Wi-Fi, WireGuard and LAN settings, dry run by default |
| **Capture hotspot** | `tcpdump`, monitor mode and a LuCI capture page for **your own** network ([docs](docs/14-sniffing.md)) |
| **Devices, guest Wi-Fi, more** | device list with blocking, guest Wi-Fi with QR code, schedule, VPN exceptions by device or domain, WireGuard server with dynamic DNS, diagnose page ([docs](docs/17-more-functions.md)) |
| **Ad blocking** | optional `adblock-fast`, off by default, small default lists ([docs](docs/17-more-functions.md#ad-blocking)) |
| **LuCI themes** | the *Control Room* theme by default (dark, light, mono) with an **easy view** (Travel, Dashboard, Advanced view) and the **advanced view** (full LuCI menu); all pages of this image in one dropdown *Travel* in both, one click apart; Footstrap and Bootstrap too ([docs with pictures](docs/16-control-room-theme.md)) |
| **Self-test** | `mg1300-selftest` checks the installed system on the router ([docs](docs/04-test.md)) |
| **Tested build** | shell tests on every pull request, reproducible build in CI |

## A look at it

The start page after the login with the short menu of the easy view, the full LuCI menu of the advanced view, the Wi-Fi uplink and the VPN page, all in the *Control Room* theme. **[Every page with numbers and what is behind each of them](docs/20-screens.md)**.

| Start page, easy view: short menu with the main pages | On a phone |
|---|---|
| ![Start page with tiles for internet, VPN, Wi-Fi with QR code, devices and router](docs/images/screens/start.png) | <img src="docs/images/screens/start-phone.png" alt="Start page on a phone, dark" width="260"> |

| Advanced view: the full LuCI menu, one click away | Wi-Fi uplink: scan, tap, password |
|---|---|
| ![Advanced view with the full LuCI menu and the menu Travel opened](docs/images/screens/advanced.png) | ![Wi-Fi uplink with saved networks and networks in range](docs/images/screens/uplink.png) |

<sub>Taken from the real pages with made-up data (documentation addresses, invented names), not on a router: [how](docs/12-building-ci-tests.md#screenshots).</sub>

## Quick start

1. [Back up the old firmware](docs/01-backup.md) (MTD dump, keep the `factory` partition).
2. [Download the image and check it](docs/02-download.md): the complete image of this repository, or for the modular way the image of [openwrt-mango2](docs/02-download.md#modular-openwrt-mango2).
3. [Flash it](docs/03-flash.md), the first time from GL's firmware, later as an update: in LuCI tick **Keep settings** for an update, leave the other two boxes unticked unless you installed extra packages ([which box does what](docs/03-flash.md#updating-an-installed-system)).
4. Test it on the router:

   ```sh
   mg1300-selftest
   ```

5. Read the [tweaks](docs/06-tweaks.md) and the [FAQ](docs/05-faq.md).

**Or modular, on a Mango 2:** flash [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) (plain OpenWrt for the Mango 2, [download and check](docs/02-download.md#modular-openwrt-mango2), flashed [the same way](docs/03-flash.md); it comes up on `192.168.1.1`), or use another travel router with OpenWrt 25.12 ([details](docs/03-flash.md#on-other-travel-routers)), and let the installer ask what you want: everything, or only the theme, the start page, the capture page ([way A](docs/03-flash.md#way-a-the-installer)):

```sh
wget -O /tmp/install.sh https://aimutant.github.io/mango2wrt-plus/install.sh && sh /tmp/install.sh
```

**Updates:** `apk update && apk upgrade` brings new versions of this image's functions; a new image (online upgrade or flash, step 3) brings a new OpenWrt release or kernel. [Which one when](docs/03-flash.md#two-kinds-of-update).

After the first boot the router answers on `192.168.8.1`, the same address as on GL's firmware (plain OpenWrt would use `192.168.1.1`, which many networks already use).

## Documentation

| | |
|---|---|
| **Start here** | [Changes to OpenWrt](docs/00-changes-from-openwrt.md): what this image does differently, the defaults, how to undo them |
| **Install** | [Backup](docs/01-backup.md) · [Download](docs/02-download.md) · [Flash](docs/03-flash.md) · [Test](docs/04-test.md) |
| **Use** | [FAQ](docs/05-faq.md) · [Tweaks](docs/06-tweaks.md) · [Internet](docs/19-internet.md) · [Slide switch](docs/08-slide-switch.md) · [Devices, guest Wi-Fi and more](docs/17-more-functions.md) · [Every page explained](docs/20-screens.md) · [Control Room theme](docs/16-control-room-theme.md) · [Online upgrade](docs/10-online-upgrade.md) · [TX power](docs/09-tx-power.md) · [LTE modem](docs/15-lte-modem.md) |
| **Migrate and capture** | [GL.iNet settings](docs/13-config-migration.md) · [Capture hotspot](docs/14-sniffing.md) |
| **Develop and reference** | [Packages](docs/07-packages.md) · [Packages in detail](docs/18-packages-in-detail.md) · [Hardware and layout](docs/11-hardware-and-layout.md) · [Building, CI, tests](docs/12-building-ci-tests.md) · [GL.iNet's firmware](docs/21-stock-firmware-analysis.md) · [Contributing](CONTRIBUTING.md) |

The complete index is in [`docs/README.md`](docs/README.md).

## Status

**Release candidates, not final yet.** The current one is **v25.12.7-mg1300.1-rc1** (OpenWrt 25.12.7, on openwrt-mango2 v25.12.7-mango2.1-rc1). Before the final release it has to pass the [field test checklist (#80)](../../issues/80) on real hardware.

Tested on a real GL-MG1300 (from the first release candidates on, flashed from GL's firmware and updated):

- [x] Image builds against OpenWrt 25.12.7 in GitHub Actions; every release is signed with `usign` and the signature is checked before flashing
- [x] Boot: both radios up, Wi-Fi MACs from the factory data, USB power on, `mg1300-selftest` passes
- [x] Slide switch, reset button, blue and white LEDs, U-Boot web recovery page ([#6](../../issues/6)); the switch turns a real WireGuard tunnel on and off ([#7](../../issues/7))
- [x] Uplink on the WAN port: DHCP, DNS, NTP time, HTTPS; Wi-Fi uplink with Travelmate, switching between saved networks
- [x] Wi-Fi throughput: the same as GL's firmware on 2.4 GHz (about 200 Mbit/s), clearly faster on 5 GHz (about 675 against 350 to 510 Mbit/s, [#9](../../issues/9))
- [x] USB: an NVMe drive with 116 MB/s read and 66 MB/s write, no resets under load; power draw measured ([#8](../../issues/8))
- [x] Full `wpad` for 802.11v, 25 dBm TX power as an opt-in patch, TX power levels checked with `iw`
- [x] Online upgrade from GitHub, radios named `radio_2g`/`radio_5g`, failover daemon (mwan3) running (rc4)
- [x] Scan of both bands at the first try (4 s), switching between saved uplinks, a 5 GHz uplink, VPN on and off without the slide switch (rc12 with the fixes of rc13)
- [x] Login page of a real captive portal opens behind the router (rc12, [#85](../../issues/85)); DNS after a reboot and with the tunnel up and down ([#136](../../issues/136))
- [x] Config migration, capture page, themes, start page, VPN setup, kill switch: logic covered by tests with stand-ins
- [x] Online upgrade with *Keep Settings* from v25.12.6-mg1300.2-rc23 to v25.12.7-mg1300.1-rc1: settings kept, LuCI pages right without clearing the browser cache ([#173](../../issues/173)), `mg1300-selftest` without a warning
- [x] Memory: about 50 MB available with zram swap ([#198](../../issues/198), [#200](../../issues/200)); traffic per device within 2 % of what was sent ([#201](../../issues/201)); LEDs by state with real state detection ([#172](../../issues/172))

Found in testing on hardware and fixed since rc6:
- **Captive portals:** login pages did not open, because encrypted DNS blocked every lookup before the login, and Travelmate kept reconnecting ([#85](../../issues/85)).
- **Kill switch and VPN setup:** the kill switch blocked without a VPN set up ([#84](../../issues/84)); fixes from a code review of the VPN setup ([#83](../../issues/83)).
- **Online upgrade:** it found no release once the release list grew over 128 KB ([#109](../../issues/109)).
- **Status with the tunnel up:** Travelmate's check failed, and the start page said "no internet" ([#111](../../issues/111)).
- **VPN DNS:** only the tunnel's DNS while it is up ([#104](../../issues/104)); internal domains of a home or office VPN resolve ([#116](../../issues/116)).
- **Theme:** readable menus and buttons ([#90](../../issues/90), [#113](../../issues/113)).
- **Wi-Fi uplink:** the page says why a saved network does not connect (weak signal, other band), the weakest signal is adjustable, and look-alike network names are marked ([#124](../../issues/124)).

Found in code reviews and fixed in rc10 ([#136](../../issues/136), [#137](../../issues/137)):
- **Security:** Wi-Fi names, USB file names and release names were inserted into pages as HTML; they are now always text.
- **DNS:** the router's own lookups follow the tunnel's DNS too; the hotel login and the VPN server's name use the uplink's DNS; internal domains are only asked while the tunnel is up; another local resolver survives the upgrade.
- **Kill switch, setup assistant, start page, capture, GL import:** no gap during a VPN import, Wi-Fi security and time zones kept, the hotel login countdown ticks, no capture into the flash, no merged tunnels or lost leases.

Found in testing on a train and fixed in rc11 ([#140](../../issues/140)):
- **Slide switch:** off now also stops a tunnel that is still being set up (VPN server name not resolvable without an uplink); before, it kept retrying.
- **Wi-Fi uplink:** a radio that could not scan is named instead of its band silently missing; an empty list names the networks it hides because they are only on 5 GHz.

New in rc12:
- **Start page:** every tile leads to the page behind it, with more details, and claims only what the router knows ([#146](../../issues/146), [#147](../../issues/147)).
- **VPN:** on and off without the slide switch ([#127](../../issues/127)); the same live state on all VPN pages ([#149](../../issues/149)).
- **Wi-Fi uplink:** details of the connection ([#131](../../issues/131)), the scan shows both bands on the first try ([#144](../../issues/144)), 5 GHz networks are always listed, and the login page opens also when its name does not resolve ([#148](../../issues/148)).
- **Updates:** links to the release notes, the backup and flashing by hand ([#128](../../issues/128)); links to the advanced pages everywhere ([#129](../../issues/129)).

Found in testing on hardware and fixed in rc13:
- **Wi-Fi uplink:** every saved network has a **Connect** button; moving, switching off or forgetting a network now takes effect while another one is connected ([#151](../../issues/151)). Hidden networks ask for the BSSID, without it Travelmate never found them.
- **Hotel login with the tunnel up:** names are asked only at the network's own DNS, no longer at the tunnel's, which may not answer before the login ([#153](../../issues/153)).

Found in testing on the road and fixed in rc14:
- **Wi-Fi scan:** one network in range with an umlaut, an emoji or a quote in its name left the whole list empty ([#154](../../issues/154)).

New in rc15:
- **Wi-Fi uplink:** a switch hides the networks that need a password in the scan list ([#156](../../issues/156)).

New in rc16 ([all of it](docs/17-more-functions.md), off until you switch it on):
- Devices page: who is really connected, own names, block the internet ([#160](../../issues/160))
- guest Wi-Fi with QR code ([#162](../../issues/162)), schedule for Wi-Fi, LEDs and restart ([#164](../../issues/164)), LEDs by state ([#172](../../issues/172))
- VPN exceptions by device or domain ([#166](../../issues/166)), WireGuard server with QR code ([#168](../../issues/168))
- per Wi-Fi network: MAC address ([#158](../../issues/158)), one access point ([#163](../../issues/163)), simple login pages confirmed by the router ([#167](../../issues/167))
- the slide switch can also control the guest Wi-Fi, the own Wi-Fi ([#203](../../issues/203)), the Wi-Fi uplink or the LEDs ([#161](../../issues/161)); the kill switch can open by itself at a login page ([#159](../../issues/159))
- WAN socket as a second LAN socket ([#165](../../issues/165)), warning about an address conflict with the uplink ([#169](../../issues/169)), diagnose page ([#170](../../issues/170))
- fixed: while the VPN is wanted but not up, the devices' DNS questions no longer reach the uplink ([#132](../../issues/132))

New since rc16 (rc17 to rc23 and v25.12.7-mg1300.1-rc1):
- **Base:** OpenWrt 25.12.7 ([#219](../../issues/219)); built on the releases of openwrt-mango2, with this image's functions as apk packages on a feed of their own (`apk upgrade`)
- **Menu:** all pages in one dropdown *Travel*, Start first; easy view Travel, Dashboard, Advanced view ([#183](../../issues/183))
- **Devices:** internet times per device ([#208](../../issues/208)), traffic per device ([#201](../../issues/201))
- **Wi-Fi:** interfaces named after their band (`2g-ap0`, `2g-sta0`, [#193](../../issues/193)), random address (BSSID) of the own Wi-Fi ([#202](../../issues/202)), the slide switch can turn the own Wi-Fi on and off ([#203](../../issues/203))
- **More:** dynamic DNS for the WireGuard server ([#206](../../issues/206)), USB port at USB 2.0 against noise on 2.4 GHz, more free memory with zram ([#198](../../issues/198), [#200](../../issues/200)), `usbmuxd` only while an Apple device is plugged in
- **Docs:** every change to OpenWrt ([0](docs/00-changes-from-openwrt.md)), every page explained ([20](docs/20-screens.md)), Tailscale, ksmbd, why OpenVPN is not built in ([7](docs/07-packages.md)), GL.iNet's firmware ([21](docs/21-stock-firmware-analysis.md))

Still to test on hardware: the [field test #80](../../issues/80) (captive portals with the VPN and the kill switch on, failover, update with *Keep Settings*, the functions new since rc16) and a second Wi-Fi network with the same name ([#174](../../issues/174)).

All open work is in the [issue tracker](../../issues).

## Contributing

Reports from real hardware are the most useful contribution right now: run `mg1300-selftest`, try one of the open test issues and post the result. Code and documentation changes are welcome too, see [CONTRIBUTING.md](CONTRIBUTING.md) and [Building, CI and tests](docs/12-building-ci-tests.md). Security problems: [SECURITY.md](SECURITY.md).

## Credits

All the hard work on this board is by **Kovasky Buezo**: the device tree, the NAND image definition, the mt76 TX power patch, the dumps and the analysis of GL.iNet's firmware. This repository started as a copy of his project, with the CI moved to GitHub Actions and additions on top. Without his work there would be no plain OpenWrt for the Mango 2. His commits are in [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2). Thank you, Kovasky!

- Write-up: [Vanilla OpenWrt on the GL.iNet Mango 2](https://kovasky.me/blogs/glinet_mango2_vanilla_openwrt/)
- Original repository: [Agrajag.cloud/openwrt-gl-mg1300](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300) (GPL-2.0)
- [OpenWrt](https://openwrt.org/), whose ramips/mt7621 target and mt76 driver this builds on

> [!NOTE]
> This project was created with AI assistance. Everything is tested in CI, but hardware behaviour is only known where the [status](#status) says so. This is an independent community project and is not affiliated with GL.iNet or the OpenWrt project.

## License

GPL-2.0, see [LICENSE](LICENSE).
