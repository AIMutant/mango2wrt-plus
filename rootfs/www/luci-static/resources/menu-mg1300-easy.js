'use strict';
'require baseclass';
'require ui';

/*
 * Menu of the easy view (#72, #183): the dropdown Travel with the pages that matter on the road
 * (Start first), the dashboard, and the switch to the advanced view with the full LuCI menu.
 * This only changes what the menu shows; every page stays reachable by its address.
 */

/* in groups (#232): a group head is a string, the pages below it are [path, title] */
const TRAVEL = [
	['admin/travel/home', _('Start')],
	_('Internet'),
	['admin/travel/uplink', _('Wi-Fi uplink')],
	['admin/travel/diagnose', _('Diagnose')],
	_('My network'),
	['admin/travel/network', _('Network map')],
	['admin/travel/wifi', _('My Wi-Fi')],
	['admin/travel/guest-wifi', _('Guest Wi-Fi')],
	['admin/travel/devices', _('Devices')],
	_('VPN'),
	['admin/travel/vpn', _('VPN')],
	_('System'),
	['admin/travel/more', _('More functions')],
	['admin/system/gl-upgrade', _('Updates')],
	['admin/travel/capture', _('Capture')]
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
		/* the pages this router has (Capture comes with its own package), a head only above some */
		const items = TRAVEL.filter(e => typeof e === 'string' || this.lookup(tree, e[0]))
			.filter((e, i, l) => typeof e !== 'string' || (l[i + 1] && typeof l[i + 1] !== 'string'));
		const pages = items.filter(e => typeof e !== 'string');
		if (pages.length) {
			const sub = E('ul', { 'class': 'dropdown-menu' }, items.map(e => typeof e === 'string'
				? E('li', { 'class': 'mg1300-menu-head', 'role': 'presentation' }, [e])
				/* the VPN page also answers for the old VPN switch page */
				: E('li', { 'class': (this.isHere(e[0]) || (e[0] === 'admin/travel/vpn' && this.isHere('admin/travel/vpn-switch'))) ? 'active' : '' }, [E('a', { 'href': L.url(e[0]) }, [e[1]])])));
			const here = pages.some(([path]) => this.isHere(path) || (path === 'admin/travel/vpn' && this.isHere('admin/travel/vpn-switch')));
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
		/* on a phone the top bar is one button that opens the menu (#233, #232) */
		if (!document.getElementById('mg1300-menu-btn')) {
			const btn = E('button', { 'id': 'mg1300-menu-btn', 'class': 'btn', 'aria-expanded': 'false', 'aria-controls': 'topmenu', 'click': () => {
				const open = document.body.classList.toggle('mg1300-menu-open');
				btn.setAttribute('aria-expanded', open ? 'true' : 'false');
			} }, [_('Menu')]);
			ul.parentNode.insertBefore(btn, ul);
			document.body.classList.add('mg1300-menu-btn');
		}
	}
});
