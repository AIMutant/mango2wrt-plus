#!/bin/sh
# LuCI's E(), ui.showModal() and ui.addNotification() insert a single string as HTML (innerHTML);
# strings inside an array become text. Data from outside (Wi-Fi names from a scan, file names
# from a USB drive, release names, error messages) must therefore always go in as an array, or a
# network named "<img src=x onerror=...>" runs script in the admin's session (#137).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }

if ! command -v node >/dev/null 2>&1; then
	echo "skip HTML text check (no node)"
	exit 0
fi

check() { # files...: prints one line per suspicious call
	node - "$@" <<'EOF'
const fs = require('fs');
// data from outside: response objects and their fields, values read from them, formatted text
const DATA = /\.format\(|\b(res|st|f|n|net|data|err|errStr|v|k|up|ks)\.[A-Za-z_]|\b(localVer|remoteVer|publishedAt|errStr)\b|\.(ssid|name|error|warning|message|dir|bssid)\b/;
for (const file of process.argv.slice(2)) {
	const src = fs.readFileSync(file, 'utf8');
	const re = /\b(E|showModal|addNotification)\(/g;
	let m;
	while ((m = re.exec(src))) {
		let i = m.index + m[0].length, depth = 1, args = [], cur = '', q = null;
		for (; i < src.length && depth; i++) {
			const c = src[i];
			if (q) { cur += c; if (c === '\\') { cur += src[++i]; continue; } if (c === q) q = null; continue; }
			if (c === "'" || c === '"' || c === '`') { q = c; cur += c; continue; }
			if ('([{'.includes(c)) depth++;
			if (')]}'.includes(c)) { depth--; if (!depth) break; }
			if (c === ',' && depth === 1) { args.push(cur.trim()); cur = ''; continue; }
			cur += c;
		}
		args.push(cur.trim());
		let a;
		if (m[1] === 'E') a = /^\{/.test(args[1] || '') ? args[2] : args[1];
		else if (m[1] === 'showModal') a = args[0];
		else a = args[1];
		if (!a || /^\[/.test(a) || /^E\(/.test(a)) continue;
		if (/\.map\(/.test(a)) continue;            // builds an array of elements
		if (!DATA.test(a)) continue;
		const line = src.slice(0, m.index).split('\n').length;
		console.log(`${file}:${line}: ${a.replace(/\s+/g, ' ').slice(0, 100)}`);
	}
}
EOF
}

FILES=$(find "$ROOT/rootfs/www/luci-static/resources" -name '*.js' ! -name 'qrcode.js')
out=$(check $FILES)
if [ -z "$out" ]; then ok "pages: data from outside goes in as text, not HTML"; else
	fail "pages: data inserted as HTML"; echo "$out" | sed "s#$ROOT/##"
fi

# the check itself finds the pattern it is meant to find
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/bad.js" <<'EOF'
ui.showModal(_('Connect to %s').format(net.ssid), [ E('p', {}, 'x') ]);
E('td', { 'class': 'td' }, f.dir + '/' + f.name);
ui.addNotification(null, E('p', res.error), 'danger');
E('td', {}, [ f.name ]);
EOF
n=$(check "$T/bad.js" | wc -l)
[ "$n" = 3 ] && ok "HTML text check finds a name in a dialog title, a cell and a message" || fail "HTML text check (found $n of 3)"

exit $FAIL
