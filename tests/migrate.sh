#!/bin/sh
# travelwrt-migrate (#303): a router with the names up to v25.12.7-mg1300.6, on a copy of its files.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
M=$ROOT/rootfs/usr/sbin/travelwrt-migrate
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok() { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has() { grep -qF -- "$2" "$1" && ok "$3" || fail "$3: not in ${1#"$R"}: $2"; }
hasnt() { grep -qF -- "$2" "$1" && fail "$3: still in ${1#"$R"}: $2" || ok "$3"; }

R=$T/r; mkdir -p "$R/etc/config" "$R/etc/crontabs" "$R/etc/init.d" "$R/etc/rc.d" "$R/etc/mg1300-tunnel" "$T/bin" "$T/sbin"
cat > "$R/etc/config/mg1300" <<'E'
config switch 'switch'
	option interface 'wg0'
	option action 'wireguard'

config storage 'storage'
	option smb '1'
E
echo "config travelwrt 'default'" > "$R/etc/config/travelwrt"
cat > "$R/etc/config/wireless" <<'E'
config wifi-iface 'default_radio_2g'
	option ssid 'mg1300_home'
	option key 'mg1300-secret'
	option identity 'mg1300_alice'
	option mg1300_first '1'
	option mg1300_off '1'
E
cat > "$R/etc/config/network" <<'E'
config interface 'vpn1'
	option proto 'mg1300ovpn'
	option config '/etc/mg1300-tunnel/vpn1.ovpn'

config interface 'vpn2'
	option proto 'mg1300ike'
E
cat > "$R/etc/config/dhcp" <<'E'
config ipset 'mg1300_split'
	option table 'mg1300_split'
config dnsmasq
	option resolvfile '/tmp/resolv.conf.d/resolv.conf.mg1300'
E
cat > "$R/etc/config/firewall" <<'E'
config zone 'mg1300_zt'
config forwarding 'mg1300_zt_lan'
E
printf '%s\n' "config service 'mg1300'" "	option interface 'wan'" > "$R/etc/config/ddns"
cat > "$R/etc/config/travelmate" <<'E'
config uplink 'mg1300_hotel'
	option script '/etc/travelmate/mg1300-click.login'
E
printf '%s\n' '0 23 * * * /usr/sbin/mg1300-schedule wifi off # mg1300-schedule' '1 1 * * * /usr/bin/mine' > "$R/etc/crontabs/root"
echo "key" > "$R/etc/mg1300-tunnel/vpn1.key"; chmod 600 "$R/etc/mg1300-tunnel/vpn1.key"
echo "pw" > "$R/etc/mg1300-storage.pw"
for s in switch dns tor; do
	printf '#!/bin/sh\necho "%s $1" >> "%s/init.log"\n' "$s" "$T" > "$R/etc/init.d/travelwrt-$s"; chmod +x "$R/etc/init.d/travelwrt-$s"
done
ln -s ../init.d/mg1300-switch "$R/etc/rc.d/S99mg1300-switch"
ln -s ../init.d/mg1300-dns "$R/etc/rc.d/S18mg1300-dns"
mkdir -p "$R/var/run/mg1300-switch" "$R/usr/share/nftables.d/ruleset-post"; echo on > "$R/var/run/mg1300-switch/position"
echo old > "$R/usr/share/nftables.d/ruleset-post/30-mg1300-tor.nft"
for c in logger ubus; do printf '#!/bin/sh\n' > "$T/bin/$c"; chmod +x "$T/bin/$c"; done
# nft: the tables are files; the new commands "load" theirs
mkdir -p "$T/tables"
cat > "$T/bin/nft" <<'E'
#!/bin/sh
case "$1" in list) [ -e "$TABLES/$4" ] ;; delete) echo "delete $4" >> "$TABLES/../nft.log"; rm "$TABLES/$4" ;; esac
E
cat > "$T/sbin/travelwrt-killswitch" <<'E'
#!/bin/sh
echo "apply killswitch" >> "$TABLES/../nft.log"; [ -z "${KS_FAIL:-}" ] || exit 1; [ -n "${KS_OFF:-}" ] || : > "$TABLES/travelwrt_killswitch"
E
chmod +x "$T/bin/nft" "$T/sbin/travelwrt-killswitch"
run() { env PATH="$T/bin:$PATH" TABLES="$T/tables" TRAVELWRT_MIGRATE_ROOT="$R" TRAVELWRT_NFT="$T/bin/nft" TRAVELWRT_MIGRATE_SBIN="$T/sbin" ${KS_FAIL:+KS_FAIL=1} ${KS_OFF:+KS_OFF=1} ${SH:-sh} "$M" > "$T/out" 2>&1; }

: > "$T/tables/mg1300_killswitch"
KS_FAIL=1; run; KS_FAIL=
[ -e "$T/tables/mg1300_killswitch" ] && ok "new kill switch does not load: the old one stays" || fail "old kill switch removed without a successor"
: > "$T/nft.log"; run
[ "$(tr '\n' ' ' < "$T/nft.log")" = "apply killswitch delete mg1300_killswitch " ] && ok "new kill switch first, then the old one goes" || fail "order: $(cat "$T/nft.log")"

rm "$T/tables/travelwrt_killswitch"; : > "$T/tables/mg1300_killswitch"; KS_OFF=1; run; KS_OFF=
[ ! -e "$T/tables/mg1300_killswitch" ] && ok "no kill switch wanted any more: the old table goes" || fail "old table stays with the kill switch off"

[ "$(cat "$R/var/run/travelwrt-switch/position")" = on ] && ok "the switch's position taken along" || fail "position"
[ -e "$R/usr/share/nftables.d/ruleset-post/30-mg1300-tor.nft" ] && ok "Tor rules stay without the new Tor command" || fail "old Tor rules gone too early"
printf '#!/bin/sh\n' > "$T/sbin/travelwrt-tor"; chmod +x "$T/sbin/travelwrt-tor"; run
[ ! -e "$R/usr/share/nftables.d/ruleset-post/30-mg1300-tor.nft" ] && ok "old Tor rules go once the new command applied" || fail "old Tor rules stay"
has "$R/etc/config/travelwrt" "option smb '1'" "settings taken over"
has "$R/etc/config/mg1300" "config storage" "the old settings file stays"
W=$R/etc/config/wireless
has "$W" "option ssid 'mg1300_home'" "a Wi-Fi name with mg1300 stays"
has "$W" "option key 'mg1300-secret'" "and its password"
has "$W" "option identity 'mg1300_alice'" "and a login name"
has "$W" "option travelwrt_first '1'" "our marks renamed"
has "$W" "option travelwrt_off '1'" "also the second one"
N=$R/etc/config/network
has "$N" "'travelwrtovpn'" "OpenVPN protocol"; has "$N" "'travelwrtike'" "IKEv2 protocol"
has "$N" "/etc/travelwrt-tunnel/vpn1.ovpn" "path of our file"
has "$R/etc/config/dhcp" "config ipset 'travelwrt_split'" "section name"
has "$R/etc/config/dhcp" "option table 'travelwrt_split'" "value naming our table"
has "$R/etc/config/dhcp" "resolv.conf.travelwrt'" "resolv file"
hasnt "$R/etc/config/firewall" "mg1300" "firewall sections"
has "$R/etc/config/ddns" "config service 'travelwrt'" "DDNS service"
hasnt "$R/etc/config/travelmate" "mg1300" "Travelmate: uplink and login script"
has "$R/etc/crontabs/root" "/usr/sbin/travelwrt-schedule wifi off # travelwrt-schedule" "crontab"
has "$R/etc/crontabs/root" "/usr/bin/mine" "other cron lines stay"
[ "$(cat "$R/etc/travelwrt-tunnel/vpn1.key")" = key ] && [ -n "$(find "$R/etc/travelwrt-tunnel/vpn1.key" -perm 600)" ] && ok "keys copied, same permissions" || fail "keys"
[ -f "$R/etc/travelwrt-storage.pw" ] && ok "storage password copied" || fail "storage password"
[ "$(sort "$T/init.log" | tr '\n' ' ')" = "dns enable switch enable " ] && ok "services that were on are on, others not" || fail "services: $(cat "$T/init.log")"
[ ! -e "$R/etc/rc.d/S99mg1300-switch" ] && [ ! -L "$R/etc/rc.d/S99mg1300-switch" ] && ok "old start links removed" || fail "old start links"
has "$R/etc/travelwrt-migrate.bak/etc/config/network" "mg1300ovpn" "changed files saved once"

sums() { find "$R/etc" -type f | sort | xargs sha256sum; }
sums > "$T/once"; : > "$T/init.log"; run
sums | cmp -s - "$T/once" && [ ! -s "$T/out" ] && ok "a second run changes nothing" || fail "second run: $(cat "$T/out")"
# settings changed since: the old file must not come back
sed -i "s/option smb '1'/option smb '0'/" "$R/etc/config/travelwrt"; run
has "$R/etc/config/travelwrt" "option smb '0'" "later changes stay"
# an old backup restored: another old file
sed -i "s/'wg0'/'wg1'/" "$R/etc/config/mg1300"; echo restored > "$R/etc/mg1300-tunnel/vpn1.key"; run
[ "$(cat "$R/etc/travelwrt-tunnel/vpn1.key")" = restored ] && [ "$(cat "$R/etc/travelwrt-migrate.bak/etc/travelwrt-tunnel/vpn1.key")" = key ] && ok "restored backup: its keys, the others saved" || fail "restored keys"
has "$R/etc/config/travelwrt" "option interface 'wg1'" "restored backup: taken over again"
# interrupted before the mark was written
rm "$R/etc/travelwrt-migrated"; : > "$R/etc/config/travelwrt.new"; run
[ ! -e "$R/etc/config/travelwrt.new" ] && [ -s "$R/etc/travelwrt-migrated" ] && ok "after an interruption: finished" || fail "interrupted run"
# a router without old names
R=$T/fresh; mkdir -p "$R/etc/config"; echo "config travelwrt 'default'" > "$R/etc/config/travelwrt"; run
[ ! -s "$T/out" ] && [ ! -e "$R/etc/travelwrt-migrated" ] && ok "fresh install: nothing to do" || fail "fresh: $(cat "$T/out")"
exit $FAIL
