#!/bin/sh
# Tests for travelwrt-adblock and its first-boot defaults (#36), with a fake 'uci' and init script.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT=$ROOT/rootfs/usr/sbin/travelwrt-adblock
FIRST=$ROOT/rootfs/etc/uci-defaults/95-travelwrt-adblock
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }

mkdir "$T/bin"
# uci: get / set / show / commit on a "key=value" file
cat > "$T/bin/uci" <<'SH'
#!/bin/sh
[ "$1" = -q ] && shift
case $1 in
get) awk -v k="$2" 'index($0, k "=") == 1 { print substr($0, length(k) + 2); f = 1; exit } END { exit !f }' "$UCI_DB" ;;
show) awk -v k="$2." 'index($0, k) == 1' "$UCI_DB" | sed "s/=\(.*\)/='\1'/" ;;
set) k=${2%%=*}; v=${2#*=}
	awk -v k="$k" 'index($0, k "=") != 1' "$UCI_DB" > "$UCI_DB.n"; mv "$UCI_DB.n" "$UCI_DB"
	echo "$k=$v" >> "$UCI_DB" ;;
delete) awk -v k="$2" 'index($0, k "=") != 1' "$UCI_DB" > "$UCI_DB.n"; mv "$UCI_DB.n" "$UCI_DB" ;;
commit) echo "commit $2" >> "$UCI_LOG" ;;
*) exit 1 ;;
esac
SH
chmod +x "$T/bin/uci"
cat > "$T/initd" <<'SH'
#!/bin/sh
echo "$1" >> "$INITD_LOG"
[ "$1" = status ] && echo "adblock-fast is running"
exit 0
SH
chmod +x "$T/initd"
printf 'MemTotal: 120000 kB\nMemAvailable: 65536 kB\n' > "$T/meminfo"

export PATH=$T/bin:$PATH UCI_DB=$T/db UCI_LOG=$T/log INITD_LOG=$T/init
printf '#!/bin/sh\necho "dnsmasq $1" >> "$INITD_LOG"\n' > "$T/dnsmasq"; chmod +x "$T/dnsmasq"
export TRAVELWRT_ADBLOCK_INITD=$T/initd TRAVELWRT_MEMINFO=$T/meminfo TRAVELWRT_DNSMASQ_INITD=$T/dnsmasq
fresh() { cp "$ROOT/tests/fixtures/adblock.uci" "$UCI_DB"; : > "$UCI_LOG"; : > "$INITD_LOG"; }
get() { uci -q get "$1"; }

# defaults
fresh; sh "$SCRIPT" defaults
eq "$(get 'adblock-fast.@file_url[2].enabled')" 1 "defaults: AdAway selected"
eq "$(get 'adblock-fast.@file_url[3].enabled')" 1 "defaults: Yoyo selected"
eq "$(get 'adblock-fast.@file_url[0].enabled')" 0 "defaults: large list stays off"
eq "$(get 'adblock-fast.@file_url[1].enabled')" 0 "defaults: second large list stays off"
eq "$(get adblock-fast.config.force_dns)" 0 "defaults: force_dns off"
eq "$(get adblock-fast.config.enabled)" 0 "defaults: service stays off"
[ ! -s "$INITD_LOG" ] && ok "defaults: service not touched" || fail "defaults: service not touched"

# on
fresh; sh "$SCRIPT" on
eq "$(get adblock-fast.config.enabled)" 1 "on: enabled"
eq "$(get 'adblock-fast.@file_url[2].enabled')" 1 "on: falls back to default lists"
eq "$(tr '\n' ' ' < "$INITD_LOG")" "enable restart " "on: enable and restart the service"

# on keeps a user's own list choice
fresh; uci set 'adblock-fast.@file_url[0].enabled=1'; sh "$SCRIPT" on
eq "$(get 'adblock-fast.@file_url[3].enabled')" 0 "on: user's choice kept, defaults not forced"

# off
fresh; sh "$SCRIPT" on; : > "$INITD_LOG"; sh "$SCRIPT" off
eq "$(get adblock-fast.config.enabled)" 0 "off: disabled"
eq "$(tr '\n' ' ' < "$INITD_LOG")" "stop disable " "off: stop and disable the service"

# status
fresh; sh "$SCRIPT" on; out=$(sh "$SCRIPT" status)
echo "$out" | grep -q '^adblock-fast: on' && ok "status: on" || fail "status: on"
echo "$out" | grep -q '  Yoyo.org - Hosts' && ok "status: lists shown" || fail "status: lists shown"
echo "$out" | grep -q 'Hagezi' && fail "status: only selected lists" || ok "status: only selected lists"
echo "$out" | grep -q 'memory available: 64 MB' && ok "status: memory shown" || fail "status: memory shown"

# not installed
rm "$UCI_DB"; : > "$UCI_DB"
sh "$SCRIPT" status | grep -q 'not installed' && ok "status: not installed" || fail "status: not installed"
sh "$SCRIPT" on 2>/dev/null && fail "on: refuses without the package" || ok "on: refuses without the package"
sh "$SCRIPT" bogus 2>/dev/null; eq "$?" 2 "usage error"

# first boot: applied once, marker kept
fresh; : > "$T/conf"
export TRAVELWRT_ADBLOCK_BIN=$SCRIPT TRAVELWRT_ADBLOCK_CONF=$T/conf
sh "$FIRST"
eq "$(get travelwrt.adblock.defaults)" 1 "first boot: marker set"
eq "$(get 'adblock-fast.@file_url[2].enabled')" 1 "first boot: defaults applied"
uci set 'adblock-fast.@file_url[2].enabled=0'
sh "$FIRST"
eq "$(get 'adblock-fast.@file_url[2].enabled')" 0 "after upgrade: user's choice not overwritten"

# the first-boot script must not touch anything without the package
printf 'x.y=1\n' > "$UCI_DB"; rm "$T/conf"
sh "$FIRST"; eq "$(get travelwrt.adblock.defaults)" "" "first boot without package: nothing set"

# the package list and the docs know about it
grep -q '^adblock-fast$' "$ROOT/configs/packages.txt" && ok "package listed" || fail "package listed"
grep -q '^luci-app-adblock-fast$' "$ROOT/configs/packages.txt" && ok "LuCI app listed" || fail "LuCI app listed"
grep -q 'travelwrt-adblock' "$ROOT/docs/06-tweaks.md" && ok "documented in docs/06" || fail "documented in docs/06"

# a left-over servers file of adblock-fast is removed while blocking is off (seen on rc3)
fresh; echo "dhcp.@dnsmasq[0].serversfile=/var/run/adblock-fast/dnsmasq.servers" >> "$UCI_DB"
sh "$SCRIPT" off
eq "$(get 'dhcp.@dnsmasq[0].serversfile')" "" "off: left-over dnsmasq servers file removed"
grep -q "dnsmasq restart" "$INITD_LOG" && ok "off: dnsmasq restarted" || fail "off: dnsmasq restarted"
fresh; echo "dhcp.@dnsmasq[0].serversfile=/var/run/adblock-fast/dnsmasq.servers" >> "$UCI_DB"
sh "$SCRIPT" cleanup
eq "$(get 'dhcp.@dnsmasq[0].serversfile')" "" "cleanup: removed while off"
fresh; echo "dhcp.@dnsmasq[0].serversfile=/var/run/adblock-fast/dnsmasq.servers" >> "$UCI_DB"; uci set adblock-fast.config.enabled=1
sh "$SCRIPT" cleanup
eq "$(get 'dhcp.@dnsmasq[0].serversfile')" "/var/run/adblock-fast/dnsmasq.servers" "cleanup: kept while blocking is on"
fresh; echo "dhcp.@dnsmasq[0].serversfile=/etc/my-servers" >> "$UCI_DB"
sh "$SCRIPT" cleanup
eq "$(get 'dhcp.@dnsmasq[0].serversfile')" "/etc/my-servers" "cleanup: a servers file of your own is kept"
grep -q '"$BIN" cleanup' "$ROOT/rootfs/etc/uci-defaults/95-travelwrt-adblock" && ok "uci-defaults runs cleanup at every flash" || fail "uci-defaults runs cleanup"
exit $FAIL
