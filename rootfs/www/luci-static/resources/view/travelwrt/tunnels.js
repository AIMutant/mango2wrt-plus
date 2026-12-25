'use strict';
'require view';
'require rpc';
'require ui';
'require poll';
'require uci';
'require travelwrt.vpnstate as vs';
'require travelwrt.vpnswitch as vswitch';
'require travelwrt.wgedit as wgedit';
'require travelwrt.links as links';
'require travelwrt.profiles as profiles';
'require travelwrt.tools as tools';
'require network';

/*
 * TravelWrt ➔ Tunnels (#283): the active tunnel above, one tab per installed type with its profiles,
 * and the tab "Switch & kill switch". The pages VPN, Other tunnels and Tor before; their addresses
 * open the matching tab.
 */

const callSet = rpc.declare({ nobatch: true, object: 'travelwrt-tunnel', method: 'set',
	params: ['type', 'id', 'name', 'server', 'username', 'password', 'serverhash', 'vpn_protocol', 'authgroup', 'remote_id', 'config', 'network', 'exit_only', 'exit_never'], expect: { '': {} } });
const callNew = rpc.declare({ nobatch: true, object: 'travelwrt-tunnel', method: 'new', params: ['type'], expect: { '': {} } });
const callRemove = rpc.declare({ nobatch: true, object: 'travelwrt-tunnel', method: 'remove', params: ['id'], expect: { '': {} } });
const callRemoveWg = rpc.declare({ nobatch: true, object: 'travelwrt-vpn', method: 'remove', params: ['interface'], expect: { '': {} } });
/* answers only with the package travelwrt-tor */
const callTor = rpc.declare({ nobatch: true, object: 'travelwrt-tor', method: 'status', expect: { '': {} } });
const callNewid = rpc.declare({ nobatch: true, object: 'travelwrt-tor', method: 'newid', expect: { '': {} } });
const callAccess = rpc.declare({ object: 'session', method: 'access', params: ['scope', 'object', 'function'], expect: { 'access': false } });

const ADVANCED = 'travelwrt-tor-advanced';
const report = profiles.report;

function row(label, el) {
	return E('div', { 'class': 'cbi-value' }, [
		E('label', { 'class': 'cbi-value-title' }, [label]),
		E('div', { 'class': 'cbi-value-field' }, [el])
	]);
}
function input(type, value, placeholder) {
	return E('input', { 'type': type, 'class': 'cbi-input-text', 'value': value || '', 'placeholder': placeholder || '', 'autocomplete': 'off' });
}
function link(href, text) {
	return E('a', { 'href': href, 'target': '_blank', 'rel': 'noreferrer' }, [text]);
}

/* the same as "travelwrt-tor info" */
const CAPABILITIES = [
	_('TCP and DNS traffic of all devices goes through Tor, and .onion addresses work.'),
	_('Tor over VPN: when the VPN is on, Tor connects through it only.')
];
const LIMITS = [
	_('UDP (QUIC, VoIP, games), ICMP and IPv6 are blocked while Tor is on.'),
	_('VPN over Tor is not possible, because WireGuard needs UDP.'),
	_('Bridges are not supported: the local network can see that you use Tor.'),
	_('The exit relay can read unencrypted traffic, and many websites block Tor.'),
	_('Tor on the router alone does not make you anonymous: websites can still recognise you by your browser fingerprint, cookies and logins. For anonymity, turn this off and use Tor Browser.')
];

return view.extend({
	/* LuCI's own bar at the bottom: Save & Apply, Save, Reset (#295): for the tab "Switch & kill
	   switch" its form, for the others the editor of a profile */
	handleSave(ev, quiet) {
		/* a tab with profiles: what was entered in the open editors */
		if (this.tab !== 'switch') return tools.formSave(this, quiet === true);
		if (!this.saving)
			this.saving = this.switchForm.save().then(() => tools.saved(quiet === true)).finally(() => { this.saving = null; });
		return this.saving;
	},

	handleSaveApply(ev, mode) {
		if (this.tab !== 'switch') return tools.formApply(this, mode);
		if (this.saving) return this.saving;
		return this.handleSave(ev, true).then(() => ui.changes.apply(mode == '0'));
	},

	/* one editor at a time: two plans made from the same settings would overwrite each other */
	closeEditors() {
		Object.keys(this.editors).forEach(t => this.editors[t].innerHTML = '');
		this.parts = [];
	},

	/* Reset, and after a Save: the editor closes */
	handleReset() {
		if (this.tab === 'switch') return this.switchForm.reset();
		this.closeEditors();
		return this.refresh();
	},

	load() {
		/* the tab Switch needs its own rights (luci-app-travelwrt-switch) */
		return Promise.all([profiles.list(true), vs.load(), network.getNetworks(),
			L.resolveDefault(callAccess('access-group', 'luci-app-travelwrt-switch', 'write'), false)
				.then(ok => ok ? L.resolveDefault(uci.load('travelwrt'), null).then(() => true) : false)]);
	},

	/* the active tunnel: state, kill switch, hotel login (#149, #228) */
	stateBox(v) {
		const btns = vs.buttons(v, () => this.refresh());
		if (!(v && v.configured))
			return E('div', { 'class': 'cbi-section', 'id': 'travelwrt-vpn-state' }, [E('p', {}, [_('No tunnel has been set up yet. Add a profile below.')])]);
		return E('div', { 'class': 'cbi-section', 'id': 'travelwrt-vpn-state' }, [
			E('div', { 'class': 'travelwrt-card-head', 'style': 'display:flex;align-items:center;justify-content:space-between;gap:1em' }, [
				E('h3', {}, [_('Active tunnel: %s').format(this.nameOf(this.st.selected))]), vs.power(v, () => this.refresh())
			]),
			vs.table(v),
			E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.4em;margin:.6em 0' }, btns)
		]);
	},

	byId(id) { return (this.st.profiles || []).find(x => x.id === id); },
	nameOf(id) {
		const p = this.byId(id);
		return p ? p.name : id;
	},

	pendingNote() { return tools.pendingNote(!!this.st.waiting); },

	/* the profiles of one type, redrawn on every poll; the editor below stays */
	rows(type) {
		const mine = (this.st.profiles || []).filter(p => p.type === type);
		if (!mine.length)
			return E('p', {}, [_('No profile yet.')]);
		return E('table', { 'class': 'table' }, [E('tr', { 'class': 'tr table-titles' },
			[_('Name'), _('State'), _('On start page'), ''].map(h => E('th', { 'class': 'th' }, [h])))].concat(mine.map(p => {
			const start = E('input', { 'type': 'checkbox', 'checked': p.start ? '' : null,
				'disabled': p.pending ? '' : null,
				'change': () => profiles.start(p.id, start.checked).then(report).then(() => this.refresh()) });
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left' }, [E('strong', {}, [p.name]), p.active && p.type !== 'tor' && p.type !== 'zerotier' ? E('small', {}, [' ', _('(active)')]) : '']),
				E('td', { 'class': 'td left' }, [profiles.stateText(p)]),
				E('td', { 'class': 'td left' }, [start]),
				E('td', { 'class': 'td right' }, [
					profiles.toggle(p, () => this.refresh()), ' ',
					E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, () => this.edit(type, this.byId(p.id) || p)) }, [_('Edit')]), ' ',
					p.id === 'tor0' ? '' : E('button', { 'class': 'btn cbi-button cbi-button-negative', 'disabled': this.st.waiting ? '' : null, 'click': ui.createHandlerFn(this, () => this.remove(p)) }, [_('Delete')])
				])
			]);
		})));
	},

	remove(p) {
		p = this.byId(p.id) || p;
		const active = p.active && p.type !== 'tor' && p.type !== 'zerotier';
		if (!confirm(_('Delete the profile %s?').format(p.name) + (active ? ' ' + _('This profile is active. It will be turned off first, and your devices will then use the internet without a VPN.') : ''))) return;
		this.closeEditors();
		const call = p.type === 'wireguard' ? callRemoveWg(p.id).then(r => r.ok ? {} : r) : callRemove(p.id);
		return call.then(report).then(() => { this.editors[p.type].innerHTML = ''; return this.refresh(); });
	},

	/* p: the profile to change; null: a new one; auto: opened by the page itself. The editor has no
	   button of its own: the bar at the bottom saves it (#295) */
	edit(type, p, auto) {
		const box = this.editors[type];
		const n = (this.st.profiles || []).filter(x => x.type === type).length;
		const name = input('text', p ? p.name : profiles.NAMES[type] + ' ' + (n + 1));
		this.closeEditors();
		const show = node => {
			box.innerHTML = '';
			box.appendChild(E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [p ? _('Profile %s').format(p.name) : _('New profile')]),
				row(_('Name'), name), node
			]));
		};
		const register = form => {
			tools.part(this, type, () => [name.value, form.value()], () => form.plan(name.value));
			/* a new Tor profile is complete as it opens */
			if (!p && !auto && type === 'tor') this.parts[this.parts.length - 1].was = null;
		};
		if (type === 'wireguard')
			return (p ? Promise.resolve({ id: p.id }) : callNew(type)).then(r => {
				if (!r.id) return report(r);
				const form = {};
				return wgedit.render(r.id, form).then(node => {
					show(node);
					const config = form.plan, was = JSON.stringify(form.value());
					const before = name.value;
					register({ value: form.value, plan: () => (JSON.stringify(form.value()) === was && p ? Promise.resolve({ changes: [] }) : config()).then(res => {
						if (!res || (p && name.value === before)) return res;
						return profiles.name(r.id, name.value).then(report).then(named =>
							named.error ? null : { changes: res.changes.concat(named.changes || []) });
					}) });
				});
			});
		const form = this.form(type, p, name);
		show(form.node);
		register(form);
	},

	/* the settings of the other types: the node, what was entered, and its changes */
	form(type, p, name) {
		const fields = {}, rows = [];
		const t = p || {};
		if (type === 'zerotier') {
			if (!p) {
				fields.network = input('text', '', '0123456789abcdef');
				rows.push(row(_('Network ID'), fields.network));
			} else
				rows.push(E('p', {}, [_('Network ID'), ': ', p.network]));
			rows.push(E('p', { 'class': 'cbi-value-description' }, [_('Connects your router to a private ZeroTier network. It works alongside the VPN and is not affected by the slide switch or the kill switch. Your devices reach the ZeroTier network through the router; internet traffic does not use it.')]));
		} else if (type === 'tor') {
			fields.exit_only = input('text', t.exit_only, 'de,ch');
			fields.exit_never = input('text', t.exit_never, 'us,gb');
			const advanced = E('div', {}, [
				E('p', {}, [_('ISO country codes, separated by commas. Leave empty for no restriction.'), ' ',
					link('https://manpages.debian.org/trixie/tor/torrc.5.en.html', 'ExitNodes, ExcludeExitNodes'), ', ',
					link('https://metrics.torproject.org/rs.html', 'Relay Search')]),
				E('p', {}, [_('A restriction needs about 10 MB of additional RAM, makes you easier to recognise and can slow down the connection. If no matching exit relay is available, connections fail.')]),
				row(_('Only these (ExitNodes)'), fields.exit_only),
				row(_('Never these (ExcludeExitNodes)'), fields.exit_never)
			]);
			const box = E('input', { 'type': 'checkbox', 'change': () => {
				advanced.style.display = box.checked ? '' : 'none';
				window.localStorage.setItem(ADVANCED, box.checked ? '1' : '0');
			} });
			box.checked = window.localStorage.getItem(ADVANCED) === '1';
			advanced.style.display = box.checked ? '' : 'none';
			rows.push(E('p', {}, [E('label', {}, [box, ' ', _('Advanced view')])]), advanced);
		} else if (type === 'openvpn') {
			fields.config = E('textarea', { 'class': 'cbi-input-textarea', 'rows': 6, 'style': 'width:100%', 'placeholder': p ? _('(unchanged)') : 'client\nremote vpn.example.net 1194 udp\n…' });
			const file = E('input', { 'type': 'file', 'accept': '.ovpn,.conf', 'change': () => {
				const f = file.files[0];
				if (f) f.text().then(text => { fields.config.value = text; });
			} });
			rows.push(row(_('.ovpn file'), file), row(_('or its text'), fields.config));
		} else if (type === 'ikev2') {
			fields.server = input('text', t.server, 'vpn.example.net');
			fields.remote_id = input('text', t.remote_id, _('(as the server)'));
			fields.config = E('textarea', { 'class': 'cbi-input-textarea', 'rows': 5, 'style': 'width:100%', 'placeholder': '-----BEGIN CERTIFICATE-----' });
			rows.push(row(_('Server'), fields.server), row(_('Server ID'), fields.remote_id),
				row(_('CA certificate (PEM; empty: the public ones)'), fields.config));
		} else {
			fields.server = input('text', t.server, 'vpn.example.net');
			fields.vpn_protocol = E('select', { 'class': 'cbi-input-select' },
				[['', 'AnyConnect / ocserv'], ['gp', 'GlobalProtect'], ['pulse', 'Pulse Secure'], ['nc', 'Juniper NC'], ['f5', 'F5'], ['fortinet', 'Fortinet'], ['array', 'Array']]
					.map(o => E('option', { 'value': o[0] }, [o[1]])));
			fields.serverhash = input('text', t.serverhash, 'pin-sha256:…');
			fields.authgroup = input('text', t.authgroup);
			fields.vpn_protocol.value = t.vpn_protocol || '';
			rows.push(row(_('Server'), fields.server), row(_('Protocol'), fields.vpn_protocol),
				row(_('Server certificate pin (self-signed only)'), fields.serverhash), row(_('Group'), fields.authgroup));
		}
		if (['openvpn', 'openconnect', 'ikev2'].indexOf(type) >= 0) {
			fields.username = input('text', t.username);
			fields.password = input('password', '', p ? _('(unchanged)') : '');
			rows.push(row(_('User name'), fields.username), row(_('Password'), fields.password));
		}
		const v = k => fields[k] ? fields[k].value : '';
		return {
			node: E('div', {}, rows),
			value: () => Object.keys(fields).map(v),
			plan: () => {
				/* a ZeroTier network has no settings of its own to change, and an OpenVPN profile
				   with nothing new in it keeps its file: only the name */
				const nameOnly = p && (type === 'zerotier' ||
					(type === 'openvpn' && !v('config').trim() && !v('password') && v('username') === (p.username || '')));
				return (nameOnly ? profiles.name(p.id, name.value) :
					callSet(type, p ? p.id : '', name.value, v('server'), v('username'), v('password'), v('serverhash'), v('vpn_protocol'),
						v('authgroup'), v('remote_id'), v('config'), v('network'), v('exit_only'), v('exit_never')))
					.then(res => res.error ? (report(res), null) : res);
			}
		};
	},

	torState(st) {
		const el = this.torBox;
		if (!el) return;
		let text;
		/* never claim a protection that is not there */
		if (typeof st.enabled !== 'boolean') text = _('Status unknown: the router did not answer.');
		else if (!st.enabled) text = _('Off: your devices use the internet directly.');
		else if (!st.blocking) text = _('Warning: Tor is switched on, but not active for your devices. They are using the internet directly. Turn Tor off and on again.');
		else if (!st.running) text = _('Tor is switched on but not running. Your devices are blocked.');
		else if (st.bootstrap < 100) text = _('Tor is connecting: %d %%. Your devices are blocked until it is ready.').format(st.bootstrap);
		else text = _('On: your devices use Tor.');
		el.innerHTML = '';
		el.appendChild(E('p', {}, [text]));
		if (st.enabled && st.blocking && st.running && st.bootstrap === 100) {
			el.appendChild(E('p', {}, [st.exit_ip
				? _('Exit: %s').format(st.exit_ip + (st.exit_cc ? ' (' + st.exit_cc.toUpperCase() + ')' : ''))
				: _('Exit: not known (yet).'), ' ', _('Other connections can use other exits.')]));
			el.appendChild(E('p', {}, [_('Check from a device: '), link('https://check.torproject.org', 'check.torproject.org')]));
			el.appendChild(E('p', {}, [E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, () => callNewid().then(report).then(() => this.refresh())) }, [_('New identity')]), ' ', _('Other circuits; the exit country can stay the same.')]));
		}
		if (st.enabled && st.blocking && st.running && st.vpn)
			el.appendChild(E('p', {}, [_('Tor over VPN: the local network only sees the VPN. The VPN operator can see that you use Tor.')]));
	},

	/* the types that are not installed, with the package of each and the way to it */
	packagesHint(types) {
		const missing = ['openvpn', 'openconnect', 'ikev2', 'zerotier', 'tor'].filter(t => types.indexOf(t) < 0);
		if (!missing.length) return '';
		return E('p', { 'class': 'cbi-map-descr' }, [
			_('More tunnel types are available as packages: %s.').format(missing.map(t => 'travelwrt-' + t).join(', ')), ' ',
			E('a', { 'href': L.url('admin/system/package-manager') + '?query=travelwrt' }, [_('Install in Software')]), ' ',
			_('(after a router restart, press "Update lists…" there first)')
		]);
	},

	pane(type) {
		const list = this.lists[type] = E('div', {}, [this.rows(type)]);
		const editor = this.editors[type] = E('div');
		const extra = [];
		if (type === 'tor') {
			this.torBox = E('div');
			extra.push(E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Capabilities')]), E('ul', {}, CAPABILITIES.map(t => E('li', {}, [t]))),
				E('h3', {}, [_('Limits')]), E('ul', {}, LIMITS.map(t => E('li', {}, [t])))
			]));
		}
		return E('div', {}, [
			E('div', { 'class': 'cbi-section' }, [
				this.torBox && type === 'tor' ? this.torBox : '', list,
				E('div', { 'class': 'right' }, [E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, () => this.edit(type, null)) }, [_('+ Add profile')])])
			]),
			editor
		].concat(extra));
	},

	/* one tab; the address keeps it (#wireguard, #tor, #switch) */
	show(id) {
		this.tabs.forEach(([p]) => {
			const pane = this.panes[p], tab = this.heads[p];
			pane.hidden = p !== id;
			tab.className = p === id ? 'cbi-tab' : 'cbi-tab-disabled';
			tab.firstChild.setAttribute('aria-selected', p === id ? 'true' : 'false');
		});
		this.tab = id;
		if (history.replaceState) history.replaceState(null, '', '#' + id);
		/* LuCI's Save & Apply reloads the page without the #part: the tab stays open */
		try { window.sessionStorage.setItem('travelwrt-tunnels-tab', id); } catch (e) {}
	},

	/* the tab to open: from the address, an old address of the pages before, or the last one */
	firstTab() {
		const known = p => this.tabs.some(([q]) => q === p);
		/* #status and #config were parts of the page VPN */
		const h = { 'status': 'wireguard', 'config': 'wireguard' }[(location.hash || '').slice(1)] || (location.hash || '').slice(1);
		if (known(h)) return h;
		const at = location.pathname + ' ' + '/' + (L.env.requestpath || []).join('/');
		if (known('switch') && /\/(vpn-switch|travelwrt-switch)\b/.test(at)) return 'switch';
		if (known('tor') && /\/tor\b/.test(at)) return 'tor';
		let last = null;
		try { last = window.sessionStorage.getItem('travelwrt-tunnels-tab'); } catch (e) {}
		return known(last) ? last : 'wireguard';
	},

	refresh() {
		return Promise.all([profiles.list(true), vs.load(), this.torBox ? L.resolveDefault(callTor(), {}) : null]).then(([st, v, tor]) => {
			if (st.profiles) {
				this.st = st;
				const note = this.pendingNote();
				this.note.innerHTML = '';
				if (note) this.note.appendChild(note);
				Object.keys(this.lists).forEach(t => {
					const node = this.rows(t);
					if (!this.lists[t].firstChild.isEqualNode(node)) this.lists[t].replaceChild(node, this.lists[t].firstChild);
				});
			}
			const old = document.getElementById('travelwrt-vpn-state');
			if (v && old) {
				const node = this.stateBox(v);
				if (!old.isEqualNode(node)) old.replaceWith(node);
			}
			if (tor) this.torState(tor);
		});
	},

	render([st, v, nets, switchOk]) {
		this.st = st;
		this.parts = [];
		this.lists = {};
		this.editors = {};
		this.torBox = null;
		const hasSwitch = !(v && v.has_switch === false);
		const types = st.types || ['wireguard'];
		this.tabs = types.map(t => [t, profiles.NAMES[t] || t]);
		if (switchOk) this.tabs.push(['switch', hasSwitch ? _('Switch & kill switch') : _('Kill switch')]);
		return (switchOk ? vswitch.render(st.profiles || [], !hasSwitch) : Promise.resolve(null)).then(switchForm => {
			this.switchForm = switchForm;
			this.panes = {};
			this.heads = {};
			const menu = E('ul', { 'class': 'cbi-tabmenu', 'role': 'tablist' }, this.tabs.map(([id, label]) =>
				this.heads[id] = E('li', { 'class': 'cbi-tab-disabled' }, [
					E('a', { 'href': '#' + id, 'role': 'tab', 'click': ev => { ev.preventDefault(); this.show(id); } }, [label])])));
			this.tabs.forEach(([id]) => {
				this.panes[id] = E('div', { 'role': 'tabpanel' }, id === 'switch' ? [switchForm.node] : [this.pane(id)]);
			});
			const page = E('div', {}, [
				E('h2', {}, [_('Tunnels')]),
				E('p', { 'class': 'cbi-map-descr' }, [hasSwitch
					? _('Only one tunnel can be active at a time. Turning one on turns the other off. The slide switch on the side of the router turns the active tunnel on and off.')
					: _('Only one tunnel can be active at a time. Turning one on turns the other off.')]),
				st.types ? this.packagesHint(st.types) : '',
				this.note = E('div', {}, [this.pendingNote()]),
				this.stateBox(v),
				menu
			].concat(this.tabs.map(([id]) => this.panes[id]), [
				links.more(['admin/network/network', 'admin/network/firewall', 'admin/network/dhcp', 'admin/system/leds', 'admin/network/mwan3'])
			]));
			const first = this.firstTab();
			this.show(first);
			/* nothing set up yet: the tab opens with the form for a first profile */
			if (first !== 'switch' && first !== 'tor' && !(st.profiles || []).some(p => p.type === first))
				this.edit(first, null, true);
			poll.add(() => this.refresh(), 5);
			return page;
		});
	}
});
