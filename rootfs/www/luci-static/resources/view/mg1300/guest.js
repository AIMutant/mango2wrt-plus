'use strict';
'require view';
'require ui';
'require mg1300.qrcode as qr';
'require mg1300.tools as tools';
'require mg1300.toggle as toggle';
'require mg1300.links as links';

/* TravelWrt ➔ Guest Wi-Fi (#162) */

return view.extend({
	/* LuCI's own bar at the bottom: Save & Apply, Save, Reset (#295) */
	handleSave(ev, quiet) { return this.saveSettings(quiet === true); },

	handleSaveApply(ev, mode) { return tools.saveApply(this, ev, mode); },

	handleReset() { return this.refresh(); },

	load() {
		return Promise.all([L.resolveDefault(tools.guest(), {}), tools.pending(['network', 'dhcp', 'firewall', 'mg1300', 'wireless'])])
			.then(([g, pending]) => Object.assign({}, g, { pending: pending }));
	},

	refresh() {
		return this.load().then(g => document.getElementById('mg1300-guest').replaceWith(this.page(g)));
	},

	restarting() {
		tools.info(_('The Wi-Fi restarts. Your device may lose the connection for a moment, the Wi-Fi uplink too.'));
		return this.refresh();
	},

	page(g) {
		if (g.foreign)
			return E('div', { 'id': 'mg1300-guest', 'class': 'cbi-section' }, [E('p', {}, [_('There already is a network "guest" that this page did not make. It is left alone; see Network ➔ Interfaces.')])]);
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
		/* staged as on every LuCI page (#295) */
		this.saveSettings = quiet => Promise.all([tools.otherAddress('guest'), tools.macWaits(true)]).then(([address, mac]) => {
			if (address || mac) { tools.info(_('Another change of the network waits to be applied: apply or drop it under "Unsaved Changes" at the top first.')); return false; }
			return tools.check(tools.guestSet(ssid.value, key.value, wpa3.checked ? 1 : 0)).then(res => res ? tools.stage(res, quiet).then(() => true) : false);
		});
		const code = E('div', { 'style': 'width:12em;height:12em;background:#fff;padding:.3em;border-radius:.3em' });
		try { if (g.on) code.appendChild(qr.svg(qr.wifiText(g.ssid, g.key, g.encryption, false))); } catch (e) { code.style.display = 'none'; }
		return E('div', { 'id': 'mg1300-guest' }, [
			g.configured ? E('div', { 'class': 'cbi-section' }, [
				/* on and off at once (#228) */
				E('div', { 'class': 'mg1300-card-head', 'style': 'display:flex;align-items:center;justify-content:space-between;gap:1em' }, [
					E('h3', {}, [g.on ? _('On') : (g.by_schedule ? _('Switched off by the schedule') : _('Off'))]),
					toggle.input(!!g.on, _('Guest Wi-Fi'), want => tools.check(tools.guestPower(want ? 1 : 0)).then(res => { if (res) this.restarting(); return res; }))
				]),
				g.on ? E('div', { 'style': 'display:flex;gap:1em;align-items:center;flex-wrap:wrap;margin-bottom:.8em' }, [code,
					E('div', {}, [E('strong', {}, [g.ssid]), E('div', { 'style': 'font-family:monospace' }, [g.key]), E('div', {}, [_('Scan the code with the phone camera to join.')])])]) : '',
			]) : '',
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [g.configured ? _('Settings') : _('Set up')]),
				tools.pendingNote(g.pending),
				g.on ? '' : E('p', {}, [_('Applying the saved settings turns the guest Wi-Fi on.')]),
				tools.field(_('Name'), ssid),
				tools.field(_('Password'), E('div', {}, [key, ' ', suggest])),
				tools.field(_('WPA3'), wpa3, _('WPA2 and WPA3 side by side. Some older devices then do not connect.'))
			])
		]);
	},

	render(g) {
		/* a network "guest" of someone else: nothing to save here */
		if (g.foreign) this.handleSave = this.handleSaveApply = this.handleReset = null;
		return E('div', {}, [
			E('h2', {}, [_('Guest Wi-Fi')]),
			E('p', { 'class': 'cbi-map-descr' }, [_('A second Wi-Fi with a network of its own. Guests reach the internet, but neither your devices nor this router\'s pages, nor each other. With the VPN on they go through it, and the kill switch holds for them too.')]),
			this.page(g),
			links.more(['admin/network/wireless', 'admin/network/firewall', 'admin/network/network'])
		]);
	}
});
