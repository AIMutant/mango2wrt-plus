#!/bin/sh
# Write the description of a release: what changed since the previous release (taken from the merged
# pull requests), the how-to from .github/release-notes.md and a table of the files that are attached.
# Usage: scripts/release-notes.sh TAG OPENWRT_REF OUT_DIR [PREVIOUS_TAG] > notes.md
# PREVIOUS_TAG defaults to the nearest earlier tag in the history. Needs the full git history and tags.
set -eu
[ $# -ge 3 ] || { echo "usage: $0 TAG OPENWRT_REF OUT_DIR [PREVIOUS_TAG]" >&2; exit 2; }
TAG=$1; REF=$2; OUT=$3; PREV=${4:-}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
REPO_URL=${REPO_URL:-https://github.com/AIMutant/mg1300_vanilla-openwrt}
cd "$ROOT"
if [ -z "$PREV" ]; then
	PREV=$(git describe --tags --abbrev=0 --exclude "$TAG" HEAD 2>/dev/null || true)
fi

case $TAG in
	*-rc*) printf '**Release candidate** of an unofficial community build of OpenWrt %s for the GL.iNet GL-MG1300 (Mango 2). It is a **pre-release for testers**: what is verified on a unit and what is still open is in the [status list](%s#status) and the [open issues](%s/issues).\n\n' "$REF" "$REPO_URL" "$REPO_URL" ;;
	*) printf 'Unofficial community build of OpenWrt %s for the GL.iNet GL-MG1300 (Mango 2). What is verified on a unit and what is still open is in the [status list](%s#status) and the [open issues](%s/issues).\n\n' "$REF" "$REPO_URL" "$REPO_URL" ;;
esac

if [ -n "$PREV" ]; then
	printf '## Changes since %s\n\n' "$PREV"
	n=0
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
	done > "${TMPDIR:-/tmp}/rn-changes.$$"
	if [ -s "${TMPDIR:-/tmp}/rn-changes.$$" ]; then cat "${TMPDIR:-/tmp}/rn-changes.$$"; else echo "- No changes to the code since $PREV."; fi
	rm -f "${TMPDIR:-/tmp}/rn-changes.$$"
	printf '\n[Full diff](%s/compare/%s...%s)\n\n' "$REPO_URL" "$PREV" "$TAG"
fi

# files of this release, described by their name
F=$(mktemp); trap 'rm -f "$F" "$F.t"' EXIT
printf '| File | Use |\n|---|---|\n' > "$F"
for f in $(ls "$OUT" 2>/dev/null | sort); do
	case $f in
		*squashfs-sysupgrade.bin) d='**flash this** (first flash and updates)' ;;
		*initramfs-kernel.bin) d='kernel that runs from RAM, for developers' ;;
		*.manifest) d='list of the packages in the image' ;;
		sha256sums) d='checksums of every file here' ;;
		sha256sums.sig) d='signature of the checksums (usign)' ;;
		kmods-*) d="kernel modules and packages of this build, for drivers that are not in the image. They only fit this image's own kernel; the official feed's modules do not. Install: see the README.txt inside" ;;
		build-info-*) d='how this build was made: OpenWrt commit and feeds, configuration, patches with checksums, package lists' ;;
		*) d='' ;;
	esac
	printf '| `%s` | %s |\n' "$f" "$d" >> "$F"
done

sed -e "s|@TAG@|$TAG|g" -e "s|@OPENWRT_REF@|$REF|g" .github/release-notes.md |
	sed '/^Unofficial community build of OpenWrt/,/^$/d' > "$F.t"
sed -e "/@FILES@/{r $F" -e 'd}' "$F.t"
