#!/bin/sh
# Save on TravelWrt's pages (#235, #294, #295): staged with LuCI's own uci.js, applied with "Unsaved
# Changes" at the top. The backend's part is tested in extras.sh and setup.sh.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

[ "$(grep -rn "changes\.apply\|uci\.apply\|_('Save & Apply')" "$ROOT/rootfs/www" | grep -vcE "mg1300/tools.js:.*if \(ok\) return ui.changes.apply|view/mg1300/tunnels.js:.*this.handleSave\(ev, true\).then")" = 0 ] && ok "applied only by LuCI: its button at the top and its bar at the bottom" || fail "a page applies by itself"
# pages that are one form have LuCI's own bar: Save & Apply, Save, Reset
for f in mywifi guest extras devices uplink; do
	J=$R/view/mg1300/$f.js
	grep -q "handleSave(ev) { return tools.formSave(this); }" "$J" && grep -q "return tools.formApply(this, mode)" "$J" && grep -q "handleReset()" "$J" && { [ $f = uplink ] || ! grep -q "_('Save')" "$J"; } && ok "$f: LuCI's bar at the bottom" || fail "$f: bar"
done
grep -rnE "/var/run/rpcd|/tmp/run/rpcd|MG1300_STAGE([^D]|$)" "$ROOT/rootfs" && fail "rpcd's own files used" || ok "rpcd's own files are left alone"
grep -q "uci.save()" "$R/mg1300/tools.js" && grep -q "ui.changes.init()" "$R/mg1300/tools.js" && ok "staged with uci.js, Unsaved Changes refreshed" || fail "stage"
grep -q "handleSave(ev, quiet)" "$R/view/mg1300/tunnels.js" && grep -q "return this.handleSave(ev, true).then(() => ui.changes.apply(mode == '0'))" "$R/view/mg1300/tunnels.js" && ! grep -q "_('Save')" "$R/mg1300/vpnswitch.js" && ok "tunnels: LuCI's bar on the tab Switch & kill switch" || fail "tunnels: bar"

# only these calls answer with a plan; everything else acts at once (switches, actions)
J=$ROOT/rootfs/usr/libexec/rpcd/mg1300-tools
for m in client_name exception_uplink guest_set leds_set leds_names schedule_set device_times lan_address lan_wanport server_on server_off ddns_set ddns_off wifi_bssid usb_speed hw_set; do
	grep -q "^	$m) plan; " "$J" && ok "$m planned" || fail "$m planned"
done
grep -A1 "^	exception_domains)" "$J" | grep -q plan && ok "exception_domains planned" || fail "exception_domains planned"
! grep -qE "^	(client_block|exception_device|guest_power|server_add|server_remove)\) plan" "$J" && ok "switches and actions act at once" || fail "an action is planned"
n=$(grep -c ') plan; ' "$ROOT/rootfs/usr/libexec/rpcd/mg1300-setup")
[ "$n" = 2 ] && ok "mg1300-setup: wifi and system planned" || fail "mg1300-setup planned calls: $n"
python3 - "$ROOT" <<'PY' && ok "ACL: the pages may list and apply what they stage" || fail "ACL for staged changes"
import json, sys
a = json.load(open(sys.argv[1] + "/rootfs/usr/share/rpcd/acl.d/luci-app-mg1300.json"))
for g, confs in (("luci-app-mg1300-setup", ["wireless", "system"]), ("luci-app-mg1300-extras", ["network", "mg1300", "firewall", "dhcp", "system", "ddns"]), ("luci-app-mg1300-devices", ["mg1300"]), ("luci-app-mg1300-uplink", ["travelmate"]), ("luci-app-mg1300-switch", ["mg1300"])):
    for m in ("read", "write"):
        assert all(c in a[g][m]["uci"] for c in confs), (g, m)
    assert a[g]["read"]["file"]["/usr/libexec/luci-peeraddr"] == ["exec"], g
PY
U=$ROOT/rootfs/etc/uci-defaults/49-mg1300-apply
grep -q '"$INITD" enable' "$U" && grep -qx "etc/uci-defaults/49-mg1300-apply" "$ROOT/packages/travelwrt/files.list" && ok "mg1300-apply enabled also on an upgrade (uci-defaults)" || fail "mg1300-apply on upgrade"
grep -q 'MG1300_PLAN' "$ROOT"/rootfs/usr/libexec/rpcd/mg1300 && fail "the switch plugin stages" || ok "the switch plugin acts at once"
grep -q "import) plan; " "$ROOT"/rootfs/usr/libexec/rpcd/mg1300-vpn && grep -q "name) plan; " "$ROOT"/rootfs/usr/libexec/rpcd/mg1300-tunnel && ok "tunnel profiles are saved as settings (#295)" || fail "tunnel profiles do not stage"
python3 - "$ROOT" <<'PY' && ok "ACL: the Tunnels page may apply what it stages" || fail "ACL: tunnels uci"
import json, sys
for f, g in (("luci-app-mg1300-tunnel", "luci-app-mg1300-tunnel"), ("luci-app-mg1300", "luci-app-mg1300-vpn")):
    a = json.load(open(sys.argv[1] + "/rootfs/usr/share/rpcd/acl.d/" + f + ".json"))
    for m in ("read", "write"):
        assert all(c in a[g][m]["uci"] for c in ("network", "firewall", "dhcp", "mg1300")), (g, m)
PY
U=$ROOT/rootfs/usr/libexec/rpcd/mg1300-uplink
grep -q "^	mac) plan; " "$U" && grep -q "^	autologin) plan; " "$U" && grep -q '= 1 ] || plan; "$BIN" pin' "$U" && grep -q "tools.stage({ changes: all })" "$R/view/mg1300/uplink.js" && ok "uplink: the dialog of a network stages, connecting acts at once" || fail "uplink: dialog"
grep -q "guest: call('guest', \['staged'\])" "$R/mg1300/tools.js" && grep -q "tools.guest(1)" "$R/view/mg1300/guest.js" && grep -q "callState(1)" "$R/view/mg1300/mywifi.js" && ! grep -rq "tools.guest(1)" "$R/view/mg1300/home.js" && ok "forms show what waits, the start page what is in use" || fail "staged view"
exit $FAIL
