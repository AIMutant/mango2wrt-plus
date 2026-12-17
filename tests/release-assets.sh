#!/bin/sh
# Tests for scripts/release-assets.sh (kernel modules and build information for a release, #34)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/scripts/release-assets.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
check() { n=$1; shift; if "$@"; then ok "$n"; else fail "$n"; fi; }

TAG=v9.9.9-mg1300.1-rc1
TREE=$T/tree; OUT=$T/out
mkdir -p "$TREE/bin/targets/ramips/mt7621/packages" "$TREE/scripts"
for k in kmod-usb-storage kmod-fs-ext4; do echo x > "$TREE/bin/targets/ramips/mt7621/packages/$k-6.12.112-r1.apk"; done
echo idx > "$TREE/bin/targets/ramips/mt7621/packages/packages.adb"
echo PUBLIC > "$TREE/public-key.pem"; echo PRIVATE-SECRET > "$TREE/private-key.pem"
printf '#!/bin/sh\necho CONFIG_TARGET_ramips=y\n' > "$TREE/scripts/diffconfig.sh"; chmod +x "$TREE/scripts/diffconfig.sh"
# the tree is a git repository: an OpenWrt tag and a mango2wrt commit on top
git -C "$TREE" init -q && git -C "$TREE" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m base && git -C "$TREE" tag v9.9.9 \
	&& git -C "$TREE" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m "ramips: add support for GL.iNet GL-MG1300"

OPENWRT_REF=v9.9.9 sh "$S" "$TAG" "$TREE" "$OUT" >"$T/log" 2>&1; rc=$?
check "script runs" test $rc -eq 0
check "kmods archive made" test -s "$OUT/kmods-$TAG.tar.gz"
check "build-info archive made" test -s "$OUT/build-info-$TAG.tar.gz"
K=$(tar tzf "$OUT/kmods-$TAG.tar.gz")
check "kmods hold the packages" sh -c "echo '$K' | grep -q 'kmod-usb-storage' && echo '$K' | grep -q 'kmod-fs-ext4'"
check "kmods hold the index, the public key and a README" sh -c "echo '$K' | grep -q packages.adb && echo '$K' | grep -q apk-public-key.pem && echo '$K' | grep -q README.txt"
check "the private key is never included" sh -c "! tar xzOf '$OUT/kmods-$TAG.tar.gz' | grep -q PRIVATE-SECRET && ! echo '$K' | grep -q private"
B=$(tar tzf "$OUT/build-info-$TAG.tar.gz")
check "build-info holds info, config, mango2wrt commits, package list, file list" sh -c "for f in build-info.txt diffconfig.txt mango2wrt-commits.txt packages.txt rootfs-files.txt; do echo '$B' | grep -q \$f || exit 1; done"
check "build-info names the tag" sh -c "tar xzOf '$OUT/build-info-$TAG.tar.gz' build-info-$TAG/build-info.txt | grep -q '^tag: *$TAG'"
check "the commits of mango2wrt are listed" sh -c "tar xzOf '$OUT/build-info-$TAG.tar.gz' build-info-$TAG/mango2wrt-commits.txt | grep -q 'GL-MG1300' && ! tar xzOf '$OUT/build-info-$TAG.tar.gz' build-info-$TAG/mango2wrt-commits.txt | grep -q ' base$'"

# failures
OPENWRT_REF=v0.0.0 sh "$S" "$TAG" "$TREE" "$T/out4" >/dev/null 2>&1; check "unknown OpenWrt tag fails" test $? -ne 0
git -C "$TREE" tag -f v8.8.8 HEAD >/dev/null; OPENWRT_REF=v8.8.8 sh "$S" "$TAG" "$TREE" "$T/out5" >/dev/null 2>&1; check "no commits on top of the tag fails" test $? -ne 0
sh "$S" "$TAG" "$T/nothing" "$T/out2" >/dev/null 2>&1; check "missing package directory fails" test $? -ne 0
mkdir -p "$T/empty/bin/targets/ramips/mt7621/packages"
sh "$S" "$TAG" "$T/empty" "$T/out3" >/dev/null 2>&1; check "empty package directory fails" test $? -ne 0
MAX_ASSET_MB=0 sh "$S" "$TAG" "$TREE" "$T/out4" >/dev/null 2>&1; check "size limit is enforced" test $? -ne 0

# workflow and notes template
W=$ROOT/.github/workflows/build.yml
check "workflow calls the script for tag builds" sh -c "grep -q 'scripts/release-assets.sh' '$W' && grep -q 'RELEASE_TAG' '$W'"
check "workflow builds the assets before the checksums" sh -c "[ \$(grep -n 'release-assets.sh' '$W' | head -1 | cut -d: -f1) -lt \$(grep -n 'sha256sum ./\\*' '$W' | head -1 | cut -d: -f1) ]"
check "workflow writes the notes with the generator" sh -c "grep -q 'scripts/release-notes.sh' '$W' && grep -q -- '--notes-file' '$W' && grep -q 'fetch-depth: 0' '$W'"
N=$ROOT/.github/release-notes.md
check "template has the placeholders" sh -c "grep -q '@TAG@' '$N' && grep -q '@OPENWRT_REF@' '$N'"
check "notes generator describes the new files" sh -c "grep -q 'kmods-\*' '$ROOT/scripts/release-notes.sh' && grep -q 'build-info-\*' '$ROOT/scripts/release-notes.sh' && grep -q '@FILES@' '$N'"
check "template uses the new default address" sh -c "grep -q '192.168.8.1' '$N' && ! grep -q 'root@192.168.1.1' '$N'"
exit $FAIL
