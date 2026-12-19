#!/usr/bin/env node
'use strict';
/*
 * Screenshots of the pages with made-up data only (#175): a small web server that renders the
 * Control Room page frame (header.ut, footer.ut) around a LuCI view, serves the static files of
 * this repository's rootfs/www over the LuCI files given in WWW, and answers every ubus call
 * from mock.js. Nothing here talks to a router; no real network, name or address can show up.
 *
 *   WWW=dir1:dir2 PORT=18090 node server.js
 *
 * Page addresses: /cgi-bin/luci/<path>?theme=dark|light|mono&mode=easy|advanced
 * Calls without a mock are answered empty and logged to stderr ("unmocked"), so they are seen.
 */
const http = require('http');
const fs = require('fs');
const path = require('path');
const url = require('url');
const mock = require('./mock.js');

const ROOT = path.resolve(__dirname, '../..');
const PORT = +(process.env.PORT || 18090);
const DIRS = [path.join(ROOT, 'rootfs/www')].concat((process.env.WWW || '').split(':').filter(Boolean));
const MENU = JSON.parse(fs.readFileSync(path.join(__dirname, 'menu.json'), 'utf8'));
const TYPES = { '.js': 'application/javascript', '.css': 'text/css', '.svg': 'image/svg+xml',
	'.png': 'image/png', '.json': 'application/json', '.html': 'text/html', '.gif': 'image/gif' };

function lookup(p) {
	let n = MENU;
	for (const part of p.split('/').filter(Boolean)) {
		n = n && n.children ? n.children[part] : null;
		if (!n) return null;
	}
	return n;
}

/* the node a path dispatches to: firstchild and alias followed, as LuCI's dispatcher does */
function resolve(p, depth) {
	const n = lookup(p);
	if (!n || depth > 8) return null;
	const a = n.action || {};
	if (a.type === 'alias') return resolve(a.path, depth + 1);
	if (a.type === 'firstchild') {
		const kids = Object.entries(n.children || {}).filter(([, c]) => c.title)
			.sort((x, y) => (x[1].order ?? 1000) - (y[1].order ?? 1000));
		return kids.length ? resolve(p + '/' + kids[0][0], depth + 1) : null;
	}
	return a.type === 'view' ? { path: p, node: n } : null;
}

function esc(s) { return String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]); }

function page(reqpath, q) {
	const r = resolve(reqpath, 0);
	if (!r) return null;
	const theme = q.theme || 'dark';
	const cr = theme === 'mono' ? 'mono' : 'color';
	const dark = theme === 'light' ? 'false' : 'true';
	const mode = q.mode === 'advanced' ? 'advanced' : 'easy';
	const env = {
		media: '/luci-static/controlroom', resource: '/luci-static/resources', scriptname: '/cgi-bin/luci',
		pathinfo: '/' + r.path, documentroot: '/www', requestpath: r.path.split('/'), dispatchpath: r.path.split('/'),
		pollinterval: 5, ubuspath: '/ubus/', sessionid: '00000000000000000000000000000000',
		token: '00000000000000000000000000000000', nodespec: r.node, apply_rollback: 90, apply_holdoff: 4,
		apply_timeout: 5, apply_display: 1.5, rollback_token: null
	};
	const v = mock.versions;
	return `<!DOCTYPE html>
<html lang="en" data-cr="${cr}" data-darkmode="${dark}">
<head>
<meta charset="utf-8">
<title>${esc(mock.hostname)} | ${esc(r.node.title || '')}</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link rel="stylesheet" href="/luci-static/controlroom/cascade.css">
<link rel="stylesheet" media="only screen and (max-device-width: 854px)" href="/luci-static/controlroom/mobile.css" />
<style>#indicators { visibility: hidden; }</style>
<script>try { localStorage.setItem('mg1300-mode', ${JSON.stringify(mode)}); } catch (e) {}</script>
<script src="/cgi-bin/luci/admin/translations/en"></script>
<script src="/luci-static/resources/cbi.js"></script>
</head>
<body class="lang_en ${esc(r.node.title || '')}" data-page="${esc(r.path.replace(/\//g, '-'))}">
<script src="/luci-static/resources/luci.js"></script>
<script>L = new LuCI(${JSON.stringify(env)});</script>
<header>
	<a class="brand" href="/">${esc(mock.hostname)}</a>
	<ul class="nav" id="topmenu" style="display:none"></ul>
	<a id="mg1300-mode" class="mg1300-mode pull-right" href="#" style="display:none"></a>
	<div id="indicators" class="pull-right" aria-live="polite"></div>
</header>
<div id="maincontent" class="container">
	<div id="tabmenu" style="display:none"></div>
	<div id="view">
		<div class="spinning">Loading view…</div>
		<script>L.require('ui').then(function(ui) { ui.instantiateView(${JSON.stringify(r.node.action.path)}); });</script>
	</div>
</div>
<footer>
	<span>Powered by <a href="#">LuCI openwrt-25.12 branch (${esc(v.luci)})</a> /
	<a href="#">openwrt-mango2 ${esc(v.mango2)}</a> (<a href="#">OpenWrt ${esc(v.openwrt)}</a>) /
	<a href="#">mango2wrt-plus ${esc(v.plus)}</a></span>
	<ul class="breadcrumb pull-right" id="modemenu" style="display:none"></ul>
</footer>
<script>
(function() {
	var easy = ${JSON.stringify(mode)} !== 'advanced';
	document.documentElement.setAttribute('data-mg1300-mode', easy ? 'easy' : 'advanced');
	L.require(easy ? 'menu-mg1300-easy' : 'menu-bootstrap');
	var a = document.getElementById('mg1300-mode');
	if (!a || easy) return;
	a.textContent = 'Easy view'; a.title = 'Show only the main pages'; a.style.display = '';
})();
</script>
</body>
</html>`;
}

/* file.list of a directory under /www: what the served directories hold there (dashboard cards) */
function list(args) {
	const p = String(args.path || '');
	if (!p.startsWith('/www/')) return { entries: [] };
	const seen = new Map();
	for (const d of DIRS) {
		const dir = path.join(d, p.slice(4));
		if (!dir.startsWith(d) || !fs.existsSync(dir)) continue;
		for (const name of fs.readdirSync(dir))
			if (!seen.has(name)) seen.set(name, { name, type: fs.statSync(path.join(dir, name)).isDirectory() ? 'directory' : 'file', size: 0, mode: 420 });
	}
	return { entries: [...seen.values()] };
}

function rpc(req, res, body) {
	let calls;
	try { calls = JSON.parse(body); } catch (e) { res.writeHead(400); return res.end(); }
	const one = c => {
		if (c.method === 'list') return { jsonrpc: '2.0', id: c.id, result: mock.list(c.params) };
		const [, obj, method, args] = c.params || [];
		const out = (obj === 'file' && method === 'list') ? list(args || {}) : mock.call(obj, method, args || {});
		if (out === undefined) {
			process.stderr.write(`unmocked ${obj}.${method} ${JSON.stringify(args || {})}\n`);
			return { jsonrpc: '2.0', id: c.id, result: [0, {}] };
		}
		return { jsonrpc: '2.0', id: c.id, result: out === null ? [0] : [0, out] };
	};
	const out = Array.isArray(calls) ? calls.map(one) : one(calls);
	res.writeHead(200, { 'Content-Type': 'application/json' });
	res.end(JSON.stringify(out));
}

http.createServer((req, res) => {
	const u = url.parse(req.url, true);
	const p = decodeURIComponent(u.pathname);
	if (req.method === 'POST' && p.startsWith('/ubus')) {
		let body = '';
		req.on('data', d => { body += d; });
		req.on('end', () => rpc(req, res, body));
		return;
	}
	if (p === '/cgi-bin/luci/admin/menu') {
		res.writeHead(200, { 'Content-Type': 'application/json' });
		return res.end(JSON.stringify(MENU));
	}
	if (p.startsWith('/cgi-bin/luci/admin/translations')) {
		res.writeHead(200, { 'Content-Type': 'application/javascript' });
		return res.end('');
	}
	if (p.startsWith('/cgi-bin/luci/')) {
		const html = page(p.slice('/cgi-bin/luci/'.length), u.query);
		res.writeHead(html ? 200 : 404, { 'Content-Type': 'text/html; charset=utf-8' });
		return res.end(html || 'no such page');
	}
	if (p.startsWith('/luci-static/')) {
		for (const d of DIRS) {
			const f = path.join(d, p);
			if (f.startsWith(d) && fs.existsSync(f) && fs.statSync(f).isFile()) {
				res.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream' });
				return fs.createReadStream(f).pipe(res);
			}
		}
		process.stderr.write(`missing ${p}\n`);
	}
	res.writeHead(404);
	res.end();
}).listen(PORT, '127.0.0.1', () => process.stderr.write(`screenshots server on 127.0.0.1:${PORT}\n`));
