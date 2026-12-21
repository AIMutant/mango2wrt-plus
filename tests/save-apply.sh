#!/bin/sh
# Save, then Save & Apply with rollback (#235): the pages and the rpcd wrappers. The backend
# (staged, not live, side effects after the apply, rollback) is tested in extras.sh and setup.sh.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
X=$R/view/mg1300/extras.js
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

grep -q "return this.saved().then(() => ui.changes.apply(checked !== false))" "$R/mg1300/tools.js" && ok "Save & Apply is LuCI's apply with rollback (checked unless asked otherwise)" || fail "saveApply"
grep -q "Other changes wait to be applied too" "$R/mg1300/tools.js" && ok "other waiting changes of the session are named and need a yes" || fail "other changes"
grep -q "return tools.saveApply(\['network'\], net !== 'lan');" "$X" && ok "the router's own address without rollback (the old address can never confirm), the guest range with" || fail "lan unchecked"
grep -q "if (l.pending) { tools.info(" "$X" && ok "WAN socket: refused while an address change waits" || fail "WAN socket while pending"
grep -q "saved() { return Promise.resolve(ui.changes.init()); }" "$R/mg1300/tools.js" && ok "Save refreshes LuCI's Unsaved changes" || fail "saved"
grep -q "button('', _('Save'), ui.createHandlerFn(this, () => move(addr.value.trim(), 'lan', false)))" "$X" &&
	grep -q "button('cbi-button-action', _('Save & Apply')" "$X" && ok "address range: Save and Save & Apply (the main one)" || fail "address range buttons"
grep -q "if (res && res.staged) return tools.saveApply(\['network', 'mg1300'\]).then(ok => ok && res);" "$X" && ok "WAN socket: a switch, applied at once with rollback" || fail "WAN socket apply"
grep -q "l.pending ?" "$X" && ok "address range: says when a change waits for the apply" || fail "pending note"
grep -q "if (res.staged) {" "$R/view/mg1300/setup.js" && grep -q "return tools.saveApply(\['wireless', 'system'\]);" "$R/view/mg1300/setup.js" && ok "Basics: Wi-Fi, country, time zone with rollback" || fail "setup apply"

# only these calls stage; everything else acts at once (switches, actions)
n=$(grep -c 'MG1300_STAGE=$(arg ubus_rpc_session)' "$ROOT/rootfs/usr/libexec/rpcd/mg1300-tools")
[ "$n" = 3 ] && ok "mg1300-tools: lan, lan_address, lan_wanport staged (3)" || fail "mg1300-tools staged calls: $n"
n=$(grep -c 'MG1300_STAGE=$(arg ubus_rpc_session)' "$ROOT/rootfs/usr/libexec/rpcd/mg1300-setup")
[ "$n" = 1 ] && ok "mg1300-setup: apply staged; state stays live (the card Finish setup until applied)" || fail "mg1300-setup staged calls: $n"
python3 - "$ROOT" <<'PY' && ok "ACL: the pages may list and apply what they stage" || fail "ACL for staged changes"
import json, sys
a = json.load(open(sys.argv[1] + "/rootfs/usr/share/rpcd/acl.d/luci-app-mg1300.json"))
for g, confs in (("luci-app-mg1300-setup", ["wireless", "system"]), ("luci-app-mg1300-extras", ["network", "mg1300"])):
    for m in ("read", "write"):
        assert all(c in a[g][m]["uci"] for c in confs), (g, m)
    assert a[g]["read"]["file"]["/usr/libexec/luci-peeraddr"] == ["exec"], g
PY
U=$ROOT/rootfs/etc/uci-defaults/49-mg1300-apply
grep -q '"$INITD" enable' "$U" && grep -qx "etc/uci-defaults/49-mg1300-apply" "$ROOT/packages/mango2-travel/files.list" && ok "mg1300-apply enabled also on an upgrade (uci-defaults)" || fail "mg1300-apply on upgrade"
grep -L 'MG1300_STAGE' "$ROOT"/rootfs/usr/libexec/rpcd/mg1300 "$ROOT"/rootfs/usr/libexec/rpcd/mg1300-uplink "$ROOT"/rootfs/usr/libexec/rpcd/mg1300-vpn | wc -l | grep -qx 3 && ok "other plugins act at once" || fail "other plugins stage"
exit $FAIL
