#!/bin/sh
# Tests for usbmuxd on demand: out of the boot, started while an Apple device is plugged in.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
HP=$ROOT/rootfs/etc/hotplug.d/usb/39-mg1300-usbmuxd
UD=$ROOT/rootfs/etc/uci-defaults/41-mg1300-usbmuxd
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir -p "$T/bin" "$T/usb/1-1"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
printf '#!/bin/sh\necho "usbmuxd $1" >> "$LOG"\n' > "$T/init"
chmod +x "$T/bin/uci" "$T/init"
echo 1d6b > "$T/usb/1-1/idVendor"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/ulog LOG=$T/log MG1300_USBMUXD_INIT=$T/init MG1300_SYSFS_USB=$T/usb
: > "$T/db"
hp() { : > "$LOG"; ACTION=$1 DEVTYPE=$2 PRODUCT=$3 sh "$HP"; cat "$LOG"; }

eq "$(hp add usb_device 5ac/12a8/1201)" "usbmuxd start" "iPhone plugged in: started"
eq "$(hp add usb_interface 5ac/12a8/1201)" "" "only the device event, not each interface"
eq "$(hp add usb_device 18d1/4ee7/440)" "" "Android phone: not started (usb0 needs no usbmuxd)"
eq "$(hp remove usb_device 5ac/12a8/1201)" "usbmuxd stop" "last Apple device gone: stopped"
echo 05ac > "$T/usb/1-1/idVendor"
eq "$(hp remove usb_device 5ac/12ab/1201)" "" "another Apple device still there: keeps running"
echo 1d6b > "$T/usb/1-1/idVendor"

# first boot: out of the boot, once
: > "$LOG"; sh "$UD"
eq "$(cat "$LOG" | tr '\n' ' ')" "usbmuxd disable usbmuxd stop " "uci-defaults: disabled and stopped"
eq "$(uci -q get mg1300.usb.usbmuxd_on_demand)" 1 "uci-defaults: marker"
: > "$LOG"; sh "$UD"
eq "$(cat "$LOG")" "" "uci-defaults: only once (an enable by hand stays)"
: > "$T/db"; echo 05ac > "$T/usb/1-1/idVendor"; : > "$LOG"; sh "$UD"
eq "$(cat "$LOG")" "usbmuxd disable" "uci-defaults: iPhone plugged in right now: not stopped"

# without usbmuxd nothing happens
rm "$T/init"; : > "$T/db"; : > "$LOG"
sh "$UD"; ACTION=add DEVTYPE=usb_device PRODUCT=5ac/1/1 sh "$HP"
eq "$(cat "$LOG")$(uci -q get mg1300.usb.usbmuxd_on_demand)" "" "without usbmuxd: nothing"

for f in etc/uci-defaults/41-mg1300-usbmuxd etc/hotplug.d/usb/39-mg1300-usbmuxd; do
	grep -qx "$f" "$ROOT/packages/mango2-travel/files.list" && ok "mango2-travel: $f" || fail "mango2-travel: $f"
done
exit $FAIL
