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
	const el = E('input', { 'type': 'checkbox', 'role': 'switch', 'class': 'travelwrt-switch', 'aria-label': label, 'title': label, 'checked': on ? '' : null });
	el.addEventListener('change', () => {
		const want = el.checked;
		el.disabled = true;
		Promise.resolve().then(() => fn(want))
			.then(res => { if (!res) el.checked = !want; }, () => { el.checked = !want; })
			.then(() => { el.disabled = false; });
	});
	return el;
}

/* a switch that is a field of a form (#295): nothing happens until the form is saved. With box it
   shows the settings that belong to it only while it is on */
function field(on, label, box) {
	const el = E('input', { 'type': 'checkbox', 'role': 'switch', 'class': 'travelwrt-switch', 'aria-label': label, 'title': label, 'checked': on ? '' : null });
	if (box) el.addEventListener('change', () => { box.hidden = !el.checked; });
	return el;
}

/* help under an option (#233): one line; a longer text shows its first sentence and "more" opens
   the rest */
function help(text) {
	text = String(text || '');
	const m = /^(.{20,140}?[.:;!?])\s+(\S[\s\S]*)$/.exec(text);
	if (text.length <= 110 || !m)
		return E('div', { 'class': 'cbi-value-description' }, [text]);
	return E('details', { 'class': 'cbi-value-description travelwrt-help' }, [
		E('summary', {}, [m[1], ' ', E('span', { 'class': 'travelwrt-more' }, [_('more')])]),
		E('div', {}, [m[2]])
	]);
}

/* the switch with its words beside it, the whole line clickable; fn: what it does at once, or the
   switch of a form (field) */
function row(on, label, fn, help) {
	return E('div', { 'class': 'travelwrt-switch-row' }, [
		E('label', {}, [typeof fn === 'function' ? input(on, label, fn) : fn, ' ', E('span', {}, [label])]),
		help ? (typeof help === 'string' ? helpText(help) : help) : ''
	]);
}

const helpText = help;

return baseclass.extend({
	input: input,
	field: field,
	row: row,
	help: help
});
