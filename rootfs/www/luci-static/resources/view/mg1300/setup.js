'use strict';
'require view';
'require rpc';
'require ui';
'require mg1300.links as links';
'require mg1300.tools as tools';

/* Travel ➔ Basics (#70, the setup assistant; named Basics in #232): admin password, Wi-Fi, country and time zone in one step */

const callState = rpc.declare({ object: 'mg1300-setup', method: 'state', expect: { '': {} } });
const callApply = rpc.declare({ object: 'mg1300-setup', method: 'apply', params: ['password', 'key', 'ssid', 'ssid5', 'country', 'zonename', 'timezone', 'wpa3'], expect: { '': {} } });
const callTimezones = rpc.declare({ object: 'luci', method: 'getTimezones', expect: { '': {} } });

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

function field(label, input, help) {
	return E('div', { 'class': 'cbi-value' }, [
		E('label', { 'class': 'cbi-value-title' }, [label]),
		E('div', { 'class': 'cbi-value-field' }, [input, help ? E('div', { 'class': 'cbi-value-description' }, [help]) : ''])
	]);
}

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		return Promise.all([L.resolveDefault(callState(), {}), L.resolveDefault(callTimezones(), {}),
			L.resolveDefault(callCountries('radio_2g'), []).then(l => (l && l.length) ? l : L.resolveDefault(callCountries('phy0'), []))]);
	},

	render([st, zones, clist]) {
		const pw1 = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password' });
		const pw2 = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password' });
		const ssid = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': 32, 'value': (st.ssid && st.ssid !== 'OpenWrt') ? st.ssid : '' , 'placeholder': 'MG1300' });
		const same = E('input', { 'type': 'checkbox', 'checked': (!st.ssid5 || st.ssid5 === st.ssid) ? '' : null });
		const ssid5 = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'maxlength': 32, 'value': st.ssid5 || '' });
		const key = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'maxlength': 63, 'autocomplete': 'new-password' });
		const show = E('input', { 'type': 'checkbox', 'change': ev => { key.type = ev.target.checked ? 'text' : 'password'; } });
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
		const names = Object.keys(zones || {}).sort();
		const guess = (Intl.DateTimeFormat().resolvedOptions().timeZone || '');
		const current = (st.zonename && st.zonename !== 'UTC') ? st.zonename.replace(/ /g, '_') : (names.includes(guess) ? guess : 'UTC');
		const zone = E('select', { 'class': 'cbi-input-select' }, ['UTC'].concat(names.filter(n => n !== 'UTC')).map(z =>
			E('option', { 'value': z, 'selected': z === current ? '' : null }, [z.replace(/_/g, ' ')])));
		const row5 = field(_('5 GHz name'), ssid5);
		row5.style.display = same.checked ? 'none' : '';
		same.addEventListener('change', () => { row5.style.display = same.checked ? 'none' : ''; });

		const missing = [];
		if (!st.password_set) missing.push(_('an admin password'));
		if (!st.wifi_on) missing.push(_('Wi-Fi is off'));
		else if (!st.wifi_key) missing.push(_('Wi-Fi without password'));

		const submit = () => {
			if (!country.value)
				return ui.addNotification(null, E('p', {}, [_('Please choose the country you use the router in.')]), 'error');
			if (pw1.value !== pw2.value)
				return ui.addNotification(null, E('p', {}, [_('The two admin passwords differ.')]), 'error');
			const z = zone.value;
			const tz = z === 'UTC' ? 'UTC0' : ((zones[z] || {}).tzstring || 'UTC0');
			return callApply(pw1.value, key.value, ssid.value || 'MG1300', same.checked ? '' : ssid5.value,
				country.value, z, tz, wpa3.checked ? 1 : 0).then(res => {
				if (res.error)
					return ui.addNotification(null, E('p', {}, [res.error]), 'error');
				/* the password is set; Wi-Fi, country and time zone are staged and go live with LuCI's
				   apply with rollback (#235): over Wi-Fi, connect again within the time, or they come back */
				if (res.staged) {
					ui.addNotification(null, E('p', {}, [_('The Wi-Fi restarts now. If you are connected over Wi-Fi, connect again to "%s" with the new password within %d seconds and keep this page open: otherwise the router takes the Wi-Fi settings back by itself.').format(ssid.value || 'MG1300', L.env.apply_rollback || 90)]), 'info');
					return tools.saveApply(['wireless', 'system']);
				}
				/* the online upgrade exists on the GL-MG1300 only (mango2-plus); elsewhere no link to it */
				return L.resolveDefault(ui.menu.load(), {}).then(tree => {
				const sys = ((tree.children || {}).admin || {}).children || {};
				const ota = !!((sys.system || {}).children || {})['gl-upgrade'];
				ui.showModal(_('Done'), [
					E('p', {}, [_('The settings are saved. The Wi-Fi restarts now: if you are connected over Wi-Fi, connect again to "%s" with the new password.').format(ssid.value || 'MG1300')]),
					E('ul', {}, [
						E('li', {}, [E('a', { 'href': L.url('admin/travel/uplink') }, [_('Wi-Fi uplink')]), ' – ', _('hotel, airport or phone hotspot as internet')]),
						E('li', {}, [E('a', { 'href': L.url('admin/travel/vpn') + '#config' }, [_('VPN')]), ' – ', _('paste the WireGuard configuration of your VPN provider')]),
						E('li', {}, [E('a', { 'href': L.url('admin/travel/vpn') + '#switch' }, [_('VPN ➔ Slide switch')]), ' – ', _('VPN tunnel on/off, kill switch')]),
						ota ? E('li', {}, [E('a', { 'href': L.url('admin/system/gl-upgrade') }, [_('Updates')]), ' – ', _('updates from GitHub')]) : ''
					]),
					E('div', { 'class': 'right' }, [E('a', { 'class': 'btn cbi-button-action', 'href': L.url('admin/travel/home') }, [_('To the start page')])])
				]);
				});
			});
		};

		return E('div', {}, [
			E('h2', {}, [_('Basics')]),
			E('p', { 'class': 'cbi-map-descr' }, [
				missing.length ? _('Still missing: %s.').format(missing.join(', ')) : _('Everything is set up. You can change the basics here at any time.')
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, ['1. ' + _('Admin password')]),
				field(_('Password'), pw1, st.password_set ? _('Leave empty to keep the current one.') : _('For this web interface and SSH (user root). At least 6 characters.')),
				field(_('Repeat'), pw2)
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, ['2. ' + _('Wi-Fi')]),
				field(_('Name'), ssid),
				field(_('Same name on 2.4 and 5 GHz'), same),
				row5,
				field(_('Password'), E('span', {}, [key, ' ', E('label', {}, [show, ' ', _('show')])]),
					st.wifi_key ? _('Leave empty to keep the current one.') : _('8 to 63 characters.')),
				field(_('WPA3'), wpa3, _('WPA2/WPA3 mixed. Leave it off if older devices cannot connect.')),
				field(_('Country'), country, _('Sets the allowed channels and transmit power.'))
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, ['3. ' + _('Time zone')]),
				field(_('Time zone'), zone)
			]),
			E('div', { 'class': 'cbi-page-actions' }, [
				E('button', { 'class': 'btn cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, submit) }, [_('Save and apply')])
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, ['4. ' + _('VPN (optional)')]),
				E('p', {}, [_('Paste or upload the WireGuard configuration from your VPN provider. The slide switch on the side then turns the VPN on and off.')]),
				E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': L.url('admin/travel/vpn') }, [_('Set up VPN')])
			]),
			links.more(['admin/system/admin', 'admin/system/system', 'admin/network/wireless'])
		]);
	}
});
