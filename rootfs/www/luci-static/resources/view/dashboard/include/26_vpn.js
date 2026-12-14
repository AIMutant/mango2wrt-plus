'use strict';
'require baseclass';
'require rpc';
'require ui';
'require view.dashboard.lib.charts as charts';

/* Dashboard card and tab "VPN" (#69): switch, tunnel and kill switch, with the hotel login (#67) */

const callVpn = rpc.declare({ object: 'mg1300', method: 'vpn', expect: { '': {} } });
const callKill = rpc.declare({ object: 'mg1300', method: 'killswitch', params: ['action', 'minutes'], expect: { '': {} } });

function bytes(n) {
	const u = ['B', 'KB', 'MB', 'GB', 'TB'];
	let i = 0;
	n = Number(n) || 0;
	while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
	return (i ? n.toFixed(1) : n) + ' ' + u[i];
}

function age(s) {
	if (s == null || s < 0) return _('no handshake');
	if (s < 120) return _('handshake %d s ago').format(s);
	return _('handshake %d min ago').format(Math.floor(s / 60));
}

return baseclass.extend({
	title: _('VPN'),

	params: {},

	widgets: [
		{ id: 'vpn', slot: 'cards', title: _('VPN'), order: 11 },
		{ id: 'vpn', slot: 'tabs', title: _('VPN'), order: 11 }
	],

	load() {
		return Promise.all([L.resolveDefault(callVpn(), null)]);
	},

	value(v) {
		if (!v) return _('unknown');
		if (v.action !== 'wireguard') return _('Switch: no function');
		if (!v.configured) return _('Not set up');
		if (v.up) return _('Tunnel on');
		if (v.position === 'on') return _('Starting');
		return _('Tunnel off');
	},

	killText(ks) {
		if (!ks) return null;
		switch (ks.state) {
		case 'blocking': return _('Kill switch on');
		case 'open': return _('Open for login: %d min').format(Math.ceil(ks.open_left / 60));
		case 'pending': return _('Kill switch starting');
		default: return null;
		}
	},

	buttons(v) {
		const ks = (v && v.killswitch) || {};
		const btns = [];
		if (ks.state === 'blocking' || ks.state === 'pending') {
			btns.push(E('button', {
				'class': 'btn cbi-button cbi-button-action',
				'title': _('Lets the clients out directly for 5 minutes, to log in to a hotel or airport Wi-Fi. Then the kill switch closes again.'),
				'click': ui.createHandlerFn(this, () => callKill('open', 5).then(() => location.reload()))
			}, [_('Hotel login (5 min)')]));
		} else if (ks.state === 'open') {
			btns.push(E('button', {
				'class': 'btn cbi-button',
				'click': ui.createHandlerFn(this, () => callKill('close', 0).then(() => location.reload()))
			}, [_('Close again')]));
		}
		btns.push(E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/system/mg1300-switch') }, [_('Slide switch')]));
		btns.push(E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/system/mg1300-vpn') }, [v && v.configured ? _('VPN setup') : _('Set up VPN')]));
		return E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.4em;margin-top:.6em' }, btns);
	},

	renderKpi() {
		const v = this.params.vpn;
		const sub = [];
		if (v && v.up) sub.push(age(v.handshake_age));
		else if (v && v.position === 'on' && v.note) sub.push(v.note);
		const k = this.killText(v && v.killswitch);
		if (k) sub.push(k);
		const node = charts.kpi({
			icon: (v && v.up) ? 'internet' : 'not-internet',
			title: this.title,
			value: [this.value(v)],
			sub: sub,
			stacked: true
		});
		node.appendChild(this.buttons(v));
		return node;
	},

	renderTab() {
		const v = this.params.vpn || {};
		const rows = [
			[_('Switch position'), v.position || '-'],
			[_('Tunnel'), v.interface ? '%s (%s)'.format(v.interface, this.value(v)) : '-'],
			[_('Last handshake'), age(v.handshake_age)],
			[_('Received / sent'), v.up ? bytes(v.rx_bytes) + ' / ' + bytes(v.tx_bytes) : '-'],
			[_('Kill switch'), this.killText(v.killswitch) || _('off')],
			[_('Last message'), v.note || '-']
		];
		return E('div', {}, [
			E('table', { 'class': 'table' }, rows.map(r =>
				E('tr', { 'class': 'tr' }, [E('td', { 'class': 'td left', 'width': '33%' }, [r[0]]), E('td', { 'class': 'td left' }, [r[1]])]))),
			this.buttons(v)
		]);
	},

	render([vpn]) {
		this.params.vpn = vpn;
		return {
			cards: [{ id: 'vpn', node: () => this.renderKpi() }],
			tabs: [{ id: 'vpn', title: this.title, content: () => this.renderTab() }]
		};
	}
});
