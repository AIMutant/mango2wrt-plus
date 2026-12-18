# 6. Tweaks

Everything on this page is an addition of this image, not part of OpenWrt. The complete list, with the defaults and how to undo them: [0. Changes to OpenWrt](00-changes-from-openwrt.md).

Names of menu items follow LuCI in OpenWrt 25.12 and can differ slightly between versions.

## First things after the flash

- **System ➔ Setup assistant** sets the admin password, the Wi-Fi (name, password, WPA2/WPA3, country, both bands on) and the time zone in one step. The country list is the one of the Wi-Fi driver; the page suggests the country already set, else the one of the browser's language, and otherwise asks. Empty password fields keep the current passwords, except the public password of the first Wi-Fi after a flash (`mango2setup`), which the page does not accept; the WPA3 box shows the current setting and applies also when the password stays. The dashboard shows a card *Finish setup* with a link to it as long as one of these is missing.
- Add your SSH public key under **System ➔ Administration**; afterwards you can switch off password login for SSH.
- Host name and more under **System ➔ System**, the Wi-Fi in detail under **Network ➔ Wireless**. To roam like at home, use the same name and password as your home network and the same encryption.
- Make a settings backup: `sysupgrade -b /tmp/backup.tar.gz`, copy it off the router.

## Travelmate: hotel and airport Wi-Fi

Travelmate connects the router to a Wi-Fi network as an uplink, remembers several of them, picks the best, reconnects and detects captive portals. The image sets it up ready to use: Travelmate is on, uses the **2.4 GHz radio** (`radio_2g`) for the uplink, checks for captive portals, and adds no open networks on its own. Travelmate's own internet check is off: a hotel or train network has no internet before the login, and with the check on Travelmate would drop it before you can log in. The failover checks the internet of every uplink instead ([#85](../../../issues/85)). Its interface `trm_wwan` is in the `wan` zone with metric 30. Until you enter a network it does nothing.

1. **Network ➔ Wi-Fi uplink**: **Scan**, tap the network, enter the password, done. The page lists the saved networks in the order Travelmate tries them (move them up and down, switch them off, forget them). **Connect** on a saved network takes that one right away, also while another one works, and puts it first in the list ([#151](../../../issues/151)); if it does not work, the next one is tried. Moving a network alone does not interrupt a working connection; **Connect now** drops it and goes through the list from the top. Switching off or forgetting the network in use ends the connection too. Several can be saved: the hotel, home, the phone's hotspot. The page also has *Hidden network…*; it needs the BSSID (address) of the access point, as Travelmate finds a hidden network only by it, and offers the ones the scan saw. *Options* below the list: switch to a better saved network on its own, use 5 GHz networks too, and the weakest signal to connect to (Travelmate's default, about −82 dBm, or lower for weak networks). When nothing is connected the page scans by itself and says for every saved network why it does not connect: not in range, only on the other band, too weak or at the limit, with its best signal and the minimum. Networks whose name looks like a saved one but is spelled differently (upper and lower case, spaces, dashes) are marked: they are different networks ([#124](../../../issues/124)); the start page points to the page when no saved Wi-Fi connects. While connected, *Now* shows the details of the uplink: signal, channel and band, speed, how long it has been connected, IP address, IPv6, gateway, DNS and device ([#131](../../../issues/131)). Both radios scan at the same time, so the list comes in one go ([#144](../../../issues/144)). If one radio cannot scan (busy, for example while Travelmate reloads the Wi-Fi), the list says so instead of silently missing that band; scan again. Networks on 5 GHz are always in the list; while 5 GHz is off for the uplink their button says **Allow 5 GHz and connect** and turns it on ([#148](../../../issues/148)). **Hide networks that need a password** next to *Scan* leaves only those you can join right away (open, and OWE, which is encrypted without a password) and says how many are hidden; the browser remembers it ([#156](../../../issues/156)). A network without a password that has the name of a saved one with a password is marked: it may be an imitation, and connecting to it replaces the saved network and its password. An empty list names networks this page cannot join (Enterprise, WEP). **Services ➔ Travelmate** has the same networks with every detail (Enterprise, WEP, VPN per network).
2. Your devices stay connected to the router's own Wi-Fi.
3. Captive portals: Travelmate detects the redirect, and the start page shows **Login needed** with the button **Open the login page**, also on *Network ➔ Wi-Fi uplink*. It opens a plain `http://` page, which the network answers with its login page. The router meanwhile asks the network for that address itself (`mg1300-uplink portal`): some networks redirect to a name that does not resolve and hide the real login page in the redirect; then the button goes straight to the login page ([#148](../../../issues/148)). The button is also there when the Wi-Fi is connected but has no internet. You can also open any plain `http://` page yourself from a connected device. With the switch on, the kill switch blocks that page: tap **Hotel login (5 min)** on the start page first ([details](08-slide-switch.md#kill-switch-and-hotel-login)). The tunnel starts after the uplink works.
4. The slide switch is the master for the tunnel: on = tunnel on. With the switch off, Travelmate's own VPN settings for the same interface apply. Leave Travelmate's VPN option off if the switch alone should decide ([details](08-slide-switch.md)).

Travelmate uses one radio for the uplink; the router's own Wi-Fi on that radio then follows the channel of the uplink. The two bands are separate radios: the uplink is on 2.4 GHz (more range in hotels), the 5 GHz Wi-Fi stays as it is for your devices. To allow uplinks on 5 GHz too: the option on **Network ➔ Wi-Fi uplink**, **Services ➔ Travelmate ➔ Settings ➔ Radio Selection**, or `uci set travelmate.global.trm_radio='radio_2g radio_5g'`. The weakest signal Travelmate takes is `trm_minquality`, a quality of `2 × (dBm + 100)` percent (default 35, about −82 dBm); `mg1300-uplink minsignal -88` sets it in dBm, `mg1300-uplink minsignal default` goes back.

The radios are called `radio_2g` and `radio_5g` (in older builds `radio0`/`radio1`); an update renames them and every setting that points to them.

## Slide switch and WireGuard

The easy way: **System ➔ VPN setup** (also on the start page: *Set up VPN*). Paste the WireGuard configuration of your VPN provider, the text that starts with `[Interface]`, or pick the `.conf` file. **Check** shows what would be set up, **Save** creates `wg0` for the slide switch: auto off, one peer section per `[Peer]` with *Route Allowed IPs*, in the `wan` zone. **Edit** loads the VPN that is set up as such a text, to change the server, the port, the allowed networks and so on; the private and preshared keys show as `(unchanged)` and never leave the router, and stay as they are unless you put a new key in their place ([#118](../../../issues/118)). Domains in the `DNS =` line become internal domains: their names resolve to the private addresses of the network behind the VPN ([details](08-slide-switch.md#internal-domains-of-the-vpn)). Keys stay on the router. Lines like `PostUp` are ignored; nothing from the file is run ([#78](../../../issues/78)).

![VPN setup page with a pasted configuration and the preview](images/vpn-setup-dark.png)

By hand instead:

1. Create the interface: **Network ➔ Interfaces ➔ Add new interface**, name `wg0`, protocol **WireGuard VPN**. Enter your private key, the peer's public key, endpoint, and the allowed IPs (`0.0.0.0/0` and `::/0` for all traffic, with **Route Allowed IPs** on). Put it in the `wan` firewall zone, or in a zone of its own with masquerading.
2. Leave the default of the switch: it controls `wg0` ([`/etc/config/mg1300`](../rootfs/etc/config/mg1300)).
3. The switch daemon sets `auto 0` on `wg0` so that netifd does not start the tunnel before there is an uplink.

Behaviour: switch on starts the tunnel once an uplink works, switch off stops it at once, the white LED shows the tunnel state. All options (`invert`, `boot_level`, `probe_host`, `settle` and more) are described in [Slide switch and WireGuard](08-slide-switch.md). The polarity matches what was measured on GL's firmware; this image itself is not tested yet, see [4.2](04-test.md#42-hardware-checks-switch-reset-button-leds-gpio-15).

## USB tethering

- **Android:** switch on USB tethering on the phone and connect it. The image has a DHCP interface `tether_usb` on `usb0` in the `wan` zone with a higher metric than the wired WAN, so Ethernet wins when both are connected.
- **iPhone:** unlock it, tap *Trust*, run `idevicepair pair`. `usbmuxd` starts by itself. The network device has another name than `usb0`: look at `ip -br link`, then add a DHCP interface for it in the `wan` zone. Not verified on hardware.

## Fallback order and failover: wired, tethering, Wi-Fi

Several uplinks can be connected at once: cable (`wan`, metric 10), USB tethering (`tether_usb`, metric 20) and the Wi-Fi uplink of Travelmate (`trm_wwan`, metric 30). The metric alone only helps when a link disappears. A hotel cable that is plugged in but has no internet keeps its route.

That is what the **failover** (`mwan3`) is for. It pings 1.1.1.1, 9.9.9.9 and 8.8.8.8 over every uplink every 10 seconds. An uplink with no answer from any of them three times in a row counts as offline, and after three good rounds as online again.

- **Tunnel up:** clients and the router go through it. The tunnel's own packets take the first uplink that is online (`mg1300-failover`), so the tunnel survives a dead cable when tethering or the Wi-Fi uplink works. The tunnel itself is not checked: when it is up but dead, traffic does not leak past it, the same as without failover.
- **Tunnel down:** traffic takes the first uplink that is online, in the order above.
- **Every check fails** (captive portal before the login, a network that blocks ping): normal routing, so the login page still loads.

Where to look:
- the dashboard card *Uplinks*
- **Status ➔ MultiWAN Manager**
- on the shell:

```sh
mg1300-failover status   # uplinks, their state, where the tunnel's packets go
mwan3 status             # mwan3's own view
mg1300-failover off      # switch the failover off (on: back on)
```

Settings: **Network ➔ MultiWAN Manager** (interfaces, ping targets, policy `tunnel_first`). The failover covers IPv4. When a new uplink takes over, open connections of the clients start again.

Checks that are bound to one uplink, like Travelmate's portal and internet check, always leave on that uplink, also while the tunnel is up: `mg1300-failover` keeps a routing rule per active uplink device (`oif DEVICE lookup main`, priority 900, in front of mwan3's rules). Without it, Travelmate reported "no internet" while the tunnel was up, and the start page showed *Connected, but no internet* although everything worked ([#111](../../../issues/111)). The clients' traffic is not affected; it still goes through the tunnel.

## More range: TX power

See [TX power](09-tx-power.md). It is opt-in and the regulatory limit of your country still applies.

## Devices, guest Wi-Fi, schedule, VPN exceptions, WireGuard server

See [17. Devices, guest Wi-Fi, schedule and more](17-more-functions.md), also for the MAC address, the access point and the simple login per Wi-Fi network.

## Files and sessions that survive updates

- Put your own scripts into `/root/`. They are kept across updates.
- `screen` is installed: `screen -S work` starts a session, `Ctrl-a d` detaches, `screen -r work` returns; it survives a dropped SSH connection but not a reboot.
- Additional files to keep: add one path per line to `/etc/sysupgrade.conf`.
- `iperf3` and `htop` are installed for measurements.

## Theme and dashboard

The Control Room theme (see [below](#control-room-theme)) is the default on a fresh install; Footstrap and Bootstrap are installed too. Switch with **System ➔ System ➔ Language and Style**, colours and dark mode under **System ➔ Footstrap**. The dashboard (`luci-mod-dashboard`) shows clients and traffic, and three cards of this image:
- *Uplinks*: which way the traffic leaves the router, the state of every uplink (internet ok or not, from the failover), and buttons to the pages Wi-Fi uplink and failover.
- *VPN*: slide switch, tunnel, kill switch, and the hotel login button.
- *Finish setup*: shown only while the password or the Wi-Fi is missing. Idea and package choice follow [this r/GlInet post](https://www.reddit.com/r/GlInet/comments/1yellws/moving_from_glinet_firmware_to_vanilla_openwrt/) about the GL-MT3000. An upgrade keeps your theme.

## Start page and easy view

After the login the router opens **Start**: big tiles for the internet (which way, or why not, with a button to connect to a Wi-Fi), the VPN (protected or not, hotel login), your own Wi-Fi (name, password on request, and a **QR code** the phone camera can scan to join), the connected devices, and updates and restart. Meant for everyone who just wants internet on the road.

The title of a tile leads to the page behind it ([#147](../../../issues/147)):

| Tile | Shows | Leads to |
|---|---|---|
| Internet | the way out, address, gateway, DNS, for Wi-Fi the signal and band, since when, and which other uplinks are ready | Wi-Fi uplink, or the interfaces for cable and USB |
| VPN | state, server, last handshake, traffic, kill switch; hotel login, turn on and off | VPN setup; *Kill switch* leads to VPN switch |
| My Wi-Fi | name, security, channels, QR code | Setup |
| Devices | names and addresses of the devices that are connected now | Devices; *Traffic* leads to the dashboard |
| Router | version, last update check, time since the start | Updates |

The tiles refresh on their own and claim only what the router knows ([#146](../../../issues/146)): *Protected* only after the VPN server answered and when all IPv4 goes through the tunnel ([the states](08-slide-switch.md#in-luci)), *Up to date* only after a check. Every page of the easy view ends with *More settings*, links to the LuCI pages with all options ([#129](../../../issues/129)).

With the Control Room theme the menu starts in the **easy view**: Start, Wi-Fi uplink, Devices, Guest Wi-Fi, VPN setup, VPN switch, Setup, More functions, Diagnose, Updates. The button **Advanced view** in the top bar shows the full LuCI menu, **Easy view** goes back; each browser remembers its choice. This only changes the menu, not what can be opened: every page stays reachable by its address, and the password protects the router as before. Other themes always show the full menu ([#72](../../../issues/72)).

| Start page | On a phone |
|---|---|
| ![Start page](images/start-page-dark.png) | ![Start page on a phone](images/start-page-phone-dark.png) |

| Advanced view: the full LuCI menu |
|---|
| ![Advanced view with the full LuCI menu and the status page](images/advanced-view.png) |

The pictures are mock-ups rendered with the theme and the page styles of the image and made-up data, not screenshots taken on the router.

## Control room theme

The default theme of the image, in four variants (follows the browser, dark, light, mono), with the easy and the advanced view of the menu. All of it, with a picture of every page: [16. Control Room theme](16-control-room-theme.md).

| Dark | Light | Mono |
|---|---|---|
| ![dark](images/theme-controlroom-dark.png) | ![light](images/theme-controlroom-light.png) | ![mono](images/theme-controlroom-mono.png) |

The footer shows the running image version, linked to its release, green while a newer release is available ([details](10-online-upgrade.md#update-hint-in-the-footer), [#88](../../../issues/88)).

## Encrypted DNS

`https-dns-proxy` is installed but **switched off**: the router uses the DNS servers of the network it is connected to. Behind a captive portal (hotel, train, airport) that is the only DNS that works before the login. Encrypted DNS goes over HTTPS, which the portal blocks until then, so with it on nothing resolves, not even the login page ([#85](../../../issues/85)). With the VPN on, DNS goes through the tunnel anyway when the VPN configuration names a DNS server.

To use it at home or on networks without a login page: **System ➔ Startup ➔ https-dns-proxy ➔ Enable** and **Start**, then pick providers under **Services ➔ HTTPS DNS Proxy**. While it runs, it replaces the network's DNS and also catches your devices' own DNS. Stop it before you join a network with a login page. An update switches it off once, on routers where it ran before this change.

## Ad blocking (optional)

`adblock-fast` is installed but **off**. It downloads block lists once, hands them to dnsmasq and exits, so nothing keeps running. Turn it on when you have an uplink:

```sh
# mg1300-adblock on
# mg1300-adblock status
# mg1300-adblock off
```

The first boot selects only two small lists (AdAway hosts, Yoyo.org hosts), and sets `force_dns` to 0. Without that, adblock-fast redirects DNS on ports 53 and 853 to the router, which can get in the way of hotel DNS and captive portals. More lists, including large ones, are under **Services ➔ AdBlock-Fast**; every list adds RAM use in dnsmasq, and the board has 128 MB. `mg1300-adblock status` shows the available memory, check it after enabling a list.

Not verified on hardware: the download and blocking itself, memory use with the lists, and the interplay with Travelmate and the captive portal login. Report results in [#36](../../../issues/36). If a page behind a hotel login does not load, run `mg1300-adblock off` first.

## Packet capture

`tcpdump` is installed. On the router, `tcpdump -i br-lan -w /tmp/x.pcap` records what your clients send; from your computer, `ssh root@192.168.8.1 tcpdump -i br-lan -U -w - | wireshark -k -i -` shows it live. More: [chapter 14](14-sniffing.md). Capture only on networks and devices you own or may test.

## Moving your old settings

Wi-Fi names, WireGuard profiles and more can be carried over from GL's firmware: [chapter 13](13-config-migration.md).

## Packages that are not in the image

`apk update && apk add <package>` works while you have an uplink. Such packages are lost on the next new image (not with `apk upgrade`); for permanent ones add the name to `configs/packages.txt` and build again. Kernel modules come from OpenWrt's kernel module feed, which fits this kernel and which the router already knows ([packages](07-packages.md#the-packages-of-this-image-and-apk-upgrade)). Left out on purpose because of the 128 MB RAM: SQM/CAKE, Tailscale, AdGuard Home.

## Updating

`apk update && apk upgrade` for the functions of this image, a new image for a new OpenWrt release ([two kinds of update](03-flash.md#two-kinds-of-update)). Run [`mg1300-selftest`](04-test.md#41-self-test-one-command) afterwards.
