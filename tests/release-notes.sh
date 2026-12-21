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
N=$(sh scripts/release-notes.sh v1.1-mg1300.1 v25.12.6 v1.0-mg1300.1)
hasnt "$N" "pre-release for testers" "final release is not marked as candidate"
git tag v1.1-mg1300.1; git commit -q --allow-empty -m x
N=$(sh scripts/release-notes.sh v1.2-mg1300.1 v25.12.6 v1.1-mg1300.1)
has "$N" "- x" "range limited to the previous release"
hasnt "$N" "Fix: the thing" "older changes not repeated"
exit $FAIL
