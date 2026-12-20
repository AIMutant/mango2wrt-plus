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
    lebs, seqs, names, data_off = collections.defaultdict(dict), {}, {}, None
    for i in range(len(dump) // peb):
        b = dump[i * peb:(i + 1) * peb]
        if b[:4] != PEB_MAGIC:
            continue
        vid_off, data_off = struct.unpack('>II', b[16:24])
        v = b[vid_off:vid_off + 64]
        if v[:4] != VID_MAGIC:
            continue
        vol, lnum = struct.unpack('>II', v[8:16])
        sqnum = struct.unpack('>Q', v[24:32])[0]
        if vol == LAYOUT_VOL:
            for k in range(128):
                r = b[data_off + k * 172:data_off + (k + 1) * 172]
                if struct.unpack('>I', r[:4])[0]:
                    n = struct.unpack('>H', r[14:16])[0]
                    names[k] = r[16:16 + n].decode(errors='replace')
            continue
        # two copies of one logical block (wear levelling, an interrupted change): the newer wins
        if seqs.get((vol, lnum), -1) < sqnum:
            seqs[(vol, lnum)] = sqnum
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
    """Runs of consecutive squashfs metadata blocks: [(disk offset, stored length, data)].

    A metadata block is a 2-byte header and up to 8 KiB of data, xz-packed, or stored raw (bit
    0x8000) when packing would not make it smaller. A run starts at an xz block and follows the
    headers from there, so raw blocks inside a table are kept."""
    def block(p):
        if p + 2 > len(img):
            return None
        hdr = struct.unpack('<H', img[p:p + 2])[0]
        n = hdr & 0x7fff
        if not 0 < n <= 8194 or p + 2 + n > len(img):
            return None
        if hdr & 0x8000:
            return (p, n, img[p + 2:p + 2 + n]) if n <= 8192 else None
        try:
            x = lzma.LZMADecompressor().decompress(img[p + 2:p + 2 + n])
        except lzma.LZMAError:
            return None
        return (p, n, x) if 0 < len(x) <= 8192 else None
    runs, seen = [], set()
    for m in re.finditer(rb'\xfd7zXZ\x00', img):
        p = m.start() - 2
        if p in seen:
            continue
        run, b = [], block(p)
        while b:
            run.append(b)
            seen.add(b[0])
            b = block(b[0] + 2 + b[1])
        # raw blocks right before it (a table stored unpacked): their header length ends where the run starts
        while run:
            q = next((q for q in range(max(0, run[0][0] - 8194), run[0][0] - 2)
                      if struct.unpack('<H', img[q:q + 2])[0] == 0x8000 | (run[0][0] - q - 2)), None)
            if q is None:
                break
            run.insert(0, (q, run[0][0] - q - 2, img[q + 2:run[0][0]]))
        if run:
            runs.append(run)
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
    """Split one run into inode and directory table, return (block size, inodes, [(path, inode)]).

    The split is not guessed from where inode parsing stops (the start of a directory table can
    parse as an inode): every block boundary is tried, and the one whose inode table parses to its
    end and whose directories all resolve to a complete tree wins."""
    # raw blocks found in front of the run may be chance matches of a header in other data: the
    # run is also tried without them (a raw block stores as many bytes as it holds)
    lead = 0
    while lead < len(run) - 1 and run[lead][1] == len(run[lead][2]):
        lead += 1
    for first in range(lead + 1):
        part = run[first:]
        sizes = [len(x) for _, _, x in part]
        starts = [sum(sizes[:i]) for i in range(len(sizes) + 1)]
        buf = b''.join(x for _, _, x in part)
        for bs in (262144, 131072):
            for split in range(1, len(part)):
                try:
                    result = try_split(part, buf[:starts[split]], split, bs)
                except (struct.error, KeyError, UnicodeError, RecursionError, StopIteration, ValueError):
                    continue
                if result:
                    return (bs,) + result
    raise SystemExit('no split into inode and directory table gives a complete tree')


def try_split(run, ibuf, split, bs):
    inodes, end = parse_inodes(ibuf, bs)
    if not inodes or end != len(ibuf) or len(inodes) < 2:
        return None
    if sorted(inodes) != list(range(1, len(inodes) + 1)):
        return None
    base = run[split][0]
    dmap, dbuf = {}, b''
    for p, _, x in run[split:]:
        dmap[p - base] = len(dbuf)
        dbuf += x
    roots = [n for n, e in inodes.items() if e['t'] == 'd' and e['par'] > len(inodes)]
    if len(roots) != 1:
        return None

    def listing(e):
        pos = dmap[e['sb']] + e['off']
        end, out = pos + e['fs'] - 3, []
        while pos < end:
            cnt, _, base_ino = struct.unpack_from('<III', dbuf, pos); pos += 12
            for _ in range(cnt + 1):
                _, io, _, ns = struct.unpack_from('<HhHH', dbuf, pos); pos += 8
                out.append((dbuf[pos:pos + ns + 1].decode(), base_ino + io)); pos += ns + 1
        return out

    paths = []

    def walk(n, path, depth=0):
        if depth > 64:
            raise ValueError('loop')
        for name, child in listing(inodes[n]):
            e = inodes[child]
            paths.append((path + '/' + name, e))
            if e['t'] == 'd':
                walk(child, path + '/' + name, depth + 1)
    walk(roots[0], '')
    # every inode but the root is reached exactly once (hard links aside)
    if len(paths) < len(inodes) - 1:
        return None
    return len(inodes), paths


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
