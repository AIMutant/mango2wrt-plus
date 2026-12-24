#!/bin/sh
# Save on TravelWrt's pages (#235, #294, #295): staged with LuCI's own uci.js, applied with "Unsaved
# Changes" at the top. The backend's part is tested in extras.sh and setup.sh.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

[ "$(grep -rn "changes\.apply\|uci\.apply\|_('Save & Apply')" "$ROOT/rootfs/www" | grep -vc "mg1300/tools.js:.*if (ok) return ui.changes.apply")" = 0 ] && ok "applied only by LuCI: its button at the top and its bar at the bottom" || fail "a page applies by itself"
# pages that are one form have LuCI's own bar: Save & Apply, Save, Reset
for f in mywifi guest; do
	grep -q "handleSave(ev, quiet)" "$R/view/mg1300/$f.js" && grep -q "tools.saveApply(this, ev, mode)" "$R/view/mg1300/$f.js" && grep -q "handleReset()" "$R/view/mg1300/$f.js" && ! grep -q "_('Save')" "$R/view/mg1300/$f.js" && ok "$f: LuCI's bar at the bottom" || fail "$f: bar"
done
grep -rnE "/var/run/rpcd|/tmp/run/rpcd|MG1300_STAGE" "$ROOT/rootfs" && fail "rpcd's own files used" || ok "rpcd's own files are left alone"
grep -q "uci.save()" "$R/mg1300/tools.js" && grep -q "ui.changes.init()" "$R/mg1300/tools.js" && ok "staged with uci.js, Unsaved Changes refreshed" || fail "stage"
for f in view/mg1300/mywifi.js view/mg1300/extras.js view/mg1300/guest.js; do
	grep -q "tools.stage(res" "$R/$f" && ok "$f stages" || fail "$f stages"
done
grep -q "m.save().then(() => tools.saved())" "$R/mg1300/vpnswitch.js" && ok "slide switch: Save" || fail "slide switch: Save"

# only these calls answer with a plan; everything else acts at once (switches, actions)
n=$(grep -c 'MG1300_PLAN=1' "$ROOT/rootfs/usr/libexec/rpcd/mg1300-tools")
[ "$n" = 4 ] && ok "mg1300-tools: lan_address, lan_wanport, guest_set, wifi_bssid planned (4)" || fail "mg1300-tools planned calls: $n"
n=$(grep -c 'MG1300_PLAN=1' "$ROOT/rootfs/usr/libexec/rpcd/mg1300-setup")
[ "$n" = 1 ] && ok "mg1300-setup: wifi planned; system (password, time zone) at once" || fail "mg1300-setup planned calls: $n"
python3 - "$ROOT" <<'PY' && ok "ACL: the pages may list and apply what they stage" || fail "ACL for staged changes"
import json, sys
a = json.load(open(sys.argv[1] + "/rootfs/usr/share/rpcd/acl.d/luci-app-mg1300.json"))
for g, confs in (("luci-app-mg1300-setup", ["wireless", "system"]), ("luci-app-mg1300-extras", ["network", "mg1300"])):
    for m in ("read", "write"):
        assert all(c in a[g][m]["uci"] for c in confs), (g, m)
    assert a[g]["read"]["file"]["/usr/libexec/luci-peeraddr"] == ["exec"], g
PY
U=$ROOT/rootfs/etc/uci-defaults/49-mg1300-apply
grep -q '"$INITD" enable' "$U" && grep -qx "etc/uci-defaults/49-mg1300-apply" "$ROOT/packages/travelwrt/files.list" && ok "mg1300-apply enabled also on an upgrade (uci-defaults)" || fail "mg1300-apply on upgrade"
grep -L 'MG1300_PLAN' "$ROOT"/rootfs/usr/libexec/rpcd/mg1300 "$ROOT"/rootfs/usr/libexec/rpcd/mg1300-uplink "$ROOT"/rootfs/usr/libexec/rpcd/mg1300-vpn | wc -l | grep -qx 3 && ok "other plugins act at once" || fail "other plugins stage"
exit $FAIL
