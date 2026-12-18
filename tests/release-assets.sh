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
WORK=$T/work; OUT=$T/out
mkdir -p "$WORK/out/feed" "$WORK/out/image"
for p in mango2-travel-1_rc1-r1 luci-app-mango2-1_rc1-r1; do echo x > "$WORK/out/feed/$p.apk"; done
echo "mango2-plus - 1_rc1-r1" > "$WORK/out/image/openwrt-ramips-mt7621-glinet_gl-mg1300.manifest"

MANGO2_RELEASE=v9.9.9-mango2.1 sh "$S" "$TAG" "$WORK" "$OUT" >"$T/log" 2>&1; rc=$?
check "script runs" test $rc -eq 0
check "build-info archive made" test -s "$OUT/build-info-$TAG.tar.gz"
check "no kernel module archive any more (the feed of openwrt-mango2 has them)" test ! -e "$OUT/kmods-$TAG.tar.gz"
B=$(tar tzf "$OUT/build-info-$TAG.tar.gz")
check "build-info holds info, packages, manifest, package list, file list" sh -c "for f in build-info.txt packages-built.txt image.manifest packages.txt rootfs-files.txt; do echo '$B' | grep -q \$f || exit 1; done"
I=$(tar xzOf "$OUT/build-info-$TAG.tar.gz" "build-info-$TAG/build-info.txt")
check "build-info names the tag and the openwrt-mango2 release" sh -c "echo '$I' | grep -q '^tag: *$TAG' && echo '$I' | grep -q 'v9.9.9-mango2.1'"
check "build-info lists the packages built" sh -c "tar xzOf '$OUT/build-info-$TAG.tar.gz' build-info-$TAG/packages-built.txt | grep -q mango2-travel"
check "without a release, the one of build.sh" sh -c "sh '$S' '$TAG' '$WORK' '$T/o6' >/dev/null 2>&1 && tar xzOf '$T/o6/build-info-$TAG.tar.gz' build-info-$TAG/build-info.txt | grep -q 'openwrt-mango2: v[0-9.]*-mango2\.'"

# failures
sh "$S" "$TAG" "$T/nothing" "$T/out2" >/dev/null 2>&1; check "no packages fails" test $? -ne 0
MAX_ASSET_MB=0 sh "$S" "$TAG" "$WORK" "$T/out4" >/dev/null 2>&1; check "size limit is enforced" test $? -ne 0

# workflow and notes template
W=$ROOT/.github/workflows/build.yml
check "workflow calls the script for tag builds" sh -c "grep -q 'scripts/release-assets.sh' '$W' && grep -q 'RELEASE_TAG' '$W'"
check "workflow builds the assets before the checksums" sh -c "[ \$(grep -n 'release-assets.sh' '$W' | head -1 | cut -d: -f1) -lt \$(grep -n 'sha256sum ./\\*' '$W' | head -1 | cut -d: -f1) ]"
check "workflow writes the notes with the generator" sh -c "grep -q 'scripts/release-notes.sh' '$W' && grep -q -- '--notes-file' '$W' && grep -q 'fetch-depth: 0' '$W'"
N=$ROOT/.github/release-notes.md
check "template has the placeholders" sh -c "grep -q '@TAG@' '$N' && grep -q '@OPENWRT_REF@' '$N'"
check "notes generator describes the new files" sh -c "grep -q 'build-info-\*' '$ROOT/scripts/release-notes.sh' && grep -q '@FILES@' '$N'"
check "template uses the new default address" sh -c "grep -q '192.168.8.1' '$N' && ! grep -q 'root@192.168.1.1' '$N'"
exit $FAIL
