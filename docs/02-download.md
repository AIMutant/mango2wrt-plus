# 2. Get the new firmware

> [!WARNING]
> **Do not flash any openwrt-mango2 release for now, neither `mango2-travelwrt.bin` nor `mango2-openwrt.bin`, and do not use the online upgrade.** A GL-MG1300 was no longer reachable after flashing; this does not seem limited to the newest release. The cause is not known yet. An update follows, probably on 24 December 2026 or shortly after.

The images for the Mango 2 come with the releases of **[openwrt-mango2](https://github.com/AIMutant/openwrt-mango2/releases)**, built by GitHub Actions; this repository makes the packages that go into them. Both repositories are public, so nothing needs a login.

## From a release (recommended)

Every release of openwrt-mango2 has four files:

| File | What it is |
|---|---|
| `mango2-travelwrt-<version>.bin` | **OpenWrt with TravelWrt ready to use** ([way B](03-flash.md#two-ways-to-install)), with the packages of TravelWrt's newest release at that time (the release notes name it) |
| `mango2-openwrt-<version>.bin` | plain OpenWrt for the Mango 2 ([way A](03-flash.md#two-ways-to-install)): add TravelWrt afterwards with the installer |
| `sha256sums` | the checksums of both images |
| `sha256sums.sig` | its signature |

Releases up to `v25.12.7-mango2.4-rc1` have no version in the file names (`mango2-travelwrt.bin`). Later ones have the same images under those names too, for the online upgrade of older images.

- Web: **openwrt-mango2 ➔ Releases ➔ the newest version ➔ Assets**, download the image you want, `sha256sums` and `sha256sums.sig`.
- GitHub CLI (the newest release; add a tag like `v25.12.7-mango2.2` after `download` for another, `gh release list -R AIMutant/openwrt-mango2` shows them all):

  ```sh
  $ gh release download -R AIMutant/openwrt-mango2 -p 'mango2-travelwrt*.bin' -p sha256sums -p sha256sums.sig
  ```

**Release candidates:** a tag ending in `-rcN` is a test build. It is marked as a **pre-release**, so it does not show up as "Latest" and the online upgrade offers it only to routers that run a release candidate themselves. Use it when you want to help testing.

Newer packages of TravelWrt than those in the image come with `apk upgrade` after the flash: an image is needed only once, and for a new OpenWrt release.

## Check the download

```sh
$ sha256sum -c sha256sums --ignore-missing      # macOS: shasum -a 256 -c sha256sums
```

It must print `OK` for the `.bin`. This protects against a broken download only: the checksum file comes from the same release as the image.

### Check the signature

The signature protects against a changed release or a taken-over account ([#4](../../../issues/4)). `sha256sums` is signed with the `usign` key of openwrt-mango2; the public key is [`mango2.pub`](https://github.com/AIMutant/openwrt-mango2/blob/main/package/mango2/mango2-release/files/etc/gl-upgrade.d/mango2.pub) there, and in this repository as [`rootfs/etc/gl-upgrade.d/mango2.pub`](../rootfs/etc/gl-upgrade.d/mango2.pub):

```
untrusted comment: openwrt-mango2 release key
RWR3n7l55r1iBQaPWfjKMhFmgIxalNJSoMBb4UxK7PrsT55f3TrtpJFb
```

`usign` is part of every OpenWrt system (including GL's firmware); on another computer build it from [openwrt/usign](https://git.openwrt.org/?p=project/usign.git). Copy the three files and the key to a folder and run:

```sh
$ usign -V -m sha256sums -p mango2.pub -x sha256sums.sig && echo signature OK
```

Then the `sha256sum -c` above. Both must pass. Compare the key line with the one printed here, taken from an earlier version of this page, not from the same download. Both images trust exactly this key for the online upgrade ([in-firmware upgrades](10-online-upgrade.md#signed-releases)).

On a router that already runs plain openwrt-mango2 no download is needed: run the [installer](03-flash.md#way-a-the-installer).

## From a workflow run

The **Build** workflow of openwrt-mango2 keeps everything a build makes as an artifact for 90 days: both images, the initramfs kernel (runs from RAM, for developers), the manifests (lists of the packages in each image), the ImageBuilder and the SDK. **openwrt-mango2 ➔ Actions ➔ Build ➔ a green run ➔ Artifacts**, or:

```sh
$ gh run list -R AIMutant/openwrt-mango2 -w Build -s success -L 3
$ gh run download <run-id> -R AIMutant/openwrt-mango2
```

Releases up to `v25.12.7-mg1300.1-rc5` of this repository had their own images. Old release candidates are removed: after a final release only the candidates of that release and of the one before it are kept (git tags stay).

## Build it yourself

The packages: `sh build.sh` in this repository ([building](12-building-ci-tests.md#building)), with OpenWrt's SDK, a few minutes. The images: `MANGO2_FULL=1 mango2/build.sh`, then `mango2/travelwrt.sh` in openwrt-mango2 (its [README](https://github.com/AIMutant/openwrt-mango2#build)): an OpenWrt build, an hour or more.
