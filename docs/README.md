# Documentation

How to move a GL.iNet GL-MG1300 (Mango 2) from GL's firmware to this OpenWrt image and keep it running.

What this image changes compared to plain OpenWrt, with the defaults and how to undo each change: **[0. Changes to OpenWrt](00-changes-from-openwrt.md)**.

| Step | Page |
|---|---|
| 1 | [Back up the old firmware (MTD dump)](01-backup.md) |
| 2 | [Get the new firmware](02-download.md) |
| 3 | [Flash it (or install the packages on openwrt-mango2), update later, go back](03-flash.md) |
| 4 | [Test it (`mg1300-selftest`, `mg1300-hwtest`)](04-test.md) |
| 5 | [FAQ and troubleshooting](05-faq.md) |
| 6 | [Tweaks: Travelmate, WireGuard switch, tethering and more](06-tweaks.md) |

Reference:

| Page | Content |
|---|---|
| [7. Packages](07-packages.md) | what is built in, this image's own apk packages and their feed, `apk upgrade`, kernel modules, USB tethering details |
| [8. Slide switch and WireGuard](08-slide-switch.md) | options, behaviour, what is not verified yet |
| [9. TX power](09-tx-power.md) | the opt-in 25 dBm setting |
| [10. Online upgrade (`gl-upgrade`)](10-online-upgrade.md) | works only with a public repository |
| [11. Hardware, related devices, repository layout](11-hardware-and-layout.md) | board facts, links to the OpenWrt Table of Hardware |
| [12. Building, CI, tests, staying in sync](12-building-ci-tests.md) | for contributors |
| [13. Move your GL.iNet settings](13-config-migration.md) | `mg1300-config-export` / `mg1300-config-import` |
| [14. Capture hotspot: sniffing](14-sniffing.md) | install, tcpdump, monitor mode, what survives updates |
| [15. USB LTE/4G modem](15-lte-modem.md) | drivers from the release, ModemManager, LuCI, known pitfalls |
| [16. Control Room theme](16-control-room-theme.md) | variants, easy and advanced view, every page with a picture |
| [17. Devices, guest Wi-Fi, schedule and more](17-more-functions.md) | device list, guest Wi-Fi, schedule, VPN exceptions, WireGuard server, diagnose, settings per Wi-Fi network |
| [18. The packages in detail](18-packages-in-detail.md) | every apk package: what it contains, its pages with pictures, commands, settings, how to install and remove it |

Conventions: commands starting with `$` run on your computer, commands starting with `#` run on the router (SSH as `root`). The router's address is `192.168.8.1` after the first OpenWrt boot; on GL's firmware it is `192.168.8.1`.

Several things below are marked **not verified on hardware**. They follow documentation or analysis, nobody has tried them on a Mango 2 yet. When you try one, please report the result in the matching [issue](../../../issues).

Credits for the device support go to Kovasky Buezo, see the [README](../README.md#credits).
