#!/bin/sh
# shellcheck disable=SC2034 # no_device and available are read by netifd-proto.sh
# netifd protocol of travelwrt-ikev2: an IKEv2 client with user name and password (EAP-MSCHAPv2),
# as most providers and company gateways offer it. The traffic goes through an xfrm interface, so
# that routes, the firewall zone and the kill switch work as for any other tunnel.

[ -n "$INCLUDE_ONLY" ] || {
	. /lib/functions.sh
	. ../netifd-proto.sh
	init_proto "$@"
}

proto_travelwrtike_init_config() {
	proto_config_add_string server
	proto_config_add_string username
	proto_config_add_string password
	proto_config_add_string remote_id
	proto_config_add_string ca
	no_device=1
	available=1
}

proto_travelwrtike_setup() {
	local iface=$1 server ip
	json_get_vars server
	[ -n "$server" ] || { proto_notify_error "$iface" NO_SERVER; proto_block_restart "$iface"; return 1; }
	# the server stays reachable beside the tunnel
	for ip in $(resolveip -t 10 "$server" 2>/dev/null); do
		proto_add_host_dependency "$iface" "$ip"
	done
	proto_run_command "$iface" /usr/libexec/travelwrt-ike-run "$iface"
}

proto_travelwrtike_teardown() {
	proto_kill_command "$1"
}

[ -n "$INCLUDE_ONLY" ] || add_protocol travelwrtike
