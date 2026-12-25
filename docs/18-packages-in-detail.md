# 18. The packages in detail

What each apk package of TravelWrt and of openwrt-mango2 contains, what you see of it, the commands and settings it brings, how to install it on its own and how to remove it. How the packages reach the router (feeds, `apk upgrade`, installer) is on [7. Packages](07-packages.md#the-packages-of-this-image-and-apk-upgrade).

> [!NOTE]
> **About the pictures.** They are taken from the real pages with made-up data, not on a router ([how](12-building-ci-tests.md#screenshots)): test data only, never real networks, names or addresses. Every page with numbers and what is behind each point: [20. Every page explained](20-screens.md).

| Package | Repository | In short | Needs | Other routers |
|---|---|---|---|---|
| [`travelwrt`](#travelwrt) | TravelWrt | the travel router functions, `travelwrt-*` commands | travelmate, mwan3, wireguard-tools, iptables-nft, nlbwmon | yes |
| [`luci-app-travelwrt`](#luci-app-travelwrt) | TravelWrt | start page, easy view, the pages for the functions | travelwrt, LuCI | yes |
| [`luci-theme-controlroom`](#luci-theme-controlroom) | TravelWrt | the Control Room theme | LuCI | yes |
| [`travelwrt-sniffer`](#travelwrt-sniffer) | TravelWrt | capture helper `travelwrt-sniffer` | tcpdump, iw | yes |
| [`luci-app-travelwrt-sniffer`](#luci-app-travelwrt-sniffer) | TravelWrt | the page **TravelWrt ➔ Capture** | travelwrt-sniffer, LuCI | yes |
| [`travelwrt-tor`](#travelwrt-tor) | TravelWrt | Tor for all devices, the tab **Tor** of **TravelWrt ➔ Tunnels** | travelwrt, tor, LuCI | **no**, optional |
| [`travelwrt-storage`](#travelwrt-storage) | TravelWrt | a USB drive as network share and with upload in the browser, the page **USB storage** | travelwrt, block-mount, ksmbd-server, dufs | yes, optional |
| [`travelwrt-mango2`](#travelwrt-mango2) | TravelWrt | everything, and the online upgrade of these images | all of the above and more | **no**, Mango 2 only |
| [`mango2-tools`](#mango2-tools) | openwrt-mango2 | `mg1300-selftest`, `mg1300-hwtest`, `mg1300-usb-power` | – | no |
| [`gl-upgrade`, `luci-app-gl-upgrade`](#gl-upgrade-and-luci-app-gl-upgrade) | openwrt-mango2 | online upgrade with signature check, page **System ➔ Updates** | – | no |
| [`mango2-release`](#mango2-release) | openwrt-mango2 | where the online upgrade of openwrt-mango2 looks | gl-upgrade | no |
| [`mango2-feed`](#mango2-feed) | openwrt-mango2 | the package feed of openwrt-mango2 and OpenWrt's kernel module feed | – | no |

Every package of TravelWrt is installed with `apk add <name>` once its feed is on the router (the [installer](03-flash.md#way-a-the-installer) adds it), and removed with `apk del <name>`. apk then also removes what was installed only as a dependency of it, and keeps a package that another one needs: with `travelwrt-mango2` installed (the TravelWrt image, or *everything* in the installer) the single packages cannot be removed on their own. To keep a dependency, install it by name first (`apk add travelwrt`). Settings you changed stay in `/etc/config` after a removal; apk keeps a changed configuration file as `*.apk-new` on an upgrade.

### Earlier package names

Up to v25.12.7-mg1300.2 the packages had other names:

| Earlier name | Now |
|---|---|
| `mango2-travel` | `travelwrt` |
| `luci-app-mango2` | `luci-app-travelwrt` |
| `mango2-sniffer` | `travelwrt-sniffer` |
| `luci-app-mango2-sniffer` | `luci-app-travelwrt-sniffer` |
| `mango2-plus` | `travelwrt-mango2` |

`apk update && apk upgrade` moves a router over: the earlier names become empty packages that pull in the new ones. They can stay. To remove one, install the new name first, otherwise apk removes the new package with it:

```sh
# apk add travelwrt-mango2 && apk del mango2-plus
```

The [installer](03-flash.md#way-a-the-installer) does all of this by itself.

## Which routers a function is for

TravelWrt began on the GL-MG1300 (Mango 2) and installs on any router with OpenWrt 25.12. So far it has been tested on the Mango 2 only ([#301](../../../issues/301)).

| Group | Functions | Package | On other routers |
|---|---|---|---|
| **Any OpenWrt router** | Start page, My Wi-Fi, guest Wi-Fi, random addresses, address range, WAN port as LAN port, tunnels, kill switch, hotel login, VPN DNS, VPN exceptions, WireGuard server, dynamic DNS, ad blocking, schedule, devices, diagnose, network map | `travelwrt`, `luci-app-travelwrt` | as they are |
| | Control Room theme | `luci-theme-controlroom` | as it is |
| | Capture | `travelwrt-sniffer`, `luci-app-travelwrt-sniffer` | monitor mode depends on the radio |
| **Travel router** | Wi-Fi uplink (Travelmate), failover, USB tethering | `travelwrt` | the uplink needs a radio, tethering a USB port |
| | Slide switch, LEDs by state, USB 3 port at USB 2.0 | `travelwrt` | only with the part: found at the install and hidden when missing ([parts of this router](17-more-functions.md#parts-of-this-router)) |
| | USB storage | `travelwrt-storage` | optional; needs a USB port and the drivers for USB storage |
| | Tor, OpenVPN, OpenConnect, IKEv2, ZeroTier | `travelwrt-tor` and the other tunnel packages | optional; Tor is slow on small processors |
| **Mango 2 only** | online upgrade of the image, the first Wi-Fi after a flash, memory settings of the 128 MB board | `travelwrt-mango2` | not installed |
| | `mg1300-selftest`, `mg1300-hwtest`, `mg1300-usb-power` | `mango2-tools` (openwrt-mango2) | not installed |

What the shared packages expect: one radio per band (named `radio_2g` and `radio_5g`; with two radios on one band they keep their names), and a LAN bridge `br-lan` for the address range and the WAN port.

## travelwrt

The functions of a travel router as shell scripts, init scripts and first-boot settings. No page of its own: [`luci-app-travelwrt`](#luci-app-travelwrt) is the user interface, the commands work without it.

**What it sets up at the install** (first-boot scripts in `/etc/uci-defaults`, they run at the install and at every upgrade, and only add what is missing):

| Script | What |
|---|---|
| `00-travelwrt-migrate`, service `travelwrt-migrate` | takes over the settings of a router from the names up to `-mg1300.6` ([the rename](03-flash.md#the-rename-from-mg1300-to-travelwrt)); also at boot, for a restored old backup |
| `10-travelwrt-radio-names` | radios named `radio_2g` and `radio_5g`, so that settings and pages find them by band; their interfaces `2g-ap0`, `2g-sta0`, `5g-ap0` (`ifname_prefix`, on a router being set up) |
| `40-travelwrt-tethering` | an interface for USB tethering (phone over USB), used by the failover |
| `41-travelwrt-usbmuxd` | switches on the service `travelwrt-usbmuxd` (usbmuxd only while an Apple device is plugged in), also on an upgrade by `apk upgrade` |
| `42-travelwrt-travelmate` | Travelmate on: uplinks on the 2.4 GHz radio (5 GHz stays for your own Wi-Fi), login page detection on, no open networks joined by itself, its own internet check off (it would drop a hotel network before the login) |
| `44-travelwrt-dns` | the DNS settings for the tunnel ([DNS](08-slide-switch.md#dns-while-the-tunnel-is-up)) |
| `45-travelwrt-wan-metric`, `46-travelwrt-failover` | route metrics: cable (10) before phone (20) before Wi-Fi uplink (30); mwan3 failover between them |
| `50-travelwrt-switch` | the slide switch: what it does by default (on GL.iNet routers the VPN, elsewhere nothing) |
| `51-travelwrt-hw` | looks for a slide switch, LEDs and a USB 3 port ([parts of this router](17-more-functions.md#parts-of-this-router)) |
| `52-travelwrt-leds` | the [LEDs by state](17-more-functions.md#leds), on for the GL-MG1300, off on other routers |
| `95-travelwrt-adblock` | adblock-fast prepared but off |
| `/etc/board.d/98-travelwrt-lan` | LAN `192.168.8.1` instead of OpenWrt's `192.168.1.1`, only while no address is set (a fresh flash); a running router keeps its address unless you ask the installer |

**Services** (`/etc/init.d`): `travelwrt-usbmuxd` (late in the boot: `usbmuxd` for iPhone tethering out of the boot, a hotplug script runs it while an Apple device is plugged in, about 2 MB of RAM; `travelwrt.usb.usbmuxd_on_demand 0` leaves it alone), `travelwrt-switch` (keeps the tunnel, the kill switch, the DNS and the LEDs as they should be: at once when the switch moves, an interface or a setting changes or the firewall restarts, else every 15 s with the VPN on and every 60 s with it off; every 3 s while the hotel login is open), `travelwrt-dns`, `travelwrt-schedule`, `travelwrt-usb` (early in the boot: the USB port at USB 2.0 if chosen), `travelwrt-apply` (no daemon: procd calls it after a change of `network`, `wireless`, `system`, `travelwrt`, `ddns` or `travelmate`, also after LuCI's *Save & Apply* and its rollback; the devices get new addresses when the address range changed, cron follows a new time zone, [#235](../../../issues/235)).

**Commands** (`/usr/sbin`, each with `status` for a JSON overview; most pages call them):

| Command | What | Details |
|---|---|---|
| `travelwrt-switch` | slide switch and tunnel | [8. Slide switch](08-slide-switch.md) |
| `travelwrt-killswitch` | clients only through the tunnel while the VPN is on | [kill switch](08-slide-switch.md) |
| `travelwrt-portal-login` | click-through login pages of hotels and trains | [hotel login](08-slide-switch.md) |
| `travelwrt-vpn` | VPN setup from a WireGuard configuration (text or `.conf` file) | [8. VPN setup](08-slide-switch.md#vpn-setup) |
| `travelwrt-dns` | DNS servers of uplink and tunnel | [DNS](08-slide-switch.md#dns-while-the-tunnel-is-up) |
| `travelwrt-split` | VPN exceptions: devices and domains past the tunnel | [VPN exceptions](17-more-functions.md#vpn-exceptions) |
| `travelwrt-uplink` | Wi-Fi uplink: scan, connect, order, per-network settings | [19. Travelmate](19-internet.md#travelmate-hotel-and-airport-wi-fi), [per network](19-internet.md#per-wi-fi-network-more) |
| `travelwrt-failover` | cable, phone, Wi-Fi uplink: which one is used | [19. Failover](19-internet.md#fallback-order-and-failover-wired-tethering-wi-fi) |
| `travelwrt-clients` | devices: names, block | [Devices](17-more-functions.md#devices) |
| `travelwrt-guest` | guest Wi-Fi with its own network and QR code | [Guest Wi-Fi](17-more-functions.md#guest-wi-fi) |
| `travelwrt-schedule` | Wi-Fi, guest Wi-Fi, LEDs off and on at fixed times, restart | [Schedule](17-more-functions.md#schedule) |
| `travelwrt-wifi` | random addresses (BSSID) for the own and the guest Wi-Fi | [Address of my Wi-Fi](17-more-functions.md#address-of-my-wi-fi) |
| `travelwrt-usb` | the USB port at USB 2.0 only, against noise on 2.4 GHz | [USB port](17-more-functions.md#usb-port) |
| `travelwrt-leds` | LEDs by state | [LEDs](17-more-functions.md#leds) |
| `travelwrt-wgserver` | WireGuard server: reach home from outside | [WireGuard server](17-more-functions.md#wireguard-server) |
| `travelwrt-ddns` | Dynamic DNS for it, with the optional `ddns-scripts` | [Dynamic DNS](17-more-functions.md#dynamic-dns) |
| `travelwrt-lan` | address range of the router, WAN port as LAN port | [Address range](17-more-functions.md#address-range-and-wan-port) |
| `travelwrt-adblock` | adblock-fast on and off | [ad blocking](17-more-functions.md#ad-blocking) |
| `travelwrt-path` | network map, trace route, public address | [Network map](17-more-functions.md#network-map) |
| `travelwrt-hw` | parts of the router: slide switch, LEDs, USB 3 port | [Parts of this router](17-more-functions.md#parts-of-this-router) |
| `travelwrt-diagnose` | the way to the internet step by step | [Diagnose](17-more-functions.md#diagnose) |
| `travelwrt-setup` | backend of My Wi-Fi and of More functions ➔ Router | [6. First things](06-tweaks.md#first-things-after-the-flash) |
| `travelwrt-config-export`, `travelwrt-config-import` | move the settings of GL's firmware | [13. Config migration](13-config-migration.md) |

**Settings:** `/etc/config/travelwrt` (switch, failover, USB, LEDs, schedule, exceptions), kept across a flash with *Keep settings* (`/lib/upgrade/keep.d/travelwrt`). `mg1300-selftest` (of openwrt-mango2) runs the checks in `/usr/share/travelwrt/selftest.d` too.

**Remove:** `apk del luci-app-travelwrt travelwrt`: the pages need it, so both go together, and with them Travelmate, mwan3 and the WireGuard tools, unless you installed those by name. Your settings stay in `/etc/config`.

## luci-app-travelwrt

The pages for everything in travelwrt, a start page and the dashboard cards.

| Page | Menu | Picture |
|---|---|---|
| Start page: tiles for internet, VPN, Wi-Fi with QR code, devices | **Start** (`/` after login) | ![start page](images/screens/start.png) [every point](20-screens.md#start) |
| Wi-Fi uplink: scan, connect, saved networks, access points of one name ([#174](../../../issues/174)) | **TravelWrt ➔ Wi-Fi uplink** | ![Wi-Fi uplink](images/screens/uplink.png) [every point](20-screens.md#wi-fi-uplink) |
| My Wi-Fi: name, password, WPA3, country, random address | **TravelWrt ➔ My Wi-Fi** | ![My Wi-Fi](images/screens/wifi.png) [every point](20-screens.md#my-wi-fi) |
| WireGuard profiles: paste the configuration or pick the `.conf` file | **TravelWrt ➔ Tunnels ➔ WireGuard** | ![WireGuard profile](images/screens/tunnels-profile.png) [every point](20-screens.md#tunnels-profile) |
| Tunnel profiles, active tunnel and slide switch: hotel login, function of the switch, kill switch | **TravelWrt ➔ Tunnels** | ![Tunnels](images/screens/tunnels.png) [every point](20-screens.md#tunnels), [switch](20-screens.md#tunnels-switch--kill-switch) |
| Network map: the way of the traffic, trace route, public address | **TravelWrt ➔ Network map** | ![Network map](images/screens/network.png) [every point](20-screens.md#network-map) |
| Devices | **TravelWrt ➔ Devices** | ![Devices](images/screens/devices.png) [every point](20-screens.md#devices) |
| Guest Wi-Fi | **TravelWrt ➔ Guest Wi-Fi** | ![Guest Wi-Fi](images/screens/guest.png) [every point](20-screens.md#guest-wi-fi) |
| More functions: admin password and time zone, schedule, LEDs, VPN exceptions, WireGuard server, dynamic DNS, address range, USB port | **TravelWrt ➔ More functions** | ![More functions](images/screens/more.png) [every point](20-screens.md#more-functions) |
| Diagnose | **TravelWrt ➔ Diagnose** | ![Diagnose](images/screens/diagnose.png) [every point](20-screens.md#diagnose) |
| Dashboard cards: uplinks, VPN, finish setup | **Dashboard** (with `luci-mod-dashboard`) | ![Dashboard](images/screens/dashboard.png) [every point](20-screens.md#dashboard) |

All pages are in the dropdown **TravelWrt** ([the menu TravelWrt](16-control-room-theme.md#the-menu-travelwrt)), the start page is its first entry, **Start**. With [luci-theme-controlroom](#luci-theme-controlroom) the menu starts in the easy view with these pages; **Advanced** shows the whole LuCI menu with the dropdown.

**Behind the pages:** a ucode plugin of rpcd (`/usr/share/rpcd/ucode/travelwrt`, object `travelwrt-state`) that reads what the pages show when they open inside rpcd, rpcd plugins (`/usr/libexec/rpcd/travelwrt*`) that call the commands of travelwrt for everything else, and ACLs that allow exactly those calls. A LuCI user without the right of a page does not see it.

**Remove:** `apk add travelwrt && apk del luci-app-travelwrt`; the functions keep running. Without the first command apk removes them too.

## luci-theme-controlroom

A LuCI theme in four variants: **controlroom** (follows the light or dark setting of the browser), **-dark**, **-light**, **-mono** (one colour, for e-ink and high contrast). Details and every page: [16. Control Room theme](16-control-room-theme.md).

| Dark | Light | Mono |
|---|---|---|
| ![dark](images/screens/start.png) | ![light](images/screens/start-light.png) | ![mono](images/screens/start-mono.png) |

At the install it becomes the theme once (`60-travelwrt-theme-controlroom`); choose another under **System ➔ System ➔ Language and Style**, it stays. Its stylesheets carry a version that changes with every image and `apk upgrade`, so the browser does not keep old ones ([#173](../../../issues/173)). Needs only LuCI: it can be installed alone on any OpenWrt 25.12, without the travel functions.

**Remove:** choose another theme first, then `apk del luci-theme-controlroom`.

## travelwrt-sniffer

`travelwrt-sniffer`: records the traffic of your own network with tcpdump into RAM or onto a USB stick, or opens a monitor interface on a radio. Only for networks and devices you own or may test. Details, commands and limits: [14. Capture hotspot](14-sniffing.md).

**Remove:** `apk del luci-app-travelwrt-sniffer travelwrt-sniffer`; tcpdump and iw go too, unless you installed them by name.

## luci-app-travelwrt-sniffer

The page **TravelWrt ➔ Capture**: a new recording (interface `br-lan` for what your devices send, or the Wi-Fi monitor interface; RAM or USB stick; file size, number of files as a ring, stop after minutes, a tcpdump filter), start and stop, the list of recordings to download or delete, and the networks per channel of each band.

![Capture page](images/screens/capture.png)

Every point of the page: [20. Capture](20-screens.md#capture).

**Remove:** `apk add travelwrt-sniffer && apk del luci-app-travelwrt-sniffer` keeps the command.

## Tunnel packages

Optional, not in the image: `travelwrt-openvpn`, `travelwrt-openconnect`, `travelwrt-ikev2`, `travelwrt-zerotier`. Each adds its tab to **TravelWrt ➔ Tunnels** and pulls in the program. **Remove:** `apk del`; it deletes the tunnel's settings first. [23. Other tunnels](23-tunnels.md)

## travelwrt-tor

Optional, not in the image. `travelwrt-tor` and the tab **Tor** of **TravelWrt ➔ Tunnels** send TCP and DNS of all devices through Tor and block everything else; the service `travelwrt-tor` runs its own Tor (the stock service of the package `tor` is switched off). Use cases, modes, settings and performance: [22. Tor](22-tor.md).

**Remove:** `apk del travelwrt-tor`; it switches Tor off first, and `tor` goes too unless you installed it by name. Tor's data in `/srv/travelwrt-tor` stays.

## travelwrt-storage

Optional, not in the image. `travelwrt-storage`, the page **TravelWrt ➔ USB storage**, the service `travelwrt-storage` (upload with `dufs`) and the share `travel` of `ksmbd`; the password is in `/etc/travelwrt-storage.pw`, readable by root only and kept over an update of the image. [How it works](17-more-functions.md#usb-storage).

**Remove:** `apk del travelwrt-storage`; it stops sharing first. Files on the drive stay.

## travelwrt-mango2

For the GL-MG1300 only. Pulls in all packages above and what a travel router needs from OpenWrt's feeds: `luci-app-travelmate`, `luci-app-mwan3`, `luci-proto-wireguard`, `luci-mod-dashboard`, `luci-theme-footstrap`, `https-dns-proxy` with its page (off), `adblock-fast` with its page (off), and `mango2-tools`, `gl-upgrade`, `luci-app-gl-upgrade` of openwrt-mango2.

It replaces `mango2-release` of openwrt-mango2 (they conflict): it brings the keys and sources of TravelWrt, so that

- the online upgrade (**System ➔ Updates**) offers the TravelWrt images of openwrt-mango2, checked with openwrt-mango2's key [`mango2.pub`](../rootfs/etc/gl-upgrade.d/mango2.pub) ([10. Online upgrade](10-online-upgrade.md));
- `apk` knows this repository's feed (`/etc/apk/repositories.d/mango2-plus.list`, key `/etc/apk/keys/mango2wrt-plus.pem`); a release candidate uses the feed of release candidates;
- after a fresh flash it sends the first Wi-Fi `TravelWrt-XXXX` (password `TravelWrt`) for 15 minutes after each start, so that the router can be set up without a cable, until *My Wi-Fi* sets a password of your own (`travelwrt-first-wifi`, [Flash](03-flash.md#first-flash-from-gls-firmware));
- while the online upgrade is switched on, a check every 6 hours shows a newer release on the status page and on the start page (tile *Router*) (`travelwrt-update-check`, the card *GL-MG1300 Firmware*); switched off, the router never asks GitHub by itself.

The TravelWrt image is openwrt-mango2 with `travelwrt-mango2` installed. **Remove:** `apk del travelwrt-mango2` also removes the packages that came only as its dependencies, which on the TravelWrt image is all of TravelWrt; to keep some, install them by name first (`apk add luci-app-travelwrt luci-theme-controlroom`). Put `mango2-release` back with `apk add mango2-release` for the online upgrade of openwrt-mango2.

## mango2-tools

Part of openwrt-mango2 and of every image.

- `mg1300-selftest`: checks the image on the router (radios, partitions, LEDs, switch, settings of travelwrt if installed; from openwrt-mango2 v25.12.7-mango2.2 on also the [crash log](https://github.com/AIMutant/openwrt-mango2/blob/main/mango2/README.md#crash-log)): [4. Test it](04-test.md).
- `mg1300-hwtest [gpio|leds|events]`: hardware checks (GPIO lines of switch, reset and USB power, the LEDs one by one, the events of buttons and switch), with output to paste into a hardware report.
- `mg1300-usb-power`: the power of the USB port on and off (GPIO 12), for a stuck modem or stick.

## gl-upgrade and luci-app-gl-upgrade

The online upgrade: looks for a newer release on GitHub, downloads the image, checks checksum and `usign` signature and flashes it with your settings. Off until you switch it on. The page is **System ➔ Updates** ([every point](20-screens.md#updates)). Where it looks and with which key comes from [`mango2-release`](#mango2-release) or [`travelwrt-mango2`](#travelwrt-mango2). Details: [10. Online upgrade](10-online-upgrade.md).

## mango2-release

Part of openwrt-mango2: the online upgrade looks at the releases of openwrt-mango2 and checks them with its key `mango2.pub`. `travelwrt-mango2` takes its place.

## mango2-feed

Part of openwrt-mango2: the package feed of the openwrt-mango2 release (`/etc/apk/repositories.d/mango2.list`: its own packages and the patched WLAN drivers) and, at the first boot, OpenWrt's kernel module feed in `distfeeds.list`. The kernel of openwrt-mango2 is OpenWrt's (same hash), so `apk add kmod-…` takes OpenWrt's modules ([7. Packages](07-packages.md#the-packages-of-this-image-and-apk-upgrade)).
