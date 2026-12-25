# Checks of TravelWrt, run by mg1300-selftest of openwrt-mango2 (sourced: ok, warn, fail, info
# and have come from there). Read-only, like the self-test.
# shellcheck shell=sh
# linked from the old directory too, for self-tests that only read that one: run once
[ -z "${TRAVELWRT_SELFTEST_RUN:-}" ] || return 0
TRAVELWRT_SELFTEST_RUN=1

# packages from configs/packages.txt
if have apk; then
	for pkg in wpad-mbedtls travelmate mwan3 wireguard-tools luci-proto-wireguard screen iperf3; do
		if apk info -e "$pkg" >/dev/null 2>&1; then ok "package $pkg"; else warn "package $pkg not installed"; fi
	done
else
	warn "apk not found, package checks skipped"
fi

# memory of the GL-MG1300 (travelwrt-mango2, #198, #200): the smaller kernel reserve and zram swap
if [ -f /etc/sysctl.d/20-travelwrt-memory.conf ]; then
	mf=$(cat /proc/sys/vm/min_free_kbytes 2>/dev/null)
	want=$(sed -n 's/^vm.min_free_kbytes *= *\([0-9]*\).*/\1/p' /etc/sysctl.d/20-travelwrt-memory.conf)
	if [ "$mf" = "$want" ]; then ok "kernel memory reserve $mf kB"; else warn "vm.min_free_kbytes is $mf, not $want as set in /etc/sysctl.d/20-travelwrt-memory.conf (reboot?)"; fi
	if grep -q '^/dev/zram' /proc/swaps 2>/dev/null; then ok "zram swap active"
	elif ! ls /etc/rc.d/S*zram >/dev/null 2>&1; then ok "zram swap switched off (/etc/init.d/zram enable)"
	else warn "no zram swap: /etc/init.d/zram start"; fi
fi

# slide switch service and upgrade keep list
if pgrep -f 'travelwrt-switch watch' >/dev/null 2>&1; then ok "travelwrt-switch is running"; else warn "travelwrt-switch is not running"; fi
if [ -f /lib/upgrade/keep.d/travelwrt ]; then ok "upgrade keep list present"; else warn "no /lib/upgrade/keep.d/travelwrt"; fi
# what the pages show on every load, read inside rpcd (#263): the ucode plugin answers
if [ -f /usr/share/rpcd/ucode/travelwrt ] && have ubus; then
	for m in vpn uplink clients path; do
		case $(ubus -t 5 call travelwrt-state "$m" 2>/dev/null) in
			'{'*'"error"'*) fail "rpcd travelwrt-state $m: an error (logread -e rpcd)" ;;
			'{'*) ok "rpcd travelwrt-state $m" ;;
			*) fail "rpcd travelwrt-state $m does not answer: /etc/init.d/rpcd restart" ;;
		esac
	done
fi
# uplink failover (#63): mwan3 watches the uplinks; switched off on purpose with travelwrt-failover off
if [ "$(uci -q get travelwrt.failover.enabled)" = 0 ]; then
	ok "failover switched off (travelwrt-failover on)"
elif [ -d /var/run/mwan3track ]; then
	ok "failover (mwan3) is running"
else
	warn "failover (mwan3) is not running: /etc/init.d/mwan3 start"
fi
# kill switch (#67): rules loaded whenever the switch asks for them
if [ -x /usr/sbin/travelwrt-killswitch ]; then
	ks=$(/usr/sbin/travelwrt-killswitch status)
	case $ks in *"not loaded"*) warn "$ks" ;; *) ok "$ks" ;; esac
fi
# DNS (#85, #104): dnsmasq reads travelwrt-dns's file; no left-over entries of a stopped DNS proxy
if [ -x /usr/sbin/travelwrt-dns ]; then
	case $(uci -q get 'dhcp.@dnsmasq[0].resolvfile') in
		*/resolv.conf.travelwrt) ok "DNS: $(/usr/sbin/travelwrt-dns status | sed -n 's/^mode: //p')" ;;
		*) warn "DNS: dnsmasq does not read /tmp/resolv.conf.d/resolv.conf.travelwrt; the tunnel's DNS is not preferred" ;;
	esac
	if ! /etc/init.d/https-dns-proxy enabled 2>/dev/null && uci -q get 'dhcp.@dnsmasq[0].server' | grep -q '127\.0\.0\.1#505'; then
		warn "DNS: dnsmasq still asks the stopped HTTPS DNS proxy (127.0.0.1#505x); remove those server entries"
	fi
fi
# Wi-Fi radios named after their band (#64)
for r in radio_2g radio_5g; do
	if [ "$(uci -q get "wireless.$r")" = wifi-device ]; then ok "Wi-Fi radio $r"; else warn "no Wi-Fi radio $r (see /etc/uci-defaults/10-travelwrt-radio-names)"; fi
done
