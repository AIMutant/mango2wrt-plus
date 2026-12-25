// The other settings pages with LuCI's bar (#295): several cards of More functions in one Save, Devices,
// Wi-Fi uplink.
module.exports = async ({ go, check, ev, click, shot, sleep, sh }) => {
	const saveApply = () => ev(`(() => { const d = document.querySelector('#view .cbi-page-actions .cbi-dropdown'); (d.querySelector('li[display], li[selected]') || d).click(); })()`);
	const waits = () => ev(`(() => { const e = document.querySelector('#indicators [data-indicator=uci-changes]'); return !!(e && e.offsetParent); })()`);
	const field = (card, label) => `[...document.querySelectorAll('${card} .cbi-value')].find(r => r.querySelector('label') && r.querySelector('label').textContent.trim() === ${JSON.stringify(label)}).querySelector('input, select, textarea')`;
	const put = (el, v) => ev(`(() => { const e = ${el}; e.value = ${JSON.stringify(v)}; e.dispatchEvent(new Event('change', { bubbles: true })); return e.value; })()`);
	const tick = el => ev(`${el}.click()`);
	const uci = k => sh(`uci -q get ${k} || true`);
	const sw = label => `document.querySelector('input[role=switch][aria-label=${JSON.stringify(label)}]')`;

	await go('admin/travel/more'); await shot('more');
	/* a mistake in one card: nothing of the others is staged */
	await put(field('#travelwrt-x-router', 'Time zone'), 'Europe/Paris');
	await tick(sw('WireGuard server')); await put(field('#travelwrt-x-server', 'Address from outside'), 'not a name');
	await click('Save'); await sleep(5000);
	check(!(await waits()), 'a mistake in one card: nothing staged');
	await put(field('#travelwrt-x-server', 'Address from outside'), 'vpn.example.net');
	await ev(`document.querySelector('#travelwrt-x-exceptions textarea').value = 'example.com\\nhttps://example.org/x'`);
	await tick(sw('My Wi-Fi')); await tick(sw('Restart the router'));
	await click('Save'); await sleep(9000);
	check(await waits() && !uci('network.wgs0') && uci('system.@system[0].zonename') !== 'Europe/Paris', 'four cards saved: they wait, nothing live');
	check(await ev(`${sw('WireGuard server')}.checked && ${sw('My Wi-Fi')}.checked && ${field('#travelwrt-x-router', 'Time zone')}.value === 'Europe/Paris' && /example.org/.test(document.querySelector('#travelwrt-x-exceptions textarea').value)`), 'the form shows them');
	check(await ev(`!document.querySelector('#travelwrt-x-server button')`), 'no device can be added before the server runs'); await shot('more-saved');
	await saveApply(); await sleep(16000);
	check(uci('network.wgs0.proto') === 'wireguard' && uci('travelwrt.wgserver.host') === 'vpn.example.net' && uci('firewall.wgserver_port.dest_port') === '51820', 'applied: WireGuard server');
	check(uci('system.@system[0].zonename') === 'Europe/Paris' && uci('travelwrt.split.domain') === 'example.com example.org' && uci('dhcp.travelwrt_split.name') === 'dom4 dom6', 'applied: time zone and domains');
	const cron = sh('cat /etc/crontabs/root 2>/dev/null || true');
	check(/travelwrt-schedule sync/.test(cron) && /travelwrt-schedule reboot/.test(cron), 'after the apply: cron has the times');
	await go('admin/travel/more');
	check(!(await waits()) && await ev(`[...document.querySelectorAll('#travelwrt-x-server button')].some(b => b.textContent.trim() === 'Add a device')`), 'nothing waits, a device can be added');

	/* Devices: a device with times is listed also while away */
	sh('uci set travelwrt.sched_dev_020000000001=schedule; uci set travelwrt.sched_dev_020000000001.mac=02:00:00:00:00:01; uci set travelwrt.sched_dev_020000000001.enabled=0; uci set travelwrt.sched_dev_020000000001.off=22:00; uci set travelwrt.sched_dev_020000000001.on=07:00; uci commit travelwrt');
	await go('admin/travel/devices');
	await ev(`document.querySelector('tr[data-mac="02:00:00:00:00:01"]').click()`); await sleep(500);
	await put(field('#travelwrt-device-panel', 'Name'), "Tom's TV"); await tick(sw('Internet times'));
	await sleep(12000);
	check(await ev(`${field('#travelwrt-device-panel', 'Name')}.value`) === "Tom's TV", 'devices: the refresh leaves the input alone');
	await click('Save'); await sleep(5000); await shot('devices');
	check(await waits() && !uci('travelwrt.client_020000000001.name') && await ev(`${field('#travelwrt-device-panel', 'Name')}.value`) === "Tom's TV", 'devices: saved, waits, and shown');
	await saveApply(); await sleep(13000);
	check(uci('travelwrt.client_020000000001.name') === "Tom's TV" && uci('travelwrt.sched_dev_020000000001.enabled') === '1', 'devices: applied');

	/* Tunnels: a profile's editor saves with the same bar; with real rpcd, uci and BusyBox awk */
	const bar = () => ev(`(() => { const e = document.querySelector('#view .cbi-page-actions .cbi-button-save'); return !!(e && e.offsetParent); })()`);
	const own = () => ev(`[...document.querySelectorAll('#view .cbi-section button')].some(b => b.textContent.trim() === 'Save')`);
	await go('admin/travel/tunnels'); await sleep(2000);
	check(await bar() && !(await own()), 'tunnels: the bar, and no Save of its own in the editor');
	const K = 'A'.repeat(43) + '=';
	const conf = `[Interface]\nPrivateKey = ${K}\nAddress = 10.20.30.2/32\nDNS = 10.20.30.1, corp.example\n[Peer]\nPublicKey = ${K}\nEndpoint = vpn.example.net:51820\nAllowedIPs = 0.0.0.0/0`;
	await put(`document.querySelector('#view textarea')`, conf);
	await click('Save'); await sleep(6000); await shot('tunnels-saved');
	check(await waits() && !uci('network.wg0') && !uci('network.wg0_peer1'), 'profile saved: it waits, nothing live');
	check(await ev(`/saved, not applied yet/.test(document.querySelector('#view').textContent)`), 'and is listed as not applied');
	/* the saved text, checked and edited before the apply: the keys are found in what waits */
	await ev(`[...document.querySelectorAll('#view button')].find(b => b.textContent.trim() === 'Edit').click()`); await sleep(3000);
	await ev(`[...document.querySelectorAll('#view button')].find(b => b.textContent.trim() === 'Edit the configuration').click()`); await sleep(4000);
	check(await ev(`/\(unchanged\)/.test(document.querySelector('#view textarea').value) && !/There is a problem/.test(document.querySelector('#view').textContent)`), 'a waiting profile can be edited');
	await ev(`[...document.querySelectorAll('#view .cbi-page-actions button')].find(b => b.textContent.trim() === 'Reset').click()`); await sleep(2000);
	await saveApply(); await sleep(16000);
	check(uci('network.wg0.proto') === 'wireguard' && uci('network.wg0_peer1.endpoint_host') === 'vpn.example.net' && uci('network.wg0.addresses') === '10.20.30.2/32' && /corp.example/.test(uci('dhcp.@dnsmasq[0].rebind_domain')), 'applied: the profile');
	check(sh("uci show firewall | grep -c \"network=.*'wg0'\" || true") === '1', 'applied: in the zone wan, as a list');
	await go('admin/travel/vpn-switch'); check(await bar(), 'switch: with the bar');

	/* Wi-Fi uplink: the options (the container has no Travelmate, so no weakest signal) */
	sh('touch /etc/config/travelmate; uci set travelmate.global=travelmate; uci commit travelmate');
	await go('admin/travel/uplink');
	await tick(sw('Switch to a better saved network automatically'));
	await click('Save'); await sleep(4000); await shot('uplink');
	check(await waits() && !uci('travelmate.global.trm_proactive') && await ev(`${sw('Switch to a better saved network automatically')}.checked`), 'uplink options: saved, wait, and shown');
	await saveApply(); await sleep(12000);
	check(uci('travelmate.global.trm_proactive') === '1', 'uplink options: applied');
};
