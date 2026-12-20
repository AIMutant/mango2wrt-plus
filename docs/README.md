# Documentation

How to move a GL.iNet GL-MG1300 (Mango 2) from GL's firmware to this OpenWrt image and keep it running.

What this image changes compared to plain OpenWrt, with the defaults and how to undo each change: **[0. Changes to OpenWrt](00-changes-from-openwrt.md)**.

### Install

| Page | Content |
|---|---|
| [1. Back up the old firmware](01-backup.md) | MTD dump, keep the `factory` partition |
| [2. Get the new firmware](02-download.md) | the complete image or openwrt-mango2, checksum and signature |
| [3. Flash it](03-flash.md) | from GL's firmware or U-Boot, the first Wi-Fi without a cable, the installer, updates, going back |
| [4. Test it](04-test.md) | `mg1300-selftest`, `mg1300-hwtest` |
| [5. FAQ and troubleshooting](05-faq.md) | |

### Use

| Page | Content |
|---|---|
| [6. Tweaks: what this image adds](06-tweaks.md) | every function with where it is, its default and its page; first things after the flash |
| [19. Internet](19-internet.md) | Wi-Fi uplink with Travelmate, login pages, settings per network, USB tethering, failover |
| [8. Slide switch, VPN and kill switch](08-slide-switch.md) | VPN setup, the switch and its functions, DNS with the VPN, kill switch, hotel login |
| [17. Devices, guest Wi-Fi, schedule and more](17-more-functions.md) | devices, guest Wi-Fi, schedule, LEDs, VPN exceptions, WireGuard server, address range, diagnose, encrypted DNS, ad blocking |
| [20. Every page explained](20-screens.md) | every page as a picture with numbers: what each point does and which command or setting is behind it |
| [16. Control Room theme](16-control-room-theme.md) | start page, easy and advanced view, dashboard cards, variants |
| [10. Online upgrade](10-online-upgrade.md) | `gl-upgrade`, signed releases, the update hint |
| [9. TX power](09-tx-power.md) | the opt-in 25 dBm setting |
| [15. USB LTE/4G modem](15-lte-modem.md) | drivers, ModemManager, LuCI, known pitfalls |

### Migrate and capture

| Page | Content |
|---|---|
| [13. Move your GL.iNet settings](13-config-migration.md) | `mg1300-config-export` / `mg1300-config-import` |
| [14. Capture hotspot: sniffing](14-sniffing.md) | the capture page, tcpdump, monitor mode, what survives updates |

### Develop and reference

| Page | Content |
|---|---|
| [0. Changes to OpenWrt](00-changes-from-openwrt.md) | every change with its default and how to undo it |
| [7. Packages](07-packages.md) | what is built in, the apk packages and their feed, `apk upgrade`, kernel modules, USB tethering details |
| [18. The packages in detail](18-packages-in-detail.md) | every apk package: what it contains, its pages, commands, settings, install and removal |
| [11. Hardware, related devices, repository layout](11-hardware-and-layout.md) | board facts, links to the OpenWrt Table of Hardware |
| [12. Building, CI, tests, staying in sync](12-building-ci-tests.md) | for contributors |
| [21. GL.iNet's firmware, looked at from the dumps](21-stock-firmware-analysis.md) | boot loader, flash layout, what GL's firmware contains, ideas for this image |

Conventions: commands starting with `$` run on your computer, commands starting with `#` run on the router (SSH as `root`). The router's address is `192.168.8.1`, as on GL's firmware; with openwrt-mango2 alone it is OpenWrt's `192.168.1.1`.

Several things below are marked **not verified on hardware**. They follow documentation or analysis, nobody has tried them on a Mango 2 yet. When you try one, please report the result in the matching [issue](../../../issues).

Credits for the device support go to Kovasky Buezo, see the [README](../README.md#credits).
