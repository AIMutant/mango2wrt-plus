#!/bin/sh
# Tests for install.sh (packages of TravelWrt on openwrt-mango2): a fake root, apk and uci.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/install.sh
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
cat > "$T/bin/apk" <<'X'
#!/bin/sh
echo "apk $*" >> "$LOG"
case $1 in
	info) [ "$2" = -e ] && case " $INSTALLED " in *" $3 "*) exit 0 ;; esac; exit 1 ;;
	add) [ -n "${APK_FAIL:-}" ] && case " $* " in *" $APK_FAIL "*) exit 1 ;; esac ;;
esac
exit 0
X
cat > "$T/bin/uci" <<'X'
#!/bin/sh
echo "uci $*" >> "$LOG"
[ "$1" = -q ] && shift
[ "$1" = get ] && [ "$2" = network.lan.ipaddr ] && echo "${LAN:-192.168.1.1}"
exit 0
X
cat > "$T/bin/wget" <<'X'
#!/bin/sh
for a; do u=$a; done
case $u in *"${WGET_FAIL:-@none@}"*) exit 1 ;; esac
exit 0
X
cat > "$T/bin/travelwrt-lan" <<'X'
#!/bin/sh
echo "travelwrt-lan $*" >> "$LOG"
[ -z "${LAN_FAIL:-}" ]
X
chmod +x "$T/bin/apk" "$T/bin/uci" "$T/bin/wget" "$T/bin/travelwrt-lan"
N=0
root() { # board release mango2
	N=$((N + 1)); r=$T/root-$N; rm -rf "$r"; mkdir -p "$r/etc" "$r/tmp/sysinfo" "$r/tmp/resolv.conf.d"
	echo "$1" > "$r/tmp/sysinfo/board_name"
	printf "DISTRIB_ID='OpenWrt'\nDISTRIB_RELEASE='%s'\n" "$2" > "$r/etc/openwrt_release"
	[ "$3" = 1 ] && mkdir -p "$r/etc/apk/repositories.d" && echo https://example.org/x/packages.adb > "$r/etc/apk/repositories.d/mango2.list"
	echo "nameserver 192.0.2.53" > "$r/tmp/resolv.conf.d/resolv.conf.auto"
	echo 'root:$5$x$y:0:0:99999:7:::' > "$r/etc/shadow"
	echo "$r"
}
go() { # root answers args...
	r=$1; a=$2; shift 2
	: > "$T/log"
	printf '%s' "$a" | LOG=$T/log MANGO2_ROOT=$r PATH=$T/bin:$PATH sh "$S" "$@" > "$T/out" 2>&1
}

# the embedded key is the repository's key
k=$(sed -n "/^KEY='/,/'\$/p" "$S" | sed "s/^KEY='//; s/'\$//")
[ "$k" = "$(cat "$ROOT/rootfs/etc/apk/keys/mango2wrt-plus.pem")" ] && ok "embedded key = rootfs key" || fail "embedded key differs from rootfs/etc/apk/keys/mango2wrt-plus.pem"

# -y on openwrt-mango2, GL-MG1300: everything, extras, dnsmasq-full, LAN untouched
R=$(root glinet,gl-mg1300 25.12.6 1)
INSTALLED="dnsmasq mango2-release" go "$R" "" -y; rc=$?
[ $rc = 0 ] && ok "-y runs" || { fail "-y runs ($rc)"; cat "$T/out"; }
grep -q "^apk del mango2-release$" "$T/log" && ok "mango2-release removed before travelwrt-mango2" || fail "mango2-release removed"
grep -q "^apk add travelwrt-mango2 kmod-usb-net-rndis.* kmod-usb-storage .*screen iperf3 htop nano$" "$T/log" && ok "everything with the extras of the image" || fail "packages: $(grep 'apk add' "$T/log")"
grep -q "^apk del dnsmasq$" "$T/log" && grep -q "^apk add dnsmasq-full$" "$T/log" && ok "dnsmasq swapped" || fail "dnsmasq swap"
[ "$(cat "$R/tmp/resolv.conf")" = "nameserver 192.0.2.53" ] && ok "name lookups to the uplink while dnsmasq is swapped" || fail "resolv.conf during the swap"
[ "$(cat "$R/etc/apk/repositories.d/mango2-plus.list")" = "https://aimutant.github.io/travelwrt/25.12/packages.adb" ] && ok "feed of the releases" || fail "feed list"
cmp -s "$R/etc/apk/keys/mango2wrt-plus.pem" "$ROOT/rootfs/etc/apk/keys/mango2wrt-plus.pem" && ok "key written" || fail "key written"
! grep -q "uci set" "$T/log" && ok "LAN address untouched by default" || fail "LAN changed by default"
n1=$(grep -n "^apk update" "$T/log" | cut -d: -f1); n2=$(grep -n "^apk add travelwrt-mango2" "$T/log" | cut -d: -f1)
[ -n "$n1" ] && [ -n "$n2" ] && [ "$n1" -lt "$n2" ] && ok "apk update before apk add" || fail "order update/add"

# -r: feed of release candidates
R=$(root glinet,gl-mg1300 25.12.6 1)
INSTALLED="dnsmasq-full" go "$R" "" -y -r
grep -q "/25.12-rc/packages.adb" "$R/etc/apk/repositories.d/mango2-plus.list" && ok "-r: feed of release candidates" || fail "-r feed"
! grep -q "^apk del dnsmasq$" "$T/log" && ok "dnsmasq-full already there: no swap" || fail "swap although dnsmasq-full is there"

# no release yet, only release candidates: their feed, with a note
R=$(root glinet,gl-mg1300 25.12.6 1)
WGET_FAIL=/25.12/ INSTALLED="dnsmasq-full" go "$R" "" -y
grep -q "/25.12-rc/packages.adb" "$R/etc/apk/repositories.d/mango2-plus.list" && grep -q "only release candidates" "$T/out" && ok "no release yet: feed of release candidates" || fail "fallback to rc feed"
R=$(root glinet,gl-mg1300 25.12.6 1)
WGET_FAIL=aimutant go "$R" "" -y; [ $? != 0 ] && grep -q "cannot be reached" "$T/out" && [ ! -e "$R/etc/apk/repositories.d/mango2-plus.list" ] && ok "no feed reachable: stop before any change" || fail "unreachable feed"

# answers: not everything, only the theme, no extras, LAN to 192.168.8.1, go ahead
R=$(root glinet,gl-mg1300 25.12.6 1)
INSTALLED="dnsmasq-full" go "$R" "n
n
y
n
n
n
n
y
y
"
grep -q "^apk add luci-theme-controlroom$" "$T/log" && ok "answers: only the theme" || fail "answers: $(grep 'apk add' "$T/log")"
! grep -q "mango2-release" "$T/log" && ok "mango2-release kept without travelwrt-mango2" || fail "mango2-release touched"
grep -q "^travelwrt-lan address 192.168.8.1$" "$T/log" && ok "LAN address on request, through travelwrt-lan (checks the uplink range)" || fail "LAN on request"
! grep -q "uci set" "$T/log" && ok "no plain uci set of the LAN address" || fail "plain uci for the LAN"
grep -q "online upgrade stays with openwrt-mango2" "$T/out" && ok "warning: images of openwrt-mango2 do not have the packages" || fail "warning missing"

# answering no at the end changes nothing
R=$(root glinet,gl-mg1300 25.12.6 1)
INSTALLED="dnsmasq-full" go "$R" "y
n
n
n
n
n
n
"
[ ! -e "$R/etc/apk/repositories.d/mango2-plus.list" ] && ! grep -q "^apk add\|^apk update" "$T/log" && ok "no at the end: nothing done" || fail "no at the end"

# -n: dry run writes nothing, runs no apk add
R=$(root glinet,gl-mg1300 25.12.6 1)
INSTALLED="dnsmasq" go "$R" "" -y -n
[ ! -e "$R/etc/apk/keys/mango2wrt-plus.pem" ] && ! grep -v "^apk info" "$T/log" | grep -q "^apk " && grep -q "> apk add travelwrt-mango2" "$T/out" && ok "-n: only printed" || fail "-n: $(cat "$T/log")"

# another travel router: everything but travelwrt-mango2 (online upgrade of the Mango 2 images)
R=$(root glinet,gl-mt3000 25.12.6 0)
INSTALLED="dnsmasq" go "$R" "" -y
grep -q "^apk add luci-app-travelwrt luci-theme-controlroom luci-app-travelwrt-sniffer .*kmod-usb-net-rndis" "$T/log" && ! grep -q "travelwrt-mango2\|mango2-release" "$T/log" && ok "other router: everything but the online upgrade" || fail "other router: $(grep 'apk add' "$T/log")"
grep -q "slide switch (BTN_0 on GL.iNet routers)" "$T/out" && ok "other GL.iNet router: note on the slide switch" || fail "GL.iNet switch note"
! grep -q "online upgrade stays with openwrt-mango2" "$T/out" && ok "other router: no note on openwrt-mango2" || fail "openwrt-mango2 note on another router"
R=$(root example,router 25.12.6 0)
go "$R" "n
n
y
n
n
n
n
n
y
"
grep -q "^apk add luci-theme-controlroom$" "$T/log" && ok "other router: only the theme on request" || fail "other router theme only: $(grep 'apk add' "$T/log")"
grep -q "switch function starts off" "$T/out" && ok "other device: note that the switch starts off" || fail "switch note"

# memory: what is available, what the choice needs, a warning when it gets tight
R=$(root glinet,gl-mg1300 25.12.7 1); mkdir -p "$R/proc"
printf 'MemTotal:         118624 kB\nMemFree:           34048 kB\nMemAvailable:      53428 kB\n' > "$R/proc/meminfo"
INSTALLED="dnsmasq-full" go "$R" "" -y -n
grep -q "52 MB available of 115 MB" "$T/out" && ok "memory: available and total" || fail "memory: available and total"
grep -q "about 6 MB needed in addition, 52 MB available now" "$T/out" && ! grep -q "tight" "$T/out" && ok "memory: needed by everything" || fail "memory needed: $(grep Memory: "$T/out")"
INSTALLED="dnsmasq-full" go "$R" "n
n
y
n
n
n
n
n
n
"
grep -q "about 0 MB needed" "$T/out" && ok "memory: the theme alone needs none" || fail "memory, theme alone: $(grep Memory: "$T/out")"
INSTALLED="dnsmasq-full travelwrt" go "$R" "" -y -n
grep -q "about 1 MB needed" "$T/out" && ok "memory: TravelWrt installed, only the new part counts" || fail "memory, TravelWrt installed: $(grep Memory: "$T/out")"
INSTALLED="dnsmasq-full mango2-travel kmod-usb-storage" go "$R" "" -y -n
grep -q "about 0 MB needed" "$T/out" && ok "memory: also under its earlier names" || fail "memory, earlier names: $(grep Memory: "$T/out")"
sed -i 's/53428/20480/' "$R/proc/meminfo"
INSTALLED="dnsmasq-full" go "$R" "" -y -n
grep -q "This is tight" "$T/out" && ok "memory: a warning when it gets tight" || fail "memory: no warning"
sed -i 's/20480/10240/' "$R/proc/meminfo"
INSTALLED="dnsmasq-full travelwrt" go "$R" "" -y -n
grep -q "This is tight" "$T/out" && ok "memory: the warning also with TravelWrt installed" || fail "memory: no warning with TravelWrt installed"
# wrong release, no OpenWrt
R=$(root glinet,gl-mg1300 24.10.4 1)
go "$R" "" -y; [ $? != 0 ] && grep -q "built for OpenWrt 25.12" "$T/out" && ok "OpenWrt 24.10 refused" || fail "24.10 not refused"
go "$T/nothing" "" -y; [ $? != 0 ] && ok "no OpenWrt refused" || fail "no OpenWrt"

# the packages first, then dnsmasq (the downloads need it)
R=$(root glinet,gl-mg1300 25.12.6 1)
INSTALLED="dnsmasq" go "$R" "" -y
a=$(grep -n "^apk add travelwrt-mango2" "$T/log" | cut -d: -f1); b=$(grep -n "^apk del dnsmasq$" "$T/log" | cut -d: -f1)
[ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] && ok "packages before the dnsmasq swap" || fail "order packages/dnsmasq"

# apk add fails after mango2-release was removed: it comes back, the message says what changed
R=$(root glinet,gl-mg1300 25.12.6 1)
APK_FAIL=travelwrt-mango2 INSTALLED="dnsmasq mango2-release" go "$R" "" -y; rc=$?
[ $rc != 0 ] && grep -q "^apk add mango2-release$" "$T/log" && grep -q "Changed so far: feed and key added, mango2-release removed and put back" "$T/out" && ! grep -q "^apk del dnsmasq" "$T/log" \
	&& ok "apk add fails: release source back, dnsmasq untouched, the message says what changed" || fail "apk add failure ($rc): $(cat "$T/out" | tail -2)"

# the LAN tool refuses (uplink on the same range): the rest stays done, a note
R=$(root glinet,gl-mg1300 25.12.6 1)
LAN_FAIL=1 INSTALLED="dnsmasq-full" go "$R" "y
y
y
y
y
y
"
grep -q "LAN address not changed" "$T/out" && ! grep -q "Afterwards the router is on" "$T/out" && ok "LAN tool refuses: note, no wrong address hint" || fail "LAN refused: $(tail -3 "$T/out")"

# dnsmasq-full fails: dnsmasq back, stop
R=$(root glinet,gl-mg1300 25.12.6 1)
APK_FAIL=dnsmasq-full INSTALLED="dnsmasq" go "$R" "" -y; rc=$?
[ $rc != 0 ] && grep -q "^apk add dnsmasq$" "$T/log" && grep -q "Changed so far: feed and key added, packages installed" "$T/out" && ok "dnsmasq-full fails: dnsmasq back, the message says what changed" || fail "dnsmasq-full failure ($rc)"

# the package names of the script exist: ours or in configs/packages.txt
drivers=$(sed -n 's/^USB_DRIVERS="\(.*\)"$/\1/p' "$S")
for p in $(sed -n 's/.*&& add \(.*\)$/\1/p' "$S" | grep -v '^\$USB_DRIVERS$'; sed -n 's/^\tadd \(travelwrt-[a-z0-9-]*\)$/\1/p' "$S"; echo "$drivers travelwrt-mango2"); do
	[ -d "$ROOT/packages/$p" ] || grep -qx "$p\( .*\)\{0,1\}" "$ROOT/configs/packages.txt" || { fail "install.sh names $p, which is not in packages/ or configs/packages.txt"; }
done
ok "package names of the script checked"
g=$(sed -n 's/^GENERIC_ALL="\(.*\)"$/\1/p' "$S" | tr ' ' '\n' | sort)
d=$(sed -n 's/^  DEPENDS:=//p' "$ROOT/packages/travelwrt-mango2/Makefile" | tr ' ' '\n' | sed 's/^+//' | grep -vx 'mango2-tools\|gl-upgrade\|luci-app-gl-upgrade\|travelwrt\|zram-swap' | sort)
[ -n "$g" ] && [ "$g" = "$d" ] && ok "everything on other routers = travelwrt-mango2 without the Mango 2 parts" || fail "GENERIC_ALL and travelwrt-mango2 differ: $(echo $g) / $(echo $d)"
grep -q "install.sh" "$ROOT/.github/workflows/build.yml" && ok "workflow puts install.sh on the feed" || fail "install.sh not on the feed"
# packages with the names up to v25.12.7-mg1300.2: updated, new names installed, old ones removed, in this order
R=$(root glinet,gl-mg1300 25.12.7 1)
INSTALLED="dnsmasq-full mango2-travel luci-app-mango2 mango2-plus" go "$R" "" -y; rc=$?
u=$(grep -n "^apk add -u mango2-travel luci-app-mango2 mango2-plus$" "$T/log" | cut -d: -f1)
n=$(grep -n "^apk add travelwrt luci-app-travelwrt travelwrt-mango2$" "$T/log" | cut -d: -f1)
d=$(grep -n "^apk del mango2-travel luci-app-mango2 mango2-plus$" "$T/log" | cut -d: -f1)
[ $rc = 0 ] && [ -n "$u" ] && [ -n "$n" ] && [ -n "$d" ] && [ "$u" -lt "$n" ] && [ "$n" -lt "$d" ] && ok "earlier names: updated, new names installed, then removed" || fail "earlier names ($rc): $(cat "$T/log")"
APK_FAIL=luci-app-travelwrt INSTALLED="dnsmasq-full luci-app-mango2" go "$(root glinet,gl-mg1300 25.12.7 1)" "" -y; rc=$?
[ $rc != 0 ] && ! grep -q "^apk del" "$T/log" && ok "new names do not install: the old ones stay" || fail "new names do not install ($rc)"
# no root password: nothing happens
R=$(root glinet,gl-mg1300 25.12.6 1)
echo 'root::0:0:99999:7:::' > "$R/etc/shadow"
INSTALLED="dnsmasq mango2-release" go "$R" "" -y; rc=$?
[ $rc != 0 ] && grep -q "no password" "$T/out" && ok "no root password: refused" || fail "no root password: refused ($rc)"
grep -q "^apk add\|^apk del" "$T/log" && fail "no root password: apk untouched" || ok "no root password: apk untouched"

exit $FAIL
