# Build environment for build.sh (the OpenWrt SDK and ImageBuilder of openwrt-mango2).
# Run the build inside a named volume, the macOS filesystem is not
# case-sensitive and the OpenWrt build system refuses to run on it.
#
#   docker build -t openwrt-builder docker/
#   docker run --rm -it -v openwrt-build:/build -v "$PWD":/src:ro openwrt-builder
#
# CI uses the same image as its job container; nodejs is only there for the
# JavaScript actions (checkout, upload-artifact) that run inside it.

FROM debian:trixie

RUN apt-get update && apt-get install -y --no-install-recommends \
	build-essential ca-certificates clang curl file flex bison g++ gawk gettext \
	git jq libncurses-dev libssl-dev nodejs python3 python3-dev python3-setuptools \
	python3-pyelftools rsync swig unzip wget zlib1g-dev zstd \
	&& rm -rf /var/lib/apt/lists/*

RUN useradd -m builder && mkdir /build && chown builder /build
USER builder
WORKDIR /build

# The work folder lives in the volume, on a case-sensitive filesystem; the downloaded SDK and
# ImageBuilder stay there between runs. Image and feed: /build/work/out
ENV WORK=/build/work
CMD ["sh", "/src/build.sh"]
