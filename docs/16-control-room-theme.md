# 16. Control Room theme

The default web interface theme of this image: a calm "control room" look on top of LuCI's Bootstrap theme. It changes colours, type and shapes only; every LuCI page works as before. Design rules: [#29](../../../issues/29).

> The pictures on this page are mock-ups: rendered with the image's theme CSS (on top of LuCI's Bootstrap CSS), the pages' own styles and made-up data, not screenshots taken on a router. They show the dark mode; only the table of variants below shows the light one.

The theme is the package `luci-theme-controlroom` on this repository's [package feed](07-packages.md#the-packages-of-this-image-and-apk-upgrade). It needs only LuCI, so it can be installed on its own, also on a router with [openwrt-mango2](03-flash.md#way-a-the-installer) (the installer offers it, on [other routers](03-flash.md#on-other-travel-routers) with OpenWrt 25.12 too); the easy view with the start page needs `luci-app-mango2` as well.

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
| ![Status page, dark](images/theme-controlroom-dark.png) | ![Status page, light](images/theme-controlroom-light.png) | ![Status page, mono](images/theme-controlroom-mono.png) |

What it looks like:
- **Shapes:** square corners, panels with a small cut corner.
- **Type:** monospace, labels and headings in capitals.
- **Status colours:** green for ok, amber for a warning, red for a problem.
- **Messages:** a coloured rail on the left; a problem gets a striped hazard rail, which also works in mono.
- **Buttons:** outlined, or filled when they apply something (also *Save & Apply*). On hover a filled button gets an outline; the text never loses its ground ([#113](../../../issues/113)).
- **Blinking:** one beat, 500 ms on and 500 ms off, never faster. Nothing blinks when the device asks for less motion ([#107](../../../issues/107)).
- **Header:** a thin accent line under it.
- **Footer:** the running image version, linked to its release; green while a newer release is available ([details](10-online-upgrade.md#update-hint-in-the-footer)).

## Easy view and advanced view

The theme starts in the **easy view**: the menu shows only the pages that matter on the road (Start, Wi-Fi uplink, VPN setup, VPN switch, Setup, Updates). **Advanced view** in the top bar shows the full LuCI menu; **Easy view** goes back. Each browser remembers its choice. This changes only the menu; every page stays reachable by its address, and the password protects the router as before ([#72](../../../issues/72)). Other themes always show the full menu.

| Easy view: start page | Advanced view: full LuCI menu |
|---|---|
| ![Start page in the easy view](images/start-page-dark.png) | ![Advanced view with the Network menu open](images/advanced-view.png) |

## The pages, one by one

### Login

LuCI's login form, in the theme's colours.

![Login, dark](images/theme-login-dark.png)

### Start

The first page after the login. It has big tiles for the internet (which way, or why not), the VPN, your own Wi-Fi with a QR code to join, the devices and the router ([details](06-tweaks.md#start-page-and-easy-view)). On a phone the tiles stack.

| Desktop | On a phone |
|---|---|
| ![Start page](images/start-page-dark.png) | ![Start page on a phone](images/start-page-phone-dark.png) |

In mono, the edge of a tile shows the state instead of a colour: solid for ok, dashed for a warning, thick for a problem, dotted for information. Here behind a hotel login page, with the VPN waiting and an update available. The grey tiles need image rc7 or later ([#97](../../../issues/97)). Mono works in dark and light mode, like the other variants.

![Start page, mono, behind a login page](images/theme-start-mono.png)

### Wi-Fi uplink

Saved networks in the order they are tried, networks in range, connect with one tap ([details](06-tweaks.md#travelmate-hotel-and-airport-wi-fi)).

![Wi-Fi uplink page](images/theme-uplink-dark.png)

### VPN setup

Paste the WireGuard configuration of your VPN provider or pick the `.conf` file, check it, save it ([details](06-tweaks.md#slide-switch-and-wireguard)).

![VPN setup page, dark](images/vpn-setup-dark.png)

### Setup assistant

After a fresh flash: admin password, Wi-Fi name and password, country and time zone on one page ([details](06-tweaks.md#first-things-after-the-flash)).

![Setup assistant, dark](images/theme-setup-dark.png)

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

`tests/theme.sh` checks the rules above, and `docs/images` holds the mock-ups.
