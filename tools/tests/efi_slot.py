#!/usr/bin/env python3
"""python3 -B tools/tests/efi_slot.py build/calicos-REV.raw [case ...]

Use the built ESP's loader and kernel. Each kernel writes its own letter at
entry and spins, so we can inspect the handoff before any kernel disk I/O.
"""
import argparse
from dataclasses import dataclass, replace
import os
from pathlib import Path
import select
import shutil
import struct
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import efi_m4 as m4, slot_rec as sr  # noqa: E402

SERIAL = 0xDA7ABA5E
C = 2048
SIZE = 131072
ESP = C + SIZE
ZERO = (sr.ZERO, sr.ZERO)


def step(pair, action, slot=0):
    result = list(pair)
    build = bytes([slot]) * sr.ID_SIZE if slot else None
    block = sr.next_record(pair, SERIAL, action, slot, build)
    if block is None:
        raise ValueError(action)
    result[sr.overwrite(pair, SERIAL)] = block
    return tuple(result)


A = step(ZERO, sr.INIT, sr.A)
WANT = step(A, sr.WANT, sr.B)
START = step(WANT, sr.START)
B = step(START, sr.SUCCESS)
REVERSE = step(step(B, sr.DROP), sr.WANT, sr.A)
A_STARTED = step(REVERSE, sr.START)
A_KNOWN_B = step(A_STARTED, sr.SUCCESS)   # A runs, B is the one before it
RETIRED = step(B, sr.DROP)                # B runs, A is being overwritten
STOP = "Kernel B unusable and A is not a settled system"
NO_PICTURE = "No picture for B, and A is not a settled system"
LONE = "one copy of the record can't be read"
LAYOUT = b"CalicOS boot layout 1"
INVALID = "Boot layout invalid or unreadable"
TORN = (START[0][:30] + bytes(482), WANT[1])


@dataclass
class Case:
    before: tuple
    kernel: str
    message: str
    action: int = 0
    key: str = "1"
    missing: bool = False
    trynew: bool = False
    marker: bytes | None = None
    duplicate: bool = False
    bad_b: bool = False
    bad_a: bool = False
    no_a: bool = False
    unread: tuple = ()      # sectors of C that the disk can't read
    video: bool = False
    consumed: bool = False  # second start after both selected requests were deleted

    @property
    def prefix(self):
        return "Boot/" if (self.marker or b"").splitlines()[:1] == [LAYOUT] else ""


KB = "KernelB.BIN.C"


CASES = {
    # An empty entry letter requires a diagnostic and a halt on the serial console.
    "all-boot": Case(A, "N", "TRYNEW: booting", marker=LAYOUT + b"\r\nmore", trynew=True, video=True),
    "boot-b": Case(B, "B", "Kernel from Boot", marker=LAYOUT),
    "bad-boot": Case(A, "", "kernel too short", marker=LAYOUT),
    "missing-boot": Case(A, "", "no kernel file", marker=LAYOUT),
    "unmarked": Case(A, "A", "settled"),
    "bad-marker": Case(A, "A", INVALID, marker=LAYOUT + b"x\n", trynew=True, video=True),
    "bad-marker-slot": Case(WANT, "A", INVALID, marker=b""),
    "boot-file": Case(A, "N", "TRYNEW: booting", trynew=True),
    "both-boot": Case(A, "N", "TRYNEW: booting", marker=LAYOUT + b"\n", trynew=True, duplicate=True, video=True),
    "both-root": Case(A, "N", "TRYNEW: booting", trynew=True, duplicate=True, video=True),
    "boot-fail": Case(WANT, "B", "START verified", sr.START, marker=LAYOUT),
    "failed-a-bad-b": Case(A_STARTED, "", STOP, sr.FAIL, bad_b=True),
    "failed-a-missing-b": Case(A_STARTED, "", STOP, sr.FAIL, missing=True),
    "pending-a": Case(REVERSE, "", STOP, key="3", missing=True),
    "retired-a": Case(step(B, sr.DROP), "", STOP, bad_b=True),
    "settled-a": Case(B, "A", "falling back to A", bad_b=True),
    "a-missing-b-known": Case(A_KNOWN_B, "B", "falling back to B", no_a=True),
    "a-bad-b-known": Case(A_KNOWN_B, "B", "falling back to B", bad_a=True),
    "a-bad-b-retired": Case(step(A_KNOWN_B, sr.DROP), "", "kernel too short", bad_a=True),
    "a-bad-safe": Case(A_KNOWN_B, "B", "falling back to B", key="3", bad_a=True),
    "no-picture-retired": Case(RETIRED, "", NO_PICTURE),
    "no-picture-wanted-a": Case(REVERSE, "", NO_PICTURE),
    "no-picture-started-a": Case(A_STARTED, "", NO_PICTURE),
    "no-picture-b-known-a": Case(B, "A", "no picture handoff"),
    "no-picture-wanted-b": Case(WANT, "A", "no picture handoff", trynew=True),
    "no-picture-unread": Case(RETIRED, "", NO_PICTURE, unread=(sr.FIRST,)),
    "unread-old": Case(B, "B", LONE, unread=(sr.FIRST,)),
    "unread-new": Case(RETIRED, "B", LONE, unread=(sr.FIRST,)),
    "unread-start": Case(START, "A", LONE, unread=(sr.FIRST,), trynew=True),
    "unread-want": Case(WANT, "A", LONE, unread=(sr.FIRST,)),
    "unread-started": Case(START, "A", LONE, unread=(sr.SECOND,)),
    "unread-bad-b": Case(RETIRED, "", STOP, unread=(sr.FIRST,), bad_b=True),
    "unread-bad-a": Case(A_KNOWN_B, "", "kernel too short", unread=(sr.FIRST,), bad_a=True),
    "unread-both": Case(B, "A", "record unavailable", unread=(sr.FIRST, sr.SECOND)),
    "legacy": Case(ZERO, "A", "legacy"),
    "a": Case(A, "A", "settled"),
    "b": Case(B, "B", "settled", trynew=True),
    "wanted": Case(WANT, "B", "START verified", sr.START, "1", trynew=True),
    "started": Case(START, "A", "FAIL verified", sr.FAIL, trynew=True),
    "damaged": Case((b"x"*512, b"y"*512), "A", "damaged record"),
    "torn": Case(TORN, "B", "START verified", sr.START),
    "missing": Case(B, "A", "falling back to A", missing=True),
    "missing-trial": Case(WANT, "A", "trial kernel unavailable", missing=True),
    "readonly": Case(WANT, "A", ""),     # a normal start shows no text, and no log can be saved here: only what starts counts
    "safe": Case(WANT, "A", "try pending, not a normal start", key="3", trynew=True),
    # Without a desktop SlotWatch would call the new system bad: the try waits for a normal start
    "prompt": Case(WANT, "A", "try pending, not a normal start", key="2", trynew=True),
    "two": Case(WANT, "B", "START verified", sr.START),
    "gpt": Case(WANT, "B", "START verified", sr.START),
    "reverse": Case(REVERSE, "A", "START verified", sr.START, trynew=True),
    "trynew": Case(A, "N", "TRYNEW: booting", trynew=True),
    "bad-fsinfo": Case(WANT, "A", "record unavailable"),
}


def run(*args, data=None):
    return subprocess.run(args, input=data, stdout=subprocess.PIPE, check=True, timeout=20).stdout


def records(raw, pair=None):
    result = []
    with raw.open("r+b" if pair else "rb") as f:
        for i, sector in enumerate((sr.FIRST, sr.SECOND)):
            f.seek((C + sector)*512)
            if pair:
                f.write(pair[i])
            else:
                result.append(f.read(512))
    return tuple(result)


def disk(raw, name, case, loader, kernel):
    gpt = name == "gpt"
    boot = C if gpt else ESP
    with raw.open("wb") as f:
        f.truncate((ESP + 65536)*512)
    table = (f"label: gpt\n{C},{SIZE},U\n" if gpt else
             f"label: dos\n{C},{SIZE},b\n{ESP},65536,ef\n")
    run("sfdisk", "--quiet", raw, data=table.encode())
    run("mkfs.fat", "-F32", "-s1", "-R32", "-i", f"{SERIAL:08x}",
        f"--offset={C}", raw, str(SIZE//2))
    records(raw, case.before)
    if name == "bad-fsinfo":
        with raw.open("r+b") as f:
            f.seek(C*512 + 48)
            f.write(struct.pack("<H", sr.FIRST))
    if name != "other":
        if not gpt:
            run("mkfs.fat", "-F16", f"--offset={ESP}", raw, "32768")
        drive = f"{raw}@@{boot*512}"
        run("mmd", "-i", drive, "::/EFI", "::/EFI/BOOT")
        files = {"EFI/BOOT/BOOTX64.EFI": loader}
        prefix = case.prefix
        if case.marker is not None or case.duplicate or name == "unmarked":
            run("mmd", "-i", drive, "::/Boot")
        if case.marker is not None:
            files["Boot/LAYOUT.TXT"] = case.marker
        if name == "boot-file":
            files["Boot"] = b"ordinary file"
        if name != "missing-boot" and not case.no_a:
            files[prefix + m4.K] = b"bad" if case.bad_a else m4.stop_kernel(kernel, b"A")
        if not case.missing:
            files[prefix + KB] = b"bad" if case.bad_b else m4.stop_kernel(kernel, b"B")
        if case.trynew:
            files[prefix + m4.T] = b""
            files[prefix + m4.KN] = m4.stop_kernel(kernel, b"N")
        if case.video:
            files[prefix + m4.V] = b"1024x768"
            files[prefix + m4.VN] = b"800x600"
        if name in ("bad-boot", "missing-boot"):
            files[m4.K] = m4.stop_kernel(kernel, b"A")
            if name == "bad-boot":
                files["Boot/" + m4.K] = b"bad"
        other = "" if prefix else "Boot/"
        if name == "unmarked" or case.duplicate:
            files[other + m4.K] = m4.stop_kernel(kernel, b"B")
            files[other + KB] = m4.stop_kernel(kernel, b"A")
        if case.duplicate:
            files[other + m4.T] = b"1"
            files[other + m4.KN] = m4.stop_kernel(kernel, b"B")
            files[other + m4.VN] = b"1024x768"
        for path, data in files.items():
            run("mcopy", "-i", drive, "-", "::/" + path, data=data)
    overlay = raw.with_suffix(".qcow2")
    run("qemu-img", "create", "-q", "-f", "qcow2", "-F", "raw", "-b", raw, overlay)
    return overlay, boot


class Vm(m4.Vm):
    """M4's monitor, serial and debug port, with qcow2 drives."""
    def __init__(self, folder, name, drives):
        self.dir = folder
        self.serial, self.port = folder / "serial", folder / "port"
        for old in (self.serial, self.port):    # A second start must not take the first one's menu for its own
            old.unlink(missing_ok=True)
        fd = folder / "vars.fd"
        shutil.copyfile(m4.FW / "OVMF_VARS.4m.fd", fd)
        args = ["qemu-system-x86_64", "-name", "slotldr-" + name, "-machine", "q35",
                "-accel", "kvm" if os.access("/dev/kvm", os.W_OK) else "tcg",
                "-m", "512", "-nic", "none", "-display", "none", "-no-reboot",
                "-serial", f"file:{self.serial}", "-debugcon", f"file:{self.port}",
                "-global", "isa-debugcon.iobase=0xe9",
                "-monitor", "stdio",
                "-drive", f"if=pflash,format=raw,readonly=on,file={m4.FW}/OVMF_CODE.4m.fd",
                "-drive", f"if=pflash,format=raw,file={fd}"]
        if name.startswith("no-picture"):
            args += ["-vga", "none"]
        for i, path in enumerate(drives):
            ro = name == "readonly"
            source = f"format=qcow2,file={path}"
            if CASES[name].unread:
                source = f"driver=blkdebug,image.driver=qcow2,image.file.driver=file,image.file.filename={path}"
                for j, sector in enumerate(CASES[name].unread):
                    source += (f",inject-error.{j}.event=none,inject-error.{j}.iotype=read,inject-error.{j}.errno=5"
                               f",inject-error.{j}.sector={C + sector},inject-error.{j}.once=off")
            args += ["-drive", f"id=d{i},if=none,{source}" + (",readonly=on" if ro else "")]
            if ro:
                args += ["-device", "qemu-xhci", "-device", "usb-storage,drive=d0,removable=on"]
            else:
                # Enumerate the decoy first, but only the target has a loader.
                args += ["-device", f"ide-hd,drive=d{i},bus=ide.{len(drives)-1-i},bootindex={i+1}"]
        self.process = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        env=dict(os.environ, TMPDIR=str(folder)))
        self.used = time.time()

    def memory(self, at, size):
        """The monitor on stdio echoes what it is sent, so its prompt doesn't prove the file is there."""
        path = self.dir / "memory"
        path.unlink(missing_ok=True)
        self.monitor(f'pmemsave {at:#x} {size} "{path}"')
        end = time.monotonic() + 5
        while time.monotonic() < end:
            if path.exists() and path.stat().st_size == size:
                return path.read_bytes()
            time.sleep(0.05)
        raise RuntimeError("no memory dump")

    def monitor(self, command):
        # A pipe works in sandboxes where Unix monitor sockets are unavailable.
        self.used = time.time()
        if self.process.poll() is not None:
            return
        try:
            self.process.stdin.write((command + "\n").encode())
            self.process.stdin.flush()
        except BrokenPipeError:
            return
        output = b""
        end = time.monotonic() + 4
        while time.monotonic() < end:
            if select.select([self.process.stdout], [], [], 0.1)[0]:
                chunk = os.read(self.process.stdout.fileno(), 4096)
                if not chunk:
                    break
                output += chunk
                if b"\n(qemu) " in output and output.endswith(b"(qemu) "):
                    break


def check(folder, name, loader, kernel):
    case = CASES[name]
    overlay, boot = disk(folder / "boot.raw", name, case, loader, kernel)
    drives = [overlay]
    if name == "two":
        drives.append(disk(folder / "other.raw", "other", CASES["reverse"], loader, kernel)[0])
    check_start(folder, name, case, drives, boot)
    # The entry stubs never report success. Restart the actual written overlay.
    if name == "boot-fail":
        check_start(folder, name, Case(START, "A", "FAIL verified", sr.FAIL, marker=LAYOUT), drives, boot)
    if case.duplicate:
        check_start(folder, name, replace(case, kernel="A", message="settled", consumed=True), drives, boot)
    if case.before == A_STARTED and case.action == sr.FAIL:
        check_start(folder, name, replace(case, before=step(A_STARTED, sr.FAIL), action=0), drives, boot)


def check_start(folder, name, case, drives, boot):
    errors = []
    with Vm(folder, name, drives) as vm:
        if not vm.wait(40, lambda: m4.menu(vm)):
            raise RuntimeError("no menu " + m4.plain(vm.text())[-300:])
        vm.keys(case.key)
        if not vm.wait(15, lambda: "Halted." in vm.text() or vm.out().endswith(("A", "B", "N"))):
            raise RuntimeError("no kernel or halt " + m4.plain(vm.text())[-500:])
        log = m4.plain(vm.text())
        letter = vm.out()[-1:]
        if not case.kernel:
            if "Halted." not in log or case.message not in log or letter in ("A", "B", "N"):
                raise RuntimeError(f"expected halt with {case.message!r}, got {letter!r} {log[-500:]}")
            # The loader saves its log after printing Halted. Check the serial message above.
            time.sleep(1)
        else:
            if "Halted." in log:
                raise RuntimeError("unexpected halt " + log[-500:])
            sig, flags = struct.unpack("<II", vm.memory(0x7C00 + 68 + 46*20, 8))
            mode, = struct.unpack("<I", vm.memory(0x7C00 + 40, 4))
    for i, path in enumerate(drives):
        raw = folder / f"after{i}.raw"
        run("qemu-img", "convert", "-O", "raw", path, raw)
        if not i and name != "readonly" and case.kernel:
            drive = f"{raw}@@{boot*512}"
            sub = case.prefix
            log = run("mtype", "-i", drive, "::/" + sub + "TOSLOAD.TXT").decode("latin-1")
            for prefix in ("", "Boot/"):
                if prefix != sub and not subprocess.run(
                        ["mdir", "-i", drive, "::/" + prefix + "TOSLOAD.TXT"],
                        timeout=5, capture_output=True).returncode:
                    errors.append("log in unselected directory")
                for marker in (m4.T, m4.VN):
                    request = "::/" + prefix + marker
                    kept = subprocess.run(["mdir", "-i", drive, request], timeout=5,
                                          capture_output=True).returncode == 0
                    if prefix != sub:
                        pending = case.duplicate
                    elif marker == m4.T:
                        pending = case.trynew and case.kernel != "N" and not case.consumed
                    else:
                        pending = case.video and case.message == INVALID
                    if kept != pending:
                        errors.append("wrong consumption of " + request)
            if case.video:
                trial = not case.consumed and case.message != INVALID
                size = "800x600" if trial else "1024x768"
                if bool(flags & 2) != trial or "Using " + size not in log:
                    errors.append("wrong video choice, expected " + size)
        expected = REVERSE if i else (step(case.before, case.action) if case.action else case.before)
        if records(raw) != expected:
            errors.append(f"wrong record pair on drive {i}")
    if not case.kernel:
        if errors:
            raise RuntimeError(", ".join(errors))
        return
    slot = "B" if case.kernel == "B" else "A"
    want = (8 if slot == "B" else 0) | (16 if case.action == sr.START else 0)
    want |= 64
    if name.startswith("no-picture"):   # So no handoff either
        sig, flags, mode = 0x49464554, want, int(case.key)
    if letter != case.kernel or sig != 0x49464554 or flags & 88 != want or mode != int(case.key):
        errors.append(f"kernel {letter}, handoff {sig:#x} {flags:#x}, menu {mode}")
    if name != "readonly" and (case.message not in log or f"Slot {slot}:" not in log):
        errors.append(f"missing log message {case.message!r} in {log[:1500]!r}")
    # Intel's watchdog, which QEMU's q35 has. SlotWatch.HC stops it, see slot_vm.py
    if case.action == sr.START and ("watchdog armed" not in log or "no watchdog here" in log):
        errors.append("wrong watchdog report")
    if errors:
        raise RuntimeError(", ".join(errors))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("cases", nargs="*")
    args = parser.parse_args()
    drive = f"{args.image.resolve()}@@{m4.ESP}"
    loader = run("mtype", "-i", drive, "::/EFI/BOOT/BOOTX64.EFI")
    kernel = run("mtype", "-i", drive, "::/" + m4.K)
    work = ROOT / "build/vm"
    work.mkdir(parents=True, exist_ok=True)
    failed = False
    for name in args.cases or CASES:
        if name not in CASES:
            parser.error(f"unknown case {name}")
        with tempfile.TemporaryDirectory(dir=work, prefix="slot-") as folder:
            try:
                check(Path(folder), name, loader, kernel)
                print("PASS", name, flush=True)
            except (RuntimeError, OSError, subprocess.SubprocessError) as exc:
                failed = True
                print("FAIL", name, exc, flush=True)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
