# shellcheck shell=ash
# OpenVPN: the .ovpn file is taken as it is, except for lines that would run programs
# shellcheck disable=SC2034,SC2154 # read by mg1300-tunnel; V_* are set there
IF=ovpn0
PROTO=mg1300ovpn
FIELDS="file username password"
CONFDIR=${MG1300_OVPN_DIR:-/etc/mg1300-tunnel}

# directives that run a program or load code, open a way to control openvpn, or read or write
# other files: refused, not dropped, so that nothing works differently from what was pasted
BAD="up down route-up route-pre-down ipchange client-connect client-disconnect learn-address auth-user-pass-verify tls-verify plugin script-security iproute management config log log-append status writepid daemon inetd cd chroot askpass tls-export-cert up-restart pkcs11-providers providers engine"

t_set() {
	local word
	if [ -n "${V_file:-}" ]; then
		[ -r "$V_file" ] || { echo "cannot read the file" >&2; return 1; }
		grep -q '^[[:space:]]*remote[[:space:]]' "$V_file" || { echo "not an OpenVPN client file (no \"remote\" line)" >&2; return 1; }
		for word in $(tr -d '\r' < "$V_file" | awk '/^[[:space:]]*<[a-z0-9-]+>/ { if ($1 != "<connection>") block = 1 } /^[[:space:]]*<\// { block = 0; next } !block && $1 !~ /^[#;]/ { sub(/^--/, "", $1); gsub(/["\047\\]/, "", $1); print $1 }'); do
			case " $BAD " in *" $word "*) echo "not allowed in the file: $word" >&2; return 1 ;; esac
		done
		mkdir -p "$CONFDIR" && chmod 700 "$CONFDIR"
		( umask 077; tr -d '\r' < "$V_file" > "$CONFDIR/openvpn.conf" )
	fi
	[ -s "$CONFDIR/openvpn.conf" ] || { echo "no .ovpn file yet" >&2; return 1; }
	uci set "network.$IF.config=$CONFDIR/openvpn.conf"
	uci set "network.$IF.server=$(awk '$1 == "remote" { print $2; exit }' "$CONFDIR/openvpn.conf" | tr -d '\r')"
	if [ -n "${V_username:-}" ]; then uci set "network.$IF.username=$V_username"; fi
	if [ -n "${V_password:-}" ]; then uci set "network.$IF.password=$V_password"; fi
	return 0
}

t_remove() { rm -f "$CONFDIR/openvpn.conf"; }
