#!/bin/sh
# Tests for scripts/release-notes.sh (release description generated at every build)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { printf '%s' "$1" | grep -qF -- "$2" && ok "$3" || fail "$3"; }
hasnt(){ printf '%s' "$1" | grep -qF -- "$2" && fail "$3" || ok "$3"; }

R=$T/repo; mkdir -p "$R/scripts"
cp "$ROOT/scripts/release-notes.sh" "$R/scripts/"
cd "$R" && git init -q . && git config user.email t@t && git config user.name t
git commit -q --allow-empty -m base; git tag v1.0-mg1300.1
git commit -q --allow-empty -m rc; git tag v1.1-mg1300.1-rc1
git commit -q --allow-empty -m final
notes() { sh scripts/release-notes.sh "$@" 2>/dev/null; }
refused() { printf '## v1.1-mg1300.1\n\n%b' "$1" > CHANGELOG.md; notes --check v1.1-mg1300.1 v25.12.6 && fail "refused: $2" || ok "refused: $2"; }

: > CHANGELOG.md; notes v1.1-mg1300.1 v25.12.6 >/dev/null && fail "refused: no section" || ok "refused: no section"
refused '### Breaking changes\n\n- None.\n' "no summary"
refused 'Text.\n\n### Fixes\n\n- a\n' "no breaking changes"
refused 'Text.\n\n### Breaking changes\n\n' "empty breaking changes"
refused 'Text.\n\n### Breaking changes\n\n- None.\n\n### Fixes\n\n- a\n\n### New\n\n- a\n' "parts in another order"
refused 'Text.\n\n### Breaking changes\n\n- None.\n\n### Notes\n\n- b\n' "another part"
refused "$(printf '%0601d' 0)\n\n### Breaking changes\n\n- None.\n" "a long summary"

cat > CHANGELOG.md <<'M'
# Changelog

## Unreleased

What comes next.

## v1.1-mg1300.1

The summary.

### Breaking changes

- None.

### New

- [#8](../../pull/8): [Capture](docs/14.md)

### Fixes

- [#9](../../pull/9): the thing (fixes [#7](../../issues/7))

## v1.0-mg1300.1

- old entry
M
notes --check v1.1-mg1300.1 v25.12.6 && ok "check: ready" || fail "check: ready"
N=$(notes v1.1-mg1300.1 v25.12.6)
[ "$(printf '%s\n' "$N" | head -1)" = "The summary." ] && ok "the summary comes first" || fail "the summary comes first"
[ "$(printf '%s\n' "$N" | grep '^## ' | tr -d '\n')" = "## Breaking changes## New## Fixes" ] && ok "the parts as headings" || fail "the parts as headings"
has "$N" "/blob/v1.1-mg1300.1/docs/14.md" "links into the docs of this release"
has "$N" "https://github.com/AIMutant/travelwrt/issues/7" "links to issues"
has "$N" "docs/03-flash.md" "installation: a link to the docs"
has "$N" "compare/v1.0-mg1300.1...v1.1-mg1300.1" "final: changes since the final release before, not the candidate"
hasnt "$N" "old entry" "no other section"
hasnt "$N" "Release candidate" "a final release is not marked as candidate"
N=$(notes v1.1-mg1300.1-rc2 v25.12.6)
has "$N" "Release candidate for testing" "a candidate is marked"
has "$N" "What comes next." "a candidate takes Unreleased"
has "$N" "compare/v1.1-mg1300.1-rc1...v1.1-mg1300.1-rc2" "a candidate: changes since the tag before"
: > CHANGELOG.md
notes --check v1.3-mg1300.1-rc1 v25.12.6 && fail "refused: a candidate without changes" || ok "refused: a candidate without changes"
printf '## Unreleased\n\n### Fixes\n\n- a\n' > CHANGELOG.md
notes --check v1.3-mg1300.1-rc1 v25.12.6 && ok "check: a candidate only needs Unreleased" || fail "check: a candidate only needs Unreleased"

# the real changelog: every final release in it has the structure
grep -oE '^## v[0-9.]+-mg1300\.[0-9]+$' "$ROOT/CHANGELOG.md" | cut -c4- | while read -r t; do
	sh "$ROOT/scripts/release-notes.sh" --check "$t" "${t%%-*}" || echo "$t"
done > "$T/bad" 2>&1
[ ! -s "$T/bad" ] && ok "CHANGELOG.md: every final release has the structure" || fail "CHANGELOG.md: $(cat "$T/bad")"
exit $FAIL
