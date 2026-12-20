# 2. Get the new firmware

Images are built by GitHub Actions from this repository. The repository is public, so releases can be downloaded without a login.

## From a release (recommended)

Releases exist for tagged builds (`v25.12.7-mg1300.N`) and contain the images, a checksum file and the signature of that file. Every release is signed:

- Web: **Releases ➔ the newest version ➔ Assets**, download `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade-<tag>.bin` (the tag of the release in the name, for example `...-sysupgrade-v25.12.7-mg1300.1-rc1.bin`; releases up to v25.12.6-mg1300.2-rc19 have only the name without it; the same image without the tag is there for the online upgrade), `sha256sums` and `sha256sums.sig`.
- GitHub CLI:

  ```sh
  $ gh release download v25.12.7-mg1300.1 -R AIMutant/mango2wrt-plus -p '*sysupgrade-v*.bin' -p sha256sums -p sha256sums.sig
  ```

  Replace the tag with the one you want; `gh release list -R AIMutant/mango2wrt-plus` shows them all.

**Release candidates:** a tag like `v25.12.7-mg1300.1-rc1` is a test build for an upcoming `v25.12.7-mg1300.1`. It is marked as a **pre-release**, so it does not show up as "Latest" and the online upgrade never offers it. Use it when you want to help testing; for everyday use take the newest release without `-rc`.

## From a workflow run (builds of `main`)

**Actions ➔ Build ➔ a green run ➔ Artifacts ➔ `openwrt-gl-mg1300`**, a zip with the same files. Artifacts are kept for 90 days. With the CLI:

```sh
$ gh run list -R AIMutant/mango2wrt-plus -w Build -s success -L 3
$ gh run download <run-id> -R AIMutant/mango2wrt-plus -n openwrt-gl-mg1300
```

Only use runs that finished green. A run builds from the repository state at that commit; look at the commit if you want to know what is in it.

## Check the download

```sh
$ sha256sum -c sha256sums --ignore-missing      # macOS: shasum -a 256 -c sha256sums
```

It must print `OK` for the `.bin`. This protects against a broken download only: the checksum file comes from the same release as the image.

### Check the signature

The signature protects against a changed release or a taken-over account ([#4](../../../issues/4)). `sha256sums` is signed with the project's `usign` key; the public key is in the repository as [`rootfs/etc/gl-upgrade.d/mg1300.pub`](../rootfs/etc/gl-upgrade.d/mg1300.pub):

```
untrusted comment: mg1300 release key
RWTqUSSM/wwU802H3oYStX7slHWwHzjRqAOumSXYorpagiblX9wpsdlV
```

`usign` is part of every OpenWrt system (including GL's firmware); on another computer build it from [openwrt/usign](https://git.openwrt.org/?p=project/usign.git). Copy the three files and the key to a folder and run:

```sh
$ usign -V -m sha256sums -p mg1300.pub -x sha256sums.sig && echo signature OK
```

Then the `sha256sum -c` above. Both must pass. Compare the key line with the one printed here, taken from an earlier version of this page, not from the same download. Images built from this release trust exactly this key for the online upgrade ([in-firmware upgrades](10-online-upgrade.md#signed-releases)).

## Modular: openwrt-mango2

For [way A](03-flash.md#two-ways-to-install) (plain OpenWrt for the Mango 2, then the installer) download the image of **[openwrt-mango2](https://github.com/AIMutant/openwrt-mango2/releases)** instead. The file has the same name, `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin`; take it with `sha256sums` and `sha256sums.sig` of the same release:

```sh
$ gh release download v25.12.7-mango2.1 -R AIMutant/openwrt-mango2 -p '*sysupgrade.bin' -p sha256sums -p sha256sums.sig
```

Check it as above, with the key of openwrt-mango2 ([`mango2.pub`](https://github.com/AIMutant/openwrt-mango2/blob/main/package/mango2/mango2-release/files/etc/gl-upgrade.d/mango2.pub)) instead of `mg1300.pub`:

```
untrusted comment: mango2wrt release key
RWR3n7l55r1iBQaPWfjKMhFmgIxalNJSoMBb4UxK7PrsT55f3TrtpJFb
```

```sh
$ usign -V -m sha256sums -p mango2.pub -x sha256sums.sig && echo signature OK
```

On a router that already runs openwrt-mango2 no download is needed: run the [installer](03-flash.md#way-a-the-installer).

## Which file?

| File | Use |
|---|---|
| `...-squashfs-sysupgrade-<tag>.bin` | **flashing**, from GL's firmware, from the web recovery or for updates; a test build has `test-<commit>` in place of the tag |
| `...-squashfs-sysupgrade.bin` | the same image under the fixed name the online upgrade looks for (openwrt-mango2 has only this one) |
| `...-initramfs-kernel.bin` | a kernel that runs from RAM, for developers: up to rc17 here, now in the releases of [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) |

## Build it yourself

`sh build.sh` after reading the [README](12-building-ci-tests.md#building). It builds no OpenWrt, only the packages of this repository and the image, with the SDK and ImageBuilder of openwrt-mango2: a few minutes and a few GB of disk space.
