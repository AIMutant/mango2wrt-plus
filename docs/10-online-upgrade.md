# In-Firmware OTA Upgrades (`gl-upgrade`)

> **Needs a public repository, switched off by default.** `gl-upgrade` and the LuCI **Online Upgrade** page read the GitHub releases of this repository (`RELEASES_API_URL` in `/etc/gl-upgrade.conf`) without logging in. For a private repository GitHub answers every such request with "404 Not Found". The image therefore ships with `ONLINE_UPGRADE="0"`: `gl-upgrade check` and the page then say that online upgrade is switched off, `download` and `flash` refuse, and nothing is sent to the network. Use [the manual update](03-flash.md#updating-an-installed-system) instead. Once the repository is public, set `ONLINE_UPGRADE="1"` in `/etc/gl-upgrade.conf` (or ship it as `1`) and rebuild; `RELEASES_API_URL` can also point at a public repository that carries the releases. Releases are checked against `sha256sums` only and are not signed yet ([#4](../../../issues/4)).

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

# LuCI Web Interface Upgrade

Firmware images include a native LuCI web application for browser-based OTA updates:
- **Status Dashboard (`Status ➔ Overview`)**: Adds a firmware card displaying current version, online status badge, and a shortcut link.
- **Dedicated Upgrade View (`System ➔ Online Upgrade`)**:
  - Displays device information, installed version, latest release version, and publish date.
  - **[ Check for Updates ]**: Queries the releases API from `RELEASES_API_URL` via RPCD (`/usr/libexec/rpcd/gl-upgrade`); works only for a public repository, see above.
  - **[ Upgrade Firmware ]**: 1-click download, SHA256 verification, and sysupgrade with a "Keep settings" toggle and automatic browser reconnection after reboot.
- **Manual Upload (`System ➔ Backup / Flash Firmware`)**: Once on vanilla OpenWrt, you can also upload `openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin` manually under **Flash new firmware image** with "Keep settings" checked.
