# shellcheck shell=ash
# OpenVPN: the .ovpn file is taken as it is, except for lines that would run programs
# shellcheck disable=SC2034,SC2154 # read by travelwrt-tunnel; V_* are set there
PREFIX=ovpn
PROTO=travelwrtovpn
FIELDS="file username password"
CONFDIR=${TRAVELWRT_OVPN_DIR:-/etc/travelwrt-tunnel}

# directives that run a program or load code, open a way to control openvpn, or read or write
# other files: refused, not dropped, so that nothing works differently from what was pasted
BAD="up down route-up route-pre-down ipchange client-connect client-disconnect learn-address auth-user-pass-verify tls-verify plugin script-security iproute management config log log-append status writepid daemon inetd cd chroot askpass tls-export-cert up-restart pkcs11-providers providers engine dns-updown tls-crypt-v2-verify ignore-unknown-option"
# the blocks that hold a file's content; only a line with nothing but such a tag opens one
BLOCKS="ca|cert|key|tls-auth|tls-crypt|tls-crypt-v2|pkcs12|dh|secret|extra-certs|crl-verify|auth-user-pass|peer-fingerprint|verify-hash"

# the file without the marks of an editor: no byte order mark, no carriage returns
plain() { sed '1s/^\xef\xbb\xbf//' "$1" | tr -d '\r'; }

# the directives of a file, one a line; "setenv opt X" means X
directives() {
	plain "$1" | awk -v blocks="^<($BLOCKS)>$" '
		{ line = $0; gsub(/^[ \t]+|[ \t]+$/, "", line) }
		block != "" { if (line == "</" block ">") block = ""; next }
		line ~ blocks { block = substr(line, 2, length(line) - 2); next }
		line == "" || line ~ /^[#;]/ { next }
		{ n = split(line, f, /[ \t]+/)
		  for (i = 1; i <= n; i++) { gsub(/["\047\\]/, "", f[i]); sub(/^--/, "", f[i]) }
		  print (f[1] == "setenv" && f[2] == "opt") ? f[3] : f[1] }'
}

# the names of all servers, in the order of the file
remotes() { plain "$1" | awk '$1 == "remote" && !seen[$2]++ { printf "%s%s", (n++ ? " " : ""), $2 }'; }

t_set() {
	local word f cur keep
	# the file of the profile; a new one gets a new name, so that "Revert" and LuCI's rollback find
	# the one in use still there
	f=$(uci -q get "network.$IF.config")
	cur=$f
	if [ -n "${V_file:-}" ]; then
		[ -r "$V_file" ] || { echo "cannot read the file" >&2; return 1; }
		[ -n "$(remotes "$V_file")" ] || { echo "not an OpenVPN client file (no \"remote\" line)" >&2; return 1; }
		for word in $(directives "$V_file"); do
			case " $BAD " in *" $word "*) echo "not allowed in the file: $word" >&2; return 1 ;; esac
		done
		mkdir -p "$CONFDIR" && chmod 700 "$CONFDIR"
		f=$CONFDIR/openvpn-$IF-$(plain "$V_file" | sha256sum | cut -c1-8).conf
		( umask 077; plain "$V_file" > "$f" )
		# earlier files that neither the settings in use nor the saved ones name
		keep=$(command uci -q get "network.$IF.config")
		for word in "$CONFDIR/openvpn-$IF.conf" "$CONFDIR/openvpn-$IF"-*.conf; do
			[ "$word" = "$f" ] || [ "$word" = "$cur" ] || [ "$word" = "$keep" ] || rm -f "$word"
		done
	fi
	[ -s "$f" ] || { echo "no .ovpn file yet" >&2; return 1; }
	uci set "network.$IF.config=$f"
	uci set "network.$IF.server=$(remotes "$f")"
	# netifd must see a new file as a change
	uci set "network.$IF.filesum=$(sha256sum < "$f" | cut -c1-16)"
	# no user name: a file without one (certificate only)
	if [ -n "${V_username:-}" ]; then
		uci set "network.$IF.username=$V_username"
		[ -z "${V_password:-}" ] || uci set "network.$IF.password=$V_password"
	else
		uci -q delete "network.$IF.username"; uci -q delete "network.$IF.password"
	fi
	return 0
}

t_remove() { rm -f "$CONFDIR/openvpn-$IF.conf" "$CONFDIR/openvpn-$IF"-*.conf; }
