#!/bin/sh
# uci-defaults/49-travelwrt-image-source: a router set up before rc6 takes the images of openwrt-mango2
# (a gl-upgrade.conf changed by hand, the image version that would count as newer than all of them).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
D=$ROOT/rootfs/etc/uci-defaults/49-travelwrt-image-source
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }
export GL_UPGRADE_CONF=$T/conf GL_UPGRADE_LOCAL=$T/local TRAVELWRT_VERSION_FILE=$T/version

printf '%s\n' 'INCLUDE_PRERELEASE="1"' 'RELEASES_API_URL="https://api.github.com/repos/AIMutant/travelwrt"' \
	'IMAGE_ASSET_NAME="openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin"' > "$T/conf"
echo 'v25.12.7-mg1300.1-rc5' > "$T/version"
sh "$D"
grep -qx 'RELEASES_API_URL="https://api.github.com/repos/AIMutant/openwrt-mango2"' "$T/conf" && ok "changed conf: the releases of openwrt-mango2" || fail "changed conf: source"
grep -qx 'IMAGE_ASSET_NAME="mango2-travelwrt.bin"' "$T/conf" && ok "changed conf: mango2-travelwrt.bin" || fail "changed conf: file name"
grep -qx 'INCLUDE_PRERELEASE="1"' "$T/conf" && ok "changed conf: the own setting stays" || fail "changed conf: own setting"
eq "$(cat "$T/version")" 'v25.12.7-mango2.0-rc5' "old image version: older than every image of openwrt-mango2"
sh "$D"
eq "$(cat "$T/version")" 'v25.12.7-mango2.0-rc5' "twice: no change"
echo 'RELEASES_API_URL="https://api.github.com/repos/AIMutant/mango2wrt-plus"' > "$T/local"
sh "$D"
grep -qx 'RELEASES_API_URL="https://api.github.com/repos/AIMutant/openwrt-mango2"' "$T/local" && ok "the old name too, also in gl-upgrade.local" || fail "gl-upgrade.local"
echo 'RELEASES_API_URL="https://git.example.net/api/v1/repos/me/fork"' > "$T/local"; echo 'v25.12.7-mango2.1' > "$T/version"
sh "$D"
grep -qx 'RELEASES_API_URL="https://git.example.net/api/v1/repos/me/fork"' "$T/local" && ok "a source of one's own stays" || fail "own source"
eq "$(cat "$T/version")" 'v25.12.7-mango2.1' "an image of openwrt-mango2 keeps its version"
echo 'test-abc1234' > "$T/version"; sh "$D"
eq "$(cat "$T/version")" 'test-abc1234' "a test build keeps its version"
rm -f "$T/conf" "$T/local" "$T/version"; sh "$D" && ok "nothing there: nothing to do" || fail "nothing there"
grep -qx 'etc/uci-defaults/49-travelwrt-image-source' "$ROOT/packages/travelwrt-mango2/files.list" && ok "packaged in travelwrt-mango2" || fail "packaged"
exit $FAIL
