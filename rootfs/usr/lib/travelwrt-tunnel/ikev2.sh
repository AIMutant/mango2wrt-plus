# shellcheck shell=ash
# IKEv2 with user name and password (strongSwan)
# shellcheck disable=SC2034,SC2154 # read by travelwrt-tunnel; V_* are set there
PREFIX=ike
PROTO=travelwrtike
FIELDS="server username password remote_id file"
CONFDIR=${TRAVELWRT_OVPN_DIR:-/etc/travelwrt-tunnel}

t_set() {
	local k v f cur keep old
	case ${V_server:-} in ''|-*|*[!A-Za-z0-9._:-]*) echo "server: a name or an address" >&2; return 1 ;; esac
	for k in server username password remote_id; do
		eval "v=\${V_$k:-}"
		# an empty password keeps the stored one
		[ "$k" = password ] && [ -z "$v" ] && continue
		if [ -n "$v" ]; then uci set "network.$IF.$k=$v"; else uci -q delete "network.$IF.$k"; fi
	done
	# the certificate of the authority that signed the server's; none: the ones of the system
	if [ -n "${V_file:-}" ]; then
		grep -q 'BEGIN CERTIFICATE' "$V_file" || { echo "not a certificate in PEM form" >&2; return 1; }
		mkdir -p "$CONFDIR" && chmod 700 "$CONFDIR"
		# a new name, so that "Revert" and LuCI's rollback find the one in use still there
		f=$CONFDIR/ikev2-$IF-$(tr -d '\r' < "$V_file" | sha256sum | cut -c1-8).pem
		tr -d '\r' < "$V_file" > "$f"
		keep=$(command uci -q get "network.$IF.ca")
		cur=$(uci -q get "network.$IF.ca")
		for old in "$CONFDIR/ikev2-$IF.pem" "$CONFDIR/ikev2-$IF"-*.pem; do
			[ "$old" = "$f" ] || [ "$old" = "$cur" ] || [ "$old" = "$keep" ] || rm -f "$old"
		done
		uci set "network.$IF.ca=$f"
	fi
	return 0
}

t_remove() { rm -f "$CONFDIR/ikev2-$IF.pem" "$CONFDIR/ikev2-$IF"-*.pem; }
