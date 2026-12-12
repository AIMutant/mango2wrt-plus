#!/bin/sh
# Tests for gl-upgrade when online upgrade is switched off, and for the rpcd status call.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
GL=$ROOT/rootfs/usr/sbin/gl-upgrade
RPCD=$ROOT/rootfs/usr/libexec/rpcd/gl-upgrade
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
check() { n=$1; shift; if "$@"; then ok "$n"; else fail "$n"; fi; }

export GL_UPGRADE_CONF=$T/off.conf
echo 'ONLINE_UPGRADE="0"' > "$T/off.conf"

out=$(sh "$GL" check --json 2>/dev/null); rc=$?
check "off: check --json exits 0" test $rc -eq 0
check "off: check --json says disabled" sh -c "echo '$out' | grep -q '\"disabled\": true'"
check "off: check --json has update_available false" sh -c "echo '$out' | grep -q '\"update_available\": false'"
if command -v python3 >/dev/null 2>&1; then
	check "off: check --json is valid JSON" sh -c "echo '$out' | python3 -c 'import json,sys; json.load(sys.stdin)'"
fi

sh "$GL" check >/dev/null 2>"$T/err"; rc=$?
check "off: check exits 0" test $rc -eq 0
check "off: check explains why" grep -q "switched off" "$T/err"

sh "$GL" flash -y >/dev/null 2>&1; rc=$?
check "off: flash refuses" test $rc -eq 1
sh "$GL" download >/dev/null 2>&1; rc=$?
check "off: download refuses" test $rc -eq 1

# no network is touched when off: point the URL somewhere unreachable and still get an answer fast
echo 'ONLINE_UPGRADE="0"
RELEASES_API_URL="http://127.0.0.1:9/x"' > "$T/off.conf"
check "off: does not contact the server" sh -c "sh '$GL' check --json >/dev/null 2>&1"

# rpcd status call reports disabled without running a check
out=$(UPGRADE_BIN=/nonexistent sh "$RPCD" call status </dev/null 2>/dev/null)
check "rpcd status: disabled" sh -c "echo '$out' | grep -q '\"disabled\": true'"

# on: a dead server gives an error exit, not the disabled answer
echo 'ONLINE_UPGRADE="1"
RELEASES_API_URL="http://127.0.0.1:9/x"' > "$T/on.conf"
GL_UPGRADE_CONF=$T/on.conf sh "$GL" check --json >"$T/o" 2>/dev/null; rc=$?
check "on: dead server fails" test $rc -ne 0
check "on: no disabled answer" sh -c "! grep -q disabled '$T/o'"

exit $FAIL
