// The router's own address: LuCI asks, and takes it back when nobody confirms (about 2 minutes).
module.exports = async ({ go, check, text, shot, ev, click, sleep, sh }) => {
	const old = sh('uci get network.lan.ipaddr');
	await go('admin/travel/more');
	await ev(`(() => { const r = [...document.querySelectorAll('#mg1300-x-lan .cbi-value')].find(r => /Address of the router/.test(r.textContent)); r.querySelector('input').value = '192.168.38.1'; [...r.querySelectorAll('button')].find(b => b.textContent.trim() === 'Save').click(); })()`);
	await sleep(2500); await shot('saved');
	check(sh('uci get network.lan.ipaddr') === old, 'address: not live before the apply');
	await ev(`document.querySelector('#indicators [data-indicator=uci-changes]').click()`); await sleep(800);
	await ev(`[...document.querySelectorAll('#modal_overlay button, #modal_overlay .cbi-dropdown')].find(x => /^Save & Apply/.test(x.textContent.trim())).click()`); await sleep(2500);
	const dlg = await ev(`document.querySelector('#modal_overlay').innerText`); await shot('dialog');
	check(/Apply unchecked/i.test(dlg), 'LuCI asks: checked or unchecked');
	await ev(`(() => { const b = [...document.querySelectorAll('#modal_overlay button')].find(x => x.textContent.trim() === 'Apply checked'); if (b) b.click(); })()`); await sleep(6000);
	check(sh('uci get network.lan.ipaddr') === '192.168.38.1' && /192.168.38.1/.test(sh('ip -4 a show br-lan')), 'applied: the new address');
	await sleep(97000);
	check(sh('uci get network.lan.ipaddr') === old, 'nobody confirmed: the old address is back after 90 s');
	check(new RegExp(old.replace(/\/.*/, '')).test(sh('ip -4 a show br-lan')), 'and in use');
};
