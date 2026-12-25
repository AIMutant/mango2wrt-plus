'use strict';
'require baseclass';
'require form';
'require rpc';
'require uci';

/*
 * What the slide switch does (#69), the tab "Switch & kill switch" of TravelWrt ➔ Tunnels. Uplink
 * check and waiting times are folded under "Expert".
 */

/* answers only with the package travelwrt-tor */
const callTor = rpc.declare({ nobatch: true, object: 'travelwrt-tor', method: 'status', expect: { '': {} } });

return baseclass.extend({
	/* profiles: those of travelwrt-tunnel; the slide switch turns one of them on */
	/* noSwitch: no slide switch in use (travelwrt-hw): its function and direction are left out, the
	   kill switch and the rest stay (review of #251) */
	render(profiles, noSwitch) {
		return Promise.all([ L.resolveDefault(callTor(), {}), uci.load('travelwrt') ])
			.then(r => this.form(profiles, noSwitch, typeof r[0].enabled === 'boolean'));
	},

	form(profiles, noSwitch, hasTor) {
		const m = new form.Map('travelwrt');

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
		if (hasTor || /^tor/.test(uci.get('travelwrt', 'switch', 'action') || '')) {
			o.value('tor', _('Tor on/off'));
			o.value('torvpn', _('VPN + Tor on/off (Tor over VPN)'));
		}
		o.value('none', _('Nothing'));
		o.description = _('What the slide switch controls. The current position of the switch applies immediately. If you choose something other than the VPN, turn the VPN on and off above the tabs or on the start page; it then keeps its state after a restart.');
		o.default = 'wireguard';

		o = s.option(form.ListValue, 'profile', _('Tunnel'), _('The VPN profile that the slide switch turns on.'));
		o.value('', _('the one that is active'));
		profiles.filter(p => p.type !== 'tor' && p.type !== 'zerotier').forEach(p => o.value(p.id, p.name));
		o.depends('action', 'wireguard');

		o = s.option(form.Flag, 'invert', _('Reverse direction'), _('Off where GL.iNet has on.'));
		o.default = '0';
		}

		o = s.option(form.Flag, 'killswitch', _('Kill switch'),
			_('While the VPN is switched on, your devices can only reach the internet through it. If the VPN is still connecting or has failed, they are blocked. The router itself stays online. To log in to a hotel Wi-Fi, open the kill switch for a few minutes with the button above the tabs.'));
		o.default = '1';

		o = s.option(form.Flag, 'auto_login', _('Hotel login by itself'),
			_('Opens the kill switch automatically when a Wi-Fi network shows a login page, once per connection, and closes it as soon as the internet works. Off by default, because any Wi-Fi with a login page could then make your devices bypass the VPN for a short time.'));
		o.default = '0';
		o.depends('killswitch', '1');
		o = s.option(form.Value, 'auto_login_minutes', _('At most (min)'));
		o.datatype = 'range(1,60)';
		o.placeholder = '10';
		o.depends('auto_login', '1');

		o = s.option(form.Flag, 'wait_ntp', _('Wait for the clock (NTP)'),
			_('After a power cut the router\'s clock is wrong, and VPN servers reject the connection. With this option the VPN waits until the clock has been set from the internet (NTP).'));
		o.default = '1';

		s = m.section(form.NamedSection, 'switch', 'switch', _('Expert'));
		o = s.option(form.Value, 'ntp_timeout', _('Start anyway after (s)'), _('Starts the VPN after this time even if the clock is not set, for networks that block NTP.'));
		o.datatype = 'range(10,3600)';
		o.placeholder = '120';
		o = s.option(form.Value, 'probe_host', _('Uplink check'), _('The VPN starts as soon as this address answers a ping.'));
		o.datatype = 'host';
		o.placeholder = '1.1.1.1';
		o = s.option(form.Value, 'settle', _('Wait after the check (s)'));
		o.datatype = 'range(0,60)';
		o.placeholder = '3';

		/* the second section folded: most never need it; again after the form was drawn anew */
		const fold = node => {
			const parts = node.querySelectorAll('.cbi-section');
			if (!parts[1] || parts[1].closest('.travelwrt-expert')) return node;
			const box = E('details', { 'class': 'travelwrt-expert' }, [E('summary', {}, [_('Expert: uplink check, waiting times')])]);
			parts[1].replaceWith(box);
			const h = parts[1].querySelector('h3');
			if (h) h.remove();
			box.appendChild(parts[1]);
			return node;
		};
		/* save and reset: for LuCI's own bar of the page (#295) */
		return m.render().then(node => ({
			node: fold(node),
			save: () => m.save().then(() => fold(node)),
			reset: () => m.reset().then(() => fold(node))
		}));
	}
});
