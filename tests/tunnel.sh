#!/bin/sh
# shellcheck disable=SC2216 # "set" is the command of travelwrt-tunnel, which reads stdin
# Tests for travelwrt-tunnel and the OpenVPN import, with stand-ins for uci and ifstatus
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { printf '%s' "$1" | grep -qF -- "$2" && ok "$3" || fail "$3"; }
mkdir -p "$T/bin" "$T/conf"; printf 'firewall.@zone[0].name=wan\n#commit network\n' > "$T/uci"
cat > "$T/bin/uci" <<'X'
#!/bin/sh
[ "$1" = -q ] && shift
case $1 in
	get) v=$(awk -v k="$2=" 'index($0, k) == 1 { v = substr($0, length(k) + 1) } END { print v }' "$UCI"); [ -n "$v" ] || exit 1; echo "$v" ;;
	set|add_list) echo "$2" >> "$UCI" ;;
	delete) awk -v k="$2" 'index($0, k "=") != 1 && index($0, k ".") != 1' "$UCI" > "$UCI.new"; mv "$UCI.new" "$UCI" ;;
	commit) echo "#commit $2" >> "$UCI" ;;
	revert) awk -v p="$2." -v c="#commit $2" '{ l[NR] = $0 } $0 == c { last = NR } END { for (i = 1; i <= NR; i++) if (i <= last || index(l[i], p) != 1) print l[i] }' "$UCI" > "$UCI.new"; mv "$UCI.new" "$UCI" ;;
	show) awk -F= -v p="$2." 'index($1, p) == 1 { v[$1] = substr($0, length($1) + 2); if (!($1 in o)) { o[$1] = ++n; k[n] = $1 } }
		END { for (i = 1; i <= n; i++) { split(k[i], d, "."); q = (3 in d) ? "\047" : ""; if (v[k[i]] != "") print k[i] "=" q v[k[i]] q; delete d } }' "$UCI" ;;
esac
X
printf '#!/bin/sh\n:\n' > "$T/bin/ifstatus"; printf '#!/bin/sh\n:\n' > "$T/bin/ifdown"; printf '#!/bin/sh\n:\n' > "$T/bin/jsonfilter"
chmod +x "$T"/bin/*
run() {
	PATH=$T/bin:$PATH UCI=$T/uci TRAVELWRT_TUNNEL_LIB=$ROOT/rootfs/usr/lib/travelwrt-tunnel TRAVELWRT_OVPN_DIR=$T/conf \
		TRAVELWRT_TUNNEL_RELOAD=: TRAVELWRT_SWITCH_BIN=$T/none sh "$ROOT/rootfs/usr/sbin/travelwrt-tunnel" "$@"
}
ovpn() { printf 'client\nremote vpn.example.net 1194 udp\n%s\n' "$1" > "$T/in.ovpn"; echo "file=$T/in.ovpn" | run set openvpn >/dev/null 2>&1; }

has "$(run types | tr '\n' ' ')" "openconnect openvpn" "installed types"
for bad in "up /bin/sh" "  --plugin x.so" '"up" /bin/sh' "script-security 2" "config /etc/shadow" "management 0.0.0.0 1" "<connection>
up /x
</connection>"; do
	ovpn "$bad" && fail "refused: $bad" || ok "refused: $(echo "$bad" | head -n 1)"
done
[ ! -e "$T/conf/openvpn-ovpn0.conf" ] && ok "and nothing was stored" || fail "and nothing was stored"
for bad in "setenv opt up /bin/sh" "setenv opt plugin x.so" "dns-updown /x" "tls-crypt-v2-verify /x" "ignore-unknown-option <a>x" "<x>a
up /bin/sh"; do
	ovpn "$bad" && fail "refused: $bad" || ok "refused: $(echo "$bad" | head -n 1)"
done
printf '\357\273\277up /bin/sh\nremote vpn.example.net 1194\n' > "$T/in.ovpn"; echo "file=$T/in.ovpn" | run set openvpn >/dev/null 2>&1 && fail "a byte order mark hides nothing" || ok "a byte order mark hides nothing"
ovpn "<ca>
up is only text in a certificate block
</ca>" && ok "a normal client file is taken" || fail "a normal client file is taken"
has "$(cat "$T/uci")" "network.ovpn0.proto=travelwrtovpn" "it is a network interface"
has "$(cat "$T/uci")" "firewall.@zone[0].network=ovpn0" "in the zone wan"
has "$(cat "$T/uci")" "network.ovpn0.server=vpn.example.net" "the server's name is known for DNS"
# the file of a profile, as netifd gets it
file_of() { run_uci get "network.$1.config"; }
run_uci() { UCI=$T/uci "$T/bin/uci" "$@"; }
case $(file_of ovpn0) in "$T/conf/openvpn-ovpn0-"*.conf) ok "netifd gets the stored file" ;; *) fail "netifd gets the stored file ($(file_of ovpn0))" ;; esac
printf 'remote vpn.example.net 1194\nremote backup.example.net 443\n' > "$T/in.ovpn"; echo "file=$T/in.ovpn" | run set openvpn ovpn0 >/dev/null; has "$(cat "$T/uci")" "network.ovpn0.server=vpn.example.net backup.example.net" "and every further one"

has "$(cat "$T/uci")" "travelwrt.switch.interface=ovpn0" "the first profile is the active tunnel"
ovpn ""
has "$(cat "$T/uci")" "network.ovpn1.proto=travelwrtovpn" "a second profile of the type gets the next interface"
[ -f "$(file_of ovpn0)" ] && [ -f "$(file_of ovpn1)" ] && ok "each with its own file" || fail "each with its own file"
first=$(file_of ovpn1)
printf 'client\nremote new.example.net 1194\n' > "$T/in.ovpn"; echo "file=$T/in.ovpn" | run set openvpn ovpn1 >/dev/null
has "$(cat "$(file_of ovpn1)")" "new.example.net" "a profile is changed in place"
[ -f "$first" ] && ok "the file in use before stays for one change (Revert, rollback)" || fail "the file before stays"
printf 'client\nremote third.example.net 1194\n' > "$T/in.ovpn"; echo "file=$T/in.ovpn" | run set openvpn ovpn1 >/dev/null
[ ! -e "$first" ] && ok "and goes with the next one" || fail "the file before goes"
[ "$(run list | grep -c '^ovpn')" = 2 ] && ok "and no third one appears" || fail "and no third one appears"

id=$(printf 'name=Office\nserver=vpn.example.net\nusername=me\npassword=secret\nproto=evil\n' | run set openconnect)
[ "$id" = oc0 ] && ok "set prints the new profile" || fail "set prints the new profile ($id)"
has "$(cat "$T/uci")" "network.oc0.username=me" "OpenConnect is set up"
grep -q '^network.oc0.proto=evil' "$T/uci" && fail "only the named keys are read" || ok "only the named keys are read"
echo "server=-x;reboot" | run set openconnect >/dev/null 2>&1 && fail "a bad server name is refused" || ok "a bad server name is refused"
has "$(run list json)" '"id":"oc0","type":"openconnect","name":"Office","pending":false,"start":true,"configured":true' "the list as JSON"
case $(run list json) in *secret*) fail "no password in the list" ;; *) ok "no password in the list" ;; esac
run start oc0 0; has "$(run list json)" '"name":"Office","pending":false,"start":false' "not shown on the start page"
run name oc0 'Work "A"'; has "$(run list json)" '"name":"Work A"' "a name cannot break the JSON"
run list json | python3 -c 'import json,sys; json.load(sys.stdin)' && ok "the list parses" || fail "the list parses"

grep -q "^travelwrt.switch.interface=oc0" "$T/uci" && fail "a further profile does not take over" || ok "a further profile does not take over"
run select oc0
has "$(cat "$T/uci")" "travelwrt.switch.interface=oc0" "selected as the active tunnel"
run switch ovpn0; has "$(cat "$T/uci")" "travelwrt.switch.profile=ovpn0" "the profile of the slide switch"
run remove oc0
has "$(cat "$T/uci")" "travelwrt.switch.interface=wg0" "removing the active tunnel goes back to wg0"
[ "$(run new wireguard)" = wg0 ] && ok "the next WireGuard profile" || fail "the next WireGuard profile"
printf 'network.wg0.proto=wireguard\nnetwork.wg0=interface\n' >> "$T/uci"
[ "$(run new wireguard)" = wg1 ] && ok "and the one after it" || fail "and the one after it"
has "$(run list json)" '"id":"wg0","type":"wireguard"' "WireGuard profiles are listed"
run purge openvpn
[ "$(run list | grep -c '^ovpn')" = 0 ] && ! ls "$T/conf"/openvpn-* >/dev/null 2>&1 && ok "purge: every profile of a type and its file" || fail "purge"
grep -q '^travelwrt.switch.profile=' "$T/uci" && fail "the slide switch forgets a removed profile" || ok "the slide switch forgets a removed profile"

printf '#!/bin/sh\n:\n' > "$T/bin/zt-initd"; chmod +x "$T/bin/zt-initd"
printf '#!/bin/sh\necho "200 listnetworks 0123456789abcdef n 02:00:00:00:00:01 OK PRIVATE zt0 192.0.2.7/24"\n' > "$T/bin/zerotier-cli"; chmod +x "$T/bin/zerotier-cli"
export TRAVELWRT_ZT_INITD=$T/bin/zt-initd
echo "network=xyz" | run set zerotier >/dev/null 2>&1 && fail "a bad network ID is refused" || ok "a bad network ID is refused"
echo "network=0123456789abcdef" | run set zerotier >/dev/null
has "$(cat "$T/uci")" "zerotier.zt_0123456789abcdef.allow_default=0" "ZeroTier never takes the default route"
has "$(cat "$T/uci")" "firewall.travelwrt_zt.input=REJECT" "the network does not reach the router"
has "$(run list json)" '"id":"zt-0123456789abcdef","type":"zerotier","name":"0123456789abcdef","pending":false,"start":true,"configured":true,"on":true,"up":true' "joined"
has "$(run list json)" '"address":"192.0.2.7/24"' "with the address"
echo "network=fedcba9876543210" | run set zerotier >/dev/null
run off zt-0123456789abcdef
grep -q '^zerotier.zt_fedcba9876543210.id=' "$T/uci" && ! grep -q '^zerotier.zt_0123456789abcdef' "$T/uci" && ok "one network off, the other stays" || fail "one network off"
has "$(run list json)" '"id":"zt-0123456789abcdef","type":"zerotier","name":"0123456789abcdef","pending":false,"start":true,"configured":true,"on":false' "the profile stays"
run select zt-fedcba9876543210 >/dev/null 2>&1 && fail "not a tunnel for the switch" || ok "not a tunnel for the switch"

# Tor: several sets of countries, one tor process
cat > "$T/bin/tor-cmd" <<'X'
#!/bin/sh
[ "$1" = check-countries ] && { case "$2$3" in *xx1*) exit 2 ;; esac; exit 0; }
echo "$*" >> "$TOR_LOG"
X
chmod +x "$T/bin/tor-cmd"; export TRAVELWRT_TOR_BIN=$T/bin/tor-cmd TOR_LOG=$T/tor.log
echo "travelwrt.tor.exit_only=ch" >> "$T/uci"
id=$(printf 'name=Germany\nexit_only=de\n' | run set tor)
[ "$id" = tor1 ] && ok "a second Tor profile" || fail "a second Tor profile ($id)"
has "$(cat "$T/uci")" "travelwrt.tor0.exit_only=ch" "the first keeps what was set before"
echo "exit_only=xx1" | run set tor tor1 >/dev/null 2>&1 && fail "bad country codes are refused" || ok "bad country codes are refused"
run on tor1; has "$(cat "$T/tor.log")" "countries de " "turning it on hands its countries to Tor"
has "$(cat "$T/uci")" "travelwrt.tor.profile=tor1" "and remembers the profile"
run remove tor0 >/dev/null 2>&1 && fail "The first Tor profile cannot be deleted." || ok "The first Tor profile cannot be deleted."
exit $FAIL
