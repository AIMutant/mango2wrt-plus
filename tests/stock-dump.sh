#!/bin/sh
# scripts/stock-dump-files.py (docs/21): squashfs metadata runs with raw blocks, the split of
# inode and directory table, the newer of two UBI copies, and a squashfs image without its start.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
command -v python3 >/dev/null 2>&1 || { echo "skip stock-dump (python3 not installed)"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
if command -v mksquashfs >/dev/null 2>&1; then
	mkdir -p "$T/src/etc/init.d" "$T/src/usr/bin" "$T/src/d2" "$T/src/www/a/b"
	i=0; while [ $i -lt 300 ]; do i=$((i + 1)); echo "tool $i" > "$T/src/usr/bin/tool$i"; done
	# incompressible data first, so that the tables lie well behind the 4 KiB that the test cuts off
	for n in 1 2 3; do head -c 6000 /dev/urandom > "$T/src/etc/init.d/svc$n"; done
	touch "$T/src/d2/a" "$T/src/d2/b" "$T/src/d2/c" "$T/src/www/a/b/deep"
	ln -s /usr/bin/tool1 "$T/src/usr/bin/link1"
	mksquashfs "$T/src" "$T/img.sq" -comp xz -b 262144 -noappend -quiet >/dev/null 2>&1
	mksquashfs "$T/src" "$T/img-noD.sq" -comp xz -b 262144 -noappend -quiet -noD >/dev/null 2>&1
fi
python3 -I -B - "$ROOT/scripts/stock-dump-files.py" "$T" <<'PY'
import importlib.util, lzma, os, struct, sys
spec = importlib.util.spec_from_file_location('s', sys.argv[1]); s = importlib.util.module_from_spec(spec); spec.loader.exec_module(s)
T = sys.argv[2]; bad = []
def say(ok, what):
	print(('ok   ' if ok else 'FAIL ') + what)
	if not ok: bad.append(what)
def xzb(d): c = lzma.compress(d, format=lzma.FORMAT_XZ); return struct.pack('<H', len(c)) + c
def raw(d): return struct.pack('<H', 0x8000 | len(d)) + d
A, B, C = bytes(range(256)) * 32, b'raw block' * 100, b'Z' * 5000
r = s.metadata_runs(b'\xff' * 100 + xzb(A) + raw(B) + xzb(C) + b'\xff' * 50)
say(len(r) == 1 and [len(b[2]) for b in r[0]] == [8192, 900, 5000], 'a raw block inside a table stays in the run')
r = s.metadata_runs(b'\xff' * 100 + raw(B) + raw(B[:300]) + xzb(A) + xzb(C) + b'\xff' * 50)
say(len(r) == 1 and [len(b[2]) for b in r[0]] == [900, 300, 8192, 5000], 'raw blocks before the first packed one join the run')
PEB = 131072
def peb(lnum, sq, payload):
	b = bytearray(b'\xff' * PEB); b[0:4] = b'UBI#'; b[16:24] = struct.pack('>II', 2048, 4096)
	v = bytearray(64); v[0:4] = b'UBI!'; v[8:16] = struct.pack('>II', 1, lnum); v[24:32] = struct.pack('>Q', sq)
	b[2048:2112] = v; b[4096:4096 + len(payload)] = payload; return bytes(b)
vols, _ = s.ubi_volumes(peb(0, 20, b'NEW') + peb(0, 10, b'OLD'))
say(vols['1'][0][:3] == b'NEW', 'of two copies of a logical block the newer wins')
vols, _ = s.ubi_volumes(peb(0, 10, b'OLD') + peb(0, 20, b'NEW'))
say(vols['1'][0][:3] == b'NEW', 'also when the newer one comes last')
for name in ('img.sq', 'img-noD.sq'):
	p = os.path.join(T, name)
	if not os.path.exists(p):
		print('skip ' + name + ' (mksquashfs not installed)'); continue
	img = open(p, 'rb').read(); img = b'\xff' * 4096 + img[4096:]
	runs = [r for r in s.metadata_runs(img) if r]
	bs, n, paths = s.tree(max(runs, key=lambda r: sum(len(x) for _, _, x in r)))
	names = {q for q, _ in paths}
	say(n == len(paths) + 1 and {'/usr/bin/tool300', '/www/a/b/deep', '/d2/c', '/usr/bin/link1'} <= names,
		f'{name} without its first 4 KiB: every path ({len(paths)})')
# random data in front of the tables that happens to look like a raw block header (#212's CI)
p = os.path.join(T, 'img.sq')
if os.path.exists(p):
	img = open(p, 'rb').read(); img = b'\xff' * 4096 + img[4096:]
	runs = [r for r in s.metadata_runs(img) if r]
	run = max(runs, key=lambda r: sum(len(x) for _, _, x in r))
	q = next(b[0] for b in run if b[1] != len(b[2]))  # the first packed block: the real start
	fake = struct.pack('<H', 0x8000 | 100) + os.urandom(100)
	img = img[:q - len(fake)] + fake + img[q:]
	runs = [r for r in s.metadata_runs(img) if r]
	run = max(runs, key=lambda r: sum(len(x) for _, _, x in r))
	try:
		bs, n, paths = s.tree(run)
		say(run[0][0] < q and n == len(paths) + 1, 'a chance raw header in front of the tables is dropped again')
	except SystemExit as e:
		say(False, 'a chance raw header in front of the tables is dropped again (' + str(e) + ')')
sys.exit(1 if bad else 0)
PY
