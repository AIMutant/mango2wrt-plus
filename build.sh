#!/bin/sh
# Builds mango2wrt-plus in minutes, without building OpenWrt: the packages of packages/ with the SDK
# of an openwrt-mango2 release, and the image with the ImageBuilder of the same release.
# Needs a Linux host with the prerequisites of the OpenWrt SDK (see .github/workflows/build.yml).
#
# Usage: ./build.sh
#   MANGO2_RELEASE   release of openwrt-mango2 to build on (its SDK, ImageBuilder and kernel modules)
#   OPENWRT_REF      the OpenWrt release it has to be (checked), and the one our release tags name
#   MG1300_VERSION   written to /etc/mg1300_version; a release tag also gives the package version
#   APK_KEY          file with the apk signing key of the package feed; without it the SDK makes one
#   WORK             work folder (default: ./work), OUT: the image and the feed (default: $WORK/out)
#
# Results: $OUT/image (sysupgrade image, manifest), $OUT/feed (packages and packages.adb).

set -eu

OPENWRT_REF=${OPENWRT_REF:-v25.12.6}
MANGO2_RELEASE=${MANGO2_RELEASE:-v25.12.6-mango2.1-rc3}
MANGO2_REPO=${MANGO2_REPO:-AIMutant/openwrt-mango2}
ROOT=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$ROOT/work}
OUT=${OUT:-$WORK/out}
PROFILE=glinet_gl-mg1300

case $MANGO2_RELEASE in
	"$OPENWRT_REF"-mango2.*) ;;
	*) echo "openwrt-mango2 $MANGO2_RELEASE is not OpenWrt $OPENWRT_REF" >&2; exit 1 ;;
esac

# a release tag, or for a test build (a branch name or nothing) the OpenWrt release and the commit
case ${MG1300_VERSION:-} in
	v[0-9]*-mg1300.*) VERSION=$MG1300_VERSION ;;
	*) VERSION=$OPENWRT_REF-$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo dev) ;;
esac
# the version of the packages comes from it (packages/plus.mk); every build gets the time of this
# repository's commit, so files change their date with every release (#173)
export MANGO2_PLUS_VERSION="$VERSION"
EPOCH=$(git -C "$ROOT" log -1 --format=%ct 2>/dev/null || date +%s)

# ---- SDK and ImageBuilder of the openwrt-mango2 release, checked against its sha256sums ----------
DL=$WORK/dl/$MANGO2_RELEASE
mkdir -p "$DL"
# to a temporary name first: an interrupted download never stays behind as a finished file
fetch() {
	curl -fsSL --retry 3 -o "$DL/$1.part" "https://github.com/$MANGO2_REPO/releases/download/$MANGO2_RELEASE/$1"
	mv "$DL/$1.part" "$DL/$1"
}
[ -s "$DL/sha256sums" ] || fetch sha256sums
SDK=$(sed -n 's/^[0-9a-f]\{64\} [ *]\(\.\/\)\{0,1\}\(openwrt-sdk-[^ ]*\.tar\.zst\)$/\2/p' "$DL/sha256sums")
IB=$(sed -n 's/^[0-9a-f]\{64\} [ *]\(\.\/\)\{0,1\}\(openwrt-imagebuilder-[^ ]*\.tar\.zst\)$/\2/p' "$DL/sha256sums")
[ -n "$SDK" ] && [ -n "$IB" ] || { echo "$MANGO2_RELEASE has no SDK or ImageBuilder" >&2; exit 1; }
for f in "$SDK" "$IB"; do
	[ -s "$DL/$f" ] || fetch "$f"
done
check() { (cd "$DL" && grep -E " [ *]?(\./)?($SDK|$IB)\$" sha256sums | sha256sum -c -); }
# a file that does not match (damaged, or left from a release that was replaced) is fetched once more
check || { rm -f "$DL/$SDK" "$DL/$IB" "$DL/sha256sums"; fetch sha256sums; fetch "$SDK"; fetch "$IB"; check; }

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
ARCH=$(sed -n 's/^CONFIG_TARGET_ARCH_PACKAGES="\(.*\)"$/\1/p' .config)
# the dependencies are in the packages although the SDK did not know them
APK_HOST=staging_dir/host/bin/apk
if [ -x "$APK_HOST" ]; then
	for d in travelmate mwan3 wireguard-tools; do
		"$APK_HOST" adbdump "$FEED"/mango2-travel-[0-9]*.apk 2>/dev/null | grep -qw -- "$d" \
			|| { echo "mango2-travel does not depend on $d: dependencies got lost" >&2; exit 1; }
	done
fi
# usign signs sha256sums in the workflow: from the SDK, or built from OpenWrt's base feed (after our
# packages, so that their build does not pull in that feed)
if [ ! -x staging_dir/host/bin/usign ]; then
	grep -E '^src-[a-z-]+ ([^ ]+ )*base ' feeds.conf.default >> feeds.conf \
		|| { echo "the SDK has no usign and its feeds.conf.default no base feed to build it from" >&2; exit 1; }
	./scripts/feeds update base
	./scripts/feeds install usign
	make package/usign/host/compile -j1
fi

# ---- image with the ImageBuilder ------------------------------------------------------------------
I=$WORK/ib
rm -rf "$I"; mkdir -p "$I"
tar -C "$I" --strip-components=1 -xf "$DL/$IB"
cp "$FEED"/*.apk "$I/packages/"
# the ImageBuilder carries all packages of openwrt-mango2 (kernel modules included); the rest come
# from the official feeds of the same OpenWrt release, target packages (toolchain libraries ...)
# included: openwrt-mango2 builds them no more since its kernel is OpenWrt's
R=https://downloads.openwrt.org/releases/${OPENWRT_REF#v}
for u in "$R/targets/ramips/mt7621/packages" "$R/packages/$ARCH/base" "$R/packages/$ARCH/packages" "$R/packages/$ARCH/luci" "$R/packages/$ARCH/routing"; do
	grep -qF "$u/packages.adb" "$I/repositories" 2>/dev/null || echo "$u/packages.adb" >> "$I/repositories"
done
# the keys of those feeds (configs/keys: OpenWrt's release key, from its keyring) and of our own
# packages; the ImageBuilder signs its local index with a key of its own
cp "$ROOT"/configs/keys/*.pem "$ROOT/rootfs/etc/apk/keys/mango2wrt-plus.pem" "$I/keys/"

mkdir -p "$WORK/files/etc"
echo "$VERSION" > "$WORK/files/etc/mg1300_version"

# what openwrt-mango2 puts in its image besides the device's defaults (the ImageBuilder only knows
# the defaults), configs/packages.txt (one package per line, '-name' leaves one out), the packages of
# this repository, and openwrt-mango2's release source out (mango2-plus brings ours)
LIST="luci curl ca-bundle wpad-mbedtls -wpad-basic-mbedtls mango2-tools mango2-feed gl-upgrade luci-app-gl-upgrade $(sed -e 's/[[:space:]]*#.*//' -e '/^[[:space:]]*$/d' "$ROOT/configs/packages.txt" | tr '\n' ' ')"
# kernel modules that are not in the image but must be installable (LTE modems, #34): built with
# this kernel (in the ImageBuilder), on the router from OpenWrt's kernel module feed
for m in $(sed -e 's/[[:space:]]*#.*//' -e '/^[[:space:]]*$/d' "$ROOT/configs/modules.txt"); do
	ls "$I/packages/$m"-[0-9]*.apk >/dev/null 2>&1 || { echo "kernel module $m is not in openwrt-mango2 $MANGO2_RELEASE" >&2; exit 1; }
done
cd "$I"
# file dates of the image follow this repository's commit, not the openwrt-mango2 release (#173)
echo "$EPOCH" > version.date
rm -rf "$OUT/image"
make image PROFILE="$PROFILE" FILES="$WORK/files" BIN_DIR="$OUT/image" \
	PACKAGES="$LIST mango2-plus -mango2-release"

ls "$OUT"/image/*"$PROFILE"*squashfs-sysupgrade.bin >/dev/null
grep -q '^mango2-plus ' "$OUT"/image/*.manifest || { echo "mango2-plus is not in the image" >&2; exit 1; }
! grep -q '^mango2-release ' "$OUT"/image/*.manifest || { echo "mango2-release is in the image" >&2; exit 1; }

rm -rf "$OUT/feed"; mkdir -p "$OUT/feed"
cp "$S/$FEED"/*.apk "$S/$FEED"/packages.adb "$OUT/feed/"
ls -l "$OUT/image" "$OUT/feed"
