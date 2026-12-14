#!/bin/sh
# Is there a newer OpenWrt release than the one this repository builds against? (#102)
#
#   scripts/upstream-check.sh [PINNED]
#
# PINNED: an OpenWrt tag like v25.12.6; default: the one build.sh uses. Prints
#   pinned=v25.12.6
#   latest=v25.12.7    newest final release of the same series (25.12), the pinned one if none
#   next=v26.03.0      newest final release of a later series, empty if none
# and exits 10 when "latest" is newer than "pinned" (time to update), else 0. Release
# candidates (-rc) do not count. UPSTREAM_TAGS names a file with the tag list instead of asking
# the OpenWrt repository (for the tests).

ROOT=$(cd "$(dirname "$0")/.." && pwd)
URL=${OPENWRT_URL:-https://git.openwrt.org/openwrt/openwrt.git}
pinned=${1:-$(sed -n 's/^OPENWRT_REF=\${OPENWRT_REF:-\(v[0-9.]*\)}$/\1/p' "$ROOT/build.sh")}
case $pinned in v[0-9]*.[0-9]*.[0-9]*) ;; *) echo "not an OpenWrt release tag: '$pinned'" >&2; exit 2 ;; esac

if [ -n "${UPSTREAM_TAGS:-}" ]; then
	tags=$(cat "$UPSTREAM_TAGS")
else
	tags=$(git ls-remote --tags --refs "$URL" 'v*' | sed 's#.*refs/tags/##') || { echo "cannot read the tags of $URL" >&2; exit 2; }
fi
final=$(printf '%s\n' "$tags" | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V)

series=${pinned%.*}
latest=$(printf '%s\n' "$final" | grep -F "$series." | tail -n 1)
[ -n "$latest" ] || latest=$pinned
# the newest final release whose series sorts after ours
next=$(printf '%s\n' "$final" | awk -F. -v s="$series" '{ x = $1 "." $2; if (x != s) print }' |
	{ printf '%s.0\n' "$series"; cat; } | sort -V | awk -v s="$series.0" 'f { print } $0 == s { f = 1 }' | tail -n 1)

echo "pinned=$pinned"
echo "latest=$latest"
echo "next=$next"
[ "$latest" = "$pinned" ] && exit 0
# newer only if it sorts after the pinned one
[ "$(printf '%s\n%s\n' "$pinned" "$latest" | sort -V | tail -n 1)" = "$latest" ] && exit 10
exit 0
