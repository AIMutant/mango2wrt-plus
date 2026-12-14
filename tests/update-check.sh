#!/bin/sh
# Tests for the update check of the LuCI footer (#88): mg1300-update-check and its cron entry.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/libexec/mg1300-update-check
DEF=$ROOT/rootfs/etc/uci-defaults/48-mg1300-update-check
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
# gl-upgrade stand-in: prints $ANSWER and counts its calls
printf '#!/bin/sh\necho call >> "$T_CALLS"\nprintf "%%s" "$ANSWER"\n' > "$T/gl-upgrade"
chmod +x "$T/bin/"* "$T/gl-upgrade"
export PATH=$T/bin:$PATH T_CALLS=$T/calls GL_UPGRADE_CONF=$T/conf GL_UPGRADE_LOCAL=$T/local MG1300_UPGRADE_BIN=$T/gl-upgrade MG1300_UPGRADE_CACHE=$T/cache
C=$T/cache/cached_status.json
run() { : > "$T_CALLS"; ANSWER=$1 sh "$BIN"; }
calls() { wc -l < "$T_CALLS" | tr -d ' '; }

NEW='{"local_version":"v1-mg1300.1-rc1","remote_version":"v1-mg1300.1","update_available":true}'
SAME='{"local_version":"v1-mg1300.1","remote_version":"v1-mg1300.1","update_available":false}'

echo 'ONLINE_UPGRADE="0"' > "$T/conf"
run "$NEW"
eq "$(calls)" 0 "online upgrade off: GitHub is not asked"
[ -f "$C" ] && fail "online upgrade off: no status written" || ok "online upgrade off: no status written"

echo 'ONLINE_UPGRADE="1"' > "$T/local"
run "$NEW"
eq "$(calls)" 1 "switched on in gl-upgrade.local: checked"
grep -q '"update_available":true' "$C" && ok "update found: status for the footer" || fail "update found: status for the footer"

run '{"error":"Failed to contact update server"}'
grep -q '"update_available":true' "$C" && ok "GitHub not reachable: last good answer kept" || fail "GitHub not reachable: last good answer kept"
run ""
grep -q '"update_available":true' "$C" && ok "empty answer: last good answer kept" || fail "empty answer: last good answer kept"

run "$SAME"
grep -q '"update_available":false' "$C" && ok "up to date: status updated" || fail "up to date: status updated"
[ -f "$C.new" ] && fail "no temporary file left" || ok "no temporary file left"

# cron entry: added once
CR=$T/crontabs/root
MG1300_CRONTAB=$CR sh "$DEF"; MG1300_CRONTAB=$CR sh "$DEF"
eq "$(grep -c mg1300-update-check "$CR")" 1 "cron entry added once"
grep -q '^23 \*/6 \* \* \* /usr/libexec/mg1300-update-check$' "$CR" && ok "cron: every 6 hours" || fail "cron: every 6 hours"
printf '0 3 * * * /bin/true\n' > "$CR"; MG1300_CRONTAB=$CR sh "$DEF"
grep -q '/bin/true' "$CR" && ok "cron: existing entries kept" || fail "cron: existing entries kept"
grep -q '/etc/crontabs/' "$ROOT/rootfs/lib/upgrade/keep.d/mg1300" && ok "crontab kept across upgrades" || fail "crontab kept across upgrades"

# footer: green only for a real update
F=$ROOT/rootfs/usr/share/ucode/luci/template/themes/controlroom/footer.ut
grep -q "mgst.update_available === true" "$F" && ok "footer: green only when update_available is true" || fail "footer: update_available check"
grep -q "entityencode(mgnew)" "$F" && ok "footer: new version escaped" || fail "footer: new version escaped"
grep -q "footer a.mg1300-update" "$ROOT/rootfs/www/luci-static/controlroom/cascade.css" && ok "theme: green style" || fail "theme: green style"

exit $FAIL
