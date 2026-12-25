#!/bin/sh
# Tests for scripts/docs-to-wiki.py: pages come out with wiki-style links.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
command -v python3 >/dev/null 2>&1 || { echo "skip wiki (python3 not installed)"; exit 0; }

python3 "$ROOT/scripts/docs-to-wiki.py" "$T/w" https://github.com/example/repo >/dev/null 2>&1 && ok "converter runs" || fail "converter runs"
[ -f "$T/w/Home.md" ] && ok "Home.md" || fail "Home.md"
[ -f "$T/w/_Sidebar.md" ] && ok "_Sidebar.md" || fail "_Sidebar.md"
n=0; for f in "$ROOT"/docs/*.md; do n=$((n + 1)); done
m=0; for f in "$T"/w/*.md; do [ "${f##*/}" = _Sidebar.md ] || m=$((m + 1)); done
[ "$n" = "$m" ] && ok "every doc page is converted ($n)" || fail "page count $n vs $m"
grep -q '](03-flash#' "$T/w/05-faq.md" && ok "page links lose .md" || fail "page links lose .md"
! grep -E '\]\([0-9A-Za-z_./-]*\.md' "$T"/w/*.md >/dev/null && ok "no .md links left" || fail "no .md links left"
! grep -E '\]\(\.\./' "$T"/w/*.md >/dev/null && ok "no relative ../ links left" || fail "no relative ../ links left"
grep -q '](https://github.com/example/repo/issues/6)' "$T/w/04-test.md" && ok "issue links are absolute" || fail "issue links are absolute"
grep -q '](https://github.com/example/repo/blob/main/rootfs/etc/config/travelwrt)' "$T/w/06-tweaks.md" && ok "file links are absolute" || fail "file links are absolute"
grep -q '10-online-upgrade' "$T/w/_Sidebar.md" && ok "sidebar lists the pages" || fail "sidebar lists the pages"
exit $FAIL
