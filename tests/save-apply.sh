#!/bin/sh
# Save on TravelWrt's pages (#235, #294, #295): staged with LuCI's own uci.js, applied with "Unsaved
# Changes" at the top. The backend's part is tested in extras.sh and setup.sh.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

[ "$(grep -rn "changes\.apply\|uci\.apply\|_('Save & Apply')" "$ROOT/rootfs/www" | grep -vcE "travelwrt/tools.js:.*if \(ok\) return ui.changes.apply|view/travelwrt/tunnels.js:.*this.handleSave\(ev, true\).then")" = 0 ] && ok "applied only by LuCI: its button at the top and its bar at the bottom" || fail "a page applies by itself"
# pages that are one form have LuCI's own bar: Save & Apply, Save, Reset
for f in mywifi guest extras devices uplink; do
	J=$R/view/travelwrt/$f.js
	grep -q "handleSave(ev) { return tools.formSave(this); }" "$J" && grep -q "return tools.formApply(this, mode)" "$J" && grep -q "handleReset()" "$J" && { [ $f = uplink ] || ! grep -q "_('Save')" "$J"; } && ok "$f: LuCI's bar at the bottom" || fail "$f: bar"
done
grep -rnE "/var/run/rpcd|/tmp/run/rpcd|TRAVELWRT_STAGE([^D]|$)" "$ROOT/rootfs" && fail "rpcd's own files used" || ok "rpcd's own files are left alone"
grep -q "uci.save()" "$R/travelwrt/tools.js" && grep -q "ui.changes.init()" "$R/travelwrt/tools.js" && ok "staged with uci.js, Unsaved Changes refreshed" || fail "stage"
grep -q "handleSave(ev, quiet)" "$R/view/travelwrt/tunnels.js" && grep -q "return this.handleSave(ev, true).then(() => ui.changes.apply(mode == '0'))" "$R/view/travelwrt/tunnels.js" && ! grep -q "_('Save')" "$R/travelwrt/vpnswitch.js" && ok "tunnels: LuCI's bar on the tab Switch & kill switch" || fail "tunnels: bar"

# only these calls answer with a plan; everything else acts at once (switches, actions)
J=$ROOT/rootfs/usr/libexec/rpcd/travelwrt-tools
for m in client_name exception_uplink guest_set leds_set leds_names schedule_set device_times lan_address lan_wanport server_on server_off ddns_set ddns_off wifi_bssid usb_speed hw_set; do
	grep -q "^	$m) plan; " "$J" && ok "$m planned" || fail "$m planned"
done
grep -A1 "^	exception_domains)" "$J" | grep -q plan && ok "exception_domains planned" || fail "exception_domains planned"
! grep -qE "^	(client_block|exception_device|guest_power|server_add|server_remove)\) plan" "$J" && ok "switches and actions act at once" || fail "an action is planned"
n=$(grep -c ') plan; ' "$ROOT/rootfs/usr/libexec/rpcd/travelwrt-setup")
[ "$n" = 2 ] && ok "travelwrt-setup: wifi and system planned" || fail "travelwrt-setup planned calls: $n"
python3 - "$ROOT" <<'PY' && ok "ACL: the pages may list and apply what they stage" || fail "ACL for staged changes"
import json, sys
a = json.load(open(sys.argv[1] + "/rootfs/usr/share/rpcd/acl.d/luci-app-travelwrt.json"))
for g, confs in (("luci-app-travelwrt-setup", ["wireless", "system"]), ("luci-app-travelwrt-extras", ["network", "travelwrt", "firewall", "dhcp", "system", "ddns"]), ("luci-app-travelwrt-devices", ["travelwrt"]), ("luci-app-travelwrt-uplink", ["travelmate"]), ("luci-app-travelwrt-switch", ["travelwrt"])):
    for m in ("read", "write"):
        assert all(c in a[g][m]["uci"] for c in confs), (g, m)
    assert a[g]["read"]["file"]["/usr/libexec/luci-peeraddr"] == ["exec"], g
PY
U=$ROOT/rootfs/etc/uci-defaults/49-travelwrt-apply
grep -q '"$INITD" enable' "$U" && grep -qx "etc/uci-defaults/49-travelwrt-apply" "$ROOT/packages/travelwrt/files.list" && ok "travelwrt-apply enabled also on an upgrade (uci-defaults)" || fail "travelwrt-apply on upgrade"
grep -q 'TRAVELWRT_PLAN' "$ROOT"/rootfs/usr/libexec/rpcd/travelwrt && fail "the switch plugin stages" || ok "the switch plugin acts at once"
grep -q "import) plan; " "$ROOT"/rootfs/usr/libexec/rpcd/travelwrt-vpn && grep -q "name) plan; " "$ROOT"/rootfs/usr/libexec/rpcd/travelwrt-tunnel && ok "tunnel profiles are saved as settings (#295)" || fail "tunnel profiles do not stage"
python3 - "$ROOT" <<'PY' && ok "ACL: the Tunnels page may apply what it stages" || fail "ACL: tunnels uci"
import json, sys
for f, g in (("luci-app-travelwrt-tunnel", "luci-app-travelwrt-tunnel"), ("luci-app-travelwrt", "luci-app-travelwrt-vpn")):
    a = json.load(open(sys.argv[1] + "/rootfs/usr/share/rpcd/acl.d/" + f + ".json"))
    for m in ("read", "write"):
        assert all(c in a[g][m]["uci"] for c in ("network", "firewall", "dhcp", "travelwrt")), (g, m)
PY
U=$ROOT/rootfs/usr/libexec/rpcd/travelwrt-uplink
grep -q "^	mac) plan; " "$U" && grep -q "^	autologin) plan; " "$U" && grep -q '= 1 ] || plan; "$BIN" pin' "$U" && grep -q "tools.stage({ changes: all })" "$R/view/travelwrt/uplink.js" && ok "uplink: the dialog of a network stages, connecting acts at once" || fail "uplink: dialog"
grep -q "guest: call('guest', \['staged'\])" "$R/travelwrt/tools.js" && grep -q "tools.guest(1)" "$R/view/travelwrt/guest.js" && grep -q "callState(1)" "$R/view/travelwrt/mywifi.js" && ! grep -rq "tools.guest(1)" "$R/view/travelwrt/home.js" && ok "forms show what waits, the start page what is in use" || fail "staged view"
exit $FAIL
