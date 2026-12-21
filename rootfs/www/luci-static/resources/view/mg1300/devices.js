'use strict';
'require view';
'require ui';
'require poll';
'require mg1300.tools as tools';
'require mg1300.links as links';
'require mg1300.vpnstate as vs';

/* Travel ➔ Devices (#160): who is connected, names of one's own, internet on or off, past the
   VPN (#166), internet times per device (#208), and the traffic of each device (#201). */

/* the same units as the VPN pages (MB, GB; #230) */
const bytes = n => n > 0 ? vs.bytes(n) : '-';

const DAYS = [[1, _('Mon')], [2, _('Tue')], [3, _('Wed')], [4, _('Thu')], [5, _('Fri')], [6, _('Sat')], [0, _('Sun')]];
const dayNames = days => DAYS.filter(([n]) => String(days).split(' ').indexOf(String(n)) >= 0).map(d => d[1]).join(' ');

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		return Promise.all([L.resolveDefault(tools.clients(), {}), L.resolveDefault(tools.exceptions(), {}), L.resolveDefault(tools.schedule(), {})]);
	},

	refresh() {
		return this.load().then(([c, x, s]) => {
			const old = document.getElementById('mg1300-devices');
			if (!old || !c.clients) return;
			const node = this.list(c, x, s);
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

	/* internet times of one device (#208): off at, on at, on these days */
	times(c) {
		/* the latest data, not what the row was built with: a row that looks the same is kept */
		const clock = this.sched && this.sched.clock, t = (this.sched && this.sched.devices || {})[c.mac.toLowerCase()] || {};
		const days = String(t.days || '0 1 2 3 4 5 6').split(' ');
		const on = E('input', { 'type': 'checkbox', 'checked': t.enabled ? '' : null });
		const time = (v, label) => E('input', { 'type': 'time', 'value': v, 'aria-label': label, 'style': 'width:auto' });
		const t1 = time(t.off || '22:00', _('no internet from')), t2 = time(t.on || '07:00', _('until'));
		const boxes = DAYS.map(([n, name]) => [n, E('input', { 'type': 'checkbox', 'checked': days.indexOf(String(n)) >= 0 ? '' : null }), name]);
		const save = (enabled) => tools.check(tools.deviceTimes(c.mac, String(enabled), t1.value, t2.value, boxes.filter(b => b[1].checked).map(b => b[0]).join(' ')))
			.then(res => { if (res) { ui.hideModal(); return this.refresh(); } });
		ui.showModal([_('Internet times of %s').format(c.name || c.mac)], [
			E('p', {}, [_('On the days ticked the device has no internet from the first time until the second, also past midnight; it still reaches the router and the other devices. It takes effect at once.')
				+ (clock === false ? ' ' + _('The clock is not set yet: the times wait for it.') : '')]),
			E('label', {}, [on, ' ', E('strong', {}, [_('Internet times on')])]),
			E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.6em;align-items:center;margin:.6em 0' }, [
				E('span', {}, [_('no internet from'), ' ', t1]), E('span', {}, [_('until'), ' ', t2])
			].concat(boxes.map(b => E('label', { 'style': 'white-space:nowrap' }, [b[1], ' ', b[2]])))),
			E('div', { 'class': 'right' }, [
				E('button', { 'class': 'btn', 'click': ui.hideModal }, [_('Cancel')]), ' ',
				E('button', { 'class': 'btn cbi-button-action', 'click': ui.createHandlerFn(this, () => save(on.checked ? 1 : 0)) }, [_('Save')])
			])
		]);
	},

	row(c, past, t) {
		/* random addresses are marked by the second digit */
		const random = /^.[26ae]/i.test(c.mac);
		return E('tr', { 'class': 'tr', 'style': c.connected ? '' : 'opacity:.55' }, [
			E('td', { 'class': 'td', 'data-title': _('Device') }, [
				E('strong', {}, [c.name || _('no name')]),
				c.network === 'guest' ? E('span', { 'class': 'label', 'style': 'margin-left:.5em' }, [_('guest')]) : '',
				t && t.enabled ? E('div', { 'style': 'font-size:.9em' + (t.blocked_now ? ';color:#c62828' : '') }, [
					(t.blocked_now ? _('No internet now') + ' · ' : '') + _('no internet %s–%s').format(t.off, t.on) + ' ' + dayNames(t.days)]) : '',
				E('div', { 'style': 'opacity:.7;font-size:.9em' }, [c.mac + (random ? ' ' + _('(random)') : '')])
			]),
			E('td', { 'class': 'td', 'data-title': _('Connected') }, [c.connected
				? c.via.replace('cable', _('cable')) + (c.signal != null ? ', ' + c.signal + ' dBm' : '') : _('no')]),
			E('td', { 'class': 'td', 'data-title': _('Address') }, [c.ip || '-']),
			E('td', { 'class': 'td', 'data-title': _('Down / up') }, [bytes(c.rx) + ' / ' + bytes(c.tx)]),
			E('td', { 'class': 'td cbi-section-actions' }, [E('div', {}, [
				E('button', { 'class': 'btn cbi-button', 'click': () => this.rename(c) }, [_('Name')]),
				E('button', { 'class': 'btn cbi-button', 'click': () => this.times(c) }, [_('Times')]),
				E('button', { 'class': 'btn cbi-button' + (c.blocked ? ' cbi-button-negative' : ''), 'click': ui.createHandlerFn(this, () =>
					this.act(tools.clientBlock(c.mac, c.blocked ? 0 : 1))) }, [c.blocked ? _('Blocked: allow again') : _('Block internet')]),
				E('button', { 'class': 'btn cbi-button' + (past ? ' cbi-button-negative' : ''), 'click': ui.createHandlerFn(this, () => {
					if (!past && !confirm(_('This device then goes out directly, without the VPN, also while the kill switch protects the others. Continue?'))) return;
					return this.act(tools.exceptionDevice(c.mac, past ? 0 : 1));
				}) }, [past ? _('Past the VPN: protect again') : _('Past the VPN')])
			])])
		]);
	},

	list(c, x, s) {
		this.sched = s || {};
		const past = x.devices || [], times = this.sched.devices || {};
		/* devices with times only: listed while away too, so that the times can be changed */
		const all = (c.clients || []).concat(Object.keys(times).filter(m => !(c.clients || []).some(d => d.mac.toLowerCase() == m))
			.map(m => ({ mac: m, name: '', own_name: '', host: '', connected: false, blocked: false })));
		const table = l => E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [_('Device'), _('Connected'), _('Address'), _('Down / up'), ''].map(t => E('th', { 'class': 'th' }, [t])))
		].concat(l.map(d => this.row(d, past.indexOf(d.mac) >= 0, times[d.mac.toLowerCase()]))));
		const on = all.filter(d => d.connected), off = all.filter(d => !d.connected);
		return E('div', { 'id': 'mg1300-devices' }, [
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Connected now: %d').format(on.length)]),
				on.length ? table(on) : E('em', {}, [_('No device.')]),
				E('p', { 'class': 'cbi-value-description' }, [c.traffic_since == null ? _('No traffic counters: nlbwmon is not running (apk add nlbwmon).')
					: _('Down / up: what each device received and sent through the router this month, since %s ago at most (the counters start again with every restart).').format('%t'.format(c.traffic_since))])
			]),
			off.length ? E('div', { 'class': 'cbi-section' }, [E('h3', {}, [_('Seen before')]), table(off)]) : ''
		]);
	},

	render([c, x, s]) {
		poll.add(() => this.refresh(), 10);
		return E('div', {}, [
			E('h2', {}, [_('Devices')]),
			E('p', { 'class': 'cbi-map-descr' }, [_('A quiet device on the cable can take one refresh to show up. Names, blocks and exceptions go by the MAC address: phones use a random one per Wi-Fi, usually always the same for this router.')]),
			this.list(c, x, s),
			links.more(['admin/network/dhcp', 'admin/network/wireless', 'admin/network/firewall'])
		]);
	}
});
