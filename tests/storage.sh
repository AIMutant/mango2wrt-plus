#!/bin/sh
# Tests for mg1300-storage (#299), with stand-ins for the drive, mount, ksmbd and uci.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
has()  { case $1 in *"$2"*) ok "$3" ;; *) fail "$3 ('$2' not in '$1')" ;; esac; }
hasnt(){ case $1 in *"$2"*) fail "$3" ;; *) ok "$3" ;; esac; }
mkdir -p "$T/bin" "$T/dev" "$T/sys/devices/usb1/1-1/host/block/sda/sda1" "$T/block"
cp "$ROOT/tests/fixtures/uci-fake" "$T/bin/uci"
ln -s "$T/sys/devices/usb1/1-1/host/block/sda" "$T/block/sda"
echo 2048000 > "$T/block/sda/sda1/size"; echo 480 > "$T/sys/devices/usb1/1-1/speed"; : > "$T/dev/sda1"
printf '#!/bin/sh\necho "$1: UUID=\\"x\\" LABEL=\\"Fotos\\" TYPE=\\"$(cat "%s/fs")\\""\n' "$T" > "$T/bin/block"; echo exfat > "$T/fs"
printf '#!/bin/sh\necho "mount $*" >> "%s/log"; while [ $# -gt 2 ]; do shift; done; echo "$1 $2 exfat rw 0 0" >> "%s/mounts"\n' "$T" "$T" > "$T/bin/mount"
printf '#!/bin/sh\necho "umount $*" >> "%s/log"; [ ! -e "%s/busy" ] || exit 1; : > "%s/mounts"\n' "$T" "$T" "$T" > "$T/bin/umount"
for c in initd ksmbd adduser logger sync lock; do printf '#!/bin/sh\necho "%s $*" >> "%s/log"\n' "$c" "$T" > "$T/bin/$c"; done
printf '#!/bin/sh\necho "H"; echo "x 1000 100 900 10%% /m"\n' > "$T/bin/df"
chmod +x "$T/bin/"*; : > "$T/mounts"; : > "$T/log"; : > "$T/db"
export PATH="$T/bin:$PATH" UCI_DB=$T/db UCI_LOG=$T/log MG1300_LIB=$ROOT/rootfs/usr/share/mg1300/lib.sh MG1300_SYSBLOCK=$T/block MG1300_MOUNTS=$T/mounts MG1300_DEV=$T/dev \
	MG1300_STORAGE_DIR=$T/mnt MG1300_STORAGE_STATE=$T/state MG1300_STORAGE_LOCK=$T/lk MG1300_STORAGE_PW=$T/pw MG1300_STORAGE_INITD=$T/bin/initd MG1300_KSMBD_INITD=$T/bin/ksmbd MG1300_KSMBD_ADDUSER=$T/bin/adduser
uci set network.lan=interface; uci set network.lan.ipaddr=192.168.8.1/24
S() { sh "$ROOT/rootfs/usr/sbin/mg1300-storage" "$@"; }

st=$(S status); echo "$st" | python3 -c 'import json,sys; json.load(sys.stdin)' && ok "status is JSON" || fail "status: $st"
has "$st" '"dev":"sda1","fs":"exfat","label":"Fotos","size":1024000' "the USB drive is listed"
has "$st" '"speed":480' "with its speed"
has "$st" '"ip":"192.168.8.1"' "and the router's address"
has "$(S smb 1)" 'Set a password first' "nothing is shared without a password"
has "$(echo short | S password)" '8 to 63' "a short password is refused"
has "$(echo 'pass@word:1' | S password)" '"error"' "characters that would break the login are refused"
has "$(echo 'holiday-2026' | S password)" '"ok":true' "password set"
[ "$(stat -c %a "$T/pw")" = 600 ] && ok "only root can read it" || fail "password file mode"
hasnt "$(S status)" holiday "the status does not show it"

has "$(S smb 1)" '"ok":true' "network share on"
has "$(cat "$T/log")" "mount -t exfat -o nosuid,nodev,noexec,noatime /dev/sda1 $T/mnt" "the drive is mounted, nothing on it runs"
has "$(uci show ksmbd)" "ksmbd.travelwrt.path='$T/mnt'" "only the drive is shared"
has "$(uci show ksmbd)" "ksmbd.travelwrt.guest_ok='no'" "not without the password"
has "$(S status)" '"mounted":"sda1","user":"travel","password":true,"smb":true,"upload":false' "and the status says so"
has "$(S upload 1)" '"ok":true' "upload on"; has "$(cat "$T/log")" "initd reload" "its service starts"
[ "$(grep -c 'ksmbd restart' "$T/log")" = 1 ] && ok "the share is not restarted for the upload: running copies go on" || fail "ksmbd restarted again"
: > "$T/log"; S apply; hasnt "$(cat "$T/log")" "ksmbd restart" "nor when nothing changed"
has "$(cat "$T/log")" "lock $T/lk" "one change at a time"

touch "$T/busy"; has "$(S eject)" 'in use' "a busy drive is not reported as removed"; rm "$T/busy"
has "$(uci show ksmbd)" "ksmbd.travelwrt.path" "and stays shared"
: > "$T/log"; has "$(S eject)" '"ok":true' "removed safely"
hasnt "$(uci -q show ksmbd)" travelwrt "the share is gone"
case $(cat "$T/log") in *"initd stop"*"sync"*"umount $T/mnt"*) ok "stopped, written out, unmounted, in this order" ;; *) fail "order: $(cat "$T/log")" ;; esac
S apply; has "$(S status)" '"mounted":""' "removed safely: not mounted again while it is plugged in"
rm "$T/dev/sda1"; S apply; : > "$T/dev/sda1"; S apply; has "$(S status)" '"mounted":"sda1"' "plugged in anew: shared again"
rm "$T/dev/sda1"; rm -r "$T/block/sda"; : > "$T/log"; S apply
has "$(cat "$T/log")" "umount -l" "pulled out: tidied up"; hasnt "$(uci -q show ksmbd)" travelwrt "and not shared"
: > "$T/mounts"
has "$(S upload 1)" 'No USB drive' "switching on without a drive says why"
mkdir -p "$T/block/sda/sda1" 2>/dev/null; rm -rf "$T/block/sda"; ln -s "$T/sys/devices/usb1/1-1/host/block/sda" "$T/block/sda"; : > "$T/dev/sda1"; echo ntfs > "$T/fs"
has "$(S status)" '"supported":false' "NTFS is shown as not usable"
has "$(S mount sda1)" 'cannot be used' "and not mounted"
has "$(S mount mtdblock0)" 'No USB drive' "nothing but USB partitions can be mounted"

R=$ROOT/rootfs/usr/libexec/rpcd/mg1300-storage
sh "$R" list | python3 -c 'import json,sys; json.load(sys.stdin)' && ok "rpcd list is JSON" || fail "rpcd list"
grep -q "admin/travel/storage" "$ROOT/rootfs/www/luci-static/resources/menu-mg1300-easy.js" && ok "in the menu of both views" || fail "menu"
exit $FAIL
