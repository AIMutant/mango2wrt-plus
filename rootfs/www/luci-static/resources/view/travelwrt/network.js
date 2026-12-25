'use strict';
'require view';
'require ui';
'require poll';
'require travelwrt.tools as tools';
'require travelwrt.links as links';

/* TravelWrt ➔ Network map: the way of the devices' traffic, from the own networks through the
   uplink and the VPN to the internet. What the router knows anyway is shown at once and kept up
   to date; what sends packets out (trace route, the public address) only runs on a button. */

const MARK = { ok: ['●', '#2e7d32'], warn: ['●', '#b26a00'], bad: ['●', '#c62828'], off: ['○', 'inherit'] };
const mark = s => { const m = MARK[s] || MARK.off; return E('span', { 'style': 'color:' + m[1] + ';font-size:1.1em' }, [m[0]]); };
const KIND = { wifi: _('Wi-Fi uplink'), cable: _('Cable (WAN)'), phone: _('Phone (USB tethering)'), other: _('Uplink') };
const PRIVATE = /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|169\.254\.)/;
const age = s => s == null ? '' : s < 120 ? _('%d s ago').format(s) : _('%d min ago').format(Math.round(s / 60));

/* is the address in the network a.b.c.d/p? */
function inNet(ip, net) {
	const n = s => String(s).split('.').reduce((a, o) => a * 256 + (+o), 0);
	const m = /^([\d.]+)\/(\d+)$/.exec(String(net || ''));
	if (!m || !/^[\d.]+$/.test(String(ip || ''))) return false;
	const size = Math.pow(2, 32 - (+m[2]));
	return Math.floor(n(ip) / size) === Math.floor(n(m[1]) / size);
}

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		return Promise.all([tools.path(), tools.clients()].map(p => L.resolveDefault(p, {})));
	},

	/* the way out of one device: blocked, past the VPN, through it, or directly */
	way(c, p) {
		const v = p.vpn || {}, x = p.split || {};
		if (c.blocked) return ['bad', _('blocked (Devices)')];
		if ((x.devices || []).some(m => m.toLowerCase() === String(c.mac).toLowerCase())) return ['warn', _('directly (exception)')];
		if (!v.configured || !v.wanted) return ['off', _('directly, VPN off')];
		if (v.up) return ['ok', _('through the VPN')];
		if (p.killswitch === 'open') return ['warn', _('directly (hotel login open)')];
		if (p.killswitch === 'blocking') return ['bad', _('blocked by the kill switch until the VPN is up')];
		return ['warn', _('directly, VPN not up yet')];
	},

	row(state, title, lines, extra) {
		return E('tr', { 'class': 'tr' }, [
			E('td', { 'class': 'td', 'style': 'width:1.5em;vertical-align:top' }, [mark(state)]),
			E('td', { 'class': 'td', 'style': 'width:11em;vertical-align:top;text-align:left' }, [E('strong', {}, [title])]),
			E('td', { 'class': 'td' }, lines.filter(Boolean).map(l => E('div', {}, [l])).concat(extra ? [extra] : []))
		]);
	},

	chain(p, c) {
		const u = p.uplink, v = p.vpn || {}, x = p.split || {};
		const devs = (c.clients || []).filter(d => d.connected);
		const own = (p.own || []).map(n => (n.name === 'guest' ? _('Guest') : _('LAN')) + ' ' + n.net);
		const vpnState = !v.configured ? 'off' : !v.wanted ? 'off' : v.up ? ((v.proto && v.proto !== 'wireguard') || (v.handshake_age != null && v.handshake_age < 180) ? 'ok' : 'warn') : 'bad';
		const others = (p.others || []).map(o => KIND[o.kind] + ': ' + (o.up ? _('ready') : _('not connected'))).join(' · ');
		const rows = [
			this.row(devs.length ? 'ok' : 'off', _('Devices'), [
				devs.length === 1 ? _('1 device connected') : _('%d devices connected').format(devs.length),
				E('a', { 'href': L.url('admin/travel/devices') }, [_('Names, internet, times')])
			]),
			this.row('ok', _('This router'), [own.join(' · ')]),
			u ? this.row('ok', KIND[u.kind] || u.interface, [
				u.kind === 'wifi' && u.ssid ? _('Network "%s"').format(u.ssid) + (u.signal != null ? ', ' + u.signal + ' dBm' : '') : '',
				_('Address %s').format(u.address || '-') + (u.gateway ? ' · ' + _('gateway %s').format(u.gateway) : ''),
				(u.dns || []).length ? _('DNS of the uplink: %s').format(u.dns.join(', ')) : '',
				others ? _('Others: %s').format(others) : ''
			]) : this.row('bad', _('Uplink'), [_('No internet connection: no cable, phone or Wi-Fi network is connected.'), E('a', { 'href': L.url('admin/travel/uplink') }, [_('Wi-Fi uplink')])]),
			v.configured ? this.row(vpnState, _('VPN (WireGuard)'), [
				!v.wanted ? _('Off: your devices use the internet directly.') : v.up ? _('Up') + (v.handshake_age != null && (!v.proto || v.proto === 'wireguard') ? ', ' + _('last handshake %s').format(age(v.handshake_age)) : '') : _('Wanted, not up yet'),
				_('Tunnel address %s').format(v.address || '-') + (v.endpoint ? ' · ' + _('server %s').format(v.endpoint) : ''),
				(v.dns || []).length ? _('DNS through the VPN: %s').format(v.dns.join(', ')) : '',
				(v.domains || []).length ? _('Internal domains: %s').format(v.domains.join(', ')) : '',
				v.wanted ? _('Kill switch: %s').format({ blocking: _('on (VPN only)'), open: _('open for the hotel login'), pending: _('starting'), off: _('off') }[p.killswitch] || p.killswitch) : '',
				v.wanted && (x.uplink_nets || []).length ? (x.uplink_net === 'direct'
					? _('Your devices reach the uplink\'s network (%s) directly.').format(x.uplink_nets.join(', '))
					: x.uplink_vpn ? _('Traffic to the uplink\'s network (%s) also goes through the VPN.').format(x.uplink_nets.join(', '))
					: _('Your devices currently reach the uplink\'s network (%s) directly, because the VPN is not connected yet or the kill switch is open for the hotel login.').format(x.uplink_nets.join(', '))) : ''
			]) : this.row('off', _('VPN'), [_('No VPN set up.'), E('a', { 'href': L.url('admin/travel/tunnels') }, [_('Set up the VPN')])]),
			this.row(u ? 'ok' : 'off', _('Internet'), [E('span', { 'id': 'travelwrt-publicip' }, [_('Your public address is only looked up when you press the button. The router then asks %s.').format(p.ipcheck || '-')])],
				E('div', { 'style': 'margin-top:.4em' }, [
					v.configured && v.up ? E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, () => this.publicip('vpn')) }, [_('Public address through the VPN')]) : '',
					' ',
					u ? E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, () => this.publicip('direct')) }, [_('Public address of the uplink')]) : ''
				]))
		];
		return E('table', { 'class': 'table', 'id': 'travelwrt-chain' }, rows);
	},

	devices(p, c) {
		const list = (c.clients || []).filter(d => d.connected);
		if (!list.length) return E('p', { 'id': 'travelwrt-ways' }, [_('No device connected.')]);
		return E('table', { 'class': 'table', 'id': 'travelwrt-ways' }, [
			E('tr', { 'class': 'tr table-titles' }, [_('Device'), _('Address'), _('Connected'), _('Way out')].map(t => E('th', { 'class': 'th' }, [t])))
		].concat(list.map(d => {
			const w = this.way(d, p);
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'data-title': _('Device') }, [E('strong', {}, [d.name || _('no name')]), d.network === 'guest' ? E('span', { 'class': 'label', 'style': 'margin-left:.5em' }, [_('guest')]) : '']),
				E('td', { 'class': 'td', 'data-title': _('Address') }, [d.ip || '-']),
				E('td', { 'class': 'td', 'data-title': _('Connected') }, [String(d.via || '').replace('cable', _('cable')) + (d.signal != null ? ', ' + d.signal + ' dBm' : '')]),
				E('td', { 'class': 'td', 'data-title': _('Way out') }, [mark(w[0]), ' ', w[1]])
			]);
		})));
	},

	publicip(way) {
		const out = document.getElementById('travelwrt-publicip');
		out.replaceChildren(E('span', { 'class': 'spinning' }, [_('Asking…')]));
		return tools.check(tools.pathPublicip(way)).then(r => {
			out.replaceChildren(r ? (way === 'vpn' ? _('Public address through the VPN: %s (according to %s).') : _('Public address without the VPN: %s (according to %s).')).format(r.address, r.service) : _('No answer.'));
		});
	},

	/* what a hop is, from what the router knows */
	what(h, i, r, p) {
		const u = p.uplink || {}, last = i === r.hops.length - 1;
		if (!h.ip) return _('no answer');
		if (h.ip === r.address) return _('target');
		if (r.way === 'vpn' && i === 0) return _('VPN server (end of the tunnel)');
		if (u.gateway && h.ip === u.gateway) return _('gateway of the uplink');
		if (u.address && inNet(h.ip, u.address)) return _('network of the uplink');
		if (PRIVATE.test(h.ip)) return r.way === 'vpn' ? _('network behind the VPN') : _('private network');
		return last ? _('internet') : _('provider, internet');
	},

	trace(p) {
		const target = document.getElementById('travelwrt-trace-target').value.trim();
		const way = document.getElementById('travelwrt-trace-way').value;
		const box = document.getElementById('travelwrt-trace');
		box.replaceChildren(E('p', { 'class': 'spinning' }, [_('Tracing, up to 15 seconds…')]));
		return tools.check(tools.pathTrace(target, way)).then(r => {
			if (!r) { box.replaceChildren(); return; }
			box.replaceChildren(E('table', { 'class': 'table' }, [
				E('tr', { 'class': 'tr table-titles' }, [_('Hop'), _('Address'), _('What it is'), _('Time')].map(t => E('th', { 'class': 'th' }, [t])))
			].concat(r.hops.map((h, i) => E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'data-title': _('Hop') }, [String(h.hop)]),
				E('td', { 'class': 'td', 'data-title': _('Address') }, [h.ip || '*']),
				E('td', { 'class': 'td', 'data-title': _('What it is') }, [this.what(h, i, r, p)]),
				E('td', { 'class': 'td', 'data-title': _('Time') }, [h.ms != null ? Math.round(h.ms) + ' ms' : '–'])
			])))), r.hops.every(h => h.ip !== r.address) ? E('p', { 'class': 'cbi-value-description' }, [_('The target did not answer within 12 hops. Many hosts ignore such requests.')]) : '');
		});
	},

	refresh() {
		return this.load().then(([p, c]) => {
			if (!p.own) return;
			this.p = p;
			[['travelwrt-chain', this.chain(p, c)], ['travelwrt-ways', this.devices(p, c)]].forEach(([id, node]) => {
				const old = document.getElementById(id);
				/* a public address asked for stays until the next load of the page */
				if (old && id === 'travelwrt-chain') { const a = old.querySelector('#travelwrt-publicip'), b = node.querySelector('#travelwrt-publicip'); if (a && b) b.replaceWith(a); }
				if (old && !old.isEqualNode(node)) old.replaceWith(node);
			});
		});
	},

	render([p, c]) {
		this.p = p;
		const v = p.vpn || {};
		const target = E('input', { 'type': 'text', 'id': 'travelwrt-trace-target', 'class': 'cbi-input-text', 'value': '1.1.1.1', 'maxlength': '253', 'style': 'width:14em', 'aria-label': _('Target') });
		const way = E('select', { 'id': 'travelwrt-trace-way', 'class': 'cbi-input-select', 'aria-label': _('Way') }, [
			v.configured && v.up ? E('option', { 'value': 'vpn' }, [_('through the VPN')]) : '',
			E('option', { 'value': 'direct' }, [_('directly over the uplink')])
		]);
		poll.add(() => this.refresh(), 10);
		return E('div', {}, [
			E('h2', {}, [_('Network map')]),
			E('p', { 'class': 'cbi-map-descr' }, [_('Shows the path your traffic takes from this router to the internet. The map updates automatically. Trace route and public address are only checked when you press the button.')]),
			E('div', { 'class': 'cbi-section' }, [E('h3', {}, [_('The way out')]), p.own ? this.chain(p, c) : E('p', {}, [_('The router did not answer.')])]),
			E('div', { 'class': 'cbi-section' }, [E('h3', {}, [_('Devices and their way out')]), this.devices(p, c)]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Trace route')]),
				E('p', { 'class': 'cbi-section-descr' }, [_('Shows the routers between this router and a target. Through the VPN, the first hop is the VPN server. Without it, the first hop is the gateway of the uplink.')]),
				E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.5em;align-items:center' }, [
					target, way,
					E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, () => this.trace(this.p)) }, [_('Trace route')])
				]),
				E('div', { 'id': 'travelwrt-trace', 'style': 'margin-top:.6em' })
			]),
			links.more(['admin/network/network', 'admin/network/mwan3'])
		]);
	}
});
