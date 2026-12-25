#!/bin/sh
# Checks for the control room LuCI theme (#29).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
W=$ROOT/rootfs/www/luci-static
U=$ROOT/rootfs/usr/share/ucode/luci/template/themes
CSS=$W/controlroom/cascade.css

for f in "$CSS" "$W/controlroom/mobile.css" "$W/controlroom/logo.svg" \
         "$U/controlroom/header.ut" "$U/controlroom/footer.ut" "$U/controlroom/sysauth.ut"; do
	[ -f "$f" ] && ok "exists ${f#$ROOT/}" || fail "exists ${f#$ROOT/}"
done
for m in dark light mono; do
	[ "$(readlink "$W/controlroom-$m")" = controlroom ] && ok "static link $m" || fail "static link $m"
	[ "$(readlink "$U/controlroom-$m")" = controlroom ] && ok "template link $m" || fail "template link $m"
done
[ "$(readlink "$W/controlroom/logo_48.png")" = ../bootstrap/logo_48.png ] && ok "favicon from bootstrap" || fail "favicon from bootstrap"

head -n 12 "$CSS" | grep -q '^@import url("../bootstrap/cascade.css");' && ok "imports bootstrap first" || fail "imports bootstrap first"
python3 - "$CSS" <<'PY' && ok "css braces and comments balanced" || fail "css braces and comments balanced"
import re, sys
s = open(sys.argv[1]).read()
if s.count("/*") != s.count("*/"): sys.exit(1)
s = re.sub(r"/\*.*?\*/", "", s, flags=re.S)
d = 0
for c in s:
    d += (c == "{") - (c == "}")
    if d < 0: sys.exit(1)
sys.exit(d != 0)
PY
size=$(cat "$W/controlroom/"*.css "$W/controlroom/logo.svg" | wc -c)
[ "$size" -lt 61440 ] && ok "size $size bytes < 60 kB" || fail "size $size bytes < 60 kB"
grep -qi "nerv\|magi\|evangelion\|eva-ui\|eu-btn" "$CSS" "$U/controlroom/header.ut" && fail "no third-party names in theme files" || ok "no third-party names in theme files"
grep -q "url(http\|@font-face" "$CSS" && fail "no web fonts or remote URLs" || ok "no web fonts or remote URLs"
for k in '--cr-primary' '--cr-nominal' '--cr-warn' '--cr-alert'; do
	n=$(grep -c -- "$k:" "$CSS"); [ "$n" -ge 3 ] && ok "$k set for light, dark, mono" || fail "$k set for light, dark, mono ($n)"
done
grep -v '^\s*\*\|^/\*' "$CSS" | grep -q 'clip-path' && fail "no clip-path (would cut dropdowns)" || ok "no clip-path (would cut dropdowns)"
grep -q 'not(\[type="checkbox"\])' "$CSS" && ok "checkboxes keep their native look" || fail "checkboxes keep their native look"
grep -q 'data-darkmode="true"' "$CSS" && ok "dark mode block" || fail "dark mode block"
grep -q 'prefers-reduced-motion: no-preference' "$CSS" && ok "animation only without reduced motion" || fail "animation only without reduced motion"

H=$U/controlroom/header.ut
grep -q "theme == 'controlroom-dark'" "$H" && grep -q "theme == 'controlroom-light'" "$H" && ok "header maps dark/light" || fail "header maps dark/light"
grep -q "data-cr=" "$H" && grep -q "controlroom-mono" "$H" && ok "header sets mono mode" || fail "header sets mono mode"
grep -q 'aria-live="polite"' "$H" && ok "indicators announced politely" || fail "indicators announced politely"
grep -q "Apache License 2.0" "$H" && ok "licence header kept" || fail "licence header kept"

# uci-defaults with a fake uci
UD=$ROOT/rootfs/etc/uci-defaults/60-travelwrt-theme-controlroom
[ -x "$UD" ] && ok "uci-defaults executable" || fail "uci-defaults executable"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/uci" <<'X'
#!/bin/sh
[ "$1" = -q ] && shift
case $1 in
get) v=$(grep "^$2=" "$UCIDB" | head -1); [ -n "$v" ] && echo "${v#*=}" ;;
set) echo "$2" >> "$UCIDB" ;;
commit) ;;
esac
X
chmod +x "$T/uci"; echo "luci.themes.ControlRoomMono=/custom" > "$T/db"
UCIDB=$T/db PATH=$T:$PATH sh "$UD"
grep -q "^luci.themes.ControlRoom=/luci-static/controlroom$" "$T/db" && ok "theme registered" || fail "theme registered"
grep -q "^luci.themes.ControlRoomDark=/luci-static/controlroom-dark$" "$T/db" && ok "dark registered" || fail "dark registered"
[ "$(grep -c ControlRoomMono "$T/db")" = 1 ] && ok "existing entry kept" || fail "existing entry kept"
grep -q "^luci.main.mediaurlbase=/luci-static/controlroom$" "$T/db" && ok "control room is the default theme" || fail "control room is the default theme"
echo "luci.main.mediaurlbase=/luci-static/openwrt2020" > "$T/db2"
UCIDB=$T/db2 PATH=$T:$PATH sh "$UD"
[ "$(grep -c mediaurlbase "$T/db2")" = 1 ] && ok "another chosen theme is kept" || fail "another chosen theme is kept"
echo "luci.main.mediaurlbase=/luci-static/bootstrap" > "$T/db3"
UCIDB=$T/db3 PATH=$T:$PATH sh "$UD"
grep -q "^luci.main.mediaurlbase=/luci-static/controlroom$" "$T/db3" && ok "stock theme is replaced" || fail "stock theme is replaced"
# again (apk upgrade) after Bootstrap was chosen on purpose: stays
printf 'luci.main.controlroom_set=1\nluci.main.mediaurlbase=/luci-static/bootstrap\n' > "$T/db4"
UCIDB=$T/db4 PATH=$T:$PATH sh "$UD"
! grep -q "^luci.main.mediaurlbase=/luci-static/controlroom" "$T/db4" && ok "a theme chosen after the first run stays (apk upgrade)" || fail "theme chosen later is replaced"
grep -q "^luci.main.controlroom_set=1$" "$T/db3" && ok "first run is marked" || fail "first run is marked"
grep -q -- "--cr-on-primary" "$CSS" && grep -q "cbi-button-save" "$CSS" && ok "button rules cover save/reset readable" || fail "button rules"
# hidden tab pages must not take room (padding/border/margin of .cbi-section), see the dashboard tabs
grep -q 'data-tab-title\]:not(\[data-tab-active="true"\])' "$CSS" && ok "hidden tab pages take no room" || fail "hidden tab pages take no room"
# checkbox labels with class btn (flash dialog) must wrap: bootstrap sets white-space: pre on .btn
awk '/^label\.btn \{/,/\}/' "$CSS" | grep -q 'white-space: normal' && ok "checkbox labels in the flash dialog wrap" || fail "checkbox labels in the flash dialog wrap"
# footer as in OpenWrt (#234): LuCI, then the base openwrt-mango2 "based on" OpenWrt; no add-on version, no hint
F=$U/controlroom/footer.ut
grep -q "readfile('/etc/apk/repositories.d/mango2.list')" "$F" && grep -q 'openwrt-mango2 {{ entityencode(m2ver) }}' "$F" && grep -q '(based on <a' "$F" && ok "footer names the base openwrt-mango2, based on OpenWrt" || fail "footer: base"
! grep -q "TravelWrt {{\|travelwrt-update\|cached_status" "$F" && ok "footer without the add-on version and the update hint" || fail "footer still has the add-on version or the hint"
grep -q "entityencode(m2url, true)" "$F" && ok "footer escapes the link" || fail "footer escapes the link"
H=$ROOT/rootfs/www/luci-static/resources/view/travelwrt/home.js
grep -q "newer(upg.remote_version, relKey(version) \&\& relKey(upg.remote_version) ? version : upg.local_version)" "$H" && ok "router tile: no hint for the release the packages have already" || fail "router tile: hint for the installed release"
if command -v node >/dev/null 2>&1; then
node -e '
const src = require("fs").readFileSync(process.argv[1], "utf8");
const a = src.indexOf("function relKey"), b = src.indexOf("return view.extend");
const { newer } = new Function(src.slice(a, b) + "; return { newer };")();
const t = [["v25.12.7-mg1300.1", "v25.12.7-mg1300.1-rc2", true], ["v25.12.7-mg1300.1-rc2", "v25.12.7-mg1300.1-rc2", false],
	["v25.12.7-mg1300.1-rc1", "v25.12.7-mg1300.1-rc2", false], ["v25.12.8-mg1300.1-rc1", "v25.12.7-mg1300.2", true], ["v25.12.7-mg1300.1", "", true]];
process.exit(t.every(([a, b, w]) => newer(a, b) === w) ? 0 : 1);' "$H" && ok "router tile: release order (final after its rcs)" || fail "router tile: release order"
else
	echo "skip router tile: release order (no node)"
fi
head -1 "$F" | grep -q '^{%' && ok "footer import at the top level (ucode allows it only there)" || fail "footer import at the top level"
grep -q "/etc/mg1300_version" "$ROOT/build.sh" && fail "the image and its version come from openwrt-mango2 (mango2/travelwrt.sh)" || ok "the image and its version come from openwrt-mango2 (mango2/travelwrt.sh)"
# light mode: dropdowns on the panel colour, arrows in the text colour (#90)
grep -q 'header .nav .dropdown-menu {' "$CSS" && grep -A2 'header .nav .dropdown-menu {' "$CSS" | grep -q 'var(--cr-panel)' && ok "menu dropdowns on the panel colour" || fail "menu dropdowns on the panel colour"
grep -q 'header .nav .dropdown-menu li a { color: var(--cr-text)' "$CSS" && ok "dropdown entries in the text colour" || fail "dropdown entries in the text colour"
grep -q 'header a.menu:after { border-top-color: currentColor' "$CSS" && ok "menu arrows visible in the light mode" || fail "menu arrows visible"
# mono: start page tiles without colour (#97)
grep -q ':root\[data-cr="mono"\] .travelwrt-tile { border-left-color: var(--cr-text)' "$CSS" && ok "mono: tiles without colour" || fail "mono: tiles without colour"
grep -q ':root\[data-cr="mono"\] .travelwrt-tile.warn { border-left-style: dashed' "$CSS" && ok "mono: warning shown by a dashed edge" || fail "mono: warning dashed"
grep -q ':root\[data-cr="mono"\] .travelwrt-tile-icon { filter: grayscale(1)' "$CSS" && ok "mono: grey icons" || fail "mono: grey icons"
# console ideas (#107)
grep -q 'repeating-linear-gradient(135deg, var(--cr-alert)' "$CSS" && ok "problem messages get a hazard rail" || fail "hazard rail"
grep -q '.cr-plate\[data-tone="neutral"\]' "$CSS" && ok "status plate: neutral tone" || fail "plate neutral"
grep -q 'animation: cr-beat 1s steps(1, end)' "$CSS" && ok "one beat: 1 s cycle, 500 ms on" || fail "one beat"
awk '/prefers-reduced-motion: no-preference/,/^}/' "$CSS" | grep -q 'cr-beat' && ok "blinking only without reduced motion" || fail "reduced motion"
grep -q '.travelwrt-tile, .travelwrt-qr { border-radius: 0' "$CSS" && ok "square tiles" || fail "square tiles"
grep -q '.cr-level\[data-level="4"\]' "$CSS" && grep -q "'class': 'cr-level'" "$ROOT/rootfs/www/luci-static/resources/view/travelwrt/uplink.js" && ok "signal as level bars" || fail "level bars"
grep -q 'function countdown' "$ROOT/rootfs/www/luci-static/resources/view/travelwrt/home.js" && grep -q 'cr-countdown-bar' "$CSS" && ok "login window as a countdown" || fail "countdown"
# hover colours (#113): combo buttons are buttons, hover never changes the text without its ground
grep -q '.cbi-dropdown.btn, .cbi-dropdown.cbi-button {' "$CSS" && ok "combo buttons (Save & Apply) styled as buttons, not fields" || fail "combo buttons"
awk '/^.cbi-dropdown.btn.primary, .cbi-dropdown.cbi-button-action/,/}/' "$CSS" | grep -q 'background: var(--cr-primary)' && ok "Save & Apply filled, also on hover" || fail "Save & Apply filled"
grep -q '.cbi-dropdown\[open\] > ul.dropdown {' "$CSS" && grep -q '.cbi-dropdown\[open\] > ul.dropdown > li { color: var(--cr-text)' "$CSS" && ok "opened combo list readable" || fail "opened combo list"
grep -q 'outline: 2px solid var(--cr-text) !important; outline-offset: 2px;' "$CSS" && ok "filled buttons show hover with an outline (also in mono)" || fail "hover outline"
grep -q 'box-shadow: none !important; }' "$CSS" && ok "no blue bootstrap glow" || fail "no blue glow"
H=$ROOT/rootfs/usr/share/ucode/luci/template/themes/controlroom/header.ut
n=$(grep -cE '(cascade\.css|mobile\.css|cbi\.js|node\.css \}\})\?v=\{\{ pkgs_update_time \}\}' "$H")
[ "$n" = 4 ] && ok "theme CSS and scripts versioned per image and apk upgrade (#173)" || fail "theme ?v= ($n of 4)"
# button rule (#231): no green "Save" on our pages, row menu for the rare actions of a saved network, scan rows are buttons
V=$ROOT/rootfs/www/luci-static/resources/view/travelwrt
! grep -q "cbi-button-save" "$V"/*.js && ok "button rule: our pages use main/outline, not LuCI's green Save" || fail "button rule: cbi-button-save on our pages"
grep -q "travelwrt-rowmenu" "$V/uplink.js" && grep -q "rowMenu(k, i, known.length)" "$V/uplink.js" && ! grep -q "\['↑'\]" "$V/uplink.js" && ok "button rule: saved networks keep Connect and ⋯" || fail "button rule: saved network row"
grep -q "'tr travelwrt-pick', 'tabindex': '0', 'role': 'button'" "$V/uplink.js" && grep -q "ev.key === 'Enter'" "$V/uplink.js" && ok "button rule: a scan row is the button, also by keyboard" || fail "button rule: scan row"
grep -q "two main buttons in one card" "$ROOT/scripts/screenshots/shoot.js" && ok "button rule checked on the rendered pages" || fail "button rule check in shoot.js"
exit $FAIL
