// Guest Wi-Fi and random addresses (#295): staged, all parts applied together, the guest network up.
module.exports = async ({ go, check, text, shot, ev, click, sleep, sh }) => {
	const ind = () => ev(`(() => { const e = document.querySelector('#indicators [data-indicator=uci-changes]'); return e && e.offsetParent ? e.textContent : ''; })()`);
	const apply = async () => {
		await ev(`document.querySelector('#indicators [data-indicator=uci-changes]').click()`); await sleep(800);
		await ev(`[...document.querySelectorAll('#modal_overlay button, #modal_overlay .cbi-dropdown')].find(x => /^Save & Apply/.test(x.textContent.trim())).click()`);
		await sleep(9000);
	};
	/* up to 15 s, for a busy computer */
	const until = async f => { for (let i = 0; i < 30 && !(await f()); i++) await sleep(500); };
	const mac = s => sh(`uci -q get wireless.${s}.macaddr || true`);
	const random = async () => { await ev(`(() => { const r = [...document.querySelectorAll('#travelwrt-wifi-address .cbi-value')].find(r => /Random addresses/i.test(r.textContent)); r.querySelector('input').click(); })()`); await click('Save'); };
	/* no wifi command without a radio: a stand-in notes its calls */
	sh(`printf '#!/bin/sh\\necho "wifi $*" >> /tmp/wifi.log\\n' > /sbin/wifi; chmod +x /sbin/wifi; /etc/init.d/travelwrt-apply enable; /etc/init.d/travelwrt-apply start`);

	/* a router that is set up: the form of My Wi-Fi is complete */
	sh(`printf 'adminpw12\\nadminpw12\\n' | passwd >/dev/null 2>&1; for r in 2g 5g; do uci set wireless.radio_$r.country=DE; uci set wireless.default_radio_$r.ssid=Own; uci set wireless.default_radio_$r.encryption=sae-mixed; uci set wireless.default_radio_$r.key=own-pass-1; uci -q delete wireless.default_radio_$r.disabled; uci -q delete wireless.default_radio_$r.travelwrt_first; done; uci commit wireless`);
	await go('admin/travel/wifi'); await random(); await until(ind); await sleep(500);
	check(/Unsaved/.test(await ind()) && !mac('default_radio_2g'), 'random addresses: ' + await ind() + ', nothing live');
	const ticked = () => ev(`document.querySelector('#travelwrt-wifi-address .cbi-value input').checked`);
	check(await ticked(), 'the form shows what waits');
	await random(); await sleep(6000); check(!(await ticked()), 'taken back before the apply');
	await random(); await sleep(6000); check(await ticked(), 'and chosen again');
	await apply();
	const m1 = mac('default_radio_2g');
	check(/^.[26ae]:/.test(m1), 'random addresses: applied');
	check(/^wifi\s*$/m.test(sh('cat /tmp/wifi.log || true')), 'and a full restart of the Wi-Fi follows');

	await go('admin/travel/guest-wifi');
	await ev(`(() => { const i = document.querySelectorAll('#travelwrt-guest input[type=text]'); i[0].value = 'Guests é'; i[1].value = 'guest "pass" 1'; })()`);
	check(await click('Save'), 'guest: Save'); await until(ind); await sleep(500); await shot('guest-saved');
	check(/Unsaved/.test(await ind()) && !sh('uci -q get network.guest || true'), 'guest: ' + await ind() + ', nothing live');
	sh('> /tmp/wifi.log');
	await go('admin/travel/guest-wifi'); check(/not active yet/i.test(await text()), 'guest: the page says that it waits');
	check(await ev(`document.querySelectorAll('#travelwrt-guest input[type=text]')[0].value`) === 'Guests é', 'guest: the form shows the saved name');
	await apply(); await sleep(3000);
	await sleep(5000); check(!/^wifi\s*$/m.test(sh('cat /tmp/wifi.log')), 'guest: set up without a full restart of the Wi-Fi');
	check(sh('uci get wireless.guest_radio_2g.ssid') === 'Guests é' && sh('uci get wireless.guest_radio_5g.key') === 'guest "pass" 1', 'guest: name and password live');
	check(/^.[26ae]:/.test(mac('guest_radio_2g')) && mac('default_radio_2g') === m1, 'guest: random addresses too, the own ones stay');
	check(/192\.168\.\d+\.1/.test(sh('ip -4 a show br-guest')), 'guest: network up');
	check(/guest/.test(sh('nft list chain inet fw4 forward')) && /br-guest/.test(sh('nft list ruleset')), 'guest: firewall zone');
	check(/guest/.test(sh('cat /var/etc/dnsmasq.conf.*')), 'guest: DHCP');
	check(sh('uci get firewall.guest_dns.proto') === 'tcp udp', 'guest: lists whole');
	await go('admin/travel/guest-wifi'); check(await ev(`document.querySelector('#travelwrt-guest input[role=switch]').checked`), 'guest: shown as on'); await shot('guest-on');
	await ev(`document.querySelector('#travelwrt-guest input[role=switch]').click()`); await sleep(5000);
	check(sh('uci get wireless.guest_radio_2g.disabled') === '1' && !(await ind()), 'guest: its switch acts at once');
};
