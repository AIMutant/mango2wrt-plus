'use strict';
'require view';
'require ui';
'require rpc';
'require poll';
'require travelwrt.qrcode as qr';
'require travelwrt.tools as tools';
'require travelwrt.toggle as toggle';

/*
 * TravelWrt ➔ USB storage (#299, package travelwrt-storage): the drive, remove safely, the network
 * share and the upload page in the browser. Switches and buttons act at once.
 */

const call = (method, params) => rpc.declare({ nobatch: true, object: 'travelwrt-storage', method: method, params: params, expect: { '': {} } });
const callStatus = call('status');
const callMount = call('mount', ['dev']);
const callEject = call('eject');
const callPassword = call('password', ['password']);
const callSmb = call('smb', ['on']);
const callUpload = call('upload', ['on']);

const size = kib => kib >= 1048576 ? '%.1f GB'.format(kib / 1048576) : '%d MB'.format(Math.round(kib / 1024));

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	load() { return L.resolveDefault(callStatus(), {}); },

	refresh() {
		return this.load().then(st => {
			if (!st.disks) return;
			[['drives', this.drives(st)], ['share', this.share(st)]].forEach(([id, node]) => {
				const old = document.getElementById('travelwrt-storage-' + id);
				if (old && !old.isEqualNode(node)) old.replaceWith(node);
			});
		});
	},

	act(p) { return tools.check(p).then(res => this.refresh().then(() => res)); },

	drives(st) {
		const rows = (st.disks || []).map(d => {
			const here = st.mounted === d.dev;
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left' }, [E('strong', {}, [d.label || d.dev]), ' ', E('small', {}, ['/dev/' + d.dev])]),
				E('td', { 'class': 'td left' }, [d.fs || _('unknown')]),
				E('td', { 'class': 'td left' }, [here ? _('%s of %s free').format(size(d.free), size(d.size)) : size(d.size)]),
				E('td', { 'class': 'td left' }, [d.speed >= 5000 ? 'USB 3' : d.speed >= 480 ? 'USB 2.0' : '']),
				E('td', { 'class': 'td right' }, [
					here ? E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, () => this.act(callEject())) }, [_('Remove safely')])
						: d.mounted ? _('mounted at %s').format(d.mounted)
						: !d.supported ? _('cannot be used: ext4, FAT or exFAT is needed')
						: st.mounted ? '' : E('button', { 'class': 'btn cbi-button', 'click': ui.createHandlerFn(this, () => this.act(callMount(d.dev))) }, [_('Mount')])
				])
			]);
		});
		return E('div', { 'class': 'cbi-section', 'id': 'travelwrt-storage-drives' }, [
			E('h3', {}, [_('Drive')]),
			rows.length ? E('table', { 'class': 'table' }, rows) : E('p', {}, [_('No USB drive found. Plug one in.')]),
			st.mounted ? E('p', { 'class': 'cbi-value-description' }, [_('Press "Remove safely" before you pull the drive out. exFAT and FAT can be damaged otherwise.')]) : ''
		]);
	},

	share(st) {
		const smb = 'smb://%s/travel'.format(st.ip), url = 'http://%s:%d'.format(st.ip, st.port);
		const code = E('div', { 'style': 'max-width:12em' });
		if (st.upload && st.mounted) try { code.appendChild(qr.svg(url)); } catch (e) {}
		return E('div', { 'class': 'cbi-section', 'id': 'travelwrt-storage-share' }, [
			E('h3', {}, [_('Share the drive')]),
			st.password ? E('p', {}, [_('User name: %s. The password is the one set below.').format(st.user)])
				: E('p', {}, [E('strong', {}, [_('Set a password below first.')])]),
			toggle.row(!!st.smb, _('Network share (SMB)'), on => this.act(callSmb(on ? 1 : 0)),
				_('For the file apps of iPhone, Android, Windows and macOS. Only devices in your own network reach it.')),
			st.smb && st.mounted ? E('p', {}, [_('Address: %s (Windows: %s)').format(smb, '\\\\' + st.ip + '\\travel')]) : '',
			toggle.row(!!st.upload, _('Upload in the browser'), on => this.act(callUpload(on ? 1 : 0)),
				_('A page of its own to pick photos and files and upload them, without an app. Files there cannot be deleted or replaced. The connection is not encrypted beyond your Wi-Fi password.')),
			st.upload && st.mounted ? E('div', {}, [E('p', {}, [_('Address: '), E('a', { 'href': url, 'target': '_blank', 'rel': 'noreferrer' }, [url])]), code]) : '',
			(st.smb || st.upload) && !st.mounted ? E('p', {}, [_('Switched on, but no drive is mounted.')]) : ''
		]);
	},

	render(st) {
		const pw = E('input', { 'type': 'password', 'class': 'cbi-input-password', 'autocomplete': 'new-password', 'placeholder': _('at least 8 characters') });
		const set = () => tools.check(callPassword(pw.value)).then(res => {
			if (!res) return;
			pw.value = '';
			tools.info(_('Password set.'));
			return this.refresh();
		});
		poll.add(() => this.refresh(), 5);
		return E('div', {}, [
			E('h2', {}, [_('USB storage')]),
			E('p', { 'class': 'cbi-map-descr' }, [_('Keep photos and videos on a stick or disk at the router. The drive is not encrypted, and it should not be the only copy.')]),
			this.drives(st),
			this.share(st),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [_('Password for share and upload')]),
				E('p', { 'class': 'cbi-section-descr' }, [_('Its own password, so that nobody needs the router\'s.')]),
				pw, ' ', E('button', { 'class': 'btn cbi-button cbi-button-apply', 'click': ui.createHandlerFn(this, set) }, [_('Set password')])
			])
		]);
	}
});
