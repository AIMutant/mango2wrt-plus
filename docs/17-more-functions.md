# 17. Devices, network map, guest Wi-Fi, schedule, VPN exceptions and more

Everything on this page is **off until you switch it on**, except the device list, the warning about an address conflict and the diagnose page. The functions are tested with stand-ins, in an OpenWrt container and, for the kill switch and the exceptions, with real traffic between containers; the field test on the router is still open: results please in [#80](../../../issues/80).

## Devices

> **Where:** **TravelWrt ➔ Devices** · **Default:** on (list); names and blocks only when you set them · **Undo:** remove the name or the block · **Issue:** [#160](../../../issues/160)

**TravelWrt ➔ Devices** ([#160](../../../issues/160)) shows who is connected right now: Wi-Fi devices from the access points' station lists, wired ones when they answer. A DHCP lease alone does not count, it lasts for hours after a device has left. The start page counts the same way.

A row opens the panel of that device, beside the list or below it on a phone ([#233](../../../issues/233)). Per device (*Name* and *Internet times* are saved with the bar at the bottom, the two switches act at once):

- **Name:** one of your own.
- **Internet** (switch): off, the device still reaches the router and the other devices, but not the internet.
- **Past the VPN** (switch): see [VPN exceptions](#vpn-exceptions).
- **Down / up** ([#201](../../../issues/201)): what the device received and sent through the router this month: its internet traffic and its traffic with the router, not what two devices send each other. It comes from OpenWrt's `nlbwmon` (30 KB, about 1 MB of RAM, a dependency of `travelwrt`), which counts the connections by MAC address. Its database is in RAM: the counters start again with every restart. As set by OpenWrt, all private address ranges count as local: traffic to a private address beyond the router (a hotel's login page, a NAS in the network the router connects to) is not counted, the internet is. `/etc/sysctl.d/21-travelwrt-nlbwmon.conf` raises the kernel's limit for its receive buffer, so that no connection is lost when many end at once. Measured on a Mango 2: within 2 % of the interface's own byte counters (the rest are Ethernet headers), no loss of throughput.
- **Internet times** ([#208](../../../issues/208), a switch that opens the times): no internet for this device at fixed times, e.g. a child's tablet from 21:00 until 07:00 on school days. The days are the ones on which it starts; the end can be the next morning. The device still reaches the router and the other devices. Unlike the [schedule](#schedule) it takes effect at once when you apply it inside the time, and the switch *Internet* stays as it is. After a restart the device has internet until the router's clock is set. A device with times stays on the page while it is away. Shell: `travelwrt-schedule device MAC 1 21:00 07:00 "0 1 2 3 4"`, `travelwrt-schedule device MAC delete`.

All of it goes by the MAC address. Phones use a random one per Wi-Fi, normally always the same for this router; a device that makes up a new one is a new device. Shell: `travelwrt-clients`.

![Devices page](images/screens/devices.png)

Every point of the page: [20. Devices](20-screens.md#devices).

## Network map

> **Where:** **TravelWrt ➔ Network map** · **Default:** on (shows only); the trace route and the public address run only on their buttons · **Undo:** – · **Shell:** `travelwrt-path`

The way of your devices' traffic, as a chain from top to bottom: **devices** ➔ **this router** (its own networks, LAN and guest) ➔ the **uplink** in use (Wi-Fi, cable or phone; for a Wi-Fi uplink the network's name and signal; address, gateway and DNS of that network, and the state of the other uplinks) ➔ the **VPN** (state, last handshake, tunnel address, server, the VPN's DNS and internal domains, the kill switch, and whether the uplink's own network goes through the VPN) ➔ the **internet**. Below it every connected device with its way out: *through the VPN*, *directly (exception)*, *blocked* or *directly, VPN off*. The page reads only what the router knows anyway and asks nobody outside; it is updated every 10 seconds.

Two things send packets out and therefore run only on their button:

- **Public address** through the VPN or of the uplink: the address the internet sees. It is asked at an outside service over HTTPS, `https://api.ipify.org` unless `travelwrt.defaults.ipcheck_url` names another (HTTPS only); that service sees the router's address once per press, nothing else. Shell: `travelwrt-path publicip vpn` or `direct`.
- **Trace route** to an address or name, *through the VPN* (bound to the tunnel) or *directly over the uplink* (bound to its device): at most 12 hops, one probe and 1 second each, so it is done within about 15 seconds. Each hop is named from what the router knows: *VPN server* (the first hop through the tunnel), *gateway of the uplink*, *network of the uplink*, *network behind the VPN* or *private network*, *provider, internet*, *target*. Many routers on the way do not answer such probes (`*`); that is normal. The target must be an address or a host name; nothing else reaches the command. Shell: `travelwrt-path trace 1.1.1.1 vpn`.

The trace route shows the way of the router's own packets; a device's packets take the same way, unless it is an exception. Names of networks and of the VPN server stay on the router: the page shows them to you, nothing sends them anywhere.

![Network map](images/screens/network.png)

Every point of the page: [20. Network map](20-screens.md#network-map).

## Guest Wi-Fi

> **Where:** **TravelWrt ➔ Guest Wi-Fi** · **Default:** off · **Undo:** its switch on the page · **Issue:** [#162](../../../issues/162)

**TravelWrt ➔ Guest Wi-Fi** ([#162](../../../issues/162)): name and password, then **Save & Apply** at the bottom; that turns it on. Guests get a range of their own, reach the internet, and reach neither your devices, nor the router's pages, nor each other. A QR code lets them join. With the VPN on they go through it, and the kill switch holds for them too. Like your own devices they reach the network the router is connected to (the hotel's): with the VPN on through the VPN as well, unless [*Access the uplink's network directly*](#the-network-of-the-uplink) is on. Shell: `travelwrt-guest`.

![Guest Wi-Fi page](images/screens/guest.png)

Every point of the page: [20. Guest Wi-Fi](20-screens.md#guest-wi-fi).

## More functions

All on **TravelWrt ➔ More functions**, one form with OpenWrt's bar at the bottom: **Save & Apply**, **Save**, **Reset** ([how it works](16-control-room-theme.md)). A switch opens the settings of its card; it takes effect with the apply. Every point of the page with a picture: [20. More functions](20-screens.md#more-functions).

![More functions page](images/screens/more.png)

### Router

> **Where:** **TravelWrt ➔ More functions ➔ Router** · **Default:** no admin password after a flash; the time zone UTC

The **admin password** of the web interface and of SSH (user `root`), at least 6 characters; empty keeps it. The **time zone** the router keeps its clock and its schedules in. The admin password is set at once with **Save**, as on OpenWrt's own page; the time zone is applied like every setting. After a flash, while no admin password is set, the card points to *My Wi-Fi*, which asks for it together with the Wi-Fi: set alone, the admin password would end the first Wi-Fi at the next start, before a Wi-Fi of your own exists. The time zone is only sent when you changed it.

#### Parts of this router

> **Where:** **TravelWrt ➔ More functions ➔ Router ➔ Parts of this router** · **Default:** as found after the install · **Undo:** the switch of the part, or `travelwrt-hw detect force`

Not every travel router has a slide switch, LEDs that can show a state, or a USB 3 port. After the install, and once after every update for a part not set yet, `travelwrt-hw detect` looks for them and keeps what it found in `/etc/config/travelwrt` (section `hw`):

| Part | Found when | Not in use |
|---|---|---|
| **Slide switch** | a key with the code `BTN_0` in the device tree, as GL.iNet's travel routers report their switch | the tab *Switch & kill switch* of Tunnels is called *Kill switch* and keeps the kill switch and the expert settings, without function and direction; the switch has no function (`action none`), the VPN is turned on and off on the pages; its function comes back when it is switched on again |
| **LEDs** | an LED in `/sys/class/leds` that is not a Wi-Fi radio's own | no card *LEDs* and no LED row in the schedule; a schedule or switch set before leaves the LEDs alone; OpenWrt's LED settings apply |
| **USB 3 port** | a USB 3 root hub with a port | no card *USB port*; a port held at USB 2.0 is let go |

A choice made here stays through updates. If the finding is wrong, switch the part on or off; if your router has a part that is not found, or it does not work when switched on, open a [hardware support request](../../../issues/new?template=hardware_support.yml) with what the form asks for. On the shell: `travelwrt-hw status`, `travelwrt-hw set switch|leds|usb3 0|1`, `travelwrt-hw detect force`.

### Schedule

> **Where:** **TravelWrt ➔ More functions ➔ Schedule** · **Default:** off · **Undo:** switch it off there · **Issue:** [#164](../../../issues/164)

Own Wi-Fi, guest Wi-Fi and LEDs off and on at fixed times, and a restart of the router ([#164](../../../issues/164)); times for single devices are on [Devices](#devices). The days are the ones on which it goes off; it is on again at the next "on" time, also if that is the next morning.

- Between the times nothing is touched: a Wi-Fi you switch on by hand at night stays on.
- The Wi-Fi never stays off for good. After a restart it is on until the clock is set, and then goes off again if the schedule says so. The LAN port always works.
- The restart is skipped when the router was started less than an hour ago.
- When a Wi-Fi is turned on or off, the Wi-Fi uplink is interrupted for a moment.

The times are in `/etc/crontabs/root`, marked `# travelwrt-schedule`; other lines there stay.

### LEDs

> **Where:** **TravelWrt ➔ More functions ➔ LEDs** · **Default:** on for the GL-MG1300, off elsewhere · **Undo:** switch it off there (OpenWrt's LED settings apply again) · **Issue:** [#172](../../../issues/172)

**LEDs by state** ([#172](../../../issues/172)): what the two LEDs show, chosen per state. On the GL-MG1300 (LED 1 blue, LED 2 white, single colours) it is on with these looks:

| State | Default |
|---|---|
| VPN on (tunnel up and answering; an idle tunnel counts as on) | blue on |
| VPN starting: no answer yet, or the router sends and gets nothing back | blue blinking |
| Online without VPN | white on |
| No internet | white blinking |

A server that stops answering shows after about 3 to 5 minutes (the last handshake must be older than 3 minutes, and the router sends without getting anything back; measured on the router: 189 and 264 s); the LED then blinks until something comes back. Each state can be off, one LED or both, on, blinking or heartbeat. Other routers start with it off: choose which LEDs are 1 and 2 (the names of **System ➔ LED Configuration**) and switch it on. Boot, failsafe and updates keep OpenWrt's blinking, so a setting can never hide a failsafe. "LEDs" on the slide switch or in the schedule turns both off whatever the state; on again, they show the state. Switched off here, the LEDs follow **System ➔ LED Configuration** again. On the command line: `travelwrt-leds status`.

### VPN exceptions

> **Where:** **TravelWrt ➔ More functions ➔ VPN exceptions**, **TravelWrt ➔ Devices ➔ Past the VPN** · **Default:** off · **Undo:** empty the list · **Issue:** [#166](../../../issues/166)

Domains, and everything below them, or whole devices (**Devices ➔ Past the VPN**) go out directly although the VPN is on ([#166](../../../issues/166)). The kill switch lets exactly these through and nothing else.

- **Domains** work for devices that use the router as their DNS server; a browser with its own encrypted DNS goes through the VPN as before. An exception goes by the address behind the name: other sites on the same address, which is common with large hosters, then go out directly as well.
- What a site loads from other domains still goes through the VPN. Put those on the list too if the site does not like that.
- IPv6 is refused for exceptions, so that the device takes IPv4 at once.
- Names: a domain on the list is asked at the VPN's DNS server while the VPN is up, and at the uplink's while it is not. A device on the list always asks the uplink's DNS server, as it would without the VPN; names inside your own network and ad blocking do not work on it then.

Shell: `travelwrt-split`. Behind it: a table `inet travelwrt_split` that marks the packets, routing table 210, and `dnsmasq-full`, which puts the addresses of the domains into a set.

#### The network of the uplink

The network the router itself is in (the hotel's, a phone's, or your home network when you test at home) is a special case: mwan3 sends traffic to a network the router is directly connected to past its rules, so without more a device with the VPN on went there directly, and with the kill switch on it did not get there at all, even when that network is the one behind the VPN (at home, with the VPN to home). That network goes **through the VPN** like everything else while the VPN is wanted: a rule (`ip rule` priority 801, before mwan3's) sends what the router's own networks send there to routing table 211, which holds only the tunnel. With the tunnel down that table is empty and the kill switch decides as before. While the kill switch is open for the [hotel login](08-slide-switch.md#kill-switch-and-hotel-login) the rule is gone, so the login page in that network is reached directly. With the kill switch switched off the rule applies only while the tunnel answers (a handshake within the last 3 minutes): before that, a login page in that network is reached directly, as without the VPN. The rule follows the uplink: a new network, a new rule, within 3 seconds. An uplink network that covers one of the router's own networks (a hotel network `10.0.0.0/8` around the tunnel's address, a `192.168.0.0/16` around the LAN) gets no rule: it would catch them too.

**Access the uplink's network directly** (switch under **VPN exceptions**, off by default): devices reach that network directly, past the VPN, and the kill switch lets exactly that network through, e.g. for a printer or a TV in a holiday flat. Shell: `travelwrt-split uplink direct` (`vpn` for the default), `travelwrt.switch.uplink_net`. IPv4 only; IPv6 to that network goes through the VPN or the kill switch as before. **TravelWrt ➔ Network map** shows which applies.

### WireGuard server

> **Where:** **TravelWrt ➔ More functions ➔ WireGuard server** · **Default:** off · **Undo:** switch it off there · **Issue:** [#168](../../../issues/168)

Reach the router and its network from outside ([#168](../../../issues/168)). Enter the name or address under which the internet connection can be reached, turn its switch on, press **Save & Apply**, then add a device and scan the QR code with the WireGuard app. The code is shown once: the router does not store the private key in it.

The internet connection has to let the packets in: a public IPv4 address, or a port forward (UDP, 51820 by default) in the router in front of this one. At home that address usually changes: see [Dynamic DNS](#dynamic-dns). In hotels, trains and on mobile networks that is usually not possible. The server is independent of the VPN of the slide switch; with that VPN on, devices that send everything through the router go on through it, and the kill switch holds for them.

### Dynamic DNS

> **Where:** **TravelWrt ➔ More functions ➔ Dynamic DNS** · **Default:** off, the package is not in the image · **Undo:** switch it off there · **Issue:** [#206](../../../issues/206)

A name that follows the router's address from outside when it changes, so that the devices of the [WireGuard server](#wireguard-server) find home ([#206](../../../issues/206)). It uses OpenWrt's `ddns-scripts`, which is not in the image: `apk update && apk add ddns-scripts` (about 90 KB; the certificates for https, `ca-bundle`, are in the image). You need an account with a provider.

- **Provider:** one of the about 70 that `ddns-scripts` knows (duckdns.org, dynv6.com, desec.io, ...), always over https; or an update URL of your own with `[IP]` in it, and maybe `[DOMAIN]`, `[USERNAME]`, `[PASSWORD]`, used as written (http only if you write http). Only the characters of a URL are taken: `ddns-scripts` puts it into a shell command.
- **Name, user name, password or token** as the provider gives them. The password is stored in `/etc/config/ddns` and never shown again; leave the field empty to keep it for the same provider. Put a token into the password field and `[PASSWORD]` into an own URL, not the token itself: the URL is shown on the page.
- The address is the one the internet sees (`ip_source web`), so it also works behind a router in front of this one. `ddns-scripts` checks it every 10 minutes and tells the provider when it changed.
- The card shows the address of the name in the DNS (or the one last sent, while the name does not resolve yet), when it was last told, and the last error since then.
- The WireGuard server takes the name as its address from outside when it had none, an IPv4 address, or the name before. A name set by hand stays. Devices already set up keep the address in their configuration.

Only the section `travelwrt` in `/etc/config/ddns` is touched; other services there stay as they are, and LuCI's `luci-app-ddns` (Lua) is not needed. Shell: `travelwrt-ddns status`, `printf %s TOKEN | travelwrt-ddns set duckdns.org myhome.duckdns.org ""` (the password on stdin, not where `ps` shows it), `travelwrt-ddns off`.

Tested on a Mango 2 with an update URL of a test server in the LAN: the update arrived with the name, the user name and the router's public address; off stops the updater.

### Address range and WAN port

> **Where:** **TravelWrt ➔ More functions ➔ Address range** · **Default:** `192.168.8.1`, WAN port for the internet · **Undo:** set the range back there · **Issue:** [#165](../../../issues/165), [#169](../../../issues/169)

When the network the router connects to uses the router's own range (192.168.8.x), it is connected and still nothing works. The start page says so and leads here, where a free range is suggested ([#169](../../../issues/169)). **Save & Apply** applies the new address ([#235](../../../issues/235)). LuCI then asks: with *Apply checked* log in at the new address within 90 seconds, otherwise the old one comes back; with *Apply unchecked* the new address stays in any case. Moving the guest Wi-Fi to a free range and the WAN port are saved and applied the same way. After the change all devices get new addresses (DHCP restarts, the Wi-Fi reconnects; `/etc/init.d/travelwrt-apply` does this also after a change under **Network ➔ Interfaces** and after a rollback), and the pages are at the new address.

**Use as an additional LAN port** makes the WAN port a LAN port, for when the internet comes over Wi-Fi or a phone ([#165](../../../issues/165)). Plug only your own devices into it then: a hotel's cable in it would join the two networks. The page asks before it saves this. It is applied with LuCI's rollback: if the browser loses the router (because it came over that socket), the socket goes back by itself after 90 seconds.

### Address of my Wi-Fi

> **Where:** **TravelWrt ➔ My Wi-Fi ➔ Address of my Wi-Fi** · **Default:** off (the factory address) · **Undo:** **Back to the factory address** · **Issue:** [#202](../../../issues/202)

Every Wi-Fi sends its address (BSSID). A travel router that keeps the factory address can be recognised by anyone who logs Wi-Fi networks, from hotel to hotel. **Use random addresses** gives each access point of the own and the guest Wi-Fi a random, locally administered address. It is made once and kept over restarts until **Make new addresses**; devices that know the Wi-Fi connect as before (they go by name and password). A guest Wi-Fi set up later gets one too; an address set by hand in `/etc/config/wireless` is left alone. The Wi-Fi restarts for each change. The Wi-Fi uplink has a setting of its own: [Per Wi-Fi network](#per-wi-fi-network-more). On the command line: `travelwrt-wifi status`, `travelwrt-wifi bssid on|new|off`.

### USB port

> **Where:** **TravelWrt ➔ More functions ➔ USB port** (only on routers with a USB 3 port) · **Default:** USB 3 · **Undo:** **Allow USB 3 again** · **Issue:** [openwrt-mango2 #8](https://github.com/AIMutant/openwrt-mango2/issues/8)

USB 3 sends broadband noise around 2.4 GHz, and on the Mango 2 the port sits next to the antennas: a busy USB 3 stick or disk can make the Wi-Fi uplink on 2.4 GHz slow. Measured with one NVMe drive and a strong signal (-43 dBm) there was no difference: 100 to 104 Mbit/s with the drive idle and while it was read at 55 to 92 MB/s, at the same noise floor. Not measured: a weak signal and other cables; there, try the switch if 2.4 GHz gets slow with a USB 3 device plugged in. **USB 2.0 only** disables the ports of the USB 3 root hub in sysfs, so a device comes up over the USB 2.0 wires: quiet, and slower (about 35 MB/s). Tethering by USB is not affected, phones use USB 2.0 anyway. A USB 3 disk that is mounted has to be unmounted first (**System ➔ Mount Points**); at boot the setting comes before the disks are mounted, and is skipped when one is mounted already (extroot). The setting holds over restarts (`/etc/init.d/travelwrt-usb`). Back to USB 3, a device that is plugged in has to be plugged in anew. On the command line: `travelwrt-usb status`, `travelwrt-usb speed usb2|usb3`.

## USB storage

*Where: TravelWrt ➔ USB storage · Default: not installed, everything off · Undo: switch off, or `apk del travelwrt-storage`* ([#299](../../../issues/299))

```sh
apk update && apk add travelwrt-storage
```

The images have the drivers for USB drives. On other routers add them too: `apk add kmod-usb-storage kmod-usb-storage-uas block-mount kmod-fs-ext4 kmod-fs-vfat kmod-fs-exfat kmod-nls-utf8 kmod-nls-cp437 kmod-nls-iso8859-1` (the installer does it).

![USB storage](images/screens/storage.png)

A stick or disk at the router, to keep photos and videos on the road. ext4, FAT and exFAT; NTFS is not supported. Set a password of its own first (user `travel`), then switch on what you need:

- **Network share (SMB)**: `smb://192.168.8.1/travel` on iPhone (*Files* ➔ *Connect to Server*), Android file apps and macOS, `\\192.168.8.1\travel` on Windows.
- **Upload in the browser**: `http://192.168.8.1:5000` or the QR code. Pick files and upload them, without an app. Existing files cannot be deleted or replaced there.

Both are reachable from your own network only, not from the guest Wi-Fi, the uplink or WAN. Only the drive is shared. Press **Remove safely** before you pull it out.

Limits:

- The drive is not encrypted, and it should not be the only copy.
- The upload page uses HTTP: what protects it on the way is your Wi-Fi password.
- An upload that breaks off (Wi-Fi lost) leaves no half file below 20 MB. A larger one, a video for example, leaves the part that arrived; the upload page does not replace it, so delete it over the network share or on a computer and upload it again.
- A power cut can damage exFAT and FAT, and can leave a half-written file.
- Some disks need more power than the port or the power supply delivers.
- *Not yet verified on hardware:* speed, memory use and the file apps of the different systems.

## Diagnose

> **Where:** **TravelWrt ➔ Diagnose**, start page without internet · **Default:** – (changes nothing) · **Issue:** [#170](../../../issues/170)

**TravelWrt ➔ Diagnose** ([#170](../../../issues/170)), also linked on the start page when there is no internet: checks the connection, the address range, DNS, login page, internet, clock, VPN and kill switch and names the first problem in one sentence. It changes nothing. The report to copy holds no names, addresses or keys. Shell: `travelwrt-diagnose`.

![Diagnose page after Check now](images/screens/diagnose.png)

## Per Wi-Fi network: More…

MAC address, access point and simple login per saved Wi-Fi network: [19. Per Wi-Fi network](19-internet.md#per-wi-fi-network-more).

## Encrypted DNS

> **Where:** **Services ➔ HTTPS DNS Proxy** · **Default:** off · **Undo:** **System ➔ Startup ➔ https-dns-proxy ➔ Disable** · **Issue:** [#85](../../../issues/85)

`https-dns-proxy` is installed but **switched off**: the router uses the DNS servers of the network it is connected to. Behind a captive portal (hotel, train, airport) that is the only DNS that works before the login. Encrypted DNS goes over HTTPS, which the portal blocks until then, so with it on nothing resolves, not even the login page ([#85](../../../issues/85)). With the VPN on, DNS goes through the tunnel anyway when the VPN configuration names a DNS server.

To use it at home or on networks without a login page: **System ➔ Startup ➔ https-dns-proxy ➔ Enable** and **Start**, then pick providers under **Services ➔ HTTPS DNS Proxy**. While it runs, it replaces the network's DNS and also catches your devices' own DNS. Stop it before you join a network with a login page. An update switches it off once, on routers where it ran before this change.

## Ad blocking

> **Where:** `travelwrt-adblock on`, lists under **Services ➔ AdBlock-Fast** · **Default:** off · **Undo:** `travelwrt-adblock off` · **Issue:** [#36](../../../issues/36)

`adblock-fast` is installed but **off**. It downloads block lists once, hands them to dnsmasq and exits, so nothing keeps running. Turn it on when you have an uplink:

```sh
# travelwrt-adblock on
# travelwrt-adblock status
# travelwrt-adblock off
```

The first boot selects only two small lists (AdAway hosts, Yoyo.org hosts), and sets `force_dns` to 0. Without that, adblock-fast redirects DNS on ports 53 and 853 to the router, which can get in the way of hotel DNS and captive portals. More lists, including large ones, are under **Services ➔ AdBlock-Fast**; every list adds RAM use in dnsmasq, and the board has 128 MB. `travelwrt-adblock status` shows the available memory, check it after enabling a list.

Not verified on hardware: the download and blocking itself, memory use with the lists, and the interplay with Travelmate and the captive portal login. Report results in a [hardware test report](../../../issues/new?template=hardware_test.yml). If a page behind a hotel login does not load, run `travelwrt-adblock off` first.

## The slide switch and the hotel login

The slide switch can also turn the guest Wi-Fi, the own Wi-Fi, the Wi-Fi uplink or the LEDs on and off, and the kill switch can open by itself at a login page: [Slide switch](08-slide-switch.md#other-functions-of-the-switch).
