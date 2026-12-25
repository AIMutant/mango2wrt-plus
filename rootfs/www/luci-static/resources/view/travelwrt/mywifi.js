'use strict';
'require view';
'require rpc';
'require ui';
'require travelwrt.links as links';
'require travelwrt.tools as tools';

/*
 * TravelWrt ➔ My network ➔ My Wi-Fi: name, password, WPA3 and country of the router's own Wi-Fi, and
 * the address it sends (random BSSID, #202). It was part of the setup assistant (#70, Basics); the
 * admin password and the time zone are under More functions ➔ Router now, except after a flash:
 * while the router has none, the admin password is asked here, so that both are set in one step
 * (a Wi-Fi of your own never runs without one, and the first Wi-Fi never ends before yours exists).
 * Save stages the Wi-Fi as every LuCI page does; "Unsaved changes" at the top applies it with LuCI's
 * rollback (#235, #294): over Wi-Fi, connect again within the time or the change comes back.
 */

const callState = rpc.declare({ nobatch: true, object: 'travelwrt-setup', method: 'state', params: ['staged'], expect: { '': {} } });
const callWifi = rpc.declare({ nobatch: true, object: 'travelwrt-setup', method: 'wifi', params: ['password', 'key', 'ssid', 'ssid5', 'country', 'wpa3'], expect: { '': {} } });

/* the countries the Wi-Fi driver knows, with names, as LuCI's own Wi-Fi page uses them (#116) */
const callCountries = rpc.declare({ object: 'iwinfo', method: 'countrylist', params: ['device'], expect: { results: [] } });

/* the country of the browser's language setting (fr-FR -> FR), else none: no country is
   preferred, the wrong one would mean wrong channels and transmit power (#116) */
function browserCountry() {
	const langs = (navigator.languages && navigator.languages.length) ? navigator.languages : [navigator.language || ''];
	for (const l of langs) {
		/* the region subtag: two letters after the language (and an optional script): zh-Hans-CN */
		const region = String(l || '').split(/[-_]/).slice(1).find(p => /^[A-Za-z]{2}$/.test(p));
		if (region) return region.toUpperCase();
	}
	return '';
}


return view.extend({
	/* LuCI's own bar at the bottom: Save & Apply, Save, Reset (#295) */
	handleSave(ev) { return tools.formSave(this); },

	handleSaveApply(ev, mode) { return tools.formApply(this, mode); },

	handleReset() {
		return this.load().then(d => document.getElementById('travelwrt-mywifi').replaceWith(this.render(d)));
	},

	load() {
		return Promise.all([L.resolveDefault(callState(1), {}),
			L.resolveDefault(callCountries('radio_2g'), []).then(l => (l && l.length) ? l : L.resolveDefault(callCountries('phy0'), [])),
			L.resolveDefault(tools.wifi(1), {}), tools.pending(['wireless'])]);
	},

	/* name, password, WPA3, country */
	settings(st, clist) {
		const ssid = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': 32, 'value': (st.ssid && st.ssid !== 'OpenWrt') ? st.ssid : '', 'placeholder': 'MG1300' });
		/* "OpenWrt" is the untouched default of a fresh flash, not a name of its own (#294) */
		const own5 = (st.ssid5 && st.ssid5 !== 'OpenWrt') ? st.ssid5 : '';
		const same = E('input', { 'type': 'checkbox', 'checked': (!own5 || own5 === st.ssid) ? '' : null });
		const ssid5 = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': 32, 'value': own5 });
		const key = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'maxlength': 63, 'autocomplete': 'new-password' });
		const show = E('input', { 'type': 'checkbox', 'change': ev => { key.type = ev.target.checked ? 'text' : 'password'; } });
		/* after a flash: the admin password in the same step */
		let first = st.password_set === false;
		const pw1 = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password' });
		const pw2 = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password' });
		/* starts as it is now (the image's default is WPA2/WPA3), so saving never turns WPA3 off unasked (#100) */
		const wpa3 = E('input', { 'type': 'checkbox', 'checked': st.wpa3 ? '' : null });
		const list = (clist || []).filter(c => c && /^[A-Z]{2}$/.test(c.code || ''))
			.map(c => ({ code: c.code, name: c.country || c.code }))
			.sort((a, b) => a.name.localeCompare(b.name));
		const known = code => list.some(c => c.code === code);
		if (st.country && /^[A-Z]{2}$/.test(st.country) && !known(st.country)) list.push({ code: st.country, name: st.country });
		const cguess = browserCountry();
		const pick = (st.country && st.country !== '00' && /^[A-Z]{2}$/.test(st.country)) ? st.country : (known(cguess) ? cguess : '');
		const country = E('select', { 'class': 'cbi-input-select' },
			[E('option', { 'value': '', 'selected': pick ? null : '' }, [_('-- choose your country --')])].concat(list.map(c =>
				E('option', { 'value': c.code, 'selected': c.code === pick ? '' : null }, [c.name + ' (' + c.code + ')']))));
		/* switched off, by hand or by the schedule: any change of the settings turns it on, or this */
		const on = E('input', { 'type': 'checkbox' });
		const row5 = tools.field(_('5 GHz name'), ssid5);
		/* style, not hidden: .cbi-value sets its own display */
		row5.style.display = same.checked ? 'none' : '';
		same.addEventListener('change', () => { row5.style.display = same.checked ? 'none' : ''; });

		const wrong = msg => { ui.addNotification(null, E('p', {}, [msg]), 'error'); return null; };
		this.staged = () => ui.addNotification(null, E('p', {}, [_('The Wi-Fi restarts when you apply the settings. If you are connected over Wi-Fi, keep this page open and reconnect to "%s" with the new password within %d seconds. Otherwise the router restores the previous Wi-Fi settings.').format(ssid.value || 'MG1300', L.env.apply_rollback || 90)]), 'info');
		const save = () => {
			if (first && !pw1.value)
				return wrong(_('Please set an admin password first.'));
			if (pw1.value !== pw2.value)
				return wrong(_('The two admin passwords do not match.'));
			if (!country.value)
				return wrong(_('Please choose the country in which you use the router.'));
			return tools.check(callWifi(first ? pw1.value : '', key.value, ssid.value || 'MG1300', same.checked ? '' : ssid5.value, country.value, wpa3.checked ? 1 : 0)).then(res => {
				/* the admin password is set at once: not asked again */
				if (res && first && pw1.value) { pw1.value = pw2.value = ''; first = false; adm.hidden = true; }
				return res;
			});
		};
		tools.part(this, 'wifi', () => [ssid, ssid5, key, pw1, pw2, country].map(i => i.value).concat([same, wpa3, on].map(i => i.checked)), save);

		const adm = E('div', { 'id': 'travelwrt-wifi-admin', 'hidden': first ? null : '' }, [
			E('h3', {}, [_('Admin password')]),
			E('p', { 'class': 'cbi-section-descr' }, [_('The router has no admin password yet. Set it here together with your Wi-Fi. It protects this web interface and SSH (user root). You can change it later under More functions ➔ Router.')]),
			tools.field(_('Admin password'), pw1, _('At least 6 characters.')),
			tools.field(_('Repeat'), pw2)
		]);

		return E('div', { 'class': 'cbi-section', 'id': 'travelwrt-wifi-settings' }, [
			adm,
			E('h3', {}, [_('Name and password')]),
			st.wifi_on === false && !first ? tools.field(_('Switch it on'), on) : '',
			tools.field(_('Name'), ssid),
			tools.field(_('Same name on 2.4 and 5 GHz'), same),
			row5,
			tools.field(_('Password'), E('span', {}, [key, ' ', E('label', {}, [show, ' ', _('show')])]),
				st.wifi_key ? _('Leave empty to keep the current password.') : _('8 to 63 characters.')),
			tools.field(_('WPA3'), wpa3, _('WPA2/WPA3 mixed. Leave it off if older devices cannot connect.')),
			tools.field(_('Country'), country, _('Determines the permitted channels and transmit power.'))
		]);
	},

	/* the address the Wi-Fi sends (#202), from More functions */
	address(w) {
		const random = E('input', { 'type': 'checkbox', 'checked': w.random_bssid ? '' : null });
		const fresh = E('input', { 'type': 'checkbox' });
		/* what to ask for; nothing when it is as before (random off, "new" ticked by mistake) */
		const mode = () => random.checked ? (!w.random_bssid ? 'on' : (fresh.checked ? 'new' : '')) : (w.random_bssid ? 'off' : '');
		tools.part(this, 'address', mode, () => tools.check(tools.wifiBssid(mode())));
		const KIND = { random: _('random'), factory: _('factory address'), manual: _('set by hand') };
		return E('div', { 'class': 'cbi-section', 'id': 'travelwrt-wifi-address' }, [
			E('h3', {}, [_('Address of my Wi-Fi')]),
			E('p', { 'class': 'cbi-section-descr' }, [_('Every Wi-Fi broadcasts its hardware address (BSSID). With the factory address, anyone who records Wi-Fi networks can recognise this router in different places. A random address prevents this. It stays the same until you create a new one, and your devices connect as before.')]),
			E('p', {}, [w.random_bssid ? _('Random addresses are on.') : _('The access points use the factory address.')]),
			w.random_bssid && (w.aps || []).some(a => a.address === 'factory') ? E('p', { 'style': 'color:#c62828' }, ['⚠ ' + _('One access point was added later and still uses the factory address. Tick "Make new addresses" and save, or restart the router.')]) : '',
			(w.aps || []).length ? E('ul', {}, w.aps.map(a => E('li', {}, [(a.ssid || a.section) + (a.network === 'guest' ? ' (' + _('guest') + ')' : '') + ': ' + (KIND[a.address] || a.address)]))) : '',
			tools.field(_('Random addresses'), random),
			w.random_bssid ? tools.field(_('Make new addresses'), fresh, _('Once, with the next Save.')) : ''
		]);
	},

	render([st, clist, w, pending]) {
		this.parts = [];
		const missing = [];
		if (!st.wifi_on) missing.push(_('Wi-Fi is off'));
		else if (!st.wifi_key) missing.push(_('Wi-Fi without password'));
		return E('div', { 'id': 'travelwrt-mywifi' }, [
			E('h2', {}, [_('My Wi-Fi')]),
			E('p', { 'class': 'cbi-map-descr' }, [missing.length ? _('Still missing: %s.').format(missing.join(', '))
				: _('The Wi-Fi your devices connect to. The guest Wi-Fi has its own page.')]),
			tools.pendingNote(pending),
			this.settings(st, clist),
			this.address(w),
			links.more(['admin/network/wireless', 'admin/network/network'])
		]);
	}
});
