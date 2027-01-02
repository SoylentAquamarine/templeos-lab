#!/usr/bin/env python3
"""Put CalicOS beside a Linux, on a partition of its own. Runs on that Linux. Nothing is erased.

    install_beside_linux.py install SOURCE --disk /dev/sda [--size 20G] [--shrink 1]   says what it would do
    ... the same with --yes                                                            does it
    install_beside_linux.py start --disk /dev/sda [--yes]    the next start, and only that one, is CalicOS
    install_beside_linux.py logs --disk /dev/sda FOLDER      copies what CalicOS wrote about its starts
    install_beside_linux.py renew SOURCE --disk /dev/sda [--yes]   another build, on the partition that is there
    install_beside_linux.py remove --disk /dev/sda [--grow] [--yes]    takes it away again

SOURCE: a CalicOS image (calicos-REV.raw), or another disk of this computer with a CalicOS on it:
then everything moves along, settings and files too. DISK: any disk with a GPT, also the
one Linux is on, as long as it has room. --shrink N makes the ext4 partition N of it smaller, which
must not be in use. An image file as DISK is for tests, and needs no root.

What changes on the disk: one new partition, named CalicOS, with its own loader in
\\EFI\\BOOT on itself, and with --shrink the end of the other one. Linux's EFI partition and its boot
loader are not touched. In the firmware: one new boot entry, which isn't put in the boot order.
\\STARTUP.TXT on the new partition tells CalicOS's loader to leave that order alone as well.
Docs: docs/BESIDE-LINUX.md.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SECTOR, MIB = 512, 2048            # MIB in sectors
NAME = "CalicOS"
LOADER = r"\EFI\BOOT\BOOTX64.EFI"
ESP = "C12A7328-F81F-11D2-BA4B-00A0C93EC93B"
LINUX = "0FC63DAF-8483-4772-8E79-3D69D8477DE4"
TAG = b"CALICOS-DEV-"
STARTUP = "keep-boot-list\nwatchdog\nshow-text\n"
MIN_SIZE = 2 << 30
ENV = dict(os.environ, MTOOLS_SKIP_CHECK="1", LC_ALL="C")


class No(Exception):
    """A reason not to do it."""


def run(*cmd, ok=(0,), text=None, quiet=True):
    r = subprocess.run([str(c) for c in cmd], input=text, text=True, env=ENV, capture_output=True)
    if r.returncode not in ok:
        raise No(f"{' '.join(str(c) for c in cmd)}\n  ended with {r.returncode}: {(r.stderr or r.stdout).strip()[-600:]}")
    if not quiet:
        print(r.stdout.strip())
    return r.stdout


def size_of(text):
    m = re.fullmatch(r"(\d+)([MG])", text.upper())
    if not m:
        raise argparse.ArgumentTypeError("a size such as 20G")
    return int(m[1]) << {"M": 20, "G": 30}[m[2]]


class Disk:
    """A disk with a GPT, or an image file of one."""

    def __init__(self, path):
        self.path = os.path.realpath(path)
        mode = os.stat(self.path).st_mode
        self.file = stat.S_ISREG(mode)
        if not self.file and not stat.S_ISBLK(mode):
            raise No(f"{path} is neither a disk nor an image file")
        if not self.file and os.geteuid():
            raise No("this needs root")
        if not self.file and run("lsblk", "-dno", "TYPE", self.path).strip() != "disk":
            raise No(f"{path} is not a whole disk")
        self.read()

    def read(self):
        out = run("sfdisk", "--json", self.path)
        t = self.table = json.loads(out)["partitiontable"]
        if t["label"] != "gpt":
            raise No(f"{self.path} has no GPT but '{t['label']}'")
        if t.get("sectorsize", SECTOR) != SECTOR:
            raise No("CalicOS can't use disks with sectors larger than 512 bytes")
        self.parts = {}
        for p in t.get("partitions", []):
            self.parts[int(re.search(r"(\d+)$", p["node"])[1])] = p
        check = run("sfdisk", "--verify", self.path, ok=(0, 1))
        if "No errors detected" not in check:
            raise No(f"the partition table has faults:\n{check}")

    def node(self, n):
        sep = "p" if self.path[-1].isdigit() else ""
        return f"{self.path}{sep}{n}"

    def ext(self, n):
        """How the e2fsprogs name a partition."""
        return f"{self.path}?offset={self.parts[n]['start'] * SECTOR}" if self.file else self.node(n)

    def ext4(self, n):
        """Its size and free room in bytes, from its superblock. Refuses anything else, or one that needs its journal."""
        if not self.file:
            run("blockdev", "--flushbufs", self.node(n))
        with open(self.path, "rb") as f:
            f.seek(self.parts[n]["start"] * SECTOR + 1024)
            b = f.read(1024)

        def u32(at):
            return int.from_bytes(b[at:at+4], "little")
        compat, incompat = u32(0x5C), u32(0x60)
        if b[0x38:0x3A] != b"\x53\xef" or not compat & 4 or not incompat & 0x40:
            raise No(f"partition {n} doesn't hold an ext4 file system")
        if incompat & 4 or not b[0x3A] & 1:
            raise No(f"partition {n} wasn't unmounted cleanly: mount and unmount it, or run e2fsck")
        high = bool(incompat & 0x80)
        block = 1024 << u32(0x18)
        return (u32(4) + (u32(0x150) << 32) * high) * block, (u32(0xC) + (u32(0x158) << 32) * high) * block

    def resize(self, n, count):
        """Give the ext4 another size, in sectors. resize2fs cuts off the end of an image file: so there on a copy."""
        if not self.file:
            run("resize2fs", self.node(n), f"{count}s")
            return
        at, size = self.parts[n]["start"] * SECTOR, self.parts[n]["size"] * SECTOR
        with tempfile.NamedTemporaryFile(dir=os.path.dirname(self.path)) as t, open(self.path, "r+b") as f:
            def copy(a, a_at, b, b_at, left):
                """Only what was ever written: the rest of an image is zeros, and there already. Same for its holes."""
                pos, end = a_at, a_at + left
                while pos < end:
                    try:
                        pos = os.lseek(a.fileno(), pos, os.SEEK_DATA)
                    except OSError:         # nothing more
                        return
                    stop = min(end, os.lseek(a.fileno(), pos, os.SEEK_HOLE))
                    while pos < stop:
                        data = os.pread(a.fileno(), min(stop - pos, 1 << 20), pos)
                        os.pwrite(b.fileno(), data, b_at + pos - a_at)
                        pos += len(data)
            t.truncate(size)
            copy(f, at, t, 0, size)
            run("resize2fs", t.name, f"{count}s")
            with open(t.name, "rb") as done:
                copy(done, 0, f, at, min(size, count * SECTOR))

    def fat(self, n):
        """How mtools name it."""
        return f"{self.path}@@{self.parts[n]['start'] * SECTOR}" if self.file else self.node(n)

    def ours(self):
        return [n for n, p in self.parts.items() if p.get("name") == NAME]

    def gaps(self):
        """Free pieces (start, size) in whole MiB, in sectors."""
        at, res = self.table["firstlba"], []
        for p in sorted(self.parts.values(), key=lambda p: p["start"]) + [{"start": self.table["lastlba"] + 1, "size": 0}]:
            a, b = -(-at // MIB) * MIB, p["start"] // MIB * MIB
            if b > a:
                res.append((a, b - a))
            at = max(at, p["start"] + p["size"])
        return res

    def busy(self, n):
        """Is the partition in use? Mounted, swap, or part of something else."""
        if self.file:
            return ""
        info = json.loads(run("lsblk", "-J", "-o", "NAME,TYPE,MOUNTPOINTS", self.node(n)))["blockdevices"][0]
        where = [m for m in info.get("mountpoints") or [] if m]
        if where:
            return "mounted at " + ", ".join(where)
        if info.get("children"):
            return "in use by " + ", ".join(c["name"] for c in info["children"])
        try:
            os.close(os.open(self.node(n), os.O_RDONLY | os.O_EXCL))
        except OSError as e:
            return f"in use ({e.strerror})"
        return ""

    def transport(self):
        """The kernel's tag: which kind of disk it must look for its C on."""
        if os.path.basename(self.path).startswith("nvme"):
            count = len(list(Path("/sys/class/nvme").glob("nvme*")))
            if count > 1:
                raise No("this computer has more than one NVMe disk: CalicOS finds only the first")
            return b"NVME"
        link = os.path.realpath(f"/sys/block/{os.path.basename(self.path)}")
        if "/ata" not in link:
            raise No("CalicOS can only be installed on SATA and NVMe disks")
        ctl = Path(link.split("/ata")[0])
        cls = (ctl / "class").read_text().strip()
        vendor = (ctl / "vendor").read_text().strip()
        if not (cls == "0x010601" or (cls.startswith("0x0104") and vendor == "0x8086")):
            raise No(f"CalicOS has no driver for this disk's controller ({vendor}, class {cls})")
        return b"SATA"

    def change(self, lines):
        """Write the whole table once, from the old one's text with these partitions changed or added."""
        text, done = [], set()
        for line in run("sfdisk", "--dump", self.path).splitlines():
            m = re.match(r"(.*?(\d+)) : ", line)
            if m and int(m[2]) in lines:
                done.add(int(m[2]))
                line = lines[int(m[2])](line)
                if line is None:
                    continue
            text.append(line)
        for n, make in lines.items():
            if n not in done:
                text.append(make(f"{self.node(n)} : "))
        run("sfdisk", "--no-reread", "--no-tell-kernel", "--wipe", "never", "--wipe-partitions", "never", self.path,
            text="\n".join(text) + "\n")
        if not self.file:
            run("partx", "-u", self.path)
            run("udevadm", "settle")
        self.read()


def firmware():
    """Can this computer start it?"""
    if not Path("/sys/firmware/efi").exists():
        raise No("this Linux was not started through UEFI")
    for v in Path("/sys/firmware/efi/efivars").glob("SecureBoot-*"):
        if v.read_bytes()[-1:] == b"\1":
            raise No("Secure Boot is on: the firmware would refuse CalicOS's loader")


def entries():
    """The firmware's boot entries: number -> line, and the order."""
    out = run("efibootmgr")
    order = re.search(r"^BootOrder: (.*)$", out, re.M)
    return {m[1]: m[0] for m in re.finditer(r"^Boot([0-9A-F]{4})\*? .*$", out, re.M)}, order[1] if order else ""


def entry_of(disk, n):
    uuid = disk.parts[n]["uuid"].lower()
    return [k for k, line in entries()[0].items() if uuid in line.lower()]


def source_of(path):
    """Name of SOURCE's C for mtools."""
    path = os.path.realpath(path)
    with open(path, "rb") as f:
        b = f.read(SECTOR)
    if b[510:] != b"\x55\xaa":
        raise No(f"{path} is not a CalicOS image")
    if b[0x52:0x57] == b"FAT32":
        return path
    if b[450] == 0xEE:
        disk = Disk(path)
        if len(disk.ours()) == 1:
            return disk.fat(disk.ours()[0])
    for i in range(446, 510, 16):
        if b[i+4] in (0x0B, 0x0C):
            return f"{path}@@{int.from_bytes(b[i+8:i+12], 'little') * SECTOR}"
    raise No(f"{path} has no CalicOS partition")


def tree(folder):
    return {p.relative_to(folder).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in Path(folder).rglob("*") if p.is_file()}


def fetch(drive, folder):
    Path(folder).mkdir()
    run("mcopy", "-s", "-m", "-n", "-i", drive, "::/*", folder)


def prepare(source, folder, tag):
    """SOURCE's files, made ready for a partition on this kind of disk."""
    fetch(source_of(source), folder)
    folder = Path(folder)
    kernels = [p for d in (folder, folder / "Boot") if d.is_dir() for p in d.iterdir()
               if re.fullmatch(r"Kernel(B|New|Old)?\.BIN\.C", p.name)]
    if not (folder / "EFI/BOOT/BOOTX64.EFI").is_file() or not kernels:
        raise No("SOURCE has no loader (EFI/BOOT/BOOTX64.EFI) or no kernel")
    if b"STARTUP.TXT".decode().encode("utf-16le") not in (folder / "EFI/BOOT/BOOTX64.EFI").read_bytes():
        raise No("SOURCE's loader is too old: it would put itself first in the boot list")
    for p in kernels:
        b = p.read_bytes()
        if len(re.findall(TAG + b"(?:USB!|SATA|NVME)", b)) != 1:
            raise No(f"{p.name} has no mark for the kind of disk")
        p.write_bytes(re.sub(TAG + b"(?:USB!|SATA|NVME)", TAG + tag, b))
    base = folder / "Boot" if (folder / "Boot/LAYOUT.TXT").is_file() else folder
    (base / "STARTUP.TXT").write_bytes(STARTUP.encode())
    (folder / "Logs").mkdir(exist_ok=True)
    return sum(p.stat().st_size for p in folder.rglob("*") if p.is_file())


def plan(disk, a):
    """Where it goes: number, start, size, and the partition to shrink with its new size."""
    if disk.ours():
        raise No(f"there is a partition named {NAME} already: number {disk.ours()[0]}")
    want = -(-a.size // (MIB * SECTOR)) * MIB
    n = next(i for i in range(1, 130) if i not in disk.parts)
    if n > 16:
        raise No("CalicOS only looks at the first 16 partitions of a disk")
    fits = [g for g in disk.gaps() if g[1] >= want]
    if fits and not a.shrink:
        return n, fits[0][0], want, None
    if not a.shrink:
        raise No(f"no free piece of {want // MIB} MiB on {disk.path}. The ext4 partition N can be made smaller: --shrink N")
    s = a.shrink
    if s not in disk.parts:
        raise No(f"there is no partition {s}")
    p = disk.parts[s]
    if p["type"].upper() != LINUX:
        raise No(f"partition {s} is not a Linux one")
    if why := disk.busy(s):
        raise No(f"partition {s} can't be made smaller now: {why}")
    _, free = disk.ext4(s)
    end = p["start"] + p["size"]
    after = [g for g in disk.gaps() if g[0] >= end and g[0] - end < MIB]
    top = after[0][0] + after[0][1] if after else end // MIB * MIB
    start = top - want
    if free < a.size + max(a.size // 10, 1 << 30):
        raise No(f"only {free >> 30} GiB are free on partition {s}")
    return n, start, want, (s, start - p["start"])


def save(disk, folder):
    """The partition table as it was, twice: as text and as it is on the disk."""
    folder.mkdir(parents=True, exist_ok=True)
    base = folder / f"{os.path.basename(disk.path)}-{time.strftime('%Y%m%d-%H%M%S')}"
    Path(f"{base}.sfdisk").write_text(run("sfdisk", "--dump", disk.path))
    with open(disk.path, "rb") as f:
        first = f.read(34 * SECTOR)
        f.seek((disk.table["lastlba"] + 1) * SECTOR)
        Path(f"{base}.gpt").write_bytes(first + f.read(33 * SECTOR))
    return f"{base}.sfdisk"


def dots(path, at, repair=False):
    """The folders of the FAT32 at byte AT whose '.' or '..' names the wrong place: how many. mcopy -b (4.0.49 and
    4.0.50) writes 0 there. REPAIR: put them right. Only those four bytes of an entry are written."""
    wrong = 0
    with open(path, "r+b" if repair else "rb") as f:
        def get(where, size):
            f.seek(at + where)
            return f.read(size)
        b = get(0, SECTOR)
        size, res = b[13] * SECTOR, int.from_bytes(b[14:16], "little")
        fat, root = int.from_bytes(b[36:40], "little"), int.from_bytes(b[44:48], "little")
        if b[11:13] != b"\0\2" or not size or not fat:
            raise No("the new partition doesn't hold a FAT32")
        data, count = (res + b[16] * fat) * SECTOR, fat * SECTOR // 4
        todo, seen = [(root, 0)], set()
        while todo:
            first, above = todo.pop()
            c, place = first, 0
            while 2 <= c < count:
                if c in seen:
                    raise No("the folders on the new partition are damaged")
                seen.add(c)
                here = data + (c - 2) * size
                b = get(here, size)
                for i in range(0, size, 32):
                    e = b[i:i+32]
                    if not e[0]:
                        break
                    k = int.from_bytes(e[20:22], "little") << 16 | int.from_bytes(e[26:28], "little")
                    name, want = e[:11], None
                    if e[0] == 0xE5 or e[11] == 15 or not e[11] & 16:
                        pass
                    elif first != root and place + i < 64 and name in (b".          ", b"..         "):
                        want = first if name[1:2] == b" " else above
                    else:
                        todo.append((k, 0 if first == root else first))
                    if want is not None and k != want:
                        wrong += 1
                        if repair:
                            for off, v in ((20, want >> 16), (26, want & 0xFFFF)):
                                f.seek(at + here + i + off)
                                f.write(v.to_bytes(2, "little"))
                else:
                    place += size
                    c = int.from_bytes(get(res * SECTOR + c * 4, 4), "little") & 0xFFFFFFF
                    continue
                break
        if repair:
            f.flush()
            os.fsync(f.fileno())
    return wrong


def keeps_utc():
    """Does this Linux keep UTC in the computer's clock? The third line of /etc/adjtime says LOCAL if not."""
    try:
        return Path("/etc/adjtime").read_text().split("\n")[2:3] != ["LOCAL"]
    except OSError:
        return True


def clock(folder, a, file):
    """Tell CalicOS what the clock holds, unless its settings say so already."""
    utc = a.clock == "utc" if a.clock else not file and keeps_utc()
    at = Path(folder) / "etc/Settings.TXT"
    before = Path(folder) / "Home/Settings.TXT"     # where older ones kept it: Once.HC moves it only if etc has none
    have = at if at.is_file() else before
    old = have.read_bytes() if have.is_file() else b""
    if re.search(rb"^clock_utc=", old, re.M):
        if not a.clock:
            return "as its settings say"
        old = re.sub(rb"^clock_utc=.*\n?", b"", old, flags=re.M)
    if utc:
        at.parent.mkdir(exist_ok=True)
        at.write_bytes(old + (b"\n" if old and not old.endswith(b"\n") else b"") + b"clock_utc=1\n")
    elif a.clock:
        at.parent.mkdir(exist_ok=True)
        at.write_bytes(old)
    return "world time (UTC)" if utc else "local time"


def fill(disk, n, tmp):
    """A new FAT32 on partition N with the files of TMP/new, read back and compared."""
    start, size = disk.parts[n]["start"], disk.parts[n]["size"]
    with open(disk.path if disk.file else disk.node(n), "r+b") as f:
        f.seek(start * SECTOR if disk.file else 0)
        f.write(bytes(32 * SECTOR))         # the record of the two systems is here, and mkfs.fat leaves it
        f.flush()
        os.fsync(f.fileno())
    fat = ["mkfs.fat", "-F", "32", "-R", "32", "-n", "CALICOS"]
    if disk.file:
        run(*fat, f"--offset={start}", disk.path, size // 2)
    else:
        run(*fat, disk.node(n))
    run("mcopy", "-s", "-m", "-b", "-i", disk.fat(n), *sorted(Path(f"{tmp}/new").iterdir()), "::/")
    where = (disk.path, start * SECTOR) if disk.file else (disk.node(n), 0)
    dots(*where, repair=True)
    if not disk.file:
        run("blockdev", "--flushbufs", disk.node(n))
    fetch(disk.fat(n), f"{tmp}/back")
    if tree(f"{tmp}/new") != tree(f"{tmp}/back"):
        raise No("what was read back differs. CalicOS won't start from this. Linux is as it was: use 'remove' or 'renew'")
    if left := dots(*where):
        raise No(f"{left} folders on the new partition are wrong. Linux is as it was: use 'remove' or 'renew'")
    print(f"{len(tree(f'{tmp}/back'))} files written and compared")


def merge(old, new):
    """OLD's files over NEW's. FAT knows no difference between large and small letters."""
    there = {p.name.lower(): p for p in new.iterdir()}
    for p in old.iterdir():
        q = there.get(p.name.lower(), new / p.name)
        if p.is_dir() and not q.is_file():
            q.mkdir(exist_ok=True)
            merge(p, q)
        elif p.is_file() and not q.is_dir():
            shutil.copy2(p, q)


def renew(a):
    """Another build on the partition that is there. Its settings and its Home stay, the table and the boot entry too."""
    disk = Disk(a.disk)
    ours = disk.ours()
    if len(ours) != 1:
        raise No(f"no CalicOS on {disk.path}, or more than one")
    n = ours[0]
    if why := disk.busy(n):
        raise No(f"partition {n} is {why}")
    tag = a.bus.upper().encode() if disk.file else disk.transport()
    with tempfile.TemporaryDirectory() as tmp:
        fetch(disk.fat(n), f"{tmp}/old")
        prepare(a.source, f"{tmp}/new", tag)
        for d in ("etc", "Home"):
            if Path(f"{tmp}/old/{d}").is_dir():
                Path(f"{tmp}/new/{d}").mkdir(exist_ok=True)
                merge(Path(f"{tmp}/old/{d}"), Path(f"{tmp}/new/{d}"))
        print(f"On {disk.path}: partition {n} ({NAME}) gets the files of {a.source}. Kept: etc and Home. All else on it goes.")
        print("The computer's clock holds, for CalicOS:", clock(f"{tmp}/new", a, disk.file))
        if not a.yes:
            print("Nothing has been changed. With --yes it happens.")
            return
        keep = Path(a.backup) / f"calicos-before-{time.strftime('%Y%m%d-%H%M%S')}"
        keep.parent.mkdir(parents=True, exist_ok=True)
        shutil.copytree(f"{tmp}/old", keep)
        keep.chmod(0o700)               # its SSH key is in there
        print("its files as they were:", keep)
        fill(disk, n, tmp)


def install(a):
    disk = Disk(a.disk)
    tag = a.bus.upper().encode() if disk.file else disk.transport()
    if not disk.file:
        firmware()
    n, start, size, smaller = plan(disk, a)
    with tempfile.TemporaryDirectory() as tmp:
        need = prepare(a.source, f"{tmp}/new", tag)
        if need * 2 > size * SECTOR:
            raise No("the new partition is too small for SOURCE")
        what = tag.decode()
        if not disk.file:       # disk names can change from one start of Linux to the next
            what = " ".join(run("lsblk", "-dno", "MODEL,SIZE,SERIAL", disk.path).split()) + ", " + what
        print(f"On {disk.path} ({what}):")
        if smaller:
            old = disk.parts[smaller[0]]["size"]
            print(f"  1. Partition {smaller[0]} (ext4) gets smaller: from {old * SECTOR / 2**30:.1f} to "
                  f"{smaller[1] * SECTOR / 2**30:.1f} GiB. Its files stay. It is checked before and after.")
        print(f"  2. New partition {n}, name {NAME}, {size * SECTOR / 2**30:.1f} GiB at sector {start}, FAT32.")
        print(f"  3. CalicOS's files go on it ({need >> 20} MB), then everything is read back and compared.")
        print("  4. A new boot entry in the firmware, not in the boot order." if not disk.file else
              "  4. (An image file: no boot entry.)")
        print("  The computer's clock holds, for CalicOS:", clock(f"{tmp}/new", a, disk.file))
        print("Not touched: every other partition, Linux's boot loader, the boot order.")
        if not a.yes:
            print("Nothing has been changed. With --yes it happens.")
            return
        print("The partition table as it was:", save(disk, Path(a.backup)))
        if smaller:
            s, count = smaller
            print("checking and shrinking, this can take long ...", flush=True)
            run("e2fsck", "-f", "-p", disk.ext(s), ok=(0, 1))
            disk.resize(s, count)
            if disk.ext4(s)[0] > count * SECTOR:
                raise No("the file system is still larger than planned. The partition table is unchanged")
        changes = {n: lambda line: f'{line}start={start}, size={size}, type={ESP}, name="{NAME}"'}
        if smaller:
            changes[smaller[0]] = lambda line: re.sub(r"size=\s*\d+", f"size={smaller[1]}", line, count=1)
        before = {k: dict(v) for k, v in disk.parts.items()}
        disk.change(changes)
        if smaller:
            before[smaller[0]]["size"] = smaller[1]
        now = {k: v for k, v in disk.parts.items() if k != n}
        if now != before or disk.parts[n]["start"] != start or disk.parts[n]["size"] != size:
            raise No("the partition table isn't what it should be. Put the saved one back: see docs/BESIDE-LINUX.md")
        if smaller:
            run("e2fsck", "-f", "-n", disk.ext(smaller[0]))
            print(f"partition {smaller[0]} is smaller and has no errors")
        fill(disk, n, tmp)
    if disk.file:
        return
    had, order = entries()
    run("efibootmgr", "--create-only", "--disk", disk.path, "--part", n, "--label", NAME, "--loader", LOADER)
    if entries()[1] != order:
        run("efibootmgr", "--bootorder", order.replace(" ", ""))
    new = entry_of(disk, n)
    if not new:
        raise No("the firmware didn't keep the boot entry. Everything else is done")
    print(f"boot entry {new[0]}, boot order as before: {order}")
    print(f"To start CalicOS once: {sys.argv[0]} start --disk {disk.path} --yes, then restart the computer")


def start(a):
    disk = Disk(a.disk)
    ours = disk.ours()
    if len(ours) != 1:
        raise No(f"no CalicOS on {disk.path}")
    entry = entry_of(disk, ours[0])
    if not entry:
        raise No("the firmware has no boot entry for it")
    print(f"The next start, and only that one, is entry {entry[0]}: efibootmgr --bootnext {entry[0]}")
    if a.yes:
        run("efibootmgr", "--bootnext", entry[0])
        print("Done. Undo: efibootmgr --delete-bootnext")


def logs(a):
    disk = Disk(a.disk)
    ours = disk.ours()
    if len(ours) != 1:
        raise No(f"no CalicOS on {disk.path}")
    to = Path(a.folder)
    to.mkdir(parents=True, exist_ok=True)
    for f in ("TOSLOAD.TXT", "Boot/TOSLOAD.TXT", "Logs", "System/Logs"):
        r = subprocess.run(["mcopy", "-s", "-n", "-m", "-i", disk.fat(ours[0]), f"::/{f}", str(to)], env=ENV, capture_output=True)
        if not r.returncode:
            print("copied", f)


def remove(a):
    disk = Disk(a.disk)
    ours = disk.ours()
    if len(ours) != 1:
        raise No(f"no CalicOS on {disk.path}, or more than one")
    n = ours[0]
    if why := disk.busy(n):
        raise No(f"partition {n} is {why}")
    p = disk.parts[n]
    near = [k for k, q in disk.parts.items() if k != n and 0 <= p["start"] - q["start"] - q["size"] < MIB]
    grow = near[0] if a.grow and near else None
    if a.grow and (grow is None or disk.parts[grow]["type"].upper() != LINUX):
        raise No("there is no Linux partition right before it that could have the room")
    if grow and (why := disk.busy(grow)):
        raise No(f"partition {grow} can't grow now: {why}")
    entry = [] if disk.file else entry_of(disk, n)
    print(f"On {disk.path}: partition {n} ({NAME}, {p['size'] * SECTOR / 2**30:.1f} GiB) goes, with everything on it"
          + (f", boot entry {', '.join(entry)} too" if entry else "") + (f", and partition {grow} gets its room" if grow else ""))
    if not a.yes:
        print("Nothing has been changed. With --yes it happens.")
        return
    print("The partition table as it was:", save(disk, Path(a.backup)))
    for e in entry:
        run("efibootmgr", "--delete-bootnum", "--bootnum", e)
    changes = {n: lambda line: None}
    if grow:
        top = p["start"] + p["size"]
        last = [g for g in disk.gaps() if g[0] == top]
        if last:
            top = last[0][0] + last[0][1]
        changes[grow] = lambda line: re.sub(r"size=\s*\d+", f"size={top - disk.parts[grow]['start']}", line, count=1)
    disk.change(changes)
    if grow:
        run("e2fsck", "-f", "-p", disk.ext(grow), ok=(0, 1))
        disk.resize(grow, disk.parts[grow]["size"])
        run("e2fsck", "-f", "-n", disk.ext(grow))
    print("done")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="what", required=True)
    for name in ("install", "renew", "start", "logs", "remove"):
        s = sub.add_parser(name)
        if name == "install":
            s.add_argument("--size", type=size_of, default=20 << 30)
            s.add_argument("--shrink", type=int, metavar="N")
        if name in ("install", "renew"):
            s.add_argument("source")
            s.add_argument("--bus", choices=("sata", "nvme"), default="sata", help="only for an image file")
            s.add_argument("--clock", choices=("utc", "local"), help="what the computer's clock holds. Without it: what this Linux keeps there")
        if name == "logs":
            s.add_argument("folder")
        if name == "remove":
            s.add_argument("--grow", action="store_true", help="the Linux partition before it gets the room back")
        s.add_argument("--disk", required=True)
        s.add_argument("--backup", default="/var/backups/calicos", help="folder for the old partition table")
        s.add_argument("--yes", action="store_true")
    a = p.parse_args()
    if a.what == "install" and a.size < MIN_SIZE:
        p.error("at least 2G")
    try:
        {"install": install, "renew": renew, "start": start, "logs": logs, "remove": remove}[a.what](a)
    except No as e:
        print(f"Not done: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
