#!/usr/bin/env python3
"""python3 -B tools/tests/bios_slot.py build/calicos-REV.raw [case ...]

SeaBIOS runs the installed MBR, menu and both FAT32 boot sectors. Only
those blocks are copied. Fake kernels report their letter and BL, then halt.

BIOS start-up finds a kernel by its block number, not by its name, so what the UEFI loader does with files (the
Boot folder, TRYNEW, picture files) is not here. The records are efi_slot.py's. The letters: "A" and "B" are the
kernels that the maps at C+8 and C+9 name, "O" is the one the partition's boot sector itself names (what a computer
without any update starts), "D" is the rescue copy, "" is none at all.
"""
import argparse
import os
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import time
import zlib

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import efi_slot as e, slot_rec as sr  # noqa: E402


def checksum(block):
    return bytes(block[:508]) + struct.pack("<I", zlib.crc32(block[:508]))


def edit(block, at, value):
    data = bytearray(block)
    data[at] = value
    return checksum(data)


def sequence(block, seq):
    data = bytearray(block)
    struct.pack_into("<Q", data, 8, seq)
    return checksum(data)


def case(before, kernel, action=0, **k):
    return e.Case(before, kernel, "", action, **k)


# The trial of A that has just failed, with B (the active one) gone
A_FAILS = (e.A_STARTED, "", sr.FAIL)
UNREAD_LEFT, UNREAD_RIGHT = (sr.FIRST,), (sr.SECOND,)
BOTH = (sr.FIRST, sr.SECOND)

CASES = {
    "legacy": case(e.ZERO, "O"),
    "a": case(e.A, "A"),
    "b": case(e.B, "B"),
    "retired": case(e.RETIRED, "B"),           # B runs, A is being overwritten
    "wanted": case(e.WANT, "B", sr.START, key="1"),
    "started": case(e.START, "A", sr.FAIL),
    "damaged": case((b"x"*512, b"y"*512), "O"),
    "torn": case(e.TORN, "B", sr.START),
    "missing": case(e.B, "A", missing=True),
    "missing-trial": case(e.WANT, "A", missing=True),
    "settled-a": case(e.B, "A", bad_b=True),
    "readonly": case(e.WANT, "A"),
    "two": case(e.WANT, "B", sr.START),
    "reverse": case(e.REVERSE, "A", sr.START),
    "reverse-started": case(e.step(e.REVERSE, sr.START), "B", sr.FAIL),
    # Number 3 of the menu starts D, without looking at the record or writing it
    "safe": case(e.WANT, "D", key="3"),
    "prompt": case(e.WANT, "A", key="2"),       # no desktop, so no try: it waits for a normal start
    "safe-started": case(e.START, "D", key="3"),
    "pending-a": case(e.REVERSE, "D", key="3", missing=True),
    "a-bad-safe": case(e.A_KNOWN_B, "D", key="3", bad_a=True),
    "bad-fsinfo": case(e.WANT, "O"),            # not a FAT32 layout with room for the records
    "readback": case(e.WANT, "A", sr.START),    # the trial isn't started if START can't be read back
    "bad-map": case(e.WANT, "A"),
    "foreign": case(e.WANT, "O"),
    "equal": case((e.WANT[1], e.WANT[1]), "B", sr.START),
    "conflict": case((sequence(e.B[1], 2), e.WANT[1]), "O"),
    "padding": case((sr.ZERO, edit(e.WANT[1], 507, 1)), "O"),
    "zero-attempt": case((sr.ZERO, edit(e.WANT[1], 24, 0)), "O"),
    "wrong-id": case((e.A[0], edit(e.WANT[1], 44, 3)), "A"),
    "carry": case((sequence(e.WANT[1], 0xffffffff), e.A[0]), "B", sr.START),
    "unsigned": case((sequence(e.WANT[1], 1 << 63), sequence(e.A[0], (1 << 63)-1)), "B", sr.START),
    "full": case((sequence(e.WANT[1], (1 << 64)-1), e.A[0]), "A"),
    # B is there and whole, A's map is not: the boot sector's own kernel is the last fallback (UPDATE-SWAP.md)
    "a-missing-b-known": case(e.A_KNOWN_B, "B", no_a=True),
    "a-bad-b-known": case(e.A_KNOWN_B, "B", bad_a=True),
    "a-bad-b-retired": case(e.step(e.A_KNOWN_B, sr.DROP), "O", bad_a=True),
    # Nothing whole and settled to fall back to: no kernel
    "failed-a-bad-b": case(A_FAILS[0], "", sr.FAIL, bad_b=True),
    "failed-a-missing-b": case(A_FAILS[0], "", sr.FAIL, missing=True),
    "retired-a": case(e.step(e.B, sr.DROP), "", bad_b=True),
    # One copy of the record can't be read: the other one's active system, no try, no write (UPDATE-SWAP.md)
    "unread-old": case(e.B, "B", unread=UNREAD_LEFT),
    "unread-new": case(e.RETIRED, "B", unread=UNREAD_LEFT),
    "unread-start": case(e.START, "A", unread=UNREAD_LEFT),
    "unread-want": case(e.WANT, "A", unread=UNREAD_LEFT),
    "unread-started": case(e.START, "A", unread=UNREAD_RIGHT),
    "unread-bad-b": case(e.RETIRED, "", unread=UNREAD_LEFT, bad_b=True),
    "unread-bad-a": case(e.A_KNOWN_B, "O", unread=UNREAD_LEFT, bad_a=True),
    "unread-both": case(e.B, "O", unread=BOTH),
}

# Where BootMHD2.HC does something else than the cases above say. name: (what it starts, what it writes, what is
# wrong). Such a case passes as KNOWN; anything else than these two outcomes fails. Take a line out with its repair.
ONE_COPY = "one copy can't be read: BIOS start-up gives up the record and starts the boot sector's own kernel"
NO_B = "A's map isn't usable: BIOS start-up starts the boot sector's own kernel although B is whole"
FAILED_A = "B's map isn't usable: BIOS start-up starts A, the version that has just failed"
KNOWN = {
    "failed-a-bad-b": ("A", sr.FAIL, FAILED_A),
    "failed-a-missing-b": ("A", sr.FAIL, FAILED_A),
    "retired-a": ("O", 0, "B's map isn't usable: BIOS start-up starts A, which is being overwritten"),
    "a-missing-b-known": ("O", 0, NO_B),
    "a-bad-b-known": ("O", 0, NO_B),
    **{name: ("O", 0, ONE_COPY) for name in ("unread-old", "unread-new", "unread-start", "unread-want",
                                             "unread-started", "unread-bad-b")},
}

# efi_slot.py's cases that have nothing to do with BIOS start-up: files in the ESP, the firmware's picture, GPT.
# Every other one of its names must be in CASES, so that a new one isn't forgotten here
EFI_ONLY = {"all-boot", "boot-b", "bad-boot", "missing-boot", "unmarked", "bad-marker", "bad-marker-slot",
            "boot-file", "both-boot", "both-root", "boot-fail", "gpt", "trynew",
            "no-picture-retired", "no-picture-wanted-a", "no-picture-started-a", "no-picture-b-known-a",
            "no-picture-wanted-b", "no-picture-unread"}


def unsorted_cases():
    return sorted(set(e.CASES) - set(CASES) - EFI_ONLY)


def kernel(letter):
    # mov al,letter / out e9,al / mov al,bl / out e9,al / cli / hlt
    return b"\xb0" + letter.encode() + b"\xe6\xe9\x88\xd8\xe6\xe9\xfa\xf4\xeb\xfd"


def extent(slot, count, relative):
    data = bytearray(512)
    struct.pack_into("<QHBBI", data, 0, relative, count, slot, 0, e.SERIAL)
    data[16:32] = bytes([slot]) * 16
    return checksum(data)


def loader(sector):
    # Both BootMHD and BootHD have a count immediately before the EDD packet.
    at = sector.index(b"\x10\0\1\0" + bytes(4))
    return struct.unpack_from("<H8xQ", sector, at-2)


def disk(image, raw, name, case, pair):
    with image.open("rb") as src, raw.open("wb") as dst:
        def read(at, count=1):
            src.seek(at*512)
            data = src.read(count*512)
            if len(data) != count*512:
                raise ValueError("short source image")
            return data

        def put(at, data):
            dst.seek(at*512)
            dst.write(data)

        mbr = read(0)
        c, size, d, rescue = struct.unpack_from("<II8xII", mbr, 454)
        dst.truncate((d + rescue)*512)
        put(0, mbr)
        count, menu = loader(mbr)
        put(menu, read(menu, count))
        boot = bytearray(read(c))
        struct.pack_into("<I", boot, 67, e.SERIAL + (name == "foreign"))
        if name == "bad-fsinfo":
            struct.pack_into("<H", boot, 48, sr.FIRST)
        put(c, boot)
        put(d, read(d))
        put(loader(boot)[1], kernel("O"))
        put(loader(read(d))[1], kernel("D"))
        # Mapped A has an address of its own, to catch stale boot-sector loads.
        put(c+size-2, kernel("A"))
        put(c+size-1, kernel("B"))
        # A map that is "bad" has a wrong checksum: BIOS start-up can't look at the kernel itself
        for at, block, bad in ((c+8, extent(sr.A, int(not case.no_a), size-2), case.bad_a),
                               (c+9, extent(sr.B, int(not case.missing), size-1), case.bad_b or name == "bad-map")):
            put(at, block[:508] + bytes(4) if bad else block)
        put(c+sr.FIRST, pair[0])
        put(c+sr.SECOND, pair[1])


class Vm(e.Vm):
    def __init__(self, folder, name, drives, unread=(), start=0):
        """unread: sectors from C's start, at block start of the disk, that the disk can't read."""
        self.dir = folder
        self.port = folder / "port"
        args = ["qemu-system-x86_64", "-name", "slotbios-" + name, "-m", "256",
                "-nic", "none", "-display", "none", "-monitor", "stdio", "-no-reboot",
                "-serial", "none", "-debugcon", f"file:{self.port}",
                "-global", "isa-debugcon.iobase=0xe9"]
        for i, path in enumerate(drives):
            drive = f"id=d{i},if=none,format=qcow2,file={path}"
            if unread:
                drive = (f"id=d{i},if=none,driver=blkdebug,image.driver=qcow2,image.file.driver=file,"
                         f"image.file.filename={path}")
                for j, sector in enumerate(unread):
                    drive += (f",inject-error.{j}.event=none,inject-error.{j}.iotype=read,inject-error.{j}.errno=5,"
                              f"inject-error.{j}.sector={start + sector},inject-error.{j}.once=off")
            if name == "readback":
                # Fail the next read after START has reached the overlay.
                cfg = folder / "errors"
                cfg.write_text('[inject-error]\nevent = "pwritev_done"\nerrno = "5"\n'
                               'iotype = "read"\nonce = "on"\n')
                args += ["-blockdev", f"driver=qcow2,node-name=d0,file.driver=file,file.filename={path}",
                         "-blockdev",
                         f"driver=blkdebug,image=d0,node-name=fail,config={cfg}",
                         "-device", "ide-hd,drive=fail,bootindex=1"]
            elif name == "readonly":
                args += ["-drive", drive + ",readonly=on", "-device", "qemu-xhci",
                         "-device", "usb-storage,drive=d0,removable=on,bootindex=1"]
            else:
                args += ["-drive", drive, "-device", f"ide-hd,drive=d{i},bootindex={i+1}"]
        self.process = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        env=dict(os.environ, TMPDIR=str(folder)))
        self.used = time.time()


def check(folder, image, name):
    """-> None, or for a known fault what is wrong."""
    case = CASES[name]
    drives = []
    for i in range(2 if name == "two" else 1):
        raw = folder / f"{i}.raw"
        disk(image, raw, name, case, e.REVERSE if i else case.before)
        drives.append(raw.with_suffix(".qcow2"))
        e.run("qemu-img", "create", "-q", "-f", "qcow2", "-F", "raw", "-b", raw, drives[-1])
    with image.open("rb") as src:
        src.seek(454)
        c, size = struct.unpack("<II", src.read(8))
    known = KNOWN.get(name)
    with Vm(folder, name, drives, case.unread, c) as vm:
        if not vm.wait(10, lambda: b"CalicOS Boot" in vm.memory(0xb8000, 4000)[::2]):
            raise RuntimeError("no menu")
        vm.keys(case.key)
        # Where no kernel is wanted, a few seconds without one are the answer
        started = vm.wait(6, lambda: vm.port.exists() and vm.port.stat().st_size >= 2)
        got = vm.port.read_bytes() if started else b""
        letter, action, why = case.kernel, case.action, None
        if known and got[:1] == known[0].encode():
            letter, action, why = known
        # BootHD relocates the patched sector here and increments its LBA.
        if letter == "B" or (letter == "A" and name == "reverse"):
            sector = vm.memory(0x2000, 512)
            at = sector.index(b"\x10\0\1\0", 90)
            count, end = struct.unpack_from("<H8xQ", sector, at-2)
            if count != 1 or end != c + size - (letter == "A"):
                raise RuntimeError(f"wrong extent count {count}, end {end}")
    trial = action == sr.START and name != "readback"
    flags = int(case.key) | (8 if letter == "B" else 0) | (16 if trial else 0)
    expected = letter.encode() + bytes([flags]) if letter else b""
    if got != expected:
        raise RuntimeError(f"kernel and BL {got!r}, expected {expected!r}")
    for i, path in enumerate(drives):
        pair = e.step(case.before, action) if action else case.before
        after = folder / "expected.raw"
        disk(image, after, name, case, e.REVERSE if i else pair)
        # Compare every byte, including both records, boot sectors and decoy.
        e.run("qemu-img", "compare", "-q", "-f", "qcow2", "-F", "raw", path, after)
    return why


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("cases", nargs="*")
    args = parser.parse_args()
    work = ROOT / "build/vm"
    work.mkdir(parents=True, exist_ok=True)
    failed = False
    if not args.cases and unsorted_cases():
        failed = True
        print("FAIL new cases in efi_slot.py: say in CASES or EFI_ONLY what BIOS start-up does:", *unsorted_cases())
    for name in args.cases or CASES:
        if name not in CASES:
            parser.error(f"unknown case {name}")
        with tempfile.TemporaryDirectory(dir=work, prefix="bios-") as folder:
            try:
                why = check(Path(folder), args.image, name)
                print("KNOWN" if why else "PASS", name, why or "", flush=True)
            except (ValueError, RuntimeError, OSError, subprocess.SubprocessError) as exc:
                failed = True
                print("FAIL", name, exc, flush=True)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
