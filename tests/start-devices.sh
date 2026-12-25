#!/bin/sh
# Start page, device panel and help texts (#233).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
R=$ROOT/rootfs/www/luci-static/resources
H=$R/view/travelwrt/home.js
D=$R/view/travelwrt/devices.js
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

# no emoji icons in our views: they look different on every system
if grep -nP '[\x{1F300}-\x{1FAFF}\x{2699}\x{1F6E1}]' "$R"/view/travelwrt/*.js >/dev/null 2>&1; then fail "emoji icons in the views"; else ok "no emoji icons in the views"; fi
grep -q "createElementNS(NS, 'svg')" "$H" && grep -q "stroke: currentColor" "$H" && ok "start page: SVG icons in the theme's colour" || fail "start page icons"
grep -q "minmax(min(100%, 330px), 1fr)" "$H" && ok "start page: tiles at least 330 px, auto-fit (three at 1280 px, one at 390 px)" || fail "start page grid"
grep -q "tile('neutral compact', icon('devices')" "$H" && grep -q ".travelwrt-tile.info, .travelwrt-tile.neutral { border-left-color: rgba(128,128,128" "$H" && ok "start page: Devices has a neutral border (state only)" || fail "devices border"
grep -q "diagnoseTile()" "$H" && grep -q "'admin/travel/diagnose'" "$H" && ok "start page: sixth tile leads to Diagnose" || fail "diagnose tile"
grep -q "'class': 'travelwrt-qr-fold'" "$H" && grep -q "WIDE.addEventListener('change'" "$H" && ok "start page: QR code folded on a phone" || fail "QR fold"
grep -q "tr.classList.add('wide')" "$H" && grep -q "tr { display: flex; flex-direction: column" "$H" && ok "start page: label above value, long values the whole width" || fail "label above value"

# devices: a row opens a panel with switches; no row of buttons
grep -q "'click': () => this.open(c.mac)" "$D" && grep -q "id': 'travelwrt-device-panel'" "$D" && ok "devices: a row opens the panel" || fail "device panel"
grep -q "toggle.row(!c.blocked, _('Internet')" "$D" && grep -q "toggle.row(past, _('Past the VPN')" "$D" && grep -q "toggle.row(!!t.enabled, _('Internet times')" "$D" && ok "devices: Internet, Past the VPN, Internet times are switches" || fail "device switches"
! grep -q "_('Block internet')\|_('Times')\]" "$D" && ok "devices: no row of four buttons" || fail "devices: old buttons"
grep -q "if (force || !this.sel || !this.dirty(this.sel)) this.drawPanel()" "$D" && grep -q "h.focus({ preventScroll: true })" "$D" && ok "devices: the refresh does not overwrite a field being edited" || fail "panel refresh"

# help: one line, "more" opens the rest
T=$R/travelwrt/toggle.js
grep -q "function help(text)" "$T" && grep -q "toggle.help(help)" "$R/travelwrt/tools.js" && ok "help texts: one line with more" || fail "help texts"
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const src = require("fs").readFileSync(process.argv[1], "utf8");
		const a = src.indexOf("function help"), b = src.indexOf("/* the switch with its words");
		const E = (t, a, c) => ({ t, c }), _ = s => s;
		const help = new Function("E", "_", src.slice(a, b) + "; return help;")(E, _);
		const short = help("One line."), long = help("The first sentence is here. " + "And then a lot more text follows, ".repeat(5));
		console.log(short.t + " " + long.t + " " + long.c[0].c[0]);' "$T")
	[ "$out" = "div details The first sentence is here." ] && ok "help texts: short stays, long folds after its first sentence" || fail "help texts fold (got '$out')"
else
	echo "skip help texts fold (no node)"
fi
exit $FAIL
