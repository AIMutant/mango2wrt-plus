#!/bin/sh
# Tests for the radio names after the band (#64): uci-defaults 10-travelwrt-radio-names.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT=$ROOT/rootfs/etc/uci-defaults/10-travelwrt-radio-names
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci-real"
# "uci changes": what $PENDING says; everything else the fake
printf '#!/bin/sh\n[ "$1" = -q ] && [ "$2" = changes ] && { printf "%%s" "$PENDING"; exit 0; }\nexec "%s/bin/uci-real" "$@"\n' "$T" > "$T/bin/uci"
printf '#!/bin/sh\n:\n' > "$T/bin/logger"
chmod +x "$T/bin/uci" "$T/bin/uci-real" "$T/bin/logger"
# a router in use (root has a password) unless a test says otherwise
echo 'root:$1$x$y:0:0:99999:7:::' > "$T/shadow-pw"; echo 'root:::0:99999:7:::' > "$T/shadow-new"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log TRAVELWRT_SHADOW=$T/shadow-pw
get() { uci -q get "$1"; }
run() { : > "$UCI_LOG"; sh "$SCRIPT"; }

# an update from rc3: default names, Travelmate uplinks on both radios
cat > "$UCI_DB" <<'DB'
wireless.radio0=wifi-device
wireless.radio0.band=2g
wireless.radio0.path=1e140000.pcie/pci0000:00/0000:00:00.0/0000:01:00.0
wireless.default_radio0=wifi-iface
wireless.default_radio0.device=radio0
wireless.default_radio0.ssid=Home
wireless.radio1=wifi-device
wireless.radio1.band=5g
wireless.default_radio1=wifi-iface
wireless.default_radio1.device=radio1
wireless.trm_uplink3=wifi-iface
wireless.trm_uplink3.device=radio0
wireless.trm_uplink4=wifi-iface
wireless.trm_uplink4.device=radio1
travelmate.global=travelmate
travelmate.global.trm_radio=radio1 radio0
travelmate.@uplink[0]=uplink
travelmate.@uplink[0].device=radio0
travelmate.@uplink[1]=uplink
travelmate.@uplink[1].device=radio1
DB
run
eq "$(get wireless.radio_2g)" "wifi-device" "2.4 GHz radio is radio_2g"
eq "$(get wireless.radio_5g)" "wifi-device" "5 GHz radio is radio_5g"
eq "$(get wireless.radio_2g.path)" "1e140000.pcie/pci0000:00/0000:00:00.0/0000:01:00.0" "options move with the radio"
get wireless.radio0 >/dev/null && fail "radio0 is gone" || ok "radio0 is gone"
eq "$(get wireless.default_radio_2g.device)" "radio_2g" "access point renamed and on radio_2g"
eq "$(get wireless.default_radio_2g.ssid)" "Home" "access point keeps its settings"
eq "$(get wireless.default_radio_5g.device)" "radio_5g" "5 GHz access point on radio_5g"
eq "$(get wireless.trm_uplink3.device)" "radio_2g" "Wi-Fi uplink follows the radio"
eq "$(get wireless.trm_uplink4.device)" "radio_5g" "second Wi-Fi uplink follows the radio"
eq "$(get 'travelmate.@uplink[0].device')" "radio_2g" "Travelmate uplink follows the radio"
eq "$(get 'travelmate.@uplink[1].device')" "radio_5g" "second Travelmate uplink follows the radio"
eq "$(get travelmate.global.trm_radio)" "radio_5g radio_2g" "Travelmate radio filter follows"
grep -q "commit wireless" "$UCI_LOG" && ok "wireless committed" || fail "wireless committed"
grep -q "radio[01]" "$UCI_DB" && fail "no old name left ($(grep 'radio[01]' "$UCI_DB" | head -1))" || ok "no old name left"

cp "$UCI_DB" "$T/before"
run
cmp -s "$UCI_DB" "$T/before" && ok "second run changes nothing" || fail "second run changes nothing"
[ -s "$UCI_LOG" ] && fail "second run commits nothing" || ok "second run commits nothing"

# fresh flash, no Travelmate config yet; a radio without band is left alone
cat > "$UCI_DB" <<'DB'
wireless.radio0=wifi-device
wireless.radio0.band=2g
wireless.default_radio0=wifi-iface
wireless.default_radio0.device=radio0
wireless.radio9=wifi-device
DB
run
eq "$(get wireless.default_radio_2g.device)" "radio_2g" "fresh flash: renamed"
eq "$(get wireless.radio9)" "wifi-device" "radio without band keeps its name"

# two radios on the same band: the second keeps its name
cat > "$UCI_DB" <<'DB'
wireless.radio0=wifi-device
wireless.radio0.band=5g
wireless.radio1=wifi-device
wireless.radio1.band=5g
wireless.x=wifi-iface
wireless.x.device=radio1
DB
run
eq "$(get wireless.radio_5g)" "wifi-device" "first 5 GHz radio renamed"
eq "$(get wireless.radio1)" "wifi-device" "second radio on the same band keeps its name"
eq "$(get wireless.x.device)" "radio1" "its access point is untouched"

# interfaces after the band (#193): only on a router being set up
mkdir -p "$T/etc/config" "$T/etc/uci-defaults" "$T/etc/ssl"
# as on the router: the script itself is in /etc (its comments name phy interfaces), and so are
# files that are no settings
cp "$SCRIPT" "$T/etc/uci-defaults/"; echo 'MIIphy+abc' > "$T/etc/ssl/cert.pem"
mkdir -p "$T/net/lo"
export TRAVELWRT_ETC=$T/etc TRAVELWRT_SHADOW=$T/shadow-new TRAVELWRT_SYSNET=$T/net
# as "wifi config" makes them on a fresh flash
fresh_db() {
	cat > "$UCI_DB" <<'DB'
wireless.radio0=wifi-device
wireless.radio0.band=2g
wireless.radio1=wifi-device
wireless.radio1.band=5g
wireless.default_radio0=wifi-iface
wireless.default_radio0.device=radio0
wireless.default_radio1=wifi-iface
wireless.default_radio1.device=radio1
DB
}
fresh_db
run
eq "$(get wireless.radio_2g.ifname_prefix)" "2g-" "fresh flash: interfaces on 2.4 GHz 2g-ap0, 2g-sta0"
eq "$(get wireless.radio_5g.ifname_prefix)" "5g-" "fresh flash: interfaces on 5 GHz 5g-ap0"
grep -q "commit wireless" "$UCI_LOG" && ok "prefix committed" || fail "prefix committed"
cp "$UCI_DB" "$T/before"; run
cmp -s "$UCI_DB" "$T/before" && ok "prefix: second run changes nothing" || fail "prefix: second run changes nothing"

fresh_db; printf 'wireless.radio1.ifname_prefix=phy1-\nwireless.radio7=wifi-device\nwireless.radio8=wifi-device\nwireless.radio8.band=2g\n' >> "$UCI_DB"
run
eq "$(get wireless.radio_5g.ifname_prefix)" "phy1-" "a prefix of one's own stays"
get wireless.radio7.ifname_prefix >/dev/null && fail "radio without band: no prefix" || ok "radio without band: no prefix"
get wireless.radio8.ifname_prefix >/dev/null && fail "second radio on 2.4 GHz: no prefix (names would clash)" || ok "second radio on 2.4 GHz: no prefix (names would clash)"

# a router in use: settings or scripts may name the old interfaces, keep them
printf 'wireless.radio_2g=wifi-device\nwireless.radio_2g.band=2g\n' > "$UCI_DB"
run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "radios named already (kept settings, no root password): names kept" || ok "radios named already (kept settings, no root password): names kept"
fresh_db; TRAVELWRT_SHADOW=$T/shadow-pw run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "root password: names kept" || ok "root password: names kept"
fresh_db; TRAVELWRT_SHADOW=$T/missing run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "no shadow file: names kept" || ok "no shadow file: names kept"
echo "	option device 'phy+'" > "$T/etc/config/firewall"
fresh_db; run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "a setting names phy+: names kept" || ok "a setting names phy+: names kept"
rm "$T/etc/config/firewall"; mkdir -p "$T/etc/nftables.d"; echo 'iifname "phy1-ap0" accept' > "$T/etc/nftables.d/10-own.nft"
fresh_db; run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "an nft rule names phy1-ap0: names kept" || ok "an nft rule names phy1-ap0: names kept"
rm -r "$T/etc/nftables.d"; echo 'interface=phy?-ap0' > "$T/etc/dnsmasq.conf"
fresh_db; run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "anywhere in /etc (dnsmasq.conf): names kept" || ok "anywhere in /etc (dnsmasq.conf): names kept"
rm "$T/etc/dnsmasq.conf"
# kept settings from a build before #64: more than the default access points
fresh_db; printf 'wireless.trm_uplink1=wifi-iface\nwireless.trm_uplink1.device=radio0\n' >> "$UCI_DB"; run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "uplinks in the Wi-Fi config (kept settings): names kept" || ok "uplinks in the Wi-Fi config (kept settings): names kept"
# only the radio renamed in this run: one already named stays
cat > "$UCI_DB" <<'DB'
wireless.radio_2g=wifi-device
wireless.radio_2g.band=2g
wireless.radio1=wifi-device
wireless.radio1.band=5g
wireless.default_radio_2g=wifi-iface
wireless.default_radio1=wifi-iface
DB
run
eq "$(get wireless.radio_5g.ifname_prefix)" "5g-" "radio renamed in this run: prefix"
get wireless.radio_2g.ifname_prefix >/dev/null && fail "radio named before: no prefix" || ok "radio named before: no prefix"
# Wi-Fi changes wait to be applied: a commit would save them
fresh_db; PENDING="wireless.default_radio0.ssid='New'" run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "pending Wi-Fi changes: no prefix" || ok "pending Wi-Fi changes: no prefix"

# an install of the package on a router in use: its Wi-Fi is up
mkdir -p "$T/net/phy0-ap0/phy80211"; fresh_db; run
get wireless.radio_2g.ifname_prefix >/dev/null && fail "Wi-Fi up (install on a router in use): names kept" || ok "Wi-Fi up (install on a router in use): names kept"

exit $FAIL
