'use strict';
'require baseclass';
'require ui';

/*
 * Menu of the easy view (#72): only the pages that matter on the road. The full LuCI menu is
 * one click away ("Advanced" in the top bar). This only changes what the menu shows; every
 * page stays reachable by its address.
 */

const EASY = [
	['admin/home', _('Start')],
	['admin/network/mg1300-uplink', _('Wi-Fi uplink')],
	['admin/network/mg1300-devices', _('Devices')],
	['admin/network/mg1300-guest', _('Guest Wi-Fi')],
	['admin/system/mg1300-vpn', _('VPN setup')],
	['admin/system/mg1300-switch', _('VPN switch')],
	['admin/system/mg1300-setup', _('Setup')],
	['admin/system/mg1300-extras', _('More functions')],
	['admin/status/mg1300-diagnose', _('Diagnose')],
	['admin/system/gl-upgrade', _('Updates')]
];

return baseclass.extend({
	__init__() {
		ui.menu.load().then(tree => this.render(tree));
	},

	lookup(tree, path) {
		let n = tree;
		path.split('/').forEach(p => { n = (n && n.children) ? n.children[p] : null; });
		return n;
	},

	render(tree) {
		const ul = document.querySelector('#topmenu');
		if (!ul) return;
		const here = L.env.dispatchpath.join('/');
		EASY.forEach(([path, title]) => {
			if (!this.lookup(tree, path)) return;
			ul.appendChild(E('li', { 'class': here.indexOf(path) === 0 ? 'active' : '' }, [E('a', { 'href': L.url(path) }, [title])]));
		});
		if (this.lookup(tree, 'admin/logout'))
			ul.appendChild(E('li', {}, [E('a', { 'href': L.url('admin/logout') }, [_('Log out')])]));
		ul.style.display = '';
	}
});
