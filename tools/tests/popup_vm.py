#!/usr/bin/env python3
"""Questions in a window of their own, started without a desktop: python3 -B tools/tests/popup_vm.py IMAGE [case ...]

A case is FIRMWARE-NUMBER-PROCESSORS, for instance uefi-2-1: number 2 or 3 of the start menu, with 1 or 2
processors. In the shell there, each kind of question is opened, must wait, and must give back what was answered.
QEMU runs with -no-reboot: if the computer restarts, the machine is gone and the case fails. Before 2 January 2027
every question did that there, or ended in the debugger (BIOS, number 3): Unattended (Adam/DolDoc/DocForm.HC)
called an address that wasn't set.
"""
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import safe_vm  # noqa: E402

CASES = [f"{f}-{n}-{c}" for f in ("uefi", "bios") for n in "23" for c in "12"]
# What is typed, what it must give back, and the keys that answer
KINDS = [
    ("PopUpOk", 'PopUpOk("hi")', 1, ["ret"]),
    ("PopUpCancelOk, OK", 'PopUpCancelOk("Go on")', 1, ["ret"]),
    ("PopUpCancelOk, Esc", 'PopUpCancelOk("Go on")', 0, ["esc"]),
    ("PopUpNoYes, the second button", 'PopUpNoYes("Sure")', 0, ["right", "ret"]),
    ("PopUpGetStr", 'StrLen(PopUpGetStr("Name"))', 3, ["a", "b", "c", "esc"]),
    ("PopUpGetI64", 'PopUpGetI64("Number",5,0,9)', 7, ["7", "ret"]),
    ("PopUpPickLst", 'PopUpPickLst("One\\0Two\\0Three\\0")', 1, ["down", "ret"]),
    ("PopUpPrint", 'PopUpPrint("%d;",42)', 42, []),
    ("full rights, Enter is no", 'FullRightsAsk("A test")', 0, ["ret"]),
    # The editor gives back whether the file was there before. What it saved is looked at too
    ("PopUpEd", 'PopUpEd("/E1.TXT",Fs)', 0, ["x", "y", "esc"]),
    ("Ed", 'Ed("/E2.TXT")', 0, ["x", "z", "esc"]),
]
FILES = {"PopUpEd": ("E1.TXT", "xy"), "Ed": ("E2.TXT", "xz")}


class Machine(safe_vm.Safe):
    """safe_vm's machine with this many processors, that ends instead of restarting."""
    def __init__(self, image, name, processors):
        real = subprocess.Popen

        def start(args, *rest, **more):
            if args[0].startswith("qemu"):
                args = [*args, "-no-reboot"]
                args[args.index("-smp") + 1] = processors
            return real(args, *rest, **more)
        subprocess.Popen = start
        try:
            super().__init__(image, name)
        finally:
            subprocess.Popen = real

    def gone(self):
        return self.vm.poll() is not None

    def shell(self):
        """Wait for Calico C's shell. Where the Command Prompt comes first, exit leaves it."""
        for go in range(8):
            self.type('FileWrite("/A.TXT","x",1);\n')
            if self.until(lambda: self.wrote("A.TXT"), 12):
                return True
            if self.gone():
                return False
            if go > 0:
                self.type("exit\n")
                time.sleep(3)
        return False


def test(image, case):
    """A list of what went wrong."""
    firmware, number, processors = case.split("-")
    vm = Machine(image, f"{firmware}-sata-plain", processors)
    bad = []
    kind = "the start"
    try:
        if not vm.until(vm.menu, 60):
            return ["the start menu didn't come"]
        time.sleep(2)
        for _ in range(5):
            if vm.menu():
                vm.say("sendkey " + number)
                vm.until(lambda: not vm.menu(), 1)
        time.sleep(12)
        if not vm.shell():
            vm.picture(case)
            return ["no shell that takes a line"]
        vm.type('U0 Pw(I64 n,I64 r){U8 *t=MStrPrint("r%d",r),*f=MStrPrint("/P%d.TXT",n);FileWrite(f,t,StrLen(t));}\n')
        time.sleep(1)
        for n, (kind, line, want, keys) in enumerate(KINDS):
            vm.type(f"Pw({n},{line});\n")
            time.sleep(3)
            if vm.gone():
                raise BrokenPipeError
            if keys and vm.wrote(f"P{n}.TXT"):
                bad.append(f"{kind} didn't wait for an answer")
                continue
            vm.picture(f"{case}-{n}")
            for k in keys:
                vm.say("sendkey " + k)
                time.sleep(.3)
            got = vm.until(lambda: vm.wrote(f"P{n}.TXT"), 20)
            if got != f"r{want}":
                vm.picture(f"{case}-{n}-after")
                bad.append(f"{kind} gave {got}, not r{want}")
                if not got:  # Its window is still there
                    break
            if kind in FILES:
                name, text = FILES[kind]
                if text not in vm.wrote(name):
                    bad.append(f"{kind}: the file holds {vm.wrote(name)!r}, not {text!r}")
            print("   ", kind, got, flush=True)
        if vm.gone():
            raise BrokenPipeError
    except OSError:
        bad.append(f"the computer restarted at: {kind}")
    finally:
        vm.stop()
    return bad


def main():
    image = Path(sys.argv[1]).resolve()
    failed = 0
    for case in sys.argv[2:] or CASES:
        start = time.time()
        bad = test(image, case)
        failed += bool(bad)
        print(f"{'FAIL' if bad else 'ok  '} {case} ({time.time() - start:.0f} s) {'; '.join(bad)}", flush=True)
    print(f"{failed} failed" if failed else "all passed")
    return failed


if __name__ == "__main__":
    sys.exit(bool(main()))
