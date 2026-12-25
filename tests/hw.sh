#!/bin/sh
# Tests for the parts of the router (travelwrt-hw): the slide switch from the device tree, LEDs that
# are not a radio's own, a USB 3 port; found once, a choice by hand stays, the switch's function
# goes and comes back with it; the pages show only what is in use.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
H=$ROOT/rootfs/usr/sbin/travelwrt-hw
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export TRAVELWRT_FOLLOW_DIR=$T
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir -p "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
for s in switch led leds usb; do printf '#!/bin/sh\necho "%s $*" >> "$T/calls"\n' "$s" > "$T/bin/$s"; done
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log T
export TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh TRAVELWRT_DT=$T/dt TRAVELWRT_LEDS_DIR=$T/leds TRAVELWRT_SYSUSB=$T/usb \
	TRAVELWRT_SWITCH_INITD=$T/bin/switch TRAVELWRT_LED_INITD=$T/bin/led TRAVELWRT_LEDS_BIN=$T/bin/leds TRAVELWRT_USB_BIN=$T/bin/usb TRAVELWRT_LEDS_RUN=$T/run

key() { mkdir -p "$T/dt/keys/$1"; printf "$2" > "$T/dt/keys/$1/linux,code"; }
# the GL-MG1300: slide switch (BTN_0), reset, USB power; blue:run and white:system next to the
# radios' own LEDs; a USB 2 and a USB 3 root hub
mango() {
	rm -rf "$T/dt" "$T/leds" "$T/usb"
	key switch '\000\000\001\000'; key reset '\000\000\001\230'; key usb-control '\000\000\001\001'
	mkdir -p "$T/leds/blue:run" "$T/leds/white:system" "$T/leds/mt76-phy0" "$T/leds/mt76-phy1"
	mkdir -p "$T/usb/usb1/1-0:1.0/usb1-port1" "$T/usb/usb2/2-0:1.0/usb2-port1"
	echo 480 > "$T/usb/usb1/speed"; echo 5000 > "$T/usb/usb2/speed"
}
# a router with a reset button only, the radios' LEDs and USB 2
plain() {
	rm -rf "$T/dt" "$T/leds" "$T/usb"
	key reset '\000\000\001\230'
	mkdir -p "$T/leds/mt76-phy0" "$T/usb/usb1/1-0:1.0/usb1-port1"; echo 480 > "$T/usb/usb1/speed"
}
switch_cfg() { printf 'travelwrt.switch=switch\ntravelwrt.switch.action=%s\n' "$1" > "$T/db"; }
get() { uci -q get "$1"; }

mango; switch_cfg wireguard; sh "$H" detect
eq "$(get travelwrt.hw.switch)/$(get travelwrt.hw.leds)/$(get travelwrt.hw.usb3)" 1/1/1 "Mango 2: slide switch, LEDs and USB 3 found"
eq "$(get travelwrt.switch.action)" wireguard "Mango 2: the switch keeps its function"
eq "$(sh "$H" status)" '{"switch":true,"leds":true,"usb3":true,"found":{"switch":true,"leds":true,"usb3":true}}' "status as JSON"

plain; switch_cfg wireguard; sh "$H" detect
eq "$(get travelwrt.hw.switch)/$(get travelwrt.hw.leds)/$(get travelwrt.hw.usb3)" 0/0/0 "a router without them: none found (the radios' LEDs do not count)"
eq "$(get travelwrt.switch.action)" none "no slide switch: it has no function"
sh "$H" has switch && fail "has: no switch" || ok "has: no switch"

# a choice by hand stays at the next detect (update), and only "force" looks again
sh "$H" set leds 1 >/dev/null
sh "$H" detect
eq "$(get travelwrt.hw.leds)" 1 "a choice by hand stays after detect"
sh "$H" detect force
eq "$(get travelwrt.hw.leds)" 0 "detect force: as found"

# switched by hand: the function goes and comes back
mango; switch_cfg guest; sh "$H" detect; : > "$T/calls"
eq "$(sh "$H" set switch 0)" '{"ok":true}' "set switch 0"
eq "$(get travelwrt.switch.action)/$(get travelwrt.hw.switch_action)" none/guest "switch off: no function, the old one kept"
grep -q "switch restart" "$T/calls" && ok "switch off: travelwrt-switch restarts" || fail "switch off: travelwrt-switch restarts"
sh "$H" set switch 1 >/dev/null
eq "$(get travelwrt.switch.action)" guest "switch on again: its function back"
eq "$(get travelwrt.hw.switch_action)" "" "switch on again: nothing kept"

# LEDs off: OpenWrt's LED settings again; on: the LEDs by state
: > "$T/calls"; sh "$H" set leds 0 >/dev/null
grep -q "^led restart" "$T/calls" && ok "LEDs off: OpenWrt's LEDs again" || fail "LEDs off: OpenWrt's LEDs again"
: > "$T/calls"; sh "$H" set leds 1 >/dev/null
grep -q "^leds apply" "$T/calls" && ok "LEDs on: the states again" || fail "LEDs on: the states again"
# USB 3 off while the port is held at USB 2.0: let go
uci set travelwrt.usb=usb; uci set travelwrt.usb.usb2_only=1; : > "$T/calls"; sh "$H" set usb3 0 >/dev/null
grep -q "^usb speed usb3" "$T/calls" && ok "USB 3 off: the port is let go" || fail "USB 3 off: the port is let go"

# detect: the same follow-up as by hand when a part goes out of use (review of #251)
mango; switch_cfg wireguard; sh "$H" detect; uci set travelwrt.usb=usb; uci set travelwrt.usb.usb2_only=1
rm -rf "$T/leds"/blue:run "$T/leds"/white:system "$T/usb/usb2"; : > "$T/calls"
sh "$H" detect force
grep -q "^led restart" "$T/calls" && grep -q "^usb speed usb3" "$T/calls" && ok "detect force: LEDs back to OpenWrt, USB port let go" || fail "detect force follow-up ($(cat "$T/calls"))"
: > "$T/calls"; sh "$H" detect
[ ! -s "$T/calls" ] && ok "detect without a change: nothing restarted" || fail "detect without a change ($(cat "$T/calls"))"
# no LEDs in use: a schedule or the switch leaves OpenWrt's LEDs alone
grep -A2 "^cmd_off() {" "$ROOT/rootfs/usr/sbin/travelwrt-leds" | grep -q 'travelwrt.hw.leds' && grep -A2 "^cmd_on() {" "$ROOT/rootfs/usr/sbin/travelwrt-leds" | grep -q 'travelwrt.hw.leds' &&
	ok "LEDs off/on (schedule, switch): nothing while no LEDs are in use" || fail "LEDs off/on without LEDs"
# no switch: the part Settings keeps the kill switch and the rest
grep -q "render(profiles, noSwitch)" "$ROOT/rootfs/www/luci-static/resources/travelwrt/vpnswitch.js" && grep -q "vswitch.render(st.profiles || \[\], !hasSwitch)" "$ROOT/rootfs/www/luci-static/resources/view/travelwrt/tunnels.js" &&
	ok "no switch: kill switch and expert settings stay reachable" || fail "no switch: settings reachable"

# wrong input
sh "$H" set fan 1 >/dev/null 2>&1 && fail "unknown part refused" || ok "unknown part refused"
echo "$(sh "$H" set leds 2)" | grep -q error && ok "0 or 1 only" || fail "0 or 1 only"
# before detect (a router updated from before): everything in use, so nothing disappears
: > "$T/db"
eq "$(sh "$H" status | cut -c1-39)" '{"switch":true,"leds":true,"usb3":true,' "not looked yet: all in use"

# the others follow
grep -q 'travelwrt.hw.switch)" = 0' "$ROOT/rootfs/usr/sbin/travelwrt-switch" && ok "switch events ignored without a switch" || fail "switch events"
grep -q 'travelwrt.hw.leds)" != 0' "$ROOT/rootfs/usr/sbin/travelwrt-leds" && ok "LEDs by state off without LEDs" || fail "LEDs by state"
grep -q 'travelwrt.hw.usb3)" != 0' "$ROOT/rootfs/usr/sbin/travelwrt-usb" && ok "USB 2.0 hold off without a USB 3 port" || fail "USB hold"
grep -q '"has_switch"' "$ROOT/rootfs/usr/libexec/rpcd/travelwrt" && ok "VPN state says whether there is a switch" || fail "has_switch"
V=$ROOT/rootfs/www/luci-static/resources/view/travelwrt
grep -q "hasSwitch ? _('Switch & kill switch') : _('Kill switch')" "$V/tunnels.js" && ok "Tunnels: the tab is called Kill switch without a slide switch" || fail "Tunnels tab"
grep -q "this.hw.leds ? this.leds(d)" "$V/extras.js" && grep -q "this.hw.usb3 ? this.usb(u)" "$V/extras.js" && ok "More functions: LEDs and USB only when in use" || fail "More functions cards"
grep -q "hardware_support.yml" "$V/extras.js" && [ -f "$ROOT/.github/ISSUE_TEMPLATE/hardware_support.yml" ] && ok "a part not found: link to the support request" || fail "support link"
grep -qx "usr/sbin/travelwrt-hw" "$ROOT/packages/travelwrt/files.list" && grep -qx "etc/uci-defaults/51-travelwrt-hw" "$ROOT/packages/travelwrt/files.list" && ok "packaged" || fail "packaged"

exit $FAIL
