# 8. Slide switch, VPN and kill switch

> **Where:** **TravelWrt ➔ Tunnels ➔ Switch & kill switch**, the *Tunnels* tile of the start page, the dashboard card *Tunnels* · **Default:** the switch turns the active tunnel (at first `wg0`) on and off, kill switch on · **Undo:** **Function** *Nothing* on that page · **Issue:** [#7](../../../issues/7), [#69](../../../issues/69), [#161](../../../issues/161)

The slide switch controls a tunnel, by default the interface `wg0` (WireGuard; [other tunnels](23-tunnels.md) as optional packages). On other routers with these packages: GL.iNet routers behave the same (their switch is `BTN_0` too); on other devices the switch starts with `action` `none` ([other travel routers](03-flash.md#on-other-travel-routers)). On a router without a slide switch the tab *Slide switch* is called *Settings* (kill switch and expert settings), and the VPN is turned on and off on the pages ([parts of this router](17-more-functions.md#parts-of-this-router)). Configuration is in `/etc/config/travelwrt`:

| Option | Meaning |
|---|---|
| `action` | `wireguard`, `guest`, `wifi`, `uplink`, `leds`, `tor`, `torvpn` or `none`, see [other functions](#other-functions-of-the-switch) |
| `vpn` | `on` or `off`: whether the VPN is wanted while the switch has another function; set by the buttons |
| `auto_login`, `auto_login_minutes` | `1`: open the kill switch by itself at a login page, for at most this many minutes (default `0` and `10`) |
| `interface` | netifd interface that the switch controls |
| `invert` | `1` swaps the two positions (default: GPIO low = "on", as on GL.iNet's firmware) |
| `probe_host`, `settle` | host that has to answer a ping through the uplink, and seconds to wait afterwards |
| `disable_auto` | sets `auto=0` on the interface so netifd does not start it before the uplink exists |
| *(metric)* | not an option: the daemon sets `metric=1` on the tunnel interface if it has none, and the image sets `metric=10` on `wan`. A tunnel that routes `0.0.0.0/0` with the same metric as the WAN would replace the WAN's default route, and the router would have no internet after you switch the tunnel off (found on the device). Keep the tunnel's metric lower than the WAN's |
| `wait_ntp`, `ntp_timeout` | wait for the clock to be set by NTP before starting the tunnel (default `1`), and start anyway after this many seconds of working uplink without a sync (default `120`, for networks that block NTP) |
| `vpn_dns` | `1` (default): while the tunnel is up and its configuration names DNS servers, the router asks only those, so no DNS question leaves past the tunnel (#104). `0`: the DNS of every interface, mixed |
| `vpn_domains_direct` | `1`: the [internal domains](#internal-domains-of-the-vpn) are asked at the DNS of the network the router is connected to while the VPN is off on purpose. `0` (default): no answer for them without the VPN |
| `killswitch` | `1` (default): while the switch is on, clients reach the internet only through the tunnel, also while it starts or after it failed (#67). `0`: no kill switch |
| `boot_level` | level that `/sys/kernel/debug/gpio` shows in the "on" position (`hi`, `lo`, `auto` = `lo`) |

The tunnel is started only when the router has a working uplink: a default route that does not go through the tunnel and a successful ping to `probe_host`. A hotel network with a captive portal therefore counts as "no uplink" until you are logged in, for example through Travelmate. It also waits until NTP has set the clock: after a power cut the router starts with the last saved time, and a WireGuard peer drops every handshake whose timestamp is older than the last one it accepted. Found in testing: without the wait the tunnel came up, received nothing, and with the default route already in the tunnel NTP could not correct the clock; LAN clients had no internet until the clock was set. `travelwrt-switch status` shows the clock state.

Moving the switch to "off" stops the tunnel immediately, also while it is still being set up (for example retrying a VPN server name that cannot be resolved without an uplink, [#140](../../../issues/140)). At boot the position is read from debugfs; if that is not possible, the daemon waits for the first switch event.

The LEDs show the state of the tunnel: blue on when it is up, blue blinking while it starts, white for online without VPN ([LEDs by state](17-more-functions.md#leds), #172; without it, the white LED follows the interface with OpenWrt's `netdev` trigger, created once in `50-travelwrt-switch`).

**The switch and Travelmate.** The switch is the master. While it is on, the daemon starts the tunnel and brings it back if something takes it down, Travelmate included. With the switch off, the tunnel stops, unless Travelmate is set up to manage this interface (Travelmate's VPN handling is on and `trm_stdvpniface` or an uplink's `vpniface` is the same interface); then Travelmate's settings apply and the switch leaves the tunnel alone. Set `travelmate_when_off '0'` in `/etc/config/travelwrt` if off should always stop the tunnel. `travelwrt-switch status` shows which case applies. The option names are taken from Travelmate's source; the interplay is tested with stand-ins only, not on hardware (#7).

`travelwrt-switch status` prints position, wanted state, tunnel and uplink. GPIO 15 (`usb-control` on GL's firmware) is described in the device tree and logged with `logread -e travelwrt-usb`. On GL's firmware it is a "something is plugged in" signal, see [hardware and layout](11-hardware-and-layout.md#usb-port-power-and-gpio-15).

**What was measured on GL's firmware** (confirmed on this image: [#6](../../../issues/6), [#7](../../../issues/7)):

- The switch is GPIO 16, active low. **On = pin low (`lo` in debugfs), off = `hi`.** That is why `boot_level auto` means `lo` and `invert` is `0`: moving to "on" gives `pressed`, to "off" `released`.
- GL's firmware sends **no event at boot**, in neither position. The state after boot comes from its saved configuration, not from the switch, so the two can disagree after the switch was moved while the router was off. This daemon reads the position from debugfs at boot for that reason.
- On GL's firmware, flipping the switch restarts the network for a few seconds (the LAN link drops briefly); expect the same when the tunnel starts or stops.

On this image debugfs shows the switch the same way (`travelwrt-switch status`: `gpio read`; `mg1300-hwtest gpio`). The logic is covered by `tests/switch.sh`, which uses stand-ins for `uci`, `ifup` and `ping`.

## VPN setup

> **Where:** **TravelWrt ➔ Tunnels ➔ WireGuard** (start page: *Set up VPN*, or **+ Add profile** on the tab) · **Default:** no VPN · **Undo:** **Delete** of the profile · **Issue:** [#78](../../../issues/78), [#114](../../../issues/114)

The easy way: **TravelWrt ➔ Tunnels ➔ WireGuard** (also on the start page: *Set up VPN*). Paste the WireGuard configuration of your VPN provider, the text that starts with `[Interface]`, or pick the `.conf` file. **Check** shows what would be set up. **Save & Apply** at the bottom of the page creates `wg0` for the slide switch (**Save** keeps it under *Unsaved Changes* first, as on every OpenWrt page): auto off, one peer section per `[Peer]` with *Route Allowed IPs*, in the `wan` zone. **Edit** loads the VPN that is set up as such a text, to change the server, the port, the allowed networks and so on; the private and preshared keys show as `(unchanged)` and stay as they are unless you put a new key in their place ([#118](../../../issues/118)). Domains in the `DNS =` line become internal domains: their names resolve to the private addresses of the network behind the VPN ([details](#internal-domains-of-the-vpn)). The keys are stored on the router; as on LuCI's own WireGuard page they are part of its network settings, so *Unsaved Changes* lists them until they are applied. Lines like `PostUp` are ignored; nothing from the file is run ([#78](../../../issues/78)).

![VPN page, part Configuration, with a VPN set up](images/screens/tunnels-profile.png)

Every point of the page: [20. VPN: Configuration](20-screens.md#tunnels-profile).

By hand instead:

1. Create the interface: **Network ➔ Interfaces ➔ Add new interface**, name `wg0`, protocol **WireGuard VPN**. Enter your private key, the peer's public key, endpoint, and the allowed IPs (`0.0.0.0/0` and `::/0` for all traffic, with **Route Allowed IPs** on). Put it in the `wan` firewall zone, or in a zone of its own with masquerading.
2. Leave the default of the switch: it controls `wg0` ([`/etc/config/travelwrt`](../rootfs/etc/config/travelwrt)).
3. The switch daemon sets `auto 0` on `wg0` so that netifd does not start the tunnel before there is an uplink.

Behaviour: switch on starts the tunnel once an uplink works, switch off stops it at once, the [LEDs](17-more-functions.md#leds) show the state. All options (`invert`, `boot_level`, `probe_host`, `settle` and more) are in the table above. The polarity is the one measured on GL's firmware and confirmed on this image ([4.2](04-test.md#42-hardware-checks-switch-reset-button-leds-gpio-15)).


## DNS while the tunnel is up

> **Where:** automatic; internal domains on **TravelWrt ➔ Tunnels ➔ WireGuard** · **Default:** on · **Undo:** `uci set travelwrt.switch.vpn_dns=0; uci commit travelwrt` · **Issue:** [#104](../../../issues/104), [#136](../../../issues/136)

The router answers the clients' DNS questions itself (dnsmasq). While the tunnel is up and its WireGuard configuration has a `DNS =` line, dnsmasq asks **only** those servers, through the tunnel; the DNS of the hotel or train network is not asked at all. With the tunnel down, or without a `DNS =` line, it asks the DNS servers of the uplinks as usual. `travelwrt-dns` keeps the list dnsmasq reads (`/tmp/resolv.conf.d/resolv.conf.travelwrt`), on every interface change, and from the switch daemon at least every 15 s while the VPN is on; `travelwrt-switch status` and `mg1300-selftest` show which list is in use. Off: `uci set travelwrt.switch.vpn_dns=0; uci commit travelwrt` ([#104](../../../issues/104)).

The router's own lookups (update check, NTP, Travelmate) go through dnsmasq too, so they follow the same rule (`localuse`). Two exceptions ([#136](../../../issues/136)):
- the host name of the VPN server is always asked at the uplinks' DNS: the router needs it to reach the tunnel, also when the tunnel is up but broken;
- while the kill switch is open for the hotel login, dnsmasq asks only the uplinks' DNS, not the tunnel's ([#153](../../../issues/153)), so the login page resolves. When the window closes, the tunnel's DNS is back.

`travelwrt-dns status` shows the list and the servers per domain.

### Internal domains of the VPN

A home or office VPN often has names of its own that point to private addresses (`nas.corp.example` → `192.168.1.10`). OpenWrt drops private addresses in answers from upstream DNS servers on purpose (DNS rebind protection), so such names would not resolve. Domains in the `DNS =` line of the WireGuard configuration (`DNS = 10.0.0.1, corp.example`, the way wg-quick reads them) become the interface's search domains. For these domains only, the router accepts private answers and asks only the VPN's DNS; every other name keeps the protection. While the tunnel is down these names get no answer: they are never asked over the hotel's network ([#136](../../../issues/136)). `travelwrt-dns` writes these entries at run time to `/tmp/resolv.conf.d/travelwrt.servers`, not into the configuration. On **TravelWrt ➔ Tunnels ➔ WireGuard** they can also be set by hand, or with `travelwrt-vpn domains corp.example` ([#116](../../../issues/116)).

**At home without the VPN** ([#186](../../../issues/186)): when the network the router is connected to knows these names itself (your home router serves `corp.example`), tick **While the VPN is off, look up these names in the network the router is connected to** under the internal domains on **TravelWrt ➔ Tunnels ➔ WireGuard** (or `travelwrt-vpn direct 1`). Off by default. Even when ticked, these names go to that network's DNS only while the VPN is off on purpose (switch or *Turn off*), never while it starts or is broken and never during the hotel login; with the VPN up they go to the VPN's DNS as before. The other side, on whatever network you are on with the VPN off: it sees which of these names you look up, and its answers for them are taken even when they point to private addresses (the rebind protection is off for these domains, which is what makes them work at home), so a hostile network could send such a name to a device of its own. Tick it only if you switch the VPN off at home and keep it on elsewhere.

Names without a dot (`nas` instead of `nas.corp.example`) are never sent to any DNS server: that is OpenWrt's default (`domainneeded`). To change it: **Network ➔ DHCP and DNS ➔ Filter ➔ Domain required** off, or `uci set dhcp.@dnsmasq[0].domainneeded=0; uci commit dhcp; /etc/init.d/dnsmasq restart`.

## Kill switch and hotel login

> **Where:** **TravelWrt ➔ Tunnels ➔ Switch & kill switch ➔ Kill switch**; *Hotel login (5 min)* on the start page · **Default:** on (only while a VPN is set up) · **Undo:** switch it off on that page · **Issue:** [#67](../../../issues/67), [#84](../../../issues/84), [#159](../../../issues/159)

While the switch is on, `travelwrt-killswitch` blocks the clients' direct way to the uplinks (cable, USB tethering, Wi-Fi uplink), for IPv4 and IPv6. They reach the internet only through the tunnel:
- while it is still starting (no uplink yet, waiting for NTP)
- after it failed
- while it restarts

The network the router itself is in (the hotel's, or your home network when you test at home) is reached through the tunnel too while the VPN is wanted, not directly: [the network of the uplink](17-more-functions.md#the-network-of-the-uplink). During the hotel login it is reached directly.

The router itself keeps everything it needs to bring the tunnel up: DHCP, DNS, NTP, WireGuard, the failover's pings and Travelmate's checks. The rule lives in a table of its own (`inet travelwrt_killswitch`), so a firewall reload leaves it alone. Switch off: the rule goes, clients go out directly. Without a VPN set up (no WireGuard interface `wg0`) the kill switch never blocks, whatever the switch position: there is no tunnel to wait for ([#84](../../../issues/84)). Saving or deleting the VPN on **TravelWrt ➔ Tunnels ➔ WireGuard** applies the kill switch again right away.

A hotel or airport login page needs a direct connection. Open the kill switch for a few minutes, log in on a device, and the tunnel starts once the uplink works:

- **Hotel login (5 min)** on the start page (*Tunnels* tile), under **TravelWrt ➔ Tunnels ➔ Switch & kill switch** and on the dashboard; while it is open, the start page counts down the time left
- or on the shell: `travelwrt-killswitch open 5` (`close` ends it early, `status` shows the state)

Off for good: **TravelWrt ➔ Tunnels ➔ Switch & kill switch ➔ Kill switch**, or `uci set travelwrt.switch.killswitch=0; uci commit travelwrt`.

### Hotel login by itself

**TravelWrt ➔ Tunnels ➔ Switch & kill switch ➔ Hotel login by itself** ([#159](../../../issues/159)), off by default: when the Wi-Fi uplink has a login page, the kill switch opens on its own, at most for the time set there (10 minutes) and once per connection, and closes as soon as the internet works. It is off by default because it leaves the decision to the network: any Wi-Fi that shows a login page then gets your devices' direct traffic for that time.

### DNS while the VPN is not up

While the switch is on, the kill switch holds and the tunnel is not up, the devices' DNS questions stay in the router too ([#132](../../../issues/132)): it has no general DNS server then. Only the names the router itself needs are still asked at the uplink's DNS: the VPN servers, the time servers, the check for a login page, and domains that go [past the VPN](17-more-functions.md#vpn-exceptions).

## On and off without the slide switch

The switch **VPN on** on the start page (in the head of the tile VPN), on the page **VPN** (part *Status*) and the dashboard does the same as the slide switch ([#228](../../../issues/228)), for example when the router lies in a bag ([#127](../../../issues/127)). On the shell: `travelwrt-switch override on` (`off`, `clear`).

- The choice holds until the slide switch is moved, **Follow the switch again** is tapped or the router restarts; then the switch decides again. While it holds, the pages show both: what the switch says, and what was chosen.
- The kill switch follows the choice: off lets your devices out without the VPN, so the page asks first. On blocks the direct way at once, like the slide switch.
- `travelwrt-switch status` shows the override.

## Other functions of the switch

**TravelWrt ➔ Tunnels ➔ Switch & kill switch ➔ Function** ([#161](../../../issues/161)): instead of the tunnel, the switch can turn the guest Wi-Fi, the own Wi-Fi ([#203](../../../issues/203)), the Wi-Fi uplink or the LEDs on and off. It takes effect right away, as the switch stands at that moment.

With the package [`travelwrt-tor`](22-tor.md) two more functions appear: **Tor on/off**, and **VPN + Tor on/off**, which switches the VPN and Tor together (Tor over VPN).

**My Wi-Fi on/off** turns off the access points of the own Wi-Fi; ones that were off already stay off when it comes back. The Wi-Fi uplink keeps working, but drops for a moment, as it shares the radio. With the switch *off* the router has no Wi-Fi of its own, also after a restart: reach it by cable (LAN port) or move the switch. The schedule's *My Wi-Fi* uses the same marks: whichever comes first turns it off, either turns it on again.

The VPN is then turned on and off with the buttons on the pages or with `travelwrt-switch override on`. That choice is kept over a restart, so a restart never drops the protection, and if the VPN was on when you changed the function, it stays on. The same holds for *Nothing*. Back on *Tunnel*, the switch decides again as it stands.

## In LuCI

What the pages call the state of the VPN ([#146](../../../issues/146)):

| State | Meaning |
|---|---|
| Protected | the tunnel is up, the server answered, and all IPv4 goes through it (whether IPv6 does too is shown below it) |
| Connected | the same, but only some networks go through the tunnel |
| No answer from the server | the tunnel is on, but there was no handshake yet |
| Starting… | switched on, waiting for an uplink, the clock or the tunnel |
| Off, Not set up | no tunnel |

If the last handshake is older than five minutes, the tile turns orange: the tunnel is idle, or the server cannot be reached.


![VPN page, part Slide switch](images/screens/tunnels-switch.png)

Every point of the page: [20. VPN: Slide switch](20-screens.md#tunnels-switch--kill-switch).

- **TravelWrt ➔ Tunnels** ([#283](../../../issues/283)): above the tabs the active tunnel (switch, tunnel, server, handshake, traffic, kill switch) with the hotel login; the tab *Switch & kill switch* holds what the switch does: function, the profile it turns on, direction, kill switch, hotel login.
- **Dashboard card VPN:** shows the switch position, the tunnel, the last handshake, the traffic and the kill switch, with the hotel login button.

