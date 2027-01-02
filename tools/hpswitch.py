#!/usr/bin/env python3
"""hpswitch.py: how a computer with CalicOS and Arch side by side is changed from one to the other. WHEN it is
changed is the scheduler's business (fleetq.py, "fleet hp"); it calls this as "fleet _hp arch|calicos".

To Arch: CalicOS gets GRUB in place of its loader for one start, and Arch puts the loader back itself. To be
replaced by CalicOS's own starter (BootOnce): only to_arch() changes then.
To CalicOS: wait for the tests to end, then a full reset (after an ordinary one the network card may receive nothing).

Nothing of our network is in here. ~/.fleet/hp.json says:
    {"calicos": SSH name in CalicOS (onbox's too), "arch": SSH name in Arch, "stage": folder with CALICOS.EFI
     and files/{SWITCH.EFI,GRUB.CFG,GRUBENV.ARC}, "host": name in fleet, "worker": name in worker.py,
     "boxget": the program that copies to CalicOS, "partition": the EFI partition as Arch names it}

Exit 0: changed. 1: failed, the last line says how; nothing more is tried.
The caller holds the computer's lock of ~/bin/onbox.
"""
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import fleet  # noqa: E402

WORKER_DIR = Path(os.environ.get("WORKER_DIR", Path.home() / ".calicos-worker"))
BOOT = "C:/EFI/BOOT"


class Failed(Exception):
    pass


def config():
    """~/.fleet/hp.json with what has a usual value, or None: no such computer here."""
    try:
        c = json.loads((fleet.HOME / "hp.json").read_text())
    except (OSError, ValueError):
        return None
    if not all(k in c for k in ("calicos", "arch", "stage")):
        return None
    return {"host": "hp", "worker": "hp", "boxget": "~/bin/boxget", "partition": "/dev/nvme0n1p1", **c}


def address(name):
    given = os.environ.get("FLEET_BOXADDR")
    if given:
        return tuple(json.loads(given)[name])
    out = subprocess.run(["ssh", "-G", name], capture_output=True, text=True, stdin=subprocess.DEVNULL).stdout
    conf = dict(line.split(" ", 1) for line in out.splitlines() if " " in line)
    return conf.get("hostname", name), int(conf.get("port", 22))


def banner(name):
    """The first line of the SSH server there, "" if none answers."""
    try:
        with socket.create_connection(address(name), timeout=5) as s:
            s.settimeout(5)
            return s.recv(200).decode("latin-1")
    except (OSError, KeyError):
        return ""


def where(cfg):
    """"calicos", "arch" or None (nothing answers): which system runs."""
    b = banner(cfg["calicos"])
    if "CalicOS" in b:
        return "calicos"
    if not b.startswith("SSH-"):
        b = banner(cfg["arch"])
    return "arch" if b.startswith("SSH-") and "CalicOS" not in b else None


class Switch:
    def __init__(self, cfg):
        self.cfg = cfg

    # ---- what touches the outside: the tests replace these ------------------------------------

    def run(self, argv, timeout):
        """-> (exit code, output). One that takes too long is 124."""
        try:
            r = subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                               timeout=timeout)
        except subprocess.TimeoutExpired:
            return 124, f"no answer in {timeout} s"
        except OSError as e:
            return 127, str(e)
        return r.returncode, r.stdout.replace(b"\0", b"").decode("latin-1")

    def sleep(self, seconds):
        time.sleep(seconds)

    def banner(self):
        return banner(self.cfg["calicos"])

    def fleet(self, on):
        fleet.cmd_switch(self.cfg["host"], not on)

    def worker(self, what):
        return self.run([sys.executable, "-B", str(HERE / "worker.py"), what, self.cfg["worker"]], 800)

    # ---- steps ---------------------------------------------------------------------------------

    def say(self, text):
        print(f"{time.strftime('%H:%M:%S')} {text}", flush=True)

    def calicos(self, code, timeout=60):
        """One command in CalicOS; the last two lines it printed."""
        _, out = self.run(["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", self.cfg["calicos"], code], timeout)
        self.say("CalicOS: " + " | ".join(out.strip().splitlines()[-2:]))
        return "\n".join(out.splitlines()[-2:])

    def arch(self, command, timeout=120, connect=5):
        return self.run(["ssh", "-o", "BatchMode=yes", "-o", f"ConnectTimeout={connect}", self.cfg["arch"], command],
                        timeout)

    def same(self, a, b, size):
        """Both files there, of that size, byte for byte alike?"""
        out = self.calicos(f'I64 sa=0,sb=0,k;U8 *fa=FileRead("{BOOT}/{a}",&sa),*fb=FileRead("{BOOT}/{b}",&sb);'
                           'for (k=0;k<sa && k<sb && fa[k]==fb[k];k++);"sizes %d %d same %d\\n",sa,sb,k;')
        return f"sizes {size} {size} same {size}" in out

    def copy(self, source):
        self.calicos(f'Copy("{BOOT}/{source}","{BOOT}/BOOTX64.EFI");')

    def to_arch(self):
        stage = Path(self.cfg["stage"]).expanduser()
        files = {"SWITCH.EFI": stage / "files/SWITCH.EFI", "GRUB.CFG": stage / "files/GRUB.CFG",
                 "GRUBENV": stage / "files/GRUBENV.ARC", "CALICOS.EFI": stage / "CALICOS.EFI"}
        missing = [str(f) for f in files.values() if not f.is_file()]
        if missing:
            self.worker("release")
            raise Failed(f"missing: {', '.join(missing)}; nothing changed")
        loader, switch = files["CALICOS.EFI"].stat().st_size, files["SWITCH.EFI"].stat().st_size
        code, out = self.worker("hold")
        if code:
            raise Failed(f"the test worker can't be held ({out.strip()[-200:]}); nothing changed")
        with tempfile.TemporaryDirectory() as tmp:
            for name, source in files.items():
                shutil.copyfile(source, Path(tmp) / name)
            code, out = self.run([str(Path(self.cfg["boxget"]).expanduser()), self.cfg["calicos"], BOOT,
                                  *(str(Path(tmp) / n) for n in files)], 120)
        if code:
            self.worker("release")
            raise Failed(f"copying the switch files failed ({out.strip()[-200:]}); the loader is unchanged, no restart")
        if not self.same("BOOTX64.EFI", "CALICOS.EFI", loader):
            self.worker("release")
            raise Failed("another loader is there than the one in the stage folder: nothing changed, no restart")
        self.copy("SWITCH.EFI")
        if not self.same("BOOTX64.EFI", "SWITCH.EFI", switch):
            self.copy("CALICOS.EFI")
            if not self.same("BOOTX64.EFI", "CALICOS.EFI", loader):
                # The hold stays: a job that restarts the computer would start it with this
                raise Failed("THE LOADER IS NOT BACK: don't restart it before BOOTX64.EFI is CALICOS.EFI again")
            self.worker("release")
            raise Failed("the switch couldn't be set; the loader is back, no restart")
        self.say("the switch is set")
        self.calicos("Reboot;", 15)
        for _ in range(60):
            self.sleep(2)
            if self.arch("true", 20, 3)[0] == 0:
                break
        part, boot = self.cfg["partition"], "/sys/kernel/reboot"
        code, out = self.arch(
            f'set -e; [ "$(findmnt -no FSTYPE /)" = ext4 ]; P={part}; if findmnt -S $P >/dev/null; then exit 1; fi; '
            'D=$(mktemp -d); trap "cd /; sync; umount $D && rmdir $D; blockdev --setro $P" EXIT; blockdev --setrw $P; '
            f'mount $P $D; cd $D/EFI/BOOT; [ "$(stat -c %s CALICOS.EFI)" = {loader} ]; cp CALICOS.EFI NEW.EFI; sync; '
            'cmp NEW.EFI CALICOS.EFI; mv NEW.EFI BOOTX64.EFI; sync; cmp BOOTX64.EFI CALICOS.EFI; '
            f'echo pci > {boot}/type; echo cold > {boot}/mode; echo "Arch is up, the next restart is CalicOS"; uptime || true')
        self.say(out.strip())
        if code or "the next restart is CalicOS" not in out:
            raise Failed("Arch isn't there, or the loader isn't back")
        self.fleet(True)

    def to_calicos(self):
        self.fleet(False)
        said = None
        for _ in range(200):
            out = self.arch("pgrep -c qemu-system", 30)[1].split()
            if out[-1:] == ["0"]:
                break
            if out[-1:] != said:
                said = out[-1:]
                self.say(f"waits for the tests in Arch: {' '.join(said) or 'no answer'}")
            self.sleep(5)
        else:
            self.fleet(True)
            raise Failed("tests still run in Arch, or it doesn't answer: no restart")
        code, out = self.arch("echo pci > /sys/kernel/reboot/type; echo cold > /sys/kernel/reboot/mode; "
                              "systemd-run --on-active=1 systemctl reboot", 30)
        if code:
            self.fleet(True)
            raise Failed(f"Arch didn't take the restart ({out.strip()[-200:]})")
        self.sleep(25)
        for _ in range(40):
            if "CalicOS" in self.banner():
                self.say("CalicOS is up")
                self.worker("release")
                return
            self.sleep(2)
        raise Failed("CalicOS doesn't answer after the restart")

    def main(self, target):
        try:
            self.to_arch() if target == "arch" else self.to_calicos()
        except Exception as e:                  # whatever it is: said, and nothing more is tried
            why = str(e) if isinstance(e, Failed) else f"{type(e).__name__}: {e}"
            self.say("failed: " + " ".join(why.split()))     # one line: the scheduler tells the last one
            return 1
        return 0


def main(argv):
    cfg = config()
    if not cfg or argv not in (["arch"], ["calicos"]):
        sys.exit("fleet _hp arch|calicos (with ~/.fleet/hp.json)")
    return Switch(cfg).main(argv[0])
