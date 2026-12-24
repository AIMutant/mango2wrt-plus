// Drives LuCI in headless Chromium over the DevTools protocol, for tests/browser/run.sh.
// usage: IP=.. SID=.. DPORT=.. OUT=.. NAME=container node --experimental-websocket driver.js SCENARIO.js
const { spawn } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');
const BASE = 'http://' + process.env.IP, PORT = +process.env.DPORT;
const SID = process.env.SID;
const OUT = process.env.OUT;
const sleep = ms => new Promise(r => setTimeout(r, ms));
(async () => {
	fs.mkdirSync(OUT, { recursive: true, mode: 0o700 });
	const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'ui-'));
	const { execFileSync } = require('child_process');
	/* a command on the router */
	const sh = c => execFileSync('docker', ['exec', process.env.NAME, 'sh', '-c', c]).toString().trim();
	const chrome = spawn(process.env.CHROMIUM || 'chromium', ['--headless=new', '--no-sandbox', '--disable-gpu', '--hide-scrollbars', '--lang=en-US',
		`--remote-debugging-port=${PORT}`, `--user-data-dir=${prof}`, 'about:blank'], { stdio: 'ignore', detached: true });
	let failed = 0;
	try {
		for (let i = 0; i < 80; i++) { try { await fetch(`http://127.0.0.1:${PORT}/json/version`); break; } catch (e) { await sleep(250); } }
		const t = await (await fetch(`http://127.0.0.1:${PORT}/json/new?about:blank`, { method: 'PUT' })).json();
		const ws = new WebSocket(t.webSocketDebuggerUrl);
		await new Promise((ok, bad) => { ws.onopen = ok; ws.onerror = bad; });
		let id = 0; const wait = new Map(), errors = [], dialogs = [];
		const send = (method, params) => new Promise(ok => { const i = ++id; wait.set(i, ok); ws.send(JSON.stringify({ id: i, method, params: params || {} })); });
		ws.onmessage = m => {
			const d = JSON.parse(m.data);
			if (d.id && wait.has(d.id)) { wait.get(d.id)(d); wait.delete(d.id); }
			if (d.method === 'Runtime.exceptionThrown') errors.push(String(d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text).split('\n')[0]);
			if (d.method === 'Page.javascriptDialogOpening') { dialogs.push(d.params.message); send('Page.handleJavaScriptDialog', { accept: true }); }
		};
		await send('Runtime.enable'); await send('Page.enable'); await send('Network.enable');
		await send('Network.setCookie', { name: 'sysauth_http', value: SID, url: BASE, path: '/cgi-bin/luci/' });
		await send('Emulation.setDeviceMetricsOverride', { width: 1280, height: 900, deviceScaleFactor: 1, mobile: false });
		const ev = async expr => (await send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true })).result?.result?.value;
		const ready = async () => {
			let last = '', same = 0;
			for (let i = 0; i < 160; i++) {
				await sleep(250);
				const s = await ev(`(() => { const v = document.querySelector('#view'); if (!v || !v.children.length || v.querySelector('.spinning')) return ''; return String(v.innerHTML.length); })()`);
				if (s && s === last) { if (++same >= 6) return true; } else same = 0;
				last = s;
			}
			return false;
		};
		const api = {
			ev, ready, sleep, errors, dialogs, send, sh,
			go: async (p) => { await send('Page.navigate', { url: 'about:blank' }); await send('Page.navigate', { url: `${BASE}/cgi-bin/luci/${p}` }); await sleep(500); await ready(); },
			shot: async name => {
				const full = await ev('document.documentElement.scrollHeight');
				const png = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true, clip: { x: 0, y: 0, width: 1280, height: Math.min(full || 900, 2400), scale: 1 } });
				fs.writeFileSync(path.join(OUT, name + '.png'), Buffer.from(png.result.data, 'base64'));
			},
			check: (cond, what) => { console.log((cond ? 'ok   ' : 'FAIL ') + what); if (!cond) failed++; },
			/* visible text of the page */
			text: () => ev(`document.querySelector('#view') ? document.querySelector('#view').innerText : document.body.innerText`),
			/* the first visible button with this label, inside scope */
			click: async (label, scope) => { const r = await ev(`(() => { const b = [...document.querySelectorAll(${JSON.stringify((scope || '#view') + ' button')})].find(x => x.offsetParent && x.textContent.trim() === ${JSON.stringify(label)}); if (!b) return false; b.click(); return true; })()`); await sleep(400); return r; },
		};
		await require(path.resolve(process.argv[2]))(api);
		console.log(errors.length ? 'FAIL page errors: ' + [...new Set(errors)].join(' | ') : 'ok   no page errors');
		if (errors.length) failed++;
		ws.close();
	} finally {
		const gone = new Promise(r => chrome.once('exit', r));
		try { process.kill(-chrome.pid, 'SIGTERM'); } catch (e) { chrome.kill(); }
		await gone; await sleep(300);
		try { fs.rmSync(prof, { recursive: true, force: true, maxRetries: 10, retryDelay: 300 }); } catch (e) {}
	}
	process.exit(failed ? 1 : 0);
})().catch(e => { console.error(e); process.exit(2); });
