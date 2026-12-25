#!/bin/sh
# The ucode plugin of rpcd (#263): ubus object "travelwrt-state", read inside rpcd. The tests have no
# rpcd and usually no ucode: here its wiring (methods, ACL, pages) and the rule that keeps rpcd
# from waiting for itself; its answers are compared with the shell commands on the router.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
P=$ROOT/rootfs/usr/share/rpcd/ucode/travelwrt
pass=0; failed=0
ok() { echo "ok   $1"; pass=$((pass + 1)); }
fail() { echo "FAIL $1"; failed=$((failed + 1)); }

methods=$(sed -n "/'travelwrt-state': {/,/^	}/s/^		\([a-z_]*\): { call: guard(.*/\1/p" "$P" | sort | xargs)
[ "$methods" = "clients path uplink vpn" ] && ok "methods: $methods" || fail "methods: $methods"

python3 - "$ROOT" "$methods" <<'PY' && ok "every method granted by an ACL, every call of a page answered" || fail "ACL or pages"
import json, glob, re, sys
root, methods = sys.argv[1], set(sys.argv[2].split())
granted = set()
for p in glob.glob(root + '/rootfs/usr/share/rpcd/acl.d/*.json'):
    for g in json.load(open(p)).values():
        granted |= set(g.get('read', {}).get('ubus', {}).get('travelwrt-state', []))
used = set()
for p in glob.glob(root + '/rootfs/www/luci-static/resources/**/*.js', recursive=True):
    s = open(p).read()
    used |= set(re.findall(r"object: 'travelwrt-state', method: '(\w+)'", s))
    if "object: 'travelwrt-state', method: method" in s:
        used |= set(re.findall(r"state\('(\w+)'\)", s))
missing = (methods - granted) | (used - methods)
if missing: print('  missing:', sorted(missing))
sys.exit(1 if missing or not used else 0)
PY

# rpcd answers one call at a time: an object it serves itself would never answer the plugin
if grep -nE "ubus\.call\('(iwinfo|luci|luci-rpc|file|uci|session|rpc-sys)'" "$P"; then fail "calls an object of rpcd itself"; else ok "no call of an object rpcd serves itself"; fi
grep -q '^usr/share/rpcd/ucode/travelwrt$' "$ROOT/packages/luci-app-travelwrt/files.list" && ok "packaged with luci-app-travelwrt" || fail "not packaged"
grep -q 'rpcd-mod-ucode' "$ROOT/packages/luci-app-travelwrt/Makefile" && ok "depends on rpcd-mod-ucode" || fail "dependency rpcd-mod-ucode"

if command -v ucode >/dev/null 2>&1; then
	ucode -c -o /dev/null "$P" && ok "ucode compiles it" || fail "ucode compile"
else
	echo "skip ucode compile (no ucode here)"
fi

echo "$pass passed, $failed failed"
[ "$failed" = 0 ]
