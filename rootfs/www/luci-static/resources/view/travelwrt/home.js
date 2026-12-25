'use strict';
'require view';
'require rpc';
'require ui';
'require uci';
'require fs';
'require poll';
'require network';
'require travelwrt.qrcode as qr';
'require travelwrt.vpnstate as vs';
'require travelwrt.profiles as profiles';
'require travelwrt.portal as portalpage';
'require travelwrt.links as links';
'require travelwrt.tools as tools';

/*
 * Start (#72): the page after the login. Big tiles for what matters on the road: internet,
 * the tunnels, the router's own Wi-Fi with a QR code, the devices, updates and restart. Everything else
 * is behind "Advanced view" (the full LuCI menu); the switch between the two only changes what
 * the menu shows, it is not an access control.
 * The title of every tile leads to the page behind it (#147); the tiles refresh on their own and
 * claim only what the router knows (#146).
 */

const callUplink = rpc.declare({ object: 'travelwrt-state', method: 'uplink', expect: { '': {} } });
const callUpgrade = rpc.declare({ object: 'gl-upgrade', method: 'status', expect: { '': {} } });
const callInfo = rpc.declare({ object: 'system', method: 'info', expect: { '': {} } });
const callReboot = rpc.declare({ object: 'system', method: 'reboot', expect: { result: 0 } });

const UPLINKS = [
	{ id: 'wan', label: _('cable') },
	{ id: 'tether_usb', label: _('phone (USB)') },
	{ id: 'trm_wwan', label: _('Wi-Fi') }
];

function setMode(mode) {
	try { window.localStorage.setItem('travelwrt-mode', mode); } catch (e) {}
}

/* time span in its two largest units */
function span(sec) {
	const s = Number(sec) || 0, d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
	return d ? _('%d d %d h').format(d, h) : (h ? _('%d h %d min').format(h, m) : _('%d min').format(m));
}

/* address, gateway and DNS of an uplink, one line each; empty values are left out */
function netDetails(net, link) {
	const v4 = net.getIPAddrs ? net.getIPAddrs() : [];
	const v6 = net.getIP6Addrs ? net.getIP6Addrs() : [];
	const dns = (net.getDNSAddrs ? net.getDNSAddrs() : []).concat(net.getDNS6Addrs ? net.getDNS6Addrs() : []);
	const dev = net.getL3Device ? net.getL3Device() : null;
	const wifi = link ? [link.signal != null ? link.signal + ' dBm' : '', link.band ? link.band + ' GHz' : ''].filter(Boolean).join(', ') : '';
	const up = net.getUptime ? net.getUptime() : 0;
	const rows = [
		[_('Signal'), wifi],
		[_('Connected for'), up ? span(up) : ''],
		[_('IP address'), v4.join(', ')],
		[_('IPv6'), v6.join(', ')],
		[_('Gateway'), net.getGatewayAddr ? net.getGatewayAddr() : ''],
		[_('DNS'), dns.filter((x, i, a) => a.indexOf(x) === i).join(', ')],
		[_('Device'), dev ? dev.getName() : '']
	].filter(r => r[1]);
	return rows.length ? E('table', { 'class': 'travelwrt-details' }, rows.map(r =>
		E('tr', {}, [E('td', {}, [r[0]]), E('td', {}, [r[1]])]))) : '';
}

/* the hotel login window as a countdown with a draining bar (#107); ticks every second */
function countdown(left, total) {
	const end = Date.now() + left * 1000;
	const txt = E('span', { 'class': 'cr-countdown' });
	const fill = E('div');
	const box = E('div', {}, [E('div', {}, [_('Login window open: '), txt]), E('div', { 'class': 'cr-countdown-bar' }, [fill])]);
	/* the first tick runs before the box is on the page: stop only once it was there and is gone
	   again, when the 10 s refresh replaced the tile (#136) */
	let shown = false;
	const tick = () => {
		if (box.isConnected) shown = true;
		else if (shown) return;
		const s = Math.max(0, Math.round((end - Date.now()) / 1000));
		txt.textContent = Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0');
		fill.style.width = Math.min(100, s / total * 100) + '%';
		if (s > 0) window.setTimeout(tick, 1000);
	};
	tick();
	return box;
}

/* monochrome icons in the colours of the theme instead of emoji, which look different on every
   system (#233): 24x24 outlines, drawn with currentColor */
const ICONS = {
	internet: ['M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18z', 'M3 12h18', 'M12 3c3 3 3 15 0 18', 'M12 3c-3 3-3 15 0 18'],
	vpn: ['M12 3l8 3v6c0 5-3.5 8-8 9c-4.5-1-8-4-8-9V6z', 'M9 12l2 2l4-4'],
	wifi: ['M2 9a15 15 0 0 1 20 0', 'M5.5 12.5a10 10 0 0 1 13 0', 'M9 16a5 5 0 0 1 6 0', 'M12 19.5h.01'],
	devices: ['M4 6h16v10H4z', 'M2 19h20', 'M9 16v3', 'M15 16v3'],
	router: ['M3 13h18v6H3z', 'M7 16h.01', 'M11 16h.01', 'M8 13l-2-6', 'M16 13l2-6'],
	diagnose: ['M3 12h4l3-7l4 14l3-7h4']
};
function icon(name) {
	const NS = 'http://www.w3.org/2000/svg';
	const svg = document.createElementNS(NS, 'svg');
	svg.setAttribute('viewBox', '0 0 24 24');
	svg.setAttribute('aria-hidden', 'true');
	svg.setAttribute('class', 'travelwrt-tile-icon');
	(ICONS[name] || []).forEach(d => {
		const p = document.createElementNS(NS, 'path');
		p.setAttribute('d', d);
		svg.appendChild(p);
	});
	return svg;
}

/* head: a switch at the right of the tile's head (#228) */
function tile(cls, ico, title, value, sub, actions, page, head) {
	/* a long value (address with port, two addresses) takes the whole width of the tile */
	(sub || []).forEach(n => n && n.querySelectorAll && n.querySelectorAll('.travelwrt-details tr').forEach(tr => {
		if (tr.children[1] && tr.children[1].textContent.length > 15) tr.classList.add('wide');
	}));
	return E('div', { 'class': 'travelwrt-tile ' + cls }, [
		E('div', { 'class': 'travelwrt-tile-head', 'style': 'display:flex;align-items:center;gap:.4em' }, [ico,
			page ? E('a', { 'href': L.url(page) }, [title, ' ›']) : E('span', {}, [title]),
			head ? E('span', { 'style': 'margin-left:auto' }, [head]) : '']),
		E('div', { 'class': 'travelwrt-tile-value' }, [value]),
		E('div', { 'class': 'travelwrt-tile-sub' }, sub || []),
		E('div', { 'class': 'travelwrt-tile-actions' }, actions || [])
	]);
}

const STYLE = `
.travelwrt-tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(min(100%, 330px), 1fr)); gap: 1em; margin: 1em 0; }
.travelwrt-tile { border: 1px solid rgba(128,128,128,.3); border-radius: .6em; padding: 1em 1.1em; background: rgba(128,128,128,.06); display: flex; flex-direction: column; gap: .5em; border-left-width: .4em; }
.travelwrt-tile.ok { border-left-color: #2e9d4f; }
.travelwrt-tile.warn { border-left-color: #d9922b; }
.travelwrt-tile.bad { border-left-color: #c8413b; }
.travelwrt-tile.info, .travelwrt-tile.neutral { border-left-color: rgba(128,128,128,.55); }
.travelwrt-tile-head { display: flex; align-items: center; gap: .5em; font-size: .95em; opacity: .8; text-transform: uppercase; letter-spacing: .04em; }
.travelwrt-tile-head a { color: inherit; padding: .3em 0; }
.travelwrt-tile-icon { width: 1.35em; height: 1.35em; flex: 0 0 auto; fill: none; stroke: currentColor; stroke-width: 1.8; stroke-linecap: round; stroke-linejoin: round; }
.travelwrt-tile-value { font-size: 1.45em; font-weight: 600; line-height: 1.25; }
.travelwrt-tile-sub { font-size: .95em; opacity: .85; }
.travelwrt-tile-sub > div { margin: .15em 0; }
.travelwrt-tile-actions { display: flex; flex-wrap: wrap; gap: .5em; margin-top: auto; padding-top: .4em; }
.travelwrt-tile-actions .btn { font-size: 1em; padding: .55em 1em; }
.travelwrt-qr { width: 9.5em; height: 9.5em; background: #fff; padding: .3em; border-radius: .3em; }
.travelwrt-qr svg { width: 100%; height: 100%; }
.travelwrt-wifi { display: flex; gap: 1em; align-items: center; flex-wrap: wrap; }
.travelwrt-key { font-family: monospace; font-size: 1.1em; }
.travelwrt-details { border-collapse: collapse; margin-top: .3em; font-size: .9em; }
.travelwrt-details td { padding: .1em .8em .1em 0; vertical-align: top; word-break: normal; overflow-wrap: break-word; }
.travelwrt-details td:first-child { opacity: .7; white-space: nowrap; word-break: normal; }
/* label above value (#233): a value never shares its line with a label that pushes it to wrap */
.travelwrt-details { display: grid; grid-template-columns: repeat(auto-fill, minmax(9em, 1fr)); gap: .5em 1em; }
.travelwrt-details tbody { display: contents; }
.travelwrt-details tr { display: flex; flex-direction: column; min-width: 0; }
.travelwrt-details tr.wide { grid-column: 1 / -1; }
.travelwrt-details td { display: block; padding: 0; }
.travelwrt-details td:first-child { font-size: .8em; text-transform: uppercase; letter-spacing: .04em; }
.travelwrt-details td + td { overflow-wrap: anywhere; }
.travelwrt-qr-fold > summary { cursor: pointer; margin-bottom: .4em; }
@media (min-width: 600px) { .travelwrt-qr-fold > summary { display: none; } }
/* on a phone Devices and Router are short rows: value and buttons (#233) */
@media (max-width: 599px) { .travelwrt-tile.compact .travelwrt-tile-sub { display: none; } }
.travelwrt-foot { display: flex; justify-content: space-between; flex-wrap: wrap; gap: .5em; margin-top: 1.5em; opacity: .85; }
`;

/* release tags by their numbers, a final release after its rcs: v25.12.7-mg1300.1-rc2 < v25.12.7-mg1300.1;
   other versions (test builds) count as different */
function relKey(v) {
	const m = /^v([0-9.]+)-(?:mg1300|travelwrt)\.([0-9]+)(?:-rc([0-9]+))?$/.exec(String(v || ''));
	if (!m) return null;
	const k = m[1].split('.').map(Number);
	if (k.length > 4) return null;
	while (k.length < 4) k.push(0);
	return k.concat([+m[2], m[3] ? +m[3] : 1e6]);
}
function newer(a, b) {
	if (!b) return true;
	const ka = relKey(a), kb = relKey(b);
	if (!ka || !kb) return String(a) !== String(b);
	for (let i = 0; i < ka.length; i++) if (ka[i] !== kb[i]) return ka[i] > kb[i];
	return false;
}

/* wide enough for the QR code to stay open; turning a phone to landscape opens it (the summary
   is hidden there, so it could not be opened by hand) */
const WIDE = (typeof window !== 'undefined' && window.matchMedia) ? window.matchMedia('(min-width: 600px)') : { matches: true, addEventListener() {} };
WIDE.addEventListener('change', ev => { if (ev.matches) document.querySelectorAll('.travelwrt-qr-fold').forEach(d => { d.open = true; }); });

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	loadInternet() {
		return Promise.all([
			network.getNetworks(),
			Promise.all(UPLINKS.map(u => L.resolveDefault(fs.read('/var/run/mwan3track/' + u.id + '/STATUS'), ''))),
			L.resolveDefault(callUplink(), {})
		]);
	},

	loadRouter() {
		/* the version of this image's packages: after "apk upgrade" newer than the image (#230) */
		return Promise.all([L.resolveDefault(callUpgrade(), {}), L.resolveDefault(callInfo(), {}),
			L.resolveDefault(fs.read('/usr/share/travelwrt/version/luci-app-travelwrt.version'), '')]);
	},

	load() {
		return Promise.all([
			this.loadInternet(),
			vs.load(),
			L.resolveDefault(uci.load('wireless'), null),
			L.resolveDefault(network.getWifiNetworks(), []),
			L.resolveDefault(tools.clients(), {}),
			this.loadRouter(),
			profiles.list()
		]);
	},

	internetTile(nets, states, up) {
		const byName = {};
		nets.forEach(n => { byName[n.getName()] = n; });
		const rows = UPLINKS.map((u, i) => ({ u: u, net: byName[u.id], state: String(states[i] || '').trim() }))
			.filter(r => r.net && r.net.isUp());
		/* Travelmate's own check of the Wi-Fi uplink: "net cp '<domain>'" = login page (captive
		   portal), "net nok" = no internet (#85); mwan3 may still call it online for a moment */
		const trm = String(up.status || '');
		const portal = /net cp/.test(trm), nok = /net nok/.test(trm);
		const working = rows.find(r => r.state !== 'offline' && r.state !== 'disconnecting' &&
			!(r.u.id === 'trm_wwan' && (portal || nok)));
		const page = 'admin/travel/uplink';
		const go = E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': L.url('admin/travel/uplink') }, [_('Connect to a Wi-Fi')]);
		if (!rows.length) {
			/* saved Wi-Fi networks, none connected: the uplink page says why (#124) */
			const saved = (up.known || []).filter(k => k.enabled).length;
			return tile('bad', icon('internet'), _('Internet'), _('No internet'), [
				E('div', {}, [_('Plug in a cable, share the phone\'s internet over USB, or connect to a Wi-Fi.')]),
				up.enabled && saved ? E('div', {}, [_('Not connected to any saved Wi-Fi. They may be out of range or too weak. See the page Wi-Fi uplink for details.')]) : ''
			], [go], page);
		}
		const wifi = rows.find(r => r.u.id === 'trm_wwan');
		if (!working && portal && wifi) {
			const m = trm.match(/net cp '([^']*)'/);
			return tile('warn', icon('internet'), _('Internet'), _('Login needed'), [
				E('div', {}, [up.ssid ? _('The Wi-Fi "%s" requires a login, as is common in hotels, trains and airports.').format(up.ssid) : _('This Wi-Fi requires a login, as is common in hotels, trains and airports.')]),
				E('div', {}, [_('Open the login page on your phone or laptop and log in. If the VPN is on, tap "Hotel login" on the VPN tile first.')]),
				m && m[1] ? E('div', {}, [_('Login page: %s').format(m[1])]) : '',
				netDetails(wifi.net, up.link)
			], [
				portalpage.link(),
				E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/travel/uplink') }, [_('Other Wi-Fi')])
			], page);
		}
		if (!working)
			return tile('warn', icon('internet'), _('Internet'), _('Connected, but no internet'), [
				E('div', {}, [_('This network may require a login. Open any website on your phone or laptop to see the login page.')]),
				E('div', {}, [E('a', { 'href': L.url('admin/travel/diagnose') }, [_('Find the problem')])]),
				netDetails(rows[0].net, rows[0] === wifi ? up.link : null)
			], wifi ? [portalpage.link(), go] : [go], page);
		const viaWifi = working.u.id === 'trm_wwan';
		const via = viaWifi && up.ssid ? _('Wi-Fi "%s"').format(up.ssid) : working.u.label;
		const spare = rows.filter(r => r !== working && r.state === 'online').map(r => r.u.label);
		return tile('ok', icon('internet'), _('Internet'), _('Online'), [
			E('div', {}, [_('via %s').format(via)]),
			netDetails(working.net, viaWifi ? up.link : null),
			spare.length ? E('div', {}, [_('Also ready: %s').format(spare.join(', '))]) : ''
		], [E('a', { 'class': 'btn cbi-button', 'href': L.url(page) }, [viaWifi ? _('Other Wi-Fi') : _('Connect to a Wi-Fi')])], viaWifi ? page : 'admin/network/network');
	},

	/* the profiles chosen for the start page (#283): name (to its tab), state and on/off */
	profileList(st) {
		const shown = ((st && st.profiles) || []).filter(p => p.start && p.configured);
		if (!shown.length) return '';
		return E('table', { 'class': 'travelwrt-profiles', 'style': 'width:100%' }, shown.map(p => E('tr', {}, [
			E('td', {}, [E('a', { 'href': profiles.link(p) }, [p.name]), p.name === profiles.NAMES[p.type] ? '' : E('small', {}, [' ', profiles.NAMES[p.type] || p.type])]),
			E('td', {}, [profiles.stateText(p)]),
			E('td', { 'style': 'text-align:right' }, [profiles.toggle(p, () => this.refreshVpn())])
		])));
	},

	vpnTile(v, st) {
		const page = 'admin/travel/tunnels';
		const list = this.profileList(st);
		const s = vs.summary(v), ks = (v && v.killswitch) || {};
		if (!v)
			return tile('warn', icon('vpn'), _('Tunnels'), _('Unknown'), [E('div', {}, [_('The router did not answer. Trying again.')])], [], page);
		if (s.state === 'none')
			return tile('info', icon('vpn'), _('Tunnels'), s.text, [E('div', {}, [_('Add the WireGuard configuration from your VPN provider. You can then turn the VPN on and off with the slide switch.')]), list],
				[E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': L.url(page) }, [_('Set up VPN')])], page);
		const actions = vs.buttons(v, () => this.refreshVpn());
		const open = ks.state === 'open' ? countdown(ks.open_left, Math.max(300, Math.ceil(ks.open_left / 300) * 300)) : '';
		const kill = E('div', {}, [E('a', { 'href': L.url(page) + '#switch' }, [_('Kill switch')]), ': ' + vs.killText(ks)]);
		const sub = [];
		if (s.state === 'silent')
			sub.push(_('The VPN is on, but the server has not answered yet. Check the internet connection above and the VPN configuration.'));
		else if (s.state === 'up') {
			sub.push(vs.traffic(v));
			if (s.quiet) sub.push(_('The server has not answered for a while. The VPN is either idle or the server cannot be reached.'));
		} else if (s.state === 'starting')
			sub.push(ks.state === 'blocking' ? _('Your devices have no internet access until the VPN is connected.') : _('Waiting for the internet.'));
		else if (v.has_switch === false)
			sub.push(_('Turn it on here.'));
		else if (v.action !== 'wireguard')
			sub.push(_('Turn the VPN on here. The slide switch is set to a different function (see Tunnels ➔ Switch & kill switch).'));
		else if (v.override)
			sub.push(_('Your devices use the internet without the VPN.'));
		else
			sub.push(_('Push the slide switch on the side of the router to turn it on.'));
		if (v.has_switch === false) {
			if (v.override) sub.push(_('Turned %s here.').format(v.position === 'on' ? _('on') : _('off')));
		} else if (v.override && v.position === v['switch'])
			sub.push(_('Turned %s here, also for Travelmate. This applies until you move the slide switch or restart the router.').format(v.position === 'on' ? _('on') : _('off')));
		else if (v.override)
			sub.push(_('Turned %s here, although the slide switch is %s. This applies until you move the slide switch or restart the router.').format(
				v.position === 'on' ? _('on') : _('off'), v['switch'] === 'on' ? _('on') : (v['switch'] === 'off' ? _('off') : _('unknown'))));
		const details = v.up ? E('table', { 'class': 'travelwrt-details' }, [
			v.server ? [_('Server'), v.server] : null,
			(v.proto || 'wireguard') === 'wireguard' ? [_('Last handshake'), vs.age(v.handshake_age)] : ['', ''],
			[_('Received / sent'), vs.bytes(v.rx_bytes) + ' / ' + vs.bytes(v.tx_bytes)]
		].filter(Boolean).map(r => E('tr', {}, [E('td', {}, [r[0]]), E('td', {}, [r[1]])]))) : '';
		return tile(s.tone, icon('vpn'), _('Tunnels'), s.state === 'starting' ? E('span', { 'class': 'cr-blink' }, [s.text]) : s.text,
			sub.map(t => E('div', {}, [t])).concat([details, open, kill, list]), actions, page, vs.power(v, () => this.refreshVpn()));
	},

	wifiTile(radios) {
		const aps = uci.sections('wireless', 'wifi-iface').filter(s => s.mode === 'ap' && s.network === 'lan' && s.disabled !== '1');
		const setup = E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/travel/wifi') }, [_('Change')]);
		if (!aps.length)
			return tile('bad', icon('wifi'), _('My Wi-Fi'), _('Off'), [], [setup], 'admin/travel/wifi');
		const names = aps.map(s => s.ssid).filter((x, i, a) => x && a.indexOf(x) === i);
		const ap = aps.find(s => s.key) || aps[0];
		const keyEl = E('span', { 'class': 'travelwrt-key' }, ['••••••••']);
		const qrBox = E('div', { 'class': 'travelwrt-qr', 'title': _('Scan with the phone camera to join') });
		try { qrBox.appendChild(qr.svg(qr.wifiText(ap.ssid, ap.key, ap.encryption, ap.hidden === '1'))); } catch (e) { qrBox.style.display = 'none'; }
		const show = E('button', { 'class': 'btn cbi-button', 'click': ev => {
			const shown = keyEl.textContent !== '••••••••';
			keyEl.textContent = shown ? '••••••••' : (ap.key || _('no password'));
			ev.target.textContent = shown ? _('Show password') : _('Hide password');
		} }, [_('Show password')]);
		const air = (radios || []).filter(w => w.getMode() === 'ap' && w.getChannel()).map(w =>
			E('div', {}, [_('%s GHz: channel %s').format(Number(w.getFrequency()) < 3 ? '2.4' : '5', w.getChannel())]));
		const ENC = { 'none': _('open'), 'owe': 'OWE', 'psk': 'WPA', 'psk2': 'WPA2', 'psk-mixed': 'WPA/WPA2', 'sae': 'WPA3', 'sae-mixed': 'WPA2/WPA3' };
		const enc = String(ap.encryption || 'none').split('+')[0];
		return tile(ap.key ? 'ok' : 'warn', icon('wifi'), _('My Wi-Fi'), names.join(' / '), [
			/* on a phone the code is folded: it is for another phone (#233) */
			E('div', { 'class': 'travelwrt-wifi' }, [E('details', { 'class': 'travelwrt-qr-fold', 'open': WIDE.matches ? '' : null }, [
				E('summary', {}, [_('QR code for another phone')]), qrBox]), E('div', {}, [
				E('div', {}, [_('Password: '), keyEl]),
				E('div', {}, [_('Security: %s').format(ENC[enc] || enc)])
			].concat(air, [
				E('div', {}, [_('Scan the code with the phone camera to join.')])
			]))])
		], [show, setup], 'admin/travel/wifi');
	},

	/* the uplink uses the router's own address range (#169): connected, and nothing works */
	conflictBox(l) {
		const c = l && l.conflict;
		return E('div', {}, [c ? E('div', { 'class': 'alert-message warning' }, [
			E('h4', {}, [_('Address conflict')]),
			E('p', {}, [_('%s uses the same address range (%s) as %s. The connection will not work reliably until one of them is changed.').format(tools.networkName(c.uplink), c.range, tools.networkName(c.network))]),
			E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': L.url('admin/travel/more') + '#travelwrt-x-lan' }, [_('Choose another range')])
		]) : '']);
	},

	/* only devices that are connected now (#160) */
	devicesTile(clients) {
		const list = (clients.clients || []).filter(c => c.connected);
		return tile('neutral compact', icon('devices'), _('Devices'), list.length === 1 ? _('1 device') : _('%d devices').format(list.length), [
			list.length ? E('table', { 'class': 'travelwrt-details' }, list.slice(0, 6).map(l =>
				E('tr', {}, [E('td', {}, [l.name || _('no name')]), E('td', {}, [l.ip || ''])]))) : '',
			list.length > 6 ? E('div', {}, [_('and %d more').format(list.length - 6)]) : ''
		], [E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/travel/devices') }, [_('Names, block')]),
			E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/dashboard') }, [_('Traffic')])], 'admin/travel/devices');
	},

	/* "up to date" only after a check (#146). The check compares with the image; after "apk upgrade"
	   the packages may be that release already: then there is nothing to announce (#234, was the footer's) */
	updateState(upg, version) {
		/* packages of a test build (no release tag), or images of openwrt-mango2 (vX.Y.Z-mango2.N, not
		   the release of the packages): the check's own answer against the image counts */
		if (upg && upg.update_available === true && newer(upg.remote_version, relKey(version) && relKey(upg.remote_version) ? version : upg.local_version)) return { tone: 'warn', text: _('Update available') };
		if (upg && (upg.disabled || upg.online_upgrade === false)) return { tone: 'info', text: _('Update check is off') };
		if (!upg || !upg.remote_version || upg.remote_version === 'unknown') return { tone: 'info', text: _('Not checked for updates') };
		return { tone: 'ok', text: _('Up to date') };
	},

	routerTile([upg, info, pkgver]) {
		const reboot = E('button', { 'class': 'btn cbi-button cbi-button-negative', 'click': ui.createHandlerFn(this, () => {
			if (!confirm(_('Restart the router now? Internet and Wi-Fi will be unavailable for about a minute.'))) return;
			return callReboot().then(() => ui.showModal(_('Restarting…'), [E('p', { 'class': 'spinning' }, [_('The router is restarting. Reload this page in about a minute.')])]));
		}) }, [_('Restart')]);
		/* without the online upgrade (another router than the GL-MG1300): OpenWrt's own flash page */
		const ota = !!upg.local_version;
		const page = ota ? 'admin/system/gl-upgrade' : 'admin/system/flash';
		const update = E('a', { 'class': 'btn cbi-button', 'href': L.url(page) }, [_('Updates')]);
		const image = ota ? String(upg.local_version) : '';
		const version = String(pkgver || '').trim() || image;
		const st = ota ? this.updateState(upg, version) : { tone: 'ok', text: _('apk upgrade for packages') };
		/* a newer release: Updates is the main thing of the tile (#231) */
		if (st.tone === 'warn') update.classList.add('cbi-button-action');
		const checked = Number(upg.checked_at) > 0 && Number(info.localtime) > 0 ? new Date(upg.checked_at * 1000).toLocaleString() : '';
		return tile(st.tone + ' compact', icon('router'), _('Router'), st.text, [
			version ? E('div', {}, [_('Version %s').format(version)]) : '',
			image && version.replace(/^v/, '') !== image.replace(/^v/, '') ? E('div', { 'style': 'opacity:.75' }, [_('Image %s').format(image)]) : '',
			st.tone === 'warn' && upg.remote_version ? E('div', {}, [_('New: %s').format(upg.remote_version)]) : '',
			checked ? E('div', {}, [_('Last check: %s').format(checked)]) : '',
			info.uptime ? E('div', {}, [_('Running for %s').format(span(info.uptime))]) : ''
		], [update, reboot], page);
	},

	/* the sixth tile (#233): when something does not work, the way to find out why */
	diagnoseTile() {
		const page = 'admin/travel/diagnose';
		return tile('neutral', icon('diagnose'), _('Diagnose'), _('Something not working?'), [
			E('div', {}, [_('Checks the connection to the internet step by step and shows where the problem is. No settings are changed.')])
		], [E('a', { 'class': 'btn cbi-button', 'href': L.url(page) }, [_('Check now')])], page);
	},

	/* replace a tile only when something on it changed, so that a click or the focus is not lost */
	put(id, node) {
		node.id = id;
		const old = document.getElementById(id);
		if (old && !old.isEqualNode(node)) old.replaceWith(node);
		return node;
	},

	refreshVpn() {
		return Promise.all([vs.load(), profiles.list()]).then(([v, st]) => { this.put('travelwrt-vpn-tile', this.vpnTile(v, st)); });
	},

	refreshInternet() {
		return L.resolveDefault(network.flushCache(), null).then(() => this.loadInternet())
			.then(d => { this.put('travelwrt-internet-tile', this.internetTile(...d)); }).catch(() => {});
	},

	render([internet, vpn, , radios, clients, router, tunnels]) {
		poll.add(() => this.refreshVpn(), 10);
		poll.add(() => this.refreshInternet(), 15);
		poll.add(() => L.resolveDefault(tools.clients(), null).then(c => { if (c) this.put('travelwrt-devices-tile', this.devicesTile(c)); }), 30);
		/* the address conflict: rare, so the page does not wait for this check */
		const conflict = () => L.resolveDefault(tools.lan(), null).then(l => { if (l) this.put('travelwrt-conflict', this.conflictBox(l)); });
		conflict();
		poll.add(conflict, 60);
		poll.add(() => this.loadRouter().then(d => { this.put('travelwrt-router-tile', this.routerTile(d)); }), 60);
		return E('div', {}, [
			E('style', {}, [STYLE]),
			E('h2', {}, [_('Start')]),
			this.put('travelwrt-conflict', this.conflictBox(null)),
			E('div', { 'class': 'travelwrt-tiles' }, [
				this.put('travelwrt-internet-tile', this.internetTile(...internet)),
				this.put('travelwrt-vpn-tile', this.vpnTile(vpn, tunnels)),
				this.wifiTile(radios),
				this.put('travelwrt-devices-tile', this.devicesTile(clients)),
				this.put('travelwrt-router-tile', this.routerTile(router)),
				this.diagnoseTile()
			]),
			links.more(['admin/network/network', 'admin/network/mwan3', 'admin/network/wireless', 'admin/network/dhcp']),
			E('div', { 'class': 'travelwrt-foot' }, [
				E('span', {}, [_('All other settings, for advanced users: ')]),
				E('a', { 'href': '#', 'click': ev => {
					ev.preventDefault();
					setMode('advanced');
					/* the dashboard comes with travelwrt-mango2; without it LuCI's status page */
					ui.menu.load().then(tree => {
						const dash = tree && tree.children && tree.children.admin && tree.children.admin.children && tree.children.admin.children.dashboard;
						location.href = L.url(dash ? 'admin/dashboard' : 'admin/status/overview');
					}, () => { location.href = L.url('admin/status/overview'); });
				} }, [_('Advanced view (full menu)')])
			])
		]);
	}
});
