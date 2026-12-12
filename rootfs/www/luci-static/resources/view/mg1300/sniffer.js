'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

var callStatus = rpc.declare({ object: 'mg1300-sniffer', method: 'status', expect: {} });
var callIfaces = rpc.declare({ object: 'mg1300-sniffer', method: 'ifaces', expect: {} });
var callFiles = rpc.declare({ object: 'mg1300-sniffer', method: 'files', expect: {} });
var callStart = rpc.declare({ object: 'mg1300-sniffer', method: 'start',
	params: [ 'iface', 'dir', 'size', 'files', 'duration', 'filter' ], expect: {} });
var callStop = rpc.declare({ object: 'mg1300-sniffer', method: 'stop', expect: {} });
var callRemove = rpc.declare({ object: 'mg1300-sniffer', method: 'remove',
	params: [ 'dir', 'name' ], expect: {} });
var callMonAdd = rpc.declare({ object: 'mg1300-sniffer', method: 'monitor_add',
	params: [ 'phy', 'channel' ], expect: {} });
var callMonDel = rpc.declare({ object: 'mg1300-sniffer', method: 'monitor_del', expect: {} });

function fmtSize(n) {
	if (n > 1048576) return (n / 1048576).toFixed(1) + ' MB';
	if (n > 1024) return (n / 1024).toFixed(0) + ' kB';
	return n + ' B';
}

function fmtTime(s) {
	var m = Math.floor(s / 60);
	return m + ' min ' + (s % 60) + ' s';
}

function report(res) {
	if (res && res.error)
		ui.addNotification(null, E('p', {}, res.error), 'danger');
}

function download(dir, name) {
	var form = E('form', { method: 'post', action: L.env.cgi_base + '/cgi-download', enctype: 'application/x-www-form-urlencoded' }, [
		E('input', { type: 'hidden', name: 'sessionid', value: rpc.getSessionID() }),
		E('input', { type: 'hidden', name: 'path', value: dir + '/' + name }),
		E('input', { type: 'hidden', name: 'filename', value: name })
	]);
	document.body.appendChild(form);
	form.submit();
	document.body.removeChild(form);
}

return view.extend({
	load: function() {
		return Promise.all([ L.resolveDefault(callStatus(), {}), L.resolveDefault(callIfaces(), {}), L.resolveDefault(callFiles(), {}) ]);
	},

	render: function(data) {
		var st = data[0] || {}, ifs = data[1] || {}, fl = data[2] || {};
		var statusBox = E('div', { 'class': 'cbi-section' });
		var filesBox = E('div', { 'class': 'cbi-section' });

		var iface = E('select', { 'class': 'cbi-input-select' },
			(ifs.ifaces || []).map(function(n) { return E('option', { value: n, selected: n === 'br-lan' }, n); }));
		var dir = E('select', { 'class': 'cbi-input-select' },
			(st.dirs || [ '/tmp/sniffer' ]).map(function(d) { return E('option', { value: d },
				d === '/tmp/sniffer' ? d + ' (RAM, at most 40 MB)' : d); }));
		var size = E('input', { type: 'number', min: 1, max: 1000, value: 10, 'class': 'cbi-input-text', style: 'width:6em' });
		var files = E('input', { type: 'number', min: 1, max: 100, value: 4, 'class': 'cbi-input-text', style: 'width:6em' });
		var dur = E('input', { type: 'number', min: 0, value: 0, 'class': 'cbi-input-text', style: 'width:6em' });
		var filter = E('input', { type: 'text', placeholder: 'host 192.168.1.50 and port 443', 'class': 'cbi-input-text', style: 'width:25em' });

		function row(label, el, hint) {
			return E('div', { 'class': 'cbi-value' }, [
				E('label', { 'class': 'cbi-value-title' }, label),
				E('div', { 'class': 'cbi-value-field' }, [ el, hint ? E('div', { 'class': 'cbi-value-description' }, hint) : '' ])
			]);
		}

		var self = this;
		var startBtn = E('button', { 'class': 'btn cbi-button cbi-button-action', click: function() {
			callStart(iface.value, dir.value, +size.value, +files.value, +dur.value * 60, filter.value).then(function(r) { report(r); self.refresh(); });
		} }, _('Start capture'));
		var stopBtn = E('button', { 'class': 'btn cbi-button cbi-button-negative', click: function() {
			callStop().then(function(r) { report(r); self.refresh(); });
		} }, _('Stop'));

		this.statusBox = statusBox;
		this.filesBox = filesBox;
		this.drawStatus(st);
		this.drawFiles(fl);

		poll.add(L.bind(this.refresh, this), 5);

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, _('Packet capture')),
			E('div', { 'class': 'alert-message warning' }, E('p', {},
				_('Record traffic only on networks and devices you own or may test. Recordings can contain passwords and personal data; delete them when done.'))),
			statusBox,
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, _('New capture')),
				row(_('Interface'), iface, _('br-lan shows what your devices send through the router. mon0 shows Wi-Fi frames, see below.')),
				row(_('Store in'), dir, _('A USB stick is mounted below /mnt. /tmp is RAM.')),
				row(_('Size of one file (MB)'), size),
				row(_('Number of files'), files, _('Ring: the oldest file is overwritten.')),
				row(_('Stop after (minutes)'), dur, _('0 = until stopped. A capture also stops when free memory gets low.')),
				row(_('Filter'), filter, _('Optional, tcpdump syntax.')),
				E('div', { 'class': 'cbi-page-actions' }, [ startBtn, ' ', stopBtn ])
			]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, _('Wi-Fi monitor interface')),
				this.monitorForm(ifs, iface)
			]),
			E('div', { 'class': 'cbi-section' }, [ E('h3', {}, _('Recordings')), filesBox ])
		]);
	},

	monitorForm: function(ifs, ifaceSel) {
		var self = this;
		var phy = E('input', { type: 'text', value: 'phy0', 'class': 'cbi-input-text', style: 'width:6em' });
		var ch = E('input', { type: 'number', value: 6, min: 1, max: 196, 'class': 'cbi-input-text', style: 'width:6em' });
		if (!ifs.iw)
			return E('p', {}, _('The package iw is not installed (apk add iw).'));
		return E('div', {}, [
			E('p', {}, _('Creates mon0 on a radio. It shares the radio with an access point, so the channel may not be changeable while the AP runs there. Find the radio with: iw dev')),
			E('label', {}, _('Radio') + ' '), phy, ' ', E('label', {}, _('Channel') + ' '), ch, ' ',
			E('button', { 'class': 'btn cbi-button', click: function() {
				callMonAdd(phy.value, +ch.value).then(function(r) { report(r); location.reload(); });
			} }, _('Create mon0')), ' ',
			E('button', { 'class': 'btn cbi-button', click: function() {
				callMonDel().then(function(r) { report(r); location.reload(); });
			} }, _('Remove mon0'))
		]);
	},

	drawStatus: function(st) {
		var el = this.statusBox;
		while (el.firstChild) el.removeChild(el.firstChild);
		el.appendChild(E('h3', {}, _('Status')));
		if (st.running) {
			el.appendChild(E('p', {}, _('Running on %s, %s, filter: %s').format(st.iface, fmtTime(st.elapsed || 0), st.filter || _('none'))));
			el.appendChild(E('p', {}, _('Files in %s: %s, free memory %s').format(st.dir, fmtSize((st.used_kb || 0) * 1024), fmtSize((st.free_kb || 0) * 1024))));
		} else {
			el.appendChild(E('p', {}, _('No capture running.') + (st.warning ? ' ' + st.warning : '')));
		}
	},

	drawFiles: function(fl) {
		var el = this.filesBox, self = this;
		while (el.firstChild) el.removeChild(el.firstChild);
		var list = fl.files || [];
		if (!list.length) { el.appendChild(E('p', {}, _('No recordings.'))); return; }
		var tbl = E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [ E('th', { 'class': 'th' }, _('File')), E('th', { 'class': 'th' }, _('Size')),
				E('th', { 'class': 'th' }, _('Date')), E('th', { 'class': 'th' }, '') ])
		]);
		list.forEach(function(f) {
			tbl.appendChild(E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, f.dir + '/' + f.name),
				E('td', { 'class': 'td' }, fmtSize(f.size)),
				E('td', { 'class': 'td' }, f.mtime ? new Date(f.mtime * 1000).toLocaleString() : '-'),
				E('td', { 'class': 'td' }, [
					E('button', { 'class': 'btn cbi-button', click: function() { download(f.dir, f.name); } }, _('Download')), ' ',
					E('button', { 'class': 'btn cbi-button cbi-button-remove', click: function() {
						if (confirm(_('Delete %s?').format(f.name)))
							callRemove(f.dir, f.name).then(function(r) { report(r); self.refresh(); });
					} }, _('Delete'))
				])
			]));
		});
		el.appendChild(tbl);
	},

	refresh: function() {
		var self = this;
		return Promise.all([ L.resolveDefault(callStatus(), {}), L.resolveDefault(callFiles(), {}) ]).then(function(d) {
			self.drawStatus(d[0]); self.drawFiles(d[1]);
		});
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
