#!/bin/sh
# Tests for rootfs/usr/sbin/travelwrt-switch with stand-ins for uci, ifup, ping etc.
# Runs anywhere with a POSIX sh; no router needed.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT=$ROOT/rootfs/usr/sbin/travelwrt-switch
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin" "$T/state"
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
check() { # name, command...
	n=$1; shift
	if "$@"; then ok "$n"; else fail "$n"; fi
}

cat > "$T/bin/uci" <<'X'
#!/bin/sh
[ "$1" = "-q" ] && shift
case "$1" in
 get) v=$(awk -v k="$2" 'index($0, k "=") == 1 { print substr($0, length(k) + 2); exit }' "$UCIDB"); [ -n "$v" ] && echo "$v" || exit 1 ;;
 set) k=${2%%=*}; v=${2#*=}; grep -v "^$k=" "$UCIDB" > "$UCIDB.n"; echo "$k=$v" >> "$UCIDB.n"; mv "$UCIDB.n" "$UCIDB"; echo "set $2" >> "$CALLS" ;;
 commit) echo "commit $2" >> "$CALLS" ;;
esac
X
cat > "$T/bin/ifstatus" <<'X'
#!/bin/sh
p=false; [ -f "$TESTDIR/wg_pending" ] && p=true
if [ -f "$TESTDIR/wg_up" ]; then echo '{"up":true,"pending":false,"l3_device":"wg0"}'; else echo '{"up":false,"pending":'$p',"l3_device":"wg0"}'; fi
X
cat > "$T/bin/jsonfilter" <<'X'
#!/bin/sh
in=$(cat); case "$2" in
 '@.up') echo "$in" | sed -n 's/.*"up":\([a-z]*\).*/\1/p';;
 '@.l3_device') echo "$in" | sed -n 's/.*"l3_device":"\([^"]*\)".*/\1/p';;
 '@.pending') echo "$in" | sed -n 's/.*"pending":\([a-z]*\).*/\1/p';; esac
X
printf '#!/bin/sh\necho "ifup $1" >> "$CALLS"; touch "$TESTDIR/wg_up"\n' > "$T/bin/ifup"
printf '#!/bin/sh\necho "ifdown $1" >> "$CALLS"; rm -f "$TESTDIR/wg_up"\n' > "$T/bin/ifdown"
printf '#!/bin/sh\n[ -f "$TESTDIR/uplink" ] && echo "default via 192.168.8.1 dev usb0"\nexit 0\n' > "$T/bin/ip"
printf '#!/bin/sh\n[ -f "$TESTDIR/online" ]\n' > "$T/bin/ping"
printf '#!/bin/sh\nshift 2; echo "log: $*" >> "$CALLS"\n' > "$T/bin/logger"
chmod +x "$T"/bin/*

export TESTDIR=$T CALLS=$T/calls UCIDB=$T/uci.db TRAVELWRT_STATE_DIR=$T/state TRAVELWRT_GPIO_DEBUGFS=$T/gpio PATH=$T/bin:$PATH
# the clock counts as synced unless a test removes this file
export TRAVELWRT_TIME_VALID=$T/time-valid; touch "$T/time-valid"
: > "$CALLS"
printf 'travelwrt.switch.action=wireguard\ntravelwrt.switch.interface=wg0\ntravelwrt.switch.settle=0\nnetwork.wg0.proto=wireguard\nnetwork.wg0.auto=1\n' > "$T/uci.db"

# functions only, without the command dispatch at the end
sed '/^case "\$1" in$/,$d' "$SCRIPT" > "$T/lib.sh"
fn() { sh -c ". '$T/lib.sh'; $1"; }
called() { grep -q "^$1\$" "$CALLS"; }
notcalled() { ! grep -q "^$1\$" "$CALLS"; }
reset() { : > "$CALLS"; rm -f "$T/state/last"; }

# 1 unknown position: nothing happens, no ifup
reset; fn reconcile
check "unknown position does nothing" notcalled "ifup wg0"

# the tunnel gets a metric lower than the uplink's, once
reset; fn "ensure_metric wg0"
check "metric=1 is set" called "set network.wg0.metric=1"
printf 'network.wg0.proto=wireguard\nnetwork.wg0.metric=5\n' >> "$T/uci.db"
reset; fn "ensure_metric wg0"
check "an existing metric is kept" notcalled "set network.wg0.metric=1"

# 2 disable_auto sets auto=0 once
reset; fn "disable_auto wg0"
check "auto=0 is set" called "set network.wg0.auto=0"
reset; fn "disable_auto wg0"
check "auto=0 not set twice" notcalled "set network.wg0.auto=0"

# 3 switch on, no uplink: no ifup
reset; sh "$SCRIPT" event pressed
check "pressed stores on" test "$(cat "$T/state/position")" = on
fn reconcile
check "no uplink: no ifup" notcalled "ifup wg0"

# 4 default route but ping fails (captive portal): no ifup
touch "$T/uplink"; reset; fn reconcile
check "captive portal (ping fails): no ifup" notcalled "ifup wg0"

# 5 uplink works: ifup
touch "$T/online"; reset; fn reconcile
check "uplink ok: ifup" called "ifup wg0"

# 6 already up: no second ifup
reset; fn reconcile
check "already up: no second ifup" notcalled "ifup wg0"

# 7 released: ifdown immediately
reset; sh "$SCRIPT" event released
check "released stores off" test "$(cat "$T/state/position")" = off
check "released: ifdown" called "ifdown wg0"

# 8 switch moved while waiting for settle: no ifup
rm -f "$T/wg_up"; sh "$SCRIPT" event pressed
sed -i 's/^travelwrt.switch.settle=.*/travelwrt.switch.settle=0/' "$T/uci.db"
reset; sh -c ". '$T/lib.sh'; sleep() { echo off > '$T/state/position'; }; reconcile"
check "switched off during settle: no ifup" notcalled "ifup wg0"

# 8b the tunnel comes up while waiting for settle (rc3 boot log): no second ifup
rm -f "$T/wg_up" "$T/wg_pending"; sh "$SCRIPT" event pressed; touch "$T/online"
reset; sh -c ". '$T/lib.sh'; sleep() { touch '$T/wg_up'; }; reconcile"
check "came up during settle: no second ifup" notcalled "ifup wg0"
# 8c netifd still sets the tunnel up after an earlier ifup: no second ifup
rm -f "$T/wg_up"; touch "$T/wg_pending"
reset; fn reconcile
check "still being set up (pending): no second ifup" notcalled "ifup wg0"
# 8d switched off while netifd still retries the tunnel (no uplink, endpoint name
#    not resolvable): it is stopped, not left retrying
echo on > "$T/state/position"; rm -f "$T/wg_up"; touch "$T/wg_pending"
reset; sh "$SCRIPT" event released
check "switch off while still being set up (pending): ifdown" called "ifdown wg0"
rm -f "$T/wg_pending"
reset; sh "$SCRIPT" event released
check "switch off, tunnel neither up nor pending: no ifdown" notcalled "ifdown wg0"

# 9 tunnel interface not configured: nothing
printf 'travelwrt.switch.action=wireguard\ntravelwrt.switch.interface=wg9\n' > "$T/uci.db"
sh "$SCRIPT" event pressed; reset; fn reconcile
check "unconfigured interface: nothing" notcalled "ifup wg9"

# 10 action none: nothing, even with switch on
printf 'travelwrt.switch.action=none\ntravelwrt.switch.interface=wg0\nnetwork.wg0.proto=wireguard\n' > "$T/uci.db"
rm -f "$T/wg_up"; reset; fn reconcile
check "action none: nothing" notcalled "ifup wg0"

# 11 invert
printf 'travelwrt.switch.invert=1\n' > "$T/uci.db"
sh "$SCRIPT" event pressed
check "invert: pressed means off" test "$(cat "$T/state/position")" = off

# 12 boot position from debugfs
printf 'travelwrt.switch.boot_level=auto\n' > "$T/uci.db"
echo " gpio-528 (switch              |switch              ) in  lo IRQ ACTIVE LOW" > "$T/gpio"
check "gpio lo = on (as on GL's firmware)"  test "$(fn position_from_gpio)" = on
echo " gpio-528 (switch              |switch              ) in  hi IRQ ACTIVE LOW" > "$T/gpio"
check "gpio hi = off" test "$(fn position_from_gpio)" = off
printf 'travelwrt.switch.boot_level=hi\n' > "$T/uci.db"
check "boot_level=hi: hi = on" test "$(fn position_from_gpio)" = on
rm -f "$T/gpio"
check "no debugfs: empty" test -z "$(fn position_from_gpio)"

# 13 Travelmate and the switch (switch is master)
tm_base() { printf 'travelwrt.switch.action=wireguard\ntravelwrt.switch.interface=wg0\ntravelwrt.switch.settle=0\nnetwork.wg0.proto=wireguard\n' > "$T/uci.db"; }
tm_base; printf 'travelmate.global.trm_vpn=1\ntravelmate.@uplink[0]=uplink\ntravelmate.@uplink[0].vpn=1\ntravelmate.@uplink[0].vpniface=wg0\n' >> "$T/uci.db"
touch "$T/wg_up"; echo on > "$T/state/position"; sh "$SCRIPT" event released
check "travelmate manages wg0 (uplink vpn=1)" fn "travelmate_manages wg0"
check "switch off + travelmate vpn: tunnel stays up" notcalled "ifdown wg0"
check "status mentions travelmate" sh -c "sh '$SCRIPT' status | grep -q 'travelmate:  manages wg0'"

tm_base; printf 'travelmate.global.trm_vpn=1\ntravelmate.global.trm_stdvpniface=wg0\n' >> "$T/uci.db"
check "travelmate manages wg0 (default interface)" fn "travelmate_manages wg0"

tm_base; printf 'travelmate.global.trm_vpn=0\ntravelmate.@uplink[0]=uplink\ntravelmate.@uplink[0].vpn=1\ntravelmate.@uplink[0].vpniface=wg0\n' >> "$T/uci.db"
touch "$T/wg_up"; reset; sh "$SCRIPT" event released
check "travelmate vpn globally off: switch off stops tunnel" called "ifdown wg0"

tm_base; printf 'travelmate.global.trm_vpn=1\ntravelmate.@uplink[0]=uplink\ntravelmate.@uplink[0].vpn=1\ntravelmate.@uplink[0].vpniface=wg1\n' >> "$T/uci.db"
touch "$T/wg_up"; reset; sh "$SCRIPT" event released
check "travelmate manages another interface: tunnel stops" called "ifdown wg0"

tm_base; printf 'travelwrt.switch.travelmate_when_off=0\ntravelmate.global.trm_vpn=1\ntravelmate.global.trm_stdvpniface=wg0\n' >> "$T/uci.db"
touch "$T/wg_up"; reset; sh "$SCRIPT" event released
check "travelmate_when_off=0: tunnel stops" called "ifdown wg0"

# switch on wins: Travelmate took the tunnel down, the switch brings it back
tm_base; printf 'travelmate.global.trm_vpn=1\ntravelmate.global.trm_stdvpniface=wg0\n' >> "$T/uci.db"
rm -f "$T/wg_up"; touch "$T/uplink" "$T/online"; reset; sh "$SCRIPT" event pressed; fn reconcile
check "switch on + travelmate took tunnel down: switch restarts it" called "ifup wg0"

# ---- clock (rc3: after a power cut the clock was behind, the peer dropped every handshake) ----
setup_on() { rm -f "$T/wg_up" "$T/wg_pending" "$T/state/uplink-since"; sh "$SCRIPT" event pressed; touch "$T/uplink" "$T/online"; reset; }
setup_on; rm -f "$T/time-valid"
fn reconcile
check "clock not synced: no ifup" notcalled "ifup wg0"
check "clock not synced: says it waits for NTP" grep -q "waiting for the clock" "$CALLS"
reset; fn reconcile
check "clock not synced, before the timeout: still no ifup" notcalled "ifup wg0"
echo 0 > "$T/state/uplink-since"; sed -i '/ntp_timeout/d' "$T/uci.db"; echo "travelwrt.switch.ntp_timeout=1" >> "$T/uci.db"
reset; fn reconcile
check "no NTP within ntp_timeout: starts anyway" called "ifup wg0"
check "no NTP within ntp_timeout: logs why" grep -q "starting the tunnel anyway" "$CALLS"
sed -i '/ntp_timeout/d' "$T/uci.db"
setup_on; rm -f "$T/time-valid"; echo "travelwrt.switch.wait_ntp=0" >> "$T/uci.db"
fn reconcile
check "wait_ntp=0: starts without NTP" called "ifup wg0"
sed -i '/wait_ntp/d' "$T/uci.db"
setup_on; rm -f "$T/time-valid" "$T/online"
fn reconcile; check "uplink lost: timer reset" test ! -f "$T/state/uplink-since"
touch "$T/online"
# ntp hotplug handler
H=$ROOT/rootfs/etc/hotplug.d/ntp/30-travelwrt-switch
rm -f "$T/time-valid"; ACTION=stratum stratum=16 sh "$H"; check "hotplug: stratum 16 is not a sync" test ! -f "$T/time-valid"
ACTION=stratum stratum=x sh "$H"; check "hotplug: bad stratum ignored" test ! -f "$T/time-valid"
ACTION=periodic stratum=2 sh "$H"; check "hotplug: other actions ignored" test ! -f "$T/time-valid"
ACTION=stratum stratum=2 sh "$H"; check "hotplug: stratum 2 marks the clock as synced" test -f "$T/time-valid"
setup_on; fn reconcile
check "after the sync: ifup" called "ifup wg0"
# turned off by hand: off also when Travelmate manages the tunnel, and again with the switch off (#127)
reset; echo on > "$T/state/position"; rm -f "$T/state/override"; touch "$T/wg_up"
cp "$T/uci.db" "$T/uci.keep"; printf 'travelmate.global.trm_vpn=1\ntravelmate.global.trm_stdvpniface=wg0\n' >> "$T/uci.db"
fn 'cmd_override off'
check "override off: tunnel down although Travelmate manages it" called "ifdown wg0"
reset; echo off > "$T/state/position"; rm -f "$T/state/override"; touch "$T/wg_up"
fn 'cmd_override off'
check "override off with the switch off: Travelmate's tunnel down" called "ifdown wg0"
reset; touch "$T/wg_up"; fn 'cmd_event released'
check "switch moved: Travelmate decides again" notcalled "ifdown wg0"
mv "$T/uci.keep" "$T/uci.db"; rm -f "$T/wg_up" "$T/state/override"

# the loop (#263): a pass only when due
S=$T/state; mkdir -p "$S"; rm -f "$S/checked" "$S/killswitch-open" "$S/dirty"
check "due: first tick after a start" fn 'due 0'
echo off > "$S/position"; touch -d '-10 seconds' "$S/position"; touch "$S/checked"
check "due: nothing changed, not yet" sh -c "! sh -c \". '$T/lib.sh'; due 1\""
check "due: every 60 s with the VPN off" fn 'due 20'
echo $((1 << 30)) > "$S/killswitch-open"
check "due: hotel login open" fn 'due 1'
check "due: open window kept" test -f "$S/killswitch-open"
echo 1 > "$S/killswitch-open"
check "due: ended hotel login, one pass" fn 'due 1'
check "due: ended hotel login removed" test ! -f "$S/killswitch-open"
touch "$S/dirty"
check "due: hotplug marked a change" fn 'due 1'
rm -f "$S/dirty"; touch -d '+1 hour' "$S/position"; touch "$S/checked"
fn future; touch -d '+1 minute' "$T/later"
check "due: a file from the future gets the time of now" test ! "$S/position" -nt "$T/later"

# Tor on the slide switch (package travelwrt-tor)
printf '#!/bin/sh\necho "tor $1" >> "$CALLS"\n' > "$T/bin/tor-cmd"; chmod +x "$T/bin/tor-cmd"
export TRAVELWRT_TOR_BIN=$T/bin/tor-cmd
reset; fn "run_function tor on"
check "switch function Tor: on" called "tor on"
check "and the VPN is left alone" notcalled "set travelwrt.switch.vpn=on"
reset; fn "run_function torvpn on"
check "VPN + Tor: the VPN is turned on" called "set travelwrt.switch.vpn=on"
check "VPN + Tor: and Tor" called "tor on"
check "the tunnel first" test "$(grep -n -x -e 'set travelwrt.switch.vpn=on' -e 'tor on' "$CALLS" | head -n 1 | cut -d: -f2)" = "set travelwrt.switch.vpn=on"
reset; fn "run_function torvpn off"
check "VPN + Tor off: Tor first, then the VPN" test "$(grep -x -e 'set travelwrt.switch.vpn=off' -e 'tor off' "$CALLS" | head -n 1)" = "tor off"

exit $FAIL
