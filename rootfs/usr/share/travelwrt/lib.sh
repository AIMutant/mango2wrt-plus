# shellcheck shell=sh
# Shared by the travelwrt-* scripts of rc16 and later: JSON output, checks, addresses.

# plain text needs no other program (each one costs the router about 8 ms)
js() {
	case $1 in
		*[\\\"]*|*[![:print:]]*) printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\000-\037')" ;;
		*) printf '"%s"' "$1" ;;
	esac
}
# text with its line breaks
jtext() { printf '"%s"' "$(printf '%s\n' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\000-\011\013-\037' | awk '{ printf "%s%s", (NR > 1 ? "\\n" : ""), $0 }')"; }
tf() { [ "$1" = 1 ] && echo true || echo false; }
die() { printf '{"error":%s}\n' "$(js "$*")"; exit 1; }
done_ok() { echo '{"ok":true}'; }
# Save on a LuCI page (#235, #294): with TRAVELWRT_PLAN=1 a change is checked and worked out here, but
# not stored: the answer lists it, and the page stages it with LuCI's own uci.js, as every LuCI page
# does. LuCI then shows "Unsaved changes" at the top, whose Save & Apply commits it with rollback.
# (Where rpcd keeps the staged changes of a session is its secret since 2026-10.) From the shell a
# change is committed at once.
# TRAVELWRT_SID is the LuCI session: what waits in it under "Unsaved changes" counts as set then, for the
# next change (it builds on it) and for a status that fills a form (it shows it), as on LuCI's pages.
PLAN=
VIEW=
SID=$TRAVELWRT_SID
case $SID in *[!0-9a-f]*) SID= ;; esac
waiting=
[ -z "$SID" ] || waiting=$(ubus -t 5 call uci changes "{\"ubus_rpc_session\":\"$SID\"}" 2>/dev/null)
# no list in the answer: nothing waits
case $waiting in *'['*) ;; *) waiting= ;; esac
if [ "$TRAVELWRT_PLAN" = 1 ] || [ -n "$waiting" ]; then
	VIEW=$(mktemp -d) && mkdir "$VIEW/delta" && : > "$VIEW/ops" || die "There is not enough free memory."
	trap 'rm -rf "$VIEW"' EXIT
	trap 'exit 1' HUP INT TERM
	[ -z "$waiting" ] || printf '%s' "$waiting" | "${TRAVELWRT_STAGED_BIN:-/usr/libexec/travelwrt-staged}" | uci -q -P "$VIEW/delta" batch
	[ "$TRAVELWRT_PLAN" != 1 ] || PLAN=$VIEW
fi
unset TRAVELWRT_PLAN TRAVELWRT_SID waiting
planned() { [ -n "$PLAN" ]; }
# uci on the planned view: reads see what is planned, writes are noted for the answer
ucs() {
	[ -n "$VIEW" ] || { uci -q "$@"; return; }
	planned || { uci -q -P "$VIEW/delta" "$@"; return; }
	uci -q -P "$PLAN/delta" "$@" || return
	case $1 in set|delete|add_list|del_list) plan_note "$1" "$2" ;; esac
}
# config, section and option come from our scripts: only the value needs quoting
plan_note() { # command config.section[.option][=value]
	local at="${2%%=*}" v="${2#*=}" c s o="" i l=""
	c=${at%%.*}; s=${at#*.}
	case $s in *.*) o=${s#*.}; s=${s%%.*} ;; esac
	c="\"$c\",\"$s\""
	case $1 in
		set) [ -n "$o" ] && l="\"set\",$c,\"$o\",$(js "$v")" || l="\"add\",$c,$(js "$v")" ;;
		delete) [ -n "$o" ] && l="\"unset\",$c,\"$o\"" || l="\"remove\",$c" ;;
		# the whole list as it is then; its values (socket names) hold no spaces
		*) for i in $(uci -q -P "$PLAN/delta" get "$at"); do l="$l,$(js "$i")"; done
			# rpcd refuses an empty list
			[ -n "$l" ] && l="\"set\",$c,\"$o\",[${l#,}]" || l="\"unset\",$c,\"$o\"" ;;
	esac
	printf ',[%s]' "$l" >> "$PLAN/ops"
}
# "set config.section[.option]=value" lines from stdin in one go
ucs_batch() {
	local l
	planned || { uci -q batch; return; }
	cat > "$PLAN/batch"
	uci -q -P "$PLAN/delta" batch < "$PLAN/batch" || return
	while IFS= read -r l; do plan_note set "${l#set }"; done < "$PLAN/batch"
}
# a whole list in one go: config.section.option and its values (without spaces)
ucs_list() {
	local at=$1 i
	shift
	if ! planned; then
		uci -q delete "$at"
		for i in "$@"; do uci -q add_list "$at=$i"; done
		return 0
	fi
	uci -q -P "$PLAN/delta" delete "$at"
	for i in "$@"; do echo "add_list $at='$i'"; done | uci -q -P "$PLAN/delta" batch
	plan_note add_list "$at"
}
# the "follow" commands (/etc/init.d/travelwrt-apply): notes the settings $2 in the file $1 and tells
# whether they changed since the last time; never at the start ($3 init)
moved() {
	local old had=0
	[ ! -f "$1" ] || { had=1; old=$(cat "$1"); }
	printf '%s\n' "$2" > "$1"
	[ $had = 1 ] && [ "$3" != init ] && [ "$old" != "$2" ]
}
# the answer of a planned change; $1: more members, with a leading comma
plan_ok() { local l; l=$(cat "$PLAN/ops"); printf '{"ok":true,"changes":[%s]%s}\n' "${l#,}" "$1"; }
get() { ucs get "$1"; }
# For commands that rewrite whole sections (the tunnel profiles): they run against the staged view as
# they are, with plain "uci", and plan_diff makes the changes out of what differs afterwards.
PLAN_CONFS="network firewall dhcp travelwrt"
plan_snap() { local c; for c in $PLAN_CONFS; do command uci -q -X -P "$VIEW/delta" show "$c"; done; }
use_view() { # from here on, "uci" reads and writes the view only; nothing is committed
	planned && plan_snap > "$VIEW/was"
	uci() {
		local a
		for a in "$@"; do
			case $a in -*) continue ;; commit|revert) return 0 ;; *) break ;; esac
		done
		command uci -P "$VIEW/delta" "$@"
	}
}
# the answer of a planned command from the two snapshots; $1: more members, with a leading comma
plan_diff() {
	local ops lib
	plan_snap > "$VIEW/is"
	lib=${TRAVELWRT_LIB:-/usr/share/travelwrt/lib.sh}
	ops=$(awk -v q="'" -f "${lib%/*}/plan.awk" "$VIEW/was" "$VIEW/is") || die "Could not work out the changes."
	printf '{"ok":true,"changes":[%s]%s}\n' "$ops" "$1"
}
NL='
'
jf() { local v; [ -n "$1" ] || return 0; v=$(jsonfilter -s "$1" -e "$2" 2>/dev/null) || return 0; printf '%s\n' "${v%%"$NL"*}"; }
uptime_s() { cut -d. -f1 /proc/uptime 2>/dev/null || date +%s; }

is_flag() { case $1 in 0|1) ;; *) die "0 or 1" ;; esac; }
is_mac() { printf '%s' "$1" | grep -Eqx '([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}'; }
lower() { printf '%s' "$1" | tr 'A-F' 'a-f'; }
# no leading zeros: the system does not take them as an address
is_ip4() {
	local IFS=. o n=0
	case $1 in *[!0-9.]*|.*|*.|*..*) return 1 ;; esac
	for o in $1; do
		case $o in 0|[1-9]|[1-9][0-9]|[1-9][0-9][0-9]) [ "$o" -le 255 ] || return 1 ;; *) return 1 ;; esac
		n=$((n + 1))
	done
	[ $n = 4 ]
}
is_domain() {
	[ "${#1}" -le 253 ] || return 1
	printf '%s' "$1" | grep -Eqx '([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?'
}

# address -> number; octets with leading zeros would be octal, so they are stripped
ip2n() {
	local IFS=. a b c d
	# shellcheck disable=SC2086 # split at the dots
	set -- $1
	a=${1#"${1%%[!0]*}"}; b=${2#"${2%%[!0]*}"}; c=${3#"${3%%[!0]*}"}; d=${4#"${4%%[!0]*}"}
	echo $(( ${a:-0} * 16777216 + ${b:-0} * 65536 + ${c:-0} * 256 + ${d:-0} ))
}
# do two networks (address/prefix) overlap?
overlap() {
	local a b p pa=${1#*/} pb=${2#*/}
	p=$pa; [ "$pb" -lt "$p" ] && p=$pb
	a=$(ip2n "${1%/*}"); b=$(ip2n "${2%/*}")
	[ $((a >> (32 - p))) = $((b >> (32 - p))) ]
}

# the uplinks, in order of preference
uplinks() { local v; v=$(get travelwrt.failover.uplinks); echo "${v:-wan tether_usb trm_wwan}"; }
# networks the uplinks are in right now: "uplink address/prefix"
uplink_nets() {
	local u s a m
	for u in $(uplinks); do
		s=$(ifstatus "$u" 2>/dev/null) || continue
		[ "$(jf "$s" '@.up')" = true ] || continue
		a=$(jf "$s" '@["ipv4-address"][0].address'); m=$(jf "$s" '@["ipv4-address"][0].mask')
		is_ip4 "$a" && [ -n "$m" ] && echo "$u $a/$m"
	done
}
# address/prefix of an own network; 25.12 writes the prefix into ipaddr, older settings a netmask
own_net() {
	local a m
	a=$(get "network.$1.ipaddr" | cut -d' ' -f1); [ -n "$a" ] || a=$(get "network.$1.addresses" | cut -d' ' -f1)
	[ -n "$a" ] || return 1
	case $a in */*) echo "$a"; return ;; esac
	m=$(get "network.$1.netmask")
	case $m in
		255.255.0.0) echo "$a/16" ;; 255.0.0.0) echo "$a/8" ;;
		255.255.254.0) echo "$a/23" ;; 255.255.252.0) echo "$a/22" ;;
		255.255.255.128) echo "$a/25" ;; 255.255.255.192) echo "$a/26" ;;
		*) echo "$a/24" ;;
	esac
}
# a free 192.168.N.1 for an own network $1: not used by the others, the uplinks or the tunnel
free_addr() {
	local me=$1 used n o c
	used=$(uplink_nets | cut -d' ' -f2
		for o in lan guest wgs0 "$(get travelwrt.switch.interface || echo wg0)"; do [ "$o" = "$me" ] || own_net "$o"; done)
	for n in 8 9 18 28 38 48 58 68 78 88 98 108 118 128 138 148 158; do
		c=192.168.$n.1/24
		for o in $used; do
			case $o in *.*/*) overlap "$c" "$o" && continue 2 ;; esac
		done
		echo "192.168.$n.1"; return 0
	done
	return 1
}

# the firewall zone of the VPN, when it is neither "wan" nor one of our own networks
vpn_zone() {
	local i=0 name vpn
	vpn=$(get travelwrt.switch.interface || echo wg0)
	while name=$(get "firewall.@zone[$i].name"); do
		case " $(get "firewall.@zone[$i].network") " in *" $vpn "*)
			case $name in wan|lan|guest|wgserver) ;; *) echo "$name"; return ;; esac ;;
		esac
		i=$((i + 1))
	done
}
# let a zone of ours into the VPN's own zone; without one, only "wan" is needed
forward_to_vpn() { # zone
	local z
	z=$(vpn_zone)
	ucs delete "firewall.$1_vpn"
	[ -n "$z" ] || return 0
	ucs set "firewall.$1_vpn=forwarding"; ucs set "firewall.$1_vpn.src=$1"; ucs set "firewall.$1_vpn.dest=$z"
}

# wifi-iface sections of a mode in one of our networks, in order: one pass over the settings, as
# a uci call per section and option took the router about a second (#263)
ifaces_of() { # mode network
	ucs show wireless 2>/dev/null | awk -v want="$1" -v net="$2" '
		function val(v) { if (v ~ /^\047/) { v = substr(v, 2, length(v) - 2); gsub(/\047 \047/, " ", v) } return v }
		{ i = index($0, "="); k = substr($0, 10, i - 10); v = val(substr($0, i + 1)) }
		k !~ /\./ { if (v == "wifi-iface") o[++n] = k; next }
		{ j = index(k, "."); s = substr(k, 1, j - 1); opt = substr(k, j + 1); if (opt == "mode" || opt == "network") w[s, opt] = v }
		END { for (i = 1; i <= n; i++) if (w[o[i], "mode"] == want && w[o[i], "network"] == net) print o[i] }'
}
# access points of one of our networks (lan, guest): section names
aps_of() { ifaces_of ap "$1"; }

# random addresses of the access points (#202, travelwrt-wifi)
random_macs() { [ "$(get travelwrt.wifi.random_bssid)" = 1 ]; }
# a locally administered address of a single device: second digit 2, 6, a or e
random_mac() {
	local m b
	m=$(head -c 6 /dev/urandom | hexdump -v -e '1/1 "%02x "')
	b=$((0x${m%% *} & 252 | 2))
	printf '%02x %s' "$b" "${m#* }" | sed 's/ *$//; s/ /:/g'
}
give_mac() { # wifi-iface section
	local m
	m=$(random_mac)
	ucs set "wireless.$1.macaddr=$m"
	ucs set "wireless.$1.travelwrt_random=$m"
}

# the status of an interface straight from netifd: /sbin/ifstatus is a script that asks ubus
# twice (a stand-in of the tests comes first in PATH and is kept)
if [ "$(command -v ifstatus)" = /sbin/ifstatus ] && command -v ubus >/dev/null; then
	ifstatus() { ubus call "network.interface.$1" status 2>/dev/null; }
fi

# work that cuts the connection of whoever asked for it: after the answer has gone out
later() {
	( sleep "${TRAVELWRT_LATER:-2}"; "$@" ) >/dev/null 2>&1 </dev/null &
}
