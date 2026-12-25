#!/bin/sh
# Tests for etc/uci-defaults/50-travelwrt-switch: switch function by board, tunnel LED only where it exists.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UD=$ROOT/rootfs/etc/uci-defaults/50-travelwrt-switch
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/uci" <<'X'
#!/bin/sh
[ "$1" = -q ] && shift
case $1 in
get) v=$(grep "^$2=" "$UCIDB" | tail -1); [ -n "$v" ] && echo "${v#*=}" || exit 1 ;;
set) echo "$2" >> "$UCIDB" ;;
batch) while read -r c a; do [ "$c" = set ] && echo "$a" | tr -d "'" >> "$UCIDB"; done ;;
esac
exit 0
X
chmod +x "$T/uci"
run() { # board leds-present
	printf 'travelwrt.switch=switch\ntravelwrt.switch.action=wireguard\n' > "$T/db"
	echo "$1" > "$T/board"; rm -rf "$T/leds"; mkdir -p "$T/leds"
	[ "$2" = 1 ] && mkdir "$T/leds/white:system"
	UCIDB=$T/db TRAVELWRT_BOARD_FILE=$T/board TRAVELWRT_LEDS_DIR=$T/leds PATH=$T:$PATH sh "$UD"
}
get() { grep "^$1=" "$T/db" | tail -1 | cut -d= -f2-; }

run glinet,gl-mg1300 1
[ "$(get travelwrt.switch.action)" = wireguard ] && ok "GL-MG1300: switch keeps its function" || fail "GL-MG1300 switch"
[ "$(get system.led_tunnel.sysfs)" = white:system ] && ok "GL-MG1300: tunnel LED" || fail "GL-MG1300 LED"
run glinet,gl-mt3000 0
[ "$(get travelwrt.switch.action)" = wireguard ] && ok "other GL.iNet router: switch keeps its function" || fail "other GL switch"
[ -z "$(get system.led_tunnel)" ] && ok "no white:system LED: no tunnel LED" || fail "LED without white:system"
run example,router 0
[ "$(get travelwrt.switch.action)" = none ] && ok "other device: BTN_0 starts with no function" || fail "other device switch"
[ "$(get travelwrt.defaults.switch_board)" = 1 ] && ok "decided once" || fail "flag"
# again (apk upgrade) after the user chose a function: kept
echo "travelwrt.switch.action=guest" >> "$T/db"
UCIDB=$T/db TRAVELWRT_BOARD_FILE=$T/board TRAVELWRT_LEDS_DIR=$T/leds PATH=$T:$PATH sh "$UD"
[ "$(get travelwrt.switch.action)" = guest ] && ok "a function chosen later stays (apk upgrade)" || fail "chosen function replaced"
exit $FAIL
