// LuCI's own bar at the bottom of a settings page (#295): Save & Apply, Save, Reset.
module.exports = async ({ go, check, ev, click, shot, sleep, sh }) => {
	const saveApply = () => ev(`(() => { const d = document.querySelector('#view .cbi-page-actions .cbi-dropdown'); (d.querySelector('li[display], li[selected]') || d).click(); })()`);
	const input = i => `document.querySelectorAll('#travelwrt-guest input[type=text]')[${i}]`;
	const set = (i, v) => ev(`${input(i)}.value = ${JSON.stringify(v)}`);
	await go('admin/travel/guest-wifi'); await shot('bar');
	await set(0, 'Guests'); await set(1, 'short'); await saveApply(); await sleep(3000);
	check(!sh('uci changes') && !sh('uci -q get network.guest || true') && !(await ev(`!!document.querySelector('#modal_overlay .modal .spinning')`)), 'Save & Apply with a mistake: nothing applied');
	await click('Reset'); await sleep(2500);
	check(await ev(`${input(0)}.value`) === '', 'Reset: the form is as it was');
	await set(0, 'Guests'); await set(1, 'guest-pass-one');
	check(await click('Save'), 'Save'); await sleep(4000);
	check(!sh('uci -q get network.guest || true'), 'Save: nothing live yet');
	await set(1, 'guest-pass-two'); await saveApply(); await sleep(12000);
	check(sh('uci -q get wireless.guest_radio_5g.key || true') === 'guest-pass-two' && sh('uci -q get wireless.guest_radio_2g.ssid || true') === 'Guests', 'Save & Apply after a Save: all applied in one go');
	await go('admin/travel/guest-wifi');
	check(!(await ev(`(() => { const e = document.querySelector('#indicators [data-indicator=uci-changes]'); return e && e.offsetParent ? e.textContent : ''; })()`)), 'nothing waits any more');
	await go('admin/travel/wifi');
	check(await ev(`document.querySelectorAll('#view .cbi-page-actions').length`) === 1, 'My Wi-Fi: one bar');
};
