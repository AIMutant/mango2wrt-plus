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
	guest: call('guest'),
	guestSet: call('guest_set', ['ssid', 'key', 'wpa3']),
	guestPower: call('guest_power', ['on']),
	leds: call('leds'),
	ledsSet: call('leds_set', ['enabled', 'vpn', 'vpn_starting', 'online', 'offline']),
	ledsNames: call('leds_names', ['one', 'two']),
	schedule: call('schedule'),
	scheduleSet: call('schedule_set', ['what', 'enabled', 'off', 'on', 'days']),
	deviceTimes: call('device_times', ['mac', 'enabled', 'off', 'on', 'days']),
	lan: call('lan'),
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
	wifi: call('wifi'),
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

	/* Save, then Save & Apply (#235): what the router staged in this session shows in LuCI's
	   "Unsaved changes"; apply is LuCI's with rollback (back by itself after 90 s without the browser) */
	saved() { return Promise.resolve(ui.changes.init()); },
	/* LuCI applies every change of the session at once: changes of other configurations than this
	   page's (own) are named first, and nothing is applied without a yes. checked false: no rollback,
	   for the router's own address, which the page at the old address can never confirm */
	saveApply(own, checked) {
		return L.resolveDefault(uci.changes(), {}).then(ch => {
			const other = Object.keys(ch || {}).filter(c => (ch[c] || []).length && (own || []).indexOf(c) < 0);
			if (other.length && !confirm(_('Other changes wait to be applied too (%s). Apply them together with this one?').format(other.join(', '))))
				return null;
			return this.saved().then(() => ui.changes.apply(checked !== false)).then(() => true);
		});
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
