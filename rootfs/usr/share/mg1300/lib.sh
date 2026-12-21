# shellcheck shell=sh
# Shared by the mg1300-* scripts of rc16 and later: JSON output, checks, addresses.

js() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\000-\037')"; }
# text with its line breaks
jtext() { printf '"%s"' "$(printf '%s\n' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\000-\011\013-\037' | awk '{ printf "%s%s", (NR > 1 ? "\\n" : ""), $0 }')"; }
tf() { [ "$1" = 1 ] && echo true || echo false; }
die() { printf '{"error":%s}\n' "$(js "$*")"; exit 1; }
done_ok() { echo '{"ok":true}'; }
# Save, then Save & Apply (#235): called from a LuCI page, a change that can lock you out goes into
# the caller's LuCI session (rpcd keeps it in /var/run/rpcd/uci-SESSION) instead of the live
# configuration. LuCI lists it under "Unsaved changes", Revert drops it, and its Save & Apply commits
# it with rollback. From the shell (no MG1300_STAGE) a change is committed at once, as before.
stage_dir() {
	case $MG1300_STAGE in ''|*[!0-9a-f]*) return 1 ;; esac
	[ ${#MG1300_STAGE} -eq 32 ] || return 1
	echo "${MG1300_RPCD_RUN:-/var/run/rpcd}/uci-$MG1300_STAGE"
}
staged() { stage_dir >/dev/null; }
# uci on the staged view: reads see what is staged, writes stay staged
ucs() {
	local d
	if d=$(stage_dir); then
		[ -d "$d" ] || { mkdir -p "$d" && chmod 700 "$d"; } || die "could not save the change"
		uci -q -P "$d" "$@"
	else
		uci -q "$@"
	fi
}
get() { ucs get "$1"; }
jf() { printf '%s' "$1" | jsonfilter -e "$2" 2>/dev/null | head -n 1; }
uptime_s() { cut -d. -f1 /proc/uptime 2>/dev/null || date +%s; }

is_flag() { case $1 in 0|1) ;; *) die "0 or 1" ;; esac; }
is_mac() { printf '%s' "$1" | grep -Eqx '([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}'; }
lower() { printf '%s' "$1" | tr 'A-F' 'a-f'; }
# no leading zeros: the system does not take them as an address
is_ip4() {
	printf '%s' "$1" | grep -Eqx '((0|[1-9][0-9]{0,2})\.){3}(0|[1-9][0-9]{0,2})' || return 1
	local IFS=. o
	for o in $1; do [ "$o" -le 255 ] || return 1; done
}
is_domain() {
	[ "${#1}" -le 253 ] || return 1
	printf '%s' "$1" | grep -Eqx '([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?'
}

# address -> number; octets with leading zeros would be octal, so they are stripped
ip2n() {
	printf '%s\n' "$1" | awk -F. '{ printf "%.0f\n", $1 * 16777216 + $2 * 65536 + $3 * 256 + $4 }'
}
# do two networks (address/prefix) overlap?
overlap() {
	local a b p pa=${1#*/} pb=${2#*/}
	p=$pa; [ "$pb" -lt "$p" ] && p=$pb
	a=$(ip2n "${1%/*}"); b=$(ip2n "${2%/*}")
	[ $((a >> (32 - p))) = $((b >> (32 - p))) ]
}

# the uplinks, in order of preference
uplinks() { local v; v=$(get mg1300.failover.uplinks); echo "${v:-wan tether_usb trm_wwan}"; }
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
		for o in lan guest wgs0 "$(get mg1300.switch.interface || echo wg0)"; do [ "$o" = "$me" ] || own_net "$o"; done)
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
	vpn=$(get mg1300.switch.interface || echo wg0)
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
	uci -q delete "firewall.$1_vpn"
	[ -n "$z" ] || return 0
	uci set "firewall.$1_vpn=forwarding"; uci set "firewall.$1_vpn.src=$1"; uci set "firewall.$1_vpn.dest=$z"
}

# access points of one of our networks (lan, guest): section names
aps_of() {
	local s
	for s in $(uci -q show wireless | sed -n "s/^wireless\.\([^.=]*\)=wifi-iface$/\1/p"); do
		[ "$(get "wireless.$s.mode")" = ap ] && [ "$(get "wireless.$s.network")" = "$1" ] && echo "$s"
	done
}

# work that cuts the connection of whoever asked for it: after the answer has gone out
later() {
	( sleep "${MG1300_LATER:-2}"; "$@" ) >/dev/null 2>&1 </dev/null &
}
