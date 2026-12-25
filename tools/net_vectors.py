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
        if (ht, pt, hl, pl) != (1, 0x800, 6, 4) or op not in (1, 2) or sm != f[6:12] or not (one(si) or (si == 0 and op == 1)) or not (one(ti) or (ti == 0 and op == 2)): return ARP, {}
        return OK, d | dict(arp_op=op, arp_src_mac=int.from_bytes(sm, 'big'), arp_src_ip=si, arp_dst_ip=ti)
    if d['eth_type'] != 0x800: return KIND, {}
    if len(b) < 20: return IPLEN, {}
    vl, _, total, _, frag, ttl, proto, _, src, dst = struct.unpack('!BBHHHBBHII', b[:20])
    if vl != 0x45 or ttl == 0: return IPHDR, {}
    if not 20 <= total <= len(b): return IPLEN, {}
    if csum(b[:20]): return IPSUM, {}
    if frag not in (0, 0x4000): return FRAG, {}
    if not (one(src) or (src == 0 and dst == 0xffffffff and proto == 17)) or src == dst or not (one(dst) or (dst == 0xffffffff and proto == 17)): return ADDR, {}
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
def ip4(): return struct.pack('!I', R.choice([0x0A000001, 0x0A00000F, 0xC0A80102, 0x08080808, 0, R.getrandbits(32), R.getrandbits(32)]))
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


# ---------- DHCP and DNS messages ----------
def check_dhcp(m):
    """RFC 2131, 2132. Returns the fields, or None."""
    if len(m) < 240 or m[0:3] != b'\2\1\6' or m[236:240] != b'\x63\x82\x53\x63': return None
    o = m[240:]; got = {}
    while True:
        if not o: return None                     # no end mark
        if o[0] == 255: break
        if o[0] == 0: o = o[1:]; continue
        if len(o) < 2 or len(o) < 2 + o[1]: return None
        c, v = o[0], o[2:2 + o[1]]; o = o[2 + len(v):]
        if {53: len(v) != 1, 1: len(v) != 4, 51: len(v) != 4, 54: len(v) != 4, 3: len(v) % 4 or not v, 6: len(v) % 4 or not v}.get(c): return None
        got[c] = v
    n = lambda c, i=0: int.from_bytes(got.get(c, b'')[i:i + 4], 'big')
    if not 1 <= n(53) <= 8: return None
    return [n(53), int.from_bytes(m[4:8], 'big'), int.from_bytes(m[28:34], 'big'), int.from_bytes(m[16:20], 'big'), n(54), n(1), n(3), n(6), n(6, 4), n(51)]


NAME, ID = 'www.test.temple', 0x1234
class Bad(Exception): pass


def dns_name(m, at):
    """RFC 1035 section 4.1.4. Returns (name, position after it). Jumps must go back, further each time."""
    parts, after, limit = [], None, at
    while True:
        if at >= len(m): raise Bad
        c = m[at]
        if c == 0: at += 1; break
        if c >= 0xc0:
            if at + 1 >= len(m): raise Bad
            to = (c & 63) << 8 | m[at + 1]; after = after or at + 2
            if to >= limit: raise Bad
            limit = at = to; continue
        if c > 63 or at + 1 + c > len(m): raise Bad
        parts.append(m[at + 1:at + 1 + c].decode('latin1').lower()); at += 1 + c
        if not all(ch in 'abcdefghijklmnopqrstuvwxyz0123456789-_' for ch in parts[-1]) or len('.'.join(parts)) > 253: raise Bad
    return '.'.join(parts), after or at


def check_dns(m):
    """Returns [code, ip, ttl]. Codes as DNSR_ in NetDNS.HC."""
    try:
        if len(m) < 12: raise Bad
        i, fl, qd, an = struct.unpack('!4H', m[:8])
        if i != ID or not fl & 0x8000 or fl & 0x7800: return [1, 0, 0]
        if qd != 1: raise Bad
        name, at = dns_name(m, 12)
        if at + 4 > len(m): raise Bad
        if name != NAME or m[at:at + 4] != b'\0\1\0\1': return [1, 0, 0]
        if fl & 15 == 3: return [3, 0, 0]
        if fl & 0x20f: return [5, 0, 0]
        if an > 64: raise Bad
        at += 4; want = NAME; low = 0xffffffff; alias = 0
        for _ in range(an):
            name, at = dns_name(m, at)
            if at + 10 > len(m): raise Bad
            k, cl, ttl, n = struct.unpack('!HHIH', m[at:at + 10]); at += 10
            if at + n > len(m): raise Bad
            if cl == 1 and name == want:
                if k == 1:
                    ip = int.from_bytes(m[at:at + 4], 'big')
                    if n != 4 or not one(ip): raise Bad
                    return [0, ip, min(low, ttl)]
                if k == 5:
                    want, e = dns_name(m, at); alias += 1; low = min(low, ttl)
                    if e != at + n or alias > 8: raise Bad
            at += n
        return [4, 0, 0]
    except Bad: return [2, 0, 0]


def good_dhcp():
    o = [bytes([53, 1, R.choice([2, 5, 6, 5, 2, R.randrange(10)])])]
    o += R.sample([b'\x36\4' + ip4(), b'\x33\4' + rb(4), b'\1\4\xff\xff\xff\0', b'\3\4' + ip4(), b'\3\x08' + ip4() * 2, b'\6\4' + ip4(), b'\6\x0c' + rb(12), b'\x0c\5hello', b'\0', b'\x0f\0'], R.randrange(8))
    return b'\2\1\6\0' + rb(4) + bytes(8) + ip4() + bytes(8) + mac() + bytes(202) + b'\x63\x82\x53\x63' + b''.join(o) + b'\xff' + bytes(R.randrange(30))


def good_dns():
    enc = lambda n: b''.join(bytes([len(p)]) + p.encode() for p in n.split('.')) + b'\0'
    q = enc(NAME if R.random() < .9 else 'other.temple'); m = b'\x12\x34' + struct.pack('!5H', 0x8180 | R.choice([0] * 12 + [2, 3, 5, 0x200]), 1, 0, 0, 0) + q + b'\0\1\0\1'
    at, n, chain = 12, 0, R.randrange(4)
    if R.random() < .05: chain = 10
    for i in range(chain):                            # aliases, some written with jumps
        d = R.choice([b'\1' + bytes([97 + i]) + b'\xc0\x10', enc(f'c{i}.example')]); ptr = struct.pack('!H', 0xc000 | at)
        head = ptr + struct.pack('!HHIH', 5, 1, R.randrange(100000), len(d)); at = len(m) + len(head); m += head + d; n += 1
    for _ in range(R.randrange(4)):
        k = R.choice([1, 1, 1, 28, 16]); d = {1: ip4(), 28: rb(16), 16: b'\3abc'}[k]
        m += R.choice([struct.pack('!H', 0xc000 | at)] * 5 + [enc('nobody.temple')]) + struct.pack('!HHIH', k, R.choice([1] * 9 + [3]), R.choice([0, 60, 86400, R.getrandbits(32)]), len(d)) + d; n += 1
    return m[:6] + struct.pack('!H', n) + m[8:]


def tricks_dns():
    """Old attacks: names that jump in circles, forward, outside, or never end."""
    h = b'\x12\x34\x81\x80\0\1\0\1\0\0\0\0'; q = b'\3www\4test\6temple\0\0\1\0\1'; t = b'\0\1\0\1\0\0\0\x3c\0\4\x0a\x4d\0\1'
    for j in range(0, 80): yield h + q + bytes([0xc0, j]) + t                 # a jump to every place
    for j in range(0xc1, 0x100): yield h + q + bytes([j, 0xff]) + t           # far outside
    for c in range(256): yield h + q + bytes([c]) + b'a' * 70 + b'\0' + t     # every length byte
    for c in range(256): yield h + q + b'\1' + bytes([c]) + b'\0' + t         # every character
    yield h + (b'\x3f' + b'a' * 63) * 20 + b'\0' + t
    yield h + b'\3www' * 100
    for n in range(len(h + q + t) + 3): yield (h + q + b'\xc0\x0c' + t)[:n]


def hurt(m):
    m = bytearray(m)
    for _ in range(R.randrange(1, 4)):
        w = R.randrange(4)
        if w == 0: m = m[:R.randrange(len(m) + 1)]
        elif m: m[R.randrange(len(m)) if w < 3 or len(m) < 241 else R.randrange(236, len(m))] = R.choice([0, 1, 4, 0xc0, 0xff, R.randrange(256)])
    return bytes(m)


def messages(n):
    """Record: U16 size, U16 kind (1 DHCP, 2 DNS), I64 expected hash, bytes. Returns (bytes, summary)."""
    out = bytearray(); tally = [0] * 8; todo = [(2, m) for m in tricks_dns()]
    for i in range(n):
        k = 1 + i % 2; m = good_dhcp() if k == 1 else good_dns(); todo.append((k, m if i % 5 < 2 else hurt(m)))
    for k, m in todo:
        r = ([1] + check_dhcp(m) if check_dhcp(m) else [0] * 11) if k == 1 else check_dns(m) + [0] * 8
        tally[r[0] + 6 if k == 1 else r[0]] += 1
        h = 0x1234567
        for v in r: h = ((h ^ v) * 0x100000001B3) % 2 ** 64
        out += struct.pack('<HHQ', len(m), k, h) + m
    return out, f'{len(todo)} messages. DNS by code 0 to 5: {tally[:6]}. DHCP refused, accepted: {tally[6:]}'


if __name__ == '__main__':
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 20000; tally = [0] * 16; out = bytearray(); total = 0
    pk = list(edges()); pk += [good() if i % 3 == 0 else damaged() for i in range(n)]
    for f in pk:
        if len(f) > 1600: f = f[:1600]
        r, d = check(f); tally[r] += 1; total += 1; out += struct.pack('<HHQ', len(f), r, hashed(r, d)) + f
    open(sys.argv[1], 'wb').write(out)
    print(f'{total} packets, {len(out)} bytes. Accepted {tally[0]}. Refused, by reason 1 to 15: {tally[1:]}')
    out, text = messages(n); open(sys.argv[1].replace('.BIN', '2.BIN'), 'wb').write(out); print(text)
