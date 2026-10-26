# OpenWrt build environment for build.sh.
# Run the build inside a named volume, the macOS filesystem is not
# case-sensitive and the OpenWrt build system refuses to run on it.
#
#   docker build -t openwrt-builder docker/
#   docker run --rm -it -v openwrt-build:/build -v "$PWD":/src:ro openwrt-builder

FROM debian:bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
	build-essential ca-certificates clang file flex bison g++ gawk gettext \
	git libncurses-dev libssl-dev python3 python3-dev python3-setuptools \
	python3-pyelftools rsync swig unzip wget zlib1g-dev zstd \
	&& rm -rf /var/lib/apt/lists/*

RUN useradd -m builder && mkdir /build && chown builder /build
USER builder
WORKDIR /build

# Copy the overlay into the volume so the build tree lives on a
# case-sensitive filesystem, then build
CMD ["sh", "-c", "rsync -a --delete --exclude /openwrt /src/ /build/overlay/ && mkdir -p /build/openwrt && ln -sfn /build/openwrt /build/overlay/openwrt && /build/overlay/build.sh -j$(nproc)"]
