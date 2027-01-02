#!/usr/bin/env python3
"""tools/hw_test.py against QEMU: python3 -B tools/tests/hw_test_vm.py build/calicos-REV.raw [CASE ...] [--keep]

A copy of the image gets keys made for this test only, and a stand-in for the HP's watchdog that writes down when
it is armed and stopped. SSH is reached through a port of this computer; the machine has no other network.
all: every test must pass, the watchdog must be armed before and stopped after each, and nothing may be left.
trial: two systems, the second on trial: hw_test.py must wait for its end, and restart only then.
stop: Ctrl-C in the middle of the storage test: tidied up, watchdog stopped, and the next test works.
poor: 2 GB, no sound card, no watchdog: "not tested" with the reason, not "fail".
broken: a lost cluster on the disk must be found; the machine stands still in the memory test and restarts, once
soon and once only after the time limit, as with a watchdog: each time "fail", and the next test goes on.
One machine at a time. 4 GB of memory. About 25 minutes.
"""
import base64
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

from cryptography.hazmat.primitives import serialization as ser
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv  # noqa: E402

FAKE_DOG = b"""//In place of tools/hp/Wdt.HC: the same functions, and a diary.
//The registers are Adam's: like the real ones they stay when this file is loaded again
if (!HashFind("dog_reg",adam_task->hash_table,HTT_GLBL_VAR)) Adam("I64 dog_reg[2]={0,0};");
I64 *wdt_reg=HashFind("dog_reg",adam_task->hash_table,HTT_GLBL_VAR)(CHashGlblVar *)->data_addr;
public U0 WdtRep()
{
  "Watchdog control %08X (run %d, fired %d, power-off %d, disabled %d), %d s left\\n",wdt_reg[0],wdt_reg[0]&1,0,0,0,wdt_reg[1];
}
U0 WdtNote(U8 *what)
{
  U8 *old=NULL,*b;
  if (FileFind("C:/Logs/Dog.TXT")) old=FileRead("C:/Logs/Dog.TXT");
  if (old) b=MStrPrint("%s%s",old,what);
  else b=StrNew(what);
  FileWrite("C:/Logs/Dog.TXT",b,StrLen(b));
  Free(old);
  Free(b);
}
public Bool WdtArm(I64 sec)
{
  wdt_reg[0]=1;
  wdt_reg[1]=sec;
  WdtNote("arm ");
  return TRUE;
}
public U0 WdtStop()
{
  wdt_reg[0]=0;
  WdtNote("stop ");
}
"""


def raw_key(key):
    return key.private_bytes(ser.Encoding.Raw, ser.PrivateFormat.Raw, ser.NoEncryption())


def raw_public(key):
    return key.public_key().public_bytes(ser.Encoding.Raw, ser.PublicFormat.Raw)


def keys(folder, port):
    """Keys for this test only. Returns Keys.HC; writes the SSH configuration for hw_test.py."""
    host, mine = Ed25519PrivateKey.generate(), Ed25519PrivateKey.generate()
    private = folder / "key"
    private.touch(0o600)
    private.write_bytes(mine.private_bytes(ser.Encoding.PEM, ser.PrivateFormat.OpenSSH, ser.NoEncryption()))
    public = host.public_key().public_bytes(ser.Encoding.OpenSSH, ser.PublicFormat.OpenSSH).decode()
    assert base64.b64decode(public.split()[1])[-32:] == raw_public(host)
    (folder / "known").write_text(f"hwtest {public}\n")
    (folder / "config").write_text(
        f"Host testvm\n HostName 127.0.0.1\n Port {port}\n User temple\n HostKeyAlias hwtest\n IdentityFile {private}\n"
        f" IdentitiesOnly yes\n IdentityAgent none\n UserKnownHostsFile {folder}/known\n GlobalKnownHostsFile /dev/null\n"
        " StrictHostKeyChecking yes\n")
    text = lambda b: ",".join(f"0x{x:02X}" for x in b)  # noqa: E731
    return (f"U8 ssh_host_seed[32]={{{text(raw_key(host))}}};\nI64 ssh_auth_num=1;\n"
            f"U8 ssh_auth_keys[32]={{{text(raw_public(mine))}}};\n").encode()


class Vm:
    def __init__(self, raw, folder, port, memory=4096, sound=True):
        shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "vars.fd")
        self.folder = folder
        self.vm = subprocess.Popen(
            ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", str(memory), "-rtc", "base=localtime",
             "-netdev", f"user,id=n,restrict=on,hostfwd=tcp:127.0.0.1:{port}-:22", "-device", "e1000,netdev=n",
             *(["-audiodev", "none,id=a", "-device", "intel-hda", "-device", "hda-output,audiodev=a"] if sound else []),
             "-display", "none", "-monitor", "stdio",
             "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
             "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/vars.fd",
             "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0"],
            stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
        threading.Thread(target=self.nudge, daemon=True).start()

    def say(self, text):
        try:
            self.vm.stdin.write(text.encode() + b"\n")
            self.vm.stdin.flush()
        except (BrokenPipeError, ValueError):
            pass

    def nudge(self):  # see slot_vm.start
        while self.vm.poll() is None:
            self.say("info status")
            time.sleep(0.25)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.say(f"screendump {self.folder}/end.ppm")
        time.sleep(1)
        self.vm.kill()
        self.vm.wait()


def lose(raw):
    """Mark the last free cluster of C as used, in both copies of the FAT, without a file it belongs to."""
    with raw.open("r+b") as f:
        f.seek(sv.C*512)
        b = f.read(512)
        first, copies, size = int.from_bytes(b[14:16], "little"), b[16], int.from_bytes(b[36:40], "little")
        count = (int.from_bytes(b[32:36], "little") - first - copies*size)//b[13]
        at = (sv.C + first)*512 + (count + 1)*4
        f.seek(at)
        assert f.read(4) == bytes(4)
        for i in range(copies):
            f.seek(at + i*size*512)
            f.write(b"\xff\xff\xff\x0f")


def freeze(vm, still):
    """The machine stands still, then restarts, as with a watchdog. Said again and again: once "stop" had no effect."""
    end = time.time() + still
    while time.time() < end:
        vm.say("stop")
        time.sleep(1)
    vm.say("system_reset")
    time.sleep(1)
    vm.say("cont")


def main():
    signal.signal(signal.SIGINT, signal.default_int_handler)    # Started in the background it is ignored, also in "stop"
    args = [a for a in sys.argv[1:] if a[0] != "-"]
    image, cases = Path(args[0]).resolve(), args[1:] or ["all", "trial", "stop", "poor", "broken"]
    folder = ROOT / "build/hwtestvm"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True, mode=0o700)
    raw, failed = folder / "disk.raw", 0
    c = f"{raw}@@{sv.C*512}"

    def say(ok, what):
        nonlocal failed
        failed += not ok
        print("ok  " if ok else "FAIL", what, flush=True)

    def put(name, data):
        sv.run("mcopy", "-o", "-i", c, "-", "::/" + name, data=data)

    def tool(out, *more, ctrl_c=0, hang=None):
        command = [sys.executable, "-B", ROOT / "tools/hw_test.py", "testvm", "--ssh-config", folder / "config",
                   "--name", "QEMU", "--out", out, *more]
        p = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        text = ""
        for line in p.stdout:
            print("     " + line, end="", flush=True)
            text += line
            if ctrl_c and "it runs there now" in line:      # Not by the time since its start: it got too fast for that
                threading.Timer(ctrl_c, p.send_signal, [signal.SIGINT]).start()
                ctrl_c = 0
            if hang and "it runs there now" in line:
                threading.Thread(target=freeze, args=hang, daemon=True).start()
                hang = None
        file = out / "hwtest-QEMU.json"
        return p.wait(), text, json.loads(file.read_text()) if file.exists() else {"tests": {}}

    def left(case):
        there = sv.run("mdir", "-b", "-i", c, "::/Temp", ok=False).decode()
        say("HwTest" not in there, f"{case}: its folder is gone")
        bin_ = sv.run("mdir", "-b", "-/", "-i", c, "::/RecycleBin", ok=False).decode()
        say("Large" not in bin_ and "Run.HC" not in bin_, f"{case}: nothing in the Recycle Bin")

    def dog():
        """Its diary. A command whose answer got lost is sent again: twice the same counts once."""
        said = sv.run("mtype", "-i", c, "::/Logs/Dog.TXT", ok=False).decode().split()
        return [w for i, w in enumerate(said) if not i or w != said[i - 1]]

    try:
        for case in cases:
            if (Path.home() / "upd/agents/VBOX-TURN").exists():
                print("VirtualBox has its turn, stopped")
                return 1
            with socket.socket() as s:
                s.bind(("127.0.0.1", 0))
                port = s.getsockname()[1]
            (folder / "key").unlink(missing_ok=True)
            secret = keys(folder, port)
            if case == "trial":
                sv.prepare(image, raw, False)
            else:
                sv.tagged(image, raw)
            put("etc/ssh/Keys.HC", secret)
            if case == "broken":
                lose(raw)
            if case != "poor":
                put("Home/Wdt.HC", FAKE_DOG)
            out = folder / case
            with Vm(raw, folder, port, 2048 if case == "poor" else 4096, case != "poor") as vm:
                if case == "all":
                    code, _, data = tool(out, "--watchdog")
                    for name, t in data["tests"].items():
                        want = "not tested" if name in ("update", "heard", "mouse and keyboard") else "pass"
                        say(t["result"] == want, f"all: {name} {t['result']} {t['why']}")
                    say(code == 0 and len(data["tests"]) == 12, f"all: ended with {code}")
                    say(dog() == ["arm", "stop"]*8, f"all: watchdog {' '.join(dog())}")
                elif case == "trial":
                    code, text, data = tool(out, "--no-watchdog", "--only", "restarts", "update")
                    v = data["tests"].get("update", {}).get("values")
                    say("waiting for its end" in text, "trial: it waited")
                    say(code == 0 and v and (v["active"], v["runs"], v["state"]) == ("B", "B", "settled"), f"trial: ended with {code}, {v}")
                    say(sv.state(raw) == ("B", "settled"), f"trial: the disk says {sv.state(raw)}")
                elif case == "stop":
                    code, _, data = tool(out, "--watchdog", "--only", "storage", "sqlite", ctrl_c=1)
                    say(code == 1 and data["tests"]["storage"]["why"] == "it was stopped by hand", f"stop: ended with {code}")
                    say(dog() == ["arm", "stop"], f"stop: watchdog {' '.join(dog())}")
                    left(case)
                    code, _, data = tool(out, "--watchdog", "--only", "cpu", "storage")
                    say(code == 0, "stop: the next tests pass")
                elif case == "poor":
                    code, _, data = tool(out, "--no-watchdog", "--only", "sound", "memory")
                    for name in ("sound", "memory"):
                        t = data["tests"][name]
                        say(t["result"] == "not tested" and t["why"], f"poor: {name} {t['result']}, because {t['why']}")
                    code2, _, data = tool(out, "--watchdog", "--only", "cpu", "clock")
                    t = data["tests"]
                    say(code == 0 and all(t[n]["result"] == "not tested" and "watchdog" in t[n]["why"] for n in ("cpu", "clock")),
                        f"poor: without its watchdog, cpu {t['cpu']['result']}, because {t['cpu']['why']}")
                elif case == "broken":
                    code, _, data = tool(out, "--watchdog", "--only", "memory", "storage", "sqlite", hang=(vm, 15))
                    t = data["tests"]
                    say(code == 1 and "restarted by itself" in t["memory"]["why"], f"broken: memory {t['memory']['why']}")
                    say(t["storage"]["result"] == "fail" and "before anything was written" in t["storage"]["why"],
                        f"broken: storage {t['storage']['why']}")
                    say(t["sqlite"]["result"] == "pass", f"broken: sqlite {t['sqlite']['result']} {t['sqlite']['why']}")
                    left("broken, soon")
                    code, _, data = tool(out, "--watchdog", "--only", "memory", "sqlite", hang=(vm, 300))
                    t = data["tests"]
                    say(code == 1 and "The watchdog restarted it" in t["memory"]["why"], f"broken: memory {t['memory']['why']}")
                    say(t["sqlite"]["result"] == "pass", f"broken: sqlite {t['sqlite']['result']} {t['sqlite']['why']}")
                left(case)
            for f in out.glob("hwtest-*"):
                say("127.0.0.1" not in f.read_text(), f"{case}: no address in {f.name}")
    finally:
        for f in ("key", "known", "config"):
            (folder / f).unlink(missing_ok=True)
        if "--keep" not in sys.argv:
            raw.unlink(missing_ok=True)
    print(f"{failed} failed" if failed else "all passed")
    return int(bool(failed))


if __name__ == "__main__":
    os.umask(0o077)
    sys.exit(main())
