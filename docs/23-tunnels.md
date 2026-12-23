# 23. Other tunnels: OpenVPN, OpenConnect, IKEv2, ZeroTier

*Where: TravelWrt ➔ Other tunnels · Default: no package installed, nothing set up · Undo: **Delete** on the page, or `apk del` of the package*

WireGuard is part of the image ([8. Slide switch, VPN and kill switch](08-slide-switch.md)). Other tunnels come as optional packages; the page **Other tunnels** (easy and advanced menu, group **Tunnel**) appears with the first one and shows the installed ones. From the release after `v25.12.7-mg1300.4` on.

| Package | For | Sign-in |
|---|---|---|
| `travelwrt-openvpn` | OpenVPN servers of providers, companies, home routers | `.ovpn` file, optionally user name and password |
| `travelwrt-openconnect` | Cisco AnyConnect, ocserv, GlobalProtect, Pulse, Juniper, F5, Fortinet | user name and password |
| `travelwrt-ikev2` | IKEv2 gateways (strongSwan, Windows, many providers) | user name and password (EAP-MSCHAPv2) |
| `travelwrt-zerotier` | a ZeroTier network | network ID |

```sh
apk update && apk add travelwrt-openvpn
```

The package restarts the network once (netifd learns the new protocol). The VPN programs need the kernel module `kmod-tun` (`kmod-xfrm-interface` for IKEv2) from OpenWrt's module feed, which release images have.

## How a tunnel works

1. Set it up on **Other tunnels** and press **Save**.
2. Press **Use this tunnel**. It is now the one that the slide switch, the VPN switch on the start page and the kill switch control, in place of WireGuard.
3. Back to WireGuard: **TravelWrt ➔ VPN**, part **Slide switch**, **Tunnel interface** `wg0`.

Each tunnel is a network interface (`ovpn0`, `oc0`, `ike0`) in the firewall zone `wan`, so the kill switch, the DNS of the tunnel, the exceptions and [Tor over VPN](22-tor.md) apply as with WireGuard. Only one tunnel is active at a time.

Differences to WireGuard:

- There is no handshake time; **connected** means the server accepted the sign-in.
- The hotel login and the check of the clock work the same way; the VPN server's name is resolved by the uplink.

## Settings

| Tunnel | Notes |
|---|---|
| OpenVPN | Lines that run programs or open a management socket (`up`, `plugin`, `script-security`, `management`, …) are refused. The file is stored as `/etc/mg1300-tunnel/openvpn.conf`. Certificates and keys have to be inside the file (`<ca>`, `<cert>`, `<key>`). |
| OpenConnect | A self-signed server needs its certificate pin (`pin-sha256:…`). One-time codes and tokens are not on the page. |
| IKEv2 | **Server ID** if it differs from the address. A private certificate authority goes into **CA certificate**. The stock service `swanctl` is switched off; its own connections do not run beside this one. |
| ZeroTier | Not a way to the internet: the router joins the network, ZeroTier's default route is never taken. No slide switch and no kill switch. LAN devices reach the network (masqueraded), the network does not reach the router. The network's administrator has to authorise the router. Not reachable while Tor is on. |

Shell: `mg1300-tunnel types|status|set|select|remove`. `set` reads `key=value` lines from standard input.

Passwords are stored in `/etc/config/network`, as WireGuard's keys are. They are kept over an update, but the packages are not: after a new image, install the package again. Until then the kill switch blocks while the switch is on.

## Tested

On a GL-MG1300 against test servers on the router itself (December 2026):

| Tunnel | Tested | Not tested |
|---|---|---|
| OpenVPN 2.7 (UDP, user name and password) | connect, address, DNS, routes, everything through the tunnel, kill switch, disconnect | a real provider, TCP, throughput |
| OpenConnect 9.12 against ocserv | connect, address, DNS, route, kill switch, disconnect | other protocols than AnyConnect, throughput |
| IKEv2 (strongSwan 6.0) | connect three times in a row, address, DNS, everything through the tunnel, kill switch, disconnect | other servers than strongSwan, throughput |
| ZeroTier 1.16 | join, firewall rules, removal | traffic in a real network |

Not tested for any of them: a device behind the router, a real internet server, a restart of the router.
