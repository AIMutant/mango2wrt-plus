#!/bin/sh
# Tests for the tunnel's DNS while it is up (#104): mg1300-dns and its hotplug hook.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/mg1300-dns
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
export MG1300_RESOLV_AUTO=$T/auto MG1300_RESOLV_OUT=$T/out
servers() { sed -n 's/^nameserver //p' "$T/out" | tr '\n' ' '; }
sync() { sh "$BIN" sync; }

cat > "$UCI_DB" <<'DB'
mg1300.switch=switch
mg1300.switch.action=wireguard
mg1300.switch.interface=wg0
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
uci set mg1300.switch.vpn_dns=0; sync
eq "$(servers)" "192.0.2.53 192.0.2.54 10.66.0.1 " "vpn_dns 0: netifd's list"
uci set mg1300.switch.vpn_dns=1; uci set mg1300.switch.action=none; sync
eq "$(servers)" "192.0.2.53 192.0.2.54 10.66.0.1 " "switch without tunnel: netifd's list"
uci set mg1300.switch.action=wireguard
# another tunnel interface
uci set mg1300.switch.interface=vpn1; echo '{"up":true,"dns-server":["10.70.0.1"]}' > "$T/if/vpn1"; sync
eq "$(servers)" "10.70.0.1 " "the interface named in mg1300.switch"
# no interface file at all
rm -f "$T/if/vpn1"; sync
eq "$(servers)" "192.0.2.53 192.0.2.54 10.66.0.1 " "unknown interface: netifd's list"
grep -q '^# mg1300-dns:' "$T/out" && ok "file says why" || fail "file says why"

# wiring
grep -q 'mg1300-dns sync' "$ROOT/rootfs/etc/hotplug.d/iface/26-mg1300-dns" && ok "hotplug: every interface change" || fail "hotplug"
grep -q '^		dnssync$' "$ROOT/rootfs/usr/sbin/mg1300-switch" && ok "switch daemon: every loop" || fail "switch daemon loop"
grep -q 'resolv.conf.mg1300' "$ROOT/rootfs/etc/uci-defaults/44-mg1300-dns" && ok "dnsmasq pointed at the file" || fail "dnsmasq resolvfile"

exit $FAIL
