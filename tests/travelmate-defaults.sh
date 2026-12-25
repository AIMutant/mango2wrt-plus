#!/bin/sh
# Tests for the Wi-Fi uplink defaults (#65): uci-defaults 42-travelwrt-travelmate.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT=$ROOT/rootfs/etc/uci-defaults/42-travelwrt-travelmate
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"; chmod +x "$T/bin/uci"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log
get() { uci -q get "$1"; }
run() { : > "$UCI_LOG"; sh "$SCRIPT"; }
fresh() {
	cat > "$UCI_DB" <<'DB'
travelmate.global=travelmate
travelmate.global.trm_enabled=0
travelmate.global.trm_captive=1
travelmate.global.trm_netcheck=1
travelmate.global.trm_autoadd=0
wireless.radio_2g=wifi-device
wireless.radio_2g.band=2g
wireless.radio_5g=wifi-device
wireless.radio_5g.band=5g
network.wan=interface
network.wan.metric=10
firewall.@zone[0]=zone
firewall.@zone[0].name=lan
firewall.@zone[0].network=lan
firewall.@zone[1]=zone
firewall.@zone[1].name=wan
firewall.@zone[1].network=wan
firewall.@zone[1].network=wan6
travelwrt.switch=switch
DB
}

fresh; run
eq "$(get travelmate.global.trm_enabled)" 1 "Travelmate on"
eq "$(get travelmate.global.trm_radio)" radio_2g "uplinks on the 2.4 GHz radio"
eq "$(get travelmate.global.trm_netcheck)" 0 "Travelmate's internet check off: portal networks are kept (#85)"
eq "$(get travelmate.global.trm_captive)" 1 "captive portal detection on"
eq "$(get travelmate.global.trm_autoadd)" 0 "no open networks added"
eq "$(get travelmate.global.trm_iface)" trm_wwan "uplink interface trm_wwan"
eq "$(get network.trm_wwan.proto)" dhcp "trm_wwan uses DHCP"
eq "$(get network.trm_wwan.metric)" 30 "trm_wwan after cable and tethering"
eq "$(get 'firewall.@zone[1].network')" "wan wan6 trm_wwan" "trm_wwan in the wan zone"
eq "$(get 'firewall.@zone[0].network')" "lan" "lan zone untouched"
eq "$(get travelwrt.defaults.travelmate)" 1 "marker set"
for c in travelmate network firewall travelwrt; do grep -q "commit $c" "$UCI_LOG" && ok "$c committed" || fail "$c committed"; done

# what the user changes afterwards stays
uci set travelmate.global.trm_enabled=0; uci set travelmate.global.trm_radio="radio_2g radio_5g"
run
eq "$(get travelmate.global.trm_enabled)" 0 "second run keeps the user's choice"
eq "$(get travelmate.global.trm_radio)" "radio_2g radio_5g" "second run keeps the radio list"
[ -s "$UCI_LOG" ] && fail "second run commits nothing" || ok "second run commits nothing"

# a router that got the defaults with the check on (rc4/rc5): turned off once, then left alone
fresh
printf 'travelwrt.defaults=defaults\ntravelwrt.defaults.travelmate=1\n' >> "$UCI_DB"
uci set travelmate.global.trm_enabled=1
run
eq "$(get travelmate.global.trm_netcheck)" 0 "old defaults: internet check turned off"
eq "$(get travelwrt.defaults.trm_netcheck)" 1 "old defaults: marker set"
eq "$(get travelmate.global.trm_enabled)" 1 "old defaults: nothing else changed"
uci set travelmate.global.trm_netcheck=1
run
eq "$(get travelmate.global.trm_netcheck)" 1 "check turned on again by the user: kept"
[ -s "$UCI_LOG" ] && fail "after the change: nothing committed" || ok "after the change: nothing committed"

# imported from the GL firmware: trm_wwan with metric 100 already in the zone
fresh
printf 'network.trm_wwan=interface\nnetwork.trm_wwan.proto=dhcp\nnetwork.trm_wwan.metric=100\nfirewall.@zone[1].network=trm_wwan\n' >> "$UCI_DB"
run
eq "$(get network.trm_wwan.metric)" 30 "GL import: metric 100 becomes 30"
eq "$(grep -c '^firewall.@zone\[1\].network=trm_wwan$' "$UCI_DB")" 1 "trm_wwan not added to the zone twice"

# own metric is kept
fresh; printf 'network.trm_wwan=interface\nnetwork.trm_wwan.metric=5\n' >> "$UCI_DB"; run
eq "$(get network.trm_wwan.metric)" 5 "own metric kept"

# no Travelmate installed: nothing happens
printf 'network.wan=interface\n' > "$UCI_DB"; run
get network.trm_wwan >/dev/null && fail "no Travelmate: nothing created" || ok "no Travelmate: nothing created"

exit $FAIL
