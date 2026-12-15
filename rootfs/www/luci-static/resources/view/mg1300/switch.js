'use strict';
'require view';
'require form';
'require rpc';
'require uci';
'require poll';
'require network';

/* System ➔ Slide switch (#69): what the switch does, and its state right now */

const callVpn = rpc.declare({ object: 'mg1300', method: 'vpn', expect: { '': {} } });

function fmtAge(s) {
	if (s == null || s < 0) return _('never');
	if (s < 120) return _('%d s ago').format(s);
	if (s < 7200) return _('%d min ago').format(Math.floor(s / 60));
	return _('%d h ago').format(Math.floor(s / 3600));
}

function stateRows(v) {
	const ks = v.killswitch || {};
	const ksText = {
		off: _('off'),
		open: _('open for the hotel login, %d min left').format(Math.ceil((ks.open_left || 0) / 60)),
		blocking: _('on: clients only through the tunnel'),
		pending: _('wanted, not loaded yet')
	}[ks.state] || '-';
	return [
		[_('Switch position'), v.position === 'on' ? _('on') : (v.position === 'off' ? _('off') : _('unknown'))],
		[_('Tunnel'), v.configured ? '%s: %s'.format(v.interface, v.up ? _('up') : (v.pending ? _('starting') : _('down'))) : _('%s is not set up yet').format(v.interface)],
		[_('Last handshake'), fmtAge(v.handshake_age)],
		[_('Kill switch'), ksText],
		[_('Last message'), v.note || '-']
	];
}

function renderState(v) {
	return E('table', { 'class': 'table', 'id': 'mg1300-switch-state' }, stateRows(v).map(r =>
		E('tr', { 'class': 'tr' }, [E('td', { 'class': 'td left', 'width': '33%' }, [r[0]]), E('td', { 'class': 'td left' }, [r[1]])])));
}

return view.extend({
	load() {
		return Promise.all([L.resolveDefault(callVpn(), {}), network.getNetworks(), uci.load('mg1300')]);
	},

	render([vpn, nets]) {
		const m = new form.Map('mg1300', _('Slide switch'),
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
			_('While the switch is on, clients reach the internet only through the tunnel, also while it starts or after it failed. The router itself still reaches the uplink. For a hotel login, open it for a few minutes on the dashboard.'));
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
			const state = E('div', { 'class': 'cbi-section' }, [E('h3', {}, [_('Now')]), renderState(vpn)]);
			poll.add(() => L.resolveDefault(callVpn(), null).then(v => {
				if (v) {
					const old = document.getElementById('mg1300-switch-state');
					if (old) old.replaceWith(renderState(v));
				}
			}), 5);
			return E('div', {}, [node, state]);
		});
	}
});
