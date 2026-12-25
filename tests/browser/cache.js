// After an update a plain reload has to show the new pages (#173): LuCI adds ?v=<time of the package
// database> to its scripts, and an image or apk upgrade renews that. (Files copied by hand do not:
// touch /lib/apk/db/installed.)
module.exports = async ({ go, check, ev, sleep, sh, send }) => {
	const f = '/www/luci-static/resources/view/travelwrt/mywifi.js', db = '/lib/apk/db/installed';
	const title = () => ev(`(document.querySelector('#view h2') || {}).textContent`);
	const reload = async () => { await send('Page.reload', { ignoreCache: false }); await sleep(4000); return title(); };
	/* as in an image: files with an older time */
	sh(`touch -d '2026-12-20 10:00:00' ${f} ${db}`);
	await go('admin/travel/wifi'); console.log('     first:', await title());
	sh(`sed -i "s/_('My Wi-Fi')\\]/_('NEW PAGE')]/" ${f}`);
	console.log('     file replaced, database as before:', await reload());
	sh(`touch ${db}`);
	const t = await reload(); check(t === 'NEW PAGE', 'package database newer, as after an update: a plain reload shows ' + t);
	console.log('     ' + await ev(`performance.getEntriesByType('resource').map(r => r.name).filter(n => /mywifi/.test(n)).join()`));
};
