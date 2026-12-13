Unofficial community build of OpenWrt @OPENWRT_REF@ for the GL.iNet GL-MG1300 (Mango 2). Flashing replaces the firmware of your router and you do it at your own risk.

What is verified on a real unit and what is still open is kept up to date in the [status list of the README](https://github.com/AIMutant/mg1300_vanilla-openwrt#status) and in the [open issues](https://github.com/AIMutant/mg1300_vanilla-openwrt/issues).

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
4. **Test it** with `mg1300-selftest` and [4. Test it](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/04-test.md).

**If something goes wrong:** [U-Boot web recovery and the way back to GL's firmware](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/03-flash.md#if-the-router-does-not-boot-u-boot-web-recovery) (hold reset while powering on, page at `192.168.1.1`).

## Files

| File | Use |
|---|---|
| `…-squashfs-sysupgrade.bin` | **flash this** (first flash and updates) |
| `…-initramfs-kernel.bin` | kernel that runs from RAM, for developers |
| `….manifest` | list of the packages in the image |
| `sha256sums`, `sha256sums.sig` | checksums of every file here and their signature (usign) |
| `kmods-@TAG@.tar.gz` | the kernel modules and packages of this build, for drivers that are not in the image. They only fit this image's own kernel; the official feed's modules do not. Install: see the `README.txt` inside |
| `build-info-@TAG@.tar.gz` | how this build was made: OpenWrt commit and feeds, configuration, patches with checksums, package lists |

Everything is documented in the [README](https://github.com/AIMutant/mg1300_vanilla-openwrt#readme) and the [docs](https://github.com/AIMutant/mg1300_vanilla-openwrt/blob/main/docs/README.md).
