#!/bin/sh
# The apk packages of packages/: every file of rootfs/ is in exactly one package, every path of a
# files.list exists, and each package has what the SDK needs.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
command -v python3 >/dev/null 2>&1 || { echo "skip packages (python3 not installed)"; exit 0; }

out=$(cd "$ROOT" && python3 - <<'PY'
import os, glob
owner, missing = {}, []
for f in sorted(glob.glob('packages/*/files.list')):
    pk = f.split('/')[1]
    for line in open(f):
        p = line.split('#')[0].strip()
        if not p: continue
        full = 'rootfs/' + p
        if not os.path.lexists(full): missing.append(pk + ': ' + p); continue
        if os.path.isdir(full) and not os.path.islink(full):
            for r, ds, fs in os.walk(full):
                for x in fs + [d for d in ds if os.path.islink(os.path.join(r, d))]:
                    owner.setdefault(os.path.relpath(os.path.join(r, x), 'rootfs'), []).append(pk)
        else:
            owner.setdefault(p, []).append(pk)
for m in missing: print('missing ' + m)
for r, ds, fs in os.walk('rootfs'):
    for x in fs + [d for d in ds if os.path.islink(os.path.join(r, d))]:
        a = os.path.relpath(os.path.join(r, x), 'rootfs')
        o = owner.get(a, [])
        if len(o) == 0: print('nobody ' + a)
        elif len(o) > 1: print('twice ' + a + ' ' + ','.join(o))
PY
)
[ -z "$out" ] && ok "every file of rootfs in exactly one package, every listed path exists" || fail "packages: $out"

for d in "$ROOT"/packages/*/; do
	n=$(basename "$d")
	m=$d/Makefile
	{ [ -f "$m" ] && [ -f "$d/files.list" ] && grep -q "^PKG_NAME:=$n\$" "$m" && grep -q '^include \.\./plus\.mk$' "$m" \
		&& grep -q "BuildPackage,$n))" "$m" && grep -q 'PKGARCH:=all' "$m"; } && ok "package $n" || fail "package $n"
done
grep -q 'CONFLICTS:=mango2-release' "$ROOT/packages/mango2-plus/Makefile" && ok "mango2-plus replaces mango2-release" || fail "mango2-plus CONFLICTS"
for p in mango2-travel luci-app-mango2 luci-theme-controlroom luci-app-mango2-sniffer; do
	grep -q "+$p" "$ROOT/packages/mango2-plus/Makefile" && ok "mango2-plus pulls in $p" || fail "mango2-plus pulls in $p"
done

# the version of the packages comes from the release tag; apk orders rc before final
v() { make -s -f - MANGO2_PLUS_VERSION="$1" <<MK
CURDIR:=$ROOT/packages/mango2-plus
include $ROOT/packages/plus.mk
all: ; @echo \$(PKG_VERSION)
MK
}
if command -v make >/dev/null 2>&1; then
	[ "$(v v25.12.6-mg1300.2-rc18)" = 2_rc18 ] && ok "version of an rc: 2_rc18" || fail "version of an rc ($(v v25.12.6-mg1300.2-rc18))"
	[ "$(v v25.12.6-mg1300.3)" = 3 ] && ok "version of a release: 3" || fail "version of a release ($(v v25.12.6-mg1300.3))"
	[ "$(v main)" = 0 ] && ok "test build: version 0" || fail "test build: version 0 ($(v main))"
fi
[ "$(cat "$ROOT/rootfs/etc/apk/repositories.d/mango2-plus.list")" = "https://aimutant.github.io/mango2wrt-plus/25.12/packages.adb" ] && ok "feed of the packages" || fail "feed of the packages"
grep -q "findstring _rc,\$(PKG_VERSION)" "$ROOT/packages/mango2-plus/Makefile" && grep -q "s,/packages.adb,-rc/packages.adb," "$ROOT/packages/mango2-plus/Makefile" \
	&& ok "release candidates use the feed of release candidates" || fail "release candidates: own feed"
o=$(echo "https://aimutant.github.io/mango2wrt-plus/25.12/packages.adb" | sed 's,/packages.adb,-rc/packages.adb,')
[ "$o" = "https://aimutant.github.io/mango2wrt-plus/25.12-rc/packages.adb" ] && ok "feed of release candidates: 25.12-rc" || fail "feed of release candidates ($o)"
grep -q 'series=$series-rc' "$ROOT/.github/workflows/build.yml" && ok "workflow puts release candidates in <series>-rc" || fail "workflow: rc feed"
grep -q 'BEGIN PUBLIC KEY' "$ROOT/rootfs/etc/apk/keys/mango2wrt-plus.pem" && ok "public key of the feed" || fail "public key of the feed"
exit $FAIL
