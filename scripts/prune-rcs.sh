#!/bin/sh
# After a final release: removes the releases of old release candidates. Kept are all final
# releases and the candidates of the new release and of the final release before it (and newer
# ones); the candidates of everything older go. Releasing .4 keeps the candidates of .3 and removes those of .2, .1, ...
# The git tags stay. A release candidate as TAG removes nothing.
#
# Usage: prune-rcs.sh TAG [--delete]   (without --delete: only lists them)
# Needs gh and GITHUB_REPOSITORY (owner/name).
set -eu
[ $# -ge 1 ] || { echo "usage: $0 TAG [--delete]" >&2; exit 2; }
TAG=$1; REPO=${GITHUB_REPOSITORY:?set GITHUB_REPOSITORY to owner/name}
case $TAG in *-rc[0-9]*) echo "$TAG is a release candidate: nothing is removed"; exit 0 ;; esac
list=$(gh release list -R "$REPO" --limit 1000 --exclude-drafts --json tagName --jq '.[].tagName')
old=$(printf '%s\n' "$list" | awk -v tag="$TAG" '
	# vX.Y.Z-name.N(-rcM) as one sortable string, "" for any other tag
	function key(t, a) {
		if (t !~ /^v[0-9]+\.[0-9]+\.[0-9]+-[a-z0-9]+\.[0-9]+(-rc[0-9]+)?$/) return ""
		sub(/-rc[0-9]+$/, "", t); sub(/^v/, "", t); split(t, a, /[-.]/)
		return sprintf("k%05d%05d%05d%05d", a[1], a[2], a[3], a[5])
	}
	{ k = key($0); if (k != "") { t[++n] = $0; v[n] = k } }
	END {
		new = key(tag); if (new == "") exit 1
		for (i = 1; i <= n; i++) if (t[i] !~ /-rc[0-9]+$/ && v[i] < new && v[i] > before) before = v[i]
		for (i = 1; i <= n; i++) if (t[i] ~ /-rc[0-9]+$/ && v[i] < before) print t[i]
	}')
[ -n "$old" ] || { echo "no old release candidates"; exit 0; }
for t in $old; do
	if [ "${2:-}" = --delete ]; then
		gh release delete "$t" -R "$REPO" --yes
		echo "removed $t"
	else
		echo "would remove $t"
	fi
done
