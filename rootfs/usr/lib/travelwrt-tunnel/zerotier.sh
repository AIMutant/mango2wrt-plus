# shellcheck shell=ash
# ZeroTier: not a way to the internet but a private network the router joins. So it has no place
# on the slide switch and no kill switch: joined or not. ZeroTier's default route is never taken.
# shellcheck disable=SC2034,SC2154 # read by travelwrt-tunnel; V_* are set there
KIND=network
PREFIX=zt
FIELDS="network"
INITD=${TRAVELWRT_ZT_INITD:-/etc/init.d/zerotier}

# the devices of the LAN may reach the network, the network does not reach the router or them
zone() {
	uci set firewall.travelwrt_zt=zone
	uci set firewall.travelwrt_zt.name=zerotier
	uci set firewall.travelwrt_zt.input=REJECT
	uci set firewall.travelwrt_zt.output=ACCEPT
	uci set firewall.travelwrt_zt.forward=REJECT
	uci set firewall.travelwrt_zt.masq=1
	uci -q delete firewall.travelwrt_zt.device
	uci add_list firewall.travelwrt_zt.device='zt+'
	uci set firewall.travelwrt_zt_lan=forwarding
	uci set firewall.travelwrt_zt_lan.src=lan
	uci set firewall.travelwrt_zt_lan.dest=zerotier
	uci commit firewall
}

# n_on/n_off ID of the network
n_on() {
	uci -q delete zerotier.earth
	uci set zerotier.global=zerotier
	uci set zerotier.global.enabled=1
	uci set "zerotier.zt_$1=network"
	uci set "zerotier.zt_$1.id=$1"
	uci set "zerotier.zt_$1.allow_default=0"
	uci set "zerotier.zt_$1.allow_global=0"
	uci set "zerotier.zt_$1.allow_dns=0"
	uci commit zerotier
	zone
	"$INITD" enable
	"$INITD" restart >/dev/null 2>&1
}

n_off() {
	uci -q delete "zerotier.zt_$1"
	if uci -q show zerotier | grep -q '=network$'; then
		uci commit zerotier
		"$INITD" restart >/dev/null 2>&1
		return 0
	fi
	uci set zerotier.global.enabled=0
	uci commit zerotier
	"$INITD" stop >/dev/null 2>&1
	"$INITD" disable
	uci -q delete firewall.travelwrt_zt
	uci -q delete firewall.travelwrt_zt_lan
	uci commit firewall
}

# a new network: kept as a profile and joined; prints its ID
n_set() {
	case ${V_network:-} in *[!0-9a-f]*) V_network= ;; esac
	[ ${#V_network} = 16 ] || { echo "network ID: 16 hexadecimal digits" >&2; return 1; }
	uci set "travelwrt.zt_$V_network=ztprofile"
	uci commit travelwrt
	# from the page: saved first, joined with "Turn on"
	[ -n "${PLAN:-}" ] || n_on "$V_network"
	echo "zt-$V_network"
}

n_remove() { n_off "$1"; }

# ON, UP and ADDRESS (this router's there) of a network
n_status() {
	local line
	ON=false; UP=false; ADDRESS=""
	[ -n "$(uci -q get "zerotier.zt_$1.id")" ] || return 0
	ON=true
	# "200 listnetworks <id> <name> <mac> <status> <type> <dev> <addresses>"
	line=$(zerotier-cli listnetworks 2>/dev/null | grep " $1 " | head -n 1)
	case $line in *" OK "*) UP=true ;; esac
	ADDRESS=$(printf '%s' "$line" | awk '{ print $NF }')
	case $ADDRESS in *.*|*:*) ;; *) ADDRESS="" ;; esac
}
