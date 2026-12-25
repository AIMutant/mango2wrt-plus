#!/bin/sh
# shellcheck disable=SC2034 # no_device and available are read by netifd-proto.sh
# netifd protocol of travelwrt-openvpn: the interface is an OpenVPN client, so ifup/ifdown,
# ifstatus, the firewall zone and the DNS handling work as for any other interface

[ -n "$INCLUDE_ONLY" ] || {
	. /lib/functions.sh
	. ../netifd-proto.sh
	init_proto "$@"
}

proto_travelwrtovpn_init_config() {
	proto_config_add_string config
	proto_config_add_string server
	proto_config_add_string username
	proto_config_add_string password
	proto_config_add_string filesum
	no_device=1
	available=1
}

proto_travelwrtovpn_setup() {
	local iface=$1 config server username password auth ip host
	json_get_vars config server username password
	[ -r "$config" ] || { proto_notify_error "$iface" NO_CONFIG; proto_block_restart "$iface"; return 1; }
	# the server stays reachable beside the tunnel; asked for here, so that netifd removes the route
	# again with the interface
	for host in $server; do
		for ip in $(resolveip -t 10 "$host" 2>/dev/null); do
			proto_add_host_dependency "$iface" "$ip"
		done
	done
	set -- --config "$config"
	if [ -n "$username" ]; then
		auth=/var/run/travelwrt-ovpn-$iface.auth
		( umask 077; printf '%s\n%s\n' "$username" "$password" > "$auth" )
		set -- "$@" --auth-user-pass "$auth"
	fi
	# after the file, so that these win: netifd sets addresses and routes, from the up script
	proto_run_command "$iface" /usr/sbin/openvpn "$@" \
		--dev "tun-$iface" --dev-type tun --ifconfig-noexec --route-noexec --auth-nocache \
		--script-security 2 --setenv INTERFACE "$iface" \
		--up /usr/libexec/travelwrt-ovpn-up --up-restart --down-pre
}

proto_travelwrtovpn_teardown() {
	rm -f "/var/run/travelwrt-ovpn-$1.auth"
	proto_kill_command "$1"
}

[ -n "$INCLUDE_ONLY" ] || add_protocol travelwrtovpn
