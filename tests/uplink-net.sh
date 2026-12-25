#!/bin/sh
# The network of the uplink itself (travelwrt-split): through the tunnel while the VPN is wanted, so
# that a device reaches it through the VPN (and the kill switch does not reject it); directly while
# the kill switch is open for a hotel login, or when set so (and then the kill switch lets it pass).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/rootfs/usr/sbin
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export TRAVELWRT_FOLLOW_DIR=$T
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }
has()  { case $1 in *"$2"*) ok "$3" ;; *) fail "$3 ('$2' not in '$1')" ;; esac; }
hasnt() { case $1 in *"$2"*) fail "$3 ('$2' in '$1')" ;; *) ok "$3" ;; esac; }

mkdir -p "$T/bin" "$T/state" "$T/if" "$T/nft"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
printf '#!/bin/sh\ncat "$IFDIR/$1" 2>/dev/null\n' > "$T/bin/ifstatus"
printf '#!/bin/sh\n:\n' > "$T/bin/logger"
# wg: the last handshake HS_AGO seconds ago (empty: never)
printf '#!/bin/sh\n[ -n "$HS_AGO" ] && printf "PEER\\t%%s\\n" $(($(date +%%s) - HS_AGO)) || printf "PEER\\t0\\n"\n' > "$T/bin/wg"
# ip: rules of priority 801 and the routes of table 211 in files
cat > "$T/bin/ip" <<'SH'
#!/bin/sh
R=$IPDIR/rules; RT=$IPDIR/rt211
case "$*" in
	"-4 rule show") cat "$R" 2>/dev/null ;;
	"-4 rule del priority 801") grep -q '^801:' "$R" 2>/dev/null || exit 2; sed -i '0,/^801:/{/^801:/d}' "$R" ;;
	"-4 rule add priority 801 "*) shift 5; echo "801: $*" >> "$R" ;;
	"-4 route replace default dev "*" table 211") echo "default dev $6" > "$RT" ;;
	"-4 route flush table 211") rm -f "$RT" ;;
	"-4 route show table main scope link") ;;
esac
exit 0
SH
cat > "$T/bin/nft" <<'SH'
#!/bin/sh
case "$1 $2 $3" in
	"list table inet") cat "$NFTDIR/$4" 2>/dev/null ;;
	"delete table inet") rm "$NFTDIR/$4" 2>/dev/null ;;
	"-f - ") cat > "$NFTDIR/new"; t=$(sed -n 's/^table inet \([a-z0-9_]*\) {.*/\1/p' "$NFTDIR/new"); mv "$NFTDIR/new" "$NFTDIR/$t" ;;
esac
SH
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log IFDIR=$T/if NFTDIR=$T/nft IPDIR=$T
export TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh TRAVELWRT_STATE_DIR=$T/state TRAVELWRT_NFT=nft
export TRAVELWRT_KILLSWITCH=$S/travelwrt-killswitch TRAVELWRT_SPLIT_BIN=$S/travelwrt-split TRAVELWRT_FAILOVER_BIN=/bin/false TRAVELWRT_UCI_SAVEDIR=$T/none
cat > "$UCI_DB" <<'DB'
travelwrt.switch=switch
travelwrt.switch.action=wireguard
travelwrt.switch.interface=wg0
network.lan=interface
network.lan.device=br-lan
network.lan.ipaddr=192.168.8.1/24
network.guest=interface
network.guest.device=br-guest
network.wg0=interface
network.wg0.proto=wireguard
network.wg0.addresses=10.66.0.2/32
firewall.z0=zone
firewall.z0.name=lan
firewall.z0.network=lan
firewall.z1=zone
firewall.z1.name=guest
firewall.z1.network=guest
DB
echo '{"up":true,"l3_device":"sta0","ipv4-address":[{"address":"10.20.30.45","mask":24}]}' > "$T/if/trm_wwan"
echo '{"up":true,"l3_device":"wg0"}' > "$T/if/wg0"
echo on > "$T/state/position"
SP() { sh "$S/travelwrt-split" "$@"; }

eq "$(SP nets)" "10.20.30.0/24" "the network of the uplink, from its address and prefix"
SP apply
eq "$(grep -c '^801:' "$T/rules")" 2 "VPN on: one rule per own network"
has "$(cat "$T/rules")" "801: iif br-lan to 10.20.30.0/24 lookup 211" "the LAN reaches the uplink's network through table 211"
has "$(cat "$T/rules")" "801: iif br-guest to 10.20.30.0/24 lookup 211" "the guest network too"
eq "$(cat "$T/rt211")" "default dev wg0" "table 211: only the tunnel"
has "$(SP status)" '"uplink_net":"vpn","uplink_nets":["10.20.30.0/24"],"uplink_vpn":true' "status: through the VPN"
SP apply
eq "$(grep -c '^801:' "$T/rules")" 2 "a second run adds nothing"
rm -f "$T/rt211"; SP apply
eq "$(cat "$T/rt211" 2>/dev/null)" "default dev wg0" "the tunnel's route comes back after the tunnel was down"

# hotel login: open, the login page in that network is reached directly
echo 999999999 > "$T/state/killswitch-open"; SP apply
eq "$(grep -c '^801:' "$T/rules" 2>/dev/null || true)" 0 "hotel login open: no rules"
[ -f "$T/rt211" ] && fail "hotel login: table 211 emptied" || ok "hotel login: table 211 emptied"
rm "$T/state/killswitch-open"; SP apply
eq "$(grep -c '^801:' "$T/rules")" 2 "hotel login over: through the VPN again"

# another uplink network: the rules follow
echo '{"up":true,"l3_device":"sta0","ipv4-address":[{"address":"192.0.2.77","mask":25}]}' > "$T/if/trm_wwan"; SP apply
has "$(cat "$T/rules")" "to 192.0.2.0/25 lookup 211" "a new uplink network: its rules"
hasnt "$(cat "$T/rules")" "10.20.30.0/24" "the old network's rules are gone"

# VPN off
echo off > "$T/state/position"; SP apply
eq "$(grep -c '^801:' "$T/rules" 2>/dev/null || true)" 0 "VPN off: no rules"
has "$(SP status)" '"uplink_vpn":false' "status: not through the VPN"

# directly, by choice: no rules, and the kill switch lets that network pass
echo on > "$T/state/position"
has "$(SP uplink direct)" '"ok":true' "set: directly"
eq "$(uci -q get travelwrt.switch.uplink_net)" direct "stored"
eq "$(grep -c '^801:' "$T/rules" 2>/dev/null || true)" 0 "directly: no rules"
sh "$S/travelwrt-killswitch" apply
has "$(cat "$T/nft/travelwrt_killswitch")" "ip daddr { 192.0.2.0/25 } accept" "kill switch: the uplink's network may pass"
has "$(SP uplink vpn)" '"ok":true' "set: through the VPN"
sh "$S/travelwrt-killswitch" apply
hasnt "$(cat "$T/nft/travelwrt_killswitch")" "ip daddr" "through the VPN: the kill switch lets nothing pass by address"
eq "$(grep -c '^801:' "$T/rules")" 2 "through the VPN: the rules again"
has "$(SP uplink sideways)" '"error"' "refused: another value"

# without the kill switch: only while the tunnel answers (a login page in that network before it does)
uci set travelwrt.switch.killswitch=0
HS_AGO='' SP apply
eq "$(grep -c '^801:' "$T/rules" 2>/dev/null || true)" 0 "no kill switch, tunnel never answered: directly"
HS_AGO=600 SP apply
eq "$(grep -c '^801:' "$T/rules" 2>/dev/null || true)" 0 "no kill switch, last handshake 10 min ago: directly"
HS_AGO=30 SP apply
eq "$(grep -c '^801:' "$T/rules")" 2 "no kill switch, tunnel answers: through the VPN"
uci set travelwrt.switch.killswitch=1
HS_AGO='' SP apply
eq "$(grep -c '^801:' "$T/rules")" 2 "kill switch on: through the VPN also before the tunnel answers"

# an uplink network that covers an own network: left out, no rule, no pass in the kill switch
echo '{"up":true,"l3_device":"sta0","ipv4-address":[{"address":"192.168.20.5","mask":16}]}' > "$T/if/trm_wwan"
eq "$(SP nets)" "" "192.168.0.0/16 covers the LAN: left out"
SP apply
eq "$(grep -c '^801:' "$T/rules" 2>/dev/null || true)" 0 "no rule for it"
echo '{"up":true,"l3_device":"sta0","ipv4-address":[{"address":"10.1.2.3","mask":8}]}' > "$T/if/trm_wwan"
eq "$(SP nets)" "" "10.0.0.0/8 covers the tunnel's address: left out"
uci set travelwrt.switch.uplink_net=direct
sh "$S/travelwrt-killswitch" apply
hasnt "$(cat "$T/nft/travelwrt_killswitch")" "ip daddr" "direct: the kill switch lets no own network pass"
exit $FAIL
