#!/bin/sh
# Tests for mg1300-config-export / mg1300-config-import with a fake 'uci'.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
EXP=$ROOT/rootfs/usr/sbin/mg1300-config-export
IMP=$ROOT/rootfs/usr/sbin/mg1300-config-import
FX=$ROOT/tests/fixtures
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { grep -qF -- "$2" "$1" && ok "$3" || fail "$3"; }
hasnt(){ grep -qF -- "$2" "$1" && fail "$3" || ok "$3"; }

mkdir "$T/bin" "$T/etc"; cp "$FX/uci-shim" "$T/bin/uci"; chmod +x "$T/bin/uci"
echo "4.8.1" > "$T/etc/glversion"
printf 'ssh-ed25519 AAAAkey1 me@pc\n' > "$T/etc/authorized_keys"; mkdir "$T/etc/dropbear"; cp "$T/etc/authorized_keys" "$T/etc/dropbear/authorized_keys"

# ---- export
export UCI_DB=$FX/gl.uci
PATH=$T/bin:$PATH MG1300_ETC=$T/etc sh "$EXP" "$T/out.tar.gz" >/dev/null 2>&1 && ok "export runs" || fail "export runs"
[ "$(stat -c %a "$T/out.tar.gz" 2>/dev/null)" = 600 ] && ok "archive is mode 600" || fail "archive is mode 600"
mkdir "$T/x"; tar -xzf "$T/out.tar.gz" -C "$T/x"
C=$T/x/export.conf
has "$C" "ap.2g.ssid	Zuhause" "2.4 GHz SSID exported"
has "$C" "ap.5g.hidden	1" "hidden flag exported"
has "$C" "wg.0.end_point	vpn.example.org:51820" "WireGuard profile 0"
has "$C" "wg.1.name	Backup" "WireGuard profile 1"
has "$C" "lease.0.mac	aa:bb:cc:00:00:01" "static lease"
has "$C" "sta.ssid	Hotel WLAN" "repeater network"
has "$T/x/report.txt" "guest2g" "guest network reported as not migrated"
has "$T/x/report.txt" "port forwards" "port forwards reported as not migrated"
[ -f "$T/x/authorized_keys" ] && ok "ssh keys exported" || fail "ssh keys exported"

# ---- import, dry run
export UCI_DB=$FX/vanilla.uci
run() { PATH=$T/bin:$PATH MG1300_KEEP_BATCH=$T/batch sh "$IMP" "$@" > "$T/out.txt" 2>&1; }
run "$T/out.tar.gz" && ok "dry run exits 0" || fail "dry run exits 0"
has "$T/out.txt" "dry run: nothing changed" "dry run says so"
hasnt "$T/out.txt" "PRIVKEYPRIVKEY" "private key masked on screen"
hasnt "$T/out.txt" "geheim-2g" "wifi key masked on screen"
hasnt "$T/out.txt" "hotelkey" "uplink key masked on screen"
has "$T/out.txt" "network.wg0.private_key='********'" "mask marker shown"
has "$T/batch" "network.wg0.private_key='PRIVKEYPRIVKEY" "batch keeps the real key"
has "$T/batch" "set wireless.default_radio0.ssid='Zuhause'" "2.4 GHz goes to the radio with band 2g"
has "$T/batch" "set wireless.default_radio1.ssid='Zuhause-5G'" "5 GHz goes to the radio with band 5g"
has "$T/batch" "set wireless.default_radio0.key='geheim-2g-it'\\''s'" "apostrophe in a key is escaped"
has "$T/batch" "set wireless.default_radio1.hidden='1'" "hidden SSID kept"
has "$T/batch" "set wireless.default_radio0.disabled='0'" "AP is enabled when GL had no disabled flag"
hasnt "$T/batch" "disabled=''" "no empty option values"
has "$T/batch" "set network.wg0.auto='0'" "wg0 is not auto-started"
has "$T/batch" "set network.wg0.metric='1'" "wg0 has a lower metric than the uplink"
has "$T/batch" "add_list network.wg0.addresses='10.66.0.11/32'" "address kept"
has "$T/batch" "add_list network.wg1.addresses='10.70.0.2/32'" "address without mask gets /32"
has "$T/batch" "set network.wg0_peer.endpoint_host='vpn.example.org'" "endpoint host split"
has "$T/batch" "set network.wg0_peer.endpoint_port='51820'" "endpoint port split"
has "$T/batch" "set network.wg1_peer.endpoint_host='2001:db8::1'" "IPv6 endpoint host"
has "$T/batch" "set network.wg1_peer.endpoint_port='443'" "IPv6 endpoint port"
has "$T/batch" "add_list network.wg0_peer.allowed_ips='192.168.1.0/24'" "allowed_ips split at comma and space"
has "$T/batch" "set network.wg1_peer.preshared_key='PSKPSK" "preshared key kept"
has "$T/batch" "set wireless.trm_uplink1.ssid='Hotel WLAN'" "uplink wifi-iface"
has "$T/batch" "set wireless.trm_uplink1.device='radio1'" "uplink on the 5 GHz radio"
has "$T/batch" "add travelmate uplink" "travelmate uplink section"
has "$T/batch" "set dhcp.lease_gl0.ip='192.168.8.50'" "static lease"
has "$T/batch" "set system.@system[0].zonename='Europe/Berlin'" "time zone"
hasnt "$T/batch" "network.lan.ipaddr" "LAN address untouched by default"
has "$T/out.txt" "GL used 192.168.8.1" "LAN difference is reported"

run --lan "$T/out.tar.gz"
has "$T/batch" "set network.lan.ipaddr='192.168.8.1/24'" "--lan takes the address over, with a prefix (no /32)"
hasnt "$T/batch" "network.lan.netmask" "--lan writes no separate netmask"
run --no-wg --no-uplink --no-wifi "$T/out.tar.gz"
hasnt "$T/batch" "network.wg0" "--no-wg skips WireGuard"
hasnt "$T/batch" "trm_uplink1" "--no-uplink skips the uplink"
hasnt "$T/batch" "default_radio0.ssid" "--no-wifi skips Wi-Fi"

# default section missing: a new one is created
UCI_DB=$FX/gl.uci MG1300_RADIO_2G=radio0 MG1300_RADIO_5G=radio1 run "$T/out.tar.gz"
has "$T/batch" "set wireless.ap_2g=wifi-iface" "no default_radioN: a section is created"

# wrong input
sh "$IMP" "$T/nothing" >/dev/null 2>&1 && fail "missing archive is an error" || ok "missing archive is an error"
sh "$IMP" --apply "$T/out.tar.gz" >/dev/null 2>&1 && fail "--apply without uci fails" || ok "--apply without uci fails"
exit $FAIL
