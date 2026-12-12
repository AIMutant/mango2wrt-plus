# openwrt-gl-mg1300

## Credits

All the hard work on this board is by **Kovasky Buezo**: the device tree, the NAND image definition, the mt76 TX power patch, the dumps and the analysis of GL.iNet's firmware. This repository is a copy of his project with the CI moved to GitHub Actions and a few additions on top (travelmate/WireGuard/tethering packages, slide-switch handling, upgrade keep list, tests). Without his work there would be no vanilla OpenWrt for the Mango 2.

I am very glad I found this. The write-up on [kovasky.me](https://kovasky.me/blogs/glinet_mango2_vanilla_openwrt/) is clear, thorough and honest about what works and what does not, and the repository behind it is clean, well documented and easy to build on. Getting a board that upstream OpenWrt ignores onto a current release, with the dumps, the device tree and the reasoning laid out so that others can follow, is generous and excellent work. Thank you, Kovasky!

- Blog post and write-up: [Vanilla OpenWrt on the GL.iNet Mango 2](https://kovasky.me/blogs/glinet_mango2_vanilla_openwrt/)
- Original repository: [Agrajag.cloud/openwrt-gl-mg1300](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300) (GPL-2.0)
- Platform: [OpenWrt](https://openwrt.org/), whose ramips/mt7621 target and mt76 driver this builds on

> This project was created with AI assistance. Open work is tracked in [Issues](../../issues).

## Documentation

Step by step in [`docs/`](docs/README.md): [1. back up the old firmware](docs/01-backup.md), [2. get the new firmware](docs/02-download.md), [3. flash, update, go back](docs/03-flash.md), [4. test it](docs/04-test.md) (with `mg1300-selftest` and `mg1300-hwtest` on the router), [5. FAQ](docs/05-faq.md), [6. tweaks](docs/06-tweaks.md).

Vanilla OpenWrt for the GL.iNet GL-MG1300 (Mango 2). Upstream OpenWrt has no image for this board and GL.iNet's firmware is stuck on OpenWrt 22.03.4 (kernel 5.10.176), so this repo carries the device support as a small overlay on top of a pinned OpenWrt release instead of a full fork. The current build targets OpenWrt 25.12.6 on kernel 6.12.

## The board

The dumps in `dumps/` were taken from a running unit on GL firmware 4.x with `scripts/collect-dumps.sh`. The Mango 2 shares its MT7621 SoC and MT7615E radio with the GL-MT1300 (Beryl), and the factory partition uses the same layout: radio calibration at `0x0` and the base MAC at `0x4000`, with WAN on the base MAC and LAN on base + 1. The radio runs in DBDC mode, so one MT7615 serves both 2.4 GHz and 5 GHz.

The flash is where it differs. The Beryl boots from 32 MB of SPI-NOR, while the Mango 2 has a 2 MB SPI-NOR (1 MB partitioned for U-Boot, its environment, the factory data and two GL partitions `log` and `CFG`), plus a 128 MB SPI-NAND on the second chip select that is one big UBI device. GL's firmware already uses the standard OpenWrt UBI layout (`kernel`, `rootfs`, `rootfs_data` volumes) with an LZMA uImage in the `kernel` volume, which is exactly what `$(Device/nand)` with `KERNEL_IN_UBI` produces, so GL's U-Boot boots it as is. The LEDs are active low on this board, unlike the Beryl, and GPIO 12 has to be driven high to power the USB port.

Every partition on the NOR is marked read-only in the device tree. The image only ever writes to the UBI device, so U-Boot and the factory data stay untouched.

## Related devices and links

| Device | Link | How it relates |
|---|---|---|
| **Mango 2 (GL-MG1300)**, this board | [GL.iNet product page](https://www.gl-inet.com/products/gl-mg1300), [GL.iNet user guide](https://docs.gl-inet.com/router/en/4/user_guide/gl-mg1300/) | I found no page for it in the OpenWrt Table of Hardware yet; this repository carries the device support. |
| **Beryl (GL-MT1300)** | [OpenWrt Table of Hardware: GL-MT1300 v1](https://openwrt.org/toh/gl.inet/gl-mt1300_v1) | Same MT7621A SoC and MT7615 radio, officially supported by OpenWrt. The Mango 2's factory data layout follows it; the flash differs (Beryl: 32 MB NOR, Mango 2: 2 MB NOR plus 128 MB NAND). |
| **Mango (GL-MT300N-V2)** | [OpenWrt Table of Hardware: GL-MT300N V2](https://openwrt.org/toh/gl.inet/gl-mt300n_v2) | The older Mango that the Mango 2 replaces. Different hardware (MT7628, 2.4 GHz only, 100 Mbit/s Ethernet), so its images do not fit. |
| **Beryl AX (GL-MT3000)** | [OpenWrt Table of Hardware: GL-MT3000](https://openwrt.org/toh/gl.inet/gl-mt3000) | A different platform (MT7981B), mentioned because it is the usual example of running vanilla OpenWrt on a GL.iNet travel router. |

Do not flash images of these devices on the Mango 2.

## Layout

`build.sh` clones OpenWrt (into `openwrt/`, or `OPENWRT_DIR` when set), checks out the pinned tag (`v25.12.6` by default, override with `OPENWRT_REF`), copies `files/*.dts` into the ramips target, applies `patches/*.patch` in order and builds the `glinet_gl-mg1300` image with LuCI and full `wpad-mbedtls` (802.11k/v/r). Every run resets the tree to the tag first, so a patch that stops applying after a version bump fails loudly instead of half applying.

`files/mt7621_glinet_gl-mg1300.dts` is the device tree. `patches/0001-ramips-add-support-for-GL.iNet-GL-MG1300.patch` adds the image definition, the `lan`/`wan` network defaults and the NAND sysupgrade entry. Together they are in the shape upstream expects, so sending them to OpenWrt later is mostly a matter of folding them into one commit.

`package/` is copied over the OpenWrt tree before the build, which is how package patches get in. `package/kernel/mt76/patches/900-mt7615-configurable-txpower-ceiling.patch` is the TX power change described below.

`scripts/collect-dumps.sh` pulls the board details off a running unit over SSH and only reads from it. The text dumps get committed (with unit MACs and SSIDs sanitized); the raw partitions go in `dumps/mtd/`, which is ignored because the `factory` partition holds the MAC addresses and radio calibration. Keep a copy of `dumps/mtd/` somewhere safe before flashing anything, since nothing else can replace it.

## Packages in the image

Besides LuCI, curl and full `wpad-mbedtls`, the image contains a travel-router package set that is read from `configs/packages.txt` (one package per line, `#` for comments, a leading `-` removes a package). `build.sh` turns it into `CONFIG_PACKAGE_*` options and stops with an error if a listed package does not exist in the OpenWrt release or was dropped by dependency resolution; `defconfig` would otherwise ignore it silently. Changing the file triggers a build.

| Purpose | Packages |
|---|---|
| Wi-Fi uplink, captive portals | `travelmate`, `luci-app-travelmate` |
| WireGuard | `wireguard-tools`, `luci-proto-wireguard` |
| USB tethering, Android | `kmod-usb-net-rndis`, `kmod-usb-net-cdc-ether`, `kmod-usb-net-cdc-ncm` |
| USB tethering, iPhone | `kmod-usb-net-ipheth`, `usbmuxd`, `libimobiledevice-utils` |
| Tools | `screen`, `iperf3`, `htop`, `nano` |

Left out on purpose because the board has 128 MB RAM: SQM/CAKE, Tailscale and AdGuard Home. Add them to the list, or install them with `apk` on the router, if you want them. The iPhone packages are the heaviest part: `usbmuxd` pulls in `libopenssl`, `libimobiledevice` and `usbutils`; delete the last three lines of that block if you do not need them.

On an installed system the same set is installed with `apk add <package>`, but packages added that way are lost on the next firmware upgrade, which is the reason for building them in.

### USB tethering

`rootfs/etc/uci-defaults/40-mg1300-tethering` runs on the first boot of a new image and creates a DHCP interface `tether_usb` on `usb0` in the `wan` firewall zone, with a higher metric than the wired WAN so that Ethernet wins when both are up. It does nothing if the interface already exists, and it finds the zone by name.

- **Android:** plug in the phone and switch on *USB tethering*. RNDIS shows up as `usb0` and gets an address through DHCP. Check with `ip -br link` and `ip -br addr`.
- **iPhone:** unlock the phone, tap *Trust*, then pair it with `idevicepair pair`; `usbmuxd` is started by a hotplug handler. The network device gets a different name than `usb0`; look it up with `ip -br link` and add a DHCP interface for it in LuCI under **Network ➔ Interfaces**, in the `wan` zone.
- **Other adapters** (CDC NCM, USB Ethernet) need the same: an interface with the right device name in the `wan` zone.

The package set, the first-boot script and the tethering steps are not tested on hardware yet. The three iPhone steps in particular follow the documentation of the packages and have not been tried here.

## Slide switch and WireGuard

The slide switch controls a tunnel, by default the interface `wg0`. Configuration is in `/etc/config/mg1300`:

| Option | Meaning |
|---|---|
| `action` | `wireguard` or `none` |
| `interface` | netifd interface that the switch controls |
| `invert` | `1` swaps the two positions (default: GPIO low = "on", as on GL.iNet's firmware) |
| `probe_host`, `settle` | host that has to answer a ping through the uplink, and seconds to wait afterwards |
| `disable_auto` | sets `auto=0` on the interface so netifd does not start it before the uplink exists |
| `boot_level` | level that `/sys/kernel/debug/gpio` shows in the "on" position (`hi`, `lo`, `auto` = `hi`) |

The tunnel is started only when the router has a working uplink: a default route that does not go through the tunnel and a successful ping to `probe_host`. A hotel network with a captive portal therefore counts as "no uplink" until you are logged in, for example through Travelmate. Moving the switch to "off" stops the tunnel immediately. At boot the position is read from debugfs; if that is not possible, the daemon waits for the first switch event. The white LED shows the tunnel (`netdev` trigger on the interface, created once in `50-mg1300-switch`). Do not let Travelmate start the same tunnel (leave its VPN option off), otherwise two things fight over it.

`mg1300-switch status` prints position, wanted state, tunnel and uplink. GPIO 15 (`usb-control` on GL's firmware) is described in the device tree and logged with `logread -e mg1300-usb`; what it means is still open in #8.

**Not tested on hardware.** Which switch position reads `hi`, and whether debugfs shows the switch at all, has to be checked on the device with `mg1300-hwtest gpio` (issue #6) before `boot_level` and `invert` can be trusted. The logic is covered by `tests/switch.sh`, which uses stand-ins for `uci`, `ifup` and `ping`.

## What survives a firmware upgrade

`sysupgrade` keeps `/etc/config/*` (WireGuard keys and peers are in `/etc/config/network`, Travelmate and the switch have their own files) plus the OpenWrt defaults (SSH keys, passwords). The image adds `/lib/upgrade/keep.d/mg1300`: `/root/` (your scripts), `/etc/wireguard/`, `/etc/travelmate/`, `/etc/crontabs/`, `/etc/rc.local`, `/etc/hosts`, `/etc/screenrc`, `/etc/profile.d/`. The list belongs to the running image, so entries added later apply from the upgrade after next. Packages installed with `apk` afterwards are not kept; add them to `configs/packages.txt`.

Check what a backup would contain with `sysupgrade -l`, or create one with `sysupgrade -b /tmp/backup.tar.gz`.

## Staying in sync with the original

This repository started as a copy of [Agrajag.cloud/openwrt-gl-mg1300](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300). GitHub cannot import from that server (HTTP 403), so changes have to be merged by hand from a machine that can reach it:

```sh
git remote add upstream https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300.git
git fetch upstream
git switch -c sync/upstream origin/main
git merge upstream/main        # resolve conflicts, usually in README.md and the workflows
sh tests/run.sh
git push origin sync/upstream  # open a pull request, merge when `test` is green
```

Keep `LICENSE` (GPL-2.0) and the credits at the top of this README. Things worth looking at on every sync: new device-tree fixes and patches, a newer pinned OpenWrt tag in `build.sh`, and whether GL.iNet's own MG1300 support has been merged into OpenWrt, which could shrink this overlay to the extras (mt76 patch, OTA, packages).

## Tests

```sh
sh tests/run.sh
```

`tests/static.sh` checks shell and JavaScript syntax, executable bits, pinned actions, the package list and the keep list; `tests/switch.sh` runs the switch logic against stand-ins; `tests/gl-upgrade.sh` covers the switched-off online upgrade. The `test` workflow runs both on every pull request and takes about a minute. The firmware build runs only on `main`, tags and by hand, so pull requests cost almost no Actions minutes. Merge only after `test` is green.

## TX power

Stock mt76 caps every channel at the target power in the factory calibration data, 17 dBm on 2.4 GHz and 18 dBm on 5 GHz on this board, so asking for more with the `txpower` option does nothing. GL's 25 dBm module on the stock firmware works by replacing that one instruction in `mt7615_init_txpower` with a hard 25, which also ignores the regulatory limit.

The mt76 patch here adds an opt-in `max_txpower` module parameter (`0` by default, keeping the stock EEPROM limits so the router stays cool and within USB power budgets out of the box). Because OpenWrt only ships `/etc/modules.d/mt7615e`, prepend `mt7615-common max_txpower=25` above `mt7615e` so `kmodloader` loads `mt7615-common` with the parameter before `mt7615e` pulls it in, add the file to `/etc/sysupgrade.conf` so it survives OTA upgrades, and reboot:

```sh
printf 'mt7615-common max_txpower=25\nmt7615e\n' > /etc/modules.d/mt7615e
grep -qxF '/etc/modules.d/mt7615e' /etc/sysupgrade.conf || echo '/etc/modules.d/mt7615e' >> /etc/sysupgrade.conf
reboot
```

After rebooting, verify `/sys/module/mt7615_common/parameters/max_txpower` prints `25`. Regulatory limits still apply, and per-rate power offsets from the calibration data still apply on top.

Once unlocked (and a country code is set), the higher levels appear in LuCI under **Network ➔ Wireless ➔ Edit ➔ Advanced Settings ➔ Maximum transmit power**, or you can set a level via UCI and keep it across reboots (the radio restarts, clients reconnect):

```sh
uci set wireless.radio1.txpower='20'
uci commit wireless
wifi reload
```

To try a level live without saving it, for example while walking around with iperf3 running, set it on the radio (the `phy`), not the interface. mt7615 ignores the per-interface `iw dev ... set txpower`. Clients stay connected through the change:

```sh
iw phy phy1 set txpower fixed 2200   # 22 dBm on 5 GHz, in mBm
iwinfo phy1-ap0 info | grep Tx-Power
```

Tested on hardware: 20, 18 and 25 dBm all applied live on 5 GHz.

The ceiling follows the country code, so with `CA` channels 36 to 48 stay lower than 149 to 165.

## Building

The OpenWrt build system needs Linux on a case-sensitive filesystem, so on macOS it runs in Docker with the build tree in a named volume:

```sh
docker build -t openwrt-builder docker/
docker run --rm -v openwrt-build:/build -v "$PWD":/src:ro openwrt-builder
```

The first build compiles the whole toolchain and takes a while; later builds reuse it from the volume. Images land in `/build/openwrt/bin/targets/ramips/mt7621/` inside the volume.

On a Linux host with the OpenWrt build prerequisites installed (see the package list in `.github/workflows/build.yml`), `build.sh` also runs directly, as a normal user:

```sh
./build.sh -j"$(nproc)"
```

## CI & Releases (GitHub Actions)

GitHub Actions builds the images on GitHub-hosted runners (`.github/workflows/build.yml`), so no own build server is needed:

- **Push to `main`** that touches `build.sh`, `files/`, `rootfs/`, `patches/`, `package/` or the workflow builds the image and keeps it as a workflow artifact (`openwrt-gl-mg1300`), downloadable from the run page for 90 days.
- **Manual build:** **Actions ➔ Build ➔ Run workflow** builds the selected branch the same way.
- **Tag build:** a tag like `v25.12.6-mg1300.2` builds against upstream OpenWrt `v25.12.6` (the part before `-mg1300`), computes SHA256 checksums and publishes a GitHub release with the sysupgrade and initramfs images and `sha256sums`. The number after `-mg1300.` counts builds against the same OpenWrt release.

  ```sh
  git tag v25.12.6-mg1300.2
  git push origin v25.12.6-mg1300.2
  ```

- **Upstream watcher:** `.github/workflows/watch-upstream.yml` runs nightly at 03:00 UTC (or manually, optionally with a specific tag). When upstream OpenWrt has a new stable `v25.x.y` tag without a matching `-mg1300.N` tag here, it creates `v25.x.y-mg1300.1` on `main` and starts the build for it.

How the runner is set up:

- `ubuntu-24.04` with the build dependencies installed through `apt`; no builder container. `build.sh` runs as the runner user, since OpenWrt refuses to build as root.
- The build tree lives on `/mnt`, the larger second disk of hosted runners, and some preinstalled SDKs are removed first to free space.
- There is no persistent toolchain cache, so every run compiles the toolchain from scratch. Expect a few hours per build; the job timeout is 6 hours.
- Builds run one at a time (`concurrency`), and the workflows only need the built-in `GITHUB_TOKEN` (`contents: write`, plus `actions: write` for the watcher).

### This repository is private

The repository is kept private, which has consequences worth knowing:

- **Downloads need a GitHub login.** Workflow artifacts and release assets can only be fetched by signed-in users with access to the repository (browser or `gh`), not by the router.
- **Build minutes count against the account.** Hosted runners are free for public repositories, but private repositories use the account's included Actions minutes (2,000 per month on the Free plan, Linux runners count once; check your plan). A full build from scratch takes a few hours, so only a handful fit into a month. Prefer tag builds over builds for every push, and avoid re-running failed builds blindly.
- **Artifacts expire.** Workflow artifacts are kept for 90 days by default; releases stay until deleted.
- **Online upgrade from the router does not work**, see [Updating an installed system](#updating-an-installed-system).

The original Gitea workflows (`.gitea/workflows/`) and the builder image (`docker/Dockerfile`) are kept for reference and for building on a self-hosted Gitea runner; GitHub ignores them.

### Staying in sync with the original repository

GitHub cannot import from the original Gitea server (it answers HTTP 403), so pull its changes from a machine that can reach it:

```sh
git remote add upstream https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300.git
git fetch upstream
git merge upstream/main
git push origin main
```

## Flashing & OTA Updates

The build produces a `squashfs-sysupgrade.bin` and an `initramfs-kernel.bin`.

### Initial Flash from GL.iNet Firmware

The sysupgrade image carries compat version 1.1 and the same board name as GL's firmware, which also reports 1.1, so it can be flashed straight from the stock firmware via the web UI or SSH:

- **GL.iNet Web UI:** Open **System ➔ Upgrade ➔ Local Upgrade**, upload `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin`, and **uncheck "Keep Settings"**.
- **Over SSH:**

  ```sh
  sysupgrade -n openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
  ```

Do not keep settings on the first flash: GL's config does not carry over. After rebooting, the router comes up as plain OpenWrt on `192.168.1.1` with LuCI, so plug a laptop straight into it for initial setup.

Before the first flash, check that GL's U-Boot web recovery works on this unit: hold reset while powering on until the LED flashes, set a static IP on `192.168.1.0/24` and browse to `192.168.1.1`. That is the way back to stock GL firmware if the OpenWrt image does not boot.

### Updating an installed system

Because the repository is private, the router cannot fetch releases itself. Update by hand:

**1. Get the image** (needs a GitHub login with access to the repository)

- From a release (tag builds): **Releases ➔ the version ➔ Assets**, download `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin` and `sha256sums`. With the GitHub CLI:

  ```sh
  gh release download v25.12.6-mg1300.2 -R AIMutant/mg1300_vanilla-openwrt \
    -p '*sysupgrade.bin' -p sha256sums
  ```

- From a workflow run (builds of `main` or manual builds): **Actions ➔ the run ➔ Artifacts ➔ `openwrt-gl-mg1300`**, a zip that contains the same files. With the GitHub CLI: `gh run download <run-id> -R AIMutant/mg1300_vanilla-openwrt -n openwrt-gl-mg1300`.

**2. Check the download**

```sh
sha256sum -c sha256sums --ignore-missing     # macOS: shasum -a 256 -c sha256sums
```

`sha256sums` only guards against a damaged download; it comes from the same place as the image and is not a signature ([#4](../../issues/4)).

**3. Flash it**

Either in LuCI under **System ➔ Backup / Flash Firmware ➔ Flash new firmware image**, or over SSH:

```sh
scp -O openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin root@192.168.1.1:/tmp/
ssh root@192.168.1.1 sysupgrade -T /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
ssh root@192.168.1.1 sysupgrade -v /tmp/openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
```

`-T` only tests the image. Add `-n` to the last command (or untick **Keep settings** in LuCI) for a clean install. `scp -O` is needed when the router has no SFTP server.

**What survives an upgrade:** the configuration in `/etc/config` and everything listed in `/etc/sysupgrade.conf` (for example `/etc/modules.d/mt7615e` from the TX power section). **Packages you installed with `apk` are not kept**; install them again, or build them into the image ([#10](../../issues/10)). Make a backup first (**System ➔ Backup / Flash Firmware ➔ Generate archive**); it is only meant for restoring onto this firmware, not onto GL's.

### In-Firmware OTA Upgrades (`gl-upgrade`)

> **Needs a public repository, switched off by default.** `gl-upgrade` and the LuCI **Online Upgrade** page read the GitHub releases of this repository (`RELEASES_API_URL` in `/etc/gl-upgrade.conf`) without logging in. For a private repository GitHub answers every such request with "404 Not Found". The image therefore ships with `ONLINE_UPGRADE="0"`: `gl-upgrade check` and the page then say that online upgrade is switched off, `download` and `flash` refuse, and nothing is sent to the network. Use [the manual update](#updating-an-installed-system) instead. Once the repository is public, set `ONLINE_UPGRADE="1"` in `/etc/gl-upgrade.conf` (or ship it as `1`) and rebuild; `RELEASES_API_URL` can also point at a public repository that carries the releases. Releases are checked against `sha256sums` only and are not signed yet ([#4](../../issues/4)).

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
- Validates the image using `sysupgrade -T` prior to flashing.

### LuCI Web Interface Upgrade

Firmware images include a native LuCI web application for browser-based OTA updates:
- **Status Dashboard (`Status ➔ Overview`)**: Adds a firmware card displaying current version, online status badge, and a shortcut link.
- **Dedicated Upgrade View (`System ➔ Online Upgrade`)**:
  - Displays device information, installed version, latest release version, and publish date.
  - **[ Check for Updates ]**: Queries the releases API from `RELEASES_API_URL` via RPCD (`/usr/libexec/rpcd/gl-upgrade`); works only for a public repository, see above.
  - **[ Upgrade Firmware ]**: 1-click download, SHA256 verification, and sysupgrade with a "Keep settings" toggle and automatic browser reconnection after reboot.
- **Manual Upload (`System ➔ Backup / Flash Firmware`)**: Once on vanilla OpenWrt, you can also upload `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin` manually under **Flash new firmware image** with "Keep settings" checked.

## Status

- [x] Build and collection scripts
- [x] Board dumps from the stock firmware
- [x] Device tree and image support patch
- [x] Image builds against 25.12.6
- [x] Gitea Actions build and release
- [x] GitHub Actions build ([#2](../../issues/2)); the first run built the image in 94 minutes, a tagged release has not been made yet
- [x] Boot test: boots from GL's U-Boot, both radios up, Wi-Fi MACs from the factory data, USB power on
- [ ] Check the buttons and the white LED ([#6](../../issues/6))
- [ ] Compare Wi-Fi throughput with stock ([#9](../../issues/9))
- [x] Port the 25 dBm TX power change as a source patch for mt76
- [x] Check the TX power levels with `iw` on hardware
- [x] Switch to full `wpad` for 802.11v (`bss_transition`), which `wpad-basic` does not support
- [ ] Find out what GL's `usb-control` GPIO 15 does ([#8](../../issues/8))

Planned in this repository:

- [x] OTA updates read this repository's GitHub releases ([#3](../../issues/3)); works only while the repository is public, see [Updating an installed system](#updating-an-installed-system)
- [ ] Signed releases with `usign` ([#4](../../issues/4))
- [x] Slide switch toggles WireGuard, white LED shows the tunnel ([#7](../../issues/7)); logic tested with stand-ins, not on hardware yet
- [x] Travel-router packages in the image: Travelmate, WireGuard, USB tethering ([#10](../../issues/10)); built and tested only on the next Actions run, not on hardware
- [ ] Track the original repository and GL.iNet's upstream OpenWrt PR ([#11](../../issues/11))
