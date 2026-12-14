Unofficial community build of OpenWrt @OPENWRT_REF@ for the GL.iNet GL-MG1300 (Mango 2). Flashing replaces the firmware of your router and you do it at your own risk.

## Quick how-to (first flash from GL's firmware)

1. **Back up first**, in particular the `factory` partition (Wi-Fi calibration and MAC addresses, it cannot be recreated): [1. Backup](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/01-backup.md). Keep GL's own firmware image for the way back.
2. **Download and verify** ([2. Download](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/02-download.md)):

   ```sh
   gh release download @TAG@ -R AIMutant/mg1300_vanilla-openwrt -p '*sysupgrade.bin' -p sha256sums -p sha256sums.sig
   sha256sum -c sha256sums --ignore-missing
   usign -V -m sha256sums -p mg1300.pub -x sha256sums.sig     # key: rootfs/etc/gl-upgrade.d/mg1300.pub in the repository
   ```

3. **Flash** ([3. Flash it](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/03-flash.md)): cable in a LAN port, then

   ```sh
   scp -O openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin root@192.168.8.1:/tmp/
   ssh root@192.168.8.1 sysupgrade -T /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin   # prints nothing
   ssh root@192.168.8.1 sysupgrade -n /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
   ```

   Do not power off for three to five minutes. The router comes back on **`192.168.8.1` without a root password**: set one first.
   In LuCI instead: **System ➔ Backup / Flash Firmware ➔ Flash new firmware image**, compare the SHA256 shown with `sha256sums`; untick *Keep settings* for this first flash.
4. **Test it** with `mg1300-selftest` and [4. Test it](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/04-test.md).

## Updating from an earlier build of this image

**System ➔ Backup / Flash Firmware ➔ Flash new firmware image** (or `sysupgrade` without `-n`). Compare the SHA256 that LuCI shows with `sha256sums`, then: **tick** *Keep settings*, leave *Skip from backup files that are equal to those in /rom* unticked, tick *Include … installed packages* only if you added packages with `apk` (reinstall them from `/etc/backup/installed_packages.txt` afterwards). Details: [3. Flash it](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/03-flash.md#updating-an-installed-system).

**Online upgrade from rc4 to rc7:** these say "No release found in the list" ([#109](https://github.com/AIMutant/mg1300_vanilla-openwrt/issues/109)). Ask for this release by its name instead: `gl-upgrade flash --tag @TAG@` (keeps the settings), or flash it by hand as above. From this release on the online upgrade works again.

**If something goes wrong:** [U-Boot web recovery and the way back to GL's firmware](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/03-flash.md#if-the-router-does-not-boot-u-boot-web-recovery) (hold reset while powering on, page at `192.168.1.1`).

## Files

@FILES@

Everything is documented in the [README](https://github.com/AIMutant/mg1300_vanilla-openwrt#readme) and the [docs](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/README.md).
