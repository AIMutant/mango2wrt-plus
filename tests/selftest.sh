#!/bin/sh
# Tests for rootfs/usr/sbin/mg1300-selftest. The development machine is not a router,
# so the real checks fail; what is tested is that the script reports that cleanly.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/rootfs/usr/sbin/mg1300-selftest
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

out=$(MG1300_SYSINFO=$T/none sh "$S" --offline 2>&1); rc=$?
[ $rc -eq 1 ] && ok "not a router: exit 1" || fail "not a router: exit $rc"
echo "$out" | grep -q '^FAIL  board is' && ok "wrong board is reported" || fail "wrong board is reported"
echo "$out" | grep -q '^summary: pass=[0-9]* warn=[0-9]* fail=[0-9]*$' && ok "summary line" || fail "summary line"
echo "$out" | grep -q 'uplink checks skipped' && ok "--offline skips uplink checks" || fail "--offline skips uplink checks"

echo glinet,gl-mg1300 > "$T/board"
out=$(MG1300_SYSINFO=$T/board sh "$S" --offline 2>&1)
echo "$out" | grep -q '^ok    board: glinet,gl-mg1300' && ok "right board is accepted" || fail "right board is accepted"

# every FAIL line counts: the number in the summary matches the number of FAIL lines
n=$(echo "$out" | grep -c '^FAIL')
echo "$out" | grep -q "fail=$n\$" && ok "summary counts failures" || fail "summary counts failures"

# a stub 'ping' that answers, offline off: the ping check passes
mkdir "$T/bin"; printf '#!/bin/sh\nexit 0\n' > "$T/bin/ping"; chmod +x "$T/bin/ping"
out=$(PATH=$T/bin:$PATH MG1300_SYSINFO=$T/board sh "$S" 2>&1)
echo "$out" | grep -q '^ok    ping ' && ok "ping check passes with a stub" || fail "ping check passes with a stub"

exit $FAIL
