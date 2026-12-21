# In-Firmware OTA Upgrades (`gl-upgrade`)

> **Switched off by default.** `gl-upgrade` and the LuCI **Updates** page read the GitHub releases of [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2/releases), which carry the TravelWrt image (`RELEASES_API_URL` in `/etc/gl-upgrade.conf`) without logging in; the repository is public, so this works. The image ships with `ONLINE_UPGRADE="0"` so that a fresh router does not contact GitHub on its own: `gl-upgrade check` and the page then say that online upgrade is switched off, `download` and `flash` refuse, and nothing is sent to the network. To use it, switch it on: in LuCI under **System ➔ Updates** with the button **Switch on online upgrade** (and **Switch off online upgrade** to undo it), or on the router with `gl-upgrade enable` and `gl-upgrade disable`. The choice is stored in `/etc/gl-upgrade.local`, which is kept across upgrades; `/etc/gl-upgrade.conf` belongs to the image and keeps the default. Otherwise use [the manual update](03-flash.md#updating-an-installed-system). Only releases that are not pre-releases are offered ("latest"), release candidates (`-rc`) never are. Every release is signed, see [Signed releases](#signed-releases).

The online upgrade flashes a **new image**. New versions of this image's functions also arrive without one, with `apk update && apk upgrade` from the package feed of TravelWrt ([two kinds of update](03-flash.md#two-kinds-of-update)).

The TravelWrt image (`mango2-travelwrt.bin`, made by openwrt-mango2) includes `/usr/sbin/gl-upgrade`; `mango2-plus` sets it to take `mango2-travelwrt.bin`, plain openwrt-mango2 takes `mango2-openwrt.bin`. Commands:

```sh
# Check current version and compare against the latest release
gl-upgrade check

# Download, verify SHA256 checksum & image compatibility, then flash (preserving config)
gl-upgrade flash

# Flash clean / factory reset (do not preserve config)
gl-upgrade flash -n

# Non-interactive upgrade (ideal for automation or remote scripts)
gl-upgrade flash -y

# Download and verify image only without flashing
gl-upgrade download
```

`gl-upgrade` performs safety pre-flight checks:
- Verifies board identity matches `glinet,gl-mg1300` before writing to flash.
- Checks that `/tmp` has at least 25 MB free RAM.
- Verifies image SHA256 integrity against `sha256sums`.
- If a public key lies in `/etc/gl-upgrade.d/`, checks `sha256sums.sig` against it first and refuses to continue without a valid signature.
- Validates the image using `sysupgrade -T` prior to flashing.

# LuCI Web Interface Upgrade

Firmware images include a native LuCI web application for browser-based OTA updates:
- **Status Dashboard (`Status ➔ Overview`)**: Adds a firmware card displaying current version, online status badge, and a shortcut link.
- **Dedicated Upgrade View (`System ➔ Updates`)**:
  - Displays device information, installed version, latest release version, and publish date.
  - **[ Check for updates ]**: Queries the releases API from `RELEASES_API_URL` via RPCD (`/usr/libexec/rpcd/gl-upgrade`); works only for a public repository, see above.
  - **[ Upgrade firmware ]**: 1-click download, SHA256 verification, and sysupgrade with a "Keep settings" toggle and automatic browser reconnection after reboot.
  - Links to the release notes, the files of the release and `sha256sums`, and to **Backup / Flash Firmware** for a backup or for flashing by hand ([#128](../../../issues/128)).
- **Manual Upload (`System ➔ Backup / Flash Firmware`)**: Once on this image, you can also upload `mango2-travelwrt.bin` manually under **Flash new firmware image** with "Keep settings" checked.

![Updates page](images/screens/updates.png)

Every point of the page: [20. Updates](20-screens.md#updates).

## Update hint

The tile **Router** on the start page (**Travel ➔ Start**) shows the release of the installed packages, and the image's below it when `apk upgrade` made them newer. While a newer release is known it says **Update available** with the new version, and its button **Updates** (then orange) leads to **System ➔ Updates**; a release the packages have already is not announced. Until [#234](../../../issues/234) the footer did this; it now names only LuCI and the base, as OpenWrt's footer does. The router knows about a newer release after **Check** on that page. While the online upgrade is switched on, a cron job (`/usr/libexec/mg1300-update-check`, every 6 hours) also checks on its own. Switched off, it does nothing, and the router does not contact GitHub ([#88](../../../issues/88)).

## Signed releases

`sha256sums` alone only catches broken downloads: it comes from the same release as the image. With a signature, a changed release or a taken-over GitHub account cannot get an image onto the router ([#4](../../../issues/4)).

How it works: the build of openwrt-mango2 signs `sha256sums` with `usign` (`sha256sums.sig`, attached to the release; both images are in it). `gl-upgrade` downloads the signature and checks it with every `*.pub` in `/etc/gl-upgrade.d/`.

| Image has a key in `/etc/gl-upgrade.d/` | Release has a valid `sha256sums.sig` | Result |
|---|---|---|
| no | any | warning, checksum check only (as before) |
| yes | yes | flashed after the checksum check |
| yes | no or wrong key | refused, nothing is flashed |

### The key

The key is openwrt-mango2's: [`mango2.pub`](../rootfs/etc/gl-upgrade.d/mango2.pub), the same file as in its `mango2-release` package. `mango2-plus` brings it to `/etc/gl-upgrade.d/`, so every TravelWrt image checks the signature and refuses a release without a valid one. A router without a key (a self-built image without a `*.pub` there) only warns and checks the checksum.

The private key, the secret `USIGN_SECRET_KEY` and how to change the key are a matter of openwrt-mango2, whose workflow signs. Up to `v25.12.7-mg1300.1-rc5` this repository built and signed its own images, with the key `mg1300.pub`. On such a router, `apk upgrade` brings the new key and the new source; its version (`…-mg1300.1-rcN`) then counts as newer than the images of openwrt-mango2 (`…-mango2.N`), so ask for the first one by its name once: `gl-upgrade flash --tag v25.12.7-mango2.2` (see *Breaking changes* in the [changelog](../CHANGELOG.md)).

## Which releases are accepted

GitHub's "latest release" never contains pre-releases, so a project that has published only release candidates has no "latest" yet (the check then used to answer *Not found, HTTP 404*). You choose what the router accepts, on the page (**Accepted releases**) or with `gl-upgrade channel`:

| Choice | `gl-upgrade channel` | Behaviour |
|---|---|---|
| Final releases only | `stable` | uses GitHub's "latest"; candidates are never offered |
| Also release candidates | `prerelease` | looks at the list of releases and offers the newest entry, candidates included |
| Automatic (default) | `auto` | like *also candidates* while a release candidate (`-rcN`) is installed, otherwise final only |

The choice is stored in `/etc/gl-upgrade.local` and kept across upgrades. `gl-upgrade check --prerelease` looks at candidates once. A candidate counts as older than the final release with the same number. Candidates are test versions: read their release notes first.
