#!/bin/sh
# Tests for the uplink failover (#63): travelwrt-failover sync/status, its hotplug hook and the
# mwan3 defaults, with stand-ins for ip, ifstatus, jsonfilter, wg and uci.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/travelwrt-failover
DEFAULTS=$ROOT/rootfs/etc/uci-defaults/46-travelwrt-failover
HOOK=$ROOT/rootfs/etc/hotplug.d/iface/25-travelwrt-failover
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin" "$T/if" "$T/track"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
# ifstatus IFACE: "key=value" lines from $T/if/IFACE, nothing if the interface does not exist
cat > "$T/bin/ifstatus" <<'SH'
#!/bin/sh
[ -f "$IFDIR/$1" ] && cat "$IFDIR/$1"
SH
# jsonfilter -e EXPR: the expressions travelwrt-failover uses, on that format
cat > "$T/bin/jsonfilter" <<'SH'
#!/bin/sh
case $2 in
	@.up) k=up ;; @.l3_device) k=dev ;; *nexthop) k=gw ;; *) exit 1 ;;
esac
sed -n "s/^$k=//p"
SH
# wg show DEV endpoints
cat > "$T/bin/wg" <<'SH'
#!/bin/sh
[ -f "$WG_EP" ] && cat "$WG_EP"
SH
# ip: a routing table in $ROUTES, lines "dst via gw dev d proto p metric m"
cat > "$T/bin/ip" <<'SH'
#!/bin/sh
fam=4
case $1 in -4) shift ;; -6) fam=6; shift ;; esac
# rules in $RULES: "FAM PRIO DEV" (#111)
if [ "$1" = rule ]; then
	cmd=$2; shift 2; prio=""; dev=""
	while [ $# -gt 0 ]; do case $1 in priority) prio=$2; shift ;; oif) dev=$2; shift ;; esac; shift; done
	touch "$RULES"
	case $cmd in
		show) awk -v f="$fam" '$1 == f { printf "%s:\tfrom all oif %s lookup main\n", $2, $3 }' "$RULES" ;;
		add) echo "$fam $prio $dev" >> "$RULES"; echo "rule add -$fam $prio $dev" >> "$IPLOG" ;;
		del) n=$(awk -v f="$fam" -v p="$prio" -v d="$dev" '$1 == f && $2 == p && (d == "" || $3 == d)' "$RULES" | head -n 1)
			[ -n "$n" ] || exit 2
			grep -vxF "$n" "$RULES" > "$RULES.n"; mv "$RULES.n" "$RULES"; echo "rule del -$fam $n" >> "$IPLOG" ;;
	esac
	exit 0
fi
[ "$1" = route ] || exit 1
cmd=$2; shift 2
dst=""; via=""; dev=""; proto=boot; metric=0
while [ $# -gt 0 ]; do
	case $1 in via) via=$2; shift ;; dev) dev=$2; shift ;; proto) proto=$2; shift ;; metric) metric=$2; shift ;; *) dst=$1 ;; esac
	shift
done
touch "$ROUTES"
line() { echo "$dst${via:+ via $via} dev $dev proto $proto metric $metric"; }
case $cmd in
	show)
		if [ -n "$dst" ]; then awk -v d="$dst" '$1 == d' "$ROUTES"
		else awk -v p="$proto" '{ for (i = 1; i < NF; i++) if ($i == "proto" && $(i + 1) == p) { $i = ""; $(i + 1) = ""; print; next } }' "$ROUTES" | tr -s ' '; fi ;;
	replace)
		awk -v d="$dst" -v m="$metric" '!($1 == d && $NF == m)' "$ROUTES" > "$ROUTES.n"; mv "$ROUTES.n" "$ROUTES"; line >> "$ROUTES"
		echo "replace $(line)" >> "$IPLOG" ;;
	del)
		n=$(awk -v d="$dst" -v p="$proto" -v m="$metric" '$1 == d && index($0, " proto " p " ") && $NF == m' "$ROUTES" | wc -l)
		[ "$n" -gt 0 ] || exit 2
		awk -v d="$dst" -v p="$proto" -v m="$metric" '!($1 == d && index($0, " proto " p " ") && $NF == m)' "$ROUTES" > "$ROUTES.n"; mv "$ROUTES.n" "$ROUTES"
		echo "del $dst" >> "$IPLOG" ;;
	flush)
		awk -v p="$proto" '!index($0, " proto " p " ")' "$ROUTES" > "$ROUTES.n"; mv "$ROUTES.n" "$ROUTES"; echo "flush $proto" >> "$IPLOG" ;;
esac
SH
printf '#!/bin/sh\n:\n' > "$T/bin/logger"
printf '#!/bin/sh\n:\n' > "$T/bin/flock"
printf '#!/bin/sh\necho "mwan3 $1" >> "$UCI_LOG"\n' > "$T/mwan3"
chmod +x "$T/bin/"* "$T/mwan3"

export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log IFDIR=$T/if WG_EP=$T/ep ROUTES=$T/routes IPLOG=$T/iplog RULES=$T/rules
export TRAVELWRT_MWAN3TRACK_DIR=$T/track TRAVELWRT_MWAN3_INITD=$T/mwan3 TRAVELWRT_FAILOVER_LOCK=$T/lock TRAVELWRT_MWAN3_CONF=$T/mwan3.conf
printf 'travelwrt.switch=switch\ntravelwrt.switch.interface=wg0\n' > "$UCI_DB"

EP=203.0.113.5
iface() { # name up dev gw
	printf 'up=%s\ndev=%s\ngw=%s\n' "$2" "$3" "$4" > "$T/if/$1"
}
track() { mkdir -p "$T/track/$1"; echo "$2" > "$T/track/$1/STATUS"; }
sync() { : > "$IPLOG"; sh "$BIN" sync >/dev/null; }
ourroute() { awk -v d="$EP" '$1 == d && / proto 211 /' "$ROUTES"; }

iface wan true wan 10.20.0.1; track wan online
iface tether_usb true usb0 10.13.0.1; track tether_usb online
iface wg0 true wg0 ""
printf 'KEY\t%s:51820\n' "$EP" > "$WG_EP"
# netifd's host route to the endpoint, through the WAN
echo "$EP via 10.20.0.1 dev wan proto static metric 10" > "$ROUTES"

sync
eq "$(ourroute)" "" "cable online: no extra route"
grep -qv "^rule" "$IPLOG" && fail "cable online: no route change" || ok "cable online: no route change"

track wan offline
sync
eq "$(ourroute)" "$EP via 10.13.0.1 dev usb0 proto 211 metric 0" "cable without internet: endpoint via USB tethering"
grep -q "$EP via 10.20.0.1 dev wan proto static metric 10" "$ROUTES" && ok "netifd's route stays" || fail "netifd's route stays"
sync
[ -s "$IPLOG" ] && fail "same state again: nothing changes" || ok "same state again: nothing changes"

track tether_usb offline; iface trm_wwan true phy0-sta0 192.168.43.1; track trm_wwan online
sync
eq "$(ourroute)" "$EP via 192.168.43.1 dev phy0-sta0 proto 211 metric 0" "tethering offline too: endpoint via the Wi-Fi uplink"

track wan online
sync
eq "$(ourroute)" "" "cable back: extra route removed"

# every check fails (captive portal, ICMP blocked): the normal route, as without mwan3
track wan offline; track trm_wwan offline
sync
eq "$(ourroute)" "" "nothing online: normal route"

# an uplink online for mwan3 but down for netifd is skipped
track tether_usb online; iface tether_usb false "" ""; track trm_wwan online
sync
eq "$(ourroute)" "$EP via 192.168.43.1 dev phy0-sta0 proto 211 metric 0" "an uplink that is down is skipped"

# the tunnel goes down: its route goes too
rm -f "$WG_EP"
sync
eq "$(ourroute)" "" "tunnel down: extra route removed"

# mwan3 stops while the endpoint is redirected: back to the normal route
printf 'KEY\t%s:51820\n' "$EP" > "$WG_EP"
sync
[ -n "$(ourroute)" ] && ok "redirected again" || fail "redirected again"
rm -rf "$T/track"
sync
eq "$(ourroute)" "" "mwan3 not running: normal route"
sync
grep -qv "^rule" "$IPLOG" && fail "mwan3 not running: no route change" || ok "mwan3 not running: no route change"

# an endpoint without IPv4 address (IPv6, or not resolved yet) is ignored
printf 'KEY\t[2001:db8::1]:51820\nKEY2\t(none)\n' > "$WG_EP"; track wan offline; track tether_usb online; iface tether_usb true usb0 10.13.0.1
sync
grep -qv "^rule" "$IPLOG" && fail "no IPv4 endpoint: nothing to do" || ok "no IPv4 endpoint: nothing to do"

# status names every uplink and the extra route
printf 'KEY\t%s:51820\n' "$EP" > "$WG_EP"; sync
out=$(sh "$BIN" status)
echo "$out" | grep -q "^wan: .*up .*offline" && ok "status: wan up, offline" || fail "status: wan up, offline ($out)"
echo "$out" | grep -q "^tether_usb: .*online" && ok "status: tethering online" || fail "status: tethering online"
echo "$out" | grep -q "endpoint route: $EP via 10.13.0.1 (usb0)" && ok "status: endpoint route" || fail "status: endpoint route ($out)"

# off: mwan3 stopped and disabled, our routes gone
sh "$BIN" off >/dev/null
eq "$(ourroute)" "" "off: extra route removed"
grep -q "mwan3 stop" "$UCI_LOG" && grep -q "mwan3 disable" "$UCI_LOG" && ok "off: mwan3 stopped and disabled" || fail "off: mwan3 stopped and disabled"
eq "$(uci -q get travelwrt.failover.enabled)" 0 "off: remembered"
sh "$BIN" on >/dev/null
grep -q "mwan3 start" "$UCI_LOG" && grep -q "mwan3 enable" "$UCI_LOG" && ok "on: mwan3 enabled and started" || fail "on: mwan3 enabled and started"

# hotplug: sync on the events that matter, nothing on the others
printf '#!/bin/sh\necho "$*" >> "%s/hooklog"\n' "$T" > "$T/fake-failover"; chmod +x "$T/fake-failover"
sed "s|/usr/sbin/travelwrt-failover|$T/fake-failover|g" "$HOOK" > "$T/hook.sh"
for a in ifup ifdown connected disconnected ifupdate stratum; do
	: > "$T/hooklog"
	ACTION=$a INTERFACE=wan sh "$T/hook.sh"
	case $a in
		ifupdate|stratum) [ -s "$T/hooklog" ] && fail "hook ignores $a" || ok "hook ignores $a" ;;
		*) eq "$(cat "$T/hooklog")" sync "hook syncs on $a" ;;
	esac
done

# defaults: written once, tunnel first, uplinks in metric order
echo "config globals 'globals'" > "$T/mwan3.conf"
printf 'travelwrt.switch=switch\ntravelwrt.switch.interface=wg0\n' > "$UCI_DB"
sh "$DEFAULTS"
C=$T/mwan3.conf
for i in wan tether_usb trm_wwan; do grep -q "^config interface '$i'" "$C" && ok "mwan3 tracks $i" || fail "mwan3 tracks $i"; done
eq "$(grep -c "list track_ip" "$C")" 9 "three ping targets per uplink"
awk "/^config interface 'wg0'/,/^\$/" "$C" | grep -q track_ip && fail "tunnel is not tracked" || ok "tunnel is not tracked"
eq "$(sed -n "s/^	list use_member '\(.*\)'/\1/p" "$C" | tr '\n' ' ')" "tunnel cable tethering wifi " "policy: tunnel, cable, tethering, Wi-Fi"
grep -q "option last_resort 'default'" "$C" && ok "last resort: normal routing (captive portals)" || fail "last resort: normal routing"
grep -q "use_policy 'tunnel_first'" "$C" && ok "all IPv4 traffic uses the policy" || fail "all IPv4 traffic uses the policy"
eq "$(uci -q get travelwrt.defaults.failover)" 1 "marker set"
echo "# changed by the user" >> "$C"; cp "$C" "$T/before"
sh "$DEFAULTS"
cmp -s "$C" "$T/before" && ok "second run keeps the user's changes" || fail "second run keeps the user's changes"
# another tunnel interface
rm -f "$UCI_DB"; printf 'travelwrt.switch.interface=wg1\n' > "$UCI_DB"; sh "$DEFAULTS"
grep -q "option interface 'wg1'" "$C" && ok "tunnel interface from travelwrt.switch.interface" || fail "tunnel interface from travelwrt.switch.interface"

# sockets bound to an uplink device leave on that device (#111): one rule per uplink that is up
: > "$T/rules"
iface wan true wan 192.0.2.1; iface trm_wwan true phy0-sta0 10.0.0.1; iface tether_usb false usb0 ""
sh "$BIN" sync >/dev/null
eq "$(sort "$T/rules" | tr '\n' ' ')" "4 900 phy0-sta0 4 900 wan 6 900 phy0-sta0 6 900 wan " "rules for the uplinks that are up, IPv4 and IPv6"
: > "$IPLOG"; sh "$BIN" sync >/dev/null
grep -q "rule" "$IPLOG" && fail "second sync: no rule changes" || ok "second sync: no rule changes"
iface wan false wan ""; sh "$BIN" sync >/dev/null
eq "$(sort "$T/rules" | tr '\n' ' ')" "4 900 phy0-sta0 6 900 phy0-sta0 " "uplink down: its rules removed"
echo "4 900 phy9-old" >> "$T/rules"; sh "$BIN" sync >/dev/null
grep -q phy9-old "$T/rules" && fail "stale device rule removed" || ok "stale device rule removed"
sh "$BIN" off >/dev/null
eq "$(wc -l < "$T/rules" | tr -d ' ')" 0 "failover off: all rules removed"
grep -q "priority \"\$BOUND_PRIO\" oif" "$BIN" && grep -q 'BOUND_PRIO=${TRAVELWRT_BOUND_PRIO:-900}' "$BIN" && ok "rules in front of mwan3 (priority 900 < 1001)" || fail "rule priority"
exit $FAIL
