# 16. Control Room theme

> **Where:** **System ➔ System ➔ Language and Style** · **Default:** on (ControlRoom, follows the browser) · **Undo:** choose another theme there · **Issue:** [#29](../../../issues/29), [#72](../../../issues/72)

The default web interface theme of this image: a calm "control room" look on top of LuCI's Bootstrap theme. It changes colours, type and shapes only; every LuCI page works as before. Design rules: [#29](../../../issues/29).

> The pictures on this page are taken from the real pages with made-up data, not on a router ([how](12-building-ci-tests.md#screenshots)); only the login is still a mock-up. Every page with numbers and what is behind each point: [20. Every page explained](20-screens.md).

The theme is the package `luci-theme-controlroom` on this repository's [package feed](07-packages.md#the-packages-of-this-image-and-apk-upgrade). It needs only LuCI, so it can be installed on its own, also on a router with [openwrt-mango2](03-flash.md#way-a-the-installer) (the installer offers it, on [other routers](03-flash.md#on-other-travel-routers) with OpenWrt 25.12 too); the easy view with the start page needs `luci-app-travelwrt` as well.

## Variants

Pick one under **System ➔ System ➔ Language and Style**. A router that keeps an older configuration keeps the theme it had.

| Name | Mode |
|---|---|
| ControlRoom | follows the browser or phone (dark or light) |
| ControlRoomDark | dark, amber accent |
| ControlRoomLight | light, for sunlight |
| ControlRoomMono | grey only: state is shown by words, line weight and dashes, not by colour |

| Dark | Light | Mono |
|---|---|---|
| ![Dashboard, dark](images/screens/dashboard.png) | ![Dashboard, light](images/screens/dashboard-light.png) | ![Dashboard, mono](images/screens/dashboard-mono.png) |

What it looks like:
- **Shapes:** square corners, panels with a small cut corner.
- **Type:** monospace, labels and headings in capitals.
- **Status colours:** green for ok, amber for a warning, red for a problem.
- **Messages:** a coloured rail on the left; a problem gets a striped hazard rail, which also works in mono.
- **Buttons** ([#231](../../../issues/231)), one rule for every page of this image:

  | Kind | Look | Use |
  |---|---|---|
  | Main | orange, filled | the one thing a card or form is for, at most one per card (*Save* of a form, *Connect now*, *Scan*) |
  | Other | outline | every other action, also LuCI's *Save* next to *Save & Apply* on OpenWrt's own pages |
  | Danger | red outline | only what deletes or interrupts (*Forget*, *Delete VPN*, *Restart*); asks once |
  | Row menu `⋯` | outline | the rare actions of a row (order, skip, settings, forget) |
  | Disabled | dashed, faint | cannot be pressed now |

  A row of a list that does one thing is itself the button (the scan list of the Wi-Fi uplink). On hover a filled button gets an outline; the text never loses its ground ([#113](../../../issues/113)). The screenshot tool checks the rule: two main buttons in one card make `scripts/screenshots/run.sh` fail.
- **Switches** ([#228](../../../issues/228)), all the same size, for what is on or off and acts at once: the VPN, the guest Wi-Fi, a saved Wi-Fi network, the options of the Wi-Fi uplink and the cards of *More functions*. A card whose settings are needed first (LEDs, a schedule line, WireGuard server, dynamic DNS) opens them when turned on, and their **Save and turn on** turns it on: the switch says "on" only once it is. Off acts at once. Choices of several things and options inside a form with *Save* stay checkboxes (weekdays, *Show password*). A switch is a checkbox with `role="switch"` (`mg1300/toggle.js`): screen readers say "switch, on", Tab and Space work; while the router has not answered it is disabled, on an error it goes back. The theme draws it with CSS only (off in the line colour, on in orange, filled black or white in mono); Bootstrap and other themes keep the checkbox.
- **The bar of OpenWrt's settings pages**, *Save & Apply*, *Save*, *Reset*, at the bottom of pages that are one form: *My Wi-Fi* and *Guest Wi-Fi*. Pages with several cards have a **Save** per card; bringing them to the same bar is part of [#295](../../../issues/295).
- **Save, then *Unsaved Changes*** ([#235](../../../issues/235), [#294](../../../issues/294)), as everywhere in OpenWrt, for settings that can cut the browser off (the router's address range, the WAN socket as LAN socket, the guest Wi-Fi and its range, the Wi-Fi of *My Wi-Fi* and its random addresses) and for *Switch & kill switch*. TravelWrt's pages only have **Save**: the change waits in the LuCI session and shows as *Unsaved Changes* at the top. **Save & Apply** there applies it, *Revert* drops it. It is LuCI's apply with rollback: if the browser cannot reach the router again within 90 seconds, the router takes the change back by itself. For the router's own address LuCI asks first: *Apply checked* (log in at the new address within 90 seconds) or *Apply unchecked* (the new address stays in any case). LuCI applies all changes of the session together. Everything else acts at once (switches, actions) or is saved with **Save** (schedule, LED looks, VPN exceptions, dynamic DNS, uplink options): nothing there can lock you out. These still save past *Unsaved Changes*; which of them follow is in [#295](../../../issues/295). On the shell the `mg1300-*` commands commit at once.
- **Blinking:** one beat, 500 ms on and 500 ms off, never faster. Nothing blinks when the device asks for less motion ([#107](../../../issues/107)).
- **Header:** a thin accent line under it.
- **Footer:** as in OpenWrt: *Powered by LuCI … / openwrt-mango2 v… (based on OpenWrt …)*, each linked; on plain OpenWrt (add-on only) OpenWrt's own line. The release of the add-on packages and the update hint are on the start page ([details](10-online-upgrade.md#update-hint), [#234](../../../issues/234)).

## Easy view and advanced view

The theme starts in the **easy view**, a short menu: **TravelWrt**, a dropdown with the pages that matter on the road in groups ([#232](../../../issues/232)): Start · *Internet*: Wi-Fi uplink, Diagnose · *My network*: Network map, My Wi-Fi, Guest Wi-Fi, Devices · *VPN*: VPN · *System*: More functions, Updates, Capture, **Dashboard** (LuCI's dashboard with the cards of this image) and **Advanced view**, which shows the full LuCI menu; there **Easy view** in the top bar goes back. After the login the router opens *TravelWrt ➔ Start*. Each browser remembers its choice. This changes only the menu; every page stays reachable by its address, and the password protects the router as before ([#72](../../../issues/72), [#183](../../../issues/183)). Other themes always show the full menu.

### The menu TravelWrt

In both views, and with every other theme, all pages of TravelWrt are in **one dropdown, TravelWrt**, the first entry of the menu ([#183](../../../issues/183)); after the login the router opens its first page, *Start*:

| TravelWrt ➔ | What | Package |
|---|---|---|
| Start | tiles for internet, VPN, Wi-Fi with QR code, devices, router, diagnose | `luci-app-travelwrt` |
| *Internet:* Wi-Fi uplink | scan, connect, saved networks | `luci-app-travelwrt` |
| *Internet:* Diagnose | where the internet hangs | `luci-app-travelwrt` |
| *My network:* Network map | the way of the traffic, each device's way out, trace route | `luci-app-travelwrt` |
| *My network:* My Wi-Fi | name, password, WPA3, country, random address | `luci-app-travelwrt` |
| *My network:* Guest Wi-Fi | guest network with QR code | `luci-app-travelwrt` |
| *My network:* Devices | who is connected, names, internet on and off | `luci-app-travelwrt` |
| *VPN:* VPN | three parts: *Status* (switch, hotel login), *Configuration* (the WireGuard configuration), *Slide switch* (function, kill switch; interface and waiting times under *Expert*) | `luci-app-travelwrt` |
| *System:* More functions | admin password and time zone, schedule, LEDs, VPN exceptions, WireGuard server, dynamic DNS, address range, USB port | `luci-app-travelwrt` |
| *System:* Updates | the online upgrade (also under **System ➔ Updates**) | `luci-app-gl-upgrade` |
| *System:* Capture | packet capture | `luci-app-travelwrt-sniffer` |

The group heads are drawn by this theme from the list in `menu-mg1300-easy.js`, in the easy and in the advanced view (`menu-mg1300-advanced.js` draws LuCI's full menu with `menu-bootstrap` and puts the same groups into the dropdown; pages of other packages under `admin/travel` follow under *More*). The paths do not change (`admin/travel/…`), and other themes show the same pages as a plain list in this order (the `order` of `menu.d`).

**Its place in the advanced view:** first by default. The last entry of the dropdown, **Move TravelWrt to the end**, puts it after LuCI's menus (Status, System, Services, Network), and **Move TravelWrt to the front** back. Each browser remembers it (`localStorage`, like the view); the easy view always has it first. The old address of *VPN switch* (`admin/travel/vpn-switch`) opens *Tunnels ➔ Switch & kill switch*. On a phone (narrower than 600 px) the top bar of the easy view is one button **Menu** that opens the whole menu as a list ([#233](../../../issues/233)); the advanced view keeps LuCI's menu.

LuCI's own pages stay where they are (**Network ➔ Wireless**, **Services ➔ Travelmate**, **Network ➔ MultiWAN Manager** and so on). The pages used to be spread over Status, System, Network and Services; their old addresses (`admin/network/mg1300-uplink` and so on) still work and lead to the new place, so bookmarks keep working. Installed alone, only the pages that are there show up in it.

| Easy view: the menu TravelWrt | Advanced view: full LuCI menu |
|---|---|
| ![Start page in the easy view with the menu TravelWrt opened](images/screens/menu.png) | ![Advanced view with the menu TravelWrt opened](images/screens/advanced.png) |

## Start page

> **Where:** **TravelWrt ➔ Start** after the login · **Default:** on with this theme · **Undo:** another theme (full menu, LuCI's status page first); `luci-app-travelwrt` can only be removed on its own where `travelwrt-mango2` is not installed · **Issue:** [#72](../../../issues/72), [#147](../../../issues/147)

After the login the router opens **Start**: big tiles for the internet (which way, or why not, with a button to connect to a Wi-Fi), the VPN (protected or not, hotel login), your own Wi-Fi (name, password on request, and a **QR code** the phone camera can scan to join), the connected devices, and updates and restart. Meant for everyone who just wants internet on the road.

The title of a tile leads to the page behind it ([#147](../../../issues/147)):

| Tile | Shows | Leads to |
|---|---|---|
| Internet | the way out, address, gateway, DNS, for Wi-Fi the signal and band, since when, and which other uplinks are ready | Wi-Fi uplink, or the interfaces for cable and USB |
| Tunnels | state, server, last handshake, traffic, kill switch; hotel login; the switch *VPN on* in its head; the profiles shown on the start page, with on/off | Tunnels; *Kill switch* leads to Tunnels ➔ Switch & kill switch |
| My Wi-Fi | name, security, channels, QR code | My Wi-Fi |
| Devices | names and addresses of the devices that are connected now | Devices; *Traffic* leads to the dashboard |
| Router | version, *Update available*, last update check, time since the start | Updates |
| Diagnose | what to do when something does not work | Diagnose |

The tiles stand in rows of up to three (at least 330 px each), one below the other on a phone; a label stands above its value. Icons are monochrome outlines in the theme's colours, not emoji. The left border shows the state only: green fine, orange attention, red fault, grey information. On a phone the QR code of *My Wi-Fi* is folded (it is for another phone), and *Devices* and *Router* show only their value and buttons ([#233](../../../issues/233)).

Help under an option is one line; a longer one shows its first sentence and **more** opens the rest.

The tiles refresh on their own and claim only what the router knows ([#146](../../../issues/146)): *Protected* only after the VPN server answered and when all IPv4 goes through the tunnel ([the states](08-slide-switch.md#in-luci)), *Up to date* only after a check. Every page of the easy view ends with *More settings*, links to the LuCI pages with all options ([#129](../../../issues/129)).

The menu: [easy view and advanced view](#easy-view-and-advanced-view).

Pictures: [below](#start).

## Dashboard

> **Where:** **Dashboard** in the menu · **Default:** on · **Undo:** – (it only shows); `luci-mod-dashboard` is part of `travelwrt-mango2` and stays while that is installed · **Issue:** [#65](../../../issues/65), [#69](../../../issues/69), [#70](../../../issues/70)

The Control Room theme is the default on a fresh install; Footstrap and Bootstrap are installed too. Switch with **System ➔ System ➔ Language and Style**, colours and dark mode under **System ➔ Footstrap**. The dashboard (`luci-mod-dashboard`) shows clients and traffic, and three cards of this image:
- *Uplinks*: which way the traffic leaves the router, the state of every uplink (internet ok or not, from the failover), and buttons to the pages Wi-Fi uplink and failover.
- *VPN*: slide switch, tunnel, kill switch, and the hotel login button.
- *Finish setup*: shown only while the password or the Wi-Fi is missing.

![Dashboard with the cards VPN and Uplinks](images/screens/dashboard.png)

What each card shows and what is behind it: [20. Dashboard](20-screens.md#dashboard). The dashboard's idea and package choice follow [this r/GlInet post](https://www.reddit.com/r/GlInet/comments/1yellws/moving_from_glinet_firmware_to_vanilla_openwrt/) about the GL-MT3000. An upgrade keeps your theme.

## The pages, one by one

### Login

LuCI's login form, in the theme's colours.

![Login, dark (mock-up)](images/theme-login-dark.png)

*Mock-up: the login page is made on the router, the pictures of the other pages are not.*

### Start

The first page after the login. It has big tiles for the internet (which way, or why not), the VPN, your own Wi-Fi with a QR code to join, the devices and the router ([details](#start-page)). On a phone the tiles stack.

| Desktop | On a phone |
|---|---|
| ![Start page](images/screens/start.png) | ![Start page on a phone](images/screens/start-phone.png) ![The menu on a phone](images/screens/menu-phone.png) |

In mono, the edge of a tile shows the state instead of a colour: solid for ok, dashed for a warning, thick for a problem, dotted for information. Mono works in dark and light mode, like the other variants.

| Light | Mono |
|---|---|
| ![Start page, light](images/screens/start-light.png) | ![Start page, mono](images/screens/start-mono.png) |

### Wi-Fi uplink

Saved networks in the order they are tried, networks in range, connect with one tap ([details](19-internet.md#travelmate-hotel-and-airport-wi-fi)).

![Wi-Fi uplink page](images/screens/uplink.png)

### VPN

Status with the switch *VPN on*; under *Configuration* paste the WireGuard configuration of your VPN provider or pick the `.conf` file, check it, save it ([details](08-slide-switch.md#vpn-setup)); under *Slide switch* what the switch on the side does.

![Tunnels page, dark](images/screens/tunnels.png)

### My Wi-Fi

Name, password, WPA3 and country of the own Wi-Fi, and its random address ([details](06-tweaks.md#first-things-after-the-flash)). The admin password and the time zone are under *More functions ➔ Router*.

![My Wi-Fi, dark](images/screens/wifi.png)

## For your own pages

The theme adds a few elements that own pages can use ([#107](../../../issues/107)).

Status plate (`neutral` is dotted, `alert` is filled):

```html
<span class="cr-plate" data-tone="neutral">STANDBY<small>wg0</small></span>
<span class="cr-plate" data-tone="ok">ONLINE<small>wan</small></span>
<span class="cr-plate" data-tone="warn">WAITING<small>wg0</small></span>
<span class="cr-plate" data-tone="alert">DOWN<small>tether_usb</small></span>
```

In mono, `warn` is dashed and `alert` has a thick border.

Level bars (0 to 4), as used for the Wi-Fi signal on the uplink page:

```html
<span class="cr-level" data-level="3"><i></i><i></i><i></i><i></i></span>-63 dBm
```

A countdown with a draining bar, as used for the hotel login window on the start page:

```html
<span class="cr-countdown">3:42</span>
<div class="cr-countdown-bar"><div style="width:74%"></div></div>
```

Something that should blink in the beat: `class="cr-blink"`.

Files:
- CSS: `rootfs/www/luci-static/controlroom/` (`cascade.css`, `mobile.css`)
- Templates: `rootfs/usr/share/ucode/luci/template/themes/controlroom/`
- Variants: `controlroom-dark`, `-light` and `-mono` are links to the same files; the header template picks the mode from the theme name.

`tests/theme.sh` checks the rules above; `scripts/screenshots` takes the pictures in `docs/images/screens` ([12. Screenshots](12-building-ci-tests.md#screenshots)).
