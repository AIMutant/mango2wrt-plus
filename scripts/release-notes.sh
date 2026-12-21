#!/bin/sh
# Write the description of a release: what changed since the previous release (taken from the merged
# pull requests) and how to install it, from .github/release-notes.md. A release has no files: the
# packages are on the feed, images come with the releases of openwrt-mango2.
# Usage: scripts/release-notes.sh TAG OPENWRT_REF [PREVIOUS_TAG] > notes.md
# PREVIOUS_TAG defaults to the nearest earlier tag in the history. Needs the full git history and tags.
set -eu
[ $# -ge 2 ] || { echo "usage: $0 TAG OPENWRT_REF [PREVIOUS_TAG]" >&2; exit 2; }
TAG=$1; REF=$2; PREV=${3:-}
SERIES=$(printf '%s' "${REF#v}" | cut -d. -f1,2)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
REPO_URL=${REPO_URL:-https://github.com/AIMutant/travelwrt}
cd "$ROOT"
if [ -z "$PREV" ]; then
	PREV=$(git describe --tags --abbrev=0 --exclude "$TAG" HEAD 2>/dev/null || true)
fi

case $TAG in
	*-rc*) printf '**Release candidate** of TravelWrt, the travel-router interface for OpenWrt %s: apk packages, and the image of the GL.iNet GL-MG1300 (Mango 2) at openwrt-mango2. It is a **pre-release for testers**: what is verified on a unit and what is still open is in the [status list](%s#status) and the [open issues](%s/issues).\n\n' "$REF" "$REPO_URL" "$REPO_URL" ;;
	*) printf 'TravelWrt, the travel-router interface for OpenWrt %s: apk packages, and the image of the GL.iNet GL-MG1300 (Mango 2) at openwrt-mango2. What is verified on a unit and what is still open is in the [status list](%s#status) and the [open issues](%s/issues).\n\n' "$REF" "$REPO_URL" "$REPO_URL" ;;
esac

# temporary file: the change list
C=$(mktemp); trap 'rm -f "$C"' EXIT

if [ -n "$PREV" ]; then
	printf '## Changes since %s\n\n' "$PREV"
	# one line per merged pull request: its title and number; other commits on main by their subject
	git log --first-parent --reverse --format='%H%x09%s' "$PREV..HEAD" | while IFS="$(printf '\t')" read -r h s; do
		case $s in
			"Merge pull request #"*)
				num=${s#Merge pull request \#}; num=${num%% *}
				title=$(git log -1 --format=%b "$h" | sed -n '/./{p;q}')
				[ -n "$title" ] || title=$s
				printf -- '- %s ([#%s](%s/pull/%s))\n' "$title" "$num" "$REPO_URL" "$num" ;;
			*) printf -- '- %s\n' "$s" ;;
		esac
	done > "$C"
	if [ -s "$C" ]; then cat "$C"; else echo "- No changes to the code since $PREV."; fi
	printf '\n[Full diff](%s/compare/%s...%s)\n\n' "$REPO_URL" "$PREV" "$TAG"
fi

sed -e "s|@TAG@|$TAG|g" -e "s|@OPENWRT_REF@|$REF|g" -e "s|@SERIES@|$SERIES|g" .github/release-notes.md
