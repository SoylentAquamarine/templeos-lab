#!/usr/bin/env python3
"""Drive letters, and which partition is C: python3 -B tools/tests/letters_vm.py IMAGE [OLD_IMAGE] [copies] [hybrid] [lost]

copies: two disks with the same numbers, started from either. hybrid: the data partition is in the old table too, on SATA
and NVMe. lost: once the kernel runs, the first block of its partition can't be read. Without these words and with an
OLD_IMAGE, the letters after an update:

The newer loader tells the kernel which GPT partition is C. Nobody's D may become another letter by that. Three SATA disks:
C, data, another system's EFI partition (FAT32), more data and a Linux; an EFI partition and data; data with an old
partition table. Started with OLD_IMAGE (from before), with IMAGE's kernel under OLD_IMAGE's loader, and with IMAGE.
"""
import hashlib
import re
import shutil
import socket
import struct
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import beside_vm as bv  # noqa: E402

W = ROOT / "build/letters"
bv.WORK, bv.BIG, bv.SMALL, bv.VARS = W, W / "first.raw", W / "second.raw", W / "vars.fd"
THIRD = W / "third.raw"
run, say, tool, GIB = bv.run, bv.say, bv.tool, bv.GIB
BASIC = "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7"
SHOW = ('I64 l;CDrv *d;U8 *w,*b;for (l=\'C\';l<=\'S\';l++) {d=Let2Drv(l,FALSE);if (d) {w=MStrPrint("%c:/WHO.TXT",l);'
        'if (FileFind(w)) {b=FileRead(w);"LET %c %s\\n",l,b;} else "LET %c other\\n",l;}}')


def disk(path, size, parts):
    with open(path, "wb") as f:
        f.truncate(size)
    run("sfdisk", "-q", path, data="\n".join(["label: gpt"] + [", ".join(([f"size={s >> 9}"] if s else []) + [f"type={k}"]) for _, k, s in parts]).encode())
    for n, (name, kind, _) in enumerate(parts, 1):
        p = tool.Disk(path).parts[n]
        if kind == tool.LINUX:
            run("mke2fs", "-q", "-t", "ext4", "-E", f"offset={p['start'] * 512}", path, f"{p['size'] // 2}k")
        else:
            fat(path, p["start"], p["size"], name)


def fat(path, start, size, name):
    run("mkfs.fat", "-F", "32", "-R", "32", f"--offset={start}", path, size // 2)
    run("mcopy", "-i", f"{path}@@{start * 512}", "-", "::/WHO.TXT", data=name.encode())


def files(image, folder, tag=b"SATA"):
    tool.fetch(tool.source_of(image), folder)
    for p in Path(folder).rglob("Kernel*.BIN.C"):
        p.write_bytes(re.sub(tool.TAG + b"(?:USB!|SATA|NVME)", tool.TAG + tag, p.read_bytes()))
    (folder / "etc/ssh").mkdir(parents=True, exist_ok=True)
    (folder / "etc/ssh/Keys.HC").write_bytes(KEYS)


def letters(name, folder, loader):
    disk(bv.BIG, 6 * GIB, [("C", BASIC, 3 * GIB), ("data", BASIC, GIB // 2), ("efi", tool.ESP, GIB // 2), ("more", BASIC, GIB // 2), ("linux", tool.LINUX, None)])
    disk(bv.SMALL, 2 * GIB, [("efi2", tool.ESP, GIB // 2), ("two", BASIC, None)])
    with open(THIRD, "wb") as f:
        f.truncate(GIB)
    run("sfdisk", "-q", THIRD, data=b"label: dos\nstart=2048, type=c\n")
    fat(THIRD, 2048, (GIB >> 9) - 2048, "three")
    d = tool.Disk(bv.BIG)
    run("mcopy", "-s", "-m", "-b", "-i", d.fat(1), *sorted(folder.iterdir()), "::/")
    run("mcopy", "-o", "-i", d.fat(1), loader / "EFI/BOOT/BOOTX64.EFI", "::/EFI/BOOT/BOOTX64.EFI")
    shutil.copyfile(bv.FW / "OVMF_VARS.4m.fd", bv.VARS)
    bv.set_var("Boot00C0", bv.option("CalicOS", d, 1, "\\EFI\\BOOT\\BOOTX64.EFI"))
    bv.set_var("BootNext", b"\xC0\0")
    port = bv.free_port()
    with bv.Vm(port, extra=("-drive", f"id=t,if=none,format=raw,cache=unsafe,file={THIRD}", "-device", "ide-hd,drive=t,bus=ide.3")) as vm:
        if not say(bv.up(vm, port), f"{name}: it starts", vm.text()[-500:]):
            vm.evidence(name.split()[0])
            return {}
        res = dict((w, x) for x, w in re.findall(r"LET (\w) (\w+)", bv.ssh(port, SHOW)))
    print("     " + ", ".join(f"{x} {w}" for w, x in sorted(res.items(), key=lambda i: i[1])), flush=True)
    return res


def fill(path, folder, parts):
    disk(path, sum(p[2] for p in parts) + GIB // 4, parts)
    run("mcopy", "-s", "-m", "-b", "-i", tool.Disk(path).fat(1), *sorted(folder.iterdir()), "::/")


def first_start(path, before=b""):
    """The firmware starts C's loader once. before: the path to its disk, or only the partition's number."""
    shutil.copyfile(bv.FW / "OVMF_VARS.4m.fd", bv.VARS)
    o = bytearray(bv.option("CalicOS", tool.Disk(path), 1, "\\EFI\\BOOT\\BOOTX64.EFI"))
    at = 6 + len(bv.wide("CalicOS"))
    o[at:at] = before
    struct.pack_into("<H", o, 4, struct.unpack_from("<H", o, 4)[0] + len(before))
    bv.set_var("Boot00C0", bytes(o))
    bv.set_var("BootNext", b"\xC0\0")


def who(name, extra=()):
    port = bv.free_port()
    with bv.Vm(port, extra=extra) as vm:
        if not say(bv.up(vm, port, 120), f"{name}: it starts", vm.text()[-500:]):
            vm.evidence(name.split()[0])
            return {}
        res = {w: x for x, w in re.findall(r"LET (\w) (\w+)", bv.ssh(port, SHOW))}
    print("     " + ", ".join(f"{x} {w}" for w, x in sorted(res.items(), key=lambda i: i[1])), flush=True)
    return res


def copies(new):
    fill(bv.BIG, new, [("one", BASIC, 2 * GIB), ("data", BASIC, GIB // 2)])
    shutil.copyfile(bv.BIG, bv.SMALL)
    run("mcopy", "-o", "-i", tool.Disk(bv.SMALL).fat(1), "-", "::/WHO.TXT", data=b"two")
    for port, want in ((2, "two"), (0, "one")):
        sata = bytes.fromhex("02010c00d041030a00000000 01010600021f") + struct.pack("<BBHHHH", 3, 18, 10, port, 0xFFFF, 0)
        first_start(bv.BIG, sata)
        got = who(f"copies, started from disk {want}")
        say(got.get(want) == "C", f"C is disk {want}", got)


def hybrid(new, nvme):
    for kind, folder in (("SATA", new), ("NVMe", nvme)):
        at = W / "hybrid.raw"
        fill(at, folder, [("C", BASIC, 2 * GIB), ("data", BASIC, GIB // 2)])
        first_start(at)
        p = tool.Disk(at).parts
        with open(at, "r+b") as f:
            f.seek(446)
            f.write(struct.pack("<B3sB3sII", 0, b"\xfe\xff\xff", 0x0C, b"\xfe\xff\xff", p[2]["start"], p[2]["size"])
                    + struct.pack("<B3sB3sII", 0, b"\xfe\xff\xff", 0xEE, b"\xfe\xff\xff", 1, p[1]["start"] - 1) + bytes(32))
        for x in (bv.BIG, bv.SMALL):
            with open(x, "wb") as f:
                f.truncate(1 << 20)
        if kind == "SATA":
            at.replace(bv.BIG)
            got = who("hybrid table, SATA")
        else:
            got = who("hybrid table, NVMe", ("-drive", f"id=n,if=none,format=raw,cache=unsafe,file={at}", "-device", "nvme,drive=n,serial=n"))
        say(got.get("C") == "C" and got.get("data") == "D", f"{kind}: C is the partition it was started from, the other one is D", got)


class Nbd(threading.Thread):
    """A disk over a socket. Once bad is a block's number, reading it is an error."""
    def __init__(self, path):
        super().__init__(daemon=True)
        self.disk, self.bad, self.hits = open(path, "r+b"), None, 0
        self.size = path.stat().st_size
        self.at = W / "nbd.sock"
        self.at.unlink(missing_ok=True)
        self.s = socket.socket(socket.AF_UNIX)
        self.s.bind(str(self.at))
        self.s.listen()
        self.start()

    def run(self):
        while True:
            c, _ = self.s.accept()
            try:
                self.serve(c)
            except (EOFError, OSError):
                c.close()

    def serve(self, c):
        def take(n):
            b = b""
            while len(b) < n:
                x = c.recv(n - len(b))
                if not x:
                    raise EOFError
                b += x
            return b
        c.sendall(b"NBDMAGIC" + b"IHAVEOPT" + struct.pack(">H", 1))     # fixed newstyle
        take(4)
        while True:
            _, option, n = struct.unpack(">8sII", take(16))
            data = take(n)
            reply = lambda kind, b=b"": c.sendall(struct.pack(">QIII", 0x3E889045565A9, option, kind, len(b)) + b)  # noqa: E731
            if option == 1:                                             # EXPORT_NAME
                c.sendall(struct.pack(">QH", self.size, 5) + bytes(124))
                break
            if option in (6, 7):                                        # INFO, GO
                reply(3, struct.pack(">HQH", 0, self.size, 5))          # has flags, can flush
                reply(1)
                if option == 7:
                    break
            elif option == 2:
                return
            else:
                reply(1 << 31 | 1)
        del data
        while True:
            _, _, kind, handle, at, n = struct.unpack(">IHHQQI", take(28))
            if kind == 2:
                return
            data = take(n) if kind == 1 else b""
            bad = kind == 0 and self.bad is not None and at <= self.bad * 512 < at + n
            self.hits += bad
            self.disk.seek(at)
            if kind == 1:
                self.disk.write(data)
            elif kind == 3:
                self.disk.flush()
            c.sendall(struct.pack(">IIQ", 0x67446698, 5 * bad, handle) + (self.disk.read(n) if kind == 0 and not bad else b""))


def lost(new):
    """What is on the data partition must stay as it is: with the watchdog, the start writes a file to C at once."""
    from tools.tests.efi_m6 import Gdb, spin
    (new / "STARTUP.TXT").write_bytes(b"watchdog\n")
    at = W / "lost.raw"
    fill(at, new, [("C", BASIC, 2 * GIB), ("data", BASIC, GIB // 2)])
    first_start(at)
    p = tool.Disk(at).parts
    with open(bv.SMALL, "wb") as f:
        f.truncate(1 << 20)
    entry = spin((new / "Kernel.BIN.C").read_bytes(), b"K")[1]

    def data():
        with open(at, "rb") as f:
            f.seek(p[2]["start"] * 512)
            return hashlib.sha256(f.read(p[2]["size"] * 512)).hexdigest()
    was, server, big = data(), Nbd(at), bv.BIG
    bv.BIG = f"nbd+unix:///?socket={server.at}"
    (W / "gdb").unlink(missing_ok=True)
    try:
        with bv.Vm(bv.free_port(), extra=("-gdb", f"unix:{W}/gdb,server=on,wait=off", "-S")) as vm:
            for _ in range(60):
                if (W / "gdb").exists():
                    break
                time.sleep(.5)
            gdb = Gdb(W / "gdb")
            gdb.s.settimeout(150)
            gdb.run_to(0x7C20 + entry)
            server.bad = p[1]["start"]
            gdb.close()
            vm.tell("cont")
            vm.wait(60, lambda: False)
            vm.screen("lost")
    finally:
        bv.BIG = big
        for name in ("nbd.sock", "gdb"):  # fleet can't copy a socket back
            (W / name).unlink(missing_ok=True)
    server.disk.flush()
    say(server.hits > 0, f"lost: the kernel couldn't read its partition ({server.hits} times)")
    say(data() == was, "lost: the other partition is as it was")
    dots = (W / "lost.ppm").read_bytes()[-1280 * 800 * 3:]
    say(dots[:3] == bytes(3) and dots.count(b"\xff" * 3) > 500, "lost: text on the screen, not the start-up picture")


def main():
    global KEYS
    words = {"copies", "hybrid", "lost"}
    images = [Path(x).resolve() for x in sys.argv[1:] if x not in words]
    parts = [x for x in sys.argv[1:] if x in words]
    if not images or len(images) < 2 and not parts:      # "all passed" without a test, builds 13 to 14
        sys.exit("nothing to test: name an OLD_IMAGE, or copies, hybrid or lost")
    shutil.rmtree(W, ignore_errors=True)
    (W / "keys").mkdir(parents=True)
    KEYS = bv.keys_file(W / "keys")
    files(images[0], W / "new")
    if len(images) > 1:
        files(images[1], W / "old")
        update()
    if "copies" in parts:
        copies(W / "new")
    if "hybrid" in parts:
        files(images[0], W / "nvme", b"NVME")
        hybrid(W / "new", W / "nvme")
    if "lost" in parts:
        lost(W / "new")
    print(f"{len(bv.FAILED)} failed" if bv.FAILED else "all passed")
    return bool(bv.FAILED)


def update():
    was = letters("before", W / "old", W / "old")
    half = letters("new kernel, old loader", W / "new", W / "old")
    now = letters("new", W / "new", W / "new")
    say(was.get("C") == "C" and was.get("data") == "D" and len(was) >= 6, "before: C and D as expected", was)
    for name in ("C", "data", "more", "two", "three"):
        say(was.get(name) == half.get(name) == now.get(name) and name in was, f"{name} keeps its letter", (was.get(name), half.get(name), now.get(name)))
    say("efi" not in now and "efi2" not in now and not {was.get("efi"), was.get("efi2")} & set(now.values()),
        "other systems' EFI partitions have no letter now, and nobody has their old ones", now)


if __name__ == "__main__":
    sys.exit(main())
