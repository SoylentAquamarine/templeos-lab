#!/usr/bin/env python3
"""Safe mode, the way back when CalicOS doesn't start: python3 -B tools/tests/safe_vm.py IMAGE [--quick] [case ...]

Each case starts a copy of the image in QEMU, waits for the start menu, presses 4 (safe mode with
Calico C Shell; 3, the Command Prompt, is tools/tests/boot_vm.py's) and types at the shell: a file must be written, C: must be listed and Ctrl-Alt-T must give a terminal with full rights.
A case is FIRMWARE-DISK-MARK, for instance bios-sata-plain.
FIRMWARE: bios (the menu in the boot record; 3 starts the kernel on D:) or uefi (the C loader's menu).
DISK:     sata, nvme, usb, or ide (an old controller).
MARK:     plain: the image as built, as somebody copies it to a disk or a virtual machine.
          installed: the kernels say which kind of disk they are on, as the installer does it.
--quick: press 3 many times at once, for builds before 1 January 2027, whose BIOS menu was gone in a second.
Such a build has one safe mode, number 3.
"""
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.qtype import key  # noqa: E402
from tools.tests import slot_vm as sv  # noqa: E402

FW = Path("/usr/share/edk2/x64")
QUICK = "--quick" in sys.argv
CASES = [f"{f}-{d}-{m}" for f in ("bios", "uefi") for d, m in
         (("ide", "plain"), ("sata", "plain"), ("sata", "installed"), ("nvme", "plain"), ("nvme", "installed"), ("usb", "plain"))]


class Safe:
    def __init__(self, image, name):
        self.name = name
        self.firmware, self.disk, mark = name.split("-")
        self.dir = ROOT / "build/safe" / name
        shutil.rmtree(self.dir, ignore_errors=True)
        self.dir.mkdir(parents=True)
        self.raw = self.dir / "d.raw"
        subprocess.run(["cp", "--reflink=auto", image, self.raw], check=True)
        if mark == "installed":
            data = self.raw.read_bytes().replace(b"CALICOS-DEV-USB!", b"CALICOS-DEV-" + self.disk.upper().encode())
            self.raw.write_bytes(data)
        # The first partition of the table is C:, the second D:
        table = self.raw.open("rb").read(512)[446:510]
        self.d = int.from_bytes(table[24:28], "little")
        args = ["qemu-system-x86_64", "-name", "safe-" + name, "-machine", "pc" if self.disk == "ide" else "q35",
                "-accel", "kvm", "-smp", "2", "-m", "2048", "-nic", "none", "-display", "none", "-monitor", "stdio",
                "-serial", f"file:{self.dir}/serial",
                "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={self.raw}"]
        args += {"sata": ["-device", "ide-hd,drive=d,bus=ide.0"], "ide": ["-device", "ide-hd,drive=d,bus=ide.0"],
                 "nvme": ["-device", "nvme,serial=calicos,drive=d,bootindex=0"],
                 "usb": ["-device", "qemu-xhci", "-device", "usb-storage,drive=d,removable=on,bootindex=0"]}[self.disk]
        if self.firmware == "uefi":
            shutil.copy(FW / "OVMF_VARS.4m.fd", self.dir / "vars.fd")
            (self.dir / "vars.fd").chmod(0o644)
            args += ["-drive", f"if=pflash,format=raw,readonly=on,file={FW}/OVMF_CODE.4m.fd",
                     "-drive", f"if=pflash,format=raw,file={self.dir}/vars.fd"]
        self.vm = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)

    def say(self, text):
        self.vm.stdin.write(text.encode() + b"\n")
        self.vm.stdin.flush()

    def screen(self):
        """The text screen's characters (BIOS), or what the loader said on the serial port."""
        if self.firmware == "uefi":
            path = self.dir / "serial"
            return path.read_bytes().decode("latin-1") if path.exists() else ""
        path = self.dir / "text"
        path.unlink(missing_ok=True)
        self.say(f'pmemsave 0xb8000 4000 "{path}"')
        time.sleep(.3)
        return path.read_bytes()[::2].decode("latin-1") if path.exists() else ""

    def menu(self):
        """Does the start menu wait for a key? As text, or drawn: orange lines on cream."""
        if self.firmware == "bios":
            return "in 5 s):" in self.screen() and not re.search(r"in 5 s\):\s*[1-7]", self.screen())
        if "in 5 s):" in self.screen() and "Firmware:" not in self.screen():
            return True
        path = self.dir / "menu.ppm"
        path.unlink(missing_ok=True)
        self.say(f"screendump {path}")
        time.sleep(.4)
        try:
            im = Image.open(path).convert("RGB")
        except OSError:
            return False
        colors = {im.getpixel((x, y)) for x in (4, im.width // 2) for y in range(0, im.height, 4)}
        return {(255, 246, 231), (240, 160, 80)} <= colors

    def until(self, what, seconds):
        end = time.time() + seconds
        while time.time() < end and self.vm.poll() is None:
            got = what()
            if got:
                return got
            time.sleep(.3)
        return None

    def type(self, text):
        for ch in text:
            self.say("sendkey " + key(ch))
            time.sleep(.06)

    def wrote(self, name):
        """A file in the root of C: or D:, whichever the system started from."""
        for start in (sv.C, self.d):
            text = sv.run("mtype", "-i", f"{self.raw}@@{start*512}", "::/" + name, ok=False)
            if text:
                return text.decode("latin-1")
        return ""

    def typed(self, line, name, seconds):
        """Type a line that writes a file, again until the prompt is there to take it."""
        end = time.time() + seconds
        while time.time() < end:
            self.type(line + "\n")
            got = self.until(lambda: self.wrote(name), 12)
            if got:
                return got
            if "Unhandled Exception" in self.screen():
                return ""
        return ""

    def picture(self, name):
        self.say(f"screendump {self.dir}/{name}.ppm")
        time.sleep(1)

    def stop(self):
        try:
            self.say("quit")
            self.vm.wait(10)
        except (OSError, subprocess.TimeoutExpired):
            self.vm.kill()
        self.raw.unlink(missing_ok=True)


def test(image, name):
    """A list of what went wrong."""
    vm = Safe(image, name)
    try:
        if not vm.until(vm.menu, 60):
            vm.picture("menu")
            return ["the start menu didn't come"]
        if not QUICK:
            time.sleep(2.5)  # It says 5 s: a person needs some of them
        if not QUICK and not vm.menu():
            return ["the start menu was gone after less than 3 s"]
        presses, digit = 0, "3" if QUICK else "4"
        while QUICK and presses < 20:
            vm.say(f"sendkey {digit} 20")
            time.sleep(.05)
            presses += 1
        while presses < 5 and vm.menu():
            vm.say(f"sendkey {digit}")
            presses += 1
            vm.until(lambda: not vm.menu(), 1)
        print(f"    the menu took {digit} at press {presses}", flush=True)
        time.sleep(15)
        got = vm.typed('FileWrite("/S1.TXT","prompt",6);', "S1.TXT", 90)
        vm.picture("prompt")
        if got != "prompt":
            text = " ".join(vm.screen().split())
            return ["no prompt that takes a line: " + (text[-400:] if vm.firmware == "bios" else "see prompt.ppm")]
        bad = []
        got = vm.typed('DocClear;Dir("C:/");I64 n;U8 *s=DocSave(DocPut,&n);FileWrite("/S2.TXT",s,n);', "S2.TXT", 30)
        if "StartOS" not in got:
            bad.append("C: isn't listed: " + repr(got[-200:]))
        vm.say("sendkey ctrl-alt-t")
        time.sleep(4)
        got = vm.typed('U8 *t=MStrPrint("%d,%s,%d",Fs->r3_proc!=NULL,Fs->task_title,mp_cnt);FileWrite("/S3.TXT",t,StrLen(t));', "S3.TXT", 30)
        vm.picture("terminal")
        print("    terminal:", got, flush=True)
        if not got.startswith("0,Calico C Shell with full rights,"):
            bad.append("no terminal with full rights: " + repr(got))
        elif not got.endswith(",1"):
            bad.append("safe mode says it uses 1 processor: " + got)
        return bad
    finally:
        vm.stop()


def main():
    image = Path(sys.argv[1]).resolve()
    failed = 0
    for name in [a for a in sys.argv[2:] if a != "--quick"] or CASES:
        start = time.time()
        bad = test(image, name)
        failed += bool(bad)
        print(f"{'FAIL' if bad else 'ok  '} {name} ({time.time() - start:.0f} s) {'; '.join(bad)}", flush=True)
    print(f"{failed} failed" if failed else "all passed")
    return failed


if __name__ == "__main__":
    sys.exit(bool(main()))
