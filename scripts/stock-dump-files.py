#!/usr/bin/env python3
"""List the files of GL.iNet's firmware from a dump of the Mango 2's NAND, even an incomplete one.

  python3 scripts/stock-dump-files.py GL-MG1300.mtd5-ubi.bin [OUT.txt]

What it does (docs/21-stock-firmware-analysis.md):
  - reads the UBI headers of the dump and puts the logical blocks of the volume "rootfs" in order;
  - looks for squashfs metadata blocks (xz) in it. squashfs keeps the inode and directory tables
    at the end of the image, so a dump that stops early often has the start of the volume missing
    and the tables still there;
  - parses the inode table (block size 256 KiB, else 128 KiB) up to where it ends, takes what
    follows as the directory table, and walks the tree from the root directory.
Output: one line per file, "<type> <size> <path>" (d directory, f file, l link, c device,
p pipe or socket), and a summary on stderr. It reads only the file system of the firmware:
nothing from the factory partition (MAC addresses, calibration, GL's device certificate and key)
and nothing from rootfs_data (the owner's settings). File contents are not recovered.
"""
import collections, lzma, math, re, struct, sys

PEB_MAGIC, VID_MAGIC, LAYOUT_VOL = b'UBI#', b'UBI!', 0x7fffefff


def ubi_volumes(dump):
    """{name: bytes} of the UBI volumes; missing logical blocks stay 0xff."""
    peb = 131072
    lebs, names, data_off = collections.defaultdict(dict), {}, None
    for i in range(len(dump) // peb):
        b = dump[i * peb:(i + 1) * peb]
        if b[:4] != PEB_MAGIC:
            continue
        vid_off, data_off = struct.unpack('>II', b[16:24])
        v = b[vid_off:vid_off + 64]
        if v[:4] != VID_MAGIC:
            continue
        vol, lnum = struct.unpack('>II', v[8:16])
        if vol == LAYOUT_VOL:
            for k in range(128):
                r = b[data_off + k * 172:data_off + (k + 1) * 172]
                if struct.unpack('>I', r[:4])[0]:
                    n = struct.unpack('>H', r[14:16])[0]
                    names[k] = r[16:16 + n].decode(errors='replace')
            continue
        lebs[vol][lnum] = b[data_off:]
    leb = peb - (data_off or 0)
    out = {}
    for vol, blocks in lebs.items():
        img = bytearray(b'\xff' * ((max(blocks) + 1) * leb))
        for n, data in blocks.items():
            img[n * leb:(n + 1) * leb] = data[:leb]
        out[names.get(vol, str(vol))] = (bytes(img), len(blocks))
    return out, names


def metadata_runs(img):
    """Runs of consecutive squashfs metadata blocks: [(disk offset, compressed length, data)]."""
    blocks = []
    for m in re.finditer(rb'\xfd7zXZ\x00', img):
        p = m.start() - 2
        clen = struct.unpack('<H', img[p:p + 2])[0] & 0x7fff
        try:
            blocks.append((p, clen, lzma.LZMADecompressor().decompress(img[p + 2:p + 2 + clen])))
        except lzma.LZMAError:
            pass
    runs, cur = [], []
    for b in blocks:
        if cur and cur[-1][0] + 2 + cur[-1][1] != b[0]:
            runs.append(cur)
            cur = []
        cur.append(b)
    if cur:
        runs.append(cur)
    return runs


def parse_inodes(buf, bs):
    """Parse the inode table until it stops making sense; (inodes, references, end)."""
    pos, inodes = 0, {}
    while pos + 16 <= len(buf):
        t, mode, _, _, _, num = struct.unpack_from('<HHHHII', buf, pos)
        start = pos
        pos += 16
        if t == 1:
            sb, _, fs, off, par = struct.unpack_from('<IIHHI', buf, pos); pos += 16
            e = dict(t='d', sb=sb, fs=fs, off=off, par=par)
        elif t == 8:
            _, fs, sb, par, ic, off, _ = struct.unpack_from('<IIIIHHI', buf, pos); pos += 24
            for _ in range(ic):
                pos += 12 + struct.unpack_from('<III', buf, pos)[2] + 1
            e = dict(t='d', sb=sb, fs=fs, off=off, par=par)
        elif t in (2, 9):
            if t == 2:
                _, frag, _, fs = struct.unpack_from('<IIII', buf, pos); pos += 16
            else:
                _, fs, _, _, frag, _, _ = struct.unpack_from('<QQQIIII', buf, pos); pos += 40
            pos += 4 * (fs // bs if frag != 0xffffffff else math.ceil(fs / bs))
            e = dict(t='f', size=fs)
        elif t in (3, 10):
            _, ts = struct.unpack_from('<II', buf, pos); pos += 8
            e = dict(t='l', tgt=buf[pos:pos + ts].decode(errors='replace')); pos += ts + (4 if t == 10 else 0)
        elif t in (4, 5, 11, 12):
            pos += 8 if t < 11 else 12; e = dict(t='c')
        elif t in (6, 7, 13, 14):
            pos += 4 if t < 13 else 8; e = dict(t='p')
        else:
            return inodes, start
        if t > 14 or pos > len(buf) or (e['t'] == 'd' and e['fs'] > 1 << 20):
            return inodes, start
        inodes[num] = e
    return inodes, pos


def tree(run):
    """Split one run into inode and directory table, return [(path, inode)]."""
    sizes = [len(x) for _, _, x in run]
    buf = b''.join(x for _, _, x in run)
    for bs in (262144, 131072):
        inodes, end = parse_inodes(buf, bs)
        # the directory table starts with a new metadata block
        starts = [sum(sizes[:i]) for i in range(len(sizes) + 1)]
        if inodes and end in starts and end < len(buf):
            break
    else:
        raise SystemExit('no inode table found that ends on a block boundary')
    split = starts.index(end)
    base = run[split][0]
    dmap, dbuf = {}, b''
    for p, _, x in run[split:]:
        dmap[p - base] = len(dbuf)
        dbuf += x
    root = next(n for n, e in inodes.items() if e['t'] == 'd' and e['par'] > max(inodes))

    def listing(e):
        pos = dmap[e['sb']] + e['off']
        end, out = pos + e['fs'] - 3, []
        while pos < end:
            cnt, _, base_ino = struct.unpack_from('<III', dbuf, pos); pos += 12
            for _ in range(cnt + 1):
                _, io, _, ns = struct.unpack_from('<HhHH', dbuf, pos); pos += 8
                out.append((dbuf[pos:pos + ns + 1].decode(errors='replace'), base_ino + io)); pos += ns + 1
        return out

    paths = []

    def walk(n, path):
        for name, child in listing(inodes[n]):
            e = inodes.get(child, {'t': '?'})
            paths.append((path + '/' + name, e))
            if e['t'] == 'd':
                walk(child, path + '/' + name)
    walk(root, '')
    return bs, len(inodes), paths


def main():
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    vols, names = ubi_volumes(open(sys.argv[1], 'rb').read())
    for k, n in sorted(names.items()):
        print(f'volume {k} {n}: {vols.get(n, (b"", 0))[1]} logical blocks in the dump', file=sys.stderr)
    img = vols.get('rootfs', (b'', 0))[0]
    runs = [r for r in metadata_runs(img) if len(r) > 2]
    if not runs:
        raise SystemExit('no squashfs metadata in the rootfs volume of this dump')
    bs, count, paths = tree(max(runs, key=len))
    out = open(sys.argv[2], 'w') if len(sys.argv) > 2 else sys.stdout
    for p, e in paths:
        extra = (' -> ' + e['tgt']) if e['t'] == 'l' else ''
        out.write(f"{e['t']} {e.get('size', '')} {p}{extra}\n")
    print(f'block size {bs}, {count} inodes, {len(paths)} paths', file=sys.stderr)


if __name__ == '__main__':
    main()
