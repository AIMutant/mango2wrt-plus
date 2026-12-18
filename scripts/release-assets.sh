#!/bin/sh
# The build information of a release (#34): build-info-<tag>.tar.gz with the openwrt-mango2 release
# it is built on, the commit, the versions of our packages, the package lists and the image manifest.
# Kernel modules are no longer part of it: they are on the package feed of openwrt-mango2.
# Usage: scripts/release-assets.sh TAG WORK OUT_DIR   (WORK: the work folder of build.sh)
set -eu
[ $# -eq 3 ] || { echo "usage: $0 TAG WORK OUT_DIR" >&2; exit 2; }
TAG=$1; WORK=$2; OUT=$3
ROOT=$(cd "$(dirname "$0")/.." && pwd)
MAX_MB=${MAX_ASSET_MB:-200}
FEED=$WORK/out/feed
ls "$FEED"/*.apk >/dev/null 2>&1 || { echo "no packages in $FEED" >&2; exit 1; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$OUT"

B=$W/build-info-$TAG; mkdir -p "$B"
base=${MANGO2_RELEASE:-$(sed -n 's/^MANGO2_RELEASE=\${MANGO2_RELEASE:-\(v[0-9.]*-mango2\.[0-9a-z.-]*\)}$/\1/p' "$ROOT/build.sh")}
{
	echo "tag:            $TAG"
	echo "built:          $(date -u +%Y-%m-%dT%H:%M:%SZ)"
	echo "repository:     $(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
	echo "openwrt-mango2: $base (SDK, ImageBuilder; kernel modules from the OpenWrt feed, same kernel)"
} > "$B/build-info.txt"
(cd "$FEED" && ls -- *.apk) > "$B/packages-built.txt"
for m in "$WORK"/out/image/*.manifest; do [ -f "$m" ] && cp "$m" "$B/image.manifest"; done
cp "$ROOT/configs/packages.txt" "$B/packages.txt"
[ -f "$ROOT/configs/packages-sniffer.txt" ] && cp "$ROOT/configs/packages-sniffer.txt" "$B/packages-sniffer.txt"
(cd "$ROOT/rootfs" && find . -type f | sort) > "$B/rootfs-files.txt"
tar -C "$W" -czf "$OUT/build-info-$TAG.tar.gz" "build-info-$TAG"

f=$OUT/build-info-$TAG.tar.gz
mb=$(( ($(wc -c < "$f") + 1048575) / 1048576 ))
echo "$(basename "$f"): ${mb} MB"
[ "$mb" -le "$MAX_MB" ] || { echo "$f is larger than $MAX_MB MB" >&2; exit 1; }
