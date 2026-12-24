# 6. First steps and tweaks

What to do first after the flash, and every function this image adds to OpenWrt: where to find it, its default, and the page that explains it. The complete list of changes, also the hidden ones (drivers, default settings): [0. Changes to OpenWrt](00-changes-from-openwrt.md). Names of menu items follow LuCI in OpenWrt 25.12. Settings of your own are kept in [`/etc/config/mg1300`](../rootfs/etc/config/mg1300) and survive updates. Every page as a picture, with what each button does and what is behind it: [20. Every page explained](20-screens.md).

## First things after the flash

- **TravelWrt ➔ My Wi-Fi** ([#70](../../../issues/70)) sets the Wi-Fi: name, password, WPA2/WPA3 and country, both bands on.
  - After a flash, while the router has no admin password, the page asks for that too. Both are set in one step: a Wi-Fi of your own never runs without an admin password, and the first Wi-Fi does not end before yours exists.
  - The country list is the one of the Wi-Fi driver. The page suggests the country already set, else the one of the browser's language, and otherwise asks.
  - An empty password field keeps the current password. The public password of the first Wi-Fi after a flash (`TravelWrt`; `mango2setup` up to `v25.12.7-mg1300.4`) is not accepted. The WPA3 box also applies when the password stays.
  - At the bottom is the bar of every OpenWrt settings page: **Save** keeps the change under *Unsaved Changes* at the top, **Reset** drops what you typed, **Save & Apply** applies it with LuCI's rollback ([#235](../../../issues/235), [#294](../../../issues/294)). The admin password is set at once; the first Wi-Fi then stays, 15 minutes per start and for at most five more starts, until the Wi-Fi of your own is applied. Over Wi-Fi, connect again to the new name within 90 seconds and keep the page open, or the router takes it back by itself.
- **TravelWrt ➔ More functions ➔ Router** changes the admin password and the time zone later; both are set at once.
- The dashboard shows the card *Finish setup* with a button to *My Wi-Fi* as long as the admin password or the Wi-Fi password is missing.
- Add your SSH public key under **System ➔ Administration**; afterwards you can switch off password login for SSH.
- Host name and more under **System ➔ System**, the Wi-Fi in detail under **Network ➔ Wireless**. To roam like at home, use the same name and password as your home network and the same encryption.
- Make a settings backup: `sysupgrade -b /tmp/backup.tar.gz`, copy it off the router.

## All functions

| Function | Where | Default | Details |
|---|---|---|---|
| Start page with tiles and Wi-Fi QR code, easy and advanced view | **TravelWrt ➔ Start** after the login | on | [16. Start page](16-control-room-theme.md#start-page) |
| Control Room theme (dark, light, mono) | **System ➔ System ➔ Language and Style** | on | [16. Control Room theme](16-control-room-theme.md) |
| Dashboard cards *Uplinks*, *VPN*, *Finish setup* | **Dashboard** | on | [16. Dashboard](16-control-room-theme.md#dashboard) |
| My Wi-Fi (with the admin password after a flash), admin password and time zone; first Wi-Fi after a flash | **TravelWrt ➔ My Wi-Fi**, **TravelWrt ➔ More functions ➔ Router** | on | [above](#first-things-after-the-flash), [Flash](03-flash.md#first-flash-from-gls-firmware) |
| VPN setup from a WireGuard configuration (pasted text or `.conf` file) | **TravelWrt ➔ Tunnels ➔ WireGuard** | – | [8. VPN setup](08-slide-switch.md#vpn-setup) |
| Slide switch: a tunnel profile, guest Wi-Fi, own Wi-Fi, Wi-Fi uplink or LEDs | **TravelWrt ➔ Tunnels ➔ Switch & kill switch** | VPN | [8. Slide switch](08-slide-switch.md) |
| Kill switch, hotel login (by hand or by itself) | **TravelWrt ➔ Tunnels ➔ Switch & kill switch**, start page | on, by itself off | [8. Kill switch](08-slide-switch.md#kill-switch-and-hotel-login) |
| DNS with the VPN, internal domains | **TravelWrt ➔ Tunnels ➔ WireGuard** | on | [8. DNS](08-slide-switch.md#dns-while-the-tunnel-is-up) |
| Wi-Fi uplink with Travelmate, login pages | **TravelWrt ➔ Wi-Fi uplink** | on | [19. Travelmate](19-internet.md#travelmate-hotel-and-airport-wi-fi) |
| MAC address, access point and simple login per Wi-Fi network | **TravelWrt ➔ Wi-Fi uplink ➔ ⋯ ➔ MAC address, access point, login…** | off | [19. Per network](19-internet.md#per-wi-fi-network-more) |
| USB tethering | plug in the phone | ready | [19. USB tethering](19-internet.md#usb-tethering) |
| Failover: cable, phone, Wi-Fi | **Status ➔ MultiWAN Manager** | on | [19. Failover](19-internet.md#fallback-order-and-failover-wired-tethering-wi-fi) |
| Devices: names, block internet | **TravelWrt ➔ Devices** | on | [17. Devices](17-more-functions.md#devices) |
| Network map: uplink, VPN, each device's way out; trace route and public address on a button | **TravelWrt ➔ Network map** | on (shows only) | [17. Network map](17-more-functions.md#network-map) |
| Guest Wi-Fi with QR code | **TravelWrt ➔ Guest Wi-Fi** | off | [17. Guest Wi-Fi](17-more-functions.md#guest-wi-fi) |
| Schedule, LEDs, VPN exceptions, WireGuard server, address range | **TravelWrt ➔ More functions** | off (LEDs on) | [17. More functions](17-more-functions.md#more-functions) |
| Diagnose | **TravelWrt ➔ Diagnose** | – | [17. Diagnose](17-more-functions.md#diagnose) |
| Encrypted DNS | **Services ➔ HTTPS DNS Proxy** | off | [17. Encrypted DNS](17-more-functions.md#encrypted-dns) |
| Ad blocking | `mg1300-adblock on` | off | [17. Ad blocking](17-more-functions.md#ad-blocking) |
| Capture hotspot | **TravelWrt ➔ Capture** | off | [14. Capture](14-sniffing.md) |
| Online upgrade, update hint on the start page | **System ➔ Updates** | off until switched on | [10. Online upgrade](10-online-upgrade.md) |
| More TX power | `/etc/modules.d` | off | [9. TX power](09-tx-power.md) |
| Settings from GL's firmware | `mg1300-config-import` | – | [13. Config migration](13-config-migration.md) |
| USB LTE modem | `apk add` | – | [15. LTE modem](15-lte-modem.md) |

## Files and sessions that survive updates

- Put your own scripts into `/root/`. They are kept across updates.
- `screen` is installed: `screen -S work` starts a session, `Ctrl-a d` detaches, `screen -r work` returns; it survives a dropped SSH connection but not a reboot.
- Additional files to keep: add one path per line to `/etc/sysupgrade.conf`.
- `iperf3` and `htop` are installed for measurements.

## Packages that are not in the image

`apk update && apk add <package>` works while you have an uplink. Such packages are lost on the next new image (not with `apk upgrade`); for permanent ones add the name to `configs/packages.txt` and build again. Kernel modules come from OpenWrt's kernel module feed, which fits this kernel and which the router already knows ([packages](07-packages.md#the-packages-of-this-image-and-apk-upgrade)). Left out on purpose because of the 128 MB RAM: SQM/CAKE, Tailscale, AdGuard Home.

## Updating

`apk update && apk upgrade` for the functions of this image, a new image for a new OpenWrt release ([two kinds of update](03-flash.md#two-kinds-of-update)). Run [`mg1300-selftest`](04-test.md#41-self-test-one-command) afterwards.
