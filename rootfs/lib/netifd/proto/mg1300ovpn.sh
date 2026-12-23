#!/bin/sh
# netifd protocol of travelwrt-openvpn: the interface is an OpenVPN client, so ifup/ifdown,
# ifstatus, the firewall zone and the DNS handling work as for any other interface

[ -n "$INCLUDE_ONLY" ] || {
	. /lib/functions.sh
	. ../netifd-proto.sh
	init_proto "$@"
}

proto_mg1300ovpn_init_config() {
	proto_config_add_string config
	proto_config_add_string server
	proto_config_add_string username
	proto_config_add_string password
	no_device=1
	available=1
}

proto_mg1300ovpn_setup() {
	local iface=$1 config username password auth
	json_get_vars config username password
	[ -r "$config" ] || { proto_notify_error "$iface" NO_CONFIG; proto_block_restart "$iface"; return 1; }
	set -- --config "$config"
	if [ -n "$username" ]; then
		auth=/var/run/mg1300-ovpn-$iface.auth
		( umask 077; printf '%s\n%s\n' "$username" "$password" > "$auth" )
		set -- "$@" --auth-user-pass "$auth"
	fi
	# after the file, so that these win: netifd sets addresses and routes, from the up script
	proto_run_command "$iface" /usr/sbin/openvpn "$@" \
		--dev "tun-$iface" --dev-type tun --ifconfig-noexec --route-noexec --auth-nocache \
		--script-security 2 --setenv INTERFACE "$iface" \
		--up /usr/libexec/mg1300-ovpn-up --up-restart --down-pre
}

proto_mg1300ovpn_teardown() {
	rm -f "/var/run/mg1300-ovpn-$1.auth"
	proto_kill_command "$1"
}

[ -n "$INCLUDE_ONLY" ] || add_protocol mg1300ovpn
