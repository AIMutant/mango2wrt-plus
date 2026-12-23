# 22. Tor

*Where: TravelWrt ➔ Tor · Default: not installed, and off after the install · Undo: **Switch off** on the page, or `apk del travelwrt-tor`*

Sends the traffic of all devices in the router's networks through the [Tor network](https://www.torproject.org/), without any setting on the devices. It comes as the optional package `travelwrt-tor`; it is not part of the image. From the release after `v25.12.7-mg1300.4` on:

```sh
apk update && apk add travelwrt-tor
```

Then open **TravelWrt ➔ Tor**, choose what you use it for, read the note and press **Start Tor**. Connecting takes about a minute. On the command line: `mg1300-tor on hotel|ip|anonymity|censorship`, `mg1300-tor status`, `mg1300-tor newid`, `mg1300-tor off`.

## What goes where

| Traffic of the devices | While Tor is on |
|---|---|
| TCP (web, mail, …) | through Tor |
| DNS | answered by Tor, whatever DNS server the device asks over IPv4; `.onion` names work |
| UDP (video calls, games, QUIC), ping, IPv6 | **blocked** |
| the router and your local networks | the router's pages and SSH as before; other private networks are blocked |

- Networks of your own firewall zones (not `lan`, `guest` or the WireGuard server's) are blocked while Tor is on, not sent through Tor.
- Switching it on ends the connections that are open.
- **A new image does not contain `travelwrt-tor`.** If Tor was on, the devices stay blocked after the update: run `apk add travelwrt-tor` again, or switch it off for good with `uci set mg1300.tor.enabled=0; uci commit mg1300; reboot`.
- If Tor is not connected or stops, the devices have no internet. Nothing goes out past it.
- Names of devices in your own network no longer resolve while Tor answers the DNS questions.
- The router's **own** traffic (time, updates, VPN set-up) stays direct.
- A hotel login page cannot be opened through Tor: switch Tor off, log in, switch it on.
- The slide switch does not turn Tor on or off.

## With the VPN

With the VPN switched on, Tor itself may only leave through the tunnel (*Tor over VPN*): the network you use sees only the VPN, and the operator of the VPN sees that you use Tor. If the tunnel is down, Tor cannot connect.

The other way round, a VPN through Tor, is not offered: WireGuard needs UDP, and Tor carries only TCP. A device can run a VPN that uses TCP on top of the router's Tor by itself. The Tor project advises [combining a VPN with Tor](https://support.torproject.org/faq/faq-5/) only if you know what you do.

## Risks, by purpose

| You want to | Know this |
|---|---|
| hide from the network you use which sites you visit | It does see that you use Tor, which may be forbidden there or draw attention. |
| hide your address from websites | Cookies, logins and your browser still identify you. |
| be anonymous | **The router is not enough.** Use [Tor Browser](https://www.torproject.org/download/) on the device, with Tor on the router switched off (no Tor over Tor). |
| get around blocking | Without a bridge, Tor is recognisable and often blocked. In some countries using it is dangerous. Bridges are not supported. |

Always: the last Tor relay can read connections that are not encrypted; many sites and banks block Tor or lock an account that appears from it.

## Speed and memory

Measured on a GL-MG1300 (Tor 0.4.9, downloads through the router's own Tor, Wi-Fi uplink, December 2026):

| | |
|---|---|
| Download | 0.7 to 3.5 Mbit/s; some circuits did not answer within 30 s |
| Processor | one of the four threads busy during a download, which is what limits the speed |
| Memory | Tor uses about 25 MB; about 28 to 32 MB stay free |
| First connection | 20 to 50 s |

Speeds depend on the relays of the circuit; a new identity can be faster or slower. How it behaves with many devices at once is not measured.
