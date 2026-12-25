'use strict';
'require baseclass';
'require rpc';
'require ui';

/* the tunnel profiles (travelwrt-tunnel), for the page Tunnels and the start page (#283) */

const callList = rpc.declare({ nobatch: true, object: 'travelwrt-tunnel', method: 'status', params: ['staged'], expect: { '': {} } });
const callOn = rpc.declare({ nobatch: true, object: 'travelwrt-tunnel', method: 'on', params: ['id'], expect: { '': {} } });
const callOff = rpc.declare({ nobatch: true, object: 'travelwrt-tunnel', method: 'off', params: ['id'], expect: { '': {} } });
const callName = rpc.declare({ nobatch: true, object: 'travelwrt-tunnel', method: 'name', params: ['id', 'name'], expect: { '': {} } });
const callStart = rpc.declare({ nobatch: true, object: 'travelwrt-tunnel', method: 'start', params: ['id', 'start'], expect: { '': {} } });

const NAMES = { wireguard: 'WireGuard', openvpn: 'OpenVPN', openconnect: 'OpenConnect', ikev2: 'IKEv2', zerotier: 'ZeroTier', tor: 'Tor' };

function report(res) {
	if (res && res.error)
		ui.addNotification(null, E('p', {}, [res.error]), 'danger');
	return res;
}

return baseclass.extend({
	NAMES: NAMES,
	report: report,
	/* staged: with what waits under "Unsaved Changes", for the page that changes profiles */
	list(staged) { return L.resolveDefault(callList(staged ? 1 : 0), {}); },
	name(id, name) { return callName(id, name); },
	start(id, on) { return callStart(id, on ? 1 : 0); },
	link(p) { return L.url('admin/travel/tunnels') + '#' + p.type; },

	stateText(p) {
		if (p.pending) return _('saved, not applied yet');
		if (!p.configured) return _('not set up');
		if (p.type === 'tor') return p.on ? _('on') : _('off');
		if (p.type === 'zerotier') return p.up ? _('joined') + (p.address ? ' (' + p.address + ')' : '') : (p.on ? _('joining, or not yet authorised') : _('off'));
		if (p.up) return _('connected');
		return p.on ? _('connecting…') : _('off');
	},

	/* the button that turns a profile on or off */
	toggle(p, done) {
		return E('button', { 'class': 'btn cbi-button' + (p.on ? ' cbi-button-negative' : ''), 'disabled': p.configured && (p.on || !p.pending) ? null : '',
			'click': ui.createHandlerFn(this, () => {
				/* off: the devices then go out without this protection */
				if (p.on && (p.type === 'tor' || (p.type !== 'zerotier' && p.active)) &&
					!confirm(_('Turn %s off? Your devices will then use the internet without it.').format(p.name))) return;
				return (p.on ? callOff : callOn)(p.id).then(report).then(done);
			}) }, [p.on ? _('Turn off') : _('Turn on')]);
	}
});
