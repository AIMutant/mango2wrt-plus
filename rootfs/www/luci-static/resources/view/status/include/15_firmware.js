'use strict';
'require baseclass';
'require rpc';

var callStatus = rpc.declare({
	object: 'gl-upgrade',
	method: 'status',
	expect: {}
});

return baseclass.extend({
	title: _('GL-MG1300 Firmware'),

	load: function() {
		return L.resolveDefault(callStatus(), {});
	},

	render: function(data) {
		var localVer = data.local_version || 'unknown';
		var updateAvailable = !!data.update_available;
		var remoteVer = data.remote_version || '';

		var statusNode;
		if (data.disabled || data.online_upgrade === false) {
			statusNode = E('span', { 'style': 'color: #888;' }, _('Online upgrade is switched off'));
		} else if (updateAvailable) {
			statusNode = E('span', { 'class': 'badge badge-success' },
				[ _('Update Available: ') + remoteVer ]
			);
		} else if (remoteVer && remoteVer !== 'unknown') {
			statusNode = E('span', { 'class': 'badge badge-info' }, _('Up to date'));
		} else {
			statusNode = E('span', { 'style': 'color: #888;' }, _('Not checked yet'));
		}

		var table = E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left', 'width': '33%' }, _('Installed Version')),
				E('td', { 'class': 'td left' }, [ localVer ])
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td left' }, _('Online Status')),
				E('td', { 'class': 'td left' }, [
					statusNode,
					' ',
					E('a', {
						'href': L.url('admin/system/gl-upgrade'),
						'class': 'btn cbi-button-action',
						'style': 'margin-left: 12px; font-size: 11px; padding: 2px 8px;'
					}, _('Check / Upgrade'))
				])
			])
		]);

		return table;
	}
});
