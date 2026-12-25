#!/bin/sh
# Tests for the plain DNS default (#85): uci-defaults 44-travelwrt-dns.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT=$ROOT/rootfs/etc/uci-defaults/44-travelwrt-dns
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"; chmod +x "$T/bin/uci"
# https-dns-proxy stand-in: "enabled" answers from $T/hdp_on
printf '#!/bin/sh\necho "hdp $1" >> "$UCI_LOG"\n[ "$1" = enabled ] && { [ -f "%s/hdp_on" ]; exit; }\nexit 0\n' "$T" > "$T/hdp"; chmod +x "$T/hdp"
export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log TRAVELWRT_HDP_INITD=$T/hdp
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
travelwrt.switch=switch
DB
run
grep -q "hdp disable" "$UCI_LOG" && ok "https-dns-proxy disabled" || fail "https-dns-proxy disabled"
eq "$(get dhcp.cfg01411c.noresolv)" "" "noresolv removed: the uplink's DNS is used again"
eq "$(get dhcp.cfg01411c.server)" "/home.example/192.0.2.53" "proxy entries removed, own entry kept"
eq "$(get dhcp.cfg01411c.doh_backup_noresolv)" "" "backup of noresolv removed"
eq "$(get dhcp.cfg01411c.doh_backup_server)" "" "backup of the servers removed"
eq "$(get dhcp.cfg01411c.domain)" lan "other dnsmasq options untouched"
eq "$(get travelwrt.defaults.dns)" 1 "marker set"
grep -q "commit dhcp" "$UCI_LOG" && ok "dhcp committed" || fail "dhcp committed"

eq "$(get dhcp.cfg01411c.resolvfile)" /tmp/resolv.conf.d/resolv.conf.travelwrt "dnsmasq reads the file of travelwrt-dns (#104)"
eq "$(get travelwrt.defaults.dns_vpn)" 1 "marker of part 2 set"

# done once: switched on again by the user, it stays on
uci set dhcp.cfg01411c.noresolv=1
cp "$UCI_DB" "$T/db.before"
run
eq "$(get dhcp.cfg01411c.noresolv)" 1 "second run leaves the user's choice"
cmp -s "$UCI_DB" "$T/db.before" && ok "second run changes nothing" || fail "second run changes nothing"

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

# a router where part 1 ran in rc6 but the proxy left no backup: its entries stayed (#104)
cat > "$UCI_DB" <<'DB'
dhcp.cfg01411c=dnsmasq
dhcp.cfg01411c.resolvfile=/tmp/resolv.conf.d/resolv.conf.auto
dhcp.cfg01411c.server=/mask.icloud.com/
dhcp.cfg01411c.server=/mask-h2.icloud.com/
dhcp.cfg01411c.server=/use-application-dns.net/
dhcp.cfg01411c.server=127.0.0.1#5053
dhcp.cfg01411c.server=127.0.0.1#5054
dhcp.cfg01411c.server=/home.example/192.0.2.53
dhcp.cfg01411c.doh_server=127.0.0.1#5053
dhcp.cfg01411c.doh_server=127.0.0.1#5054
travelwrt.defaults=defaults
travelwrt.defaults.dns=1
DB
run
eq "$(get dhcp.cfg01411c.server)" "/home.example/192.0.2.53" "rc6 router: proxy listeners and canaries removed, own entry kept"
eq "$(get dhcp.cfg01411c.doh_server)" "" "rc6 router: doh_server removed"
eq "$(get dhcp.cfg01411c.resolvfile)" /tmp/resolv.conf.d/resolv.conf.travelwrt "rc6 router: dnsmasq reads the file of travelwrt-dns"
grep -q "hdp disable" "$UCI_LOG" && fail "rc6 router: part 1 not repeated" || ok "rc6 router: part 1 not repeated"

# the user switched the proxy on again: its entries stay; an own resolv file stays
cat > "$UCI_DB" <<'DB'
dhcp.cfg01411c=dnsmasq
dhcp.cfg01411c.resolvfile=/etc/my-resolv.conf
dhcp.cfg01411c.server=127.0.0.1#5053
travelwrt.defaults=defaults
travelwrt.defaults.dns=1
DB
touch "$T/hdp_on"; run; rm -f "$T/hdp_on"
eq "$(get dhcp.cfg01411c.server)" "127.0.0.1#5053" "proxy switched on again: its entries stay"
eq "$(get dhcp.cfg01411c.resolvfile)" /etc/my-resolv.conf "an own resolv file stays"

# only the proxy's own listeners go; another local resolver stays (#136)
cat > "$UCI_DB" <<'DB'
dhcp.cfg01411c=dnsmasq
dhcp.cfg01411c.server=127.0.0.1#5053
dhcp.cfg01411c.server=::1#5054
dhcp.cfg01411c.server=127.0.0.1#5055
dhcp.cfg01411c.server=127.0.0.1#5453
dhcp.cfg01411c.server=::1#53535
dhcp.cfg01411c.server=/use-application-dns.net/
https-dns-proxy.inst1=https-dns-proxy
https-dns-proxy.inst1.listen_port=5055
travelwrt.defaults=defaults
travelwrt.defaults.dns=1
DB
run
eq "$(get dhcp.cfg01411c.server)" "127.0.0.1#5453 ::1#53535" "proxy's ports (5053, 5054, its configured 5055) removed, a local resolver on other ports stays"

# part 3 (#136): the router's own lookups through dnsmasq; internal domains from a servers file
cat > "$UCI_DB" <<'DB'
dhcp.cfg01411c=dnsmasq
dhcp.cfg01411c.resolvfile=/tmp/resolv.conf.d/resolv.conf.travelwrt
dhcp.cfg01411c.server=/corp.example/10.66.0.1
dhcp.cfg01411c.server=/corp.example/192.0.2.7
dhcp.cfg01411c.server=/other.example/10.66.0.1
dhcp.cfg01411c.rebind_domain=corp.example
network.wg0=interface
network.wg0.dns=10.66.0.1 10.66.0.2
travelwrt.switch=switch
travelwrt.switch.vpn_domains=corp.example
travelwrt.defaults=defaults
travelwrt.defaults.dns=1
travelwrt.defaults.dns_vpn=1
DB
run
eq "$(get dhcp.cfg01411c.localuse)" 1 "part 3: the router's own lookups through dnsmasq"
eq "$(get dhcp.cfg01411c.serversfile)" /tmp/resolv.conf.d/travelwrt.servers "part 3: dnsmasq reads the servers file of travelwrt-dns"
eq "$(get dhcp.cfg01411c.server)" "/corp.example/192.0.2.7 /other.example/10.66.0.1" "part 3: only the VPN setup's own domain entry moves to run time"
eq "$(get dhcp.cfg01411c.rebind_domain)" corp.example "part 3: private answers for the domain stay allowed"
eq "$(get travelwrt.defaults.dns_local)" 1 "marker of part 3 set"
uci set dhcp.cfg01411c.localuse=0; uci -q delete travelwrt.defaults.dns_local; run
eq "$(get dhcp.cfg01411c.localuse)" 0 "part 3: localuse set by you stays"
# an own resolv file: left alone
cat > "$UCI_DB" <<'DB'
dhcp.cfg01411c=dnsmasq
dhcp.cfg01411c.resolvfile=/etc/my-resolv.conf
travelwrt.defaults=defaults
travelwrt.defaults.dns=1
travelwrt.defaults.dns_vpn=1
DB
run
eq "$(get dhcp.cfg01411c.localuse)$(get dhcp.cfg01411c.serversfile)" "" "part 3: an own resolv file: nothing set"

exit $FAIL
