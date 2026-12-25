#!/bin/sh
# The package feed's old address (mango2wrt-plus) becomes the new one (travelwrt) on install and
# update, also in the list the installer wrote; other lines and an empty or missing list stay.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
D=$ROOT/rootfs/etc/uci-defaults/05-travelwrt-feed-address
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }
export TRAVELWRT_FEED_LIST=$T/list

echo 'https://aimutant.github.io/mango2wrt-plus/25.12-rc/packages.adb' > "$T/list"
sh "$D"
eq "$(cat "$T/list")" 'https://aimutant.github.io/travelwrt/25.12-rc/packages.adb' "old address: the new one"
sh "$D"
eq "$(cat "$T/list")" 'https://aimutant.github.io/travelwrt/25.12-rc/packages.adb' "twice: no change"
printf '%s\n' 'https://example.net/feed/packages.adb' > "$T/list"
sh "$D"
eq "$(cat "$T/list")" 'https://example.net/feed/packages.adb' "another feed: untouched"
rm -f "$T/list"; sh "$D" && ok "no list: nothing to do" || fail "no list"
grep -q 'aimutant.github.io/travelwrt/' "$ROOT/rootfs/etc/apk/repositories.d/mango2-plus.list" && ok "the image's list: the new address" || fail "the image's list"
grep -qx "etc/uci-defaults/05-travelwrt-feed-address" "$ROOT/packages/travelwrt/files.list" && ok "packaged in travelwrt" || fail "packaged"
exit $FAIL
