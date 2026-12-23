# 22. Tor

*Where: TravelWrt ➔ Tunnels ➔ Tor · Default: not installed, and off after the install · Undo: **Turn off** of the profile, or `apk del travelwrt-tor`*

Sends the traffic of all devices in the router's networks through the [Tor network](https://www.torproject.org/), without any setting on the devices. It comes as the optional package `travelwrt-tor`; it is not part of the image. From the release after `v25.12.7-mg1300.4` on:

```sh
apk update && apk add travelwrt-tor
```

Then open **TravelWrt ➔ Tunnels**, tab **Tor**, and press **Turn on** (the profile also appears on the start page). Bootstrap takes 20 to 50 s. Once connected, the tab shows the exit of the router's own query (address and country) and a link to [check.torproject.org](https://check.torproject.org) to check from a device.

![The tab Tor of Tunnels with two profiles](images/screens/tunnels-tor.png)

Every point of the tab: [20. Tor](20-screens.md#tor).

## Use cases

| Use case | Fit |
|---|---|
| the local network (hotel, café) must not see which sites you visit | yes; it sees that you use Tor |
| websites must not see your address | yes; cookies, logins and browser fingerprint still identify you |
| reach `.onion` services from any device | yes |
| anonymity against websites or a capable observer | **no**: use [Tor Browser](https://www.torproject.org/download/) on the device, with Tor on the router switched off (no Tor over Tor) |
| get around censorship | limited: without bridges, Tor is recognisable and often blocked; in some countries using it is dangerous |

## Modes

| Mode | How |
|---|---|
| Tor | **Turn on** of a Tor profile, or the slide switch function **Tor on/off** |
| Tor over VPN | VPN and Tor both on, or the slide switch function **VPN + Tor on/off** |
| VPN over Tor | not possible on the router: WireGuard needs UDP, Tor carries only TCP |

The slide switch function is chosen at **TravelWrt ➔ Tunnels ➔ Switch & kill switch**; it appears once `travelwrt-tor` is installed. The switch position then applies at every start of the router.

## Settings

A **profile** is a set of exit countries with a name. The first one is called *Tor* and stays; **+ Add profile** makes further ones, and turning one on hands its countries to Tor (one Tor process, one profile at a time). **Advanced view** in the form (remembered by the browser) shows the countries:

- **Only these** (`ExitNodes`) and **Never these** (`ExcludeExitNodes`), as ISO country codes (`de,ch`; `gb`, not `en`). Documentation: [torrc options](https://manpages.debian.org/trixie/tor/torrc.5.en.html), [Relay Search](https://metrics.torproject.org/rs.html).
- A restriction loads the GeoIP database (see below), makes you easier to recognise and can be slower. Without a matching exit, connections fail.

Shell:

```sh
mg1300-tor on|off|status|newid|info
mg1300-tor countries "de,ch" "us"    # only these, never these; "" "" removes the restriction
mg1300-tor exit                      # ask which exit is used
mg1300-tunnel list                   # the profiles; "on tor1", "off tor1"
```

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

## With the VPN

With the VPN switched on, Tor itself may only leave through the tunnel (*Tor over VPN*): the network you use sees only the VPN, and the operator of the VPN sees that you use Tor. If the tunnel is down, Tor cannot connect.

A device can run a VPN that uses TCP on top of the router's Tor by itself. The Tor project advises [combining a VPN with Tor](https://support.torproject.org/faq/faq-5/) only if you know what you do.

With the slide switch function **VPN + Tor** and no VPN set up, Tor gets no way out: the devices stay blocked.

## Limits

- No UDP (QUIC, VoIP, games), ICMP or IPv6.
- No bridges (obfs4, Snowflake).
- The exit relay reads connections that are not encrypted.
- Many sites and banks block Tor or lock an account that appears from it.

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

**New identity** takes other circuits. The exit is picked anew each time, so its country can stay the same; with only one country allowed it always does.

## GeoIP database (exit countries)

Without a restriction the country shown on the page is looked up in the database file, which Tor does not load for it (under 2 s, once per connection; IPv4 only).

Exit countries need the package `tor-geoip`, a dependency of `travelwrt-tor`: 5 MB on flash (27 MB unpacked, the file system compresses). It is **loaded only while exit countries are restricted**, and only its IPv4 part:

| Loaded | Memory of Tor | Free memory |
|---|---|---|
| no database (no restriction) | 23 MB | 25 MB |
| IPv4 (`GeoIPFile`, about 10 MB of text): with a restriction | 33 MB | 18 MB |
| IPv4 and IPv6 (another 17 MB): never loaded | 45 MB | 8 MB |

In a test, `ExitNodes {de}` gave German exits in 3 of 3 tries. With a country that has no exit (`{aq}`) the connection failed; Tor did not use another country.
