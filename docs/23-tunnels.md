# 23. Tunnels: profiles, OpenVPN, OpenConnect, IKEv2, ZeroTier

*Where: TravelWrt ➔ Tunnels · Default: the tab WireGuard, no profile · Undo: **Delete** of a profile, or `apk del` of a package*

One page for every tunnel, in the easy and the advanced menu ([#283](../../../issues/283)). From `v25.12.7-mg1300.5` on.

## The page

| Part | Contents |
|---|---|
| above the tabs | the active tunnel: state, server, traffic, kill switch, hotel login, the on/off switch |
| one tab per type | the profiles with state, **Turn on** / **Turn off**, **On start page**, **Edit**, **Delete**; **+ Add profile** |
| Switch & kill switch | what the slide switch does and which profile it turns on, kill switch, hotel login ([8](08-slide-switch.md)) |

The tabs *WireGuard* and *Switch & kill switch* are part of the image. The others come with their packages; the tab *Tor* with [`travelwrt-tor`](22-tor.md).

## Profiles

- A profile is a named set of settings; there can be several per type (two IKEv2 gateways, three WireGuard servers).
- **One tunnel to the internet is active at a time**: turning a profile on turns the other one off. The active one is what the slide switch, the start page's switch, the kill switch, the DNS handling, the exceptions and [Tor over VPN](22-tor.md) work with.
- ZeroTier networks and Tor run beside it; of the Tor profiles, one at a time.
- **On start page** (on by default) lists the profile on the start page and in the dashboard tab, with on/off and a link to its tab.
- **Switch & kill switch ➔ Tunnel** picks the profile the slide switch turns on; empty: the one that is active.
- Old addresses (`admin/travel/vpn`, `vpn-switch`, `tor`, `tunnel`) open the matching tab. A WireGuard setup from before is the profile `wg0`.

## Packages

| Package | For | Sign-in |
|---|---|---|
| `travelwrt-openvpn` | OpenVPN servers of providers, companies, home routers | `.ovpn` file, optionally user name and password |
| `travelwrt-openconnect` | Cisco AnyConnect, ocserv, GlobalProtect, Pulse, Juniper, F5, Fortinet | user name and password |
| `travelwrt-ikev2` | IKEv2 gateways (strongSwan, Windows, many providers) | user name and password (EAP-MSCHAPv2) |
| `travelwrt-zerotier` | ZeroTier networks | network ID |

```sh
apk update && apk add travelwrt-openvpn
```

Or in the browser: the page **Tunnels** names the packages not installed yet and links to **System ➔ Software** with the search `travelwrt` ([`/cgi-bin/luci/admin/system/package-manager?query=travelwrt`](http://192.168.8.1/cgi-bin/luci/admin/system/package-manager?query=travelwrt)). After a restart of the router, press **Update lists…** there first.

The package restarts the network once (netifd learns the new protocol). The VPN programs need the kernel module `kmod-tun` (`kmod-xfrm-interface` for IKEv2) from OpenWrt's module feed, which release images have. Removing a package removes its profiles.

## How a tunnel works

Each profile of a tunnel is a network interface (`wg0`, `wg1`, `ovpn0`, `oc0`, `ike0`) in the firewall zone `wan`.

- There is no handshake time outside WireGuard; **connected** means the server accepted the sign-in.
- The hotel login and the check of the clock work the same way; the VPN server's name is resolved by the uplink.
- Internal domains are a setting of WireGuard profiles.

## Settings

| Tunnel | Notes |
|---|---|
| OpenVPN | Lines that run programs or open a management socket (`up`, `plugin`, `script-security`, `management`, …) are refused. The files are stored under `/etc/travelwrt-tunnel/`. Certificates and keys have to be inside the file (`<ca>`, `<cert>`, `<key>`). |
| OpenConnect | A self-signed server needs its certificate pin (`pin-sha256:…`). One-time codes and tokens are not on the page. |
| IKEv2 | **Server ID** if it differs from the address. A private certificate authority goes into **CA certificate**. The stock service `swanctl` is switched off; its own connections do not run beside this one. |
| ZeroTier | Not a way to the internet: the router joins the network, ZeroTier's default route is never taken. No slide switch and no kill switch. LAN devices reach the network (masqueraded), the network does not reach the router. The network's administrator has to authorise the router. Not reachable while Tor is on. |

Shell:

```sh
travelwrt-tunnel list                       # the profiles
travelwrt-tunnel on ovpn0                   # off, select (active without turning on), remove
travelwrt-tunnel switch wg1                 # what the slide switch turns on ("-": the active one)
travelwrt-tunnel set openconnect <<'END'    # new; with an ID: change
name=Office
server=vpn.example.net
username=alex
password=…
END
travelwrt-vpn -i wg1 import < provider.conf # WireGuard; "travelwrt-tunnel new wireguard" names the next ID
```

Passwords are stored in `/etc/config/network`, as WireGuard's keys are. They are kept over an update, but the packages are not: after a new image, install the package again. Until then the kill switch blocks while the switch is on.

## Tested

On a GL-MG1300 (December 2026), the VPNs against test servers on the router itself:

| Tunnel | Tested | Not tested |
|---|---|---|
| OpenVPN 2.7 (UDP, user name and password) | connect, address, DNS, routes, everything through the tunnel, kill switch, disconnect | a real provider, TCP, throughput |
| OpenConnect 9.12 against ocserv | connect, address, DNS, route, kill switch, disconnect | other protocols than AnyConnect, throughput |
| IKEv2 (strongSwan 6.0) | connect three times in a row, address, DNS, everything through the tunnel, kill switch, disconnect | other servers than strongSwan, throughput |
| ZeroTier 1.16 | in a real network with a second member: join, address, ping from the router to the member, the member cannot reach the router (ping, SSH, DNS, web), leave | a device behind the router reaching the network, throughput |

Not tested for any of them: a device behind the router, a real internet server, a restart of the router.
