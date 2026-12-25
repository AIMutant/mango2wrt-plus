#!/bin/sh
# One VPN page in three parts and the TravelWrt menu in groups (#232), the menu button on a phone (#233).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
V=$R/view/mg1300/tunnels.js
M=$R/menu-mg1300-easy.js
CSS=$ROOT/rootfs/www/luci-static/controlroom/cascade.css
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

grep -q "types.map(t => \[t, profiles.NAMES\[t\] || t\])" "$V" && grep -q "'switch', hasSwitch ? _('Switch & kill switch')" "$V" && grep -q "'role': 'tablist'" "$V" && ok "Tunnels: one page, a tab per type and Switch & kill switch" || fail "Tunnels tabs"
grep -q "(vpn-switch|mg1300-switch)" "$V" && grep -q "return 'tor';" "$V" && ok "Tunnels: the old addresses open their tab" || fail "Tunnels old addresses"
for old in vpn switch.js tor.js tunnel.js; do
	[ ! -e "$R/view/mg1300/${old%.js}.js" ] || fail "the page ${old%.js} is still there"
done
grep -q "'class': 'mg1300-expert'" "$R/mg1300/vpnswitch.js" && ok "Slide switch: uplink check, waiting times under Expert" || fail "expert fold"
if grep -rnE "L.url\('admin/travel/(vpn|vpn-switch|tor|tunnel)'\)" "$R/view" "$R/mg1300" "$M" >/dev/null; then fail "a page still links an old address"; else ok "no page links an old address"; fi
grep -q "sessionStorage.setItem('mg1300-tunnels-tab', id)" "$V" && ok "Tunnels: the tab stays open over LuCI's reload after Save & Apply" || fail "tab after reload"
grep -q "callAccess('access-group', 'luci-app-mg1300-switch', 'write')" "$V" && python3 -c "
import json,sys; m=json.load(open('$ROOT/rootfs/usr/share/luci/menu.d/luci-app-mg1300.json'))
sys.exit(0 if m['admin/travel/tunnels']['depends']=={'acl':['luci-app-mg1300-vpn']} else 1)" && ok "Tunnels: the page needs the VPN rights only; the slide switch shows with its own" || fail "Tunnels rights"
grep -q "p.start && p.configured" "$R/view/mg1300/home.js" && grep -q "profiles.link(p)" "$R/view/mg1300/home.js" && ok "start page: the chosen profiles, with a link to their tab" || fail "start page profiles"
# the menu in groups; the paths stay
python3 - "$ROOT" <<'PY' && ok "menu: groups Internet (with Tunnels), My network, System; My Wi-Fi, no Basics" || fail "menu groups"
import json, re, sys
root = sys.argv[1]
src = open(root + "/rootfs/www/luci-static/resources/menu-mg1300-easy.js").read()
body = src[src.index("const TRAVEL = ["):src.index("];", src.index("const TRAVEL = ["))]
items = re.findall(r"^\t(?:\['([^']+)', _\('([^']+)'\)\]|_\('([^']+)'\)),?$", body, re.M)
seq = [("head", h) if h else (p, t) for p, t, h in items]
want = [("admin/travel/home", "Start"), ("head", "Internet"), ("admin/travel/uplink", "Wi-Fi uplink"), ("admin/travel/diagnose", "Diagnose"),
	("admin/travel/tunnels", "Tunnels"),
	("head", "My network"), ("admin/travel/network", "Network map"), ("admin/travel/wifi", "My Wi-Fi"), ("admin/travel/guest-wifi", "Guest Wi-Fi"), ("admin/travel/devices", "Devices"), ("admin/travel/storage", "USB storage"),
	("head", "System"), ("admin/travel/more", "More functions"), ("admin/system/gl-upgrade", "Updates"), ("admin/travel/capture", "Capture")]
assert seq == want, seq
m = json.load(open(root + "/rootfs/usr/share/luci/menu.d/luci-app-mg1300.json"))
m.update(json.load(open(root + "/rootfs/usr/share/luci/menu.d/luci-app-mg1300-sniffer.json")))
m.update(json.load(open(root + "/rootfs/usr/share/luci/menu.d/luci-app-mg1300-storage.json")))
# other themes show the plain list in the same order
order = [p for p, t in want if p.startswith("admin/travel/")]
got = sorted((p for p in order), key=lambda p: m[p].get("order", 0))
assert got == order, got
assert m["admin/travel/wifi"]["title"] == "My Wi-Fi" and m["admin/travel/tunnels"]["title"] == "Tunnels"
# Basics is gone: its address opens My Wi-Fi
assert "title" not in m["admin/travel/setup"] and m["admin/travel/setup"]["action"] == {"type": "alias", "path": "admin/travel/wifi"}
PY
grep -q "'mg1300-menu-head'" "$M" && grep -q "li.mg1300-menu-head" "$CSS" && ok "menu: group heads drawn by the theme" || fail "menu heads"
grep -q "id': 'mg1300-menu-btn'" "$M" && grep -q "'aria-expanded'" "$M" && grep -q "body.mg1300-menu-btn header #topmenu { display: none !important; }" "$CSS" && ok "phone: one menu button instead of a wrapping top bar, only in the easy view" || fail "menu button"
exit $FAIL
