"""Throw junk and forged frames at TempleOS. Runs INSIDE TempleNet, on the private network only.

  python3 net_flood.py CARD-ADDRESS [frames] [seconds] [address]

The frames are spread over the seconds. "address" is the one TempleOS has now.
"""
import os, random, socket, struct, sys, time

me = bytes.fromhex(open('/sys/class/net/eth0/address').read().strip().replace(':', ''))
to = bytes.fromhex(sys.argv[1].replace(':', '')); n = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
s = socket.socket(socket.AF_PACKET, socket.SOCK_RAW); s.bind(('eth0', 0)); R = random.Random(7)
peer, him, liar = bytes([10, 77, 0, 1]), socket.inet_aton(sys.argv[4] if len(sys.argv) > 4 else '10.77.0.2'), bytes.fromhex('02deadbeef00')
secs = float(sys.argv[3]) if len(sys.argv) > 3 else 0


def total(b):
    b += b'\0' * (len(b) % 2); t = sum(struct.unpack(f'!{len(b) // 2}H', b))
    while t > 65535: t = (t & 65535) + (t >> 16)
    return t ^ 65535


def fake_dns():
    """A perfectly formed answer saying test.temple is 10.77.0.66, with a guessed number and port."""
    q = b'\4test\6temple\0\0\1\0\1'
    d = struct.pack('!6H', R.randrange(65536), 0x8180, 1, 1, 0, 0) + q + b'\xc0\x0c\0\1\0\1\0\0\x0e\x10\0\4' + bytes([10, 77, 0, 66])
    u = struct.pack('!4H', 53, R.randrange(49152, 65536), 8 + len(d), 0) + d
    u = u[:6] + struct.pack('!H', total(peer + him + struct.pack('!HH', 17, len(u)) + u) or 65535) + u[8:]
    ip = struct.pack('!BBHHHBBH', 0x45, 0, 20 + len(u), 0, 0, 64, 17, 0) + peer + him
    return to + me + b'\x08\0' + ip[:10] + struct.pack('!H', total(ip)) + ip[12:] + u


kinds = [
    lambda: to + me + R.randbytes(R.randrange(2, 1500)),                                   # noise
    lambda: to + me + b'\x08\0\x45\0' + R.randbytes(R.randrange(20, 1400)),                # noise shaped like IP
    lambda: to + liar + struct.pack('!HHHBBH', 0x806, 1, 0x800, 6, 4, 2) + liar + peer + to + him,   # "10.77.0.1 is me": a lie
    lambda: b'\xff' * 6 + liar + struct.pack('!HHHBBH', 0x806, 1, 0x800, 6, 4, 1) + liar + peer + bytes(6) + him,  # the same lie, as a question
    lambda: to + me + b'\x08\x06' + R.randbytes(28),                                       # broken ARP
    fake_dns, fake_dns, fake_dns,
]
sent = 0; t = time.time()
for i in range(n):
    if secs and i % 50 == 0: time.sleep(max(0, t + secs * i / n - time.time()))
    try: s.send(kinds[i % len(kinds)]().ljust(60, b'\0')); sent += 1
    except OSError: time.sleep(.001)
print(f'{sent} frames in {time.time() - t:.1f} s')
