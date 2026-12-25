#!/bin/sh
# The internal names are travelwrt (#303). mg1300 stays where it means the hardware, in release
# tags, in the files of openwrt-mango2 and where the old names are still handled.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 1
git rev-parse --git-dir >/dev/null 2>&1 || { echo "ok   not a git tree: nothing to check"; exit 0; }
FAIL=0
# whole files that are about the old names
FILES='^(CHANGELOG\.md|dumps/|tests/|docs/|README\.md|install\.sh|packages/(mango2-|luci-app-mango2)|packages/[a-z0-9-]+/files\.list|packages/(plus\.mk|travelwrt/Makefile)|rootfs/usr/sbin/travelwrt-migrate|rootfs/usr/share/travelwrt/(renamed|renamed-command)|rootfs/etc/(uci-defaults/00-travelwrt-migrate|init\.d/travelwrt-migrate|uci-defaults/49-travelwrt-image-source)|rootfs/lib/upgrade/keep\.d/travelwrt$)'
left=$(git ls-files | grep -vE "$FILES" | while read -r f; do
	[ -f "$f" ] && [ ! -L "$f" ] || continue
	sed -E 's/[Gg][Ll]-[Mm][Gg]1300//g; s/GL[._ ]?MG1300//g; s/(GL\.iNet |the )MG1300//g; s/mg1300_version|mg1300\.pub|mg1300-(selftest|hwtest|usb-power)|openwrt-mg1300|admin\/system\/mg1300-[a-z]+|-\(?(\?:)?mg1300(\|travelwrt)?\)?//g; s/-mg1300\\*\.//g' "$f" \
		| grep -n 'mg1300\|MG1300_' | sed "s|^|$f:|"
done)
[ -z "$left" ] && echo "ok   no old name outside the exceptions" || { echo "FAIL old names:"; echo "$left" | head -30; FAIL=1; }
# every old command name still works and says the new one
for l in rootfs/usr/sbin/mg1300-*; do
	[ -L "$l" ] && [ -x "rootfs/usr/sbin/travelwrt-${l##*/mg1300-}" ] || { echo "FAIL $l leads nowhere"; FAIL=1; }
done
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp rootfs/usr/share/travelwrt/renamed-command "$T/mg1300-x"; printf '#!/bin/sh\necho "got $1"\n' > "$T/travelwrt-x"; chmod +x "$T/mg1300-x" "$T/travelwrt-x"
[ "$("$T/mg1300-x" 'a b' 2>"$T/err")" = "got a b" ] && grep -q "mg1300-x is now travelwrt-x" "$T/err" && echo "ok   old command name: a hint, then the new one" || { echo "FAIL old command name"; FAIL=1; }
exit $FAIL
