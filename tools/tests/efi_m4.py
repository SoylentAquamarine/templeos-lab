#!/usr/bin/env python3
"""Compare the Calico C loader (M4) with the C loader under OVMF (docs/CALICO-C-M4.md).

  python3 tools/tests/efi_m4.py build/calicos-REV.raw              everything
  python3 tools/tests/efi_m4.py IMAGE --only video-new,apple       some cases
  python3 tools/tests/efi_m4.py --again                            don't compile again

IMAGE is only read. A first VM compiles Loader.HC, with its text menu, a variant with a short picture
time-out, and the mock firmware MockFw.HC. The C loader, tools/uefi/loader.c, is compiled on this
PC (needs clang and lld). Each case then starts the C loader and the Calico C one on equal new disks and OVMF variables, one VM of 256 MB at a time, and
compares the log, the text on the screen, the files, the boot variables, the firmware calls
and what the kernel would get. Exit 0: all passed.

Both loaders run unchanged. Their kernel is the image's, with the 32-bit entry replaced by
"write a letter to port 0xE9 and stop", so the handoff can be read from memory. The logs are
compared up to "Loading kernel...", as the memory maps differ a little. What the kernel is
told is compared by efi_m5.py, and how it is started by efi_m6.py.
"""
import argparse
import io
import os
from pathlib import Path
import re
import shutil
import socket
import struct
import subprocess
import sys
import time

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools import check_kernel  # noqa: E402
from tools.check_pe import check  # noqa: E402
from tools.tests.efi_vm import DIR, FW, compile_jobs, run  # noqa: E402

WORK = Path(os.environ.get("EFI_M4_WORK", ROOT / "build/vm/efi-m4"))
UEFI = ROOT / "src/System/Boot/UEFI"
ESP = 616448 * 512  # the EFI partition in a built image
PART = 2048  # first sector of the test disks' partition
SECTORS = 65536
GLOBAL = bytes.fromhex("61dfe48bca93d211aa0d00e098032b8c")
APPLE = bytes.fromhex("1061437c2aabbb4ba880fe41995c9f82")
A, DENY, ORDER_BAD, CONCTL, GOP, LOW, SLOW, DIRTY = (1 << i for i in range(8))  # MOCKm_ in MockFw.HC
STALE = 256  # times the number of ExitBootServices calls that come too late
DIRECTORY = "directory"  # one with a file in it: opens for writing, can't be deleted
LOCKED = "locked"  # a file with the read-only attribute


def need_clang():
    """Say it before the test starts, not in the middle of it."""
    missing = [t for t in ("clang", "lld-link") if not shutil.which(t)]
    if missing:
        sys.exit(f"NOT RUN: this test compares with the old C loader and needs clang and lld to compile it. "
                 f"Missing: {', '.join(missing)}. (A normal build of CalicOS doesn't need them.)")


def c_loader(path):
    """Compile the C loader. Images don't have it any more, except with LOADER=c."""
    need_clang()
    run("bash", ROOT / "tools/uefi/build.sh", path)


def wide(text):
    return (text + "\0").encode("utf-16le")


def var(name, data, guid=GLOBAL):
    n = wide(name)
    return struct.pack("<HH", len(n), len(data)) + guid + n + data


def option(name, path=b"\x7f\xff\4\0"):
    return struct.pack("<IH", 1, len(path)) + wide(name) + path


def order(*numbers):
    return var("BootOrder", struct.pack(f"<{len(numbers)}H", *numbers))


APPLE_OLD = (order(0x80, 1) + var("BootCurrent", b"\x80\0") + var("Boot0080", option("Mac OS X"))
             + var("efi-boot-device", b"<array>old</array>", APPLE)
             + var("efi-boot-device-data", bytes(1500), APPLE) + var("BootCampHD", b"x", APPLE))
PC_OLD = (order(3, 0x80, 1) + var("Boot0003", option("Windows Boot Manager"))
          + var("Boot0001", option("Gr\u00fcb")))


class Case:
    """files: name -> contents, DIRECTORY, LOCKED+contents or None (leave it out).
    want: text the log must have. order: BootOrder expected in OVMF's variables."""

    def __init__(self, keys="1", files=None, disk="fixed", gpu=("-vga", "std"), mock=None,
                 want=(), wait=None, starts=1, picture=False, later=None, not_want=(),
                 gone=(), kept=(), dump=0, extra=(), memory=256,
                 newer=None):
        self.keys, self.files, self.disk, self.gpu, self.mock = keys, files or {}, disk, gpu, mock
        self.want, self.starts, self.picture, self.later = want, starts, picture, later
        self.not_want, self.gone, self.kept = not_want, gone, kept
        self.dump = dump  # bytes to read of what the kernel gets, for efi_m5.py
        self.extra, self.memory = extra, memory  # for QEMU
        # Where the Calico C loader is meant to do better than the old one (30 Dec 2026: another
        # system's Boot0080): what it must not write to the variables. Only the kernel's
        # handoff is then compared.
        self.newer = newer


V, VN, T, KN, K = "VIDEO.TXT", "VIDEONEW.TXT", "TRYNEW", "KernelNew.BIN.C", "Kernel.BIN.C"
NEW = b"new kernel"  # replaced by the patched kernel that writes N
CASES = {
    # Menu choices and the start-up picture. A fixed disk unless told otherwise.
    "menu-1": Case(picture=True, want=["Using 640x480", "BootOrder: 0080 first"]),
    "menu-enter": Case("\r", disk="removable", picture=True,
                       want=["Removable disk: boot list left alone"], not_want=["Boot0080:"]),
    "menu-wait": Case("", disk="removable", picture=True),
    "menu-2": Case("2", disk="removable"),
    "menu-3": Case("3", disk="removable"),
    "menu-4": Case("4", {V: b"1024x768"}, "removable", want=["Using 1024x768"]),
    "menu-5": Case("5", {V: b"1024x768"}, "removable", picture=True, want=["Using 640x480"]),
    "menu-6": Case("6", {V: b"1024x768"}, "removable", want=["Using 640x480"]),
    "menu-other-key": Case("x2", disk="removable"),
    "text-asked": Case("1x", disk="removable"),
    "second-start": Case("2", starts=2, want=["Boot0080: already CalicOS",
                                              "BootOrder: 0080 is first already"]),
    "no-partition": Case("2", disk="whole", want=["Boot0080: no partition path"]),
    # Video.
    "video-1024": Case("1", {V: b"1024x768\r\n"}, "removable", picture=True,
                       want=["Using 1024x768"]),
    "video-between": Case("1", {V: b"1100x700"}, "removable", picture=True,
                          want=["Using 1280x720"]),
    "video-double": Case("1", {V: b"1280x800"}, "removable", picture=True,  # drawn twice as big
                         want=["Using 1280x800"]),
    "video-too-big": Case("2", {V: b"9000x9000"}, "removable"),
    "video-too-small": Case("2", {V: b"320x200"}, "removable", want=["Using 640x480"]),
    "video-scaled": Case("2", {V: b"scaled"}, "removable", want=["Using 640x480"]),
    "video-nonsense": Case("2", {V: b"\0\1hello"}, "removable", want=["Using 640x480"]),
    "video-long": Case("2", {V: b"1024x768 and much more text than the buffer holds"},
                       "removable", want=["Using 1024x768"]),
    "video-new": Case("2", {V: b"1024x768", VN: b"800x600"}, "removable", starts=2,
                      want=["Using 1024x768"], gone=[VN], kept=[V]),
    # Not deleted: not tried, the saved size is used.
    "video-new-stuck": Case("2", {V: b"1024x768", VN: DIRECTORY}, "removable", kept=[VN, V],
                            want=["Using 1024x768"]),
    "video-new-stuck-alone": Case("2", {VN: DIRECTORY}, "removable", kept=[VN],
                                  want=["Using 640x480"]),
    "video-new-locked": Case("2", {V: b"1024x768", VN: (LOCKED, b"800x600")}, "removable",
                             kept=[VN], want=["Using 1024x768"]),
    "video-none": Case("1", disk="removable", gpu=("-vga", "none"),
                       want=["No GOP framebuffer."]),
    "video-ramfb": Case("1", disk="removable", gpu=("-vga", "none", "-device", "ramfb"),
                        picture=True),
    # Files.
    "try-new": Case("2", {T: b"", KN: NEW}, "removable", starts=2, gone=[T], kept=[KN]),
    "try-new-first": Case("2", {T: b"", KN: NEW}, "removable", gone=[T],
                          want=["TRYNEW: booting \\KernelNew.BIN.C once"]),
    "try-new-missing": Case("2", {T: b""}, "removable", gone=[T],
                            want=["TRYNEW but no \\KernelNew.BIN.C"]),
    "try-new-stuck": Case("2", {T: DIRECTORY, KN: NEW}, "removable", kept=[T],
                          not_want=["TRYNEW"]),
    "try-new-locked": Case("2", {T: (LOCKED, b""), KN: NEW}, "removable", kept=[T],
                           not_want=["TRYNEW"]),
    "no-kernel": Case("1", {K: None}, "removable", want=["no kernel file 0x800000000000000E",
                                                         "Halted."]),
    "big-kernel": Case("2", {K: bytes(0x8D401)}, "removable",
                       want=["kernel too big 0x000000000008D401", "Halted."]),
    "old-log": Case("2", {"TOSLOAD.TXT": b"old log\n" * 4000}, "removable"),
    "read-only-disk": Case("2", {T: b"", KN: NEW, VN: b"800x600"}, "readonly", kept=[T, VN],
                           want=["Using 640x480"]),
    # The mock firmware: variables that aren't OVMF's, Apple's console, odd video modes.
    "apple": Case("2", mock=(A | CONCTL, APPLE_OLD),
                  want=["NVRAM: deleting efi-boot-device ok", "efi-boot-device-data ok",
                        "BootCampHD ok", "Boot0080: saved CalicOS", "\nBootOrder: 0080\n"],
                  not_want=["efi-boot-next"]),
    "apple-keep": Case("2", {"STARTUP.TXT": b"keep-boot-list\n"}, mock=(A, APPLE_OLD), want=["boot list left alone"],
                       not_want=["NVRAM:", "Boot0080: saved"], newer=["SET "], kept=["STARTUP.TXT"]),
    "dog-no-picture": Case("2", {"STARTUP.TXT": b"watchdog\n"}, "removable", gpu=("-vga", "none"),
                           want=["No picture handoff: no watchdog"], newer=[], kept=["STARTUP.TXT"]),
    "apple-removable": Case("2", disk="removable", mock=(A, APPLE_OLD),
                            want=["\nBootOrder: 0080\n"]),
    "apple-empty": Case("2", mock=(A, b""), want=["BootOrder: none", "\nBootOrder: 0080\n"],
                        not_want=["NVRAM:"]),
    "apple-denied": Case("2", mock=(A | DENY, APPLE_OLD),
                         want=["NVRAM: deleting BootCampHD failed", "Boot0080: not saved",
                               "BootOrder: not saved"]),
    "apple-unreadable": Case("2", mock=(A | ORDER_BAD, APPLE_OLD), want=["\nBootOrder: 0080\n"]),
    "pc-list": Case("2", mock=(0, PC_OLD), want=["Windows Boot Manager", "Gr?b", "(missing)",
                                                 "BootOrder: 0080 first, the others kept"]),
    "pc-empty": Case("2", mock=(0, b""), want=["BootOrder: none", "\nBootOrder: 0080\n"]),
    "pc-denied": Case("2", mock=(DENY, PC_OLD), want=["Boot0080: not saved"],
                      not_want=["\nBootOrder: 0"], newer=["SET BootOrder"]),
    # 0080 is another system's: it stays, and ours takes the next number.
    "pc-taken": Case("2", mock=(0, order(0x80, 3) + var("Boot0080", option("Fedora"))
                                + var("Boot0003", option("Windows Boot Manager"))),
                     want=["Boot0081: saved CalicOS", "BootOrder: 0081 first, the others kept"],
                     not_want=["Boot0080: saved"], newer=["SET Boot0080"]),
    # Ours from an earlier install, with another partition: used again, not a second one.
    "pc-reinstalled": Case("2", mock=(0, order(3, 0x82) + var("Boot0082", option("CalicOS"))
                                      + var("Boot0080", option("Fedora"))
                                      + var("Boot0003", option("Windows Boot Manager"))),
                           want=["Boot0082: saved CalicOS",
                                 "BootOrder: 0082 first, the others kept"],
                           newer=["SET Boot0080", "SET Boot0081"]),
    "pc-unreadable": Case("2", mock=(ORDER_BAD, PC_OLD),
                          want=["BootOrder not readable: left alone"], not_want=["Boot0080:"]),
    "pc-too-many": Case("2", mock=(0, order(*range(65))),
                        want=["BootOrder not readable: left alone"]),
    "pc-full": Case("2", mock=(0, order(*range(64))), want=["the others kept"]),
    "gop-swapped": Case("1", {V: b"700x500"}, "removable", mock=(GOP, b""), picture=True,
                        want=["GOP modes (current 0): 720x500/2 1024x768/1 800x600/0",
                              "Using 800x600", "format 0"]),
    "gop-unusable": Case("2", disk="removable", mock=(GOP, b""),
                         want=["GOP mode not usable."]),
    # The picture goes away while a slow disk keeps the loader busy for 3 s.
    "key-later": Case("1", disk="removable", mock=(SLOW, b""), later="x"),
    "time-out": Case("1", disk="removable", mock=(SLOW, b"")),
}
# The start menu's number -> what the kernel gets: its own number, 640x480 drawing, the Calico C Shell
CHOSEN = {"menu-1": (1, None, False), "menu-enter": (1, None, False), "menu-wait": (1, None, False),
          "menu-2": (2, None, False), "menu-3": (3, None, False), "menu-4": (3, None, True),
          "menu-5": (1, True, False), "menu-6": (3, True, False), "menu-other-key": (2, None, False)}
# What each start of the two-start cases must have in its log.
FIRST = {"second-start": ["Boot0080: saved CalicOS", "BootOrder: 0080 first"],
         "video-new": ["Using 800x600"], "try-new": ["TRYNEW: booting"]}
TEXT_BACK = ("key-later", "time-out")


class Vm:
    """One loader start. Ends by itself when the context is left."""

    def __init__(self, name, disk, fd, case, reboot=False):
        self.dir = WORK / "vm"
        shutil.rmtree(self.dir, ignore_errors=True)
        self.dir.mkdir()
        self.serial, self.port = self.dir / "serial", self.dir / "port"
        args = ["qemu-system-x86_64", "-name", f"m4-{name}", "-machine", "q35", "-accel", "kvm",
                "-m", str(case.memory), "-nic", "none", "-display", "none", *case.gpu, *(() if reboot else ("-no-reboot",)),
                "-serial", f"file:{self.serial}", "-debugcon", f"file:{self.port}",
                "-global", "isa-debugcon.iobase=0xe9",
                "-monitor", f"unix:{self.dir}/mon,server,nowait",
                "-drive", f"if=pflash,format=raw,readonly=on,file={FW}/OVMF_CODE.4m.fd",
                "-drive", f"if=pflash,format=raw,cache=unsafe,file={fd}"]
        ro = ",readonly=on" if case.disk == "readonly" else ""
        args += ["-drive", f"id=d0,if=none,format=raw,cache=unsafe,file={disk}{ro}"]
        if case.disk == "nvme":
            args += ["-device", "nvme,serial=calicos,drive=d0"]
        elif case.disk in ("removable", "readonly"):
            args += ["-device", "qemu-xhci", "-device", "usb-storage,drive=d0,removable=on"]
        else:
            args += ["-device", "ide-hd,drive=d0,bus=ide.0"]
        args += case.extra
        self.process = subprocess.Popen(args, env=dict(os.environ, TMPDIR=str(self.dir)))
        self.used = time.time()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.monitor("quit")
        try:
            self.process.wait(5)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()

    def monitor(self, command):
        """Run a monitor command and wait until QEMU has finished it."""
        self.used = time.time()
        text = b""
        try:
            with socket.socket(socket.AF_UNIX) as s:
                s.settimeout(3)
                s.connect(str(self.dir / "mon"))
                while not text.endswith(b"(qemu) "):
                    text += s.recv(4096)
                s.send(command.encode() + b"\n")
                text = b""
                while not text.endswith(b"\n(qemu) ") and (more := s.recv(4096)):
                    text += more
        except OSError:
            pass
        return text

    def text(self):
        return self.serial.read_text("latin-1") if self.serial.exists() else ""

    def out(self):
        return self.port.read_text("latin-1") if self.port.exists() else ""

    def wait(self, seconds, ready):
        end = time.time() + seconds
        while time.time() < end and self.process.poll() is None:
            if ready():
                return True
            time.sleep(0.05)
            if time.time() > self.used + 3:  # the firmware can sleep until this
                self.monitor("info status")
        return False

    def keys(self, keys):
        """Type them so fast that a second key waits before the first one is used."""
        self.monitor("\n".join(f"sendkey {'ret' if key == chr(13) else key} 1" for key in keys))

    def screen(self):
        path = self.dir / "screen.ppm"
        path.unlink(missing_ok=True)
        self.monitor(f"screendump {path}")
        return path.read_bytes() if path.exists() else b""

    def memory(self, address, size):
        path = self.dir / "memory"
        path.unlink(missing_ok=True)
        self.monitor(f'pmemsave {address:#x} {size} "{path}"')  # unquoted, size / path
        return path.read_bytes() if path.exists() else b""  # QEMU has only just begun


def plain(text):
    """Serial text without the terminal's cursor and colour codes."""
    return re.sub(r"\x1b(\[[0-9;?=]*[A-Za-z]|\([A-Z])", "", text).replace("\r", "")


def same_places(text):
    """The two images differ in size, so they are loaded in different places."""
    return re.sub(r"(Loader at|stack) 0x[0-9A-F]{16}", r"\1 0x?", text)


def stop_kernel(data, letter):
    """The kernel, writing LETTER to port 0xE9 and stopping at its 32-bit entry."""
    data = bytearray(data)
    for i in range(64, 0x10000):
        if data[i:i+2] == b"\x66\xea" and data[i+6:i+8] == b"\x20\0":
            at = 32 + struct.unpack_from("<I", data, i+2)[0]
            data[at:at+6] = b"\xb0" + letter + b"\xe6\xe9\xeb\xfe"
            return bytes(data)
    sys.exit("no 32-bit entry in the image's kernel")


def variables(fd):
    """Boot order and options in an OVMF variable store (authenticated format)."""
    data, res = fd.read_bytes(), {}
    at = struct.unpack_from("<H", data, 48)[0] + 28  # volume header, store header
    while data[at:at+2] == b"\xaa\x55":
        state = data[at+2]
        name, size = struct.unpack_from("<II", data, at+36)
        guid, start = data[at+44:at+60], at + 60
        text = data[start:start+name].decode("utf-16le").rstrip("\0")
        if state == 0x3F and guid == GLOBAL and text.startswith("Boot"):
            res[text] = data[start+name:start+name+size]
        at = (start + name + size + 3) & -4
    return res


def mtools(*cmd, **kw):
    return subprocess.run([str(c) for c in cmd], capture_output=True,
                          env=dict(os.environ, MTOOLS_SKIP_CHECK="1"), **kw)


class Disks:
    """Test disks, made from one empty one so that their signatures are the same."""

    def __init__(self, kernel, loaders):
        self.kernels = {b"K": stop_kernel(kernel, b"K"), b"N": stop_kernel(kernel, b"N")}
        self.loaders = loaders
        part = WORK / "part.raw"
        part.write_bytes(b"")
        os.truncate(part, SECTORS * 512)
        run("mkfs.fat", "-F", "16", "-i", "CA11C05E", "-n", "M4TEST", part)
        mbr = bytearray(512)
        mbr[440:444] = b"M4M4"
        struct.pack_into("<BBBBBBBBII", mbr, 446, 0, 0xFE, 0xFF, 0xFF, 0xEF, 0xFE, 0xFF, 0xFF,
                         PART, SECTORS)
        mbr[510:] = b"\x55\xaa"
        self.empty = {"whole": part.read_bytes(),
                      "disk": bytes(mbr) + bytes((PART-1)*512) + part.read_bytes()}

    def make(self, path, case, loader):
        path.write_bytes(self.empty["whole" if case.disk == "whole" else "disk"])
        drive = self.drive(path, case)
        files = {K: self.kernels[b"K"], **case.files}
        if case.mock is None:
            files["EFI/BOOT/BOOTX64.EFI"] = self.loaders[loader]
        else:
            flags, records = case.mock
            files["EFI/BOOT/BOOTX64.EFI"] = self.loaders["mock"]
            files["LOADER.EFI"] = self.loaders[loader]
            files["MOCK.BIN"] = bytes([flags & 255, flags >> 8]) + records + bytes(2)
        run("mmd", "-i", drive, "::/EFI", "::/EFI/BOOT")
        for name, data in files.items():
            if data is None:
                continue
            tmp = WORK / "file"
            if data is NEW:
                data = self.kernels[b"N"]
            if data == DIRECTORY:
                run("mmd", "-i", drive, f"::/{name}")
                tmp.write_bytes(b"800x600")
                run("mcopy", "-i", drive, tmp, f"::/{name}/INSIDE")
                continue
            tmp.write_bytes(data[1] if data[0:1] == (LOCKED,) else data)
            run("mcopy", "-i", drive, tmp, f"::/{name}")
            if data[0:1] == (LOCKED,):
                run("mattrib", "-i", drive, "+r", f"::/{name}")

    @staticmethod
    def drive(path, case):
        return path if case.disk == "whole" else f"{path}@@{PART*512}"

    def files(self, path, case):
        """Every file on the disk with its contents."""
        drive = self.drive(path, case)
        out = WORK / "out"
        shutil.rmtree(out, ignore_errors=True)
        out.mkdir()
        done = mtools("mcopy", "-s", "-n", "-p", "-i", drive, "::/", out)
        if done.returncode:
            raise RuntimeError(f"mcopy: {done.stderr!r}")
        return {str(p.relative_to(out)).lstrip("/"): p.read_bytes()
                for p in sorted(out.rglob("*")) if p.is_file()}


def loader_state(vm, log):
    """The Calico C loader's variables, read after it has left: field -> number, and the map."""
    base = int(re.search(r"Loader at 0x(\w+)", log)[1], 16)
    image = (WORK / "calico.EFI").read_bytes()
    at = image.index(b".data\0\0\0")
    data, = struct.unpack_from("<I", image, at + 12)
    source = "".join((UEFI / n).read_text() for n in ("LdrKernel.HH", "LdrState.HC", "EFI.HH"))
    text = check_kernel.plain(source)
    sizes = dict(check_kernel.SIZES, U64i=8, U32i=4, U16i=2, UINTN=8, EFI_HANDLE=8, EFI_EVENT=8)
    for name in ("CLdrE820", "CLdrEfiInfo", "CLdr"):
        fields, sizes[name] = check_kernel.layout(text, name, sizes, check_kernel.defines(text))
    raw = vm.memory(base + data + 8, sizes["CLdr"])  # EFI_BSS, behind one pointer
    state = {n: struct.unpack_from("<Q", raw, fields[n])[0] for n in (
        "self_lo", "self_hi", "stack_at", "kernel_size", "kernel_at", "staged", "entry", "map",
        "map_cap", "map_size", "map_stride", "low_top", "tables")}
    if state["self_lo"] != base:
        raise RuntimeError("the loader's variables aren't where the test looks")
    return state, vm.memory(state["map"], state["map_size"])


def menu(vm, seen=0):
    """Is the start menu there? As text, after SEEN characters, or drawn: orange lines on cream."""
    if "in 5 s):" in vm.text()[seen:]:
        return True
    raw = vm.screen()
    if not raw:
        return False
    try:
        im = Image.open(io.BytesIO(raw)).convert("RGB")
    except OSError:  # not all of it written yet
        return False
    colors = {im.getpixel((x, y)) for x in (4, im.width // 2) for y in range(0, im.height, 4)}
    return {(255, 246, 231), (240, 160, 80)} <= colors


def start(vm, case, calico):
    """Drive one start until the loader has finished. Returns what was seen."""
    seen = {"screens": []}
    if not vm.wait(60, lambda: menu(vm)):
        raise RuntimeError(f"no menu: {plain(vm.text())[-300:]!r}")
    if case.keys:
        vm.keys(case.keys)
    if case.later:
        time.sleep(1)
        vm.keys(case.later)
    if not vm.wait(20, lambda: "Halted." in vm.text() or re.search("[KN]$", vm.out())):
        raise RuntimeError(f"did not finish: {plain(vm.text())[-300:]!r} {vm.out()[-200:]!r}")
    drive = Disks.drive(WORK / "disk.raw", case)
    if "Halted." in vm.text():
        # It saves the log after that word. On a busy PC that can take a while.
        end = time.time() + 10
        while (b"Halted." not in mtools("mtype", "-i", drive, "::/TOSLOAD.TXT").stdout
               and time.time() < end):
            time.sleep(0.2)
        time.sleep(0.5)
    text = plain(vm.text())
    letter = vm.out()[-1:]
    seen["port"] = vm.out()
    if letter in ("K", "N") and "Halted." not in text:
        seen["port"] = vm.out()[:-1]
        low = vm.memory(0x7C00, case.dump or 1200)
        seen["handoff"] = (struct.unpack_from("<I", low, 40)[0], int(letter == "N"), low[988:1028])
        seen["low"] = low
        if case.picture:
            seen["screens"].append(vm.screen())
        if case.dump and calico:
            log = mtools("mtype", "-i", drive, "::/TOSLOAD.TXT").stdout.decode("latin-1")
            seen["state"], seen["map"] = loader_state(vm, log)
    seen["text"] = same_places(text)
    return seen


def play(name, case, disks, loader):
    """All starts of one loader on one disk. Returns a list of what each left."""
    disk, fd = WORK / "disk.raw", WORK / "vars.fd"
    disks.make(disk, case, loader)
    shutil.copy(FW / "OVMF_VARS.4m.fd", fd)
    fd.chmod(0o644)
    res = []
    for _ in range(case.starts):
        with Vm(f"{name}-{loader}", disk, fd, case) as vm:
            seen = start(vm, case, loader != "c")
        files = disks.files(disk, case)
        log = files.pop("TOSLOAD.TXT", None)
        seen["log"] = None if log is None else same_places(log.decode("latin-1"))
        for own in ("EFI/BOOT/BOOTX64.EFI", "LOADER.EFI"):
            files.pop(own, None)
        seen["files"], seen["vars"] = files, variables(fd)
        res.append(seen)
    return res


def until_kernel(text):
    """Drop what comes after M4's end: the memory maps differ a little."""
    if text is None or "Halted." in text:
        return text
    head, found, _ = text.partition("Loading kernel...")
    return head + found


def compare(name, case, c, ours):
    """Return a list of differences."""
    bad = []
    for n, (a, b) in enumerate(zip(c, ours), 1):
        if case.newer is not None:
            bad += [f"start {n}: wrote {w!r}" for w in case.newer if w in b["port"]]
        for part in ("log", "text") if case.newer is None else ():
            x, y = until_kernel(a[part]), until_kernel(b[part])
            if x != y:
                at = next((i for i, (p, q) in enumerate(zip(x or "", y or "")) if p != q),
                          min(len(x or ""), len(y or "")))
                bad.append(f"start {n} {part}: C {(x or '')[at-20:at+80]!r}, "
                           f"Calico C {(y or '')[at-20:at+80]!r}")
        for part in ("files", "vars", "port") if case.newer is None else ():
            if a[part] != b[part]:
                x, y = a[part], b[part]
                if isinstance(x, dict):
                    x, y = ({k: v[:80] for k, v in d.items() if d.get(k) != e.get(k)}
                            for d, e in ((x, y), (y, x)))
                bad.append(f"start {n} {part}: C {x!r}, Calico C {y!r}")
        if b.get("handoff"):  # mode bits 3 to 7 came after the C loader. A copy: efi_m5 needs the real one
            b = dict(b)
            info = bytearray(b["handoff"][2])
            info[4] &= 7
            info[6:8] = b"\0\0"  # and bits 16 to 30: where the disk is
            b["handoff"] = (*b["handoff"][:2], bytes(info))
        if a.get("handoff") != b.get("handoff"):
            bad.append(f"start {n} handoff: C {a.get('handoff')}, Calico C {b.get('handoff')}")
        if "Halted." not in a["text"] and not a.get("handoff"):
            bad.append(f"start {n}: no handoff to compare")
        if case.picture:
            colours = {a["screens"][0][i:i+3] for i in range(100, 60000, 3)} if a["screens"] else ()
            if len(a["screens"]) != 1 or len(a["screens"][0]) < 640*480*3 or not colours:
                bad.append(f"start {n}: no picture from the C loader")
            elif a["screens"] != b["screens"]:
                bad.append(f"start {n}: the picture is not the C loader's")
            if not (a.get("handoff") and a["handoff"][2][4] & 4):
                bad.append(f"start {n}: the C loader had no picture up")
    return bad


def expect(name, case, ours):
    """The Calico C loader's own results, so an equal mistake in both is seen too."""
    bad = []
    for n, seen in enumerate(ours, 1):
        text = (seen["log"] if seen["log"] is not None else seen["text"]).replace("\r", "")
        want = case.want if n == case.starts else FIRST[name]
        bad += [f"start {n}: {w!r} not in the log {text!r}" for w in want if w not in text]
        bad += [f"start {n}: {w!r} in the log" for w in case.not_want if w in text]
    if name in CHOSEN:
        menu, scaled, shell = CHOSEN[name]
        got, _, info = ours[-1].get("handoff") or (0, 0, bytes(8))
        bits, = struct.unpack_from("<I", info, 4)
        if got != menu or bool(bits & 512) != shell or scaled is not None and bool(bits & 1) != scaled:
            bad.append(f"the kernel got number {got} with bits {bits:#x}")
    files = ours[-1]["files"]
    names = {f.split("/")[0] for f in files}
    bad += [f"{f} is still there" for f in case.gone if f in names]
    bad += [f"{f} is gone" for f in case.kept if f not in names]
    if name in ("menu-1", "second-start"):
        v = ours[-1]["vars"]
        first = struct.unpack(f"<{len(v['BootOrder'])//2}H", v["BootOrder"])
        if first[0] != 0x80 or len(first) < 2 or len(set(first)) != len(first):
            bad.append(f"BootOrder is {first}")
        opt = v.get("Boot0080", b"")
        if (opt[:4] != b"\1\0\0\0" or opt[6:22] != wide("CalicOS") or opt[22:24] != b"\4\1"
                or len(opt) != 22 + struct.unpack_from("<H", opt, 4)[0]
                or not opt.endswith(b"\x7f\xff\4\0")):
            bad.append(f"Boot0080 is {opt.hex()}")
    if case.disk == "removable" and case.mock is None and "Boot0080" in ours[-1]["vars"]:
        bad.append("Boot0080 written from a removable disk")
    return bad


def text_back(seen):
    text = seen["text"]
    # The picture went away while the loader still ran: the whole log is shown.
    if ("Using 640x480" not in text or "Loading kernel..." not in text or "low_top" not in text
            or not seen.get("handoff")):
        return [f"the text did not come back: {text[-300:]!r}"]
    return ["the picture bit is still set"] if seen["handoff"][2][4] & 4 else []


def text_loader():
    """Loader.HC with the text menu, for comparing with the C loader, which has no drawn one.
    Returns the files to put in the image; the project is ::/Temp/LdrText.HC. The drawn menu is in
    efi_m7 and in every other test that starts an image."""
    plain = WORK / "LdrMenu.HC"
    text = (UEFI / "LdrMenu.HC").read_text()
    assert text.count("  if (!LdrMenuScreen) {") == 1
    plain.write_text(text.replace("  if (!LdrMenuScreen) {", "  if (1) {"))
    text = (UEFI / "Loader.HC").read_text()
    assert text.count(DIR + "LdrMenu.HC") == text.count("  l->quiet=1;") == text.count("    l->own_ok=1;") == 1
    # The C loader takes 640x480 when nobody has chosen a size. The screen's own size is in video_vm.py
    text = text.replace("    l->own_ok=1;", "    l->own_ok=0;")
    text = text.replace(DIR + "LdrMenu.HC", "::/Temp/LdrMenu.HC").replace("  l->quiet=1;", "")
    (WORK / "LdrText.HC").write_text(text)
    return [(plain, "::/Temp/LdrMenu.HC"), (WORK / "LdrText.HC", "::/Temp/LdrText.HC")]


def build(image):
    """Compile the Calico C files in CalicOS and the C loader here. The kernel is the image's."""
    late = WORK / "LdrSplash.HC"
    text = (UEFI / "LdrSplash.HC").read_text()
    assert text.count("l->ticks>=300") == 1
    late.write_text(text.replace("l->ticks>=300", "l->ticks>=20"))
    files = text_loader()
    project = WORK / "LdrLate.HC"
    text = (WORK / "LdrText.HC").read_text()
    assert text.count(DIR + "LdrSplash.HC") == 1
    project.write_text(text.replace(DIR + "LdrSplash.HC", "::/Temp/LdrSplash.HC"))
    jobs = {"calico": ("::/Temp/LdrText.HC", "efi_main"), "late": ("::/Temp/LdrLate.HC", "efi_main"),
            "mock": ("::/Temp/MockFw.HC", "EFI_MAIN")}
    results = compile_jobs(image, WORK, [(n, *j) for n, j in jobs.items()],
                           [(late, "::/Temp/LdrSplash.HC"), (project, "::/Temp/LdrLate.HC"),
                            *files,
                            (Path(__file__).parent / "uefi/MockFw.HC", "::/Temp/MockFw.HC")])
    for name, (code, log) in results.items():
        if code != 0:
            sys.exit(f"{name} did not compile ({code}): {log[-1500:]}")
        print("ok   compile", name, "-", check((WORK / f"{name}.EFI").read_bytes()), flush=True)
    c_loader(WORK / "c.EFI")
    run("mcopy", "-n", "-o", "-i", f"{image}@@{ESP}", f"::/{K}", WORK / "kernel.bin")


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("image", type=Path, nargs="?")
    parser.add_argument("--only", help="names of cases, with commas")
    parser.add_argument("--again", action="store_true", help="use the files compiled last time")
    parser.add_argument("--jobs", type=int, default=1, help="how many cases at the same time")
    args = parser.parse_args()
    if args.again == bool(args.image):
        parser.error("give an image or --again")
    names = args.only.split(",") if args.only else list(CASES)
    if unknown := set(names) - set(CASES):
        parser.error(f"unknown cases: {unknown}")
    if not args.again:
        need_clang()
        shutil.rmtree(WORK, ignore_errors=True)
        WORK.mkdir(parents=True)
        build(args.image.resolve())
    begin, failed = time.time(), 0
    if args.jobs > 1:  # each with a folder of its own and every so-manieth case
        parts = []
        for i in range(args.jobs):
            if names[i::args.jobs]:
                work = WORK.with_name(f"{WORK.name}-{i}")
                shutil.rmtree(work, ignore_errors=True)
                work.mkdir()
                for path in (*WORK.glob("*.EFI"), WORK / "kernel.bin"):
                    shutil.copy(path, work)
                parts.append(subprocess.Popen(
                    [sys.executable, "-B", __file__, "--again", "--only", ",".join(names[i::args.jobs])],
                    env=dict(os.environ, EFI_M4_WORK=str(work))))
        return any([part.wait() for part in parts])
    loaders = {n: (WORK / f"{n}.EFI").read_bytes() for n in ("c", "calico", "late", "mock")}
    disks = Disks((WORK / "kernel.bin").read_bytes(), loaders)
    for name in names:
        case = CASES[name]
        try:
            if name == "time-out":  # after 2 s, so there is no C counterpart
                ours, bad = play(name, case, disks, "late"), []
            else:
                c = play(name, case, disks, "c")
                ours = play(name, case, disks, "calico")
                bad = compare(name, case, c, ours)
            bad += expect(name, case, ours)
            if name in TEXT_BACK:
                bad += text_back(ours[0])
        except RuntimeError as error:
            bad = [str(error)]
        failed += bool(bad)
        print("FAIL" if bad else "ok  ", name, *(f"\n     {b}" for b in bad), flush=True)
    print(f"{failed} of {len(names)} failed" if failed else f"all {len(names)} passed",
          f"in {time.time()-begin:.0f} s")
    for path in (*WORK.glob("*.raw"), *WORK.glob("*.fd")):
        path.unlink()
    shutil.rmtree(WORK / "vm", ignore_errors=True)
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
