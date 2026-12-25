#!/bin/sh
# travelwrt-path (Network map): what the router knows, the trace route and the public address.
# Invented names and documentation addresses only.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
P=$ROOT/rootfs/usr/sbin/travelwrt-path
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }
J() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

mkdir -p "$T/bin" "$T/if" "$T/state"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
printf '#!/bin/sh\ncat "$IFDIR/$1" 2>/dev/null\n' > "$T/bin/ifstatus"
printf '#!/bin/sh\n[ "$1" = best ] && [ -f "$IFDIR/best" ] && cat "$IFDIR/best"\n' > "$T/bin/failover"
printf '#!/bin/sh\necho "{\\"state\\":\\"blocking\\"}"\n' > "$T/bin/killswitch"
printf '#!/bin/sh\necho "{\\"devices\\":[\\"02:00:00:00:00:0a\\"],\\"domains\\":[],\\"active\\":true,\\"uplink_net\\":\\"vpn\\",\\"uplink_nets\\":[\\"10.20.30.0/24\\"],\\"uplink_vpn\\":true}"\n' > "$T/bin/split"
printf '#!/bin/sh\nprintf "Connected to 02:00:00:00:00:01 (on sta0)\\n\\tSSID: Hotel Guest\\n\\tsignal: -61 dBm\\n"\n' > "$T/bin/iw"
printf '#!/bin/sh\nprintf "PUB\\t%%s\\n" $(($(date +%%s) - 20))\n' > "$T/bin/wg"
cat > "$T/bin/traceroute" <<'SH'
#!/bin/sh
echo "$*" > "$IFDIR/traceargs"
case " $* " in
	*" -i wg0 "*) printf 'traceroute to one.example (198.51.100.9), 12 hops max, 46 byte packets\n 1  10.66.0.1  31.2 ms\n 2  *\n 3  198.51.100.9  41.0 ms\n' ;;
	*) printf 'traceroute to 198.51.100.9 (198.51.100.9), 12 hops max, 46 byte packets\n 1  10.20.30.1  3.3 ms\n 2  198.51.100.9  12.9 ms\n' ;;
esac
SH
cat > "$T/bin/curl" <<'SH'
#!/bin/sh
echo "$*" > "$IFDIR/curlargs"
case " $* " in *" --interface wg0 "*) echo 198.51.100.7 ;; *) echo 203.0.113.80 ;; esac
SH
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log IFDIR=$T/if
export TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh TRAVELWRT_STATE_DIR=$T/state TRAVELWRT_FAILOVER_BIN=$T/bin/failover
export TRAVELWRT_KILLSWITCH=$T/bin/killswitch TRAVELWRT_SPLIT_BIN=$T/bin/split
cat > "$UCI_DB" <<'DB'
travelwrt.switch=switch
travelwrt.switch.interface=wg0
travelwrt.switch.vpn_domains=corp.example
network.lan=interface
network.lan.device=br-lan
network.lan.ipaddr=192.168.8.1/24
network.guest=interface
network.guest.device=br-guest
network.guest.ipaddr=192.168.9.1/24
network.wg0=interface
network.wg0.proto=wireguard
network.wg0.addresses=10.66.0.2/32
network.wg0.dns=10.66.0.1
network.wg0.private_key=SECRET-KEY
network.peer=wireguard_wg0
network.peer.endpoint_host=vpn.example.net
network.peer.public_key=PEER-KEY
DB
echo '{"up":true,"l3_device":"sta0","ipv4-address":[{"address":"10.20.30.45","mask":24}],"route":[{"target":"0.0.0.0","nexthop":"10.20.30.1"}],"dns-server":["10.20.30.1"]}' > "$T/if/trm_wwan"
echo '{"up":false}' > "$T/if/wan"
echo '{"up":true,"l3_device":"wg0"}' > "$T/if/wg0"
echo 'trm_wwan sta0 10.20.30.1' > "$T/if/best"
echo on > "$T/state/position"

S=$(sh "$P" status)
echo "$S" | J "d" >/dev/null 2>&1 && ok "status is JSON" || fail "status is JSON: $S"
eq "$(echo "$S" | J "[n['net'] for n in d['own']]")" "['192.168.8.1/24', '192.168.9.1/24']" "own networks"
eq "$(echo "$S" | J "(d['uplink']['kind'], d['uplink']['address'], d['uplink']['gateway'], d['uplink']['dns'])")" "('wifi', '10.20.30.45/24', '10.20.30.1', ['10.20.30.1'])" "the uplink in use: kind, address, gateway, DNS"
eq "$(echo "$S" | J "(d['uplink']['ssid'], d['uplink']['signal'])")" "('Hotel Guest', -61)" "Wi-Fi uplink: network name and signal"
eq "$(echo "$S" | J "d['others']")" "[{'interface': 'wan', 'kind': 'cable', 'up': False}]" "the other uplinks"
eq "$(echo "$S" | J "(d['vpn']['up'], d['vpn']['wanted'], d['vpn']['address'], d['vpn']['endpoint'], d['vpn']['dns'], d['vpn']['domains'])")" "(True, True, '10.66.0.2/32', 'vpn.example.net', ['10.66.0.1'], ['corp.example'])" "VPN: state, address, server, DNS, domains"
eq "$(echo "$S" | J "18 <= d['vpn']['handshake_age'] <= 25")" True "VPN: age of the last handshake"
eq "$(echo "$S" | J "(d['killswitch'], d['split']['uplink_nets'], d['ipcheck'])")" "('blocking', ['10.20.30.0/24'], 'api.ipify.org')" "kill switch, the uplink's network, the service asked"
case $S in *SECRET*|*PEER-KEY*) fail "no key in the status" ;; *) ok "no key in the status" ;; esac

R=$(sh "$P" trace one.example vpn)
eq "$(echo "$R" | J "(d['address'], d['way'], [(h['hop'], h['ip'], h['ms']) for h in d['hops']])")" "('198.51.100.9', 'vpn', [(1, '10.66.0.1', 31.2), (2, None, None), (3, '198.51.100.9', 41.0)])" "trace through the VPN: hops, no answer, target"
case " $(cat "$T/if/traceargs") " in *" -n -m 12 -q 1 -w 1 -i wg0 one.example "*) ok "trace: numeric, 12 hops, 1 s, bound to the tunnel" ;; *) fail "trace args: $(cat "$T/if/traceargs")" ;; esac
sh "$P" trace 198.51.100.9 direct >/dev/null
case " $(cat "$T/if/traceargs") " in *" -i sta0 "*) ok "trace directly: bound to the uplink" ;; *) fail "direct trace args" ;; esac
for bad in 'x;reboot' '-i' '$(id)' '1.2.3.999' ''; do
	case $(sh "$P" trace "$bad" direct) in *error*) ok "trace refuses '$bad'" ;; *) fail "trace took '$bad'" ;; esac
done
case $(sh "$P" trace 1.1.1.1 sideways) in *error*) ok "trace: only vpn or direct" ;; *) fail "trace: way" ;; esac
echo '{"up":false}' > "$T/if/wg0"
case $(sh "$P" trace 1.1.1.1 vpn) in *"VPN is not up"*) ok "trace through a VPN that is down: refused" ;; *) fail "trace vpn down" ;; esac
echo '{"up":true,"l3_device":"wg0"}' > "$T/if/wg0"

eq "$(sh "$P" publicip vpn | J "(d['address'], d['service'])")" "('198.51.100.7', 'api.ipify.org')" "public address through the VPN"
eq "$(sh "$P" publicip direct | J "d['address']")" "203.0.113.80" "public address of the uplink"
uci set travelwrt.defaults=defaults; uci set travelwrt.defaults.ipcheck_url=http://ip.example.net/
case $(sh "$P" publicip direct) in *"https only"*) ok "public address: https only" ;; *) fail "public address over http" ;; esac
exit $FAIL
