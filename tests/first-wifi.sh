#!/bin/sh
# Tests for the first Wi-Fi after a fresh flash (travelwrt-first-wifi): TravelWrt-XXXX, 15 minutes.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/libexec/travelwrt-first-wifi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
printf '#!/bin/sh\necho "wifi $1" >> "$UCI_LOG"\n' > "$T/bin/wifi"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/logger"
printf '#!/bin/sh\necho "sleep $1" >> "$UCI_LOG"\n' > "$T/bin/sleep"
chmod +x "$T/bin/"*
echo '02:00:00:00:a1:b2' > "$T/mac"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log TRAVELWRT_SHADOW=$T/shadow TRAVELWRT_MAC_FILE=$T/mac TRAVELWRT_WIFI=wifi TRAVELWRT_FIRST_KEEP=$T/keep
get() { uci -q get "$1"; }

fresh() {
	echo 'root::0:0:99999:7:::' > "$T/shadow"
	cat > "$UCI_DB" <<'DB'
wireless.radio_2g=wifi-device
wireless.radio_2g.band=2g
wireless.radio_2g.disabled=1
wireless.radio_5g=wifi-device
wireless.radio_5g.band=5g
wireless.radio_5g.disabled=1
wireless.default_radio_2g=wifi-iface
wireless.default_radio_2g.device=radio_2g
wireless.default_radio_2g.mode=ap
wireless.default_radio_2g.network=lan
wireless.default_radio_2g.ssid=OpenWrt
wireless.default_radio_2g.encryption=none
wireless.default_radio_5g=wifi-iface
wireless.default_radio_5g.device=radio_5g
wireless.default_radio_5g.mode=ap
wireless.default_radio_5g.network=lan
wireless.default_radio_5g.ssid=OpenWrt
wireless.default_radio_5g.encryption=none
DB
	: > "$UCI_LOG"
}

fresh
sh "$BIN" setup
eq "$(get wireless.default_radio_2g.ssid)" TravelWrt-A1B2 "name: TravelWrt and the last four digits of the MAC"
eq "$(get wireless.default_radio_2g.encryption) $(get wireless.default_radio_2g.key)" "psk2 TravelWrt" "WPA2 with the password of the docs"
eq "$(get wireless.radio_2g.disabled)$(get wireless.default_radio_2g.disabled)" 00 "2.4 GHz on"
eq "$(get wireless.radio_5g.disabled)" 1 "5 GHz stays off"
eq "$(get wireless.default_radio_2g.travelwrt_first)" 1 "marked"

# 15 minutes, then off
sh "$BIN" expire
grep -q "sleep 900" "$UCI_LOG" && ok "waits 15 minutes" || fail "waits 15 minutes"
eq "$(get wireless.default_radio_2g.disabled)" 1 "off after 15 minutes"
grep -q "wifi reload" "$UCI_LOG" && ok "Wi-Fi reloaded" || fail "Wi-Fi reloaded"

# next start: on again
: > "$UCI_LOG"
sh "$BIN" boot
eq "$(get wireless.default_radio_2g.disabled)" 0 "on again after a restart"
grep -q "wifi reload" "$UCI_LOG" && ok "Wi-Fi reloaded at start" || fail "Wi-Fi reloaded at start"

# updated with settings kept: the password of releases before is still a public one
fresh
sh "$BIN" setup
uci set wireless.default_radio_2g.key=mango2setup
sh "$BIN" expire
eq "$(get wireless.default_radio_2g.disabled)" 1 "old public password: still off after 15 minutes"
sh "$BIN" boot
eq "$(get wireless.default_radio_2g.disabled)" 0 "old public password: on again after a restart"

# a password of your own ends it: no switching off, no switching on
uci set wireless.default_radio_2g.key=my-own-pass
: > "$UCI_LOG"
sh "$BIN" expire
eq "$(get wireless.default_radio_2g.disabled)" 0 "own password: stays on"
grep -q sleep "$UCI_LOG" && fail "own password: no waiting" || ok "own password: no waiting"
uci set wireless.default_radio_2g.disabled=1
sh "$BIN" boot
eq "$(get wireless.default_radio_2g.disabled)" 1 "own password: not switched on at start"

# root gets a password (passwd by cable), the Wi-Fi password stays public: off for good
fresh
sh "$BIN" setup
echo 'root:$5$x$y:0:0:99999:7:::' > "$T/shadow"
sh "$BIN" boot
eq "$(get wireless.default_radio_2g.disabled)" 1 "root password: off at the next start"
eq "$(get wireless.default_radio_2g.travelwrt_first)" "" "root password: mark dropped"
fresh
sh "$BIN" setup
echo 'root:$5$x$y:0:0:99999:7:::' > "$T/shadow"
sh "$BIN" expire
eq "$(get wireless.default_radio_2g.disabled)$(get wireless.default_radio_2g.travelwrt_first)" 1 "root password: off for good after 15 minutes"

# off (also the stop of the service): off for good, no restart brings it back
fresh
sh "$BIN" setup
: > "$UCI_LOG"
sh "$BIN" off
eq "$(get wireless.default_radio_2g.disabled)" 1 "off: switched off"
grep -q "wifi reload" "$UCI_LOG" && ok "off: Wi-Fi reloaded" || fail "off: Wi-Fi reloaded"
sh "$BIN" boot
eq "$(get wireless.default_radio_2g.disabled)" 1 "off: a restart does not bring it back"
grep -q "first-wifi off" "$ROOT/rootfs/etc/init.d/travelwrt-first-wifi" && ok "stop of the service: off" || fail "stop of the service: off"

# installed on a running router: reloaded at the start of the service, also when on in the config
fresh
sh "$BIN" setup
: > "$UCI_LOG"
sh "$BIN" boot
grep -q "wifi reload" "$UCI_LOG" && ok "start: Wi-Fi reloaded also when on in the config" || fail "start: Wi-Fi reloaded also when on in the config"

# set up already: nothing changes
fresh
echo 'root:$5$x$y:0:0:99999:7:::' > "$T/shadow"
cp "$UCI_DB" "$T/before"
sh "$BIN" setup
cmp -s "$UCI_DB" "$T/before" && ok "root password set (Keep settings): no first Wi-Fi" || fail "root password set: no first Wi-Fi"
fresh
uci set wireless.default_radio_5g.disabled=0
uci set wireless.default_radio_5g.encryption=psk2
uci set wireless.default_radio_5g.key=own-key-1
cp "$UCI_DB" "$T/before"
sh "$BIN" setup
cmp -s "$UCI_DB" "$T/before" && ok "a Wi-Fi with a password exists: no first Wi-Fi" || fail "a Wi-Fi with a password exists: no first Wi-Fi"

# no MAC: the name alone
fresh
: > "$T/mac"
sh "$BIN" setup
eq "$(get wireless.default_radio_2g.ssid)" TravelWrt "no MAC: TravelWrt"

# the package carries it
for f in etc/uci-defaults/15-travelwrt-first-wifi etc/init.d/travelwrt-first-wifi usr/libexec/travelwrt-first-wifi; do
	grep -qx "$f" "$ROOT/packages/travelwrt-mango2/files.list" && ok "travelwrt-mango2: $f" || fail "travelwrt-mango2: $f"
done

# My Wi-Fi set the admin password, the Wi-Fi of your own waits to be applied (#294)
fresh
sh "$BIN" setup
echo 'root:$5$x$y:0:0:99999:7:::' > "$T/shadow"; echo 2 > "$T/keep"
sh "$BIN" expire
eq "$(get wireless.default_radio_2g.disabled)$(get wireless.default_radio_2g.travelwrt_first)" 11 "waiting for the apply: off after 15 minutes, not for good"
sh "$BIN" boot
eq "$(get wireless.default_radio_2g.disabled)" 0 "waiting for the apply: on again after a restart"
sh "$BIN" boot; sh "$BIN" boot
eq "$(get wireless.default_radio_2g.disabled)$(get wireless.default_radio_2g.travelwrt_first)$(ls "$T/keep" 2>/dev/null)" 1 "never applied: off for good after the starts are used up"
grep -qx /etc/travelwrt-first-wifi.keep "$ROOT/rootfs/lib/upgrade/keep.d/travelwrt" && ok "kept in an update with the settings" || fail "kept in an update with the settings"
# applied just before the 15 minutes are over, then taken back by LuCI's rollback
fresh
sh "$BIN" setup
cp "$UCI_DB" "$T/first"
printf '#!/bin/sh\n[ "$1" = 900 ] && uci set wireless.default_radio_2g.key=my-own-pass || cp "%s" "$UCI_DB"\n' "$T/first" > "$T/bin/sleep"
sh "$BIN" expire
eq "$(get wireless.default_radio_2g.disabled)" 1 "rolled back after the 15 minutes: still switched off"
echo 5 > "$T/keep"
uci set wireless.default_radio_2g.key=my-own-pass; uci delete wireless.default_radio_2g.travelwrt_first
sh "$BIN" boot
[ -e "$T/keep" ] && fail "applied: the mark goes" || ok "applied: the mark goes"

exit $FAIL
