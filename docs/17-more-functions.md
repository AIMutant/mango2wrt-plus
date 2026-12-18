# Devices, guest Wi-Fi, schedule, VPN exceptions and more

What came with rc16. Everything on this page is **off until you switch it on**, except the device list, the warning about an address conflict and the diagnose page. The functions are tested with stand-ins, in an OpenWrt container and, for the kill switch and the exceptions, with real traffic between containers; on the router itself they are **not verified on hardware** yet. Results please in [#80](../../../issues/80).

## Devices

**Network ➔ Devices** ([#160](../../../issues/160)) shows who is connected right now: Wi-Fi devices from the access points' station lists, wired ones when they answer. A DHCP lease alone does not count, it lasts for hours after a device has left. The start page counts the same way. Per device:

- **Name:** one of your own.
- **Block internet:** the device still reaches the router and the other devices, but not the internet.
- **Past the VPN:** see [VPN exceptions](#vpn-exceptions).

All of it goes by the MAC address. Phones use a random one per Wi-Fi, normally always the same for this router; a device that makes up a new one is a new device. Shell: `mg1300-clients`.

## Guest Wi-Fi

**Network ➔ Guest Wi-Fi** ([#162](../../../issues/162)): name and password, then **Save and turn on**. Guests get a range of their own, reach the internet, and reach neither your devices, nor the router's pages, nor each other. A QR code lets them join. With the VPN on they go through it, and the kill switch holds for them too. Like your own devices, they can reach the network the router is connected to (the hotel's). Shell: `mg1300-guest`.

## More functions

All on **System ➔ More functions**.

### Schedule

Own Wi-Fi, guest Wi-Fi and LEDs off and on at fixed times, and a restart of the router ([#164](../../../issues/164)). The days are the ones on which it goes off; it is on again at the next "on" time, also if that is the next morning.

- Between the times nothing is touched: a Wi-Fi you switch on by hand at night stays on.
- The Wi-Fi never stays off for good. After a restart it is on until the clock is set, and then goes off again if the schedule says so. The LAN socket always works.
- The restart is skipped when the router was started less than an hour ago.
- Switching a Wi-Fi off or on also interrupts the Wi-Fi uplink for a moment.

The times are in `/etc/crontabs/root`, marked `# mg1300-schedule`; other lines there stay.

### LEDs

**LEDs by state** ([#172](../../../issues/172)): what the two LEDs show, chosen per state. On the GL-MG1300 (LED 1 blue, LED 2 white, single colours) it is on with these looks:

| State | Default |
|---|---|
| VPN on (tunnel up and answering; an idle tunnel counts as on) | blue on |
| VPN starting: no answer yet, or the router sends and gets nothing back | blue blinking |
| Online without VPN | white on |
| No internet | white blinking |

Each state can be off, one LED or both, on, blinking or heartbeat. Other routers start with it off: choose which LEDs are 1 and 2 (the names of **System ➔ LED Configuration**) and switch it on. Boot, failsafe and updates keep OpenWrt's blinking, so a setting can never hide a failsafe. "LEDs" on the slide switch or in the schedule turns both off whatever the state; on again, they show the state. Switched off here, the LEDs follow **System ➔ LED Configuration** again. On the command line: `mg1300-leds status`.

### VPN exceptions

Domains, and everything below them, or whole devices (**Devices ➔ Past the VPN**) go out directly although the VPN is on ([#166](../../../issues/166)). The kill switch lets exactly these through and nothing else.

- **Domains** work for devices that use the router as their DNS server; a browser with its own encrypted DNS goes through the VPN as before. An exception goes by the address behind the name: other sites on the same address, which is common with large hosters, then go out directly as well.
- What a site loads from other domains still goes through the VPN. Put those on the list too if the site does not like that.
- IPv6 is refused for exceptions, so that the device takes IPv4 at once.
- Names: a domain on the list is asked at the VPN's DNS server while the VPN is up, and at the uplink's while it is not. A device on the list always asks the uplink's DNS server, as it would without the VPN; names inside your own network and ad blocking do not work on it then.

Shell: `mg1300-split`. Behind it: a table `inet mg1300_split` that marks the packets, routing table 210, and `dnsmasq-full`, which puts the addresses of the domains into a set.

### WireGuard server

Reach the router and its network from outside ([#168](../../../issues/168)). Enter the name or address under which the internet connection can be reached, turn it on, add a device, scan the QR code with the WireGuard app. The code is shown once: the router does not store the private key in it.

The internet connection has to let the packets in: a public IPv4 address, or a port forward (UDP, 51820 by default) in the router in front of this one. In hotels, trains and on mobile networks that is usually not possible. The server is independent of the VPN of the slide switch; with that VPN on, devices that send everything through the router go on through it, and the kill switch holds for them.

### Address range and WAN socket

When the network the router connects to uses the router's own range (192.168.8.x), it is connected and still nothing works. The start page says so and leads here, where a free range is suggested ([#169](../../../issues/169)). After the change all devices have to connect again, and the pages are at the new address.

**Use as a second LAN socket** makes the WAN socket a LAN socket, for when the internet comes over Wi-Fi or a phone ([#165](../../../issues/165)). Plug only your own devices into it then: a hotel's cable in it would join the two networks.

## Diagnose

**Status ➔ Diagnose** ([#170](../../../issues/170)), also linked on the start page when there is no internet: checks the connection, the address range, DNS, login page, internet, clock, VPN and kill switch and names the first problem in one sentence. It changes nothing. The report to copy holds no names, addresses or keys. Shell: `mg1300-diagnose`.

## Per Wi-Fi network: More…

On **Network ➔ Wi-Fi uplink**, for every saved network:

- **MAC address** ([#158](../../../issues/158)): the router's own, a random one that stays the same for this network (so a login stays valid), or that of a device. With the address of a device that is already logged in, the router is logged in too. Do not use the same address in that network twice at the same time.
- **Access point** ([#163](../../../issues/163)): only this one, when several have the same name and a far one is taken. Where it is missing the network is not used; after three failed tries Travelmate switches it off in the list.

In the scan list a name with several access points on one band (on a train one per carriage) shows **N access points with this name** ([#174](../../../issues/174)): opened, every access point with its BSSID, channel and signal, and **Only this one** saves the network tied to that access point in one step. Plain **Connect** takes any of them, the strongest first, and unties a network that was tied to one.
- **Log in by itself** ([#167](../../../issues/167)): for login pages that only want a click on "accept". The router fetches the page, ticks the boxes (not those for advertising) and sends the form, and thereby agrees to the terms in your name. Pages that ask for a name, a room number or a code, or that need JavaScript, stay yours.

## The slide switch and the hotel login

The slide switch can also turn the guest Wi-Fi, the Wi-Fi uplink or the LEDs on and off, and the kill switch can open by itself at a login page: [Slide switch](08-slide-switch.md#other-functions-of-the-switch).
