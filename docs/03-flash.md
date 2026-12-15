# 3. Flash it

Before you start: the [backup](01-backup.md) is done, the image is [downloaded and checked](02-download.md) (checksum **and** signature), and your computer is connected to a **LAN port** of the router by cable (not Wi-Fi). Do not power the router off while it flashes.

## First flash from GL's firmware

The image has the same board name and compatibility version as GL's firmware, so GL's own upgrade function accepts it. This is the way every unit gets its first image: all releases of this repository are signed and already contain the signing key, so nothing has to be prepared on the router. This path is described by the original project; it has not been repeated for this repository's images yet.

**Option A, GL admin panel:** **System ➔ Upgrade ➔ Local Upgrade**, choose `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin`, **untick "Keep Settings"**, start.

**Option B, SSH** (shows errors, recommended):

```sh
$ scp -O openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin root@192.168.8.1:/tmp/
$ ssh root@192.168.8.1
# sysupgrade -T /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
# sysupgrade -n /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
```

`-T` only tests the image and must print nothing. `-n` throws GL's settings away, which is what you want: they do not carry over. `scp -O` is needed because the router has no SFTP server.

**After flashing:** wait three to five minutes. The router comes back on **`192.168.8.1`** as plain OpenWrt. Set your computer to DHCP and open `http://192.168.8.1` (LuCI), or `ssh root@192.168.8.1`. There is no root password yet, and until you set one **SSH and LuCI let anyone in the LAN log in without a password** (Wi-Fi is off by default, so this means whoever is on the cable): set one first (**System ➔ Administration**, or `passwd`), then add your SSH public key there if you want key login. If Wi-Fi is not visible, enable it under **Network ➔ Wireless**.

**LED sequence** (blue LED `blue:run`, observed on a Mango 2 after the flash and the restart): fast blinking in the first seconds (the failsafe window, see [below](#openwrts-own-failsafe-mode)), then slower blinking while the system starts, then steady **on** when it is up. The white LED stays off until a WireGuard tunnel is up. The OpenWrt boot states behind this are the same as on other routers; the exact timing was not measured.

Then continue with [4. Test it](04-test.md).

## Updating an installed system

```sh
$ scp -O openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin root@192.168.8.1:/tmp/
$ ssh root@192.168.8.1
# sysupgrade -T /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
# sysupgrade -l | head -30                 # what will be kept
# sysupgrade -v /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
```

Or in LuCI: **System ➔ Backup / Flash Firmware ➔ Flash new firmware image**. Check checksum and signature of the download first, as on the [download page](02-download.md#check-the-download); `sysupgrade` itself does not check the signature.

LuCI then shows the size and checksums of the upload (compare the SHA256 with `sha256sums` of the release) and three choices:

| Choice | Update from an earlier build of this image | Fresh start (or the first flash coming from GL's firmware through LuCI) |
|---|---|---|
| **Keep settings and retain the current configuration** | **tick** | untick (same as `sysupgrade -n`) |
| **Skip from backup files that are equal to those in /rom** | leave unticked; it only makes the settings backup smaller | not shown |
| **Include in backup a list of current installed packages** | tick only if you added packages with `apk`; the list ends up in `/etc/backup/installed_packages.txt` and you reinstall them from it after the update. Kernel modules come from the release's `kmods-<tag>.tar.gz`, not from the official feed | not shown |

Then **Continue**; the router reboots on its own after three to five minutes. Do not power it off before.

What is kept: everything in `/etc/config` (WireGuard keys and peers are in `/etc/config/network`), the files listed in `/lib/upgrade/keep.d/mg1300` (`/root/`, `/etc/wireguard/`, `/etc/travelmate/`, crontabs, `rc.local`, `hosts`, `screenrc`, `profile.d`) and the OpenWrt defaults (SSH keys, passwords). **Not kept:** packages you installed afterwards with `apk` (add them to `configs/packages.txt` and rebuild instead). The list belongs to the image that is running, so new entries apply from the next upgrade on. Make a settings backup first: `sysupgrade -b /tmp/backup.tar.gz` and copy it off the router. Use it only on OpenWrt, never on GL's firmware.

The online upgrade in LuCI (**System ➔ Online Upgrade**) is switched off in the image by default; how to switch it on and how it checks the signature is described in [in-firmware upgrades](10-online-upgrade.md).

## If the router does not boot: U-Boot web recovery

GL's boot loader (U-Boot 2025.04-rc3 on the unit that was tested) has a built-in recovery web page. It does not depend on the firmware, so it also works with an empty flash. Reaching the page was tried on a Mango 2 with GL's firmware 4.11.2; **nothing was uploaded**, so the flashing step itself is not verified.

1. Set your computer to a fixed address, e.g. `192.168.1.2/255.255.255.0`, cable in a LAN port, Wi-Fi on the computer off.
2. Unplug the power. Hold the **reset** button.
3. Plug the power in, keep holding until the LED pattern changes (the blue LED blinks, then the white LED stays on), then let go. On the tested unit the white LED was on and the page answered; the blue blinking was seen but not counted, so the "seven times" of the original project is not confirmed.
4. Open `http://192.168.1.1`. The page is titled **Firmware update**: choose the file, click **Upload**, then the page shows the **size and MD5** of what it received, and an **Update** button starts the flashing.

**Check the MD5.** Compare it with `md5sum` of your file before you click **Update**. The page itself says "you can upload whatever you want, so be sure that you choose proper firmware image for your device": it does not check that the file is for this router, so choose the file carefully. The boot loader gives no DHCP address; the fixed one is needed.

**Check that you really talk to the router.** When the router loses power, the Ethernet port goes down briefly, and a network manager may then drop your fixed address and fall back to DHCP. `192.168.1.1` can then be answered by another device in your network (a different router at the same address) through your default route. Look at `ip -br addr` (or your system's network panel) after the power-up: the fixed address must still be there, and `ip route get 192.168.1.1` must name the cable port. The recovery page is the right one only if its title is *Firmware update* and `http://192.168.1.1/version` prints a U-Boot version.

Which file to upload: GL's own firmware image works by design. This project's `sysupgrade.bin` has **not been verified on hardware** with this page.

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
