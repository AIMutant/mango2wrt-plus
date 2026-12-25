#!/bin/sh
# Tests for the setup assistant backend (#70): travelwrt-setup and its rpcd wrapper.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/travelwrt-setup
RPC=$ROOT/rootfs/usr/libexec/rpcd/travelwrt-setup
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
# passwd: records what it got (the test checks it, the router never logs it)
cat > "$T/bin/passwd" <<'SH'
#!/bin/sh
[ -n "$PASSWD_FAIL" ] && exit 1
cat > "$PASSWD_GOT"; echo "user $1" >> "$PASSWD_GOT"
SH
printf '#!/bin/sh\necho "wifi $1" >> "$UCI_LOG"\n' > "$T/wifi"
printf '#!/bin/sh\necho "system $1" >> "$UCI_LOG"\n' > "$T/system"
chmod +x "$T/bin/"* "$T/wifi" "$T/system"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log PASSWD_GOT=$T/pw
export TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh TRAVELWRT_FIRST_KEEP=$T/first.keep
export TRAVELWRT_SETUP_BIN=$BIN TRAVELWRT_SHADOW=$T/shadow TRAVELWRT_WIFI_BIN=$T/wifi TRAVELWRT_SYSTEM_INITD=$T/system TRAVELWRT_PASSWD_BIN=passwd
get() { uci -q get "$1"; }
J() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
apply() { printf '%s\n%s\n' "$1" "$2" | sh "$BIN" apply "$3" "$4" "$5" "$6" "$7" "$8"; }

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
wireless.trm_uplink1=wifi-iface
wireless.trm_uplink1.device=radio_2g
wireless.trm_uplink1.mode=sta
wireless.trm_uplink1.network=trm_wwan
wireless.trm_uplink1.ssid=Hotel
system.@system[0]=system
system.@system[0].zonename=UTC
system.@system[0].timezone=UTC0
DB
	: > "$UCI_LOG"; rm -f "$T/pw"
}

fresh
st=$(sh "$BIN" state)
eq "$(echo "$st" | J "d['complete']")" False "fresh flash: setup not complete"
eq "$(echo "$st" | J "(d['password_set'], d['wifi_on'], d['wifi_key'])")" "(False, False, False)" "fresh flash: no password, Wi-Fi off, no Wi-Fi key"
eq "$(echo "$st" | J "d['aps']")" 2 "two access points (the uplink station is not one)"

out=$(apply "adminpw1" "wifi-pass-1" "Travel" "" DE Europe/Berlin "CET-1CEST,M3.5.0,M10.5.0/3" 0)
eq "$out" '{"ok":true}' "apply"
eq "$(get wireless.default_radio_2g.ssid) $(get wireless.default_radio_5g.ssid)" "Travel Travel" "same name on both bands"
eq "$(get wireless.default_radio_2g.encryption)" psk2 "WPA2"
eq "$(get wireless.default_radio_5g.key)" "wifi-pass-1" "Wi-Fi password on 5 GHz"
eq "$(get wireless.radio_2g.disabled)$(get wireless.radio_5g.disabled)" 00 "radios on"
eq "$(get wireless.default_radio_2g.disabled)" "" "access point on"
eq "$(get wireless.radio_5g.country)" DE "country"
eq "$(get wireless.trm_uplink1.ssid)" Hotel "the uplink station is untouched"
eq "$(get 'system.@system[0].zonename')" Europe/Berlin "time zone name"
eq "$(get 'system.@system[0].timezone')" "CET-1CEST,M3.5.0,M10.5.0/3" "time zone rule"
eq "$(cat "$T/pw")" "$(printf 'adminpw1\nadminpw1\nuser root')" "admin password through passwd, twice, for root"
for c in "commit wireless" "commit system" "system reload"; do grep -q "$c" "$UCI_LOG" && ok "$c" || fail "$c"; done
sleep 3; grep -q "wifi reload" "$UCI_LOG" && ok "Wi-Fi reloaded afterwards" || fail "Wi-Fi reloaded afterwards"

echo 'root:$5$x$y:0:0:99999:7:::' > "$T/shadow"
eq "$(sh "$BIN" state | J "d['complete']")" True "afterwards: complete"

# separate 5 GHz name, WPA3, keep the passwords
apply "" "" "Travel" "Travel-5G" DE Europe/Berlin "CET-1CEST,M3.5.0,M10.5.0/3" 1 >/dev/null
eq "$(get wireless.default_radio_5g.ssid)" Travel-5G "separate 5 GHz name"
eq "$(get wireless.default_radio_5g.key)" "wifi-pass-1" "empty Wi-Fi password keeps the old one"
eq "$(get wireless.default_radio_5g.encryption)" sae-mixed "WPA3 also applies when the password stays (#100)"
eq "$(sh "$BIN" state | J "d['wpa3']")" True "state reports WPA3, so the page starts with it ticked"
apply "" "" "Travel" "" DE Europe/Berlin "CET-1CEST,M3.5.0,M10.5.0/3" 0 >/dev/null
eq "$(get wireless.default_radio_2g.encryption)" psk2 "WPA3 off again without a new password"
eq "$(get wireless.default_radio_2g.key)" "wifi-pass-1" "the password stays"
eq "$(sh "$BIN" state | J "d['wpa3']")" False "state: WPA3 off"
apply "" "new-wifi-pass" "Travel" "" DE Europe/Berlin "CET-1CEST,M3.5.0,M10.5.0/3" 1 >/dev/null
eq "$(get wireless.default_radio_2g.encryption)" sae-mixed "WPA2/WPA3 mixed"
# the password stays and the WPA3 choice is unchanged: the security stays as it is (#136)
uci set wireless.default_radio_2g.encryption=sae; uci set wireless.default_radio_5g.encryption=psk-mixed
apply "" "" "Travel" "" DE Europe/Berlin "CET-1CEST,M3.5.0,M10.5.0/3" 1 >/dev/null
eq "$(get wireless.default_radio_2g.encryption)" sae "pure WPA3 stays when WPA3 stays ticked"
eq "$(get wireless.default_radio_5g.encryption)" sae-mixed "WPA/WPA2 gets WPA3 when it is ticked"
uci set wireless.default_radio_5g.encryption=psk-mixed
apply "" "" "Travel" "" DE Europe/Berlin "CET-1CEST,M3.5.0,M10.5.0/3" 0 >/dev/null
eq "$(get wireless.default_radio_2g.encryption)" psk2 "WPA3 off: pure WPA3 becomes WPA2"
eq "$(get wireless.default_radio_5g.encryption)" psk-mixed "WPA3 off: WPA/WPA2 stays"
# WPA3 on a switched-off access point is still reported, so saving does not turn it off
uci set wireless.default_radio_2g.encryption=sae-mixed; uci set wireless.default_radio_2g.disabled=1
uci set wireless.default_radio_5g.encryption=sae-mixed; uci set wireless.default_radio_5g.disabled=1
eq "$(sh "$BIN" state | J "d['wpa3']")" True "state: WPA3 of switched-off access points"
uci set wireless.default_radio_2g.disabled=0; uci set wireless.default_radio_5g.disabled=0

# time zones as LuCI lists them: a space in the name, <+04>-4 as rule (#137)
out=$(apply "" "" "Travel" "" DE "Asia/Dubai" "<+04>-4" 0); eq "$out" '{"ok":true}' "time zone rule with < and >"
eq "$(get 'system.@system[0].timezone')" "<+04>-4" "time zone rule stored as given"
out=$(apply "" "" "Travel" "" DE "America/Argentina/Buenos Aires" "<-03>3" 0); eq "$out" '{"ok":true}' "time zone name with a space"
eq "$(get 'system.@system[0].zonename')" "America/Argentina/Buenos Aires" "zone name with a space stored"

# refused, nothing changed
fresh; cp "$UCI_DB" "$T/before"
for args in "adminpw1||Travel|DE|no Wi-Fi password on a fresh router" "|wifi-pass-1|Travel|DE|no admin password on a fresh router" "abc|wifi-pass-1|Travel|DE|short admin password" "adminpw1|short|Travel|DE|short Wi-Fi password" "adminpw1|wifi-pass-1||DE|empty Wi-Fi name" "adminpw1|wifi-pass-1|Travel|de|country in small letters" "adminpw1|wifi-pass-1|123456789012345678901234567890123|DE|name too long"; do
	IFS='|' read -r a b c d why <<A
$args
A
	out=$(apply "$a" "$b" "$c" "" "$d" Europe/Berlin "CET-1CEST" 0); rc=$?
	[ $rc -ne 0 ] && echo "$out" | grep -q '"error"' && ok "refused: $why" || fail "refused: $why ($out)"
done
out=$(apply adminpw1 wifi-pass-1 Travel "" DE 'Europe/Berlin;reboot' CET 0); echo "$out" | grep -q error && ok "refused: odd time zone name" || fail "refused: odd time zone name"
out=$(apply adminpw1 wifi-pass-1 Travel "" DE Europe/Berlin 'CET$(reboot)' 0); echo "$out" | grep -q error && ok "refused: odd time zone rule" || fail "refused: odd time zone rule"
cmp -s "$UCI_DB" "$T/before" && ok "refused input changes nothing" || fail "refused input changes nothing"
[ -f "$T/pw" ] && fail "refused input sets no password" || ok "refused input sets no password"
PASSWD_FAIL=1 apply adminpw1 wifi-pass-1 Travel "" DE Europe/Berlin CET 0 >/dev/null
cmp -s "$UCI_DB" "$T/before" && ok "passwd fails: nothing else changes" || fail "passwd fails: nothing else changes"

# the first Wi-Fi (travelwrt-first-wifi): its password is in the docs, so it counts as none
fresh
uci set wireless.radio_2g.disabled=0
uci set wireless.default_radio_2g.encryption=psk2
uci set wireless.default_radio_2g.key=mango2setup
uci set wireless.default_radio_2g.travelwrt_first=1
st=$(sh "$BIN" state)
eq "$(echo "$st" | J "(d['wifi_on'], d['wifi_key'], d['complete'])")" "(True, False, False)" "first Wi-Fi: on, but no password of its own"
uci set wireless.default_radio_2g.key=TravelWrt
eq "$(sh "$BIN" state | J "d['wifi_key']")" "False" "first Wi-Fi: TravelWrt is no password of its own either"
out=$(apply adminpw1 TravelWrt Travel "" DE Europe/Berlin CET 0)
echo "$out" | grep -q "is public" && ok "TravelWrt is refused as a new password" || fail "TravelWrt is refused as a new password ($out)"
out=$(apply adminpw1 "" Travel "" DE Europe/Berlin CET 0)
echo "$out" | grep -q "password of your own" && ok "first Wi-Fi: keeping its password is refused" || fail "first Wi-Fi: keeping its password is refused ($out)"
cp "$UCI_DB" "$T/before"
out=$(apply adminpw1 mango2setup Travel "" DE Europe/Berlin CET 0)
echo "$out" | grep -q "is public" && ok "the public password is refused as a new one" || fail "the public password is refused as a new one ($out)"
cmp -s "$UCI_DB" "$T/before" && ok "refused public password changes nothing" || fail "refused public password changes nothing"
out=$(apply adminpw1 wifi-pass-1 Travel "" DE Europe/Berlin CET 0)
eq "$out" '{"ok":true}' "first Wi-Fi: a password of its own"
eq "$(get wireless.default_radio_2g.travelwrt_first)" "" "first Wi-Fi: mark removed"

# rpcd: passwords through stdin; state shows none of them
sh "$RPC" list | python3 -c "import json,sys; json.load(sys.stdin)" && ok "rpcd list is JSON" || fail "rpcd list is JSON"
sh "$RPC" list | grep -q '"apply"' && fail "rpcd: no call that skips Unsaved Changes" || ok "rpcd: no call that skips Unsaved Changes"
printf '%s\n%s\n' "rpc wifi 1" "rpc pass 1" | sh "$BIN" wifi Rpc "" AT 0 >/dev/null
echo '{}' | sh "$RPC" call state | grep -q "rpc wifi\|rpc pass" && fail "state shows no password" || ok "state shows no password"


# from LuCI (#235, #294) the admin password goes at once; the Wi-Fi and country come back as a list of
# changes, which the page stages for LuCI's Unsaved Changes
# the Wi-Fi reload of the call before comes 2 s later
sleep 2.5
cp "$UCI_DB" "$T/before"; : > "$UCI_LOG"; : > "$T/pw"
out=$(printf '%s\n' '{"password":"rpc pass 2","key":"rpc \"wifi\" \\ 2","ssid":"Plan  ned Caf\u00e9","ssid5":"","country":"CH","wpa3":0}' | sh "$RPC" call wifi)
eq "$(printf "%s\n" "$out" | J "d['ok']")" True "from LuCI: planned"
eq "$(head -n 1 "$T/pw")" "rpc pass 2" "the admin password at once (not a uci setting)"
cmp -s "$UCI_DB" "$T/before" && ok "Wi-Fi and country not live before the apply" || fail "Wi-Fi and country not live before the apply"
eq "$(printf "%s\n" "$out" | J "[c[4] for c in d['changes'] if c[:4]==['set','wireless','default_radio_5g','ssid']]")" "['Plan  ned Café']" "the name in the answer, with its spaces"
eq "$(printf "%s\n" "$out" | J "[c[4] for c in d['changes'] if c[:4]==['set','wireless','default_radio_5g','key']][0]")" 'rpc "wifi" \ 2' "the password, quoted"
eq "$(printf "%s\n" "$out" | J "[c[4] for c in d['changes'] if c[3:4]==['country']]")" "['CH', 'CH']" "the country on both radios"
eq "$(grep -c 'commit\|wifi\|system' "$UCI_LOG")" 0 "nothing committed, no Wi-Fi reload before the apply"
eq "$(ls -d /tmp/tmp.*/delta 2>/dev/null | wc -l)" 0 "no working copy left behind"
[ -e "$T/first.keep" ] && fail "own Wi-Fi: no keep mark" || ok "own Wi-Fi: no keep mark"
# the first Wi-Fi outlives the admin password until the Wi-Fi of your own is applied
uci set wireless.default_radio_2g.key=TravelWrt; uci set wireless.default_radio_2g.travelwrt_first=1; uci set wireless.default_radio_2g.disabled=0
out=$(echo '{"password":"rpc pass 2","key":"rpc wifi 2","ssid":"Own","ssid5":"","country":"CH","wpa3":0}' | sh "$RPC" call wifi)
eq "$(cat "$T/first.keep")" 5 "first Wi-Fi: kept until the apply, for five more starts"
# a second Save replaces the first: the encryption is always in the answer
echo 'root:$5$x$y:0:0:99999:7:::' > "$T/shadow"
enc() { printf '\n\n' | TRAVELWRT_PLAN=1 sh "$BIN" wifi Own "" CH "$1" | J "[c[4] for c in d['changes'] if c[2:4]==['default_radio_2g','encryption']]"; }
uci set wireless.default_radio_2g.key=my-own-pass; uci set wireless.default_radio_2g.encryption=psk2
uci set wireless.default_radio_5g.key=my-own-pass
eq "$(enc 1) $(enc 0)" "['sae-mixed'] ['psk2']" "WPA3 ticked, saved, unticked, saved: back to WPA2"
uci set wireless.default_radio_2g.encryption=sae
eq "$(enc 1)" "['sae']" "pure WPA3 stays as it is"
eq "$(printf "%s\n" "$out" | J "sorted(c[3] for c in d['changes'] if c[0]=='unset' and c[2]=='default_radio_2g' and c[3]!='travelwrt_off')")" "['disabled', 'travelwrt_first']" "first Wi-Fi: its end is part of the changes"
cp "$T/before" "$UCI_DB"


# split into My Wi-Fi (wifi, staged from LuCI) and More functions ➔ Router (system, at once)
sleep 2.5; : > "$T/pw"
# never a Wi-Fi of your own without an admin password (review of #248)
echo 'root::0:0:99999:7:::' > "$T/shadow"
eq "$(printf 'own key 99\n\n' | sh "$BIN" wifi Mine "" DE 1 | grep -c 'no admin password')" 1 "wifi: refused while the router has no admin password"
eq "$(printf '\n\n' | sh "$BIN" system Europe/Paris CET | grep -c 'no admin password')" 1 "system: no password yet and none given: refused"
has_tz=$(printf '\n' | TRAVELWRT_PLAN=1 sh "$BIN" system Europe/Paris CET); case $has_tz in *'"zonename","Europe/Paris"'*) ok "system: planned, the time zone alone needs no admin password" ;; *) fail "system: time zone alone ($has_tz)" ;; esac
# after a flash both in one step: the admin password at once, the Wi-Fi staged
cp "$UCI_DB" "$T/before"
out=$(echo '{"password":"first pass","key":"","ssid":"Split","ssid5":"","country":"FR","wpa3":1}' | sh "$RPC" call wifi)
eq "$(printf "%s\n" "$out" | J "d['ok']")" True "wifi from LuCI with the first admin password"
eq "$(head -n 1 "$T/pw")" "first pass" "wifi: the first admin password set at once"
cmp -s "$UCI_DB" "$T/before" && ok "wifi: not live before the apply" || fail "wifi: not live before the apply"
echo "$out" | grep -q '"default_radio_5g","ssid","Split"' && ok "wifi: in the answer" || fail "wifi: in the answer"
echo 'root:$5$x$y:0:0:99999:7:::' > "$T/shadow"; : > "$T/pw"
out=$(echo '{"password":"","key":"","ssid":"Split2","ssid5":"","country":"FR","wpa3":1}' | sh "$RPC" call wifi)
eq "$(printf "%s\n" "$out" | J "d['ok']")" True "wifi with an admin password set: no password needed"
eq "$(cat "$T/pw")" "" "wifi: an empty admin password keeps it"
eq "$(printf '\n\n' | sh "$BIN" wifi "" "" DE 0)" '{"error":"Wi-Fi name is empty"}' "wifi: an empty name refused"
out=$(echo '{"password":"","zonename":"Europe/Paris","timezone":"CET-1CEST,M3.5.0,M10.5.0/3"}' | sh "$RPC" call system)
echo "$out" | grep -q '"zonename","Europe/Paris"' && [ "$(get system.@system[0].zonename)" != Europe/Paris ] && ok "system: from LuCI the time zone is planned" || fail "system: time zone planned ($out)"
printf '\n' | sh "$BIN" system Europe/Paris CET-1CEST,M3.5.0,M10.5.0/3 >/dev/null
eq "$(get system.@system[0].zonename)" Europe/Paris "system: from the shell live"
eq "$(cat "$T/pw")" "" "system: an empty password keeps it"
echo '{"password":"rpc pass 3","zonename":"","timezone":""}' | sh "$RPC" call system >/dev/null
eq "$(head -n 1 "$T/pw")" "rpc pass 3" "system: a new admin password"
eq "$(get system.@system[0].zonename)" Europe/Paris "system: an empty time zone keeps it (review of #248)"
has_err() { echo "$1" | grep -q error && ok "$2" || fail "$2 ($1)"; }
has_err "$(printf 'short\n' | sh "$BIN" system Europe/Paris CET)" "system: a short password refused"
has_err "$(printf '\n' | sh "$BIN" system 'Europe/Paris;reboot' CET)" "system: an odd time zone refused"

exit $FAIL
