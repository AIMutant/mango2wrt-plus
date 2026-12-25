# 10. Online upgrade

> **Where:** **System ➔ Updates**, the tile **Router** on the start page, `gl-upgrade` on the shell · **Default:** off · **Undo:** **Switch off online upgrade** on that page, or `gl-upgrade disable` · **Issue:** [#4](../../../issues/4), [#88](../../../issues/88), [#128](../../../issues/128)

The online upgrade flashes a **new image** from the releases of [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2/releases): it downloads it, checks the signature and the checksum, and flashes it with *Keep settings*. The TravelWrt image takes `mango2-travelwrt.bin`, plain openwrt-mango2 takes `mango2-openwrt.bin`. New versions of the TravelWrt functions need no new image: they come with `apk update && apk upgrade` ([updating](03-flash.md#updating-an-installed-system)).

## Switch it on

It is off in the image, so that a fresh router does not contact GitHub by itself. While it is off, the page and `gl-upgrade check` say so, `download` and `flash` refuse, and nothing goes out to the network.

- In LuCI: **System ➔ Updates ➔ Switch on online upgrade** (and **Switch off online upgrade** to undo it).
- On the shell: `gl-upgrade enable`, `gl-upgrade disable`.

The choice is stored in `/etc/gl-upgrade.local` and kept across upgrades; `/etc/gl-upgrade.conf` belongs to the image and keeps the default. GitHub needs no login for this: the repository is public. Without the online upgrade, update by hand: [3. Flash](03-flash.md#updating-an-installed-system).

## The page

![Updates page](images/screens/updates.png)

- Shows the router, the installed version, the newest release and its date.
- **Check for updates** asks GitHub for the newest release (through the rpcd plugin `/usr/libexec/rpcd/gl-upgrade`).
- **Upgrade firmware** downloads, checks and flashes it, with or without *Keep settings*, and reconnects the browser after the restart.
- Links to the release notes, the files of the release and `sha256sums`, and to **System ➔ Backup / Flash Firmware** for a backup or a flash by hand ([#128](../../../issues/128)).
- The dashboard (**Status ➔ Overview**) has a card with the installed version and a link to this page.

Every point of the page: [20. Updates](20-screens.md#updates).

## On the shell

| Command | What it does |
|---|---|
| `gl-upgrade check` | compares the installed version with the newest release |
| `gl-upgrade download` | downloads and checks the image, does not flash it |
| `gl-upgrade flash` | downloads, checks and flashes it, settings kept |
| `gl-upgrade flash -n` | the same without keeping the settings (fresh start) |
| `gl-upgrade flash -y` | asks no questions, for scripts |
| `gl-upgrade flash --tag <release>` | a release by its name, for example `v25.12.7-mango2.1` |
| `gl-upgrade channel stable\|prerelease\|auto` | which releases are accepted, [below](#which-releases-are-accepted) |

Before it writes anything, `gl-upgrade` checks:

1. the board is `glinet,gl-mg1300`;
2. `/tmp` has at least 25 MB free;
3. the signature of `sha256sums`, if a key is in `/etc/gl-upgrade.d/` ([signed releases](#signed-releases));
4. the checksum of the image against `sha256sums`;
5. the image itself, with `sysupgrade -T`.

## Update hint

The tile **Router** on the start page (**TravelWrt ➔ Start**) shows the release of the installed packages, and the image's below it when `apk upgrade` made them newer. While a newer release is known it says **Update available** with the new version, and its button **Updates** (then orange) leads to **System ➔ Updates**; a release the packages have already is not announced. The router knows about a newer release after **Check** on that page. While the online upgrade is switched on, a cron job (`/usr/libexec/travelwrt-update-check`, every 6 hours) also checks on its own. Switched off, it does nothing, and the router does not contact GitHub ([#88](../../../issues/88)).

## Signed releases

`sha256sums` alone only catches broken downloads: it comes from the same release as the image. With a signature, a changed release or a taken-over GitHub account cannot get an image onto the router ([#4](../../../issues/4)).

How it works: the build of openwrt-mango2 signs `sha256sums` with `usign` (`sha256sums.sig`, attached to the release; both images are in it). `gl-upgrade` downloads the signature and checks it with every `*.pub` in `/etc/gl-upgrade.d/`.

| Image has a key in `/etc/gl-upgrade.d/` | Release has a valid `sha256sums.sig` | Result |
|---|---|---|
| no | any | warning, checksum check only |
| yes | yes | flashed after the checksum check |
| yes | no or wrong key | refused, nothing is flashed |

### The key

The key is openwrt-mango2's: [`mango2.pub`](../rootfs/etc/gl-upgrade.d/mango2.pub), the same file as in its `mango2-release` package. `travelwrt-mango2` brings it to `/etc/gl-upgrade.d/`, so every TravelWrt image checks the signature and refuses a release without a valid one. A router without a key (a self-built image without a `*.pub` there) only warns and checks the checksum.

The private key, the secret `USIGN_SECRET_KEY` and how to change the key are a matter of openwrt-mango2, whose workflow signs. Up to `v25.12.7-mg1300.1-rc5` this repository built and signed its own images, with the key `mg1300.pub`. On such a router, `apk upgrade` brings the new key and the new source, also into a `gl-upgrade.conf` changed by hand, and turns its image version `…-mg1300.1-rcN` into `…-mango2.0-rcN`, older than every image of openwrt-mango2, so the next one is offered (see *Breaking changes* in the [changelog](../CHANGELOG.md)).

## Which releases are accepted

GitHub's "latest release" never contains pre-releases, so a project that has published only release candidates has no "latest" yet (the check then used to answer *Not found, HTTP 404*). You choose what the router accepts, on the page (**Accepted releases**) or with `gl-upgrade channel`:

| Choice | `gl-upgrade channel` | Behaviour |
|---|---|---|
| Final releases only | `stable` | uses GitHub's "latest"; candidates are never offered |
| Also release candidates | `prerelease` | looks at the list of releases and offers the newest entry, candidates included |
| Automatic (default) | `auto` | like *also candidates* while a release candidate (`-rcN`) is installed, otherwise final only |

The choice is stored in `/etc/gl-upgrade.local` and kept across upgrades. `gl-upgrade check --prerelease` looks at candidates once. A candidate counts as older than the final release with the same number. Candidates are test versions: read their release notes first.
