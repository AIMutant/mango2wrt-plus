#!/bin/sh
# Pull board details and flash backups off a running GL-MG1300.
# Read-only on the device: it only cats files and mtd partitions.
#
# Usage: scripts/collect-dumps.sh [root@192.168.8.1]

set -eu

TARGET=${1:-root@192.168.8.1}
OUT=$(cd "$(dirname "$0")/.." && pwd)/dumps
SOCK=$(mktemp -u /tmp/travelwrt-ssh.XXXXXX)

mkdir -p "$OUT/mtd"

# One connection for every command, so the password is asked once
ssh -o ControlMaster=yes -o ControlPath="$SOCK" -o ControlPersist=120 -fN "$TARGET"
trap 'ssh -o ControlPath="$SOCK" -O exit "$TARGET" 2>/dev/null' EXIT

run() {
	ssh -o ControlPath="$SOCK" "$TARGET" "$1"
}

grab() {
	echo "  $2"
	run "$1" > "$OUT/$2" 2>&1 || echo "    (failed, kept output)"
}

echo "Board info"
grab 'cat /sys/firmware/fdt' fdt.dtb
grab 'cat /proc/mtd' proc-mtd.txt
grab 'cat /etc/board.json' board.json
grab 'cat /proc/cpuinfo' cpuinfo.txt
grab 'uname -a; cat /etc/openwrt_release' release.txt
grab 'dmesg' dmesg.txt
grab 'lsmod' lsmod.txt
grab 'ls -l /sys/class/leds/' leds.txt
grab 'cat /sys/kernel/debug/gpio' gpio.txt
grab 'cat /proc/bus/input/devices' input-devices.txt
grab 'iw phy' iw-phy.txt
grab 'iwinfo' iwinfo.txt
grab 'ip -d link' ip-link.txt
grab 'swconfig list; swconfig dev switch0 show' switch.txt
# Wireless config without keys
grab "uci show wireless | grep -v '\.key='" uci-wireless.txt

echo "Flash partitions (into dumps/mtd, not committed)"
run "grep -o '^mtd[0-9]*' /proc/mtd" | while read -r mtd; do
	echo "  $mtd"
	run "cat /dev/$mtd" < /dev/null > "$OUT/mtd/$mtd.bin"
done
(cd "$OUT/mtd" && shasum -a 256 ./*.bin > SHA256SUMS)

if command -v dtc > /dev/null; then
	dtc -I dtb -O dts -o "$OUT/fdt.dts" "$OUT/fdt.dtb" 2> /dev/null
	echo "Decompiled device tree: dumps/fdt.dts"
else
	echo "Install dtc (brew install dtc) to decompile dumps/fdt.dtb"
fi
