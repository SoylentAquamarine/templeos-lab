#!/usr/bin/env python3
"""Does a built image start with its own Calico C loader, and an installed disk too? (docs/CALICO-C-M7.md)

  python3 tools/tests/efi_m7.py build/calicos-REV.raw [--only sata,nvme]
  python3 tools/tests/efi_m7.py build/calicos-REV-loaderc.raw --only sata,usb     which loader? The C one

Parts: compile (CalicOS compiles Loader.HC again: the same bytes as in the image), sata, nvme, usb (a
UEFI start from that kind of disk to the desktop), install-nvme, install-sata (the installer, from the
image as a USB stick to an empty disk, then a start from that disk alone), install-oldmenu (the NVMe install from a stick whose BIOS start menu is another version
than the system's, as after an update, then from that disk alone a BIOS start to the desktop and one with
choice 4; --old-image: take the menu from this older build), install-cancel (Esc and Shift-Esc at "Type YES",
after YES is typed: nothing is written). Exit 0: all passed.

Which loader ran? At the kernel's first instruction the VM stands still, and all of the loader's code in
memory is compared with the file, with the addresses in it moved as the firmware moves them. IMAGE is
only read. It needs no clang. One VM of 2 GB at a time.
"""
import argparse
import io
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import time

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools import loader_file  # noqa: E402
from tools.qemu.desktop import is_desktop  # noqa: E402
from tools.qtype import key  # noqa: E402
from tools.tests import efi_m4  # noqa: E402
from tools.tests.efi_m4 import Case, plain  # noqa: E402
from tools.tests.efi_m5 import Report  # noqa: E402
from tools.tests.efi_m6 import Gdb, registers, spin  # noqa: E402
from tools.tests.efi_vm import DIR, FW, compile_jobs, run  # noqa: E402

WORK = ROOT / "build/vm/efi-m7"
GB = 1 << 30
USB = b"CALICOS-DEV-USB!"
PARTS = ("compile", "sata", "nvme", "usb", "install-nvme", "install-sata", "install-oldmenu", "install-cancel")
MENU = "::/0000Boot/BootMHD2.BIN.C"


def in_memory(data, base):
    """The first section (the code) of loader DATA as the firmware puts it at BASE: (address, bytes)."""
    pe, = struct.unpack_from("<I", data, 60)
    count, = struct.unpack_from("<H", data, pe + 6)
    optional, = struct.unpack_from("<H", data, pe + 20)
    prefer, = struct.unpack_from("<Q", data, pe + 24 + 24)
    sections = []
    for i in range(count):
        size, va, raw, at = struct.unpack_from("<4I", data, pe + 24 + optional + 40*i + 8)
        sections.append((va, min(size, raw), at))
    va, size, at = sections[0]
    code = bytearray(data[at:at+size])
    table, length = struct.unpack_from("<II", data, pe + 24 + 112 + 8*5)
    place = next((a + table - v for v, s, a in sections if v <= table < v + s), None)
    end = (place or 0) + length
    while place is not None and place < end:
        page, span = struct.unpack_from("<II", data, place)
        for p in range(place + 8, place + span, 2):
            item, = struct.unpack_from("<H", data, p)
            site = page + (item & 4095) - va
            if item >> 12 == 10 and 0 <= site <= size - 8:
                struct.pack_into("<Q", code, site, struct.unpack_from("<Q", code, site)[0] + base - prefer)
        place += span
    return base + va, bytes(code)


def desktop(vm):
    raw = vm.screen()
    return bool(raw) and is_desktop(Image.open(io.BytesIO(raw)).convert("RGB"))


def case(disk, *extra):
    return Case("1", disk=disk, memory=2048, extra=("-smp", "2", *extra))


def new_vars():
    fd = WORK / "vars.fd"
    shutil.copy(FW / "OVMF_VARS.4m.fd", fd)
    fd.chmod(0o644)
    return fd


def start(name, disk, kind, loader, drives):
    """Start DISK alone to the desktop. DRIVES: where the loader's log may be. Returns what is wrong."""
    c = case(kind, "-gdb", f"unix:{WORK}/vm/gdb,server=on,wait=off")
    for drive in drives:
        efi_m4.mtools("mdel", "-i", drive, "::/TOSLOAD.TXT")
    kernel = loader_file.read(drives[0], "Kernel.BIN.C")
    _, entry = spin(kernel, b"K")
    with efi_m4.Vm(name, disk, new_vars(), c, reboot=True) as vm:
        if not vm.wait(90, lambda: efi_m4.menu(vm)):
            return [f"no menu: {plain(vm.text())[-200:]!r}"]
        gdb = Gdb(vm.dir / "gdb")
        gdb(f"Z1,{0x7C20 + entry:x},1")
        gdb("c", False)
        vm.keys("1")
        gdb.reply()
        regs, bad = registers(vm), []
        if regs.get("EIP") != entry or regs["CS"][0] != 0x20:
            bad.append(f"stopped somewhere else: {regs}")
        logs = [x for x in (loader_file.read(d, "TOSLOAD.TXT") for d in drives) if x]
        if len(logs) != 1:
            return bad + [f"{len(logs)} new loader logs on the disk"]
        base = int(re.search(rb"Loader at 0x(\w+)", logs[0])[1], 16)
        at, code = in_memory(loader, base)
        got = vm.memory(at, len(code))
        same = got == code
        print(f"     {name}: {len(code)} bytes of code at {at:#x}: {'the same' if same else 'NOT the same'} as the file",
              flush=True)
        if not same:
            bad.append(f"another loader is in memory ({sum(a != b for a, b in zip(got, code))} bytes differ)")
        gdb(f"z1,{0x7C20 + entry:x},1")
        gdb.close()
        if not vm.wait(120, lambda: desktop(vm)):
            bad.append("no desktop")
        shutil.copy(vm.dir / "screen.ppm", WORK / f"{name}.ppm")
        return bad


def copy_for(image, tag):
    """A copy of the image whose kernels look for their disk where QEMU has it."""
    disk = WORK / "disk.raw"
    run("cp", "--sparse=always", "--reflink=auto", image, disk)
    c, _, e = drives = loader_file.drives(disk)
    if tag != USB:
        for drive in (c, e):
            kernel = loader_file.read(drive, "Kernel.BIN.C")
            assert kernel.count(USB) == 1
            loader_file.write(drive, "Kernel.BIN.C", kernel.replace(USB, tag))
    return disk, [drives[0], drives[2]]


def mtools(*cmd, data=None):
    return subprocess.run([str(c) for c in cmd], input=data, check=True, capture_output=True,
                          env=dict(os.environ, MTOOLS_SKIP_CHECK="1")).stdout


def install(image, kind, menu=None, cancel=()):
    """The installer from the image as a USB stick to an empty 40 GB disk. Returns (disk, what is wrong).
    MENU: put on the stick in place of its BIOS start menu. CANCEL: keys that must each stop a run at "Type YES",
    after YES is typed; then the VM ends."""
    stick, _ = copy_for(image, USB)
    if menu:
        mtools("mcopy", "-o", "-i", loader_file.drives(stick)[0], "-", MENU, data=menu)
    target = WORK / "target.raw"
    target.write_bytes(b"")
    os.truncate(target, 40 * GB)
    device = "nvme,serial=empty,drive=t0" if kind == "nvme" else "ide-hd,drive=t0,bus=ide.0"
    c = case("removable", "-drive", f"id=t0,if=none,format=raw,cache=unsafe,file={target}", "-device", device)
    with efi_m4.Vm(f"install-{kind}", stick, new_vars(), c) as vm:
        def type_(text):
            for ch in text:
                vm.monitor("sendkey " + key(ch))
                time.sleep(0.15)
        if not vm.wait(120, lambda: desktop(vm)):
            return target, ["the stick did not start"]
        time.sleep(6)
        vm.monitor("sendkey ctrl-alt-shift-t")  # The terminal with full rights asks first, and No is in front
        time.sleep(4)
        for name in ("right", "ret"):
            vm.monitor("sendkey " + name)
            time.sleep(0.5)
        time.sleep(5)

        def ask():
            type_('#include "::/System/Install/Install";\n')
            time.sleep(15)
            type_(kind[0])
            time.sleep(3)
        for stop in cancel:
            ask()
            if stop == "shift-esc":  # A typing mistake and its repair first
                type_("YEZ")
                vm.monitor("sendkey backspace")
                type_("S")
            else:
                type_("YES")
            vm.monitor("sendkey " + stop)
            time.sleep(1)
            vm.monitor("sendkey ret")
            time.sleep(8)
            seen = len(vm.text())
            type_("OutU8(0x3F8,'A'+(nvi_busy|nvi_erased));\n")
            done = vm.wait(60, lambda: re.search("[AB]", vm.text()[seen:]))
            desktop(vm)
            shutil.copy(vm.dir / "screen.ppm", WORK / f"cancel-{stop}.ppm")
            if not done or "A" not in vm.text()[seen:]:
                return target, [f"{stop} did not cancel" if done else f"no answer after {stop}"]
        if cancel:
            return target, []
        ask()
        type_("YES\n")
        time.sleep(5)
        # Typed ahead: runs when the installer has ended, and says how.
        seen = len(vm.text())
        type_("OutU8(0x3F8,'A'+nvi_ok);I64 i;for(i=0;nvi_msg[i];i++)OutU8(0x3F8,nvi_msg[i]);\n")
        done = vm.wait(600, lambda: re.search("[AB]", vm.text()[seen:]))
        desktop(vm)
        shutil.copy(vm.dir / "screen.ppm", WORK / f"install-{kind}-run.ppm")
        if not done or "B" not in vm.text()[seen:]:
            time.sleep(2)
            why = plain(vm.text()[seen:]).strip()[1:]
            return target, ["the installer did not finish" if not done else f"the installer says FAILED: {why!r}"]
        time.sleep(3)  # let the disk caches go out
    return target, []


def installed(report, image, kind, loader):
    disk, bad = install(image, kind)
    report(f"install-{kind} - the installer ran to its end", bad)
    if bad:
        return
    mac = ["System/Library/CoreServices/boot.efi"] if kind == "sata" else []
    if kind == "sata":  # GPT, one partition
        drives, wanted = [f"{disk}@@{2048*512}"], [[efi_m4.K, loader_file.PLACE, *mac]]
    else:
        c, d, e = loader_file.drives(disk)
        drives, wanted = [c, e], [[loader_file.PLACE], [loader_file.PLACE]]
        if loader_file.copies(d):
            bad.append("a loader on D:")
    for drive, names in zip(drives, wanted):
        found = loader_file.copies(drive)
        names = [n for n in names if n != efi_m4.K]
        if sorted(n.upper() for n in found) != sorted(n.upper() for n in names):
            bad.append(f"loaders at {sorted(found)}, expected {names}")
        bad += [f"{n} is not the image's loader" for n, data in found.items() if data != loader]
    if loader_file.read(drives[0], "mach_kernel") is None:
        bad.append("no mach_kernel")
    if kind == "sata" and loader_file.read(drives[0], "System/Library/CoreServices/SystemVersion.plist") is None:
        bad.append("no SystemVersion.plist")
    report(f"install-{kind} - every loader on the new disk is the image's", bad)
    report(f"install-{kind} - UEFI start from the new disk alone",
           start(f"installed-{kind}", disk, "nvme" if kind == "nvme" else "fixed", loader, drives))


def without_4(menu):
    """The menu as builds before the second safe mode wrote it: no entry 4, not in the text either."""
    menu = bytearray(menu)
    text = menu.index(b"\n\r\n\rCalicOS Boot Loader")
    entry = text + 256 + 3 + 4*8  # Behind the text: drive, page, choice, then the entries
    assert menu[entry:entry+8] == menu[entry-8:entry] != bytes(8), "the menu's layout has changed"
    menu[entry:entry+8] = bytes(8)
    line = b"4. Safe mode with Calico C Shell\n\r"
    said = bytes(menu[text:text+256]).replace(line, b"")
    assert len(said) < 256
    menu[text:text+256] = said.ljust(256, b"\0")
    return bytes(menu)


def old_menu(report, image, older):
    """An update doesn't renew the BIOS start menu, so the installer meets menus of other sizes than its own
    system's. OLDER: an image to take one from; without, the image's own without entry 4 and with 16 bytes more."""
    menu = mtools("mtype", "-i", loader_file.drives(older or image)[0], MENU)
    if not older:
        menu = without_4(menu) + bytes(16)
    disk, bad = install(image, "nvme", menu)
    report(f"install-oldmenu - the installer ran to its end with a menu of {len(menu)} bytes on the stick", bad)
    if bad:
        return
    with Bios(disk) as vm:
        bad = [] if vm.wait(150, lambda: desktop(vm)) else ["no desktop"]
        desktop(vm)
        shutil.copy(vm.dir / "screen.ppm", WORK / "oldmenu-bios.ppm")
    report("install-oldmenu - BIOS start from the new disk alone", bad)
    # Safe mode starts from D:, so what its shell writes is there
    d = f"{disk}@@{loader_file.drives(disk)[1].split('@@')[1]}"
    with Bios(disk) as vm:
        bad = []
        if not vm.wait(60, lambda: b"CalicOS Boot" in vm.memory(0xb8000, 4000)[::2]):
            bad.append("no start menu")
        else:
            time.sleep(1)
            vm.monitor("sendkey 4")
            end = time.time() + 150
            while not bad:
                time.sleep(15)
                for ch in 'FileWrite("/Four.TXT","x",1);\n':
                    vm.monitor("sendkey " + key(ch))
                    time.sleep(0.15)
                time.sleep(3)
                if subprocess.run(["mdir", "-b", "-i", d, "::/Four.TXT"], capture_output=True,
                                  env=dict(os.environ, MTOOLS_SKIP_CHECK="1")).returncode == 0:
                    break
                if time.time() > end:
                    bad.append("no shell that takes a line")
        vm.monitor(f"screendump {WORK}/oldmenu-4.ppm")
    report("install-oldmenu - choice 4 starts safe mode with the Calico C Shell", bad)


class Bios(efi_m4.Vm):
    def __init__(self, disk):
        self.dir = WORK / "vm"
        shutil.rmtree(self.dir, ignore_errors=True)
        self.dir.mkdir()
        self.serial, self.port = self.dir / "serial", self.dir / "port"
        self.process = subprocess.Popen(
            ["qemu-system-x86_64", "-name", "m7-bios", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "2048",
             "-nic", "none", "-display", "none", "-monitor", f"unix:{self.dir}/mon,server,nowait",
             "-drive", f"id=d0,if=none,format=raw,cache=unsafe,file={disk}",
             "-device", "nvme,serial=empty,drive=d0,bootindex=1"])
        self.used = time.time()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("image", type=Path)
    parser.add_argument("--old-image", type=Path, help="for install-oldmenu: the build to take the menu from")
    parser.add_argument("--only", help="names of parts, with commas: " + ", ".join(PARTS))
    args = parser.parse_args()
    wanted = args.only.split(",") if args.only else PARTS
    if unknown := set(wanted) - set(PARTS):
        parser.error(f"unknown parts: {unknown}")
    image = args.image.resolve()
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    efi_m4.WORK = WORK
    begun, report = time.time(), Report()
    c, _, e = loader_file.drives(image)
    loader = loader_file.read(c, loader_file.PLACE)
    try:
        loader_file.loader(loader or b"", "the image's loader")
        ours = "the Calico C loader"
    except loader_file.Bad as error:
        ours = f"NOT the Calico C loader ({error})"
    print("     the image has", ours, flush=True)
    report("the image's two loaders are the same", [] if loader and loader == loader_file.read(e, loader_file.PLACE)
           else ["they differ or are missing"])
    if "compile" in wanted:
        code, log = compile_jobs(image, WORK, [("again", DIR + "Loader.HC", "efi_main")], [])["again"]
        bad = [f"did not compile: {log[-500:]}"] if code != 0 else []
        if not bad and (WORK / "again.EFI").read_bytes() != loader:
            bad.append("compiled again, the loader is another file")
        report("compile - compiled again, the same bytes", bad)
        (WORK / "guest.raw").unlink(missing_ok=True)
    for name, kind, tag in (("sata", "fixed", b"CALICOS-DEV-SATA"), ("nvme", "nvme", b"CALICOS-DEV-NVME"),
                            ("usb", "removable", USB)):
        if name in wanted:
            disk, drives = copy_for(image, tag)
            report(f"{name} - UEFI start to the desktop, with the image's loader", start(name, disk, kind, loader, drives))
    for kind in ("nvme", "sata"):
        if f"install-{kind}" in wanted:
            installed(report, image, kind, loader)
    if "install-cancel" in wanted:
        target, bad = install(image, "nvme", cancel=("esc", "shift-esc"))
        if not bad and target.stat().st_blocks:
            bad.append("the disk was written to")
        report("install-cancel - Esc and Shift-Esc after YES cancel, and nothing is written", bad)
    if "install-oldmenu" in wanted:
        old_menu(report, image, args.old_image and args.old_image.resolve())
    print(f"{report.failed} of {report.count} failed" if report.failed else f"all {report.count} passed",
          f"in {time.time()-begun:.0f} s")
    for path in (*WORK.glob("*.raw"), *WORK.glob("*.fd")):
        path.unlink()
    shutil.rmtree(WORK / "vm", ignore_errors=True)
    return bool(report.failed)


if __name__ == "__main__":
    sys.exit(main())
