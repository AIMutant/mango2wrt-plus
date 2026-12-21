'use strict';
'require baseclass';
'require rpc';
'require view.dashboard.lib.charts as charts';

/* Dashboard card "Finish setup" (#70): only while the password or the Wi-Fi still needs it */

const callState = rpc.declare({ object: 'mg1300-setup', method: 'state', expect: { '': {} } });

return baseclass.extend({
	title: _('Finish setup'),

	widgets: [{ id: 'setup', slot: 'cards', title: _('Finish setup'), order: 1 }],

	available() {
		return L.resolveDefault(callState(), { complete: true }).then(st => { this.state = st; return !st.complete; });
	},

	load() {
		return Promise.all([L.resolveDefault(callState(), this.state || {})]);
	},

	render([st]) {
		const missing = [];
		if (!st.password_set) missing.push(_('admin password'));
		if (!st.wifi_on) missing.push(_('Wi-Fi is off'));
		else if (!st.wifi_key) missing.push(_('Wi-Fi password'));
		return {
			cards: [{
				id: 'setup',
				node: () => {
					const node = charts.kpi({ icon: 'router', title: this.title, value: [_('%d step(s) left').format(missing.length || 1)], sub: missing, stacked: true });
					/* the admin password is under More functions ➔ Router, the Wi-Fi on My Wi-Fi */
					node.appendChild(E('div', { 'style': 'margin-top:.6em;display:flex;flex-wrap:wrap;gap:.4em' }, [
						!st.password_set ? E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': L.url('admin/travel/more') + '#mg1300-x-router' }, [_('Admin password')]) : '',
						(!st.wifi_on || !st.wifi_key) ? E('a', { 'class': 'btn cbi-button' + (st.password_set ? ' cbi-button-action' : ''), 'href': L.url('admin/travel/wifi') }, [_('My Wi-Fi')]) : ''
					]));
					return node;
				}
			}]
		};
	}
});
