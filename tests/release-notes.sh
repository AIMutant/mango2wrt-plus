#!/bin/sh
# Tests for scripts/release-notes.sh (release description generated at every build)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { printf '%s' "$1" | grep -qF -- "$2" && ok "$3" || fail "$3"; }
hasnt(){ printf '%s' "$1" | grep -qF -- "$2" && fail "$3" || ok "$3"; }

R=$T/repo; mkdir -p "$R/scripts" "$R/.github" "$T/out"
cp "$ROOT/scripts/release-notes.sh" "$R/scripts/"; cp "$ROOT/.github/release-notes.md" "$R/.github/"
cd "$R" && git init -q . && git config user.email t@t && git config user.name t
git commit -q --allow-empty -m base; git tag v1.0-mg1300.1
git commit -q --allow-empty -m "Merge pull request #7 from x/fix" -m "Fix: the thing"
git commit -q --allow-empty -m "Direct commit on main"
for f in a-squashfs-sysupgrade.bin a-squashfs-sysupgrade-v1.1-mg1300.1-rc1.bin a.manifest sha256sums sha256sums.sig build-info-v1.1-mg1300.1-rc1.tar.gz; do : > "$T/out/$f"; done

N=$(sh scripts/release-notes.sh v1.1-mg1300.1-rc1 25.12.6 "$T/out")
has "$N" "## Changes since v1.0-mg1300.1" "previous tag found by itself"
has "$N" "- Fix: the thing ([#7]" "merged pull request listed with its title and number"
has "$N" "- Direct commit on main" "plain commit listed by its subject"
has "$N" "compare/v1.0-mg1300.1...v1.1-mg1300.1-rc1" "link to the full diff"
has "$N" "pre-release for testers" "release candidate is marked"
has "$N" "gh release download v1.1-mg1300.1-rc1" "tag filled into the how-to"
has "$N" '| `build-info-v1.1-mg1300.1-rc1.tar.gz` |' "file table lists the attached files"
has "$N" "**flash this**" "image described"
has "$N" '| `a-squashfs-sysupgrade-v1.1-mg1300.1-rc1.bin` | **flash this**' "the image with the tag is the one to flash"
has "$N" '| `a-squashfs-sysupgrade.bin` | the same image without the version in its name, for the online upgrade' "the image without the tag: for the online upgrade"
has "$N" "-p '*sysupgrade-v1.1-mg1300.1-rc1.bin'" "how-to downloads the image with the tag"
hasnt "$N" "@TAG@" "no placeholder left"; hasnt "$N" "@FILES@" "no file placeholder left"
N=$(sh scripts/release-notes.sh v1.1-mg1300.1 25.12.6 "$T/out" v1.0-mg1300.1)
hasnt "$N" "pre-release for testers" "final release is not marked as candidate"
git tag v1.1-mg1300.1; git commit -q --allow-empty -m x
N=$(sh scripts/release-notes.sh v1.2-mg1300.1 25.12.6 "$T/out" v1.1-mg1300.1)
has "$N" "- x" "range limited to the previous release"
hasnt "$N" "Fix: the thing" "older changes not repeated"
exit $FAIL
