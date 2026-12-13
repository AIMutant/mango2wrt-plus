#!/bin/sh
# Tests for rootfs/usr/sbin/mg1300-usb-power and the USB power node of the device tree (#26)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
B=$ROOT/rootfs/usr/sbin/mg1300-usb-power
DTS=$ROOT/files/mt7621_glinet_gl-mg1300.dts
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
is()   { if [ "$1" = "$2" ]; then ok "$3"; else fail "$3 (got '$1', want '$2')"; fi; }
up()   { MG1300_USB_POWER=$T/value sh "$B" "$@" 2>"$T/err"; }

is "$(up status)" missing "status without the GPIO: missing"
up on >/dev/null; is $? 1 "on without the GPIO fails"
grep -q "not exported" "$T/err" && ok "says the GPIO is not exported" || fail "says the GPIO is not exported"

echo 1 > "$T/value"
is "$(up)" on "status on"
is "$(up off)" off "off"
is "$(cat "$T/value")" 0 "off writes 0"
is "$(up on)" on "on"
is "$(cat "$T/value")" 1 "on writes 1"
up off >/dev/null; is "$(up cycle 0)" on "cycle ends on"
up cycle x >/dev/null; is $? 2 "cycle rejects a bad number"
up bogus >/dev/null; is $? 2 "unknown command: usage, exit 2"

# device tree: exported like upstream, never a hog on the same line
grep -q 'compatible = "gpio-export"' "$DTS" && ok "DTS has a gpio-export node" || fail "DTS has a gpio-export node"
grep -q 'gpio-export,name = "usb_power"' "$DTS" && ok "exported as usb_power" || fail "exported as usb_power"
grep -q 'gpio-export,output = <1>' "$DTS" && ok "starts high (port powered at boot)" || fail "starts high"
grep -q 'gpios = <&gpio 12 GPIO_ACTIVE_HIGH>' "$DTS" && ok "on GPIO 12" || fail "on GPIO 12"
! grep -q 'gpio-hog' "$DTS" && ok "no gpio-hog left (never both on one line)" || fail "gpio-hog still present"

# selftest reports the state
echo 1 > "$T/value"
MG1300_USB_POWER=$T/value sh "$ROOT/rootfs/usr/sbin/mg1300-selftest" --offline 2>/dev/null | grep -q 'ok    USB port power on' && ok "selftest: power on" || fail "selftest: power on"
echo 0 > "$T/value"
MG1300_USB_POWER=$T/value sh "$ROOT/rootfs/usr/sbin/mg1300-selftest" --offline 2>/dev/null | grep -q 'WARN  USB port power is off' && ok "selftest: power off is a warning" || fail "selftest: power off is a warning"
exit $FAIL
