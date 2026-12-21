#!/bin/sh
# Save, then Save & Apply with rollback (#235): the pages and the rpcd wrappers. The backend
# (staged, not live, side effects after the apply, rollback) is tested in extras.sh and setup.sh.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
X=$R/view/mg1300/extras.js
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

grep -q "saveApply() { return this.saved().then(() => ui.changes.apply(true)); }" "$R/mg1300/tools.js" && ok "Save & Apply is LuCI's apply with rollback (checked)" || fail "saveApply"
grep -q "saved() { return Promise.resolve(ui.changes.init()); }" "$R/mg1300/tools.js" && ok "Save refreshes LuCI's Unsaved changes" || fail "saved"
grep -q "button('', _('Save'), ui.createHandlerFn(this, () => move(addr.value.trim(), 'lan', false)))" "$X" &&
	grep -q "button('cbi-button-action', _('Save & Apply')" "$X" && ok "address range: Save and Save & Apply (the main one)" || fail "address range buttons"
grep -q "if (res && res.staged) return tools.saveApply().then(() => res);" "$X" && ok "WAN socket: a switch, applied at once with rollback" || fail "WAN socket apply"
grep -q "l.pending ?" "$X" && ok "address range: says when a change waits for the apply" || fail "pending note"
grep -q "if (res.staged) {" "$R/view/mg1300/setup.js" && grep -q "ui.changes.apply(true)" "$R/view/mg1300/setup.js" && ok "Basics: Wi-Fi, country, time zone with rollback" || fail "setup apply"

# only these calls stage; everything else acts at once (switches, actions)
n=$(grep -c 'MG1300_STAGE=$(arg ubus_rpc_session)' "$ROOT/rootfs/usr/libexec/rpcd/mg1300-tools")
[ "$n" = 3 ] && ok "mg1300-tools: lan, lan_address, lan_wanport staged (3)" || fail "mg1300-tools staged calls: $n"
n=$(grep -c 'MG1300_STAGE=$(arg ubus_rpc_session)' "$ROOT/rootfs/usr/libexec/rpcd/mg1300-setup")
[ "$n" = 2 ] && ok "mg1300-setup: state and apply staged (2)" || fail "mg1300-setup staged calls: $n"
grep -L 'MG1300_STAGE' "$ROOT"/rootfs/usr/libexec/rpcd/mg1300 "$ROOT"/rootfs/usr/libexec/rpcd/mg1300-uplink "$ROOT"/rootfs/usr/libexec/rpcd/mg1300-vpn | wc -l | grep -qx 3 && ok "other plugins act at once" || fail "other plugins stage"
exit $FAIL
