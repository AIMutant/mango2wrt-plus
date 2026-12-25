#!/usr/bin/env node
'use strict';
/*
 * Takes the screenshots listed in shots.json from server.js with headless Chromium (DevTools
 * protocol, no other tools). Needs node 20+ (run with --experimental-websocket on 20) and chromium.
 *
 *   node --experimental-websocket shoot.js OUTDIR [id ...]
 *
 * A shot: { id, path, theme, mode, width, height (minimum), mobile, before (JS run when the page
 * is ready), hover (selector the mouse rests on, for menus), maxHeight, marks: [[n, selector], ...] }. With marks a second picture <id>-marked.png gets a
 * numbered badge on each element, for docs/20-screens.md.
 */
const { spawn } = require('child_process');
const fs = require('fs');
const os = require('os');
const path = require('path');

const OUT = process.argv[2];
const ONLY = process.argv.slice(3);
const BASE = process.env.BASE || 'http://127.0.0.1:18090';
const CHROME = process.env.CHROME || 'chromium';
const PORT = 19222;
const RULE = [];
const SHOTS = JSON.parse(fs.readFileSync(path.join(__dirname, 'shots.json'), 'utf8'));
const sleep = ms => new Promise(r => setTimeout(r, ms));

/* a mark names an element by CSS, or by its visible text: "text:Saved networks" (headings first,
   then buttons and links, then field labels, then anything else) */
const BADGES = `(marks) => {
	const find = sel => {
		if (!sel.startsWith('text:')) return document.querySelector(sel);
		const want = sel.slice(5).toLowerCase();
		for (const q of ['h1, h2, h3, h4, legend', 'button, .btn, a', '.cbi-value-title, label, th', 'td, strong, b, span, div, p, summary']) {
			const text = e => e.textContent.replace(/^[^A-Za-z0-9]+/, '').trim().toLowerCase();
			const hits = [...document.querySelectorAll('#maincontent ' + q.split(', ').join(', #maincontent '))]
				.filter(e => e.offsetParent && text(e).startsWith(want) && text(e).length < want.length + 400)
				.sort((x, y) => text(x).length - text(y).length);
			if (hits.length) return hits[0];
		}
		return null;
	};
	for (const [n, sel] of marks) {
		const el = find(sel);
		if (!el) { console.warn('mark ' + n + ': no ' + sel); continue; }
		const r = el.getBoundingClientRect();
		const b = document.createElement('div');
		b.textContent = n;
		b.style.cssText = 'position:absolute;z-index:99999;left:' + Math.max(2, r.left + window.scrollX - 12) + 'px;top:' +
			Math.max(2, r.top + window.scrollY - 12) + 'px;width:24px;height:24px;border-radius:12px;background:#e8590c;' +
			'color:#fff;font:bold 14px/24px sans-serif;text-align:center;box-shadow:0 0 0 2px #fff;';
		document.body.appendChild(b);
		el.style.outline = '2px solid #e8590c';
		el.style.outlineOffset = '2px';
	}
}`;

async function cdp(wsurl) {
	const ws = new WebSocket(wsurl);
	await new Promise((ok, bad) => { ws.onopen = ok; ws.onerror = bad; });
	let id = 0;
	const wait = new Map();
	ws.onmessage = m => {
		const d = JSON.parse(m.data);
		if (d.id && wait.has(d.id)) { wait.get(d.id)(d); wait.delete(d.id); }
		if (d.method === 'Runtime.consoleAPICalled' && d.params.type === 'warning')
			process.stderr.write('  page: ' + d.params.args.map(a => a.value).join(' ') + '\n');
		if (d.method === 'Runtime.exceptionThrown')
			process.stderr.write('  page error: ' + JSON.stringify(d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text) + '\n');
	};
	const send = (method, params) => new Promise(ok => { const i = ++id; wait.set(i, ok); ws.send(JSON.stringify({ id: i, method, params: params || {} })); });
	const ev = async expr => (await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true })).result?.result?.value;
	return { ws, send, ev };
}

async function ready(ev) {
	// the view has replaced its spinner and nothing changed in the page for a while
	let last = '', same = 0;
	for (let i = 0; i < 120; i++) {
		await sleep(250);
		const s = await ev(`(() => { const v = document.querySelector('#view'); if (!v || v.querySelector('.spinning')) return ''; return String(document.body.innerHTML.length); })()`);
		if (s && s === last) { if (++same >= 6) return true; } else same = 0;
		last = s;
	}
	return false;
}

async function shoot(shot, marked) {
	const t = await (await fetch(`http://127.0.0.1:${PORT}/json/new?about:blank`, { method: 'PUT' })).json();
	const { ws, send, ev } = await cdp(t.webSocketDebuggerUrl);
	await send('Runtime.enable');
	await send('Page.enable');
	const w = shot.width || 1280, h = shot.height || 800;
	await send('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: 1, mobile: !!shot.mobile });
	const q = `theme=${shot.theme || 'dark'}&mode=${shot.mode || 'easy'}`;
	await send('Page.navigate', { url: `${BASE}/cgi-bin/luci/${shot.path}?${q}` });
	if (!await ready(ev)) process.stderr.write(`  ${shot.id}: page did not settle\n`);
	if (shot.before) { await ev(shot.before); await ready(ev); }
	/* button rule (#231): at most one main button (orange, filled) in a card; LuCI's own forms are left out */
	const twoMain = await ev(`(() => [...document.querySelectorAll('.travelwrt-tile, #maincontent .cbi-section, .modal')]
		.filter(c => !c.querySelector('.travelwrt-tile, .cbi-section') && c.closest('[id^="travelwrt"], .travelwrt-tile, .modal, #view > div'))
		.map(c => [...c.querySelectorAll('.cbi-button-action, .cbi-button-apply, .btn.primary')].filter(b => b.offsetParent && !b.closest('.cbi-page-actions')))
		.filter(l => l.length > 1).map(l => l.map(b => b.textContent.trim()).join(' + ')))()`);
	if (twoMain && twoMain.length) { process.stderr.write(`  ${shot.id}: two main buttons in one card: ${twoMain.join('; ')}\n`); RULE.push(shot.id); }
	if (marked) await ev(`(${BADGES})(${JSON.stringify(shot.marks)})`);
	await sleep(300);
	const full = await ev('Math.max(document.documentElement.scrollHeight, document.body.scrollHeight)');
	const height = Math.min(Math.max(h, full || h), shot.maxHeight || 2400);
	await send('Emulation.setDeviceMetricsOverride', { width: w, height, deviceScaleFactor: 1, mobile: !!shot.mobile });
	await sleep(400);
	if (shot.hover) {
		/* menus open on hover: the mouse over the element, as a person would */
		const at = await ev(`(() => { const r = document.querySelector(${JSON.stringify(shot.hover)}).getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; })()`);
		await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: at[0], y: at[1] });
		await sleep(500);
	}
	const png = await send('Page.captureScreenshot', { format: 'png', clip: { x: 0, y: 0, width: w, height, scale: 1 } });
	const file = path.join(OUT, shot.id + (marked ? '-marked' : '') + '.png');
	fs.writeFileSync(file, Buffer.from(png.result.data, 'base64'));
	process.stderr.write(`  ${path.basename(file)} ${w}x${height}\n`);
	ws.close();
	await fetch(`http://127.0.0.1:${PORT}/json/close/${t.id}`);
}

(async () => {
	fs.mkdirSync(OUT, { recursive: true });
	const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'shots-'));
	const chrome = spawn(CHROME, ['--headless=new', '--no-sandbox', '--disable-gpu', '--hide-scrollbars',
		'--no-first-run', '--lang=en-US', `--remote-debugging-port=${PORT}`, `--user-data-dir=${prof}`, 'about:blank'],
		{ stdio: 'ignore', detached: true });
	try {
		for (let i = 0; i < 60; i++) {
			try { await fetch(`http://127.0.0.1:${PORT}/json/version`); break; } catch (e) { await sleep(250); }
		}
		for (const shot of SHOTS) {
			if (ONLY.length && !ONLY.includes(shot.id)) continue;
			await shoot(shot, false);
			if (shot.marks && shot.marks.length) await shoot(shot, true);
		}
	} finally {
		/* the whole process group: its helpers write to the profile after the main process is gone */
		const gone = new Promise(r => chrome.once('exit', r));
		try { process.kill(-chrome.pid, 'SIGTERM'); } catch (e) { chrome.kill(); }
		await gone;
		await sleep(500);
		try { fs.rmSync(prof, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 }); } catch (e) { process.stderr.write(`left ${prof}\n`); }
	}
	if (RULE.length) { process.stderr.write(`button rule (#231) broken on: ${[...new Set(RULE)].join(', ')}\n`); process.exit(3); }
})().catch(e => { console.error(e); process.exit(1); });
