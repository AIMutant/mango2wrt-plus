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

exit $FAIL
