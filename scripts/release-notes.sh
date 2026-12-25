#!/bin/sh
# The description of a release, the same structure in travelwrt and openwrt-mango2: a short summary,
# Breaking changes, New, Changes, Fixes, Known issues, and links to the installation and the full
# list of changes. An entry starts with its pull request and ends with the issues it fixes. All of it comes from the section "## TAG" of CHANGELOG.md; a release
# candidate without a section of its own takes "## Unreleased".
# Usage: scripts/release-notes.sh TAG OPENWRT_REF [PREVIOUS_TAG] > notes.md
#        scripts/release-notes.sh --check TAG OPENWRT_REF   (only: is the changelog ready?)
# PREVIOUS_TAG defaults to the nearest earlier tag in the history, for a final release the nearest
# earlier final one. Needs the full git history and tags. CHANGELOG: another file to read.
set -eu
check=0; [ "${1:-}" != --check ] || { check=1; shift; }
[ $# -ge 2 ] || { echo "usage: $0 [--check] TAG OPENWRT_REF [PREVIOUS_TAG]" >&2; exit 2; }
TAG=$1; REF=$2; PREV=${3:-}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
REPO_URL=${REPO_URL:-https://github.com/AIMutant/travelwrt}
CHANGELOG=${CHANGELOG:-$ROOT/CHANGELOG.md}
DOCS=https://github.com/AIMutant/travelwrt/blob/main/docs
cd "$ROOT"
FINAL=1; case $TAG in *-rc[0-9]*) FINAL=0 ;; esac
L=$(mktemp); trap 'rm -f "$L"' EXIT
section() { awk -v h="## $1" '$0 == h {f = 1; next} /^## / {f = 0} f' "$CHANGELOG"; }
section "$TAG" > "$L"
[ "$FINAL" = 1 ] || [ -s "$L" ] || section Unreleased > "$L"

# a short summary first, then only these parts, in this order; Breaking changes always
if [ "$FINAL" = 1 ] && ! awk '
	/^### / { h = substr($0, 5); n = index("|Breaking changes|New|Changes|Fixes|Known issues|", "|" h "|"); if (!n || n <= last) bad = 1; last = n; next }
	NF { if (!h) summary += length($0); if (h == "Breaking changes") breaking = 1 }
	END { exit !(summary && summary <= 600 && breaking && !bad) }' "$L"; then
	echo "CHANGELOG.md needs \"## $TAG\" with a summary (at most 600 characters) and the parts Breaking changes, New, Changes, Fixes, Known issues in this order (Breaking changes always, \"- None.\" if there are none; leave out other empty parts)" >&2
	exit 1
fi
if ! grep -q '[^[:space:]]' "$L"; then
	echo "CHANGELOG.md says nothing about $TAG: write what changed under \"## Unreleased\"" >&2
	exit 1
fi
[ "$check" = 0 ] || exit 0

if [ -z "$PREV" ]; then
	END=HEAD
	! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || END=$TAG
	if [ "$FINAL" = 1 ]; then
		PREV=$(git describe --tags --abbrev=0 --exclude "$TAG" --exclude '*-rc*' "$END" 2>/dev/null || true)
	else
		PREV=$(git describe --tags --abbrev=0 --exclude "$TAG" "$END" 2>/dev/null || true)
	fi
fi

[ "$FINAL" = 1 ] || printf '**Release candidate for testing.** For everyday use take a final release.\n\n'
# the relative links of the changelog, made to work from the release page
sed -e '/./,$!d' -e 's/^### /## /' -e "s|](docs/|]($REPO_URL/blob/$TAG/docs/|g; s|](rootfs/|]($REPO_URL/blob/$TAG/rootfs/|g; s|](CHANGELOG|]($REPO_URL/blob/main/CHANGELOG|g; s|](\.\./\.\./|]($REPO_URL/|g" "$L"
printf '\n---\n\n**Installation:** [installation guide](%s/03-flash.md) · **Based on:** OpenWrt %s' "$DOCS" "$REF"
[ -z "$PREV" ] || printf ' · **All changes:** [%s...%s](%s/compare/%s...%s)' "$PREV" "$TAG" "$REPO_URL" "$PREV" "$TAG"
printf '\n'
