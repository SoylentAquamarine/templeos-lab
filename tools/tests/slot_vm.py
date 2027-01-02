#!/usr/bin/env python3
"""A whole update try in QEMU: python3 -B tools/tests/slot_vm.py build/calicos-REV.raw [good] [bad] [bios-good] [bios-bad]

The names without bios- start with UEFI firmware. Two at a time.

good: system B is a copy of A. It is tried once, must report in after two minutes, and must start
again by itself afterwards. bad: B's desktop doesn't compile. It must write "failed" and restart into
A by itself. Which system ran is read from a file each one writes. About 4 minutes each, at the same time.
"""
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import bios_slot as bs, slot_rec as sr  # noqa: E402

FW = Path("/usr/share/edk2/x64")
C, ESP = 63, 616448
ENV = dict(os.environ, MTOOLS_SKIP_CHECK="1")
MARK = b"//Boot menu digit, passed by"
SAY = b'\nFileWrite("::/Logs/Ran.TXT","%s",1);\n'


def run(*args, data=None, ok=True):
    r = subprocess.run([str(a) for a in args], input=data, capture_output=True, env=ENV, timeout=120)
    if ok and r.returncode:
        raise RuntimeError(f"{args[0]}: {r.stderr.decode(errors='replace')[-300:]}")
    return r.stdout


def record(raw):
    with raw.open("rb") as f:
        f.seek(C*512)
        serial = int.from_bytes(f.read(512)[67:71], "little")
        f.seek((C + sr.FIRST)*512)
        left = f.read(512)
        f.seek((C + sr.SECOND)*512)
        return serial, (left, f.read(512))


def runs(raw, name):
    """First sector within C and sector count of a file in C's root; it must be in one piece."""
    text = run("mshowfat", "-i", f"{raw}@@{C*512}", "::/" + name).decode()
    first, _, last = text[text.rindex("<") + 1:text.rindex(">")].partition("-")
    if text.count("<") != 1:
        raise RuntimeError("in pieces: " + text)
    with raw.open("rb") as f:
        f.seek(C*512)
        b = f.read(512)
    data = int.from_bytes(b[14:16], "little") + b[16]*int.from_bytes(b[36:40], "little")
    size = len(run("mtype", "-i", f"{raw}@@{C*512}", "::/" + name))
    return data + (int(first) - 2)*b[13], (size + 511)//512


def tagged(image, raw):
    """A copy of the image whose kernels say SATA, as after an install. They stay where they are.
    The screen is 640x480: the tests look at places on it. Otherwise it would be QEMU's own size."""
    run("cp", "--sparse=always", image, raw)      # its holes stay holes: 60 MB used, not 350
    mark = b"CALICOS-DEV-USB!"
    data = raw.read_bytes()
    with raw.open("r+b") as f:
        for base, count in ((C, 307200), (ESP, 65536)):
            at = data.find(mark, base*512, (base + count)*512)
            while at >= 0:
                f.seek(at)
                f.write(b"CALICOS-DEV-SATA")
                at = data.find(mark, at + 16, (base + count)*512)
    run("mcopy", "-o", "-i", f"{raw}@@{C*512}", "-", "::/VIDEO.TXT", data=b"640x480\n")


def prepare(image, raw, bad):
    tagged(image, raw)
    c, esp = f"{raw}@@{C*512}", f"{raw}@@{ESP*512}"
    with tempfile.TemporaryDirectory(dir=raw.parent) as d:
        run("mcopy", "-s", "-Q", "-n", "-i", c, "::/System", d)
        top = Path(d) / "System"
        once = top / "StartUp/Once.HC"
        text = once.read_bytes()
        if text.count(MARK) != 1:
            raise RuntimeError("Once.HC has changed: no place for the marker")
        once.write_bytes(text.replace(MARK, SAY % b"A" + MARK))
        run("mcopy", "-o", "-i", c, once, "::/System/StartUp/Once.HC")
        once.write_bytes(text.replace(MARK, SAY % b"B" + MARK))
        if bad:
            (top / "Desktop/Classic.HC").write_bytes(b"This is no program;\n")
        top.rename(Path(d) / "SystemB")
        run("mcopy", "-s", "-Q", "-i", c, Path(d) / "SystemB", "::/")
    kernel = run("mtype", "-i", esp, "::/Kernel.BIN.C")
    if b"CALICOS-DEV-SATA" not in kernel:
        raise RuntimeError("the kernel has no mark for its disk")
    for drive in (c, esp):
        run("mcopy", "-o", "-i", drive, "-", "::/KernelB.BIN.C", data=kernel)
    serial, pair = record(raw)
    pair = list(pair)
    for step in ((sr.INIT, sr.A, b"A"*16), (sr.WANT, sr.B, b"B"*16)):
        new = sr.next_record(pair, serial, *step)
        pair[sr.overwrite(pair, serial)] = new
    maps = []  # where BIOS start-up finds each kernel
    for slot, name in ((sr.A, "Kernel.BIN.C"), (sr.B, "KernelB.BIN.C")):
        first, count = runs(raw, name)
        block = struct.pack("<QHBBI", first, count, slot, 0, serial) + b"?AB"[slot:slot + 1]*16
        maps.append(bs.checksum(block.ljust(512, b"\0")))
    with raw.open("r+b") as f:
        for at, block in zip((8, 9), maps):
            f.seek((C + at)*512)
            f.write(block)
        for at, block in zip((sr.FIRST, sr.SECOND), pair):
            f.seek((C + at)*512)
            f.write(block)


def start(raw, folder, seconds, until=None, bios=False, nic="none"):
    """Run for at most SECONDS, or until UNTIL(record, who) is true, looked at from outside."""
    shutil.copyfile(FW / "OVMF_VARS.4m.fd", folder / "vars.fd")
    flash = [] if bios else [
        "-drive", f"if=pflash,format=raw,readonly=on,file={FW}/OVMF_CODE.4m.fd",
        "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/vars.fd"]
    vm = subprocess.Popen(
        ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "2048", "-nic", nic,
         "-display", "none", "-serial", f"file:{folder}/serial", "-monitor", "stdio", *flash,
         "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0"],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)

    def monitor(command):
        try:
            vm.stdin.write(command.encode() + b"\n")
            vm.stdin.flush()
        except BrokenPipeError:
            pass

    try:
        began = looked = time.time()
        while time.time() - began < seconds and vm.poll() is None:
            # QEMU 11.2 on this kernel sometimes misses that a read has finished, and the guest
            # waits until something else wakes QEMU: 7 of 16 UEFI starts stood still for 10 s and
            # more, none of 8 with a nudge like this one.
            monitor("info status")
            time.sleep(0.25)
            if until and time.time() - looked > 3:
                looked = time.time()
                if until(state(raw), who(raw)):
                    time.sleep(1)
                    break
        monitor(f"screendump {folder}/end.ppm")
        time.sleep(1)
        return time.time() - began
    finally:
        vm.kill()
        vm.wait()


def state(raw):
    serial, pair = record(raw)
    which = sr.choose(pair, serial)
    if which > sr.RIGHT:
        return None
    p = pair[which]
    return "?AB"[p[sr.OFF_ACTIVE]], ("settled", "wanted", "started")[p[sr.OFF_STATE]]


def who(raw):
    return run("mtype", "-i", f"{raw}@@{C*512}", "::/Logs/Ran.TXT", ok=False).decode(errors="replace")


def forget(raw):
    run("mdel", "-i", f"{raw}@@{C*512}", "::/Logs/Ran.TXT", ok=False)


def test(image, name, results):
    folder = ROOT / "build" / f"slotvm-{name}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "disk.raw"
    bad = []
    bios = name.startswith("bios-")
    name = name.removeprefix("bios-")
    label = ("bios-" if bios else "") + name
    try:
        prepare(image, raw, name == "bad")
        print(f"{label}: before the try {state(raw)}", flush=True)
        took = start(raw, folder, 90, lambda s, w: w and s[1] == "started", bios)
        print(f"{label}: after {took:.0f} s {state(raw)}, ran {who(raw)!r}", flush=True)
        if name == "good":
            if (state(raw), who(raw)) != (("A", "started"), "B"):
                bad.append("B wasn't tried, or not marked")
            # Stopped before it reported in: a power cut. A must come back.
            forget(raw)
            start(raw, folder, 90, lambda s, w: w, bios)
            print(f"{label}: power cut during the try, then {state(raw)}, ran {who(raw)!r}", flush=True)
            if (state(raw), who(raw)) != (("A", "settled"), "A"):
                bad.append("A didn't come back after the power cut")
            prepare(image, raw, False)
            took = start(raw, folder, 260, lambda s, w: s == ("B", "settled"), bios)
            print(f"{label}: tried again, after {took:.0f} s {state(raw)}, ran {who(raw)!r}", flush=True)
            if (state(raw), who(raw)) != (("B", "settled"), "B"):
                bad.append("B didn't report in")
            forget(raw)
            start(raw, folder, 90, lambda s, w: w, bios)
            print(f"{label}: next start {state(raw)}, ran {who(raw)!r}", flush=True)
            if (state(raw), who(raw)) != (("B", "settled"), "B"):
                bad.append("B doesn't stay")
        else:
            prepare(image, raw, True)
            took = start(raw, folder, 300, lambda s, w: s == ("A", "settled") and w == "A", bios)
            print(f"{label}: after {took:.0f} s {state(raw)}, ran {who(raw)!r}", flush=True)
            if (state(raw), who(raw)) != (("A", "settled"), "A"):
                bad.append("didn't go back to A by itself")
    except (RuntimeError, OSError, subprocess.SubprocessError) as exc:
        bad.append(str(exc))
    results[label] = bad


def main():
    image = Path(sys.argv[1])
    names = sys.argv[2:] or ["good", "bad", "bios-good", "bios-bad"]
    results = {}
    for i in range(0, len(names), 2):
        jobs = [threading.Thread(target=test, args=(image, n, results)) for n in names[i:i + 2]]
        for j in jobs:
            j.start()
        for j in jobs:
            j.join()
    for n in names:
        print("FAIL" if results[n] else "PASS", n, "; ".join(results[n]))
    return int(any(results.values()))


if __name__ == "__main__":
    sys.exit(main())
