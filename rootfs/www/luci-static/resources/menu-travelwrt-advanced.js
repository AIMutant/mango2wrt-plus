'use strict';
'require baseclass';
'require ui';
'require menu-bootstrap';
'require menu-travelwrt-easy as easy';

/*
 * Menu of the advanced view: LuCI's full menu (menu-bootstrap), with the dropdown TravelWrt in the
 * same groups as in the easy view; pages of other packages under TravelWrt follow at the end. Its
 * last entry puts TravelWrt at the end of the menu or back to the front; the choice is kept in this
 * browser (localStorage "travelwrt-travel-last"), like the view itself.
 */

const LAST = 'travelwrt-travel-last';
const last = () => { try { return window.localStorage.getItem(LAST) === '1'; } catch (e) { return false; } };

return baseclass.extend({
	__init__() {
		ui.menu.load().then(tree => this.wait(tree));
	},

	/* the dropdown TravelWrt of menu-bootstrap: the one with links into admin/travel */
	dropdown() {
		const top = document.querySelector('#topmenu'), base = L.url('admin/travel') + '/';
		const a = top && [...top.querySelectorAll('li.dropdown > ul.dropdown-menu a')].find(x => (x.getAttribute('href') || '').indexOf(base) === 0);
		return a ? a.closest('#topmenu > li.dropdown') : null;
	},

	/* menu-bootstrap draws when the same tree arrives, its own way: wait until the dropdown is
	   there, at most 10 s, instead of counting on the order of the two */
	wait(tree) {
		if (this.dropdown()) return this.render(tree);
		const top = document.querySelector('#topmenu');
		if (!top) return;
		const obs = new MutationObserver(() => { if (this.dropdown()) { obs.disconnect(); this.render(tree); } });
		obs.observe(top, { childList: true, subtree: true });
		window.setTimeout(() => obs.disconnect(), 10000);
	},

	render(tree) {
		const top = document.querySelector('#topmenu');
		const li = this.dropdown();
		const sub = li && li.querySelector('ul.dropdown-menu');
		if (!sub || li.getAttribute('data-travelwrt')) return;
		li.setAttribute('data-travelwrt', '1');
		const items = easy.travel(tree);
		const known = items.filter(e => typeof e !== 'string').map(e => e[0]);
		const node = easy.lookup(tree, 'admin/travel');
		/* pages of other packages in TravelWrt: kept, after the groups; not the aliases (Updates is
		   one, already in the groups), which getChildren shows with the action of their target */
		const others = (node ? ui.menu.getChildren(node) : [])
			.filter(c => known.indexOf('admin/travel/' + c.name) < 0 && ((node.children[c.name] || {}).action || {}).type !== 'alias')
			.map(c => ['admin/travel/' + c.name, _(c.title)]);
		const move = E('a', { 'href': '#', 'click': ev => {
			ev.preventDefault();
			try { window.localStorage.setItem(LAST, last() ? '0' : '1'); } catch (e) {}
			this.place(top, li);
			move.textContent = last() ? _('Move TravelWrt to the front') : _('Move TravelWrt to the end');
		} }, [last() ? _('Move TravelWrt to the front') : _('Move TravelWrt to the end')]);
		sub.replaceChildren(...easy.entries(items.concat(others.length ? [_('More')].concat(others) : [])),
			E('li', { 'class': 'travelwrt-menu-head', 'role': 'presentation' }, [_('Menu')]), E('li', {}, [move]));
		if (known.concat(others.map(e => e[0])).some(p => easy.here(p))) li.classList.add('active');
		this.place(top, li);
	},

	/* TravelWrt first (the default) or last, before Log out */
	place(top, li) {
		const out = top.querySelector('a[href="' + L.url('admin/logout') + '"]');
		const end = out ? out.closest('li') : null;
		if (last()) top.insertBefore(li, end && end.parentNode === top ? end : null);
		else top.insertBefore(li, top.firstElementChild);
	}
});
