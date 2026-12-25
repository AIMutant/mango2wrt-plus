'use strict';
'require baseclass';
'require ui';

/*
 * Menu of the easy view (#72, #183): the dropdown TravelWrt with the pages that matter on the road
 * (Start first), the dashboard, and the switch to the advanced view with the full LuCI menu.
 * This only changes what the menu shows; every page stays reachable by its address.
 * The advanced view (menu-travelwrt-advanced) takes the same groups for its dropdown TravelWrt.
 */

/* in groups (#232): a group head is a string, the pages below it are [path, title] */
const TRAVEL = [
	['admin/travel/home', _('Start')],
	_('Internet'),
	['admin/travel/uplink', _('Wi-Fi uplink')],
	['admin/travel/diagnose', _('Diagnose')],
	['admin/travel/tunnels', _('Tunnels')],
	_('My network'),
	['admin/travel/network', _('Network map')],
	['admin/travel/wifi', _('My Wi-Fi')],
	['admin/travel/guest-wifi', _('Guest Wi-Fi')],
	['admin/travel/devices', _('Devices')],
	['admin/travel/storage', _('USB storage')],
	_('System'),
	['admin/travel/more', _('More functions')],
	['admin/system/gl-upgrade', _('Updates')],
	['admin/travel/capture', _('Capture')]
];
const DASHBOARD = 'admin/dashboard';

return baseclass.extend({
	__init__() {
		/* loaded by the advanced menu for its groups only */
		if (document.documentElement.getAttribute('data-travelwrt-mode') === 'advanced') return;
		ui.menu.load().then(tree => this.render(tree));
	},

	/* a page this user may open: LuCI marks the others (missing rights) satisfied: false */
	lookup(tree, path) {
		let n = tree;
		path.split('/').forEach(p => { n = (n && n.children) ? n.children[p] : null; if (n && n.satisfied === false) n = null; });
		return n;
	},

	/* the page shown, or one below it: whole path segments (admin/travel/vpn is not vpn-switch) */
	isHere(path) {
		const here = L.env.dispatchpath.join('/');
		return here === path || here.indexOf(path + '/') === 0;
	},

	/* the pages this router has (Capture comes with its own package), a head only above some */
	travel(tree) {
		return TRAVEL.filter(e => typeof e === 'string' || this.lookup(tree, e[0]))
			.filter((e, i, l) => typeof e !== 'string' || (l[i + 1] && typeof l[i + 1] !== 'string'));
	},
	/* the page Tunnels also answers for the addresses of the pages before it */
	here(path) { return this.isHere(path) || (path === 'admin/travel/tunnels' && ['vpn', 'vpn-switch', 'tor', 'tunnel'].some(p => this.isHere('admin/travel/' + p))); },
	/* the entries of the dropdown: group heads and pages */
	entries(items) {
		return items.map(e => typeof e === 'string'
			? E('li', { 'class': 'travelwrt-menu-head', 'role': 'presentation' }, [e])
			: E('li', { 'class': this.here(e[0]) ? 'active' : '' }, [E('a', { 'href': L.url(e[0]) }, [e[1]])]));
	},

	render(tree) {
		const ul = document.querySelector('#topmenu');
		if (!ul) return;
		const items = this.travel(tree);
		const pages = items.filter(e => typeof e !== 'string');
		if (pages.length) {
			const sub = E('ul', { 'class': 'dropdown-menu' }, this.entries(items));
			const here = pages.some(([path]) => this.here(path));
			ul.appendChild(E('li', { 'class': 'dropdown' + (here ? ' active' : '') }, [
				E('a', { 'class': 'menu', 'href': '#', 'click': ev => ev.preventDefault() }, ['TravelWrt']), sub]));
		}
		if (this.lookup(tree, DASHBOARD))
			ul.appendChild(E('li', { 'class': this.isHere(DASHBOARD) ? 'active' : '' }, [E('a', { 'href': L.url(DASHBOARD) }, [_('Dashboard')])]));
		ul.appendChild(E('li', {}, [E('a', { 'href': '#', 'title': _('Show the full menu'), 'click': ev => {
			ev.preventDefault();
			try { window.localStorage.setItem('travelwrt-mode', 'advanced'); } catch (e) {}
			/* the dashboard comes with travelwrt-mango2; without it LuCI's status page */
			location.href = L.url(this.lookup(tree, DASHBOARD) ? DASHBOARD : 'admin/status/overview');
		} }, [_('Advanced view')])]));
		if (this.lookup(tree, 'admin/logout'))
			ul.appendChild(E('li', {}, [E('a', { 'href': L.url('admin/logout') }, [_('Log out')])]));
		ul.style.display = '';
		/* on a phone the top bar is one button that opens the menu (#233, #232) */
		if (!document.getElementById('travelwrt-menu-btn')) {
			const btn = E('button', { 'id': 'travelwrt-menu-btn', 'class': 'btn', 'aria-expanded': 'false', 'aria-controls': 'topmenu', 'click': () => {
				const open = document.body.classList.toggle('travelwrt-menu-open');
				btn.setAttribute('aria-expanded', open ? 'true' : 'false');
			} }, [_('Menu')]);
			ul.parentNode.insertBefore(btn, ul);
			document.body.classList.add('travelwrt-menu-btn');
		}
	}
});
