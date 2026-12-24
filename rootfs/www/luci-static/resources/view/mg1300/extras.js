'use strict';
'require view';
'require rpc';
'require ui';
'require mg1300.qrcode as qr';
'require mg1300.tools as tools';
'require mg1300.links as links';
'require mg1300.toggle as toggle';

/* TravelWrt ➔ More functions: the router's admin password and time zone (from the setup assistant),
   schedule (#164), LEDs by state (#172), VPN exceptions (#166), WireGuard server (#168), the
   router's address range (#169), the WAN socket (#165) and the USB port's speed (openwrt-mango2 #8).
   One form with LuCI's own bar at the bottom (#295): the switches are fields of it, too. Only the
   admin password and the devices of the WireGuard server are set at once. */

const callSetupState = rpc.declare({ nobatch: true, object: 'mg1300-setup', method: 'state', params: ['staged'], expect: { '': {} } });
const callSystem = rpc.declare({ nobatch: true, object: 'mg1300-setup', method: 'system', params: ['password', 'zonename', 'timezone'], expect: { '': {} } });
const callTimezones = rpc.declare({ object: 'luci', method: 'getTimezones', expect: { '': {} } });

const DAYS = [[1, _('Mon')], [2, _('Tue')], [3, _('Wed')], [4, _('Thu')], [5, _('Fri')], [6, _('Sat')], [0, _('Sun')]];
const text = (value, placeholder) => E('input', { 'type': 'text', 'class': 'cbi-input-text', 'value': value || '', 'placeholder': placeholder || '' });
const button = (cls, label, fn) => E('button', { 'class': 'btn cbi-button ' + cls, 'click': fn }, [label]);

return view.extend({
	/* LuCI's own bar at the bottom: Save & Apply, Save, Reset (#295) */
	handleSave(ev) { return tools.formSave(this); },

	handleSaveApply(ev, mode) { return tools.formApply(this, mode); },

	handleReset() {
		return this.load().then(d => document.getElementById('mg1300-more').replaceWith(this.render(d)));
	},

	load() {
		return Promise.all([tools.schedule(1), tools.exceptions(1), tools.server(1), tools.lan(1), tools.leds(1), callSetupState(1), tools.usb(1), tools.ddns(1), callTimezones(), tools.hw(1)].map(p => L.resolveDefault(p, {}))
			.concat(tools.pending(['mg1300', 'network', 'firewall', 'dhcp', 'system', 'ddns'])));
	},

	/* a card; sw: its switch at the right of the head (#228) */
	section(id, title, about, body, sw) {
		const head = sw ? E('div', { 'class': 'mg1300-card-head', 'style': 'display:flex;align-items:center;justify-content:space-between;gap:1em' }, [E('h3', {}, [title]), sw]) : E('h3', {}, [title]);
		return E('div', { 'class': 'cbi-section', 'id': 'mg1300-x-' + id }, [head, E('p', { 'class': 'cbi-section-descr' }, [about])].concat(body));
	},

	/* the settings of a card that is off stay hidden; its switch opens them (#228) */
	settings(on, body) {
		return E('div', { 'class': 'mg1300-card-settings', 'hidden': on ? null : '' }, body);
	},

	/* one card again, after an action in it: the other cards keep their input */
	redraw(id, call, fn) {
		return L.resolveDefault(call(1), null).then(d => { if (d) document.getElementById('mg1300-x-' + id).replaceWith(fn.call(this, d)); });
	},

	/* ---- LEDs by state (#172) ---- */
	leds(d) {
		const STATES = [['vpn', _('VPN on')], ['vpn_starting', _('VPN starting, no answer yet')], ['online', _('Online without VPN')], ['offline', _('No internet')]];
		const LOOKS = [['off', _('off')], ['one on', _('LED 1 on')], ['one blink', _('LED 1 blinking')], ['one heartbeat', _('LED 1 heartbeat')],
			['two on', _('LED 2 on')], ['two blink', _('LED 2 blinking')], ['two heartbeat', _('LED 2 heartbeat')], ['both on', _('both on')], ['both blink', _('both blinking')]];
		const looks = d.looks || {};
		const sel = (cur, list) => E('select', { 'class': 'cbi-input-select' }, list.map(([v, t]) => E('option', { 'value': v, 'selected': v === cur ? '' : null }, [t])));
		const pick = STATES.map(([k]) => sel(looks[k] || 'off', LOOKS));
		const names = (d.all || []).map(n => [n, n]);
		const one = sel(d.one || '', [['', _('none')]].concat(names)), two = sel(d.two || '', [['', _('none')]].concat(names));
		const NOW = { vpn: _('VPN on'), vpn_starting: _('VPN starting'), online: _('online without VPN'), offline: _('no internet') };
		const box = this.settings(d.enabled, [
			tools.field(_('LED 1'), one), tools.field(_('LED 2'), two)
		].concat(STATES.map(([k, t], i) => tools.field(t, pick[i]))));
		const sw = toggle.field(!!d.enabled, _('LEDs by state'), box);
		tools.part(this, 'leds', () => [sw.checked, one.value, two.value].concat(pick.map(p => p.value)), () => tools.check(tools.ledsNames(one.value, two.value)).then(names =>
			names && tools.check(tools.ledsSet(sw.checked ? 1 : 0, pick[0].value, pick[1].value, pick[2].value, pick[3].value))
				.then(looks => looks && { changes: names.changes.concat(looks.changes) })));
		return this.section('leds', _('LEDs'),
			_('The LEDs show the state of the router. Boot, failsafe and updates keep OpenWrt\'s blinking; the slide switch or the schedule with "LEDs" turns both off, whatever the state.')
				+ (d.state ? ' ' + _('Now: %s.').format(NOW[d.state] || d.state) : '') + (d.off ? ' ' + _('Switched off right now.') : ''), [
			box
		], sw);
	},

	/* ---- the router: admin password (at once, as on LuCI's own page) and time zone ---- */
	/* the parts the travel functions use, found once after the install (mg1300-hw); each can be
	   switched by hand when the finding is wrong. A part not found: ask for support. */
	hwParts(hw) {
		if (!hw || !hw.found) return '';
		const PARTS = [['switch', _('Slide switch'), _('turns the VPN or another function on and off')],
			['leds', _('LEDs'), _('show the state of the router')],
			['usb3', _('USB 3 port'), _('can be held at USB 2.0 against noise on 2.4 GHz')]];
		const row = (p, title) => {
			const sw = toggle.field(!!hw[p], title);
			tools.part(this, 'hw-' + p, () => sw.checked, () => tools.check(tools.hwSet(p, sw.checked ? 1 : 0)));
			return toggle.row(!!hw[p], title, sw);
		};
		const missing = PARTS.filter(([p]) => !hw.found[p]).map(([, t]) => t);
		return E('div', { 'id': 'mg1300-x-parts' }, [
			E('h4', {}, [_('Parts of this router')]),
			E('div', { 'class': 'cbi-section-descr' }, [_('Found after the install. Pages and cards show only what is switched on here.')])
		].concat(PARTS.map(([p, title, what]) => E('div', {}, [
			row(p, title),
			E('div', { 'class': 'cbi-value-description', 'style': 'margin-top:-.2em;margin-bottom:.5em' }, [what + ' · ' + (hw.found[p] ? _('found') : _('not found'))])
		]))).concat(missing.length ? [E('p', { 'class': 'cbi-value-description' }, [
			_('Not found: %s. If your router has one, switch it on here; if it then does not work, please ask for support:').format(missing.join(', ')) + ' ',
			E('a', { 'href': 'https://github.com/AIMutant/travelwrt/issues/new?template=hardware_support.yml', 'target': '_blank', 'rel': 'noopener' }, [_('Hardware support request')])
		])] : []));
	},

	router(st, zones, hw) {
		const pw1 = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password' });
		const pw2 = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password' });
		/* zone names may hold a space or an underscore (Buenos Aires); one set that is not in the list
		   (the list did not load) stays as it is: the time zone is sent only when it was changed */
		const names = Object.keys(zones || {}).sort();
		const same = (a, b) => String(a || '').replace(/ /g, '_') === String(b || '').replace(/ /g, '_');
		const guess = (Intl.DateTimeFormat().resolvedOptions().timeZone || '');
		const set = st.zonename && st.zonename !== 'UTC' ? st.zonename : '';
		const current = set ? (names.find(n => same(n, set)) || set) : 'UTC';
		const list = ['UTC'].concat(names.filter(n => n !== 'UTC'));
		if (!list.includes(current)) list.push(current);
		const zone = E('select', { 'class': 'cbi-input-select' }, list.map(z =>
			E('option', { 'value': z, 'selected': z === current ? '' : null }, [z.replace(/_/g, ' ')])));
		/* after a flash the admin password comes with the Wi-Fi, on My Wi-Fi: set alone here, it
		   would end the first Wi-Fi at the next start before a Wi-Fi of your own exists */
		const first = st.password_set === false;
		tools.part(this, 'router', () => [pw1.value, pw2.value, zone.value], () => {
			const wrong = msg => { ui.addNotification(null, E('p', {}, [msg]), 'error'); return null; };
			if (pw1.value !== pw2.value) return wrong(_('The two admin passwords differ.'));
			const z = zone.value, changed = !same(z, st.zonename || 'UTC');
			const tz = z === 'UTC' ? 'UTC0' : ((zones[z] || {}).tzstring || '');
			if (changed && !tz) return wrong(_('Unknown time zone.'));
			return tools.check(callSystem(first ? '' : pw1.value, changed ? z : '', changed ? tz : '')).then(res => {
				if (!res || !pw1.value) return res;
				pw1.value = pw2.value = '';
				tools.info(_('The admin password is changed.'));
				return Object.assign({ told: true }, res);
			});
		});
		return this.section('router', _('Router'),
			_('The admin password of this web interface and of SSH (user root), and the time zone the router keeps its clock and its schedules in.'), [
			first ? E('p', { 'style': 'color:#c62828' }, ['⚠ ' + _('No admin password yet: anyone on the Wi-Fi can change the router.') + ' ',
				E('a', { 'href': L.url('admin/travel/wifi') }, [_('Set it on My Wi-Fi, together with your Wi-Fi.')])]) : '',
			first ? '' : tools.field(_('Admin password'), pw1, _('Leave empty to keep the current one. At least 6 characters.')),
			first ? '' : tools.field(_('Repeat'), pw2),
			tools.field(_('Time zone'), zone, names.includes(guess) && !same(guess, current) ? _('Your browser uses %s.').format(guess.replace(/_/g, ' ')) : ''),
			this.hwParts(hw)
		]);
	},

	/* ---- USB port at USB 2.0 (openwrt-mango2 #8) ---- */
	usb(u) {
		if (!u.superspeed_ports && !u.usb2_only) return '';
		const sw = toggle.field(!!u.usb2_only, _('USB 2.0 only'));
		tools.part(this, 'usb', () => sw.checked, () => tools.check(tools.usbSpeed(sw.checked ? 'usb2' : 'usb3')));
		const fast = (u.devices || []).filter(d => d.speed >= 5000).map(d => d.name);
		return this.section('usb', _('USB port'),
			_('USB 3 sends broadband noise around 2.4 GHz, and the port sits next to the antennas: a busy USB 3 stick or disk can make the Wi-Fi uplink on 2.4 GHz slow. At USB 2.0 the port is quiet, and slower (about 35 MB/s). Unmount a USB 3 disk before.'), [
			E('p', {}, [u.usb2_only ? _('The port works at USB 2.0 only.') : _('The port works at USB 3.')]),
			fast.length ? E('p', {}, [_('At USB 3 right now: %s.').format(fast.join(', '))]) : '',
			toggle.row(!!u.usb2_only, _('USB 2.0 only'), sw, _('After the change to USB 3 plug a device in anew.'))
		]);
	},

	/* ---- schedule ---- */
	schedule(s) {
		const row = (what, title) => {
			const c = s[what] || {}, days = String(c.days || (what === 'reboot' ? '0' : '0 1 2 3 4 5 6')).split(' ');
			const time = (v, label) => E('input', { 'type': 'time', 'value': v, 'aria-label': label, 'style': 'width:auto' });
			const t1 = time(c.off || (what === 'reboot' ? '04:30' : '23:00'), _('off')), t2 = time(c.on || '06:30', _('on'));
			const boxes = DAYS.map(([n, name]) => [n, E('input', { 'type': 'checkbox', 'checked': days.indexOf(String(n)) >= 0 ? '' : null, 'aria-label': name }), name]);
			const daysOn = () => boxes.filter(b => b[1].checked).map(b => b[0]).join(' ');
			/* hidden by the attribute on a wrapper: the inline display:flex of the line would win over it */
			const box = E('div', { 'hidden': c.enabled ? null : '' }, [E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.6em;align-items:center;margin-top:.4em' }, [
				E('span', {}, [what === 'reboot' ? _('at') : _('off at'), ' ', t1]),
				what === 'reboot' ? '' : E('span', {}, [_('on at'), ' ', t2])
			].concat(boxes.map(b => E('label', { 'style': 'white-space:nowrap' }, [b[1], ' ', b[2]]))))]);
			const sw = toggle.field(!!c.enabled, title, box);
			tools.part(this, 'schedule-' + what, () => [sw.checked, t1.value, t2.value, daysOn()], () => tools.check(tools.scheduleSet(what, sw.checked ? 1 : 0, t1.value, t2.value, daysOn())));
			return E('div', { 'style': 'margin:.8em 0;padding-bottom:.8em;border-bottom:1px solid rgba(128,128,128,.2)' }, [
				E('label', { 'class': 'mg1300-switch-row', 'style': 'display:inline-flex;align-items:center;gap:.6em;margin:0' }, [sw, E('strong', {}, [title])]),
				box
			]);
		};
		return this.section('schedule', _('Schedule'),
			_('The days are the ones on which it goes off; on again at the next "on" time, also if that is the next morning. What you switch by hand in between stays. After a restart the Wi-Fi is on until the clock is set.')
				+ (s.clock === false ? ' ' + _('The clock is not set yet, the schedule waits for it.') : (s.now ? ' ' + _('The router\'s clock: %s.').format(s.now) : '')), [
			row('wifi', _('My Wi-Fi')), row('guest', _('Guest Wi-Fi')), this.hw.leds ? row('leds', _('LEDs')) : '', row('reboot', _('Restart the router')),
			E('p', { 'class': 'cbi-value-description' }, [_('Switching a Wi-Fi off or on also interrupts the Wi-Fi uplink for a moment.')])
		]);
	},

	/* ---- exceptions of the VPN ---- */
	exceptions(x) {
		const area = E('textarea', { 'rows': '4', 'style': 'width:100%', 'placeholder': 'example.com' }, [(x.domains || []).join('\n')]);
		const direct = toggle.field(x.uplink_net === 'direct', _('Reach the uplink\'s network directly'));
		tools.part(this, 'domains', () => area.value, () => tools.check(tools.exceptionDomains(area.value.split(/[\s,;]+/).filter(Boolean)
			.map(d => d.replace(/^https?:\/\//, '').replace(/^\*?\./, '').replace(/\/.*$/, '')).join(' '))));
		tools.part(this, 'uplink', () => direct.checked, () => tools.check(tools.exceptionUplink(direct.checked ? 'direct' : 'vpn')));
		return this.section('exceptions', _('VPN exceptions'),
			_('These domains, and everything below them, go out directly although the VPN is on, also past the kill switch. One per line. Works for devices that use this router as their DNS server; what a site loads from other domains still goes through the VPN.'), [
			area,
			E('p', {}, [_('Whole devices: %d.').format((x.devices || []).length), ' ', E('a', { 'href': L.url('admin/travel/devices') }, [_('Choose them under Devices')])]),
			toggle.row(x.uplink_net === 'direct', _('Reach the uplink\'s network directly'), direct),
			E('p', { 'class': 'cbi-value-description' }, [_('Off (default): while the VPN is on, devices reach the network the router itself is in (the hotel network, or your home network when the VPN goes home) through the VPN, like everything else. On: directly, past the VPN and the kill switch, for a printer or a TV in that network.')])
		]);
	},

	/* ---- WireGuard server ---- */
	showConfig(name, conf) {
		const code = E('div', { 'style': 'width:17em;max-width:100%;background:#fff;padding:.3em;margin:auto' });
		try { code.appendChild(qr.svg(conf)); } catch (e) { code.style.display = 'none'; }
		ui.showModal([_('Configuration for %s').format(name)], [
			E('p', {}, [_('Scan it with the WireGuard app, or copy the text. It is shown only now: the router does not store the private key in it.')]),
			code,
			E('textarea', { 'readonly': '', 'rows': '12', 'style': 'width:100%;font-family:monospace;margin-top:.6em' }, [conf]),
			E('div', { 'class': 'right' }, [E('button', { 'class': 'btn cbi-button-action', 'click': ui.hideModal }, [_('Done')])])
		]);
	},

	server(s) {
		const again = () => new Promise(r => window.setTimeout(r, 1500)).then(() => this.redraw('server', tools.server, this.server));
		const host = text(s.host, 'vpn.example.net'), port = text(s.port || '51820');
		const name = text('', _('Name of the device'));
		const scope = E('select', { 'class': 'cbi-input-select' }, [E('option', { 'value': 'all' }, [_('everything through this router')]), E('option', { 'value': 'lan' }, [_('only this router\'s network')])]);
		const box = this.settings(s.on, [
			tools.field(_('Address from outside'), host, _('A name (DynDNS) or IPv4 address under which the internet connection can be reached.')),
			tools.field(_('Port (UDP)'), port)
		]);
		const sw = toggle.field(!!s.on, _('WireGuard server'), box);
		/* an address typed here counts more than the name of dynamic DNS from the same Save */
		this.hostTyped = () => sw.checked && host.value.trim() !== (s.host || '');
		tools.part(this, 'server', () => [sw.checked].concat(sw.checked ? [host.value, port.value] : []), () => {
			const devices = (s.devices || []).length;
			if (!sw.checked) {
				if (devices && !confirm(_('Turn the WireGuard server off? Your devices can no longer reach the router from outside; they stay set up for when it is on again.'))) return null;
				return tools.check(tools.serverOff());
			}
			/* it takes a free range, worked out from the settings that are saved already */
			if (!s.on && !devices && this.addressChanged()) {
				ui.addNotification(null, E('p', {}, [_('Save the new address of the router first, then turn the WireGuard server on.')]), 'error');
				return null;
			}
			return tools.check(tools.serverOn(host.value.trim(), port.value.trim())).then(res => {
				if (res && devices && s.host !== host.value.trim()) tools.info(_('Devices already set up keep the old address; change it in their app.'));
				return res;
			});
		});
		return this.section('server', _('WireGuard server'),
			_('Reach this router and its network from outside. The internet connection has to let it in: a public address, or a port forward in the router in front of this one. In hotels, trains and on mobile networks that is usually not possible.'), [
			box,
			s.on || (s.devices || []).length ? E('table', { 'class': 'table' }, (s.devices || []).map(d => E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, [E('strong', {}, [d.name])]),
				E('td', { 'class': 'td' }, [d.address]),
				E('td', { 'class': 'td' }, [d.handshake_age >= 0 && d.handshake_age < 200 ? _('connected') : _('not connected')]),
				E('td', { 'class': 'td cbi-section-actions' }, [button('cbi-button-remove', _('Remove'), ui.createHandlerFn(this, () => {
					if (confirm(_('Remove %s? It can then no longer connect.').format(d.name))) return tools.check(tools.serverRemove(d.id)).then(res => res && again());
				}))])
			]))) : '',
			s.on && !s.running ? E('p', {}, [_('Devices can be added once the server is applied and runs.')]) : '',
			s.on && s.running ? E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.5em;align-items:center' }, [name, scope,
				button('', _('Add a device'), ui.createHandlerFn(this, () => tools.check(tools.serverAdd(name.value.trim(), scope.value)).then(res => {
					if (!res) return;
					this.showConfig(name.value.trim(), res.config);
					return again();
				})))]) : ''
		], sw);
	},

	/* ---- dynamic DNS (#206) ---- */
	ddns(d) {
		const about = _('A name that follows the address from outside when it changes, for the WireGuard server at home. You need an account with a provider; the router tells it its address from outside every few minutes.');
		if (!d.installed)
			return this.section('ddns', _('Dynamic DNS'), about, [E('p', {}, [_('Needs the package ddns-scripts (about 90 KB): apk update && apk add ddns-scripts, then reload this page.')])]);
		const list = (d.providers || []).slice().sort(), own = d.provider && list.indexOf(d.provider) < 0;
		const provider = E('select', { 'class': 'cbi-input-select' }, [E('option', { 'value': '' }, [_('choose')])]
			.concat(list.map(p => E('option', { 'value': p, 'selected': p === d.provider ? '' : null }, [p])))
			.concat([E('option', { 'value': 'url', 'selected': own ? '' : null }, [_('update URL of my own')])]));
		const url = text(own ? d.provider : '', 'https://dyn.example.net/update?host=[DOMAIN]&ip=[IP]');
		const urlField = tools.field(_('Update URL'), url, _('[IP] is replaced by the address; also [DOMAIN], [USERNAME], [PASSWORD]. Put a token in the password field and [PASSWORD] in the URL: the URL is shown here.'));
		const show = () => { urlField.style.display = provider.value === 'url' ? '' : 'none'; };
		provider.addEventListener('change', show);
		const name = text(d.name, 'myhome.example.net'), user = text(d.user, _('as the provider says'));
		const pw = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password', 'placeholder': d.password_set ? _('stored: empty keeps it for this provider') : '' });
		const state = !d.on || this.pending ? '' : d.address
			? _('%s points to %s, last told %s ago.').format(d.name, d.address, d.updated_age != null ? '%t'.format(d.updated_age) : '?')
			: _('Not told yet.') + (d.running ? '' : ' ' + _('The updater is not running.'));
		const box = this.settings(d.on, [
			tools.field(_('Provider'), provider),
			urlField,
			tools.field(_('Name'), name, _('The name at the provider; the WireGuard server then uses it as its address from outside.')),
			tools.field(_('User name'), user),
			tools.field(_('Password or token'), pw)
		]);
		const sw = toggle.field(!!d.on, _('Dynamic DNS'), box);
		tools.part(this, 'ddns', () => [sw.checked].concat(sw.checked ? [provider, url, name, user, pw].map(i => i.value) : []), () => tools.check(sw.checked
			? tools.ddnsSet(provider.value === 'url' ? url.value.trim() : provider.value, name.value.trim(), user.value.trim(), pw.value) : tools.ddnsOff()).then(res => {
			if (res && res.changes && this.hostTyped && this.hostTyped())
				res.changes = res.changes.filter(c => !(c[1] === 'mg1300' && c[2] === 'wgserver' && c[3] === 'host'));
			return res;
		}));
		const node = this.section('ddns', _('Dynamic DNS'), about, [
			state ? E('p', {}, [state]) : '',
			d.on && d.error ? E('p', { 'style': 'color:#c62828' }, [d.error]) : '',
			d.certificates ? '' : E('p', { 'style': 'color:#c62828' }, [_('No certificates for https: apk add ca-bundle.')]),
			box
		], sw);
		show();
		return node;
	},

	/* ---- address range and WAN socket ---- */
	lan(l) {
		const addr = text(String(l.address || '').replace(/\/.*$/, ''));
		const c = l.conflict, other = c && c.network !== 'lan';
		const was = addr.value;
		this.addressChanged = () => addr.value !== was;
		const wan = toggle.field(l.wanport === 'lan', _('Use as a second LAN socket'));
		tools.part(this, 'address', () => addr.value, () => tools.check(tools.lanAddress(addr.value.trim(), 'lan')).then(res => {
			/* LuCI asks at the apply: checked or unchecked */
			if (res) this.staged = () => { this.staged = null; ui.addNotification(null, E('p', {}, [_('After the apply the router is at %s: connect your device to it again, open the address and log in within %d seconds, otherwise the old address comes back. "Apply unchecked" keeps the new one in any case.').format(res.address, L.env.apply_rollback || 90), ' ',
				E('a', { 'href': 'http://' + res.address + '/' }, ['http://' + res.address + '/'])]), 'info'); };
			return res;
		}));
		tools.part(this, 'wanport', () => wan.checked, () => {
			if (wan.checked && !confirm((l.wan_up ? _('The cable in the WAN socket is in use right now; the router loses that internet connection.') + ' ' : '')
				+ _('Plug only your own devices into it from now on. With a hotel\'s or another router\'s cable in it, the two networks would be joined: no protection, and devices get wrong addresses. Continue?'))) return null;
			return tools.check(tools.lanWanport(wan.checked ? 'lan' : 'wan'));
		});
		return this.section('lan', _('Address range and WAN socket'),
			_('The router\'s own network. If the network it connects to uses the same range, nothing works: choose another one then.'), [
			c ? E('p', { 'style': 'color:#c62828' }, ['⚠ ' + _('%s uses the same address range (%s) as %s.').format(tools.networkName(c.uplink), c.range, tools.networkName(c.network))]) : '',
			other && c.network === 'guest' && l.free ? E('p', {}, [button('', _('Move the guest Wi-Fi to %s').format(l.free), ui.createHandlerFn(this, () => tools.check(tools.lanAddress(l.free, 'guest')).then(res => res && tools.stage(res).then(() => this.redraw('lan', tools.lan, this.lan)))))]) : '',
			other && c.network === 'wgs0' ? E('p', {}, [_('Remove the devices of the WireGuard server and turn it off and on: it then takes a free range.')]) : '',
			tools.field(_('Address of the router'), addr, _('Ends in .1, for example %s.').format(l.free || '192.168.18.1')),
			tools.field(_('WAN socket'), toggle.row(l.wanport === 'lan', _('Use as a second LAN socket'), wan), _('For when the internet comes over Wi-Fi or the phone and the socket is free.'))
		]);
	},

	render([s, x, w, l, d, st, u, n, z, hw, pending]) {
		this.parts = [];
		this.staged = null;
		this.pending = pending;
		/* parts not in use (mg1300-hw): their cards stay hidden; an older backend without "hw": all shown */
		this.hw = Object.assign({ switch: true, leds: true, usb3: true }, hw && hw.found ? hw : {});
		return E('div', { 'id': 'mg1300-more' }, [
			E('h2', {}, [_('More functions')]),
			tools.pendingNote(pending),
			this.router(st, z, hw), this.schedule(s), this.hw.leds ? this.leds(d) : '', this.exceptions(x), this.server(w), this.ddns(n), this.lan(l), this.hw.usb3 ? this.usb(u) : '',
			links.more(['admin/network/network', 'admin/network/firewall', 'admin/system/leds', 'admin/system/startup'])
		]);
	}
});
