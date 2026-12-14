#!/bin/sh
# Tests for the VPN setup backend (#78): mg1300-vpn and its rpcd wrapper. Keys and addresses are
# made up (documentation ranges), never real ones.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/mg1300-vpn
RPC=$ROOT/rootfs/usr/libexec/rpcd/mg1300-vpn
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
printf '#!/bin/sh\necho "network $1" >> "$UCI_LOG"\n' > "$T/net"
chmod +x "$T/bin/"* "$T/net"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log MG1300_NETWORK_INITD=$T/net MG1300_VPN_BIN=$BIN
get() { uci -q get "$1"; }
J() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

K1=aGVsbG8tdGhpcy1pcy1hLWZha2Uta2V5LTMyYnl0ZXM=
K2=c2Vjb25kLWZha2Uta2V5LWZvci10aGUtdGVzdHMtMTI=
K3=dGhpcmQtZmFrZS1rZXktZm9yLXRoZS10ZXN0cy0xMjM=

reset_db() {
	cat > "$UCI_DB" <<'DB'
network.lan=interface
network.lan.proto=static
firewall.@zone[0]=zone
firewall.@zone[0].name=lan
firewall.@zone[0].network=lan
firewall.@zone[1]=zone
firewall.@zone[1].name=wan
firewall.@zone[1].network=wan
firewall.@zone[1].network=wan6
mg1300.switch=switch
mg1300.switch.action=wireguard
mg1300.switch.interface=wg0
DB
	: > "$UCI_LOG"
}

CONF="# provider config, made up
[Interface]
PrivateKey = $K1
Address = 10.66.0.2/32, fd00:66::2/128
DNS = 10.66.0.1, vpn.example
MTU = 1420
PostUp = iptables -A FORWARD -j ACCEPT

[Peer]
PublicKey = $K2
PresharedKey = $K3
Endpoint = vpn.example.net:51820
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
"

reset_db
eq "$(sh "$BIN" status | J "d['configured']")" False "status: not set up on a fresh router"

# check changes nothing
out=$(printf '%s' "$CONF" | sh "$BIN" check)
eq "$(echo "$out" | J "d['ok']")" True "check: valid configuration"
eq "$(echo "$out" | J "d['peers'][0]['endpoint']")" vpn.example.net:51820 "check: endpoint"
eq "$(echo "$out" | J "d['all_traffic']")" True "check: all traffic through the tunnel"
eq "$(echo "$out" | J "' '.join(d['addresses'])")" "10.66.0.2/32 fd00:66::2/128" "check: addresses"
eq "$(echo "$out" | J "d['dns']")" "['10.66.0.1']" "check: DNS keeps IP addresses only"
echo "$out" | grep -q "PostUp\|postup" && ok "check: warns about PostUp" || fail "check: warns about PostUp"
echo "$out" | grep -q "$K1\|$K3" && fail "check: no keys in the output" || ok "check: no keys in the output"
eq "$(get network.wg0.proto)" "" "check: nothing written"

# import
out=$(printf '%s' "$CONF" | sh "$BIN" import)
eq "$(echo "$out" | J "d['ok']")" True "import: ok"
echo "$out" | grep -q "$K1\|$K3" && fail "import: no keys in the output" || ok "import: no keys in the output"
eq "$(get network.wg0.proto)" wireguard "import: interface wg0"
eq "$(get network.wg0.auto)" 0 "import: auto=0 (the slide switch starts it)"
eq "$(get network.wg0.metric)" 1 "import: metric 1"
eq "$(get network.wg0.private_key)" "$K1" "import: private key"
eq "$(get network.wg0.addresses)" "10.66.0.2/32 fd00:66::2/128" "import: addresses"
eq "$(get network.wg0.mtu)" 1420 "import: MTU"
eq "$(get network.wg0_peer1)" wireguard_wg0 "import: peer section"
eq "$(get network.wg0_peer1.public_key)" "$K2" "import: peer public key"
eq "$(get network.wg0_peer1.preshared_key)" "$K3" "import: preshared key"
eq "$(get network.wg0_peer1.endpoint_host)" vpn.example.net "import: endpoint host"
eq "$(get network.wg0_peer1.endpoint_port)" 51820 "import: endpoint port"
eq "$(get network.wg0_peer1.allowed_ips)" "0.0.0.0/0 ::/0" "import: allowed IPs"
eq "$(get network.wg0_peer1.route_allowed_ips)" 1 "import: routes for allowed IPs"
eq "$(get network.wg0_peer1.persistent_keepalive)" 25 "import: keepalive"
eq "$(get 'firewall.@zone[1].network')" "wan wan6 wg0" "import: wg0 in the wan zone"
grep -q "network reload" "$UCI_LOG" && ok "import: network reloaded" || fail "import: network reloaded"
grep -q "iptables" "$UCI_DB" && fail "import: PostUp not stored" || ok "import: PostUp not stored"
eq "$(sh "$BIN" status | J "d['configured'], d['endpoints']")" "True ['vpn.example.net:51820']" "status: set up, endpoint"

# a second import replaces the tunnel: old peer gone, zone entry once
CONF2="[Interface]
PrivateKey=$K3
Address=10.77.0.5
[Peer]
PublicKey=$K1
Endpoint=[2001:db8::1]:443
AllowedIPs=10.77.0.0/16
"
out=$(printf '%s' "$CONF2" | sh "$BIN" import)
eq "$(echo "$out" | J "d['ok']")" True "re-import: ok"
eq "$(get network.wg0.addresses)" "10.77.0.5/32" "re-import: address gets /32, old ones gone"
eq "$(get network.wg0.dns)" "" "re-import: old DNS gone"
eq "$(get network.wg0.mtu)" "" "re-import: old MTU gone"
eq "$(get network.wg0_peer1.endpoint_host)" 2001:db8::1 "re-import: IPv6 endpoint host"
eq "$(get network.wg0_peer1.endpoint_port)" 443 "re-import: IPv6 endpoint port"
eq "$(get network.wg0_peer1.preshared_key)" "" "re-import: old preshared key gone"
eq "$(get 'firewall.@zone[1].network')" "wan wan6 wg0" "re-import: wg0 once in the wan zone"
eq "$(echo "$out" | J "d['all_traffic']")" False "re-import: split tunnel recognised"

# two peers, Windows line ends
CONF3=$(printf '[Interface]\r\nPrivateKey = %s\r\nAddress = 10.1.0.2/24\r\n[Peer]\r\nPublicKey = %s\r\nEndpoint = 192.0.2.1:51820\r\nAllowedIPs = 10.1.0.0/24\r\n[Peer]\r\nPublicKey = %s\r\nEndpoint = 192.0.2.2:51820\r\nAllowedIPs = 0.0.0.0/0\r\n' "$K1" "$K2" "$K3")
out=$(printf '%s' "$CONF3" | sh "$BIN" import)
eq "$(echo "$out" | J "len(d['peers'])")" 2 "two peers, CRLF line ends"
eq "$(get network.wg0_peer2.endpoint_host)" 192.0.2.2 "second peer written"

# errors: nothing changes
reset_db
bad() { out=$(printf '%s' "$1" | sh "$BIN" import); eq "$(echo "$out" | J "d['ok']")" False "rejects: $2"; eq "$(get network.wg0.proto)" "" "rejects: $2 (nothing written)"; }
bad "" "empty input"
bad "[Interface]
Address=10.0.0.2/32
[Peer]
PublicKey=$K2
Endpoint=192.0.2.1:51820
AllowedIPs=0.0.0.0/0" "no private key"
bad "[Interface]
PrivateKey=not-a-key
Address=10.0.0.2/32
[Peer]
PublicKey=$K2
Endpoint=192.0.2.1:51820
AllowedIPs=0.0.0.0/0" "bad private key"
bad "[Interface]
PrivateKey=$K1
[Peer]
PublicKey=$K2
Endpoint=192.0.2.1:51820
AllowedIPs=0.0.0.0/0" "no address"
bad "[Interface]
PrivateKey=$K1
Address=10.0.0.2/32" "no peer"
bad "[Interface]
PrivateKey=$K1
Address=10.0.0.2/32
[Peer]
PublicKey=$K2
AllowedIPs=0.0.0.0/0" "no endpoint"
bad "[Interface]
PrivateKey=$K1
Address=10.0.0.2/32
[Peer]
PublicKey=$K2
Endpoint=192.0.2.1
AllowedIPs=0.0.0.0/0" "endpoint without port"
bad "[Interface]
PrivateKey=$K1
Address=10.0.0.2/32
[Peer]
PublicKey=$K2
Endpoint=2001:db8::1:51820
AllowedIPs=0.0.0.0/0" "IPv6 endpoint without brackets"
bad "[Interface]
PrivateKey=$K1
Address=10.0.0.2/32
[Peer]
PublicKey=$K2
Endpoint=host;rm -rf /:51820
AllowedIPs=0.0.0.0/0" "shell characters in the endpoint"
bad "[Interface]
PrivateKey=$K1
Address=10.0.0.300/32
[Peer]
PublicKey=$K2
Endpoint=192.0.2.1:51820
AllowedIPs=0.0.0.0/0" "invalid address"
bad "[Interface]
PrivateKey=$K1
Address=10.0.0.2/32
[Peer]
PublicKey=$K2
Endpoint=192.0.2.1:70000
AllowedIPs=0.0.0.0/0" "port out of range"
bad "[Interface]
PrivateKey=$K1
Address=10.0.0.2/32
[Peer]
PublicKey=\$(reboot)
Endpoint=192.0.2.1:51820
AllowedIPs=0.0.0.0/0" "command in a key"

# remove
printf '%s' "$CONF" | sh "$BIN" import >/dev/null
out=$(sh "$BIN" remove)
eq "$(echo "$out" | J "d['ok']")" True "remove: ok"
eq "$(get network.wg0.proto)" "" "remove: interface gone"
eq "$(get network.wg0_peer1.public_key)" "" "remove: peer gone"
eq "$(get 'firewall.@zone[1].network')" "wan wan6" "remove: out of the wan zone"

# rpcd wrapper: key via stdin, list
eq "$(sh "$RPC" list | J "sorted(d)")" "['check', 'import', 'remove', 'status']" "rpcd: methods"
reset_db
req=$(python3 -c "import json,sys; print(json.dumps({'config': sys.argv[1]}))" "$CONF")
out=$(printf '%s\n' "$req" | sh "$RPC" call import)
eq "$(echo "$out" | J "d['ok']")" True "rpcd: import via JSON"
eq "$(get network.wg0_peer1.endpoint_host)" vpn.example.net "rpcd: written"
grep -q 'mg1300-vpn' "$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-mg1300.json" && ok "ACL grants mg1300-vpn" || fail "ACL grants mg1300-vpn"

exit $FAIL
