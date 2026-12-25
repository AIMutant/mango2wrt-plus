#!/bin/sh
# Tests for the kill switch (#67) and the VPN backend of the dashboard (#69):
# travelwrt-killswitch, the ubus object "travelwrt" and the hook in travelwrt-switch.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/travelwrt-killswitch
RPC=$ROOT/rootfs/usr/libexec/rpcd/travelwrt
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin" "$T/state" "$T/if"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
# nft: one table in a file; "-f -" loads it, every load is counted
cat > "$T/bin/nft" <<'SH'
#!/bin/sh
case "$1 $2 $3" in
	"list table inet") [ -f "$NFT_TABLE" ] && cat "$NFT_TABLE" ;;
	"delete table inet") [ -f "$NFT_TABLE" ] && rm -f "$NFT_TABLE" ;;
	"-f - ") cat > "$NFT_TABLE"; echo load >> "$NFT_LOG" ;;
	*) exit 1 ;;
esac
SH
# ifstatus: JSON from $T/if/IFACE
printf '#!/bin/sh\n[ -f "$IFDIR/$1" ] && cat "$IFDIR/$1"\n' > "$T/bin/ifstatus"
printf '#!/bin/sh\n:\n' > "$T/bin/logger"
cat > "$T/bin/wg" <<'SH'
#!/bin/sh
case $3 in
	latest-handshakes) printf 'K1\t%s\nK2\t0\n' "$(( $(date +%s) - 42 ))" ;;
	transfer) printf 'K1\t1000\t200\nK2\t24\t56\n' ;;
esac
SH
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log NFT_TABLE=$T/table NFT_LOG=$T/nftlog IFDIR=$T/if
export TRAVELWRT_STATE_DIR=$T/state TRAVELWRT_KILLSWITCH=$BIN TRAVELWRT_UCI_SAVEDIR=$T/uci-changes TRAVELWRT_DNS_BIN=/nonexistent
cat > "$UCI_DB" <<'DB'
travelwrt.switch=switch
travelwrt.switch.action=wireguard
travelwrt.switch.interface=wg0
network.wg0=interface
network.wg0.proto=wireguard
firewall.@zone[0]=zone
firewall.@zone[0].name=lan
firewall.@zone[0].network=lan
firewall.@zone[1]=zone
firewall.@zone[1].name=wan
firewall.@zone[1].network=wan
DB
echo '{"up":true,"l3_device":"br-lan"}' > "$T/if/lan"
echo '{"up":true,"pending":false,"l3_device":"wg0"}' > "$T/if/wg0"
ks() { sh "$BIN" "$@"; }
J() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

echo off > "$T/state/position"
ks apply
[ -f "$NFT_TABLE" ] && fail "switch off: nothing blocked" || ok "switch off: nothing blocked"
eq "$(ks status)" "kill switch: off (switch is off)" "status off"

echo on > "$T/state/position"
ks apply
grep -q 'iifname { "br-lan" } oifname != { "wg0", "br-lan" }' "$NFT_TABLE" && ok "switch on: LAN only to the tunnel (and the LAN)" || fail "switch on: rule ($(cat "$NFT_TABLE"))"
grep -q "type filter hook forward" "$NFT_TABLE" && ok "forward hook" || fail "forward hook"
grep -q "table inet travelwrt_killswitch" "$NFT_TABLE" && ok "inet table: IPv4 and IPv6" || fail "inet table"
grep -q "reject" "$NFT_TABLE" && ok "rejected, not silently dropped" || fail "rejected"
eq "$(ks status)" "kill switch: on, clients only through the tunnel" "status blocking"
ks apply; ks apply
eq "$(wc -l < "$NFT_LOG")" 1 "applied every few seconds: loaded once"

# no VPN set up (fresh install, or removed while the switch is on): nothing to wait for (#84)
cp "$UCI_DB" "$T/db.keep"
grep -v '^network\.wg0' "$T/db.keep" > "$UCI_DB"
# but in the middle of a VPN import (tunnel deleted, not committed yet): the block stays (#136)
mkdir -p "$T/uci-changes"; echo "-network.wg0" > "$T/uci-changes/network"
ks apply
[ -f "$NFT_TABLE" ] && ok "tunnel gone only in uncommitted changes: block stays" || fail "tunnel gone only in uncommitted changes: block stays"
rm -f "$T/uci-changes/network"
ks apply
[ -f "$NFT_TABLE" ] && fail "no VPN set up: block lifted" || ok "no VPN set up: block lifted"
eq "$(ks status)" "kill switch: off (no VPN set up)" "status: no VPN set up"
eq "$(ks status json | J "d['state'], d['tunnel']")" "off False" "status json: no tunnel"
printf 'network.wg0=interface\nnetwork.wg0.proto=dhcp\n' >> "$UCI_DB"
ks apply
[ -f "$NFT_TABLE" ] && fail "switch interface not WireGuard: no block" || ok "switch interface not WireGuard: no block"
cp "$T/db.keep" "$UCI_DB"
ks apply
[ -f "$NFT_TABLE" ] && ok "VPN back: blocking again" || fail "VPN back: blocking again"
echo load > "$NFT_LOG"   # as before this block: one load

# a guest zone and another tunnel device
printf 'firewall.@zone[2]=zone\nfirewall.@zone[2].name=guest\nfirewall.@zone[2].network=guest\n' >> "$UCI_DB"
echo '{"up":true,"l3_device":"br-guest"}' > "$T/if/guest"
ks apply
grep -q 'iifname { "br-lan", "br-guest" } oifname != { "wg0", "br-lan", "br-guest" }' "$NFT_TABLE" && ok "guest network blocked too" || fail "guest network ($(grep iifname "$NFT_TABLE"))"
eq "$(wc -l < "$NFT_LOG")" 2 "a change is loaded"

# hotel login
ks open 5 >/dev/null
[ -f "$NFT_TABLE" ] && fail "open: clients may go out" || ok "open: clients may go out"
eq "$(ks status json | J "d['state']")" open "status open"
left=$(ks status json | J "d['open_left']"); [ "$left" -gt 290 ] && [ "$left" -le 300 ] && ok "open for 5 minutes" || fail "open for 5 minutes ($left)"
ks apply
[ -f "$NFT_TABLE" ] && fail "still open on the next apply" || ok "still open on the next apply"
echo 1 > "$T/state/killswitch-open"
ks apply
[ -f "$NFT_TABLE" ] && ok "time is up: blocked again" || fail "time is up: blocked again"
ks open 3 >/dev/null; ks close
[ -f "$NFT_TABLE" ] && ok "close ends it early" || fail "close ends it early"
for m in 0 61 x; do ks open "$m" >/dev/null 2>&1 && fail "open $m refused" || ok "open $m refused"; done
[ -f "$NFT_TABLE" ] && ok "refused open keeps blocking" || fail "refused open keeps blocking"

# switched off in the settings, or the switch does nothing
uci set travelwrt.switch.killswitch=0; ks apply
[ -f "$NFT_TABLE" ] && fail "killswitch=0: nothing blocked" || ok "killswitch=0: nothing blocked"
eq "$(ks status)" "kill switch: off (disabled in travelwrt.switch.killswitch)" "status disabled"
uci set travelwrt.switch.killswitch=1; uci set travelwrt.switch.action=none; ks apply
[ -f "$NFT_TABLE" ] && fail "action none: nothing blocked" || ok "action none: nothing blocked"
uci set travelwrt.switch.action=wireguard

# the switch daemon: blocks at once when the switch goes on, unblocks when it goes off
echo off > "$T/state/position"; ks apply
printf '#!/bin/sh\n:\n' > "$T/bin/ifdown"; printf '#!/bin/sh\n:\n' > "$T/bin/ping"; chmod +x "$T/bin/ifdown" "$T/bin/ping"
sh "$ROOT/rootfs/usr/sbin/travelwrt-switch" event pressed
[ -f "$NFT_TABLE" ] && ok "switch event on: blocked at once" || fail "switch event on: blocked at once"
sh "$ROOT/rootfs/usr/sbin/travelwrt-switch" event released
[ -f "$NFT_TABLE" ] && fail "switch event off: open at once" || ok "switch event off: open at once"
grep -q "killswitch" "$ROOT/rootfs/usr/sbin/travelwrt-switch" && sed -n '/^cmd_watch/,/^}/p' "$ROOT/rootfs/usr/sbin/travelwrt-switch" | grep -q killswitch && ok "the watch loop applies it" || fail "the watch loop applies it"

# ubus object travelwrt
echo on > "$T/state/position"; echo "switch on, wg0 is up or starting" > "$T/state/last"; ks apply
sh "$RPC" list | python3 -c "import json,sys; json.load(sys.stdin)" && ok "rpcd list is JSON" || fail "rpcd list is JSON"
v=$(echo '{}' | sh "$RPC" call vpn)
eq "$(echo "$v" | J "(d['position'], d['up'], d['interface'], d['configured'])")" "('on', True, 'wg0', True)" "vpn: position, tunnel up"
age=$(echo "$v" | J "d['handshake_age']"); [ "$age" -ge 42 ] && [ "$age" -le 45 ] && ok "vpn: newest handshake" || fail "vpn: newest handshake ($age)"
eq "$(echo "$v" | J "(d['rx_bytes'], d['tx_bytes'])")" "(1024, 256)" "vpn: traffic of all peers"
eq "$(echo "$v" | J "d['killswitch']['state']")" blocking "vpn: kill switch state"
eq "$(echo "$v" | J "d['note']")" "switch on, wg0 is up or starting" "vpn: last message"
r=$(echo '{"action":"open","minutes":2}' | sh "$RPC" call killswitch)
eq "$(echo "$r" | J "(d['ok'], d['killswitch']['state'])")" "(True, 'open')" "rpcd: open for the hotel login"
r=$(echo '{"action":"close"}' | sh "$RPC" call killswitch)
eq "$(echo "$r" | J "d['killswitch']['state']")" blocking "rpcd: close"
r=$(echo '{"action":"rm -rf"}' | sh "$RPC" call killswitch); echo "$r" | grep -q error && ok "rpcd: unknown action refused" || fail "rpcd: unknown action refused"
r=$(echo '{"action":"open","minutes":"5;reboot"}' | sh "$RPC" call killswitch)
eq "$(echo "$r" | J "d['killswitch']['open_left'] > 290")" True "rpcd: odd minutes become the default"

# the tunnel without the slide switch (#127): the override counts like the switch, moving it ends it
export TRAVELWRT_SWITCH_BIN=$T/switch
printf '#!/bin/sh\nexec sh "%s" "$@"\n' "$ROOT/rootfs/usr/sbin/travelwrt-switch" > "$T/switch"; chmod +x "$T/switch"
ov() { echo "{\"state\":\"$1\"}" | sh "$RPC" call override; }
vpn() { echo '{}' | sh "$RPC" call vpn | J "(d['override'], d['switch'], d['position'])"; }
rm -f "$T/state/override"; echo on > "$T/state/position"; ks close >/dev/null
ov off >/dev/null; eq "$(vpn)" "(True, 'on', 'off')" "override off: the switch still says on"
[ -f "$NFT_TABLE" ] && fail "override off: kill switch open" || ok "override off: kill switch open"
ov clear >/dev/null; eq "$(vpn)" "(False, 'on', 'on')" "override cleared: the switch decides"
[ -f "$NFT_TABLE" ] && ok "override cleared: blocked again" || fail "override cleared: blocked again"
ov off >/dev/null; ov on >/dev/null; eq "$(vpn)" "(False, 'on', 'on')" "override to what the switch says: none left"
sh "$T/switch" event released; ov on >/dev/null; eq "$(vpn)" "(True, 'off', 'on')" "override on"
[ -f "$NFT_TABLE" ] && ok "override on: blocked at once" || fail "override on: blocked at once"
sh "$T/switch" event released; eq "$(vpn)" "(False, 'off', 'off')" "moving the switch ends the override"
ov 'on;reboot' | grep -q '"error"' && ok "override: unknown state refused" || fail "override: unknown state refused"
cp "$UCI_DB" "$T/db.full"; grep -v '^network' "$T/db.full" > "$UCI_DB"
ov on | grep -q "no VPN set up" && ok "override without a VPN refused" || fail "override without a VPN refused"
cp "$T/db.full" "$UCI_DB"

exit $FAIL
