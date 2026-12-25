'use strict';
'require view';
'require rpc';
'require ui';
'require travelwrt.qrcode as qr';
'require travelwrt.tools as tools';
'require travelwrt.links as links';
'require travelwrt.toggle as toggle';

/* TravelWrt ➔ More functions: the router's admin password and time zone (from the setup assistant),
   schedule (#164), LEDs by state (#172), VPN exceptions (#166), WireGuard server (#168), the
   router's address range (#169), the WAN port (#165) and the USB port's speed (openwrt-mango2 #8).
   One form with LuCI's own bar at the bottom (#295): the switches are fields of it, too. Only the
   admin password and the devices of the WireGuard server are set at once. */

const callSetupState = rpc.declare({ nobatch: true, object: 'travelwrt-setup', method: 'state', params: ['staged'], expect: { '': {} } });
const callSystem = rpc.declare({ nobatch: true, object: 'travelwrt-setup', method: 'system', params: ['password', 'zonename', 'timezone'], expect: { '': {} } });
const callTimezones = rpc.declare({ object: 'luci', method: 'getTimezones', expect: { '': {} } });

const DAYS = [[1, _('Mon')], [2, _('Tue')], [3, _('Wed')], [4, _('Thu')], [5, _('Fri')], [6, _('Sat')], [0, _('Sun')]];
const text = (value, placeholder) => E('input', { 'type': 'text', 'class': 'cbi-input-text', 'value': value || '', 'placeholder': placeholder || '' });
const button = (cls, label, fn) => E('button', { 'class': 'btn cbi-button ' + cls, 'click': fn }, [label]);

return view.extend({
	/* LuCI's own bar at the bottom: Save & Apply, Save, Reset (#295) */
	handleSave(ev) { return tools.formSave(this); },

	handleSaveApply(ev, mode) { return tools.formApply(this, mode); },

	handleReset() {
		return this.load().then(d => document.getElementById('travelwrt-more').replaceWith(this.render(d)));
	},

	load() {
		return Promise.all([tools.schedule(1), tools.exceptions(1), tools.server(1), tools.lan(1), tools.leds(1), callSetupState(1), tools.usb(1), tools.ddns(1), callTimezones(), tools.hw(1)].map(p => L.resolveDefault(p, {}))
			.concat(tools.pending(['travelwrt', 'network', 'firewall', 'dhcp', 'system', 'ddns'])));
	},

	/* a card; sw: its switch at the right of the head (#228) */
	section(id, title, about, body, sw) {
		const head = sw ? E('div', { 'class': 'travelwrt-card-head', 'style': 'display:flex;align-items:center;justify-content:space-between;gap:1em' }, [E('h3', {}, [title]), sw]) : E('h3', {}, [title]);
		return E('div', { 'class': 'cbi-section', 'id': 'travelwrt-x-' + id }, [head, E('p', { 'class': 'cbi-section-descr' }, [about])].concat(body));
	},

	/* the settings of a card that is off stay hidden; its switch opens them (#228) */
	settings(on, body) {
		return E('div', { 'class': 'travelwrt-card-settings', 'hidden': on ? null : '' }, body);
	},

	/* one card again, after an action in it: the other cards keep their input */
	redraw(id, call, fn) {
		return L.resolveDefault(call(1), null).then(d => { if (d) document.getElementById('travelwrt-x-' + id).replaceWith(fn.call(this, d)); });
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
			_('The LEDs show the state of the router. During startup, failsafe mode and updates they blink as usual in OpenWrt. If the slide switch or the schedule turns the LEDs off, they stay off in every state.')
				+ (d.state ? ' ' + _('Now: %s.').format(NOW[d.state] || d.state) : '') + (d.off ? ' ' + _('Switched off right now.') : ''), [
			box
		], sw);
	},

	/* ---- the router: admin password (at once, as on LuCI's own page) and time zone ---- */
	/* the parts the travel functions use, found once after the install (travelwrt-hw); each can be
	   switched by hand when the finding is wrong. A part not found: ask for support. */
	hwParts(hw) {
		if (!hw || !hw.found) return '';
		const PARTS = [['switch', _('Slide switch'), _('turns the VPN or another function on and off')],
			['leds', _('LEDs'), _('show the state of the router')],
			['usb3', _('USB 3 port'), _('can be limited to USB 2.0 to avoid interference with 2.4 GHz Wi-Fi')]];
		const row = (p, title) => {
			const sw = toggle.field(!!hw[p], title);
			tools.part(this, 'hw-' + p, () => sw.checked, () => tools.check(tools.hwSet(p, sw.checked ? 1 : 0)));
			return toggle.row(!!hw[p], title, sw);
		};
		const missing = PARTS.filter(([p]) => !hw.found[p]).map(([, t]) => t);
		return E('div', { 'id': 'travelwrt-x-parts' }, [
			E('h4', {}, [_('Parts of this router')]),
			E('div', { 'class': 'cbi-section-descr' }, [_('Detected during installation. Only the parts switched on here are shown on the other pages.')])
		].concat(PARTS.map(([p, title, what]) => E('div', {}, [
			row(p, title),
			E('div', { 'class': 'cbi-value-description', 'style': 'margin-top:-.2em;margin-bottom:.5em' }, [what + ' · ' + (hw.found[p] ? _('found') : _('not found'))])
		]))).concat(missing.length ? [E('p', { 'class': 'cbi-value-description' }, [
			_('Not detected: %s. If your router does have it, switch it on here. If it does not work, please request support:').format(missing.join(', ')) + ' ',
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
			if (pw1.value !== pw2.value) return wrong(_('The two admin passwords do not match.'));
			const z = zone.value, changed = !same(z, st.zonename || 'UTC');
			const tz = z === 'UTC' ? 'UTC0' : ((zones[z] || {}).tzstring || '');
			if (changed && !tz) return wrong(_('Unknown time zone.'));
			return tools.check(callSystem(first ? '' : pw1.value, changed ? z : '', changed ? tz : '')).then(res => {
				if (!res || !pw1.value) return res;
				pw1.value = pw2.value = '';
				tools.info(_('The admin password has been changed.'));
				return Object.assign({ told: true }, res);
			});
		});
		return this.section('router', _('Router'),
			_('The admin password for this web interface and for SSH (user root), and the time zone for the clock and all schedules.'), [
			first ? E('p', { 'style': 'color:#c62828' }, ['⚠ ' + _('No admin password is set. Anyone connected to the Wi-Fi can change the router\'s settings.') + ' ',
				E('a', { 'href': L.url('admin/travel/wifi') }, [_('Set it on My Wi-Fi, together with your Wi-Fi.')])]) : '',
			first ? '' : tools.field(_('Admin password'), pw1, _('At least 6 characters. Leave empty to keep the current password.')),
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
			_('USB 3 devices can interfere with 2.4 GHz Wi-Fi, because the USB port is close to the antennas. If the Wi-Fi uplink becomes slow while a USB 3 drive is in use, limit the port to USB 2.0. The drive is then slower (about 35 MB/s). Unmount the drive before you change this.'), [
			E('p', {}, [u.usb2_only ? _('The port is limited to USB 2.0.') : _('The port runs at USB 3.')]),
			fast.length ? E('p', {}, [_('Connected at USB 3: %s.').format(fast.join(', '))]) : '',
			toggle.row(!!u.usb2_only, _('USB 2.0 only'), sw, _('After switching back to USB 3, unplug the device and plug it in again.'))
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
				E('label', { 'class': 'travelwrt-switch-row', 'style': 'display:inline-flex;align-items:center;gap:.6em;margin:0' }, [sw, E('strong', {}, [title])]),
				box
			]);
		};
		return this.section('schedule', _('Schedule'),
			_('Select the days on which it turns off. It turns on again at the next "on" time, even if that is the next morning. If you switch something by hand in between, it stays that way until the next scheduled time. After a restart the Wi-Fi stays on until the router\'s clock is set.')
				+ (s.clock === false ? ' ' + _('The clock is not set yet. The schedule starts as soon as it is.') : (s.now ? ' ' + _('The router\'s clock: %s.').format(s.now) : '')), [
			row('wifi', _('My Wi-Fi')), row('guest', _('Guest Wi-Fi')), this.hw.leds ? row('leds', _('LEDs')) : '', row('reboot', _('Restart the router')),
			E('p', { 'class': 'cbi-value-description' }, [_('When a Wi-Fi is turned on or off, the Wi-Fi uplink is interrupted for a moment.')])
		]);
	},

	/* ---- exceptions of the VPN ---- */
	exceptions(x) {
		const area = E('textarea', { 'rows': '4', 'style': 'width:100%', 'placeholder': 'example.com' }, [(x.domains || []).join('\n')]);
		const direct = toggle.field(x.uplink_net === 'direct', _('Access the uplink\'s network directly'));
		tools.part(this, 'domains', () => area.value, () => tools.check(tools.exceptionDomains(area.value.split(/[\s,;]+/).filter(Boolean)
			.map(d => d.replace(/^https?:\/\//, '').replace(/^\*?\./, '').replace(/\/.*$/, '')).join(' '))));
		tools.part(this, 'uplink', () => direct.checked, () => tools.check(tools.exceptionUplink(direct.checked ? 'direct' : 'vpn')));
		return this.section('exceptions', _('VPN exceptions'),
			_('These domains and their subdomains bypass the VPN and the kill switch. Enter one per line. This works for devices that use this router as their DNS server. Content that a website loads from other domains still goes through the VPN.'), [
			area,
			E('p', {}, [_('Devices that bypass the VPN: %d.').format((x.devices || []).length), ' ', E('a', { 'href': L.url('admin/travel/devices') }, [_('Select them under Devices')])]),
			toggle.row(x.uplink_net === 'direct', _('Access the uplink\'s network directly'), direct),
			E('p', { 'class': 'cbi-value-description' }, [_('The uplink\'s network is the one the router is connected to, for example the hotel network. Off (default): traffic to it goes through the VPN like everything else. On: your devices reach it directly, bypassing the VPN and the kill switch, for example to use a printer or TV there.')])
		]);
	},

	/* ---- WireGuard server ---- */
	showConfig(name, conf) {
		const code = E('div', { 'style': 'width:17em;max-width:100%;background:#fff;padding:.3em;margin:auto' });
		try { code.appendChild(qr.svg(conf)); } catch (e) { code.style.display = 'none'; }
		ui.showModal([_('Configuration for %s').format(name)], [
			E('p', {}, [_('Scan the code with the WireGuard app, or copy the text. It is shown only once, because the router does not store the private key.')]),
			code,
			E('textarea', { 'readonly': '', 'rows': '12', 'style': 'width:100%;font-family:monospace;margin-top:.6em' }, [conf]),
			E('div', { 'class': 'right' }, [E('button', { 'class': 'btn cbi-button-action', 'click': ui.hideModal }, [_('Done')])])
		]);
	},

	server(s) {
		const again = () => new Promise(r => window.setTimeout(r, 1500)).then(() => this.redraw('server', tools.server, this.server));
		const host = text(s.host, 'vpn.example.net'), port = text(s.port || '51820');
		const name = text('', _('Name of the device'));
		const scope = E('select', { 'class': 'cbi-input-select' }, [E('option', { 'value': 'all' }, [_('all traffic through this router')]), E('option', { 'value': 'lan' }, [_('only this router\'s network')])]);
		const box = this.settings(s.on, [
			tools.field(_('Address from outside'), host, _('The host name (DynDNS) or IPv4 address at which this router can be reached from the internet.')),
			tools.field(_('Port (UDP)'), port)
		]);
		const sw = toggle.field(!!s.on, _('WireGuard server'), box);
		/* an address typed here counts more than the name of dynamic DNS from the same Save */
		this.hostTyped = () => sw.checked && host.value.trim() !== (s.host || '');
		tools.part(this, 'server', () => [sw.checked].concat(sw.checked ? [host.value, port.value] : []), () => {
			const devices = (s.devices || []).length;
			if (!sw.checked) {
				if (devices && !confirm(_('Turn the WireGuard server off? Your devices can then no longer reach the router from outside. They stay set up and work again when you turn the server back on.'))) return null;
				return tools.check(tools.serverOff());
			}
			/* it takes a free range, worked out from the settings that are saved already */
			if (!s.on && !devices && this.addressChanged()) {
				ui.addNotification(null, E('p', {}, [_('Please save the new address of the router first, then turn on the WireGuard server.')]), 'error');
				return null;
			}
			return tools.check(tools.serverOn(host.value.trim(), port.value.trim())).then(res => {
				if (res && devices && s.host !== host.value.trim()) tools.info(_('Devices that are already set up still use the old address. Please change it in their WireGuard app.'));
				return res;
			});
		});
		return this.section('server', _('WireGuard server'),
			_('Access this router and its network from anywhere. This requires a public IP address, or a port forwarding rule in the router in front of this one. In hotels, on trains and in mobile networks this is usually not possible.'), [
			box,
			s.on || (s.devices || []).length ? E('table', { 'class': 'table' }, (s.devices || []).map(d => E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, [E('strong', {}, [d.name])]),
				E('td', { 'class': 'td' }, [d.address]),
				E('td', { 'class': 'td' }, [d.handshake_age >= 0 && d.handshake_age < 200 ? _('connected') : _('not connected')]),
				E('td', { 'class': 'td cbi-section-actions' }, [button('cbi-button-remove', _('Remove'), ui.createHandlerFn(this, () => {
					if (confirm(_('Remove %s? This device will no longer be able to connect.').format(d.name))) return tools.check(tools.serverRemove(d.id)).then(res => res && again());
				}))])
			]))) : '',
			s.on && !s.running ? E('p', {}, [_('You can add devices as soon as the server is applied and running.')]) : '',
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
		const about = _('Gives your router a fixed host name, even if its public IP address changes, for example for the WireGuard server at home. You need an account with a dynamic DNS provider. The router checks its public address every few minutes and reports changes to the provider.');
		if (!d.installed)
			return this.section('ddns', _('Dynamic DNS'), about, [E('p', {}, [_('This function requires the package ddns-scripts (about 90 KB). Install it with "apk update && apk add ddns-scripts", then reload this page.')])]);
		const list = (d.providers || []).slice().sort(), own = d.provider && list.indexOf(d.provider) < 0;
		const provider = E('select', { 'class': 'cbi-input-select' }, [E('option', { 'value': '' }, [_('choose')])]
			.concat(list.map(p => E('option', { 'value': p, 'selected': p === d.provider ? '' : null }, [p])))
			.concat([E('option', { 'value': 'url', 'selected': own ? '' : null }, [_('update URL of my own')])]));
		const url = text(own ? d.provider : '', 'https://dyn.example.net/update?host=[DOMAIN]&ip=[IP]');
		const urlField = tools.field(_('Update URL'), url, _('The router replaces [IP], [DOMAIN], [USERNAME] and [PASSWORD] with the actual values. Enter a token in the password field and use [PASSWORD] in the URL, because the URL is shown on this page.'));
		const show = () => { urlField.style.display = provider.value === 'url' ? '' : 'none'; };
		provider.addEventListener('change', show);
		const name = text(d.name, 'myhome.example.net'), user = text(d.user, _('as the provider says'));
		const pw = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password', 'placeholder': d.password_set ? _('stored') : '' });
		const state = !d.on || this.pending ? '' : d.address
			? _('%s points to %s, last updated %s ago.').format(d.name, d.address, d.updated_age != null ? '%t'.format(d.updated_age) : '?')
			: _('No update has been sent yet.') + (d.running ? '' : ' ' + _('The updater is not running.'));
		const box = this.settings(d.on, [
			tools.field(_('Provider'), provider),
			urlField,
			tools.field(_('Name'), name, _('The host name from your provider. The WireGuard server uses it as its public address.')),
			tools.field(_('User name'), user),
			tools.field(_('Password or token'), pw, d.password_set ? _('Leave empty to keep the stored one. If you change the provider or the update URL, enter it again.') : null)
		]);
		const sw = toggle.field(!!d.on, _('Dynamic DNS'), box);
		tools.part(this, 'ddns', () => [sw.checked].concat(sw.checked ? [provider, url, name, user, pw].map(i => i.value) : []), () => tools.check(sw.checked
			? tools.ddnsSet(provider.value === 'url' ? url.value.trim() : provider.value, name.value.trim(), user.value.trim(), pw.value) : tools.ddnsOff()).then(res => {
			if (res && res.changes && this.hostTyped && this.hostTyped())
				res.changes = res.changes.filter(c => !(c[1] === 'travelwrt' && c[2] === 'wgserver' && c[3] === 'host'));
			return res;
		}));
		const node = this.section('ddns', _('Dynamic DNS'), about, [
			state ? E('p', {}, [state]) : '',
			d.on && d.error ? E('p', { 'style': 'color:#c62828' }, [d.error]) : '',
			d.certificates ? '' : E('p', { 'style': 'color:#c62828' }, [_('Certificates for HTTPS are missing. Install them with "apk add ca-bundle".')]),
			box
		], sw);
		show();
		return node;
	},

	/* ---- address range and WAN port ---- */
	lan(l) {
		const addr = text(String(l.address || '').replace(/\/.*$/, ''));
		const c = l.conflict, other = c && c.network !== 'lan';
		const was = addr.value;
		this.addressChanged = () => addr.value !== was;
		const wan = toggle.field(l.wanport === 'lan', _('Use as an additional LAN port'));
		tools.part(this, 'address', () => addr.value, () => tools.check(tools.lanAddress(addr.value.trim(), 'lan')).then(res => {
			/* LuCI asks at the apply: checked or unchecked */
			if (res) this.staged = () => { this.staged = null; ui.addNotification(null, E('p', {}, [_('After you apply this, the router\'s address is %s. Reconnect your device, open the new address and log in within %d seconds; otherwise the router returns to the old address. "Apply unchecked" keeps the new address in any case.').format(res.address, L.env.apply_rollback || 90), ' ',
				E('a', { 'href': 'http://' + res.address + '/' }, ['http://' + res.address + '/'])]), 'info'); };
			return res;
		}));
		tools.part(this, 'wanport', () => wan.checked, () => {
			if (wan.checked && !confirm((l.wan_up ? _('The cable in the WAN port is currently in use. The router will lose this internet connection.') + ' ' : '')
				+ _('From now on, only connect your own devices to this port. A cable from a hotel or another router would join both networks: your devices would be unprotected and could get wrong addresses. Continue?'))) return null;
			return tools.check(tools.lanWanport(wan.checked ? 'lan' : 'wan'));
		});
		return this.section('lan', _('Address range and WAN port'),
			_('The address range of your own network. If the network the router is connected to uses the same range, the connection does not work. In that case, choose a different one.'), [
			c ? E('p', { 'style': 'color:#c62828' }, ['⚠ ' + _('%s uses the same address range (%s) as %s.').format(tools.networkName(c.uplink), c.range, tools.networkName(c.network))]) : '',
			other && c.network === 'guest' && l.free ? E('p', {}, [button('', _('Move the guest Wi-Fi to %s').format(l.free), ui.createHandlerFn(this, () => tools.check(tools.lanAddress(l.free, 'guest')).then(res => res && tools.stage(res).then(() => this.redraw('lan', tools.lan, this.lan)))))]) : '',
			other && c.network === 'wgs0' ? E('p', {}, [_('Remove the devices of the WireGuard server, then turn it off and on again. It then uses a free address range.')]) : '',
			tools.field(_('Address of the router'), addr, _('Must end in .1, for example %s.').format(l.free || '192.168.18.1')),
			tools.field(_('WAN port'), toggle.row(l.wanport === 'lan', _('Use as an additional LAN port'), wan), _('Useful when the internet comes through Wi-Fi or a phone and the port is not needed.'))
		]);
	},

	render([s, x, w, l, d, st, u, n, z, hw, pending]) {
		this.parts = [];
		this.staged = null;
		this.pending = pending;
		/* parts not in use (travelwrt-hw): their cards stay hidden; an older backend without "hw": all shown */
		this.hw = Object.assign({ switch: true, leds: true, usb3: true }, hw && hw.found ? hw : {});
		return E('div', { 'id': 'travelwrt-more' }, [
			E('h2', {}, [_('More functions')]),
			tools.pendingNote(pending),
			this.router(st, z, hw), this.schedule(s), this.hw.leds ? this.leds(d) : '', this.exceptions(x), this.server(w), this.ddns(n), this.lan(l), this.hw.usb3 ? this.usb(u) : '',
			links.more(['admin/network/network', 'admin/network/firewall', 'admin/system/leds', 'admin/system/startup'])
		]);
	}
});
