# shellcheck shell=ash
# OpenConnect (AnyConnect, ocserv, GlobalProtect, …): netifd has the protocol already
# shellcheck disable=SC2034,SC2154 # read by travelwrt-tunnel; V_* are set there
PREFIX=oc
PROTO=openconnect
FIELDS="server username password serverhash vpn_protocol authgroup"

t_set() {
	local k v
	case ${V_server:-} in ''|-*|*[!A-Za-z0-9._:/-]*) echo "server: a name or an https address" >&2; return 1 ;; esac
	case ${V_vpn_protocol:-anyconnect} in anyconnect|nc|gp|pulse|f5|fortinet|array) ;; *) echo "unknown protocol" >&2; return 1 ;; esac
	for k in $FIELDS; do
		eval "v=\${V_$k:-}"
		# an empty password keeps the stored one
		[ "$k" = password ] && [ -z "$v" ] && continue
		if [ -n "$v" ]; then uci set "network.$IF.$k=$v"; else uci -q delete "network.$IF.$k"; fi
	done
	return 0
}

t_remove() { :; }
