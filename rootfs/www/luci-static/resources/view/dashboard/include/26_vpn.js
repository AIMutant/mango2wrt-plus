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
		/* on and off as a switch, first in the line (#228) */
		const sw = vs.power(v, ok => { if (ok) location.reload(); });
		const btns = (sw ? [E('label', { 'style': 'display:inline-flex;align-items:center;gap:.5em;margin-right:.6em' }, [sw, _('VPN on')])] : []).concat(vs.buttons(v, ok => { if (ok) location.reload(); })).concat([
			E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/travel/vpn') + '#switch' }, [_('Slide switch')]),
			E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/travel/vpn') }, [v && v.configured ? _('VPN') : _('Set up VPN')])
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
		/* the buttons on a line of their own below icon and text, else they squeeze the text */
		const btns = this.buttons(v);
		btns.style.flexBasis = '100%';
		node.style.flexWrap = 'wrap';
		const text = node.querySelector('.dashboard-kpi-text');
		if (text) text.style.flex = '1 1 0';
		node.appendChild(btns);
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
