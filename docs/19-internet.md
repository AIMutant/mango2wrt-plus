# 19. Internet: Wi-Fi uplink, USB tethering, failover

How the router gets its internet on the road: from a Wi-Fi network (hotel, train, phone hotspot) with Travelmate, from a phone over USB, or by cable, and how it picks one of them. Everything here is an addition of this image ([0. Changes to OpenWrt](00-changes-from-openwrt.md)). Names of menu items follow LuCI in OpenWrt 25.12.

Each function starts with a short card: **Where** to find it, the **Default**, how to **Undo** it, the **Issue** with its history.

## Travelmate: hotel and airport Wi-Fi

> **Where:** **TravelWrt ➔ Wi-Fi uplink** (start page: *Connect to Wi-Fi*), all options in **Services ➔ Travelmate** · **Default:** on, does nothing until you save a network · **Undo:** **Services ➔ Travelmate ➔ Enabled** off · **Issue:** [#65](../../../issues/65), [#68](../../../issues/68), [#85](../../../issues/85)

Travelmate connects the router to a Wi-Fi network as an uplink, remembers several of them, picks the best, reconnects and detects login pages. The image sets it up ready to use: Travelmate is on, uses the **2.4 GHz radio** (`radio_2g`) for the uplink, checks for login pages, and adds no open networks on its own. Travelmate's own internet check is off: a hotel or train network has no internet before the login, and with the check on Travelmate would drop it before you can log in. The failover checks the internet of every uplink instead ([#85](../../../issues/85)). Its interface `trm_wwan` is in the `wan` zone with metric 30.

![Wi-Fi uplink page after a scan](images/screens/uplink.png)

Every point of the page: [20. Wi-Fi uplink](20-screens.md#wi-fi-uplink).

### The page Wi-Fi uplink

- **Scan**, tap the network, enter the password, done. Both radios scan at the same time, so the list comes in one go ([#144](../../../issues/144)). If one radio cannot scan (busy, for example while Travelmate reloads the Wi-Fi), the list says so instead of silently missing that band; scan again.
- **Saved networks** in the order Travelmate tries them: move them up and down, switch them off, forget them. Several can be saved: the hotel, home, the phone's hotspot.
- **Connect** on a saved network takes that one right away, also while another one works, and puts it first in the list ([#151](../../../issues/151)); if it does not work, the next one is tried. Moving a network alone does not interrupt a working connection; **Connect now** drops it and goes through the list from the top. Switching off or forgetting the network in use ends the connection too.
- **Hidden network…** needs the BSSID (address) of the access point, as Travelmate finds a hidden network only by it; the page offers the ones the scan saw.
- **Options** below the list: switch to a better saved network on its own (off by default: to find one Travelmate scans about once a minute, and each scan takes the radio off its channel for some seconds, so calls, games and SSH hang briefly, for your devices too; measured on a GL-MG1300, [#238](../../../issues/238)), use 5 GHz networks too, and the weakest signal to connect to (Travelmate's default, about −82 dBm, or lower for weak networks).
- **Why not?** When nothing is connected the page scans by itself and says for every saved network why it does not connect: not in range, only on the other band, too weak or at the limit, with its best signal and the minimum. Networks whose name looks like a saved one but is spelled differently (upper and lower case, spaces, dashes) are marked: they are different networks ([#124](../../../issues/124)). The start page points to the page when no saved Wi-Fi connects.
- **Now** shows the details of the uplink while connected: signal, channel and band, speed, how long it has been connected, IP address, IPv6, gateway, DNS and device ([#131](../../../issues/131)).
- **5 GHz networks** are always in the list; while 5 GHz is off for the uplink their button says **Allow 5 GHz and connect** and turns it on ([#148](../../../issues/148)).
- **Hide networks that need a password** next to *Scan* leaves only those you can join right away (open, and OWE, which is encrypted without a password) and says how many are hidden; the browser remembers it ([#156](../../../issues/156)).
- **Imitations:** a network without a password that has the name of a saved one with a password is marked: it may be an imitation, and connecting to it replaces the saved network and its password.
- **Several access points with one name** (on a train one per carriage): the scan list shows **N access points with this name** ([#174](../../../issues/174)); opened, every access point with its BSSID, channel and signal, and **Only this one** saves the network tied to that access point in one step. Plain **Connect** takes any of them, the strongest first, and unties a network that was tied to one.
- An empty list names networks this page cannot join (Enterprise, WEP). **Services ➔ Travelmate** has the same networks with every detail (Enterprise, WEP, VPN per network).

Your devices stay connected to the router's own Wi-Fi meanwhile.

### Per Wi-Fi network: More…

For every saved network, in its row menu **⋯ ➔ MAC address, access point, login…** (*More…* before [#231](../../../issues/231)):

- **MAC address** ([#158](../../../issues/158)): the router's own, a random one that stays the same for this network (so a login stays valid), or that of a device. With the address of a device that is already logged in, the router is logged in too. Do not use the same address in that network twice at the same time.
- **Access point** ([#163](../../../issues/163)): only this one, when several have the same name and a far one is taken. Where it is missing the network is not used; after three failed tries Travelmate switches it off in the list.
- **Log in by itself** ([#167](../../../issues/167)): for login pages that only want a click on "accept". The router fetches the page, ticks the boxes (not those for advertising) and sends the form, and thereby agrees to the terms in your name. Pages that ask for a name, a room number or a code, or that need JavaScript, stay yours.

### Login pages

Travelmate detects the redirect, and the start page shows **Login needed** with the button **Open the login page**, also on *TravelWrt ➔ Wi-Fi uplink*. It opens a plain `http://` page, which the network answers with its login page. The router meanwhile asks the network for that address itself (`travelwrt-uplink portal`): some networks redirect to a name that does not resolve and hide the real login page in the redirect; then the button goes straight to the login page ([#148](../../../issues/148)). The button is also there when the Wi-Fi is connected but has no internet. You can also open any plain `http://` page yourself from a connected device.

With the slide switch on, the kill switch blocks that page: tap **Hotel login (5 min)** on the start page first, or let it open by itself ([kill switch and hotel login](08-slide-switch.md#kill-switch-and-hotel-login)). The tunnel starts after the uplink works.

### The slide switch and Travelmate's VPN

The slide switch is the master for the tunnel: on = tunnel on. With the switch off, Travelmate's own VPN settings for the same interface apply. Leave Travelmate's VPN option off if the switch alone should decide ([details](08-slide-switch.md)).

### Limits

- Travelmate uses one radio for the uplink; the router's own Wi-Fi on that radio then follows the channel of the uplink. The uplink is on 2.4 GHz (more range in hotels), the 5 GHz Wi-Fi stays as it is for your devices.
- To allow uplinks on 5 GHz too: the option on **TravelWrt ➔ Wi-Fi uplink**, **Services ➔ Travelmate ➔ Settings ➔ Radio Selection**, or `uci set travelmate.global.trm_radio='radio_2g radio_5g'`.
- The weakest signal Travelmate takes is `trm_minquality`, a quality of `2 × (dBm + 100)` percent (default 35, about −82 dBm); `travelwrt-uplink minsignal -88` sets it in dBm, `travelwrt-uplink minsignal default` goes back.
- The radios are called `radio_2g` and `radio_5g` (in older builds `radio0`/`radio1`); an update renames them and every setting that points to them ([#64](../../../issues/64)). The interfaces on them are named after the band too: `2g-ap0` (access point), `2g-sta0` (uplink), `5g-ap0`, instead of `phy0-ap0`… ([#193](../../../issues/193)). Automatically only on a router being set up (fresh flash, at its first boot before the Wi-Fi is up: the radios just made, nothing but the default access points, root without a password, no setting or script in `/etc/config`, `/etc/nftables.d`, `/etc/firewall.user`, `/etc/rc.local`, `/etc/crontabs`, `/etc/hotplug.d`, dnsmasq, SQM or mwan3 naming a `phy` interface; scripts elsewhere, such as in `/root`, are not checked): on one in use, settings, firewall rules or scripts of your own may name the old interfaces (also by patterns like `phy0-ap+`). There, after checking that nothing of yours does (`grep -rn 'phy[0-9]' /etc`), switch it on by hand: `uci set wireless.radio_2g.ifname_prefix='2g-'; uci set wireless.radio_5g.ifname_prefix='5g-'; uci commit wireless; wifi`.
- Shell: `travelwrt-uplink` (scan, connect, order, per-network settings).

## USB tethering

> **Where:** plug in the phone; the interface `tether_usb` under **Network ➔ Interfaces** · **Default:** interface ready, used when a phone shares its internet · **Undo:** delete the interface · **Issue:** [#63](../../../issues/63)

- **Android:** switch on USB tethering on the phone and connect it. The image has a DHCP interface `tether_usb` on `usb0` in the `wan` zone with a higher metric than the wired WAN, so Ethernet wins when both are connected.
- **iPhone:** unlock it, tap *Trust*, run `idevicepair pair`. `usbmuxd` starts by itself when the phone is plugged in (and stops when it is unplugged; at boot it is not started, which saves about 2 MB of RAM). The network device has another name than `usb0`: look at `ip -br link`, then add a DHCP interface for it in the `wan` zone. Not verified on hardware.

Drivers and details: [7. Packages](07-packages.md#usb-tethering); a USB LTE stick: [15. LTE modem](15-lte-modem.md).

## Fallback order and failover: wired, tethering, Wi-Fi

> **Where:** dashboard card *Uplinks*, **Status ➔ MultiWAN Manager**, settings in **Network ➔ MultiWAN Manager** · **Default:** on · **Undo:** `travelwrt-failover off` · **Issue:** [#63](../../../issues/63), [#111](../../../issues/111)

Several uplinks can be connected at once: cable (`wan`, metric 10), USB tethering (`tether_usb`, metric 20) and the Wi-Fi uplink of Travelmate (`trm_wwan`, metric 30). The metric alone only helps when a link disappears. A hotel cable that is plugged in but has no internet keeps its route.

That is what the **failover** (`mwan3`) is for. It pings 1.1.1.1, 9.9.9.9 and 8.8.8.8 over every uplink every 10 seconds. An uplink with no answer from any of them three times in a row counts as offline, and after three good rounds as online again.

- **Tunnel up:** clients and the router go through it. The tunnel's own packets take the first uplink that is online (`travelwrt-failover`), so the tunnel survives a dead cable when tethering or the Wi-Fi uplink works. The tunnel itself is not checked: when it is up but dead, traffic does not leak past it, the same as without failover.
- **Tunnel down:** traffic takes the first uplink that is online, in the order above.
- **Every check fails** (login page before the login, a network that blocks ping): normal routing, so the login page still loads.

Where to look:

- the dashboard card *Uplinks*
- **Status ➔ MultiWAN Manager**
- on the shell:

```sh
travelwrt-failover status   # uplinks, their state, where the tunnel's packets go
mwan3 status             # mwan3's own view
travelwrt-failover off      # switch the failover off (on: back on)
```

Settings: **Network ➔ MultiWAN Manager** (interfaces, ping targets, policy `tunnel_first`).

**Limits:** the failover covers IPv4. When a new uplink takes over, open connections of the clients start again.

Checks that are bound to one uplink, like Travelmate's login page and internet check, always leave on that uplink, also while the tunnel is up: `travelwrt-failover` keeps a routing rule per active uplink device (`oif DEVICE lookup main`, priority 900, in front of mwan3's rules). Without it, Travelmate reported "no internet" while the tunnel was up, and the start page showed *Connected, but no internet* although everything worked ([#111](../../../issues/111)). The clients' traffic is not affected; it still goes through the tunnel.

## When nothing works

**TravelWrt ➔ Diagnose** checks the way to the internet step by step and names the first problem ([Diagnose](17-more-functions.md#diagnose)). When the network you connect to uses the router's own range (192.168.8.x), the start page says so: [address range](17-more-functions.md#address-range-and-wan-port).
