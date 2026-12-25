'use strict';
'require view';
'require ui';
'require poll';
'require uci';
'require travelwrt.tools as tools';
'require travelwrt.links as links';
'require travelwrt.vpnstate as vs';
'require travelwrt.toggle as toggle';

/* TravelWrt ➔ Devices (#160): who is connected, names of one's own, internet on or off, past the
   VPN (#166), internet times per device (#208), and the traffic of each device (#201). */

/* the same units as the VPN pages (MB, GB; #230) */
const bytes = n => n > 0 ? vs.bytes(n) : '-';

const DAYS = [[1, _('Mon')], [2, _('Tue')], [3, _('Wed')], [4, _('Thu')], [5, _('Fri')], [6, _('Sat')], [0, _('Sun')]];
const dayNames = days => DAYS.filter(([n]) => String(days).split(' ').indexOf(String(n)) >= 0).map(d => d[1]).join(' ');

return view.extend({
	/* LuCI's own bar at the bottom: Save & Apply, Save, Reset (#295), for names and internet times;
	   the switches Internet and Past the VPN act at once */
	handleSave(ev) { return tools.formSave(this); },

	handleSaveApply(ev, mode) { return tools.formApply(this, mode); },

	handleReset() {
		this.parts = [];
		this.panels = {};
		return this.loadSaved().then(() => this.refresh(true));
	},

	/* what the form shows: also names and times that are saved and wait to be applied */
	loadSaved() {
		uci.unload('travelwrt');
		return Promise.all([tools.pending(['travelwrt']).then(p => { this.pending = p; return p ? L.resolveDefault(tools.schedule(1), null) : null; }),
			L.resolveDefault(uci.load('travelwrt'), null)]).then(([s]) => {
			this.savedTimes = s && s.devices;
			const note = document.getElementById('travelwrt-devices-note');
			if (note) note.replaceChildren(tools.pendingNote(this.pending));
		});
	},

	/* unsaved input for this device */
	dirty(mac) { return this.parts.some(p => p.id.slice(-17) === mac && p.value() !== p.was); },

	load() {
		return Promise.all([this.now(), this.loadSaved()]).then(r => r[0]);
	},

	now() {
		return Promise.all([L.resolveDefault(tools.clients(), {}), L.resolveDefault(tools.exceptions(), {}), L.resolveDefault(tools.schedule(), {})]);
	},

	refresh(force) {
		return this.now().then(([c, x, s]) => {
			const old = document.getElementById('travelwrt-devices');
			if (!old || !c.clients) return;
			const node = this.list(c, x, s);
			if (!old.isEqualNode(node)) old.replaceWith(node);
			/* the panel with the latest data; one with unsaved input stays as it is */
			if (force || !this.sel || !this.dirty(this.sel)) this.drawPanel();
			this.markRows();
		});
	},

	/* one device in a panel beside the list, below it on a phone (#233): name, internet and past the
	   VPN as switches (#228), internet times with weekdays. The panel keeps its device while the list
	   refreshes; it shows the latest data after every change. */
	open(mac) {
		this.sel = mac ? mac.toLowerCase() : null;
		this.drawPanel();
		const p = document.getElementById('travelwrt-device-panel');
		/* the heading, not the name field: no keyboard popping up on a phone */
		if (p && mac) { p.scrollIntoView({ block: 'nearest' }); const h = p.querySelector('h3'); if (h) h.focus({ preventScroll: true }); }
		this.markRows();
	},

	markRows() {
		document.querySelectorAll('#travelwrt-devices tr[data-mac]').forEach(tr => tr.classList.toggle('travelwrt-picked', tr.getAttribute('data-mac') === this.sel));
	},

	drawPanel() {
		const box = document.getElementById('travelwrt-device-panel');
		if (!box) return;
		const d = this.sel && this.all && this.all.find(c => c.mac.toLowerCase() === this.sel);
		if (!d) { box.replaceChildren(); box.hidden = true; this.sel = null; return; }
		box.hidden = false;
		/* unsaved input stays, also after a look at another device */
		if (!this.panels[this.sel] || !this.dirty(this.sel)) this.panels[this.sel] = this.panel(d);
		box.replaceChildren(...this.panels[this.sel]);
	},

	panel(c) {
		const past = this.past.indexOf(c.mac) >= 0, mac = c.mac.toLowerCase(), t = (this.savedTimes || this.sched.devices || {})[mac] || {}, clock = this.sched.clock;
		const again = res => { if (res) return this.refresh(true).then(() => res); return res; };
		const name = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'style': 'width:100%', 'maxlength': '60', 'value': uci.get('travelwrt', 'client_' + mac.replace(/:/g, ''), 'name') || '', 'placeholder': c.host || _('Name') });
		const days = String(t.days || '0 1 2 3 4 5 6').split(' ');
		const time = (v, label) => E('input', { 'type': 'time', 'value': v, 'aria-label': label, 'style': 'width:auto' });
		const t1 = time(t.off || '22:00', _('no internet from')), t2 = time(t.on || '07:00', _('until'));
		const boxes = DAYS.map(([n, label]) => [n, E('input', { 'type': 'checkbox', 'checked': days.indexOf(String(n)) >= 0 ? '' : null, 'aria-label': label }), label]);
		const timesBox = E('div', { 'hidden': t.enabled ? null : '' }, [
			E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.6em;align-items:center;margin:.4em 0' }, [
				E('span', {}, [_('no internet from'), ' ', t1]), E('span', {}, [_('until'), ' ', t2])
			].concat(boxes.map(b => E('label', { 'style': 'white-space:nowrap' }, [b[1], ' ', b[2]]))))
		]);
		const times = toggle.field(!!t.enabled, _('Internet times'), timesBox), daysOn = () => boxes.filter(b => b[1].checked).map(b => b[0]).join(' ');
		tools.part(this, 'name-' + mac, () => name.value.trim(), () => tools.check(tools.clientName(c.mac, name.value.trim())));
		tools.part(this, 'times-' + mac, () => [times.checked, t1.value, t2.value, daysOn()], () => tools.check(tools.deviceTimes(c.mac, times.checked ? '1' : '0', t1.value, t2.value, daysOn())));
		return [
			E('div', { 'class': 'travelwrt-card-head', 'style': 'display:flex;align-items:center;justify-content:space-between;gap:1em' }, [
				E('h3', { 'tabindex': '-1' }, [c.name || _('no name')]),
				E('button', { 'class': 'btn cbi-button', 'title': _('Close'), 'aria-label': _('Close'), 'click': () => this.open(null) }, ['×'])
			]),
			E('p', { 'style': 'opacity:.75;font-size:.9em' }, [c.mac + (/^.[26ae]/i.test(c.mac) ? ' ' + _('(random)') : '') + (c.ip ? ' · ' + c.ip : '')]),
			tools.field(_('Name'), name, _('Leave empty to use the name reported by the device.')),
			toggle.row(!c.blocked, _('Internet'), want => tools.check(tools.clientBlock(c.mac, want ? 0 : 1)).then(again),
				_('When off, the device has no internet access, but can still reach the router and your other devices.')),
			toggle.row(past, _('Past the VPN'), want => {
				if (want && !confirm(_('This device will then use the internet without the VPN, even while the kill switch protects the others. Continue?'))) return false;
				return tools.check(tools.exceptionDevice(c.mac, want ? 1 : 0)).then(again);
			}, _('When on, this device uses the internet directly, without the VPN.')),
			E('div', { 'style': 'margin-top:.8em' }, [
				toggle.row(!!t.enabled, _('Internet times'), times, _('On the selected days, the device has no internet access between these two times, also past midnight. It can still reach the router and your other devices.')
					+ (clock === false ? ' ' + _('The router\'s clock is not set yet. The times apply as soon as it is.') : '')),
				timesBox
			])
		];
	},

	row(c, past, t) {
		/* random addresses are marked by the second digit */
		const random = /^.[26ae]/i.test(c.mac);
		const mac = c.mac.toLowerCase();
		/* the row is the button (#231, #233): it opens the panel of this device */
		return E('tr', { 'class': 'tr travelwrt-pick' + (mac === this.sel ? ' travelwrt-picked' : ''), 'data-mac': mac, 'tabindex': '0', 'role': 'button',
			'title': _('Settings of %s').format(c.name || c.mac), 'style': c.connected ? '' : 'opacity:.55',
			'click': () => this.open(c.mac),
			'keydown': ev => { if ((ev.key === 'Enter' || ev.key === ' ') && ev.target === ev.currentTarget) { ev.preventDefault(); this.open(c.mac); } } }, [
			E('td', { 'class': 'td', 'data-title': _('Device') }, [
				E('strong', {}, [c.name || _('no name')]),
				c.network === 'guest' ? E('span', { 'class': 'label', 'style': 'margin-left:.5em' }, [_('guest')]) : '',
				c.blocked ? E('span', { 'class': 'label', 'style': 'margin-left:.5em' }, [_('no internet')]) : '',
				past ? E('span', { 'class': 'label', 'style': 'margin-left:.5em' }, [_('past the VPN')]) : '',
				t && t.enabled ? E('div', { 'style': 'font-size:.9em' + (t.blocked_now ? ';color:#c62828' : '') }, [
					(t.blocked_now ? _('No internet now') + ' · ' : '') + _('no internet %s–%s').format(t.off, t.on) + ' ' + dayNames(t.days)]) : '',
				E('div', { 'style': 'opacity:.7;font-size:.9em' }, [c.mac + (random ? ' ' + _('(random)') : '')])
			]),
			E('td', { 'class': 'td', 'data-title': _('Connected') }, [c.connected
				? c.via.replace('cable', _('cable')) + (c.signal != null ? ', ' + c.signal + ' dBm' : '') : _('no')]),
			E('td', { 'class': 'td', 'data-title': _('Address') }, [c.ip || '-']),
			E('td', { 'class': 'td', 'data-title': _('Down / up'), 'style': 'white-space:nowrap' }, [bytes(c.rx) + ' / ' + bytes(c.tx)]),
			E('td', { 'class': 'td travelwrt-pick-go' }, ['›'])
		]);
	},

	list(c, x, s) {
		this.sched = s || {};
		const past = this.past = x.devices || [], times = this.sched.devices || {};
		/* devices with times only: listed while away too, so that the times can be changed */
		const all = (c.clients || []).concat(Object.keys(times).filter(m => !(c.clients || []).some(d => d.mac.toLowerCase() == m))
			.map(m => ({ mac: m, name: '', own_name: '', host: '', connected: false, blocked: false })));
		this.all = all;
		const table = l => E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [_('Device'), _('Connected'), _('Address'), _('Down / up'), ''].map(t => E('th', { 'class': 'th' }, [t])))
		].concat(l.map(d => this.row(d, past.indexOf(d.mac) >= 0, times[d.mac.toLowerCase()]))));
		const on = all.filter(d => d.connected), off = all.filter(d => !d.connected);
		return E('div', { 'id': 'travelwrt-devices' }, [
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Connected now: %d').format(on.length)]),
				on.length ? table(on) : E('em', {}, [_('No device.')]),
				E('p', { 'class': 'cbi-value-description' }, [c.traffic_since == null ? _('Traffic is not being counted, because nlbwmon is not running (apk add nlbwmon).')
					: _('Down / up shows how much data each device has received and sent through the router this month. The counters are reset at every restart; they currently cover the last %s at most.').format('%t'.format(c.traffic_since))])
			]),
			off.length ? E('div', { 'class': 'cbi-section' }, [E('h3', {}, [_('Seen before')]), table(off)]) : ''
		]);
	},

	render([c, x, s]) {
		this.parts = [];
		this.panels = {};
		poll.add(() => this.refresh(), 10);
		return E('div', {}, [
			E('h2', {}, [_('Devices')]),
			E('p', { 'class': 'cbi-map-descr' }, [_('Wired devices that are idle may take a moment to appear. Names, blocks and exceptions are stored for the MAC address of a device. Phones use a random MAC address for each Wi-Fi network, but normally keep the same one for this router.')]),
			E('div', { 'id': 'travelwrt-devices-note' }, [tools.pendingNote(this.pending)]),
			/* list and panel side by side, the panel below on a narrow screen (#233) */
			E('div', { 'class': 'travelwrt-devices-wrap', 'style': 'display:flex;flex-wrap:wrap;gap:1em;align-items:flex-start' }, [
				E('div', { 'style': 'flex:3 1 36em;min-width:0' }, [this.list(c, x, s)]),
				E('div', { 'id': 'travelwrt-device-panel', 'class': 'cbi-section', 'hidden': '', 'style': 'flex:1 1 20em;min-width:0;margin:0' })
			]),
			links.more(['admin/network/dhcp', 'admin/network/wireless', 'admin/network/firewall'])
		]);
	}
});
