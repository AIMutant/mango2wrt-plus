#!/bin/sh
# Make the two extra release files (#34):
#   kmods-<tag>.tar.gz       kernel modules and packages built with this image's own kernel
#   build-info-<tag>.tar.gz  how the build was made (mango2wrt and feed commits, the device commits on top of OpenWrt, config, package lists)
# Usage: scripts/release-assets.sh TAG OPENWRT_DIR OUT_DIR
set -eu
[ $# -eq 3 ] || { echo "usage: $0 TAG OPENWRT_DIR OUT_DIR" >&2; exit 2; }
TAG=$1; TREE=$2; OUT=$3
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PKG=$TREE/bin/targets/ramips/mt7621/packages
MAX_MB=${MAX_ASSET_MB:-200}
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$OUT"

# ---- kernel modules ---------------------------------------------------------
K=$W/kmods-$TAG; mkdir -p "$K"
[ -d "$PKG" ] || { echo "no package directory $PKG" >&2; exit 1; }
n=0
for f in "$PKG"/*.apk; do [ -e "$f" ] || continue; cp "$f" "$K/"; n=$((n + 1)); done
[ "$n" -gt 0 ] || { echo "no packages in $PKG" >&2; exit 1; }
[ -f "$PKG/packages.adb" ] && cp "$PKG/packages.adb" "$K/"
# only the PUBLIC key is ever copied
[ -f "$TREE/public-key.pem" ] && cp "$TREE/public-key.pem" "$K/apk-public-key.pem"
cat > "$K/README.txt" <<TXT
Packages of the build $TAG (kernel modules and target packages).
They were built with the kernel of this image and fit only images of this release; the modules of
the official OpenWrt feed do not fit, because the kernel hash differs.

Install one on the router (copy the files over first, e.g. with scp -O):
  apk add --allow-untrusted ./kmod-<name>-*.apk
or trust this build's key once and verify the signatures:
  cp apk-public-key.pem /etc/apk/keys/mg1300-$TAG.pem && apk add ./kmod-<name>-*.apk

Check the downloaded archive against the release's sha256sums (signed with usign) before use.
TXT
tar -C "$W" -czf "$OUT/kmods-$TAG.tar.gz" "kmods-$TAG"

# ---- build information --------------------------------------------------------
B=$W/build-info-$TAG; mkdir -p "$B"
{
	echo "tag:            $TAG"
	echo "built:          $(date -u +%Y-%m-%dT%H:%M:%SZ)"
	echo "repository:     $(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
	echo "openwrt:        $(git -C "$TREE" describe --tags --always 2>/dev/null || echo unknown)"
	echo "mango2wrt commit: $(git -C "$TREE" rev-parse HEAD 2>/dev/null || echo unknown)"
} > "$B/build-info.txt"
for d in "$TREE"/feeds/*/; do
	[ -e "$d/.git" ] || continue
	echo "feed $(basename "$d"): $(git -C "$d" rev-parse HEAD 2>/dev/null || echo unknown)" >> "$B/build-info.txt"
done
if [ -x "$TREE/scripts/diffconfig.sh" ]; then
	(cd "$TREE" && ./scripts/diffconfig.sh) > "$B/diffconfig.txt" 2>/dev/null || :
fi
# what mango2wrt adds to OpenWrt: its commits since the OpenWrt tag (the one build.sh names)
base=${OPENWRT_REF:-$(sed -n 's/^OPENWRT_REF=\${OPENWRT_REF:-\(v[0-9.]*\)}$/\1/p' "$ROOT/build.sh")}
git -C "$TREE" rev-parse -q --verify "$base^{commit}" >/dev/null || { echo "OpenWrt tag '$base' is not in the tree $TREE" >&2; exit 1; }
git -C "$TREE" log --format='%H %an: %s' "$base..HEAD" > "$B/mango2wrt-commits.txt"
[ -s "$B/mango2wrt-commits.txt" ] || { echo "no mango2wrt commits on top of $base" >&2; exit 1; }
cp "$ROOT/configs/packages.txt" "$B/packages.txt"
[ -f "$ROOT/configs/packages-sniffer.txt" ] && cp "$ROOT/configs/packages-sniffer.txt" "$B/packages-sniffer.txt"
(cd "$ROOT/rootfs" && find . -type f | sort) > "$B/rootfs-files.txt"
tar -C "$W" -czf "$OUT/build-info-$TAG.tar.gz" "build-info-$TAG"

# ---- sizes ---------------------------------------------------------------------
for f in "$OUT/kmods-$TAG.tar.gz" "$OUT/build-info-$TAG.tar.gz"; do
	mb=$(( ($(wc -c < "$f") + 1048575) / 1048576 ))
	echo "$(basename "$f"): ${mb} MB"
	[ "$mb" -le "$MAX_MB" ] || { echo "$f is larger than $MAX_MB MB" >&2; exit 1; }
done
