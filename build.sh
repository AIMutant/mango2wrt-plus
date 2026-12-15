#!/bin/sh
# Clone OpenWrt, add GL-MG1300 support from this repo and build it.
# Needs a Linux host (or container) with the OpenWrt build prerequisites.
#
# Usage: ./build.sh [make args]
#   OPENWRT_REF=v25.12.6 ./build.sh -j"$(nproc)"
#   OPENWRT_DIR=/build/openwrt ./build.sh   (build tree outside the repo)

set -eu

OPENWRT_REF=${OPENWRT_REF:-v25.12.6}
OPENWRT_URL=${OPENWRT_URL:-https://git.openwrt.org/openwrt/openwrt.git}
ROOT=$(cd "$(dirname "$0")" && pwd)
TREE=${OPENWRT_DIR:-$ROOT/openwrt}

# MG1300_FLAVOR=vanilla: test build with device support, Travelmate and the theme only; no mt76
# patches, none of this repo's services, pages and defaults (flavors/vanilla)
FLAVOR=${MG1300_FLAVOR:-}
FLAVOR_DIR=$ROOT/flavors/$FLAVOR
if [ -n "$FLAVOR" ]; then
	[ -f "$FLAVOR_DIR/rootfs.txt" ] || { echo "unknown flavor: $FLAVOR" >&2; exit 1; }
	PACKAGES_FILE=$FLAVOR_DIR/packages.txt
	MODULES_FILE=/dev/null
fi

if [ ! -d "$TREE/.git" ]; then
	git clone "$OPENWRT_URL" "$TREE"
fi

cd "$TREE"
git fetch --tags origin
# Start clean every time so patches always apply to the pinned tag
git checkout -f "$OPENWRT_REF"
git clean -fdq -e /feeds -e /dl -e /build_dir -e /staging_dir -e /tmp -e /.config

for dts in "$ROOT"/files/*.dts; do
	[ -e "$dts" ] || continue
	cp "$dts" target/linux/ramips/dts/
done

# Package patches, e.g. package/kernel/mt76/patches/*.patch
if [ -z "$FLAVOR" ] && [ -d "$ROOT/package" ]; then
	cp -R "$ROOT/package/." package/
fi

# Rootfs overlay (e.g. rootfs/usr/sbin/gl-upgrade)
if [ -n "$FLAVOR" ]; then
	while read -r f; do
		case "$f" in ''|'#'*) continue ;; esac
		mkdir -p "files/$(dirname "$f")"
		cp -R "$ROOT/rootfs/$f" "files/$f"
	done < "$FLAVOR_DIR/rootfs.txt"
	cp -R "$FLAVOR_DIR/rootfs/." files/
elif [ -d "$ROOT/rootfs" ]; then
	mkdir -p files
	cp -R "$ROOT/rootfs/." files/
fi

# Embed release version into /etc/mg1300_version
mkdir -p files/etc
if [ -n "${MG1300_VERSION:-}" ] && [ "$MG1300_VERSION" != "main" ]; then
	echo "$MG1300_VERSION" | tr / - > files/etc/mg1300_version
else
	echo "${OPENWRT_REF}-$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo dev)" > files/etc/mg1300_version
fi

for patch in "$ROOT"/patches/*.patch; do
	[ -e "$patch" ] || continue
	echo "Applying $(basename "$patch")"
	git apply --index "$patch"
done

# The board.json backport (#32) must not get lost silently: an image without it rewrites
# /etc/board.json on flash at every boot and can lose its Wi-Fi after a power cut
grep -q 'board-base.json' package/base-files/files/bin/board_detect || {
	echo "the board.json backport (patches/0100, 0101) is not in the tree" >&2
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

if ! grep -q '^CONFIG_TARGET_ramips_mt7621_DEVICE_glinet_gl-mg1300=y' .config; then
	echo "glinet_gl-mg1300 is not a known device yet, add its patch first" >&2
	exit 1
fi

make download "$@"
make "$@"

ls -l bin/targets/ramips/mt7621/*gl-mg1300*
