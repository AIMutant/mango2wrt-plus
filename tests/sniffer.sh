#!/bin/sh
# Tests for mg1300-sniffer (backend) and its rpcd wrapper with stand-ins for tcpdump, iw and jsonfilter.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BIN=$ROOT/rootfs/usr/sbin/mg1300-sniffer
RPC=$ROOT/rootfs/usr/libexec/rpcd/mg1300-sniffer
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
export MG1300_SNIFFER_STATE=$T/state MG1300_SNIFFER_TMP=$T/tmpcap MG1300_SNIFFER_MNT=$T/mnt
export MG1300_TCPDUMP=$T/bin/tcpdump MG1300_IW=$T/bin/iw MG1300_MEMINFO=$T/meminfo MG1300_SYSNET=$T/net
export MG1300_SNIFFER_TICK=1
PATH=$T/bin:$PATH
S() { sh "$BIN" "$@"; }

o=$(S status);  has "$o" '"running":false' "idle status"
for c in status ifaces list; do
	S $c | python3 -c 'import json,sys; json.load(sys.stdin)' && ok "$c answers valid JSON" || fail "$c answers valid JSON"
done
o=$(S ifaces);  has "$o" '"br-lan"' "interfaces listed"; hasnt "$o" '"lo"' "lo is hidden"; has "$o" '"iw":true' "iw detected"

# input checks
o=$(S start nope);                        has "$o" 'unknown interface' "unknown interface"
o=$(S start br-lan /etc);                 has "$o" 'directory must be' "directory outside the allowed ones"
o=$(S start br-lan "$T/mnt/../etc");      has "$o" 'directory must be' "no .. in the directory"
o=$(S start br-lan "$T/tmpcap" 10 5);     has "$o" 'in RAM at most' "RAM limit"
o=$(S start br-lan "$T/tmpcap" x 4);      has "$o" 'must be numbers' "numbers only"
o=$(S start br-lan "$T/tmpcap" 10 4 0 '; reboot'); has "$o" 'filter:' "filter with ;"
o=$(S start br-lan "$T/tmpcap" 10 4 0 '-w /etc/x'); has "$o" 'must not start with' "filter starting with -"
o=$(S start br-lan "$T/tmpcap" 10 4 0 '`id`'); has "$o" 'filter:' "filter with backquote"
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
export MG1300_SNIFFER_BIN=$T/bin/fakebin
echo '{"iface":"br-lan","dir":"/tmp/sniffer","size":10,"files":4,"duration":60,"filter":"port 53"}' | sh "$RPC" call start >/dev/null
has "$(cat "$T/args.rpc")" 'start br-lan /tmp/sniffer 10 4 60 port 53' "rpcd passes the start arguments"
echo '{"dir":"/mnt/sda1","name":"a.pcap"}' | sh "$RPC" call remove >/dev/null
has "$(cat "$T/args.rpc")" 'delete /mnt/sda1 a.pcap' "rpcd passes remove"
has "$(sh "$RPC" list)" '"monitor_add"' "rpcd lists its methods"
exit $FAIL
