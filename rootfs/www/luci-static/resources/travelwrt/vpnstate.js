'use strict';
'require baseclass';
'require rpc';
'require ui';
'require travelwrt.toggle as toggle';

/*
 * State of the VPN, the same on the start page, the VPN page and the dashboard
 * (#146, #149), with the buttons for the hotel login (#67) and for turning the tunnel on and
 * off without the slide switch (#127).
 */

const callVpn = rpc.declare({ object: 'travelwrt-state', method: 'vpn', expect: { '': {} } });
const callKill = rpc.declare({ nobatch: true, object: 'travelwrt', method: 'killswitch', params: ['action', 'minutes'], expect: { '': {} } });
const callOverride = rpc.declare({ nobatch: true, object: 'travelwrt', method: 'override', params: ['state'], expect: { '': {} } });

/* WireGuard repeats its handshake about every two minutes while there is traffic; an older one
   means an idle tunnel or a server that does not answer any more */
const QUIET = 300;

function bytes(n) {
	const u = ['B', 'KB', 'MB', 'GB', 'TB'];
	let i = 0;
	n = Number(n) || 0;
	while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
	return (i ? n.toFixed(1) : n) + ' ' + u[i];
}

function age(s) {
	if (s == null || s < 0) return _('never');
	if (s < 120) return _('%d s ago').format(s);
	if (s < 7200) return _('%d min ago').format(Math.floor(s / 60));
	return _('%d h ago').format(Math.floor(s / 3600));
}

/* what is true about the tunnel right now; state: none, off, starting, silent, up */
function summary(v) {
	if (!v || !v.configured)
		return { state: 'none', tone: 'info', text: _('Not set up') };
	if (!v.up) {
		if (v.position === 'on' && (v.action === 'wireguard' || v.vpn)) return { state: 'starting', tone: 'warn', text: _('Starting…') };
		return { state: 'off', tone: 'info', text: _('Off') };
	}
	if (v.handshake_age == null || v.handshake_age < 0)
		return { state: 'silent', tone: 'warn', text: _('No answer from the server') };
	const quiet = v.handshake_age > QUIET;
	if (v.all_ipv4)
		return { state: 'up', tone: quiet ? 'warn' : 'ok', quiet: quiet, text: _('Protected') };
	return { state: 'up', tone: quiet ? 'warn' : 'info', quiet: quiet, text: _('Connected') };
}

/* what goes through the tunnel */
function traffic(v) {
	if (v.all_ipv4 && v.all_ipv6) return _('All traffic goes through the VPN.');
	if (v.all_ipv4) return _('All IPv4 traffic goes through the VPN, but IPv6 does not.');
	return _('Only traffic to certain networks goes through the VPN. Everything else uses the internet directly.');
}

function killText(ks) {
	ks = ks || {};
	switch (ks.state) {
	case 'blocking': return _('on (VPN only)');
	case 'open': return _('open for the hotel login, %d min left').format(Math.ceil((ks.open_left || 0) / 60));
	case 'pending': return _('wanted, not loaded yet');
	case 'off': return _('off');
	default: return '-';
	}
}

/* the slide switch, and whether the tunnel was turned on or off here instead */
function switchText(v) {
	const name = p => p === 'on' ? _('on') : (p === 'off' ? _('off') : _('unknown'));
	const other = { guest: _('%s (guest Wi-Fi)'), wifi: _('%s (my Wi-Fi)'), uplink: _('%s (Wi-Fi uplink)'), leds: _('%s (LEDs)'), tor: _('%s (Tor)'), torvpn: _('%s (VPN + Tor)') }[v.action];
	if (v.action !== 'wireguard') return (other || _('%s, no function')).format(name(v['switch']));
	if (!v.override) return name(v.position);
	return _('%s; turned %s here, until the switch is moved').format(name(v['switch']), name(v.position));
}

function rows(v) {
	const s = summary(v);
	return [
		[_('Slide switch'), switchText(v)],
		[_('Tunnel'), v.interface ? '%s: %s'.format(v.interface, s.text) : s.text],
		v.server ? [_('Server'), v.server] : null,
		(v.proto || 'wireguard') === 'wireguard' ? [_('Last handshake'), age(v.handshake_age)] : null,
		v.up ? [_('Received / sent'), bytes(v.rx_bytes) + ' / ' + bytes(v.tx_bytes)] : null,
		v.up ? [_('Traffic'), traffic(v)] : null,
		[_('Kill switch'), killText(v.killswitch)],
		[_('Last message'), v.note || '-']
	].filter(r => r);
}

function table(v) {
	return E('table', { 'class': 'table' }, rows(v || {}).map(r =>
		E('tr', { 'class': 'tr' }, [E('td', { 'class': 'td left', 'style': 'width:33%' }, [r[0]]), E('td', { 'class': 'td left' }, [r[1]])])));
}

/* after a button: an error as a notification, then refresh(ok) updates the page */
function done(p, refresh) {
	let ok = true;
	const failed = t => { ok = false; ui.addNotification(null, E('p', {}, [String(t)]), 'error'); };
	return p.then(res => {
		if (res && (res.error || res.ok === false))
			failed(res.error || res.message || '?');
	}).catch(e => failed(e.message || e)).then(() => Promise.resolve(refresh(ok))).then(() => ok);
}

function button(cls, title, text, fn) {
	return E('button', { 'class': 'btn cbi-button' + cls, 'title': title || null, 'click': ui.createHandlerFn(null, fn) }, [text]);
}

/* hotel login (#67) and the tunnel without the switch (#127) */
function buttons(v, refresh) {
	v = v || {};
	const ks = v.killswitch || {}, out = [];
	if (!v.configured) return out;
	if (ks.state === 'blocking' || ks.state === 'pending')
		out.push(button('', _('Opens the kill switch for 5 minutes, so that you can log in to a hotel or airport Wi-Fi. After that it closes again.'),
			_('Hotel login (5 min)'), () => done(callKill('open', 5), refresh)));
	else if (ks.state === 'open')
		out.push(button('', '', _('Protect again now'), () => done(callKill('close', 0), refresh)));
	/* on and off: the switch of power() (#228) */
	if (v.override)
		out.push(button('', '', _('Follow the switch again'), () => {
			if (v['switch'] === 'off' && !confirm(_('The slide switch is off. The VPN will be turned off, and your devices will use the internet without it. Continue?'))) return;
			return done(callOverride('clear'), refresh);
		}));
	return out;
}

/* the VPN on or off without the slide switch (#127), as a switch that acts at once (#228); also a
   tunnel that Travelmate started while the slide switch is off counts as on */
function power(v, refresh) {
	v = v || {};
	if (!v.configured) return '';
	const bySwitch = v.action === 'wireguard';
	return toggle.input(v.position === 'on' || !!v.up, _('VPN on or off'), want => {
		if (!want && !confirm(bySwitch ? _('Turn the VPN off? Your devices will use the internet without it until you turn it on again, move the slide switch or restart the router.')
			: _('Turn the VPN off? Your devices will use the internet without it until you turn it on again.'))) return false;
		return done(callOverride(want ? 'on' : 'off'), refresh);
	});
}

return baseclass.extend({
	load() { return L.resolveDefault(callVpn(), null); },
	summary: summary,
	traffic: traffic,
	killText: killText,
	switchText: switchText,
	bytes: bytes,
	age: age,
	table: table,
	buttons: buttons,
	power: power
});
