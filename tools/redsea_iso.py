#!/usr/bin/env python3
"""Build or list RedSea disc images, the only CD format TempleOS reads.

  redsea_iso.py build OUT.ISO SOURCE_DIR
  redsea_iso.py list IMAGE.ISO

Layout follows Adam/Opt/Boot/DskISORedSea.HC and Doc/RedSea.DD in the TempleOS source.
The images are data discs. They do not boot.
"""
import datetime, os, struct, sys

BLK, START = 512, 88          # RedSea area starts at block 88
DIR, CONTIG, COMPRESSED = 0x10, 0x800, 0x400
ENTRY = struct.Struct("<H38sqqIi")   # attr, name, first block, size, time, date


def cdate(ts):
    d = datetime.datetime.fromtimestamp(ts)
    ticks = (d.hour * 3600 + d.minute * 60 + d.second) * 49710
    return ticks & 0xFFFFFFFF, d.date().toordinal() + 364


def entry(attr, name, blk, size, ts):
    raw = name.encode("ascii")
    if len(raw) > 37:
        raise SystemExit(f"name too long for TempleOS (37 max): {name}")
    return ENTRY.pack(attr, raw, blk, size, *cdate(ts))


def blocks(n):
    return max(1, -(-n // BLK))


def scan(path):
    out = []
    for n in sorted(os.listdir(path)):
        if n.startswith("."):
            continue
        p = os.path.join(path, n)
        if os.path.isdir(p):
            out.append([n, p, scan(p)])
        elif os.path.isfile(p):
            out.append([n, p, None])
    return out


def build(out, src):
    tree = scan(src)

    def count(items):
        t = blocks((len(items) + 3) * 64)
        for _, p, sub in items:
            t += count(sub) if sub is not None else blocks(os.path.getsize(p))
        return t

    data = count(tree)
    bitmap = 1
    while bitmap * BLK * 8 < data + bitmap + 1:
        bitmap += 1
    root = START + 1 + bitmap
    total = -(-(root + data) // 4) * 4
    img = bytearray(total * BLK)
    nxt = [root]

    def alloc(n):
        b = nxt[0]
        nxt[0] += n
        return b

    def write_dir(items, me, parent, name, ts):
        size = blocks((len(items) + 3) * 64) * BLK
        body = entry(DIR | CONTIG, name, me, size, ts) + entry(DIR | CONTIG, "..", parent, 0, ts)
        for n, p, sub in items:
            t = os.path.getmtime(p)
            if sub is not None:
                sz = blocks((len(sub) + 3) * 64) * BLK
                b = alloc(sz // BLK)
                write_dir(sub, b, me, n, t)
                body += entry(DIR | CONTIG, n, b, sz, t)
            else:
                content = open(p, "rb").read()
                b = alloc(blocks(len(content)))
                img[b * BLK:b * BLK + len(content)] = content
                attr = CONTIG | (COMPRESSED if n.upper().endswith(".Z") else 0)
                body += entry(attr, n, b, len(content), t)
        img[me * BLK:me * BLK + len(body)] = body

    size = blocks((len(tree) + 3) * 64)
    write_dir(tree, alloc(size), root, ".", os.path.getmtime(src))

    boot = struct.pack("<3sB4xqqqqq", b"", 0x88, START, total - START, root, bitmap, 0x54454D50)
    img[START * BLK:START * BLK + len(boot)] = boot
    img[START * BLK + 510:START * BLK + 512] = b"\x55\xaa"
    used = nxt[0] - START - bitmap      # bit 0 is the first block after the bitmap offset
    for i in range(used):
        img[(START + 1) * BLK + i // 8] |= 1 << (i % 8)

    both16 = lambda v: struct.pack("<H", v) + struct.pack(">H", v)
    both32 = lambda v: struct.pack("<I", v) + struct.pack(">I", v)
    # Field offsets are those of CISOPriDesc in 5.03. Discs made by some older versions put
    # the root and publisher 4 bytes later, and 5.03 cannot read them.
    for sector, kind in ((16, 1), (18, 2)):
        d = bytearray(2048)
        d[0:7] = bytes([kind]) + b"CD001\x01"
        d[80:88] = both32(total // 4)
        d[120:132] = both16(1) + both16(1) + both16(2048)
        d[152:160] = both32(root)
        d[314:329] = b"TempleOS RedSea"
        d[877] = 1
        img[sector * 2048:sector * 2048 + 2048] = d
    # ISOInit in DskCDDVD.HC needs a boot record here, even on a disc that does not boot.
    img[17 * 2048:17 * 2048 + 7] = b"\x00CD001\x01"
    img[19 * 2048:19 * 2048 + 7] = b"\xffCD001\x01"
    open(out, "wb").write(img)


def walk(img, blk, path=""):
    pos, end = blk * BLK, blk * BLK + ENTRY.unpack_from(img, blk * BLK)[3]
    i = 0
    while pos < end:
        attr, name, b, size, _, _ = ENTRY.unpack_from(img, pos)
        name = name.split(b"\0")[0].decode("latin1")
        if not name:
            break
        if i >= 2 and not attr & 0x100:
            yield path + name, attr, b, size
            if attr & DIR:
                yield from walk(img, b, path + name + "/")
        pos += 64
        i += 1


def listing(path):
    img = open(path, "rb").read()
    sig, off, sects, root, bm = struct.unpack_from("<3xB4xqqqq", img, START * BLK)
    print(f"signature {sig:#x} start {off} blocks {sects} root {root} bitmap {bm}")
    for name, attr, b, size in walk(img, root):
        print(f"{attr:#06x} {b:7} {size:9} {name}")


if len(sys.argv) == 4 and sys.argv[1] == "build":
    build(sys.argv[2], sys.argv[3])
elif len(sys.argv) == 3 and sys.argv[1] == "list":
    listing(sys.argv[2])
else:
    raise SystemExit(__doc__)
