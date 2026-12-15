'use strict';
'require view';
'require form';
'require uci';
'require poll';
'require network';
'require mg1300.vpnstate as vs';
'require mg1300.links as links';

/* System ➔ VPN switch (#69): the state right now, and what the slide switch does */

return view.extend({
	load() {
		return Promise.all([vs.load(), network.getNetworks(), uci.load('mg1300')]);
	},

	stateBox(v) {
		const btns = vs.buttons(v, () => this.refreshState());
		btns.push(E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/system/mg1300-vpn') }, [v && v.configured ? _('VPN setup') : _('Set up VPN')]));
		return E('div', { 'class': 'cbi-section', 'id': 'mg1300-switch-state' }, [
			E('h3', {}, [_('Now')]),
			vs.table(v),
			E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.4em;margin-top:.6em' }, btns)
		]);
	},

	refreshState() {
		return vs.load().then(v => {
			const old = document.getElementById('mg1300-switch-state');
			if (!v || !old) return;
			const node = this.stateBox(v);
			if (!old.isEqualNode(node)) old.replaceWith(node);
		});
	},

	render([vpn, nets]) {
		const m = new form.Map('mg1300', _('VPN switch'),
			_('The slide switch on the side of the router turns the tunnel on and off. On: the tunnel starts once an uplink works and the clock is set; with the kill switch, clients reach the internet only through it. Off: the tunnel stops at once.'));

		let s = m.section(form.NamedSection, 'switch', 'switch', _('What the switch does'));
		let o = s.option(form.ListValue, 'action', _('Function'));
		o.value('wireguard', _('Tunnel on/off (WireGuard)'));
		o.value('none', _('Nothing'));
		o.default = 'wireguard';

		o = s.option(form.ListValue, 'interface', _('Tunnel interface'));
		const tunnels = nets.filter(n => n.getProtocol() === 'wireguard');
		tunnels.forEach(n => o.value(n.getName()));
		/* no WireGuard interface yet (fresh install): offer wg0 anyway; LuCI only creates the
		   option's key list on the first value, so do not read it */
		if (!tunnels.length) o.value('wg0', 'wg0 (' + _('not set up yet') + ')');
		if (!tunnels.length) o.description = E('span', {}, [_('No VPN set up yet: '), E('a', { 'href': L.url('admin/system/mg1300-vpn') }, [_('VPN setup')])]);
		o.default = 'wg0';
		o.depends('action', 'wireguard');

		o = s.option(form.Flag, 'invert', _('Reverse direction'), _('Off where GL.iNet has on.'));
		o.default = '0';

		o = s.option(form.Flag, 'killswitch', _('Kill switch'),
			_('While the switch is on, clients reach the internet only through the tunnel, also while it starts or after it failed. The router itself still reaches the uplink. For a hotel login, open it for a few minutes with the button above.'));
		o.default = '1';
		o.depends('action', 'wireguard');

		s = m.section(form.NamedSection, 'switch', 'switch', _('Starting the tunnel'));
		o = s.option(form.Flag, 'wait_ntp', _('Wait for the clock (NTP)'),
			_('After a power cut the clock is behind and the server rejects the tunnel. Waits until NTP has set the clock.'));
		o.default = '1';
		o = s.option(form.Value, 'ntp_timeout', _('Start anyway after (s)'), _('For networks that block NTP.'));
		o.datatype = 'range(10,3600)';
		o.placeholder = '120';
		o.depends('wait_ntp', '1');
		o = s.option(form.Value, 'probe_host', _('Uplink check'), _('The tunnel starts once this address answers a ping.'));
		o.datatype = 'host';
		o.placeholder = '1.1.1.1';
		o = s.option(form.Value, 'settle', _('Wait after the check (s)'));
		o.datatype = 'range(0,60)';
		o.placeholder = '3';

		return m.render().then(node => {
			poll.add(() => this.refreshState(), 5);
			/* the state below the title and above the settings (#149) */
			const first = node.querySelector('.cbi-section');
			if (first && first.parentNode) first.parentNode.insertBefore(this.stateBox(vpn), first);
			else node.appendChild(this.stateBox(vpn));
			return E('div', {}, [node, links.more(['admin/system/leds', 'admin/network/mwan3', 'admin/system/startup'])]);
		});
	}
});
