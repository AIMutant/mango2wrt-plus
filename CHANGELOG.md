# Changelog

What changed in each release of TravelWrt (called Mango2 Wrt+, repository *mango2wrt-plus*, until rc4), newest first, and what is verified on real hardware. Release candidates (`-rcN`) are test builds for the release named before the suffix. Images: [releases of openwrt-mango2](https://github.com/AIMutant/openwrt-mango2/releases); up to rc5 they were in the releases here.

## Verified on hardware

On a real GL-MG1300 (from the first release candidates on, flashed from GL's firmware and updated):

- [x] Image builds against OpenWrt 25.12.7 in GitHub Actions; every release is signed with `usign` and the signature is checked before flashing
- [x] Boot: both radios up, Wi-Fi MACs from the factory data, USB power on, `mg1300-selftest` passes
- [x] Slide switch, reset button, blue and white LEDs, U-Boot web recovery page ([#6](../../issues/6)); the switch turns a real WireGuard tunnel on and off ([#7](../../issues/7))
- [x] Uplink on the WAN port: DHCP, DNS, NTP time, HTTPS; Wi-Fi uplink with Travelmate, switching between saved networks
- [x] Wi-Fi throughput: the same as GL's firmware on 2.4 GHz (about 200 Mbit/s), clearly faster on 5 GHz (about 675 against 350 to 510 Mbit/s, [#9](../../issues/9))
- [x] USB: an NVMe drive with 116 MB/s read and 66 MB/s write, no resets under load; power draw measured ([#8](../../issues/8))
- [x] Full `wpad` for 802.11v, 25 dBm TX power as an opt-in patch, TX power levels checked with `iw`
- [x] Online upgrade from GitHub, radios named `radio_2g`/`radio_5g`, failover daemon (mwan3) running (rc4)
- [x] Scan of both bands at the first try (4 s), switching between saved uplinks, a 5 GHz uplink, VPN on and off without the slide switch (rc12 with the fixes of rc13)
- [x] Login page of a real captive portal opens behind the router (rc12, [#85](../../issues/85)); DNS after a reboot and with the tunnel up and down ([#136](../../issues/136))
- [x] Config migration, capture page, themes, start page, VPN setup, kill switch: logic covered by tests with stand-ins
- [x] Online upgrade with *Keep Settings* from v25.12.6-mg1300.2-rc23 to v25.12.7-mg1300.1-rc1: settings kept, LuCI pages right without clearing the browser cache ([#173](../../issues/173)), `mg1300-selftest` without a warning
- [x] `apk upgrade` from rc2 to rc3 on the router: all six packages updated in place, settings kept, `mg1300-selftest` without a warning
- [x] Memory: about 50 MB available with zram swap ([#198](../../issues/198), [#200](../../issues/200)); traffic per device within 2 % of what was sent ([#201](../../issues/201)); LEDs by state with real state detection ([#172](../../issues/172))
- [x] Under load: about 90 Mbit/s over a 2.4 GHz uplink with and without WireGuard, 52 MB of RAM available, radio chip at most 52 °C ([load, memory and temperature](docs/04-test.md#48-load-memory-and-temperature))

Still to test on hardware: the [field test #80](../../issues/80) (captive portals with the VPN and the kill switch on, failover, update with *Keep Settings*, the functions new since rc16) and a second Wi-Fi network with the same name ([#174](../../issues/174)).

## v25.12.7-mg1300.6

Verified on a Mango 2 with the release candidates: *My Wi-Fi* saved and applied; *Save*, *Reset*, *Save & Apply* and LuCI's rollback; the WireGuard VPN; a restart with the settings kept, reachable over Wi-Fi again after 66 s; no effect of a busy USB 3 drive on 2.4 GHz at a strong signal ([openwrt-mango2 #8](https://github.com/AIMutant/openwrt-mango2/issues/8)).

### Fixed

- **My Wi-Fi, address range, WAN port: saving works again** ([#294](../../issues/294)). *Save & Apply* changed nothing with the rpcd of OpenWrt 25.12.7, and nothing showed under *Unsaved Changes*.
- **First Wi-Fi after a flash**: setting the admin password on *My Wi-Fi* no longer ends it before the Wi-Fi of your own is applied. Without a cable the router was unreachable after the next restart.
- *Same name on 2.4 and 5 GHz* is ticked after a flash.

### Changed

- **One way of saving, as in OpenWrt** ([#295](../../issues/295)): *My Wi-Fi*, *Guest Wi-Fi*, *More functions*, *Devices*, *Wi-Fi uplink* and *Switch & kill switch* have the bar *Save & Apply*, *Save*, *Reset* at the bottom, and no card has a *Save* of its own. *Save* checks all changed fields first; what is saved shows on the page, waits under *Unsaved Changes* and is applied with LuCI's rollback. Switches on *More functions* are fields of the form. At once, as before: turning the guest Wi-Fi, the VPN or a device's internet on or off, connecting, the profiles of *Tunnels*, the admin password.
- **Clearer texts:** the descriptions, notes and error messages of all pages are reworded in full, plain sentences; the *WAN socket* is now called *WAN port*.

### Breaking changes

- The first Wi-Fi after a fresh flash is called **`TravelWrt-XXXX`** instead of `Mango2-XXXX` ([#301](../../issues/301)); the password stays `TravelWrt`. A router that is updated with its settings kept keeps the name it has.

## v25.12.7-mg1300.5

### New

- **Tunnels**: one page for every tunnel, **TravelWrt ➔ Tunnels** (easy and advanced menu), with the active tunnel above and a tab per type. Several named profiles per type; one tunnel to the internet is active at a time; the start page and the dashboard list the profiles with on/off and a link to their tab; the slide switch turns a chosen profile on. It replaces the page *VPN*: its addresses open the matching tab, and an existing WireGuard setup is the profile `wg0`. [23. Tunnels](docs/23-tunnels.md)
- **OpenVPN, OpenConnect, IKEv2, ZeroTier** (optional packages `travelwrt-openvpn`, `travelwrt-openconnect`, `travelwrt-ikev2`, `travelwrt-zerotier`, not in the image): slide switch, kill switch and the tunnel's DNS work as with WireGuard (ZeroTier: a network to join, without switch and kill switch).
- **Tor for all devices** (optional package `travelwrt-tor`, not in the image): TCP and DNS of the devices go through Tor, everything else is blocked, also when Tor is not connected. The tab **Tor** lists capabilities and limits, shows the exit, and keeps profiles with their own exit countries; the slide switch can turn on Tor or VPN with Tor; with the VPN on, Tor only leaves through the tunnel. Slow: 0.7 to 3.5 Mbit/s on the Mango 2. [22. Tor](docs/22-tor.md)
- Tunnels: the page names the optional packages that are not installed and links to **System ➔ Software** with the search `travelwrt`. ([#289](../../issues/289))
- Tor: the exit's country is shown also without a restriction of countries.
- Start page: shown without waiting for the check of the address ranges.
- The first Wi-Fi after a flash (`Mango2-XXXX`) has the password **`TravelWrt`** instead of `mango2setup`. A router updated with its settings kept and still on `mango2setup` is treated as before. ([#286](../../issues/286))
- Releases: the notes of a final release list the features, the breaking changes and every pull request; old release candidates are removed after a final release.
- From openwrt-mango2 v25.12.7-mango2.2 on the images keep the kernel's messages of a crash over the restart ([crash log](https://github.com/AIMutant/openwrt-mango2#crash-log)); tested on a Mango 2.

### Breaking changes

- The page **VPN** and the page **VPN switch** are replaced by **TravelWrt ➔ Tunnels**; their addresses open the matching tab.
- `mg1300.switch.interface` now names the active tunnel and changes when another profile is turned on; what the slide switch turns on is `mg1300.switch.profile`.
- The first Wi-Fi after a fresh flash has the password `TravelWrt` instead of `mango2setup` (images built with these packages or later).

## v25.12.7-mg1300.4

### Fixed

- After a restart (also after an update or a flash) the router sometimes gave out no IP addresses; devices showed an "IP configuration failure". Telling dnsmasq to reread its servers also ended its own start script before the address range was saved.
- Installer, log messages and the descriptions of the access rights name the menu as it is now (*TravelWrt*, not *Travel*, *VPN switch* or *Setup*).
- Docs checked against the current state: what `apk del` really removes, the failover order in the package overview, the ideas from GL's firmware that are in by now, build and test details, links to closed issues.

### Breaking changes

- None known.

## v25.12.7-mg1300.3

### Changed

- **Package names without "mango2":** TravelWrt runs on any router with OpenWrt 25.12, so its packages are named after it: `mango2-travel` is now `travelwrt`, `luci-app-mango2` is `luci-app-travelwrt`, `mango2-sniffer` is `travelwrt-sniffer`, `luci-app-mango2-sniffer` is `luci-app-travelwrt-sniffer`, and `mango2-plus`, which stays for the GL-MG1300 only, is `travelwrt-mango2`. `luci-theme-controlroom` keeps its name. The old names remain for this series as empty packages that depend on the new ones, so `apk upgrade` moves a router over; commands (`mg1300-*`), settings, services switched off by hand and files on the router stay as they are. To remove an old name, install the new one first ([how](docs/18-packages-in-detail.md#earlier-package-names)); the installer does it by itself. If you changed `/etc/config/mg1300`, apk puts the package's default next to it as `mg1300.apk-new`, which can be deleted.

### Breaking changes

- The packages have new names (see above). `apk upgrade` moves a router over by itself; your own scripts that name the old packages need the new names.

## v25.12.7-mg1300.2

The pages open about three times as fast on the router's slow CPU ([#263](../../issues/263)), and the docs are reviewed page by page. Comes with `apk upgrade`; no new image needed.

- **Pages read inside rpcd:** what the pages show when they open (VPN, Wi-Fi uplink, devices, network map) comes from a ucode plugin of rpcd (`/usr/share/rpcd/ucode/mg1300`, ubus object `mg1300-state`), the way LuCI reads its own data, instead of shell scripts that started a program for every value. Measured on the router: the uplink status 0.04 s instead of 2.5 s, the network map 0.08 s instead of 1.4 s, the device list 0.07 s instead of 0.6 s. The pages: network map 0.8 s instead of 3.5 s, Wi-Fi uplink 0.9 s instead of 3.5 s, devices 1.2 s instead of 2.6 s. The shell commands (`mg1300-uplink status`, `mg1300-clients list`, `mg1300-path status`) stay and give the same answers. `mg1300-selftest` checks that the plugin answers.
- **The other calls of a page run side by side:** LuCI put all calls of a page into one request, which the router answered one after the other; the calls of the TravelWrt pages now go out on their own.
- **Less work in the background:** the switch daemon (`mg1300-switch`) ran ten scripts every 3 s, about 100 programs a second, even with nothing to do. Now it looks every 3 s only at what it depends on, without starting a program, and works at once when the slide switch moves, an interface or a setting changes, or the hotel login is open; otherwise every 15 s with the VPN on and every 60 s with it off. The router idles at about half the CPU load.
- **Faster shell commands:** JSON strings, addresses and the Wi-Fi sections without extra programs, the status of an interface straight from netifd; `mg1300-uplink status` reads the settings in one pass (2.5 s down to 0.45 s).
- **Docs reviewed page by page** for the final release ([#265](../../pull/265)): no notes left from the release candidates, "not verified on hardware" only where it still is (USB tethering among them), the same title scheme and *Where · Default · Undo* card on every page, the online upgrade and TX power pages rewritten, and a table of the project's names in the [docs index](docs/README.md#names).
- Tests: a flaky step of `tests/uplink.sh` fixed (a reconnect in the background wrote the test's database while the next step read it).

### Breaking changes

- None known.

## v25.12.7-mg1300.1

The final release of the series: the same packages as `v25.12.7-mg1300.1-rc8`, whose changes follow.

### Breaking changes

Against the release candidates before rc6:

- The images come from openwrt-mango2 (`mango2-travelwrt.bin`), and the online upgrade looks there (see rc6 in CHANGELOG.md).
- The project is called TravelWrt; package names, commands and files stayed as they were.

## v25.12.7-mg1300.1-rc8

### Changed

- **The menu Travel is called TravelWrt**, in the easy and in the advanced view and in every page and doc that names it (*TravelWrt ➔ Devices*). The addresses stay (`admin/travel/…`): bookmarks keep working.
- **Advanced view: TravelWrt in groups.** The dropdown has the same groups as in the easy view (Internet, My network, VPN, System) instead of a plain list. Its last entry, **Move TravelWrt to the end**, puts it behind LuCI's menus, and back to the front; kept in the browser. [16. The menu TravelWrt](docs/16-control-room-theme.md#the-menu-travelwrt)

## v25.12.7-mg1300.1-rc7

### New

- **Travel ➔ Network map**: the way of the traffic as a chain, devices ➔ router ➔ uplink (kind, network name, address, gateway, DNS) ➔ VPN (state, handshake, tunnel address, server, DNS, internal domains, kill switch) ➔ internet, and every connected device with its way out (through the VPN, exception, blocked). Only what the router knows anyway; on a phone one column. On buttons only: the public address through the VPN or of the uplink (asked at `https://api.ipify.org`, or `mg1300.defaults.ipcheck_url`) and a trace route through the VPN or directly, at most 12 hops, each hop named (VPN server, gateway of the uplink, network behind the VPN, …). Shell: `mg1300-path`. [17. Network map](docs/17-more-functions.md#network-map)

### Changed

- **The network the router is in goes through the VPN.** With the VPN on, a device that opened an address in the uplink's own network (the hotel's, or the home network while testing at home with the VPN to home) went there directly, past the VPN, because mwan3 leaves connected networks alone; with the kill switch on it did not get there at all. Now that network goes through the tunnel like everything else (routing table 211, rule priority 801), except while the kill switch is open for the hotel login (and, with the kill switch off, while the tunnel does not answer yet); an uplink network that covers one of the router's own networks is left out. New switch **Reach the uplink's network directly** under **Travel ➔ More functions ➔ VPN exceptions** (off by default; `mg1300-split uplink direct`) for a printer or TV in that network: past the VPN, and the kill switch lets it through. [The network of the uplink](docs/17-more-functions.md#the-network-of-the-uplink)

## v25.12.7-mg1300.1-rc6

The first release without images of its own: they come with openwrt-mango2 from `v25.12.7-mango2.1-rc2` on.

### Breaking changes

- **The images moved to openwrt-mango2.** Every release of [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2/releases) carries `mango2-openwrt.bin` (plain OpenWrt) and `mango2-travelwrt.bin` (with TravelWrt), with `sha256sums` and `sha256sums.sig`: four files, short names, signed with openwrt-mango2's key [`mango2.pub`](rootfs/etc/gl-upgrade.d/mango2.pub). Releases here have no files any more, only their notes; the packages are on the feed as before.
- **Online upgrade:** `mango2-plus` points it to the releases of openwrt-mango2, file `mango2-travelwrt.bin`, and trusts its key instead of `mg1300.pub` (removed). A router with an image up to rc5 gets all of it with `apk upgrade` (`uci-defaults/49-mg1300-image-source`): a `/etc/gl-upgrade.conf` changed by hand is moved to the new source, and its image version `vX.Y.Z-mg1300.N-rcM` becomes `vX.Y.Z-mango2.0-rcM`, older than every image of openwrt-mango2, so the online upgrade offers the next one. The start page shows that version until the new image is flashed.
- **Not in the releases any more:** the image with the version in its name, its manifest, `build-info-<tag>.tar.gz`, the initramfs kernel, ImageBuilder and SDK. The build artifacts of openwrt-mango2 have them for 90 days.
- **Building:** `build.sh` makes only the packages, with OpenWrt's SDK; `MANGO2_RELEASE` is gone. The image: `mango2/travelwrt.sh` in openwrt-mango2. The Gitea workflow of the original project (it built an image) is removed.

### Changes

- The start page announces images of openwrt-mango2 (their releases are no releases of the packages).

## v25.12.7-mg1300.1-rc5

The first release as TravelWrt.

- **New name: TravelWrt.** The repository is now [AIMutant/travelwrt](https://github.com/AIMutant/travelwrt); the old addresses of the repository forward to it. The package feed moves to `https://aimutant.github.io/travelwrt/`; the old feed address keeps working for routers installed before, and this release points them to the new one, also where the installer wrote the list (`uci-defaults/05-mg1300-feed-address` in `mango2-travel`). Package names, commands and files on the router stay as they are.
- **Parts of this router:** the slide switch, LEDs and a USB 3 port are found once after the install and can be switched on and off under *More functions ➔ Router*; pages show only what is in use, and a part not found links to a hardware support request.

## v25.12.7-mg1300.1-rc4

The setup in one place, and a cleaner look.

- **Menu:** *Basics* is gone. Wi-Fi name, password, WPA3 and country are on **Travel ➔ My network ➔ My Wi-Fi**, with the random address of the Wi-Fi; the admin password and the time zone are the card **Router** on *More functions*. The old address opens *My Wi-Fi*. After a flash, *My Wi-Fi* also asks for the admin password, so both are set in one step and a Wi-Fi of your own never runs without one.
- **Switches** have one width everywhere and stand in one column; on a phone, tables become cards without a dark gap.
- **Docs:** a new README (introduction, installation, what you get), the docs index by task, and this changelog.

## v25.12.7-mg1300.1-rc3

A new look and safer changes.

- **Switches** for everything that is on or off ([#228](../../issues/228)); one main button per card ([#231](../../issues/231)); disabled buttons look disabled ([#230](../../issues/230)).
- **Start page** in a grid with icons; a **device panel** with all details; a view for phones with a menu button; short help on every page ([#233](../../issues/233)).
- **One VPN page** with the tabs Status, Configuration and Slide switch; the *Travel* menu in groups ([#232](../../issues/232)).
- **Save, then Save & Apply** with LuCI's rollback for the address range, the WAN socket and the Wi-Fi settings ([#235](../../issues/235)).
- Footer as in OpenWrt, update hint on the router tile ([#234](../../issues/234)); a note that *switch to a better network* scans every minute ([#238](../../issues/238)).

## v25.12.7-mg1300.1-rc2

- **LEDs by state:** a steady "VPN starting" when the server stops answering ([#225](../../issues/225)).
- Docs consistent with the repository split and OpenWrt 25.12.7; why OpenVPN is not built in; a new banner.

## v25.12.7-mg1300.1-rc1 and earlier

### New since rc16 (rc17 to rc23 and v25.12.7-mg1300.1-rc1)

- **Base:** OpenWrt 25.12.7 ([#219](../../issues/219)); built on the releases of openwrt-mango2, with this image's functions as apk packages on a feed of their own (`apk upgrade`)
- **Menu:** all pages in one dropdown *Travel*, Start first; easy view Travel, Dashboard, Advanced view ([#183](../../issues/183))
- **Devices:** internet times per device ([#208](../../issues/208)), traffic per device ([#201](../../issues/201))
- **Wi-Fi:** interfaces named after their band (`2g-ap0`, `2g-sta0`, [#193](../../issues/193)), random address (BSSID) of the own Wi-Fi ([#202](../../issues/202)), the slide switch can turn the own Wi-Fi on and off ([#203](../../issues/203))
- **More:** dynamic DNS for the WireGuard server ([#206](../../issues/206)), USB port at USB 2.0 against noise on 2.4 GHz, more free memory with zram ([#198](../../issues/198), [#200](../../issues/200)), `usbmuxd` only while an Apple device is plugged in
- **Docs:** every change to OpenWrt ([0](docs/00-changes-from-openwrt.md)), every page explained ([20](docs/20-screens.md)), Tailscale, ksmbd, why OpenVPN is not built in ([7](docs/07-packages.md)), GL.iNet's firmware ([21](docs/21-stock-firmware-analysis.md))

### New in rc16 ([all of it](docs/17-more-functions.md), off until you switch it on)

- Devices page: who is really connected, own names, block the internet ([#160](../../issues/160))
- guest Wi-Fi with QR code ([#162](../../issues/162)), schedule for Wi-Fi, LEDs and restart ([#164](../../issues/164)), LEDs by state ([#172](../../issues/172))
- VPN exceptions by device or domain ([#166](../../issues/166)), WireGuard server with QR code ([#168](../../issues/168))
- per Wi-Fi network: MAC address ([#158](../../issues/158)), one access point ([#163](../../issues/163)), simple login pages confirmed by the router ([#167](../../issues/167))
- the slide switch can also control the guest Wi-Fi, the own Wi-Fi ([#203](../../issues/203)), the Wi-Fi uplink or the LEDs ([#161](../../issues/161)); the kill switch can open by itself at a login page ([#159](../../issues/159))
- WAN socket as a second LAN socket ([#165](../../issues/165)), warning about an address conflict with the uplink ([#169](../../issues/169)), diagnose page ([#170](../../issues/170))
- fixed: while the VPN is wanted but not up, the devices' DNS questions no longer reach the uplink ([#132](../../issues/132))

### New in rc15

- **Wi-Fi uplink:** a switch hides the networks that need a password in the scan list ([#156](../../issues/156)).

### Found in testing on the road and fixed in rc14

- **Wi-Fi scan:** one network in range with an umlaut, an emoji or a quote in its name left the whole list empty ([#154](../../issues/154)).

### Found in testing on hardware and fixed in rc13

- **Wi-Fi uplink:** every saved network has a **Connect** button; moving, switching off or forgetting a network now takes effect while another one is connected ([#151](../../issues/151)). Hidden networks ask for the BSSID, without it Travelmate never found them.
- **Hotel login with the tunnel up:** names are asked only at the network's own DNS, no longer at the tunnel's, which may not answer before the login ([#153](../../issues/153)).

### New in rc12

- **Start page:** every tile leads to the page behind it, with more details, and claims only what the router knows ([#146](../../issues/146), [#147](../../issues/147)).
- **VPN:** on and off without the slide switch ([#127](../../issues/127)); the same live state on all VPN pages ([#149](../../issues/149)).
- **Wi-Fi uplink:** details of the connection ([#131](../../issues/131)), the scan shows both bands on the first try ([#144](../../issues/144)), 5 GHz networks are always listed, and the login page opens also when its name does not resolve ([#148](../../issues/148)).
- **Updates:** links to the release notes, the backup and flashing by hand ([#128](../../issues/128)); links to the advanced pages everywhere ([#129](../../issues/129)).

### Found in testing on a train and fixed in rc11 ([#140](../../issues/140))

- **Slide switch:** off now also stops a tunnel that is still being set up (VPN server name not resolvable without an uplink); before, it kept retrying.
- **Wi-Fi uplink:** a radio that could not scan is named instead of its band silently missing; an empty list names the networks it hides because they are only on 5 GHz.

### Found in code reviews and fixed in rc10 ([#136](../../issues/136), [#137](../../issues/137))

- **Security:** Wi-Fi names, USB file names and release names were inserted into pages as HTML; they are now always text.
- **DNS:** the router's own lookups follow the tunnel's DNS too; the hotel login and the VPN server's name use the uplink's DNS; internal domains are only asked while the tunnel is up; another local resolver survives the upgrade.
- **Kill switch, setup assistant, start page, capture, GL import:** no gap during a VPN import, Wi-Fi security and time zones kept, the hotel login countdown ticks, no capture into the flash, no merged tunnels or lost leases.

### Found in testing on hardware and fixed since rc6

- **Captive portals:** login pages did not open, because encrypted DNS blocked every lookup before the login, and Travelmate kept reconnecting ([#85](../../issues/85)).
- **Kill switch and VPN setup:** the kill switch blocked without a VPN set up ([#84](../../issues/84)); fixes from a code review of the VPN setup ([#83](../../issues/83)).
- **Online upgrade:** it found no release once the release list grew over 128 KB ([#109](../../issues/109)).
- **Status with the tunnel up:** Travelmate's check failed, and the start page said "no internet" ([#111](../../issues/111)).
- **VPN DNS:** only the tunnel's DNS while it is up ([#104](../../issues/104)); internal domains of a home or office VPN resolve ([#116](../../issues/116)).
- **Theme:** readable menus and buttons ([#90](../../issues/90), [#113](../../issues/113)).
- **Wi-Fi uplink:** the page says why a saved network does not connect (weak signal, other band), the weakest signal is adjustable, and look-alike network names are marked ([#124](../../issues/124)).
