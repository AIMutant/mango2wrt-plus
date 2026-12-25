# 20. Every page explained

Each page of the image as a picture with numbers, and below it what every numbered point does and what is behind it: the command it runs on the router, the setting it writes, the service it touches. The details, defaults and limits are on the page linked in each section; the complete list of changes is [0. Changes to OpenWrt](00-changes-from-openwrt.md).

> [!NOTE]
> **About the pictures.** They are taken with headless Chromium from the real pages of this repository and the real LuCI of the image (`scripts/screenshots`, [12. Screenshots](12-building-ci-tests.md#screenshots)), with a stand-in for the router that answers with made-up data: documentation addresses (`198.51.100.x`, `10.20.30.x`, `2001:db8::`), names like *Hotel Example* and `vpn.example.net`, MAC addresses `02:00:00:00:00:xx`. No real network, name, address or key. They are not taken on a router: what a page shows depends on the router's state, the pictures show one state.

**How the pages talk to the router:** what a page shows when it opens (VPN, uplink, devices, network map) is read inside rpcd by a ucode plugin (`/usr/share/rpcd/ucode/travelwrt`, ubus object `travelwrt-state`), the way LuCI reads its own data: no program is started for it, so the pages open quickly on the router's slow CPU. Everything else goes through small rpcd plugins (`/usr/libexec/rpcd/travelwrt`, `travelwrt-tools`, `travelwrt-uplink`, `travelwrt-vpn`, `travelwrt-setup`, `travelwrt-sniffer`) that call one of the `travelwrt-*` commands in `/usr/sbin`. The same commands work on the shell (`travelwrt-uplink status`, `travelwrt-clients list`, `travelwrt-path status` give what the ucode plugin gives), so everything a page can do can also be done over SSH. An ACL allows exactly these calls; a LuCI user without the right of a page does not see it. Settings of the image are in `/etc/config/travelwrt`, the rest in OpenWrt's own files (`wireless`, `network`, `firewall`, `travelmate`, `dhcp`), and survive updates.

Contents: [Menu](#the-menu) · [Start](#start) · [Wi-Fi uplink](#wi-fi-uplink) · [My Wi-Fi](#my-wi-fi) · [Network map](#network-map) · [Devices](#devices) · [Guest Wi-Fi](#guest-wi-fi) · [Tunnels](#tunnels) · [Tunnels: profile](#tunnels-profile) · [Tunnels: Switch & kill switch](#tunnels-switch--kill-switch) · [Tor](#tor) · [More functions](#more-functions) · [Diagnose](#diagnose) · [Capture](#capture) · [Updates](#updates) · [Dashboard](#dashboard) · [Advanced view, themes, phone](#advanced-view-themes-phone)

## The menu

![The menu TravelWrt opened](images/screens/menu.png)

The easy view has four entries: **TravelWrt**, a dropdown with all pages of this image, **Dashboard**, **Advanced view** and **Log out**. The menu comes from the menu files of the packages (`/usr/share/luci/menu.d/luci-app-travelwrt*.json` and the others); the theme only shows fewer of them. Which view a browser shows is kept in that browser (`localStorage`), not on the router. Details: [16. Easy view and advanced view](16-control-room-theme.md#easy-view-and-advanced-view).

## Start

![Start page with numbers](images/screens/start-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **TravelWrt**: every page of this image, the same in the easy and the advanced view | `menu.d` of `luci-app-travelwrt`, `luci-app-travelwrt-sniffer`, `luci-app-gl-upgrade` |
| 2 | **Dashboard**: LuCI's dashboard with the cards of this image | `luci-mod-dashboard`, [Dashboard](#dashboard) |
| 3 | **Advanced view**: the full LuCI menu | the theme's header (`header.ut`), stored in the browser |
| 4 | **Internet**: which way the router is online, with signal, address, gateway, DNS and the device (`2g-sta0` is the Wi-Fi uplink on 2.4 GHz); *Other Wi-Fi* leads to the Wi-Fi uplink | `travelwrt-uplink status`, netifd (`network.interface dump`); without internet a link to [Diagnose](#diagnose) |
| 5 | **VPN**: *Protected* only when the server answered and all IPv4 goes through the tunnel; server, last handshake, traffic, kill switch; **Hotel login (5 min)** opens the kill switch; the switch in the head of the tile does what the slide switch does | `travelwrt-switch status` via the plugin `travelwrt` (`vpn`); the buttons call `travelwrt-killswitch open 5` and `travelwrt-switch override off`. [8. In LuCI](08-slide-switch.md#in-luci) |
| 6 | **My Wi-Fi**: name, QR code to join, password only on request; *Change* leads to [My Wi-Fi](#my-wi-fi) | `/etc/config/wireless`; the QR code is made in the browser (`travelwrt/qrcode.js`) |
| 7 | **Devices**: who is connected now (not every DHCP lease); *Names, block* and *Traffic* | `travelwrt-clients list`, [Devices](#devices) |
| 8 | **Router**: version of the installed packages (TravelWrt, `…-mg1300.N`) and of the image (openwrt-mango2, `…-mango2.N`) when it differs; *Update available* with the new version when a newer release is out (then **Updates** is orange), last update check, time since the start; **Updates**, **Restart** (asks first) | `gl-upgrade` status, `system info`, `system reboot` |
| 9 | **More settings**: the LuCI pages with all options for what this page shows; every page of the easy view ends with such a line | links only (`travelwrt/links.js`) |
| 10 | **Advanced view (full menu)**: the same as 3 | – |
| 11 | **Footer** as in OpenWrt: LuCI, then the base *openwrt-mango2 v… (based on OpenWrt …)*, each linked to its release | `footer.ut` reads `/etc/apk/repositories.d/mango2.list` ([#234](../../../issues/234)) |
| 12 | **Diagnose**: when something does not work, the way to the check | [Diagnose](#diagnose) |

The tiles refresh on their own every few seconds. Details: [16. Start page](16-control-room-theme.md#start-page).

## Wi-Fi uplink

![Wi-Fi uplink with numbers, after a scan](images/screens/uplink-marked.png)

The router's internet from a Wi-Fi (hotel, train, phone hotspot), with [Travelmate](https://github.com/openwrt/packages/tree/master/net/travelmate). The page writes the same sections as Travelmate's own page: a station `trm_uplinkN` in `/etc/config/wireless` and an `uplink` section in `/etc/config/travelmate`, so both pages can be used side by side. Command: `travelwrt-uplink`.

| # | What | Behind it |
|---|---|---|
| 1 | **Now**: the network in use with signal, channel, speed, time, address, gateway, DNS and device | `travelwrt-uplink status` (Travelmate's state, `iwinfo`, netifd `trm_wwan`) |
| 2 | **Connect now**: drop the connection and try the saved networks from the top | `travelwrt-uplink connect` restarts Travelmate |
| 3 | **Saved networks** in the order Travelmate tries them: *Connect* takes one right away and puts it first; the row menu **⋯** moves it (*Try earlier*, *Try later*), skips it for now (*Do not use for now*), opens its settings or forgets it | `travelwrt-uplink connect ID`, `move ID up/down`, `enable ID 0/1`, `remove ID`; the order is the order of the stations in `wireless` |
| 4 | **⋯ ➔ MAC address, access point, login…** per network: MAC address (own, random per network, that of a device), one access point only, log in by itself; **Save** of the dialog keeps it for the apply | `travelwrt-uplink mac`, `pin`, `autologin`; [19. Per network](19-internet.md#per-wi-fi-network-more) |
| 5 | **Networks in range**: both radios scan at once; a row is itself the button and asks for the password if there is one | `travelwrt-uplink scan` (`iw scan` via `travelwrt-sniffer scan`); `travelwrt-uplink add SSID SECURITY BAND`, the password goes over stdin, never on a command line |
| 6 | **Hidden network…**: name, password and the BSSID, which Travelmate needs to find it | `travelwrt-uplink add … BSSID` |
| 7 | **Hide networks that need a password**: only open and OWE networks; kept in the browser | the page only |
| 8 | **Options** for all networks, saved with OpenWrt's bar at the bottom | `/etc/config/travelmate` |
| 9 | Switch to a better saved network automatically; the note says what it costs: a scan about once a minute, short hangs | `trm_proactive` (shell: `travelwrt-uplink proactive 0/1`) |
| 10 | Also use 5 GHz networks; the router's own 5 GHz Wi-Fi then follows the uplink's channel | `trm_radio` (shell: `travelwrt-uplink band5 0/1`) |
| 11 | Weakest signal to connect to | `trm_minquality` (shell: `travelwrt-uplink minsignal DBM`) |

The failover decides whether the Wi-Fi or another uplink carries the traffic ([19. Failover](19-internet.md#fallback-order-and-failover-wired-tethering-wi-fi)). Details: [19. The page Wi-Fi uplink](19-internet.md#the-page-wi-fi-uplink).

## My Wi-Fi

![My Wi-Fi with numbers](images/screens/wifi-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **Name** of the Wi-Fi | the access points in `/etc/config/wireless` |
| 2 | **Same name on 2.4 and 5 GHz**: off shows a second field for 5 GHz | – |
| 3 | **Password**: empty keeps it; after a flash the public password `TravelWrt` is refused | `travelwrt-setup wifi`, the password on stdin |
| 4 | **WPA3**: WPA2/WPA3 mixed | `encryption sae-mixed` instead of `psk2` |
| 5 | **Country**: the allowed channels and transmit power; the list is the driver's | `iwinfo countrylist`, `country` of both radios |
| 6 | OpenWrt's own bar: **Save** keeps the change under *Unsaved Changes* at the top, **Reset** drops the input, **Save & Apply** applies it with LuCI's rollback ([#235](../../../issues/235), [#294](../../../issues/294)): over Wi-Fi, connect again to the new name within 90 seconds and keep the page open, or the router takes it back | `travelwrt-setup wifi` checks the values and answers with the changes, the page stages them with LuCI's `uci.js` |
| 7 | **Address of my Wi-Fi**: the address (BSSID) the access points send ([#202](../../../issues/202)) | `travelwrt-wifi` |
| 8 | **Random addresses** on or off; *Make new addresses* makes new ones; saved with the bar, like the name | `travelwrt-wifi bssid on\|off\|new`; after the apply `/etc/init.d/travelwrt-apply` restarts the Wi-Fi fully |

After a flash, while the router has no admin password, the page asks for it first, above the Wi-Fi: both are set in one step, the admin password at once (`travelwrt-setup wifi` refuses a Wi-Fi without one). While the admin password or the Wi-Fi is missing, the dashboard shows the card *Finish setup* (`travelwrt-setup state`) with a button to this page. Details: [6. First things after the flash](06-tweaks.md#first-things-after-the-flash).

## Network map

![Network map with numbers](images/screens/network-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **Devices**: how many are connected, a link to [Devices](#devices) | `travelwrt-clients list` |
| 2 | **This router**: its own networks, LAN and guest | `network.lan`, `network.guest` |
| 3 | **Uplink** in use: kind, for Wi-Fi the network's name and signal; address, gateway, DNS; the state of the other uplinks | `travelwrt-failover best`, `ifstatus`, `iw dev … link` |
| 4 | **VPN**: state, last handshake, tunnel address, server, DNS and internal domains, kill switch, and whether the uplink's own network goes through the VPN | `ifstatus wg0`, `wg show wg0 latest-handshakes`, `travelwrt-killswitch status`, `travelwrt-split status` |
| 5 | **Internet**: the end of the chain | – |
| 6 | **Public address** through the VPN or of the uplink, only on the buttons; the page names the service it asks | `travelwrt-path publicip vpn/direct`: `curl --interface` to `travelwrt.defaults.ipcheck_url` (default `https://api.ipify.org`, HTTPS only) |
| 7 | **Devices and their way out**: through the VPN, directly (exception), blocked, directly while the VPN is off | `travelwrt-clients list`, `travelwrt-split status`, the kill switch's state |
| 8 | **Trace route**: target (address or name) and way, through the VPN or directly over the uplink | `travelwrt-path trace TARGET vpn/direct`: BusyBox `traceroute -n -m 12 -q 1 -w 1 -i DEVICE` |
| 9 | **The hops**, each named from what the router knows: VPN server, gateway or network of the uplink, network behind the VPN, private network, provider, target | the page compares each address with the uplink's network and gateway |

Everything above the trace route is read from the router and updated every 10 seconds; only 6 and 8 send packets out. All of it comes from `travelwrt-path status` in one call. On a phone the chain is one column:

<img src="images/screens/network-phone.png" alt="Network map on a phone" width="260">

Details: [17. Network map](17-more-functions.md#network-map).

## Devices

![Devices with numbers](images/screens/devices-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **Connected now**: Wi-Fi devices from the access points' station lists (with band and signal), wired ones when they answer; guests are marked | `travelwrt-clients list` (`iwinfo assoclist`, ARP/neighbours, DHCP leases for names) |
| 2 | **A row** is a button: it opens the panel of the device beside the list (below it on a phone); the row shows *no internet*, *past the VPN* and the internet times as labels | [#233](../../../issues/233) |
| 3 | **Name**: a name of your own, empty for the one the device sends; saved with OpenWrt's bar at the bottom | `travelwrt-clients name MAC NAME`, a section `client` in `/etc/config/travelwrt` |
| 4 | **Internet** (switch): off, the device still reaches the router and the other devices, not the internet | `travelwrt-clients block MAC 1/0`; an nftables table of its own that a firewall restart cannot drop |
| 5 | **Past the VPN** (switch, on asks first): this device goes out directly while the VPN is on | `travelwrt-split device MAC 1/0`, [VPN exceptions](17-more-functions.md#vpn-exceptions) |
| 6 | **Internet times** (switch; on opens the times; saved with the bar): no internet for this device at fixed times; the row shows them, red while they apply. A device with times stays listed while it is away | `travelwrt-schedule device MAC 1 OFF ON DAYS` |
| 7 | **Seen before**: devices with a name, a block or times that are not connected now | the `client` sections |

The column **Down / up** shows each device's traffic through the router this month, since the last restart at most: `rx` and `tx` of `travelwrt-clients list`, from `nlbw -c json -g mac` of OpenWrt's `nlbwmon` ([#201](../../../issues/201)).

On a phone the list becomes cards, one per device; a tap opens the panel below the list.

<img src="images/screens/devices-phone.png" alt="Devices on a phone" width="260">

Everything goes by the MAC address: a phone with a new random address per network is a new device. Details: [17. Devices](17-more-functions.md#devices).

## Guest Wi-Fi

![Guest Wi-Fi with numbers](images/screens/guest-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **On**: name, password and QR code for the guests | `travelwrt-guest status` |
| 2 | **Switch**: on and off at once; off, the access points go off and the settings stay | `travelwrt-guest off` (disables the `guest…` wifi-ifaces) |
| 3 | **Settings** | the first save creates the sections `guest…` in `wireless`, `network` (a free range, here `192.168.9.1/24`), `dhcp` and the firewall zone `guest` |
| 4 | **Suggest one**: a random password, made in the browser | the page only |
| 5 | **WPA3**: WPA2 and WPA3 side by side (`sae-mixed`) | `travelwrt-guest set SSID 1` |
| 6 | OpenWrt's own bar: **Save & Apply** (turns it on too), **Save**, **Reset** | `travelwrt-guest set SSID WPA3` with the password on stdin; from LuCI it answers with the changes and the page stages them |

Guests reach the internet but neither your devices, nor the router's pages, nor each other (zone `guest`, client isolation); with the VPN on they go through it, and the kill switch holds for them. A network `guest` made by hand or by another tool is left alone. Details: [17. Guest Wi-Fi](17-more-functions.md#guest-wi-fi).

## USB storage

With the package [`travelwrt-storage`](18-packages-in-detail.md#travelwrt-storage) ([how it works](17-more-functions.md#usb-storage)).

![USB storage with numbers](images/screens/storage-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **Drive**: name, file system, free space, USB speed | `travelwrt-storage status` |
| 2 | **Remove safely**: stops sharing, writes everything out, unmounts; **Mount** takes a drive again | `travelwrt-storage eject`, `mount` |
| 3 | **Network share (SMB)** for the file apps of phones and computers, with the address | `travelwrt-storage smb 0/1`: share `travel` of `ksmbd` |
| 4 | **Upload in the browser**, with the address and its QR code | `travelwrt-storage upload 0/1`: `dufs` on port 5000 of the LAN address |
| 5 | **Password** of the user `travel`, for both; not the router's | `travelwrt-storage password`, the text on stdin |

## Tunnels

![Tunnels with numbers](images/screens/tunnels-marked.png)

One page for every tunnel ([#283](../../../issues/283)). The address keeps the tab (`#wireguard`, `#tor`, `#switch`), also over the reload after *Save & Apply*; the old addresses `admin/travel/vpn`, `vpn-switch`, `tor` and `tunnel` open the matching tab. The page needs the rights of the VPN (`luci-app-travelwrt-vpn`); *Switch & kill switch* shows with those of the switch (`luci-app-travelwrt-switch`). Under the description the page names the optional packages that are not installed, with a link to **System ➔ Software** (search `travelwrt`).

| # | What | Behind it |
|---|---|---|
| 1 | **Active tunnel**: slide switch, tunnel, server, handshake, traffic, kill switch, last message | `travelwrt-switch status`; the slide switch is GPIO 16 (`BTN_0`), read at boot from debugfs |
| 2 | **Switch** *VPN on*: like the slide switch, until the switch is moved or the router restarts; off asks first | `travelwrt-switch override off/on` |
| 3 | **Hotel login (5 min)**: opens the kill switch so a login page can be reached | `travelwrt-killswitch open 5` |
| 4 | **Tabs**: one per installed type, and *Switch & kill switch* | `travelwrt-tunnel types` |
| 5 | **Profiles** of the type: state, on start page, **Turn on** / **Turn off**, **Edit**, **Delete** | `travelwrt-tunnel list`, `on`, `off`, `start`, `remove` |
| 6 | **+ Add profile** | `travelwrt-tunnel set TYPE` |

## Tunnels: profile

![A WireGuard profile with numbers](images/screens/tunnels-profile-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **Profile**: the one being edited | – |
| 2 | **Name** | `travelwrt-tunnel name` |
| 3 | **Edit the configuration**: loads it as text; stored keys show as `(unchanged)` | `travelwrt-vpn export` |
| 4 | **Internal domains**: names of the network behind the VPN (`nas.corp.example`); for them only, private answers of the VPN's DNS are accepted | `travelwrt-vpn domains`; `travelwrt-dns` writes `/tmp/resolv.conf.d/travelwrt.servers` |
| 5 | **While the VPN is off, look up these names in the network the router is connected to**: for a home network that knows them; off by default | `travelwrt-vpn direct 0/1` (`travelwrt.switch.vpn_domains_direct`) |
| 6 | **Replace with a new configuration**: paste the text that starts with `[Interface]` | – |
| 7 | **Choose .conf file…**: read in the browser, nothing is uploaded before *Check* or *Save* | the page only |
| 8 | **Check** shows what would be set up | `travelwrt-vpn check`; after **Save** (9) `travelwrt-vpn import`, the text on stdin: an interface (auto off, in zone `wan`), one peer per `[Peer]` with *Route Allowed IPs*; `PostUp` and similar lines are ignored, nothing from the file is run |
| 9 | OpenWrt's own bar: **Save** keeps the profile under *Unsaved Changes*, **Save & Apply** applies it, **Reset** closes the editor | from LuCI the commands answer with their changes and the page stages them ([#295](../../../issues/295)); until the apply the profile is listed as *saved, not applied yet* and cannot be turned on |

Details: [8. VPN setup](08-slide-switch.md#vpn-setup), [8. DNS](08-slide-switch.md#dns-while-the-tunnel-is-up), [23. Tunnels](23-tunnels.md).

## Tunnels: Switch & kill switch

![Switch and kill switch with numbers](images/screens/tunnels-switch-marked.png)

Everything here is the daemon `travelwrt-switch` (init script `/etc/init.d/travelwrt-switch`) and the section `switch` in `/etc/config/travelwrt`. This tab is a LuCI form with OpenWrt's bar at the bottom: **Save** stages the options, **Save & Apply** writes them, and the daemon reloads them.

| # | What | Behind it |
|---|---|---|
| 1 | **Function** of the switch: tunnel, guest Wi-Fi, own Wi-Fi, Wi-Fi uplink, LEDs, Tor or VPN + Tor (with `travelwrt-tor`) or nothing; with another function the VPN is turned on and off with the switch above the tabs and stays that way over a restart | `action` (`wireguard`, `guest`, `wifi`, `uplink`, `leds`, `tor`, `torvpn`, `none`), `vpn` |
| 2 | **Tunnel**: the profile the switch turns on; empty: the active one | `profile` |
| 3 | **Reverse direction** | `invert` |
| 4 | **Kill switch**: while the switch is on, devices reach the internet only through the tunnel, also while it starts or after it failed | `killswitch`; `travelwrt-killswitch`, an nftables table `inet travelwrt_killswitch` |
| 5 | **Hotel login by itself**: open the kill switch on its own at a login page, once per connection; off by default | `auto_login`, `auto_login_minutes` |
| 6 | **Wait for the clock (NTP)**: the tunnel starts only with a set clock | `wait_ntp` |
| 7 | **Expert** (folded): uplink check, waiting times; *start anyway after* (without the clock) | `ntp_timeout` |
| 8 | **Uplink check**: this address has to answer a ping first; *wait after the check* | `probe_host`, `settle` |
| 9 | OpenWrt's own bar: **Save & Apply**, **Save**, **Reset** | `uci commit travelwrt`, LuCI's apply with rollback |

Details: [8. Slide switch, VPN and kill switch](08-slide-switch.md).

## Tor

![The tab Tor with numbers](images/screens/tunnels-tor-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **State** of Tor; once connected also exit, check link and **New identity** | `travelwrt-tor status`, `newid` |
| 2 | **Profiles**: sets of exit countries | `travelwrt-tunnel list` |
| 3 | **+ Add profile** | `travelwrt-tunnel set tor` |
| 4 | **Capabilities** | `travelwrt-tor info` |
| 5 | **Limits** | `travelwrt-tor info` |

Details: [22. Tor](22-tor.md).

## More functions

![More functions with numbers](images/screens/more-marked.png)

One form with OpenWrt's bar at the bottom: **Save & Apply**, **Save**, **Reset**. From LuCI the commands below answer with their changes and the page stages them; from the shell they act at once. After the apply `/etc/init.d/travelwrt-apply` (procd trigger on `network`, `wireless`, `system`, `travelwrt`, `ddns`, `travelmate`) runs `travelwrt-… follow` for what changed.

| # | What | Behind it |
|---|---|---|
| 1 | **Router**: the admin password (set at once with **Save**) and the time zone | `travelwrt-setup system` |
| 2 | **Admin password**: the password of `root` for LuCI and SSH; empty keeps it; at least 6 characters; after a flash it is set on [My Wi-Fi](#my-wi-fi) | `passwd root`, the password on stdin |
| 3 | **Time zone**: the clock and the schedules; sent only when changed; crond starts again with it | `/etc/config/system` (`zonename`, `timezone`) |
| 4 | **Parts of this router**: slide switch, LEDs, USB 3 port, each with a switch and *found* or *not found*; pages and cards show only what is on; a part not found links to the hardware support request | `travelwrt-hw`, `/etc/config/travelwrt` section `hw` ([details](17-more-functions.md#parts-of-this-router)) |
| 5 | **Schedule**: own Wi-Fi, guest Wi-Fi and LEDs off and on at fixed times; the days are the ones on which it goes off | `travelwrt-schedule set wifi/guest/leds 0/1 OFF ON DAYS`; lines marked `# travelwrt-schedule` in `/etc/crontabs/root` |
| 6 | one row per thing, each with its own switch; on opens its times | – |
| 7 | **Restart the router** at a time; skipped when it started less than an hour ago | `travelwrt-schedule set reboot …` |
| 8 | **LEDs**: what the two LEDs show per state | `travelwrt-leds`, run by `travelwrt-switch` (at once on a change, else every 15 s with the VPN on, every 60 s with it off) |
| 9 | **Switch** of the card: **LEDs by state**; on opens the settings: the two LEDs and a look per state (VPN on, VPN starting, online without VPN, no internet) | `travelwrt-leds set …`, `travelwrt-leds names …`; off: OpenWrt's **System ➔ LED Configuration** applies again |
| 10 | **VPN exceptions**: domains that go out directly although the VPN is on | `travelwrt-split domains`; `dnsmasq-full` puts their addresses into a set, the table `inet travelwrt_split` marks the packets, routing table 210 |
| 11 | **Devices that bypass the VPN**: chosen on [Devices](#devices); below it **Access the uplink's network directly** (switch, off by default): the network the router is in goes past the VPN instead of through it | `travelwrt-split device MAC 1`; `travelwrt-split uplink direct/vpn` ([the network of the uplink](17-more-functions.md#the-network-of-the-uplink)) |
| 12 | **WireGuard server** with its switch (on opens address and port; off asks while devices are set up): reach the router from outside; once it runs, devices with a QR code shown once | `travelwrt-wgserver on HOST PORT`, `add NAME all/lan`; interface `wgs0`, firewall zone `wgserver` |
| 13 | **Dynamic DNS** with its switch (on opens the settings): a name that follows the address from outside, for the WireGuard server at home; a provider of ddns-scripts or an update URL of one's own. Shows the address and when it was last told, and the last error | `travelwrt-ddns set PROVIDER NAME USER` (password on stdin), `off`; a section `travelwrt` in `/etc/config/ddns`; needs `apk add ddns-scripts` |
| 14 | **Address range** of the router's own network: change it when the uplink uses the same one; a free one is suggested. LuCI asks at the apply whether with rollback (*Apply checked*) or without ([#235](../../../issues/235)) | `travelwrt-lan address ADDRESS`; after the apply DHCP and the Wi-Fi restart |
| 15 | **Use as an additional LAN port** (switch; asks before it is saved): the WAN port joins the LAN | `travelwrt-lan wanport lan` (`travelwrt.wanport`, the bridge's ports) |

Details: [17. More functions](17-more-functions.md#more-functions).

## Diagnose

![Diagnose with numbers](images/screens/diagnose-marked.png)

| # | What | Behind it |
|---|---|---|
| 1 | **Check now**: changes nothing | `travelwrt-diagnose` (also on the shell) |
| 2 | the answer in one sentence: the first problem, or *Everything works* | – |
| 3 | the steps in order: connection, address range, DNS, login page, internet, clock | pings, DNS lookups and the login check of the uplink in use |
| 4 | VPN and the devices' DNS | `travelwrt-switch status`, the kill switch, dnsmasq |
| 5 | **Report to copy**: for an issue; holds no names, addresses or keys | – |

Details: [17. Diagnose](17-more-functions.md#diagnose).

## Capture

![Capture with numbers](images/screens/capture-marked.png)

From the package `luci-app-travelwrt-sniffer`, command `travelwrt-sniffer`. Only for your own network or with permission.

| # | What | Behind it |
|---|---|---|
| 1 | the warning: recordings can contain passwords and personal data | – |
| 2 | **Status**: a capture that runs, with its files | `travelwrt-sniffer status` |
| 3 | **New capture**: where, how much, how long | `travelwrt-sniffer start IFACE DIR SIZE FILES DURATION FILTER`, `tcpdump` in a ring of files; stops by itself when free memory gets low |
| 4 | **Interface**: `br-lan` for what your devices send, `mon0` for Wi-Fi frames | `travelwrt-sniffer ifaces` |
| 5 | **Filter** in tcpdump syntax | passed to `tcpdump` as separate words, never through a shell |
| 6 | **Wi-Fi networks around you**: scan on both radios, tick the ones you may test | `travelwrt-sniffer scan` |
| 7 | **Wi-Fi monitor interface**: `mon0` on a radio, chosen from the radios of the router (`phy0`, `phy1`) | `travelwrt-sniffer monitor-add PHY CHANNEL`, `monitor-del` |
| 8 | **Recordings**: download and delete | `travelwrt-sniffer list`, `delete` |

Details: [14. Capture](14-sniffing.md).

## Updates

![Updates with numbers](images/screens/updates-marked.png)

From openwrt-mango2: the package `luci-app-gl-upgrade` and the command `gl-upgrade`.

| # | What | Behind it |
|---|---|---|
| 1 | **Firmware status**: installed version, latest release, date | `gl-upgrade` compares `/etc/mg1300_version` with the GitHub releases |
| 2 | **Keep settings** for the upgrade | `sysupgrade` with or without `-n` |
| 3 | **Accepted releases**: final only, or release candidates too | `gl-upgrade channel`, kept over upgrades |
| 4 | **Check for updates** | `gl-upgrade check` |
| 5 | **Upgrade firmware**: download, check the signature and the SHA256, flash | `gl-upgrade flash`; signed with usign ([10. Signed releases](10-online-upgrade.md#signed-releases)) |
| 6 | **Switch off online upgrade** | `gl-upgrade disable` (`enable` to switch it on); off on a fresh install |
| 7 | **Backup / flash firmware**: LuCI's page for a backup and a file by hand | **System ➔ Backup / Flash Firmware** |

The functions of TravelWrt are also updated with `apk upgrade`, without a new image ([7. Packages](07-packages.md#the-packages-of-this-image-and-apk-upgrade)). Details: [10. Online upgrade](10-online-upgrade.md).

## Dashboard

![Dashboard with numbers](images/screens/dashboard-marked.png)

LuCI's dashboard (`luci-mod-dashboard`) with the cards of this image, which are files in `/www/luci-static/resources/view/dashboard/include/`.

| # | What | Behind it |
|---|---|---|
| 1 | **Internet**: LuCI's card | – |
| 2 | **VPN**: state, last handshake, kill switch, the switch *VPN on*, and the buttons hotel login, *Slide switch* and *VPN* (both lead to the page VPN) | `26_vpn.js`, the same state as the start page |
| 3 | **Uplinks**: which way the traffic leaves (here: through the tunnel, via the Wi-Fi uplink), every uplink with internet or not; buttons to Wi-Fi uplink and failover | `25_uplinks.js`; the state comes from mwan3 and `travelwrt-failover` |
| 4–6 | uptime, CPU, memory: LuCI's cards | – |
| 7 | **WAN traffic** of the uplink in use | LuCI, with the history of `luci.dashboard` |
| 8 | **System load** | LuCI |
| 9 | the tabs below, **Layout** chooses which cards are shown | LuCI; the image adds the tabs *VPN* and *Uplinks* |

While the password or the Wi-Fi is missing, a card *Finish setup* comes first. Details: [16. Dashboard](16-control-room-theme.md#dashboard).

## Advanced view, themes, phone

![Advanced view with the menu TravelWrt opened](images/screens/advanced.png)

The advanced view: the whole LuCI menu (Status, System, Services, Network), with **TravelWrt** as its first entry, in the same groups as in the easy view; its last entry **Move TravelWrt to the end** puts it after LuCI's menus (kept in this browser). **Easy view** goes back. Same router, same password, only the menu differs.

| Light | Mono |
|---|---|
| ![Start page, light](images/screens/start-light.png) | ![Start page, mono](images/screens/start-mono.png) |
| ![Dashboard, light](images/screens/dashboard-light.png) | ![Dashboard, mono](images/screens/dashboard-mono.png) |

The theme in [its variants](16-control-room-theme.md#variants): *ControlRoom* follows the browser, *Dark*, *Light*, and *Mono*, which shows state by words, line weight and dashes instead of colour.

| Start page on a phone | The menu on a phone |
|---|---|
| ![Start page on a phone](images/screens/start-phone.png) | ![The menu opened with the button Menu](images/screens/menu-phone.png) |

On a phone the tiles stack, and the top bar is one button **Menu** that opens the whole menu as a list ([#233](../../../issues/233)).
