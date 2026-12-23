#!/bin/sh
# shellcheck disable=SC2216 # "set" is the command of mg1300-tunnel, which reads stdin
# Tests for mg1300-tunnel and the OpenVPN import, with stand-ins for uci and ifstatus
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { printf '%s' "$1" | grep -qF -- "$2" && ok "$3" || fail "$3"; }
mkdir -p "$T/bin" "$T/conf"; printf 'firewall.@zone[0].name=wan\n' > "$T/uci"
cat > "$T/bin/uci" <<'X'
#!/bin/sh
[ "$1" = -q ] && shift
case $1 in
	get) v=$(grep -F "$2=" "$UCI" | tail -n 1); [ -n "$v" ] || exit 1; v=${v#"$2="}; [ -n "$v" ] || exit 1; echo "$v" ;;
	set|add_list) echo "$2" >> "$UCI" ;;
	delete) echo "$2=" >> "$UCI" ;;
esac
X
printf '#!/bin/sh\n:\n' > "$T/bin/ifstatus"; printf '#!/bin/sh\n:\n' > "$T/bin/ifdown"; printf '#!/bin/sh\n:\n' > "$T/bin/jsonfilter"
chmod +x "$T"/bin/*
run() {
	PATH=$T/bin:$PATH UCI=$T/uci MG1300_TUNNEL_LIB=$ROOT/rootfs/usr/lib/mg1300-tunnel MG1300_OVPN_DIR=$T/conf \
		MG1300_TUNNEL_RELOAD=: MG1300_SWITCH_BIN=$T/none sh "$ROOT/rootfs/usr/sbin/mg1300-tunnel" "$@"
}
ovpn() { printf 'client\nremote vpn.example.net 1194 udp\n%s\n' "$1" > "$T/in.ovpn"; echo "file=$T/in.ovpn" | run set openvpn >/dev/null 2>&1; }

has "$(run types | tr '\n' ' ')" "openconnect openvpn" "installed types"
for bad in "up /bin/sh" "  --plugin x.so" '"up" /bin/sh' "script-security 2" "config /etc/shadow" "management 0.0.0.0 1" "<connection>
up /x
</connection>"; do
	ovpn "$bad" && fail "refused: $bad" || ok "refused: $(echo "$bad" | head -n 1)"
done
[ ! -e "$T/conf/openvpn.conf" ] && ok "and nothing was stored" || fail "and nothing was stored"
for bad in "setenv opt up /bin/sh" "setenv opt plugin x.so" "dns-updown /x" "tls-crypt-v2-verify /x" "ignore-unknown-option <a>x" "<x>a
up /bin/sh"; do
	ovpn "$bad" && fail "refused: $bad" || ok "refused: $(echo "$bad" | head -n 1)"
done
printf '\357\273\277up /bin/sh\nremote vpn.example.net 1194\n' > "$T/in.ovpn"; echo "file=$T/in.ovpn" | run set openvpn >/dev/null 2>&1 && fail "a byte order mark hides nothing" || ok "a byte order mark hides nothing"
ovpn "<ca>
up is only text in a certificate block
</ca>" && ok "a normal client file is taken" || fail "a normal client file is taken"
has "$(cat "$T/uci")" "network.ovpn0.proto=mg1300ovpn" "it is a network interface"
has "$(cat "$T/uci")" "firewall.@zone[0].network=ovpn0" "in the zone wan"
has "$(cat "$T/uci")" "network.ovpn0.server=vpn.example.net" "the server's name is known for DNS"
ovpn "remote backup.example.net 443" ; has "$(cat "$T/uci")" "network.ovpn0.server=vpn.example.net backup.example.net" "and every further one"

printf 'server=vpn.example.net\nusername=me\npassword=secret\nproto=evil\n' | run set openconnect >/dev/null
has "$(cat "$T/uci")" "network.oc0.username=me" "OpenConnect is set up"
grep -q '^network.oc0.proto=evil' "$T/uci" && fail "only the named keys are read" || ok "only the named keys are read"
echo "server=-x;reboot" | run set openconnect >/dev/null 2>&1 && fail "a bad server name is refused" || ok "a bad server name is refused"
has "$(run status json)" '"type":"openconnect","kind":"tunnel","interface":"oc0","configured":true' "status as JSON"
case $(run status json) in *secret*) fail "no password in the status" ;; *) ok "no password in the status" ;; esac
run select openconnect
has "$(cat "$T/uci")" "mg1300.switch.interface=oc0" "selected for the switch"
run remove openconnect
has "$(cat "$T/uci")" "mg1300.switch.interface=wg0" "removing the selected tunnel goes back to wg0"
printf '#!/bin/sh\n:\n' > "$T/bin/zt-initd"; chmod +x "$T/bin/zt-initd"
printf '#!/bin/sh\necho "200 listnetworks 0123456789abcdef n 02:00:00:00:00:01 OK PRIVATE zt0 192.0.2.7/24"\n' > "$T/bin/zerotier-cli"; chmod +x "$T/bin/zerotier-cli"
export MG1300_ZT_INITD=$T/bin/zt-initd
echo "network=xyz" | run set zerotier >/dev/null 2>&1 && fail "a bad network ID is refused" || ok "a bad network ID is refused"
echo "network=0123456789abcdef" | run set zerotier >/dev/null
has "$(cat "$T/uci")" "zerotier.mg1300.allow_default=0" "ZeroTier never takes the default route"
has "$(cat "$T/uci")" "firewall.mg1300_zt.input=REJECT" "the network does not reach the router"
has "$(run status json)" '"type":"zerotier","kind":"network","interface":"zt+","configured":true,"up":true,"server":"0123456789abcdef","username":"192.0.2.7/24"' "joined, with the address"
run select zerotier >/dev/null 2>&1 && fail "not a tunnel for the switch" || ok "not a tunnel for the switch"
exit $FAIL
