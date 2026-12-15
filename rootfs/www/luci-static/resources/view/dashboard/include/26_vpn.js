'use strict';
'require baseclass';
'require mg1300.vpnstate as vs';
'require view.dashboard.lib.charts as charts';

/* Dashboard card and tab "VPN" (#69): switch, tunnel and kill switch, with the hotel login (#67) */

return baseclass.extend({
	title: _('VPN'),

	params: {},

	widgets: [
		{ id: 'vpn', slot: 'cards', title: _('VPN'), order: 11 },
		{ id: 'vpn', slot: 'tabs', title: _('VPN'), order: 11 }
	],

	load() {
		return Promise.all([vs.load()]);
	},

	buttons(v) {
		const btns = vs.buttons(v, ok => { if (ok) location.reload(); }).concat([
			E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/system/mg1300-switch') }, [_('VPN switch')]),
			E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/system/mg1300-vpn') }, [v && v.configured ? _('VPN setup') : _('Set up VPN')])
		]);
		return E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.4em;margin-top:.6em' }, btns);
	},

	renderKpi() {
		const v = this.params.vpn;
		const sub = [];
		if (v && v.up) sub.push(_('Last handshake: %s').format(vs.age(v.handshake_age)));
		else if (v && v.position === 'on' && v.note) sub.push(v.note);
		const ks = (v && v.killswitch) || {};
		if (ks.state && ks.state !== 'off') sub.push(_('Kill switch %s').format(vs.killText(ks)));
		const node = charts.kpi({
			icon: (v && v.up) ? 'internet' : 'not-internet',
			title: this.title,
			value: [v ? vs.summary(v).text : _('unknown')],
			sub: sub,
			stacked: true
		});
		node.appendChild(this.buttons(v));
		return node;
	},

	renderTab() {
		const v = this.params.vpn || {};
		return E('div', {}, [vs.table(v), this.buttons(v)]);
	},

	render([vpn]) {
		this.params.vpn = vpn;
		return {
			cards: [{ id: 'vpn', node: () => this.renderKpi() }],
			tabs: [{ id: 'vpn', title: this.title, content: () => this.renderTab() }]
		};
	}
});
