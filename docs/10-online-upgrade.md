# In-Firmware OTA Upgrades (`gl-upgrade`)

> **Switched off by default.** `gl-upgrade` and the LuCI **Updates** page read the GitHub releases of this repository (`RELEASES_API_URL` in `/etc/gl-upgrade.conf`) without logging in; the repository is public, so this works. The image ships with `ONLINE_UPGRADE="0"` so that a fresh router does not contact GitHub on its own: `gl-upgrade check` and the page then say that online upgrade is switched off, `download` and `flash` refuse, and nothing is sent to the network. To use it, switch it on: in LuCI under **System ➔ Updates** with the button **Switch on online upgrade** (and **Switch off online upgrade** to undo it), or on the router with `gl-upgrade enable` and `gl-upgrade disable`. The choice is stored in `/etc/gl-upgrade.local`, which is kept across upgrades; `/etc/gl-upgrade.conf` belongs to the image and keeps the default. Otherwise use [the manual update](03-flash.md#updating-an-installed-system). Only releases that are not pre-releases are offered ("latest"), release candidates (`-rc`) never are. Every release is signed, see [Signed releases](#signed-releases).

The online upgrade flashes a **new image**. New versions of this image's functions also arrive without one, with `apk update && apk upgrade` from the package feed of this repository ([two kinds of update](03-flash.md#two-kinds-of-update)).

Images built by this repository include `/usr/sbin/gl-upgrade` (configured via `/etc/gl-upgrade.conf`) for upgrades directly from release assets:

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
- **Manual Upload (`System ➔ Backup / Flash Firmware`)**: Once on this image, you can also upload `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin` manually under **Flash new firmware image** with "Keep settings" checked.

![Updates page](images/screens/updates.png)

Every point of the page: [20. Updates](20-screens.md#updates).

## Update hint

The tile **Router** on the start page (**Travel ➔ Start**) shows the release of the installed packages, and the image's below it when `apk upgrade` made them newer. While a newer release is known it says **Update available** with the new version, and its button **Updates** (then orange) leads to **System ➔ Updates**; a release the packages have already is not announced. Until [#234](../../../issues/234) the footer did this; it now names only LuCI and the base, as OpenWrt's footer does. The router knows about a newer release after **Check** on that page. While the online upgrade is switched on, a cron job (`/usr/libexec/mg1300-update-check`, every 6 hours) also checks on its own. Switched off, it does nothing, and the router does not contact GitHub ([#88](../../../issues/88)).

## Signed releases

`sha256sums` alone only catches broken downloads: it comes from the same release as the image. With a signature, a changed release or a taken-over GitHub account cannot get an image onto the router ([#4](../../../issues/4)).

How it works: the build signs `sha256sums` with `usign` (`sha256sums.sig`, attached to the release). `gl-upgrade` downloads the signature and checks it with every `*.pub` in `/etc/gl-upgrade.d/`.

| Image has a key in `/etc/gl-upgrade.d/` | Release has a valid `sha256sums.sig` | Result |
|---|---|---|
| no | any | warning, checksum check only (as before) |
| yes | yes | flashed after the checksum check |
| yes | no or wrong key | refused, nothing is flashed |

### Setting it up (owner, once)

1. Make a key pair on your own computer or an OpenWrt router (`usign` is in the image); never on a shared machine:
   ```sh
   usign -G -s mg1300.sec -p mg1300.pub -c "mg1300 release key"
   ```
2. Keep `mg1300.sec` offline as a backup (password manager, USB stick). Whoever has it can sign images for every router with the key.
3. Repository ➔ Settings ➔ Secrets and variables ➔ Actions ➔ **New repository secret**: name `USIGN_SECRET_KEY`, value the whole content of `mg1300.sec`. Do not post it anywhere else.
4. Commit only the public key: `rootfs/etc/gl-upgrade.d/mg1300.pub`.
5. Tag a release. The build signs and checks the signature against the committed key; a tag build fails if the key is committed but the secret is missing.

Every image of this repository ships the key from its very first release on, so each router checks the signature and refuses a release without a valid one. A router without a key (a self-built image without `rootfs/etc/gl-upgrade.d/*.pub`) only warns and checks the checksum.

### Changing the key

1. Make a new pair, add the new `*.pub` next to the old one, set the secret to the new private key, release. Routers accept both keys.
2. In a later release remove the old `*.pub`.

If the private key is lost or leaked: remove its `*.pub`, add a new key, release, and tell users to install that release by hand (a router only trusts the keys it already has).

## Which releases are accepted

GitHub's "latest release" never contains pre-releases, so a project that has published only release candidates has no "latest" yet (the check then used to answer *Not found, HTTP 404*). You choose what the router accepts, on the page (**Accepted releases**) or with `gl-upgrade channel`:

| Choice | `gl-upgrade channel` | Behaviour |
|---|---|---|
| Final releases only | `stable` | uses GitHub's "latest"; candidates are never offered |
| Also release candidates | `prerelease` | looks at the list of releases and offers the newest entry, candidates included |
| Automatic (default) | `auto` | like *also candidates* while a release candidate (`-rcN`) is installed, otherwise final only |

The choice is stored in `/etc/gl-upgrade.local` and kept across upgrades. `gl-upgrade check --prerelease` looks at candidates once. A candidate counts as older than the final release with the same number. Candidates are test versions: read their release notes first.
