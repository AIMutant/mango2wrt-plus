'use strict';
'require view';
'require ui';
'require mg1300.qrcode as qr';
'require mg1300.tools as tools';
'require mg1300.links as links';

/* System ➔ More functions: schedule (#164), VPN exceptions (#166), WireGuard server (#168), the
   router's address range (#169) and the WAN socket (#165). */

const DAYS = [[1, _('Mon')], [2, _('Tue')], [3, _('Wed')], [4, _('Thu')], [5, _('Fri')], [6, _('Sat')], [0, _('Sun')]];
const text = (value, placeholder) => E('input', { 'type': 'text', 'class': 'cbi-input-text', 'value': value || '', 'placeholder': placeholder || '' });
const button = (cls, label, fn) => E('button', { 'class': 'btn cbi-button ' + cls, 'click': fn }, [label]);

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		return Promise.all([tools.schedule(), tools.exceptions(), tools.server(), tools.lan()].map(p => L.resolveDefault(p, {})));
	},

	section(id, title, about, body) {
		return E('div', { 'class': 'cbi-section', 'id': 'mg1300-x-' + id }, [E('h3', {}, [title]), E('p', { 'class': 'cbi-section-descr' }, [about])].concat(body));
	},

	redraw(id, call, fn) {
		return L.resolveDefault(call(), null).then(d => { if (d) document.getElementById('mg1300-x-' + id).replaceWith(fn.call(this, d)); });
	},

	/* ---- schedule ---- */
	schedule(s) {
		const row = (what, title) => {
			const c = s[what] || {}, days = String(c.days || (what === 'reboot' ? '0' : '0 1 2 3 4 5 6')).split(' ');
			const on = E('input', { 'type': 'checkbox', 'checked': c.enabled ? '' : null, 'aria-label': title });
			const time = (v, label) => E('input', { 'type': 'time', 'value': v, 'aria-label': label, 'style': 'width:auto' });
			const t1 = time(c.off || (what === 'reboot' ? '04:30' : '23:00'), _('off')), t2 = time(c.on || '06:30', _('on'));
			const boxes = DAYS.map(([n, name]) => [n, E('input', { 'type': 'checkbox', 'checked': days.indexOf(String(n)) >= 0 ? '' : null, 'aria-label': name }), name]);
			return E('div', { 'style': 'margin:.8em 0;padding-bottom:.8em;border-bottom:1px solid rgba(128,128,128,.2)' }, [
				E('label', {}, [on, ' ', E('strong', {}, [title])]),
				E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.6em;align-items:center;margin-top:.4em' }, [
					E('span', {}, [what === 'reboot' ? _('at') : _('off at'), ' ', t1]),
					what === 'reboot' ? '' : E('span', {}, [_('on at'), ' ', t2])
				].concat(boxes.map(b => E('label', { 'style': 'white-space:nowrap' }, [b[1], ' ', b[2]])), [
					button('cbi-button-save', _('Save'), ui.createHandlerFn(this, () => tools.check(tools.scheduleSet(what, on.checked ? 1 : 0, t1.value, t2.value,
						boxes.filter(b => b[1].checked).map(b => b[0]).join(' '))).then(res => {
						if (!res) return;
						tools.info(_('Saved. It takes effect at the next of these times.'));
						return this.redraw('schedule', tools.schedule, this.schedule);
					})))
				]))
			]);
		};
		return this.section('schedule', _('Schedule'),
			_('The days are the ones on which it goes off; on again at the next "on" time, also if that is the next morning. What you switch by hand in between stays. After a restart the Wi-Fi is on until the clock is set.')
				+ (s.clock === false ? ' ' + _('The clock is not set yet, the schedule waits for it.') : (s.now ? ' ' + _('The router\'s clock: %s.').format(s.now) : '')), [
			row('wifi', _('My Wi-Fi')), row('guest', _('Guest Wi-Fi')), row('leds', _('LEDs')), row('reboot', _('Restart the router')),
			E('p', { 'class': 'cbi-value-description' }, [_('Switching a Wi-Fi off or on also interrupts the Wi-Fi uplink for a moment.')])
		]);
	},

	/* ---- exceptions of the VPN ---- */
	exceptions(x) {
		const area = E('textarea', { 'rows': '4', 'style': 'width:100%', 'placeholder': 'example.com' }, [(x.domains || []).join('\n')]);
		return this.section('exceptions', _('VPN exceptions'),
			_('These domains, and everything below them, go out directly although the VPN is on, also past the kill switch. One per line. Works for devices that use this router as their DNS server; what a site loads from other domains still goes through the VPN.'), [
			area,
			E('div', { 'style': 'margin:.6em 0' }, [button('cbi-button-save', _('Save'), ui.createHandlerFn(this, () =>
				tools.check(tools.exceptionDomains(area.value.split(/[\s,;]+/).filter(Boolean).map(d => d.replace(/^https?:\/\//, '').replace(/^\*?\./, '').replace(/\/.*$/, '')).join(' '))).then(res => {
					if (!res) return;
					tools.info(_('Saved. Open pages may need to be loaded again.'));
					return this.redraw('exceptions', tools.exceptions, this.exceptions);
				})))]),
			E('p', {}, [_('Whole devices: %d.').format((x.devices || []).length), ' ', E('a', { 'href': L.url('admin/network/mg1300-devices') }, [_('Choose them under Devices')])])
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
		return this.section('server', _('WireGuard server'),
			_('Reach this router and its network from outside. The internet connection has to let it in: a public address, or a port forward in the router in front of this one. In hotels, trains and on mobile networks that is usually not possible.'), [
			tools.field(_('Address from outside'), host, _('A name (DynDNS) or IPv4 address under which the internet connection can be reached.')),
			tools.field(_('Port (UDP)'), port),
			E('div', { 'style': 'margin:.6em 0' }, [
				button('cbi-button-save', s.on ? _('Save') : _('Turn on'), ui.createHandlerFn(this, () => tools.check(tools.serverOn(host.value.trim(), port.value.trim())).then(res => {
					if (res && (s.devices || []).length && s.host !== host.value.trim()) tools.info(_('Devices already set up keep the old address; change it in their app.'));
					return res && again();
				}))), ' ',
				s.on ? button('', _('Turn off'), ui.createHandlerFn(this, () => tools.check(tools.serverOff()).then(res => res && again()))) : ''
			]),
			s.on || (s.devices || []).length ? E('table', { 'class': 'table' }, (s.devices || []).map(d => E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, [E('strong', {}, [d.name])]),
				E('td', { 'class': 'td' }, [d.address]),
				E('td', { 'class': 'td' }, [d.handshake_age >= 0 && d.handshake_age < 200 ? _('connected') : _('not connected')]),
				E('td', { 'class': 'td cbi-section-actions' }, [button('cbi-button-remove', _('Remove'), ui.createHandlerFn(this, () => {
					if (confirm(_('Remove %s? It can then no longer connect.').format(d.name))) return tools.check(tools.serverRemove(d.id)).then(res => res && again());
				}))])
			]))) : '',
			s.on ? E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.5em;align-items:center' }, [name, scope,
				button('cbi-button-add', _('Add a device'), ui.createHandlerFn(this, () => tools.check(tools.serverAdd(name.value.trim(), scope.value)).then(res => {
					if (!res) return;
					this.showConfig(name.value.trim(), res.config);
					return again();
				})))]) : ''
		]);
	},

	/* ---- address range and WAN socket ---- */
	lan(l) {
		const addr = text((l.conflict && l.conflict.network === 'lan' && l.free) || String(l.address || '').replace(/\/.*$/, ''));
		const c = l.conflict, other = c && c.network !== 'lan';
		const move = (a, net) => tools.check(tools.lanAddress(a, net)).then(res => {
			if (!res) return;
			if (net !== 'lan') { tools.info(_('Changed. The Wi-Fi restarts.')); return; }
			ui.showModal([_('New address')], [E('p', {}, [_('The router restarts its network. Connect your device to it again in half a minute, then open:')]),
				E('p', {}, [E('a', { 'href': 'http://' + res.address + '/' }, ['http://' + res.address + '/'])])]);
		});
		return this.section('lan', _('Address range and WAN socket'),
			_('The router\'s own network. If the network it connects to uses the same range, nothing works: choose another one then.'), [
			c ? E('p', { 'style': 'color:#c62828' }, ['⚠ ' + _('%s uses the same address range (%s) as %s.').format(tools.networkName(c.uplink), c.range, tools.networkName(c.network))]) : '',
			other && c.network === 'guest' && l.free ? E('p', {}, [button('cbi-button-action', _('Move the guest Wi-Fi to %s').format(l.free), ui.createHandlerFn(this, () => move(l.free, 'guest')))]) : '',
			other && c.network === 'wgs0' ? E('p', {}, [_('Remove the devices of the WireGuard server and turn it off and on: it then takes a free range.')]) : '',
			tools.field(_('Address of the router'), E('div', {}, [addr, ' ', button('cbi-button-save', _('Change'), ui.createHandlerFn(this, () => {
				if (confirm(_('Change the router\'s address to %s? All devices are disconnected for a moment, and this page moves to the new address.').format(addr.value.trim()))) return move(addr.value.trim(), 'lan');
			}))]), _('Ends in .1, for example %s.').format(l.free || '192.168.18.1')),
			tools.field(_('WAN socket'), l.wanport === 'lan'
				? button('', _('Is a LAN socket: make it the WAN socket again'), ui.createHandlerFn(this, () => tools.check(tools.lanWanport('wan')).then(res => res && this.redraw('lan', tools.lan, this.lan))))
				: button('', _('Use as a second LAN socket'), ui.createHandlerFn(this, () => {
					if (!confirm((l.wan_up ? _('The cable in the WAN socket is in use right now; the router loses that internet connection.') + ' ' : '')
						+ _('Plug only your own devices into it from now on. With a hotel\'s or another router\'s cable in it, the two networks would be joined: no protection, and devices get wrong addresses. Continue?'))) return;
					return tools.check(tools.lanWanport('lan')).then(res => res && this.redraw('lan', tools.lan, this.lan));
				})), _('For when the internet comes over Wi-Fi or the phone and the socket is free.'))
		]);
	},

	render([s, x, w, l]) {
		return E('div', {}, [
			E('h2', {}, [_('More functions')]),
			this.schedule(s), this.exceptions(x), this.server(w), this.lan(l),
			links.more(['admin/network/network', 'admin/network/firewall', 'admin/system/leds', 'admin/system/startup'])
		]);
	}
});
