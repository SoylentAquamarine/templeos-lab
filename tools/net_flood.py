"""Throw junk and forged frames at TempleOS. Runs INSIDE TempleNet, on the private network only.

  python3 net_flood.py CARD-ADDRESS [frames]
"""
import os, random, socket, struct, sys, time

me = bytes.fromhex(open('/sys/class/net/eth0/address').read().strip().replace(':', ''))
to = bytes.fromhex(sys.argv[1].replace(':', '')); n = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
s = socket.socket(socket.AF_PACKET, socket.SOCK_RAW); s.bind(('eth0', 0)); R = random.Random(7)
peer, him, liar = bytes([10, 77, 0, 1]), bytes([10, 77, 0, 2]), bytes.fromhex('02deadbeef00')
kinds = [
    lambda: to + me + R.randbytes(R.randrange(2, 1500)),                                   # noise
    lambda: to + me + b'\x08\0\x45\0' + R.randbytes(R.randrange(20, 1400)),                # noise shaped like IP
    lambda: to + liar + struct.pack('!HHHBBH', 0x806, 1, 0x800, 6, 4, 2) + liar + peer + to + him,   # "10.77.0.1 is me": a lie
    lambda: b'\xff' * 6 + liar + struct.pack('!HHHBBH', 0x806, 1, 0x800, 6, 4, 1) + liar + peer + bytes(6) + him,  # the same lie, as a question
    lambda: to + me + b'\x08\x06' + R.randbytes(28),                                       # broken ARP
]
sent = 0; t = time.time()
for i in range(n):
    try: s.send(kinds[i % len(kinds)]().ljust(60, b'\0')); sent += 1
    except OSError: time.sleep(.001)
print(f'{sent} frames in {time.time() - t:.1f} s')
