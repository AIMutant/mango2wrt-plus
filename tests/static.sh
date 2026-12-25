#!/bin/sh
# Static checks: shell syntax, package list, files that must exist and be executable.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAIL=0
fail() { echo "FAIL $1"; FAIL=1; }
ok()   { echo "ok   $1"; }

# shell syntax of everything that ships on the router
for f in $(grep -rIl '^#!/bin/sh' "$ROOT/rootfs" "$ROOT/build.sh" "$ROOT/tests" 2>/dev/null); do
	if sh -n "$f" 2>/dev/null; then ok "syntax $f"; else fail "syntax $f"; fi
done

# scripts called by the system must be executable
for f in rootfs/usr/sbin/travelwrt-switch rootfs/etc/init.d/travelwrt-switch \
         rootfs/etc/rc.button/BTN_0 rootfs/etc/rc.button/BTN_1 rootfs/etc/uci-defaults/40-travelwrt-tethering \
         rootfs/etc/uci-defaults/50-travelwrt-switch rootfs/etc/uci-defaults/45-travelwrt-wan-metric rootfs/usr/sbin/travelwrt-sniffer rootfs/usr/libexec/rpcd/travelwrt-sniffer \
         rootfs/usr/sbin/travelwrt-config-export rootfs/usr/sbin/travelwrt-config-import \
         rootfs/usr/sbin/travelwrt-adblock rootfs/etc/uci-defaults/95-travelwrt-adblock rootfs/etc/board.d/98-travelwrt-lan; do
	[ -x "$ROOT/$f" ] && ok "executable $f" || fail "executable $f"
done
# and every command, rpcd plugin and init script (the tests call them with sh, rpcd and procd do not)
n=0
for f in "$ROOT"/rootfs/usr/sbin/* "$ROOT"/rootfs/usr/libexec/rpcd/* "$ROOT"/rootfs/etc/init.d/*; do
	[ -x "$f" ] || { fail "executable ${f#"$ROOT"/}"; n=$((n + 1)); }
done
[ $n = 0 ] && ok "commands, rpcd plugins and init scripts are executable"

# awk: gsub(/\\/, "\\\\") doubles a backslash with mawk and gawk, but not with the router's BusyBox
# awk, and the JSON built from it is invalid (#154). "\\\\&" works with all of them.
if grep -rnF 'gsub(/\\/, "\\\\"' "$ROOT/rootfs" >/dev/null; then fail "awk: backslash escape that BusyBox awk does not do"; else ok "awk: backslash escapes work with BusyBox awk"; fi

# init scripts are enabled by the package (apk and the ImageBuilder do it), not by links of their own
[ ! -e "$ROOT/rootfs/etc/rc.d" ] && ok "no rc.d links in rootfs" || fail "rootfs/etc/rc.d: the packages enable their init scripts"

# LuCI views must at least parse (a stray apostrophe in a string breaks the whole page)
if command -v node >/dev/null 2>&1; then
	js=$(mktemp)
	find "$ROOT/rootfs/www" -name '*.js' > "$js"
	while IFS= read -r f; do
		if node --check "$f" 2>/dev/null; then ok "js syntax ${f#"$ROOT"/}"; else fail "js syntax ${f#"$ROOT"/}"; fi
	done < "$js"
	rm -f "$js"
else
	echo "skip js syntax (node not installed)"
fi

# links and anchors in README.md and docs/
if command -v python3 >/dev/null 2>&1; then
	python3 "$ROOT/tests/links.py" && ok "markdown links" || fail "markdown links"
else
	echo "skip markdown links (python3 not installed)"
fi

# menu names of earlier releases (the menu is TravelWrt; Setup, Basics and VPN switch are gone)
old=$(grep -rnE '(^|[^A-Za-z])Travel (>|➔) |System (>|➔) (Setup|Slide switch)|VPN switch"' "$ROOT/install.sh" "$ROOT/rootfs" "$ROOT/packages" "$ROOT/docs" "$ROOT/README.md")
[ -z "$old" ] && ok "no menu names of earlier releases" || fail "menu names of earlier releases: $old"

# a signal by name also hits a running init script of that name and ends it: ask procd instead
byname=$(grep -rnE "^[^#]*((killall|pkill)[^#]*[ \"'](dnsmasq|rpcd)|kill [^#]*(pidof|pgrep)[^#]*(dnsmasq|rpcd))" "$ROOT/rootfs" "$ROOT/packages" "$ROOT/install.sh")
[ -z "$byname" ] && ok "no signal to dnsmasq or rpcd by name" || fail "signalled by name: $byname"

# package list: every line is a name, '-name' or comment; the packages we depend on are in it
PK=$ROOT/configs/packages.txt
bad=$(grep -v -E '^[[:space:]]*(#.*)?$|^-?[a-z0-9][a-z0-9.+_-]*([[:space:]]+#.*)?$' "$PK")
[ -z "$bad" ] && ok "packages.txt format" || fail "packages.txt format: $bad"
for p in travelmate luci-app-travelmate wireguard-tools luci-proto-wireguard screen; do
	grep -q -E "^$p([[:space:]]|\$)" "$PK" && ok "package $p listed" || fail "package $p missing"
done

# the packages with OpenWrt's SDK of a release; the image (openwrt-mango2) puts travelwrt-mango2 in, its
# release source out: our own online upgrade settings (images of openwrt-mango2, its key)
grep -Eq '^OPENWRT_REF=\$\{OPENWRT_REF:-v[0-9]+\.[0-9]+\.[0-9]+\}$' "$ROOT/build.sh" && ok "build.sh pinned to an OpenWrt release" || fail "build.sh not pinned to an OpenWrt release"
! grep -q 'MANGO2_RELEASE\|make image' "$ROOT/build.sh" && ok "build.sh: packages only" || fail "build.sh still builds an image"
grep -q '^IMAGE_ASSET_NAME="mango2-travelwrt.bin"' "$ROOT/rootfs/etc/gl-upgrade.conf" && grep -q 'repos/AIMutant/openwrt-mango2"' "$ROOT/rootfs/etc/gl-upgrade.conf" && [ -f "$ROOT/rootfs/etc/gl-upgrade.d/mango2.pub" ] \
	&& ok "online upgrade: TravelWrt images of openwrt-mango2, with its key" || fail "online upgrade source"

# keep list: absolute paths only
bad=$(grep -v -E '^#|^$|^/' "$ROOT/rootfs/lib/upgrade/keep.d/travelwrt")
[ -z "$bad" ] && ok "keep.d paths absolute" || fail "keep.d: $bad"
for p in /root/ /etc/wireguard/ /etc/travelmate/; do
	grep -qx "$p" "$ROOT/rootfs/lib/upgrade/keep.d/travelwrt" && ok "keep $p" || fail "keep $p missing"
done

# every action in the workflows is pinned to a full commit SHA (a tag can be moved)
unpinned=$(grep -h -E '^[[:space:]-]*uses:' "$ROOT"/.github/workflows/*.yml | grep -v -E 'uses:[[:space:]]*[^@[:space:]]+@[0-9a-f]{40}([[:space:]]|$)')
[ -z "$unpinned" ] && ok "actions pinned to SHA" || fail "actions not pinned: $unpinned"

# default LAN address: 192.168.8.1 (not OpenWrt's 192.168.1.1), set by a board.d script
[ -x "$ROOT/rootfs/etc/board.d/98-travelwrt-lan" ] && grep -q 'ucidef_set_interface lan ipaddr 192.168.8.1' "$ROOT/rootfs/etc/board.d/98-travelwrt-lan" \
	&& ok "default LAN address 192.168.8.1" || fail "default LAN address script"

! grep -q 'board.json\|board-base.json' "$ROOT/rootfs/lib/upgrade/keep.d/travelwrt" && ok "board.json is not kept across upgrades" || fail "board.json is kept across upgrades"

# modules that are built but not installed (#33, #34)
[ -s "$ROOT/configs/modules.txt" ] && ok "configs/modules.txt: openwrt-mango2 checks the listed modules when it makes the image" || fail "configs/modules.txt"
n=$(grep -v '^[[:space:]]*\(#\|$\)' "$ROOT/configs/modules.txt" | grep -c '^kmod-')
[ "$n" -ge 8 ] && ok "modules.txt lists $n kernel modules" || fail "modules.txt is too short"
! grep -v '^[[:space:]]*\(#\|$\)' "$ROOT/configs/modules.txt" | grep -v '^kmod-' | grep -q . && ok "modules.txt holds only kmod- packages" || fail "modules.txt has other entries"
for m in kmod-usb-net-qmi-wwan kmod-usb-net-cdc-mbim kmod-usb-serial-option; do
	grep -q "^$m" "$ROOT/configs/modules.txt" && ok "modem module $m listed" || fail "modem module $m missing"
done
grep -q '^modemmanager' "$ROOT/configs/packages-modem.txt" && ok "packages-modem.txt names modemmanager" || fail "packages-modem.txt"
grep -q 'modules.txt' "$ROOT/docs/15-lte-modem.md" && grep -q '15-lte-modem' "$ROOT/docs/README.md" && ok "LTE doc is linked" || fail "LTE doc link"

# in a double-quoted shell text the backslash of \' would show on the page
! grep -rnE "[a-z]\\\\'[a-z] " "$ROOT/rootfs/usr/sbin" && ok "messages of the scripts: no backslash before an apostrophe" || fail "messages of the scripts: a backslash before an apostrophe"

exit $FAIL
