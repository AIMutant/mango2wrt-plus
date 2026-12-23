'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

var callStatus = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'status', expect: {} });
var callStart = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'start', expect: {} });
var callStop = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'stop', expect: {} });
var callNewid = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'newid', expect: {} });
var callCountries = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'countries', params: [ 'only', 'never' ], expect: {} });

/* the same as "mg1300-tor info" */
var CAPABILITIES = [
	_('TCP and DNS of all devices go through Tor; .onion names resolve.'),
	_('Tor over VPN: with the VPN on, Tor only leaves through the tunnel.')
];
var LIMITS = [
	_('No UDP (QUIC, VoIP, games), ICMP or IPv6: blocked while Tor is on.'),
	_('No VPN over Tor: WireGuard needs UDP.'),
	_('No bridges: the local network sees that you use Tor.'),
	_('The exit relay reads what is not encrypted; many sites block Tor.'),
	_('Tor on the router is not anonymity by itself: browser fingerprint, cookies and logins stay. Use Tor Browser for that, with this switched off.')
];
var ADVANCED = 'mg1300-tor-advanced';

function report(res) {
	if (res && res.error)
		ui.addNotification(null, E('p', {}, [ res.error ]), 'danger');
}

function link(href, text) {
	return E('a', { 'href': href, 'target': '_blank', 'rel': 'noreferrer' }, [ text ]);
}

function list(items) {
	return E('ul', {}, items.map(function(t) { return E('li', {}, [ t ]); }));
}

return view.extend({
	load: function() {
		return L.resolveDefault(callStatus(), {});
	},

	render: function(st) {
		var self = this;
		var statusBox = this.statusBox = E('div', { 'class': 'cbi-section' });

		this.startBtn = E('button', { 'class': 'btn cbi-button cbi-button-action', click: ui.createHandlerFn(this, function() {
			return callStart().then(function(r) { report(r); return self.refresh(); });
		}) }, _('Start Tor'));
		this.stopBtn = E('button', { 'class': 'btn cbi-button cbi-button-negative', click: ui.createHandlerFn(this, function() {
			return callStop().then(function(r) { report(r); return self.refresh(); });
		}) }, _('Switch off'));
		this.newidBtn = E('button', { 'class': 'btn cbi-button', click: ui.createHandlerFn(this, function() {
			return callNewid().then(function(r) { report(r); return self.refresh(); });
		}) }, _('New identity'));

		var only = E('input', { type: 'text', 'class': 'cbi-input-text', placeholder: 'de,ch', value: st.exit_only || '' });
		var never = E('input', { type: 'text', 'class': 'cbi-input-text', placeholder: 'us,gb', value: st.exit_never || '' });
		var save = E('button', { 'class': 'btn cbi-button cbi-button-action', click: ui.createHandlerFn(this, function() {
			return callCountries(only.value, never.value).then(function(r) { report(r); return self.refresh(); });
		}) }, _('Save'));
		function row(label, el) {
			return E('div', { 'class': 'cbi-value' }, [
				E('label', { 'class': 'cbi-value-title' }, [ label ]),
				E('div', { 'class': 'cbi-value-field' }, [ el ])
			]);
		}
		var advanced = E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, _('Exit countries')),
			E('p', {}, [ _('ISO country codes, comma separated; empty: no restriction.'), ' ',
				link('https://manpages.debian.org/trixie/tor/torrc.5.en.html', 'ExitNodes, ExcludeExitNodes'), ', ',
				link('https://metrics.torproject.org/rs.html', 'Relay Search') ]),
			E('p', {}, _('A restriction loads the GeoIP database (about 10 MB of RAM), makes you easier to recognise and can be slower. Without a matching exit, connections fail.')),
			row(_('Only these (ExitNodes)'), only),
			row(_('Never these (ExcludeExitNodes)'), never),
			E('div', { 'class': 'cbi-page-actions' }, [ save ]),
			E('p', { 'class': 'cbi-value-description' }, _('TransPort 9040 and DNSPort 9053 on the router address of each own network; shell: mg1300-tor.'))
		]);

		var box = E('input', { type: 'checkbox', change: function() {
			advanced.style.display = box.checked ? '' : 'none';
			window.localStorage.setItem(ADVANCED, box.checked ? '1' : '0');
		} });
		box.checked = window.localStorage.getItem(ADVANCED) === '1';
		advanced.style.display = box.checked ? '' : 'none';

		this.draw(st);
		poll.add(L.bind(this.refresh, this), 5);

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, 'Tor'),
			E('p', {}, E('label', {}, [ box, ' ', _('Advanced view') ])),
			statusBox,
			E('div', { 'class': 'cbi-page-actions' }, [ this.startBtn, ' ', this.newidBtn, ' ', this.stopBtn ]),
			E('p', {}, [ _('The slide switch can do this too: '), E('a', { 'href': L.url('admin/travel/vpn') }, [ _('VPN, part Slide switch') ]), '.' ]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, _('Capabilities')), list(CAPABILITIES),
				E('h3', {}, _('Limits')), list(LIMITS)
			]),
			advanced
		]);
	},

	draw: function(st) {
		var el = this.statusBox, text;
		while (el.firstChild) el.removeChild(el.firstChild);
		/* only a real answer changes the buttons */
		if (typeof st.enabled === 'boolean') {
			this.startBtn.disabled = st.enabled && st.blocking;
			this.stopBtn.disabled = !st.enabled;
			this.newidBtn.disabled = !(st.running && st.bootstrap === 100);
		}
		/* never claim a protection that is not there */
		if (typeof st.enabled !== 'boolean') text = _('Status unknown: the router did not answer.');
		else if (!st.enabled) text = _('Off: the devices go out directly.');
		else if (!st.blocking) text = _('Warning: Tor is switched on, but its rules are not loaded. The devices go out directly. Switch it off and start it again.');
		else if (!st.running) text = _('On, but Tor is not running: the devices are blocked.');
		else if (st.bootstrap < 100) text = _('Bootstrapping: %d %%. The devices are blocked until it is done.').format(st.bootstrap);
		else text = _('On: the devices go through Tor.');
		el.appendChild(E('h3', {}, _('Status')));
		el.appendChild(E('p', {}, text));
		if (st.enabled && st.blocking && st.running && st.bootstrap === 100) {
			el.appendChild(E('p', {}, [ st.exit_ip
				? _('Exit: %s').format(st.exit_ip + (st.exit_cc ? ' (' + st.exit_cc.toUpperCase() + ')' : ''))
				: _('Exit: not known (yet).'), ' ', _('Other connections can use other exits.') ]));
			el.appendChild(E('p', {}, [ _('Check from a device: '), link('https://check.torproject.org', 'check.torproject.org') ]));
		}
		if (st.enabled && st.blocking && st.running && st.vpn)
			el.appendChild(E('p', {}, _('Tor over VPN: the local network sees only the VPN, its operator sees that you use Tor.')));
	},

	refresh: function() {
		var self = this;
		return L.resolveDefault(callStatus(), {}).then(function(st) { self.draw(st); });
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
