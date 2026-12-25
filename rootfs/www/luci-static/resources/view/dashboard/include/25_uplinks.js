'use strict';
'require baseclass';
'require fs';
'require network';
'require uci';
'require view.dashboard.lib.charts as charts';

/*
 * Dashboard card and tab "Uplinks" (#63, #65): which way the traffic leaves the router, the state
 * of every uplink as the failover (mwan3) sees it, and the way to the pages
 * Wi-Fi uplink and failover.
 */

const UPLINKS = [
	{ id: 'wan', label: _('Cable (WAN)') },
	{ id: 'tether_usb', label: _('USB tethering') },
	{ id: 'trm_wwan', label: _('Wi-Fi uplink') }
];

return baseclass.extend({
	title: _('Uplinks'),

	params: {},

	widgets: [
		{ id: 'uplinks', slot: 'cards', title: _('Uplinks'), order: 12 },
		{ id: 'uplinks', slot: 'tabs', title: _('Uplinks'), order: 12 }
	],

	load() {
		return Promise.all([
			network.getNetworks(),
			L.resolveDefault(fs.read('/var/run/travelmate/travelmate.runtime.json'), ''),
			Promise.all(UPLINKS.map(u => L.resolveDefault(fs.read('/var/run/mwan3track/' + u.id + '/STATUS'), ''))),
			L.resolveDefault(uci.load('travelwrt'), null)
		]);
	},

	/* network name of the Wi-Fi uplink, from Travelmate's status file */
	travelmateSsid(raw) {
		let info;
		try { info = JSON.parse(raw); } catch (e) { return null; }
		const d = (info && info.data) ? info.data : (info || {});
		if (!/^connected/.test(d.travelmate_status || ''))
			return null;
		const ssid = String(d.station_id || '').split('/')[1];
		return (ssid && ssid !== '-') ? ssid : null;
	},

	renderUpdateData(nets, trm, states) {
		const byName = {};
		nets.forEach(n => { byName[n.getName()] = n; });
		const tunnelName = uci.get('travelwrt', 'switch', 'interface') || 'wg0';
		const tunnel = byName[tunnelName];
		const ssid = this.travelmateSsid(trm);

		const rows = UPLINKS.map((u, i) => {
			const net = byName[u.id];
			const state = String(states[i] || '').trim();
			return {
				id: u.id,
				label: (u.id === 'trm_wwan' && ssid) ? u.label + ' · ' + ssid : u.label,
				configured: !!net,
				up: !!(net && net.isUp()),
				state: state,
				addr: net && net.isUp() ? (net.getIPAddr() || '-') : '-'
			};
		});
		/* the first uplink that is up and not reported offline: the one the traffic takes */
		const active = rows.find(r => r.up && r.state !== 'offline' && r.state !== 'disconnecting') || rows.find(r => r.up);

		this.params.uplinks = {
			rows: rows,
			active: active,
			tunnel: !!(tunnel && tunnel.isUp()),
			tunnelName: tunnelName,
			failover: rows.some(r => r.state !== '')
		};
	},

	stateText(r) {
		if (!r.configured) return _('not set up');
		if (!r.up) return _('down');
		switch (r.state) {
		case 'online': return _('up, internet ok');
		case 'offline': return _('up, no internet');
		case 'connecting': case 'disconnecting': return _('up, checking');
		default: return _('up');
		}
	},

	links() {
		return E('div', { 'class': 'travelwrt-uplink-links', 'style': 'display:flex;flex-wrap:wrap;gap:.4em;margin-top:.6em' }, [
			E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/travel/uplink') }, [_('Wi-Fi uplink')]),
			E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/network/mwan3') }, [_('Failover')])
		]);
	},

	renderKpi() {
		const p = this.params.uplinks;
		const via = p.active ? p.active.label : null;
		const value = p.tunnel ? _('Tunnel') : (via || _('No uplink'));
		const sub = [];
		if (p.tunnel && via) sub.push(_('via %s').format(via));
		const down = p.rows.filter(r => r.up && r.state === 'offline').map(r => r.label);
		if (down.length) sub.push(_('No internet: %s').format(down.join(', ')));
		const node = charts.kpi({
			icon: (p.tunnel || via) ? 'internet' : 'not-internet',
			title: this.title,
			value: [value],
			sub: sub,
			stacked: true
		});
		/* the buttons on a line of their own below icon and text, else they squeeze the text */
		const links = this.links();
		links.style.flexBasis = '100%';
		node.style.flexWrap = 'wrap';
		const text = node.querySelector('.dashboard-kpi-text');
		if (text) text.style.flex = '1 1 0';
		node.appendChild(links);
		return node;
	},

	renderTable() {
		const p = this.params.uplinks;
		return E('div', {}, [
			charts.table({
				id: 'dashboard-uplinks-table',
				head: [_('Uplink'), _('Interface'), _('State'), _('Address')],
				rows: p.rows.map(r => [r.label, r.id, this.stateText(r), r.addr]),
				emptyText: _('No uplinks')
			}),
			E('p', {}, [
				p.tunnel ? _('The VPN (%s) is connected. Your devices and the router use it.').format(p.tunnelName)
					: _('The VPN is not connected. Traffic uses the first working connection in this list.'),
				' ',
				p.failover ? '' : _('The failover (mwan3) is not running.')
			]),
			this.links()
		]);
	},

	render([nets, trm, states]) {
		this.renderUpdateData(nets, trm, states);
		return {
			cards: [{ id: 'uplinks', node: () => this.renderKpi() }],
			tabs: [{ id: 'uplinks', title: this.title, count: this.params.uplinks.rows.filter(r => r.up).length, content: () => this.renderTable() }]
		};
	}
});
