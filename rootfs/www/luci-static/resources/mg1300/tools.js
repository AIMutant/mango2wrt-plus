'use strict';
'require baseclass';
'require rpc';
'require ui';
'require uci';
'require mg1300.toggle as toggle';

/* Calls of the pages Devices, Guest Wi-Fi, More functions and Diagnose (ubus object
   "mg1300-tools"), and what these pages share. */

/* nobatch (#263): LuCI would put all calls of a page into one request, which the router answers one
   after the other; on their own they run side by side, on the router's four threads */
const call = (method, params) => rpc.declare({ nobatch: true, object: 'mg1300-tools', method: method, params: params, expect: { '': {} } });
/* read inside rpcd by its ucode plugin (/usr/share/rpcd/ucode/mg1300), as LuCI reads its own data */
const state = method => rpc.declare({ object: 'mg1300-state', method: method, expect: { '': {} } });

return baseclass.extend({
	clients: state('clients'),
	clientName: call('client_name', ['mac', 'name']),
	clientBlock: call('client_block', ['mac', 'on']),
	exceptions: call('exceptions'),
	exceptionDevice: call('exception_device', ['mac', 'on']),
	exceptionDomains: call('exception_domains', ['domains']),
	exceptionUplink: call('exception_uplink', ['way']),
	path: state('path'),
	pathTrace: call('path_trace', ['target', 'way']),
	pathPublicip: call('path_publicip', ['way']),
	/* guest, lan, wifi: with 1 as the form shows it, with what waits under Unsaved Changes */
	guest: call('guest', ['staged']),
	guestSet: call('guest_set', ['ssid', 'key', 'wpa3']),
	guestPower: call('guest_power', ['on']),
	leds: call('leds'),
	ledsSet: call('leds_set', ['enabled', 'vpn', 'vpn_starting', 'online', 'offline']),
	ledsNames: call('leds_names', ['one', 'two']),
	schedule: call('schedule'),
	scheduleSet: call('schedule_set', ['what', 'enabled', 'off', 'on', 'days']),
	deviceTimes: call('device_times', ['mac', 'enabled', 'off', 'on', 'days']),
	lan: call('lan', ['staged']),
	lanAddress: call('lan_address', ['address', 'network']),
	lanWanport: call('lan_wanport', ['role']),
	server: call('server'),
	serverOn: call('server_on', ['host', 'port']),
	serverOff: call('server_off'),
	serverAdd: call('server_add', ['name', 'scope']),
	serverRemove: call('server_remove', ['id']),
	ddns: call('ddns'),
	ddnsSet: call('ddns_set', ['provider', 'name', 'user', 'password']),
	ddnsOff: call('ddns_off'),
	wifi: call('wifi', ['staged']),
	wifiBssid: call('wifi_bssid', ['mode']),
	usb: call('usb'),
	usbSpeed: call('usb_speed', ['speed']),
	hw: call('hw'),
	hwSet: call('hw_set', ['part', 'on']),
	diagnose: call('diagnose'),

	/* the answer, or null after showing its error */
	check(p) {
		const failed = t => { ui.addNotification(null, E('p', {}, [String(t)]), 'error'); return null; };
		return p.then(res => (!res || res.error) ? failed((res && res.error) || _('The router did not answer.')) : res)
			.catch(e => failed(e.message || e));
	},

	info(text) { ui.addNotification(null, E('p', {}, [text]), 'info'); },

	/* Save (#235, #294): the backend checked the change and lists it (res.changes); it is staged with
	   LuCI's own uci.js, as on every LuCI page. "Unsaved changes" at the top then applies it, with
	   LuCI's rollback, or drops it. The answer: whether something waits now */
	stage(res, quiet) {
		const ch = res.changes || [];
		const confs = ch.map(c => c[1]).filter((c, i, l) => l.indexOf(c) === i);
		/* fresh, with what is staged already */
		uci.unload(confs);
		return uci.load(confs).then(() => {
			ch.forEach(([op, conf, sid, opt, value]) => {
				if (op === 'add') { if (!uci.get(conf, sid)) uci.add(conf, opt, sid); }
				else if (op === 'remove') uci.remove(conf, sid);
				else if (op === 'unset') uci.unset(conf, sid, opt);
				else uci.set(conf, sid, opt, value);
			});
			return ch.length ? uci.save() : null;
		}).then(() => this.saved(quiet)).finally(() => uci.unload(confs));
	},

	/* after a Save: LuCI's button at the top, and where to find it */
	saved(quiet) {
		return Promise.resolve(ui.changes.init()).then(() => uci.changes()).then(ch => {
			const wait = Object.keys(ch || {}).some(c => (ch[c] || []).length);
			if (!quiet) this.info(wait ? _('Saved, not applied yet: click "Unsaved Changes" at the top, then "Save & Apply".') : _('Nothing to change: it is set like this already.'));
			return wait;
		});
	},

	/* a part of a page that is one form: value() its input as text, plan() asks the backend for the
	   changes (nothing when the input is wrong; the message is shown already) */
	part(value, plan) { return { value: value, plan: plan, was: value() }; },

	/* LuCI's own bar at the bottom. Save: the parts of page.parts whose input was changed, first all
	   checked, then staged together. Answers whether the input was right. One at a time: the button
	   "Save & Apply" is not blocked by LuCI while it runs */
	formSave(page, quiet) {
		if (page.saving) return page.saving;
		page.saving = page.parts.filter(p => p.value() !== p.was).reduce(
			(before, p) => before.then(all => all && Promise.resolve(p.plan()).then(res => res ? all.concat(res.changes || []) : null)), Promise.resolve([])
		).then(all => all ? this.stage({ changes: all }, quiet).then(wait => {
			if (all.length && wait && page.staged) page.staged();
			/* the form anew, with what waits now */
			return Promise.resolve(page.handleReset()).then(() => true);
		}) : false).finally(() => { page.saving = null; });
		return page.saving;
	},

	/* Save & Apply: a mistake applies nothing. mode "0": with the rollback, as in LuCI */
	formApply(page, mode) {
		if (page.saving) return page.saving;
		return this.formSave(page, true).then(ok => { if (ok) return ui.changes.apply(mode == '0'); });
	},

	/* does a change of one of these configurations wait to be applied? */
	pending(confs) {
		return L.resolveDefault(uci.changes(), {}).then(ch => confs.some(c => ((ch || {})[c] || []).length > 0));
	},

	/* above the settings of a page while saved ones wait */
	pendingNote(waits) {
		return waits ? E('p', {}, [E('strong', {}, [_('Saved, not applied yet.')]), ' ', _('The page shows the saved settings. Apply or drop them under "Unsaved Changes" at the top.')]) : '';
	},

	field(label, el, help) {
		return E('div', { 'class': 'cbi-value' }, [
			E('label', { 'class': 'cbi-value-title' }, [label]),
			E('div', { 'class': 'cbi-value-field' }, [el, help ? toggle.help(help) : ''])
		]);
	},

	/* the one name of a network in plain words */
	networkName(n) {
		return { lan: _('your own network'), guest: _('the guest Wi-Fi'), wgs0: _('the WireGuard server'),
			wan: _('the cable'), tether_usb: _('the phone'), trm_wwan: _('the Wi-Fi uplink') }[n] || n;
	}
});
