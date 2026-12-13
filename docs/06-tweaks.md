# 6. Tweaks

Names of menu items follow LuCI in OpenWrt 25.12 and can differ slightly between versions.

## First things after the flash

- Set a root password (**System ➔ Administration**) and add your SSH public key there; afterwards you can switch off password login for SSH.
- Set the time zone and host name under **System ➔ System**.
- Set the Wi-Fi name and password under **Network ➔ Wireless**. To roam like at home, use the same name and password as your home network and the same encryption.
- Make a settings backup: `sysupgrade -b /tmp/backup.tar.gz`, copy it off the router.

## Travelmate: hotel and airport Wi-Fi

Travelmate connects the router to a Wi-Fi network as an uplink, remembers several of them, picks the best, reconnects and detects captive portals.

1. **Services ➔ Travelmate**, **Wireless Stations**: scan, choose the hotel network, add it as an uplink (enter the password if it has one).
2. Enable Travelmate. Your devices stay connected to the router's own Wi-Fi.
3. Captive portals: Travelmate detects the redirect. Open any plain `http://` page from a connected device to reach the login page. With the tunnel on the switch, log in first; the tunnel starts after the uplink works.
4. The slide switch is the master for the tunnel: on = tunnel on. With the switch off, Travelmate's own VPN settings for the same interface apply. Leave Travelmate's VPN option off if the switch alone should decide ([details](08-slide-switch.md)).

Travelmate uses one radio for the uplink; the router's own Wi-Fi on that radio then follows the channel of the uplink. The two bands are separate radios, so you can use one band for the uplink and keep the other one for your devices.

## Slide switch and WireGuard

1. Create the interface: **Network ➔ Interfaces ➔ Add new interface**, name `wg0`, protocol **WireGuard VPN**. Enter your private key, the peer's public key, endpoint, and the allowed IPs (`0.0.0.0/0` and `::/0` for all traffic, with **Route Allowed IPs** on). Put it in the `wan` firewall zone, or in a zone of its own with masquerading.
2. Leave the default of the switch: it controls `wg0` ([`/etc/config/mg1300`](../rootfs/etc/config/mg1300)).
3. The switch daemon sets `auto 0` on `wg0` so that netifd does not start the tunnel before there is an uplink.

Behaviour: switch on starts the tunnel once an uplink works, switch off stops it at once, the white LED shows the tunnel state. All options (`invert`, `boot_level`, `probe_host`, `settle` and more) are described in [Slide switch and WireGuard](08-slide-switch.md). The polarity matches what was measured on GL's firmware; the vanilla image itself is not tested yet, see [4.2](04-test.md#42-hardware-checks-switch-reset-button-leds-gpio-15).

## USB tethering

- **Android:** switch on USB tethering on the phone and connect it. The image has a DHCP interface `tether_usb` on `usb0` in the `wan` zone with a higher metric than the wired WAN, so Ethernet wins when both are connected.
- **iPhone:** unlock it, tap *Trust*, run `idevicepair pair`. `usbmuxd` starts by itself. The network device has another name than `usb0`: look at `ip -br link`, then add a DHCP interface for it in the `wan` zone. Not verified on hardware.

## Fallback order: wired, tethering, Wi-Fi

Interfaces with a lower metric win. The image sets wired WAN first and tethering second (`metric 20`); give the Travelmate uplink a higher metric (**Network ➔ Interfaces ➔ the interface ➔ Advanced settings ➔ Use gateway metric**) so that it is used last. Use **Network ➔ Interfaces** to check which route is active (`ip route`).

## More range: TX power

See [TX power](09-tx-power.md). It is opt-in and the regulatory limit of your country still applies.

## Files and sessions that survive updates

- Put your own scripts into `/root/`. They are kept across updates.
- `screen` is installed: `screen -S work` starts a session, `Ctrl-a d` detaches, `screen -r work` returns; it survives a dropped SSH connection but not a reboot.
- Additional files to keep: add one path per line to `/etc/sysupgrade.conf`.
- `iperf3` and `htop` are installed for measurements.

## Theme and dashboard

The Control Room theme (see [below](#control-room-theme)) is the default on a fresh install; Footstrap and Bootstrap are installed too. Switch with **System ➔ System ➔ Language and Style**, colours and dark mode under **System ➔ Footstrap**. The dashboard (`luci-mod-dashboard`) shows clients and traffic. Idea and package choice follow [this r/GlInet post](https://www.reddit.com/r/GlInet/comments/1yellws/moving_from_glinet_firmware_to_vanilla_openwrt/) about the GL-MT3000. An upgrade keeps your theme.

## Control room theme

The default theme of the image (a router that keeps an older configuration keeps its theme). Bootstrap is still installed. Change it under **System ➔ System ➔ Language and Style**:

| Name | Mode |
|---|---|
| ControlRoom | follows the browser (dark or light) |
| ControlRoomDark | dark, amber accent |
| ControlRoomLight | light, for sunlight |
| ControlRoomMono | grey only; state is shown by words, line weight and dashes |

It builds on Bootstrap (which stays installed) and only changes colours, type and shapes: square corners, monospace type, uppercase labels, status colours green / amber / red. Own pages can use a status plate: `<span class="cr-plate" data-tone="ok|warn|alert">ONLINE<small>wan</small></span>`. Design rules: [#29](../../../issues/29). The screenshots are a static mock-up rendered with the theme's CSS, not taken on the router.

| Dark | Light | Mono |
|---|---|---|
| ![dark](images/theme-controlroom-dark.png) | ![light](images/theme-controlroom-light.png) | ![mono](images/theme-controlroom-mono.png) |

## Encrypted DNS

`https-dns-proxy` is installed. Enable a provider under **Services ➔ HTTPS DNS Proxy**. DoH over port 443 usually passes hotel networks that block other DNS. Behind a captive portal it only works after you have logged in.

## Ad blocking (optional)

`adblock-fast` is installed but **off**. It downloads block lists once, hands them to dnsmasq and exits, so nothing keeps running. Turn it on when you have an uplink:

```sh
# mg1300-adblock on
# mg1300-adblock status
# mg1300-adblock off
```

The first boot selects only two small lists (AdAway hosts, Yoyo.org hosts), and sets `force_dns` to 0. Without that, adblock-fast redirects DNS on ports 53 and 853 to the router, which can get in the way of hotel DNS and captive portals. More lists, including large ones, are under **Services ➔ AdBlock-Fast**; every list adds RAM use in dnsmasq, and the board has 128 MB. `mg1300-adblock status` shows the available memory, check it after enabling a list.

Not verified on hardware: the download and blocking itself, memory use with the lists, and the interplay with Travelmate and the captive portal login. Report results in [#36](../../../issues/36). If a page behind a hotel login does not load, run `mg1300-adblock off` first.

## Packet capture

`tcpdump` is installed. On the router, `tcpdump -i br-lan -w /tmp/x.pcap` records what your clients send; from your computer, `ssh root@192.168.8.1 tcpdump -i br-lan -U -w - | wireshark -k -i -` shows it live. More: [chapter 14](14-sniffing.md). Capture only on networks and devices you own or may test.

## Moving your old settings

Wi-Fi names, WireGuard profiles and more can be carried over from GL's firmware: [chapter 13](13-config-migration.md).

## Packages that are not in the image

`apk update && apk add <package>` works while you have an uplink. Such packages are lost on the next firmware update; for permanent ones add the name to `configs/packages.txt` and build again. Left out on purpose because of the 128 MB RAM: SQM/CAKE, Tailscale, AdGuard Home.

## Updating

See [3. Flash](03-flash.md#updating-an-installed-system). Run [`mg1300-selftest`](04-test.md#41-self-test-one-command) afterwards.
