#!/usr/bin/env python3
"""Starting the computer with the Command Prompt: python3 -B tools/tests/boot_vm.py IMAGE [case ...]

Each case starts a copy of the image in QEMU and chooses a number in the start menu. What is there is told
apart by typing: `md NAME` makes a folder in the Command Prompt and nothing in the Calico C Shell, and
FileWrite writes in the shell and is no command of the prompt.
  uefi2 uefi3 uefi4 uefi6   numbers 2 (no desktop), 3 and 6 (safe mode) are the prompt, 4 is safe mode's shell
  bios2 bios3 bios4         the same from the menu in the boot record
  sata2 nvme2 usb2          number 2 from other disks
  broken, crash, nostart    a prompt that doesn't compile, one that fails as it starts, and a start file that
                            doesn't compile: the shell is there
  desktop                   number 1 with the broken start file: the desktop comes all the same
  ends                      exit, then desktop (the menu comes again) and shutdown (the computer goes off)
"""
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import safe_vm, slot_vm as sv  # noqa: E402

# case: firmware-disk, the menu's number, what must be there
CASES = {"uefi2": ("uefi-sata", "2", "prompt"), "uefi3": ("uefi-sata", "3", "prompt"),
         "uefi4": ("uefi-sata", "4", "shell"), "uefi6": ("uefi-sata", "6", "prompt"),
         "bios2": ("bios-sata", "2", "prompt"), "bios3": ("bios-sata", "3", "prompt"),
         "bios4": ("bios-sata", "4", "shell"),
         "sata2": ("uefi-ide", "2", "prompt"), "nvme2": ("uefi-nvme", "2", "prompt"), "usb2": ("uefi-usb", "2", "prompt"),
         "broken": ("uefi-sata", "2", "shell"), "crash": ("uefi-sata", "2", "shell"),
         "nostart": ("uefi-sata", "2", "shell"), "desktop": ("uefi-sata", "1", "desktop"),
         "ends": ("uefi-sata", "2", "prompt")}
# What is put in place of a file: its name and its text
WINDOW, START = "System/Prompt/Window.HC", "System/StartUp/CmdStart.HC"
BREAK = {"broken": (WINDOW, b"U0 CmdpBoot( this doesn't compile\n"),
         "crash": (WINDOW, b"""public Bool CmdpBoot()
{
  throw('Boom');
  return TRUE;
}
"""), "nostart": (START, b"U0 OnceCommandPrompt( this doesn't compile\n"),
         "desktop": (START, b"U0 OnceCommandPrompt( this doesn't compile\n")}


class Boot(safe_vm.Safe):
    def folder(self, name):
        """A folder in C:/Home, or in D:'s when safe mode started from there."""
        for start in (sv.C, self.d):
            if sv.run("mdir", "-i", f"{self.raw}@@{start*512}", "::/Home/" + name, ok=False):
                return True
        return False

    def has(self, name):
        """A file in C:/Home."""
        return bool(sv.run("mdir", "-b", "-i", f"{self.raw}@@{sv.C*512}", "::/Home/" + name, ok=False))

    def choose(self, digit):
        if not self.until(self.menu, 60):
            return False
        time.sleep(2)
        for _ in range(5):
            if self.menu():
                self.say("sendkey " + digit)
                self.until(lambda: not self.menu(), 1)
        return True

    def there(self, want, tag, seconds=120):
        """Type until the prompt or the shell takes it. True: WANT is what answers."""
        end = time.time() + seconds
        while time.time() < end:
            if want == "prompt":
                self.type(f"md P{tag}\n")
                if self.until(lambda: self.folder("P" + tag), 8):
                    return True
            else:
                self.type(f'FileWrite("/{tag}.TXT","x",1);\n')
                if self.until(lambda: self.wrote(f"{tag}.TXT"), 8):
                    return True
        return False


def inject(image, folder, name, data):
    """A copy of the image with a broken file."""
    raw = folder / "broken.raw"
    shutil.copy(image, raw)
    c = f"{raw}@@{sv.C*512}"
    sv.run("mdel", "-i", c, f"::/{name}.Z", ok=False)
    sv.run("mcopy", "-o", "-i", c, "-", "::/" + name, data=data)
    sv.run("mdel", "-i", c, "::/etc/StartTime.TXT", ok=False)  # The desktop writes it again
    return raw


def test(image, case):
    """A list of what went wrong."""
    kind, digit, want = CASES[case]
    work = ROOT / "build/boot"
    work.mkdir(parents=True, exist_ok=True)
    if case in BREAK:
        image = inject(image, work, *BREAK[case])
    vm = Boot(image, f"{kind}-plain")
    bad = []
    try:
        if case == "ends":  # Two files to delete: that asks
            c = f"{vm.raw}@@{sv.C*512}"
            sv.run("mmd", "-i", c, "::/Home/Q", ok=False)
            for name in ("a.txt", "b.txt"):
                sv.run("mcopy", "-o", "-i", c, "-", "::/Home/Q/" + name, data=b"x")
        if not vm.choose(digit):
            return ["the start menu didn't come"]
        time.sleep(12)
        if want == "desktop":  # The desktop writes this when it is drawn (Desktop/Classic.HC)
            ok = vm.until(lambda: vm.wrote("etc/StartTime.TXT"), 120)
            vm.picture(case)
            return [] if ok else [f"the desktop didn't come (see {case}.ppm)"]
        ok = vm.there(want, "A")
        vm.picture(case)
        if not ok:
            return [f"no {want} that takes a line (see {case}.ppm)"]
        if case == "ends":
            vm.type("exit\n")
            time.sleep(3)
            if not vm.there("shell", "B", 40):
                bad.append("after exit there is no command line")
            vm.type("CmdPrompt;\n")
            time.sleep(5)
            # Without a desktop the prompt asks in its own window (a window of its own would restart the computer)
            vm.type("del Q\\*.txt\n")
            time.sleep(2)
            vm.picture("question")
            vm.type("\n")  # No is what Enter alone says
            time.sleep(3)
            if not vm.has("Q/a.txt") or vm.menu():
                bad.append("Enter alone didn't mean No")
            vm.type("del Q\\*.txt\n")
            time.sleep(2)
            vm.type("yes\n")
            if not vm.until(lambda: not vm.has("Q/a.txt") and not vm.has("Q/b.txt"), 30):
                bad.append("yes didn't delete the two files")
            vm.type("desktop\n")
            time.sleep(3)
            vm.type("yes\n")
            if not vm.until(vm.menu, 60):
                vm.picture("nomenu")
                return bad + ["desktop: no restart"]
            vm.choose("2")
            time.sleep(12)
            if not vm.there("prompt", "C"):
                return bad + ["no prompt after the restart"]
            vm.type("shutdown\n")
            try:
                vm.vm.wait(60)
            except subprocess.TimeoutExpired:
                vm.picture("shutdown")
                bad.append("shutdown didn't switch off")
    finally:
        vm.stop()
        if case in BREAK:
            image.unlink(missing_ok=True)
    return bad


def main():
    image = Path(sys.argv[1]).resolve()
    names = [a for a in sys.argv[2:] if a in CASES] or list(CASES)
    failed = 0
    for name in names:
        t0 = time.time()
        bad = test(image, name)
        failed += bool(bad)
        print("ok  " if not bad else "FAIL", name, "; ".join(bad), f"({time.time() - t0:.0f} s)", flush=True)
    print(f"{failed} of {len(names)} failed" if failed else f"all {len(names)} passed")
    return failed


if __name__ == "__main__":
    sys.exit(main())
