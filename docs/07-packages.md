# Packages in the image

Besides LuCI, curl and full `wpad-mbedtls`, the image contains a travel-router package set that is read from `configs/packages.txt` (one package per line, `#` for comments, a leading `-` removes a package). `build.sh` turns it into `CONFIG_PACKAGE_*` options and stops with an error if a listed package does not exist in the OpenWrt release or was dropped by dependency resolution; `defconfig` would otherwise ignore it silently. Changing the file triggers a build.

| Purpose | Packages |
|---|---|
| Wi-Fi uplink, captive portals | `travelmate`, `luci-app-travelmate` |
| WireGuard | `wireguard-tools`, `luci-proto-wireguard` |
| DNS and DHCP | `dnsmasq-full` instead of `dnsmasq`: puts the addresses of domains into a firewall set, for the [VPN exceptions](17-more-functions.md#vpn-exceptions) |
| USB tethering, Android | `kmod-usb-net-rndis`, `kmod-usb-net-cdc-ether`, `kmod-usb-net-cdc-ncm` |
| USB tethering, iPhone | `kmod-usb-net-ipheth`, `usbmuxd`, `libimobiledevice-utils` |
| Tools | `screen`, `iperf3`, `htop`, `nano`, `tcpdump`, `iw` |
| LuCI look | `luci-theme-footstrap`, `luci-mod-dashboard` (the default theme is the built-in Control Room theme) |
| Encrypted DNS | `https-dns-proxy`, `luci-app-https-dns-proxy` |
| Ad blocking (off by default) | `adblock-fast`, `luci-app-adblock-fast` |

Left out on purpose because the board has 128 MB RAM: SQM/CAKE, Tailscale and AdGuard Home (the lighter `adblock-fast` is in, switched off, see [Tweaks](06-tweaks.md#ad-blocking-optional)). Add them to the list, or install them with `apk` on the router, if you want them. The iPhone packages are the heaviest part: `usbmuxd` pulls in `libopenssl`, `libimobiledevice` and `usbutils`; delete the last three lines of that block if you do not need them.

On an installed system the same set is installed with `apk add <package>`, but packages added that way are lost on the next firmware upgrade, which is the reason for building them in.

## The packages of this image, and apk upgrade

What this repository adds to OpenWrt comes as apk packages ([layout](11-hardware-and-layout.md#layout)): `mango2-travel`, `luci-app-mango2`, `luci-theme-controlroom`, `mango2-sniffer`, `luci-app-mango2-sniffer`, and `mango2-plus`, which pulls them all in. Every release puts them on a package feed of their own, signed with the key in `/etc/apk/keys/mango2wrt-plus.pem`:

- `https://aimutant.github.io/mango2wrt-plus/25.12/packages.adb` (one feed per OpenWrt series, always the newest release; in `/etc/apk/repositories.d/mango2-plus.list`). Release candidates have a feed of their own, `25.12-rc/`, and only an image of a release candidate uses it: `apk upgrade` never brings a release candidate onto a final release.
- kernel modules and the packages of openwrt-mango2: `https://aimutant.github.io/openwrt-mango2/<release>/packages.adb` (in `/etc/apk/repositories.d/mango2.list`; the official feed's kernel modules do not fit this kernel, so that line of `distfeeds.list` is switched off)

So a new version of these packages needs no new image:

```sh
# apk update && apk upgrade
```

A new image is still needed for a new OpenWrt release or kernel; the online upgrade ([10. Online upgrade](10-online-upgrade.md)) does that.

On a plain [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) router, this repository's packages can be added one by one, for example only the theme, after trusting the key and adding the feed:

```sh
# wget -O /etc/apk/keys/mango2wrt-plus.pem https://aimutant.github.io/mango2wrt-plus/mango2wrt-plus.pem
# echo https://aimutant.github.io/mango2wrt-plus/25.12/packages.adb > /etc/apk/repositories.d/mango2-plus.list
# apk update && apk add luci-theme-controlroom
```

All of it, with its updates: `apk del mango2-release && apk add mango2-plus` (`mango2-plus` brings its own release source). The VPN exceptions by domain need `dnsmasq-full` instead of `dnsmasq`; on a running router swap them with `apk del dnsmasq && apk add dnsmasq-full` while the uplink is up (the image has it built in). Not tested on hardware yet.

## USB tethering

`rootfs/etc/uci-defaults/40-mg1300-tethering` runs on the first boot of a new image and creates a DHCP interface `tether_usb` on `usb0` in the `wan` firewall zone, with a higher metric than the wired WAN so that Ethernet wins when both are up. It does nothing if the interface already exists, and it finds the zone by name.

- **Android:** plug in the phone and switch on *USB tethering*. RNDIS shows up as `usb0` and gets an address through DHCP. Check with `ip -br link` and `ip -br addr`.
- **iPhone:** unlock the phone, tap *Trust*, then pair it with `idevicepair pair`; `usbmuxd` is started by a hotplug handler. The network device gets a different name than `usb0`; look it up with `ip -br link` and add a DHCP interface for it in LuCI under **Network ➔ Interfaces**, in the `wan` zone.
- **Other adapters** (CDC NCM, USB Ethernet) need the same: an interface with the right device name in the `wan` zone.

The package set, the first-boot script and the tethering steps are not tested on hardware yet. The three iPhone steps in particular follow the documentation of the packages and have not been tried here.

## Optional: capture and analysis set

`configs/packages-sniffer.txt` lists extra packages for using the router as a capture hotspot: `nmap`, `iftop`, `mtr`, `bmon`, `aircrack-ng`, `tcpreplay`, `conntrack-tools`, `nlbwmon` and nothing more for USB storage (its drivers are in the default image). They are not in the default image. Install them with `apk add` or build with both files, see the header of the file. Size and RAM use of the full set are not measured. Capture only on networks and devices you own or may test.
