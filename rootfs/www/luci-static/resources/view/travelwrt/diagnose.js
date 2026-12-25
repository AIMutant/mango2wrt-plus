'use strict';
'require view';
'require ui';
'require travelwrt.tools as tools';
'require travelwrt.portal as portalpage';
'require travelwrt.links as links';

/* TravelWrt ➔ Diagnose (#170): where does the internet hang? */

const MARK = { ok: ['✔', '#2e7d32'], warn: ['⚠', '#b26a00'], bad: ['✘', '#c62828'], skip: ['–', 'inherit'] };

return view.extend({
	handleSaveApply: null,
	handleSave: null,
	handleReset: null,

	check() {
		const box = document.getElementById('travelwrt-diagnose');
		box.replaceChildren(E('p', { 'class': 'spinning' }, [_('Checking, about ten seconds…')]));
		/* LuCI gives up after 20 s */
		return tools.check(tools.diagnose()).then(d => box.replaceChildren(...(d ? this.result(d) : [])));
	},

	result(d) {
		const mark = s => { const m = MARK[s] || MARK.skip; return E('span', { 'style': 'color:' + m[1] + ';font-weight:bold' }, [m[0]]); };
		const report = E('textarea', { 'readonly': '', 'rows': '14', 'style': 'width:100%;font-family:monospace' }, [d.report]);
		const portal = (d.steps || []).some(s => s.id === 'login' && s.state === 'bad');
		return [
			E('h3', {}, [mark(d.result), ' ', d.summary]),
			portal ? E('p', {}, [portalpage.link()]) : '',
			E('table', { 'class': 'table' }, (d.steps || []).map(s => E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'width:2em' }, [mark(s.state)]),
				E('td', { 'class': 'td' }, [E('strong', {}, [s.title])]),
				E('td', { 'class': 'td' }, [s.text])
			]))),
			E('details', { 'style': 'margin-top:1em' }, [
				E('summary', {}, [_('Report to copy')]),
				E('p', { 'class': 'cbi-value-description' }, [_('The report contains no names, addresses or keys.')]),
				report,
				E('button', { 'class': 'btn cbi-button', 'click': () => {
					/* the clipboard API needs HTTPS, which the router does not have by default */
					report.select();
					document.execCommand('copy');
					tools.info(_('Copied.'));
				} }, [_('Copy')])
			])
		];
	},

	render() {
		return E('div', {}, [
			E('h2', {}, [_('Diagnose')]),
			E('p', { 'class': 'cbi-map-descr' }, [_('Checks the connection to the internet step by step and shows where the problem is. No settings are changed.')]),
			E('p', {}, [E('button', { 'class': 'btn cbi-button cbi-button-action', 'click': ui.createHandlerFn(this, () => this.check()) }, [_('Check now')])]),
			E('div', { 'class': 'cbi-section', 'id': 'travelwrt-diagnose' }),
			links.more(['admin/network/network', 'admin/network/mwan3'])
		]);
	}
});
