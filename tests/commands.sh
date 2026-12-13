#!/bin/sh
# Scripts in the image must only use commands the router has: the development machine has
# GNU tools that BusyBox on the router lacks (paste broke the Wi-Fi scan on rc3).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
cd "$ROOT" || exit 1
files=$(grep -rlE '^#!.*(/sh|ash)' rootfs/ 2>/dev/null; ls rootfs/etc/uci-defaults/* rootfs/etc/board.d/* rootfs/etc/rc.button/* 2>/dev/null)
for c in $(grep -v '^#' tests/fixtures/missing-on-router.txt); do
	# the command at the start of a line, after a pipe, ;, &&, ||, $( or a backtick; comments skipped
	# shellcheck disable=SC2086 # $files is a list of paths without spaces
	hits=$(grep -nE "(^|[|;&(\`]|\\\$\\(|then |do )[[:space:]]*$c( |\$)" $files 2>/dev/null | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#')
	if [ -z "$hits" ]; then ok "no script calls $c"; else fail "$c is missing on the router: $hits"; fi
done
exit $FAIL
