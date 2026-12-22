'use strict';
'require view';
'require rpc';
'require ui';
'require poll';
'require uci';
'require network';
'require mg1300.vpnstate as vs';
'require mg1300.vpnswitch as vswitch';
'require mg1300.links as links';

/*
 * TravelWrt ➔ VPN (#232): one page in three parts, Status, Configuration and Slide switch (the page VPN
 * switch before; its address opens that part).
 *
 * Configuration (#78): paste or upload the WireGuard configuration of a VPN provider (a .conf file
 * with [Interface] and [Peer]). The router checks it, shows what it would set up, and saves it as
 * the tunnel the slide switch turns on and off. Keys are only sent to the router, never shown.
 */

const callStatus = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'status', expect: { '': {} } });
const callCheck = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'check', params: ['config'], expect: { '': {} } });
const callImport = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'import', params: ['config'], expect: { '': {} } });
const callRemove = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'remove', expect: { '': {} } });
const callExport = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'export', expect: { '': {} } });
const callDomains = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'domains', params: ['domains'], expect: { '': {} } });
const callDirect = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'direct', params: ['on'], expect: { '': {} } });

function list(a) { return (a && a.length) ? a.join(', ') : '–'; }

function table(rows) {
	return E('table', { 'class': 'table' }, rows.filter(r => r).map(r =>
		E('tr', { 'class': 'tr' }, [E('td', { 'class': 'td left', 'style': 'width:33%' }, [r[0]]), E('td', { 'class': 'td left' }, [r[1]])])));
}

const callAccess = rpc.declare({ object: 'session', method: 'access', params: ['scope', 'object', 'function'], expect: { 'access': false } });

const PARTS = [['status', _('Status')], ['config', _('Configuration')], ['switch', _('Slide switch')]];

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		/* the part Slide switch needs its own rights (luci-app-mg1300-switch); the page itself only those of the VPN */
		return Promise.all([L.resolveDefault(callStatus(), {}), vs.load(), network.getNetworks(),
			L.resolveDefault(callAccess('access-group', 'luci-app-mg1300-switch', 'write'), false)
				.then(ok => ok ? L.resolveDefault(uci.load('mg1300'), null).then(() => true) : false)]);
	},

	/* what is set up: the part Configuration */
	statusBox(st) {
		if (!st.configured)
			return E('div', { 'class': 'alert-message notice' }, [
				E('strong', {}, [_('No VPN set up yet.')]), ' ',
				_('Paste the WireGuard configuration from your VPN provider below, or choose the .conf file.')
			]);
		return table([
			[_('Server'), list(st.endpoints)],
			[_('Addresses'), list(st.addresses)],
			[_('DNS'), list(st.dns)],
			[_('Internal domains'), list(st.domains)]
		]);
	},

	/* the part Status: switch, server, last answer, kill switch, hotel login (#149, #228) */
	stateBox(v) {
		const btns = vs.buttons(v, () => this.refreshState());
		if (!(v && v.configured))
			btns.push(E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': () => this.show('config') }, [_('Set up VPN')]));
		return E('div', { 'class': 'cbi-section', 'id': 'mg1300-vpn-state' }, [
			E('div', { 'class': 'mg1300-card-head', 'style': 'display:flex;align-items:center;justify-content:space-between;gap:1em' }, [
				E('h3', {}, [_('Now')]), v && v.configured ? vs.power(v, () => this.refreshState()) : ''
			]),
			vs.table(v),
			E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.4em;margin:.6em 0' }, btns)
		]);
	},

	/* one of the three parts; the address keeps it (#status, #config, #switch) */
	show(id) {
		PARTS.forEach(([p]) => {
			const pane = document.getElementById('mg1300-vpn-' + p + '-part');
			const tab = document.getElementById('mg1300-vpn-' + p + '-tab');
			if (pane) pane.hidden = p !== id;
			if (tab) {
				tab.className = p === id ? 'cbi-tab' : 'cbi-tab-disabled';
				tab.firstChild.setAttribute('aria-selected', p === id ? 'true' : 'false');
			}
		});
		if (history.replaceState) history.replaceState(null, '', '#' + id);
		/* LuCI's Save & Apply reloads the page without the #part: the part stays open */
		try { window.sessionStorage.setItem('mg1300-vpn-part', id); } catch (e) {}
	},

	/* the part to open: from the address, the old page VPN switch, or Configuration while nothing is set up */
	firstPart(st, parts) {
		const known = p => parts.some(([q]) => q === p);
		const h = (location.hash || '').slice(1);
		if (known(h)) return h;
		/* the old addresses of VPN switch, as typed: an alias keeps them in the browser */
		const old = /\/(vpn-switch|mg1300-switch)\/?$/;
		if (known('switch') && (old.test(location.pathname) || old.test('/' + (L.env.requestpath || []).join('/')))) return 'switch';
		if (!st.configured) return 'config';
		let last = null;
		try { last = window.sessionStorage.getItem('mg1300-vpn-part'); } catch (e) {}
		return known(last) ? last : 'status';
	},

	refreshState() {
		return vs.load().then(v => {
			const old = document.getElementById('mg1300-vpn-state');
			if (!v || !old) return;
			const node = this.stateBox(v);
			if (!old.isEqualNode(node)) old.replaceWith(node);
		});
	},

	/* what goes through the tunnel, IPv4 and IPv6 separately */
	traffic(res) {
		if (res.all_traffic)
			return _('everything through the tunnel (IPv4 and IPv6)');
		if (res.all_ipv4)
			return _('all IPv4 through the tunnel; IPv6 not');
		return _('only these networks: %s').format(list([].concat.apply([], (res.peers || []).map(p => p.allowed_ips))));
	},

	preview(res) {
		return E('div', {}, [
			E('p', {}, [E('strong', {}, [_('The router would set up:')])]),
			table([
				[_('Tunnel'), res.interface],
				[_('Server'), list((res.peers || []).map(p => p.endpoint))],
				[_('Addresses'), list(res.addresses)],
				[_('DNS'), list(res.dns)],
				[_('Internal domains'), list(res.domains)],
				[_('Traffic'), this.traffic(res)]
			]),
			(res.warnings && res.warnings.length) ? E('ul', {}, res.warnings.map(w => E('li', {}, [w]))) : '',
			/* a VPN in a private network without a domain: its names do not resolve by themselves (#130) */
			(!(res.domains || []).length && (res.dns || []).some(d => /^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|f[cd])/i.test(d)))
				? E('p', { 'class': 'cbi-value-description' }, [_('For a home or office VPN: to reach devices there by name, add the domain of that network to the DNS line, for example "DNS = 10.0.0.1, corp.example". A VPN provider needs none.')]) : ''
		]);
	},

	/* internal domains (#116): names of the home or office network behind the VPN that point to
	   private addresses; for them only, the router accepts private answers from the VPN's DNS */
	domainsBox(st) {
		const input = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'style': 'width:100%',
			'value': (st.domains || []).join(' '), 'placeholder': 'corp.example home.arpa' });
		const direct = E('input', { 'type': 'checkbox', 'id': 'mg1300-vpn-direct' });
		direct.checked = !!st.direct;
		const save = () => callDomains(input.value.trim()).then(res => {
			if (!res.ok)
				return ui.addNotification(null, E('p', {}, [_('Not saved: %s').format(res.error || '?')]), 'error');
			return callDirect(direct.checked ? 1 : 0).then(r => {
				if (!r.ok)
					return ui.addNotification(null, E('p', {}, [_('Not saved: %s').format(r.error || '?')]), 'error');
				ui.addNotification(null, E('p', {}, [_('Saved.')]), 'info');
			});
		});
		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [_('Internal domains')]),
			E('p', { 'class': 'cbi-section-descr' }, [_('Names of the network behind the VPN, for example your home or office network (nas.corp.example). They point to private addresses, which the router normally refuses as a protection; for these domains it accepts them from the VPN\'s DNS. Usually taken from the DNS line of the configuration. Separate several with spaces.')]),
			input,
			E('p', {}, [direct, ' ', E('label', { 'for': 'mg1300-vpn-direct' }, [_('While the VPN is off, ask the network the router is connected to for these names')])]),
			E('p', { 'class': 'cbi-value-description' }, [_('For a home network that knows these names itself. Off (the default): without the VPN these names get no answer, so they never reach the DNS of a hotel or train network. On: they are asked there only while the VPN is switched off, not while it starts or is broken, and not during the hotel login; that network then sees which of these names you look up, and its answers for them are taken even when they point into a private network. Tick it only if you switch the VPN off at home and keep it on elsewhere.')]),
			E('div', { 'class': 'cbi-page-actions' }, [E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, save) }, [_('Save')])])
		]);
	},

	render([st, v, nets, switchOk]) {
		/* no slide switch in use (mg1300-hw, More functions ➔ Router): the part keeps the kill switch
		   and the expert settings under the name Settings; the texts speak of the switch on this page */
		const hasSwitch = !(v && v.has_switch === false);
		const parts = PARTS.filter(([p]) => p !== 'switch' || switchOk)
			.map(([p, label]) => [p, p === 'switch' && !hasSwitch ? _('Settings') : label]);
		const text = E('textarea', {
			'class': 'cbi-input-textarea', 'rows': 14, 'style': 'width:100%;font-family:monospace',
			'spellcheck': 'false', 'autocomplete': 'off',
			'placeholder': '[Interface]\nPrivateKey = …\nAddress = 10.0.0.2/32\nDNS = 10.0.0.1, corp.example\n\n[Peer]\nPublicKey = …\nEndpoint = vpn.example.net:51820\nAllowedIPs = 0.0.0.0/0, ::/0'
		});
		const file = E('input', { 'type': 'file', 'accept': '.conf,text/plain', 'style': 'display:none', 'change': ev => {
			const f = ev.target.files && ev.target.files[0];
			if (!f) return;
			/* so that picking the same file again fires "change" again */
			ev.target.value = '';
			if (f.size > 65536)
				return ui.addNotification(null, E('p', {}, [_('That file is too large for a WireGuard configuration.')]), 'error');
			const r = new FileReader();
			r.onload = () => { text.value = r.result; check(); };
			r.readAsText(f);
		} });
		const out = E('div');

		const check = () => {
			if (!text.value.trim()) { out.innerHTML = ''; return Promise.resolve(); }
			return callCheck(text.value).then(res => {
				out.innerHTML = '';
				if (!res.ok)
					return out.appendChild(E('div', { 'class': 'alert-message warning' }, [_('This configuration cannot be used: %s').format(res.error || '?')]));
				out.appendChild(this.preview(res));
			});
		};

		const save = () => {
			if (!text.value.trim())
				return ui.addNotification(null, E('p', {}, [_('Paste a configuration first.')]), 'error');
			if (st.configured && !confirm(editing ? _('Save the changes to the VPN?') : _('Replace the VPN that is set up now?')))
				return;
			return callImport(text.value).then(res => {
				if (!res.ok)
					return ui.addNotification(null, E('p', {}, [_('Not saved: %s').format(res.error || '?')]), 'error');
				text.value = '';
				ui.showModal(_('VPN saved'), [
					E('p', {}, [!hasSwitch ? _('Turn the VPN on with the switch on the part Status or on the start page.')
						: v && v.position === 'on' ? _('The VPN starts now: the switch is on. The white light shows when the tunnel is up.') : _('Push the slide switch on the side of the router to turn the VPN on. The white light shows when the tunnel is up.')]),
					(res.warnings && res.warnings.length) ? E('ul', {}, res.warnings.map(w => E('li', {}, [w]))) : '',
					E('div', { 'class': 'right' }, [
						switchOk ? E('button', { 'class': 'btn cbi-button', 'click': () => { ui.hideModal(); this.show('switch'); } }, [hasSwitch ? _('Slide switch settings') : _('Settings')]) : '', ' ',
						E('a', { 'class': 'btn cbi-button-action', 'href': L.url('admin/travel/home') }, [_('To the start page')])
					])
				]);
			});
		};

		/* edit (#118): the configuration as it is, keys as "(unchanged)": they stay on the router */
		let editing = false;
		const title = E('h3', {}, [st.configured ? _('Replace with a new configuration') : _('WireGuard configuration')]);
		const edit = () => callExport().then(res => {
			if (!res.ok)
				return ui.addNotification(null, E('p', {}, [_('Could not read the VPN: %s').format(res.error || '?')]), 'error');
			editing = true;
			text.value = res.config || '';
			title.textContent = _('Edit the configuration');
			text.focus();
			text.scrollIntoView({ block: 'center' });
			return check();
		});

		const remove = () => {
			if (!confirm(_('Delete the VPN? Nothing turns a VPN on then, until you set up a new one.')))
				return;
			return callRemove().then(() => location.reload());
		};

		poll.add(() => this.refreshState(), 5);
		const tabs = E('ul', { 'class': 'cbi-tabmenu', 'role': 'tablist' }, parts.map(([id, label]) =>
			E('li', { 'id': 'mg1300-vpn-' + id + '-tab', 'class': 'cbi-tab-disabled' }, [
				E('a', { 'href': '#' + id, 'role': 'tab', 'click': ev => { ev.preventDefault(); this.show(id); } }, [label])])));
		return (switchOk ? vswitch.render(nets, () => this.show('config'), !hasSwitch) : Promise.resolve(null)).then(switchNode => {
			const page = E('div', {}, [
				E('h2', {}, [_('VPN')]),
				E('p', { 'class': 'cbi-map-descr' }, [
					_('Your VPN provider gives you a WireGuard configuration: a file ending in .conf, or text starting with [Interface].') + ' ' +
						(hasSwitch ? _('The slide switch on the side of the router turns this VPN on and off.') : _('The switch on the part Status turns it on and off.'))
				]),
				tabs,
				E('div', { 'id': 'mg1300-vpn-status-part', 'role': 'tabpanel' }, [this.stateBox(v)]),
				E('div', { 'id': 'mg1300-vpn-config-part', 'role': 'tabpanel' }, [
					E('div', { 'class': 'cbi-section' }, [
						E('h3', {}, [_('Set up')]),
						this.statusBox(st),
						st.configured ? E('div', { 'class': 'right' }, [
							E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, edit) }, [_('Edit')]), ' ',
							E('button', { 'class': 'btn cbi-button cbi-button-negative', 'click': ui.createHandlerFn(this, remove) }, [_('Delete VPN')])
						]) : ''
					]),
					st.configured ? this.domainsBox(st) : '',
					E('div', { 'class': 'cbi-section' }, [
						title,
						E('p', {}, [
							E('button', { 'class': 'btn cbi-button', 'click': ev => { ev.preventDefault(); file.click(); } }, [_('Choose .conf file…')]),
							file, ' ', _('or paste the text:')
						]),
						text,
						E('p', { 'class': 'cbi-value-description' }, [_('Names in the DNS line (here corp.example) are the domains of the network behind the VPN; its DNS answers for them. Leave them out if your configuration has none.')]),
						E('p', { 'class': 'cbi-value-description' }, [
							_('The private key goes only to the router. Lines like PostUp are ignored: nothing from the file is run. When you edit, the keys show as (unchanged) and stay as they are; put a new key in their place to replace one.')
						]),
						out,
						E('div', { 'class': 'cbi-page-actions' }, [
							E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, check) }, [_('Check')]), ' ',
							E('button', { 'class': 'btn cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, save) }, [_('Save')])
						])
					]),
				]),
				switchNode ? E('div', { 'id': 'mg1300-vpn-switch-part', 'role': 'tabpanel' }, [
					E('p', { 'class': 'cbi-section-descr' }, [_('The slide switch on the side of the router turns the tunnel on and off. Other functions can be chosen here. On: the tunnel starts once an uplink works and the clock is set; with the kill switch, clients reach the internet only through it. Off: the tunnel stops at once.')]),
					switchNode
				]) : '',
				links.more(['admin/network/network', 'admin/network/firewall', 'admin/network/dhcp', 'admin/system/leds', 'admin/network/mwan3'])
			]);
			const first = this.firstPart(st, parts);
			window.setTimeout(() => this.show(first), 0);
			parts.forEach(([p]) => { page.querySelector('#mg1300-vpn-' + p + '-part').hidden = p !== first; });
			return page;
		});
	}
});
