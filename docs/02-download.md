# 2. Get the new firmware

Images are built by GitHub Actions from this repository. While the repository is private you need a GitHub login that has access to it.

## From a release (recommended)

Releases exist for tagged builds (`v25.12.6-mg1300.N`) and contain the image and a checksum file:

- Web: **Releases ➔ the newest version ➔ Assets**, download `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin` and `sha256sums`.
- GitHub CLI:

  ```sh
  $ gh release download v25.12.6-mg1300.1 -R AIMutant/mg1300_vanilla-openwrt -p '*sysupgrade.bin' -p sha256sums
  ```

  Replace the tag with the newest one from `gh release list -R AIMutant/mg1300_vanilla-openwrt`.

## From a workflow run (builds of `main`)

**Actions ➔ Build ➔ a green run ➔ Artifacts ➔ `openwrt-gl-mg1300`**, a zip with the same files. Artifacts are kept for 90 days. With the CLI:

```sh
$ gh run list -R AIMutant/mg1300_vanilla-openwrt -w Build -s success -L 3
$ gh run download <run-id> -R AIMutant/mg1300_vanilla-openwrt -n openwrt-gl-mg1300
```

Only use runs that finished green. A run builds from the repository state at that commit; look at the commit if you want to know what is in it.

## Check the download

```sh
$ sha256sum -c sha256sums --ignore-missing      # macOS: shasum -a 256 -c sha256sums
```

It must print `OK` for the `.bin`. This protects against a broken download only. It is not a signature (signed releases are planned, [#4](../../../issues/4)).

## Which file?

| File | Use |
|---|---|
| `...-squashfs-sysupgrade.bin` | **flashing**, from GL's firmware, from the web recovery or for updates |
| `...-initramfs-kernel.bin` | a kernel that runs from RAM, for developers; not needed for normal use |

## Build it yourself

`sh build.sh` after reading the [README](12-building-ci-tests.md#building). A full build takes one to three hours and needs about 30 GB of disk space.
