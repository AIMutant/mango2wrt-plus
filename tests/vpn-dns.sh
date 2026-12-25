#!/bin/sh
# Tests for the tunnel's DNS while it is up (#104): travelwrt-dns and its hotplug hook.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/travelwrt-dns
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir -p "$T/bin" "$T/if"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
printf '#!/bin/sh\n[ -f "$IFDIR/$1" ] && cat "$IFDIR/$1"\n' > "$T/bin/ifstatus"
printf '#!/bin/sh\necho "$*" >> "$T_LOG"\n' > "$T/bin/logger"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/ucilog IFDIR=$T/if T_LOG=$T/log
export TRAVELWRT_RESOLV_AUTO=$T/auto TRAVELWRT_RESOLV_OUT=$T/out TRAVELWRT_SERVERS_OUT=$T/servers TRAVELWRT_STATE_DIR=$T/state
export TRAVELWRT_DNSMASQ_HUP="sh -c 'echo hup >> $T/hup'"
servers() { sed -n 's/^nameserver //p' "$T/out" | tr '\n' ' '; }
sync() { sh "$BIN" sync; }

cat > "$UCI_DB" <<'DB'
travelwrt.switch=switch
travelwrt.switch.action=wireguard
travelwrt.switch.interface=wg0
DB
printf '# Interface wan\nnameserver 192.0.2.53\nnameserver 192.0.2.54\n# Interface wg0\nnameserver 10.66.0.1\n' > "$T/auto"

# tunnel down: the uplinks' DNS (netifd's list)
echo '{"up":false}' > "$T/if/wg0"
sync
eq "$(servers)" "192.0.2.53 192.0.2.54 10.66.0.1 " "tunnel down: netifd's list"
# tunnel up with DNS: only those
echo '{"up":true,"dns-server":["10.66.0.1","10.66.0.2"]}' > "$T/if/wg0"
sync
eq "$(servers)" "10.66.0.1 10.66.0.2 " "tunnel up: its DNS only, no uplink DNS"
grep -q "tunnel is up, its DNS only" "$T/log" && ok "change logged" || fail "change logged"
# unchanged: not rewritten, not logged again
: > "$T/log"; touch -d '2000-01-01' "$T/out"; sync
[ "$(stat -c %Y "$T/out")" -lt 1000000000 ] && ok "unchanged: file not rewritten" || fail "unchanged: file not rewritten"
[ -s "$T/log" ] && fail "unchanged: not logged" || ok "unchanged: not logged"
# tunnel up without DNS in its configuration: the uplinks' DNS
echo '{"up":true,"dns-server":[]}' > "$T/if/wg0"
sync
eq "$(servers)" "192.0.2.53 192.0.2.54 10.66.0.1 " "tunnel without DNS: netifd's list"
# turned off, or the switch does not control a tunnel
echo '{"up":true,"dns-server":["10.66.0.1"]}' > "$T/if/wg0"
uci set travelwrt.switch.vpn_dns=0; sync
eq "$(servers)" "192.0.2.53 192.0.2.54 10.66.0.1 " "vpn_dns 0: netifd's list"
uci set travelwrt.switch.vpn_dns=1; uci set travelwrt.switch.action=none; sync
eq "$(servers)" "192.0.2.53 192.0.2.54 10.66.0.1 " "switch without tunnel: netifd's list"
uci set travelwrt.switch.action=wireguard
# another tunnel interface
uci set travelwrt.switch.interface=vpn1; echo '{"up":true,"dns-server":["10.70.0.1"]}' > "$T/if/vpn1"; sync
eq "$(servers)" "10.70.0.1 " "the interface named in travelwrt.switch"
# no interface file at all
rm -f "$T/if/vpn1"; sync
eq "$(servers)" "192.0.2.53 192.0.2.54 10.66.0.1 " "unknown interface: netifd's list"
grep -q '^# travelwrt-dns:' "$T/out" && ok "file says why" || fail "file says why"

# wiring
grep -q 'travelwrt-dns sync' "$ROOT/rootfs/etc/hotplug.d/iface/26-travelwrt-dns" && ok "hotplug: every interface change" || fail "hotplug"
grep -q '^			dnssync$' "$ROOT/rootfs/usr/sbin/travelwrt-switch" && ok "switch daemon: every pass of the loop" || fail "switch daemon loop"
grep -q 'resolv.conf.travelwrt' "$ROOT/rootfs/etc/uci-defaults/44-travelwrt-dns" && ok "dnsmasq pointed at the file" || fail "dnsmasq resolvfile"

# hotel login open (#136): the uplinks' DNS also with the tunnel up, back after the window
uci set travelwrt.switch.interface=wg0; echo '{"up":true,"dns-server":["10.66.0.1"]}' > "$T/if/wg0"
mkdir -p "$T/state"; echo 999999999 > "$T/state/killswitch-open"; sync
eq "$(servers)" "192.0.2.53 192.0.2.54 " "hotel login open: the uplinks' DNS, without the tunnel's (#153)"
grep -q "hotel login open" "$T/out" && ok "hotel login: file says why" || fail "hotel login: file says why"
echo 1 > "$T/state/killswitch-open"; sync
eq "$(servers)" "10.66.0.1 " "hotel login window over: the tunnel's DNS again"
rm -f "$T/state/killswitch-open"
grep -q 'travelwrt-dns' "$ROOT/rootfs/usr/sbin/travelwrt-killswitch" && ok "kill switch open and close follow at once" || fail "kill switch calls travelwrt-dns"

# servers file (#136): internal domains while the tunnel is up, VPN server names at the uplinks
cat >> "$UCI_DB" <<'DB'
network.wg0=interface
network.wg0.proto=wireguard
network.wg0.dns=10.66.0.1
network.wg0.dns_search=corp.example home.arpa
network.wg0_peer1=wireguard_wg0
network.wg0_peer1.endpoint_host=vpn.example.net
network.wg0_peer2=wireguard_wg0
network.wg0_peer2.endpoint_host=198.51.100.7
network.other=wireguard_wg1
network.other.endpoint_host=other.example.net
dhcp.@dnsmasq[0]=dnsmasq
DB
rm -f "$T/servers" "$T/hup"; sync
eq "$(cat "$T/servers" | tr '\n' ' ')" "server=/corp.example/10.66.0.1 server=/home.arpa/10.66.0.1 server=/vpn.example.net/192.0.2.53 server=/vpn.example.net/192.0.2.54 " "tunnel up: internal domains at its DNS, the VPN server's name at the uplinks' (not at the tunnel's), addresses and other tunnels skipped"
[ -f "$T/hup" ] && fail "no servers file configured: dnsmasq not signalled" || ok "no servers file configured: dnsmasq not signalled"
uci set 'dhcp.@dnsmasq[0].serversfile'="$T/servers"
echo '{"up":false}' > "$T/if/wg0"; sync
eq "$(grep corp "$T/servers")" "server=/corp.example/" "tunnel down: internal domains get no answer, never asked over the uplink"
eq "$(cat "$T/hup" 2>/dev/null)" hup "changed: dnsmasq rereads the file (SIGHUP)"
: > "$T/hup"; ino=$(stat -c %i "$T/servers"); sync
eq "$(cat "$T/hup")" "" "unchanged: no signal"
echo '{"up":true,"dns-server":["10.66.0.1"]}' > "$T/if/wg0"; sync
eq "$(stat -c %i "$T/servers")" "$ino" "written in place (the jail mounts the file)"
sh "$BIN" status | grep -q "corp.example/10.66.0.1" && ok "status: per domain servers" || fail "status: per domain servers"
# internal domains while the VPN is off on purpose (vpn_domains_direct, off by default)
echo '{"up":false}' > "$T/if/wg0"
echo off > "$T/state/position"; sync
eq "$(grep corp "$T/servers")" "server=/corp.example/" "direct off (default): no answer also with the VPN off"
uci set travelwrt.switch.vpn_domains_direct=1
echo off > "$T/state/position"; sync
eq "$(grep corp "$T/servers" | tr '\n' ' ')" "server=/corp.example/192.0.2.53 server=/corp.example/192.0.2.54 " "direct on, VPN off: internal domains at the uplinks' DNS"
grep -q "server=/corp.example/10.66" "$T/servers" && fail "direct: never the tunnel's DNS while it is down" || ok "direct: never the tunnel's DNS while it is down"
echo on > "$T/state/position"; sync
eq "$(grep corp "$T/servers")" "server=/corp.example/" "direct on, VPN wanted but not up: still no answer"
rm -f "$T/state/position"; sync
eq "$(grep corp "$T/servers")" "server=/corp.example/" "direct on, position unknown: no answer"
echo off > "$T/state/position"; echo 99999999999 > "$T/state/killswitch-open"; sync
eq "$(grep corp "$T/servers")" "server=/corp.example/" "direct on, hotel login open: no answer"
rm -f "$T/state/killswitch-open"
echo '{"up":true,"dns-server":["10.66.0.1"]}' > "$T/if/wg0"; sync
eq "$(grep corp "$T/servers")" "server=/corp.example/10.66.0.1" "direct on, tunnel up: the tunnel's DNS as before"
uci set travelwrt.switch.vpn_domains_direct=0; rm -f "$T/state/position"
uci set network.wg0.dns=""; sync
grep -q corp "$T/servers" && fail "tunnel without DNS: no domain entries" || ok "tunnel without DNS: no domain entries"
uci set travelwrt.switch.action=none; sync
eq "$(cat "$T/servers")" "" "switch without tunnel: empty"
[ -x "$ROOT/rootfs/etc/init.d/travelwrt-dns" ] && grep -q '^START=18' "$ROOT/rootfs/etc/init.d/travelwrt-dns" && ok "files written at boot before dnsmasq (S19)" || fail "boot script"

# without the stand-in: procd is asked, which signals the service and not its init script
mkdir -p "$T/bin"; printf '#!/bin/sh\necho "$*" >>%s\n' "$T/ubus" >"$T/bin/ubus"; chmod +x "$T/bin/ubus"
echo stale >"$T/servers"; ( unset TRAVELWRT_DNSMASQ_HUP; PATH=$T/bin:$PATH; export PATH; sync )
grep -qxF 'call service signal {"name":"dnsmasq","signal":1}' "$T/ubus" 2>/dev/null && ok "signal goes through procd" || fail "signal through procd: $(cat "$T/ubus" 2>/dev/null)"

exit $FAIL
