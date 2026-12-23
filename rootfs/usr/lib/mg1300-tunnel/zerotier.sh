# shellcheck shell=ash
# ZeroTier: not a way to the internet but a private network the router joins. So it has no place
# on the slide switch and no kill switch: joined or not. ZeroTier's default route is never taken.
# shellcheck disable=SC2034,SC2154 # read by mg1300-tunnel; V_* are set there
KIND=network
IF='zt+'
FIELDS="network"
INITD=${MG1300_ZT_INITD:-/etc/init.d/zerotier}

# the devices of the LAN may reach the network, the network does not reach the router or them
zone() {
	uci set firewall.mg1300_zt=zone
	uci set firewall.mg1300_zt.name=zerotier
	uci set firewall.mg1300_zt.input=REJECT
	uci set firewall.mg1300_zt.output=ACCEPT
	uci set firewall.mg1300_zt.forward=REJECT
	uci set firewall.mg1300_zt.masq=1
	uci -q delete firewall.mg1300_zt.device
	uci add_list firewall.mg1300_zt.device='zt+'
	uci set firewall.mg1300_zt_lan=forwarding
	uci set firewall.mg1300_zt_lan.src=lan
	uci set firewall.mg1300_zt_lan.dest=zerotier
	uci commit firewall
}

n_set() {
	case ${V_network:-} in *[!0-9a-f]*) V_network= ;; esac
	[ ${#V_network} = 16 ] || { echo "network ID: 16 hexadecimal digits" >&2; return 1; }
	uci -q delete zerotier.earth
	uci set zerotier.global=zerotier
	uci set zerotier.global.enabled=1
	uci set zerotier.mg1300=network
	uci set "zerotier.mg1300.id=$V_network"
	uci set zerotier.mg1300.allow_default=0
	uci set zerotier.mg1300.allow_global=0
	uci set zerotier.mg1300.allow_dns=0
	uci commit zerotier
	zone
	"$INITD" enable
	"$INITD" restart >/dev/null 2>&1
}

n_remove() {
	"$INITD" stop >/dev/null 2>&1
	"$INITD" disable
	uci -q delete zerotier.mg1300
	uci set zerotier.global.enabled=0
	uci commit zerotier
	uci -q delete firewall.mg1300_zt
	uci -q delete firewall.mg1300_zt_lan
	uci commit firewall
}

# CONF, UP, SERVER (the network), USERNAME (this router's address there)
n_status() {
	local line
	SERVER=$(uci -q get zerotier.mg1300.id); USERNAME=""; CONF=false; UP=false
	[ -n "$SERVER" ] || return 0
	CONF=true
	# "200 listnetworks <id> <name> <mac> <status> <type> <dev> <addresses>"
	line=$(zerotier-cli listnetworks 2>/dev/null | grep " $SERVER " | head -n 1)
	case $line in *" OK "*) UP=true ;; esac
	USERNAME=$(printf '%s' "$line" | awk '{ print $NF }')
	case $USERNAME in *.*|*:*) ;; *) USERNAME="" ;; esac
}
