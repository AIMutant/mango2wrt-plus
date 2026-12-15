'use strict';
'require view';
'require rpc';
'require ui';
'require uci';
'require fs';
'require poll';
'require network';
'require mg1300.qrcode as qr';

/*
 * Start (#72): the page after the login. Big tiles for what matters on the road: internet,
 * VPN, the router's own Wi-Fi with a QR code, the devices, updates and restart. Everything else
 * is behind "Advanced view" (the full LuCI menu); the switch between the two only changes what
 * the menu shows, it is not an access control.
 */

const callVpn = rpc.declare({ object: 'mg1300', method: 'vpn', expect: { '': {} } });
const callKill = rpc.declare({ object: 'mg1300', method: 'killswitch', params: ['action', 'minutes'], expect: { '': {} } });
const callUplink = rpc.declare({ object: 'mg1300-uplink', method: 'status', expect: { '': {} } });
const callLeases = rpc.declare({ object: 'luci-rpc', method: 'getDHCPLeases', expect: { '': {} } });
const callUpgrade = rpc.declare({ object: 'gl-upgrade', method: 'status', expect: { '': {} } });
const callReboot = rpc.declare({ object: 'system', method: 'reboot', expect: { result: 0 } });

const UPLINKS = [
	{ id: 'wan', label: _('cable') },
	{ id: 'tether_usb', label: _('phone (USB)') },
	{ id: 'trm_wwan', label: _('Wi-Fi') }
];

function setMode(mode) {
	try { window.localStorage.setItem('mg1300-mode', mode); } catch (e) {}
}

/* address, gateway and DNS of an uplink, one line each; empty values are left out */
function netDetails(net) {
	const v4 = net.getIPAddrs ? net.getIPAddrs() : [];
	const v6 = net.getIP6Addrs ? net.getIP6Addrs() : [];
	const dns = (net.getDNSAddrs ? net.getDNSAddrs() : []).concat(net.getDNS6Addrs ? net.getDNS6Addrs() : []);
	const dev = net.getL3Device ? net.getL3Device() : null;
	const rows = [
		[_('IP address'), v4.join(', ')],
		[_('IPv6'), v6.join(', ')],
		[_('Gateway'), net.getGatewayAddr ? net.getGatewayAddr() : ''],
		[_('DNS'), dns.filter((x, i, a) => a.indexOf(x) === i).join(', ')],
		[_('Device'), dev ? dev.getName() : '']
	].filter(r => r[1]);
	return rows.length ? E('table', { 'class': 'mg1300-details' }, rows.map(r =>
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

function tile(cls, icon, title, value, sub, actions) {
	return E('div', { 'class': 'mg1300-tile ' + cls }, [
		E('div', { 'class': 'mg1300-tile-head' }, [E('span', { 'class': 'mg1300-tile-icon', 'aria-hidden': 'true' }, [icon]), E('span', {}, [title])]),
		E('div', { 'class': 'mg1300-tile-value' }, [value]),
		E('div', { 'class': 'mg1300-tile-sub' }, sub || []),
		E('div', { 'class': 'mg1300-tile-actions' }, actions || [])
	]);
}

const STYLE = `
.mg1300-tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(17em, 1fr)); gap: 1em; margin: 1em 0; }
.mg1300-tile { border: 1px solid rgba(128,128,128,.3); border-radius: .6em; padding: 1em 1.1em; background: rgba(128,128,128,.06); display: flex; flex-direction: column; gap: .5em; border-left-width: .4em; }
.mg1300-tile.ok { border-left-color: #2e9d4f; }
.mg1300-tile.warn { border-left-color: #d9922b; }
.mg1300-tile.bad { border-left-color: #c8413b; }
.mg1300-tile.info { border-left-color: #3b82c8; }
.mg1300-tile-head { display: flex; align-items: center; gap: .5em; font-size: .95em; opacity: .8; text-transform: uppercase; letter-spacing: .04em; }
.mg1300-tile-icon { font-size: 1.4em; }
.mg1300-tile-value { font-size: 1.45em; font-weight: 600; line-height: 1.25; }
.mg1300-tile-sub { font-size: .95em; opacity: .85; }
.mg1300-tile-sub > div { margin: .15em 0; }
.mg1300-tile-actions { display: flex; flex-wrap: wrap; gap: .5em; margin-top: auto; padding-top: .4em; }
.mg1300-tile-actions .btn { font-size: 1em; padding: .55em 1em; }
.mg1300-qr { width: 9.5em; height: 9.5em; background: #fff; padding: .3em; border-radius: .3em; }
.mg1300-qr svg { width: 100%; height: 100%; }
.mg1300-wifi { display: flex; gap: 1em; align-items: center; flex-wrap: wrap; }
.mg1300-key { font-family: monospace; font-size: 1.1em; }
.mg1300-details { border-collapse: collapse; margin-top: .3em; font-size: .9em; }
.mg1300-details td { padding: .1em .8em .1em 0; vertical-align: top; word-break: break-all; }
.mg1300-details td:first-child { opacity: .7; white-space: nowrap; word-break: normal; }
.mg1300-foot { display: flex; justify-content: space-between; flex-wrap: wrap; gap: .5em; margin-top: 1.5em; opacity: .85; }
`;

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		return Promise.all([
			L.resolveDefault(callVpn(), {}),
			L.resolveDefault(callUplink(), {}),
			network.getNetworks(),
			Promise.all(UPLINKS.map(u => L.resolveDefault(fs.read('/var/run/mwan3track/' + u.id + '/STATUS'), ''))),
			L.resolveDefault(uci.load('wireless'), null),
			L.resolveDefault(callLeases(), {}),
			L.resolveDefault(callUpgrade(), {})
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
		const go = E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': L.url('admin/network/mg1300-uplink') }, [_('Connect to a Wi-Fi')]);
		if (!rows.length) {
			/* saved Wi-Fi networks, none connected: the uplink page says why (#124) */
			const saved = (up.known || []).filter(k => k.enabled).length;
			return tile('bad', '🌐', _('Internet'), _('No internet'), [
				E('div', {}, [_('Plug in a cable, share the phone\'s internet over USB, or connect to a Wi-Fi.')]),
				up.enabled && saved ? E('div', {}, [_('No saved Wi-Fi is connected: out of range or too weak. The Wi-Fi uplink page shows which, and why.')]) : ''
			], [go]);
		}
		const wifi = rows.find(r => r.u.id === 'trm_wwan');
		if (!working && portal && wifi) {
			const m = trm.match(/net cp '([^']*)'/);
			return tile('warn', '🌐', _('Internet'), _('Login needed'), [
				E('div', {}, [up.ssid ? _('The Wi-Fi "%s" wants a login (hotel, train, airport).').format(up.ssid) : _('This Wi-Fi wants a login (hotel, train, airport).')]),
				E('div', {}, [_('Open the login page on your phone or laptop and log in. With the VPN switch on, tap "Hotel login" on the VPN tile first.')]),
				m && m[1] ? E('div', {}, [_('Login page: %s').format(m[1])]) : '',
				netDetails(wifi.net)
			], [
				E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': 'http://neverssl.com/', 'target': '_blank', 'rel': 'noreferrer' }, [_('Open the login page')]),
				E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/network/mg1300-uplink') }, [_('Other Wi-Fi')])
			]);
		}
		if (!working)
			return tile('warn', '🌐', _('Internet'), _('Connected, but no internet'), [E('div', {}, [_('Maybe a login page (hotel, airport): open any website on your phone or laptop.')]), netDetails(rows[0].net)], [go]);
		const via = working.u.id === 'trm_wwan' && up.ssid ? _('Wi-Fi "%s"').format(up.ssid) : working.u.label;
		return tile('ok', '🌐', _('Internet'), _('Online'), [E('div', {}, [_('via %s').format(via)]), netDetails(working.net)], [go]);
	},

	vpnTile(v) {
		const ks = v.killswitch || {};
		const actions = [];
		if (ks.state === 'blocking' || ks.state === 'pending')
			actions.push(E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, () => callKill('open', 5).then(() => location.reload())) }, [_('Hotel login (5 min)')]));
		else if (ks.state === 'open')
			actions.push(E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, () => callKill('close', 0).then(() => location.reload())) }, [_('Protect again now')]));
		if (v.action !== 'wireguard' || !v.configured)
			return tile('info', '🛡', _('VPN'), _('Not set up'), [E('div', {}, [_('Paste the WireGuard configuration of your VPN provider; then the slide switch turns it on and off.')])],
				[E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': L.url('admin/system/mg1300-vpn') }, [_('Set up VPN')])]);
		if (v.up)
			return tile('ok', '🛡', _('VPN'), _('Protected'), [E('div', {}, [_('Everything goes through the tunnel.')]),
				ks.state === 'open' ? countdown(ks.open_left, Math.max(300, Math.ceil(ks.open_left / 300) * 300)) : ''], actions);
		if (v.position === 'on')
			return tile('warn', '🛡', _('VPN'), E('span', { 'class': 'cr-blink' }, [_('Starting…')]), [E('div', {}, [
				ks.state === 'blocking' ? _('Your devices wait for the tunnel and have no internet until then.') : _('Waiting for the internet.')
			]), ks.state === 'open' ? countdown(ks.open_left, Math.max(300, Math.ceil(ks.open_left / 300) * 300)) : ''], actions);
		return tile('info', '🛡', _('VPN'), _('Off'), [E('div', {}, [_('Push the slide switch on the side of the router to turn it on.')])], actions);
	},

	wifiTile() {
		const aps = uci.sections('wireless', 'wifi-iface').filter(s => s.mode === 'ap' && s.network === 'lan' && s.disabled !== '1');
		const setup = E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/system/mg1300-setup') }, [_('Change')]);
		if (!aps.length)
			return tile('bad', '📶', _('My Wi-Fi'), _('Off'), [], [setup]);
		const names = aps.map(s => s.ssid).filter((x, i, a) => x && a.indexOf(x) === i);
		const ap = aps.find(s => s.key) || aps[0];
		const keyEl = E('span', { 'class': 'mg1300-key' }, ['••••••••']);
		const qrBox = E('div', { 'class': 'mg1300-qr', 'title': _('Scan with the phone camera to join') });
		try { qrBox.appendChild(qr.svg(qr.wifiText(ap.ssid, ap.key, ap.encryption, ap.hidden === '1'))); } catch (e) { qrBox.style.display = 'none'; }
		const show = E('button', { 'class': 'btn cbi-button', 'click': ev => {
			const shown = keyEl.textContent !== '••••••••';
			keyEl.textContent = shown ? '••••••••' : (ap.key || _('no password'));
			ev.target.textContent = shown ? _('Show password') : _('Hide password');
		} }, [_('Show password')]);
		return tile(ap.key ? 'ok' : 'warn', '📶', _('My Wi-Fi'), names.join(' / '), [
			E('div', { 'class': 'mg1300-wifi' }, [qrBox, E('div', {}, [
				E('div', {}, [_('Password: '), keyEl]),
				E('div', {}, [_('Scan the code with the phone camera to join.')])
			])])
		], [show, setup]);
	},

	devicesTile(leases) {
		const list = (leases.dhcp_leases || []).map(l => l.hostname || l.ipaddr).filter(Boolean);
		return tile('info', '💻', _('Devices'), list.length === 1 ? _('1 device') : _('%d devices').format(list.length),
			[E('div', {}, [list.slice(0, 6).join(', ') + (list.length > 6 ? ', …' : '')])],
			[E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/dashboard') }, [_('Details')])]);
	},

	routerTile(upg) {
		const reboot = E('button', { 'class': 'btn cbi-button cbi-button-negative', 'click': ui.createHandlerFn(this, () => {
			if (!confirm(_('Restart the router now? Internet and Wi-Fi are gone for about a minute.'))) return;
			return callReboot().then(() => ui.showModal(_('Restarting…'), [E('p', { 'class': 'spinning' }, [_('The router restarts. Reload this page in about a minute.')])]));
		}) }, [_('Restart')]);
		const update = E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/system/gl-upgrade') }, [_('Updates')]);
		const avail = upg && upg.update_available === true;
		return tile(avail ? 'warn' : 'info', '⚙', _('Router'), avail ? _('Update available') : _('Up to date'),
			[E('div', {}, [_('Version %s').format(upg.local_version || '?')]),
				avail && upg.remote_version ? E('div', {}, [_('New: %s').format(upg.remote_version)]) : ''],
			[update, reboot]);
	},

	render([vpn, up, nets, states, , leases, upg]) {
		poll.add(() => L.resolveDefault(callVpn(), null).then(v => {
			const old = document.getElementById('mg1300-vpn-tile');
			if (v && old) { const t = this.vpnTile(v); t.id = 'mg1300-vpn-tile'; old.replaceWith(t); }
		}), 10);
		const vt = this.vpnTile(vpn);
		vt.id = 'mg1300-vpn-tile';
		return E('div', {}, [
			E('style', {}, [STYLE]),
			E('h2', {}, [_('Start')]),
			E('div', { 'class': 'mg1300-tiles' }, [
				this.internetTile(nets, states, up),
				vt,
				this.wifiTile(),
				this.devicesTile(leases),
				this.routerTile(upg)
			]),
			E('div', { 'class': 'mg1300-foot' }, [
				E('span', {}, [_('Everything else, for experts: ')]),
				E('a', { 'href': '#', 'click': ev => { ev.preventDefault(); setMode('advanced'); location.href = L.url('admin/dashboard'); } }, [_('Advanced view (full menu)')])
			])
		]);
	}
});
