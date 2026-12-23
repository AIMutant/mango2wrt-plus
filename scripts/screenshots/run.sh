#!/bin/sh
# Screenshots with made-up data only (#175): fetches LuCI at the version of the image and the
# update page of openwrt-mango2, starts server.js, takes the shots of shots.json with headless
# Chromium into OUT (default docs/images/screens). Needs node 20+, chromium, curl.
#   scripts/screenshots/run.sh [OUT] [id ...]
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${1:-$ROOT/docs/images/screens}
[ $# -gt 0 ] && shift
LUCI_COMMIT=${LUCI_COMMIT:-4574ce50db23612dffab7edd4ea2c3ac4bdc72c6}
MANGO2_REF=${MANGO2_REF:-main}
CACHE=${CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/mango2wrt-screenshots}
PORT=${PORT:-18090}

mkdir -p "$CACHE"
L=$CACHE/luci-$LUCI_COMMIT
if [ ! -d "$L" ]; then
	curl -fsSL "https://codeload.github.com/openwrt/luci/tar.gz/$LUCI_COMMIT" | tar -xz -C "$CACHE" \
		--wildcards '*/modules/luci-base/htdocs/*' '*/modules/luci-mod-*/htdocs/*' \
		'*/themes/luci-theme-bootstrap/htdocs/*' '*/applications/luci-app-travelmate/htdocs/*' \
		'*/applications/luci-app-mwan3/htdocs/*' '*/applications/luci-app-adblock-fast/htdocs/*' \
		'*/protocols/luci-proto-wireguard/htdocs/*' '*/libs/*/htdocs/*'
fi
G=$CACHE/gl-upgrade-$MANGO2_REF/luci-static/resources/view/system
if [ ! -f "$G/gl-upgrade.js" ]; then
	mkdir -p "$G"
	curl -fsSL -o "$G/gl-upgrade.js" \
		"https://raw.githubusercontent.com/AIMutant/openwrt-mango2/$MANGO2_REF/package/mango2/gl-upgrade/files/www/luci-static/resources/view/system/gl-upgrade.js"
fi
WWW=$(ls -d "$L"/*/*/htdocs | tr '\n' ':')$CACHE/gl-upgrade-$MANGO2_REF

PORT=$PORT WWW=$WWW node "$HERE/server.js" 2> "$CACHE/server.log" &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT
sleep 1
# no pipe: a failing shoot.js has to stop the script (set -e) before old pictures are shrunk;
# exit 3 is only the button rule (#231): the pictures are fine, finish them and fail at the end
rule=0
NODE_NO_WARNINGS=1 node --experimental-websocket "$HERE/shoot.js" "$OUT" "$@" || { rc=$?; [ $rc = 3 ] || exit $rc; rule=3; }
grep -E "unmocked|missing" "$CACHE/server.log" | sort | uniq -c >&2 || true

# 256 colours per picture: a third of the size, no visible change on these flat pages (needs python3-pil)
python3 -I - "$OUT" <<'PY' || echo "pictures not reduced: python3-pil missing" >&2
import os, sys
from PIL import Image
out = sys.argv[1]
for f in sorted(os.listdir(out)):
	p = os.path.join(out, f)
	# only the new ones: a picture with a palette is done already
	if f.endswith('.png') and Image.open(p).mode != 'P':
		Image.open(p).convert('RGB').quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(p, optimize=True)
PY

# the tour of the README, when every picture of it is there
[ -f "$OUT/start.png" ] && [ -f "$OUT/tunnels.png" ] && [ -f "$OUT/start-phone.png" ] && [ "$OUT" = "$ROOT/docs/images/screens" ] &&
	python3 -I "$HERE/tour.py" "$OUT" "$ROOT/docs/images/tour.gif" || true
exit $rule
