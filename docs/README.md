# TravelWrt documentation

TravelWrt gives a router on OpenWrt the interface and the functions of a travel router: a start page, a Wi-Fi uplink for hotel networks, WireGuard on the slide switch with a kill switch, guest Wi-Fi, failover and more. For the GL.iNet GL-MG1300 (Mango 2) it comes as the TravelWrt image; on other routers with OpenWrt 25.12 the packages install on their own.

**New here?** Read [Changes to OpenWrt](00-changes-from-openwrt.md) for what this image does differently, then follow *Get started* from step 1.

## Get started

From GL's firmware to a working travel router.

| Step | Page | What it covers |
|---|---|---|
| 1 | [Back up the old firmware](01-backup.md) | MTD dump; the `factory` partition with the Wi-Fi calibration cannot be recreated |
| 2 | [Get the new firmware](02-download.md) | `mango2-travelwrt.bin` or `mango2-openwrt.bin` from the releases of openwrt-mango2; checksum and signature |
| 3 | [Flash it](03-flash.md) | from GL's firmware or U-Boot, the first Wi-Fi without a cable, the installer, updates, going back |
| 4 | [Test it](04-test.md) | `mg1300-selftest`, `mg1300-hwtest`; [speed, load, memory and temperature](04-test.md#48-load-memory-and-temperature) |
| 5 | [First steps and tweaks](06-tweaks.md) | admin password and Wi-Fi after the flash; every function with where it is, its default and its page |

Stuck? [FAQ and troubleshooting](05-faq.md).

## Use it

| Page | What it covers |
|---|---|
| [Every page explained](20-screens.md) | every page as a picture with numbers: what each point does and what is behind it |
| [Internet](19-internet.md) | Wi-Fi uplink with Travelmate, login pages, settings per network, USB tethering, failover |
| [VPN, slide switch and kill switch](08-slide-switch.md) | VPN setup, the switch and its functions, DNS with the VPN, the hotel login |
| [Devices, guest Wi-Fi and more](17-more-functions.md) | devices, network map and trace route, guest Wi-Fi, router settings, schedule, LEDs, VPN exceptions, WireGuard server, address range, diagnose, encrypted DNS, ad blocking |
| [Control Room theme](16-control-room-theme.md) | start page, easy and advanced view, Save and Unsaved Changes, dashboard cards, variants, phones |
| [Online upgrade](10-online-upgrade.md) | `gl-upgrade`, signed releases, the update hint |

## Go further

| Page | What it covers |
|---|---|
| [Move your GL.iNet settings](13-config-migration.md) | `travelwrt-config-export` and `travelwrt-config-import` |
| [Tor](22-tor.md) | optional: all devices through Tor, use cases, modes, exit countries, what is blocked, performance |
| [Tunnels](23-tunnels.md) | profiles; optional OpenVPN, OpenConnect, IKEv2, ZeroTier; what was tested |
| [Capture](14-sniffing.md) | the capture page, `tcpdump`, monitor mode, what survives updates |
| [TX power](09-tx-power.md) | the opt-in 25 dBm setting |
| [USB LTE/4G modem](15-lte-modem.md) | drivers, ModemManager, LuCI, known pitfalls |

## Reference

| Page | What it covers |
|---|---|
| [Changes to OpenWrt](00-changes-from-openwrt.md) | every change with its default and how to undo it |
| [Packages](07-packages.md) | what is built in, the apk packages and their feed, `apk upgrade`, kernel modules, USB tethering |
| [The packages in detail](18-packages-in-detail.md) | every apk package: contents, pages, commands, settings, install and removal |
| [Hardware and repository layout](11-hardware-and-layout.md) | board facts, related devices, where things are in this repository |
| [Building, CI, tests](12-building-ci-tests.md) | the build, the tests, the screenshots, staying in sync with OpenWrt |
| [GL.iNet's firmware](21-stock-firmware-analysis.md) | boot loader, flash layout and what GL's firmware contains, looked at from the dumps |
| [Changelog](../CHANGELOG.md) | what changed in each release, and what is verified on hardware |

## Names

| Name | What it is |
|---|---|
| **TravelWrt** | this project: the travel-router functions and pages, as apk packages |
| **the TravelWrt image** | `mango2-travelwrt.bin`: OpenWrt for the Mango 2 with all of TravelWrt built in, from the releases of openwrt-mango2 |
| **openwrt-mango2** | plain OpenWrt for the Mango 2 (`mango2-openwrt.bin`), the base of the TravelWrt image |
| `travelwrt`, `luci-app-travelwrt`, `luci-theme-controlroom`, `travelwrt-sniffer`, `luci-app-travelwrt-sniffer`, `travelwrt-mango2` | the packages ([in detail](18-packages-in-detail.md)); up to v25.12.7-mg1300.2 called `mango2-travel`, `luci-app-mango2`, `mango2-sniffer`, `luci-app-mango2-sniffer` and `mango2-plus`, which stay as empty transition packages so that `apk upgrade` moves a router over |
| `travelwrt-*` | the commands on the router |
| *mango2wrt-plus*, *Mango2 Wrt+* | the earlier name of TravelWrt (until rc4); still in a few file names on the router, such as `/etc/apk/keys/mango2wrt-plus.pem` and `/usr/share/travelwrt/version/` |

## Conventions

- Commands starting with `$` run on your computer, commands starting with `#` on the router (SSH as `root`).
- The router answers on `192.168.8.1`, as on GL's firmware; with openwrt-mango2 alone it is OpenWrt's `192.168.1.1`.
- Menu paths are written **TravelWrt ➔ My Wi-Fi**: the menu *TravelWrt*, then the page.
- Each function starts with a short card: **Where** to find it, the **Default**, how to **Undo** it, and the **Issue** with its history.
- **Not verified on hardware** marks what follows documentation or analysis but has not been tried on a Mango 2 yet. If you try it, please report the result in the matching [issue](../../../issues).

The numbers of the pages (`00` to `21`) stay as they are, so links from issues and elsewhere keep working.

Credits for the device support go to Kovasky Buezo, see the [README](../README.md#credits).
