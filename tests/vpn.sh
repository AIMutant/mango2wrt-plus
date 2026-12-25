#!/bin/sh
# Tests for the VPN setup backend (#78): travelwrt-vpn and its rpcd wrapper. Keys and addresses are
# made up (documentation ranges), never real ones.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/travelwrt-vpn
RPC=$ROOT/rootfs/usr/libexec/rpcd/travelwrt-vpn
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
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log TRAVELWRT_NETWORK_INITD=$T/net TRAVELWRT_VPN_BIN=$BIN TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh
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
travelwrt.switch=switch
travelwrt.switch.action=wireguard
travelwrt.switch.interface=wg0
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

# ---- review fixes (#83) ----------------------------------------------------
reset_db
printf '#!/bin/sh\necho "killswitch $1" >> "$UCI_LOG"\n' > "$T/ks"; printf '#!/bin/sh\necho "ifup $1" >> "$UCI_LOG"\n' > "$T/ifup"; chmod +x "$T/ks" "$T/ifup"
export TRAVELWRT_KILLSWITCH=$T/ks TRAVELWRT_IFUP=$T/ifup TRAVELWRT_STATE_DIR=$T/state; mkdir -p "$T/state"
conf() { printf '[Interface]\nPrivateKey=%s\nAddress=%s\nDNS=%s\n[Peer]\nPublicKey=%s\nEndpoint=%s\nAllowedIPs=%s\n' "$K1" "$1" "$2" "$K2" "$3" "$4"; }
J1() { printf '%s' "$1" | J "$2"; }

# 1: never touch an interface that is not WireGuard
printf 'network.wan=interface\nnetwork.wan.proto=dhcp\n' >> "$UCI_DB"; uci set travelwrt.switch.interface=wan
out=$(sh "$BIN" remove); eq "$(J1 "$out" "d['ok']")" False "remove refuses a non-WireGuard interface"
eq "$(get network.wan.proto)" dhcp "remove: wan untouched"
out=$(conf 10.0.0.2/32 "" 192.0.2.1:51820 0.0.0.0/0 | sh "$BIN" import); eq "$(J1 "$out" "d['ok']")" False "import refuses a non-WireGuard interface"
eq "$(get network.wan.proto)" dhcp "import: wan untouched"
uci set travelwrt.switch.interface=wg0

# 2 and 4: kill switch re-applied; with the switch on the new tunnel is brought up
: > "$UCI_LOG"; echo off > "$T/state/position"
conf 10.0.0.2/32 "" 192.0.2.1:51820 0.0.0.0/0 | sh "$BIN" import >/dev/null
grep -q "killswitch apply" "$UCI_LOG" && ok "import: kill switch re-applied" || fail "import: kill switch re-applied"
grep -q "ifup" "$UCI_LOG" && fail "switch off: tunnel not brought up" || ok "switch off: tunnel not brought up"
: > "$UCI_LOG"; echo on > "$T/state/position"
conf 10.0.0.3/32 "" 192.0.2.1:51820 0.0.0.0/0 | sh "$BIN" import >/dev/null
grep -q "ifup wg0" "$UCI_LOG" && ok "switch on: new tunnel brought up" || fail "switch on: new tunnel brought up"
: > "$UCI_LOG"; sh "$BIN" remove >/dev/null
grep -q "killswitch apply" "$UCI_LOG" && ok "remove: kill switch re-applied (lifts the block)" || fail "remove: kill switch re-applied"
echo off > "$T/state/position"

# 3: a zone of its own is kept, never a second zone; remove clears every zone
reset_db
printf 'firewall.@zone[2]=zone\nfirewall.@zone[2].name=vpn\nfirewall.@zone[2].network=wg0\n' >> "$UCI_DB"
conf 10.0.0.2/32 "" 192.0.2.1:51820 0.0.0.0/0 | sh "$BIN" import >/dev/null
eq "$(get 'firewall.@zone[2].network')" wg0 "own zone kept"
eq "$(get 'firewall.@zone[1].network')" "wan wan6" "not added to wan as well"
sh "$BIN" remove >/dev/null
eq "$(get 'firewall.@zone[2].network')" "" "remove: out of its own zone"

# 5: a slash needs a prefix length
reset_db
for a in 10.66.0.2/ 0.0.0.0/ 10.0.0.1/33 10.0.0.1/a 10.0.0.1/8/8; do
	out=$(conf "$a" "" 192.0.2.1:51820 0.0.0.0/0 | sh "$BIN" check); eq "$(J1 "$out" "d['ok']")" False "rejects address $a"
done
out=$(conf 10.0.0.2/32 "" 192.0.2.1:51820 "0.0.0.0/" | sh "$BIN" check); eq "$(J1 "$out" "d['ok']")" False "rejects AllowedIPs 0.0.0.0/"

# 6: a bad DNS entry never drops the good ones
for bad in '[bad' 'a.*b' 'x\\y' '10.0.0.*'; do
	out=$(conf 10.0.0.2/32 "10.66.0.1, $bad, fd00::53" 192.0.2.1:51820 0.0.0.0/0 | sh "$BIN" check)
	eq "$(J1 "$out" "' '.join(d['dns'])")" "10.66.0.1 fd00::53" "DNS kept next to a bad entry ($bad)"
done

# small things: strict IPv6, coverage, brackets
for a in ':' ':::::' '1.2.3.4:' '::1::2' '12345::1' '1:2:3:4:5:6:7:8:9' 'fe80:::1' ':1:2'; do
	out=$(conf "$a" "" 192.0.2.1:51820 0.0.0.0/0 | sh "$BIN" check); eq "$(J1 "$out" "d['ok']")" False "rejects IPv6 '$a'"
done
for a in '::1' 'fd00:66::2/128' '2001:db8:0:0:0:0:0:1' '::ffff:192.0.2.1' '::/0'; do
	out=$(conf "10.0.0.2/32, $a" "" 192.0.2.1:51820 0.0.0.0/0 | sh "$BIN" check); eq "$(J1 "$out" "d['ok']")" True "accepts IPv6 '$a'"
done
out=$(conf 10.0.0.2/32 "" 192.0.2.1:51820 "0.0.0.0/1, 128.0.0.0/1, ::/1, 8000::/1" | sh "$BIN" check)
eq "$(J1 "$out" "d['all_traffic'], d['all_ipv4'], d['all_ipv6']")" "True True True" "halves /1 + /1 count as all traffic"
out=$(conf 10.0.0.2/32 "" 192.0.2.1:51820 "0.0.0.0/0" | sh "$BIN" check)
eq "$(J1 "$out" "d['all_traffic'], d['all_ipv4'], d['all_ipv6']")" "False True False" "IPv4 only: not all traffic"
J1 "$out" "d['warnings']" | grep -q "This VPN covers IPv4 only" && ok "warns that IPv6 bypasses the tunnel" || fail "warns that IPv6 bypasses the tunnel"
out=$(conf 10.0.0.2/32 "" "[2001:db8::1]:51820" "0.0.0.0/0, ::/0" | sh "$BIN" import)
eq "$(J1 "$out" "d['peers'][0]['endpoint']")" "[2001:db8::1]:51820" "preview: IPv6 endpoint in brackets"
eq "$(sh "$BIN" status | J "d['endpoints'][0]")" "[2001:db8::1]:51820" "status: IPv6 endpoint in brackets"
unset TRAVELWRT_KILLSWITCH TRAVELWRT_IFUP TRAVELWRT_STATE_DIR

# ---- internal domains (#116) -----------------------------------------------
reset_db
printf 'dhcp.@dnsmasq[0]=dnsmasq\ndhcp.@dnsmasq[0].rebind_protection=1\ndhcp.@dnsmasq[0].server=/old.example/192.0.2.9\n' >> "$UCI_DB"
printf '#!/bin/sh\necho "dnsmasq $1" >> "$UCI_LOG"\n' > "$T/dnsmasq"; chmod +x "$T/dnsmasq"; export TRAVELWRT_DNSMASQ_INITD=$T/dnsmasq
CD="[Interface]
PrivateKey=$K1
Address=10.66.0.2/32
DNS = 10.66.0.1, Corp.Example, home.arpa, -bad-
[Peer]
PublicKey=$K2
Endpoint=192.0.2.1:51820
AllowedIPs=0.0.0.0/0"
out=$(printf '%s' "$CD" | sh "$BIN" check)
eq "$(echo "$out" | J "d['dns'], d['domains']")" "['10.66.0.1'] ['corp.example', 'home.arpa']" "check: domains in the DNS line are internal domains, lower case"
echo "$out" | grep -q "The DNS entry -bad- was ignored" && ok "check: an invalid entry is ignored with a warning" || fail "check: invalid DNS entry warned"
: > "$UCI_LOG"; printf '%s' "$CD" | sh "$BIN" import >/dev/null
eq "$(get network.wg0.dns_search)" "corp.example home.arpa" "import: search domains of the interface"
eq "$(get 'dhcp.@dnsmasq[0].rebind_domain')" "corp.example home.arpa" "import: private answers allowed for these domains only"
eq "$(get 'dhcp.@dnsmasq[0].rebind_protection')" 1 "import: rebind protection stays on"
eq "$(get 'dhcp.@dnsmasq[0].server')" "/old.example/192.0.2.9" "import: no server entries in the configuration (travelwrt-dns sets them at run time, #136); other entries kept"
grep -q 'DNSSYNC" sync' "$BIN" && ok "import: travelwrt-dns follows at once" || fail "import: travelwrt-dns sync"
grep -q "commit dhcp" "$UCI_LOG" && grep -q "dnsmasq reload" "$UCI_LOG" && ok "import: dnsmasq reloaded" || fail "import: dnsmasq reloaded"
eq "$(sh "$BIN" status | J "d['domains']")" "['corp.example', 'home.arpa']" "status: internal domains"
# set by hand: the old ones go, the new ones come
out=$(sh "$BIN" domains intra.example)
eq "$(echo "$out" | J "d['domains']")" "['intra.example']" "domains: set by hand"
eq "$(get 'dhcp.@dnsmasq[0].rebind_domain')" "intra.example" "domains: old exceptions removed"
eq "$(get 'dhcp.@dnsmasq[0].server')" "/old.example/192.0.2.9" "domains: server entries untouched"
out=$(sh "$BIN" domains 'bad;rm'); eq "$(echo "$out" | J "d['ok']")" False "domains: shell characters refused"
eq "$(sh "$BIN" status | J "d['direct']")" False "status: internal domains without VPN not asked (default)"
out=$(TRAVELWRT_DNS_BIN=true sh "$BIN" direct 1); eq "$(echo "$out" | J "d['ok'], d['direct']")" "True True" "direct 1"
eq "$(get travelwrt.switch.vpn_domains_direct)" 1 "direct: saved in travelwrt.switch"
eq "$(sh "$BIN" status | J "d['direct']")" True "status: direct"
out=$(TRAVELWRT_DNS_BIN=true sh "$BIN" direct yes); eq "$(echo "$out" | J "d['ok']")" False "direct: only 0 or 1"
TRAVELWRT_DNS_BIN=true sh "$BIN" direct 0 >/dev/null; eq "$(get travelwrt.switch.vpn_domains_direct)" 0 "direct 0"
sh "$BIN" domains >/dev/null
eq "$(get network.wg0.dns_search)" "" "domains: none"
eq "$(get 'dhcp.@dnsmasq[0].rebind_domain')" "" "domains: none, no exceptions"
# a user's own rebind exception is left alone; remove takes back only ours
uci add_list 'dhcp.@dnsmasq[0].rebind_domain=own.example'
sh "$BIN" domains corp.example >/dev/null; sh "$BIN" remove >/dev/null
eq "$(get 'dhcp.@dnsmasq[0].rebind_domain')" "own.example" "remove: own exception kept, ours removed"
eq "$(get 'dhcp.@dnsmasq[0].server')" "/old.example/192.0.2.9" "remove: other server entries kept"
# an exception that was there before the tunnel's domain is not ours: it stays (#136)
uci add_list 'dhcp.@dnsmasq[0].rebind_domain=corp.example'
printf '%s' "$CD" | sh "$BIN" import >/dev/null
eq "$(get travelwrt.switch.vpn_domains)" "home.arpa" "import: only what was added is recorded"
sh "$BIN" domains >/dev/null
eq "$(get 'dhcp.@dnsmasq[0].rebind_domain')" "own.example corp.example" "domains changed: the exceptions that were there before stay"
printf '%s' "$CD" | sh "$BIN" import >/dev/null
out=$(echo '{"domains":"a.example $(touch /tmp/pwned-travelwrt) b.example;reboot"}' | sh "$RPC" call domains)
[ -e /tmp/pwned-travelwrt ] && fail "rpcd: no command runs from the domain list" || ok "rpcd: no command runs from the domain list"
eq "$(echo "$out" | J "d['ok']")" False "rpcd: a list with a non-domain entry is refused as a whole"
eq "$(get network.wg0.dns_search)" "corp.example home.arpa" "rpcd: refused list changes nothing"
out=$(echo '{"domains":"a.example *"}' | sh "$RPC" call domains); eq "$(echo "$out" | J "d['ok']")" False "rpcd: no globbing (* stays *, refused)"
out=$(echo '{"domains":"a.example b.example"}' | sh "$RPC" call domains); eq "$(echo "$out" | J "[c[4] for c in d['changes'] if c[1]=='network' and c[3]=='dns_search']")" "[['a.example', 'b.example']]" "rpcd: domains: the changes are listed, for the page's Save"
eq "$(get network.wg0.dns_search)" "corp.example home.arpa" "rpcd: and nothing changes before the apply"
unset TRAVELWRT_DNSMASQ_INITD

# ---- edit (#118): export with keys as (unchanged), import keeps them -------
reset_db
printf '%s' "$CONF" | sh "$BIN" import >/dev/null
out=$(sh "$BIN" export)
eq "$(printf '%s' "$out" | J "d['ok']")" True "export: ok"
TXT=$(printf '%s' "$out" | J "d['config']")
echo "$TXT" | grep -q "$K1\|$K3" && fail "export: no private or preshared key leaves the router" || ok "export: no private or preshared key leaves the router"
echo "$TXT" | grep -qx "PrivateKey = (unchanged)" && echo "$TXT" | grep -qx "PresharedKey = (unchanged)" && ok "export: keys shown as (unchanged)" || fail "export: keys as (unchanged) ($TXT)"
echo "$TXT" | grep -qx "PublicKey = $K2" && echo "$TXT" | grep -qx "Endpoint = vpn.example.net:51820" && echo "$TXT" | grep -qx "AllowedIPs = 0.0.0.0/0, ::/0" && ok "export: peer as written" || fail "export: peer ($TXT)"
echo "$TXT" | grep -qx "DNS = 10.66.0.1, vpn.example" && ok "export: DNS with the internal domain" || fail "export: DNS line ($TXT)"
cp "$UCI_DB" "$T/before.edit"
printf '%s\n' "$TXT" | sh "$BIN" import >/dev/null
for k in network.wg0.private_key network.wg0_peer1.preshared_key network.wg0.addresses network.wg0.mtu network.wg0_peer1.allowed_ips network.wg0_peer1.persistent_keepalive; do
	eq "$(get $k)" "$(UCI_DB=$T/before.edit uci -q get $k)" "unchanged re-import keeps $k"
done
# edit: another port, keys stay
printf '%s\n' "$TXT" | sed 's/:51820/:443/' | sh "$BIN" import >/dev/null
eq "$(get network.wg0_peer1.endpoint_port)" 443 "edit: port changed"
eq "$(get network.wg0.private_key)" "$K1" "edit: private key kept"
eq "$(get network.wg0_peer1.preshared_key)" "$K3" "edit: preshared key kept"
# a new key replaces the stored one
printf '%s\n' "$TXT" | sed "s|PrivateKey = (unchanged)|PrivateKey = $K2|" | sh "$BIN" import >/dev/null
eq "$(get network.wg0.private_key)" "$K2" "edit: a new private key replaces the old one"
# (unchanged) for a peer that has no stored preshared key: refused
out=$(printf '%s\n' "$TXT" | sed "s|PublicKey = $K2|PublicKey = $K1|" | sh "$BIN" check)
eq "$(printf '%s' "$out" | J "d['ok']")" False "edit: (unchanged) preshared key of an unknown peer refused"
# no VPN set up: (unchanged) private key refused
reset_db
out=$(printf '%s\n' "$TXT" | sh "$BIN" check); eq "$(printf '%s' "$out" | J "d['ok']")" False "no VPN: (unchanged) private key refused"
out=$(sh "$BIN" export); eq "$(printf '%s' "$out" | J "d['ok']")" False "no VPN: nothing to export"
# quotes and backslashes stay valid JSON
printf '%s' "$CONF" | sh "$BIN" import >/dev/null
uci set network.wg0_peer1.endpoint_host='a"b\c.example'
sh "$BIN" export | python3 -c "import json,sys; json.load(sys.stdin)" && ok "export: valid JSON with quotes and backslashes" || fail "export: valid JSON"

# rpcd wrapper: key via stdin, list
eq "$(sh "$RPC" list | J "sorted(d)")" "['check', 'direct', 'domains', 'export', 'import', 'remove', 'status']" "rpcd: methods"
reset_db
req=$(python3 -c "import json,sys; print(json.dumps({'config': sys.argv[1]}))" "$CONF")
out=$(printf '%s\n' "$req" | sh "$RPC" call import)
eq "$(echo "$out" | J "d['ok']")" True "rpcd: import via JSON"
eq "$(echo "$out" | J "[c[4] for c in d['changes'] if c[0]=='set' and c[2]=='wg0_peer1' and c[3]=='endpoint_host']")" "['vpn.example.net']" "rpcd: the tunnel is listed as changes"
eq "$(echo "$out" | J "[c[3] for c in d['changes'] if c[0]=='add' and c[2] in ('wg0','wg0_peer1')]")" "['interface', 'wireguard_wg0']" "rpcd: with its new sections"
eq "$(get network.wg0_peer1.endpoint_host)" "" "rpcd: and nothing is stored before the apply"
grep -q 'travelwrt-vpn' "$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-travelwrt.json" && ok "ACL grants travelwrt-vpn" || fail "ACL grants travelwrt-vpn"

exit $FAIL
