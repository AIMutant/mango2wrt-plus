#!/bin/sh
# Tests for the start page and the easy/advanced view (#72), and for the menus and ACLs of
# every LuCI page of the image.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

U=$ROOT/rootfs/usr/share/ucode/luci/template/themes/controlroom
R=$ROOT/rootfs/www/luci-static/resources
grep -q 'L.require(easy ? .menu-travelwrt-easy. : .menu-travelwrt-advanced.)' "$U/footer.ut" && grep -q "'require menu-bootstrap'" "$R/menu-travelwrt-advanced.js" && ok "footer loads the easy or the full menu" || fail "footer loads the easy or the full menu"
grep -q "localStorage.getItem('travelwrt-mode') || 'easy'" "$U/footer.ut" && ok "easy view by default, remembered per browser" || fail "easy view by default"
grep -q 'id="travelwrt-mode"' "$U/header.ut" && ok "header has the view switch" || fail "header has the view switch"
grep -q "sprintf('%J'" "$U/footer.ut" && ok "texts in the footer script are JSON-quoted" || fail "texts in the footer script are JSON-quoted"
[ -f "$R/menu-travelwrt-easy.js" ] && ok "easy menu renderer" || fail "easy menu renderer"

# every page of the easy menu exists: in a menu file of the image or in LuCI itself
known="admin/system/gl-upgrade admin/logout"
for p in $(sed -n "s/^[[:space:]]*\['\(admin\/[^']*\)'.*/\1/p" "$R/menu-travelwrt-easy.js"); do
	if grep -q "\"$p\"" "$ROOT"/rootfs/usr/share/luci/menu.d/*.json || case " $known " in *" $p "*) true ;; *) false ;; esac; then
		ok "easy menu: $p exists"
	else
		fail "easy menu: $p exists"
	fi
done

# the start page comes first after the login (dashboard has order 1)
python3 - "$ROOT/rootfs/usr/share/luci/menu.d/luci-app-travelwrt.json" <<'PY' && ok "start page is the landing page (order 0)" || fail "start page is the landing page"
import json, sys
m = json.load(open(sys.argv[1]))
assert m["admin/travel"]["order"] == 0 and m["admin/travel/home"]["order"] == 0 and m["admin/travel/home"]["action"]["path"] == "travelwrt/home"
PY

# every menu entry of the image: its view exists and its ACL group is defined
python3 - "$ROOT" <<'PY'
import json, glob, os, sys
root = sys.argv[1]
acls = {}
for f in glob.glob(root + "/rootfs/usr/share/rpcd/acl.d/*.json"):
    acls.update(json.load(open(f)))
bad = 0
for f in glob.glob(root + "/rootfs/usr/share/luci/menu.d/*.json"):
    for path, node in json.load(open(f)).items():
        view = node.get("action", {}).get("path")
        if node.get("action", {}).get("type") == "view" and not os.path.exists(f"{root}/rootfs/www/luci-static/resources/view/{view}.js"):
            print(f"FAIL menu {path}: view {view}.js missing"); bad = 1
        for g in node.get("depends", {}).get("acl", []):
            # luci-app-gl-upgrade is defined by openwrt-mango2 (the Updates page)
            if g not in acls and g != "luci-app-gl-upgrade":
                print(f"FAIL menu {path}: ACL group {g} not defined"); bad = 1
        if not bad:
            print(f"ok   menu {path}: view and ACL")
sys.exit(bad)
PY
[ $? -eq 0 ] || FAIL=1

# the dropdown TravelWrt: every page of these packages under admin/travel, the old addresses lead there
python3 - "$ROOT" <<'PY' && ok "menu TravelWrt: all pages in it, old addresses are hidden aliases to it" || fail "menu TravelWrt"
import json, glob, sys
root = sys.argv[1]
menu = {}
files = glob.glob(root + "/rootfs/usr/share/luci/menu.d/*.json")
for f in files:
    for path, node in json.load(open(f)).items():
        # a node in two files must be the same (LuCI merges them); only luci-app-travelwrt, which has
        # the start page, puts Travel first: the capture page alone must not become the landing page
        if path in menu:
            a, b = dict(menu[path]), dict(node)
            a.pop("order", None); b.pop("order", None)
            assert a == b, path
            node = dict(node, **{k: v for k, v in menu[path].items() if k == "order"})
        menu[path] = node
t = menu["admin/travel"]
assert t["title"] == "TravelWrt" and t["action"]["type"] == "firstchild"
assert t["order"] == 0, "Travel is the first menu, in place of Start"
assert menu["admin/travel/home"]["title"] == "Start", "Start is the first entry of the dropdown"
assert "title" not in menu["admin/home"] and menu["admin/home"]["action"] == {"type": "alias", "path": "admin/travel/home"}, "old start address leads there"
for f in files:
    assert "admin/travel" in json.load(open(f)), f + ": defines the dropdown itself"
sn = json.load(open(root + "/rootfs/usr/share/luci/menu.d/luci-app-travelwrt-sniffer.json"))
assert "order" not in sn["admin/travel"], "the capture page alone does not put Travel first"
views = set()
for path, node in menu.items():
    a = node.get("action", {})
    if a.get("type") == "view":
        assert path.startswith("admin/travel/"), path + " is outside the dropdown"
        views.add(path)
    if a.get("type") == "alias" and not path.startswith("admin/travel/"):
        assert "title" not in node, path + ": an old address stays out of the menu"
        assert a["path"] in menu and menu[a["path"]]["action"]["type"] == "view", path + " leads nowhere"
        assert node["depends"] == menu[a["path"]]["depends"], path + ": same rights as the page"
assert len(views) == 11, sorted(views)
assert menu["admin/travel/vpn-switch"]["action"] == {"type": "alias", "path": "admin/travel/tunnels"}, "the old VPN switch page opens Tunnels"
for old in ("vpn", "tor", "tunnel"):
    assert menu["admin/travel/" + old]["action"] == {"type": "alias", "path": "admin/travel/tunnels"}, old
assert menu["admin/travel/updates"]["action"] == {"type": "alias", "path": "admin/system/gl-upgrade"}
PY
grep -qF "here === path || here.indexOf(path + '/') === 0" "$R/menu-travelwrt-easy.js" && ok "easy menu: active by whole path segments" || fail "easy menu: active by whole path segments"
for f in "$R"/view/travelwrt/*.js "$R"/view/dashboard/include/*.js "$R"/menu-travelwrt-easy.js; do
	grep -qE "admin/(network|system|status|services)/travelwrt-" "$f" && fail "${f##*/}: links the old address" || ok "${f##*/}: links the Travel addresses"
done

# ubus objects used by the pages are granted in an ACL
for v in "$R"/view/travelwrt/*.js "$R"/view/dashboard/include/*.js; do
	for o in $(sed -n "s/.*object: *'\([a-z0-9.-]*\)'.*/\1/p" "$v" | sort -u); do
		# session (access, login) is granted by luci-base to every login
		[ "$o" = session ] && continue
		grep -q "\"$o\"" "$ROOT"/rootfs/usr/share/rpcd/acl.d/*.json && ok "${v##*/}: ubus $o granted" || fail "${v##*/}: ubus $o granted"
	done
done

# QR code text for the Wi-Fi (needs Node.js; the CI has it)
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const src = require("fs").readFileSync(process.argv[1], "utf8");
		const m = (new Function("window", "document", "L", "baseclass", src))({}, {}, {}, { extend: o => o });
		console.log([m.wifiText("Home", "pa;ss", "psk2"), m.wifiText("C:a,f\"e", "x\\y", "sae"), m.wifiText("Open", "", "none"), m.wifiText("H", "password1", "psk2", true)].join("|"));
	' "$R/travelwrt/qrcode.js")
	want='WIFI:T:WPA;S:Home;P:pa\;ss;;|WIFI:T:SAE;S:C\:a\,f\"e;P:x\\y;;|WIFI:T:nopass;S:Open;;|WIFI:T:WPA;S:H;P:password1;H:true;;'
	[ "$out" = "$want" ] && ok "Wi-Fi QR text: escaping, WPA/SAE/open, hidden" || fail "Wi-Fi QR text (got '$out')"
else
	echo "skip Wi-Fi QR text (no node)"
fi
grep -q "Kazuhiko Arase" "$R/travelwrt/qrcode.js" && grep -q "MIT license" "$R/travelwrt/qrcode.js" && ok "QR library keeps its MIT notice" || fail "QR library keeps its MIT notice"

H=$R/view/travelwrt/home.js
grep -q "net cp" "$H" && grep -q "Login needed" "$H" && ok "start page: captive portal shown as login needed (#85)" || fail "start page: captive portal"
grep -q "net nok" "$H" && ok "start page: Travelmate's no-internet result is not shown as online" || fail "start page: net nok"
# My Wi-Fi (was the setup assistant, #116): no country preferred; the driver's list; the browser's region as a guess
S=$R/view/travelwrt/mywifi.js
grep -q "'DE'" "$S" && fail "setup: no country hard-coded" || ok "setup: no country hard-coded"
grep -q "method: 'countrylist'" "$S" && grep -q '"countrylist"' "$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-travelwrt.json" && ok "setup: country list from the Wi-Fi driver, allowed by the ACL" || fail "setup: country list"
grep -q "choose your country" "$S" && ok "setup: asks when nothing is known" || fail "setup: asks for the country"
# Wi-Fi uplink: why a saved network does not connect, look-alike names (#124; needs Node.js)
U=$R/view/travelwrt/uplink.js
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const src = require("fs").readFileSync(process.argv[1], "utf8");
		const a = src.indexOf("function bandName"), b = src.indexOf("\n", a);
		const c = src.indexOf("function nameKey"), d = src.indexOf("const TONE_COLOR");
		const _ = s => ({ format: (...v) => { let i = 0; return s.replace(/%[ds]/g, () => v[i++]); } });
		const f = new Function("_", src.slice(a, b) + src.slice(c, d) + "return { diagnose, lookAlikes };")(_);
		const st = { min_signal: -82, band5: false };
		const n = (ssid, band, signal) => ({ ssid, band, signal });
		const scan = [n("Station", "2.4", -78), n("Station", "2.4", -80), n("Station", "2.4", -94), n("STATION", "2.4", -76),
			n("Weak", "2.4", -90), n("Good", "2.4", -55), n("Five", "5", -60), n("Lobby", "2.4", -70)];
		const k = (ssid, band) => ({ ssid, band: band || "2g" });
		console.log([
			f.diagnose(k("Station"), scan, st).tone, f.diagnose(k("Weak"), scan, st).tone, f.diagnose(k("Good"), scan, st).tone,
			f.diagnose(k("Gone"), scan, st).tone, f.diagnose(k("Five"), scan, st).tone, f.diagnose(k("Five", "5g"), scan, st).tone,
			f.diagnose(k("Five", "5g"), scan, { min_signal: -82, band5: true }).tone, f.diagnose(k("Weak"), scan, { min_signal: -91 }).tone,
			f.lookAlikes("Station", scan).map(x => x.ssid).join("+"), f.lookAlikes("Lobby", scan).length,
			f.lookAlikes("Hotel_Lobby", [n("hotel lobby", "2.4", -60)]).length
		].join("|"));
		console.log(f.diagnose(k("Station"), scan, st).text);
	' "$U")
	want='warn|bad|ok|bad|warn|warn|ok|warn|STATION|0|1'
	[ "$(echo "$out" | head -n 1)" = "$want" ] && ok "Wi-Fi uplink: in range, at the limit, too weak, other band, 5 GHz off, look-alikes" || fail "Wi-Fi uplink diagnosis (got '$out')"
	echo "$out" | tail -n 1 | grep -q -- "-78 dBm, the minimum is -82 dBm.*(3 access points)" && ok "Wi-Fi uplink: best signal, minimum and access points named" || fail "Wi-Fi uplink diagnosis text ($out)"
else
	echo "skip Wi-Fi uplink diagnosis (no node)"
fi
# empty scan list: says when only networks are in range that this page cannot join (needs Node.js)
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const src = require("fs").readFileSync(process.argv[1], "utf8");
		const a = src.indexOf("emptyText(all) {"), b = src.indexOf("\n\t},", a);
		const t = s => Object.assign(new String(s), { format: (...v) => { let i = 0; return s.replace(/%[ds]/g, () => v[i++]); } });
		const f = new Function("_", "return function " + src.slice(a, b) + "}")(t);
		const n = (ssid, security) => ({ ssid, band: "5", security });
		console.log([f([n("Corp", "WPA2-Enterprise"), n("Corp", "WPA2-Enterprise"), n("Old", "WEP")]), f([])].join("|"));
	' "$U")
	[ "$out" = "None of the networks found can be used here. Enterprise or WEP: Corp, Old. Use Services ➔ Travelmate for these.|No network found." ] &&
		ok "Wi-Fi uplink: an empty list names the Enterprise and WEP networks" || fail "Wi-Fi uplink empty text (got '$out')"
else
	echo "skip Wi-Fi uplink empty text (no node)"
fi
# the switch that hides networks with a password (#156)
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const src = require("fs").readFileSync(process.argv[1], "utf8");
		const part = (from, to) => { const a = src.indexOf(from); return src.slice(a, src.indexOf(to, a)); };
		const t = s => Object.assign(new String(s), { format: (...v) => { let i = 0; return s.replace(/%[ds]/g, () => v[i++]); } });
		const E = (tag, attr, kids) => ({ tag, kids: [].concat(kids === undefined ? [] : kids) });
		const text = x => x && x.tag ? x.kids.map(text).join(x.tag === "tr" ? "," : "") + (x.tag === "tr" ? ";" : "") : String(x);
		const store = {}, window = { localStorage: { getItem: k => k in store ? store[k] : null, setItem: (k, v) => { store[k] = v; } } };
		const f = new Function("_", "E", "window", "bars", "nameKey", "TONE_COLOR", part("const noPassword", "const ENC_NAME") +
			"return { hideLocked, imitates, page: { emptyText(all) { return \"empty\"; }, " + part("drawScan(target) {", "\n\t},") + "\n} } };")(t, E, window, s => s, s => s, {});
		const n = (ssid, security, signal, band) => ({ ssid, security, signal, band: band || "2.4" });
		const show = (hide, all, res) => { let r; Object.assign(f.page, { status: {}, hideLocked: hide, lastScan: { res: res || {}, all } }).drawScan({ replaceChildren: (...k) => { r = k.map(text).join(""); } }); return r; };
		const all = [n("Cafe", "WPA2", -40), n("Cafe", "Open", -60), n("Home", "WPA3", -50), n("Owe", "OWE", -70), n("Corp", "WPA2-Enterprise", -30)];
		const names = s => ["Cafe", "Home", "Owe", "Corp"].filter(x => s.includes(x)).join("+") + "/" + (s.match(/password: (\d+)/) || [0, "-"])[1];
		console.log([names(show(false, all)), names(show(true, all)), show(true, all).includes("-60"), show(true, [n("Home", "WPA3", -50)]), show(true, [])].join("|"));
		const kn = [{ ssid: "Home", encryption: "sae" }, { ssid: "Cafe", encryption: "none" }, { ssid: "Owe", encryption: "owe" }];
		const im = (s, e) => f.imitates(n(s, e, -50), kn);
		console.log([im("Home", "Open"), im("Home", "OWE"), im("Home", "WPA2"), im("Cafe", "Open"), im("Owe", "Open"), im("Other", "Open"), f.imitates(n("Home", "Open", -50))].join("|"));
		console.log([f.hideLocked(), f.hideLocked(true), f.hideLocked(), f.hideLocked(false), f.hideLocked()].join("|"));
	' "$U" 2>&1)
	[ "$(echo "$out" | sed -n 1p)" = "Cafe+Home+Owe/-|Cafe+Owe/2|true|No network without a password in range. Hidden because they need a password: 1.|empty" ] &&
		ok "Wi-Fi uplink: networks with a password hidden and counted, the open one of the same name stays" || fail "Wi-Fi uplink: hide networks with a password (got '$out')"
	[ "$(echo "$out" | sed -n 2p)" = "true|true|false|false|false|false|false" ] && grep -c "imitates(n, st.known)\|imitates(net, st.known)" "$U" | grep -qx 2 &&
		ok "Wi-Fi uplink: warns about an open network with the name of a saved protected one" || fail "Wi-Fi uplink: imitated network (got '$out')"
	[ "$(echo "$out" | sed -n 3p)" = "false|true|true|false|false" ] && ok "Wi-Fi uplink: the switch is remembered" || fail "Wi-Fi uplink: switch remembered (got '$out')"
else
	echo "skip Wi-Fi uplink: hide networks with a password (no node)"
fi
# 5 GHz networks are listed while 5 GHz is off, and connecting allows it (#148)
grep -q "n.band === '5' && (st.band5 || st.radio_5g)" "$U" && grep -q "Allow 5 GHz and connect" "$U" && grep -q "allow5(b) ? callBand5(1)" "$U" && ok "Wi-Fi uplink: 5 GHz networks listed, connecting allows 5 GHz" || fail "Wi-Fi uplink: 5 GHz networks"
# state of the VPN and of the updates: never more than the router knows (#146)
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const fs = require("fs"), _ = s => s, rpc = { declare: () => null };
		const vs = new Function("baseclass", "rpc", "_", fs.readFileSync(process.argv[1], "utf8"))({ extend: o => o }, rpc, _);
		const v = o => vs.summary(Object.assign({ action: "wireguard", configured: true, position: "on", up: true, handshake_age: 20, all_ipv4: true, all_ipv6: true }, o));
		const t = r => r.state + "/" + r.tone + "/" + r.text;
		console.log([v({}), v({ handshake_age: -1 }), v({ handshake_age: 900 }), v({ all_ipv4: false }), v({ up: false }), v({ up: false, position: "off" }), v({ configured: false }), vs.summary(null), v({ action: "none" }), v({ action: "none", up: false })].map(t).join("|"));
		const src = fs.readFileSync(process.argv[2], "utf8");
		const a = src.indexOf("updateState(upg, version) {"), b = src.indexOf("\n\t},", a);
		const helpers = src.slice(src.indexOf("function relKey"), src.indexOf("return view.extend"));
		const u = new Function("_", helpers + "return function " + src.slice(a, b) + "}")(_);
		/* the last one: the packages have that release already (apk upgrade, #234) */
		console.log([{}, { disabled: true, remote_version: "unknown" }, { remote_version: "unknown" }, { remote_version: "v1", update_available: false }, { remote_version: "v2", update_available: true }].map(x => u(x).text)
			.concat([u({ remote_version: "v25.12.7-mg1300.1-rc2", update_available: true }, "v25.12.7-mg1300.1-rc2").text,
				/* an image of openwrt-mango2: its release is no release of the packages */
				u({ remote_version: "v25.12.7-mango2.2", local_version: "v25.12.7-mango2.1", update_available: true }, "v25.12.7-mg1300.1-rc6").text]).join("|"));
		const pt = new Function("baseclass", "rpc", "L", "E", "_", fs.readFileSync(process.argv[3], "utf8"))({ extend: o => o }, rpc, {}, null, _);
		console.log([{ portal: true, url: "http://p.example/", direct: "https://login.example/", resolves: false }, { portal: true, url: "http://p.example/", direct: "https://login.example/", resolves: true },
			{ portal: true, url: "javascript:alert(1)", direct: "", resolves: true }, { portal: false }, {}].map(x => String(pt.pick(x))).join("|"));
	' "$R/travelwrt/vpnstate.js" "$H" "$R/travelwrt/portal.js")
	[ "$(echo "$out" | sed -n 1p)" = "up/ok/Protected|silent/warn/No answer from the server|up/warn/Protected|up/info/Connected|starting/warn/Starting…|off/info/Off|none/info/Not set up|none/info/Not set up|up/ok/Protected|off/info/Off" ] && ok "VPN state: protected only with a handshake and all traffic" || fail "VPN state (got '$out')"
	[ "$(echo "$out" | sed -n 2p)" = "Not checked for updates|Update check is off|Not checked for updates|Up to date|Update available|Up to date|Update available" ] && ok "start page: up to date only after a check; images of openwrt-mango2 announced" || fail "update state (got '$out')"
	[ "$(echo "$out" | sed -n 3p)" = "https://login.example/|http://p.example/|null|null|null" ] && ok "login page: the direct address when the name does not resolve, only http(s)" || fail "login page address (got '$out')"
else
	echo "skip VPN and update state (no node)"
fi
# VPN setup: the preview works without warnings, and gives the hint for internal domains (#130)
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const s = require("fs").readFileSync(process.argv[1], "utf8"), o = {};
		const E = (t, a, c) => [].concat(c || []).flat(9).join(" ");
		new Function("view", "rpc", "ui", "poll", "vs", "links", "E", "_", s.replace("return baseclass.extend(", "view.extend("))({ extend: x => Object.assign(o, x) }, { declare: () => null }, {}, {}, {}, {}, E, x => x);
		o.traffic = () => "";
		const r = { interface: "wg0", peers: [], addresses: [], warnings: [] };
		console.log([{ dns: ["10.0.0.1"], domains: [] }, { dns: ["10.0.0.1"], domains: ["corp.example"] }, { dns: ["9.9.9.9"] }].map(x => /VPN to your home or office/.test(o.preview(Object.assign({}, r, x)))).join("|"));
	' "$R/travelwrt/wgedit.js" 2>&1)
	[ "$out" = "true|false|false" ] && ok "VPN setup: preview without warnings, hint for internal domains" || fail "VPN setup: preview (got '$out')"
else
	echo "skip VPN setup preview (no node)"
fi
# links to the advanced pages (#129): every target is one the module knows
for p in $(sed -n "s/.*links\.more(\[\([^]]*\)\]).*/\1/p" "$R"/view/travelwrt/*.js | tr -d "' " | tr ',' '\n' | sort -u); do
	grep -q "'$p':" "$R/travelwrt/links.js" && ok "more settings: $p" || fail "more settings: $p is not in links.js"
done
grep -q "callScan().catch(() => callScan()).catch" "$U" && ok "Wi-Fi uplink: a scan call that timed out is asked once more, then shown as an error, not as an empty list" || fail "Wi-Fi uplink: scan errors"
# Wi-Fi uplink: details of the connected network (#131; needs Node.js)
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const src = require("fs").readFileSync(process.argv[1], "utf8");
		const a = src.indexOf("function since"), b = src.indexOf("function linkDetails");
		const _ = s => ({ format: (...v) => { let i = 0; return s.replace(/%[ds]/g, () => v[i++]); } });
		const f = new Function("_", src.slice(a, b) + "return since;")(_);
		console.log([f(42), f(600), f(7500)].join("|"));
	' "$U")
	[ "$out" = "42 s|10 min|2 h 5 min" ] && ok "Wi-Fi uplink: connected for, in s, min and h" || fail "Wi-Fi uplink: connected for (got '$out')"
else
	echo "skip Wi-Fi uplink connected for (no node)"
fi
grep -q "linkDetails(st.link)" "$U" && ok "Wi-Fi uplink: Now shows the connection details" || fail "Wi-Fi uplink: details in Now"
grep -q "trm_minquality" "$U" && grep -q '"travelmate"' "$ROOT/rootfs/usr/share/rpcd/acl.d/luci-app-travelwrt.json" && ok "Wi-Fi uplink: minimum signal allowed by the ACL" || fail "Wi-Fi uplink: minimum signal in the ACL"
grep -q "Not connected to any saved Wi-Fi" "$H" && ok "start page: points to the uplink page when no saved Wi-Fi connects" || fail "start page: hint for saved Wi-Fi"
# hotel login countdown (#136): keeps ticking once on the page, stops when the tile is replaced
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const src = require("fs").readFileSync(process.argv[1], "utf8");
		const a = src.indexOf("function countdown"), b = src.indexOf("\nfunction tile");
		const timers = [];
		const window = { setTimeout: f => timers.push(f) };
		const mk = () => ({ style: {}, textContent: "", isConnected: false });
		const E = (tag, attrs, kids) => mk();
		const _ = s => s;
		let now = 1000000; const D = { now: () => now };
		const countdown = new Function("E", "_", "window", "Date", src.slice(a, b) + "return countdown;")(E, _, window, D);
		const box = countdown(300, 300);
		const res = [];
		res.push(timers.length);                       // first tick before the box is on the page: still scheduled
		box.isConnected = true; now += 1000; timers.shift()();
		res.push(timers.length);                       // on the page: next tick scheduled
		box.isConnected = false; now += 1000; timers.shift()();
		res.push(timers.length);                       // replaced: stops
		console.log(res.join(","));
	' "$H")
	[ "$out" = "1,1,0" ] && ok "start page: countdown ticks once shown and stops when replaced" || fail "start page: countdown (got $out)"
else
	echo "skip countdown (no node)"
fi
# Wi-Fi uplink: iw's escaped network names decoded (#136)
if command -v node >/dev/null 2>&1; then
	out=$(node -e '
		const src = require("fs").readFileSync(process.argv[1], "utf8");
		const a = src.indexOf("function iwName"), b = src.indexOf("\n}\n", a) + 2;
		const iwName = new Function(src.slice(a, b) + "return iwName;")();
		const bs = String.fromCharCode(92);
		console.log([iwName("Caf" + bs + "xc3" + bs + "xa9"), iwName(bs + "x20Lobby" + bs + "x20"), iwName("a" + bs + "x5cb"),
			iwName("Plain"), iwName("bad" + bs + "xff"), iwName("G" + bs + "xc3" + bs + "xa4ste " + bs + "xf0" + bs + "x9f" + bs + "x93" + bs + "xb6")].join("|"));
	' "$U")
	bs=$(printf '\\')
	want="Café| Lobby |a${bs}b|Plain|bad${bs}xff|Gäste 📶"
	[ "$out" = "$want" ] && ok "Wi-Fi uplink: escaped names decoded (UTF-8, spaces, backslash; invalid left as is)" || fail "Wi-Fi uplink: names (got '$out')"
else
	echo "skip name decoding (no node)"
fi
# several access points of one name and band (#174): listed, each one connectable and pinned
grep -q "access points with this name" "$U" && grep -q "this.connectDialog(a, a.bssid)" "$U" && grep -q "pin ? callPin(res.id, pin, 1)" "$U" \
	&& ok "access points of one name listed, connect pins one (#174)" || fail "access point list (#174)"
grep -q "callPin(res.id, 'off', 1)" "$U" && ok "plain Connect unties a network tied to one access point" || fail "plain Connect unpin"
exit $FAIL
