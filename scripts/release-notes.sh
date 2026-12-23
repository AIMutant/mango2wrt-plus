#!/bin/sh
# Write the description of a release and how to install it (.github/release-notes.md). A release has
# no files: the packages are on the feed, images come with the releases of openwrt-mango2.
# A release candidate lists the merged pull requests since the release before. A final release says
# all there is: the features (README), the changes (its section of CHANGELOG.md), the breaking
# changes ("### Breaking changes" in that section, also when none are known) and every pull request
# since the final release before, as "#N: title". It fails without that section.
# Usage: scripts/release-notes.sh TAG OPENWRT_REF [PREVIOUS_TAG] > notes.md
#        scripts/release-notes.sh --check TAG OPENWRT_REF   (only: is the changelog ready?)
# PREVIOUS_TAG defaults to the nearest earlier tag in the history, for a final release the nearest
# earlier final one. Needs the full git history and tags.
set -eu
check=0; [ "${1:-}" != --check ] || { check=1; shift; }
[ $# -ge 2 ] || { echo "usage: $0 TAG OPENWRT_REF [PREVIOUS_TAG]" >&2; exit 2; }
TAG=$1; REF=$2; PREV=${3:-}
SERIES=$(printf '%s' "${REF#v}" | cut -d. -f1,2)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
REPO_URL=${REPO_URL:-https://github.com/AIMutant/travelwrt}
cd "$ROOT"
FINAL=1
case $TAG in *-rc[0-9]*) FINAL=0 ;; esac
END=HEAD
! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || END=$TAG
if [ -z "$PREV" ]; then
	if [ "$FINAL" = 1 ]; then
		PREV=$(git describe --tags --abbrev=0 --exclude "$TAG" --exclude '*-rc*' "$END" 2>/dev/null || true)
	else
		PREV=$(git describe --tags --abbrev=0 --exclude "$TAG" "$END" 2>/dev/null || true)
	fi
fi

case $TAG in
	*-rc*) printf '**Release candidate** of TravelWrt, the travel-router interface for OpenWrt %s: apk packages, and the image of the GL.iNet GL-MG1300 (Mango 2) at openwrt-mango2. It is a **pre-release for testers**: what is verified on a unit and what is still open is in the [status list](%s#status) and the [open issues](%s/issues).\n\n' "$REF" "$REPO_URL" "$REPO_URL" ;;
	*) printf 'TravelWrt, the travel-router interface for OpenWrt %s: apk packages, and the image of the GL.iNet GL-MG1300 (Mango 2) at openwrt-mango2. What is verified on a unit and what is still open is in the [status list](%s#status) and the [open issues](%s/issues).\n\n' "$REF" "$REPO_URL" "$REPO_URL" ;;
esac

# relative links of the changelog and the README, made to work from the release page
full() { sed "s|](docs/|]($REPO_URL/blob/$TAG/docs/|g; s|](rootfs/|]($REPO_URL/blob/$TAG/rootfs/|g; s|](\.\./\.\./|]($REPO_URL/|g"; }
# temporary files: the pull requests and this release's section of the changelog
C=$(mktemp); L=$(mktemp); trap 'rm -f "$C" "$L"' EXIT

if [ "$check" = 1 ] && [ "$FINAL" = 0 ]; then exit 0; fi
if [ "$FINAL" = 1 ]; then
	awk -v h="## $TAG" '$0 == h {f = 1; next} /^## / {f = 0} f' CHANGELOG.md > "$L"
	awk '/^### / {f = ($0 == "### Breaking changes"); next} f && NF {found = 1} END {exit !found}' "$L" || { echo "CHANGELOG.md has no \"## $TAG\" with \"### Breaking changes\" (write \"- None known.\" if there are none)" >&2; exit 1; }
	[ "$check" = 0 ] || exit 0
	# the features as the README of the release lists them, with links that work from the release page
	features=$({ git show "$END:README.md" 2>/dev/null || cat README.md; } | awk '/^### Features/ {f = 1; next} /^##/ || /^Most functions/ {f = 0} f' | full)
	[ -z "$features" ] || printf '## Features\n%s\n\n' "$features"
	printf '## Breaking changes\n'
	awk '/^### / {f = ($0 == "### Breaking changes"); next} f' "$L" | full
	printf '\n'
	changes=$(awk '/^### / {f = ($0 == "### Breaking changes"); if (!f) {sub(/^### /, "**"); $0 = $0 "**"} else next} !f' "$L" | full)
	[ -z "$(printf '%s' "$changes" | tr -d '[:space:]')" ] || printf '## Changes in this release\n%s\n\n' "$changes"
fi

if [ -n "$PREV" ]; then
	if [ "$FINAL" = 1 ]; then printf '## Pull requests since %s\n\n' "$PREV"; else printf '## Changes since %s\n\n' "$PREV"; fi
	# one line per merged pull request: its title and number; other commits on main by their subject
	git log --first-parent --reverse --format='%H%x09%s' "$PREV..$END" | while IFS="$(printf '\t')" read -r h s; do
		case $s in
			"Merge pull request #"*)
				num=${s#Merge pull request \#}; num=${num%% *}
				title=$(git log -1 --format=%b "$h" | sed -n '/./{p;q}')
				[ -n "$title" ] || title=$s
				if [ "$FINAL" = 1 ]; then
					printf -- '- [#%s](%s/pull/%s): %s\n' "$num" "$REPO_URL" "$num" "$title"
				else
					printf -- '- %s ([#%s](%s/pull/%s))\n' "$title" "$num" "$REPO_URL" "$num"
				fi ;;
			*" (#"[0-9]*")")
				# a squashed pull request: "title (#N)"
				num=${s##* \(#}; num=${num%\)}
				if [ "$FINAL" = 1 ]; then printf -- '- [#%s](%s/pull/%s): %s\n' "$num" "$REPO_URL" "$num" "${s% (#*}"
				else printf -- '- %s\n' "$s"; fi ;;
			*) printf -- '- %s\n' "$s" ;;
		esac
	done > "$C"
	if [ -s "$C" ]; then cat "$C"; else echo "- No changes to the code since $PREV."; fi
	printf '\n[Full diff](%s/compare/%s...%s)\n\n' "$REPO_URL" "$PREV" "$TAG"
fi

sed -e "s|@TAG@|$TAG|g" -e "s|@OPENWRT_REF@|$REF|g" -e "s|@SERIES@|$SERIES|g" .github/release-notes.md
