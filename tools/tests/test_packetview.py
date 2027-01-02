"""Sample PCAP files and checks for the Packet Viewer and PcapLoad.

python3 tools/tests/test_packetview.py            host checks of the samples and the reference
python3 tools/tests/test_packetview.py --files D  also write the samples and PvTest.HC into D

The guest code is Calico C and only runs inside CalicOS. So this file holds what the right
answers are, and makes PvTest.HC, a program for ring 3 that asks the guest code the same
questions. packetview_vm.py runs it.
"""
import struct
import sys
import tempfile
import unittest
from pathlib import Path

ME, PEER, ALL = bytes.fromhex("525400123456"), bytes.fromhex("525500000002"), b"\xff" * 6
IP_ME, IP_PEER, IP_DNS = "10.0.2.15", "10.0.2.2", "10.0.2.3"
# Everything a document would act on. All of it must show up as plain characters.
EVIL = (b'$LK,"click",A="MN:Reboot"$ $MA,"x",LM="Reboot;\\n"$ $$ $FG,4$red$FG$ '
        b'$SY,-9$up $SX,9$right %s %n $CL$ \x05$')


def ip(text):
    return bytes(int(x) for x in text.split("."))


def checksum(data):
    data += b"\0" * (len(data) & 1)
    s = sum(struct.unpack("!%dH" % (len(data) // 2), data))
    while s >> 16:
        s = (s & 0xFFFF) + (s >> 16)
    return s ^ 0xFFFF


def eth(dst, src, kind, body):
    return dst + src + struct.pack("!H", kind) + body


def ipv4(proto, src, dst, body, dmac=PEER, smac=ME):
    head = struct.pack("!BBHHHBBH", 0x45, 0, 20 + len(body), 1, 0x4000, 64, proto, 0) + ip(src) + ip(dst)
    head = head[:10] + struct.pack("!H", checksum(head)) + head[12:]
    return eth(dmac, smac, 0x0800, head + body)


def pseudo(proto, src, dst, body):
    return ip(src) + ip(dst) + struct.pack("!BBH", 0, proto, len(body))


def udp(src, sport, dst, dport, data, **kw):
    body = struct.pack("!HHHH", sport, dport, 8 + len(data), 0) + data
    c = checksum(pseudo(17, src, dst, body) + body) or 0xFFFF
    return ipv4(17, src, dst, body[:6] + struct.pack("!H", c) + data, **kw)


def tcp(src, sport, dst, dport, flags, data=b"", **kw):
    body = struct.pack("!HHIIBBHHH", sport, dport, 1000, 2000 if flags & 16 else 0, 0x50, flags, 8192, 0, 0) + data
    c = checksum(pseudo(6, src, dst, body) + body)
    return ipv4(6, src, dst, body[:16] + struct.pack("!H", c) + body[18:], **kw)


def icmp(src, dst, kind, **kw):
    body = struct.pack("!BBHHH", kind, 0, 0, 7, 1) + b"abcdefgh" * 4
    return ipv4(1, src, dst, body[:2] + struct.pack("!H", checksum(body)) + body[4:], **kw)


def arp(op, smac, sip, tip, dmac):
    body = struct.pack("!HHBBH", 1, 0x0800, 6, 4, op) + smac + ip(sip) + b"\0" * 6 + ip(tip)
    return eth(dmac, smac, 0x0806, body + b"\0" * 18)


def dns(reply):
    q = b"\x07example\x03org\0\0\x01\0\x01"
    return struct.pack("!HHHHHH", 0xBEEF, 0x8180 if reply else 0x0100, 1, 0, 0, 0) + q


def sample():
    back = dict(dmac=ME, smac=PEER)
    return [
        arp(1, ME, IP_ME, IP_PEER, ALL),
        arp(2, PEER, IP_PEER, IP_ME, ME),
        icmp(IP_ME, IP_PEER, 8),
        icmp(IP_PEER, IP_ME, 0, **back),
        udp(IP_ME, 40000, IP_DNS, 53, dns(False)),
        udp(IP_DNS, 53, IP_ME, 40000, dns(True), **back),
        tcp(IP_ME, 40001, IP_PEER, 80, 0x02),
        tcp(IP_PEER, 80, IP_ME, 40001, 0x12, **back),
        tcp(IP_ME, 40001, IP_PEER, 80, 0x18, b"GET / HTTP/1.0\r\n\r\n"),
        udp(IP_ME, 40002, IP_PEER, 9999, EVIL),
        eth(bytes.fromhex("01005e000001"), PEER, 0x0800, b"\0" * 46),   # group address: refused
        eth(ME, PEER, 0x88CC, b"$SY,-9$ $LK" + b"\0" * 40),             # unknown type: refused
        b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a",                    # shorter than Ethernet
    ]


def pcap(frames, order="<", magic=0xA1B2C3D4, link=1, times=None):
    out = struct.pack(order + "IHHIIII", magic, 2, 4, 0, 0, 65535, link)
    for i, f in enumerate(frames):
        sec, frac = times[i] if times else (1798600000 + i // 4, (i % 4) * 250000)
        out += struct.pack(order + "IIII", sec, frac, len(f), len(f)) + f
    return out


def load(data, most=512):
    """Reference for PcapLoad: (loaded, frames, cut, more, message is non-empty)."""
    if len(data) > 0x1000000 or len(data) < 24:
        return False, 0, 0, False, True
    order = ">" if data[:4] in (b"\xa1\xb2\xc3\xd4", b"\xa1\xb2\x3c\x4d") else "<"
    magic = struct.unpack_from(order + "I", data)[0]
    if magic not in (0xA1B2C3D4, 0xA1B23C4D) or struct.unpack_from(order + "I", data, 20)[0] & 0xFFFF != 1:
        return False, 0, 0, False, True
    div = 1000 if magic == 0xA1B23C4D else 1
    pos, n, cut = 24, 0, 0
    while pos < len(data):
        if n >= most:
            return True, n, cut, True, False
        if len(data) - pos < 16:
            return True, n, cut, False, True
        _, frac, size, _ = struct.unpack_from(order + "IIII", data, pos)
        if size <= 0 or size > len(data) - pos - 16 or frac // div >= 1000000:
            return True, n, cut, False, True
        cut += size > 2048
        n += 1
        pos += 16 + size
    return True, n, cut, False, False


def files():
    frames = sample()
    good = pcap(frames)
    big = [udp(IP_ME, 1000, IP_PEER, 2000, bytes(2500))]
    many = [udp(IP_ME, 1000 + i, IP_PEER, 2000, b"n%d" % i) for i in range(600)]
    head = pcap([])
    return {
        "sample.pcap": good,
        "swapped.pcap": pcap(frames, ">"),
        "nano.pcap": pcap(frames, "<", 0xA1B23C4D, times=[(5, 123456789)] * len(frames)),
        "cutoff.pcap": good[:-5],                       # last record short
        "header.pcap": good + b"\x01\x02\x03",          # record header short
        "hugelen.pcap": head + struct.pack("<IIII", 1, 0, 0xFFFFFFF0, 0xFFFFFFF0) + b"x" * 40,
        "zerolen.pcap": pcap(frames[:2]) + struct.pack("<IIII", 1, 0, 0, 0) + b"x" * 40,
        "badtime.pcap": head + struct.pack("<IIII", 1, 1000000, 14, 14) + frames[0][:14],
        "empty.pcap": head,
        "short.pcap": head[:10],
        "junk.pcap": b"This is not a capture. $$LK" * 8,
        "rawip.pcap": pcap(frames[:1], link=101),
        "big.pcap": pcap(big),
        "many.pcap": pcap(many),
    }


# Filter text, and what PvFilterSet must make of it: (protocol, host, port) or None for an error.
FILTERS = [
    ("", (0, 0, 0)), ("arp", (0x806, 0, 0)), ("  UDP   port 53 ", (17, 0, 53)),
    ("tcp host 10.0.2.2 80", (6, 0x0A000202, 80)), ("dns", (53, 0, 0)), ("10.0.2.15", (0, 0x0A00020F, 0)),
    ("65535", (0, 0, 65535)), ("ip icmp", None), ("host", None), ("port", None), ("port 0", None),
    ("port 65536", None), ("port 80x", None), ("host 10.0.2", None), ("host port", None),
    ("80 443", None), ("10.0.0.1 10.0.0.2", None), ("bogus", None), ("tcp.port==80", None),
    ("$$LK", None), ("1234567", None),
]


def guest():
    """A program for ring 3, beside the viewer's sources. Its files: NAME.pcap in its own folder"""
    out = ['//Made by tools/tests/test_packetview.py', '#include "PktRd"', '#include "NetPkt"', '#include "CapLib"',
           '#include "PktView"', "I64 pt_fail=0;",
           "U0 PtSay(Bool ok,U8 *what)",
           "{",
           '  U8 *s="FAIL";',
           '  if (ok) s="PASS"; else pt_fail++;',
           '  "%s %s\\n",s,what;',
           "}",
           "U0 PtLoad(U8 *name,Bool res,I64 count,I64 cut,Bool more,Bool msg)",
           "{",
           "  CCapFrame *f=MAlloc(PV_MAX*sizeof(CCapFrame));",
           "  CPcapInfo i;",
           "  I64 size;",
           "  U8 *b=FileRead(name,&size);",
           "  PtSay(b && PcapParse(b,size,f,PV_MAX,&i)==res && i.count==count && i.cut==cut &&",
           "	i.more==more && ToBool(*i.msg)==msg,name);",
           "  Free(b);",
           "  Free(f);",
           "}",
           "U0 PtFilter(U8 *text,Bool ok,I64 kind,I64 host,I64 port)",
           "{",
           "  CPktView *w=CAlloc(sizeof(CPktView));",
           "  Bool res=PvFilterSet(w,text);",
           "  PtSay(res==ok && w->kind==kind && w->host==host && w->port==port,text);",
           "  Free(w);",
           "}"]
    for name, data in files().items():
        res, n, cut, more, msg = load(data)
        out.append('PtLoad("%s",%d,%d,%d,%d,%d);' % (name, res, n, cut, more, msg))
    for text, want in FILTERS:
        kind, host, port = want or (0, 0, 0)
        out.append('PtFilter("%s",%d,%d,%d,%d);' % (text.replace("$", "$$"), want is not None, kind, host, port))
    out += ['"DONE %d failed\\n",pt_fail;', ""]
    return "\n".join(out)


class PacketViewTest(unittest.TestCase):
    def test_samples(self):
        f = files()
        n = len(sample())
        for name in ("sample.pcap", "swapped.pcap", "nano.pcap"):
            self.assertEqual(load(f[name]), (True, n, 0, False, False), name)
        self.assertEqual(load(f["cutoff.pcap"]), (True, n - 1, 0, False, True))
        self.assertEqual(load(f["header.pcap"]), (True, n, 0, False, True))
        self.assertEqual(load(f["zerolen.pcap"]), (True, 2, 0, False, True))
        self.assertEqual(load(f["many.pcap"]), (True, 512, 0, True, False))
        self.assertEqual(load(f["big.pcap"]), (True, 1, 1, False, False))
        for name in ("short.pcap", "junk.pcap", "rawip.pcap"):
            self.assertFalse(load(f[name])[0], name)

    def test_checksums(self):
        for f in sample()[2:10]:
            self.assertEqual(checksum(f[14:34]), 0)
            proto, body = f[23], f[34:]
            extra = b"" if proto == 1 else f[26:34] + struct.pack("!BBH", 0, proto, len(body))
            self.assertEqual(checksum(extra + body), 0)


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--files":
        d = Path(sys.argv[2])
        d.mkdir(parents=True, exist_ok=True)
        for name, data in files().items():
            (d / name).write_bytes(data)
        (d / "PvTest.HC").write_text(guest())
        print("written to", d)
        sys.argv = sys.argv[:1]
    unittest.main()
