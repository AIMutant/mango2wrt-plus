#!/bin/sh
# Clone mango2wrt (OpenWrt with the GL-MG1300 support), add this repository's travel-router
# additions on top and build it. Needs a Linux host (or container) with the OpenWrt build
# prerequisites.
#
# Usage: ./build.sh [make args]
#   ./build.sh -j"$(nproc)"
#   OPENWRT_DIR=/build/openwrt ./build.sh   (build tree outside the repo)
#
# MANGO2WRT_REF  commit or tag of mango2wrt to build on; OPENWRT_REF is the OpenWrt release it has
# to contain (checked), and the one the release tags of this repository name.

set -eu

OPENWRT_REF=${OPENWRT_REF:-v25.12.6}
MANGO2WRT_REF=${MANGO2WRT_REF:-ec2f57ebd555e1b8d7608f68f53115fbcc20908c}
MANGO2WRT_URL=${MANGO2WRT_URL:-https://github.com/AIMutant/mango2wrt.git}
ROOT=$(cd "$(dirname "$0")" && pwd)
TREE=${OPENWRT_DIR:-$ROOT/openwrt}

if [ ! -d "$TREE/.git" ]; then
	git clone "$MANGO2WRT_URL" "$TREE"
fi

cd "$TREE"
git remote set-url origin "$MANGO2WRT_URL"
git fetch --tags origin
# Start clean every time: the pinned commit of mango2wrt, nothing left of an earlier build
git checkout -f "$MANGO2WRT_REF"
git clean -fdq -e /feeds -e /dl -e /build_dir -e /staging_dir -e /tmp -e /.config

# the OpenWrt release of mango2wrt has to be the one this repository names
base=$(sed -n 's/^VERSION_NUMBER:=$(if $(VERSION_NUMBER),$(VERSION_NUMBER),\(.*\))$/\1/p' include/version.mk)
[ "v$base" = "$OPENWRT_REF" ] || {
	echo "mango2wrt $MANGO2WRT_REF is OpenWrt v$base, but OPENWRT_REF is $OPENWRT_REF" >&2
	exit 1
}

# Every build gets the time of this repository's commit (#173): OpenWrt release tags carry a fixed
# version.date, and with it every file of every image had the same time, so browsers kept old LuCI
# files after an update
git -C "$ROOT" log -1 --format=%ct > version.date 2>/dev/null || :

# Rootfs overlay (e.g. rootfs/usr/sbin/gl-upgrade)
if [ -d "$ROOT/rootfs" ]; then
	mkdir -p files
	cp -R "$ROOT/rootfs/." files/
fi

# Embed release version into /etc/mg1300_version
mkdir -p files/etc
if [ -n "${MG1300_VERSION:-}" ] && [ "$MG1300_VERSION" != "main" ]; then
	echo "$MG1300_VERSION" > files/etc/mg1300_version
else
	echo "${OPENWRT_REF}-$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo dev)" > files/etc/mg1300_version
fi

# The board.json backport (#32, in mango2wrt) must not get lost silently: an image without it rewrites
# /etc/board.json on flash at every boot and can lose its Wi-Fi after a power cut
grep -q 'board-base.json' package/base-files/files/bin/board_detect || {
	echo "the board.json backport is not in the mango2wrt tree" >&2
	exit 1
}

./scripts/feeds update -a
./scripts/feeds install -a

cat > .config <<-EOF
	CONFIG_TARGET_ramips=y
	CONFIG_TARGET_ramips_mt7621=y
	CONFIG_TARGET_ramips_mt7621_DEVICE_glinet_gl-mg1300=y
	CONFIG_PACKAGE_luci=y
	CONFIG_PACKAGE_ca-bundle=y
	CONFIG_PACKAGE_curl=y
	# CONFIG_PACKAGE_wpad-basic-mbedtls is not set
	CONFIG_PACKAGE_wpad-mbedtls=y
	CONFIG_PACKAGE_mango2wrt-tools=y
	CONFIG_PACKAGE_gl-upgrade=y
	CONFIG_PACKAGE_luci-app-gl-upgrade=y
	# CONFIG_PACKAGE_mango2wrt-release is not set
EOF

# Extra packages from configs/packages.txt ('-name' removes a package)
PACKAGES_FILE=${PACKAGES_FILE:-$ROOT/configs/packages.txt}
WANTED=""
if [ -f "$PACKAGES_FILE" ]; then
	while read -r pkg _; do
		case "$pkg" in
			''|'#'*) continue ;;
			-*) echo "# CONFIG_PACKAGE_${pkg#-} is not set" >> .config ;;
			*)
				echo "CONFIG_PACKAGE_$pkg=y" >> .config
				WANTED="$WANTED $pkg"
				;;
		esac
	done < "$PACKAGES_FILE"
fi

# Kernel modules that are built but not put into the image (configs/modules.txt). They end up in
# kmods-<tag>.tar.gz of the release: the modules of the official feed do not fit our kernel (#34)
MODULES_FILE=${MODULES_FILE:-$ROOT/configs/modules.txt}
MODULES=""
if [ -f "$MODULES_FILE" ]; then
	while read -r mod _; do
		case "$mod" in
			''|'#'*) continue ;;
			*)
				echo "CONFIG_PACKAGE_$mod=m" >> .config
				MODULES="$MODULES $mod"
				;;
		esac
	done < "$MODULES_FILE"
fi

# Build caches (#94): ccache and the download folder outside the build tree, so that CI can keep
# them between runs. Off unless set; they change nothing in the image (ccache only skips
# compiling what it has seen before, byte for byte).
if [ -n "${MG1300_CCACHE_DIR:-}" ] || [ -n "${MG1300_DL_DIR:-}" ]; then
	echo "CONFIG_DEVEL=y" >> .config
fi
if [ -n "${MG1300_CCACHE_DIR:-}" ]; then
	printf 'CONFIG_CCACHE=y\nCONFIG_CCACHE_DIR="%s"\n' "$MG1300_CCACHE_DIR" >> .config
fi
if [ -n "${MG1300_DL_DIR:-}" ]; then
	printf 'CONFIG_DOWNLOAD_FOLDER="%s"\n' "$MG1300_DL_DIR" >> .config
fi

make defconfig

# defconfig silently drops options it does not know, so check the packages
MISSING=""
for pkg in $WANTED; do
	grep -q "^CONFIG_PACKAGE_$pkg=y" .config || MISSING="$MISSING $pkg"
done
if [ -n "$MISSING" ]; then
	echo "Packages from $PACKAGES_FILE not available in this OpenWrt release:$MISSING" >&2
	exit 1
fi

MISSING=""
for mod in $MODULES; do
	grep -q "^CONFIG_PACKAGE_$mod=[ym]" .config || MISSING="$MISSING $mod"
done
if [ -n "$MISSING" ]; then
	echo "Modules from $MODULES_FILE not available in this OpenWrt release:$MISSING" >&2
	exit 1
fi

# the packages of mango2wrt this image needs, and its release source that must stay out: with it the
# router would also take mango2wrt's releases, a different image
for pkg in mango2wrt-tools gl-upgrade luci-app-gl-upgrade; do
	grep -q "^CONFIG_PACKAGE_$pkg=y" .config || { echo "Package $pkg of mango2wrt got lost in make defconfig" >&2; exit 1; }
done
if grep -q '^CONFIG_PACKAGE_mango2wrt-release=[ym]' .config; then
	echo "mango2wrt-release is in the image (something depends on it): it must stay out" >&2
	exit 1
fi

if ! grep -q '^CONFIG_TARGET_ramips_mt7621_DEVICE_glinet_gl-mg1300=y' .config; then
	echo "glinet_gl-mg1300 is not a known device in this mango2wrt tree" >&2
	exit 1
fi

make download "$@"
make "$@"

ls -l bin/targets/ramips/mt7621/*gl-mg1300*
