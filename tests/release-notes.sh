#!/bin/sh
# Tests for scripts/release-notes.sh (release description generated at every build)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { printf '%s' "$1" | grep -qF -- "$2" && ok "$3" || fail "$3"; }
hasnt(){ printf '%s' "$1" | grep -qF -- "$2" && fail "$3" || ok "$3"; }

R=$T/repo; mkdir -p "$R/scripts" "$R/.github"
cp "$ROOT/scripts/release-notes.sh" "$R/scripts/"; cp "$ROOT/.github/release-notes.md" "$R/.github/"
cd "$R" && git init -q . && git config user.email t@t && git config user.name t
git commit -q --allow-empty -m base; git tag v1.0-mg1300.1
git commit -q --allow-empty -m "Merge pull request #7 from x/fix" -m "Fix: the thing"
git commit -q --allow-empty -m "Direct commit on main"

N=$(sh scripts/release-notes.sh v1.1-mg1300.1-rc1 v25.12.6)
has "$N" "## Changes since v1.0-mg1300.1" "previous tag found by itself"
has "$N" "- Fix: the thing ([#7]" "merged pull request listed with its title and number"
has "$N" "- Direct commit on main" "plain commit listed by its subject"
has "$N" "compare/v1.0-mg1300.1...v1.1-mg1300.1-rc1" "link to the full diff"
has "$N" "pre-release for testers" "release candidate is marked"
has "$N" "apk update && apk upgrade" "how to update a router with TravelWrt"
has "$N" "mango2-travelwrt.bin" "the image: openwrt-mango2's"
has "$N" "OpenWrt 25.12 |" "the series of the OpenWrt release filled in"
hasnt "$N" "sysupgrade" "no image of its own"
hasnt "$N" "@" "no placeholder left"
sh scripts/release-notes.sh v1.1-mg1300.1 v25.12.6 >/dev/null 2>&1 && fail "final release without changelog section is refused" || ok "final release without changelog section is refused"
printf '# Changelog\n\n## v1.1-mg1300.1\n\n### Fixed\n\n- the thing is fixed\n' > CHANGELOG.md
sh scripts/release-notes.sh v1.1-mg1300.1 v25.12.6 >/dev/null 2>&1 && fail "final release without breaking changes is refused" || ok "final release without breaking changes is refused"
printf '\n### Breaking changes\n\n' >> CHANGELOG.md
sh scripts/release-notes.sh v1.1-mg1300.1 v25.12.6 >/dev/null 2>&1 && fail "empty breaking changes are refused" || ok "empty breaking changes are refused"
printf -- '- None known.\n\n## v1.0-mg1300.1\n\n- old entry\n' >> CHANGELOG.md
printf '# x\n\n### Features\n\n| Feature | What |\n|---|---|\n| Capture | [details](docs/14.md) |\n\nMost functions are off.\n\n## More\n' > README.md
git tag v1.1-mg1300.1-rc1 HEAD~1
N=$(sh scripts/release-notes.sh v1.1-mg1300.1 v25.12.6)
has "$N" "## Pull requests since v1.0-mg1300.1" "final: since the final release before, not the candidate"
has "$N" "- [#7](https://github.com/AIMutant/travelwrt/pull/7): Fix: the thing" "final: pull request as number and description"
has "$N" "/blob/v1.1-mg1300.1/docs/14.md" "final: features of the README with full links"
hasnt "$N" "Most functions" "final: only the feature table"
has "$N" "## Breaking changes" "final: breaking changes"
has "$N" "- None known." "final: also when none are known"
has "$N" "- the thing is fixed" "final: the changelog section"
hasnt "$N" "old entry" "final: no other section"
hasnt "$N" "pre-release for testers" "final release is not marked as candidate"
git tag v1.1-mg1300.1; git commit -q --allow-empty -m x
printf '## v1.2-mg1300.1\n\n### Breaking changes\n\n- None known.\n' > CHANGELOG.md
N=$(sh scripts/release-notes.sh v1.2-mg1300.1 v25.12.6 v1.1-mg1300.1)
has "$N" "- x" "range limited to the previous release"
hasnt "$N" "Fix: the thing" "older changes not repeated"
sh scripts/release-notes.sh --check v1.2-mg1300.1 v25.12.6 >/dev/null 2>&1 && ok "check: ready" || fail "check: ready"
sh scripts/release-notes.sh --check v1.3-mg1300.1 v25.12.6 >/dev/null 2>&1 && fail "check: missing section" || ok "check: missing section"
sh scripts/release-notes.sh --check v1.3-mg1300.1-rc1 v25.12.6 >/dev/null 2>&1 && ok "check: a candidate needs none" || fail "check: a candidate needs none"
git commit -q --allow-empty -m "Squashed change (#12)"
N=$(sh scripts/release-notes.sh v1.2-mg1300.1 v25.12.6 v1.1-mg1300.1)
has "$N" "- [#12](https://github.com/AIMutant/travelwrt/pull/12): Squashed change" "final: a squashed pull request as number and description"
exit $FAIL
