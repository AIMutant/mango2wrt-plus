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
export PATH="$T/bin:$PATH" UCI_DB=$T/db UCI_LOG=$T/log MG1300_LIB=$ROOT/rootfs/usr/share/mg1300/lib.sh MG1300_FOLLOW_DIR=$T/state MG1300_LATER=0 \
	MG1300_LEDS_DIR=$T/leds MG1300_LEDS_RUN=$T/state/leds MG1300_LED_INITD=$T/bin/led MG1300_LEDS_BIN=$S/mg1300-leds MG1300_WG=$T/bin/wg \
	MG1300_CRON_INITD=$T/bin/cron MG1300_CRONTAB=$T/crontab MG1300_SCHED_RUN=$T/state/sched MG1300_SCHED_LOCK=$T/state/sched.lock MG1300_TIME_VALID=$T/state/time \
	MG1300_WIFI=$T/bin/wifi MG1300_SYSUSB=$T/usb MG1300_SYSBLOCK=$T/none MG1300_MOUNTS=/dev/null MG1300_NETWORK_INITD=$T/bin/netinit MG1300_FIREWALL_INITD=$T/bin/fwinit \
	MG1300_DNSMASQ_INITD=$T/bin/dnsinit MG1300_KILLSWITCH=$T/bin/killswitch MG1300_SPLIT_BIN=$S/mg1300-split MG1300_IFUP=$T/bin/ifup MG1300_STATE_DIR=$T/state \
	MG1300_DDNS_SERVICES=$T/services MG1300_DDNS_INIT=$T/bin/ddnsinit MG1300_DDNS_UPDATER=$T/bin/updater MG1300_DDNS_RUN=$T/state MG1300_DDNS_LOGS=$T/state MG1300_DDNS_CERTS=/dev/null \
	MG1300_USB_BIN=$S/mg1300-usb MG1300_SWITCH_INITD=$T/bin/switchinit MG1300_TRM_INITD=$T/bin/trm MG1300_TRM_RUNTIME=$T/none MG1300_CLIENTS_BIN=$S/mg1300-clients
: > "$T/db"; : > "$T/log"
while IFS= read -r l; do uci set "$l"; done <<'U'
network.lan=interface
network.lan.ipaddr=192.168.8.1
network.lan.netmask=255.255.255.0
firewall.lan=zone
firewall.lan.name=lan
dhcp.lan=dhcp
mg1300.switch=switch
mg1300.switch.action=wireguard
mg1300.switch.interface=wg0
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
dump() { uci show network; uci show firewall; uci show dhcp; uci show mg1300; uci show wireless; uci show ddns; uci show travelmate; }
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
	out=$(printf '%s' "$IN" | MG1300_PLAN=1 sh "$S/mg1300-$s" "$@"); sleep 0.1
	case $out in '{"ok":true,"changes":['*) ;; *) fail "$n: the answer ($out)"; return ;; esac
	cmp -s "$T/db" "$T/before" && ! grep -q "init\|wifi\|led\|cron\|trm\|killswitch" "$T/log" || { fail "$n: something live ($(cat "$T/log"))"; return; }
	printf '%s' "$IN" | sh "$S/mg1300-$s" "$@" >/dev/null; sleep 0.1; dump | sort > "$T/live"
	cp "$T/before" "$T/db"; printf '%s\n' "$out" | python3 -I "$T/stage.py"; dump | sort > "$T/staged"
	# the network in use is connected anew at once from the shell: switched off for a moment
	sed -i "/^wireless\.sta\.disabled=/d" "$T/live" "$T/staged"
	diff "$T/live" "$T/staged" > "$T/diff" && ok "$n: nothing live, the same settings after the apply" || fail "$n: $(head -5 "$T/diff")"
}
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
same "no name again" clients name 02:00:00:00:00:02 ""
same "uplink: one access point" uplink pin sta 02:00:00:00:00:09
same "uplink: MAC address" uplink mac sta 02:00:00:00:00:0a >/dev/null # the section gets a name of its own when staged
eq "$(uci -q get travelmate.mg1300_sta.macaddr)/$(uci -q get travelmate.mg1300_sta.ssid)" "02:00:00:00:00:0a/Cafe" "uplink: MAC address, with a section for a network that had none"
same "uplink: login by itself" uplink autologin sta 1
# refused also when planned
for c in "schedule set wifi 1 25:00 06:30 1" "leds names nosuch x" "split domains a_b" "wgserver on vpn.example.net 0" "usb speed usb9" "uplink mac sta 01:00:00:00:00:01"; do
	# shellcheck disable=SC2086 # a command in words
	set -- $c; b=$1; shift
	has "$(MG1300_PLAN=1 sh "$S/mg1300-$b" "$@")" '"error"' "refused: $c"
done

# ---- after the apply ----
# what runs detached may take a moment on a busy computer
logged() { local i=0; until grep -qF -- "$1" "$T/log" || [ $i -ge 50 ]; do sleep 0.1; i=$((i + 1)); done; has "$(cat "$T/log")" "$1" "$2"; }
F() { sh "$S/mg1300-$1" follow "$2"; sleep 0.2; }
for b in schedule leds split wgserver ddns usb hw; do F $b init; done
quiet() { : > "$T/log"; for b in schedule leds split wgserver ddns usb hw; do F $b; done; [ ! -s "$T/log" ] && ok "$1" || fail "$1 ($(cat "$T/log"))"; }
quiet "nothing changed: nothing done"
: > "$T/log"; uci set mg1300.sched_leds=schedule; uci set mg1300.sched_leds.enabled=1; uci set mg1300.sched_leds.off=22:15; uci set mg1300.sched_leds.on=07:00; uci set mg1300.sched_leds.days=1
F schedule; has "$(cat "$T/crontab")" "15 22 * * * /usr/sbin/mg1300-schedule sync" "schedule: cron has the new times"; logged "cron restart" "and runs by them"
mkdir -p "$T/state/sched"; echo off > "$T/state/sched/leds"; uci set mg1300.sched_leds.enabled=0; : > "$T/log"; F schedule
logged "led turnon" "schedule off while the LEDs are off: on again"
: > "$T/log"; uci set mg1300.leds.enabled=0; F leds; logged "led turnon" "LEDs by state off: OpenWrt's signals again"
: > "$T/log"; uci add_list mg1300.split.domain=example.org; F split; logged "dnsinit restart" "new domains: dnsmasq hands out their addresses"; logged "killswitch apply" "and the kill switch"
: > "$T/log"; uci set network.wgs0=interface; uci set network.wgs0.proto=wireguard; F wgserver; logged "killswitch apply" "server on: the kill switch covers it"
: > "$T/log"; uci set ddns.mg1300=service; uci set ddns.mg1300.enabled=1; F ddns; logged "ddnsinit restart" "dynamic DNS on: started"
: > "$T/log"; uci set ddns.mg1300.enabled=0; F ddns; logged "updater -S mg1300 stop" "dynamic DNS off: stopped"
P=$T/usb/usb2/2-0:1.0/usb2-port1/disable
uci set mg1300.usb.usb2_only=0; F usb; eq "$(cat "$P")" 0 "USB: the port on again"; uci set mg1300.usb.usb2_only=1; F usb; eq "$(cat "$P")" 1 "USB: at USB 2.0"
: > "$T/log"; uci set mg1300.hw.leds=0; F hw; logged "led restart" "LEDs not in use: given back to OpenWrt"
quiet "all followed once"
exit $FAIL
