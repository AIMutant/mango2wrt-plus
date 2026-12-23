#!/bin/sh
# Tests for scripts/prune-rcs.sh (old release candidates go after a final release)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

cat > "$T/gh" <<'GH'
#!/bin/sh
case "$1 $2" in
	"release list") printf '%s\n' v1.0.0-mg1300.4 v1.0.0-mg1300.4-rc1 v1.0.0-mg1300.3 v1.0.0-mg1300.3-rc2 v1.0.0-mg1300.3-rc1 \
		v1.0.0-mg1300.2 v1.0.0-mg1300.2-rc10 v1.0.0-mg1300.1-rc1 v0.9.9-mg1300.7-rc3 v0.9.9-x2wrt.1-rc1 something-else ;;
	"release delete") echo "$3" >> "$DELETED" ;;
esac
GH
chmod +x "$T/gh"
run() { PATH=$T:$PATH DELETED=$T/deleted GITHUB_REPOSITORY=a/b sh "$ROOT/scripts/prune-rcs.sh" "$@"; }
: > "$T/deleted"
out=$(run v1.0.0-mg1300.4)
[ ! -s "$T/deleted" ] && ok "without --delete nothing is removed" || fail "without --delete nothing is removed"
[ "$(echo "$out" | grep -c '^would remove')" = 4 ] && ok "lists the old candidates" || fail "lists the old candidates"
run v1.0.0-mg1300.4 --delete >/dev/null
got=$(sort "$T/deleted" | tr '\n' ' ')
[ "$got" = "v0.9.9-mg1300.7-rc3 v0.9.9-x2wrt.1-rc1 v1.0.0-mg1300.1-rc1 v1.0.0-mg1300.2-rc10 " ] \
	&& ok "removes the candidates older than the release before, keeps finals and newer candidates" || fail "removed: $got"
: > "$T/deleted"; run v1.0.0-mg1300.5-rc1 --delete >/dev/null
[ ! -s "$T/deleted" ] && ok "a release candidate removes nothing" || fail "a release candidate removes nothing"
run nonsense --delete >/dev/null 2>&1 && fail "unknown tag form is refused" || ok "unknown tag form is refused"
[ ! -s "$T/deleted" ] && ok "and nothing is removed then" || fail "and nothing is removed then"
grep -q 'prune-rcs.sh "$TAG" --delete' "$ROOT/.github/workflows/build.yml" && ok "the release workflow removes old candidates" || fail "the release workflow removes old candidates"
exit $FAIL
