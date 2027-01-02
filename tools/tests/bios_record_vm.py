#!/usr/bin/env python3
"""What BIOS start-up does with the boot record, with whole systems: python3 -B tools/tests/bios_record_vm.py IMAGE [case ...]

bios_slot.py has every case, with pretend kernels. Here are the ones where the wrong choice leaves a computer that
doesn't start, on a disk with two real systems. Where A is "half written", its compiler is gone. Which system ran is
read from a file each one writes; where none may start, the screen must say why. SeaBIOS, one after the other.
"""
import argparse
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import efi_slot as e, slot_rec as sr, slot_vm as sv  # noqa: E402

OUT = ROOT / "build/biosrecord"
A, B = b"A"*16, b"B"*16
B_RUNS_A_OLD = [(sr.INIT, sr.A, A), (sr.WANT, sr.B, B), (sr.START,), (sr.SUCCESS,)]
RETIRED = B_RUNS_A_OLD + [(sr.DROP,)]                       # B runs, A is being overwritten
A_STARTED = RETIRED + [(sr.WANT, sr.A, A), (sr.START,)]     # A's try, which this start finds failed
A_KNOWN_B = A_STARTED + [(sr.SUCCESS,)]                     # A runs, B is the one before it
MAP_A, MAP_B = 8, 9
STOP = "CalicOS can't start: system B is damaged and A isn't whole."

# name: record, map that is damaged, A half written, sector of the record that can't be read,
#       the system that must run ("": none, the screen says why), record afterwards
CASES = {
    "whole-b": (RETIRED, None, True, None, "B", ("B", "settled")),
    "one-copy": (RETIRED, None, True, sr.FIRST, "B", ("B", "settled")),
    "half-a": (RETIRED, MAP_B, True, None, "", ("B", "settled")),
    "failed-a": (A_STARTED, MAP_B, False, None, "", ("B", "settled")),
    "no-map-a": (A_KNOWN_B, MAP_A, True, None, "B", ("A", "settled")),
}


def write_record(raw, steps):
    serial, _ = sv.record(raw)
    pair = [sr.ZERO, sr.ZERO]
    for step in steps:
        new = sr.next_record(pair, serial, *step)
        pair[sr.overwrite(pair, serial)] = new
    with raw.open("r+b") as f:
        for at, block in zip((sr.FIRST, sr.SECOND), pair):
            f.seek((sv.C + at)*512)
            f.write(block)


class Vm(e.Vm):
    def __init__(self, folder, raw, unread):
        self.dir = folder
        drive = f"id=d,if=none,format=raw,cache=unsafe,file={raw}"
        if unread is not None:
            drive = ("id=d,if=none,driver=blkdebug,image.driver=raw,image.file.driver=file,"
                     f"image.file.filename={raw},inject-error.0.event=none,inject-error.0.iotype=read,"
                     f"inject-error.0.errno=5,inject-error.0.sector={sv.C + unread},inject-error.0.once=off")
        self.process = subprocess.Popen(
            ["qemu-system-x86_64", "-name", "biosrecord", "-machine", "q35", "-accel", "kvm", "-smp", "2",
             "-m", "2048", "-nic", "none", "-display", "none", "-serial", "none", "-monitor", "stdio",
             "-drive", drive, "-device", "ide-hd,drive=d,bus=ide.0"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        self.used = time.time()


def screen(vm):
    """The BIOS text screen as lines of 80."""
    text = vm.memory(0xb8000, 4000)[::2].decode("latin-1")
    return " ".join(text[i:i + 80].strip() for i in range(0, 2000, 80))


def check(image, name):
    record, damaged, half, unread, want, after = CASES[name]
    folder = OUT / name
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "disk.raw"
    sv.prepare(image, raw, False)
    write_record(raw, record)
    if damaged:
        with raw.open("r+b") as f:
            f.seek((sv.C + damaged)*512 + 508)
            f.write(bytes(4))
    if half:
        sv.run("mdel", "-i", f"{raw}@@{sv.C*512}", "::/System/Compiler/Compiler.BIN.Z")
    sv.forget(raw)
    with Vm(folder, raw, unread) as vm:
        if want:
            vm.wait(60, lambda: sv.who(raw))
        else:
            if not vm.wait(20, lambda: STOP in screen(vm)):
                vm.monitor(f"screendump {folder}/end.ppm")
                time.sleep(1)
                raise RuntimeError(f"no message; ran {sv.who(raw)!r} (picture {folder}/end.ppm)")
            time.sleep(8)       # it must stay there
            if STOP not in screen(vm):
                raise RuntimeError("the message went away")
        time.sleep(1)
        if sv.who(raw) != want:
            vm.monitor(f"screendump {folder}/end.ppm")
            time.sleep(1)
            raise RuntimeError(f"ran {sv.who(raw)!r}, expected {want!r} (picture {folder}/end.ppm)")
    if sv.state(raw) != after:
        raise RuntimeError(f"record {sv.state(raw)}, expected {after}")
    shutil.rmtree(folder)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("cases", nargs="*")
    args = parser.parse_args()
    failed = False
    for name in args.cases or CASES:
        if name not in CASES:
            parser.error(f"unknown case {name}")
        try:
            check(args.image, name)
            print("PASS", name, flush=True)
        except (ValueError, RuntimeError, OSError, subprocess.SubprocessError) as exc:
            failed = True
            print("FAIL", name, exc, flush=True)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
