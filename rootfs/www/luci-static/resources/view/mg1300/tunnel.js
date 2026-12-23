'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

var callStatus = rpc.declare({ nobatch: true, object: 'mg1300-tunnel', method: 'status', expect: { '': {} } });
var callSet = rpc.declare({ nobatch: true, object: 'mg1300-tunnel', method: 'set',
	params: [ 'type', 'server', 'username', 'password', 'serverhash', 'vpn_protocol', 'authgroup', 'remote_id', 'config', 'network' ], expect: { '': {} } });
var callSelect = rpc.declare({ nobatch: true, object: 'mg1300-tunnel', method: 'select', params: [ 'type' ], expect: { '': {} } });
var callRemove = rpc.declare({ nobatch: true, object: 'mg1300-tunnel', method: 'remove', params: [ 'type' ], expect: { '': {} } });

var NAMES = { openconnect: 'OpenConnect', openvpn: 'OpenVPN', ikev2: 'IKEv2 (strongSwan)', zerotier: 'ZeroTier' };

function report(res) {
	if (res && res.error)
		ui.addNotification(null, E('p', {}, [ res.error ]), 'danger');
	return res;
}

function row(label, el) {
	return E('div', { 'class': 'cbi-value' }, [
		E('label', { 'class': 'cbi-value-title' }, [ label ]),
		E('div', { 'class': 'cbi-value-field' }, [ el ])
	]);
}

function input(type, value, placeholder) {
	return E('input', { type: type, 'class': 'cbi-input-text', value: value || '', placeholder: placeholder || '', autocomplete: 'off' });
}

return view.extend({
	load: function() {
		return L.resolveDefault(callStatus(), {});
	},

	render: function(st) {
		var self = this;
		this.state = {};
		var sections = (st.types || []).map(function(t) { return self.section(t); });
		this.draw(st);
		poll.add(L.bind(this.refresh, this), 5);
		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, _('Other tunnels')),
			E('p', {}, [ _('The selected tunnel is the one the slide switch, the VPN switch and the kill switch control: '),
				E('a', { 'href': L.url('admin/travel/vpn') }, [ _('VPN') ]), '.' ]),
			sections.length ? E('div', {}, sections) : E('p', {}, _('No tunnel package installed, or the router did not answer.'))
		]);
	},

	section: function(t) {
		var self = this, name = NAMES[t.type] || t.type, fields = {}, rows = [];
		var els = this.state[t.type] = {
			text: E('p', {}, ''),
			select: E('button', { 'class': 'btn cbi-button', click: ui.createHandlerFn(this, function() {
				return callSelect(t.type).then(report).then(function() { return self.refresh(); });
			}) }, _('Use this tunnel')),
			remove: E('button', { 'class': 'btn cbi-button cbi-button-negative', click: ui.createHandlerFn(this, function() {
				if (!confirm(_('Delete the settings of %s?').format(name))) return;
				return callRemove(t.type).then(report).then(function() { return self.refresh(); });
			}) }, _('Delete'))
		};

		if (t.kind === 'network') {
			fields.network = input('text', t.server, '0123456789abcdef');
			rows.push(E('p', {}, _('A private network to join, not a way to the internet: beside the tunnel, without slide switch and kill switch. Devices of the LAN reach it through the router.')),
				row(_('Network ID'), fields.network));
		} else if (t.type === 'openvpn') {
			fields.config = E('textarea', { 'class': 'cbi-input-textarea', rows: 6, style: 'width:100%', placeholder: t.configured ? _('(unchanged)') : 'client\nremote vpn.example.net 1194 udp\n…' });
			var file = E('input', { type: 'file', accept: '.ovpn,.conf', change: function() {
				var f = file.files[0];
				if (f) f.text().then(function(text) { fields.config.value = text; });
			} });
			rows.push(row(_('.ovpn file'), file), row(_('or its text'), fields.config));
		} else if (t.type === 'ikev2') {
			fields.server = input('text', t.server, 'vpn.example.net');
			fields.remote_id = input('text', t.remote_id, _('(as the server)'));
			fields.config = E('textarea', { 'class': 'cbi-input-textarea', rows: 5, style: 'width:100%', placeholder: '-----BEGIN CERTIFICATE-----' });
			rows.push(row(_('Server'), fields.server), row(_('Server ID'), fields.remote_id),
				row(_('CA certificate (PEM; empty: the public ones)'), fields.config));
		} else {
			fields.server = input('text', t.server, 'vpn.example.net');
			fields.vpn_protocol = E('select', { 'class': 'cbi-input-select' },
				[ ['', 'AnyConnect / ocserv'], ['gp', 'GlobalProtect'], ['pulse', 'Pulse Secure'], ['nc', 'Juniper NC'], ['f5', 'F5'], ['fortinet', 'Fortinet'], ['array', 'Array'] ]
					.map(function(o) { return E('option', { value: o[0] }, o[1]); }));
			fields.serverhash = input('text', t.serverhash, 'pin-sha256:…');
			fields.authgroup = input('text', t.authgroup);
			fields.vpn_protocol.value = t.vpn_protocol || '';
			rows.push(row(_('Server'), fields.server), row(_('Protocol'), fields.vpn_protocol),
				row(_('Server certificate pin (self-signed only)'), fields.serverhash), row(_('Group'), fields.authgroup));
		}
		if (t.kind !== 'network') {
			fields.username = input('text', t.username);
			fields.password = input('password', '', t.configured ? _('(unchanged)') : '');
			rows.push(row(_('User name'), fields.username), row(_('Password'), fields.password));
		}

		var save = E('button', { 'class': 'btn cbi-button cbi-button-action', click: ui.createHandlerFn(this, function() {
			var v = function(k) { return fields[k] ? fields[k].value : ''; };
			return callSet(t.type, v('server'), v('username'), v('password'), v('serverhash'), v('vpn_protocol'), v('authgroup'), v('remote_id'), v('config'), v('network'))
				.then(report).then(function(res) {
					if (!res.error && fields.password) fields.password.value = '';
					return self.refresh();
				});
		}) }, _('Save'));

		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, name), els.text
		].concat(rows, [ E('div', { 'class': 'cbi-page-actions' }, [ save, ' ', t.kind === 'network' ? '' : els.select, ' ', els.remove ]) ]));
	},

	draw: function(st) {
		var self = this;
		(st.types || []).forEach(function(t) {
			var els = self.state[t.type];
			if (!els) return;
			var on = st.selected === t.interface, text;
			if (!t.configured) text = _('Not set up.');
			else if (t.kind === 'network') text = t.up ? _('Joined: %s').format(t.username || '-') : _('Joining, or not yet authorised by the network.');
			else text = (on ? _('Selected') : _('Set up, not selected')) + ', ' + (t.up ? _('connected') : _('not connected')) + ' (' + t.interface + ').';
			els.text.textContent = text;
			els.select.disabled = !t.configured || on;
			els.remove.disabled = !t.configured;
		});
	},

	refresh: function() {
		var self = this;
		return L.resolveDefault(callStatus(), {}).then(function(st) { self.draw(st); });
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
