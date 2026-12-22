'use strict';
'require view';
'require rpc';
'require ui';
'require mg1300.links as links';
'require mg1300.tools as tools';
'require mg1300.toggle as toggle';

/*
 * TravelWrt ➔ My network ➔ My Wi-Fi: name, password, WPA3 and country of the router's own Wi-Fi, and
 * the address it sends (random BSSID, #202). It was part of the setup assistant (#70, Basics); the
 * admin password and the time zone are under More functions ➔ Router now, except after a flash:
 * while the router has none, the admin password is asked here, so that both are set in one step
 * (a Wi-Fi of your own never runs without one, and the first Wi-Fi never ends before yours exists).
 * Save & Apply is LuCI's apply with rollback (#235): over Wi-Fi, connect again within the time or
 * the change comes back.
 */

const callState = rpc.declare({ nobatch: true, object: 'mg1300-setup', method: 'state', expect: { '': {} } });
const callWifi = rpc.declare({ nobatch: true, object: 'mg1300-setup', method: 'wifi', params: ['password', 'key', 'ssid', 'ssid5', 'country', 'wpa3'], expect: { '': {} } });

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

const button = (cls, label, fn) => E('button', { 'class': 'btn cbi-button ' + cls, 'click': fn }, [label]);

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		return Promise.all([L.resolveDefault(callState(), {}),
			L.resolveDefault(callCountries('radio_2g'), []).then(l => (l && l.length) ? l : L.resolveDefault(callCountries('phy0'), [])),
			L.resolveDefault(tools.wifi(), {})]);
	},

	/* name, password, WPA3, country */
	settings(st, clist) {
		const ssid = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': 32, 'value': (st.ssid && st.ssid !== 'OpenWrt') ? st.ssid : '', 'placeholder': 'MG1300' });
		const same = E('input', { 'type': 'checkbox', 'checked': (!st.ssid5 || st.ssid5 === st.ssid) ? '' : null });
		const ssid5 = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': 32, 'value': st.ssid5 || '' });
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
		const row5 = tools.field(_('5 GHz name'), ssid5);
		/* style, not hidden: .cbi-value sets its own display */
		row5.style.display = same.checked ? 'none' : '';
		same.addEventListener('change', () => { row5.style.display = same.checked ? 'none' : ''; });

		/* Save keeps it in LuCI's Unsaved changes; Save & Apply applies it with rollback (#235) */
		const submit = apply => {
			if (first && !pw1.value)
				return ui.addNotification(null, E('p', {}, [_('Please set an admin password first.')]), 'error');
			if (pw1.value !== pw2.value)
				return ui.addNotification(null, E('p', {}, [_('The two admin passwords differ.')]), 'error');
			if (!country.value)
				return ui.addNotification(null, E('p', {}, [_('Please choose the country you use the router in.')]), 'error');
			return tools.check(callWifi(first ? pw1.value : '', key.value, ssid.value || 'MG1300', same.checked ? '' : ssid5.value, country.value, wpa3.checked ? 1 : 0)).then(res => {
				if (!res) return;
				/* the admin password is set at once: not asked again */
				if (first && pw1.value) { pw1.value = pw2.value = ''; first = false; adm.hidden = true; }
				if (!res.staged)
					return tools.info(_('Saved. The Wi-Fi restarts now: if you are connected over Wi-Fi, connect again to "%s".').format(ssid.value || 'MG1300'));
				if (!apply)
					return tools.saved().then(() => tools.info(_('Saved, not applied yet: Save & Apply here or under Unsaved changes at the top.')));
				ui.addNotification(null, E('p', {}, [_('The Wi-Fi restarts now. If you are connected over Wi-Fi, connect again to "%s" with the new password within %d seconds and keep this page open: otherwise the router takes the Wi-Fi settings back by itself.').format(ssid.value || 'MG1300', L.env.apply_rollback || 90)]), 'info');
				return tools.saveApply(['wireless']);
			});
		};

		const adm = E('div', { 'id': 'mg1300-wifi-admin', 'hidden': first ? null : '' }, [
			E('h3', {}, [_('Admin password')]),
			E('p', { 'class': 'cbi-section-descr' }, [_('The router has no admin password yet. Set it here with your Wi-Fi: it protects this web interface and SSH (user root). Later you change it under More functions ➔ Router.')]),
			tools.field(_('Admin password'), pw1, _('At least 6 characters.')),
			tools.field(_('Repeat'), pw2)
		]);

		return E('div', { 'class': 'cbi-section', 'id': 'mg1300-wifi-settings' }, [
			adm,
			E('h3', {}, [_('Name and password')]),
			tools.field(_('Name'), ssid),
			tools.field(_('Same name on 2.4 and 5 GHz'), same),
			row5,
			tools.field(_('Password'), E('span', {}, [key, ' ', E('label', {}, [show, ' ', _('show')])]),
				st.wifi_key ? _('Leave empty to keep the current one.') : _('8 to 63 characters.')),
			tools.field(_('WPA3'), wpa3, _('WPA2/WPA3 mixed. Leave it off if older devices cannot connect.')),
			tools.field(_('Country'), country, _('Sets the allowed channels and transmit power.')),
			E('div', { 'class': 'cbi-page-actions' }, [
				button('', _('Save'), ui.createHandlerFn(this, () => submit(false))), ' ',
				button('cbi-button-action', _('Save & Apply'), ui.createHandlerFn(this, () => submit(true)))
			])
		]);
	},

	/* the address the Wi-Fi sends (#202), from More functions */
	address(w) {
		const set = mode => tools.check(tools.wifiBssid(mode)).then(res => {
			if (!res) return;
			tools.info(_('Saved. The Wi-Fi restarts: connect again in a few seconds.'));
			/* the answer, not what the redraw gives: the switch keeps its new position (#228) */
			return new Promise(r => window.setTimeout(r, 1500))
				.then(() => L.resolveDefault(tools.wifi(), null))
				.then(d => { const old = document.getElementById('mg1300-wifi-address'); if (d && old) old.replaceWith(this.address(d)); })
				.then(() => res);
		});
		const KIND = { random: _('random'), factory: _('factory address'), manual: _('set by hand') };
		return E('div', { 'class': 'cbi-section', 'id': 'mg1300-wifi-address' }, [
			E('div', { 'class': 'mg1300-card-head', 'style': 'display:flex;align-items:center;justify-content:space-between;gap:1em' }, [
				E('h3', {}, [_('Address of my Wi-Fi')]),
				toggle.input(!!w.random_bssid, _('Random addresses'), want => set(want ? 'on' : 'off'))
			]),
			E('p', { 'class': 'cbi-section-descr' }, [_('Every Wi-Fi sends its address (BSSID). With the factory address anyone who logs Wi-Fi networks can recognise this router from place to place. A random address is made once and kept until you make a new one; devices that know the Wi-Fi connect as before.')]),
			E('p', {}, [w.random_bssid ? _('Random addresses are on.') : _('The access points use the factory address.')]),
			w.random_bssid && (w.aps || []).some(a => a.address === 'factory') ? E('p', { 'style': 'color:#c62828' }, ['⚠ ' + _('An access point added since still sends the factory address: press "Make new addresses", or restart the router.')]) : '',
			(w.aps || []).length ? E('ul', {}, w.aps.map(a => E('li', {}, [(a.ssid || a.section) + (a.network === 'guest' ? ' (' + _('guest') + ')' : '') + ': ' + (KIND[a.address] || a.address)]))) : '',
			w.random_bssid ? E('div', { 'style': 'margin:.6em 0' }, [button('', _('Make new addresses'), ui.createHandlerFn(this, () => set('new')))]) : ''
		]);
	},

	render([st, clist, w]) {
		const missing = [];
		if (!st.wifi_on) missing.push(_('Wi-Fi is off'));
		else if (!st.wifi_key) missing.push(_('Wi-Fi without password'));
		return E('div', {}, [
			E('h2', {}, [_('My Wi-Fi')]),
			E('p', { 'class': 'cbi-map-descr' }, [missing.length ? _('Still missing: %s.').format(missing.join(', '))
				: _('The Wi-Fi your devices connect to. The guest Wi-Fi has its own page.')]),
			this.settings(st, clist),
			this.address(w),
			links.more(['admin/network/wireless', 'admin/network/network'])
		]);
	}
});
