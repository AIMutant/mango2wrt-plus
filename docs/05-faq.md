# 5. FAQ and troubleshooting

**Wi-Fi was gone after I pulled the plug.**
Older OpenWrt could leave an empty `/etc/board.json` when power was lost during boot. This image keeps that file in RAM ([why](11-hardware-and-layout.md#boardjson-in-ram)). If it still happens, `mg1300-selftest` shows whether `board.json` is a link to RAM; please open an issue with its output before you reset anything (`firstboot -y && reboot` erases all settings).

**What are the addresses and passwords after the first flash?**
`192.168.8.1` (the same as on GL's firmware; plain OpenWrt would use `192.168.1.1`), user `root`, no password. Set one at once (**System ➔ Administration** or `passwd`). GL's admin password is gone.

**I cannot reach 192.168.8.1.**
Use a LAN port, not WAN. Set your computer to DHCP or to a fixed `192.168.8.2/24`, turn Wi-Fi off on the computer, and wait five minutes after flashing. If nothing helps: [failsafe or U-Boot recovery](03-flash.md#if-the-router-does-not-boot-u-boot-web-recovery).

**I changed the LAN address and now nothing answers.**
In OpenWrt 25.12 the address needs its prefix: `uci set network.lan.ipaddr=192.168.9.1/24`. There is no `netmask` option any more, and a bare address means `/32`, which no device in the LAN can reach (the router still answers over IPv6 link-local, and in failsafe mode on `192.168.1.1`). Set the address in LuCI (**Network ➔ Interfaces ➔ lan**) and it is written correctly.

**The Wi-Fi hangs for a few seconds about once a minute (SSH, calls, games).**
Look at **TravelWrt ➔ Wi-Fi uplink ➔ Options**: with *Switch to a better saved network automatically* on, Travelmate scans for a better network about once a minute, and every scan takes the radio off its channel for some seconds, for the uplink and for your devices alike. Measured: pings to a device went from about 10 ms to up to 2.7 s during a scan. Turn it off where you stay; it is off by default ([#238](../../../issues/238)). A device far away on 2.4 GHz (signal around −80 dBm) also hangs now and then: use the 5 GHz Wi-Fi or come closer.

**No Wi-Fi network is visible.**
Enable the radios under **Network ➔ Wireless** and set a name and a password.

**Can I use GL's admin interface on OpenWrt?**
No. It is GL's own product, tied to closed components of their firmware (login service, RPC modules, the cloud client) and built for OpenWrt 22.03. It cannot simply be copied to a newer release, and nothing in the firmware gives a license to copy and redistribute it. LuCI is the interface here; every function with its page: [6. First steps and tweaks](06-tweaks.md).

**Can I restore the settings backup from GL's firmware?**
No, never. It would break the OpenWrt configuration. Take over Wi-Fi, WireGuard and LAN settings with [`travelwrt-config-export` and `travelwrt-config-import`](13-config-migration.md) instead.

**Is it safe against the GL.iNet vulnerabilities (GoodCloud and so on)?**
GL's cloud client and its services are not part of this image. That is a property of the design, not a guarantee: the image is built from OpenWrt 25.12 sources and nothing here has had a security audit. Keep the system updated, set a root password, do not expose SSH/LuCI to the internet.

**The online upgrade says "No release found in the list".**
A bug in the images up to `v25.12.6-mg1300.2-rc7`: with a release candidate installed, the router could not read the release list once it was large ([#109](../../../issues/109)). Flash a current image by hand: take `mango2-travelwrt.bin` from the newest [openwrt-mango2 release](https://github.com/AIMutant/openwrt-mango2/releases), check it, and flash it under **System ➔ Backup / Flash Firmware** with *Keep settings* ([3. Flash](03-flash.md#updating-an-installed-system)).

**The online upgrade page says it is switched off.**
It is switched off in the image on purpose, so that a fresh router does not contact GitHub by itself. Press **Switch on online upgrade** on that page, or run `gl-upgrade enable` on the router ([details](10-online-upgrade.md)), or update by hand: [3. Flash](03-flash.md#updating-an-installed-system).

**After an update my packages are gone.**
After a new image, packages you installed with `apk` yourself are gone; the image's own are there. Write the list into `/root` first and install them again afterwards ([how](14-sniffing.md#5-what-survives-a-firmware-update)), or put them into `configs/packages.txt` and build your own image with openwrt-mango2 (`mango2/travelwrt.sh`). Configuration files and `/root` are kept, see the keep list. `apk upgrade` keeps everything; it updates this image's functions without a new image ([updating](03-flash.md#updating-an-installed-system)).

**`apk upgrade` updated the functions, but the online upgrade still offers a release.**
The online upgrade compares the image, not the packages: it offers releases of openwrt-mango2 (`…-mango2.N`), the packages have releases of TravelWrt (`…-mg1300.N`). The offered image brings the OpenWrt base of that release with the TravelWrt packages of its time; flashing it is optional unless its release notes name a fix of the base, and `apk upgrade` afterwards brings newer packages.

**`apk upgrade` installed packages with other names.**
From v25.12.7-mg1300.3 on the packages are named after TravelWrt: `mango2-travel` is `travelwrt`, `mango2-plus` is `travelwrt-mango2`, and so on. The earlier names stay as empty packages. Do not just delete them, install the new name first ([how](18-packages-in-detail.md#earlier-package-names)).

**`apk update` reports an error for `aimutant.github.io`.**
The feeds of this image (`/etc/apk/repositories.d/mango2-plus.list`, `mango2.list`) are on GitHub Pages; without an uplink or with a portal not logged in, apk cannot reach them. Log in first. A feed of a release that was replaced returns 404: update the image.

**The login page of a hotel or train Wi-Fi does not open.**
The router is connected (the start page shows an address) but no page loads, not even the login page. Check in this order:
1. **Slide switch:** with the switch on, the kill switch lets nothing out but the tunnel. Tap **Hotel login (5 min)** on the start page (VPN tile), or move the switch off.
2. **Encrypted DNS:** it must be off for a login page, because it needs HTTPS, which the portal blocks until you log in. It is off by default ([#85](../../../issues/85)); if you turned it on: `/etc/init.d/https-dns-proxy stop`.
3. **Open a plain `http://` page** on your phone or laptop, for example `http://neverssl.com`; the network then shows its login page. The button **Open the login page** on the start page and under **TravelWrt ➔ Wi-Fi uplink** does that, and goes straight to the login page if the network redirects to a name that does not resolve (browser error *ERR_NAME_NOT_RESOLVED*).
4. **Travelmate keeps reconnecting** (`logread -e trm-` shows *uplink has no internet* again and again): its own internet check is on. It is off by default; if it was turned on: `uci set travelmate.global.trm_netcheck=0; uci commit travelmate; /etc/init.d/travelmate restart`.

Before the login, a ping to the internet fails; that is normal for these networks.

**A name of my home or office network does not resolve behind the router ("unknown host").**
The name points to a private address (`nas.corp.example` → `192.168.1.10`), and OpenWrt drops private addresses in answers of other DNS servers (DNS rebind protection). `logread | grep rebind` then shows *possible DNS-rebind attack detected* with the name. Allow the domain, the protection stays on for all others:

- **Through the VPN:** put the domain into the `DNS =` line of the WireGuard configuration or into the internal domains of the profile ([Internal domains of the VPN](08-slide-switch.md#internal-domains-of-the-vpn)).
- **Without a VPN**, the router connected to that network itself: **Network ➔ DHCP and DNS ➔ Filter ➔ Domain whitelist**, or `uci add_list dhcp.@dnsmasq[0].rebind_domain='corp.example'; uci commit dhcp; /etc/init.d/dnsmasq restart`.

**A saved Wi-Fi is in range, but the router does not connect.**
`logread -e trm-` shows only *uplink connection could not be established … '-/-/-'*: Travelmate found none of the saved networks good enough. Open **TravelWrt ➔ Wi-Fi uplink**: when nothing is connected the page scans and says for every saved network why ([#124](../../../issues/124)):
- **Too weak** or **At the limit:** Travelmate skips every access point below its minimum signal (default about −82 dBm). At a station or in a large building the same name comes from many access points, often all weak; one scan a bit weaker and the network is skipped. Move closer to an access point, or choose a lower *Weakest signal to connect to* on the page. Weak links are slow and drop often.
- **Not heard on 2.4 GHz, only on 5 GHz:** scan and tap **Allow 5 GHz and connect**, or tick *Also use 5 GHz networks for the uplink* under *Options*.
- **Not in range:** check the name. Network names are case-sensitive: `Cafe-Guest` and `cafe guest` are two different networks.
- **⚠ Looks like a saved name but is spelled differently:** that is someone else's network, sometimes set up on purpose to catch the users of the real one. Do not connect to it unless you know whose it is.

For the details, Travelmate's debug log: `uci set travelmate.global.trm_debug=1; uci commit travelmate; /etc/init.d/travelmate restart`, then `logread -e trm-` shows every access point it heard, with its quality and the minimum (`quality(min/scan)`). The quality is `2 × (dBm + 100)` percent.

**The slide switch does nothing.**
Set up the VPN first: **TravelWrt ➔ Tunnels ➔ WireGuard** (paste the WireGuard configuration of your provider). Then check `travelwrt-switch status` and `logread -e travelwrt-switch`. The `wg0` interface must exist, or set another name in `/etc/config/travelwrt`. If the position is read the wrong way round, set `invert` to `1`; if the position after boot is wrong, set `boot_level`. The defaults fit the Mango 2 ([#6](../../../issues/6)).

**The tunnel does not start although the switch is on.**
The tunnel waits for a working uplink (default route and a ping to `probe_host`, 1.1.1.1 by default). On hotel Wi-Fi you have to log in to the captive portal first (see above). `travelwrt-switch status` shows what is missing. If your network blocks ping, set `probe_host` to a host that answers.

**Travelmate and the switch both control the tunnel.**
Let only the switch do it: leave Travelmate's VPN option off.

**Can I get 25 dBm like GL's firmware?**
Opt-in, see [TX power](09-tx-power.md). Check your country's rules first; the regulatory limit still applies and exceeding it is your responsibility.

**How do I see which version is installed?**
The footer of the web interface names the base: *openwrt-mango2 v… (based on OpenWrt …)*, linked to its release. The tile **Router** on the start page shows the release of the installed packages (also after `apk upgrade`; the image's below it when they differ) and says *Update available* when a newer one is out. On the shell: `cat /usr/share/travelwrt/version/*.version` (the packages), `cat /etc/mg1300_version` (the image as flashed; the online upgrade compares this one), `cat /etc/apk/repositories.d/mango2.list` (the openwrt-mango2 release), `cat /etc/openwrt_release`.

**The router is bricked / does not boot.**
[U-Boot web recovery](03-flash.md#if-the-router-does-not-boot-u-boot-web-recovery) does not depend on the installed firmware. The boot loader and the `factory` data are never written by the OpenWrt image; they are in your [backup](01-backup.md).

**Where do I report problems?**
[Issues](../../../issues). Include the output of `mg1300-selftest`, `cat /etc/mg1300_version /usr/share/travelwrt/version/*.version` and the relevant `logread` lines.
