'use strict';
'require view';
'require ui';
'require poll';
'require mg1300.tools as tools';
'require mg1300.links as links';

/* Travel ➔ Devices (#160): who is connected, names of one's own, internet on or off, past the
   VPN (#166), and the traffic of each device (#201). */

const bytes = n => n > 0 ? '%1024.1mB'.format(n) : '-';

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		return Promise.all([L.resolveDefault(tools.clients(), {}), L.resolveDefault(tools.exceptions(), {})]);
	},

	refresh() {
		return this.load().then(([c, x]) => {
			const old = document.getElementById('mg1300-devices');
			if (!old || !c.clients) return;
			const node = this.list(c, x);
			if (!old.isEqualNode(node)) old.replaceWith(node);
		});
	},

	act(p) { return tools.check(p).then(() => this.refresh()); },

	rename(c) {
		const name = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'style': 'width:100%', 'maxlength': '60', 'value': c.own_name, 'placeholder': c.host || _('Name') });
		ui.showModal([_('Name of this device')], [
			tools.field(_('Name'), name, _('Empty: the name the device sends itself.')),
			E('div', { 'class': 'right' }, [
				E('button', { 'class': 'btn', 'click': ui.hideModal }, [_('Cancel')]), ' ',
				E('button', { 'class': 'btn cbi-button-action', 'click': ui.createHandlerFn(this, () =>
					tools.check(tools.clientName(c.mac, name.value.trim())).then(res => { if (res) { ui.hideModal(); return this.refresh(); } })) }, [_('Save')])
			])
		]);
		name.focus();
	},

	row(c, past) {
		/* random addresses are marked by the second digit */
		const random = /^.[26ae]/i.test(c.mac);
		return E('tr', { 'class': 'tr', 'style': c.connected ? '' : 'opacity:.55' }, [
			E('td', { 'class': 'td', 'data-title': _('Device') }, [
				E('strong', {}, [c.name || _('no name')]),
				c.network === 'guest' ? E('span', { 'class': 'label', 'style': 'margin-left:.5em' }, [_('guest')]) : '',
				E('div', { 'style': 'opacity:.7;font-size:.9em' }, [c.mac + (random ? ' ' + _('(random)') : '')])
			]),
			E('td', { 'class': 'td', 'data-title': _('Connected') }, [c.connected
				? c.via.replace('cable', _('cable')) + (c.signal != null ? ', ' + c.signal + ' dBm' : '') : _('no')]),
			E('td', { 'class': 'td', 'data-title': _('Address') }, [c.ip || '-']),
			E('td', { 'class': 'td', 'data-title': _('Down / up') }, [bytes(c.rx) + ' / ' + bytes(c.tx)]),
			E('td', { 'class': 'td cbi-section-actions' }, [E('div', {}, [
				E('button', { 'class': 'btn cbi-button', 'click': () => this.rename(c) }, [_('Name')]),
				E('button', { 'class': 'btn cbi-button' + (c.blocked ? ' cbi-button-negative' : ''), 'click': ui.createHandlerFn(this, () =>
					this.act(tools.clientBlock(c.mac, c.blocked ? 0 : 1))) }, [c.blocked ? _('Blocked: allow again') : _('Block internet')]),
				E('button', { 'class': 'btn cbi-button' + (past ? ' cbi-button-negative' : ''), 'click': ui.createHandlerFn(this, () => {
					if (!past && !confirm(_('This device then goes out directly, without the VPN, also while the kill switch protects the others. Continue?'))) return;
					return this.act(tools.exceptionDevice(c.mac, past ? 0 : 1));
				}) }, [past ? _('Past the VPN: protect again') : _('Past the VPN')])
			])])
		]);
	},

	list(c, x) {
		const past = x.devices || [], all = c.clients || [];
		const table = l => E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [_('Device'), _('Connected'), _('Address'), _('Down / up'), ''].map(t => E('th', { 'class': 'th' }, [t])))
		].concat(l.map(d => this.row(d, past.indexOf(d.mac) >= 0))));
		const on = all.filter(d => d.connected), off = all.filter(d => !d.connected);
		return E('div', { 'id': 'mg1300-devices' }, [
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Connected now: %d').format(on.length)]),
				on.length ? table(on) : E('em', {}, [_('No device.')]),
				E('p', { 'class': 'cbi-value-description' }, [c.traffic_since == null ? _('No traffic counters on this router: apk add kmod-nft-bridge; they start within 10 minutes.')
					: _('Down / up: traffic of each device to and through the router since %s ago (restart, firewall restart); a device away for a day starts again at 0.').format('%t'.format(c.traffic_since))
						+ (c.offloading ? ' ' + _('Flow offloading is on (Firewall page): only the first packets of each connection are counted.') : '')])
			]),
			off.length ? E('div', { 'class': 'cbi-section' }, [E('h3', {}, [_('Seen before')]), table(off)]) : ''
		]);
	},

	render([c, x]) {
		poll.add(() => this.refresh(), 10);
		return E('div', {}, [
			E('h2', {}, [_('Devices')]),
			E('p', { 'class': 'cbi-map-descr' }, [_('A quiet device on the cable can take one refresh to show up. Names, blocks and exceptions go by the MAC address: phones use a random one per Wi-Fi, usually always the same for this router.')]),
			this.list(c, x),
			links.more(['admin/network/dhcp', 'admin/network/wireless', 'admin/network/firewall'])
		]);
	}
});
