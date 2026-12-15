#!/bin/sh
# Tests for gl-upgrade when online upgrade is switched off, and for the rpcd status call.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
GL=$ROOT/rootfs/usr/sbin/gl-upgrade
RPCD=$ROOT/rootfs/usr/libexec/rpcd/gl-upgrade
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
check() { n=$1; shift; if "$@"; then ok "$n"; else fail "$n"; fi; }

export GL_UPGRADE_CONF=$T/off.conf
export GL_UPGRADE_LOCAL=$T/local.conf
echo 'ONLINE_UPGRADE="0"' > "$T/off.conf"

out=$(sh "$GL" check --json 2>/dev/null); rc=$?
check "off: check --json exits 0" test $rc -eq 0
check "off: check --json says disabled" sh -c "echo '$out' | grep -q '\"disabled\": true'"
check "off: check --json has update_available false" sh -c "echo '$out' | grep -q '\"update_available\": false'"
if command -v python3 >/dev/null 2>&1; then
	check "off: check --json is valid JSON" sh -c "echo '$out' | python3 -c 'import json,sys; json.load(sys.stdin)'"
fi

sh "$GL" check >/dev/null 2>"$T/err"; rc=$?
check "off: check exits 0" test $rc -eq 0
check "off: check explains why" grep -q "switched off" "$T/err"

sh "$GL" flash -y >/dev/null 2>&1; rc=$?
check "off: flash refuses" test $rc -eq 1
sh "$GL" download >/dev/null 2>&1; rc=$?
check "off: download refuses" test $rc -eq 1

# no network is touched when off: point the URL somewhere unreachable and still get an answer fast
echo 'ONLINE_UPGRADE="0"
RELEASES_API_URL="http://127.0.0.1:9/x"' > "$T/off.conf"
check "off: does not contact the server" sh -c "sh '$GL' check --json >/dev/null 2>&1"

# rpcd status call reports disabled without running a check
out=$(UPGRADE_BIN=/nonexistent sh "$RPCD" call status </dev/null 2>/dev/null)
check "rpcd status: disabled" sh -c "echo '$out' | grep -q '\"disabled\": true'"

# on: a dead server gives an error exit, not the disabled answer
echo 'ONLINE_UPGRADE="1"
RELEASES_API_URL="http://127.0.0.1:9/x"' > "$T/on.conf"
GL_UPGRADE_CONF=$T/on.conf sh "$GL" check --json >"$T/o" 2>/dev/null; rc=$?
check "on: dead server fails" test $rc -ne 0
check "on: no disabled answer" sh -c "! grep -q disabled '$T/o'"


# ---- signed releases (#4): fake server via a fake curl, fake usign -----------
R=$T/rel; mkdir -p "$R" "$T/bin" "$T/keys" "$T/dl"
IMG=openwrt-ramips-mt7621-glinet_gl-mg1300-squashfs-sysupgrade.bin
echo "image" > "$R/$IMG"; (cd "$R" && sha256sum "$IMG" > sha256sums)
echo "good" > "$R/sha256sums.sig"
cat > "$R/latest.json" <<J
{"tag_name":"v99.0-mg1300.1","assets":[{"name":"$IMG","browser_download_url":"https://x/$IMG"},{"name":"sha256sums","browser_download_url":"https://x/sha256sums"},{"name":"sha256sums.sig","browser_download_url":"https://x/sha256sums.sig"}]}
J
cat > "$T/bin/curl" <<'X'
#!/bin/sh
out=; for a; do case $prev in -o) out=$a ;; esac; prev=$a; url=$a; done
f=$FAKE_REL/${url##*/}; [ "${url##*/}" = latest ] && f=$FAKE_REL/latest.json
case ${url##*/} in releases\?*) f=$FAKE_REL/list.json; echo "$url" >> $FAKE_REL/urls ;; esac; [ "${url##*/}" = latest ] && echo "$url" >> $FAKE_REL/urls
[ -f "$f" ] || exit 22
if [ -n "$out" ]; then cp "$f" "$out"; else cat "$f"; fi
X
cat > "$T/bin/usign" <<'X'
#!/bin/sh
# good if the signature file says "good" and the key file says "trusted"
sig=; key=; while [ $# -gt 0 ]; do case $1 in -x) sig=$2 ;; -p) key=$2 ;; esac; shift; done
grep -q good "$sig" && grep -q trusted "$key"
X
chmod +x "$T/bin/curl" "$T/bin/usign"
cat > "$T/sig.conf" <<C
ONLINE_UPGRADE="1"
RELEASES_API_URL="https://api.example/repos/a/b"
KEY_DIR="$T/keys"
DOWNLOAD_DIR="$T/dl"
MIN_FREE_KB=0
C
dl() { FAKE_REL=$R PATH="$T/bin:$PATH" GL_UPGRADE_CONF=$T/sig.conf sh "$GL" download --force >"$T/o" 2>&1; }

dl; rc=$?
check "no key: download works" test $rc -eq 0
check "no key: warns about missing signature check" grep -q "No signing key" "$T/o"

echo trusted > "$T/keys/mg1300.pub"
dl; rc=$?
check "key + good signature: download works" test $rc -eq 0
check "key + good signature: reported" grep -q "Signature OK (key mg1300.pub)" "$T/o"

echo bad > "$R/sha256sums.sig"
dl; rc=$?
check "key + wrong signature: refused" test $rc -ne 0
check "key + wrong signature: says so" grep -q "Signature check FAILED" "$T/o"
check "key + wrong signature: checksums removed" test ! -f "$T/dl/sha256sums"

rm "$R/sha256sums.sig"
dl; rc=$?
check "key + no signature in release: refused" test $rc -ne 0
check "key + no signature in release: says so" grep -q "has no signature" "$T/o"

echo good > "$R/sha256sums.sig"; echo other > "$T/keys/mg1300.pub"
dl; rc=$?
check "signature by another key: refused" test $rc -ne 0

echo trusted > "$T/keys/mg1300.pub"; echo "corrupt" > "$R/$IMG"
dl; rc=$?
check "good signature, corrupted image: refused by checksum" test $rc -ne 0

echo "image" > "$R/$IMG"
FAKE_REL=$R PATH="$T/bin:$PATH" USIGN=/nonexistent GL_UPGRADE_CONF=$T/sig.conf sh "$GL" download --force >"$T/o" 2>&1; rc=$?
check "key installed, usign missing: refused" test $rc -ne 0

# ---- the switch: gl-upgrade enable|disable, kept in its own file ----------------------
echo 'ONLINE_UPGRADE="0"
RELEASES_API_URL="http://127.0.0.1:9/x"' > "$T/off.conf"; rm -f "$T/local.conf"
sh "$GL" check --json >"$T/o" 2>/dev/null
check "switch: off by default" grep -q '"disabled": true' "$T/o"
sh "$GL" enable >/dev/null 2>&1; rc=$?
check "switch: enable works while off" test $rc -eq 0
check "switch: enable writes the local file, not the image conf" sh -c "grep -q 'ONLINE_UPGRADE=\"1\"' '$T/local.conf' && grep -q 'ONLINE_UPGRADE=\"0\"' '$T/off.conf'"
sh "$GL" check --json >"$T/o" 2>/dev/null
check "switch: after enable the check is not the disabled answer" sh -c "! grep -q disabled '$T/o'"
out=$(UPGRADE_BIN=/nonexistent sh "$RPCD" call status </dev/null 2>/dev/null)
check "switch: rpcd status follows the local file" sh -c "! echo '$out' | grep -q disabled"
sh "$GL" disable --json >"$T/o" 2>/dev/null; rc=$?
check "switch: disable --json" sh -c "test $rc -eq 0 && grep -q '\"online_upgrade\": false' '$T/o'"
sh "$GL" check --json >"$T/o" 2>/dev/null
check "switch: disabled again" grep -q '"disabled": true' "$T/o"
sh "$GL" check >/dev/null 2>"$T/err"
check "switch: the message says it is on purpose and how to switch on" sh -c "grep -q 'on purpose' '$T/err' && grep -q 'gl-upgrade enable' '$T/err'"
out=$(echo '{"enabled": true}' | UPGRADE_BIN="$GL" sh "$RPCD" call set_enabled 2>/dev/null)
check "switch: rpcd set_enabled true" sh -c "echo '$out' | grep -q '\"online_upgrade\": true' && grep -q 'ONLINE_UPGRADE=\"1\"' '$T/local.conf'"
out=$(echo '{"enabled": false}' | UPGRADE_BIN="$GL" sh "$RPCD" call set_enabled 2>/dev/null)
check "switch: rpcd set_enabled false" sh -c "echo '$out' | grep -q '\"online_upgrade\": false' && grep -q 'ONLINE_UPGRADE=\"0\"' '$T/local.conf'"
check "switch: the local file is on the keep list" grep -qx '/etc/gl-upgrade.local' "$ROOT/rootfs/lib/upgrade/keep.d/mg1300"
check "switch: LuCI may call set_enabled" grep -q 'set_enabled' "$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-gl-upgrade.json"
rm -f "$T/local.conf"

# ---- release candidates (online upgrade found no release, only pre-releases exist) -----------
cat > "$T/bin/jsonfilter" <<'X'
#!/usr/bin/env python3
import json,sys
a=sys.argv; j=json.loads(a[a.index('-s')+1] if '-s' in a else sys.stdin.read()); e=a[a.index('-e')+1]
if e=='@[0]': print(json.dumps(j[0])); sys.exit(0)
if e.startswith('@.assets['):
    n=e.split("'")[1]
    for x in j['assets']:
        if x['name']==n: print(x['browser_download_url'])
    sys.exit(0)
v=j.get(e[2:]); print(v) if v is not None else sys.exit(1)
X
chmod +x "$T/bin/jsonfilter"
cat > "$R/list.json" <<J
[{"tag_name":"v99.0-mg1300.2-rc2","prerelease":true,"assets":[]},{"tag_name":"v99.0-mg1300.2-rc1","prerelease":true,"assets":[]}]
J
mv "$R/latest.json" "$R/latest.json.off"
chk() { : > "$R/urls"; FAKE_REL=$R PATH="$T/bin:$PATH" GL_UPGRADE_CONF=$T/sig.conf VERSION_FILE=$T/ver "$@"; }
echo v99.0-mg1300.2-rc1 > "$T/ver"
out=$(chk sh "$GL" check --json 2>/dev/null)
check "rc installed: asks the release list, not latest" sh -c "grep -q 'releases?per_page' '$R/urls' && ! grep -q '/latest' '$R/urls'"
check "rc installed: newest candidate is offered" sh -c "echo '$out' | grep -q 'v99.0-mg1300.2-rc2'"
echo v99.0-mg1300.1 > "$T/ver"
chk sh "$GL" check --json >/dev/null 2>"$T/e"; rc=$?
check "stable installed: asks latest" grep -q '/latest' "$R/urls"
check "stable installed, no stable release: error with a hint" sh -c "[ $rc -ne 0 ] && grep -q 'release candidate' '$T/e'"
chk sh "$GL" check --json --prerelease 2>/dev/null | grep -q 'v99.0-mg1300.2-rc2'; check "--prerelease offers candidates" test $? -eq 0
# a long list (#109): seven releases with long notes made it 144 KB; passed as one argument,
# over 128 KB fails with "Argument list too long" and no release was found
python3 - "$R/list.json" <<'PY'
import json, sys
notes = "A long release note line. " * 900
rel = [{"tag_name": "v99.0-mg1300.2-rc%d" % n, "prerelease": True, "body": notes, "assets": []} for n in range(9, 1, -1)]
json.dump(rel, open(sys.argv[1], "w"))
PY
echo v99.0-mg1300.2-rc1 > "$T/ver"
check "long release list is over 128 KB" test "$(wc -c < "$R/list.json")" -gt 131072
out=$(chk sh "$GL" check --json 2>/dev/null)
check "long release list: newest candidate found" sh -c "echo '$out' | grep -q 'v99.0-mg1300.2-rc9'"
check "release JSON goes to jsonfilter through stdin, never as an argument" sh -c "! grep -q 'jsonfilter -s \"\$json\"' '$GL'"
mv "$R/latest.json.off" "$R/latest.json"
# order: candidate < final of the same number, higher candidate wins
vc() { sh -c ". /dev/stdin; version_compare \"\$1\" \"\$2\"; echo \$?" _ "$1" "$2" < "$T/vc.sh"; }
sed -n '/^version_compare() {/,/^}/p' "$GL" > "$T/vc.sh"
check "version: rc1 < rc2" test "$(vc v25.12.6-mg1300.2-rc1 v25.12.6-mg1300.2-rc2)" = 2
check "version: rc2 < final .2" test "$(vc v25.12.6-mg1300.2-rc2 v25.12.6-mg1300.2)" = 2
check "version: final .2 > rc3 of .2 is newer" test "$(vc v25.12.6-mg1300.2 v25.12.6-mg1300.2-rc3)" = 1
check "version: .1 < .2-rc1" test "$(vc v25.12.6-mg1300.1 v25.12.6-mg1300.2-rc1)" = 2
check "version: equal" test "$(vc v25.12.6-mg1300.2-rc2 v25.12.6-mg1300.2-rc2)" = 0

# ---- release channel: stable only or also candidates, kept in the local file --------------------
LC=$T/chan.local; rm -f "$LC"
ch() { GL_UPGRADE_CONF=$T/sig.conf GL_UPGRADE_LOCAL=$LC VERSION_FILE=$T/ver sh "$GL" "$@" 2>/dev/null; }
echo v99.0-mg1300.2-rc1 > "$T/ver"
check "channel: default is auto" sh -c "echo '$(ch channel)' | grep -q auto"
ch channel stable >/dev/null; check "channel: stable stored" grep -q 'INCLUDE_PRERELEASE="0"' "$LC"
: > "$R/urls"; mv "$R/latest.json" "$R/latest.json.off"
GL_UPGRADE_CONF=$T/sig.conf GL_UPGRADE_LOCAL=$LC VERSION_FILE=$T/ver FAKE_REL=$R PATH="$T/bin:$PATH" sh "$GL" check --json >/dev/null 2>&1
check "channel stable: even a candidate install asks latest" sh -c "grep -q '/latest' '$R/urls' && ! grep -q 'per_page' '$R/urls'"
ch channel prerelease >/dev/null; check "channel: prerelease stored" grep -q 'INCLUDE_PRERELEASE="1"' "$LC"
: > "$R/urls"; echo v99.0-mg1300.1 > "$T/ver"
GL_UPGRADE_CONF=$T/sig.conf GL_UPGRADE_LOCAL=$LC VERSION_FILE=$T/ver FAKE_REL=$R PATH="$T/bin:$PATH" sh "$GL" check --json >/dev/null 2>&1
check "channel prerelease: a stable install also sees candidates" grep -q 'per_page' "$R/urls"
ch enable >/dev/null; check "channel: enable keeps the channel" grep -q 'INCLUDE_PRERELEASE="1"' "$LC"
ch channel auto >/dev/null; check "channel: switching keeps online upgrade on" grep -q 'ONLINE_UPGRADE="1"' "$LC"
check "channel: json answer" sh -c "echo '$(ch channel --json)' | grep -q '\"channel\": \"auto\"'"
mv "$R/latest.json.off" "$R/latest.json"
check "channel: rpcd and ACL know it" sh -c "grep -q set_channel '$ROOT/rootfs/usr/libexec/rpcd/gl-upgrade' && grep -q set_channel '$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-gl-upgrade.json' && grep -q get_channel '$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-gl-upgrade.json'"
check "channel: view has the selection" grep -q 'sel-channel' "$ROOT/rootfs/www/luci-static/resources/view/system/gl-upgrade.js"

# the status carries the time of the last check (#147)
mkdir -p "$T/cache"; sed "s|/tmp/gl-upgrade|$T/cache|g" "$RPCD" > "$T/rpcd-cache"
printf '{\n  "local_version": "v1",\n  "remote_version": "v2"\n}\n' > "$T/cache/cached_status.json"
echo 'ONLINE_UPGRADE="1"' > "$T/on.conf"
out=$(GL_UPGRADE_CONF="$T/on.conf" GL_UPGRADE_LOCAL=/nonexistent UPGRADE_BIN=/nonexistent sh "$T/rpcd-cache" call status </dev/null 2>/dev/null)
check "status: time of the last check" test "$(echo "$out" | python3 -c 'import json,sys,time; d=json.load(sys.stdin); print(d["remote_version"], abs(time.time()-d["checked_at"]) < 60)')" = "v2 True"

exit $FAIL
