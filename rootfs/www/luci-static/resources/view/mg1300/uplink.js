'use strict';
'require view';
'require rpc';
'require ui';
'require mg1300.toggle as toggle';
'require poll';
'require uci';
'require mg1300.portal as portalpage';
'require mg1300.links as links';
'require mg1300.tools as tools';

/*
 * TravelWrt ➔ Wi-Fi uplink (#68): connect the router to a hotel, airport or phone Wi-Fi with a few
 * taps. Travelmate does the work; its own pages (Services ➔ Travelmate) stay for the details.
 */

const callStatus = rpc.declare({ object: 'mg1300-state', method: 'uplink', expect: { '': {} } });
const callScan = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'scan', expect: { '': {} } });
const callAdd = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'add', params: ['ssid', 'security', 'band', 'key', 'bssid'], expect: { '': {} } });
const callRemove = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'remove', params: ['id'], expect: { '': {} } });
const callMove = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'move', params: ['id', 'dir'], expect: { '': {} } });
const callEnable = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'enable', params: ['id', 'on'], expect: { '': {} } });
const callConnect = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'connect', params: ['id'], expect: { '': {} } });
const callBand5 = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'band5', params: ['on'], expect: { '': {} } });

const callMac = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'mac', params: ['id', 'mac'], expect: { '': {} } });
const callPin = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'pin', params: ['id', 'bssid', 'now'], expect: { '': {} } });
const callAutologin = rpc.declare({ nobatch: true, object: 'mg1300-uplink', method: 'autologin', params: ['id', 'on'], expect: { '': {} } });

const SECURITY = ['WPA2', 'WPA2/WPA3', 'WPA3', 'WPA/WPA2', 'WPA', 'OWE', 'Open'];
/* joined without a password: open, and OWE (encrypted, but no password) */
const noPassword = n => n.security === 'Open' || n.security === 'OWE';
/* an access point without a password that has the name of a saved network with one: often not the
   same network but somebody imitating it, and connecting replaces the saved password (#156) */
const imitates = (n, known) => noPassword(n) && (known || []).some(k => k.ssid === n.ssid && k.encryption && k.encryption !== 'none' && k.encryption !== 'owe');
/* the switch "hide networks that need a password" (#156), remembered by the browser; without
   storage (private window) it works until the page is left */
const HIDE_KEY = 'mg1300-uplink-hide-locked';
function hideLocked(v) {
	try {
		if (v === undefined) return window.localStorage.getItem(HIDE_KEY) === '1';
		window.localStorage.setItem(HIDE_KEY, v ? '1' : '0');
	} catch (e) { }
	return !!v;
}
const ENC_NAME = { 'none': _('open'), 'owe': 'OWE', 'psk': 'WPA', 'psk2': 'WPA2', 'psk-mixed': 'WPA/WPA2', 'sae': 'WPA3', 'sae-mixed': 'WPA2/WPA3' };

function bandName(b) { return b === '5g' ? '5 GHz' : (b === '2g' ? '2.4 GHz' : (b || '-')); }

function check(res) {
	if (res && res.error) {
		ui.addNotification(null, E('p', {}, [res.error]), 'error');
		return Promise.reject(new Error(res.error));
	}
	return res;
}

/* signal as level bars (#107); the number stays for the exact value */
function bars(signal) {
	const s = Number(signal);
	const n = s >= -55 ? 4 : s >= -67 ? 3 : s >= -75 ? 2 : s >= -85 ? 1 : 0;
	return E('span', { 'title': s + ' dBm' }, [
		E('span', { 'class': 'cr-level', 'data-level': String(n), 'aria-hidden': 'true' }, [E('i'), E('i'), E('i'), E('i')]),
		s + ' dBm'
	]);
}

/* iw prints every byte of a network name that is not plain printable ASCII as \xNN (also a
   backslash, and a space at either end): turn it back into the real name, so that "Café" from
   the scan matches the saved "Café" and is saved as such (#136). Not valid UTF-8: left as shown. */
function iwName(s) {
	s = String(s || '');
	if (s.indexOf('\\x') < 0) return s;
	const bytes = [];
	for (let i = 0; i < s.length; i++) {
		const m = /^\\x([0-9a-fA-F]{2})/.exec(s.slice(i, i + 4));
		if (m) { bytes.push(parseInt(m[1], 16)); i += 3; }
		else { const c = s.charCodeAt(i); if (c > 127) return s; bytes.push(c); }
	}
	try { return new TextDecoder('utf-8', { fatal: true }).decode(new Uint8Array(bytes)); }
	catch (e) { return s; }
}

/* names that differ only in upper and lower case, spaces, dashes or underscores (#124) */
function nameKey(s) { return String(s || '').toLowerCase().replace(/[\s_-]+/g, ''); }
function lookAlikes(name, nets) { return nets.filter(n => n.ssid !== name && nameKey(n.ssid) === nameKey(name)); }

/* the connected uplink in detail (#131): the same lines as the start page's Internet tile, plus
   what only the Wi-Fi link knows; empty values are left out */
function since(sec) {
	const s = Number(sec) || 0, h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
	return h ? _('%d h %d min').format(h, m) : (m ? _('%d min').format(m) : _('%d s').format(s));
}

function linkDetails(l) {
	if (!l) return '';
	const rows = [
		[_('Signal'), l.signal != null ? bars(l.signal) : ''],
		[_('Channel'), l.channel ? _('%d (%s GHz)').format(l.channel, l.band) : ''],
		[_('Speed'), l.bitrate != null ? _('%s Mbit/s').format(l.bitrate) : ''],
		[_('Connected for'), l.uptime ? since(l.uptime) : ''],
		[_('IP address'), l.ip],
		[_('IPv6'), l.ip6],
		[_('Gateway'), l.gateway],
		[_('DNS'), l.dns],
		[_('Device'), l.device]
	].filter(r => r[1]);
	return rows.length ? E('table', { 'class': 'mg1300-details', 'style': 'border-collapse:collapse;margin:.3em 0 .8em' }, rows.map(r =>
		E('tr', {}, [E('td', { 'style': 'padding:.1em .8em .1em 0;opacity:.7;white-space:nowrap;vertical-align:top' }, [r[0]]),
			E('td', { 'style': 'padding:.1em 0;word-break:break-all' }, [r[1]])]))) : '';
}

/* why a saved network connects or not, from the last scan (#124). Travelmate skips every
   access point below its minimum signal; one scan a bit weaker and it is skipped that round, so up to 6 dB above the minimum is "at the limit". */
function diagnose(k, nets, st) {
	const want = k.band === '5g' ? '5' : '2.4';
	const same = nets.filter(n => n.ssid === k.ssid);
	const here = same.filter(n => n.band === want);
	const min = Number(st.min_signal);
	if (k.band === '5g' && !st.band5)
		return { tone: 'warn', text: _('5 GHz uplinks are off (option below).') };
	if (!here.length)
		return same.length
			? { tone: 'warn', text: _('Not heard on %s, only on %s.').format(bandName(k.band), want === '5' ? '2.4 GHz' : '5 GHz') }
			: { tone: 'bad', text: _('Not in range.') };
	const best = Math.max.apply(null, here.map(n => Number(n.signal)));
	const aps = here.length > 1 ? ' ' + _('(%d access points)').format(here.length) : '';
	if (best < min)
		return { tone: 'bad', text: _('Too weak: %d dBm, the minimum is %d dBm.').format(Math.round(best), min) + aps };
	if (best < min + 6)
		return { tone: 'warn', text: _('At the limit: %d dBm, the minimum is %d dBm. A scan a bit weaker and it is skipped.').format(Math.round(best), min) + aps };
	return { tone: 'ok', text: _('In range: %d dBm.').format(Math.round(best)) + aps };
}

const TONE_COLOR = { ok: 'var(--cr-nominal, #2e7d32)', warn: 'var(--cr-warn, #b26a00)', bad: 'var(--cr-alert, #c62828)' };

return view.extend({
	/* LuCI's own bar at the bottom: Save & Apply, Save, Reset (#295), for the options; connecting,
	   scanning and the list of networks act at once */
	handleSave(ev) { return tools.formSave(this); },

	handleSaveApply(ev, mode) { return tools.formApply(this, mode); },

	handleReset() { return this.loadOptions().then(() => this.drawOptions()); },

	/* the options as saved, also when they wait to be applied */
	loadOptions() {
		uci.unload(['travelmate', 'wireless']);
		return Promise.all([L.resolveDefault(uci.load(['travelmate', 'wireless']), null), tools.pending(['travelmate', 'wireless'])]).then(r => { this.pending = r[1]; });
	},

	/* with unsaved input they stay as they are */
	drawOptions(keep) {
		const old = document.getElementById('mg1300-uplink-options');
		if (!old || (keep && (this.parts || []).some(p => p.value() !== p.was))) return;
		old.replaceWith(this.renderOptions(this.status || {}));
	},

	load() {
		return Promise.all([L.resolveDefault(callStatus(), {}), this.loadOptions()]).then(r => r[0]);
	},

	statusText(st) {
		const s = st.status || '';
		if (!st.enabled) return _('Travelmate is off. Connecting to a network turns it on.');
		if (/^connected/.test(s)) return _('Connected to %s').format(st.ssid || '?') + (/net ok/.test(s) ? ', ' + _('internet works') : (/net cp/.test(s) ? ', ' + _('login needed (captive portal)') : ''));
		if (/^running|^starting/.test(s)) return _('Looking for a saved network…');
		if (!st.known || !st.known.length) return _('No network saved yet. Scan below and tap a network.');
		return _('Not connected') + (s ? ' (' + s + ')' : '');
	},

	/* new state into the page; only the parts that changed, and while somebody has a select box
	   open nothing, unless asked for (#148) */
	redraw(force) {
		const el = document.activeElement;
		const busy = !force && el && el.tagName === 'SELECT';
		[['mg1300-uplink-top', this.renderTop]].forEach(([id, fn]) => {
			const old = document.getElementById(id);
			if (!old || (busy && old.contains(el))) return;
			const node = fn.call(this, this.status || {});
			/* forced: always, as a ticked box does not count as a difference */
			if (force || !old.isEqualNode(node)) old.replaceWith(node);
		});
	},

	refresh(force) {
		return L.resolveDefault(callStatus(), null).then(st => {
			if (!st) return;
			this.status = st;
			this.redraw(force);
		});
	},

	/* redrawn also after an error, so that a box shows what is set, not what was clicked */
	act(p) {
		return p.then(check).catch(() => {}).then(() => this.refresh(true));
	},

	renderTop(st) {
		const known = st.known || [];
		const nets = this.nets;
		const why = k => {
			if (!nets || k.active || !k.enabled) return '';
			const d = diagnose(k, nets, st);
			const look = lookAlikes(k.ssid, nets);
			return E('div', {}, [
				E('div', { 'style': 'color:' + TONE_COLOR[d.tone] }, [d.text]),
				look.length ? E('div', { 'style': 'color:' + TONE_COLOR.warn }, ['⚠ ' + _('Nearby: "%s" looks like this name but is spelled differently, so it is a different network. Do not use it unless you know whose it is.').format(look[0].ssid)]) : ''
			]);
		};
		/* settings of this network that differ from the usual */
		const extras = k => {
			const l = [k.mac ? _('MAC address %s').format(k.mac) : '', k.pin ? _('only access point %s').format(k.pin) : '', k.autologin ? _('logs in by itself') : ''].filter(Boolean);
			return l.length ? E('div', { 'style': 'opacity:.7;font-size:.9em' }, [l.join(', ')]) : '';
		};
		const rows = known.map((k, i) => E('tr', { 'class': 'tr' + (k.enabled ? '' : ' mg1300-off'), 'style': k.enabled ? '' : 'opacity:.55' }, [
			E('td', { 'class': 'td', 'data-title': _('Network') }, [E('strong', {}, [k.ssid]), k.active ? E('span', { 'class': 'label', 'style': 'margin-left:.5em' }, [_('connected')]) : '', why(k), extras(k)]),
			E('td', { 'class': 'td', 'data-title': _('Band') }, [bandName(k.band)]),
			E('td', { 'class': 'td', 'data-title': _('Security') }, [ENC_NAME[k.encryption] || k.encryption]),
			/* one main action at most (#231): Connect, and the rare ones in the row menu */
			E('td', { 'class': 'td cbi-section-actions' }, [E('div', { 'style': 'align-items:center' }, [
				/* used or skipped, at once (#228) */
				toggle.input(!!k.enabled, _('Use %s').format(k.ssid), want => this.act(callEnable(k.id, want ? 1 : 0)).then(() => true)),
				/* the connected one keeps the place of Connect empty: the switches stand in one column */
				k.active ? E('span', { 'class': 'btn cbi-button', 'aria-hidden': 'true', 'style': 'visibility:hidden' }, [_('Connect')])
					: E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, () => this.connectSaved(k)) },
					[k.band === '5g' && !st.band5 ? _('Allow 5 GHz and connect') : _('Connect')]),
				E('button', { 'class': 'btn cbi-button mg1300-rowmenu', 'style': 'flex:0 0 auto', 'title': _('More for %s').format(k.ssid), 'aria-label': _('More for %s').format(k.ssid),
					'click': () => this.rowMenu(k, i, known.length) }, ['⋯'])
			])])
		]));

		return E('div', { 'id': 'mg1300-uplink-top' }, [
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Now')]),
				E('p', {}, [this.statusText(st)]),
				linkDetails(st.link),
				/* no login page seen by Travelmate does not mean there is none (#85, #148) */
				/^connected/.test(st.status || '') && !/net ok/.test(st.status) ? E('div', { 'style': 'margin:.6em 0' }, [
					E('p', {}, [_('No internet after connecting? Hotels, trains and airports want a login first. With the VPN switch on, tap "Hotel login" on the start page before.')]),
					portalpage.link()
				]) : '',
				E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, () => this.act(callConnect()).then(() => ui.addNotification(null, E('p', {}, [_('Trying the saved networks from the top, this takes up to a minute.')]), 'info'))) }, [_('Connect now')])
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Saved networks')]),
				E('p', { 'class': 'cbi-section-descr' }, [_('Tried from top to bottom. Moving one (⋯) does not interrupt a working connection: "Connect now" goes through the list from the top, "Connect" takes that network right away and puts it first.')]),
				known.length ? E('table', { 'class': 'table' }, [
					E('tr', { 'class': 'tr table-titles' }, [E('th', { 'class': 'th' }, [_('Network')]), E('th', { 'class': 'th' }, [_('Band')]), E('th', { 'class': 'th' }, [_('Security')]), E('th', { 'class': 'th' }, [''])])
				].concat(rows)) : E('em', {}, [_('None yet.')])
			])
		]);
	},

	renderOptions(st) {
		const T = 'travelmate', get = o => uci.get(T, 'global', o);
		const set = (o, v) => Promise.resolve({ changes: [v == null ? ['unset', T, 'global', o] : ['set', T, 'global', o, String(v)]] });
		const flag = (id, label, on, plan, help) => {
			const sw = toggle.field(on, label);
			tools.part(this, id, () => sw.checked, () => plan(sw.checked));
			return toggle.row(on, label, sw, help);
		};
		/* no radio named: Travelmate uses all */
		const radios = [].concat(get('trm_radio') || []).join(' ').split(' ').filter(Boolean);
		const band5 = !radios.length || radios.indexOf(st.radio_5g) >= 0;

		/* weakest signal Travelmate connects to (#124), kept there as a quality in percent; its default
		   unless set lower here */
		const def = Number(st.min_signal_default), q = get('trm_minquality');
		const cur = /^\d+$/.test(q || '') ? Math.floor((Number(q) + 1) / 2) - 100 : def;
		const levels = [def, -85, -88, -91];
		if (st.min_signal != null && levels.indexOf(cur) < 0) levels.push(cur);
		const level = E('select', { 'class': 'cbi-input-select', 'style': 'width:auto' },
			levels.map(v => E('option', { 'value': String(v), 'selected': v === cur ? '' : null },
				[v === def ? _('%d dBm (default)').format(v) : _('%d dBm, also weak networks (slow)').format(v)])));
		if (st.min_signal != null)
			tools.part(this, 'signal', () => level.value, () => set('trm_minquality', Number(level.value) === def ? null : 2 * (Number(level.value) + 100)));
		const minSignal = st.min_signal == null ? '' : E('div', { 'style': 'margin:.6em 0' }, [E('label', {}, [
			_('Weakest signal to connect to') + ' ', level]),
			E('div', { 'class': 'cbi-value-description' }, [_('Travelmate skips networks weaker than this. Lower values also take weak networks; these are slow and drop often, and the router keeps them longer before it looks for a better one.')])
		]);

		return E('div', { 'id': 'mg1300-uplink-options', 'class': 'cbi-section' }, [
			E('h3', {}, [_('Options')]),
			tools.pendingNote(this.pending),
			flag('proactive', _('Switch to a better saved network on its own'), get('trm_proactive') === '1', on => set('trm_proactive', on ? 1 : 0),
				_('Travelmate leaves a working network when a saved one higher up in the list is in range.') + ' ' +
				/* the price, measured (#238): a scan about every minute takes the radio off its channel for seconds */
				_('To find one it scans about once a minute, and every scan interrupts the Wi-Fi for a few seconds: short hangs in calls, games and SSH, for your devices too. Turn it on where you move between saved networks (a station, a mall), off where you stay.')),
			st.radio_5g ? flag('band5', _('Also use 5 GHz networks for the uplink'), band5, on => set('trm_radio', on ? (st.radio_2g + ' ' + st.radio_5g).trim() : st.radio_2g),
				_('The router\'s own 5 GHz Wi-Fi then follows the channel of the uplink.')) : '',
			minSignal
		]);
	},

	/* one saved network, now (#151): the current connection is dropped for it */
	connectSaved(k) {
		const far = this.nets && !this.nets.some(n => n.ssid === k.ssid);
		if (far && (this.status || {}).ssid && !confirm(_('%s was not in range at the last scan. Trying it interrupts the connection for up to a minute. Try anyway?').format(k.ssid))) return;
		return this.act(callConnect(k.id).then(res => {
			if (res && !res.error) ui.addNotification(null, E('p', {}, [_('Connecting to %s, this takes up to a minute. The router\'s own Wi-Fi may drop for a moment. If it does not work, the next one of the list is tried.').format(k.ssid)]), 'info');
			/* it may have allowed 5 GHz */
			return this.loadOptions().then(() => { this.drawOptions(true); return res; });
		}));
	},

	/* per network: MAC address (#158), one access point (#163), simple login pages (#167) */
	/* the rare actions of a saved network (#231): order, off/on, settings, forget */
	rowMenu(k, i, n) {
		const item = (label, fn, cls, off) => E('button', { 'class': 'btn cbi-button' + (cls || ''), 'disabled': off ? '' : null, 'style': 'display:block;width:100%;margin:.3em 0;text-align:left',
			'click': ui.createHandlerFn(this, () => { ui.hideModal(); return fn(); }) }, [label]);
		ui.showModal([k.ssid], [
			item(_('Try earlier'), () => this.act(callMove(k.id, 'up')), '', i === 0),
			item(_('Try later'), () => this.act(callMove(k.id, 'down')), '', i === n - 1),
			item(_('MAC address, access point, login…'), () => this.moreDialog(k)),
			item(_('Forget'), () => { if (confirm(_('Forget %s?').format(k.ssid))) return this.act(callRemove(k.id)); }, ' cbi-button-remove'),
			E('div', { 'class': 'right' }, [E('button', { 'class': 'btn cbi-button', 'click': ui.hideModal }, [_('Close')])])
		]);
	},

	/* its settings as saved, also when they wait to be applied */
	savedOf(k) {
		const dev = uci.get('wireless', k.id, 'device'), ssid = uci.get('wireless', k.id, 'ssid');
		const t = uci.sections('travelmate', 'uplink').filter(u => u.device === dev && u.ssid === ssid);
		return Object.assign({}, k, { mac: (t[0] || {}).macaddr || '', autologin: t.some(u => /mg1300-click\.login$/.test(u.script || '')),
			pin: [].concat(uci.get('wireless', k.id, 'bssid_whitelist') || [])[0] || '' });
	},

	/* a dialog as LuCI's own: its Save stages, the bar or "Unsaved Changes" applies */
	moreDialog(k) {
		k = this.savedOf(k);
		const want = k.band === '5g' ? '5' : '2.4';
		const aps = (this.nets || []).filter(n => n.ssid === k.ssid && n.band === want && n.bssid).sort((a, b) => b.signal - a.signal);
		const mac = E('select', { 'class': 'cbi-input-select' }, [
			k.mac ? E('option', { 'value': '' }, [_('as now: %s').format(k.mac)]) : '',
			E('option', { 'value': 'real' }, [_('the router\'s own')]),
			E('option', { 'value': 'random' }, [k.mac ? _('a new random one') : _('a random one, only for this network')]),
			E('option', { 'value': 'other' }, [_('that of a device…')])
		]);
		const other = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'style': 'display:none;margin-top:.4em', 'placeholder': '02:00:00:00:00:01', 'list': 'mg1300-macs' });
		const macs = E('datalist', { 'id': 'mg1300-macs' });
		mac.addEventListener('change', () => { other.style.display = mac.value === 'other' ? '' : 'none'; });
		L.resolveDefault(tools.clients(), {}).then(c => (c.clients || []).forEach(d => macs.appendChild(E('option', { 'value': d.mac }, [d.name || d.ip || d.mac]))));
		const pin = E('select', { 'class': 'cbi-input-select' }, [E('option', { 'value': 'off' }, [_('any of this name')])].concat(
			k.pin && !aps.some(n => n.bssid.toLowerCase() === k.pin.toLowerCase()) ? [E('option', { 'value': k.pin, 'selected': '' }, [k.pin])] : [],
			aps.map(n => E('option', { 'value': n.bssid, 'selected': k.pin && n.bssid.toLowerCase() === k.pin.toLowerCase() ? '' : null }, ['%s (%d dBm)'.format(n.bssid, Math.round(n.signal))]))));
		const auto = E('input', { 'type': 'checkbox', 'checked': k.autologin ? '' : null });
		const save = () => {
			const steps = [];
			if (mac.value === 'other' ? other.value.trim() : (mac.value === 'random' || (mac.value === 'real' && k.mac)))
				steps.push(() => callMac(k.id, mac.value === 'other' ? other.value.trim() : mac.value));
			if (pin.value !== (k.pin || 'off')) steps.push(() => callPin(k.id, pin.value));
			if (auto.checked !== !!k.autologin) steps.push(() => callAutologin(k.id, auto.checked ? 1 : 0));
			const all = [];
			return steps.reduce((p, f) => p.then(ok => ok && tools.check(f()).then(res => res && all.push.apply(all, res.changes))), Promise.resolve(1)).then(ok => {
				if (ok == null) return;
				ui.hideModal();
				return tools.stage({ changes: all }).then(() => this.loadOptions()).then(() => this.drawOptions(true));
			});
		};
		ui.showModal([k.ssid], [
			tools.field(_('MAC address'), E('div', {}, [mac, other, macs]), _('What this network sees. Some networks tie the login to it: with the address of a device that is already logged in, the router is logged in too. Switch that device\'s Wi-Fi to this router only afterwards.')),
			tools.field(_('Access point'), pin, aps.length || this.nets ? _('When several have this name and a far one is taken. It is then not used where this access point is missing.') : _('Scan first: then the access points in range are listed here.')),
			tools.field(_('Log in by itself'), auto, _('For login pages that only want a click on "accept": the router sends the form and thereby agrees to the terms in your name. Pages that want a name, a room number or a code stay yours.')),
			E('div', { 'class': 'right' }, [
				E('button', { 'class': 'btn', 'click': ui.hideModal }, [_('Cancel')]), ' ',
				E('button', { 'class': 'btn cbi-button-action', 'click': ui.createHandlerFn(this, save) }, [_('Save')])
			])
		]);
	},

	/* pin: connect to this one access point only (several of the same name on one band, #174) */
	connectDialog(net, pin) {
		const open = noPassword(net);
		const key = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'style': 'width:100%', 'placeholder': _('Password') });
		const ssid = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'style': 'width:100%', 'value': net.ssid || '', 'placeholder': _('Network name') });
		const sec = E('select', { 'class': 'cbi-input-select' }, SECURITY.map(s => E('option', { 'value': s, 'selected': s === (net.security || 'WPA2') ? '' : null }, [s])));
		const band = E('select', { 'class': 'cbi-input-select' }, [
			E('option', { 'value': '2g', 'selected': net.band !== '5' ? '' : null }, ['2.4 GHz']),
			E('option', { 'value': '5g', 'selected': net.band === '5' ? '' : null }, ['5 GHz'])
		]);
		const manual = !net.ssid;
		/* Travelmate recognises a hidden network only by the BSSID (the address of the access point) */
		const bssid = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'style': 'width:100%', 'list': 'mg1300-hidden', 'placeholder': '02:00:00:00:00:01',
			'value': manual && (this.hidden || []).length === 1 ? this.hidden[0].bssid : '' });
		/* 5 GHz uplinks are off: connecting to this network turns them on (#148) */
		const st = this.status || {};
		const allow5 = b => b === '5g' && !st.band5;
		const field = (label, el) => E('div', { 'class': 'cbi-value' }, [E('label', { 'class': 'cbi-value-title' }, [label]), E('div', { 'class': 'cbi-value-field' }, [el])]);

		/* a single string would be inserted as HTML: the name comes from the air (#137) */
		ui.showModal([manual ? _('Hidden network') : (pin ? _('Connect to %s, access point %s').format(net.ssid, pin) : _('Connect to %s').format(net.ssid))], [
			pin ? E('p', {}, [_('Only this access point is used. Out of its range the network does not connect; remove the choice under ⋯ ➔ MAC address, access point, login… ➔ Access point of the saved network.')]) : '',
			manual ? field(_('Network name'), ssid) : '',
			manual ? field(_('BSSID'), E('div', {}, [bssid,
				E('datalist', { 'id': 'mg1300-hidden' }, (this.hidden || []).map(n => E('option', { 'value': n.bssid }, ['%s GHz, %d dBm, %s'.format(n.band, n.signal, n.security)]))),
				E('div', { 'class': 'cbi-value-description' }, [_('Address of the access point; a hidden network is found only by it. After a scan the field offers the hidden ones in range.')])])) : '',
			manual ? field(_('Security'), sec) : '',
			manual ? field(_('Band'), band) : '',
			!manual && imitates(net, st.known) ? E('p', { 'style': 'color:' + TONE_COLOR.bad }, ['⚠ ' + _('Your saved network of this name has a password, this one has none: possibly an imitation. Connecting replaces the saved network and its password.')]) : '',
			(open && !manual) ? E('p', {}, [_('Open network: anyone nearby can read what is not encrypted. With the slide switch on, your devices go through the tunnel.')]) : field(_('Password'), key),
			!manual && allow5(net.band === '5' ? '5g' : '2g') ? E('p', {}, [_('This network is on 5 GHz. Connecting allows 5 GHz for the uplink; the router\'s own 5 GHz Wi-Fi then follows its channel, and devices on it may reconnect.')]) : '',
			E('div', { 'class': 'right' }, [
				E('button', { 'class': 'btn', 'click': ui.hideModal }, [_('Cancel')]), ' ',
				E('button', {
					'class': 'btn cbi-button-action',
					'click': ui.createHandlerFn(this, () => {
						const s = manual ? ssid.value : net.ssid;
						const security = manual ? sec.value : net.security;
						const b = manual ? band.value : (net.band === '5' ? '5g' : '2g');
						if (manual && !/^([0-9a-f]{2}:){5}[0-9a-f]{2}$/i.test(bssid.value.trim())) {
							ui.addNotification(null, E('p', {}, [_('A hidden network needs the BSSID of its access point, like 02:00:00:00:00:01.')]), 'error');
							bssid.focus();
							return;
						}
						return callAdd(s, security, b, key.value, manual ? bssid.value.trim() : '').then(check)
							/* "Only this one" ties the network to that access point; plain Connect unties a saved one */
							.then(res => {
								const had = !manual && (st.known || []).some(k => k.ssid === net.ssid && k.band === b && k.pin);
								return (pin ? callPin(res.id, pin, 1).then(check) : (had ? callPin(res.id, 'off', 1).then(check) : Promise.resolve())).then(() => res);
							})
							.then(res => (allow5(b) ? callBand5(1).then(check) : Promise.resolve()).then(() => callConnect(res.id)).then(check)).then(() => {
							ui.hideModal();
							ui.addNotification(null, E('p', {}, [_('Saved. Travelmate connects within a minute.')]), 'info');
							/* 5 GHz may be on now */
							return this.loadOptions().then(() => { this.drawOptions(true); return this.refresh(true); });
						}).catch(() => {});
					})
				}, [_('Connect')])
			])
		]);
		(manual ? ssid : key).focus();
	},

	/* empty list: say when the networks in range are of a kind this page cannot join */
	emptyText(all) {
		const names = all.filter(n => /Enterprise|WEP/.test(n.security)).map(n => n.ssid).filter((x, i, a) => a.indexOf(x) === i);
		if (!names.length) return _('No network found.');
		return _('No network this page can join. Enterprise or WEP: %s. Use Services ➔ Travelmate for these.').format(names.slice(0, 3).join(', ') + (names.length > 3 ? ', …' : ''));
	},

	scan(target) {
		this.lastScan = null;
		target.replaceChildren(E('em', { 'class': 'spinning' }, [_('Scanning, a few seconds…')]));
		/* a failed call is an error, not an empty list ("No network found") */
		/* LuCI waits 20 s; a scan that took longer has finished meanwhile and waits in the cache,
		   so ask once more before calling it an error */
		return callScan().catch(() => callScan()).catch(e => ({ error: _('The scan did not answer: %s').format(e.message || e) })).then(res => {
			const st = this.status || {};
			this.hidden = (res.networks || []).filter(n => !n.own && (n.hidden || !n.ssid));
			const all = (res.networks || []).filter(n => !n.own && !n.hidden && n.ssid)
				.map(n => Object.assign({}, n, { ssid: iwName(n.ssid) }));
			if (!res.error) {
				/* the saved networks show why they connect or not (#124) */
				this.nets = all;
				this.redraw();
			}
			this.lastScan = { res: res, all: all };
			this.drawScan(target);
		});
	},

	/* the result of the last scan; drawn again when the switch is moved, without a new scan */
	drawScan(target) {
		if (!this.lastScan) return;
		const res = this.lastScan.res, all = this.lastScan.all, st = this.status || {};
		const saved = (st.known || []).map(k => k.ssid);
		/* 5 GHz networks are listed also while they are off (#148), if there is a 5 GHz radio */
		const nets = all
			.filter(n => n.band === '2.4' || (n.band === '5' && (st.band5 || st.radio_5g)))
			.filter(n => !/Enterprise|WEP/.test(n.security))
			.sort((a, b) => b.signal - a.signal);
		/* one line per name and band, the strongest; only after hiding, so a protected network does
		   not take the line of an open one with the same name */
		const strongest = l => l.filter((n, i) => l.findIndex(m => m.ssid === n.ssid && m.band === n.band) === i);
		const list = strongest(this.hideLocked ? nets.filter(noPassword) : nets);
		const hidden = this.hideLocked ? strongest(nets.filter(n => !noPassword(n))).length : 0;
		/* every access point of a line: on a train one per carriage, same name, same band (#174) */
		const apsOf = n => nets.filter(m => m.ssid === n.ssid && m.band === n.band && m.security === n.security && m.bssid);
		const apList = n => {
			const aps = apsOf(n);
			if (aps.length < 2) return '';
			return E('details', { 'style': 'margin-top:.3em' }, [
				E('summary', { 'style': 'cursor:pointer;color:' + TONE_COLOR.warn }, [_('%d access points with this name').format(aps.length)]),
				E('table', { 'class': 'table', 'style': 'margin-top:.3em' }, aps.map(a => E('tr', { 'class': 'tr' }, [
					E('td', { 'class': 'td' }, [E('code', {}, [a.bssid])]),
					E('td', { 'class': 'td' }, [_('Channel %d').format(a.channel)]),
					E('td', { 'class': 'td' }, ['%d dBm'.format(Math.round(a.signal))]),
					E('td', { 'class': 'td cbi-section-actions' }, [E('button', { 'class': 'btn cbi-button', 'click': () => this.connectDialog(a, a.bssid) }, [_('Only this one')])])
				])))
			]);
		};
		if (res.error) { target.replaceChildren(E('p', {}, [res.error])); return; }
		/* one radio busy (e.g. while Travelmate reloads the Wi-Fi): its band is missing, say so */
		const partial = res.failed ? E('p', { 'style': 'color:' + TONE_COLOR.warn },
			['⚠ ' + _('Not every radio could scan (%s). Networks may be missing: scan again in a few seconds.').format(res.failed)]) : '';
		const note = hidden ? E('p', { 'class': 'cbi-value-description' }, [(list.length ? '' : _('No network without a password in range.') + ' ') + _('Hidden because they need a password: %d.').format(hidden)]) : '';
		target.replaceChildren(partial, note, list.length ? E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [E('th', { 'class': 'th' }, [_('Network')]), E('th', { 'class': 'th' }, [_('Signal')]), E('th', { 'class': 'th' }, [_('Band')]), E('th', { 'class': 'th' }, [_('Security')]), E('th', { 'class': 'th' }, [''])])
		].concat(list.map(n => E('tr', { 'class': 'tr mg1300-pick', 'tabindex': '0', 'role': 'button', 'title': _('Connect to %s').format(n.ssid),
			/* the row is the button (#231); the list of access points inside it keeps its own clicks */
			'click': ev => { if (!ev.target.closest('details, button, a')) this.connectDialog(n); },
			'keydown': ev => { if ((ev.key === 'Enter' || ev.key === ' ') && ev.target === ev.currentTarget) { ev.preventDefault(); this.connectDialog(n); } } }, [
			E('td', { 'class': 'td', 'data-title': _('Network') }, [E('strong', {}, [n.ssid]),
				imitates(n, st.known) ? E('div', { 'style': 'color:' + TONE_COLOR.bad }, ['⚠ ' + _('Your saved network of this name has a password, this one has none: possibly an imitation.')]) : '',
				saved.filter(s => s !== n.ssid && nameKey(s) === nameKey(n.ssid)).slice(0, 1).map(s => E('div', { 'style': 'color:' + TONE_COLOR.warn },
					['⚠ ' + _('Looks like your saved "%s" but is spelled differently: a different network.').format(s)])), apList(n)]),
			E('td', { 'class': 'td', 'data-title': _('Signal') }, [bars(n.signal)]),
			E('td', { 'class': 'td', 'data-title': _('Band') }, [n.band === '5' ? '5 GHz' : '2.4 GHz']),
			/* words instead of lock emoji (#233); an open network in the warning colour */
			E('td', { 'class': 'td', 'data-title': _('Security') }, [n.security === 'Open' ? E('span', { 'style': 'color:' + TONE_COLOR.warn }, [_('open')]) : n.security]),
			E('td', { 'class': 'td mg1300-pick-go' }, [n.band === '5' && !st.band5 ? _('Allow 5 GHz and connect') + ' ›' : '›'])
		])))) : (hidden ? '' : E('em', {}, [this.emptyText(all)])));
	},

	render(st) {
		this.status = st;
		const results = E('div', { 'id': 'mg1300-uplink-scan' });
		this.hideLocked = hideLocked();
		poll.add(() => this.refresh(), 10);
		/* nothing connected but networks saved: scan at once, so the page can say why (#124) */
		const connected = /^connected/.test(st.status || '');
		if (st.enabled && !connected && (st.known || []).some(k => k.enabled))
			window.setTimeout(() => this.scan(results), 0);
		return E('div', {}, [
			E('h2', {}, [_('Wi-Fi uplink')]),
			E('p', { 'class': 'cbi-map-descr' }, [
				_('Connects the router to an existing Wi-Fi (hotel, airport, phone hotspot) as its internet. Your devices stay on the router\'s own Wi-Fi.')
			]),
			this.renderTop(st),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Networks in range')]),
				E('div', { 'style': 'margin-bottom:.6em' }, [
					E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, () => this.scan(results)) }, [_('Scan')]), ' ',
					E('button', { 'class': 'btn cbi-button', 'click': () => this.connectDialog({}) }, [_('Hidden network…')]), ' ',
					E('label', { 'style': 'display:inline-flex;align-items:center;gap:.5em;margin:.4em 0 0 .4em' }, [
						E('input', { 'type': 'checkbox', 'role': 'switch', 'class': 'mg1300-switch', 'id': 'mg1300-uplink-hide-locked', 'checked': this.hideLocked ? '' : null,
							'change': ev => { this.hideLocked = hideLocked(ev.target.checked); this.drawScan(results); } }),
						' ', _('Hide networks that need a password')])
				]),
				results
			]),
			this.renderOptions(st),
			links.more(['admin/services/travelmate', 'admin/network/wireless', 'admin/network/network', 'admin/network/mwan3'])
		]);
	}
});
