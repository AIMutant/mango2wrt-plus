#!/bin/sh
# Tests for the plain DNS default (#85): uci-defaults 44-mg1300-dns.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT=$ROOT/rootfs/etc/uci-defaults/44-mg1300-dns
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"; chmod +x "$T/bin/uci"
printf '#!/bin/sh\necho "hdp $1" >> "$UCI_LOG"\n' > "$T/hdp"; chmod +x "$T/hdp"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log MG1300_HDP_INITD=$T/hdp
get() { uci -q get "$1"; }
run() { : > "$UCI_LOG"; sh "$SCRIPT"; }

# a router where the proxy ran: dnsmasq switched to it, backups of the old values
cat > "$UCI_DB" <<'DB'
dhcp.cfg01411c=dnsmasq
dhcp.cfg01411c.domain=lan
dhcp.cfg01411c.noresolv=1
dhcp.cfg01411c.doh_backup_noresolv=-1
dhcp.cfg01411c.server=/mask.icloud.com/
dhcp.cfg01411c.server=/mask-h2.icloud.com/
dhcp.cfg01411c.server=/use-application-dns.net/
dhcp.cfg01411c.server=127.0.0.1#5053
dhcp.cfg01411c.server=127.0.0.1#5054
dhcp.cfg01411c.server=/home.example/192.0.2.53
dhcp.cfg01411c.doh_backup_server=
dhcp.cfg01411c.doh_backup_server=/home.example/192.0.2.53
mg1300.switch=switch
DB
run
grep -q "hdp disable" "$UCI_LOG" && ok "https-dns-proxy disabled" || fail "https-dns-proxy disabled"
eq "$(get dhcp.cfg01411c.noresolv)" "" "noresolv removed: the uplink's DNS is used again"
eq "$(get dhcp.cfg01411c.server)" "/home.example/192.0.2.53" "proxy entries removed, own entry kept"
eq "$(get dhcp.cfg01411c.doh_backup_noresolv)" "" "backup of noresolv removed"
eq "$(get dhcp.cfg01411c.doh_backup_server)" "" "backup of the servers removed"
eq "$(get dhcp.cfg01411c.domain)" lan "other dnsmasq options untouched"
eq "$(get mg1300.defaults.dns)" 1 "marker set"
grep -q "commit dhcp" "$UCI_LOG" && ok "dhcp committed" || fail "dhcp committed"

# done once: switched on again by the user, it stays on
uci set dhcp.cfg01411c.noresolv=1
run
eq "$(get dhcp.cfg01411c.noresolv)" 1 "second run leaves the user's choice"
[ -s "$UCI_LOG" ] && fail "second run does nothing" || ok "second run does nothing"

# noresolv was set before the proxy: restored to that value
cat > "$UCI_DB" <<'DB'
dhcp.cfg01411c=dnsmasq
dhcp.cfg01411c.noresolv=1
dhcp.cfg01411c.doh_backup_noresolv=0
dhcp.cfg01411c.server=127.0.0.1#5053
dhcp.cfg01411c.doh_backup_server=192.0.2.1
DB
run
eq "$(get dhcp.cfg01411c.noresolv)" 0 "noresolv restored to the value before the proxy"
eq "$(get dhcp.cfg01411c.server)" 192.0.2.1 "own upstream server restored"

# fresh install: the proxy never ran, dnsmasq stays as it is
cat > "$UCI_DB" <<'DB'
dhcp.cfg01411c=dnsmasq
dhcp.cfg01411c.domain=lan
DB
run
eq "$(get dhcp.cfg01411c.noresolv)" "" "fresh install: noresolv not set"
eq "$(get dhcp.cfg01411c.server)" "" "fresh install: no servers added"
grep -q "hdp disable" "$UCI_LOG" && ok "fresh install: proxy disabled" || fail "fresh install: proxy disabled"

exit $FAIL
