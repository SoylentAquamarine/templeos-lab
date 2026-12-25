#!/usr/bin/env python3
"""Make test packets for the TempleOS network code, with the right answer for each.

  net_vectors.py OUT.BIN [count]

check() is a second, separate version of the rules in network/NetPkt.HC, written from the
standards (RFC 768, 791, 792, 826, 1071, 9293). TempleOS must agree with it on every field.
When a rule changes, change both. Record layout and hash are described in NetTest.HC.
"""
import random, struct, sys

R = random.Random(20261225)          # fixed, so every run makes the same packets
OK, SIZE, ETH, KIND, ARP, IPHDR, IPLEN, IPSUM, FRAG, ADDR, PROTO, L4LEN, L4SUM, PORT, FLAGS, OPT = range(16)
FIELDS = ('reason eth_dst eth_src eth_type arp_op arp_src_mac arp_src_ip arp_dst_ip ip_src ip_dst ip_proto src_port dst_port '
          'seq ack flags win mss no_sum icmp_type icmp_code data_len data_off icmp_rest').split()


def csum(b):
    b = bytes(b) + b'\0' * (len(b) % 2)
    s = sum(struct.unpack(f'!{len(b) // 2}H', b))
    while s > 0xffff: s = (s & 0xffff) + (s >> 16)
    return s ^ 0xffff


# ---------- the second checker ----------
def one(ip): return ip >> 24 not in (0, 127) and ip >> 24 < 224


def check(f):
    """Returns (reason, fields)."""
    if not 14 <= len(f) <= 1514: return SIZE, {}
    d = dict(eth_dst=int.from_bytes(f[:6], 'big'), eth_src=int.from_bytes(f[6:12], 'big'), eth_type=f[12] << 8 | f[13])
    if f[6] & 1 or not d['eth_src'] or not d['eth_dst'] or (f[0] & 1 and f[:6] != b'\xff' * 6): return ETH, {}
    b = f[14:]
    if d['eth_type'] == 0x806:
        if len(b) < 28: return ARP, {}
        ht, pt, hl, pl, op, sm, si, _, ti = struct.unpack('!HHBBH6sI6sI', b[:28])
        if (ht, pt, hl, pl) != (1, 0x800, 6, 4) or op not in (1, 2) or sm != f[6:12] or not one(si) or not one(ti): return ARP, {}
        return OK, d | dict(arp_op=op, arp_src_mac=int.from_bytes(sm, 'big'), arp_src_ip=si, arp_dst_ip=ti)
    if d['eth_type'] != 0x800: return KIND, {}
    if len(b) < 20: return IPLEN, {}
    vl, _, total, _, frag, ttl, proto, _, src, dst = struct.unpack('!BBHHHBBHII', b[:20])
    if vl != 0x45 or ttl == 0: return IPHDR, {}
    if not 20 <= total <= len(b): return IPLEN, {}
    if csum(b[:20]): return IPSUM, {}
    if frag not in (0, 0x4000): return FRAG, {}
    if not one(src) or src == dst or not (one(dst) or (dst == 0xffffffff and proto == 17)): return ADDR, {}
    d |= dict(ip_src=src, ip_dst=dst, ip_proto=proto)
    s = b[20:total]; pseudo = b[12:20] + struct.pack('!HH', proto, len(s)); off = 34
    if proto == 1:
        if len(s) < 8: return L4LEN, {}
        if csum(s): return L4SUM, {}
        d |= dict(icmp_type=s[0], icmp_code=s[1], icmp_rest=int.from_bytes(s[4:8], 'big')); h = 8
    elif proto == 17:
        if len(s) < 8 or s[4] << 8 | s[5] != len(s): return L4LEN, {}
        sp, dp, _, c = struct.unpack('!4H', s[:8])
        if c and csum(pseudo + s): return L4SUM, {}
        if 0 in (sp, dp): return PORT, {}
        d |= dict(src_port=sp, dst_port=dp, no_sum=int(c == 0)); h = 8
    elif proto == 6:
        if len(s) < 20: return L4LEN, {}
        sp, dp, seq, ack, o, fl, win, _, _ = struct.unpack('!HHIIBBHHH', s[:20]); h = o // 16 * 4; fl %= 64
        if not 20 <= h <= len(s): return L4LEN, {}
        if csum(pseudo + s): return L4SUM, {}
        if 0 in (sp, dp): return PORT, {}
        fin, syn, rst, ackf = fl & 1, fl & 2, fl & 4, fl & 16
        if not (syn or rst or ackf) or (syn and fin) or (syn and rst) or (fin and rst): return FLAGS, {}
        o = s[20:h]; mss = 0
        while o and o[0]:
            if o[0] == 1: o = o[1:]; continue
            if len(o) < 2 or not 2 <= o[1] <= len(o) or (o[0] == 2 and o[1] != 4): return OPT, {}
            if o[0] == 2 and syn: mss = o[2] << 8 | o[3]
            o = o[o[1]:]
        d |= dict(src_port=sp, dst_port=dp, seq=seq, ack=ack, flags=fl, win=win, mss=mss)
    else: return PROTO, {}
    return OK, d | dict(data_len=len(s) - h, data_off=off + h)


def hashed(reason, d):
    h = 0x1234567
    for k in FIELDS: h = ((h ^ (reason if k == 'reason' else d.get(k, 0))) * 0x100000001B3) % 2 ** 64
    return h


# ---------- making packets ----------
def rb(n): return R.randbytes(n)
def ip4(): return struct.pack('!I', R.choice([0x0A000001, 0x0A00000F, 0xC0A80102, 0x08080808, R.getrandbits(32), R.getrandbits(32)]))
def mac(): return bytes([R.randrange(256) & 0xfe]) + rb(5)


def tcp_opts():
    o = b''
    for _ in range(R.randrange(4)):
        o += R.choice([b'\x01', b'\x02\x04' + rb(2), b'\x03\x03\x07', b'\x04\x02', b'\x08\x0a' + rb(8), bytes([R.randrange(256), R.randrange(8)]) + rb(R.randrange(4))])
    if R.random() < .2: o += b'\0' + rb(2)
    o = o[:40]; return o + (b'\x01' if R.random() < .5 else b'\0') * (-len(o) % 4)


def seal(f):
    """Put correct checksums in, as far as the lengths allow."""
    f = bytearray(f)
    if len(f) < 34 or f[12:14] != b'\x08\0': return bytes(f)
    f[24:26] = b'\0\0'; f[24:26] = struct.pack('!H', csum(f[14:34]))
    end = min(len(f), 14 + (f[16] << 8 | f[17])); s = f[34:end]; at = {1: 2, 6: 16, 17: 6}.get(f[23])
    if at is None or len(s) < at + 2: return bytes(f)
    s[at:at + 2] = b'\0\0'; ps = b'' if f[23] == 1 else bytes(f[26:34]) + struct.pack('!HH', f[23], len(s))
    c = csum(ps + s) or (0xffff if f[23] == 17 else 0); s[at:at + 2] = struct.pack('!H', c); f[34:end] = s
    return bytes(f)


def good():
    kind = R.choice(['arp', 'udp', 'udp', 'tcp', 'tcp', 'tcp', 'icmp']); sm = mac(); dm = R.choice([mac(), b'\xff' * 6]) if kind in ('arp', 'udp') else mac()
    if kind == 'arp':
        f = dm + sm + b'\x08\x06' + struct.pack('!HHBBH', 1, 0x800, 6, 4, R.choice([1, 2])) + sm + ip4() + mac() + ip4()
        return f + bytes(R.choice([0, 18]))
    data = rb(R.choice([0, 0, 1, 2, 7, 64, R.randrange(1400), 1440])); port = lambda: R.choice([53, 67, 68, 80, 443, R.randrange(1, 65536)])
    if kind == 'udp': data = data[:1472]; s = struct.pack('!4H', port(), port(), 8 + len(data), 0) + data; pr = 17
    elif kind == 'icmp': s = bytes([R.choice([0, 3, 5, 8, 11, R.randrange(256)]), R.randrange(16), 0, 0]) + rb(4) + data; pr = 1
    else:
        o = tcp_opts(); fl = R.choice([2, 0x12, 0x10, 0x18, 0x11, 4, 0x14, 0x30, R.randrange(256)]); data = data[:1460 - len(o)]
        s = struct.pack('!HHIIBBHHH', port(), port(), R.getrandbits(32), R.getrandbits(32), (20 + len(o)) // 4 << 4, fl, R.randrange(65536), 0, R.randrange(9)) + o + data; pr = 6
    dst = b'\xff' * 4 if pr == 17 and R.random() < .1 else ip4()
    f = dm + sm + b'\x08\0' + struct.pack('!BBHHHBBH', 0x45, R.randrange(256), 20 + len(s), R.randrange(65536), R.choice([0, 0x4000]), R.randrange(1, 256), pr, 0) + ip4() + dst + s
    f = seal(f + bytes(max(0, R.choice([0, 60]) - len(f))))
    if pr == 17 and R.random() < .1: f = f[:40] + b'\0\0' + f[42:]
    return f


def damaged():
    f = bytearray(good())
    for _ in range(R.randrange(1, 4)):
        w = R.randrange(7)
        if w == 0: f = f[:R.randrange(len(f) + 1)]
        elif w == 1 and f: f[R.randrange(len(f))] = R.randrange(256)
        elif w == 2 and f: f[R.randrange(min(54, len(f)))] = R.choice([0, 1, 0x7f, 0x80, 0xff, R.randrange(256)])
        elif w == 3 and len(f) > 18: f[16:18] = struct.pack('!H', R.choice([0, 19, 20, 21, 27, 28, 40, len(f) - 15, len(f) - 14, len(f) - 13, 65535]) & 0xffff)
        elif w == 4 and len(f) > 47: f[46] = R.randrange(16) << 4
        elif w == 5 and len(f) > 40: f[38:40] = struct.pack('!H', R.choice([0, 7, 8, 9, len(f) - 34, 65535]))
        elif w == 6: f += rb(R.randrange(40))
    f = bytes(f); return seal(f) if R.random() < .75 else f


def edges():
    """Exact limits, where mistakes like to hide."""
    base = good()
    while check(base)[0] != OK or base[23] != 6 or len(base) < 80: base = good()
    yield from (base[:n] for n in range(80))
    yield from (seal(base[:n]) for n in range(80))
    yield bytes(1514); yield bytes(1515); yield base[:14] + bytes(1501)
    for fl in range(64): yield seal(base[:47] + bytes([fl]) + base[48:])
    for n in range(16): yield seal(base[:46] + bytes([n << 4]) + base[47:])
    for t in range(256): yield seal(base[:26] + bytes([t]) + base[27:]); yield seal(base[:30] + bytes([t]) + base[31:])


if __name__ == '__main__':
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 20000; tally = [0] * 16; out = bytearray(); total = 0
    pk = list(edges()); pk += [good() if i % 3 == 0 else damaged() for i in range(n)]
    for f in pk:
        if len(f) > 1600: f = f[:1600]
        r, d = check(f); tally[r] += 1; total += 1; out += struct.pack('<HHQ', len(f), r, hashed(r, d)) + f
    open(sys.argv[1], 'wb').write(out)
    print(f'{total} packets, {len(out)} bytes. Accepted {tally[0]}. Refused, by reason 1 to 15: {tally[1:]}')
