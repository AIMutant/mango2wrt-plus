'use strict';
'require baseclass';
'require rpc';
'require ui';

/*
 * One WireGuard profile on TravelWrt ➔ Tunnels (#78, #283): paste or upload the configuration of a
 * VPN provider (a .conf file with [Interface] and [Peer]). The router checks it, shows what it
 * would set up, and saves it. Keys are only sent to the router, never shown.
 */

const callStatus = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'status', params: ['interface'], expect: { '': {} } });
const callCheck = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'check', params: ['config', 'interface'], expect: { '': {} } });
const callImport = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'import', params: ['config', 'interface'], expect: { '': {} } });
const callExport = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'export', params: ['interface'], expect: { '': {} } });
const callDomains = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'domains', params: ['domains', 'interface'], expect: { '': {} } });
const callDirect = rpc.declare({ nobatch: true, object: 'mg1300-vpn', method: 'direct', params: ['on'], expect: { '': {} } });

function list(a) { return (a && a.length) ? a.join(', ') : '–'; }

function table(rows) {
	return E('table', { 'class': 'table' }, rows.filter(r => r).map(r =>
		E('tr', { 'class': 'tr' }, [E('td', { 'class': 'td left', 'style': 'width:33%' }, [r[0]]), E('td', { 'class': 'td left' }, [r[1]])])));
}

return baseclass.extend({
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

	/* what goes through the tunnel, IPv4 and IPv6 separately */
	traffic(res) {
		if (res.all_traffic)
			return _('all traffic goes through the VPN (IPv4 and IPv6)');
		if (res.all_ipv4)
			return _('all IPv4 traffic goes through the VPN, IPv6 does not');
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
				? E('p', { 'class': 'cbi-value-description' }, [_('Is this a VPN to your home or office? To reach devices there by name, add the domain of that network to the DNS line, for example "DNS = 10.0.0.1, corp.example". For a commercial VPN provider this is not needed.')]) : ''
		]);
	},

	/* internal domains (#116): names of the home or office network behind the VPN that point to
	   private addresses; for them only, the router accepts private answers from the VPN's DNS */
	domainsBox(st, id) {
		const input = E('input', { 'type': 'text', 'class': 'cbi-input-text', 'style': 'width:100%',
			'value': (st.domains || []).join(' '), 'placeholder': 'corp.example home.arpa' });
		const direct = E('input', { 'type': 'checkbox', 'id': 'mg1300-vpn-direct' });
		direct.checked = !!st.direct;
		const save = () => callDomains(input.value.trim(), id).then(res => {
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
			E('p', { 'class': 'cbi-section-descr' }, [_('Domains of your home or office network behind the VPN, for example corp.example for nas.corp.example. Names in these domains usually point to private addresses. The router normally blocks such answers for security reasons and allows them only for the domains listed here. They are usually taken from the DNS line of the configuration. Separate several domains with spaces.')]),
			input,
			E('p', {}, [direct, ' ', E('label', { 'for': 'mg1300-vpn-direct' }, [_('While the VPN is off, look up these names in the network the router is connected to')])]),
			E('p', { 'class': 'cbi-value-description' }, [_('Useful if you also use the router at home without the VPN. Off (default): without the VPN these names are not looked up, so a hotel or train network never sees them. On: while the VPN is switched off, the router asks the DNS server of the current network. That network can then see these names and answer them with any address, including private ones. Only turn this on if you switch the VPN off at home and leave it on everywhere else.')]),
			E('div', { 'class': 'cbi-page-actions' }, [E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, save) }, [_('Save')])])
		]);
	},

	/* the editor of the profile "id"; name(): what the name field says; done(): after saving */
	render(id, name, done) {
		return L.resolveDefault(callStatus(id), {}).then(st => this.editor(st, id, name, done));
	},

	editor(st, id, name, done) {
		const text = E('textarea', {
			'class': 'cbi-input-textarea', 'rows': 14, 'style': 'width:100%;font-family:monospace',
			'spellcheck': 'false', 'autocomplete': 'off',
			'placeholder': '[Interface]\nPrivateKey = …\nAddress = 10.0.0.2/32\nDNS = 10.0.0.1, corp.example\n\n[Peer]\nPublicKey = …\nEndpoint = vpn.example.net:51820\nAllowedIPs = 0.0.0.0/0, ::/0'
		});
		const out = E('div');
		const check = () => {
			if (!text.value.trim()) { out.innerHTML = ''; return Promise.resolve(); }
			return callCheck(text.value, id).then(res => {
				out.innerHTML = '';
				if (!res.ok)
					return out.appendChild(E('div', { 'class': 'alert-message warning' }, [_('There is a problem with this configuration: %s').format(res.error || '?')]));
				out.appendChild(this.preview(res));
			});
		};
		const file = E('input', { 'type': 'file', 'accept': '.conf,text/plain', 'style': 'display:none', 'change': ev => {
			const f = ev.target.files && ev.target.files[0];
			if (!f) return;
			/* so that picking the same file again fires "change" again */
			ev.target.value = '';
			if (f.size > 65536)
				return ui.addNotification(null, E('p', {}, [_('This file is too large to be a WireGuard configuration.')]), 'error');
			const r = new FileReader();
			r.onload = () => { text.value = r.result; check(); };
			r.readAsText(f);
		} });

		let editing = false;
		const save = () => {
			/* without a new text: only the name */
			if (!text.value.trim()) {
				if (st.configured) return done(id);
				return ui.addNotification(null, E('p', {}, [_('Please paste a configuration first.')]), 'error');
			}
			if (st.configured && !confirm(editing ? _('Save the changes to this profile?') : _('Replace the configuration of this profile?')))
				return;
			return callImport(text.value, id).then(res => {
				if (!res.ok)
					return ui.addNotification(null, E('p', {}, [_('Not saved: %s').format(res.error || '?')]), 'error');
				text.value = '';
				(res.warnings || []).forEach(w => ui.addNotification(null, E('p', {}, [w]), 'warning'));
				return done(id);
			});
		};

		/* edit (#118): the configuration as it is, keys as "(unchanged)": they stay on the router */
		const title = E('h4', {}, [st.configured ? _('Replace with a new configuration') : _('WireGuard configuration')]);
		const edit = () => callExport(id).then(res => {
			if (!res.ok)
				return ui.addNotification(null, E('p', {}, [_('Could not read the profile: %s').format(res.error || '?')]), 'error');
			editing = true;
			text.value = res.config || '';
			title.textContent = _('Edit the configuration');
			text.focus();
			return check();
		});

		return E('div', {}, [
			st.configured ? E('div', {}, [
				this.statusBox(st),
				E('div', { 'class': 'right' }, [E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, edit) }, [_('Edit the configuration')])]),
				this.domainsBox(st, id)
			]) : '',
			title,
			E('p', {}, [
				E('button', { 'class': 'btn cbi-button', 'click': ev => { ev.preventDefault(); file.click(); } }, [_('Choose .conf file…')]),
				file, ' ', _('or paste the text:')
			]),
			text,
			E('p', { 'class': 'cbi-value-description' }, [_('The DNS line may also contain the domains of the network behind the VPN (corp.example in this example). The DNS server of the VPN then answers for them. If your configuration has no such domains, leave them out.')]),
			E('p', { 'class': 'cbi-value-description' }, [
				_('Your keys are stored on the router only and are never shown again. When you edit a profile, "(unchanged)" stands for a stored key; to replace the key, enter the new one there. Commands in the file, such as PostUp, are ignored for security reasons.')
			]),
			out,
			E('div', { 'class': 'cbi-page-actions' }, [
				E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, check) }, [_('Check')]), ' ',
				E('button', { 'class': 'btn cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, save) }, [_('Save')])
			])
		]);
	}
});
