#!/bin/sh
# Installs the packages of TravelWrt on a router with OpenWrt 25.12: on a GL-MG1300 (Mango 2)
# with openwrt-mango2, or on another travel router. Asks what to install, then adds this
# repository's package feed and its key, and installs with apk. Run it on the router, with an uplink:
#
#   wget -O /tmp/install.sh https://aimutant.github.io/travelwrt/install.sh && sh /tmp/install.sh
#
# (Download first, then run: the questions are read from the terminal.)
# Options:
#   -y   no questions: take the defaults (everything, the extras of the image)
#   -n   dry run: ask, then only print what would be done
#   -r   release candidates: the feed of release candidates instead of the releases
#   -h   this help
#
# On another router than the GL-MG1300 everything is offered except the online upgrade, which
# flashes images of the GL-MG1300; that router keeps its own updates. Kernel modules come from the
# official feed there (they fit the official images).
# The key below is the same as rootfs/etc/apk/keys/mango2wrt-plus.pem in the repository; the
# script writes it to /etc/apk/keys so that apk accepts the packages of the feed.

set -u

FEED_BASE=${MANGO2_FEED_BASE:-https://aimutant.github.io/travelwrt}
R=${MANGO2_ROOT:-}            # tests: a root folder instead of /
KEY_NAME=mango2wrt-plus.pem
KEY='-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEdD+gxzM1VH+ee3ZmTWJjyN/PyY04
k6IsK7yCCv5NmK9rSF+eMkd/r3VGacckK6qngpGOdYxB14TkGLWqMSLaNg==
-----END PUBLIC KEY-----'

YES=0 DRY=0 RC=0
while getopts ynrh o; do
	case $o in
		y) YES=1 ;;
		n) DRY=1 ;;
		r) RC=1 ;;
		*) sed -n '2,15s/^# \{0,1\}//p' "$0"; exit 0 ;;
	esac
done

say() { printf '%s\n' "$*"; }
die() { say "Error: $*" >&2; exit 1; }
run() {
	say "  > $*"
	[ "$DRY" = 1 ] && return 0
	"$@"
}

# ask "question" default(y|n) -> 0 for yes
ask() {
	local a d=$2
	if [ "$YES" = 1 ]; then [ "$d" = y ]; return; fi
	while :; do
		if [ "$d" = y ]; then printf '%s [Y/n] ' "$1"; else printf '%s [y/N] ' "$1"; fi
		read -r a || a=
		case ${a:-$d} in
			y|Y|yes|j|J|ja) return 0 ;;
			n|N|no|nein) return 1 ;;
		esac
	done
}

# ---- what runs here --------------------------------------------------------------------------
[ -f "$R/etc/openwrt_release" ] || die "this is not OpenWrt"
release=$(sed -n "s/^DISTRIB_RELEASE='\{0,1\}\([^']*\)'\{0,1\}$/\1/p" "$R/etc/openwrt_release")
series=$(printf '%s' "$release" | cut -d. -f1,2)
board=$(cat "$R/tmp/sysinfo/board_name" 2>/dev/null)
command -v apk >/dev/null 2>&1 || die "no apk: OpenWrt 25.12 or newer is needed"
# a router without a root password lets anyone in its network log in: not before one is set
awk -F: '$1 == "root" { exit ($2 == "" ? 1 : 0) }' "$R/etc/shadow" 2>/dev/null ||
	die "root has no password yet: set one first (passwd, or System > Administration)"
case $series in
	25.12) ;;
	*) die "OpenWrt $release: the packages are built for OpenWrt 25.12" ;;
esac
travelwrt=0
case $board in glinet,gl-mg1300) travelwrt=1 ;; esac
# memory in MB: what the router has now, what it has in total
mem() { awk -v k="$1:" '$1 == k { printf "%d", $2 / 1024; f = 1 } END { if (!f) printf 0 }' "$R/proc/meminfo" 2>/dev/null; }
MEM_FREE=$(mem MemAvailable) MEM_ALL=$(mem MemTotal)
mango2=0
[ -f "$R/etc/apk/repositories.d/mango2.list" ] && mango2=1

say "TravelWrt installer"
say "  OpenWrt $release, board ${board:-unknown}$([ "$mango2" = 1 ] && echo ', openwrt-mango2')"
[ "${MEM_FREE:-0}" = 0 ] || say "  Memory (RAM): $MEM_FREE MB available of $MEM_ALL MB"
if [ "$travelwrt" != 1 ]; then
	say "  Not a GL-MG1300: everything but the online upgrade of the Mango 2 images is offered."
	case $board in
		glinet,*) say "  The slide switch (BTN_0 on GL.iNet routers) controls the VPN as on the Mango 2." ;;
		*) say "  The switch function starts off here; choose one under TravelWrt > Tunnels > Switch & kill switch if your router has a switch." ;;
	esac
elif [ "$mango2" != 1 ]; then
	say "  No feed of openwrt-mango2 found: kernel modules (USB tethering, USB storage) may not install."
fi
say ""

channel=$series
[ "$RC" = 1 ] && channel=$series-rc
FEED=$FEED_BASE/$channel/packages.adb
# before the first release of a series there are only release candidates
reachable() { wget -q -O /dev/null "$1" >/dev/null 2>&1; }
if [ "$RC" != 1 ] && ! reachable "$FEED"; then
	if reachable "$FEED_BASE/$series-rc/packages.adb"; then
		say "There is no release for OpenWrt $series yet, only release candidates (test versions)."
		ask "Use the feed of release candidates? (run this script again after the first release to switch)" y || { say "Nothing done."; exit 0; }
		channel=$series-rc
		FEED=$FEED_BASE/$channel/packages.adb
		say ""
	else
		die "the feed $FEED cannot be reached: no uplink, or a login page not done yet"
	fi
fi

# ---- questions -------------------------------------------------------------------------------
# The memory figures were measured on a GL-MG1300 when idle: the services' own memory and the kernel
# modules. NEED adds up what the choice needs in addition, in MB: a part that is installed already
# (TravelWrt also under its names up to v25.12.7-mg1300.2) is in the memory in use.
PKGS='' NEED=0
add() { PKGS="$PKGS $*"; }
need() { # MB package...
	local mb=$1 p; shift
	for p; do ! apk info -e "$p" >/dev/null 2>&1 || return 0; done
	NEED=$((NEED + mb))
}
need_functions() { need 5 travelwrt mango2-travel; }
say "Select the packages. The figures show how much memory (RAM) each part needs when idle."
say ""
ALL=0 SWAP_DNS=0 LAN8=0

# what travelwrt-mango2 brings besides the online upgrade of the GL-MG1300 (packages/travelwrt-mango2/Makefile)
GENERIC_ALL="luci-app-travelwrt luci-theme-controlroom luci-app-travelwrt-sniffer luci-app-travelmate luci-app-mwan3 luci-proto-wireguard luci-mod-dashboard luci-theme-footstrap https-dns-proxy luci-app-https-dns-proxy adblock-fast luci-app-adblock-fast"
if [ "$travelwrt" = 1 ]; then
	q="Install everything of TravelWrt (start page, VPN switch, Travelmate, failover, theme, capture, online upgrade from TravelWrt)? [RAM: about 5 MB]"
else
	q="Install everything of TravelWrt (start page, VPN switch, Travelmate, failover, theme, capture)? [RAM: about 5 MB]"
fi
if ask "$q" y; then
	ALL=1
	need_functions
	# shellcheck disable=SC2086 # a list of package names
	if [ "$travelwrt" = 1 ]; then add travelwrt-mango2; else add $GENERIC_ALL; fi
else
	ask "  Start page, easy view and the travel-router functions (luci-app-travelwrt)? [RAM: about 5 MB]" y && need_functions && add luci-app-travelwrt
	ask "  Control Room theme? [RAM: none]" y && add luci-theme-controlroom
	ask "  Capture page (tcpdump, monitor mode)? [RAM: none until you record]" n && add luci-app-travelwrt-sniffer
fi
ask "USB tethering (Android, iPhone)? [RAM: less than 1 MB; 2 MB more with an iPhone connected]" y && add kmod-usb-net-rndis kmod-usb-net-cdc-ether kmod-usb-net-cdc-ncm kmod-usb-net-ipheth usbmuxd libimobiledevice-utils
USB_DRIVERS="kmod-usb-storage kmod-usb-storage-uas block-mount blkid kmod-fs-ext4 kmod-fs-vfat kmod-fs-exfat kmod-nls-utf8 kmod-nls-cp437 kmod-nls-iso8859-1"
ask "USB storage (stick, SSD: ext4, FAT, exFAT)? [RAM: about 1 MB]" y && need 1 kmod-usb-storage && add $USB_DRIVERS
# only with the pages of TravelWrt
case " $PKGS " in *" luci-app-travelwrt "*|*" travelwrt-mango2 "*) pages=1 ;; *) pages=0 ;; esac
if [ "$pages" = 1 ] && ask "Share a USB drive (network share and upload in the browser, page USB storage)? [RAM: none until switched on]" n; then
	add travelwrt-storage
	# the page needs the drivers, also when they were declined above
	# shellcheck disable=SC2086 # a list of package names
	case " $PKGS " in *" kmod-usb-storage "*) ;; *) need 1 kmod-usb-storage; add $USB_DRIVERS ;; esac
fi
ask "Tools (screen, iperf3, htop, nano)? [RAM: none until you use them]" y && add screen iperf3 htop nano
if ! apk info -e dnsmasq-full >/dev/null 2>&1; then
	ask "dnsmasq-full instead of dnsmasq (needed for VPN exceptions by domain)? [RAM: about the same as dnsmasq]" y && SWAP_DNS=1
fi
lan=$(uci -q get network.lan.ipaddr)
if [ -n "$lan" ] && [ "$lan" != 192.168.8.1 ]; then
	ask "LAN address $lan -> 192.168.8.1, as in the image (you reconnect afterwards)?" n && LAN8=1
fi

PKGS=$(printf '%s' "$PKGS" | sed 's/^ //')
[ -n "$PKGS" ] || [ "$SWAP_DNS" = 1 ] || [ "$LAN8" = 1 ] || { say "Nothing chosen."; exit 0; }

say ""
say "Feed:     $FEED"
say "Packages: ${PKGS:-none}"
if [ "${MEM_FREE:-0}" != 0 ]; then
	say "Memory:   about $NEED MB needed in addition, $MEM_FREE MB available now"
	[ $((MEM_FREE - NEED)) -ge 16 ] || say "          This is tight: less than 16 MB would stay available. Consider selecting fewer packages."
fi
[ "$SWAP_DNS" = 1 ] && say "Swap:     dnsmasq -> dnsmasq-full"
[ "$LAN8" = 1 ] && say "LAN:      192.168.8.1"
if [ "$travelwrt" = 1 ] && [ "$ALL" != 1 ] && [ "$mango2" = 1 ]; then
	say "Note: the online upgrade stays with openwrt-mango2. Its images do not contain these packages:"
	say "      after a new image run this script again (or choose everything: then the images of"
	say "      TravelWrt are offered, which have them built in)."
fi
say ""
ask "Go ahead?" y || { say "Nothing done."; exit 0; }

# ---- feed and key ----------------------------------------------------------------------------
say "Feed and key"
if [ "$DRY" = 1 ]; then
	say "  > write $R/etc/apk/keys/$KEY_NAME and $R/etc/apk/repositories.d/mango2-plus.list"
else
	mkdir -p "$R/etc/apk/keys" "$R/etc/apk/repositories.d"
	printf '%s\n' "$KEY" > "$R/etc/apk/keys/$KEY_NAME"
	printf '%s\n' "$FEED" > "$R/etc/apk/repositories.d/mango2-plus.list"
fi
run apk update || die "apk update failed: no uplink, a login page not done, or the feed is not there yet"

DONE="feed and key added"

# ---- packages --------------------------------------------------------------------------------
if [ -n "$PKGS" ]; then
	say "Packages"
	# packages with the names up to v25.12.7-mg1300.2 own the same files: they become the empty
	# transition packages first, their new names are installed, then the old ones can go
	OLD='' NEW=''
	for m in mango2-travel=travelwrt luci-app-mango2=luci-app-travelwrt mango2-sniffer=travelwrt-sniffer \
		luci-app-mango2-sniffer=luci-app-travelwrt-sniffer mango2-plus=travelwrt-mango2; do
		apk info -e "${m%%=*}" >/dev/null 2>&1 || continue
		OLD="$OLD ${m%%=*}"; NEW="$NEW ${m#*=}"
	done
	if [ -n "$OLD" ]; then
		say "  Packages with their earlier names found: moving them to the new names"
		# shellcheck disable=SC2086 # lists of package names
		run apk add -u $OLD || die "the earlier packages could not be updated. Changed so far: $DONE. Run the script again when the uplink works."
		# shellcheck disable=SC2086
		run apk add $NEW || die "the new names of the packages did not install. Changed so far: $DONE, earlier packages updated. Run the script again when the uplink works."
		# shellcheck disable=SC2086
		run apk del $OLD || say "  The empty packages with the earlier names stay; they do no harm."
		DONE="$DONE, packages moved to their new names"
	fi
	# travelwrt-mango2 brings its own release source instead of the one of openwrt-mango2 (they conflict);
	# if the packages do not install, the old one comes back
	released=0
	if [ "$ALL" = 1 ] && [ "$travelwrt" = 1 ] && apk info -e mango2-release >/dev/null 2>&1; then
		run apk del mango2-release && released=1
	fi
	# shellcheck disable=SC2086 # a list of package names
	if ! run apk add $PKGS; then
		[ "$released" = 1 ] && run apk add mango2-release
		die "apk add failed. Changed so far: $DONE$([ "$released" = 1 ] && echo ', mango2-release removed and put back'). Nothing else; run the script again when the uplink works."
	fi
	DONE="$DONE, packages installed"
fi

# ---- dnsmasq-full ----------------------------------------------------------------------------
# after the packages (they are downloaded through dnsmasq). The router's own name lookups go
# through dnsmasq: point them to the uplink's servers while it is swapped, and put dnsmasq back
# if dnsmasq-full does not install
if [ "$SWAP_DNS" = 1 ]; then
	say "dnsmasq -> dnsmasq-full"
	if [ "$DRY" != 1 ] && [ -s "$R/tmp/resolv.conf.d/resolv.conf.auto" ]; then
		cp "$R/tmp/resolv.conf.d/resolv.conf.auto" "$R/tmp/resolv.conf"
	fi
	run apk del dnsmasq
	if ! run apk add dnsmasq-full; then
		run apk add dnsmasq
		die "dnsmasq-full did not install; dnsmasq is back. Changed so far: $DONE."
	fi
	DONE="$DONE, dnsmasq-full"
fi

# ---- LAN address -----------------------------------------------------------------------------
# with travelwrt-lan (travelwrt): it refuses a range that the uplink or another network uses (#169)
# and sets the netmask; without it, nothing is changed
if [ "$LAN8" = 1 ]; then
	say "LAN address"
	if [ "$DRY" = 1 ] || command -v travelwrt-lan >/dev/null 2>&1; then
		run travelwrt-lan address 192.168.8.1 || { say "  LAN address not changed (see above); change it later under TravelWrt > More functions > Address range."; LAN8=0; }
	else
		say "  travelwrt-lan is not installed (start page and functions not chosen): LAN address not changed."
		LAN8=0
	fi
fi

say ""
say "Done. Restart the router to start everything: reboot"
[ "$LAN8" = 1 ] && say "Afterwards the router is on http://192.168.8.1"
say "Updates later: apk update && apk upgrade"
exit 0
