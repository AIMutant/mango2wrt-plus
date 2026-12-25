#!/bin/sh
# Tests for the Wi-Fi uplink backend (#68): travelwrt-uplink and its rpcd wrapper.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/travelwrt-uplink
RPC=$ROOT/rootfs/usr/libexec/rpcd/travelwrt-uplink
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
printf '#!/bin/sh\necho "travelmate $1" >> "$UCI_LOG"\n' > "$T/trm"
printf '#!/bin/sh\necho "{\\"networks\\":[]}"\n' > "$T/sniffer"
chmod +x "$T/bin/"* "$T/trm" "$T/sniffer"
export TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log
# the reconnect after remove/move runs in the background and writes the database: its own lock and
# Wi-Fi stand-in from the start, and wait for it before the next step reads (a flaky run, #263)
export TRAVELWRT_WIFI=$T/wifi TRAVELWRT_CONNECT_LOCK=$T/lock
export TRAVELWRT_TRM_INITD=$T/trm TRAVELWRT_SNIFFER_BIN=$T/sniffer TRAVELWRT_TRM_RUNTIME=$T/runtime.json TRAVELWRT_UPLINK_BIN=$BIN
get() { uci -q get "$1"; }
J() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
add() { printf '%s' "$4" | sh "$BIN" add "$1" "$2" "$3"; }

cat > "$UCI_DB" <<'DB'
wireless.radio_2g=wifi-device
wireless.radio_2g.band=2g
wireless.radio_5g=wifi-device
wireless.radio_5g.band=5g
wireless.default_radio_2g=wifi-iface
wireless.default_radio_2g.mode=ap
wireless.default_radio_2g.network=lan
travelmate.global=travelmate
travelmate.global.trm_enabled=1
travelmate.global.trm_iface=trm_wwan
travelmate.global.trm_radio=radio_2g
DB

out=$(add "Hotel Lobby" WPA2 2g "secret-password")
eq "$(echo "$out" | J "d['id']")" trm_uplink1 "add: new station trm_uplink1"
eq "$(get wireless.trm_uplink1.mode)" sta "station mode"
eq "$(get wireless.trm_uplink1.network)" trm_wwan "on the uplink interface"
eq "$(get wireless.trm_uplink1.device)" radio_2g "on the 2.4 GHz radio"
eq "$(get wireless.trm_uplink1.ssid)" "Hotel Lobby" "name with a space"
eq "$(get wireless.trm_uplink1.encryption)" psk2 "WPA2 -> psk2"
eq "$(get wireless.trm_uplink1.key)" "secret-password" "password stored"
eq "$(get wireless.trm_uplink1.disabled)" 1 "disabled until Travelmate takes it"
eq "$(get 'travelmate.@uplink[0].ssid')" "Hotel Lobby" "Travelmate uplink added"
eq "$(get 'travelmate.@uplink[0].device')" radio_2g "Travelmate uplink on the radio"
eq "$(get 'travelmate.@uplink[0].enabled')" 1 "Travelmate uplink enabled"
grep -q "commit wireless" "$UCI_LOG" && grep -q "commit travelmate" "$UCI_LOG" && ok "committed" || fail "committed"

add Cafe Open 2g "ignored" >/dev/null
eq "$(get wireless.trm_uplink2.encryption)" none "open network"
get wireless.trm_uplink2.key >/dev/null && fail "open network has no key" || ok "open network has no key"
add Phone WPA2/WPA3 5g "12345678" >/dev/null
eq "$(get wireless.trm_uplink3.encryption)" sae-mixed "WPA2/WPA3 -> sae-mixed"
eq "$(get wireless.trm_uplink3.device)" radio_5g "5 GHz network on radio_5g"

# the same network again: updated, not duplicated
add "Hotel Lobby" WPA2 2g "new-password" >/dev/null
eq "$(get wireless.trm_uplink1.key)" "new-password" "same network: password updated"
eq "$(grep -c '^wireless.trm_uplink[0-9]*=' "$UCI_DB")" 3 "same network: no second station"
eq "$(grep -c '^travelmate.@uplink\[[0-9]*\]=' "$UCI_DB")" 3 "same network: no second Travelmate uplink"

# bad input is refused and changes nothing
cp "$UCI_DB" "$T/before"
for args in "x|WPA2|2g|short" "|WPA2|2g|password1" "x|WEP|2g|password1" "x|802.1X|2g|password1" "x|WPA2|6g|password1" "123456789012345678901234567890123|WPA2|2g|password1"; do
	IFS='|' read -r a b c d <<A
$args
A
	out=$(add "$a" "$b" "$c" "$d"); rc=$?
	[ $rc -ne 0 ] && echo "$out" | grep -q '"error"' && ok "refused: $args" || fail "refused: $args ($out)"
done
out=$(printf 'abc\001defgh' | sh "$BIN" add Ctl WPA2 2g); echo "$out" | grep -q error && ok "refused: control character in password" || fail "refused: control character"
cmp -s "$UCI_DB" "$T/before" && ok "refused input changes nothing" || fail "refused input changes nothing"
out=$(add Hex WPA2 2g "$(printf '%064d' 0)"); echo "$out" | grep -q '"ok"' && ok "64 hex characters accepted" || fail "64 hex characters accepted"
uci delete wireless.trm_uplink4; uci delete 'travelmate.@uplink[3]'

# status: order, band, the connected one
printf '{"data":{"travelmate_status":"connected, net ok/100","station_id":"radio_2g/Cafe/-"}}' > "$T/runtime.json"
st=$(sh "$BIN" status)
eq "$(echo "$st" | J "' '.join(k['ssid'] for k in d['known'])")" "Hotel Lobby Cafe Phone" "status: known networks in order"
eq "$(echo "$st" | J "[k['band'] for k in d['known']][2]")" 5g "status: band"
eq "$(echo "$st" | J "[k['ssid'] for k in d['known'] if k['active']]")" "['Cafe']" "status: connected network marked"
eq "$(echo "$st" | J "d['ssid']")" Cafe "status: connected network name"
eq "$(echo "$st" | J "d['band5']")" False "status: 5 GHz not used for uplinks"
echo "$st" | grep -q "secret\|new-password" && fail "status shows no password" || ok "status shows no password"
# the connected uplink in detail (#131): netifd and the Wi-Fi link, documentation addresses only
printf '#!/bin/sh\n[ "$1" = trm_wwan ] && cat "%s"\n' "$ROOT/tests/fixtures/ifstatus-wwan.json" > "$T/ifstatus"
printf '#!/bin/sh\n[ "$*" = "dev phy0-sta0 link" ] || exit 1\nprintf "Connected to 02:00:00:00:00:01 (on phy0-sta0)\\n\\tSSID: Cafe\\n\\tfreq: 2437.0\\n\\tsignal: -61 dBm\\n\\ttx bitrate: 72.2 MBit/s MCS 7 short GI\\n"\n' > "$T/iw"
chmod +x "$T/ifstatus" "$T/iw"
st=$(TRAVELWRT_IFSTATUS=$T/ifstatus TRAVELWRT_IW=$T/iw sh "$BIN" status)
eq "$(echo "$st" | J "d['link']['ip'], d['link']['ip6'], d['link']['gateway'], d['link']['dns'], d['link']['device'], d['link']['uptime']")" \
	"10.20.30.40/24 2001:db8::5 10.20.30.1 10.20.30.1 9.9.9.9 phy0-sta0 754" "status: address, IPv6, gateway, DNS once each, device, connected since"
eq "$(echo "$st" | J "d['link']['signal'], d['link']['channel'], d['link']['band'], d['link']['bitrate']")" "-61 6 2.4 72.2" "status: signal, channel, band and speed of the Wi-Fi link"
# IPv6 and its DNS from the DHCPv6 interface trm_wwan_6; odd iw values are left out, the JSON stays valid
cat > "$T/ifstatus" <<X
#!/bin/sh
case "\$1" in
	trm_wwan) cat "$ROOT/tests/fixtures/ifstatus-wwan.json" ;;
	trm_wwan_6) echo '{"up":true,"ipv6-address":[{"address":"2001:db8:1::7","mask":64}],"dns-server":["2001:db8:1::1","9.9.9.9"]}' ;;
	*) exit 1 ;;
esac
X
printf '#!/bin/sh\nprintf "\\tfreq: 5180\\n\\tsignal: - dBm\\n\\ttx bitrate: 1.2.3 MBit/s\\n"\n' > "$T/iw"
st=$(TRAVELWRT_IFSTATUS=$T/ifstatus TRAVELWRT_IW=$T/iw sh "$BIN" status)
eq "$(echo "$st" | J "d['link']['ip6'], d['link']['dns']")" "2001:db8::5 2001:db8:1::7 10.20.30.1 9.9.9.9 2001:db8:1::1" "status: IPv6 and DNS of the DHCPv6 interface, each once"
eq "$(echo "$st" | J "d['link']['signal'], d['link']['bitrate'], d['link']['channel'], d['link']['band']")" "None None 36 5" "status: odd signal and speed left out, the JSON stays valid"
printf '#!/bin/sh\necho "{\\"up\\":false}"\n' > "$T/ifstatus"
eq "$(TRAVELWRT_IFSTATUS=$T/ifstatus TRAVELWRT_IW=$T/iw sh "$BIN" status | J "'link' in d")" False "status: no details while the interface is down"
printf '#!/bin/sh\nexit 1\n' > "$T/iw"; printf '#!/bin/sh\ncat "%s"\n' "$ROOT/tests/fixtures/ifstatus-wwan.json" > "$T/ifstatus"
eq "$(TRAVELWRT_IFSTATUS=$T/ifstatus TRAVELWRT_IW=$T/iw sh "$BIN" status | J "d['link']['signal'], d['link']['channel'], d['link']['ip']")" "None 0 10.20.30.40/24" "status: no Wi-Fi link data, the addresses still"

# order
sh "$BIN" move trm_uplink3 up >/dev/null
eq "$(sh "$BIN" status | J "' '.join(k['ssid'] for k in d['known'])")" "Hotel Lobby Phone Cafe" "move up"
sh "$BIN" move trm_uplink1 down >/dev/null
eq "$(sh "$BIN" status | J "' '.join(k['ssid'] for k in d['known'])")" "Phone Hotel Lobby Cafe" "move down"
sh "$BIN" move trm_uplink3 up >/dev/null
eq "$(sh "$BIN" status | J "' '.join(k['ssid'] for k in d['known'])")" "Phone Hotel Lobby Cafe" "the first one stays first"
eq "$(get default_radio_2g.mode; get wireless.default_radio_2g.mode)" ap "access point untouched by the moves"

# on/off, remove
sh "$BIN" enable trm_uplink2 0 >/dev/null
eq "$(sh "$BIN" status | J "[k['enabled'] for k in d['known'] if k['ssid']=='Cafe'][0]")" False "network switched off"
eq "$(get 'travelmate.@uplink[1].enabled')" 0 "Travelmate uplink off"
sh "$BIN" remove trm_uplink1 >/dev/null
get wireless.trm_uplink1 >/dev/null && fail "removed: station" || ok "removed: station"
grep -q "Hotel Lobby" "$UCI_DB" && fail "removed: Travelmate uplink too" || ok "removed: Travelmate uplink too"
# remove with eleven travelmate entries: deleted by number from the last one, [10] before [9] (#100)
cp "$UCI_DB" "$T/db.keep"
for i in 0 1 2 3 4 5 6 7 8 9 10; do printf 'travelmate.@uplink[%s]=uplink\ntravelmate.@uplink[%s].device=radio_2g\ntravelmate.@uplink[%s].ssid=%s\n' "$i" "$i" "$i" "$( [ "$i" = 9 ] || [ "$i" = 10 ] && echo Twin || echo Other$i)" >> "$UCI_DB"; done
grep -v '^travelmate\.@uplink\[[0-9]*\]' "$T/db.keep" | grep -v '^wireless\.trm_twin' > "$UCI_DB.n"; cat "$UCI_DB" | grep '^travelmate\.@uplink\[' >> "$UCI_DB.n"; mv "$UCI_DB.n" "$UCI_DB"
printf 'wireless.trm_twin=wifi-iface\nwireless.trm_twin.device=radio_2g\nwireless.trm_twin.mode=sta\nwireless.trm_twin.network=trm_wwan\nwireless.trm_twin.ssid=Twin\n' >> "$UCI_DB"
mkdir -p "$T/wrap"; printf '#!/bin/sh\necho "$*" >> "%s/calls"\nexec "%s/bin/uci" "$@"\n' "$T" "$T" > "$T/wrap/uci"; chmod +x "$T/wrap/uci"
: > "$T/calls"; PATH=$T/wrap:$PATH sh "$BIN" remove trm_twin >/dev/null
eq "$(grep -o 'delete travelmate.@uplink\[[0-9]*\]' "$T/calls" | tr '\n' ' ')" "delete travelmate.@uplink[10] delete travelmate.@uplink[9] " "duplicates deleted from the highest index, by number"
cp "$T/db.keep" "$UCI_DB"
out=$(sh "$BIN" remove default_radio_2g); echo "$out" | grep -q error && ok "an access point cannot be removed here" || fail "an access point cannot be removed here"
out=$(sh "$BIN" remove 'x;reboot'); echo "$out" | grep -q error && ok "odd id refused" || fail "odd id refused"

# options
sleep 0.3; flock -w 10 "$T/lock" true
sh "$BIN" band5 1 >/dev/null; eq "$(get travelmate.global.trm_radio)" "radio_2g radio_5g" "5 GHz allowed"
eq "$(sh "$BIN" status | J "d['band5']")" True "status: 5 GHz used"
sh "$BIN" band5 0 >/dev/null; eq "$(get travelmate.global.trm_radio)" radio_2g "5 GHz off again"
sh "$BIN" proactive 1 >/dev/null; eq "$(get travelmate.global.trm_proactive)" 1 "switch to better networks"
# minimum signal (#124): Travelmate's quality is 2 x (dBm + 100); its default 35 is about -82 dBm
st=$(sh "$BIN" status)
eq "$(echo "$st" | J "d['min_signal']")" -82 "status: default minimum signal -82 dBm"
eq "$(echo "$st" | J "d['min_signal_default']")" -82 "status: Travelmate's default"
sh "$BIN" minsignal -88 >/dev/null; eq "$(get travelmate.global.trm_minquality)" 24 "-88 dBm -> quality 24"
eq "$(sh "$BIN" status | J "d['min_signal']")" -88 "status: -88 dBm"
sh "$BIN" minsignal -85 >/dev/null; eq "$(sh "$BIN" status | J "d['min_signal']")" -85 "status: -85 dBm (quality 30)"
cp "$UCI_DB" "$T/before"
for v in -96 -49 -100 85 abc '-8a' '' '-88;reboot'; do
	out=$(sh "$BIN" minsignal "$v"); echo "$out" | grep -q '"error"' && ok "minsignal refused: '$v'" || fail "minsignal refused: '$v' ($out)"
done
cmp -s "$UCI_DB" "$T/before" && ok "refused minimum changes nothing" || fail "refused minimum changes nothing"
sh "$BIN" minsignal default >/dev/null; get travelmate.global.trm_minquality >/dev/null && fail "default: option removed" || ok "default: option removed"
sh "$BIN" minsignal -91 >/dev/null; eq "$(get travelmate.global.trm_minquality)" 18 "minsignal -91"
sh "$BIN" minsignal default >/dev/null
# connect (#151): Travelmate keeps a working connection, so it is dropped before another one is tried
printf '#!/bin/sh\necho "wifi $1" >> "$UCI_LOG"\n' > "$T/wifi"; printf '#!/bin/sh\necho "{}"\n' > "$T/bin/ubus"
chmod +x "$T/wifi" "$T/bin/ubus"
cp "$UCI_DB" "$T/before"
cat > "$UCI_DB" <<'DB'
wireless.radio_2g=wifi-device
wireless.radio_2g.band=2g
wireless.radio_5g=wifi-device
wireless.radio_5g.band=5g
travelmate.global=travelmate
travelmate.global.trm_iface=trm_wwan
travelmate.global.trm_radio=radio_2g
DB
for n in One:2g Two:2g Five:5g; do add "${n%:*}" WPA2 "${n#*:}" "password1" >/dev/null; done
uci set wireless.trm_uplink1.disabled=0
order() { uci show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-iface$/\1/p" | xargs; }
# the reconnect runs in the background: wait until its lock is free again (real flock, up to 10 s)
uplink_log() {
	: > "$UCI_LOG"; sh "$BIN" "$@" > "$T/out"; sleep 0.3
	flock -w 10 "$T/lock" true
	grep -E '^(wifi|travelmate (stop|restart))' "$UCI_LOG" | xargs
}
DROP="travelmate stop wifi reload travelmate restart"
eq "$(uplink_log connect)" "travelmate restart" "connect: already on the first one, not dropped"
eq "$(uplink_log move trm_uplink2 up)" "" "move alone interrupts nothing"
eq "$(uplink_log connect)" "$DROP" "connect after a move: dropped, the list from the top"
eq "$(get wireless.trm_uplink1.disabled)" 1 "connect: no station left enabled"
uci set wireless.trm_uplink2.disabled=0
uci set 'travelmate.@uplink[2].enabled=0'
eq "$(uplink_log connect trm_uplink3)" "$DROP" "connect to one network"
eq "$(order)" "trm_uplink3 trm_uplink2 trm_uplink1" "connect to one: it is first now"
eq "$(get 'travelmate.@uplink[2].enabled')" 1 "connect to one: switched on"
eq "$(get travelmate.global.trm_radio) $(get travelmate.global.trm_revradio)" "radio_2g radio_5g 1" "connect to one on 5 GHz: allowed, its radio first"
uci set wireless.trm_uplink3.disabled=0
echo '{"id":"trm_uplink1"}' | sh "$RPC" call connect >/dev/null; sleep 0.3; flock -w 10 "$T/lock" true
eq "$(order) $(get travelmate.global.trm_revradio)" "trm_uplink1 trm_uplink3 trm_uplink2 0" "rpcd connect to one; 2.4 GHz radio first again"
uci set wireless.trm_uplink1.disabled=0
eq "$(uplink_log enable trm_uplink2 0)" "" "off: one not in use interrupts nothing"
eq "$(uplink_log enable trm_uplink1 0)" "$DROP" "off: the one in use is dropped"
uci set wireless.trm_uplink3.disabled=0
eq "$(uplink_log remove trm_uplink3)" "$DROP" "forget: the one in use is dropped"
before=$(order); uplink_log connect 'x;reboot' >/dev/null; grep -q '"error"' "$T/out" && [ "$(order)" = "$before" ] && ok "connect: unknown network refused" || fail "connect: unknown network refused"
# review of #152
uci set wireless.trm_uplink1.disabled=1
add Hid WPA2 5g password1 >/dev/null
out=$(printf password1 | sh "$BIN" add Hid2 WPA2 2g 02:00:00:00:00:01); id=$(echo "$out" | J "d['id']")
eq "$(get "wireless.$id.bssid")" 02:00:00:00:00:01 "add: BSSID of a hidden network"
eq "$(get 'travelmate.@uplink[-1].bssid')" 02:00:00:00:00:01 "add: BSSID for Travelmate too"
printf password1 | sh "$BIN" add X WPA2 2g '02:00;x' | grep -q '"error"' && ok "add: odd BSSID refused" || fail "add: odd BSSID refused"
H=$(uci show wireless | sed -n "s/^wireless\.\(.*\)\.ssid='Hid'$/\1/p")
uplink_log connect "$H" >/dev/null; eq "$(get travelmate.global.trm_revradio)" 1 "5 GHz network on top: its radio first"
uci set "wireless.$H.disabled=0"
uplink_log enable "$H" 0 >/dev/null; eq "$(get travelmate.global.trm_revradio)" 0 "it is off: the radio of the next one first"
# a station without a Travelmate section, and two stations left enabled
uci set wireless.extra=wifi-iface; uci set wireless.extra.mode=sta; uci set wireless.extra.network=trm_wwan; uci set wireless.extra.device=radio_2g; uci set wireless.extra.ssid=Extra
uci set wireless.trm_uplink2.disabled=0
eq "$(uplink_log connect extra)" "$DROP" "connect: network without a Travelmate section"
eq "$(get 'travelmate.@uplink[-1].ssid') $(get 'travelmate.@uplink[-1].enabled')" "Extra 1" "connect: the section is created"
uci set wireless.extra.disabled=0; uci set wireless.trm_uplink2.disabled=0
eq "$(uplink_log enable trm_uplink2 0)" "$DROP" "off: also when two stations are enabled"
uci set wireless.extra.disabled=0; uci set "wireless.$id.disabled=0"
eq "$(uplink_log connect extra)" "$DROP" "connect: a leftover second station is dropped"
cp "$T/before" "$UCI_DB"

# rpcd: the password goes through stdin; list is valid JSON
sh "$RPC" list | python3 -c "import json,sys; json.load(sys.stdin)" && ok "rpcd list is JSON" || fail "rpcd list is JSON"
echo '{"ssid":"Rpc Net","security":"WPA2","band":"2g","key":"pass word 1"}' | sh "$RPC" call add >/dev/null
eq "$(uci show wireless | sed -n "s/^wireless\.\([^.]*\)\.ssid='Rpc Net'$/\1/p" | xargs -I{} uci -q get wireless.{}.key)" "pass word 1" "rpcd add: password with spaces"

# login page of the uplink (#148): curl answers the probe from $PROBE, the portal name with $RC
printf '#!/bin/sh\n[ -n "$IFUP" ] && echo "{\\"up\\":true,\\"l3_device\\":\\"phy0-sta0\\",\\"dns-server\\":[\\"10.20.30.1\\"]}" || echo "{\\"up\\":false}"\n' > "$T/ifst"
cat > "$T/curl" <<'SH'
#!/bin/sh
echo "$*" >> "$CURL_LOG"
case "$*" in *redirect_url*) printf '%s' "$PROBE" ;; *) exit "${RC:-0}" ;; esac
SH
cat > "$T/nslookup" <<'SH'
#!/bin/sh
for a in "$@"; do s=$a; done
[ "$s" = 10.20.30.1 ] && printf 'Server:\t\t10.20.30.1\nAddress:\t10.20.30.1:53\n\nName:\tdetectportal.firefox.com\nAddress: 10.20.30.9\n'
SH
chmod +x "$T/ifst" "$T/curl" "$T/nslookup"
export TRAVELWRT_NSLOOKUP=$T/nslookup
export CURL_LOG=$T/curl.log
portal() { PROBE=$1 RC=$2 IFUP=${3-1} TRAVELWRT_IFSTATUS=$T/ifst TRAVELWRT_CURL=$T/curl sh "$BIN" portal | J "(d['portal'], d.get('url'), d.get('direct'), d.get('resolves'))"; }
NO="(False, None, None, None)"
eq "$(portal '200 ' 0)" "$NO" "portal: none when the probe answers"
eq "$(portal '302 http://portal.example/login' 0 '')" "$NO" "portal: none while the uplink is down"
eq "$(portal '302 http://portal.example/login' 0)" "(True, 'http://portal.example/login', '', True)" "portal: address of the redirect"
grep -q -- "--interface phy0-sta0" "$T/curl.log" && ok "portal: asked over the uplink" || fail "portal: asked over the uplink"
grep -q -- "--resolve detectportal.firefox.com:80:10.20.30.9" "$T/curl.log" && ok "portal: name looked up at the uplink's DNS" || fail "portal: name looked up at the uplink's DNS"
L='302 http://portal.example/?loginurl=https%3a%2f%2flogin.example%2fa%3fip%3d10.20.30.4%26x%3dhttp%253a%252f%252fb.example'
D='https://login.example/a?ip=10.20.30.4&x=http%3a%2f%2fb.example'
eq "$(portal "$L" 6 | cut -d, -f3-)" " '$D', False)" "portal: hidden login page, name does not resolve"
eq "$(portal "$L" 0 | cut -d, -f3-)" " '$D', True)" "portal: hidden login page, name resolves"
eq "$(portal '302 http://p.example/?loginurl=javascript%3aalert(1)' 0 | cut -d, -f3)" " ''" "portal: only http(s) as login page"
eq "$(portal '302 javascript:alert(1)' 0)" "$NO" "portal: odd redirect refused"
eq "$(portal '302 http://p.example/"><script>' 0)" "$NO" "portal: quotes in the redirect refused"
eq "$(portal '302 http://detectportal.firefox.com/x' 0)" "$NO" "portal: redirect to the probe itself is none"

# the price of "switch to a better network" is said where it is switched on (#238)
U=$ROOT/rootfs/www/luci-static/resources/view/travelwrt/uplink.js
if grep -q "scans about once a minute, and every scan interrupts the Wi-Fi" "$U" && grep -q "each scan interrupts the Wi-Fi" "$BIN"; then
	echo "ok   proactive: page and help say that it scans every minute and interrupts"; else echo "FAIL proactive note"; FAIL=1; fi

exit $FAIL
