#!/bin/sh
# Settings pages save as LuCI does (#295): from LuCI a command only answers with its changes. For every
# such command: nothing live, and the changes give the same configuration as the command itself; then
# what "follow" does after LuCI's apply. Invented names and documentation addresses only.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/rootfs/usr/sbin
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { case $1 in *"$2"*) ok "$3" ;; *) fail "$3 ('$2' not in '$1')" ;; esac; }
eq()   { [ "$1" = "$2" ] && ok "$3" || fail "$3 (got '$1', want '$2')"; }
mkdir -p "$T/bin" "$T/state" "$T/leds/blue" "$T/leds/white" "$T/usb/usb2/2-0:1.0/usb2-port1" "$T/services"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"; cp "$ROOT/tests/fixtures/jsonfilter-py" "$T/bin/jsonfilter"
printf '#!/bin/sh\necho "${0##*/} $*" >> "$UCI_LOG"\n' > "$T/bin/svc"
for c in wifi netinit fwinit dnsinit led cron trm ddnsinit updater killswitch ifup nft logger switchinit; do cp "$T/bin/svc" "$T/bin/$c"; done
printf '#!/bin/sh\nexit 0\n' > "$T/bin/ifstatus"
# a rule to delete is never there: the scripts delete until that fails
printf '#!/bin/sh\ncase "$*" in *"rule del"*) exit 1 ;; esac\n' > "$T/bin/ip"
printf '#!/bin/sh\necho KEY\n' > "$T/bin/wg"
chmod +x "$T/bin/"*
echo 5000 > "$T/usb/usb2/speed"; : > "$T/usb/usb2/2-0:1.0/usb2-port1/disable"; : > "$T/services/duckdns.org.json"
for l in blue white; do echo 0 > "$T/leds/$l/brightness"; echo 1 > "$T/leds/$l/max_brightness"; echo '[none] timer' > "$T/leds/$l/trigger"; done
export PATH="$T/bin:$PATH" UCI_DB=$T/db UCI_LOG=$T/log TRAVELWRT_LIB=$ROOT/rootfs/usr/share/travelwrt/lib.sh TRAVELWRT_FOLLOW_DIR=$T/state TRAVELWRT_LATER=0 \
	TRAVELWRT_LEDS_DIR=$T/leds TRAVELWRT_LEDS_RUN=$T/state/leds TRAVELWRT_LED_INITD=$T/bin/led TRAVELWRT_LEDS_BIN=$S/travelwrt-leds TRAVELWRT_WG=$T/bin/wg \
	TRAVELWRT_CRON_INITD=$T/bin/cron TRAVELWRT_CRONTAB=$T/crontab TRAVELWRT_SCHED_RUN=$T/state/sched TRAVELWRT_SCHED_LOCK=$T/state/sched.lock TRAVELWRT_TIME_VALID=$T/state/time \
	TRAVELWRT_WIFI=$T/bin/wifi TRAVELWRT_SYSUSB=$T/usb TRAVELWRT_SYSBLOCK=$T/none TRAVELWRT_MOUNTS=/dev/null TRAVELWRT_NETWORK_INITD=$T/bin/netinit TRAVELWRT_FIREWALL_INITD=$T/bin/fwinit \
	TRAVELWRT_DNSMASQ_INITD=$T/bin/dnsinit TRAVELWRT_KILLSWITCH=$T/bin/killswitch TRAVELWRT_SPLIT_BIN=$S/travelwrt-split TRAVELWRT_IFUP=$T/bin/ifup TRAVELWRT_STATE_DIR=$T/state \
	TRAVELWRT_DDNS_SERVICES=$T/services TRAVELWRT_DDNS_INIT=$T/bin/ddnsinit TRAVELWRT_DDNS_UPDATER=$T/bin/updater TRAVELWRT_DDNS_RUN=$T/state TRAVELWRT_DDNS_LOGS=$T/state TRAVELWRT_DDNS_CERTS=/dev/null \
	TRAVELWRT_USB_BIN=$S/travelwrt-usb TRAVELWRT_SWITCH_INITD=$T/bin/switchinit TRAVELWRT_TRM_INITD=$T/bin/trm TRAVELWRT_TRM_RUNTIME=$T/none TRAVELWRT_CLIENTS_BIN=$S/travelwrt-clients
: > "$T/db"; : > "$T/log"
while IFS= read -r l; do uci set "$l"; done <<'U'
network.lan=interface
network.lan.ipaddr=192.168.8.1
network.lan.netmask=255.255.255.0
firewall.lan=zone
firewall.lan.name=lan
dhcp.lan=dhcp
travelwrt.switch=switch
travelwrt.switch.action=wireguard
travelwrt.switch.interface=wg0
wireless.radio_2g=wifi-device
wireless.radio_2g.band=2g
wireless.ap=wifi-iface
wireless.ap.device=radio_2g
wireless.ap.mode=ap
wireless.ap.network=lan
wireless.sta=wifi-iface
wireless.sta.device=radio_2g
wireless.sta.mode=sta
wireless.sta.network=trm_wwan
wireless.sta.ssid=Cafe
travelmate.global=travelmate
travelmate.global.trm_iface=trm_wwan
ddns.global=ddns
U
cp "$T/db" "$T/db0"
dump() { uci show network; uci show firewall; uci show dhcp; uci show travelwrt; uci show wireless; uci show ddns; uci show travelmate; }
# the changes of an answer, as LuCI's uci.js makes them
cat > "$T/stage.py" <<'P'
import json, subprocess, sys
def uci(*a): subprocess.run(["uci", "-q"] + list(a), check=False)
for c in json.load(sys.stdin)["changes"]:
    at = ".".join(c[1:3])
    if c[0] == "add": uci("set", at + "=" + c[3])
    elif c[0] == "remove": uci("delete", at)
    elif c[0] == "unset": uci("delete", at + "." + c[3])
    elif isinstance(c[4], list):
        uci("delete", at + "." + c[3])
        for v in c[4]: uci("add_list", at + "." + c[3] + "=" + v)
    else: uci("set", at + "." + c[3] + "=" + c[4])
P
# planned, then applied as LuCI does; against the command from the shell
same() { # name script args...   (the text of IN on stdin)
	local n=$1 b=$1 s=$2 out
	shift 2
	cp "$T/db" "$T/before"; : > "$T/log"
	out=$(printf '%s' "$IN" | TRAVELWRT_PLAN=1 sh "$S/travelwrt-$s" "$@"); sleep 0.1
	case $out in '{"ok":true,"changes":['*) ;; *) fail "$n: the answer ($out)"; return ;; esac
	cmp -s "$T/db" "$T/before" && ! grep -q "init\|wifi\|led\|cron\|trm\|killswitch" "$T/log" || { fail "$n: something live ($(cat "$T/log"))"; return; }
	printf '%s' "$IN" | sh "$S/travelwrt-$s" "$@" >/dev/null; sleep 0.1; dump | sort > "$T/live"
	cp "$T/before" "$T/db"; printf '%s\n' "$out" | python3 -I "$T/stage.py"; dump | sort > "$T/staged"
	# the network in use is connected anew at once from the shell: switched off for a moment
	sed -i "/^wireless\.sta\.disabled=/d" "$T/live" "$T/staged"
	diff "$T/live" "$T/staged" > "$T/diff" && ok "$n: nothing live, the same settings after the apply" || fail "$n: $(head -5 "$T/diff")"
}
# planned, then applied, where the result differs from the shell's on purpose
staged() { local s=$1; shift; TRAVELWRT_PLAN=1 sh "$S/travelwrt-$s" "$@" | python3 -I "$T/stage.py"; }
IN=
same "schedule" schedule set wifi 1 23:00 06:30 "1 2 3"
same "schedule off" schedule set wifi 0 23:00 06:30 "1 2 3"
same "restart" schedule set reboot 1 04:30 - "0"
same "times of a device" schedule device 02:00:00:00:00:01 1 22:00 07:00 "0 6"
same "times of a device removed" schedule set dev_020000000001 delete
same "LEDs" leds set 1 "one on" "one blink" "two on" "two blink"
same "LED names" leds names blue white
same "domains past the VPN" split domains Example.com example.net
same "fewer domains" split domains example.net
same "no domains" split domains
same "network of the uplink" split uplink direct
same "WireGuard server" wgserver on vpn.example.net 51821
same "WireGuard server, another port" wgserver on vpn.example.net 51822
IN='to ken"x'
same "dynamic DNS" ddns set duckdns.org home.example.net "a user"
same "dynamic DNS, own URL" ddns set 'https://dyn.example.net/u?ip=[IP]' home.example.net ""
IN=
same "dynamic DNS off" ddns off
same "WireGuard server off" wgserver off
same "USB 2.0 only" usb speed usb2
same "slide switch not in use" hw set switch 0
same "slide switch in use" hw set switch 1
same "name of a device" clients name 02:00:00:00:00:02 "Living room"
staged clients name 02:00:00:00:00:02 ""
eq "$(uci -q get travelwrt.client_020000000002)/$(uci -q get travelwrt.client_020000000002.name)" client/ "no name again: only the name goes"
same "uplink: one access point" uplink pin sta 02:00:00:00:00:09
staged uplink mac sta 02:00:00:00:00:0a # the section gets a name of its own
eq "$(uci -q get travelmate.travelwrt_sta.macaddr)/$(uci -q get travelmate.travelwrt_sta.ssid)" "02:00:00:00:00:0a/Cafe" "uplink: MAC address, with a section for a network that had none"
same "uplink: login by itself" uplink autologin sta 1
# what waits must fit what acts at once in the meantime
apply() { printf '%s\n' "$1" | python3 -I "$T/stage.py"; }
M=02:00:00:00:00:03; C=travelwrt.client_020000000003
sh "$S/travelwrt-clients" name $M Tablet >/dev/null; out=$(TRAVELWRT_PLAN=1 sh "$S/travelwrt-clients" name $M "")
sh "$S/travelwrt-clients" block $M 1 >/dev/null; apply "$out"
eq "$(uci -q get $C.blocked)/$(uci -q get $C.name)" "1/" "a name taken back, then blocked: still blocked after the apply"
out=$(TRAVELWRT_PLAN=1 sh "$S/travelwrt-clients" name $M TV)
sh "$S/travelwrt-clients" block $M 0 >/dev/null; apply "$out"
eq "$(uci -q get $C)/$(uci -q get $C.name)" "client/TV" "a name saved, then unblocked: the name has its section"
sh "$S/travelwrt-clients" name $M "" >/dev/null; eq "$(uci -q get $C)" "" "no name, not blocked, from the shell: the section goes"
for n in 1 2; do
	for l in =wifi-iface .device=radio_2g .mode=sta .network=trm_wwan .ssid=Net$n .disabled=1; do uci set "wireless.net$n$l"; done
	uci add travelmate uplink >/dev/null; uci set 'travelmate.@uplink[-1].device=radio_2g'; uci set "travelmate.@uplink[-1].ssid=Net$n"
done
TRAVELWRT_PLAN=1 sh "$S/travelwrt-uplink" mac net2 02:00:00:00:00:0b >/dev/null   # the stand-in's view is a copy: it knows the name from the next call on
out=$(TRAVELWRT_PLAN=1 sh "$S/travelwrt-uplink" mac net2 02:00:00:00:00:0b)
has "$out" '"travelmate","travelwrt_net2","macaddr"' "uplink: a section without a name gets one before a change waits for it"
sh "$S/travelwrt-uplink" remove net1 >/dev/null; apply "$out"
eq "$(uci -q get travelmate.travelwrt_net2.ssid)/$(uci -q get travelmate.travelwrt_net2.macaddr)" "Net2/02:00:00:00:00:0b" "another network forgotten before the apply: the MAC address stays with its own"
# refused also when planned
for c in "schedule set wifi 1 25:00 06:30 1" "leds names nosuch x" "split domains a_b" "wgserver on vpn.example.net 0" "usb speed usb9" "uplink mac sta 01:00:00:00:00:01"; do
	# shellcheck disable=SC2086 # a command in words
	set -- $c; b=$1; shift
	has "$(TRAVELWRT_PLAN=1 sh "$S/travelwrt-$b" "$@")" '"error"' "refused: $c"
done

# ---- tunnel profiles: whole sections are rewritten, the changes are the difference (#295) ----
export TRAVELWRT_TUNNEL_LIB=$ROOT/rootfs/usr/lib/travelwrt-tunnel TRAVELWRT_OVPN_DIR=$T/conf TRAVELWRT_VPN_BIN=$S/travelwrt-vpn TRAVELWRT_TUNNEL_RELOAD="$T/bin/netinit reload" TRAVELWRT_SWITCH_BIN=$T/none TRAVELWRT_TOR_BIN=$T/none
printf '#!/bin/sh\necho "dns $*" >> "$UCI_LOG"\n' > "$T/bin/dnssync"; chmod +x "$T/bin/dnssync"; export TRAVELWRT_DNS_BIN=$T/bin/dnssync
for l in firewall.zwan=zone firewall.zwan.name=wan dhcp.main=dnsmasq; do uci set "$l"; done
K=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
conf() { printf '[Interface]\nPrivateKey = %s\nAddress = 10.20.30.2/32\nDNS = 10.20.30.1, corp.example\n[Peer]\nPublicKey = %s\nEndpoint = %s:51820\nAllowedIPs = 0.0.0.0/0\n' "$K" "$K" "$1"; }
IN=$(conf vpn.example.net); same "WireGuard profile, new" vpn import
sh "$S/travelwrt-vpn" import >/dev/null <<E
$IN
E
IN=$(conf other.example.net); same "WireGuard profile, replaced" vpn import
IN=; same "WireGuard internal domains" vpn domains home.example.net
same "WireGuard domains without the VPN" vpn direct 1
IN='server=vpn.example.net
username=a "user"
password=it'"'"'s
name=Office'
same "OpenConnect profile" tunnel set openconnect
printf 'client\nremote vpn.example.net 1194 udp\n' > "$T/in.ovpn"
IN="file=$T/in.ovpn"; same "OpenVPN profile" tunnel set openvpn
IN=; same "name of a profile" tunnel name wg0 "Home"
# what waits is told: also a change of a peer only
cp "$T/db" "$T/keep"; printf '%s\n' "network.wg0_peer1.endpoint_host='x.example.net'" > "$T/w"
out=$(sh "$S/travelwrt-tunnel" list json); case $out in *'"pending":true'*) fail "nothing waits" ;; *) ok "without a session nothing is marked as waiting" ;; esac
grep -q '^network.wg0_peer1=wireguard_wg0' "$T/db" && ok "the profile has its peer" || fail "peer section"
printf '#!/bin/sh\ncase "$*" in *"uci changes"*) echo \x27{"changes":{"network":[["set","wg0_peer1","endpoint_host","x.example.net"]]}}\x27 ;; esac\n' > "$T/bin/ubus"
printf '#!/bin/sh\ncat >/dev/null; echo "set network.wg0_peer1.endpoint_host=x.example.net"\n' > "$T/bin/staged"; chmod +x "$T/bin/ubus" "$T/bin/staged"
out=$(TRAVELWRT_SID=abc123 TRAVELWRT_STAGED_BIN=$T/bin/staged sh "$S/travelwrt-tunnel" list json)
has "$out" '"id":"wg0","type":"wireguard","name":"Home","pending":true' "a waiting change of a peer marks the profile"
has "$out" '"waiting":true' "and the list says that something waits"
rm -f "$T/bin/ubus"
out=$(echo 'server=;reboot' | TRAVELWRT_PLAN=1 sh "$S/travelwrt-tunnel" set openconnect 2>/dev/null); [ $? != 0 ] && ok "a tunnel profile: refused also when planned" || fail "refused: openconnect ($out)"

# ---- after the apply ----
# what runs detached may take a moment on a busy computer
logged() { local i=0; until grep -qF -- "$1" "$T/log" || [ $i -ge 50 ]; do sleep 0.1; i=$((i + 1)); done; has "$(cat "$T/log")" "$1" "$2"; }
F() { sh "$S/travelwrt-$1" follow "$2"; sleep 0.2; }
for b in schedule leds split wgserver ddns usb hw uplink; do F $b init; done
quiet() { : > "$T/log"; for b in schedule leds split wgserver ddns usb hw uplink; do F $b; done; [ ! -s "$T/log" ] && ok "$1" || fail "$1 ($(cat "$T/log"))"; }
quiet "nothing changed: nothing done"
: > "$T/log"; uci set travelwrt.sched_leds=schedule; uci set travelwrt.sched_leds.enabled=1; uci set travelwrt.sched_leds.off=22:15; uci set travelwrt.sched_leds.on=07:00; uci set travelwrt.sched_leds.days=1
F schedule; has "$(cat "$T/crontab")" "15 22 * * * /usr/sbin/travelwrt-schedule sync" "schedule: cron has the new times"; logged "cron restart" "and runs by them"
mkdir -p "$T/state/sched"; echo off > "$T/state/sched/leds"; uci set travelwrt.sched_leds.enabled=0; : > "$T/log"; F schedule
logged "led turnon" "schedule off while the LEDs are off: on again"
: > "$T/log"; uci set travelwrt.leds.enabled=0; F leds; logged "led turnon" "LEDs by state off: OpenWrt's signals again"
: > "$T/log"; uci add_list travelwrt.split.domain=example.org; F split; logged "dnsinit restart" "new domains: dnsmasq hands out their addresses"; logged "killswitch apply" "and the kill switch"
: > "$T/log"; uci set network.wgs0=interface; uci set network.wgs0.proto=wireguard; F wgserver; logged "killswitch apply" "server on: the kill switch covers it"
: > "$T/log"; uci set travelmate.travelwrt_net2.macaddr=02:00:00:00:00:0c; F uplink; [ ! -s "$T/log" ] && ok "MAC address of a network not in use: nothing to do" || fail "MAC address, not in use ($(cat "$T/log"))"
uci delete wireless.net2.disabled; uci set travelmate.travelwrt_net2.macaddr=02:00:00:00:00:0d; F uplink; logged "trm stop" "MAC address of the network in use: connected anew"; logged "trm restart" "and Travelmate goes on"
: > "$T/log"; uci set ddns.travelwrt=service; uci set ddns.travelwrt.enabled=1; F ddns; logged "ddnsinit restart" "dynamic DNS on: started"
: > "$T/log"; uci set ddns.travelwrt.enabled=0; F ddns; logged "updater -S travelwrt stop" "dynamic DNS off: stopped"
P=$T/usb/usb2/2-0:1.0/usb2-port1/disable
uci set travelwrt.usb.usb2_only=0; F usb; eq "$(cat "$P")" 0 "USB: the port on again"; uci set travelwrt.usb.usb2_only=1; F usb; eq "$(cat "$P")" 1 "USB: at USB 2.0"
: > "$T/log"; uci set travelwrt.hw.leds=0; F hw; logged "led restart" "LEDs not in use: given back to OpenWrt"
quiet "all followed once"
F tunnel init; : > "$T/log"; F tunnel; [ ! -s "$T/log" ] && ok "tunnel: nothing changed, nothing done" || fail "tunnel: quiet ($(cat "$T/log"))"
echo on > "$T/state/position"; uci set network.wg0_peer1.endpoint_host=new.example.net; : > "$T/log"; F tunnel
logged "dns sync" "tunnel changed: the DNS follows"; logged "ifup wg0" "and it comes up again while the switch wants it"
exit $FAIL
