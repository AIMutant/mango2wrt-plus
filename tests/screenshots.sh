#!/bin/sh
# The screenshot harness (scripts/screenshots) and its pictures (docs/20-screens.md, #175):
# the stand-in data is made up (documentation addresses and names, locally administered MACs),
# every picture the docs show exists, and no picture lies around unused.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAIL=0
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1"; FAIL=1; }
H=$ROOT/scripts/screenshots

for f in run.sh server.js mock.js shoot.js shots.json menu.json tour.py; do
	[ -f "$H/$f" ] && ok "exists $f" || fail "exists $f"
done
if command -v node >/dev/null 2>&1; then
	for f in server.js mock.js shoot.js; do
		node --check "$H/$f" 2>/dev/null && ok "node syntax $f" || fail "node syntax $f"
	done
fi
sh -n "$H/run.sh" && ok "sh syntax run.sh" || fail "sh syntax run.sh"

python3 - "$ROOT" <<'PY'
import json, os, re, sys
root = sys.argv[1]
h = os.path.join(root, 'scripts/screenshots')
bad = []
def say(ok, what):
	print(('ok   ' if ok else 'FAIL ') + what)
	if not ok: bad.append(what)

data = {f: open(os.path.join(h, f), encoding='utf-8').read() for f in ('mock.js', 'shots.json', 'menu.json', 'server.js')}
for f in ('shots.json', 'menu.json'):
	try: json.loads(data[f]); say(True, f + ' parses')
	except ValueError as e: say(False, f'{f} parses: {e}')

# IPv4: documentation ranges (RFC 5737), the router's own LAN and guest ranges, the VPN example,
# loopback, masks and the default route
allowed4 = ('192.0.2.', '198.51.100.', '203.0.113.', '10.20.30.', '192.168.8.', '192.168.9.',
	'127.0.0.', '0.0.0.0', '255.255.')
for f, s in data.items():
	ips = sorted(set(re.findall(r'(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?![\d.])', s)))
	odd = [i for i in ips if not i.startswith(allowed4)]
	say(not odd, f'{f}: IPv4 addresses made up' + (f' ({" ".join(odd)})' if odd else ''))
	v6 = sorted(set(m for m in re.findall(r'\b[0-9a-f]{1,4}(?::[0-9a-f]{0,4}){2,7}\b', s, re.I)
		if not re.fullmatch(r'(?:[0-9a-f]{2}:){5}[0-9a-f]{2}', m, re.I) and ':' in m and not m.startswith(('2001:db8', 'fe80', 'fd'))))
	v6 = [m for m in v6 if re.search(r'[0-9a-f]{3,4}:', m, re.I)]
	say(not v6, f'{f}: IPv6 addresses made up' + (f' ({" ".join(v6)})' if v6 else ''))
	macs = sorted(set(m.lower() for m in re.findall(r'\b(?:[0-9a-f]{2}:){5}[0-9a-f]{2}\b', s, re.I)))
	odd = [m for m in macs if not m.startswith('02:00:00:00:')]
	say(not odd, f'{f}: MAC addresses made up' + (f' ({" ".join(odd)})' if odd else ''))

# host names in the stand-in data: only example domains (RFC 2606)
tld = r'(?:com|net|org|info|io|de|at|ch|eu|uk|fr|nl|it|es|local|lan|home|box|internal|cloud|dev|app)'
names = sorted(set(re.findall(r'\b(?:[a-z0-9-]+\.)+' + tld + r'\b', data['mock.js'], re.I)))
ubus = ('travelwrt', 'system.', 'luci', 'uci.', 'file.', 'iwinfo.', 'network.', 'session.', 'gl-upgrade.')
odd = [n for n in names if not n.startswith(ubus) and not re.search(r'(^|\.)example\.(com|net|org)$', n, re.I)]
say(not odd, 'mock.js: host names are example domains' + (f' ({" ".join(odd)})' if odd else ''))

# pictures: every one the docs show exists, every one in screens is shown somewhere
docs = [os.path.join(root, 'README.md')] + [os.path.join(root, 'docs', f) for f in os.listdir(os.path.join(root, 'docs')) if f.endswith('.md')]
used = set()
for d in docs:
	used |= set(re.findall(r'images/screens/([A-Za-z0-9._-]+\.png)', open(d, encoding='utf-8').read()))
screens = os.path.join(root, 'docs/images/screens')
have = set(f for f in os.listdir(screens) if f.endswith('.png')) if os.path.isdir(screens) else set()
say(used <= have, 'every picture the docs show exists' + (f' (missing {" ".join(sorted(used - have))})' if used - have else ''))
say(have <= used, 'every picture is shown in the docs' + (f' (unused {" ".join(sorted(have - used))})' if have - used else ''))
shots = json.loads(data['shots.json'])
ids = [s['id'] for s in shots]
say(len(ids) == len(set(ids)), 'shot ids unique')
want = set(i + '.png' for i in ids) | set(s['id'] + '-marked.png' for s in shots if s.get('marks'))
say(have <= want, 'every picture comes from shots.json' + (f' ({" ".join(sorted(have - want))})' if have - want else ''))
page = open(os.path.join(root, 'docs/20-screens.md'), encoding='utf-8').read()
nomark = [s['id'] for s in shots if s.get('marks') and f'images/screens/{s["id"]}-marked.png' not in page]
say(not nomark, 'every marked picture is explained on 20-screens.md' + (f' ({" ".join(nomark)})' if nomark else ''))
for s in shots:
	if s.get('marks'):
		n = [m[0] for m in s['marks']]
		say(n == list(range(1, len(n) + 1)), f'marks of {s["id"]} are 1..{len(n)}')
sys.exit(1 if bad else 0)
PY
[ $? = 0 ] || FAIL=1
exit $FAIL
