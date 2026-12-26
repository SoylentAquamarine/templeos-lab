"""The Linux side of the TCP tests. Runs INSIDE TempleNet, on the private network only.

  7001  reads "N\\n", sends N bytes          7002  reads "N\\n" and N bytes, answers O or X
  7003  like 7002, but reads very slowly     7004  accepts, then breaks the connection off
  8080  one web page that tries to fool the TempleOS screen
  python3 net_tcp_server.py rst SECONDS      forge resets and SYNs for every open connection
"""
import os, random, socket, struct, sys, threading, time

HOST = '10.77.0.1'
BLOCK = bytes((i * 7 + (i >> 8) * 13 + 5) & 255 for i in range(65536))


def data(at, n):
    """Bytes at..at+n of the test file. Must match TtByte() in NetTCPTest.HC."""
    out = bytearray()
    while n:
        k = min(n, 65536 - at % 65536); hi = (at >> 16) * (65536 * 7 + 256 * 13 + 31) & 255
        b = BLOCK[at % 65536:at % 65536 + k]; out += bytes((x + hi) & 255 for x in b) if hi else b; at += k; n -= k
    return bytes(out)


def number(c):
    s = b''
    while not s.endswith(b'\n'):
        d = c.recv(1)
        if not d: raise EOFError
        s += d
    return int(s)


def give(c):
    n = number(c); at = 0
    while at < n: k = min(65536, n - at); c.sendall(data(at, k)); at += k


def take(c, slow=False):
    n = number(c); at = 0; ok = True
    if slow: time.sleep(4)
    while at < n:
        d = c.recv(2000 if slow else 65536)
        if not d: return
        ok &= d == data(at, len(d)); at += len(d)
        if slow and random.random() < .3: time.sleep(.05)
    c.sendall(b'O' if ok else b'X')


def cut(c):
    time.sleep(.2); c.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))


def web(c):
    c.recv(4096)
    page = ('Plain text costs $5 and 100%s.\n$MA-X+PU,"Click me",LM="Beep;\\n"$\n$FG,4$Is this red?$FG$\n'
            '$$$ $$MA$$ $\n%d %n \x07\x1b[31m \x00 after a zero\n').encode()
    c.sendall(b'HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\n\r\n' + page)


def serve(port, fn, buf=None):
    s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    if buf: s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, buf)
    s.bind((HOST, port)); s.listen(20)

    def one(c):
        try: fn(c)
        except (OSError, EOFError, ValueError): pass
        finally: c.close()
    while True: threading.Thread(target=one, args=(s.accept()[0],), daemon=True).start()


def rst(secs):
    def csum(b):
        b += b'\0' * (len(b) % 2); t = sum(struct.unpack(f'!{len(b) // 2}H', b))
        while t > 65535: t = (t & 65535) + (t >> 16)
        return t ^ 65535
    raw = socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_RAW); end = time.time() + secs; n = 0; seen = set()
    while time.time() < end:
        todo = []
        for l in open('/proc/net/tcp').read().splitlines()[1:]:
            f = l.split(); (la, lp), (ra, rp) = (x.split(':') for x in f[1:3])
            if f[3] == '01': todo.append((int(la, 16).to_bytes(4, 'little'), int(lp, 16), int(ra, 16).to_bytes(4, 'little'), int(rp, 16)))
        if not todo: time.sleep(.05); continue
        for _ in range(500):
            la, lp, ra, rp = random.choice(todo); seen.add(rp)
            t = struct.pack('!HHIIBBHHH', lp, rp, random.getrandbits(32), random.getrandbits(32), 0x50, random.choice([4, 4, 0x14, 2, 0x12, 0x11]), 1000, 0, 0)
            t = t[:16] + struct.pack('!H', csum(la + ra + struct.pack('!HH', 6, 20) + t)) + t[18:]
            raw.sendto(struct.pack('!BBHHHBBH', 0x45, 0, 40, 0, 0, 64, 6, 0) + la + ra + t, (socket.inet_ntoa(ra), 0)); n += 1
        time.sleep(.02)
    print(f'{n} forged segments for {len(seen)} connections')


if __name__ == '__main__':
    if sys.argv[1:2] == ['rst']: rst(float(sys.argv[2])); sys.exit()
    for a in ((7001, give), (7002, take), (7003, lambda c: take(c, True), 4096), (7004, cut), (8080, web)): threading.Thread(target=serve, args=a, daemon=True).start()
    while True: time.sleep(3600)
