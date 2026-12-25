'use strict';
'require baseclass';
'require ui';

/*
 * "More settings" (#129): every easy page links to the pages of the full LuCI menu that have
 * what it does not set itself. The link text is the menu path, so it also teaches where the page
 * is. Pages that are not installed (a missing app) are left out.
 */

const PAGES = {
	'admin/network/network': [_('Network'), _('Interfaces')],
	'admin/network/wireless': [_('Network'), _('Wireless')],
	'admin/network/dhcp': [_('Network'), _('DHCP and DNS')],
	'admin/network/firewall': [_('Network'), _('Firewall')],
	'admin/network/mwan3': [_('Network'), _('MultiWAN Manager')],
	'admin/services/travelmate': [_('Services'), 'Travelmate'],
	'admin/system/system': [_('System'), _('System')],
	'admin/system/admin': [_('System'), _('Administration')],
	'admin/system/flash': [_('System'), _('Backup / Flash Firmware')],
	'admin/system/package-manager': [_('System'), _('Software')],
	'admin/system/leds': [_('System'), _('LED Configuration')],
	'admin/system/startup': [_('System'), _('Startup')]
};

function exists(tree, path) {
	let n = tree;
	path.split('/').forEach(p => { n = (n && n.children) ? n.children[p] : null; });
	return !!n;
}

return baseclass.extend({
	/* a line of links, filled once the menu is known */
	more(paths) {
		const box = E('p', { 'class': 'travelwrt-more', 'style': 'margin-top:1.2em;font-size:.95em' });
		ui.menu.load().then(tree => {
			const links = paths.filter(p => PAGES[p] && exists(tree, p)).map(p => E('a', { 'href': L.url(p) }, [PAGES[p].join(' ➔ ')]));
			if (!links.length) return;
			box.appendChild(document.createTextNode(_('More settings: ')));
			links.forEach((a, i) => { if (i) box.appendChild(document.createTextNode(' · ')); box.appendChild(a); });
		}).catch(() => {});
		return box;
	}
});
