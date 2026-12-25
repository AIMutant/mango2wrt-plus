# 13. Move your GL.iNet settings to this image

Two scripts carry the settings you can sensibly reuse from GL's firmware to this image. They are **not** a restore of GL's backup file: that file belongs to GL's firmware and must never be restored here (see [FAQ](05-faq.md)).

| Script | Runs on | Does |
|---|---|---|
| `travelwrt-config-export` | the router while it still has GL's firmware | writes one archive in `/tmp` |
| `travelwrt-config-import` | the router with this image | shows the changes, applies them with `--apply` |

Both are plain `sh` and need nothing but `uci`, `tar` and BusyBox.

## What is carried over

| Part | Result on this image |
|---|---|
| host name, time zone | `system.@system[0]` |
| DHCP range, lease time, static leases | `dhcp.lan`, `dhcp.lease_gl<N>` |
| Wi-Fi name, key, encryption, hidden flag, 2.4 and 5 GHz | the default Wi-Fi sections, matched by band (the radio is looked up through its `band` option, whatever it is called: `radio_2g`/`radio_5g` in this image, `radio0`/`radio1` in older builds) |
| the Wi-Fi network GL is connected to (repeater) | a [Travelmate](19-internet.md#travelmate-hotel-and-airport-wi-fi) uplink |
| WireGuard client profiles (`/etc/config/wireguard`) | `wg0`, `wg1`, ... with `auto=0`, joined to the `wan` firewall zone; `wg0` is the one the [slide switch](08-slide-switch.md) controls. A tunnel of the same name, set up before on **TravelWrt ➔ Tunnels ➔ WireGuard**, is replaced with its peers, not merged ([#137](../../../issues/137)) |
| SSH public keys | appended to `/etc/dropbear/authorized_keys` |
| LAN address | only with `--lan` (both GL and this image use `192.168.8.1` by default; changing it ends your SSH session; written as address/prefix, because OpenWrt 25.12 treats a bare address as /32) |

Not carried over, only listed in `report.txt` and kept as copies in `raw/` for looking things up: root password, guest Wi-Fi, firewall rules and port forwards, GL's VPN provider groups, WireGuard server, Tailscale, cloud and GL-specific settings.

## 1. Export on GL's firmware

```sh
$ scp -O travelwrt-config-export root@192.168.8.1:/tmp/
$ ssh root@192.168.8.1
# sh /tmp/travelwrt-config-export
```

If you have not flashed yet, copy the script from this repository (`rootfs/usr/sbin/travelwrt-config-export`). Then copy the archive to your computer and remove it from the router:

```sh
$ scp -O "root@192.168.8.1:/tmp/gl-config-export-*.tar.gz" .
```

The archive holds Wi-Fi keys and WireGuard private keys. Keep it private and do not attach it to an issue.

## 2. Import on this image

```sh
$ scp -O gl-config-export-*.tar.gz root@192.168.8.1:/tmp/
# travelwrt-config-import /tmp/gl-config-export-*.tar.gz
```

This is a dry run: it prints every `uci` command with keys replaced by `********`, plus notes. Check it, then:

```sh
# travelwrt-config-import --apply /tmp/gl-config-export-*.tar.gz
# wifi reload; /etc/init.d/network reload; /etc/init.d/firewall reload
```

`--apply` first saves `/etc/config` to `/root/config-before-import-<date>.tar.gz` (restore with `tar -xzf FILE -C /`). Options: `--lan`, `--no-wifi`, `--no-wg`, `--no-uplink`, `--no-ssh`.

## Adjust by hand afterwards

The commands in the dry run are plain `uci`; copy, edit and run them yourself if you want something different, for example another SSID on 5 GHz or one more Travelmate uplink.

```sh
# uci show wireless | grep -E "ssid|disabled"
# uci show network | grep -i wg
```

## Not verified

Tested only with a fake `uci` and fixtures (`tests/config-migration.sh`), not on hardware:

- the exact format of GL's `address_v4` and `allowed_ips` (the import accepts comma or space separated lists and adds `/32` to an address without mask),
- the option names in GL's `wireless.sta` section and that GL stores only the current repeater network,
- the Travelmate uplink options (`device`, `ssid`, `enabled`), taken from the package's source.

If a result looks wrong, open an issue with the dry-run output; it hides the secrets, but check it before posting.
