#!/bin/sh
# Saving in a real OpenWrt (#294, #295): the official x86 root filesystem of the release with its own
# rpcd, uhttpd and LuCI in a container, TravelWrt's pages on top, driven by headless Chromium.
# Takes about 2.5 minutes (one scenario waits for LuCI's rollback). Needs docker, node 20+, chromium
# or CHROMIUM=google-chrome, curl.
#   tests/browser/run.sh [wifi|more|address|cache|guest|bar|forms ...]      pictures and logs in OUT
VERSION=${VERSION:-25.12.7}
SHA256=${SHA256:-abfb7f4c6d9bd0be7da610ae4eff3918a64c8c4373e9128d653adc27535e8651}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:-$(mktemp -d)}
IMAGE=travelwrt-test:$VERSION
ID=tw-test-$$
[ $# -gt 0 ] || set -- wifi more address cache guest bar forms
trap 'for s in wifi more address cache guest bar forms; do docker rm -f "$ID-$s"; done >/dev/null 2>&1' EXIT
trap 'exit 1' HUP INT TERM

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
	curl -fsSL -o "$OUT/rootfs.tar.gz" "https://downloads.openwrt.org/releases/$VERSION/targets/x86/64/openwrt-$VERSION-x86-64-rootfs.tar.gz" || exit 1
	echo "$SHA256  $OUT/rootfs.tar.gz" | sha256sum -c - || exit 1
	docker import "$OUT/rootfs.tar.gz" "$IMAGE" >/dev/null || exit 1
fi
cat "$ROOT"/packages/travelwrt/files.list "$ROOT"/packages/luci-app-travelwrt/files.list "$ROOT"/packages/luci-theme-controlroom/files.list | sort -u > "$OUT/files"

# as after a flash: no admin password, the first Wi-Fi, 5 GHz untouched. No radio in a container: the
# settings are checked, not the Wi-Fi itself
scenario() { # name port
	name=$ID-$1
	docker run -d --name "$name" --cap-add NET_ADMIN "$IMAGE" /sbin/init >/dev/null || return 1
	ip=$(docker inspect -f '{{.NetworkSettings.Networks.bridge.IPAddress}}' "$name")
	docker exec "$name" sh -c 'i=0; until [ -S /var/run/ubus/ubus.sock ] || [ $i -ge 40 ]; do sleep 1; i=$((i + 1)); done; ubus -t 40 wait_for uci network.interface.lan luci' || return 1
	tar cf - -C "$ROOT/rootfs" -T "$OUT/files" | docker exec -i "$name" tar xf - -C / || return 1
	docker exec -i "$name" sh <<E >/dev/null 2>&1
rm -f /etc/uci-defaults/*
uci delete network.lan.ipaddr; uci set network.lan.ipaddr=$ip; uci set network.lan.netmask=255.255.0.0
uci set network.wan=interface; uci set network.wan.device=eth9; uci set network.wan.proto=dhcp; uci commit network
cat > /etc/config/wireless <<F
config wifi-device radio_2g
	option type mac80211
	option band 2g
	option channel 1
	option disabled 0
config wifi-iface default_radio_2g
	option device radio_2g
	option network lan
	option mode ap
	option ssid TravelWrt-A1B2
	option encryption psk2
	option key TravelWrt
	option disabled 0
	option travelwrt_first 1
config wifi-device radio_5g
	option type mac80211
	option band 5g
	option channel 36
config wifi-iface default_radio_5g
	option device radio_5g
	option network lan
	option mode ap
	option ssid OpenWrt
	option encryption none
	option disabled 1
F
uci set luci.main.mediaurlbase=/luci-static/controlroom; uci commit luci
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache; /etc/init.d/rpcd restart; /etc/init.d/network restart
# as on the router: what follows after an apply
/etc/init.d/travelwrt-apply enable; /etc/init.d/travelwrt-apply start
E
	sid=; i=0
	while [ -z "$sid" ] && [ $i -lt 30 ]; do
		sleep 1; i=$((i + 1))
		sid=$(curl -s -m 10 -o /dev/null -c - -d "luci_username=root&luci_password=" "http://$ip/cgi-bin/luci/" | awk '/sysauth/ { print $7 }')
	done
	docker exec "$name" ubus -t 30 wait_for travelwrt-setup travelwrt-tools || return 1
	[ -n "$sid" ] || { echo "FAIL no login at LuCI"; return 1; }
	NAME=$name IP=$ip SID=$sid DPORT=$2 OUT=$OUT/$1 timeout 200 node --experimental-websocket "$HERE/driver.js" "$HERE/$1.js"
}
port=19410
for s in "$@"; do
	port=$((port + 1))
	( scenario "$s" $port > "$OUT/$s.log" 2>&1; echo $? > "$OUT/$s.rc" ) &
done
wait
rc=0
for s in "$@"; do
	echo "== $s"; cat "$OUT/$s.log"
	[ "$(cat "$OUT/$s.rc")" = 0 ] || rc=1
done
echo "pictures: $OUT"
exit $rc
