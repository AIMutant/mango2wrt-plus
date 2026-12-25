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
grep -q 'CONFLICTS:=mango2-release' "$ROOT/packages/travelwrt-mango2/Makefile" && ok "travelwrt-mango2 replaces mango2-release" || fail "travelwrt-mango2 CONFLICTS"
for p in travelwrt luci-app-travelwrt luci-theme-controlroom luci-app-travelwrt-sniffer; do
	grep -q "+$p" "$ROOT/packages/travelwrt-mango2/Makefile" && ok "travelwrt-mango2 pulls in $p" || fail "travelwrt-mango2 pulls in $p"
done

# the transition packages: each pulls in its new name, and says how to remove it safely
for m in mango2-travel=travelwrt luci-app-mango2=luci-app-travelwrt mango2-sniffer=travelwrt-sniffer luci-app-mango2-sniffer=luci-app-travelwrt-sniffer mango2-plus=travelwrt-mango2; do
	o=${m%%=*}; n=${m#*=}; f=$ROOT/packages/$o/Makefile
	grep -qE "DEPENDS:=(.* )?\+$n( |\$)" "$f" && grep -q "apk add $n && apk del $o" "$f" && grep -q "$m" "$ROOT/install.sh" && ok "transition $o -> $n" || fail "transition $o -> $n"
done
for s in travelwrt-switch travelwrt-dns travelwrt-schedule; do
	grep -q "^for s in .*\b${s#travelwrt-}\b" "$ROOT/packages/travelwrt/Makefile" && grep -q 'echo "travelwrt-$$s"' "$ROOT/packages/travelwrt/Makefile" && ok "$s: stays off over the renaming" || fail "$s: stays off over the renaming"
done

# the version of the packages comes from the release tag: the sed script of plus.mk, run here
# without make ($$ in make is $); apk orders rc before final and 25.12.7.1 after 25.12.6.3
SED=$(sed -n "s/^PKG_VERSION:=\$(shell printf '%s' '\$(TRAVELWRT_TAG)' | sed -En '\(.*\)')\$/\1/p" "$ROOT/packages/plus.mk" | sed 's/\$\$/$/g')
v() { printf '%s' "$1" | sed -En "$SED"; }
[ -n "$SED" ] && ok "version rule found in plus.mk" || fail "version rule found in plus.mk"
[ "$(v v25.12.6-mg1300.2-rc18)" = 25.12.6.2_rc18 ] && ok "version of an rc: 25.12.6.2_rc18" || fail "version of an rc ($(v v25.12.6-mg1300.2-rc18))"
[ "$(v v25.12.6-mg1300.3)" = 25.12.6.3 ] && ok "version of a release: 25.12.6.3" || fail "version of a release ($(v v25.12.6-mg1300.3))"
[ "$(v v25.12.7-mg1300.1)" = 25.12.7.1 ] && ok "next OpenWrt release: 25.12.7.1, above 25.12.6.3" || fail "next OpenWrt release ($(v v25.12.7-mg1300.1))"
[ -z "$(v main)" ] && grep -q '^  PKG_VERSION:=0$' "$ROOT/packages/plus.mk" && ok "test build: version 0" || fail "test build: version 0"
[ "$(cat "$ROOT/rootfs/etc/apk/repositories.d/mango2-plus.list")" = "https://aimutant.github.io/travelwrt/25.12/packages.adb" ] && ok "feed of the packages" || fail "feed of the packages"
grep -q "findstring _rc,\$(PKG_VERSION)" "$ROOT/packages/travelwrt-mango2/Makefile" && grep -q "s|/packages.adb|-rc/packages.adb|" "$ROOT/packages/travelwrt-mango2/Makefile" && ! grep -q "findstring _rc.*,.*,.*,.*," "$ROOT/packages/travelwrt-mango2/Makefile" \
	&& ok "release candidates use the feed of release candidates" || fail "release candidates: own feed"
o=$(echo "https://aimutant.github.io/travelwrt/25.12/packages.adb" | sed 's|/packages.adb|-rc/packages.adb|')
[ "$o" = "https://aimutant.github.io/travelwrt/25.12-rc/packages.adb" ] && ok "feed of release candidates: 25.12-rc" || fail "feed of release candidates ($o)"
grep -q 'series=$series-rc' "$ROOT/.github/workflows/build.yml" && ok "workflow puts release candidates in <series>-rc" || fail "workflow: rc feed"
grep -q 'BEGIN PUBLIC KEY' "$ROOT/rootfs/etc/apk/keys/mango2wrt-plus.pem" && ok "public key of the feed" || fail "public key of the feed"
# no direct kernel module dependency: the SDK would go through the kernel package (5 min per package)
if grep -h "DEPENDS" "$ROOT"/packages/*/Makefile | grep -q "+kmod-"; then fail "a package depends on a kernel module directly"; else ok "no package depends on a kernel module directly"; fi

exit $FAIL
