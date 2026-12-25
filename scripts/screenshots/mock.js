'use strict';
/*
 * Made-up data for the screenshots (#175). Only documentation addresses (192.0.2.0/24,
 * 198.51.100.0/24, 203.0.113.0/24, 2001:db8::/32), the router's own LAN 192.168.8.0/24,
 * invented names (example.net, corp.example) and locally administered MACs (02:00:00:...).
 * tests/screenshots.sh checks that nothing else gets in.
 */

const hostname = 'Mango2';
const versions = { luci: '26.351.65177~4574ce5', mango2: 'v25.12.7-mango2.1', openwrt: '25.12.7 r33553-be3d18fc70', plus: 'v25.12.7-mg1300.1' };

/* ---- uci: config -> section -> options, in the order of the list ---- */
const UCI = {};
function sect(config, name, type, opts) {
	UCI[config] = UCI[config] || {};
	const n = Object.keys(UCI[config]).length;
	UCI[config][name] = Object.assign({ '.name': name, '.type': type, '.anonymous': false, '.index': n }, opts);
}

/* the image's defaults, with the slide switch on VPN and one uplink network remembered */
sect('travelwrt', 'switch', 'switch', { mode: 'vpn', vpn_interface: 'wg0', interface: 'wg0', profile: 'wg0', action: 'wireguard', killswitch: '1', vpn_domains_direct: '0' });
sect('travelwrt', 'usb', 'usb', { log: '1', usbmuxd_on_demand: '1' });
sect('travelwrt', 'failover', 'failover', { uplinks: 'wan tether_usb trm_wwan' });
sect('travelwrt', 'leds', 'leds', { enabled: '1' });
sect('travelwrt', 'guest', 'guest', { enabled: '1', ssid: 'Mango2-Guest', isolate: '1' });
sect('travelwrt', 'schedule', 'schedule', { enabled: '0' });

sect('wireless', 'radio_2g', 'wifi-device', { type: 'mac80211', band: '2g', channel: 'auto', htmode: 'HE20', country: 'DE', ifname_prefix: '2g-' });
sect('wireless', 'radio_5g', 'wifi-device', { type: 'mac80211', band: '5g', channel: '36', htmode: 'VHT80', country: 'DE', ifname_prefix: '5g-' });
sect('wireless', 'default_radio_2g', 'wifi-iface', { device: 'radio_2g', network: 'lan', mode: 'ap', ssid: 'Mango2-Travel', encryption: 'sae-mixed', key: 'example-only' });
sect('wireless', 'default_radio_5g', 'wifi-iface', { device: 'radio_5g', network: 'lan', mode: 'ap', ssid: 'Mango2-Travel', encryption: 'sae-mixed', key: 'example-only' });
sect('wireless', 'trm_uplink1', 'wifi-iface', { device: 'radio_2g', network: 'trm_wwan', mode: 'sta', ssid: 'Hotel Example', encryption: 'none' });

sect('network', 'lan', 'interface', { proto: 'static', ipaddr: '192.168.8.1', netmask: '255.255.255.0', device: 'br-lan' });
sect('network', 'wan', 'interface', { proto: 'dhcp', device: 'wan' });
sect('network', 'trm_wwan', 'interface', { proto: 'dhcp', metric: '20' });
sect('network', 'tether_usb', 'interface', { proto: 'dhcp', device: 'usb0', metric: '30' });
sect('network', 'wg0', 'interface', { proto: 'wireguard', private_key: 'not-a-real-key', addresses: ['10.20.30.2/32', '2001:db8:20::2/128'] });
sect('network', 'wgpeer', 'wireguard_wg0', { public_key: 'not-a-real-key', endpoint_host: 'vpn.example.net', endpoint_port: '51820', allowed_ips: ['0.0.0.0/0', '::/0'], description: 'Home' });

sect('system', 'system', 'system', { hostname: hostname, zonename: 'Europe/Berlin', timezone: 'CET-1CEST,M3.5.0,M10.5.0/3' });
sect('luci', 'main', 'core', { lang: 'en', mediaurlbase: '/luci-static/controlroom' });
sect('travelmate', 'global', 'travelmate', { trm_enabled: '1', trm_radio: 'radio_2g radio_5g', trm_captive: '1', trm_proactive: '1' });
sect('dhcp', 'lan', 'dhcp', { interface: 'lan', start: '100', limit: '150', leasetime: '12h' });

/* ---- what the router reports ---- */
const now = Math.floor(Date.UTC(2026, 11, 19, 10, 0, 0) / 1000);
const board = { kernel: '6.12.112', hostname, system: 'MediaTek MT7621 ver:1 eco:3', model: 'GL.iNet GL-MG1300',
	board_name: 'glinet,gl-mg1300', rootfs_type: 'squashfs',
	release: { distribution: 'OpenWrt', version: '25.12.7', revision: 'r33553-be3d18fc70', target: 'ramips/mt7621', description: 'OpenWrt 25.12.7 r33553-be3d18fc70' } };
const info = { localtime: now, uptime: 3 * 3600 + 25 * 60, load: [12000, 9000, 7000],
	memory: { total: 121593856, free: 36700160, shared: 2088960, buffered: 0, available: 29360128, cached: 30826496 },
	root: { total: 98304, free: 72704, used: 25600, avail: 72704 }, tmp: { total: 60792, free: 58700, used: 2092, avail: 58700 } };

const clients = [
	{ mac: '02:00:00:00:00:11', ip: '192.168.8.101', name: 'laptop', iface: '5g-ap0', signal: -48, rx: 182000000, tx: 9400000 },
	{ mac: '02:00:00:00:00:12', ip: '192.168.8.102', name: 'phone', iface: '5g-ap0', signal: -57, rx: 64000000, tx: 3100000 },
	{ mac: '02:00:00:00:00:13', ip: '192.168.8.103', name: 'tablet', iface: '2g-ap0', signal: -63, rx: 12000000, tx: 800000 }
];

const scan = [
	{ ssid: 'Hotel Example', bssid: '02:00:00:00:01:01', channel: 6, band: '2.4', signal: -58, encryption: 'none', known: true },
	{ ssid: 'Train Wi-Fi', bssid: '02:00:00:00:01:02', channel: 1, band: '2.4', signal: -66, encryption: 'none', known: false },
	{ ssid: 'Cafe Example', bssid: '02:00:00:00:01:03', channel: 36, band: '5', signal: -71, encryption: 'psk2', known: false },
	{ ssid: 'Library Guest', bssid: '02:00:00:00:01:04', channel: 11, band: '2.4', signal: -77, encryption: 'psk2', known: false }
];

const known = [
	{ id: 'trm_uplink1', ssid: 'Hotel Example', band: '2g', encryption: 'none', enabled: true, active: true, mac: 'random', pin: '', autologin: true },
	{ id: 'trm_uplink2', ssid: 'Train Wi-Fi', band: '2g', encryption: 'none', enabled: true, active: false, mac: '', pin: '', autologin: true },
	{ id: 'trm_uplink3', ssid: 'Cafe Example', band: '5g', encryption: 'psk2', enabled: true, active: false, mac: '', pin: '', autologin: false },
	{ id: 'trm_uplink4', ssid: 'Phone Hotspot', band: '2g', encryption: 'sae', enabled: false, active: false, mac: '', pin: '', autologin: false }
];
const nets = [
	['02:00:00:00:01:01', 'Hotel Example', 2437, -58, 'Open'], ['02:00:00:00:01:05', 'Hotel Example', 5200, -69, 'Open'],
	['02:00:00:00:01:02', 'Train Wi-Fi', 2412, -66, 'Open'], ['02:00:00:00:01:03', 'Cafe Example', 5180, -71, 'WPA2'],
	['02:00:00:00:01:04', 'Library Guest', 2462, -77, 'WPA2/WPA3'], ['02:00:00:00:01:06', 'Conference', 5500, -80, 'WPA3'],
	['02:00:00:00:01:07', '', 2412, -84, 'WPA2']
].map(([bssid, ssid, freq, signal, security]) => ({ bssid, ssid, hidden: !ssid, freq, band: freq > 4000 ? '5' : '2.4',
	channel: freq > 4000 ? (freq - 5000) / 5 : (freq - 2407) / 5, width: freq > 4000 ? 80 : 20, signal, security, wps: false, seen_ms: 1200, phy: freq > 4000 ? 'phy1' : 'phy0', own: false }));
const ifaces = [
	{ interface: 'lan', up: true, proto: 'static', device: 'br-lan', l3_device: 'br-lan', uptime: 12300, 'ipv4-address': [{ address: '192.168.8.1', mask: 24 }], 'ipv6-address': [], route: [], 'dns-server': [] },
	{ interface: 'wan', up: false, proto: 'dhcp', device: 'wan', 'ipv4-address': [], route: [], 'dns-server': [] },
	{ interface: 'tether_usb', up: false, proto: 'dhcp', device: 'usb0', 'ipv4-address': [], route: [], 'dns-server': [] },
	{ interface: 'trm_wwan', up: true, proto: 'dhcp', device: '2g-sta0', l3_device: '2g-sta0', uptime: 2684, metric: 20,
		'ipv4-address': [{ address: '198.51.100.23', mask: 24 }], route: [{ target: '0.0.0.0', mask: 0, nexthop: '198.51.100.1' }], 'dns-server': ['198.51.100.1'] },
	{ interface: 'wg0', up: true, proto: 'wireguard', device: 'wg0', l3_device: 'wg0', uptime: 2600, 'ipv4-address': [{ address: '10.20.30.2', mask: 32 }], route: [], 'dns-server': ['10.20.30.1'] }
];

/* dashboard history: 60 samples, 5 s apart: [seq, ms, cpu jiffies per core, free memory, device -> [rx, tx] bytes] */
function history() {
	const samples = [], cpu = [0, 0, 0, 0, 0, 0, 0, 0], net = { 'br-lan': [0, 0], '2g-sta0': [0, 0], wg0: [0, 0], '5g-ap0': [0, 0], '2g-ap0': [0, 0] };
	for (let i = 0; i < 60; i++) {
		const busy = 40 + Math.round(30 * Math.sin(i / 6) + 20 * Math.sin(i / 2.3)) + 30;
		cpu[0] += busy; cpu[2] += Math.round(busy / 2); cpu[3] += 2000 - busy;
		const down = 400000 + Math.round(300000 * Math.abs(Math.sin(i / 5))), up = Math.round(down / 9);
		net['2g-sta0'][0] += down; net['2g-sta0'][1] += up; net.wg0[0] += Math.round(down * 0.95); net.wg0[1] += Math.round(up * 0.95);
		net['br-lan'][0] += up; net['br-lan'][1] += down; net['5g-ap0'][1] += Math.round(down * 0.7); net['2g-ap0'][1] += Math.round(down * 0.2);
		const c = cpu.slice();
		samples.push([i + 1, i * 5000, { cpu: c, cpu0: c.map(v => v >> 2), cpu1: c.map(v => v >> 2), cpu2: c.map(v => v >> 2), cpu3: c.map(v => v >> 2) },
			29360128 - (i % 7) * 120000, JSON.parse(JSON.stringify(net))]);
	}
	return { id: 'screenshots', now: 59 * 5000, step: 5000, slots: 60, samples };
}

/* ubus objects and methods the views ask for; each returns the object of the reply */
const CALLS = {
	'iwinfo.countrylist': () => ({ results: [['00', 'World'], ['AT', 'Austria'], ['CH', 'Switzerland'], ['DE', 'Germany'], ['FR', 'France'], ['GB', 'United Kingdom'], ['US', 'United States']]
		.map(([code, country]) => ({ code, country, active: code === 'DE' })) }),
	'luci.dashboard.history': () => history(),
	'luci.getUnixtime': () => ({ result: now }),
	'network.interface.dump': () => ({ interface: ifaces }),
	'network.get_proto_handlers': () => ({ dhcp: {}, static: {}, wireguard: {} }),
	'travelwrt.vpn': () => ({ action: 'wireguard', vpn: 'wg0', interface: 'wg0', configured: true, position: 'on', up: true, pending: false,
		device: 'wg0', handshake_age: 42, rx_bytes: 734003200, tx_bytes: 48234496, note: '', override: false, switch: 'on',
		server: 'vpn.example.net:51820', all_ipv4: true, all_ipv6: true, killswitch: { state: 'blocking', open_left: 0, enabled: true, tunnel: true } }),
	'travelwrt-setup.state': () => ({ password_set: true, wifi_on: true, wifi_key: true, wpa3: true, complete: true, aps: 2,
		ssid: 'Mango2-Travel', ssid5: 'Mango2-Travel', country: 'DE', zonename: 'Europe/Berlin' }),
	'travelwrt-sniffer.status': () => ({ running: false, pid: 0, iface: '', dir: '', filter: '', elapsed: 0, duration: 0, used_kb: 0, free_kb: 25576, dirs: ['/tmp/capture'], warning: '' }),
	'travelwrt-sniffer.ifaces': () => ({ ifaces: ['br-lan', '2g-ap0', '5g-ap0', '2g-sta0', 'wg0', 'wan'], phys: ['phy0', 'phy1'], iw: true }),
	'travelwrt-sniffer.files': () => ({ files: [] }),
	'travelwrt-storage.status': () => ({ disks: [{ dev: 'sda1', fs: 'exfat', label: 'PHOTOS', size: 249999360, free: 201326592, mounted: '/mnt/travelwrt', supported: true, speed: 480 }],
		mounted: 'sda1', user: 'travel', password: true, smb: true, upload: true, ip: '192.168.8.1', port: 5000 }),
	'travelwrt-sniffer.scan': () => ({ iface: '2g-ap0 5g-ap0', time: now, failed: '', networks: nets }),
	'travelwrt-tools.clients': () => ({ connected: clients.length, clients: clients.map(c => ({ mac: c.mac, name: c.name, own_name: '', host: c.name,
		ip: c.ip, connected: true, via: c.iface.startsWith('5g') ? '5 GHz' : '2.4 GHz', signal: c.signal, network: 'lan', blocked: false, rx: c.rx, tx: c.tx }))
		.concat([{ mac: '02:00:00:00:00:21', name: 'guest-phone', own_name: '', host: 'guest-phone', ip: '192.168.9.120', connected: true, via: 'Guest Wi-Fi', signal: -70, network: 'guest', blocked: false, rx: 5200000, tx: 410000 },
			{ mac: '02:00:00:00:00:14', name: 'e-reader', own_name: 'E-reader', host: '', ip: '192.168.8.104', connected: false, via: '', signal: null, network: '', blocked: true, rx: 0, tx: 0 }]), traffic_since: 9000 }),
	'travelwrt-tools.exceptions': () => ({ devices: [], domains: ['corp.example'], active: false, uplink_net: 'vpn', uplink_nets: ['10.20.30.0/24'], uplink_vpn: true }),
	'travelwrt-tools.path': () => ({ ipcheck: 'ip.example.net', own: [{ name: 'lan', device: 'br-lan', net: '192.168.8.1/24' }, { name: 'guest', device: 'br-guest', net: '192.168.9.1/24' }],
		uplink: { interface: 'trm_wwan', kind: 'wifi', device: '2g-sta0', address: '10.20.30.45/24', gateway: '10.20.30.1', dns: ['10.20.30.1'], ssid: 'Hotel Example', signal: -58 },
		others: [{ interface: 'wan', kind: 'cable', up: false }, { interface: 'tether_usb', kind: 'phone', up: false }],
		vpn: { configured: true, wanted: true, up: true, device: 'wg0', address: '192.0.2.2/32', endpoint: 'vpn.example.net', handshake_age: 42, dns: ['192.0.2.1'], domains: ['corp.example'] },
		killswitch: 'blocking', split: { devices: ['02:00:00:00:00:12'], domains: ['corp.example'], active: true, uplink_net: 'vpn', uplink_nets: ['10.20.30.0/24'], uplink_vpn: true } }),
	'travelwrt-tools.path_trace': () => ({ target: 'one.example.net', address: '203.0.113.53', way: 'vpn', hops: [{ hop: 1, ip: '192.0.2.1', ms: 31.4 },
		{ hop: 2, ip: '198.51.100.1', ms: 44.8 }, { hop: 3, ip: null, ms: null }, { hop: 4, ip: '203.0.113.17', ms: 47.2 }, { hop: 5, ip: '203.0.113.53', ms: 46.9 }] }),
	'travelwrt-tools.path_publicip': () => ({ address: '198.51.100.7', way: 'vpn', service: 'ip.example.net' }),
	'travelwrt-tools.guest': () => ({ configured: true, on: true, ssid: 'Mango2-Guest', key: 'guest-example-42', encryption: 'sae-mixed', network: '192.168.9.1/24', by_schedule: false }),
	'travelwrt-tools.leds': () => ({ enabled: true, one: 'blue:run', two: 'white:system', have_one: true, have_two: true, off: false, state: 'vpn',
		looks: { vpn: 'one on', vpn_starting: 'one blink', online: 'two on', offline: 'two blink' }, all: ['blue:run', 'white:system', 'red:status', 'green:status', 'mt76-phy0'] }),
	'travelwrt-tools.schedule': () => ({ clock: true, now: 'Sat 11:00', wifi: { enabled: false, off: '', on: '', days: '' },
		guest: { enabled: true, off: '23:00', on: '07:00', days: '0 1 2 3 4 5 6' }, leds: { enabled: true, off: '22:00', on: '07:00', days: '0 1 2 3 4 5 6' }, reboot: { enabled: false, off: '', on: '', days: '' },
		devices: { '02:00:00:00:00:13': { enabled: true, off: '21:00', on: '07:00', days: '0 1 2 3 4', blocked_now: false } } }),
	'travelwrt-tools.lan': () => ({ address: '192.168.8.1/24', conflict: null, free: '192.168.9.1', wanport: 'wan', wan_up: false }),
	'travelwrt-tools.server': () => ({ on: false, devices: [] }),
	'travelwrt-tools.wifi': () => ({ random_bssid: false, aps: [{ section: 'default_radio0', ssid: 'Mango2', network: 'lan', address: '02:00:00:00:00:a1' },
		{ section: 'default_radio1', ssid: 'Mango2', network: 'lan', address: '02:00:00:00:00:a2' }] }),
	'travelwrt-tools.usb': () => ({ usb2_only: false, superspeed_ports: 1, devices: [{ name: 'USB stick', speed: 5000 }] }),
	'travelwrt-tools.hw': () => ({ switch: true, leds: true, usb3: true, found: { switch: true, leds: true, usb3: true } }),
	'travelwrt-tools.ddns': () => ({ installed: true, on: true, provider: 'dyn.example.com', name: 'myhome.example.net', user: '', password_set: true,
		address: '203.0.113.20', updated_age: 240, running: true, error: '', certificates: true, providers: ['dyn.example.com', 'dyn.example.net', 'dyn.example.org'] }),
	'travelwrt-tools.diagnose': () => ({ result: 'ok', summary: 'Everything works.', report: 'TravelWrt v25.12.7-mg1300.1\nuplink kind: Wi-Fi\nuptime: 205 min, free RAM: 28 MB',
		steps: [['uplink', 'ok', 'Connection', 'Connected over the Wi-Fi uplink, the other side answers.'], ['address', 'ok', 'Address range', 'No conflict with the uplink.'],
			['dns', 'ok', 'DNS', "The DNS server of the uplink answers."], ['login', 'ok', 'Login page', 'No login is required.'], ['internet', 'ok', 'Internet', 'The router reaches the internet.'],
			['clock', 'ok', 'Clock', 'Set.'], ['vpn', 'ok', 'VPN', 'Up, the server answered 42 seconds ago.'], ['names', 'ok', 'DNS of the devices', 'The router answers.']]
			.map(([id, state, title, text]) => ({ id, state, title, text })) }),
	'travelwrt-uplink.status': () => ({ enabled: true, proactive: true, band5: true, min_signal: -82, min_signal_default: -82, status: 'connected, net ok/100',
		ssid: 'Hotel Example', radio_2g: 'radio_2g', radio_5g: 'radio_5g', known,
		link: { ip: '198.51.100.23', ip6: '', gateway: '198.51.100.1', dns: '198.51.100.1', device: '2g-sta0', uptime: 2684, signal: -58, freq: 2437, band: '2.4', channel: 6, bitrate: 144.4 } }),
	'travelwrt-uplink.portal': () => ({ portal: false, online: true }),
	'travelwrt-uplink.scan': () => ({ iface: '2g-ap0 5g-ap0', time: now, failed: '', networks: nets }),
	'travelwrt-tunnel.status': () => ({ selected: 'wg0', switch: 'wg0', types: ['wireguard', 'openvpn', 'ikev2', 'tor'], profiles: [
		{ id: 'wg0', type: 'wireguard', name: 'Home', start: true, configured: true, on: true, up: true, active: true },
		{ id: 'wg1', type: 'wireguard', name: 'VPN provider', start: true, configured: true, on: false, up: false, active: false },
		{ id: 'ovpn0', type: 'openvpn', name: 'Office', start: false, configured: true, on: false, up: false, active: false, username: 'alex' },
		{ id: 'tor0', type: 'tor', name: 'Tor', start: true, configured: true, on: false, up: false, active: false, exit_only: '', exit_never: '' },
		{ id: 'tor1', type: 'tor', name: 'Exit in Germany', start: false, configured: true, on: false, up: false, active: false, exit_only: 'de', exit_never: '' }] }),
	'travelwrt-tor.status': () => ({ enabled: false, running: false, bootstrap: 0, blocking: false, vpn: true, exit_ip: '', exit_cc: '', exit_only: '', exit_never: '' }),
	'travelwrt-vpn.status': () => ({ configured: true, interface: 'wg0', addresses: ['10.20.30.2/32', '2001:db8:20::2/128'], dns: ['10.20.30.1'], domains: ['corp.example'], direct: false, endpoints: ['vpn.example.net:51820'] }),
	'gl-upgrade.status': () => ({ checked_at: now - 3600, local_version: versions.plus, remote_version: versions.plus, release_name: versions.plus,
		published_at: '2026-12-19T09:00:00Z', update_available: false, download_url: '', enabled: true }),
	'gl-upgrade.get_channel': () => ({ channel: 'stable' }),
	'session.access': () => ({ access: true }),
	'system.board': () => board,
	'system.info': () => info,
	'luci.getFeatures': () => ({ firewall4: true, wifi: true, hostapd: { sae: true, owe: true, wps: false }, wpasupplicant: { sae: true } }),
	'luci.getVersion': () => ({ branch: 'openwrt-25.12 branch', revision: versions.luci }),
	'luci.getTimezones': () => ({ 'Europe/Berlin': { tzstring: 'CET-1CEST,M3.5.0,M10.5.0/3' } }),
	'luci.getLocaltime': () => ({ result: now }),
	'luci.getInitList': () => ({}),
	'luci-rpc.getBoardJSON': () => ({ model: { id: 'glinet,gl-mg1300', name: 'GL.iNet GL-MG1300' } }),
	'luci-rpc.getHostHints': () => Object.fromEntries(clients.map(c => [c.mac, { ipaddrs: [c.ip], name: c.name }])),
	'luci-rpc.getDHCPLeases': () => ({ dhcp_leases: clients.map(c => ({ macaddr: c.mac, ipaddr: c.ip, hostname: c.name, expires: 40000 })), dhcp6_leases: [] }),
	'luci-rpc.getNetworkDevices': () => ({}),
	'luci-rpc.getWirelessDevices': () => ({}),
	'uci.get': a => {
		const c = UCI[a.config];
		if (!c) return { values: {} };
		if (a.section) return { values: c[a.section] || {} };
		return { values: c };
	},
	'uci.changes': () => ({ changes: {} }),
	'uci.configs': () => ({ configs: Object.keys(UCI) }),
	/* the version file of this image's packages (router tile, #230); other files are empty */
	'file.read': a => ({ data: /^\/usr\/share\/travelwrt\/version\/[a-z0-9-]+\.version$/.test(String(a.path || '')) ? versions.plus + '\n' : '' }),
	'file.stat': () => ({ type: 'file', size: 0 }),
	'file.list': () => ({ entries: [] }),
	'file.exec': () => ({ code: 0, stdout: '', stderr: '' })
};

/* the ucode plugin of rpcd (#263) answers as the shell commands it stands for */
CALLS['travelwrt-state.vpn'] = CALLS['travelwrt.vpn'];
CALLS['travelwrt-state.uplink'] = CALLS['travelwrt-uplink.status'];
CALLS['travelwrt-state.clients'] = CALLS['travelwrt-tools.clients'];
CALLS['travelwrt-state.path'] = CALLS['travelwrt-tools.path'];

module.exports = {
	hostname, versions, UCI, clients, scan, board, info, now, CALLS,
	call(obj, method, args) {
		const f = CALLS[obj + '.' + method];
		return f ? f(args) : undefined;
	},
	list() {
		const out = {};
		for (const k of Object.keys(CALLS)) {
			const [o, m] = k.split('.');
			(out[o] = out[o] || {})[m] = {};
		}
		return out;
	}
};
