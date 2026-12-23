'use strict';
'require baseclass';
'require form';
'require ui';
'require rpc';
'require uci';

/*
 * What the slide switch does (#69), the part "Slide switch" of the VPN page (#232; it was the page
 * VPN switch). Interface, uplink check and waiting times are folded under "Expert".
 */

/* answers only with the package travelwrt-tor */
const callTor = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'status', expect: { '': {} } });

return baseclass.extend({
	/* nets: network.getNetworks(); onSetup: opens the configuration part of the page */
	/* noSwitch: no slide switch in use (mg1300-hw): its function and direction are left out, the
	   kill switch and the rest stay (review of #251) */
	render(nets, onSetup, noSwitch) {
		return Promise.all([ L.resolveDefault(callTor(), {}), uci.load('mg1300') ])
			.then(r => this.form(nets, onSetup, noSwitch, typeof r[0].enabled === 'boolean'));
	},

	form(nets, onSetup, noSwitch, hasTor) {
		const m = new form.Map('mg1300');

		let s = m.section(form.NamedSection, 'switch', 'switch', noSwitch ? _('VPN') : _('What the switch does'));
		let o;
		if (!noSwitch) {
		o = s.option(form.ListValue, 'action', _('Function'));
		o.value('wireguard', _('Tunnel on/off'));
		o.value('guest', _('Guest Wi-Fi on/off'));
		o.value('wifi', _('My Wi-Fi on/off'));
		o.value('uplink', _('Wi-Fi uplink on/off'));
		o.value('leds', _('LEDs on/off'));
		/* kept while chosen, so that saving does not change it */
		if (hasTor || /^tor/.test(uci.get('mg1300', 'switch', 'action') || '')) {
			o.value('tor', _('Tor on/off'));
			o.value('torvpn', _('VPN + Tor on/off (Tor over VPN)'));
		}
		o.value('none', _('Nothing'));
		o.description = _('It takes effect right away, as the switch stands now. With another function than the tunnel, the VPN is turned on and off with the switch under Status and on the start page, and stays that way over a restart.');
		o.default = 'wireguard';

		o = s.option(form.Flag, 'invert', _('Reverse direction'), _('Off where GL.iNet has on.'));
		o.default = '0';
		}

		o = s.option(form.Flag, 'killswitch', _('Kill switch'),
			_('While the switch is on, clients reach the internet only through the tunnel, also while it starts or after it failed. The router itself still reaches the uplink. For a hotel login, open it for a few minutes with the button under Status.'));
		o.default = '1';

		o = s.option(form.Flag, 'auto_login', _('Hotel login by itself'),
			_('When the Wi-Fi uplink has a login page, open the kill switch on its own, once per connection, and close it as soon as the internet works. Off by default: any Wi-Fi with a login page can then make the router let your devices out directly for this time.'));
		o.default = '0';
		o.depends('killswitch', '1');
		o = s.option(form.Value, 'auto_login_minutes', _('At most (min)'));
		o.datatype = 'range(1,60)';
		o.placeholder = '10';
		o.depends('auto_login', '1');

		o = s.option(form.Flag, 'wait_ntp', _('Wait for the clock (NTP)'),
			_('After a power cut the clock is behind and the server rejects the tunnel. Waits until NTP has set the clock.'));
		o.default = '1';

		s = m.section(form.NamedSection, 'switch', 'switch', _('Expert'));
		o = s.option(form.ListValue, 'interface', _('Tunnel interface'));
		const tunnels = nets.filter(n => ['wireguard', 'openconnect', 'mg1300ovpn', 'mg1300ike'].indexOf(n.getProtocol()) >= 0 && n.getName() !== 'wgs0');
		tunnels.forEach(n => o.value(n.getName()));
		/* no WireGuard interface yet (fresh install): offer wg0 anyway; LuCI only creates the
		   option's key list on the first value, so do not read it */
		if (!tunnels.some(n => n.getProtocol() === 'wireguard')) {
			o.value('wg0', 'wg0 (' + _('not set up yet') + ')');
			o.description = E('span', {}, [_('No VPN set up yet: '), E('a', { 'href': '#', 'click': ev => { ev.preventDefault(); onSetup(); } }, [_('Configuration')])]);
		}
		o.default = 'wg0';
		o = s.option(form.Value, 'ntp_timeout', _('Start anyway after (s)'), _('Without the clock, for networks that block NTP.'));
		o.datatype = 'range(10,3600)';
		o.placeholder = '120';
		o = s.option(form.Value, 'probe_host', _('Uplink check'), _('The tunnel starts once this address answers a ping.'));
		o.datatype = 'host';
		o.placeholder = '1.1.1.1';
		o = s.option(form.Value, 'settle', _('Wait after the check (s)'));
		o.datatype = 'range(0,60)';
		o.placeholder = '3';

		return m.render().then(node => {
			/* the second section folded: most never need it */
			const parts = node.querySelectorAll('.cbi-section');
			if (parts[1]) {
				const fold = E('details', { 'class': 'mg1300-expert' }, [E('summary', {}, [_('Expert: interface, uplink check, waiting times')])]);
				parts[1].replaceWith(fold);
				const h = parts[1].querySelector('h3');
				if (h) h.remove();
				fold.appendChild(parts[1]);
			}
			const save = () => m.save().then(() => ui.changes.apply(true));
			return E('div', {}, [node, E('div', { 'class': 'cbi-page-actions' }, [
				E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, save) }, [_('Save & Apply')])
			])]);
		});
	}
});
