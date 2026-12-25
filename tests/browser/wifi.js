// My Wi-Fi after a flash (#294): Save stages, Unsaved Changes at the top applies.
module.exports = async ({ go, check, text, shot, ev, click, sleep, sh }) => {
	const setv = (label, v) => ev(`(() => { const r = [...document.querySelectorAll('#travelwrt-wifi-settings .cbi-value')].find(r => r.querySelector('label').textContent.trim() === ${JSON.stringify(label)}); const i = r && r.querySelector('input,select'); if (!i) return false; i.value = ${JSON.stringify(v)}; return true; })()`);
	await go('admin/travel/wifi');
	await setv('Admin password', 'adminpw12'); await setv('Repeat', 'adminpw12');
	await setv('Name', 'Test Caf\u00e9 1'); await setv('Password', 'own key "9" \\x');
	const same = await ev(`(() => { const r = [...document.querySelectorAll('#travelwrt-wifi-settings .cbi-value')].find(r => /Same name/.test(r.textContent)); return r.querySelector('input').checked; })()`);
	check(same, 'same name on both bands is ticked after a flash');
	/* no radio here, so no list of countries: added by hand */
	await ev(`(() => { const r = [...document.querySelectorAll('#travelwrt-wifi-settings .cbi-value')].find(r => /Country/.test(r.textContent)); const s = r.querySelector('select'); if (![...s.options].some(o => o.value === 'DE')) s.appendChild(new Option('DE', 'DE')); s.value = 'DE'; })()`);
	await shot('form');
	check(await ev(`(() => { const b = [...document.querySelectorAll('#view .cbi-page-actions')]; return b.length === 1 && /Save & Apply[\\s\\S]*Save[\\s\\S]*Reset/.test(b[0].textContent); })()`), 'the bar at the bottom as on every LuCI page: Save & Apply, Save, Reset');
	check(await click('Save'), 'Save clicked'); await sleep(2500); await shot('saved');
	const ind = await ev(`(document.querySelector('#indicators [data-indicator=uci-changes]') || {}).textContent`);
	check(/Unsaved Changes: \d+/.test(ind || ''), 'at the top: ' + ind);
	check(await ev(`(() => { const e = document.querySelector('#indicators [data-indicator=uci-changes]'); return !!e && !!e.offsetParent; })()`), 'and it is visible');
	check(sh('uci get wireless.default_radio_2g.ssid') === 'TravelWrt-A1B2', 'nothing live before the apply');
	check(sh('ls /etc/travelwrt-first-wifi.keep || true') !== '', 'first Wi-Fi kept until the apply');
	await go('admin/travel/home'); 
	const t2 = await ev(`(document.querySelector('#indicators [data-indicator=uci-changes]') || {}).textContent`);
	check(/Unsaved Changes/.test(t2 || ''), 'still there on another page');
	await ev(`document.querySelector('#indicators [data-indicator=uci-changes]').click()`); await sleep(800); await shot('changes');
	const ok = await ev(`(() => { const b = [...document.querySelectorAll('#modal_overlay button, #modal_overlay .cbi-button, #modal_overlay li')].find(x => /^(Save & Apply|Apply checked)$/.test(x.textContent.trim())) || document.querySelector('#modal_overlay .cbi-button-positive, #modal_overlay .cbi-dropdown'); if (!b) return false; b.click(); return b.textContent.trim().slice(0, 40); })()`);
	check(ok, 'apply clicked: ' + ok);
	await sleep(9000); await shot('applied');
	const live = sh("uci show wireless | grep -vE 'path|macaddr'");
	check(/default_radio_2g.ssid='Test Caf\u00e9 1'/.test(live) && /default_radio_5g.ssid='Test Caf\u00e9 1'/.test(live), 'live: the new name on both bands');
	check(sh('uci get wireless.default_radio_2g.key') === 'own key "9" \\x', 'live: the password, exactly');
	check(!/travelwrt_first/.test(live) && !/default_radio_.g.disabled='1'/.test(live), 'live: no first Wi-Fi mark, both on');
	check(sh('uci get wireless.radio_5g.country') === 'DE', 'live: country');
	await sleep(500);
	check(!sh('ls /var/run/rpcd | grep snapshot || true'), 'confirmed: no rollback waiting');
	check(!(await ev(`(document.querySelector('#indicators [data-indicator=uci-changes]') || {}).textContent`)), 'the button at the top is gone');
};
