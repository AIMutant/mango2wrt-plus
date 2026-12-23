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

## Performance

Measured on a GL-MG1300 (Tor 0.4.9, `curl` downloads through the router's own Tor, Wi-Fi uplink, December 2026). The CPU load includes `curl`'s TLS on the router, which a download of a device does not cause.

| | |
|---|---|
| Throughput, one stream | 0.7 to 3.5 Mbit/s; some circuits did not answer within 30 s |
| Throughput, four streams for 5 min | 2.2 Mbit/s in total |
| CPU, Tor idle | 2 % (without Tor: 1 %) |
| CPU, under load | 10 to 38 % of the four threads |
| Temperature | 48 °C idle and after 5 min of load (sensor of the Wi-Fi chip; the SoC has none) |
| Memory | Tor uses 23 to 33 MB; 20 MB or more stay free under load |
| Bootstrap | 20 to 50 s |

Speed depends on the relays of the circuit; a new identity can be faster or slower. With four streams the CPU was not fully used, so the circuits, not only the router, limit the speed. Many devices at once are not measured.

## GeoIP database (exit countries)

Choosing exit countries and showing the country of an exit needs the package `tor-geoip`. It is not installed by `travelwrt-tor`.

| Loaded | Memory of Tor | Free memory |
|---|---|---|
| no database | 23 MB | 25 MB |
| IPv4 (`GeoIPFile`, about 10 MB of text) | 33 MB | 18 MB |
| IPv4 and IPv6 (`GeoIPv6File`, another 17 MB) | 45 MB | **8 MB** |

- On flash the package takes 5 MB (27 MB unpacked, the file system compresses).
- Only the IPv4 file should be loaded: with both, the router is close to running out of memory.
- `ExitNodes {de}` gave German exits in 3 of 3 tries. With a country that has no exit (`{aq}`) the connection failed; Tor did not use another country.
