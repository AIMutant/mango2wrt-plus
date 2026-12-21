'use strict';
'require baseclass';

/*
 * Switches for on and off (#228): a normal checkbox with role="switch", so screen readers say
 * "switch, on" and Tab and Space work as before. The Control Room theme draws it as a switch;
 * other themes keep the checkbox. It acts at once: fn(on) returns the answer (or a promise of
 * it); a falsy answer (failed, or "the settings opened first") sets the switch back. While the
 * router has not answered the switch is disabled.
 */

function input(on, label, fn) {
	const el = E('input', { 'type': 'checkbox', 'role': 'switch', 'class': 'mg1300-switch', 'aria-label': label, 'title': label, 'checked': on ? '' : null });
	el.addEventListener('change', () => {
		const want = el.checked;
		el.disabled = true;
		Promise.resolve().then(() => fn(want))
			.then(res => { if (!res) el.checked = !want; }, () => { el.checked = !want; })
			.then(() => { el.disabled = false; });
	});
	return el;
}

/* the switch with its words beside it, the whole line clickable */
function row(on, label, fn, help) {
	return E('div', { 'class': 'mg1300-switch-row' }, [
		E('label', {}, [input(on, label, fn), ' ', E('span', {}, [label])]),
		help ? E('div', { 'class': 'cbi-value-description' }, [help]) : ''
	]);
}

return baseclass.extend({
	input: input,
	row: row
});
