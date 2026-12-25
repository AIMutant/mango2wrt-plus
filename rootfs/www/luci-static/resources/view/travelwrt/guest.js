'use strict';
'require view';
'require ui';
'require travelwrt.qrcode as qr';
'require travelwrt.tools as tools';
'require travelwrt.toggle as toggle';
'require travelwrt.links as links';

/* TravelWrt ➔ Guest Wi-Fi (#162) */

return view.extend({
	/* LuCI's own bar at the bottom: Save & Apply, Save, Reset (#295) */
	handleSave(ev) { return tools.formSave(this); },

	handleSaveApply(ev, mode) { return tools.formApply(this, mode); },

	handleReset() { return this.refresh(); },

	load() {
		return Promise.all([L.resolveDefault(tools.guest(1), {}), tools.pending(['network', 'dhcp', 'firewall', 'travelwrt', 'wireless'], s => /^guest/.test(s))])
			.then(([g, pending]) => Object.assign({}, g, { pending: pending }));
	},

	refresh() {
		return this.load().then(g => document.getElementById('travelwrt-guest').replaceWith(this.page(g)));
	},

	restarting() {
		tools.info(_('The Wi-Fi is restarting. Your device and the Wi-Fi uplink may be disconnected for a moment.'));
		return this.refresh();
	},

	page(g) {
		this.parts = [];
		if (g.foreign)
			return E('div', { 'id': 'travelwrt-guest', 'class': 'cbi-section' }, [E('p', {}, [_('A network named "guest" already exists, but was not created here. This page does not change it. You can find it under Network ➔ Interfaces.')])]);
		const ssid = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': '32', 'value': g.ssid || '', 'placeholder': _('Name of the guest Wi-Fi') });
		const key = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': '63', 'autocomplete': 'off', 'value': g.key || '', 'placeholder': _('8 to 63 characters') });
		const wpa3 = E('input', { 'type': 'checkbox', 'checked': /^sae/.test(g.encryption || '') ? '' : null });
		const suggest = E('button', { 'class': 'btn cbi-button', 'click': ev => {
			ev.preventDefault();
			/* no letters that are easily confused; rejecting the rest keeps all equally likely */
			const abc = 'abcdefghjkmnpqrstuvwxyz23456789', out = [];
			while (out.length < 12) window.crypto.getRandomValues(new Uint8Array(24)).forEach(b => { if (b < 248 && out.length < 12) out.push(abc[b % 31]); });
			key.value = out.join('');
		} }, [_('Suggest one')]);
		tools.part(this, 'guest', () => [ssid.value, key.value, wpa3.checked], () => tools.check(tools.guestSet(ssid.value, key.value, wpa3.checked ? 1 : 0)));
		const code = E('div', { 'style': 'width:12em;height:12em;background:#fff;padding:.3em;border-radius:.3em' });
		try { if (g.on) code.appendChild(qr.svg(qr.wifiText(g.ssid, g.key, g.encryption, false))); } catch (e) { code.style.display = 'none'; }
		return E('div', { 'id': 'travelwrt-guest' }, [
			/* on and off at once (#228), as Disable on LuCI's Wireless page; not while settings wait */
			g.configured && !g.pending ? E('div', { 'class': 'cbi-section' }, [
				E('div', { 'class': 'travelwrt-card-head', 'style': 'display:flex;align-items:center;justify-content:space-between;gap:1em' }, [
					E('h3', {}, [g.on ? _('On') : (g.by_schedule ? _('Switched off by the schedule') : _('Off'))]),
					toggle.input(!!g.on, _('Guest Wi-Fi'), want => tools.check(tools.guestPower(want ? 1 : 0)).then(res => { if (res) this.restarting(); return res; }))
				]),
				g.on ? E('div', { 'style': 'display:flex;gap:1em;align-items:center;flex-wrap:wrap;margin-bottom:.8em' }, [code,
					E('div', {}, [E('strong', {}, [g.ssid]), E('div', { 'style': 'font-family:monospace' }, [g.key]), E('div', {}, [_('Scan the code with the phone camera to join.')])])]) : '',
			]) : '',
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [g.configured ? _('Settings') : _('Set up')]),
				tools.pendingNote(g.pending),
				g.on ? '' : E('p', {}, [_('The guest Wi-Fi turns on when you apply the settings.')]),
				tools.field(_('Name'), ssid),
				tools.field(_('Password'), E('div', {}, [key, ' ', suggest])),
				tools.field(_('WPA3'), wpa3, _('Allows both WPA2 and WPA3. Some older devices may then be unable to connect.'))
			])
		]);
	},

	render(g) {
		/* a network "guest" of someone else: nothing to save here */
		if (g.foreign) this.handleSave = this.handleSaveApply = this.handleReset = null;
		return E('div', {}, [
			E('h2', {}, [_('Guest Wi-Fi')]),
			E('p', { 'class': 'cbi-map-descr' }, [_('A separate Wi-Fi for guests. They can use the internet, but cannot access your devices, this router\'s settings or each other. When the VPN is on, guests use it too, and the kill switch also applies to them.')]),
			this.page(g),
			links.more(['admin/network/wireless', 'admin/network/firewall', 'admin/network/network'])
		]);
	}
});
