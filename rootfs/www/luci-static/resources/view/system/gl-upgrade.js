'use strict';
'require view';
'require rpc';
'require ui';
'require dom';
'require mg1300.links as links';

var callStatus = rpc.declare({
	object: 'gl-upgrade',
	method: 'status',
	expect: {}
});

var callCheck = rpc.declare({
	object: 'gl-upgrade',
	method: 'check',
	expect: {}
});

var callSetEnabled = rpc.declare({
	object: 'gl-upgrade',
	method: 'set_enabled',
	params: [ 'enabled' ],
	expect: {}
});

var callGetChannel = rpc.declare({
	object: 'gl-upgrade',
	method: 'get_channel',
	expect: {}
});

var callSetChannel = rpc.declare({
	object: 'gl-upgrade',
	method: 'set_channel',
	params: [ 'channel' ],
	expect: {}
});

var callUpgrade = rpc.declare({
	object: 'gl-upgrade',
	method: 'upgrade',
	params: [ 'keep_settings' ],
	expect: {}
});

/* the page of a release; from its download address, so a fork links to itself (#128) */
function releaseLinks(st) {
	var m = /^(https:\/\/[A-Za-z0-9.-]+\/[A-Za-z0-9._\/-]+)\/releases\/download\/([A-Za-z0-9._-]+)\//.exec((st && st.download_url) || '');
	if (!m) return [];
	return [
		' ', E('a', { 'href': m[1] + '/releases/tag/' + m[2], 'target': '_blank', 'rel': 'noreferrer' }, [ _('Release notes and files') ]),
		' · ', E('a', { 'href': m[1] + '/releases/download/' + m[2] + '/sha256sums', 'target': '_blank', 'rel': 'noreferrer' }, [ 'sha256sums' ])
	];
}

return view.extend({
	load: function() {
		return Promise.all([ L.resolveDefault(callStatus(), {}), L.resolveDefault(callGetChannel(), {}) ]);
	},

	render: function(data) {
		var viewObj = this;
		var statusData = data[0] || {};
		var channel = (data[1] && data[1].channel) || 'auto';

		var localVer = statusData.local_version || 'unknown';
		var remoteVer = statusData.remote_version || 'unknown';
		var publishedAt = statusData.published_at || '-';
		var updateAvailable = !!statusData.update_available;

		var disabled = !!statusData.disabled || statusData.online_upgrade === false;

		var body = E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, _('Updates')),
			E('p', { 'class': 'cbi-map-descr' },
				_('Check and install firmware releases directly from the GitHub releases of this project.')
			)
		]);

		if (disabled) {
			body.appendChild(E('div', { 'class': 'alert-message warning' }, [
				E('p', {}, _('Online upgrade is switched off on purpose: the router does not contact GitHub by itself. Switch it on to check for new releases and install them from here. Releases are only installed if their signature is valid. You can switch it off again at any time; the choice is kept across upgrades. Without it, update by hand (see README).')),
				E('p', {}, E('button', {
					'class': 'cbi-button cbi-button-action',
					'click': ui.createHandlerFn(this, function() {
						return callSetEnabled(true).then(function() { window.location.reload(); });
					})
				}, _('Switch on online upgrade')))
			]));
		}

		// Status Section
		var section = E('div', { 'class': 'cbi-section' }, [
			E('legend', {}, _('Firmware Status'))
		]);

		var statusBadge;
		if (remoteVer === 'unknown') {
			statusBadge = E('span', { 'class': 'badge badge-neutral' }, _('Not checked yet'));
		} else if (updateAvailable) {
			statusBadge = E('span', { 'class': 'badge badge-success' }, _('Update Available'));
		} else {
			statusBadge = E('span', { 'class': 'badge badge-info' }, _('Up to date'));
		}

		var table = E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left', 'width': '33%' }, _('Device Model')),
				E('td', { 'class': 'td left' }, 'GL.iNet GL-MG1300')
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left' }, _('Installed Version')),
				E('td', { 'class': 'td left', 'id': 'val-local-ver' }, [ localVer ])
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left' }, _('Latest Release')),
				E('td', { 'class': 'td left', 'id': 'val-remote-ver' }, [ remoteVer === 'unknown' ? _('not checked yet') : remoteVer ].concat(releaseLinks(statusData)))
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left' }, _('Published Date')),
				E('td', { 'class': 'td left', 'id': 'val-published' }, [ publishedAt ])
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left' }, _('Status')),
				E('td', { 'class': 'td left', 'id': 'val-status-badge' }, statusBadge)
			])
		]);
		section.appendChild(table);

		// Action Controls
		var actionsSection = E('div', { 'class': 'cbi-section' }, [
			E('legend', {}, _('Actions'))
		]);

		var keepSettingsCb = E('input', {
			'type': 'checkbox',
			'id': 'cb-keep-settings',
			'checked': 'checked'
		});

		var checkBtn = E('button', {
			'class': 'cbi-button cbi-button-action',
			'click': ui.createHandlerFn(this, function() {
				checkBtn.setAttribute('disabled', 'disabled');
				checkBtn.innerText = _('Checking...');

				return callCheck().then(function(res) {
					checkBtn.removeAttribute('disabled');
					checkBtn.innerText = _('Check for Updates');

					if (res.disabled) {
						ui.addNotification(null, E('p', _('Online upgrade is switched off in /etc/gl-upgrade.conf.')), 'info');
						return;
					}

					if (res.error) {
						var errStr = res.error;
						if (errStr.indexOf('Failed') === -1 && errStr.indexOf('failed') === -1 && errStr.indexOf('[ERROR]') === -1) {
							errStr = _('Failed to check for updates: ') + errStr;
						}
						ui.addNotification(null, E('p', [ errStr ]), 'danger');
						return;
					}

					var elLocal = document.getElementById('val-local-ver');
					if (elLocal) elLocal.innerText = res.local_version || 'unknown';

					var elRemote = document.getElementById('val-remote-ver');
					if (elRemote) {
						dom.content(elRemote, [ res.remote_version || 'unknown' ].concat(releaseLinks(res)));
						remoteVer = res.remote_version || 'unknown';
					}

					var elPub = document.getElementById('val-published');
					if (elPub) elPub.innerText = res.published_at || '-';

					var badgeNode = document.getElementById('val-status-badge');
					if (badgeNode) {
						dom.content(badgeNode, res.update_available ?
							E('span', { 'class': 'badge badge-success' }, _('Update Available')) :
							E('span', { 'class': 'badge badge-info' }, _('Up to date'))
						);
					}

					var flashBtn = document.getElementById('btn-flash-now');
					if (flashBtn) {
						if (res.update_available) {
							flashBtn.removeAttribute('disabled');
						} else {
							flashBtn.setAttribute('disabled', 'disabled');
						}
					}

					if (res.update_available) {
						ui.addNotification(null, E('p', [ _('A new firmware release (%s) is available!').format(res.remote_version) ]), 'success');
					} else {
						ui.addNotification(null, E('p', _('Firmware is already up to date.')), 'info');
					}
				}).catch(function(err) {
					checkBtn.removeAttribute('disabled');
					checkBtn.innerText = _('Check for Updates');
					ui.addNotification(null, E('p', [ err.message || err ]), 'danger');
				});
			})
		}, _('Check for Updates'));

		var flashBtn = E('button', {
			'class': 'cbi-button cbi-button-positive important',
			'id': 'btn-flash-now',
			'disabled': updateAvailable ? null : 'disabled',
			'click': ui.createHandlerFn(this, function() {
				var keep = keepSettingsCb.checked;
				var targetVer = remoteVer || 'latest';

				var confirmMsg = keep ?
					_('Flash firmware %s and keep existing configuration? The device will reboot automatically.').format(targetVer) :
					_('WARNING: Clean flash selected! All settings will be erased. Proceed?');

				if (!confirm(confirmMsg)) {
					return;
				}

				ui.showModal(_('Upgrading Firmware...'), [
					E('p', { 'class': 'spinning' },
						_('Downloading release from GitHub, verifying checksums, and flashing. Do NOT power off the router! This will take 2-3 minutes.')
					)
				]);

				return callUpgrade(keep).then(function(res) {
					window.setTimeout(function() {
						ui.showModal(_('Rebooting...'), [
							E('p', { 'class': 'spinning' }, _('System is flashing and rebooting. Waiting for connection to resume...'))
						]);
					}, 15000);

					ui.awaitReconnect(window.location.host, '192.168.8.1');
				}).catch(function(err) {
					ui.hideModal();
					ui.addNotification(null, E('p', [ err.message || err ]), 'danger');
				});
			})
		}, _('Upgrade Firmware'));

		var formGroup = E('div', { 'class': 'cbi-value' }, [
			E('label', { 'class': 'cbi-value-title', 'for': 'cb-keep-settings' }, _('Keep Settings')),
			E('div', { 'class': 'cbi-value-field' }, [
				keepSettingsCb,
				E('span', { 'class': 'cbi-value-description' }, _(' Preserve current configuration files across upgrade.'))
			])
		]);

		var channelSel = E('select', { 'class': 'cbi-input-select', 'id': 'sel-channel', 'change': function(ev) {
			return callSetChannel(ev.target.value).then(function() {
				ui.addNotification(null, E('p', {}, _('Saved. Press "Check for Updates" to look again.')), 'info');
			});
		} }, [
			[ 'stable', _('Final releases only') ],
			[ 'prerelease', _('Also release candidates (pre-releases)') ],
			[ 'auto', _('Automatic: candidates only while a candidate is installed') ]
		].map(function(o) { return E('option', { 'value': o[0], 'selected': o[0] === channel ? 'selected' : null }, o[1]); }));

		var channelGroup = E('div', { 'class': 'cbi-value' }, [
			E('label', { 'class': 'cbi-value-title', 'for': 'sel-channel' }, _('Accepted releases')),
			E('div', { 'class': 'cbi-value-field' }, [
				channelSel,
				E('div', { 'class': 'cbi-value-description' }, _('Release candidates are test versions and may contain errors. The choice is kept across upgrades.'))
			])
		]);

		var btnGroup = E('div', { 'class': 'cbi-page-actions' }, [
			checkBtn,
			' ',
			flashBtn,
			' ',
			disabled ? '' : E('button', {
				'class': 'cbi-button cbi-button-neutral',
				'click': ui.createHandlerFn(this, function() {
					if (!confirm(_('Switch off the online upgrade? The router will not contact GitHub any more until you switch it on again.')))
						return;
					return callSetEnabled(false).then(function() { window.location.reload(); });
				})
			}, _('Switch off online upgrade'))
		]);

		actionsSection.appendChild(formGroup);
		actionsSection.appendChild(channelGroup);
		actionsSection.appendChild(btnGroup);

		body.appendChild(section);
		body.appendChild(actionsSection);

		body.appendChild(E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [ _('Backup, or flash a file by hand') ]),
			E('p', {}, [ _('Save a backup of the settings before an update. The same page flashes a firmware file you downloaded: compare its SHA256 with sha256sums of the release first, and keep the settings for an update; leave them behind only for a fresh start.') ]),
			E('a', { 'class': 'btn cbi-button', 'href': L.url('admin/system/flash') }, [ _('Backup / Flash Firmware') ])
		]));
		body.appendChild(links.more([ 'admin/system/package-manager' ]));

		return body;
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
