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

**After flashing:** wait three to five minutes. The router comes back on **`192.168.1.1`** as plain OpenWrt. Set your computer to DHCP and open `http://192.168.1.1` (LuCI), or `ssh root@192.168.1.1`. There is no root password yet: set one first (**System ➔ Administration**, or `passwd`). If Wi-Fi is not visible, enable it under **Network ➔ Wireless**.

Then continue with [4. Test it](04-test.md).

## Updating an installed system

```sh
$ scp -O openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin root@192.168.1.1:/tmp/
$ ssh root@192.168.1.1
# sysupgrade -T /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
# sysupgrade -l | head -30                 # what will be kept
# sysupgrade -v /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
```

Or in LuCI: **System ➔ Backup / Flash Firmware ➔ Flash new firmware image**. Check checksum and signature of the download first, as on the [download page](02-download.md#check-the-download); `sysupgrade` itself does not check the signature.

What is kept: everything in `/etc/config` (WireGuard keys and peers are in `/etc/config/network`), the files listed in `/lib/upgrade/keep.d/mg1300` (`/root/`, `/etc/wireguard/`, `/etc/travelmate/`, crontabs, `rc.local`, `hosts`, `screenrc`, `profile.d`) and the OpenWrt defaults (SSH keys, passwords). **Not kept:** packages you installed afterwards with `apk` (add them to `configs/packages.txt` and rebuild instead). The list belongs to the image that is running, so new entries apply from the next upgrade on. Make a settings backup first: `sysupgrade -b /tmp/backup.tar.gz` and copy it off the router. Use it only on OpenWrt, never on GL's firmware.

The online upgrade in LuCI (**System ➔ Online Upgrade**) is switched off in the image by default; how to switch it on and how it checks the signature is described in [in-firmware upgrades](10-online-upgrade.md).

## If the router does not boot: U-Boot web recovery

GL's boot loader has a built-in recovery web page. It does not depend on the firmware, so it also works with an empty flash.

1. Unplug the power. Hold the **reset** button.
2. Plug the power in, keep holding until the LED pattern changes (on the MG1300: the blue LED blinks seven times, then the white LED stays on), then let go.
3. Set your computer to a fixed address, e.g. `192.168.1.2/255.255.255.0`, cable in a LAN port.
4. Open `http://192.168.1.1` and upload the file.

Which file the page accepts: GL's own firmware image works by design. Whether it accepts this project's `sysupgrade.bin` has **not been verified on hardware**; try it, GL's boot loader checks the file and refuses a wrong one.

If the web page does not show, try another cable or LAN port, wait a few seconds longer before releasing reset, and make sure Wi-Fi on the computer is off.

## OpenWrt's own failsafe mode

If OpenWrt boots but a wrong setting locks you out: power on and press the reset button while the blue LED blinks fast. The router then starts with default settings and an SSH/telnet shell on `192.168.1.1`, without loading `/etc/config`. Repair the setting, or run `firstboot -y && reboot` to reset to defaults (this erases your settings).

## Going back to GL's firmware

Easiest: U-Boot web recovery (above) with the official image you saved in the backup step. From a running OpenWrt, `sysupgrade -n -F gl-firmware.bin` should also work because the board names match; **not verified on hardware**, and `-F` skips the checks, so use the recovery page if in doubt.

Restoring the `factory` partition is only needed if the Wi-Fi calibration or the MAC addresses are broken. It rewrites the unit's identity, so double-check the file first:

```sh
# mtd write /tmp/mtd2.bin factory
```

Do not do this with a dump from another router.
