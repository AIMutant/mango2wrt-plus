#!/bin/sh
# Tests for the checks this image adds to mg1300-selftest of openwrt-mango2 (selftest.d). The self-test
# sources them with its ok, warn, fail, info and have; here they are stand-ins.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
D=$ROOT/rootfs/usr/share/travelwrt/selftest.d/50-mango2wrt-plus.sh
FAIL=0
pass() { echo "ok   $1"; }
bad()  { echo "FAIL $1"; FAIL=1; }

[ -f "$D" ] && pass "selftest.d snippet exists" || bad "selftest.d snippet exists"
[ ! -x "$D" ] && pass "sourced, not run: not executable" || bad "sourced, not run: not executable"
out=$(sh -c '
	ok() { echo "ok:$*"; }; warn() { echo "warn:$*"; }; fail() { echo "fail:$*"; }; info() { :; }
	have() { return 1; }; pgrep() { return 1; }; uci() { return 1; }
	. "$1"; echo END' _ "$D" 2>&1)
case $out in *END) pass "runs to the end with nothing installed" ;; *) bad "runs to the end ($out)" ;; esac
echo "$out" | grep -q '^warn:apk not found' && pass "no apk: a warning" || bad "no apk: a warning"
echo "$out" | grep -q '^warn:travelwrt-switch is not running' && pass "switch daemon checked" || bad "switch daemon checked"
echo "$out" | grep -q '^warn:no Wi-Fi radio radio_2g' && pass "radio names checked" || bad "radio names checked"
! echo "$out" | grep -q '^fail:' && pass "nothing fails without a router" || bad "nothing fails without a router"
exit $FAIL
