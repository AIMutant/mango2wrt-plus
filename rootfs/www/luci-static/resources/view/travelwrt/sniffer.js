'use strict';
'require view';
'require rpc';
'require ui';
'require poll';

var callScan = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'scan', expect: {} });
var callStatus = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'status', expect: {} });
var callIfaces = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'ifaces', expect: {} });
var callFiles = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'files', expect: {} });
var callStart = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'start',
	params: [ 'iface', 'dir', 'size', 'files', 'duration', 'filter' ], expect: {} });
var callStop = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'stop', expect: {} });
var callRemove = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'remove',
	params: [ 'dir', 'name' ], expect: {} });
var callMonAdd = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'monitor_add',
	params: [ 'phy', 'channel' ], expect: {} });
var callMonDel = rpc.declare({ nobatch: true, object: 'travelwrt-sniffer', method: 'monitor_del', expect: {} });

function fmtSize(n) {
	if (n > 1048576) return (n / 1048576).toFixed(1) + ' MB';
	if (n > 1024) return (n / 1024).toFixed(0) + ' kB';
	return n + ' B';
}

function fmtTime(s) {
	var m = Math.floor(s / 60);
	return m + ' min ' + (s % 60) + ' s';
}

var SVGNS = 'http://www.w3.org/2000/svg';
function svg(tag, attrs, kids) {
	var el = document.createElementNS(SVGNS, tag);
	Object.keys(attrs || {}).forEach(function(k) { el.setAttribute(k, attrs[k]); });
	(kids || []).forEach(function(k) { el.appendChild(typeof k === 'string' ? document.createTextNode(k) : k); });
	return el;
}

/* signal in dBm to a strength class and a bar width in percent */
function strength(dbm) {
	if (dbm >= -55) return 'good';
	if (dbm >= -70) return 'fair';
	return 'weak';
}
function barWidth(dbm) {
	return Math.max(4, Math.min(100, Math.round((dbm + 95) / 60 * 100)));
}
var STRENGTH_COLOR = { good: 'var(--cr-nominal, #18794e)', fair: 'var(--cr-warn, #b07a00)', weak: 'var(--cr-alert, #c4161c)' };

/* band 2.4: channels 1 to 13; band 5: the channels in use in Europe */
var CHANNELS_24 = [ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13 ];
var CHANNELS_5 = [ 36, 40, 44, 48, 52, 56, 60, 64, 100, 104, 108, 112, 116, 120, 124, 128, 132, 136, 140 ];

/* one bar per channel: height = number of networks, colour = strongest signal on it */
function channelChart(nets, band, channels) {
	var W = 520, H = 110, pad = 18, bw = (W - 2 * pad) / channels.length;
	var count = {}, best = {}, own = {}, max = 1;
	nets.forEach(function(n) {
		if (n.band !== band) return;
		count[n.channel] = (count[n.channel] || 0) + 1;
		if (best[n.channel] === undefined || n.signal > best[n.channel]) best[n.channel] = n.signal;
		if (n.own) own[n.channel] = true;
		if (count[n.channel] > max) max = count[n.channel];
	});
	var kids = [ svg('line', { x1: pad, y1: H - 22, x2: W - pad, y2: H - 22, stroke: 'currentColor', 'stroke-opacity': '.4' }) ];
	channels.forEach(function(ch, i) {
		var x = pad + i * bw, c = count[ch] || 0, h = c ? Math.max(6, (H - 40) * c / max) : 0;
		if (c)
			kids.push(svg('rect', { x: x + 2, y: H - 22 - h, width: bw - 4, height: h, fill: STRENGTH_COLOR[strength(best[ch])] }, [
				svg('title', {}, [ _('Channel %d: %d network(s), strongest %d dBm').format(ch, c, best[ch]) ]) ]));
		if (c)
			kids.push(svg('text', { x: x + bw / 2, y: H - 25 - h, 'text-anchor': 'middle', 'font-size': '10', fill: 'currentColor' }, [ String(c) ]));
		kids.push(svg('text', { x: x + bw / 2, y: H - 8, 'text-anchor': 'middle', 'font-size': '9',
			fill: 'currentColor', 'font-weight': own[ch] ? '700' : '400' }, [ String(ch) + (own[ch] ? '*' : '') ]));
	});
	return svg('svg', { viewBox: '0 0 ' + W + ' ' + H, width: '100%', style: 'max-width:' + W + 'px', role: 'img',
		'aria-label': _('Networks per channel, %s GHz').format(band) }, kids);
}

function report(res) {
	if (res && res.error)
		ui.addNotification(null, E('p', {}, [ res.error ]), 'danger');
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
			(ifs.ifaces || []).map(function(n) { return E('option', { value: n, selected: n === 'br-lan' ? '' : null }, [ n ]); }));
		var dir = E('select', { 'class': 'cbi-input-select' },
			(st.dirs || [ '/tmp/sniffer' ]).map(function(d) { return E('option', { value: d },
				[ d === '/tmp/sniffer' ? d + ' (RAM, at most 40 MB)' : d ]); }));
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

		/* only what can be done now (#230): Stop while a capture runs, Start while none does */
		this.startBtn = startBtn;
		this.stopBtn = stopBtn;
		this.statusBox = statusBox;
		this.filterInput = filter;
		this.ifaceSelect = iface;
		this.filesBox = filesBox;
		this.drawStatus(st);
		this.drawFiles(fl);

		poll.add(L.bind(this.refresh, this), 5);
		poll.add(function() { if (self.autoScan && self.autoScan.checked) return self.doScan(); }, 15);

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, _('Packet capture')),
			E('div', { 'class': 'alert-message warning' }, E('p', {},
				_('Only record traffic on networks and devices that you own or are allowed to test. Recordings can contain passwords and personal data. Delete them when you no longer need them.'))),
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
			this.scanSection(),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, _('Wi-Fi monitor interface')),
				this.monitorForm(ifs)
			]),
			E('div', { 'class': 'cbi-section' }, [ E('h3', {}, _('Recordings')), filesBox ])
		]);
	},

	/* Wi-Fi networks around the router: table, channel charts, choice of targets */
	scanSection: function() {
		var self = this;
		this.selected = {};
		this.scanBody = E('div', {}, E('p', {}, _('Press "Scan now" to list the Wi-Fi networks around the router.')));
		this.autoScan = E('input', { type: 'checkbox' });
		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, _('Wi-Fi networks around you')),
			E('p', { 'class': 'cbi-section-descr' }, _('The router scans on both radios while its own Wi-Fi keeps running. Select networks that you own or are allowed to test, then press "Use for capture".') + ' '),
			E('p', {}, [ _('To connect the router to one of them: '), E('a', { 'href': L.url('admin/travel/uplink') }, [ _('Wi-Fi uplink') ]) ]),
			E('div', {}, [
				E('button', { 'class': 'btn cbi-button cbi-button-action', click: function(ev) { ev.preventDefault(); return self.doScan(); } }, _('Scan now')), ' ',
				E('label', {}, [ this.autoScan, ' ', _('Refresh every 15 seconds') ])
			]),
			this.scanBody
		]);
	},

	doScan: function() {
		var self = this;
		/* a scan longer than LuCI's 20 s has finished meanwhile: ask once more (#144) */
		return callScan().catch(function() { return callScan(); }).then(function(r) {
			if (r && r.error) { report(r); return; }
			self.drawScan(r || {});
		}).catch(function(e) { report({ error: String(e && e.message || e) }); });
	},

	drawScan: function(r) {
		var self = this, body = this.scanBody, nets = r.networks || [];
		while (body.firstChild) body.removeChild(body.firstChild);
		if (!nets.length) { body.appendChild(E('p', {}, _('No networks found.'))); return; }

		var summary = E('p', { 'class': 'cbi-value-description' });
		var useBtn = E('button', { 'class': 'btn cbi-button', disabled: true, click: function(ev) {
			ev.preventDefault(); self.useSelection(); } }, _('Use for capture'));
		function update() {
			var sel = Object.keys(self.selected).map(function(k) { return self.selected[k]; });
			var chans = {};
			sel.forEach(function(n) { chans[n.band + '/' + n.channel] = true; });
			summary.textContent = sel.length ? (_('%d selected').format(sel.length) +
				(Object.keys(chans).length > 1 ? ' ' + _('The selected networks use different channels. A radio can only listen on one channel at a time, so the channel of the first network is used.') : '')) : _('Nothing selected.');
			useBtn.disabled = !sel.length;
		}

		var rows = nets.map(function(n) {
			var cb = E('input', { type: 'checkbox', disabled: n.own ? true : null, 'aria-label': n.bssid, change: function() {
				if (cb.checked) self.selected[n.bssid] = n; else delete self.selected[n.bssid];
				update();
			} });
			if (self.selected[n.bssid]) { cb.checked = true; self.selected[n.bssid] = n; }
			var risky = (n.security === 'Open' || n.security === 'WEP');
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td' }, cb),
				E('td', { 'class': 'td' }, [
					n.hidden ? E('em', {}, _('(hidden)')) : n.ssid,
					n.own ? [ ' ', E('span', { 'class': 'label' }, _('this router')) ] : ''
				]),
				E('td', { 'class': 'td', title: n.signal + ' dBm' }, [
					E('div', { style: 'display:inline-block;width:80px;height:8px;background:rgba(128,128,128,.25);vertical-align:middle' },
						E('div', { style: 'height:8px;width:' + barWidth(n.signal) + '%;background:' + STRENGTH_COLOR[strength(n.signal)] })),
					' ' + n.signal + ' dBm'
				]),
				E('td', { 'class': 'td' }, [ n.channel + ' (' + n.band + ' GHz, ' + n.width + ' MHz)' ]),
				E('td', { 'class': 'td' }, [ E('span', { 'class': 'label' + (risky ? ' warning' : '') }, [ n.security ]), n.wps ? ' WPS' : '' ]),
				E('td', { 'class': 'td' }, E('code', {}, [ n.bssid ]))
			]);
		});

		body.appendChild(E('div', { 'class': 'table-wrapper', style: 'overflow-x:auto' }, E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [ '', _('Network'), _('Signal'), _('Channel'), _('Security'), _('BSSID') ].map(function(t) {
				return E('th', { 'class': 'th' }, t); }))
		].concat(rows))));
		body.appendChild(E('div', { style: 'margin:.8em 0' }, [ summary, useBtn ]));
		body.appendChild(E('h4', {}, _('Networks per channel, 2.4 GHz')));
		body.appendChild(channelChart(nets, '2.4', CHANNELS_24));
		body.appendChild(E('h4', {}, _('Networks per channel, 5 GHz')));
		body.appendChild(channelChart(nets, '5', CHANNELS_5));
		body.appendChild(E('p', { 'class': 'cbi-value-description' }, [ _('Height = number of networks, colour = strongest signal on the channel, * = channel of this router. Scanned %s.').format(new Date((r.time || 0) * 1000).toLocaleTimeString()) ]));
		update();
	},

	/* fill the monitor form and the filter from the ticked networks */
	useSelection: function() {
		var sel = Object.keys(this.selected).map(function(k) { return this.selected[k]; }, this);
		if (!sel.length) return;
		var first = sel[0];
		/* the radio that heard the network; older backends without "phy": guess from the band */
		/* only a radio the choice offers; otherwise the choice stays as it is */
		var want = first.phy || ((first.band === '5') ? 'phy1' : 'phy0');
		if (this.monPhy && Array.prototype.some.call(this.monPhy.options, function(o) { return o.value === want; })) this.monPhy.value = want;
		if (this.monChannel) this.monChannel.value = first.channel;
		var parts = sel.map(function(n) { return 'wlan addr1 %s or wlan addr2 %s or wlan addr3 %s'.format(n.bssid, n.bssid, n.bssid); });
		this.filterInput.value = parts.length > 1 ? parts.map(function(p) { return '(' + p + ')'; }).join(' or ') : parts[0];
		for (var i = 0; i < this.ifaceSelect.options.length; i++)
			if (this.ifaceSelect.options[i].value === 'mon0') this.ifaceSelect.selectedIndex = i;
		ui.addNotification(null, E('p', {}, [ _('Filter and radio filled in. Create mon0 on channel %d below if it does not exist, pick mon0 as interface and start the capture.').format(first.channel) ]), 'info');
	},

	monitorForm: function(ifs) {
		/* a choice of the radios, not free text (#230) */
		var phy = E('select', { 'class': 'cbi-input-select' }, (ifs.phys && ifs.phys.length ? ifs.phys : ['phy0', 'phy1']).map(function(p) { return E('option', { value: p }, p); }));
		var ch = E('input', { type: 'number', value: 6, min: 1, max: 196, 'class': 'cbi-input-text', style: 'width:6em' });
		this.monPhy = phy;
		this.monChannel = ch;
		if (!ifs.iw)
			return E('p', {}, _('The package iw is not installed (apk add iw).'));
		return E('div', {}, [
			E('p', {}, _('Creates the monitoring interface mon0 on a radio. If an access point is running on the same radio, the channel may be fixed. To list the radios, run: iw dev')),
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
		/* only on a real answer: a failed poll ({}) must not lock Stop while a capture runs */
		if (typeof st.running === 'boolean') {
			if (this.stopBtn) this.stopBtn.disabled = !st.running;
			if (this.startBtn) this.startBtn.disabled = st.running;
		}
		if (st.running) {
			el.appendChild(E('p', {}, [ _('Running on %s, %s, filter: %s').format(st.iface, fmtTime(st.elapsed || 0), st.filter || _('none')) ]));
			el.appendChild(E('p', {}, [ _('Files in %s: %s, free memory %s').format(st.dir, fmtSize((st.used_kb || 0) * 1024), fmtSize((st.free_kb || 0) * 1024)) ]));
		} else {
			el.appendChild(E('p', {}, [ _('No capture running.') + (st.warning ? ' ' + st.warning : '') ]));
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
				/* names from a USB drive: text, never HTML (#137) */
				E('td', { 'class': 'td' }, [ f.dir + '/' + f.name ]),
				E('td', { 'class': 'td' }, [ fmtSize(f.size) ]),
				E('td', { 'class': 'td' }, [ f.mtime ? new Date(f.mtime * 1000).toLocaleString() : '-' ]),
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
