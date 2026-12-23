#!/bin/sh
# One VPN page in three parts and the TravelWrt menu in groups (#232), the menu button on a phone (#233).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
V=$R/view/mg1300/vpn.js
M=$R/menu-mg1300-easy.js
CSS=$ROOT/rootfs/www/luci-static/controlroom/cascade.css
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

grep -q "\['status', _('Status')\], \['config', _('Configuration')\], \['switch', _('Slide switch')\]" "$V" && grep -q "'role': 'tablist'" "$V" && ok "VPN: one page, parts Status, Configuration, Slide switch" || fail "VPN parts"
grep -q "vpn-switch" "$V" && grep -q "if (!st.configured) return 'config';" "$V" && ok "VPN: the old address opens Slide switch, nothing set up opens Configuration" || fail "VPN first part"
[ ! -e "$R/view/mg1300/switch.js" ] && ! grep -q "view/mg1300/switch.js" "$ROOT/packages/luci-app-travelwrt/files.list" && ok "VPN switch is no page of its own any more" || fail "switch.js still there"
grep -q "'class': 'mg1300-expert'" "$R/mg1300/vpnswitch.js" && ok "Slide switch: interface, uplink check, waiting times under Expert" || fail "expert fold"
if grep -rn "L.url('admin/travel/vpn-switch')" "$R/view" "$M" >/dev/null; then fail "a page still links the old VPN switch address"; else ok "no page links the old VPN switch address"; fi

grep -q "sessionStorage.setItem('mg1300-vpn-part', id)" "$V" && ok "VPN: the part stays open over LuCI's reload after Save & Apply" || fail "VPN part after reload"
grep -q "(vpn-switch|mg1300-switch)" "$V" && ok "VPN: both old addresses of VPN switch open Slide switch" || fail "VPN old addresses"
grep -q "callAccess('access-group', 'luci-app-mg1300-switch', 'write')" "$V" && python3 -c "
import json,sys; m=json.load(open('$ROOT/rootfs/usr/share/luci/menu.d/luci-app-mg1300.json'))
sys.exit(0 if m['admin/travel/vpn']['depends']=={'acl':['luci-app-mg1300-vpn']} else 1)" && ok "VPN: the page needs the VPN rights only; Slide switch shows with its own" || fail "VPN rights"
# the menu in groups; the paths stay
python3 - "$ROOT" <<'PY' && ok "menu: groups Internet, My network, Tunnel, System; My Wi-Fi, no Basics; VPN once" || fail "menu groups"
import json, re, sys
root = sys.argv[1]
src = open(root + "/rootfs/www/luci-static/resources/menu-mg1300-easy.js").read()
body = src[src.index("const TRAVEL = ["):src.index("];", src.index("const TRAVEL = ["))]
items = re.findall(r"^\t(?:\['([^']+)', _\('([^']+)'\)\]|_\('([^']+)'\)),?$", body, re.M)
seq = [("head", h) if h else (p, t) for p, t, h in items]
want = [("admin/travel/home", "Start"), ("head", "Internet"), ("admin/travel/uplink", "Wi-Fi uplink"), ("admin/travel/diagnose", "Diagnose"),
	("head", "My network"), ("admin/travel/network", "Network map"), ("admin/travel/wifi", "My Wi-Fi"), ("admin/travel/guest-wifi", "Guest Wi-Fi"), ("admin/travel/devices", "Devices"),
	("head", "Tunnel"), ("admin/travel/vpn", "VPN"), ("admin/travel/tunnel", "Other tunnels"), ("admin/travel/tor", "Tor"),
	("head", "System"), ("admin/travel/more", "More functions"), ("admin/system/gl-upgrade", "Updates"), ("admin/travel/capture", "Capture")]
assert seq == want, seq
m = json.load(open(root + "/rootfs/usr/share/luci/menu.d/luci-app-mg1300.json"))
m.update(json.load(open(root + "/rootfs/usr/share/luci/menu.d/luci-app-mg1300-sniffer.json")))
m["admin/travel/tunnel"] = json.load(open(root + "/rootfs/usr/share/luci/menu.d/luci-app-mg1300-tunnel.json"))["admin/travel/tunnel"]
m["admin/travel/tor"] = json.load(open(root + "/rootfs/usr/share/luci/menu.d/luci-app-mg1300-tor.json"))["admin/travel/tor"]
# other themes show the plain list in the same order
order = [p for p, t in want if p.startswith("admin/travel/")]
got = sorted((p for p in order), key=lambda p: m[p].get("order", 0))
assert got == order, got
assert m["admin/travel/wifi"]["title"] == "My Wi-Fi" and m["admin/travel/vpn"]["title"] == "VPN"
# Basics is gone: its address opens My Wi-Fi
assert "title" not in m["admin/travel/setup"] and m["admin/travel/setup"]["action"] == {"type": "alias", "path": "admin/travel/wifi"}
PY
grep -q "'mg1300-menu-head'" "$M" && grep -q "li.mg1300-menu-head" "$CSS" && ok "menu: group heads drawn by the theme" || fail "menu heads"
grep -q "id': 'mg1300-menu-btn'" "$M" && grep -q "'aria-expanded'" "$M" && grep -q "body.mg1300-menu-btn header #topmenu { display: none !important; }" "$CSS" && ok "phone: one menu button instead of a wrapping top bar, only in the easy view" || fail "menu button"
exit $FAIL
