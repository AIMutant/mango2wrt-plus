# 3. Flash it

Before you start: the [backup](01-backup.md) is done, the image is [downloaded and checked](02-download.md) (checksum **and** signature), and your computer is connected to a **LAN port** of the router by cable (not Wi-Fi). Do not power the router off while it flashes.

> [!TIP]
> **You have a Mango 2 (GL-MG1300)?** There are [two ways](#two-ways-to-install). **A:** flash plain **[openwrt-mango2](https://github.com/AIMutant/openwrt-mango2)** and let the [installer](#way-a-the-installer) add what you choose. **B:** flash the TravelWrt image (`mango2-travelwrt.bin`, also from the releases of openwrt-mango2). Both are flashed the same way, below; only the file differs ([download](02-download.md#from-a-release-recommended)), and the address afterwards: openwrt-mango2 comes up on **`192.168.1.1`**, the TravelWrt image on **`192.168.8.1`**. Another router with OpenWrt 25.12: no flash, [the installer only](#on-other-travel-routers).

## First flash from GL's firmware

The image has the same board name and compatibility version as GL's firmware, so GL's own upgrade function accepts it. This is the way every unit gets its first image: all releases of openwrt-mango2 are signed and both images already contain the signing key, so nothing has to be prepared on the router. This path is described by the original project; it has not been repeated with these images yet.

**Option A, GL admin panel:** **System ➔ Upgrade ➔ Local Upgrade**, choose the file you downloaded (`mango2-travelwrt-<version>.bin` or `mango2-openwrt-<version>.bin`), **untick "Keep Settings"**, start.

**Option B, SSH** (shows errors, recommended):

```sh
$ IMG=mango2-travelwrt-v25.12.7-mango2.4.bin   # the file you downloaded and checked
$ scp -O "$IMG" root@192.168.8.1:/tmp/image.bin
$ ssh root@192.168.8.1
# sysupgrade -T /tmp/image.bin
# sysupgrade -n /tmp/image.bin
```

`-T` only tests the image and must print nothing. `-n` throws GL's settings away, which is what you want: they do not carry over. `scp -O` is needed because the router has no SFTP server.

**After flashing:** wait three to five minutes. The router comes back on **`192.168.8.1`** with the TravelWrt image, on **`192.168.1.1`** with openwrt-mango2 (OpenWrt's default). Set your computer to DHCP and open `http://192.168.8.1` (or `http://192.168.1.1`) in the browser (LuCI), or `ssh root@` that address. There is no root password yet, and until you set one **SSH and LuCI let anyone in the LAN log in without a password**: set one first (**System ➔ Administration**, or `passwd`), then add your SSH public key there if you want key login.

**Without a cable (TravelWrt image only):** after a fresh flash the router sends a Wi-Fi of its own for **15 minutes**:

| Setting | Value |
|---|---|
| Name | `TravelWrt-XXXX`, `XXXX` = the last four digits of the MAC address on the router's label; `Mango2-XXXX` on images with TravelWrt up to `v25.12.7-mg1300.6-rc1` |
| Password | `TravelWrt` (WPA2); images up to `v25.12.7-mg1300.4`: `mango2setup` |
| Then | `http://192.168.8.1` ➔ **TravelWrt ➔ My Wi-Fi**: the admin password, Wi-Fi name, a Wi-Fi password of your own and the country in one step, then **Save & Apply** at the bottom; over Wi-Fi, connect again to the new name within 90 seconds, or the router takes the Wi-Fi settings back |

> [!WARNING]
> The password is public, and root has no password yet: **whoever is in radio range in these minutes can log in to the router**. Set it up right away, best where no stranger is near.

So the first Wi-Fi is meant for the first minutes only: after 15 minutes it switches off, and after each restart it is on again for 15 minutes, until you give it a Wi-Fi password of your own (*My Wi-Fi* insists on one and does not take `TravelWrt`, nor `mango2setup`, the password up to `v25.12.7-mg1300.4`); then it is your Wi-Fi and stays on. Once root has a password, a Wi-Fi still on the public password is switched off for good at the next restart (not while the Wi-Fi of your own, saved on *My Wi-Fi*, waits to be applied: then after five more starts). Ended by hand: `/usr/libexec/travelwrt-first-wifi off`. It never appears after a flash with *Keep settings*, on openwrt-mango2 (plain OpenWrt: Wi-Fi off, cable) or with the installer (which needs a root password). Missed the 15 minutes: unplug and plug in again. If Wi-Fi is not visible later, enable it under **Network ➔ Wireless**.

**LED sequence** (blue LED `blue:run`, observed on a Mango 2 after the flash and the restart): fast blinking in the first seconds (the failsafe window, see [below](#openwrts-own-failsafe-mode)), then slower blinking while the system starts, then steady **on** when it is up. With the TravelWrt image the LEDs then show the [state](17-more-functions.md#leds): white blinking without internet, white on when online, blue once a VPN is up. The OpenWrt boot states behind this are the same as on other routers; the exact timing was not measured.

Then continue with [4. Test it](04-test.md); with openwrt-mango2, first [the installer](#way-a-the-installer).

## Two ways to install

| Step | **A: plain openwrt-mango2 and the installer** | **B: the TravelWrt image** |
|---|---|---|
| Flash | `mango2-openwrt.bin` of [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2/releases) (plain OpenWrt for the Mango 2, [download](02-download.md#from-a-release-recommended)), as above; then on `192.168.1.1` | `mango2-travelwrt.bin` of the same release, as above; then on `192.168.8.1` |
| Then | `install.sh` asks what you want and installs it with `apk` | nothing: everything is built in |
| You get | what you choose: everything, or only the theme, the start page, the capture page; USB tethering, USB storage, tools | everything, LAN on `192.168.8.1` |
| Other routers | yes, on OpenWrt 25.12 ([below](#on-other-travel-routers)) | no, the image is for the Mango 2 |
| Updates | `apk upgrade`; a new image of openwrt-mango2 needs the installer again, unless you chose everything (then the online upgrade offers the TravelWrt images) | `apk upgrade` and the online upgrade |

Both end with the same packages from the same feed. A router that runs openwrt-mango2 already needs only way A.

## Way A: the installer

After the flash of openwrt-mango2: open `http://192.168.1.1`, set a root password under **System ➔ Administration** (the installer refuses to run without one), and give the router an uplink: a cable from your home router in the **WAN** port is the easiest (a Wi-Fi uplink is set up under **Network ➔ Wireless ➔ Scan**). Then, over SSH (`ssh root@192.168.1.1`):

```sh
# wget -O /tmp/install.sh https://aimutant.github.io/travelwrt/install.sh
# sh /tmp/install.sh
```

During the installation you select the packages you need. The installer shows the memory (RAM) that is available on the router and how much each part needs. Enter takes the answer in capitals.

| Question | What it installs | Memory when idle |
|---|---|---|
| **Everything of TravelWrt** | start page, VPN switch, Travelmate, failover, theme, capture; on the Mango 2 also the online upgrade to the TravelWrt images (`travelwrt-mango2`) | about 5 MB |
| or one by one: **start page and functions** | `luci-app-travelwrt` with the services for Travelmate, failover, the switch and the traffic per device | about 5 MB |
| **theme** | `luci-theme-controlroom` | none |
| **capture page** | `luci-app-travelwrt-sniffer` with `tcpdump` | none until you record |
| **USB tethering** | kernel modules for Android and iPhone, `usbmuxd` | less than 1 MB; 2 MB more with an iPhone connected |
| **USB storage** | kernel modules for sticks and SSDs with ext4, FAT and exFAT | about 1 MB |
| **Tools** | `screen`, `iperf3`, `htop`, `nano` | none until you use them |
| **dnsmasq-full** | replaces `dnsmasq`; needed for the [VPN exceptions](17-more-functions.md#vpn-exceptions) by domain | about the same as `dnsmasq` |
| **LAN address 192.168.8.1** | no package: changes the address as in the image (default: keep yours; you reconnect afterwards) | – |

The figures were measured on a Mango 2 (128 MB of RAM): the memory of the services themselves and of the kernel modules. Other routers can differ. If less than 16 MB would stay available, the installer says so. The optional packages for [more tunnels](23-tunnels.md#packages) and [Tor](22-tor.md) are installed later under **System ➔ Software**; Tor needs 23 to 33 MB.

Before it changes anything, the installer shows a summary and asks for confirmation. It writes the key of the feed to `/etc/apk/keys/mango2wrt-plus.pem` (the same file as [`rootfs/etc/apk/keys/mango2wrt-plus.pem`](../rootfs/etc/apk/keys/mango2wrt-plus.pem)) and the feed to `/etc/apk/repositories.d/mango2-plus.list`, runs `apk update` and `apk add`, and asks you to restart. Options: `-y` takes the defaults without questions, `-n` only shows what it would do, `-r` uses the feed of release candidates. If a step fails, it stops and says what it changed so far; the release source of openwrt-mango2 comes back if the packages do not install. On another router it works too, see [below](#on-other-travel-routers). Run again on a router with TravelWrt up to v25.12.7-mg1300.2, it also moves the packages to their [new names](18-packages-in-detail.md#earlier-package-names).

What happens at the install: the first-boot scripts of the packages run once and only add what is missing: the radios get the names `radio_2g`/`radio_5g`, Travelmate, failover, the tethering interface and the tunnel LED are set up, the theme becomes Control Room. Your network, Wi-Fi and passwords stay. *Not verified on hardware* yet on a router with plain openwrt-mango2; reports are welcome.

### On other travel routers

The functions are shell scripts, LuCI pages and settings, not tied to the Mango 2: the installer runs on any router with OpenWrt 25.12 (and `apk`), for example a GL.iNet Beryl AX or Slate, and offers the same as on the Mango 2 except the online upgrade, which flashes images of the Mango 2 (`travelwrt-mango2`). That router keeps its own way of updates (OpenWrt's images for it, `apk upgrade` for these packages). Differences:

- **Slide switch:** GL.iNet routers report their switch as `BTN_0`, as the Mango 2 does, so it controls the VPN the same way. On other devices `BTN_0` may be another button: there the switch starts with no function; choose one under **TravelWrt ➔ Tunnels ➔ Switch & kill switch** if your router has a switch.
- **LEDs:** the [LEDs by state](17-more-functions.md#leds) start switched off: choose which LEDs are 1 and 2 under **TravelWrt ➔ More functions ➔ LEDs** and switch them on.
- **Parts:** after the install the router is checked once for a slide switch, LEDs and a USB 3 port; pages show only what was found. **TravelWrt ➔ More functions ➔ Router** shows the result and switches each part on or off; a part that is not found: [hardware support request](../../../issues/new?template=hardware_support.yml) ([details](17-more-functions.md#parts-of-this-router)).
- **Kernel modules** (USB tethering, USB storage, WireGuard) come from OpenWrt's feed and fit OpenWrt's images (and openwrt-mango2, whose kernel is OpenWrt's); on a self-built image with a kernel of its own, use its own feed.
- **Mango 2 only:** `mg1300-selftest`, `mg1300-hwtest`, `mg1300-usb-power` (openwrt-mango2) and the online upgrade.

Not tested on another router yet; reports are welcome ([hardware test report](../../../issues/new?template=hardware_test.yml)).

By hand, without the script: the key and the feed as above, then `apk update`, `apk del mango2-release && apk add travelwrt-mango2` (or single packages such as `luci-theme-controlroom`). On a router with TravelWrt up to v25.12.7-mg1300.2, run `apk upgrade` first: the packages had [other names](18-packages-in-detail.md#earlier-package-names) then.

## Updating an installed system

There are two ways to update. For TravelWrt itself, updating the packages is enough. A new image is only needed for a new OpenWrt release, a new kernel or new drivers.

| | Update the packages | Install a new image |
|---|---|---|
| Use it for | new versions of TravelWrt and of OpenWrt's packages | a new OpenWrt release, kernel or drivers |
| How | `apk update && apk upgrade`, or **System ➔ Software** | [online upgrade](10-online-upgrade.md), or [flash the image](#a-new-image) |
| Duration | about a minute, usually without a restart | a download of about 14 MB and a restart |
| Your settings | kept | kept with *Keep settings* |
| Packages you added | kept | removed, [install them again](14-sniffing.md#5-what-survives-a-firmware-update) |

Both can be combined in any order. On the start page the tile **Router** shows the installed version; on the shell it is `apk list -I travelwrt-mango2`. After an update of the packages the online upgrade can still offer an image with the same version: it contains the same functions, but a newer base system.

### The rename from mg1300 to travelwrt

From `v25.12.7-travelwrt.7` the internal names carry the name of the project ([#303](../../../issues/303)). `mg1300` stays where it means the router. An update takes your settings, tunnel profiles and keys over by itself (`travelwrt-migrate`); Wi-Fi names, passwords and addresses stay as they are.

**Make a backup before the update** (**System ➔ Backup / Flash Firmware ➔ Generate archive**), and update all packages together: `apk upgrade`.

| Up to `-mg1300.6` | From `-travelwrt.7` |
|---|---|
| commands `mg1300-guest`, `mg1300-vpn`, … | `travelwrt-guest`, `travelwrt-vpn`, … (the old names still work for this OpenWrt series and print a hint) |
| services `/etc/init.d/mg1300-*` | `/etc/init.d/travelwrt-*` |
| `/etc/config/mg1300` | `/etc/config/travelwrt` (the old file stays) |
| `/etc/mg1300-tunnel/` | `/etc/travelwrt-tunnel/` |
| nftables tables `mg1300_killswitch`, … | `travelwrt_killswitch`, … |
| environment variables `MG1300_*` | `TRAVELWRT_*` |

Change the names in your own scripts, `/etc/rc.local`, SSH shortcuts and in `ubus` or `uci` calls. Old LuCI addresses lead to the new pages.

**The way back** to `-mg1300.6`: install that release's image *without* keeping the settings, then restore the backup from before the update. *Not yet verified on hardware.*

### A new image

```sh
$ IMG=mango2-travelwrt-v25.12.7-mango2.4.bin   # the file you downloaded and checked
$ scp -O "$IMG" root@192.168.8.1:/tmp/image.bin
$ ssh root@192.168.8.1
# sysupgrade -T /tmp/image.bin
# sysupgrade -l | head -30                 # what will be kept
# sysupgrade -v /tmp/image.bin
```

Or in LuCI: **System ➔ Backup / Flash Firmware ➔ Flash new firmware image**. Check checksum and signature of the download first, as on the [download page](02-download.md#check-the-download); `sysupgrade` itself does not check the signature.

LuCI then shows the size and checksums of the upload (compare the SHA256 with `sha256sums` of the release) and three choices:

| Choice | Update from an earlier build of this image | Fresh start (or the first flash coming from GL's firmware through LuCI) |
|---|---|---|
| **Keep settings and retain the current configuration** | **tick** | untick (same as `sysupgrade -n`) |
| **Skip from backup files that are equal to those in /rom** | leave unticked; it only makes the settings backup smaller | not shown |
| **Include in backup a list of current installed packages** | tick only if you added packages with `apk`; the list ends up in `/etc/backup/installed_packages.txt` and you reinstall them from it after the update; kernel modules come from OpenWrt's feed | not shown |

Then **Continue**; the router reboots on its own after three to five minutes. Do not power it off before.

What is kept: everything in `/etc/config` (WireGuard keys and peers are in `/etc/config/network`), the files listed in `/lib/upgrade/keep.d/travelwrt` (`/root/`, `/etc/wireguard/`, `/etc/travelmate/`, crontabs, `rc.local`, `hosts`, `screenrc`, `profile.d`) and the OpenWrt defaults (SSH keys, passwords). **Not kept:** packages you installed afterwards with `apk` (add them to `configs/packages.txt` and rebuild instead). The list belongs to the image that is running, so new entries apply from the next upgrade on. Make a settings backup first: `sysupgrade -b /tmp/backup.tar.gz` and copy it off the router. Use it only on OpenWrt, never on GL's firmware.

The online upgrade in LuCI (**System ➔ Updates**) is switched off in the image by default; how to switch it on and how it checks the signature is described in [in-firmware upgrades](10-online-upgrade.md).

## If the router does not boot: U-Boot web recovery

GL's boot loader (U-Boot 2025.04-rc3 on the unit that was tested) has a built-in recovery web page. It does not depend on the firmware, so it also works with an empty flash. Reaching the page was tried on a Mango 2 with GL's firmware 4.11.2; **nothing was uploaded**, so the flashing step itself is not verified.

1. Set your computer to a fixed address, e.g. `192.168.1.2/255.255.255.0`, cable in a LAN port, Wi-Fi on the computer off.
2. Unplug the power. Hold the **reset** button.
3. Plug the power in, keep holding until the LED pattern changes (the blue LED blinks, then the white LED stays on), then let go. On the tested unit the white LED was on and the page answered; the blue blinking was seen but not counted, so the "seven times" of the original project is not confirmed.
4. Open `http://192.168.1.1`. The page is titled **Firmware update**: choose the file, click **Upload**, then the page shows the **size and MD5** of what it received, and an **Update** button starts the flashing.

**Check the MD5.** Compare it with `md5sum` of your file before you click **Update**. The page itself says "you can upload whatever you want, so be sure that you choose proper firmware image for your device": it does not check that the file is for this router, so choose the file carefully. The boot loader gives no DHCP address; the fixed one is needed.

**Check that you really talk to the router.** When the router loses power, the Ethernet port goes down briefly, and a network manager may then drop your fixed address and fall back to DHCP. `192.168.1.1` can then be answered by another device in your network (a different router at the same address) through your default route. Look at `ip -br addr` (or your system's network panel) after the power-up: the fixed address must still be there, and `ip route get 192.168.1.1` must name the cable port. The recovery page is the right one only if its title is *Firmware update* and `http://192.168.1.1/version` prints a U-Boot version.

Which file to upload: GL's own firmware image works by design. `mango2-openwrt.bin` and `mango2-travelwrt.bin` have **not been verified on hardware** with this page.

If the web page does not show, try another cable or LAN port, wait a few seconds longer before releasing reset, and make sure Wi-Fi on the computer is off. To leave the recovery without flashing, unplug the power and plug it in again without holding reset; the router starts normally.

## OpenWrt's own failsafe mode

If OpenWrt boots but a wrong setting locks you out: power on and press the reset button while the blue LED blinks fast. The router then starts with default settings and an SSH/telnet shell on `192.168.1.1` (failsafe always uses this address, not the one above), without loading `/etc/config`. Repair the setting, or run `firstboot -y && reboot` to reset to defaults (this erases your settings).

## Going back to GL's firmware

Easiest: U-Boot web recovery (above) with the official image you saved in the backup step. From a running OpenWrt, `sysupgrade -n -F gl-firmware.bin` should also work because the board names match; **not verified on hardware**, and `-F` skips the checks, so use the recovery page if in doubt.

Restoring the `factory` partition is only needed if the Wi-Fi calibration or the MAC addresses are broken. It rewrites the unit's identity, so double-check the file first:

```sh
# mtd write /tmp/mtd2.bin factory
```

Do not do this with a dump from another router.
