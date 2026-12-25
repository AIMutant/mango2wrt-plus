# 7. Packages

Besides LuCI, curl and full `wpad-mbedtls`, the image contains a travel-router package set that is read from `configs/packages.txt` (one package per line, `#` for comments, a leading `-` removes a package). openwrt-mango2 hands it to its ImageBuilder when it makes the TravelWrt image (`mango2/travelwrt.sh`), which stops with an error if a listed package does not exist. Changing the file changes the next image; merges start no build by themselves. On a router with openwrt-mango2 the [installer](03-flash.md#way-a-the-installer) offers the tethering, storage and tool groups of this list.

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
| Memory | `zram-swap` (pulls in `kmod-zram`): compressed swap in RAM, see [changes](00-changes-from-openwrt.md#default-settings-that-differ-from-openwrt) |

Left out on purpose because the board has 128 MB RAM: SQM/CAKE, Tailscale and AdGuard Home (the lighter `adblock-fast` is in, switched off, see [Ad blocking](17-more-functions.md#ad-blocking)). Add them to the list, or install them with `apk` on the router, if you want them. For Tailscale on this board: OpenWrt's package (`apk add tailscale`) works but is slow, Go has only generic encryption code for this processor; [mipsle-chacha](https://github.com/dilorenzo1987/mipsle-chacha-public) is an outside project that speeds it up for the Mango 2 (about twice the throughput through a relay, own builds of the community "tiny" `tailscaled`). It was made on GL's firmware and is not tested with this image; mind the RAM. The iPhone packages are the heaviest part: `usbmuxd` pulls in `libopenssl`, `libimobiledevice` and `usbutils`; delete the last three lines of that block if you do not need them.

On an installed system the same set is installed with `apk add <package>`, but packages added that way are lost on the next firmware upgrade, which is the reason for building them in.

## The packages of this image, and apk upgrade

What this repository adds to OpenWrt comes as apk packages ([layout](11-hardware-and-layout.md#layout); each one in detail: [18. The packages in detail](18-packages-in-detail.md)): `travelwrt`, `luci-app-travelwrt`, `luci-theme-controlroom`, `travelwrt-sniffer`, `luci-app-travelwrt-sniffer`, `travelwrt-mango2`, which pulls them all in, and the optional [`travelwrt-storage`](17-more-functions.md#usb-storage), [`travelwrt-tor`](22-tor.md) and [tunnel packages](23-tunnels.md), which it does not. Every release puts them on a package feed of their own, signed with the key in `/etc/apk/keys/mango2wrt-plus.pem`:

- `https://aimutant.github.io/travelwrt/25.12/packages.adb` (one feed per OpenWrt series, always the newest release; in `/etc/apk/repositories.d/mango2-plus.list`). Release candidates have a feed of their own, `25.12-rc/`, and only an image of a release candidate uses it: `apk upgrade` never brings a release candidate onto a final release.
- the packages of openwrt-mango2 and its patched WLAN drivers: `https://aimutant.github.io/openwrt-mango2/<release>/packages.adb` (in `/etc/apk/repositories.d/mango2.list`)
- kernel modules: OpenWrt's own feed. The kernel of openwrt-mango2 is configured exactly as OpenWrt's (same hash), so its modules fit; `mango2-feed` adds that feed to `distfeeds.list`, since images not built by OpenWrt do not list it. (openwrt-mango2 up to `v25.12.6-mango2.1-rc2` had a kernel of its own and all modules on its feed.)

So a new version of these packages needs no new image:

```sh
# apk update && apk upgrade
```

The packages had other names up to v25.12.7-mg1300.2; `apk upgrade` moves a router over ([earlier names](18-packages-in-detail.md#earlier-package-names)).

A new image is still needed for a new OpenWrt release or kernel; the online upgrade ([10. Online upgrade](10-online-upgrade.md)) does that.

On a router with [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) the [installer](03-flash.md#way-a-the-installer) adds the feed and its key and installs what you choose; it also swaps `dnsmasq` for `dnsmasq-full` if you want the VPN exceptions by domain.

## USB tethering

`rootfs/etc/uci-defaults/40-travelwrt-tethering` runs on the first boot of a new image and creates a DHCP interface `tether_usb` on `usb0` in the `wan` firewall zone, with a higher metric than the wired WAN so that Ethernet wins when both are up. It does nothing if the interface already exists, and it finds the zone by name.

- **Android:** plug in the phone and switch on *USB tethering*. RNDIS shows up as `usb0` and gets an address through DHCP. Check with `ip -br link` and `ip -br addr`.
- **iPhone:** unlock the phone, tap *Trust*, then pair it with `idevicepair pair`; `usbmuxd` is not started at boot but when an Apple device is plugged in, and stopped when the last one is gone (it needs about 2 MB of RAM); back to the start at boot: `uci set travelwrt.usb.usbmuxd_on_demand=0; uci commit travelwrt; /etc/init.d/usbmuxd enable; /etc/init.d/usbmuxd start`. The network device gets a different name than `usb0`; look it up with `ip -br link` and add a DHCP interface for it in LuCI under **Network ➔ Interfaces**, in the `wan` zone.
- **Other adapters** (CDC NCM, USB Ethernet) need the same: an interface with the right device name in the `wan` zone.

*Not verified on hardware:* tethering with a phone. The iPhone steps in particular follow the documentation of the packages and have not been tried here; reports are welcome.

## Optional: share a USB stick in your network (ksmbd)

The package [`travelwrt-storage`](17-more-functions.md#usb-storage) does this with a page of its own and adds an upload page for the browser. By hand:

Not in the image, measured on a Mango 2 ([#209](../../../issues/209)): `apk update && apk add ksmbd-server luci-app-ksmbd` takes about 0.5 MB of flash; the SMB server runs in the kernel (module `ksmbd`, about 230 KB) with a small helper (`ksmbd.mountd`, two processes of about 1 MB each). Shares are set up in LuCI under **Services ➔ Network Shares**, or in `/etc/config/ksmbd`:

```
config share
	option name 'usb'
	option path '/mnt/sda1'
	option read_only 'yes'
	option guest_ok 'yes'
```

By default it binds only to the interface of `lan` (`interfaces = br-lan`, `bind interfaces only = yes`): devices on the guest Wi-Fi and in the network the router connects to do not reach it (tested: a connection to port 445 from the uplink is refused). Keep it that way on the road, and prefer `read_only` and a user (`ksmbd.adduser`) over `guest_ok`. The USB storage drivers are in the image; ext4, FAT and exFAT work as they are, NTFS needs `apk add kmod-fs-ntfs3`. To remove it: `apk del luci-app-ksmbd ksmbd-server`.

## Not built in: OpenVPN

The VPN of this image is WireGuard; an OpenVPN client is not integrated and not planned ([#207](../../../issues/207)). Measured on a Mango 2 with OpenWrt 25.12: `apk add openvpn-openssl` (2.7, with the kernel's `ovpn` module for the data channel, DCO) takes about 0.5 MB of flash and about 6 MB of RAM per connection, and moves about half of what WireGuard does (35 against 70 Mbit/s, measured the same way on the router). It can be set up by hand (`/etc/config/openvpn`, an `.ovpn` file), but then the slide switch, the kill switch, the hotel login and the DNS handling of [8. Slide switch](08-slide-switch.md) do not apply to it. `luci-app-openvpn` pulls in the Lua runtime of LuCI (about 1 MB). If your provider offers WireGuard, use that.

## Optional: capture and analysis set

`configs/packages-sniffer.txt` lists extra packages for using the router as a capture hotspot: `nmap`, `iftop`, `mtr`, `bmon`, `aircrack-ng`, `tcpreplay`, `conntrack-tools` and `nlbwmon` (this one is in the image already, for the Devices page). The others are not in the default image; the drivers for USB storage are. Install them with `apk add` or build with both files, see the header of the file. Size and RAM use of the full set are not measured. Capture only on networks and devices you own or may test.
