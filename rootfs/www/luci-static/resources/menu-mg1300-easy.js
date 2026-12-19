'use strict';
'require baseclass';
'require ui';

/*
 * Menu of the easy view (#72, #183): the dropdown Travel with the pages that matter on the road
 * (Start first), the dashboard, and the switch to the advanced view with the full LuCI menu.
 * This only changes what the menu shows; every page stays reachable by its address.
 */

const TRAVEL = [
	['admin/travel/home', _('Start')],
	['admin/travel/uplink', _('Wi-Fi uplink')],
	['admin/travel/devices', _('Devices')],
	['admin/travel/guest-wifi', _('Guest Wi-Fi')],
	['admin/travel/vpn', _('VPN setup')],
	['admin/travel/vpn-switch', _('VPN switch')],
	['admin/travel/setup', _('Setup')],
	['admin/travel/more', _('More functions')],
	['admin/travel/diagnose', _('Diagnose')],
	['admin/system/gl-upgrade', _('Updates')]
];
const DASHBOARD = 'admin/dashboard';

return baseclass.extend({
	__init__() {
		ui.menu.load().then(tree => this.render(tree));
	},

	lookup(tree, path) {
		let n = tree;
		path.split('/').forEach(p => { n = (n && n.children) ? n.children[p] : null; });
		return n;
	},

	/* the page shown, or one below it: whole path segments (admin/travel/vpn is not vpn-switch) */
	isHere(path) {
		const here = L.env.dispatchpath.join('/');
		return here === path || here.indexOf(path + '/') === 0;
	},

	render(tree) {
		const ul = document.querySelector('#topmenu');
		if (!ul) return;
		const items = TRAVEL.filter(([path]) => this.lookup(tree, path));
		if (items.length) {
			const sub = E('ul', { 'class': 'dropdown-menu' }, items.map(([path, title]) =>
				E('li', { 'class': this.isHere(path) ? 'active' : '' }, [E('a', { 'href': L.url(path) }, [title])])));
			const here = items.some(([path]) => this.isHere(path));
			ul.appendChild(E('li', { 'class': 'dropdown' + (here ? ' active' : '') }, [
				E('a', { 'class': 'menu', 'href': '#', 'click': ev => ev.preventDefault() }, [_('Travel')]), sub]));
		}
		if (this.lookup(tree, DASHBOARD))
			ul.appendChild(E('li', { 'class': this.isHere(DASHBOARD) ? 'active' : '' }, [E('a', { 'href': L.url(DASHBOARD) }, [_('Dashboard')])]));
		ul.appendChild(E('li', {}, [E('a', { 'href': '#', 'title': _('Show the full menu'), 'click': ev => {
			ev.preventDefault();
			try { window.localStorage.setItem('mg1300-mode', 'advanced'); } catch (e) {}
			/* the dashboard comes with mango2-plus; without it LuCI's status page */
			location.href = L.url(this.lookup(tree, DASHBOARD) ? DASHBOARD : 'admin/status/overview');
		} }, [_('Advanced view')])]));
		if (this.lookup(tree, 'admin/logout'))
			ul.appendChild(E('li', {}, [E('a', { 'href': L.url('admin/logout') }, [_('Log out')])]));
		ul.style.display = '';
	}
});
