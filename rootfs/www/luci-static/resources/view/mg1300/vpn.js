'use strict';
'require view';
'require rpc';
'require ui';
'require poll';
'require mg1300.vpnstate as vs';
'require mg1300.links as links';

/*
 * VPN setup (#78): paste or upload the WireGuard configuration of a VPN provider (a .conf file
 * with [Interface] and [Peer]). The router checks it, shows what it would set up, and saves it as
 * the tunnel the slide switch turns on and off. Keys are only sent to the router, never shown.
 */

const callStatus = rpc.declare({ object: 'mg1300-vpn', method: 'status', expect: { '': {} } });
const callCheck = rpc.declare({ object: 'mg1300-vpn', method: 'check', params: ['config'], expect: { '': {} } });
const callImport = rpc.declare({ object: 'mg1300-vpn', method: 'import', params: ['config'], expect: { '': {} } });
const callRemove = rpc.declare({ object: 'mg1300-vpn', method: 'remove', expect: { '': {} } });
const callExport = rpc.declare({ object: 'mg1300-vpn', method: 'export', expect: { '': {} } });
const callDomains = rpc.declare({ object: 'mg1300-vpn', method: 'domains', params: ['domains'], expect: { '': {} } });
const callDirect = rpc.declare({ object: 'mg1300-vpn', method: 'direct', params: ['on'], expect: { '': {} } });

function list(a) { return (a && a.length) ? a.join(', ') : '–'; }

function table(rows) {
	return E('table', { 'class': 'table' }, rows.filter(r => r).map(r =>
		E('tr', { 'class': 'tr' }, [E('td', { 'class': 'td left', 'style': 'width:33%' }, [r[0]]), E('td', { 'class': 'td left' }, [r[1]])])));
}

/* the switch with its words, above the state (#228) */
const toggleRow = sw => E('label', { 'class': 'mg1300-switch-row', 'style': 'display:inline-flex;align-items:center;gap:.6em;margin:.4em 0' }, [sw, E('strong', {}, [_('VPN on')])]);

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() {
		return Promise.all([L.resolveDefault(callStatus(), {}), vs.load()]);
	},

	statusBox(st, v) {
		if (!st.configured)
			return E('div', { 'class': 'alert-message notice' }, [
				E('strong', {}, [_('No VPN set up yet.')]), ' ',
				_('Paste the WireGuard configuration from your VPN provider below, or choose the .conf file.')
			]);
		return E('div', {}, [
			table([
				[_('Server'), list(st.endpoints)],
				[_('Addresses'), list(st.addresses)],
				[_('DNS'), list(st.dns)],
				[_('Internal domains'), list(st.domains)]
			]),
			this.stateBox(v)
		]);
	},

	/* switch, tunnel, handshake, kill switch: the same as on VPN switch (#149) */
	stateBox(v) {
		return E('div', { 'id': 'mg1300-vpn-state' }, [
			v && v.configured ? toggleRow(vs.power(v, () => this.refreshState())) : '',
			vs.table(v),
			E('div', { 'style': 'display:flex;flex-wrap:wrap;gap:.4em;margin:.6em 0' }, vs.buttons(v, () => this.refreshState()).concat([
				E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/travel/vpn-switch') }, [_('VPN switch settings')])
			]))
		]);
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

	render([st, v]) {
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
					E('p', {}, [v && v.position === 'on' ? _('The VPN starts now: the switch is on. The white light shows when the tunnel is up.') : _('Push the slide switch on the side of the router to turn the VPN on. The white light shows when the tunnel is up.')]),
					(res.warnings && res.warnings.length) ? E('ul', {}, res.warnings.map(w => E('li', {}, [w]))) : '',
					E('div', { 'class': 'right' }, [
						E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/travel/vpn-switch') }, [_('VPN switch settings')]), ' ',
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
			if (!confirm(_('Delete the VPN? The slide switch then does nothing until you set up a new one.')))
				return;
			return callRemove().then(() => location.reload());
		};

		if (st.configured) poll.add(() => this.refreshState(), 5);
		return E('div', {}, [
			E('h2', {}, [_('VPN setup')]),
			E('p', { 'class': 'cbi-map-descr' }, [
				_('Your VPN provider gives you a WireGuard configuration: a file ending in .conf, or text starting with [Interface]. The slide switch on the side of the router turns this VPN on and off.')
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Now')]),
				this.statusBox(st, v),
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
			links.more(['admin/network/network', 'admin/network/firewall', 'admin/network/dhcp'])
		]);
	}
});
