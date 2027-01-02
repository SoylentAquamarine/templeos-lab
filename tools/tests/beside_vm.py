#!/usr/bin/env python3
"""CalicOS beside a Linux, in QEMU: python3 -B tools/tests/beside_vm.py IMAGE [PART...] [--key UPDATEKEY]

A computer with two SATA disks like many: the large one has one ext4 partition, the small one an EFI partition
with Linux's boot loader and an ext4. tools/install_beside_linux.py puts CalicOS on them. "Linux" is systemd's boot
menu, which says LINUX-MARKER on the serial port. Nothing of Linux may change, to the last byte. Parts, in this order:

  install   the tool on the large disk: what it refuses, what it does, what it leaves alone
  start     started once; its drive C is right; a file is saved; the restart leads back to Linux
  again     the file is there; an update with tools/push_update.py (only with --key)
  renew     another build on the same partition: settings and Home stay
  second    everything moves to the small disk; C is there, though both disks have a CalicOS
  newer     a chipset without the old timer, as new Intel ones can be
  x2apic    firmware that leaves the local APIC in x2APIC mode
  x2back    into that mode and back in a running system
  dog       a kernel that hangs: the chipset's watchdog leads back to Linux (6 minutes)
  remove    the tool takes it away, the ext4 gets its room back

Their disks stay in build/beside for the next part. Keys for SSH are made for this run.
"""
import argparse
import hashlib
import os
import re
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.dont_write_bytecode = True
from tools import install_beside_linux as tool  # noqa: E402
from tools.tests.efi_m4 import GLOBAL, plain, variables, wide  # noqa: E402
from tools.tests.ssh_server_vm import keys_file  # noqa: E402

FW = Path("/usr/share/edk2/x64")
MENU = Path("/usr/lib/systemd/boot/efi/systemd-bootx64.efi")
WORK = ROOT / "build/beside"
BIG, SMALL, VARS = WORK / "big.raw", WORK / "small.raw", WORK / "vars.fd"
GIB = 1 << 30
ENV = dict(os.environ, MTOOLS_SKIP_CHECK="1")
FAILED = []


def say(ok, what, more=""):
    print("ok  " if ok else "FAIL", what, "" if ok else str(more)[-900:], flush=True)
    if not ok:
        FAILED.append(what)
    return bool(ok)


def run(*cmd, data=None, ok=True):
    r = subprocess.run([str(c) for c in cmd], input=data, capture_output=True, env=ENV)
    if ok and r.returncode:
        raise RuntimeError(f"{cmd[0]}: {(r.stderr or r.stdout).decode(errors='replace')[-500:]}")
    return r.stdout


def install(*args):
    r = subprocess.run([sys.executable, "-B", ROOT / "tools/install_beside_linux.py", *[str(a) for a in args]],
                       capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr


# ------------------------------------------------ the firmware's variables

def set_var(name, data):
    """Write a variable in OVMF's store, as the firmware would: the old one marked deleted, the new one behind all."""
    b = bytearray(VARS.read_bytes())
    at = struct.unpack_from("<H", b, 48)[0] + 28
    while b[at:at+2] == b"\xaa\x55":
        n, size = struct.unpack_from("<II", b, at+36)
        if b[at+60:at+60+n] == wide(name) and b[at+44:at+60] == GLOBAL:
            b[at+2] &= 0xFD
        at = (at + 60 + n + size + 3) & -4
    if data is not None:
        n = wide(name)
        new = struct.pack("<HBBIQ16xIII", 0x55AA, 0x3F, 0, 7, 0, 0, len(n), len(data)) + GLOBAL + n + data
        b[at:at+len(new)] = new
    VARS.write_bytes(b)


def option(title, disk, n, path):
    p = disk.parts[n]
    import uuid
    node = struct.pack("<BBHIQQ", 4, 1, 42, n, p["start"], p["size"]) + uuid.UUID(p["uuid"]).bytes_le + b"\2\2"
    name = wide(path)
    node += struct.pack("<BBH", 4, 4, 4 + len(name)) + name + b"\x7f\xff\4\0"
    return struct.pack("<IH", 1, len(node)) + wide(title) + node


def once(disk):
    """What 'efibootmgr --create-only' and '--bootnext' do."""
    d = tool.Disk(disk)
    set_var("Boot00C0", option("CalicOS", d, d.ours()[0], "\\EFI\\BOOT\\BOOTX64.EFI"))
    set_var("BootNext", b"\xC0\0")


def order():
    """The boot order, and the entries called CalicOS. (OVMF adds entries of its own at its first start.)"""
    v = variables(VARS)
    return v.get("BootOrder"), [k for k, x in v.items() if wide("CalicOS")[:-2] in x]


def order_kept(was):
    say(order() == (was[0], ["Boot00C0"]), "the firmware's boot order is as it was, no entry added", order())


# ------------------------------------------------ the computer

class Vm:
    def __init__(self, port, stop_at_restart=False, machine="q35", extra=()):
        self.serial = WORK / "serial"
        self.serial.unlink(missing_ok=True)
        self.vm = subprocess.Popen(
            ["qemu-system-x86_64", "-machine", machine, "-accel", "kvm", "-cpu", "host", "-smp", "4", "-m", "8192", "-display", "none",
             "-serial", f"file:{self.serial}", "-monitor", "stdio", "-global", "ICH9-LPC.noreboot=false",
             *(["-action", "reboot=shutdown"] if stop_at_restart else []),
             "-drive", f"if=pflash,format=raw,readonly=on,file={FW}/OVMF_CODE.4m.fd",
             "-drive", f"if=pflash,format=raw,file={VARS}",
             "-drive", f"id=a,if=none,format=raw,cache=unsafe,discard=ignore,file={BIG}", "-device", "ide-hd,drive=a,bus=ide.0",
             "-drive", f"id=b,if=none,format=raw,cache=unsafe,discard=ignore,file={SMALL}", "-device", "ide-hd,drive=b,bus=ide.2",
             "-nic", f"user,model=e1000e,hostfwd=tcp:127.0.0.1:{port}-:22", *extra],
            stdin=subprocess.PIPE, stdout=open(WORK / "monitor.txt", "wb"))

    def __enter__(self):
        return self

    def __exit__(self, *_):
        if self.vm.poll() is None:
            self.screen("last")
            self.tell("quit")
            try:
                self.vm.wait(20)
            except subprocess.TimeoutExpired:
                self.vm.kill()
                self.vm.wait()

    def tell(self, command):
        try:
            self.vm.stdin.write(command.encode() + b"\n")
            self.vm.stdin.flush()
        except OSError:
            pass

    def screen(self, name):
        self.tell(f"screendump {WORK}/{name}.ppm")
        time.sleep(1)

    def evidence(self, name):
        """What the machine does now: the picture, the serial log, and twice the registers of all processors."""
        at = WORK / f"evidence-{name}"
        at.mkdir(exist_ok=True)
        old = (WORK / "monitor.txt").stat().st_size
        for _ in range(2):
            for command in ("info registers -a", "info lapic", "info pic", "info status", "x /80gx $rsp", "x /40gx $rbp"):
                self.tell(command)
            time.sleep(1)
        self.screen(f"evidence-{name}/screen")
        (at / "monitor.txt").write_bytes((WORK / "monitor.txt").read_bytes()[old:])
        shutil.copyfile(self.serial, at / "serial")
        print(f"     kept in {at}", flush=True)

    def text(self):
        return plain(self.serial.read_bytes().decode("latin-1")) if self.serial.exists() else ""

    def wait(self, seconds, until):
        """QEMU sometimes misses that a read has finished until its monitor is used: see slot_vm.py."""
        end = time.time() + seconds
        while time.time() < end and self.vm.poll() is None:
            if r := until():
                return r
            self.tell("info status")
            time.sleep(1)
        return until()

    def linux(self, seconds=120, count=1):
        return self.wait(seconds, lambda: self.text().count("LINUX-MARKER") >= count)


def ssh_options(port):
    return ["-F", "none", "-p", str(port), "-i", str(WORK / "keys/user"), "-o", "IdentitiesOnly=yes", "-o", "IdentityAgent=none",
            "-o", f"UserKnownHostsFile={WORK}/keys/known", "-o", "GlobalKnownHostsFile=none", "-o", "HostKeyAlias=calicos",
            "-o", "StrictHostKeyChecking=yes", "-o", "BatchMode=yes", "-o", "LogLevel=ERROR", "-o", "ConnectTimeout=5"]


def ssh(port, code, seconds=40):
    try:
        r = subprocess.run(["ssh", "-n", *ssh_options(port), "temple@127.0.0.1", code], capture_output=True, timeout=seconds)
        return r.stdout.decode("latin-1").replace("\r", "")
    except subprocess.TimeoutExpired:
        return ""


def up(vm, port, seconds=240):
    return vm.wait(seconds, lambda: "up-ok" in ssh(port, 'if (desktop_drawn) "up-ok\\n";', 15))


def free_port():
    with socket.create_server(("127.0.0.1", 0)) as s:
        return s.getsockname()[1]


# ------------------------------------------------ the disks

def piece(path, start, size):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        f.seek(start * 512)
        left = size * 512
        while left:
            b = f.read(min(left, 1 << 24))
            h.update(b)
            left -= len(b)
    return h.hexdigest()


def linux_state():
    """Every byte of every partition that isn't ours."""
    res = {}
    for path in (BIG, SMALL):
        d = tool.Disk(path)
        for n, p in d.parts.items():
            if p.get("name") != tool.NAME:
                res[f"{path.name} {n} {p.get('name', '')}"] = piece(path, p["start"], p["size"])
    return res


def state_kept(was, what):
    now = linux_state()
    say(now == was, f"{what}: not a byte of Linux's partitions has changed ({len(was)} compared)",
        [k for k in was if was[k] != now.get(k)])


def files_of(disk, n):
    """The files of an ext4, by checksum."""
    d = tool.Disk(disk)
    with tempfile.TemporaryDirectory(dir=WORK) as t:
        run("debugfs", "-R", f"rdump /stuff {t}", d.ext(n))
        return tool.tree(t)


def make_disks(image):
    shutil.rmtree(WORK, ignore_errors=True)
    (WORK / "keys").mkdir(parents=True)
    stuff = WORK / "stuff/stuff"
    for i in range(40):
        f = stuff / f"d{i % 5}/file{i}"
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_bytes(os.urandom(1 << (i % 24)))
    t = {BIG: (14 * GIB, [("data", tool.LINUX, None)]),
         SMALL: (8 * GIB, [("EFI", tool.ESP, 512 << 20), ("linux", tool.LINUX, 3 * GIB)])}
    for path, (size, parts) in t.items():
        with open(path, "wb") as f:
            f.truncate(size)
        lines = ["label: gpt"] + [", ".join((["size=%d" % (s // 512)] if s else []) + [f'type={k}, name="{n}"']) for n, k, s in parts]
        run("sfdisk", "-q", path, data="\n".join(lines).encode())
    for path, n in ((BIG, 1), (SMALL, 2)):
        p = tool.Disk(path).parts[n]
        run("mke2fs", "-q", "-t", "ext4", "-d", WORK / "stuff", "-E", f"offset={p['start'] * 512}", path, f"{p['size'] // 8 * 4}k")
    p = tool.Disk(SMALL).parts[1]
    run("mkfs.fat", "-F", "32", "-n", "EFI", f"--offset={p['start']}", SMALL, p["size"] // 2)
    esp = tool.Disk(SMALL).fat(1)
    run("mmd", "-i", esp, "::/EFI", "::/EFI/GRUB", "::/loader", "::/loader/entries")
    run("mcopy", "-i", esp, MENU, "::/EFI/GRUB/grubx64.efi")
    run("mcopy", "-i", esp, MENU, "::/EFI/GRUB/linux.efi")    # never started
    run("mcopy", "-i", esp, "-", "::/loader/loader.conf", data=b"timeout menu-force\nconsole-mode keep\n")
    run("mcopy", "-i", esp, "-", "::/loader/entries/linux.conf", data=b"title LINUX-MARKER\nefi /EFI/GRUB/linux.efi\n")
    shutil.copyfile(FW / "OVMF_VARS.4m.fd", VARS)
    set_var("Boot0000", option("GRUB", tool.Disk(SMALL), 1, "\\EFI\\GRUB\\grubx64.efi"))
    set_var("BootOrder", b"\0\0")
    shutil.copyfile(image, WORK / "source.raw")
    c = tool.source_of(WORK / "source.raw")
    run("mcopy", "-o", "-i", c, "-", "::/etc/ssh/Keys.HC", data=keys_file(WORK / "keys"))


# ------------------------------------------------ the parts

def part_install(a):
    make_disks(a.image)
    source, more = WORK / "source.raw", ("--backup", WORK / "backup")
    was, files = linux_state(), files_of(BIG, 1)
    say(len(files) == 40, "the test's ext4 has its files", files)
    for what, args, want in (("no room", ("--disk", BIG), "no free piece"), ("too little room", ("--disk", BIG, "--shrink", 1, "--size", "13G"), "are free"),
                             ("no such partition", ("--disk", BIG, "--shrink", 3), "no partition 3"),
                             ("Linux's EFI partition", ("--disk", SMALL, "--shrink", 1), "not a Linux one"),
                             ("an old table", ("--disk", source), "no GPT")):
        code, text = install("install", source, *args, "--yes", *more)
        say(code == 1 and want in text, f"refused: {what}", text)
    code, text = install("install", source, "--disk", BIG, "--shrink", 1, "--size", "4G", *more)
    say(code == 0 and "Nothing has been changed" in text and linux_state() == was, "without --yes it only says what it would do", text)
    print(text)
    code, text = install("install", source, "--disk", BIG, "--shrink", 1, "--size", "4G", "--yes", "--clock", "utc", *more)
    say(code == 0 and "written and compared" in text, "installed on the large disk", text)
    code, text = install("install", source, "--disk", BIG, "--shrink", 1, "--size", "4G", "--yes", *more)
    say(code == 1 and "already" in text, "not a second time", text)
    now = linux_state()
    say({k: v for k, v in now.items() if "big" not in k} == {k: v for k, v in was.items() if "big" not in k},
        "the small disk is as it was, to the last byte")
    say(files_of(BIG, 1) == files, "all files of the ext4 that got smaller are there and right")
    with Vm(free_port()) as vm:
        say(vm.linux(), "the computer still starts Linux by itself", vm.text()[-500:])


def part_start(a):
    was, first, port = linux_state(), order(), free_port()
    once(BIG)
    with Vm(port) as vm:
        say(up(vm, port), "CalicOS starts once, desktop and SSH are there", vm.text()[-500:])
        vm.screen("desktop")
        ours = tool.Disk(BIG)
        ours = ours.parts[ours.ours()[0]]
        drives = ssh(port, 'I64 i;CDrv *dv;for (i=0;i<26;i++) {dv=&blkdev.drvs[i];if (dv->dv_signature==DRV_SIGNATURE_VAL) "DRV %c %d %d type %d\\n",i+65,dv->drv_offset,dv->bd->max_blk,dv->fs_type;}')
        print(drives)
        say(f"DRV C {ours['start']} " in drives, "C is the partition it was started from", drives)
        esp = tool.Disk(SMALL).parts[1]["start"]
        say(not re.search(rf"DRV . {esp} {SMALL.stat().st_size // 512 - 1} type 3", drives) and "DRV D" not in drives,
            "Linux's EFI partition has no letter", drives)
        check = ssh(port, '"problems %d\\n",DiskCheck(\'C\');', 120)
        say("problems 0\n" in check, "CalicOS's own check finds nothing wrong on its partition", check)
        say("4 processors" in ssh(port, '"%d processors\\n",mp_cnt;'), "4 processors run")
        ssh(port, 'FileWrite("C:/Home/Beside.TXT","still here",10);')
        end = time.time() + 60
        while time.time() < end and "off" not in (dog := ssh(port, '"TCO %04X %s\\n",InU16(0x668),"";if (InU16(0x668)&0x800) "off\\n";')):
            time.sleep(3)
        say("off" in dog, "the watchdog was stopped once the desktop was there", dog)
        ssh(port, 'Spawn(&Reboot,NULL,"Reboot");', 15)
        say(vm.linux(150), "the restart leads back to Linux", vm.text()[-500:])
    order_kept(first)
    state_kept(was, "one start of CalicOS")
    out = WORK / "logs"
    shutil.rmtree(out, ignore_errors=True)
    code, text = install("logs", "--disk", BIG, out)
    say(code == 0 and (out / "TOSLOAD.TXT").exists() and (out / "Logs/Start.TXT").exists(), "the tool gets its logs", text)
    log = (out / "TOSLOAD.TXT").read_text(errors="replace")
    say("boot list left alone" in log and "Watchdog: restart" in log, "the loader's log", log)
    print((out / "Logs/Start.TXT").read_text(errors="replace")[:1500])


def part_again(a):
    was, first, port = linux_state(), order(), free_port()
    once(BIG)
    update = None
    try:
        with Vm(port, stop_at_restart=True) as vm:
            say(up(vm, port), "CalicOS starts again", vm.text()[-500:])
            say("still here" in ssh(port, '"%s\\n",FileRead("C:/Home/Beside.TXT");'), "the file it saved is there")
            if not a.key:
                print("no --key: the update isn't tried")
                return
            # push_update.py calls ssh by a name from ~/.ssh/config: ours comes first in PATH
            box = WORK / "bin"
            box.mkdir(exist_ok=True)
            words = " ".join(f"'{w}'" for w in ssh_options(port))
            (box / "ssh").write_text(f'#!/bin/bash\nc="${{@: -1}}"\nexec /usr/bin/ssh -n {words} temple@127.0.0.1 "$c"\n')
            (box / "ssh").chmod(0o755)
            serve = free_port()
            log = open(WORK / "push.txt", "w")
            # 10.0.2.2 is this computer as the guest sees it. The server listens here, so it needs both names.
            code = ("import runpy,sys,socket,subprocess\n"
                    "P=subprocess.Popen\nC=socket.create_connection\n"
                    "def p(c,*a,**k): return P(['127.0.0.1' if x=='10.0.2.2' else x for x in c],*a,**k)\n"
                    "subprocess.Popen=p\n"
                    "socket.create_connection=lambda a,*r,**k: C(('127.0.0.1',a[1]),*r,**k)\n"
                    "sys.argv=sys.argv[1:]\nrunpy.run_path(sys.argv[0],run_name='__main__')\n")
            update = subprocess.Popen([sys.executable, "-B", "-c", code, ROOT / "tools/push_update.py", a.image, "--key", a.key,
                                       "--version", "999.0.0", "--hosts", "beside", "--address", "10.0.2.2", "--port", str(serve)],
                                      env=dict(os.environ, PATH=f"{box}:{os.environ['PATH']}"), stdout=log, stderr=log)
            vm.wait(420, lambda: update.poll() is not None)     # until the guest restarts itself
            say(vm.vm.poll() is not None and update.poll() is None, "the update is made, and the computer restarts",
                (WORK / "push.txt").read_text())
        once(BIG)
        with Vm(port) as vm:
            vm.wait(420, lambda: update.poll() is not None)
            text = (WORK / "push.txt").read_text()
            say(update.poll() == 0 and "all updated" in text, "the new version was tried and stays", text)
            print(text)
    finally:
        if update and update.poll() is None:
            update.terminate()
    d = tool.Disk(BIG)
    say(b"keep-boot-list" in run("mtype", "-i", d.fat(d.ours()[0]), "::/STARTUP.TXT"), "STARTUP.TXT is still there")
    order_kept(first)
    state_kept(was, "an update")


BROKEN = 3


def spoil(path, at):
    """Zeros where folders name themselves and the one above, as mcopy -b leaves them. In two folders below /System"""
    with open(path, "r+b") as f:
        def get(where, size):
            f.seek(at + where)
            return f.read(size)
        b = get(0, 512)
        size = b[13] * 512
        data = (int.from_bytes(b[14:16], "little") + b[16] * int.from_bytes(b[36:40], "little")) * 512

        def folder(c, name):
            b = get(data + (c - 2) * size, size)
            for i in range(0, size, 32):
                if b[i+11] & 16 and b[i+11] != 15 and (b[i:i+11] == name or not name and b[i] not in b"\0.\xe5"):
                    return int.from_bytes(b[i+20:i+22], "little") << 16 | int.from_bytes(b[i+26:i+28], "little")
            raise RuntimeError(f"no folder {name}")
        system = folder(int.from_bytes(b[44:48], "little"), b"SYSTEM     ")
        below = folder(system, b"")
        for c, i in ((system, 0), (below, 0), (below, 32)):
            for off in (20, 26):
                f.seek(at + data + (c - 2) * size + i + off)
                f.write(b"\0\0")


def part_renew(a):
    """Another build on the same partition: here the same one. Settings and Home stay."""
    was, first = linux_state(), order()
    d = tool.Disk(BIG)
    n = d.ours()[0]
    table, key = run("sfdisk", "--dump", BIG), run("mtype", "-i", d.fat(n), "::/etc/ssh/Keys.HC")
    run("mcopy", "-o", "-i", d.fat(n), "-", "::/Home/Kept.TXT", data=b"kept")
    run("mcopy", "-o", "-i", d.fat(n), "-", "::/System/Gone.TXT", data=b"gone")
    code, text = install("renew", a.image, "--disk", BIG, "--backup", WORK / "backup")
    say(code == 0 and "Nothing has been changed" in text and run("mtype", "-i", d.fat(n), "::/System/Gone.TXT"), "renew only says what it would do", text)
    code, text = install("renew", a.image, "--disk", BIG, "--yes", "--backup", WORK / "backup")
    say(code == 0 and run("sfdisk", "--dump", BIG) == table, "another build is on the partition, the table is the same", text)
    say(run("mtype", "-i", d.fat(n), "::/etc/ssh/Keys.HC") == key and run("mtype", "-i", d.fat(n), "::/Home/Kept.TXT") == b"kept"
        and b"Gone" not in run("mdir", "-b", "-i", d.fat(n), "::/System"), "its key and its Home are still there, the rest is new")
    say(b"clock_utc=1" in run("mtype", "-i", d.fat(n), "::/etc/Settings.TXT"), "what the clock holds is still in the settings")
    at = d.parts[n]["start"] * 512
    say(tool.dots(BIG, at) == 0, "every folder names its own place")
    spoil(BIG, at)
    say(tool.dots(BIG, at) == BROKEN, "three entries are wrong now, for CalicOS's check")
    once(BIG)
    port = free_port()
    with Vm(port) as vm:
        say(up(vm, port), "it starts", vm.text()[-500:])
        say("problems 0\n" not in (bad := ssh(port, '"problems %d\\n",DiskCheck(\'C\');', 120)) and "problems" in bad, "CalicOS's check sees folders that name the wrong place", bad)
        fixed = ssh(port, '"problems %d\\n",DiskCheck(\'C\',TRUE);', 120)
        say("problems 0\n" in fixed and f"{BROKEN} entries put right" in fixed, "and puts them right", fixed)
        again = ssh(port, '"problems %d\\n",DiskCheck(\'C\');', 120)
        say("problems 0\n" in again, "then it finds nothing", again)
        ssh(port, 'Spawn(&Reboot,NULL,"Reboot");', 15)
        say(vm.linux(150), "the restart leads back to Linux", vm.text()[-500:])
    order_kept(first)
    state_kept(was, "renewing")


def part_second(a):
    was, first = linux_state(), order()
    code, text = install("install", BIG, "--disk", SMALL, "--size", "3G", "--yes", "--backup", WORK / "backup")
    say(code == 0, "the CalicOS of the large disk is put on the small one, with all its files", text)
    state_kept(was, "the second install")
    once(SMALL)
    port = free_port()
    with Vm(port) as vm:
        say(up(vm, port), "it starts from the small disk", vm.text()[-500:])
        d = tool.Disk(SMALL)
        want = f"C {d.parts[d.ours()[0]]['start']} {SMALL.stat().st_size // 512 - 1}"
        got = ssh(port, 'CDrv *dv=Let2Drv(\'C\');"C %d %d\\n",dv->drv_offset,dv->bd->max_blk;')
        say(want in got, "C is on the second disk, though the first has a CalicOS too", got)
        say("still here" in ssh(port, '"%s\\n",FileRead("C:/Home/Beside.TXT");'), "the files moved along")
        ssh(port, 'FileWrite("C:/Home/Second.TXT","x",1);')
        ssh(port, 'Spawn(&Reboot,NULL,"Reboot");', 15)
        say(vm.linux(150), "the restart leads back to Linux", vm.text()[-500:])
    say(b"Second" not in run("mdir", "-b", "-i", tool.Disk(BIG).fat(tool.Disk(BIG).ours()[0]), "::/Home"), "the first CalicOS was left alone")
    order_kept(first)
    state_kept(was, "a start from the small disk")


X2APIC = r'''U0 X2(I64 own)
{
  CHashExport *e=HashFind("_LAPIC_XAPIC",Fs->hash_table,HTT_EXPORT_SYS_SYM),
	*p=HashFind("LapicPic",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  I64 (*back)(),was,a,b,lint,r1,r2,j;
  U0 (*pic)();
  Bool (*ticks)();
  CHashExport *q=HashFind("TimerFromApic",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  U32 *reg=dev.uncached_alias+LAPIC_BASE;
  if (!e || !p || !q) {"X2 missing\n";return;}
  back=e->val;
  pic=p->val;
  ticks=q->val;
  was=reg[12];	//The version
  PUSHFD
  CLI
  SetMSR(0x1B,LAPIC_BASE|0xD00);	//As some firmware leaves it
  a=reg[12];
  r1=(*back)();
  r2=(*back)();
  b=reg[12];
  lint=reg[(LAPIC_LVT_LINT0-LAPIC_BASE)>>2];
  reg[(LAPIC_SVR-LAPIC_BASE)>>2]|=0x100;
  (*pic)();
  if (own) (*ticks)();	//As at a start: after the way back
  POPFD
  j=cnts.jiffies;
  Busy(300000);
  "X2 was %X in between %X then %X found %d %d lint %X ticks %d\n",was,a,b,r1,r2,lint,cnts.jiffies-j;
}
X2(%d);'''


def part_newer(a):
    """Without the old timer, and then without the HPET too: the ticks come from the processor's own timer."""
    for machine in MACHINES[:2]:
        newer(machine)


def part_x2apic(a):
    """Firmware that hands over in x2APIC mode: switched on at the kernel's first instruction. With and without
    the old timer and the HPET."""
    for machine in MACHINES:
        newer(machine, "handover")


def part_x2back(a):
    """The same way there and back in a system that runs."""
    for machine in MACHINES:
        newer(machine, "running")


MACHINES = "q35,pit=off", "q35,pit=off,hpet=off", "q35"


def x2apic_on(vm, entry):
    """At the kernel's first instruction, 32-bit code without paging: the first processor's local APIC into
    x2APIC mode, by instructions of our own in the same place. Then all is as it was."""
    from tools.tests.efi_m6 import Gdb
    for _ in range(60):
        if (WORK / "gdb").exists():
            break
        time.sleep(0.5)
    gdb = Gdb(WORK / "gdb")
    gdb.s.settimeout(150)
    gdb.run_to(0x7C20 + entry)
    regs, free = gdb("g"), 0x7C20 + entry
    kept = gdb(f"m{free:x},10")
    code = bytes.fromhex("b91b000000 0f32 0d000c0000 0f30 90".replace(" ", ""))  # ECX=1B, RDMSR, OR EAX,C00, WRMSR
    gdb(f"M{free:x},{len(code):x}:{code.hex()}")
    gdb.run_to(free + len(code) - 1)
    old = (WORK / "monitor.txt").stat().st_size
    vm.tell("info lapic")
    time.sleep(1)
    print("     " + (WORK / "monitor.txt").read_bytes()[old:].decode("latin-1").replace("\r", "")[-1500:].split("\n(qemu)")[0][:300].replace("\n", " | "))
    gdb(f"M{free:x},10:{kept}")
    gdb("G" + regs)
    gdb.close()


def newer(machine, x2=""):
    was, port = linux_state(), free_port()
    name = f"{x2 or 'plain'}-{machine.replace(',', '-').replace('=', '-')}"
    once(BIG)
    (WORK / "gdb").unlink(missing_ok=True)
    extra = ("-gdb", f"unix:{WORK}/gdb,server=on,wait=off", "-S") if x2 == "handover" else ()
    with Vm(port, machine=machine, extra=extra) as vm:
        if extra:
            from tools.tests.efi_m6 import spin
            d = tool.Disk(BIG)
            x2apic_on(vm, spin(run("mtype", "-i", d.fat(d.ours()[0]), "::/Kernel.BIN.C"), b"K")[1])
        ok = say(up(vm, port, 150), f"{name}: it starts", vm.text()[-500:])
        if ok and x2 == "handover":
            got = ssh(port, '"was %d version %X\\n",*(HashFind("lapic_x2",Fs->hash_table,HTT_EXPORT_SYS_SYM)(CHashExport *)->val)(Bool *),*(dev.uncached_alias+LAPIC_BASE+0x30)(U32 *);')
            say(re.search(r"was 1 version [0-9A-F]{1,7}\n", got), f"{name}: the kernel found x2APIC mode and left it", got)
        if ok:
            got = ssh(port, 'I64 j=cnts.jiffies,t=SysTimerRead;F64 b=tS;Sleep(3000);"T %d ms, %5.2f s, %d of the old\\n",cnts.jiffies-j,tS-b,SysTimerRead-t;')
            m = re.search(r"T (\d+) ms, +([\d.]+) s, (\d+) of", got)
            ok = say(m and 2990 <= int(m[1]) <= 3100 and 2.9 < float(m[2]) < 3.2 and 3.4e6 < int(m[3]) < 3.9e6, f"{name}: its clocks are right", got)
        if ok and x2 == "running":
            got = ssh(port, X2APIC.replace("X2(%d)", "X2(0)" if machine == "q35" else "X2(1)"))
            m = re.search(r"X2 was (\w+) in between (\w+) then (\w+) found 1 0 lint (?:10000|700) ticks (\d+)", got)  # KVM keeps LINT0, a processor forgets it
            ok = say(m and m[1] == m[3] != m[2] and 250 < int(m[4]) < 350, f"{name}: back, and the timer's interrupt still comes", repr(got))
        if not ok:
            vm.evidence(name)
        got = ssh(port, 'Spawn(&Reboot,NULL,"Reboot");', 15)
        if not say(vm.linux(90), f"{name}: the restart leads back to Linux", repr(got)):
            vm.evidence(name + "-restart")
    state_kept(was, name)


def part_dog(a):
    """A kernel that stops at its first instruction."""
    from tools.tests.efi_m4 import stop_kernel
    was, first = linux_state(), order()
    d = tool.Disk(BIG)
    c = d.fat(d.ours()[0])
    names = [n for n in ("Kernel.BIN.C", "KernelB.BIN.C") if run("mdir", "-b", "-i", c, f"::/{n}", ok=False)]
    good = {n: run("mtype", "-i", c, f"::/{n}") for n in names}
    for n, k in good.items():
        run("mcopy", "-o", "-i", c, "-", f"::/{n}", data=stop_kernel(k, b"K"))
    once(BIG)
    try:
        with Vm(free_port()) as vm:
            began = time.time()
            vm.wait(60, lambda: False)
            say("LINUX-MARKER" not in vm.text(), "it hangs")
            vm.screen("hang")
            say(vm.linux(420), f"the watchdog restarts the computer into Linux after {time.time() - began:.0f} s", vm.text()[-500:])
    finally:
        for n, k in good.items():
            run("mcopy", "-o", "-i", c, "-", f"::/{n}", data=k)
    order_kept(first)
    state_kept(was, "a start that hangs")


def part_remove(a):
    files = files_of(BIG, 1)
    for disk, more in ((BIG, ("--grow",)), (SMALL, ())):
        if not tool.Disk(disk).ours():
            continue
        code, text = install("remove", "--disk", disk, "--backup", WORK / "backup", *more)
        say(code == 0 and "Nothing has been changed" in text and tool.Disk(disk).ours(), "remove only says what it would do", text)
        code, text = install("remove", "--disk", disk, "--backup", WORK / "backup", "--yes", *more)
        say(code == 0 and not tool.Disk(disk).ours(), f"CalicOS is off {disk.name}", text)
    p = tool.Disk(BIG).parts[1]
    say(p["size"] > 13.9 * GIB / 512 and len(files) == 40 and files_of(BIG, 1) == files, "the ext4 has its room back, and its files", p)
    with Vm(free_port()) as vm:
        say(vm.linux(), "Linux starts", vm.text()[-500:])


PARTS = {n[5:]: f for n, f in list(globals().items()) if n.startswith("part_")}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("image", type=Path)
    p.add_argument("parts", nargs="*", help="all by default")
    p.add_argument("--key", type=Path, help="the development key for updates")
    a = p.parse_args()
    a.image = a.image.resolve()
    for name in a.parts or PARTS:
        print(f"== {name}", flush=True)
        try:
            PARTS[name](a)
        except (RuntimeError, tool.No, OSError) as e:
            say(False, name, e)
    print(f"{len(FAILED)} failed" if FAILED else "all passed")
    return bool(FAILED)


if __name__ == "__main__":
    sys.exit(main())
