#!/bin/sh
# Tests for usbmuxd on demand: out of the boot, running while an Apple device is plugged in.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
HP=$ROOT/rootfs/etc/hotplug.d/usb/39-travelwrt-usbmuxd
INITD=$ROOT/rootfs/etc/init.d/travelwrt-usbmuxd
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir -p "$T/bin" "$T/sys/devices/usb1/1-1" "$T/sys/devices/usb1/1-2" "$T/usb"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
# fake usbmuxd init: logs, "enabled" answers by a file
cat > "$T/init" <<'X'
#!/bin/sh
case $1 in
	enabled) [ -f "$ENABLED" ] ;;
	disable) rm -f "$ENABLED"; echo "usbmuxd disable" >> "$LOG" ;;
	*) echo "usbmuxd $1" >> "$LOG" ;;
esac
X
chmod +x "$T/bin/uci" "$T/init"
echo 1d6b > "$T/sys/devices/usb1/1-1/idVendor"
echo 1d6b > "$T/sys/devices/usb1/1-2/idVendor"
ln -s "$T/sys/devices/usb1/1-1" "$T/usb/1-1"; ln -s "$T/sys/devices/usb1/1-2" "$T/usb/1-2"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/ulog LOG=$T/log ENABLED=$T/enabled
export TRAVELWRT_USBMUXD_INIT=$T/init TRAVELWRT_SYSFS_USB=$T/usb TRAVELWRT_SYSFS=$T/sys
: > "$T/db"
hp() { : > "$LOG"; ACTION=$1 DEVTYPE=$2 PRODUCT=$3 DEVPATH=${4:-/devices/usb1/1-1} sh "$HP"; cat "$LOG"; }
boot() { : > "$LOG"; sh -c ". '$INITD'; start"; cat "$LOG" | tr '\n' ' '; }

eq "$(hp add usb_device 5ac/12a8/1201)" "usbmuxd start" "iPhone plugged in: started"
eq "$(hp add usb_interface 5ac/12a8/1201)" "" "only the device event, not each interface"
eq "$(hp add usb_device 18d1/4ee7/440)" "" "Android phone: not started (usb0 needs no usbmuxd)"
eq "$(hp remove usb_device 5ac/12a8/1201)" "usbmuxd stop" "last Apple device gone: stopped"
echo 05ac > "$T/sys/devices/usb1/1-1/idVendor"
eq "$(hp remove usb_device 5ac/12a8/1201 /devices/usb1/1-1)" "usbmuxd stop" "the leaving device's own entry, still in sysfs, does not count"
echo 05ac > "$T/sys/devices/usb1/1-2/idVendor"
eq "$(hp remove usb_device 5ac/12a8/1201 /devices/usb1/1-1)" "" "another Apple device still there: keeps running"
echo 1d6b > "$T/sys/devices/usb1/1-1/idVendor"; echo 1d6b > "$T/sys/devices/usb1/1-2/idVendor"

# boot, late (after usbmuxd's S94): out of the boot again, stopped without an Apple device
touch "$ENABLED"
eq "$(boot)" "usbmuxd disable usbmuxd stop " "boot: usbmuxd taken out of the boot (also after a reinstall turned it on) and stopped"
eq "$(boot)" "usbmuxd stop " "boot: already out of the boot"
echo 05ac > "$T/sys/devices/usb1/1-2/idVendor"
eq "$(boot)" "usbmuxd start " "boot with an iPhone plugged in: started (its event may have come too early)"
echo 1d6b > "$T/sys/devices/usb1/1-2/idVendor"
: > "$LOG"; rm -f "$ENABLED"; sh -c ". '$INITD'; stop"
eq "$(cat "$LOG" | tr '\n' ' ')" "usbmuxd enable usbmuxd start " "stop (package removed): usbmuxd back at boot and running"
grep -q '^START=99$' "$INITD" && ok "boot: after usbmuxd's own start (S94)" || fail "boot: START=99"

# 0: usbmuxd as its package sets it up, also on unplugging
echo 'travelwrt.usb.usbmuxd_on_demand=0' > "$T/db"; touch "$ENABLED"
eq "$(boot)" "" "on_demand 0: boot leaves usbmuxd alone"
eq "$(hp remove usb_device 5ac/12a8/1201)" "" "on_demand 0: unplugging does not stop it"
: > "$T/db"

# without usbmuxd nothing happens
mv "$T/init" "$T/init.off"
eq "$(boot)$(hp add usb_device 5ac/1/1)" "" "without usbmuxd: nothing"

# install and upgrade: the service is switched on (apk enables new services only on a fresh install)
printf '#!/bin/sh\ncase $1 in enabled) [ -f "$ON" ] ;; enable) touch "$ON"; echo enable >> "$LOG" ;; esac\n' > "$T/ondemand"; chmod +x "$T/ondemand"
export TRAVELWRT_USBMUXD_ONDEMAND_INIT=$T/ondemand ON=$T/on
: > "$LOG"; sh "$ROOT/rootfs/etc/uci-defaults/41-travelwrt-usbmuxd"; sh "$ROOT/rootfs/etc/uci-defaults/41-travelwrt-usbmuxd"
eq "$(cat "$LOG")" "enable" "uci-defaults: the boot service is switched on, once"
grep -q "option usbmuxd_on_demand '1'" "$ROOT/rootfs/etc/config/travelwrt" && ok "default on" || fail "default on"
for f in etc/init.d/travelwrt-usbmuxd etc/uci-defaults/41-travelwrt-usbmuxd etc/hotplug.d/usb/39-travelwrt-usbmuxd; do
	grep -qx "$f" "$ROOT/packages/travelwrt/files.list" && ok "travelwrt: $f" || fail "travelwrt: $f"
done
exit $FAIL
