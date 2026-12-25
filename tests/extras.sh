#!/bin/sh
# Tests for the functions added in rc16 (#132, #158 to #170): devices, guest Wi-Fi, schedule,
# VPN exceptions, address range, WireGuard server, login pages, diagnose, the functions of the
# slide switch, and the pages' wiring. Invented names and documentation addresses only.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/rootfs/usr/sbin
T=$(mktemp -d); trap 'kill $SRV 2>/dev/null; rm -rf "$T"' EXIT
export TRAVELWRT_FOLLOW_DIR=$T
SRV=""
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }
has()  { case $1 in *"$2"*) ok "$3" ;; *) fail "$3 ('$2' not in '$1')" ;; esac; }
hasnt() { case $1 in *"$2"*) fail "$3 ('$2' in '$1')" ;; *) ok "$3" ;; esac; }

mkdir -p "$T/bin" "$T/state" "$T/if" "$T/sys/ap0" "$T/sys/br-lan/brif/ap0" "$T/sys/br-lan/brif/lan"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
# an uptime grows with the clock from when its file was written, as on the router: a slow test
# run must not make one connection look like a new one
cat > "$T/bin/ifstatus" <<'SH'
#!/bin/sh
f=$IFDIR/$1
[ -f "$f" ] || exit 0
awk -v a=$(($(date +%s) - $(date -r "$f" +%s))) '{ if (match($0, /"uptime":[0-9]+/)) $0 = substr($0, 1, RSTART - 1) "\"uptime\":" (substr($0, RSTART + 9, RLENGTH - 9) + a) substr($0, RSTART + RLENGTH); print }' "$f"
SH
printf '#!/bin/sh\necho "log $*" >> "$UCI_LOG"\n' > "$T/bin/logger"
printf '#!/bin/sh\n:\n' > "$T/bin/ping"
printf '#!/bin/sh\necho "${0##*/} $*" >> "$UCI_LOG"\n' > "$T/bin/svc"
for c in ifup wifi netinit fwinit dnsinit led cron trm reboot; do cp "$T/bin/svc" "$T/bin/$c"; done
# nft: one file per table
cat > "$T/bin/nft" <<'SH'
#!/bin/sh
case "$1 $2 $3" in
	"list table inet") cat "$NFTDIR/$4" 2>/dev/null ;;
	"delete table inet") rm "$NFTDIR/$4" 2>/dev/null ;;
	"-f - ") [ -f "$NFTDIR/fail" ] && exit 1; cat > "$NFTDIR/new"; t=$(sed -n 's/^table inet \([a-z0-9_]*\) {.*/\1/p' "$NFTDIR/new"); mv "$NFTDIR/new" "$NFTDIR/$t"; echo "load $t" >> "$NFTDIR/log" ;;
	*) exit 1 ;;
esac
SH
cat > "$T/bin/ip" <<'SH'
#!/bin/sh
echo "ip $*" >> "$UCI_LOG"
case "$*" in
	"-4 neigh show dev br-lan") cat "$NEIGH" ;;
	"-4 route show table main scope link") printf '10.66.0.0/24 dev wg0 scope link\n192.168.8.0/24 dev br-lan scope link\n' ;;
	"-4 rule del"*) exit 1 ;;
esac
exit 0
SH
cat > "$T/bin/iw" <<'SH'
#!/bin/sh
case "$*" in
	dev) printf 'phy#0\n\tInterface ap0\n\t\ttype AP\n\t\tchannel 6 (2437 MHz), width: 20 MHz\n\tInterface sta0\n\t\ttype managed\n\t\tchannel 6 (2437 MHz), width: 20 MHz\n' ;;
	"dev ap0 station dump") printf 'Station 02:00:00:00:00:01 (on ap0)\n\tinactive time:\t10 ms\n\tsignal:  \t-48 [-50, -52] dBm\n' ;;
esac
SH
cat > "$T/bin/brctl" <<'SH'
#!/bin/sh
printf 'port no\tmac addr\t\tis local?\tageing timer\n  1\t02:00:00:00:00:03\tno\t\t   1.00\n  2\t02:00:00:00:00:02\tno\t\t   1.00\n'
SH
cat > "$T/bin/wg" <<'SH'
#!/bin/sh
case $1 in genkey) echo PRIV$$ ;; genpsk) echo PSK ;; pubkey) read -r k; echo "PUB-$k" ;; show) printf 'PUB\t0\n' ;; esac
SH
ln -s ../br-lan "$T/sys/ap0/master"
echo 0x1 > "$T/sys/br-lan/brif/ap0/port_no"; echo 0x2 > "$T/sys/br-lan/brif/lan/port_no"
mkdir "$T/nft"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log IFDIR=$T/if NFTDIR=$T/nft NEIGH=$T/neigh
export TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh TRAVELWRT_LATER=0 TRAVELWRT_STATE_DIR=$T/state
export TRAVELWRT_LEASES=$T/leases TRAVELWRT_SYSNET=$T/sys TRAVELWRT_WIFI=wifi TRAVELWRT_NETWORK_INITD=netinit
export TRAVELWRT_FIREWALL_INITD=fwinit TRAVELWRT_DNSMASQ_INITD=dnsinit TRAVELWRT_LED_INITD=led TRAVELWRT_CRON_INITD=cron
export TRAVELWRT_TRM_INITD=trm TRAVELWRT_REBOOT=reboot TRAVELWRT_CRONTAB=$T/crontab TRAVELWRT_SCHED_RUN=$T/sched
export TRAVELWRT_SCHED_LOCK=$T/sched.lock TRAVELWRT_CONNECT_LOCK=$T/connect.lock TRAVELWRT_TIME_VALID=$T/time-valid
export TRAVELWRT_KILLSWITCH=$S/travelwrt-killswitch TRAVELWRT_FAILOVER_BIN=$S/travelwrt-failover TRAVELWRT_SPLIT_BIN=$S/travelwrt-split
export TRAVELWRT_UPLINK_BIN=$S/travelwrt-uplink TRAVELWRT_GUEST_BIN=$S/travelwrt-guest TRAVELWRT_LAN_BIN=$S/travelwrt-lan
export TRAVELWRT_TIMEBLOCK=$T/timeblock TRAVELWRT_SCHEDULE_BIN=$S/travelwrt-schedule TRAVELWRT_WIFI_BIN=$S/travelwrt-wifi TRAVELWRT_CLIENTS_BIN=$S/travelwrt-clients TRAVELWRT_DNS_BIN=$S/travelwrt-dns TRAVELWRT_MWAN3TRACK_DIR=$T/track
export TRAVELWRT_UCI_SAVEDIR=$T/none TRAVELWRT_TRM_RUNTIME=$T/trm.json TRAVELWRT_GPIO_DEBUGFS=$T/gpio TRAVELWRT_DNSMASQ_HUP="echo hup >> $T/log"
export TRAVELWRT_RESOLV_AUTO=$T/auto TRAVELWRT_RESOLV_OUT=$T/resolv TRAVELWRT_SERVERS_OUT=$T/servers
export TRAVELWRT_LAN_FOLLOW=$T/lan.follow TRAVELWRT_WIFI_FOLLOW=$T/wifi.follow TRAVELWRT_WIFI_WAIT=0 TRAVELWRT_TZ_FOLLOW=$T/tz.follow TRAVELWRT_RENUMBER_WAIT=0
get() { uci -q get "$1"; }
J() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
# background work of "later"
settle() { sleep 0.4; }

cat > "$UCI_DB" <<'DB'
travelwrt.switch=switch
travelwrt.switch.action=wireguard
travelwrt.switch.interface=wg0
network.br=device
network.br.name=br-lan
network.br.ports=lan
network.lan=interface
network.lan.device=br-lan
network.lan.ipaddr=192.168.8.1/24
network.wan=interface
network.wan.device=wan
network.wan6=interface
network.wan6.device=wan
network.wg0=interface
network.wg0.proto=wireguard
network.wg0.addresses=10.66.0.2/32
network.wg0.dns=10.66.0.1
network.wg0_peer1=wireguard_wg0
network.wg0_peer1.endpoint_host=vpn.example.net
system.ntp=timeserver
system.ntp.server=0.pool.example.org
system.ntp.server=1.pool.example.org
firewall.@zone[0]=zone
firewall.@zone[0].name=lan
firewall.@zone[0].network=lan
firewall.@zone[1]=zone
firewall.@zone[1].name=wan
firewall.@zone[1].network=wan
dhcp.@dnsmasq[0]=dnsmasq
travelmate.global=travelmate
travelmate.global.trm_enabled=1
wireless.radio_2g=wifi-device
wireless.radio_2g.band=2g
wireless.radio_5g=wifi-device
wireless.radio_5g.band=5g
wireless.own=wifi-iface
wireless.own.device=radio_2g
wireless.own.mode=ap
wireless.own.network=lan
wireless.own.ssid=Own
wireless.own5=wifi-iface
wireless.own5.device=radio_5g
wireless.own5.mode=ap
wireless.own5.network=lan
wireless.own5.ssid=Own
wireless.own5.disabled=1
wireless.trm_uplink1=wifi-iface
wireless.trm_uplink1.device=radio_2g
wireless.trm_uplink1.mode=sta
wireless.trm_uplink1.network=trm_wwan
wireless.trm_uplink1.ssid=Hotel
wireless.trm_uplink1.disabled=1
DB
echo '{"up":true,"l3_device":"br-lan"}' > "$T/if/lan"
echo '{"up":true,"uptime":10,"l3_device":"up0","ipv4-address":[{"address":"192.0.2.10","mask":24}],"dns-server":["192.0.2.53"],"route":[{"target":"0.0.0.0","nexthop":"192.0.2.1"}]}' > "$T/if/wan"
echo '{"up":false,"l3_device":"wg0"}' > "$T/if/wg0"
printf '# Interface wan\nnameserver 192.0.2.53\n' > "$T/auto"

# ---- DNS while the tunnel is down (#132) ----
echo on > "$T/state/position"; sh "$S/travelwrt-dns" sync
eq "$(grep -c nameserver "$T/resolv")" 0 "VPN wanted, not up: no general DNS server"
eq "$(tr '\n' ' ' < "$T/servers")" "server=/0.pool.example.org/192.0.2.53 server=/1.pool.example.org/192.0.2.53 server=/detectportal.firefox.com/192.0.2.53 server=/vpn.example.net/192.0.2.53 " "only the names the router needs, at the uplink"
sh "$S/travelwrt-killswitch" open 5; sh "$S/travelwrt-dns" sync
eq "$(grep -c nameserver "$T/resolv")" 1 "hotel login open: the uplink's DNS"
sh "$S/travelwrt-killswitch" close; sh "$S/travelwrt-dns" sync
eq "$(grep -c nameserver "$T/resolv")" 0 "closed again: held back"
uci set travelwrt.switch.killswitch=0; sh "$S/travelwrt-dns" sync
eq "$(grep -c nameserver "$T/resolv")" 1 "without the kill switch: the uplink's DNS as before"
uci -q delete travelwrt.switch.killswitch
echo off > "$T/state/position"; sh "$S/travelwrt-dns" sync
eq "$(grep -c nameserver "$T/resolv")" 1 "VPN off: the uplink's DNS"
hasnt "$(cat "$T/servers")" pool "VPN off: no extra entries"

# ---- VPN exceptions (#166) ----
echo on > "$T/state/position"; : > "$T/log"
eq "$(sh "$S/travelwrt-split" device 02:00:00:00:00:0A 1 | J "d['ok']")" True "exception for a device"
eq "$(get travelwrt.split.mac)" 02:00:00:00:00:0a "stored in lower case"
has "$(cat "$T/nft/travelwrt_split")" "elements = { 02:00:00:00:00:0a }" "in the rules"
has "$(cat "$T/nft/travelwrt_killswitch")" "meta mark & 0x10000 == 0x10000 accept" "kill switch lets the mark pass"
has "$(cat "$T/nft/travelwrt_killswitch")" "oifname != { \"wg0\", \"br-lan\" } counter reject" "and still blocks the rest"
has "$(cat "$T/log")" "ip -4 route add default via 192.0.2.1 dev up0 table 210" "route of the exceptions: the uplink"
hasnt "$(grep 'table 210' "$T/log")" wg0 "never the tunnel's routes"
has "$(cat "$T/log")" "rule add priority 800 fwmark 0x10000/0x10000 lookup 210" "rule for the mark"
sh "$S/travelwrt-split" domains Example.com media.example.org >/dev/null
eq "$(get travelwrt.split.domain)" "example.com media.example.org" "domains stored"
eq "$(get dhcp.travelwrt_split.name)" "dom4 dom6" "dnsmasq fills the sets"
has "$(cat "$T/log")" hup "new sets: dnsmasq's cache emptied"
rm "$T/nft/travelwrt_split"; sh "$S/travelwrt-split" apply
[ -f "$T/nft/travelwrt_split" ] && ok "firewall restarted: rules loaded again" || fail "firewall restarted: rules loaded again"
has "$(cat "$T/nft/travelwrt_split")" "dnat ip to 192.0.2.53" "a device on the list asks the uplink's DNS"
sh "$S/travelwrt-dns" sync; has "$(cat "$T/servers")" "server=/example.com/192.0.2.53" "VPN down: domains on the list still resolve"
for bad in 'bad;x' 'localhost' '$(x).example' '/etc/x.y'; do has "$(sh "$S/travelwrt-split" domains "$bad")" error "refused: $bad"; done
: > "$T/nft/log"; sh "$S/travelwrt-split" apply; sh "$S/travelwrt-split" apply
eq "$(cat "$T/nft/log")" "" "unchanged: rules not loaded again (the sets would be empty)"
echo off > "$T/state/position"; sh "$S/travelwrt-split" apply; sh "$S/travelwrt-killswitch" apply
[ -f "$T/nft/travelwrt_split" ] && fail "VPN off: no rules" || ok "VPN off: no rules"
echo on > "$T/state/position"
sh "$S/travelwrt-split" domains >/dev/null; sh "$S/travelwrt-split" device 02:00:00:00:00:0a 0 >/dev/null
[ -f "$T/nft/travelwrt_split" ] && fail "empty list: no rules" || ok "empty list: no rules"
hasnt "$(cat "$T/nft/travelwrt_killswitch")" mark "empty list: the kill switch lets nothing pass"
eq "$(get dhcp.travelwrt_split)" "" "dnsmasq section removed"

# ---- guest Wi-Fi (#162) ----
g() { printf '%s' "$2" | sh "$S/travelwrt-guest" set "$1" "${3:-0}"; }
has "$(g Own guestpass)" error "guest Wi-Fi needs a name of its own"
has "$(g Guests short)" error "password too short"
eq "$(g "Guests" "guest pass" | J "d['ok']")" True "guest Wi-Fi set up"; settle
eq "$(get network.guest.ipaddr)" 192.168.9.1 "a free range"
eq "$(get wireless.guest_radio_5g.ssid)" Guests "on both radios"
eq "$(get wireless.guest_radio_2g.isolate)$(get wireless.guest_radio_2g.bridge_isolate)" 11 "guests do not reach each other"
eq "$(get firewall.guest.input)$(get firewall.guest.forward)" REJECTREJECT "neither the router nor the own network"
eq "$(uci show firewall | grep -c "=forwarding")" 1 "only to the internet"
has "$(cat "$T/nft/travelwrt_killswitch")" 'iifname { "br-lan", "br-guest" }' "kill switch holds before the guest network is up"
eq "$(sh "$S/travelwrt-guest" status | J "(d['on'],d['key'])")" "(True, 'guest pass')" "status"
sh "$S/travelwrt-guest" off >/dev/null; eq "$(sh "$S/travelwrt-guest" status | J "d['on']")" False "off"
g Guests2 "" >/dev/null; settle
eq "$(get wireless.guest_radio_2g.key)" "guest pass" "empty password keeps the old one"
uci -q delete travelwrt.guest; has "$(g X guestpass)" "left alone" "a guest network of somebody else is left alone"; uci set travelwrt.guest=guest

uci set 'firewall.@zone[1].network=wan'; uci set firewall.myvpn=zone; uci set firewall.myvpn.name=vpn; uci set firewall.myvpn.network=wg0
g Guests2 "" >/dev/null; settle; eq "$(get firewall.guest_vpn.dest)" vpn "VPN in a zone of its own: guests may go there too"
uci -q delete firewall.myvpn

# ---- random address of the own Wi-Fi (#202) ----
BW() { sh "$S/travelwrt-wifi" "$@"; }
# the guest Wi-Fi restarts in the background: up to 5 s for its line
waitwifi() { local i=0; while [ $i -lt 50 ] && ! grep -q "^wifi" "$T/log"; do sleep 0.1; i=$((i + 1)); done; }
islocal() { printf '%s' "$1" | grep -Eqx '[0-9a-f][26ae](:[0-9a-f]{2}){5}'; }
uci set wireless.own5.macaddr=02:00:00:00:00:55
eq "$(BW status | J "(d['random_bssid'], [a['address'] for a in d['aps']])")" "(False, ['factory', 'manual', 'factory', 'factory'])" "status: factory and set by hand"
has "$(BW bssid new)" error "new needs random addresses on"
: > "$T/log"; eq "$(BW bssid on | J "d['ok']")" True "random addresses on"; settle
a1=$(get wireless.own.macaddr); g1=$(get wireless.guest_radio_2g.macaddr)
islocal "$a1" && islocal "$g1" && ok "own and guest access points: locally administered addresses" || fail "addresses ($a1, $g1)"
[ "$a1" != "$g1" ] && ok "a different address per access point" || fail "same address twice"
eq "$(get wireless.own5.macaddr)" 02:00:00:00:00:55 "an address set by hand is left alone"
eq "$(get wireless.trm_uplink1.macaddr)" "" "the uplink keeps its own setting"
grep -qx "wifi " "$T/log" && ok "the Wi-Fi restarts fully (reload keeps the old address)" || fail "full wifi restart: $(cat "$T/log")"
eq "$(BW apply)" "" "apply with nothing to do says nothing"; eq "$(get wireless.own.macaddr)" "$a1" "kept: apply does not change an address"
BW bssid new >/dev/null; settle; b1=$(get wireless.own.macaddr)
[ "$b1" != "$a1" ] && islocal "$b1" && ok "new: a new address" || fail "new ($a1 -> $b1)"
eq "$(get wireless.own5.macaddr)" 02:00:00:00:00:55 "new: an address set by hand is still left alone"
uci -q delete wireless.guest_radio_5g.macaddr; uci -q delete wireless.guest_radio_5g.travelwrt_random
: > "$T/log"; g Guests3 "" >/dev/null; settle
islocal "$(get wireless.guest_radio_5g.macaddr)" && ok "guest Wi-Fi set up again: its access points get one too" || fail "guest apply"
waitwifi; grep -qx "wifi " "$T/log" && ok "guest: a new address, a full Wi-Fi restart" || fail "guest full restart: $(cat "$T/log")"
uci set wireless.own.macaddr=02:00:00:00:00:66
BW bssid new >/dev/null; settle; eq "$(get wireless.own.macaddr)" 02:00:00:00:00:66 "an address set by hand after a random one: new leaves it alone"
BW bssid off >/dev/null; settle; eq "$(get wireless.own.macaddr)$(get wireless.own.travelwrt_random)" 02:00:00:00:00:66 "off leaves it too, only our mark goes"
uci -q delete wireless.own.macaddr; BW bssid on >/dev/null; settle
BW bssid off >/dev/null; settle
eq "$(get wireless.own.macaddr)$(get wireless.guest_radio_2g.macaddr)$(get wireless.own.travelwrt_random)" "" "off: back to the factory addresses"
: > "$T/log"; g Guests3 "" >/dev/null; waitwifi; grep -qx "wifi reload" "$T/log" && ok "guest: no new address, only a reload" || fail "guest reload: $(cat "$T/log")"
eq "$(get wireless.own5.macaddr)" 02:00:00:00:00:55 "off: an address set by hand stays"
: > "$T/log"; g Guests3 "" >/dev/null; waitwifi; settle; eq "$(get wireless.guest_radio_2g.macaddr)" "" "off: a guest Wi-Fi set up later keeps the factory address"
has "$(BW bssid maybe)" error "unknown mode"
# from LuCI (#295): the answer lists the changes, nothing is live
settle; cp "$UCI_DB" "$T/db.plan"; : > "$T/log"
out=$(printf 'new "guest" pass' | TRAVELWRT_PLAN=1 sh "$S/travelwrt-guest" set "New  Guests" 1)
eq "$(printf '%s\n' "$out" | J "[c[4] for c in d['changes'] if c[2:4]==['guest_radio_2g','ssid'] or c[2:4]==['guest_radio_5g','key']]")" "['New  Guests', 'new \"guest\" pass']" "guest from LuCI: name and password in the answer"
eq "$(printf '%s\n' "$out" | J "sorted(set(c[1] for c in d['changes']))")" "['dhcp', 'firewall', 'network', 'travelwrt', 'wireless']" "guest from LuCI: every part"
eq "$(printf '%s\n' "$out" | J "[c[4] for c in d['changes'] if c[0]=='set' and c[2:4]==['guest_dns','proto']][-1]")" "['tcp', 'udp']" "guest from LuCI: lists whole"
eq "$(TRAVELWRT_PLAN=1 sh "$S/travelwrt-wifi" bssid on | J "len([c for c in d['changes'] if c[3:4]==['macaddr']])")" 3 "random addresses from LuCI: in the answer, not where one is set by hand"
settle; cmp -s "$UCI_DB" "$T/db.plan" && [ ! -s "$T/log" ] && ok "nothing live, nothing restarted" || fail "nothing live ($(cat "$T/log"))"
# what waits in the LuCI session counts as set: the next change builds on it, a form shows it
printf '#!/bin/sh\nshift 2; [ "$1 $2 $3" = "call uci changes" ] && echo "{\\"changes\\":{\\"wireless\\":[[\\"x\\"]]}}"\n' > "$T/ubus-staged"; mkdir -p "$T/sb"; cp "$T/ubus-staged" "$T/sb/ubus"; chmod +x "$T/sb/ubus"
printf '#!/bin/sh\ncat >/dev/null; printf "%%s\\n" "set network.guest.ipaddr=192.168.77.1" "set wireless.guest_radio_2g.ssid=Waiting" "set travelwrt.wifi=wifi" "set travelwrt.wifi.random_bssid=1"\n' > "$T/staged"; chmod +x "$T/staged"
st() { PATH=$T/sb:$PATH TRAVELWRT_STAGED_BIN=$T/staged TRAVELWRT_SID=0123456789abcdef0123456789abcdef "$@"; }
eq "$(st sh "$S/travelwrt-guest" status | J "(d['ssid'], d['network'])")" "('Waiting', '192.168.77.1/24')" "a form shows what waits"
eq "$(sh "$S/travelwrt-guest" status | J "d['ssid']!='Waiting'")" True "without the session: what is in use"
has "$(PATH=$T/sb:$PATH TRAVELWRT_STAGED_BIN=$T/staged TRAVELWRT_SID=0123456789abcdef0123456789abcdef TRAVELWRT_PLAN=1 sh "$S/travelwrt-lan" address 192.168.77.1 lan)" error "a range that waits for the guest Wi-Fi is taken"
eq "$(PATH=$T/sb:$PATH TRAVELWRT_STAGED_BIN=$T/staged TRAVELWRT_SID=0123456789abcdef0123456789abcdef TRAVELWRT_PLAN=1 sh "$S/travelwrt-wifi" bssid off | J "[c for c in d['changes'] if c[1]=='travelwrt']")" "[['set', 'travelwrt', 'wifi', 'random_bssid', '0']]" "random addresses that wait can be taken back"
cmp -s "$UCI_DB" "$T/db.plan" && ok "and nothing live changed" || fail "live changed by the staged view"
# after the apply: only a changed address of a known access point needs a full restart
BW follow init; : > "$T/log"; BW follow; settle; eq "$(cat "$T/log")" "" "addresses unchanged: no restart"
uci set wireless.guest_radio_2g.macaddr=02:00:00:00:00:77; BW follow; waitwifi; grep -qx "wifi " "$T/log" && ok "address changed: a full Wi-Fi restart" || fail "follow: $(cat "$T/log")"
uci set wireless.@wifi-iface[0]=wifi-iface; uci set wireless.@wifi-iface[0].mode=ap; uci set wireless.@wifi-iface[0].network=lan; uci set wireless.@wifi-iface[0].ssid=Anon
BW follow init; : > "$T/log"; uci set wireless.@wifi-iface[0].macaddr=02:00:00:00:00:78; BW follow; waitwifi; grep -qx "wifi " "$T/log" && ok "an access point without a name: restart too" || fail "follow, no name: $(cat "$T/log")"
cp "$T/db.plan" "$UCI_DB"; BW follow init
eq "$(printf '%s\n' "$out" | J "[c for c in d['changes'] if c[2:4]==['guest','ipaddr']]")" "[]" "guest from LuCI: its range is not touched, a new one may wait"
# a new guest network: no renumbering, the own devices stay connected
uci -q delete network.guest.ipaddr; uci -q delete network.guest.netmask; sh "$S/travelwrt-lan" follow init; : > "$T/log"
uci set network.guest.ipaddr=192.168.9.1; uci set network.guest.netmask=255.255.255.0; sh "$S/travelwrt-lan" follow; settle; settle
eq "$(cat "$T/log")" "" "guest network new: no restart of the Wi-Fi"
cp "$T/db.plan" "$UCI_DB"; sh "$S/travelwrt-lan" follow init
uci -q delete wireless.own5.macaddr

# ---- USB port at USB 2.0 (openwrt-mango2 #8) ----
U=$T/usb; export TRAVELWRT_SYSUSB=$U
mkdir -p "$U/usb1/1-0:1.0/usb1-port1" "$U/usb2/2-0:1.0/usb2-port1" "$U/2-1" "$U/2-1:1.0"
echo 480 > "$U/usb1/speed"; echo 0 > "$U/usb1/1-0:1.0/usb1-port1/disable"
echo 5000 > "$U/usb2/speed"; echo 0 > "$U/usb2/2-0:1.0/usb2-port1/disable"
echo 5000 > "$U/2-1/speed"; echo "Stick" > "$U/2-1/product"
US() { sh "$S/travelwrt-usb" "$@"; }
eq "$(US status | J "(d['usb2_only'], d['superspeed_ports'], d['devices'])")" "(False, 1, [{'name': 'Stick', 'speed': 5000}])" "USB status: one USB 3 port, a stick at USB 3"
eq "$(US speed usb2 | J "d['ok']")" True "USB 2.0 only"
eq "$(cat "$U/usb2/2-0:1.0/usb2-port1/disable")$(cat "$U/usb1/1-0:1.0/usb1-port1/disable")" 10 "the USB 3 port is disabled, the USB 2.0 port not"
eq "$(get travelwrt.usb.usb2_only)" 1 "kept in travelwrt.usb"
echo 0 > "$U/usb2/2-0:1.0/usb2-port1/disable"; US apply; eq "$(cat "$U/usb2/2-0:1.0/usb2-port1/disable")" 1 "at boot: disabled again"
eq "$(US speed usb3 | J "d['ok']")" True "USB 3 again"; eq "$(cat "$U/usb2/2-0:1.0/usb2-port1/disable")$(get travelwrt.usb.usb2_only)" 00 "port enabled, setting off"
echo 1 > "$U/usb2/2-0:1.0/usb2-port1/disable"; US apply; eq "$(cat "$U/usb2/2-0:1.0/usb2-port1/disable")" 1 "apply with the setting off touches nothing"
mkdir -p "$U/usb2/2-0:1.0/2-1/2-1:1.0/host0/block/sda" "$T/block"; ln -s "$U/usb2/2-0:1.0/2-1/2-1:1.0/host0/block/sda" "$T/block/sda"
export TRAVELWRT_SYSBLOCK=$T/block TRAVELWRT_MOUNTS=$T/mounts
echo "/dev/sda1 /mnt/sda1 ext4 rw 0 0" > "$T/mounts"; echo 0 > "$U/usb2/2-0:1.0/usb2-port1/disable"; uci set travelwrt.usb.usb2_only=0
has "$(US speed usb2)" "Unmount it first" "a mounted USB 3 disk: refused"
eq "$(cat "$U/usb2/2-0:1.0/usb2-port1/disable")$(get travelwrt.usb.usb2_only)" 00 "and nothing changed"
uci set travelwrt.usb.usb2_only=1; US apply; eq "$(cat "$U/usb2/2-0:1.0/usb2-port1/disable")" 0 "at boot with a disk mounted already (extroot): skipped"
has "$(cat "$T/log")" "USB 2.0 only skipped" "and logged"
: > "$T/mounts"; US apply; eq "$(cat "$U/usb2/2-0:1.0/usb2-port1/disable")" 1 "not mounted: applied"; US speed usb3 >/dev/null
has "$(US speed fast)" error "unknown speed"
rm -rf "$U/usb2"; has "$(US speed usb2)" "No USB 3 port" "a router without USB 3: refused"
eq "$(get travelwrt.usb.usb2_only)" 0 "and not stored"

# ---- devices (#160) ----
printf '1 02:00:00:00:00:01 192.168.8.11 phone *\n1 02:00:00:00:00:04 192.168.8.14 * *\n' > "$T/leases"
printf '192.168.8.11 lladdr 02:00:00:00:00:01 STALE\n192.168.8.12 lladdr 02:00:00:00:00:02 REACHABLE\n192.168.8.13 lladdr 02:00:00:00:00:03 REACHABLE\n' > "$NEIGH"
C() { sh "$S/travelwrt-clients" "$@"; }
l=$(C list)
eq "$(printf '%s\n' "$l" | J "d['connected']")" 2 "connected: the Wi-Fi station and the wired one, not a mere lease"
eq "$(printf '%s\n' "$l" | J "[(c['via'],c['signal'],c['name']) for c in d['clients'] if c['mac'][-1]=='1'][0]")" "('2.4 GHz', -48, 'phone')" "Wi-Fi: band and signal"
eq "$(printf '%s\n' "$l" | J "[c['via'] for c in d['clients'] if c['mac'][-1]=='2'][0]")" cable "wired"
eq "$(printf '%s\n' "$l" | J "[c['connected'] for c in d['clients'] if c['mac'][-1]=='3'][0]")" False "just left the Wi-Fi: not taken for a wired device"
eq "$(C name 02:00:00:00:00:04 'TV "big" \ kitchen' | J "d['ok']")" True "own name"
eq "$(C list | J "[c['name'] for c in d['clients'] if c['mac'][-1]=='4'][0]")" 'TV "big" \ kitchen' "quotes and backslash survive"
if command -v busybox >/dev/null 2>&1; then
	printf '#!/bin/sh\nexec busybox awk "$@"\n' > "$T/bin/awk"; chmod +x "$T/bin/awk"
	eq "$(C list | J "[c['name'] for c in d['clients'] if c['mac'][-1]=='4'][0]")" 'TV "big" \ kitchen' "the same with BusyBox awk"
	rm "$T/bin/awk"
fi
# traffic (#201) from nlbwmon
eq "$(printf '%s\n' "$l" | J "(d['traffic_since'], d['clients'][0]['rx'])")" "(None, 0)" "no nlbwmon: no counters, and the page knows"
cat > "$T/bin/nlbw" <<'SH'
#!/bin/sh
case "$*" in
	"-c list") echo 2026-12-01 ;;
	"-c json -g mac") echo '{"columns":["mac","conns","rx_bytes","rx_pkts","tx_bytes","tx_pkts"],"data":[["02:00:00:00:00:01",12,3221225472,900,2048,30],["02:00:00:00:00:02",1,500,2,700,3]]}' ;;
	*) exit 1 ;;
esac
SH
chmod +x "$T/bin/nlbw"
l=$(C list)
eq "$(printf '%s\n' "$l" | J "[(c['rx'], c['tx']) for c in d['clients'] if c['mac'][-1]=='1'][0]")" "(3221225472, 2048)" "traffic: down and up of a device, above 2 GiB too"
eq "$(printf '%s\n' "$l" | J "[(c['rx'], c['tx']) for c in d['clients'] if c['mac'][-1]=='2'][0]")" "(500, 700)" "of the next one"
eq "$(printf '%s\n' "$l" | J "[c['rx'] for c in d['clients'] if c['mac'][-1]=='3'][0]")" 0 "a device without traffic: 0"
t=$(printf '%s\n' "$l" | J "d['traffic_since']"); [ "$t" -gt 0 ] 2>/dev/null && ok "counted since a time ($t s)" || fail "since when ($t)"
if command -v busybox >/dev/null 2>&1; then
	printf '#!/bin/sh\nexec busybox awk "$@"\n' > "$T/bin/awk"; chmod +x "$T/bin/awk"
	eq "$(C list | J "[c['rx'] for c in d['clients'] if c['mac'][-1]=='1'][0]")" 3221225472 "above 2 GiB with BusyBox awk too"
	rm "$T/bin/awk"
fi
rm "$T/bin/nlbw"
C block 02:00:00:00:00:04 1 >/dev/null
has "$(cat "$T/nft/travelwrt_clients")" "ether saddr { 02:00:00:00:00:04 } counter reject" "blocked"
rm "$T/nft/travelwrt_clients"; C ensure; [ -f "$T/nft/travelwrt_clients" ] && ok "firewall restarted: blocked again" || fail "firewall restarted: blocked again"
C block 02:00:00:00:00:04 0 >/dev/null
[ -f "$T/nft/travelwrt_clients" ] && fail "nobody blocked: no table" || ok "nobody blocked: no table"
C name 02:00:00:00:00:04 "" >/dev/null; eq "$(uci show travelwrt | grep -c =client)" 0 "nothing left to remember: section removed"
has "$(C block 'x; reboot' 1)" error "not a MAC address"

# ---- schedule (#164) ----
P() { sh "$S/travelwrt-schedule" "$@"; }
# date stand-in: NOW="weekday hour minute"
cat > "$T/bin/date" <<'SH'
#!/bin/sh
case $1 in "+%w %H %M") echo "$NOW" ;; "+%a %H:%M") echo "Mon 12:00" ;; *) exec /bin/date "$@" ;; esac
SH
chmod +x "$T/bin/date"; export NOW="1 12 00"
has "$(P set wifi 1 23:00 23:00 1)" error "The times for off and on must be different."
has "$(P set wifi 1 24:00 06:30 1)" error "not a time"
has "$(P set wifi 1 23:00 06:30 '')" error "no day"
echo '15 3 * * * /root/own-job' > "$T/crontab"
P set wifi 1 23:00 06:30 "1" >/dev/null; P set reboot 1 04:30 - "0 3" >/dev/null
has "$(cat "$T/crontab")" "00 23 * * * /usr/sbin/travelwrt-schedule sync" "cron: off time"
has "$(cat "$T/crontab")" "30 04 * * 0,3 /usr/sbin/travelwrt-schedule reboot" "cron: restart on its days"
has "$(cat "$T/crontab")" own-job "other jobs stay"
NOW="1 23 00" P sync; eq "$(get wireless.own.disabled)" "" "clock not set: nothing is switched off"
touch "$T/time-valid"
NOW="1 22 59" P sync; eq "$(get wireless.own.disabled)" "" "before the time"
NOW="1 23 00" P sync; eq "$(get wireless.own.disabled)" 1 "off at the time"
NOW="2 06 29" P sync; eq "$(get wireless.own.disabled)" 1 "still off the next morning"
NOW="2 06 30" P sync; eq "$(get wireless.own.disabled)" 0 "on again"
eq "$(get wireless.own5.disabled)" 1 "an access point that was off before stays off"
NOW="2 23 30" P sync; eq "$(get wireless.own.disabled)" 0 "not a chosen day"
NOW="1 23 00" P sync; uci set wireless.own.disabled=0; NOW="1 23 30" P sync
eq "$(get wireless.own.disabled)" 0 "switched on by hand in between: stays on"
P set wifi 1 23:00 06:30 6 >/dev/null; rm -rf "$T/sched"; uci -q delete wireless.own.travelwrt_off
NOW="6 23 00" P sync; NOW="0 06 00" P sync; eq "$(get wireless.own.disabled)" 1 "over the end of the week"
P boot; eq "$(get wireless.own.disabled)" 0 "restart: on until the clock is set"
P set leds 1 08:00 09:00 "1" >/dev/null; : > "$T/log"; NOW="1 08 09" P sync; has "$(cat "$T/log")" "led turnoff" "LEDs, with 08 and 09 in the time"
NOW="1 08 30" P set leds 0 08:00 09:00 1 >/dev/null; settle; has "$(cat "$T/log")" "led turnon" "schedule removed while off: on again"
sed 's/cut -d. -f1 \/proc\/uptime/echo 600/' "$TRAVELWRT_LIB" > "$T/lib-young"; sed 's/cut -d. -f1 \/proc\/uptime/echo 7200/' "$TRAVELWRT_LIB" > "$T/lib-old"
: > "$T/log"; TRAVELWRT_LIB=$T/lib-young P reboot; hasnt "$(cat "$T/log")" "reboot " "no restart loop: skipped within the first hour"
TRAVELWRT_LIB=$T/lib-old P reboot; has "$(cat "$T/log")" "reboot " "restart"
# internet times of a device (#208)
has "$(P set dev_02000000004 1 22:00 07:00 1)" error "a device needs its whole MAC address"
NOW="1 12 00" P set dev_020000000004 1 22:00 07:00 "1 2" >/dev/null
eq "$(get travelwrt.sched_dev_020000000004.mac)" 02:00:00:00:00:04 "the device's MAC is kept"
has "$(cat "$T/crontab")" "00 22 * * * /usr/sbin/travelwrt-schedule sync" "cron: the device's time"
[ -f "$T/nft/travelwrt_clients" ] && fail "saved outside its time: not blocked" || ok "saved outside its time: not blocked"
NOW="1 22 00" P sync; has "$(cat "$T/nft/travelwrt_clients" 2>/dev/null)" "02:00:00:00:00:04" "blocked at its time"
eq "$(P status | J "d['devices']['02:00:00:00:00:04']['blocked_now']")" True "status: blocked now"
rm "$T/nft/travelwrt_clients"; sh "$S/travelwrt-clients" ensure; has "$(cat "$T/nft/travelwrt_clients" 2>/dev/null)" "02:00:00:00:00:04" "firewall restarted: blocked again"
NOW="2 06 59" P sync; [ -f "$T/nft/travelwrt_clients" ] && ok "still blocked after midnight" || fail "still blocked after midnight"
NOW="2 07 00" P sync; [ -f "$T/nft/travelwrt_clients" ] && fail "on again in the morning" || ok "on again in the morning"
sh "$S/travelwrt-clients" block 02:00:00:00:00:04 1 >/dev/null; NOW="2 22 00" P sync; NOW="3 07 00" P sync
has "$(cat "$T/nft/travelwrt_clients" 2>/dev/null)" "02:00:00:00:00:04" "blocked by hand: the times do not lift that"
sh "$S/travelwrt-clients" block 02:00:00:00:00:04 0 >/dev/null
NOW="3 23 00" P set dev_020000000004 1 22:00 07:00 "1 2 3" >/dev/null
has "$(cat "$T/nft/travelwrt_clients" 2>/dev/null)" "02:00:00:00:00:04" "saved inside its time: blocked at once"
NOW="3 23 10" P set dev_020000000004 0 22:00 07:00 "1 2 3" >/dev/null
[ -f "$T/nft/travelwrt_clients" ] && fail "times off: internet again at once" || ok "times off: internet again at once"
NOW="3 23 20" P set dev_020000000004 1 22:00 07:00 "3" >/dev/null; P set dev_020000000004 delete >/dev/null
eq "$(get travelwrt.sched_dev_020000000004)$( [ -f "$T/nft/travelwrt_clients" ] && echo blocked)" "" "removed: no section, internet again"
P boot; eq "$(cat "$TRAVELWRT_TIMEBLOCK" 2>/dev/null)" "" "restart: nobody blocked by times until the clock is set"
rm "$T/time-valid"; NOW="1 23 00" P device 02:00:00:00:00:05 1 22:00 07:00 1 >/dev/null
[ -f "$T/nft/travelwrt_clients" ] && fail "saved without a clock: not blocked" || ok "saved without a clock: not blocked"
touch "$T/time-valid"; NOW="1 23 00" P sync; has "$(cat "$T/nft/travelwrt_clients" 2>/dev/null)" "02:00:00:00:00:05" "the clock set: blocked by the next sync"
has "$(P device 02:00:00:00:00 1 22:00 07:00 1)" error "device: a whole MAC address"
NOW="2 07 00" P sync; touch "$T/nft/fail"; NOW="1 22 00" P sync
eq "$(cat "$T/sched/dev_020000000005" 2>/dev/null)" on "rules did not load: not remembered as blocked"
rm -f "$T/nft/fail"; NOW="1 22 10" P sync; has "$(cat "$T/nft/travelwrt_clients" 2>/dev/null)" "02:00:00:00:00:05" "and tried again by the next sync"
P device 02:00:00:00:00:05 delete >/dev/null; eq "$(get travelwrt.sched_dev_020000000005)" "" "device … delete"

# ---- address range and WAN port (#165, #169) ----
L() { sh "$S/travelwrt-lan" "$@"; }
eq "$(L status | J "d['conflict']")" None "no conflict"
echo '{"up":true,"l3_device":"w0","ipv4-address":[{"address":"192.168.8.77","mask":24}]}' > "$T/if/trm_wwan"
eq "$(L status | J "(d['conflict']['network'],d['conflict']['uplink'],d['free'])")" "('lan', 'trm_wwan', '192.168.18.1')" "conflict with the uplink, a free range"
echo '{"up":true,"l3_device":"w0","ipv4-address":[{"address":"192.168.0.5","mask":16}]}' > "$T/if/trm_wwan"
eq "$(L status | J "d['conflict']['network']")" lan "also a larger network that contains ours"
echo '{"up":true,"l3_device":"w0","ipv4-address":[{"address":"10.20.30.4","mask":24}]}' > "$T/if/trm_wwan"
for bad in 8.8.8.1 192.168.8.2 192.168.300.1 192.168.08.1 10.20.30.1 192.168.9.1 "1;x"; do has "$(L address "$bad")" error "address refused: $bad"; done
eq "$(L address 192.168.28.1 | J "d['address']")" 192.168.28.1 "new address"; settle
eq "$(get network.lan.ipaddr) $(get network.lan.netmask)" "192.168.28.1 255.255.255.0" "stored"
L wanport lan >/dev/null; eq "$(get network.br.ports) $(get network.wan.disabled)$(get network.wan6.disabled)" "lan wan 11" "WAN port in the bridge"
eq "$(L status | J "d['wanport']")" lan "status says so"
L wanport wan >/dev/null; eq "$(get network.br.ports) $(get network.wan.disabled)" "lan " "and back"
uci set network.wan.device=br-wan; has "$(L wanport lan)" error "own bridge on the WAN side: not changed"; uci set network.wan.device=wan

# ---- Save on a LuCI page (#235, #294): the answer lists the changes, the page stages them ----
LS() { TRAVELWRT_PLAN=1 sh "$S/travelwrt-lan" "$@"; }
eq "$(cat "$T/lan.follow")" "192.168.28.1 255.255.255.0 192.168.9.1 255.255.255.0" "a change from the shell is remembered: no second renumbering after it"
cp "$UCI_DB" "$T/db.before"; : > "$T/log"
eq "$(LS address 192.168.38.1 | J "(d['address'], d['changes'][1:])")" "('192.168.38.1', [['set', 'network', 'lan', 'ipaddr', '192.168.38.1'], ['set', 'network', 'lan', 'netmask', '255.255.255.0']])" "from LuCI: the changes in the answer"; settle
eq "$(get network.lan.ipaddr)" 192.168.28.1 "not live before the apply"
eq "$(LS wanport lan | J "d['changes']")" "[['add', 'travelwrt', 'wanport', 'wanport'], ['set', 'travelwrt', 'wanport', 'device', 'wan'], ['set', 'network', 'br', 'ports', ['lan', 'wan']], ['set', 'network', 'wan', 'disabled', '1'], ['set', 'network', 'wan6', 'disabled', '1']]" "WAN port from LuCI: the whole list of sockets"
eq "$(LS wanport wan | J "d.get('changes', [])")" "[]" "WAN port as it is: no changes"
uci set network.br.ports=wan
eq "$(LS wanport wan | J "[c for c in d['changes'] if c[3:4]==['ports']]")" "[['unset', 'network', 'br', 'ports']]" "the last socket of the bridge: no empty list, rpcd refuses it"
cp "$T/db.before" "$UCI_DB"
cmp -s "$UCI_DB" "$T/db.before" && ok "nothing live" || fail "nothing live"
eq "$(grep -c 'commit\|netinit\|dnsinit\|wifi' "$T/log")" 0 "nothing committed, nothing restarted before the apply"
# LuCI's apply: rpcd commits, procd calls /etc/init.d/travelwrt-apply reload
uci set network.lan.ipaddr=192.168.38.1; : > "$T/log"
L follow; settle
has "$(cat "$T/log")" "dnsinit restart" "after the apply: DHCP again"
has "$(cat "$T/log")" "wifi" "and the Wi-Fi, so the devices ask for new addresses"
eq "$(grep -c netinit "$T/log")" 0 "the network itself is reloaded by netifd's own trigger, not again"
: > "$T/log"; L follow; settle; eq "$(cat "$T/log")" "" "nothing changed: nothing restarted"
# the rollback: the old configuration comes back, the devices follow again
cp "$T/db.before" "$UCI_DB"; : > "$T/log"; L follow; settle
has "$(cat "$T/log")" "dnsinit restart" "rollback: the devices follow back"
: > "$T/log"; L follow init; settle; eq "$(cat "$T/log")" "" "at boot only remembered"
# the time zone: cron restarts after a change (init script with the stand-ins)
(
	TRAVELWRT_CRON_INITD=$T/bin/cron; TRAVELWRT_LAN_BIN=$S/travelwrt-lan
	. "$ROOT/rootfs/etc/init.d/travelwrt-apply"
	uci set system.sys=system; uci set system.sys.zonename=UTC; tz_follow init
	: > "$T/log"; tz_follow; sleep 2.5; [ -z "$(cat "$T/log")" ] && echo same
	uci set system.sys.zonename=Europe/Berlin; tz_follow; sleep 2.5; cat "$T/log"
) > "$T/tz.out" 2>&1
has "$(cat "$T/tz.out")" same "time zone unchanged: cron left alone"
has "$(cat "$T/tz.out")" "cron restart" "time zone changed: cron restarts"
grep -q "procd_add_reload_trigger network wireless system travelwrt ddns travelmate" "$ROOT/rootfs/etc/init.d/travelwrt-apply" && grep -qx "etc/init.d/travelwrt-apply" "$ROOT/packages/travelwrt/files.list" && ok "travelwrt-apply follows network, wireless and system, in travelwrt" || fail "travelwrt-apply trigger or package"

# ---- WireGuard server (#168) ----
W() { sh "$S/travelwrt-wgserver" "$@"; }
has "$(W on 'a b')" error "address checked"; has "$(W on vpn.example.net 70000)" error "port checked"
W on vpn.example.net 51821 >/dev/null; settle
eq "$(get network.wgs0.listen_port)$(get firewall.wgserver_port.dest_port)" 5182151821 "server and firewall on the port"
eq "$(get network.wgs0.fwmark)" 0x10000 "its packets do not enter the tunnel"
out=$(W add Phone lan); settle
has "$(printf '%s\n' "$out" | J "d['config']")" "Endpoint = vpn.example.net:51821" "configuration of the device"
has "$(printf '%s\n' "$out" | J "d['config']")" "AllowedIPs = 192.168.8.0/24, 192.168.28.0/24" "only this network"
key=$(printf '%s\n' "$out" | J "d['config'].split('PrivateKey = ')[1].split()[0]")
hasnt "$(get network.wgs_peer2.public_key) $(uci show network | grep wgs_peer2 | grep -v public_key)" "=$key" "its private key is not stored"
hasnt "$(W status)" PSK "no key in the status"
sh "$S/travelwrt-killswitch" apply; has "$(cat "$T/nft/travelwrt_killswitch")" '"wgs0"' "its devices follow the kill switch"
eq "$(W add Two all | J "d['id']")" wgs_peer3 "second device, next address"
has "$(W remove lan)" error "removes only its own devices"
settle; : > "$T/log"; W remove wgs_peer2 >/dev/null; settle; has "$(cat "$T/log")" "ifup wgs0" "removed: the running server forgets the device"; W remove wgs_peer3 >/dev/null; W off >/dev/null; settle
eq "$(get network.wgs0)$(get firewall.wgserver)" "" "off without devices: nothing left"

# ---- dynamic DNS (#206) ----
DN() { sh "$S/travelwrt-ddns" "$@"; }
# the password comes on stdin: DNP PASSWORD set ...
DNP() { printf '%s' "$1" | { shift; sh "$S/travelwrt-ddns" "$@"; }; }
export TRAVELWRT_DDNS_CERTS=$T/ddns/certs TRAVELWRT_DDNS_SERVICES=$T/ddns/services TRAVELWRT_DDNS_INIT=$T/ddns/init TRAVELWRT_DDNS_RUN=$T/ddns/run TRAVELWRT_DDNS_LOGS=$T/ddns/log TRAVELWRT_DDNS_UPDATER=$T/ddns/updater
mkdir -p "$T/ddns/services" "$T/ddns/run" "$T/ddns/log"
eq "$(DN status | J "d['installed']")" False "without ddns-scripts: says so"
has "$(DNP pw set duckdns.org home.example.net user)" "apk add ddns-scripts" "and refuses"
printf '#!/bin/sh\necho "ddns $*" >> "$UCI_LOG"\n' > "$T/ddns/init"; cp "$T/ddns/init" "$T/ddns/updater"; chmod +x "$T/ddns/init" "$T/ddns/updater"
touch "$T/ddns/services/duckdns.org.json" "$T/ddns/services/dynv6.com.json"
eq "$(DN status | J "d['providers']")" "['duckdns.org', 'dynv6.com']" "the providers of ddns-scripts"
has "$(DNP pw set nosuch.example home.example.net user)" error "unknown provider refused"
has "$(DNP pw set duckdns.org 'a b' user)" error "name checked"
has "$(DN set duckdns.org home.example.net user </dev/null)" error "a provider needs its password"
has "$(DN set 'https://dyn.example.net/u?h=home' home.example.net '' </dev/null)" error "an own URL needs [IP]"
has "$(DN set "https://dyn.example.net/u?ip=[IP]';reboot;'" home.example.net '' </dev/null)" error "an URL that would break out of ddns-scripts' quotes refused"
has "$(DN set 'https://dyn.example.net/u?ip=[IP]$(reboot)' home.example.net '' </dev/null)" error "and one with \$( )"
W on 203.0.113.7 51821 >/dev/null; settle
: > "$T/log"; DNP 'to ken"x' set duckdns.org home.example.net "" >/dev/null; settle
eq "$(get ddns.travelwrt.service_name)/$(get ddns.travelwrt.domain)/$(get ddns.travelwrt.enabled)/$(get ddns.travelwrt.ip_source)" "duckdns.org/home.example.net/1/web" "service section written"
eq "$(get ddns.travelwrt.password)" 'to ken"x' "a token with a space and a quote kept whole"
eq "$(get ddns.travelwrt.cacert)/$(get ddns.travelwrt.use_https)" "$T/ddns/certs/1" "the provider over https, with the certificates of ca-bundle"
eq "$(DN status | J "d['certificates']")" False "no ca-bundle: said"
has "$(cat "$T/log")" "ddns restart" "ddns-scripts restarted"
eq "$(get travelwrt.wgserver.host)" home.example.net "the WireGuard server takes the name instead of an address"
st=$(DN status); hasnt "$st" "to ken" "the password is never shown"; eq "$(printf '%s\n' "$st" | J "d['password_set']")" True "only that one is stored"
DN set duckdns.org home.example.net "" </dev/null >/dev/null; eq "$(get ddns.travelwrt.password)" 'to ken"x' "no password given: the stored one stays"
has "$(DN set dynv6.com home.example.net "" </dev/null)" error "another provider: not the token of the old one"
printf " 095900  info : Update successful - IP '203.0.113.8' send\n" > "$T/ddns/log/travelwrt.log"
eq "$(DN status | J "d['address']")" 203.0.113.8 "the address last sent, while the name does not resolve yet"
# the uptime of the update: 1 s after the start (a fresh CI runner has been up less than a minute)
echo 203.0.113.9 > "$T/ddns/run/travelwrt.ip"; echo 1 > "$T/ddns/run/travelwrt.update"
echo ' 10:00:00 ERROR : wrong token to ken"x' >> "$T/ddns/log/travelwrt.log"
st=$(DN status); eq "$(printf '%s\n' "$st" | J "d['address']")" 203.0.113.9 "the address of the name in the DNS"
a=$(printf '%s\n' "$st" | J "d['updated_age']"); u=$(cut -d. -f1 /proc/uptime)
[ "$a" -ge $((u - 3)) ] 2>/dev/null && [ "$a" -le "$u" ] && ok "and when (by the uptime)" || fail "age of the update ($a, uptime $u)"
eq "$(printf '%s\n' "$st" | J "d['error']")" 'ERROR : wrong token ***' "the last error, the password masked"
printf " 100100  info : Update successful - IP '203.0.113.9' send\n" >> "$T/ddns/log/travelwrt.log"
eq "$(DN status | J "d['error']")" "" "an error before the last success is not shown"
uci set travelwrt.wgserver.host=vpn.example.org
DN set 'http://192.0.2.1:8080/u?h=[DOMAIN]&ip=[IP]' other.example.net "" </dev/null >/dev/null
eq "$(get ddns.travelwrt.use_https)" 0 "an own http URL as written"
eq "$(get ddns.travelwrt.update_url)/$(get ddns.travelwrt.service_name)" "http://192.0.2.1:8080/u?h=[DOMAIN]&ip=[IP]/" "an update URL of one's own"
eq "$(get travelwrt.wgserver.host)" vpn.example.org "a name set by hand for the server stays"
: > "$T/log"; DN off >/dev/null; settle; eq "$(get ddns.travelwrt.enabled)" 0 "off"; has "$(cat "$T/log")" "ddns -S travelwrt stop" "its updater stopped"
W off >/dev/null; settle

# ---- per network: MAC address, access point, login (#158, #163, #167) ----
U() { sh "$S/travelwrt-uplink" "$@"; }
m=$(U mac trm_uplink1 random | J "d['mac']")
echo "$m" | grep -Eqx '[0-9a-f][26ae](:[0-9a-f]{2}){5}' && ok "random address: locally administered, one device" || fail "random address ($m)"
eq "$(get 'travelmate.@uplink[0].macaddr')" "$m" "for Travelmate, stays until changed"
has "$(U mac trm_uplink1 01:00:00:00:00:01)" error "group address refused"
U mac trm_uplink1 real >/dev/null; eq "$(get 'travelmate.@uplink[0].macaddr')" "" "the router's own again"
U pin trm_uplink1 02:00:00:00:00:99 >/dev/null
eq "$(get wireless.trm_uplink1.bssid_whitelist)$(get wireless.trm_uplink1.bssid)" 02:00:00:00:00:99 "pinned without Travelmate's bssid (it would switch the network off)"
U autologin trm_uplink1 1 >/dev/null
eq "$(U status | J "(lambda k:(k['pin'],k['autologin']))(d['known'][0])")" "('02:00:00:00:00:99', True)" "status"
U pin trm_uplink1 off >/dev/null; U autologin trm_uplink1 0 >/dev/null
eq "$(get wireless.trm_uplink1.bssid_whitelist)$(get 'travelmate.@uplink[0].script')" "" "both off again"
has "$(U mac own random)" error "only for uplinks"

# ---- hotel login by itself (#159) ----
cat > "$T/bin/portal" <<'SH'
#!/bin/sh
cat "$PORTAL"
SH
chmod +x "$T/bin/portal"; export PORTAL=$T/portal
A() { TRAVELWRT_UPLINK_BIN=portal sh "$S/travelwrt-killswitch" auto; }
K() { sh "$S/travelwrt-killswitch" status json | J "d['state']"; }
echo '{"up":true,"uptime":100,"l3_device":"w0"}' > "$T/if/trm_wwan"
echo "{\"data\":{\"travelmate_status\":\"connected, net cp 'login.example'/60\"}}" > "$T/trm.json"
echo '{"portal":true}' > "$T/portal"
echo on > "$T/state/position"; sh "$S/travelwrt-killswitch" apply
A; eq "$(K)" blocking "off by default"
uci set travelwrt.switch.auto_login=1; A; eq "$(K)" open "login page: opened"
A; eq "$(K)" open "still not logged in: stays open"
echo '{"portal":false,"online":true}' > "$T/portal"; A; eq "$(K)" blocking "internet works: closed at once"
echo '{"portal":true}' > "$T/portal"; A; eq "$(K)" blocking "once per connection"
echo '{"up":true,"uptime":3,"l3_device":"w0"}' > "$T/if/trm_wwan"; A; eq "$(K)" open "a new connection: again"
echo '{"up":true,"uptime":1000,"l3_device":"w0"}' > "$T/if/trm_wwan"; echo '{"data":{}}' > "$T/trm.json"; A
eq "$(K)" blocking "another network without a login page: closed"
echo '{"portal":true}' > "$T/portal"; echo "{\"data\":{\"travelmate_status\":\"connected, net cp 'x'/60\"}}" > "$T/trm.json"
echo '{"up":true,"uptime":2,"l3_device":"w0"}' > "$T/if/trm_wwan"; A; eq "$(K)" open "opened again"
echo '{"up":false}' > "$T/if/trm_wwan"; A; eq "$(K)" blocking "that Wi-Fi is gone: closed"
echo '{"up":true,"uptime":2,"l3_device":"w0"}' > "$T/if/trm_wwan"
uci -q delete travelwrt.switch.auto_login; rm -f "$T/state/auto-login"

# ---- the slide switch's functions (#161) ----
SW() { sh "$S/travelwrt-switch" "$@"; }
sed '/^case "\$1" in$/,$d' "$S/travelwrt-switch" > "$T/switch-lib"
mode() { sh -c ". '$T/switch-lib'; sync_mode"; }
echo on > "$T/state/position"; rm -f "$T/state/mode" "$T/state/override"; mode
uci set travelwrt.switch.action=leds; : > "$T/log"; mode
eq "$(get travelwrt.switch.vpn)" on "other function while the VPN is on: it stays on"
eq "$(K)" blocking "and the kill switch closed"
has "$(cat "$T/log")" "led turnon" "the function follows the switch as it stands"
SW event released; has "$(cat "$T/log")" "led turnoff" "switch off: LEDs off"
eq "$(cat "$T/state/position")" on "the VPN is left alone"
printf '#!/bin/sh\necho "${0##*/} $*" >> "$UCI_LOG"\n' > "$T/bin/ifdown"; chmod +x "$T/bin/ifdown"
SW override off; eq "$(get travelwrt.switch.vpn)$(cat "$T/state/position")" offoff "VPN off on the page"
SW override on; rm -rf "$T/state"; mkdir "$T/state"; mode
eq "$(cat "$T/state/position")" on "restart: the VPN is on again"
echo off > "$T/state/slide"; uci set travelwrt.switch.action=wireguard; mode
eq "$(cat "$T/state/position")$(get travelwrt.switch.vpn)" off "back to the tunnel: the switch decides"
uci set travelwrt.switch.action=none; mode; eq "$(get travelwrt.switch.vpn)" "" "nothing: the tunnel is not touched"
uci set travelwrt.switch.action=wireguard; mode; echo on > "$T/state/position"
uci set travelwrt.switch.action=none; mode; eq "$(get travelwrt.switch.vpn) $(K)" "on blocking" "nothing, chosen while the VPN is on: still protected"
uci set travelwrt.switch.action=wireguard; mode; echo off > "$T/state/position"
uci set travelwrt.switch.action=uplink; mode; eq "$(get travelmate.global.trm_enabled)" 0 "Wi-Fi uplink off"; settle
SW event pressed; eq "$(get travelmate.global.trm_enabled)" 1 "Wi-Fi uplink on"; settle
uci set travelwrt.switch.action=guest; mode; eq "$(sh "$S/travelwrt-guest" status | J "d['on']")" True "guest Wi-Fi on"
SW event released; eq "$(sh "$S/travelwrt-guest" status | J "d['on']")" False "guest Wi-Fi off"; settle
up_before=$(get wireless.trm_uplink1.disabled)
uci set travelwrt.switch.action=wifi; : > "$T/log"; mode
eq "$(get wireless.own.disabled)$(get wireless.own.travelwrt_off)" 11 "My Wi-Fi off with the switch off (#203)"
eq "$(get wireless.trm_uplink1.disabled)" "$up_before" "the uplink on the same radio is not touched"
has "$(cat "$T/log")" "wifi reload" "the Wi-Fi restarts"
SW event pressed; eq "$(get wireless.own.disabled)$(get wireless.own.travelwrt_off)" 0 "switch on: My Wi-Fi on again"; settle
eq "$(get wireless.own5.disabled)" 1 "an access point that was off by hand stays off"
SW event released; settle; eq "$(get wireless.own.disabled)" 1 "switch off again: My Wi-Fi off"
uci set travelwrt.switch.action=wireguard; mode; eq "$(get wireless.own.disabled)$(get wireless.own.travelwrt_off)" 0 "another function chosen while off: My Wi-Fi on again"
has "$(sh "$S/travelwrt-schedule" turn wifi of)" error "turn: only on or off"
uci set travelwrt.switch.action=wireguard; rm -rf "$T/state"; mkdir "$T/state"

# ---- login pages (#167) ----
cat > "$T/srv.py" <<'PY'
import http.server, sys, urllib.parse
state = {'in': False}
MODE = sys.argv[2]
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def send(self, code, body='', **h):
        self.send_response(code)
        for k, v in h.items(): self.send_header(k.replace('_', '-'), v)
        self.end_headers(); self.wfile.write(body.encode())
    def do_GET(self):
        if self.path == '/probe':
            return self.send(204) if state['in'] else self.send(302, Location='/start?a=1')
        if self.path.startswith('/start'): return self.send(302, Location='/portal/index.html', Set_Cookie='s=42')
        if MODE == 'ask': return self.send(200, '<form action="go" method=post><input name=room type="text"><input type=submit></form>')
        if MODE == 'js': return self.send(200, '<div id=app></div><script>go()</script>')
        self.send(200, '<html><form method=post action=lang><input type=hidden name=lang value=de></form><form action="/search"><input type=radio name=r value=9><input name=q type=text></form>\n<FORM class="x" METHOD="post"\n action="../do?x=1&amp;y=2"><input type="hidden" name="tok" value="a b&amp;c=\'d\'">'
            '<input type=checkbox name=terms value=yes><input type="checkbox" name=news><input type="radio" name=r value=1><input type=radio name=r value=2 checked><button type="submit" name="go" value="1">OK</button></form>')
    def do_POST(self):
        d = self.rfile.read(int(self.headers['Content-Length'])).decode()
        open(sys.argv[3], 'w').write(self.path + ' ' + d + ' ' + str(self.headers.get('Cookie')))
        f = dict(urllib.parse.parse_qsl(d))
        if f.get('tok') == "a b&c='d'" and f.get('terms') == 'yes' and 's=42' in (self.headers.get('Cookie') or ''): state['in'] = True
        self.send(200, 'thanks')
s = http.server.HTTPServer(('127.0.0.1', 0), H)
open(sys.argv[1], 'w').write(str(s.server_port)); s.serve_forever()
PY
# curl without the interface; the uplink's portal check asks the server
cat > "$T/bin/curlx" <<'SH'
#!/bin/sh
n=$#; i=0
while [ $i -lt $n ]; do a=$1; shift; i=$((i + 1)); if [ "$a" = --interface ]; then shift; i=$((i + 1)); else set -- "$@" "$a"; fi; done
exec curl "$@"
SH
cat > "$T/bin/portalx" <<'SH'
#!/bin/sh
o=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$(cat "$PORTF")/probe")
[ "$o" = 204 ] && echo '{"portal":false,"online":true}' || echo "{\"portal\":true,\"url\":\"http://127.0.0.1:$(cat "$PORTF")/start?a=1\",\"direct\":\"\",\"resolves\":true}"
SH
chmod +x "$T/bin/curlx" "$T/bin/portalx"; export PORTF=$T/port
login() { # page kind: exit status of the login
	rm -f "$T/port"; python3 "$T/srv.py" "$T/port" "$1" "$T/post" & SRV=$!
	while [ ! -s "$T/port" ]; do sleep 0.1; done
	TRAVELWRT_CURL=curlx TRAVELWRT_UPLINK_BIN=portalx sh "$S/travelwrt-portal-login" 2>/dev/null; echo $?
	kill $SRV; wait $SRV 2>/dev/null
}
if command -v curl >/dev/null 2>&1; then
	eq "$(login click)" 0 "simple login page: logged in"
	eq "$(cat "$T/post")" "/do?x=1&y=2 tok=a%20b%26c%3D%27d%27&terms=yes&r=2&go=1 s=42" "the form as a browser sends it"
	eq "$(login ask)" 2 "page that asks for a room number: left alone"
	eq "$(login js)" 1 "page without a form: left alone"
fi

# a plain button, options without a choice
mkdir "$T/page"; printf '%s' '<form method="post" action="/accept"><input type=radio name=p value=a><input type=radio name=p value=b><button>Accept</button></form>' > "$T/page/page"
sed -n '/^form() {$/,/^}$/p' "$S/travelwrt-portal-login" > "$T/form.sh"
eq "$(sh -c "T='$T/page'; . '$T/form.sh'; form" | tr '\n' ' ')" "POST /accept p=a " "a plain button, the first of the options"

# ---- diagnose (#170) ----
echo '{"portal":true}' > "$T/portal"; touch "$T/time-valid"
printf '#!/bin/sh\n:\n' > "$T/bin/nslookup"; chmod +x "$T/bin/nslookup"
D() { TRAVELWRT_UPLINK_BIN=portal sh "$S/travelwrt-diagnose"; }
d=$(D); has "$(printf '%s\n' "$d" | J "d['summary']")" "requires a login" "login page named as the problem"
hasnt "$(printf '%s\n' "$d" | J "d['report']")" 192.0.2 "report without addresses"
hasnt "$(printf '%s\n' "$d" | J "d['report']")" Own "report without names"
printf '#!/bin/sh\nprintf "Server: x\\nAddress: 192.0.2.53\\n\\nName: openwrt.org\\nAddress: 192.0.2.99\\n"\n' > "$T/bin/nslookup"
echo '{"portal":false,"online":true}' > "$T/portal"
eq "$(D | J "(d['result'],d['summary'])")" "('ok', 'Everything works.')" "all fine"
rm "$T/if/wan" "$T/if/trm_wwan"; echo '{"enabled":true,"known":[]}' > "$T/portal"
has "$(D | J "d['summary']")" "no Wi-Fi network is saved" "nothing connected"

# ---- pages ----
python3 - "$ROOT" <<'PY' && ok "menu, ACL and plugin fit together" || fail "menu, ACL and plugin"
import json, re, subprocess, sys, os
r = sys.argv[1] + '/rootfs/'
acl = json.load(open(r + 'usr/share/rpcd/acl.d/luci-app-travelwrt.json'))
menu = json.load(open(r + 'usr/share/luci/menu.d/luci-app-travelwrt.json'))
have = set(json.loads(subprocess.check_output(['sh', r + 'usr/libexec/rpcd/travelwrt-tools', 'list'])))
src = open(r + 'usr/libexec/rpcd/travelwrt-tools').read()
used = set()
for a in acl.values():
    for k in ('read', 'write'):
        used |= set(a.get(k, {}).get('ubus', {}).get('travelwrt-tools', []))
assert used == have, used ^ have
for m in have: assert re.search(r'^\t%s\)' % m, src, re.M), m
js = open(r + 'www/luci-static/resources/travelwrt/tools.js').read()
assert set(re.findall(r"call\('([a-z_]+)'", js)) == have
for p, e in menu.items():
    if e['action']['type'] == 'view':
        assert os.path.exists(r + 'www/luci-static/resources/view/' + e['action']['path'] + '.js'), p
    for d in e.get('depends', {}).get('acl', []): assert d in acl or d == 'luci-app-gl-upgrade', d
easy = open(r + 'www/luci-static/resources/menu-travelwrt-easy.js').read()
for p in ('devices', 'guest-wifi', 'more', 'diagnose'): assert 'admin/travel/' + p in easy, p
PY
if command -v node >/dev/null 2>&1; then
	for f in "$ROOT"/rootfs/www/luci-static/resources/view/travelwrt/*.js "$ROOT"/rootfs/www/luci-static/resources/travelwrt/tools.js; do
		node -e 'new Function(require("fs").readFileSync(process.argv[1],"utf8"))' "$f" 2>/dev/null && ok "${f##*/} parses" || fail "${f##*/} does not parse"
	done
fi
exit $FAIL
