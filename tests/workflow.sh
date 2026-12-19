#!/bin/bash
# Tests for the release logic in .github/workflows/build.yml: the "Pick" and "Publish"
# steps are cut out of the workflow and run with fake gh and git (no network).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WF=$ROOT/.github/workflows/build.yml
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

# run: | block of the step with the given name
extract() {
	python3 - "$WF" "$1" <<'PY'
import sys, re
lines = open(sys.argv[1]).read().split("\n")
out, i = [], 0
while i < len(lines) and ("- name: " + sys.argv[2]) not in lines[i]:
    i += 1
while i < len(lines) and not re.match(r"\s+run: \|", lines[i]):
    i += 1
i += 1
while i < len(lines) and (lines[i].startswith(" " * 10) or not lines[i].strip()):
    out.append(lines[i][10:]); i += 1
print("\n".join(out))
PY
}
extract "Pick the OpenWrt release" > "$T/pick.sh"
extract "Publish the release" > "$T/publish.sh"
[ -s "$T/pick.sh" ] && [ -s "$T/publish.sh" ] && ok "steps found in the workflow" || fail "steps found in the workflow"

mkdir "$T/bin" "$T/out"
cat > "$T/bin/gh" <<'SH'
#!/bin/bash
echo "gh $*" >> "$T/log"
case "$*" in
*"-X DELETE"*) ;;
*'assets[].name'*) cat "$T/assets" ;;
*'\(.id)'*) [ -s "$T/draft" ] && cat "$T/draft" ;;
*'.[].tag_name'*) cat "$T/releases" 2>/dev/null ;;
esac
exit 0
SH
cat > "$T/bin/git" <<'SH'
#!/bin/bash
[ "$1" = ls-remote ] && [ -n "$EXISTING_TAG" ] && [ "${!#}" = "refs/tags/$EXISTING_TAG" ] && exit 0
exit 2
SH
chmod +x "$T/bin/gh" "$T/bin/git"
export PATH=$T/bin:$PATH T GITHUB_REPOSITORY=o/r

pick() { # ref input -> sets rc and $T/gho
	: > "$T/gho"; rm -f "$T/releases"
	GITHUB_REF=$1 GITHUB_REF_NAME=${1##*/} RELEASE_TAG_INPUT=$2 GITHUB_OUTPUT=$T/gho \
		bash -e -o pipefail "$T/pick.sh" >/dev/null 2>"$T/err"; rc=$?
}
has() { grep -qx "$1" "$T/gho"; }

pick refs/tags/v25.12.6-mg1300.2 ""
[ $rc = 0 ] && has "openwrt_ref=v25.12.6" && has "tag=v25.12.6-mg1300.2" && ok "tag push: release tag taken from the ref" || fail "tag push"
pick refs/tags/v25.12.6-bad ""
[ $rc != 0 ] && ok "tag push: bad tag rejected" || fail "tag push: bad tag rejected"
pick refs/heads/main ""
[ $rc = 0 ] && has "tag=" && has "openwrt_ref=" && ok "plain build: no release" || fail "plain build: no release"
pick refs/heads/main "v25.12.6-mg1300.3"
[ $rc = 0 ] && has "tag=v25.12.6-mg1300.3" && has "openwrt_ref=v25.12.6" && ok "manual release on main" || fail "manual release on main"
pick refs/heads/main "v25.12.6-mg1300.3-rc1"
[ $rc = 0 ] && has "tag=v25.12.6-mg1300.3-rc1" && has "openwrt_ref=v25.12.6" && ok "manual release candidate on main" || fail "manual release candidate on main"
pick refs/heads/main "v25.12.6-mg1300.3-rc"
[ $rc != 0 ] && ok "manual release: rc without number rejected" || fail "manual release: rc without number rejected"
pick refs/heads/main "v25.12.6-mg1300.3-beta1"
[ $rc != 0 ] && ok "manual release: other suffix rejected" || fail "manual release: other suffix rejected"
pick refs/heads/feat/x "v25.12.6-mg1300.3"
[ $rc != 0 ] && ok "manual release off main rejected" || fail "manual release off main rejected"
pick refs/heads/main "v25.12.6"
[ $rc != 0 ] && ok "manual release: bad tag rejected" || fail "manual release: bad tag rejected"
pick refs/heads/main 'v25.12.6-mg1300.3"; echo pwned; "'
[ $rc != 0 ] && ok "manual release: shell metacharacters rejected" || fail "manual release: shell metacharacters rejected"
EXISTING_TAG=v25.12.6-mg1300.3 pick refs/heads/main "v25.12.6-mg1300.3"
[ $rc != 0 ] && ok "manual release: existing tag rejected" || fail "manual release: existing tag rejected"
echo v25.12.6-mg1300.3 > "$T/releases"
: > "$T/gho"; GITHUB_REF=refs/heads/main GITHUB_REF_NAME=main RELEASE_TAG_INPUT=v25.12.6-mg1300.3 GITHUB_OUTPUT=$T/gho \
	bash -e -o pipefail "$T/pick.sh" >/dev/null 2>&1 && fail "manual release: existing release rejected" || ok "manual release: existing release rejected"

publish() { # ref event prerelease
	: > "$T/log"
	GITHUB_REF=$1 GITHUB_SHA=abc123 TAG=${TAG_FOR_TEST:-v25.12.6-mg1300.3} OPENWRT_REF=v25.12.6 PRERELEASE=$2 \
		bash -e -o pipefail "$T/publish.sh" >/dev/null 2>"$T/err"; rc=$?
}
mkdir -p "$T/scripts"; printf '#!/bin/sh\necho notes for $1\n' > "$T/scripts/release-notes.sh"
printf 'a.bin\nsha256sums\n' > "$T/assets"; touch "$T/out/a.bin" "$T/out/sha256sums"; : > "$T/draft"
cd "$T" || exit 1
publish refs/heads/main true
[ $rc = 0 ] && ok "publish: complete draft is published" || fail "publish: complete draft is published"
grep -q 'release create .*--draft' "$T/log" && ok "publish: created as draft" || fail "publish: created as draft"
grep -q -- '--target abc123' "$T/log" && ok "publish: tag goes on the built commit" || fail "publish: tag goes on the built commit"
grep -q -- '--prerelease' "$T/log" && ok "publish: pre-release flag" || fail "publish: pre-release flag"
grep -q 'release edit .*--draft=false' "$T/log" && ok "publish: draft turned public" || fail "publish: draft turned public"
publish refs/heads/main false
grep -q -- '--prerelease' "$T/log" && fail "publish: no pre-release flag when off" || ok "publish: no pre-release flag when off"
TAG_FOR_TEST=v25.12.6-mg1300.3-rc1 publish refs/heads/main false
grep -q -- '--prerelease' "$T/log" && ok "publish: rc tag is always a pre-release" || fail "publish: rc tag is always a pre-release"
publish refs/tags/v25.12.6-mg1300.3 false
grep -q -- '--verify-tag' "$T/log" && ! grep -q -- '--target' "$T/log" && ok "publish: tag build verifies the tag" || fail "publish: tag build verifies the tag"

printf 'a.bin\n' > "$T/assets"
publish refs/heads/main true
[ $rc != 0 ] && ! grep -q 'release edit' "$T/log" && ok "publish: missing asset stops before publishing" || fail "publish: missing asset stops before publishing"
printf 'a.bin\nsha256sums\n' > "$T/assets"

# column 2 is the draft flag: true = left-over draft, false = published
echo "77 true" > "$T/draft"
publish refs/heads/main true
[ $rc = 0 ] && grep -q 'X DELETE.*releases/77' "$T/log" && ok "publish: left-over draft is replaced" || fail "publish: left-over draft is replaced"
echo "78 false" > "$T/draft"
publish refs/heads/main true
[ $rc != 0 ] && ok "publish: published release is not replaced" || fail "publish: published release is not replaced"
grep -q 'X DELETE' "$T/log" && fail "publish: published release not deleted" || ok "publish: published release not deleted"
grep -q 'release create' "$T/log" && fail "publish: nothing created over a published release" || ok "publish: nothing created over a published release"

grep -q 'gh release delete' "$WF" && fail "workflow no longer deletes releases with gh release delete" || ok "workflow no longer deletes releases with gh release delete"
grep -q '\${{ inputs\.' <(grep -v '^ *[A-Z_]*: \${{' "$WF" | grep -v '^ *#') && fail "inputs only reach scripts through env" || ok "inputs only reach scripts through env"
# build speed (#94): builds only on request, separate queues, caches
trig=$(awk '/^on:/{f=1; next} /^[a-z]/{f=0} f' "$WF")
if printf '%s\n' "$trig" | grep -q 'branches:'; then fail "workflow: build triggers (push to branches)"
elif printf '%s\n' "$trig" | grep -q 'tags:' && printf '%s\n' "$trig" | grep -q 'workflow_dispatch:'; then ok "workflow: no build on pushes to branches, only tags and manual runs"
else fail "workflow: build triggers"; fi
grep -q "&& 'release' || github.ref" "$WF" && ok "workflow: releases and test builds wait in separate queues" || fail "workflow: separate queues"
# no OpenWrt build: SDK and ImageBuilder of openwrt-mango2, the package feed after the release
grep -q 'make image PROFILE=' "$ROOT/build.sh" && grep -q 'openwrt-sdk-' "$ROOT/build.sh" && grep -q 'openwrt-imagebuilder-' "$ROOT/build.sh" \
	&& ok "build.sh: packages with the SDK, image with the ImageBuilder" || fail "build.sh: SDK and ImageBuilder"
grep -q 'sha256sum -c' "$ROOT/build.sh" && ok "build.sh: SDK and ImageBuilder checked against the release's sha256sums" || fail "build.sh: checksums of SDK and ImageBuilder"
[ "$(grep -n 'name: Put the packages on the feed' "$WF" | cut -d: -f1)" -gt "$(grep -n 'name: Publish the release' "$WF" | cut -d: -f1)" ] \
	&& ok "workflow: the feed is updated only after the release is published" || fail "workflow: feed after release"
grep -q 'rm -rf "$OUT/image"' "$ROOT/build.sh" && ok "build.sh: no image of an earlier build in the release" || fail "build.sh: old images"
grep -q 'echo "$EPOCH" > version.date' "$ROOT/build.sh" && [ "$(grep -c 'version.date' "$ROOT/build.sh")" -ge 2 ] && ok "build.sh: file dates of SDK and image from the commit (#173)" || fail "build.sh: version.date"
grep -q 'v\[0-9\]\*-mg1300\.\*) VERSION=' "$ROOT/build.sh" && ok "build.sh: a branch name is no version" || fail "build.sh: version of a test build"
grep -q 'git diff --cached --quiet' "$WF" && ok "workflow: a re-run with the same feed does not fail" || fail "workflow: empty feed commit"
grep -q 'work/sdk/private-key.pem' "$WF" && ok "workflow: the signing key is removed even when the build fails" || fail "workflow: key cleanup"
grep -q 'APK_PRIVATE_KEY is not set' "$WF" && ok "workflow: no release with unsigned packages" || fail "workflow: apk key"
# newer OpenWrt release (#102): scripts/upstream-check.sh with a tag list, no network
UC="$ROOT/scripts/upstream-check.sh"; TL=$(mktemp)
printf 'v24.10.8\nv25.12.5\nv25.12.6\nv25.12.7-rc1\n' > "$TL"
o=$(UPSTREAM_TAGS=$TL sh "$UC" v25.12.6); rc=$?
[ $rc = 0 ] && echo "$o" | grep -qx 'latest=v25.12.6' && echo "$o" | grep -qx 'next=' && ok "upstream: up to date, release candidates do not count" || fail "upstream: up to date ($rc: $o)"
printf 'v25.12.6\nv25.12.7\nv25.12.10\nv26.03.0-rc1\nv26.03.0\nv26.03.1\n' > "$TL"
o=$(UPSTREAM_TAGS=$TL sh "$UC" v25.12.6); rc=$?
[ $rc = 10 ] && echo "$o" | grep -qx 'latest=v25.12.10' && ok "upstream: newer release of the series, sorted by version (10 after 7)" || fail "upstream: newer release ($rc: $o)"
echo "$o" | grep -qx 'next=v26.03.1' && ok "upstream: a new series is reported apart" || fail "upstream: new series ($o)"
o=$(UPSTREAM_TAGS=$TL sh "$UC" v25.12.10); rc=$?
[ $rc = 0 ] && ok "upstream: newest of the series pinned: nothing to do" || fail "upstream: newest pinned ($rc)"
o=$(UPSTREAM_TAGS=$TL sh "$UC"); echo "$o" | grep -q "^pinned=v[0-9]" && ok "upstream: pinned version read from build.sh" || fail "upstream: pinned from build.sh ($o)"
sh "$UC" main >/dev/null 2>&1; [ $? = 2 ] && ok "upstream: a branch name is refused" || fail "upstream: branch name"
rm -f "$TL"
grep -q 'name: Check for a newer OpenWrt release' "$WF" && grep -q 'allow_older_openwrt' "$WF" && ok "workflow: release stops when OpenWrt is newer, unless allowed" || fail "workflow: upstream check step"
grep -q 'cron:' "$ROOT/.github/workflows/upstream.yml" && grep -q 'issues: write' "$ROOT/.github/workflows/upstream.yml" && ok "daily check opens an issue" || fail "daily check"
# no scheduled workflow creates a tag or starts a release by itself (#137)
for f in "$ROOT"/.github/workflows/*.yml "$ROOT"/.gitea/workflows/*.yml; do
	grep -q 'cron:' "$f" || continue
	grep -qE 'refs/tags|workflow run build|git tag|git push' "$f" && fail "scheduled ${f##*/} tags or builds a release" || ok "scheduled ${f##*/} tags and builds nothing"
done
grep -q "src-\[a-z-\]+ (\[^ \]+ )\*base" "$ROOT/build.sh" && grep -q "no base feed to build it from" "$ROOT/build.sh" && ok "usign: any form of the base feed line, a clear error without one" || fail "usign base feed"
# the image with the version in its name next to the fixed name of the online upgrade
grep -q 'for f in out/\*squashfs-sysupgrade.bin; do cp "\$f" "\${f%.bin}-\$v.bin"; done' "$WF" && ok "sysupgrade image also with the version in its name" || fail "sysupgrade image also with the version in its name"
grep -q "v=\${RELEASE_TAG:-test-" "$WF" && ok "the version: the tag, or test-<commit>" || fail "the version: the tag, or test-<commit>"

exit $FAIL
