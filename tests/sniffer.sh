#!/bin/sh
# Tests for travelwrt-sniffer (backend) and its rpcd wrapper with stand-ins for tcpdump, iw and jsonfilter.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/travelwrt-sniffer
RPC=$ROOT/rootfs/usr/libexec/rpcd/travelwrt-sniffer
T=$(mktemp -d); trap 'kill $(cat "$T/state/pid" 2>/dev/null) 2>/dev/null; rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { printf '%s' "$1" | grep -qF -- "$2" && ok "$3" || { fail "$3"; echo "     got: $1"; }; }
hasnt(){ printf '%s' "$1" | grep -qF -- "$2" && { fail "$3"; echo "     got: $1"; } || ok "$3"; }

mkdir -p "$T/net/br-lan" "$T/net/wlan0" "$T/net/lo" "$T/mnt/sda1" "$T/bin"
printf 'MemAvailable:   60000 kB\n' > "$T/meminfo"
cat > "$T/bin/tcpdump" <<'X'
#!/bin/sh
echo "$@" > "$FAKE_ARGS"
trap 'exit 0' TERM
while :; do sleep 1 & wait $!; done
X
cat > "$T/bin/iw" <<'X'
#!/bin/sh
echo "iw $*" >> "$FAKE_ARGS.iw"
X
cat > "$T/bin/ip" <<'X'
#!/bin/sh
exit 0
X
chmod +x "$T/bin/"*
export FAKE_ARGS=$T/args
export TRAVELWRT_SNIFFER_STATE=$T/state TRAVELWRT_SNIFFER_TMP=$T/tmpcap TRAVELWRT_SNIFFER_MNT=$T/mnt
export TRAVELWRT_TCPDUMP=$T/bin/tcpdump TRAVELWRT_IW=$T/bin/iw TRAVELWRT_MEMINFO=$T/meminfo TRAVELWRT_SYSNET=$T/net
export TRAVELWRT_SNIFFER_TICK=1
printf '/dev/root / squashfs ro 0 0\n/dev/sda1 %s/mnt/sda1 vfat rw 0 0\n' "$T" > "$T/mounts"; export TRAVELWRT_MOUNTS=$T/mounts
PATH=$T/bin:$PATH
S() { sh "$BIN" "$@"; }

o=$(S status);  has "$o" '"running":false' "idle status"
for c in status ifaces list; do
	S $c | python3 -c 'import json,sys; json.load(sys.stdin)' && ok "$c answers valid JSON" || fail "$c answers valid JSON"
done
mkdir -p "$T/net/wlan0/phy80211" "$T/net/wlan1/phy80211"; echo phy1 > "$T/net/wlan0/phy80211/name"; echo phy0 > "$T/net/wlan1/phy80211/name"
o=$(S ifaces);  has "$o" '"phys":["phy0","phy1"]' "radios listed, once each"; has "$o" '"br-lan"' "interfaces listed"; hasnt "$o" '"lo"' "lo is hidden"; has "$o" '"iw":true' "iw detected"

# input checks
o=$(S start nope);                        has "$o" 'unknown interface' "unknown interface"
o=$(S start br-lan /etc);                 has "$o" 'directory must be' "directory outside the allowed ones"
o=$(S start br-lan "$T/mnt/../etc");      has "$o" 'directory must be' "no .. in the directory"
o=$(S start br-lan "$T/tmpcap" 10 5);     has "$o" 'Captures in RAM are limited' "RAM limit"
o=$(S start br-lan "$T/tmpcap" x 4);      has "$o" 'must be numbers' "numbers only"
o=$(S start br-lan "$T/tmpcap" 10 4 0 '; reboot'); has "$o" 'filter:' "filter with ;"
o=$(S start br-lan "$T/tmpcap" 10 4 0 '-w /etc/x'); has "$o" 'must not start with' "filter starting with -"
o=$(S start br-lan "$T/tmpcap" 10 4 0 '`id`'); has "$o" 'filter:' "filter with backquote"
# below /mnt only on a mounted drive, never into the flash (#137)
mkdir -p "$T/mnt/sdb1"
o=$(S start br-lan "$T/mnt/sdb1" 10 4 0); has "$o" 'no drive mounted' "folder below /mnt without a drive refused"
o=$(S start br-lan "$T/mnt" 10 4 0);      has "$o" 'directory must be' "/mnt itself refused"
o=$(S status); has "$o" "\"$T/mnt/sda1\"" "mounted drive offered"; hasnt "$o" 'sdb1' "folder without a drive not offered"
[ -f "$T/state/pid" ] && fail "nothing started so far" || ok "nothing started so far"

# start, status, second start, stop
o=$(S start br-lan "$T/tmpcap" 10 4 0 'host 192.168.1.5 and port 443'); has "$o" '"running":true' "capture starts"
args=$(cat "$T/args")
has "$args" '-i br-lan' "tcpdump gets the interface"
has "$args" '-C 10 -W 4' "ring of 4 x 10 MB"
has "$args" '-- host 192.168.1.5 and port 443' "filter after --"
has "$args" "-w $T/tmpcap/cap-" "file name"
o=$(S status);   has "$o" '"iface":"br-lan"' "status shows the interface"
o=$(S start br-lan); has "$o" 'already running' "only one capture"
o=$(S stop);     has "$o" '"running":false' "stop"

# duration
o=$(S start br-lan "$T/tmpcap" 10 4 2); has "$o" '"running":true' "start with duration"
sleep 5; o=$(S status); has "$o" '"running":false' "stops after the duration"; has "$o" 'duration reached' "reason is reported"

# low memory while running
o=$(S start br-lan "$T/tmpcap" 10 4 0); has "$o" '"running":true' "start for low memory test"
printf 'MemAvailable:   1000 kB\n' > "$T/meminfo"; sleep 4
o=$(S status); has "$o" '"running":false' "stops on low memory"; has "$o" 'low memory' "reason is reported"
o=$(S start br-lan "$T/tmpcap" 10 4 0); has "$o" 'not enough free memory' "no start with little memory"
printf 'MemAvailable:   60000 kB\n' > "$T/meminfo"

# on the mounted drive, also in a folder on it
o=$(S start br-lan "$T/mnt/sda1/caps" 10 4 0); has "$o" '"running":true' "capture to a folder on the mounted drive"
S stop >/dev/null

# files
mkdir -p "$T/tmpcap"; echo x > "$T/tmpcap/cap-1.pcap"; echo x > "$T/tmpcap/cap-1.pcap1"; echo x > "$T/tmpcap/notes.txt"; echo x > "$T/mnt/sda1/a.pcap"
o=$(S list); has "$o" '"name":"cap-1.pcap"' "list: pcap"; has "$o" '"name":"cap-1.pcap1"' "list: ring file"; has "$o" '"name":"a.pcap"' "list: USB stick"; hasnt "$o" 'notes.txt' "list: other files hidden"
o=$(S delete "$T/tmpcap" ../x.pcap); has "$o" 'bad name' "delete: path in name"
o=$(S delete "$T/tmpcap" notes.txt); has "$o" 'only pcap' "delete: other files refused"
o=$(S delete /etc passwd.pcap);      has "$o" 'bad directory' "delete: directory outside"
o=$(S delete "$T/tmpcap" cap-1.pcap); has "$o" '"ok":true' "delete works"; [ -f "$T/tmpcap/cap-1.pcap" ] && fail "file is gone" || ok "file is gone"
S start br-lan "$T/tmpcap" 10 4 0 >/dev/null
o=$(S delete "$T/tmpcap" cap-1.pcap1); has "$o" 'stop the capture first' "no delete in the running directory"
S stop >/dev/null

# links below /mnt must not lead outside
mkdir -p "$T/outside"; echo x > "$T/outside/victim.pcap"; ln -s "$T/outside" "$T/mnt/evil"
o=$(S delete "$T/mnt/evil" victim.pcap); has "$o" 'bad directory' "delete: link out of /mnt refused"
[ -f "$T/outside/victim.pcap" ] && ok "file outside kept" || fail "file outside kept"
o=$(S start br-lan "$T/mnt/evil" 10 4 0); has "$o" 'directory must be' "start: link out of /mnt refused"
o=$(S list); hasnt "$o" 'victim.pcap' "list: link out of /mnt skipped"
rm "$T/mnt/evil"

# monitor
o=$(S monitor-add 'phy0;x' 6); has "$o" 'bad phy' "bad phy name"
o=$(S monitor-add phy0 x);     has "$o" 'bad channel' "bad channel"
printf '#!/bin/sh\necho "iw $*" >> "$FAKE_ARGS.iw"; echo noise from iw\n' > "$T/bin/iw"
o=$(S monitor-add phy0 6);     has "$o" '"iface":"mon0"' "mon0 is created"; printf '%s' "$o" | python3 -c 'import json,sys; json.load(sys.stdin)' && ok "monitor-add answers clean JSON" || fail "monitor-add answers clean JSON"; has "$(cat "$T/args.iw")" 'interface add mon0 type monitor' "iw is called"
mkdir -p "$T/net/mon0"
o=$(S monitor-add phy0 6);     has "$o" 'mon0 exists' "no second mon0"
o=$(S monitor-del);            has "$o" '"ok":true' "mon0 is removed"

# rpcd wrapper: stand-in for jsonfilter (python)
cat > "$T/bin/jsonfilter" <<'X'
#!/bin/sh
python3 -c 'import json,sys; d=json.loads(sys.argv[1]); v=d.get(sys.argv[2][2:]); print("" if v is None else v)' "$2" "$4"
X
chmod +x "$T/bin/jsonfilter"
cat > "$T/bin/fakebin" <<'X'
#!/bin/sh
printf '%s\n' "$*" > "$FAKE_ARGS.rpc"; echo '{}'
X
chmod +x "$T/bin/fakebin"
export TRAVELWRT_SNIFFER_BIN=$T/bin/fakebin
echo '{"iface":"br-lan","dir":"/tmp/sniffer","size":10,"files":4,"duration":60,"filter":"port 53"}' | sh "$RPC" call start >/dev/null
has "$(cat "$T/args.rpc")" 'start br-lan /tmp/sniffer 10 4 60 port 53' "rpcd passes the start arguments"
echo '{"dir":"/mnt/sda1","name":"a.pcap"}' | sh "$RPC" call remove >/dev/null
has "$(cat "$T/args.rpc")" 'delete /mnt/sda1 a.pcap' "rpcd passes remove"
has "$(sh "$RPC" list)" '"monitor_add"' "rpcd lists its methods"
# ---- scan: networks around the router (#27) ---------------------------------------------
FIX=$ROOT/tests/fixtures/iw-scan.txt
cat > "$T/bin/iw-scan" <<X
#!/bin/sh
case "\$*" in
	"dev") printf 'phy#1\\n\\tInterface phy1-ap0\\n\\t\\ttype AP\\nphy#0\\n\\tInterface phy0-ap0\\n\\t\\ttype AP\\n' ;;
	"dev phy1-ap0 scan") ;;
	"dev phy0-ap0 scan") cat "$FIX" ;;
	*) echo "unexpected: \$*" >&2; exit 1 ;;
esac
X
chmod +x "$T/bin/iw-scan"
mkdir -p "$T/net/wlan9"; echo "AA:BB:CC:00:00:01" > "$T/net/wlan9/address"
mkdir -p "$T/net/phy0-ap0/phy80211" "$T/net/phy1-ap0/phy80211"; echo phy0 > "$T/net/phy0-ap0/phy80211/name"; echo phy1 > "$T/net/phy1-ap0/phy80211/name"
# shellcheck disable=SC2120 # called with and without an interface name
scan() { TRAVELWRT_IW="$T/bin/iw-scan" TRAVELWRT_SNIFFER_STATE="$T/scanstate" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_MAX_AGE=${AGE:-0} sh "$BIN" scan "$@"; }
rm -rf "$T/scanstate"
OUT=$(scan)
has "$OUT" '"iface":"phy1-ap0 phy0-ap0"' "scan: all Wi-Fi interfaces are scanned"
if command -v python3 >/dev/null 2>&1; then
	chk() { printf '%s' "$OUT" | python3 -c "import json,sys; d=json.load(sys.stdin); n=d['networks']; $1" 2>/dev/null && ok "$2" || fail "$2"; }
	chk "assert len(n)==7" "scan: valid JSON with 7 networks"
	chk "s=[x['signal'] for x in n]; assert s==sorted(s,reverse=True)" "scan: strongest signal first"
	chk "x=[a for a in n if a['bssid']=='aa:bb:cc:00:00:01'][0]; assert x['own'] and x['channel']==6 and x['width']==40 and x['security']=='WPA2'" "scan: own network marked, channel, width and WPA2"
	chk "x=[a for a in n if a['ssid']=='CoffeeShop Guest'][0]; assert x['security']=='Open' and x['channel']==1 and x['width']==20 and not x['own']" "scan: open network"
	chk "x=[a for a in n if a['ssid']=='OldRouter'][0]; assert x['security']=='WEP'" "scan: WEP from the Privacy bit without RSN or WPA"
	chk "x=[a for a in n if a['hidden']][0]; assert x['ssid']=='' and x['security']=='WPA/WPA2' and x['wps']" "scan: hidden SSID, WPA plus WPA2, WPS"
	chk "x=[a for a in n if a['bssid']=='44:55:66:77:88:99'][0]; assert x['security']=='WPA3' and x['band']=='5' and x['channel']==36 and x['width']==80 and 'quoted' in x['ssid']" "scan: WPA3 (SAE only), 5 GHz, VHT80, quotes kept in the SSID"
	chk "x=[a for a in n if a['ssid']=='Office'][0]; assert x['security']=='WPA2-Enterprise' and x['channel']==100" "scan: enterprise, channel 100 from 5500 MHz"
	chk "x=[a for a in n if a['ssid']=='Transitional'][0]; assert x['security']=='WPA2/WPA3' and x['width']==160" "scan: WPA2/WPA3 transition, 160 MHz"
	chk "x=[a for a in n if a['ssid']=='OwnNet'][0]; y=[a for a in n if a['ssid']=='Office'][0]; assert x['phy']=='phy0' and y['phy']=='phy1'" "scan: every network names the radio that heard it"
fi
# names with characters iw escapes (\xc3\xa4) or quotes: one of them made the whole answer invalid
# JSON, so the list stayed empty. Only with BusyBox awk, which reads "\\\\" in gsub differently (#154)
cat > "$T/iw-names.txt" <<'X'
BSS 02:00:00:00:00:21(on phy0-ap0)
	freq: 2437.0
	signal: -60.00 dBm
	SSID: Caf\xc3\xa9 "Nord"
BSS 02:00:00:00:00:22(on phy0-ap0)
	freq: 2412.0
	signal: -70.00 dBm
	SSID: Plain
X
printf '#!/bin/sh\ncase "$*" in dev) printf "\\tInterface phy0-ap0\\n\\t\\ttype AP\\n" ;; *) cat "%s" ;; esac\n' "$T/iw-names.txt" > "$T/bin/iw-names"; chmod +x "$T/bin/iw-names"
names() { # label, PATH
	OUT=$(PATH=$2 TRAVELWRT_IW="$T/bin/iw-names" TRAVELWRT_SNIFFER_STATE="$T/s-names" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_MAX_AGE=0 sh "$BIN" scan)
	printf '%s' "$OUT" | python3 -c 'import json,sys; n=[x["ssid"] for x in json.load(sys.stdin)["networks"]]; assert n==["Caf\\xc3\\xa9 \"Nord\"","Plain"], n' 2>/dev/null \
		&& ok "scan: escaped and quoted names ($1)" || fail "scan: escaped and quoted names ($1): $OUT"
}
if command -v python3 >/dev/null 2>&1; then
	names "awk of this machine" "$PATH"
	if command -v busybox >/dev/null 2>&1; then
		mkdir -p "$T/bb"; printf '#!/bin/sh\nexec busybox awk "$@"\n' > "$T/bb/awk"; chmod +x "$T/bb/awk"
		names "BusyBox awk" "$T/bb:$PATH"
	fi
fi
# cached for a few seconds, a different interface list is not served from the cache
rm -rf "$T/scanstate"; AGE=60 scan >/dev/null; sed -i 's/^iface=.*/iface=other/' "$T/scanstate/scan.meta"
AGE=60 scan | grep -q '"networks"' && ok "scan: cache of another interface list is ignored" || fail "scan: cache of another interface list is ignored"
rm -rf "$T/scanstate"; AGE=60 scan >/dev/null; : > "$T/bin/iw-scan.calls"
printf '#!/bin/sh\necho called >> "%s/bin/iw-scan.calls"\nexec "%s/bin/iw-scan" "$@"\n' "$T" "$T" > "$T/bin/iw-count"; chmod +x "$T/bin/iw-count"
TRAVELWRT_IW="$T/bin/iw-count" TRAVELWRT_SNIFFER_STATE="$T/scanstate" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_MAX_AGE=60 sh "$BIN" scan >/dev/null
[ "$(grep -c scan "$T/bin/iw-scan.calls" 2>/dev/null)" -eq 0 ] && ok "scan: fresh result is served without scanning again" || fail "scan: cache not used"
# errors
OUT=$(TRAVELWRT_IW="$T/bin/nothing-here" sh "$BIN" scan); has "$OUT" '"error"' "scan: no iw gives an error"
printf '#!/bin/sh\n[ "$1 $2" = "dev phy0-ap0" ] && { echo "command failed: Resource busy (-16)" >&2; exit 240; }\nexit 0\n' > "$T/bin/iw-busy"; chmod +x "$T/bin/iw-busy"
OUT=$(TRAVELWRT_IW="$T/bin/iw-busy" TRAVELWRT_SNIFFER_STATE="$T/s2" TRAVELWRT_SYSNET="$T/net" sh "$BIN" scan phy0-ap0); has "$OUT" 'scan failed' "scan: a busy radio is reported"
# one radio busy (Travelmate reloads the Wi-Fi): the other's networks, the failure named, not cached
cat > "$T/bin/iw-half" <<X
#!/bin/sh
case "\$*" in
	"dev") printf 'phy#1\\n\\tInterface phy1-ap0\\n\\t\\ttype AP\\nphy#0\\n\\tInterface phy0-ap0\\n\\t\\ttype AP\\n' ;;
	"dev phy1-ap0 scan") echo "command failed: Device or resource busy (-16)"; exit 240 ;;
	"dev phy0-ap0 scan") cat "$FIX" ;;
esac
X
chmod +x "$T/bin/iw-half"
OUT=$(TRAVELWRT_IW="$T/bin/iw-half" TRAVELWRT_SNIFFER_STATE="$T/s4" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_MAX_AGE=60 sh "$BIN" scan)
has "$OUT" '"failed":"phy1-ap0: command failed: Device or resource busy (-16)"' "scan: a busy radio is named in failed"
has "$OUT" '"ssid":"CoffeeShop Guest"' "scan: the other radio's networks are still listed"
grep -q '^partial=1$' "$T/s4/scan.meta" && ok "scan: a partial result is marked in the cache" || fail "scan: a partial result is marked in the cache"
# within 3 s it is served from the cache; older than 3 s (cache age 60) it scans again
: > "$T/bin/iw-scan.calls"
printf '#!/bin/sh\necho called >> "%s/bin/iw-scan.calls"\nexec "%s/bin/iw-half" "$@"\n' "$T" "$T" > "$T/bin/iw-hc"; chmod +x "$T/bin/iw-hc"
hscan() { TRAVELWRT_IW="$T/bin/iw-hc" TRAVELWRT_SNIFFER_STATE="$T/s4" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_MAX_AGE=60 sh "$BIN" scan >/dev/null; }
hscan; [ "$(grep -c called "$T/bin/iw-scan.calls")" -le 1 ] && ok "scan: a fresh partial result is served from the cache" || fail "scan: a fresh partial result is served from the cache"
sed -i "s/^time=.*/time=$(( $(date +%s) - 5 ))/" "$T/s4/scan.meta"; : > "$T/bin/iw-scan.calls"
hscan; [ "$(grep -c "called" "$T/bin/iw-scan.calls")" -ge 2 ] && ok "scan: a partial result older than 3 s is scanned again" || fail "scan: a partial result older than 3 s is scanned again"
OUT=$(scan); has "$OUT" '"failed":""' "scan: nothing failed, failed is empty"
# both radios at once (#144): two scans of 2 s each take about 2 s, not 4
cat > "$T/bin/iw-slow" <<X
#!/bin/sh
case "\$*" in
	"dev") printf 'phy#1\\n\\tInterface phy1-ap0\\n\\t\\ttype AP\\nphy#0\\n\\tInterface phy0-ap0\\n\\t\\ttype AP\\n' ;;
	"dev phy1-ap0 scan") sleep 2 ;;
	"dev phy0-ap0 scan") sleep 2; cat "$FIX" ;;
esac
X
chmod +x "$T/bin/iw-slow"
t0=$(date +%s)
OUT=$(TRAVELWRT_IW="$T/bin/iw-slow" TRAVELWRT_SNIFFER_STATE="$T/s5" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_MAX_AGE=60 sh "$BIN" scan)
t1=$(date +%s)
[ $((t1 - t0)) -le 3 ] && ok "scan: the radios are scanned at the same time" || fail "scan: the radios are scanned at the same time ($((t1 - t0)) s)"
has "$OUT" '"ssid":"CoffeeShop Guest"' "scan: parallel scan keeps the results"
# the router's BusyBox flock knows only -s -x -u -n
REAL_FLOCK=$(command -v flock)
printf '#!/bin/sh\ncase $1 in -[!sxun]*) echo "flock: unrecognized option: $1" >&2; exit 1 ;; esac\nexec "%s" "$@"\n' "$REAL_FLOCK" > "$T/bin/flock"; chmod +x "$T/bin/flock"
PATH=$T/bin:$PATH; export PATH
# a second request while a scan runs waits for it and takes its result, no second scan,
# also when the result is older than the cache age by then (here: age 0)
rm -rf "$T/s6"; : > "$T/bin/iw-scan.calls"
printf '#!/bin/sh\necho "$*" >> "%s/bin/iw-scan.calls"\nexec "%s/bin/iw-slow" "$@"\n' "$T" "$T" > "$T/bin/iw-sc"; chmod +x "$T/bin/iw-sc"
TRAVELWRT_IW="$T/bin/iw-sc" TRAVELWRT_SNIFFER_STATE="$T/s6" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_MAX_AGE=0 sh "$BIN" scan > "$T/first.out" &
sleep 1
OUT=$(TRAVELWRT_IW="$T/bin/iw-sc" TRAVELWRT_SNIFFER_STATE="$T/s6" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_MAX_AGE=0 sh "$BIN" scan)
wait
has "$OUT" '"ssid":"CoffeeShop Guest"' "scan: a request during a running scan gets its result"
[ "$(grep -c 'scan$' "$T/bin/iw-scan.calls")" -eq 2 ] && ok "scan: no second scan while one runs" || fail "scan: no second scan while one runs ($(grep -c 'scan$' "$T/bin/iw-scan.calls") scans)"
flock -n "$T/s6/scan.lock" true && ok "scan: the lock is released" || fail "scan: the lock is released"
[ -z "$(find "$T/s6" -name 'scan.*.*.out' -o -name 'scan.*.*.rc')" ] && ok "scan: no temporary files left" || fail "scan: no temporary files left"
# a scan that holds the lock too long: the next request gives up after SCAN_WAIT
mkdir -p "$T/s7"; flock "$T/s7/scan.lock" sleep 4 &
sleep 1; t0=$(date +%s)
OUT=$(TRAVELWRT_IW="$T/bin/iw-scan" TRAVELWRT_SNIFFER_STATE="$T/s7" TRAVELWRT_SYSNET="$T/net" TRAVELWRT_SCAN_WAIT=1 sh "$BIN" scan)
t1=$(date +%s); wait
has "$OUT" 'Another scan is still running.' "scan: a held lock is waited for only SCAN_WAIT seconds"
[ $((t1 - t0)) -le 2 ] && ok "scan: gives up in time" || fail "scan: gives up in time ($((t1 - t0)) s)"
OUT=$(TRAVELWRT_IW="$T/bin/iw-scan" TRAVELWRT_SNIFFER_STATE="$T/s7" TRAVELWRT_SYSNET="$T/net" sh "$BIN" scan)
has "$OUT" '"networks"' "scan: the lock of a finished process is free again"
# one interface per radio: Travelmate's client and the access point share phy0, a second scan
# there would be refused as busy; the client goes first
cat > "$T/bin/iw-sta" <<X
#!/bin/sh
echo "\$*" >> "$T/bin/iw-sta.calls"
case "\$*" in
	"dev") printf 'phy#1\\n\\tInterface phy1-ap0\\n\\t\\ttype AP\\nphy#0\\n\\tInterface phy0-ap0\\n\\t\\ttype AP\\n\\tInterface phy0-sta0\\n\\t\\ttype managed\\n' ;;
	"dev phy1-ap0 scan") ;;
	"dev phy0-sta0 scan") cat "$FIX" ;;
	*) echo "command failed: Device or resource busy (-16)"; exit 240 ;;
esac
X
chmod +x "$T/bin/iw-sta"; : > "$T/bin/iw-sta.calls"
mkdir -p "$T/net/phy0-sta0/phy80211"; echo phy0 > "$T/net/phy0-sta0/phy80211/name"
OUT=$(TRAVELWRT_IW="$T/bin/iw-sta" TRAVELWRT_SNIFFER_STATE="$T/s8" TRAVELWRT_SYSNET="$T/net" sh "$BIN" scan)
has "$OUT" '"iface":"phy0-sta0 phy1-ap0 phy0-ap0"' "scan: client interfaces are listed first"
has "$OUT" '"failed":""' "scan: one scan per radio, nothing busy"
grep -q 'phy0-ap0 scan' "$T/bin/iw-sta.calls" && fail "scan: the access point on the client's radio is not scanned" || ok "scan: the access point on the client's radio is not scanned"
has "$OUT" '"ssid":"CoffeeShop Guest"' "scan: the client's networks are listed"
# the client cannot scan (down, or just connecting): the access point on the same radio does
sed -i 's/"dev phy0-sta0 scan") .*/"dev phy0-ap0 scan") cat "'"$(printf '%s' "$FIX" | sed 's#/#\\/#g')"'" ;;/' "$T/bin/iw-sta"
OUT=$(TRAVELWRT_IW="$T/bin/iw-sta" TRAVELWRT_SNIFFER_STATE="$T/s9" TRAVELWRT_SYSNET="$T/net" sh "$BIN" scan)
has "$OUT" '"failed":""' "scan: the client cannot scan, the access point on its radio does"
has "$OUT" '"ssid":"CoffeeShop Guest"' "scan: and its networks are listed"
rm -rf "$T/net/phy0-sta0"
OUT=$(TRAVELWRT_IW="$T/bin/iw-scan" TRAVELWRT_SNIFFER_STATE="$T/s3" sh "$BIN" scan 'x;reboot'); has "$OUT" '"error"' "scan: bad interface name rejected"
# rpcd and ACL
OUT=$(TRAVELWRT_SNIFFER_BIN="$T/bin/fake-sniffer" sh "$RPC" list </dev/null); has "$OUT" '"scan"' "rpcd lists the scan method"
grep -q '"scan"' "$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-travelwrt-sniffer.json" && ok "ACL allows scan" || fail "ACL allows scan"
grep -q "callScan" "$ROOT/rootfs/www/luci-static/resources/view/travelwrt/sniffer.js" && grep -q "useSelection" "$ROOT/rootfs/www/luci-static/resources/view/travelwrt/sniffer.js" && ok "view has scan and selection" || fail "view has scan and selection"

exit $FAIL
