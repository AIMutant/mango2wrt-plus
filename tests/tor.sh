#!/bin/sh
# Tests for rootfs/usr/sbin/mg1300-tor with stand-ins for uci, nft, ip and the kill switch
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/rootfs/usr/sbin/mg1300-tor
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { printf '%s' "$1" | grep -qF -- "$2" && ok "$3" || fail "$3"; }
hasnt(){ printf '%s' "$1" | grep -qF -- "$2" && fail "$3" || ok "$3"; }

mkdir -p "$T/bin" "$T/state" "$T/run"; : > "$T/uci"; : > "$T/nft.log"
cat > "$T/bin/uci" <<'X'
#!/bin/sh
[ "$1" = -q ] && shift
case $1 in
	get) v=$(sed -n "s/^$2=//p" "$UCI" | tail -n 1); [ -n "$v" ] || exit 1; echo "$v" ;;
	set) echo "$2" >> "$UCI" ;;
esac
X
cat > "$T/bin/nft" <<'X'
#!/bin/sh
case $1 in
	-f) cat > "$NFT_LOG"; : > "$NFT_LOG.active" ;;
	list) [ -e "$NFT_LOG.active" ] ;;
	delete) rm -f "$NFT_LOG.active" ;;
esac
X
printf '#!/bin/sh\necho "\\"br-lan\\", \\"br-guest\\""\n' > "$T/bin/killswitch"
printf '#!/bin/sh\ncase $* in *br-lan*) echo "3: br-lan inet 192.0.2.1/24 x";; *br-guest*) echo "4: br-guest inet 198.51.100.1/24 x";; esac\n' > "$T/bin/ip"
printf '#!/bin/sh\necho 52\n' > "$T/bin/id"
printf '#!/bin/sh\necho "$*" >> "$INITLOG"\n' > "$T/bin/initd"
printf '#!/bin/sh\n:\n' > "$T/bin/logger"
printf '#!/bin/sh\nexit 1\n' > "$T/bin/pidof"
chmod +x "$T"/bin/*
: > "$T/conntrack"
run() {
	PATH=$T/bin:$PATH UCI=$T/uci NFT_LOG=$T/nft.log INITLOG=$T/init.log MG1300_NFT=$T/bin/nft MG1300_STATE_DIR=$T/state \
		MG1300_TOR_RUN=$T/run MG1300_TOR_DATA=$T/data MG1300_TOR_INITD=$T/bin/initd MG1300_KILLSWITCH=$T/bin/killswitch \
		MG1300_TOR_TORRC=$T/torrc MG1300_TOR_FWFILE=$T/fw/30.nft MG1300_CONNTRACK=$T/conntrack MG1300_UCI_SAVEDIR=$T/saved sh "$S" "$@"
}

has "$(run status)" "tor: off" "off after the install"
run on >/dev/null 2>&1 && fail "on without a purpose is refused" || ok "on without a purpose is refused"
run on nonsense >/dev/null 2>&1 && fail "unknown purpose is refused" || ok "unknown purpose is refused"
[ ! -s "$T/nft.log" ] && ok "and nothing changed" || fail "and nothing changed"
has "$(run on anonymity)" "Tor Browser" "the risk of the purpose is shown"
R=$(cat "$T/nft.log")
has "$R" 'iifname { "br-lan", "br-guest" } meta nfproto ipv4 meta l4proto tcp redirect to :9040' "TCP of the devices goes to Tor"
has "$R" "udp dport 53 redirect to :9053" "DNS goes to Tor"
has "$R" 'oifname != { "br-lan", "br-guest" } counter reject' "everything else is rejected"
has "$R" "meta nfproto ipv6 meta l4proto { tcp, udp } th dport 53 counter reject" "no DNS past Tor over IPv6"
has "$R" "192.168.0.0/16" "the router and local networks are not redirected"
hasnt "$R" "chain output" "without VPN the way out of Tor is not restricted"
has "$(cat "$T/init.log")" "restart" "Tor is started after the rules"
C=$(run torrc)
has "$C" "TransPort 192.0.2.1:9040" "Tor listens in the LAN"
has "$C" "DNSPort 198.51.100.1:9053" "and in the guest network"
has "$C" "SocksPort 0" "no open proxy"
hasnt "$C" "0.0.0.0" "nothing listens on all addresses"
has "$(run status)" "not running (devices are blocked)" "status says when Tor is not running"
has "$(run status json)" '"enabled":true,"running":false,"bootstrap":0,"blocking":true,"vpn":false,"purpose":"anonymity"' "status as JSON"

echo "network.wg0.proto=wireguard" >> "$T/uci"; echo on > "$T/state/position"
run apply >/dev/null
has "$(cat "$T/nft.log")" 'meta skuid 52 oifname != { "lo", "wg0", "br-lan", "br-guest" } counter reject' "with VPN Tor only leaves through the tunnel"

R=$(cat "$T/nft.log")
[ "$R" = "$(cat "$T/fw/30.nft")" ] && ok "the rules are part of fw4's ruleset too (firewall restart)" || fail "fw4 include"
has "$R" 'ip daddr { 192.0.2.1, 198.51.100.1 } return' "the router's own addresses stay reachable, also inside Tor's .onion range"
has "$R" 'iifname != { "lo", "br-lan", "br-guest" } meta l4proto { tcp, udp } th dport 53 counter reject' "no DNS for other networks"
[ "$(cat "$T/conntrack")" = f ] && ok "open connections are ended" || fail "open connections are ended"
run torrc > "$T/torrc"; : > "$T/init.log"; run apply >/dev/null
[ ! -s "$T/init.log" ] && ok "same networks: Tor is left alone" || fail "same networks: Tor is left alone"
echo old > "$T/torrc"; run apply >/dev/null
has "$(cat "$T/init.log")" "reload" "another network: Tor is reloaded"

: > "$T/state/position"
has "$(run rules)" "meta skuid 52" "switch not read yet (boot): Tor only through the tunnel"
run apply >/dev/null
echo "network.wg0.proto=" >> "$T/uci"; mkdir -p "$T/saved"; echo x > "$T/saved/network"
has "$(run rules)" "meta skuid 52" "VPN import in progress: the restriction stays"
: > "$T/saved/network"; echo "network.wg0.proto=wireguard" >> "$T/uci"; echo off > "$T/state/position"
hasnt "$(run rules)" "meta skuid" "VPN switched off: no restriction"

run off >/dev/null
[ ! -e "$T/nft.log.active" ] && ok "off removes the rules" || fail "off removes the rules"
[ ! -e "$T/fw/30.nft" ] && ok "off removes the fw4 include" || fail "off removes the fw4 include"
has "$(cat "$T/init.log")" "disable" "off stops the service"

# a new image without the package, Tor was on: the kill switch blocks instead
echo "mg1300.tor.enabled=1" >> "$T/uci"; : > "$T/nft.log"
PATH=$T/bin:$PATH UCI=$T/uci NFT_LOG=$T/nft.log MG1300_NFT=$T/bin/nft MG1300_STATE_DIR=$T/state MG1300_TOR_BIN=$T/no-such-file \
	sh "$ROOT/rootfs/usr/sbin/mg1300-killswitch" apply >/dev/null 2>&1
has "$(cat "$T/nft.log")" 'oifname != { "br-lan" } counter reject' "package gone but Tor was on: devices are blocked"
exit $FAIL
