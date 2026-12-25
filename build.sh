#!/bin/sh
# Builds the packages of TravelWrt in minutes, without building OpenWrt: with OpenWrt's SDK of the
# release in OPENWRT_REF (the packages hold only files, any SDK of the release fits). The images are
# made by openwrt-mango2 (its mango2/travelwrt.sh), from these packages on the feed.
# Needs a Linux host with the prerequisites of the OpenWrt SDK (see .github/workflows/build.yml).
#
# Usage: ./build.sh
#   OPENWRT_REF      the OpenWrt release to build with, and the one our release tags name
#   TRAVELWRT_VERSION   a release tag gives the package version; other values make a test version
#   APK_KEY          file with the apk signing key of the package feed; without it the SDK makes one
#   WORK             work folder (default: ./work), OUT: the feed (default: $WORK/out)
#
# Results: $OUT/feed (packages and packages.adb).

set -eu

OPENWRT_REF=${OPENWRT_REF:-v25.12.7}
ROOT=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$ROOT/work}
OUT=${OUT:-$WORK/out}

# a release tag, or for a test build (a branch name or nothing) the OpenWrt release and the commit
case ${TRAVELWRT_VERSION:-} in
	v[0-9]*-mg1300.*|v[0-9]*-travelwrt.*) VERSION=$TRAVELWRT_VERSION ;;
	*) VERSION=$OPENWRT_REF-$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo dev) ;;
esac
# the version of the packages comes from it (packages/plus.mk); every build gets the time of this
# repository's commit, so files change their date with every release (#173)
export MANGO2_PLUS_VERSION="$VERSION"
EPOCH=$(git -C "$ROOT" log -1 --format=%ct 2>/dev/null || date +%s)

# ---- OpenWrt's SDK of the release, checked against its sha256sums ---------------------------------
U=${OPENWRT_DL:-https://downloads.openwrt.org}/releases/${OPENWRT_REF#v}/targets/ramips/mt7621
DL=$WORK/dl/$OPENWRT_REF
mkdir -p "$DL"
# to a temporary name first: an interrupted download never stays behind as a finished file
fetch() {
	curl -fsSL --retry 3 -o "$DL/$1.part" "$U/$1"
	mv "$DL/$1.part" "$DL/$1"
}
[ -s "$DL/sha256sums" ] || fetch sha256sums
SDK=$(sed -n 's/^[0-9a-f]\{64\} [ *]\(\.\/\)\{0,1\}\(openwrt-sdk-[^ ]*\.tar\.zst\)$/\2/p' "$DL/sha256sums")
[ -n "$SDK" ] || { echo "OpenWrt $OPENWRT_REF has no SDK for ramips/mt7621" >&2; exit 1; }
[ -s "$DL/$SDK" ] || fetch "$SDK"
check() { (cd "$DL" && grep -E " [ *]?(\./)?$SDK\$" sha256sums | sha256sum -c -); }
# a file that does not match (damaged, or left from an older download) is fetched once more
check || { rm -f "$DL/$SDK" "$DL/sha256sums"; fetch sha256sums; fetch "$SDK"; check; }

# ---- packages with the SDK ------------------------------------------------------------------------
S=$WORK/sdk
rm -rf "$S"; mkdir -p "$S"
tar -C "$S" --strip-components=1 -xf "$DL/$SDK"
cd "$S"
echo "$EPOCH" > version.date
for p in $(cd "$ROOT/packages" && for d in */; do [ -f "$d/Makefile" ] && echo "${d%/}"; done); do
	echo "CONFIG_PACKAGE_$p=m"
done > "$WORK/plus.config"
# the signing key stays in the SDK only while it builds
trap 'rm -f "$S/private-key.pem"' EXIT
[ -z "${APK_KEY:-}" ] || { (umask 077; cp "$APK_KEY" private-key.pem); }
# only our feed: the packages only hold files, what they depend on (travelmate, luci-base, kernel
# modules ...) is needed on the router, not to build them. Without the other feeds the SDK does not
# build all of it first (half an hour: every kernel module, curl, luci-base); it warns that those
# packages do not exist, and still writes them as dependencies into the apk packages (checked below)
echo "src-link plus $ROOT/packages" > feeds.conf
./scripts/feeds update plus
./scripts/feeds install -a -p plus
cat "$WORK/plus.config" >> .config
# the SDK selects every kernel module and target package by default. No package of ours may depend
# on a kernel module directly: the SDK then goes through the kernel package (5 minutes each time);
# wireguard-tools brings kmod-wireguard
printf '%s\n' "# CONFIG_ALL_KMODS is not set" "# CONFIG_ALL_NONSHARED is not set" "# CONFIG_ALL is not set" >> .config
make defconfig
PKGS=$(sed -n 's/^CONFIG_PACKAGE_\(.*\)=m$/\1/p' "$WORK/plus.config")
for p in $PKGS; do
	grep -q "^CONFIG_PACKAGE_$p=[my]" .config || { echo "package $p was dropped by defconfig" >&2; exit 1; }
done
for p in $PKGS; do
	make "package/$p/compile" -j"$(nproc)" || make "package/$p/compile" -j1 V=s
done
FEED=$(find bin/packages -type d -name plus | head -n 1)
[ -n "$FEED" ] || { echo "the SDK built no packages" >&2; exit 1; }
make package/index
for p in $PKGS; do
	ls "$FEED/$p"-[0-9]*.apk >/dev/null 2>&1 || { echo "package $p was not built" >&2; exit 1; }
done
# the dependencies are in the packages although the SDK did not know them
APK_HOST=staging_dir/host/bin/apk
if [ -x "$APK_HOST" ]; then
	for d in travelmate mwan3 wireguard-tools; do
		"$APK_HOST" adbdump "$FEED"/travelwrt-[0-9]*.apk 2>/dev/null | grep -qw -- "$d" \
			|| { echo "travelwrt does not depend on $d: dependencies got lost" >&2; exit 1; }
	done
fi
rm -rf "$OUT/feed"; mkdir -p "$OUT/feed"
cp "$S/$FEED"/*.apk "$S/$FEED"/packages.adb "$OUT/feed/"
ls -l "$OUT/feed"
