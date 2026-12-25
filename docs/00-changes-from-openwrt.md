# 0. What this image changes compared to OpenWrt

The base is an unchanged, pinned OpenWrt release (25.12.7): kernel, packages, LuCI and `apk` come from upstream. On top of it this image adds device support for the Mango 2 and a set of travel-router changes. This page lists **every** change, what it does by default and how to undo it. Details are on the linked pages.

Everything this image adds comes as apk packages: `travelwrt` (services, commands, defaults), `luci-app-travelwrt` (pages), `luci-theme-controlroom` (theme), `travelwrt-sniffer` and `luci-app-travelwrt-sniffer` (capture), and `travelwrt-mango2` (all of them, and the release source of this image). They come built into the image, or on a router with openwrt-mango2 through the [installer](03-flash.md#two-ways-to-install), which asks which of them you want. Optional and not in the image are `travelwrt-storage` ([USB storage](17-more-functions.md#usb-storage)), `travelwrt-tor` ([Tor for all devices](22-tor.md)) and the packages of the [other tunnels](23-tunnels.md). `apk upgrade` updates them; `apk info -W /path/to/file` names the package of a file ([packages](07-packages.md#the-packages-of-this-image-and-apk-upgrade)).

Legend for the *Default* column: **on** works right after the flash, **off** is installed but has to be switched on, **–** is no setting.

## Device support (needed to boot)

These are in [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2), the plain OpenWrt image for the Mango 2 that this image is built on; everything below this section is only in TravelWrt.

| Change | Default | Why | Details |
|---|---|---|---|
| Device tree, NAND image definition, LEDs, slide switch, reset button, USB power on GPIO 12 | – | upstream OpenWrt has no image for the GL-MG1300 | [11. Hardware](11-hardware-and-layout.md) |
| Self-test, hardware checks, USB power switch, online upgrade (`gl-upgrade`, **System ➔ Updates**) | upgrade off | for every image of the Mango 2 | [4. Test](04-test.md), [10. Online upgrade](10-online-upgrade.md) |
| `board.json` kept in RAM instead of on the flash (backport of an upstream patch) | – | fewer writes to the flash at every boot | [openwrt-mango2 commits](https://github.com/AIMutant/openwrt-mango2/commits/main) |
| mt76 Wi-Fi driver: parameter `max_txpower` for more than the calibrated TX power | off (`0`) | GL's firmware runs at 25 dBm | [9. TX power](09-tx-power.md) |

## Default settings that differ from OpenWrt

Set on the first boot by the scripts in `rootfs/etc/uci-defaults/` and `rootfs/etc/board.d/`. An update with *Keep Settings* keeps what you changed.

| Change | Default | Undo | Details |
|---|---|---|---|
| LAN address `192.168.8.1` instead of `192.168.1.1` (the address of GL's firmware) | on | **TravelWrt ➔ More functions ➔ Address range**, or **Network ➔ Interfaces ➔ lan** | [Address range](17-more-functions.md#address-range-and-wan-port) |
| First Wi-Fi `TravelWrt-XXXX` (password `TravelWrt`) on 2.4 GHz for 15 minutes after a fresh flash, until a Wi-Fi password of your own is set; OpenWrt starts with Wi-Fi off (only `travelwrt-mango2`, the TravelWrt image) | on | set a Wi-Fi password of your own (**TravelWrt ➔ My Wi-Fi**), or `/usr/libexec/travelwrt-first-wifi off` | [Flash](03-flash.md#first-flash-from-gls-firmware) |
| Radios named `radio_2g` and `radio_5g` instead of `radio0`/`radio1`; their interfaces `2g-ap0`, `2g-sta0`, `5g-ap0` instead of `phy0-ap0`… (on a router being set up; by hand on one in use, [#193](../../../issues/193)) | on | rename them in `/etc/config/wireless` (and in every setting that points to them); `uci set wireless.radio_2g.ifname_prefix='phy0-'` (`radio_5g`: `phy1-`) for the old interface names | [Limits and names](19-internet.md#limits) |
| Wi-Fi uplink with Travelmate ready to use: 2.4 GHz, login page detection on, own internet check off | on | **Services ➔ Travelmate ➔ Enabled** off | [Travelmate](19-internet.md#travelmate-hotel-and-airport-wi-fi) |
| `usbmuxd` (iPhone tethering) not at boot, only while an Apple device is plugged in (about 2 MB of RAM) | on | `uci set travelwrt.usb.usbmuxd_on_demand=0; uci commit travelwrt; /etc/init.d/usbmuxd enable; /etc/init.d/usbmuxd start` | [USB tethering](19-internet.md#usb-tethering) |
| Interface `tether_usb` for USB tethering (Android) in the `wan` zone | on | delete the interface under **Network ➔ Interfaces** | [USB tethering](07-packages.md#usb-tethering) |
| Metrics: cable 10, USB tethering 20, Wi-Fi uplink 30, tunnel 1 | on | **Network ➔ Interfaces ➔ Advanced settings** | [Failover](19-internet.md#fallback-order-and-failover-wired-tethering-wi-fi) |
| Failover with `mwan3`: pings over every uplink, traffic moves to one that works | on | **Network ➔ MultiWAN Manager**, or `/etc/init.d/mwan3 disable` | [Failover](19-internet.md#fallback-order-and-failover-wired-tethering-wi-fi) |
| Plain DNS of the uplink; `https-dns-proxy` installed but off (it blocks every login page) | encrypted DNS off | **Services ➔ HTTPS DNS Proxy** | [Encrypted DNS](17-more-functions.md#encrypted-dns) |
| DNS follows the VPN: while the tunnel is up only its DNS servers are asked | on | `uci set travelwrt.switch.vpn_dns=0` | [DNS with the tunnel](08-slide-switch.md#dns-while-the-tunnel-is-up) |
| Internal domains of the VPN get no answer while it is down; optionally asked at the network's DNS while the VPN is off on purpose | no answer | **TravelWrt ➔ Tunnels ➔ WireGuard**, or `travelwrt-vpn direct 1` | [Internal domains](08-slide-switch.md#internal-domains-of-the-vpn) |
| White LED shows the state of the tunnel | on | **System ➔ LED Configuration** | [Slide switch](08-slide-switch.md) |
| Control Room theme instead of Bootstrap | on | **System ➔ System ➔ Language and Style** | [16. Control Room](16-control-room-theme.md) |
| Ad blocking `adblock-fast` with two small lists | off | – | [Ad blocking](17-more-functions.md#ad-blocking) |
| Kernel memory reserve `vm.min_free_kbytes` 4 MB instead of 16 MB, GL's value for this board: about 28 MB more available memory (25 ➔ 53 MB measured, [#198](../../../issues/198)); only `travelwrt-mango2` | on | set `16384` in `/etc/sysctl.d/20-travelwrt-memory.conf` and reboot (kept over upgrades) | [#198](../../../issues/198) |
| zram swap: compressed swap in RAM, half the RAM in size, `lzo-rle`; takes the pressure when memory gets short (measured: 43 MB in `/tmp`, no process killed, [#200](../../../issues/200)); only `travelwrt-mango2` | on | `/etc/init.d/zram stop; /etc/init.d/zram disable` (stays off over upgrades); size with `uci set system.@system[0].zram_size_mb=32` | [#200](../../../issues/200) |
| `nlbwmon` counts the traffic per device for the Devices page ([#201](../../../issues/201)); the kernel's limit for socket receive buffers `net.core.rmem_max` 512 KB instead of 176 KB, which nlbwmon asks for | on | `apk del nlbwmon` is refused (a dependency): `/etc/init.d/nlbwmon stop; /etc/init.d/nlbwmon disable`; the limit in `/etc/sysctl.d/21-travelwrt-nlbwmon.conf` | [#201](../../../issues/201) |
| Update check every 6 hours (cron) | off until the online upgrade is switched on | **System ➔ Updates** | [10. Online upgrade](10-online-upgrade.md) |
| More files kept over an update: `/root`, `/etc/wireguard`, `/etc/travelmate`, `/etc/crontabs` and more | on | `rootfs/lib/upgrade/keep.d/travelwrt` | [Files that survive updates](06-tweaks.md#files-and-sessions-that-survive-updates) |

Left as in OpenWrt on purpose, after measuring on a Mango 2 with a Wi-Fi uplink (about 100 Mbit/s):

| Setting | Why not changed | By hand |
|---|---|---|
| Packet steering (`network.globals.packet_steering=1`) | the best of the variants measured, GL's fixed split of the CPUs for WireGuard is no better ([#204](../../../issues/204)) | **Network ➔ Interfaces ➔ Global network options** |
| Flow offloading, software and hardware: off | software offloading made downloads over the Wi-Fi uplink erratic; hardware offloading only works between Ethernet ports on this board; offloaded flows skip the rules of the kill switch, the VPN exceptions and the device counters ([#205](../../../issues/205)) | **Network ➔ Firewall ➔ Routing/NAT Offloading**, not with the kill switch |

## Packages

| Change | Why | Details |
|---|---|---|
| Added: Travelmate, WireGuard, mwan3, USB tethering and storage drivers, `https-dns-proxy`, `adblock-fast`, `tcpdump`, `iw`, `screen`, `nano`, `htop`, `iperf3`, Footstrap, dashboard | travel use, nothing to install after the flash | [7. Packages](07-packages.md) |
| Replaced: `wpad-mbedtls` (full) instead of `wpad-basic`, `dnsmasq-full` instead of `dnsmasq` | 802.11v roaming; domains in firewall sets for the VPN exceptions | [7. Packages](07-packages.md) |

## Services of this image

They run in the background. Each one does nothing until it is used or switched on.

| Service | What it does | Default | Switch off | Details |
|---|---|---|---|---|
| Slide switch (`travelwrt-switch`) | turns the chosen tunnel profile on and off; also guest Wi-Fi, own Wi-Fi, Wi-Fi uplink or LEDs | on, the tunnel only once one is set up | **TravelWrt ➔ Tunnels ➔ Switch & kill switch ➔ Function** *Nothing* | [8. Slide switch](08-slide-switch.md) |
| Kill switch (`travelwrt-killswitch`) | while the VPN is on, devices reach the internet only through the tunnel | on, only while the VPN is on | **TravelWrt ➔ Tunnels ➔ Switch & kill switch ➔ Kill switch** | [Kill switch](08-slide-switch.md#kill-switch-and-hotel-login) |
| Hotel login | opens the kill switch for 5 minutes for a login page; by itself if you want | button; by itself off | – | [Hotel login](08-slide-switch.md#kill-switch-and-hotel-login) |
| DNS (`travelwrt-dns`) | picks the DNS servers for uplink and tunnel | on | `travelwrt.switch.vpn_dns=0` | [DNS](08-slide-switch.md#dns-while-the-tunnel-is-up) |
| LEDs by state (`travelwrt-leds`) | blue for the VPN, white for online without VPN, blinking while it starts or without internet | on (GL-MG1300), off elsewhere | **TravelWrt ➔ More functions ➔ LEDs** | [LEDs](17-more-functions.md#leds) |
| Guest Wi-Fi, schedule, VPN exceptions, WireGuard server, devices blocked | – | off | on their pages | [17. More functions](17-more-functions.md) |
| Online upgrade (`gl-upgrade`) | downloads, checks and flashes a new release from GitHub | off | **System ➔ Updates** | [10. Online upgrade](10-online-upgrade.md) |

## LuCI pages of this image

All of them are in one dropdown, **TravelWrt**, the first entry of the menu: in the **easy view** (Control Room theme: TravelWrt, Dashboard, Advanced view) and in the **advanced view** and with another theme, next to LuCI's unchanged menus ([the menu TravelWrt](16-control-room-theme.md#the-menu-travelwrt)); the old addresses of the pages lead there.

| Page | What | Details |
|---|---|---|
| Start | tiles for internet, VPN, Wi-Fi with QR code, devices, router | [Start page](16-control-room-theme.md#start-page) |
| My Wi-Fi | name, password, WPA3, country, random address; admin password and time zone under More functions | [First things](06-tweaks.md#first-things-after-the-flash) |
| Wi-Fi uplink | scan, tap, password; order of the saved networks; per network MAC address, access point and login | [Travelmate](19-internet.md#travelmate-hotel-and-airport-wi-fi), [per network](17-more-functions.md#per-wi-fi-network-more) |
| VPN (Status, Configuration, Slide switch) | switch and hotel login; paste the WireGuard configuration; kill switch, function of the slide switch | [8. Slide switch](08-slide-switch.md) |
| Network map | the way of the traffic: uplink, VPN, each device; trace route and public address on a button | [17. Network map](17-more-functions.md#network-map) |
| Devices, Guest Wi-Fi, More functions, Diagnose | – | [17. More functions](17-more-functions.md) |
| Updates | release check, download, flash | [10. Online upgrade](10-online-upgrade.md) |
| Capture | `tcpdump` from the browser | [14. Capture](14-sniffing.md) |
| Dashboard cards *Uplinks*, *VPN*, *Finish setup* | – | [Theme and dashboard](16-control-room-theme.md#dashboard) |

## Shell tools

`mg1300-selftest`, `mg1300-hwtest` and `mg1300-usb-power` come from openwrt-mango2; this image adds its checks to the self-test ([4. Test](04-test.md)). Its own: `travelwrt-config-export` and `-import` ([13. Move your settings](13-config-migration.md)), `travelwrt-diagnose`, `travelwrt-path` (network map, trace route), and one command per service above (`travelwrt-switch status`, `travelwrt-killswitch status`, …). All in `/usr/sbin`.

## Back to plain OpenWrt

Flash the image of [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2): plain OpenWrt with the device support and nothing on this page (upstream OpenWrt has no image for the Mango 2). Without a flash, switch off the services above; an update without *Keep Settings* starts again with the defaults on this page. Back to GL's firmware: [3. Flash](03-flash.md).
