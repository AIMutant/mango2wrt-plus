#!/bin/sh
# Tests for the LEDs by state (#172): defaults, the state from the tunnel and the routes, the
# looks on the LEDs, off by the slide switch or the schedule wins, and the checks of "set".
ROOT=$(cd "$(dirname "$0")/.." && pwd)
L=$ROOT/rootfs/usr/sbin/travelwrt-leds
D=$ROOT/rootfs/etc/uci-defaults/52-travelwrt-leds
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export TRAVELWRT_FOLLOW_DIR=$T
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir -p "$T/bin" "$T/if"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
printf '#!/bin/sh\n[ -f "$IFDIR/$1" ] && cat "$IFDIR/$1"\n' > "$T/bin/ifstatus"
printf '#!/bin/sh\necho "led $*" >> "$UCI_LOG"\n' > "$T/bin/led"
printf '#!/bin/sh\n[ "$1 $2" = "route show" ] && cat "$T_ROUTES" 2>/dev/null\nexit 0\n' > "$T/bin/ip"
cat > "$T/bin/wg" <<'SH'
#!/bin/sh
case $3 in latest-handshakes) [ -f "$T_HS" ] && cat "$T_HS" ;; transfer) [ -f "$T_TR" ] && cat "$T_TR" ;; esac
exit 0
SH
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log IFDIR=$T/if T_ROUTES=$T/routes T_HS=$T/hs T_TR=$T/tr
export TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh TRAVELWRT_LEDS_DIR=$T/sys TRAVELWRT_LEDS_RUN=$T/run TRAVELWRT_LED_INITD=led

# the trigger file as the kernel shows it: every trigger, the active one in brackets (a stand-in:
# writing a name puts it in brackets)
sysled() { mkdir -p "$T/sys/$1"; echo 1 > "$T/sys/$1/max_brightness"; echo 0 > "$T/sys/$1/brightness"; echo "[none] timer heartbeat netdev" > "$T/sys/$1/trigger"; }
trig() { sed -n 's/.*\[\([^]]*\)\].*/\1/p' "$T/sys/$1/trigger"; }
look() { printf '%s/%s' "$(trig "$1")" "$(cat "$T/sys/$1/brightness")"; }
# the script writes plain names; turn them into the kernel's form after each run
kern() { for l in "$T"/sys/*; do t=$(cat "$l/trigger"); case $t in *"["*) ;; *) echo "none timer heartbeat netdev" | sed "s/\b$t\b/[$t]/" > "$l/trigger" ;; esac; done; }
apply() { "$L" apply; kern; }
fresh() { rm -rf "$T/run"; }

# defaults: on with both LEDs of the GL-MG1300, off elsewhere
: > "$T/db"; sh "$D"
eq "$(uci -q get travelwrt.leds.enabled)" 0 "other router: off by default"
: > "$T/db"; sysled blue:run; sysled white:system; sh "$D"
eq "$(uci -q get travelwrt.leds.enabled)/$(uci -q get travelwrt.leds.one)/$(uci -q get travelwrt.leds.two)" "1/blue:run/white:system" "GL-MG1300: on, blue and white"
eq "$(uci -q get travelwrt.leds.vpn)|$(uci -q get travelwrt.leds.vpn_starting)|$(uci -q get travelwrt.leds.online)|$(uci -q get travelwrt.leds.offline)" "one on|one blink|two on|two blink" "the looks of the issue"
uci set travelwrt.leds.vpn='both on'; sh "$D"
eq "$(uci -q get travelwrt.leds.vpn)" "both on" "defaults only once"
uci set travelwrt.leds.vpn='one on'

# offline: white blinks, blue off
fresh; apply
eq "$(trig white:system)/$(look blue:run)" "timer/none/0" "no internet: LED 2 blinks, LED 1 off"
# online without VPN
echo "default via 192.0.2.1 dev wan" > "$T/routes"; fresh; apply
eq "$(look white:system)/$(look blue:run)" "none/1/none/0" "online without VPN: LED 2 on"
# VPN starting: up, no handshake
echo '{"up":true,"l3_device":"wg0"}' > "$T/if/wg0"; fresh; apply
eq "$(trig blue:run)/$(look white:system)" "timer/none/0" "VPN starting: LED 1 blinks"
# VPN on: recent handshake
printf 'PEERKEY=\t%s\n' "$(date +%s)" > "$T/hs"; fresh; apply
eq "$(look blue:run)/$(look white:system)" "none/1/none/0" "VPN on: LED 1 on"
# old handshake, idle tunnel (nothing sent): still on
printf 'PEERKEY=\t%s\n' "$(($(date +%s) - 600))" > "$T/hs"; printf 'PEERKEY=\t100\t200\n' > "$T/tr"; fresh; apply; apply
eq "$(look blue:run)" "none/1" "old handshake, idle tunnel: VPN on"
# old handshake, sending without anything back: starting
printf 'PEERKEY=\t100\t900\n' > "$T/tr"; apply
eq "$(trig blue:run)" timer "old handshake, sent without answer: VPN starting"
# no answer stays while nothing new is sent (WireGuard sends every 5 s, the watcher looks every 3 s)
apply; eq "$(trig blue:run)" timer "no answer: a look without anything sent stays VPN starting"
printf 'PEERKEY=\t100\t1000\n' > "$T/tr"; apply
eq "$(trig blue:run)" timer "no answer: still starting while sending"
# the page asks for the status meanwhile: it only looks and changes nothing
cp "$T/run/transfer" "$T/tr.before"; printf 'PEERKEY=\t100\t1050\n' > "$T/tr"
eq "$("$L" status | jsonfilter -e '@.state')" vpn_starting "status shows no answer too"
cmp -s "$T/run/transfer" "$T/tr.before" && [ -f "$T/run/noanswer" ] && ok "status writes nothing" || fail "status changed the notes"
# an answer comes back: on again
printf 'PEERKEY=\t180\t1100\n' > "$T/tr"; apply
eq "$(look blue:run)" "none/1" "something received again: VPN on"
apply; eq "$(look blue:run)" "none/1" "and stays on while idle"
# a fresh handshake ends "no answer" too
printf 'PEERKEY=\t180\t1300\n' > "$T/tr"; apply; printf 'PEERKEY=\t%s\n' "$(date +%s)" > "$T/hs"; apply
eq "$(look blue:run)" "none/1" "fresh handshake: VPN on"
printf 'PEERKEY=\t%s\n' "$(($(date +%s) - 600))" > "$T/hs"; apply
eq "$(look blue:run)" "none/1" "old handshake again, no answer forgotten"
# no handshake at all: starting
: > "$T/hs"; fresh; apply
eq "$(trig blue:run)" timer "no handshake yet: VPN starting"
# another program set an LED of ours (LED Configuration, led reload): ours again at the next run
echo "none timer heartbeat [netdev]" > "$T/sys/white:system/trigger"; apply
eq "$(trig white:system)" none "taken over by another trigger: set back at once"
# switched off by another program with the same trigger "none": on again at the next run
echo "default via 192.0.2.1 dev wan" > "$T/routes"; rm -f "$T/if/wg0"; fresh; apply
echo 0 > "$T/sys/white:system/brightness"; apply
eq "$(look white:system)" "none/1" "switched off by another program, same trigger: on again at once"
echo 1 > "$T/sys/blue:run/brightness"; apply
eq "$(look blue:run)" "none/0" "switched on by another program: off again at once"
rm -f "$T/routes"; echo '{"up":true,"l3_device":"wg0"}' > "$T/if/wg0"; : > "$T/hs"

# off wins until on
"$L" off >/dev/null; echo 1 > "$T/sys/blue:run/brightness"; echo "[none] timer heartbeat netdev" > "$T/sys/blue:run/trigger"; apply
eq "$(look blue:run)" "none/1" "while off nothing is set"
grep -q "led turnoff" "$T/log" && ok "off turns all LEDs off" || fail "off: led turnoff"
"$L" on >/dev/null; kern
grep -q "led turnon" "$T/log" && [ "$(trig blue:run)" = timer ] && ok "on: LEDs by state again" || fail "on"

# set: checks, saves, switching off gives OpenWrt's settings back
: > "$T/log"
"$L" set 1 "one on" "bad" "two on" "two blink" | grep -q error && ok "set: a wrong look refused" || fail "set: wrong look"
"$L" set 1 "one on" "one blink" | grep -q error && ok "set: four looks needed" || fail "set: count"
"$L" set 1 "both heartbeat" "one blink" "two on" off | grep -q '"ok":true' && eq "$(uci -q get travelwrt.leds.vpn)|$(uci -q get travelwrt.leds.offline)" "both heartbeat|off" "set: saved"
"$L" set 0 "one on" "one blink" "two on" "two blink" >/dev/null; grep -q "led turnon" "$T/log" && ok "switched off: OpenWrt's LED settings back" || fail "off: led turnon"
: > "$T/log"; fresh; "$L" apply; [ ! -s "$T/log" ] && [ ! -f "$T/run/shown" ] && ok "switched off: apply leaves the LEDs alone" || fail "disabled apply"

# names: only existing LEDs
"$L" names "blue:run" "../x" | grep -q error && ok "names: unknown LED refused" || fail "names: bad"
"$L" names "white:system" "" | grep -q '"ok":true' && eq "$(uci -q get travelwrt.leds.one)|$(uci -q get travelwrt.leds.two)" "white:system|" "names: saved"
"$L" status | jsonfilter -e '@.all[*]' | grep -qx "blue:run" && ok "status lists the LEDs" || fail "status all"

# wiring: slide switch, schedule, watch loop, page
grep -q '"$LEDS_BIN" "$2"' "$ROOT/rootfs/usr/sbin/travelwrt-switch" && grep -q '"$LEDS_BIN" apply' "$ROOT/rootfs/usr/sbin/travelwrt-switch" && ok "slide switch and watch loop use it" || fail "switch wiring"
grep -q '"$LEDS_BIN" "$2"' "$ROOT/rootfs/usr/sbin/travelwrt-schedule" && ok "schedule uses it" || fail "schedule wiring"
grep -q "tools.ledsSet" "$ROOT/rootfs/www/luci-static/resources/view/travelwrt/extras.js" && grep -q '"leds_set"' "$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-travelwrt.json" && ok "page and ACL" || fail "page/ACL"
exit $FAIL
