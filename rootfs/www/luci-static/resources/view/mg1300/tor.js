'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

var callStatus = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'status', expect: {} });
var callStart = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'start', params: [ 'purpose' ], expect: {} });
var callStop = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'stop', expect: {} });
var callNewid = rpc.declare({ nobatch: true, object: 'mg1300-tor', method: 'newid', expect: {} });

/* the same words as "mg1300-tor risks" */
var PURPOSES = [
	[ 'hotel', _('Hide from the network I use which sites I visit'), _('The network you use cannot see which sites you visit. It does see that you use Tor, which may be forbidden there or draw attention.') ],
	[ 'ip', _('Hide my address from websites'), _('Websites see the address of a Tor exit, not yours. Cookies, logins and your browser still identify you.') ],
	[ 'anonymity', _('Be anonymous'), _('The router is not enough for this. Use Tor Browser on the device, with this switched off (no Tor over Tor): only the browser hides what makes it recognisable.') ],
	[ 'censorship', _('Get around blocking'), _('Without a bridge, Tor is recognisable and often blocked. In some countries using it is dangerous. Bridges are not supported yet.') ]
];
var ALWAYS = _('Always: the last Tor relay can read connections that are not encrypted; many sites and banks block Tor; video calls, games and other UDP do not work.');

function report(res) {
	if (res && res.error)
		ui.addNotification(null, E('p', {}, [ res.error ]), 'danger');
}

return view.extend({
	load: function() {
		return L.resolveDefault(callStatus(), {});
	},

	render: function(st) {
		var self = this;
		var statusBox = this.statusBox = E('div', { 'class': 'cbi-section' });
		var risk = E('div', { 'class': 'alert-message warning' }, E('p', {}, _('Choose what you want to use Tor for.')));
		var read = E('input', { type: 'checkbox', disabled: true, change: function() { self.update(); } });
		this.read = read;
		this.purpose = null;

		var choices = PURPOSES.map(function(p) {
			var radio = E('input', { type: 'radio', name: 'tor-purpose', value: p[0], change: function() {
				self.purpose = p[0];
				while (risk.firstChild) risk.removeChild(risk.firstChild);
				risk.appendChild(E('p', {}, p[2]));
				risk.appendChild(E('p', {}, ALWAYS));
				read.disabled = false;
				read.checked = false;
				self.update();
			} });
			return E('div', {}, E('label', {}, [ radio, ' ', p[1] ]));
		});

		this.startBtn = E('button', { 'class': 'btn cbi-button cbi-button-action', disabled: true, click: ui.createHandlerFn(this, function() {
			return callStart(self.purpose).then(function(r) { report(r); return self.refresh(); });
		}) }, _('Start Tor'));
		this.stopBtn = E('button', { 'class': 'btn cbi-button cbi-button-negative', click: ui.createHandlerFn(this, function() {
			return callStop().then(function(r) { report(r); return self.refresh(); });
		}) }, _('Switch off'));
		this.newidBtn = E('button', { 'class': 'btn cbi-button', click: ui.createHandlerFn(this, function() {
			return callNewid().then(function(r) { report(r); });
		}) }, _('New identity'));

		this.draw(st);
		poll.add(L.bind(this.refresh, this), 5);

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, 'Tor'),
			E('div', { 'class': 'cbi-map-descr' }, _('Sends TCP and DNS of all devices through the Tor network. Everything else is blocked while it is on, also when Tor is not connected. The router itself (updates, time) stays direct. Slow: expect a few Mbit/s.')),
			statusBox,
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, _('What for')),
				E('div', {}, choices),
				risk,
				E('p', {}, E('label', {}, [ read, ' ', _('I have read this') ])),
				E('div', { 'class': 'cbi-page-actions' }, [ this.startBtn, ' ', this.newidBtn, ' ', this.stopBtn ])
			])
		]);
	},

	update: function() {
		this.startBtn.disabled = !(this.purpose && this.read.checked);
	},

	draw: function(st) {
		var el = this.statusBox, text;
		while (el.firstChild) el.removeChild(el.firstChild);
		/* only a real answer changes the buttons */
		if (typeof st.enabled === 'boolean') {
			this.stopBtn.disabled = !st.enabled;
			this.newidBtn.disabled = !(st.running && st.bootstrap === 100);
		}
		/* never claim a protection that is not there */
		if (typeof st.enabled !== 'boolean') text = _('Status unknown: the router did not answer.');
		else if (!st.enabled) text = _('Off: the devices go out directly.');
		else if (!st.blocking) text = _('Warning: Tor is switched on, but its rules are not loaded. The devices go out directly. Switch it off and start it again.');
		else if (!st.running) text = _('On, but Tor is not running: the devices are blocked.');
		else if (st.bootstrap < 100) text = _('Connecting to Tor: %d %%. The devices are blocked until it is done.').format(st.bootstrap);
		else text = _('On: the devices go through Tor.');
		el.appendChild(E('h3', {}, _('Status')));
		el.appendChild(E('p', {}, text));
		if (st.enabled && st.vpn)
			el.appendChild(E('p', {}, _('Tor itself goes through the VPN: the network you use sees only the VPN, its operator sees that you use Tor.')));
	},

	refresh: function() {
		var self = this;
		return L.resolveDefault(callStatus(), {}).then(function(st) { self.draw(st); });
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
