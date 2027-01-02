#!/usr/bin/env python3
"""The updater itself, in QEMU: python3 -B tools/tests/update_vm.py build/calicos-REV.raw --key KEY [--keep]

A disk with system A fetches an update from tools/update_server.py over QEMU's network, builds B,
restarts, tries it, and B must stay. Then B updates A the same way, and A goes back to B. Before each
update some files are spoiled, removed or added, so that fetching, copying and clearing out are all
needed. After each one the new folder is compared with the image, file by file. About 25 minutes: QEMU's SATA disk confirms every write.
With --old OLD.raw the disk starts as that older image: after the first update its big dictionary files must be
gone, from the version before and from D: too. The images must be built with KEY's public half in Update.HC;
OLD's is put there by the test.
Another case has a package signed with another key: nothing may change.
"""
import argparse
import hashlib
import re
import shutil
import socket
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv  # noqa: E402

D = 307326  # tools/build.sh: where the rescue copy begins

TASK = b"""U0 TestUpd(I64)
{
  U8 *st;
  while (!FileFind("::/Logs/Never") && (!HashFind("%s",Fs->hash_table,HTT_FUN) || !desktop_drawn))
    Sleep(500);
  ExeFile("::/Home/TestUpd2.HC");
}
Spawn(&TestUpd,NULL,"TestUpd");
"""
DO = {
    "update": b"""U8 *tst;
if (UpdInstall) tst="ready"; else tst=MStrPrint("no: %s",upd.err);
FileWrite("::/Logs/Upd.TXT",tst,StrLen(tst));
Sleep(1000);
if (!StrCmp(tst,"ready")) Reboot;
""",
    "back": b"""U8 *tst="no";
if (UpdGoBack) tst="ready";
FileWrite("::/Logs/Upd.TXT",tst,StrLen(tst));
Sleep(1000);
if (!StrCmp(tst,"ready")) Reboot;
"""}


def tree(raw, folder, top):
    """Every file below C's folder: name -> hash."""
    with tempfile.TemporaryDirectory(dir=folder) as d:
        sv.run("mcopy", "-s", "-Q", "-n", "-i", f"{raw}@@{sv.C*512}", "::/" + top, d)
        base = Path(d) / top
        return {p.relative_to(base).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
                for p in base.rglob("*") if p.is_file()}


def put(raw, name, data):
    sv.run("mcopy", "-o", "-i", f"{raw}@@{sv.C*512}", "-", "::/" + name, data=data)


def get(raw, name, at=sv.C):
    return sv.run("mtype", "-i", f"{raw}@@{at*512}", "::/" + name, ok=False)


def ask(raw, top, what):
    """Let the system in folder TOP do WHAT once its desktop and network are up."""
    once = sv.run("mtype", "-i", f"{raw}@@{sv.C*512}", f"::/{top}/StartUp/Once.HC")
    if once.count(sv.MARK) != 1:
        raise RuntimeError("Once.HC has changed: no place for the test")
    line = b'Adam("#include \\"::/Home/TestUpd\\";");\n'
    if line not in once:  # Twice would start two updates at once
        put(raw, f"{top}/StartUp/Once.HC", once.replace(sv.MARK, line + sv.MARK))
    name = {"update": b"UpdInstall", "back": b"UpdGoBack"}[what]
    put(raw, "Home/TestUpd.HC", TASK % name)
    put(raw, "Home/TestUpd2.HC", b"Cd(\"::/\");\nwhile (!net.ip) Sleep(500);\n" + DO[what])
    sv.run("mdel", "-i", f"{raw}@@{sv.C*512}", "::/Logs/Upd.TXT", ok=False)


def spoil(raw, top):
    """In the system that runs: something to fetch, something missing, something too many. Only files
    its desktop does without."""
    c = f"{raw}@@{sv.C*512}"
    put(raw, f"{top}/Help/ContextMenus.DD", b"This is an older one\n")
    sv.run("mdel", "-i", c, f"::/{top}/Network/Ssh/CryptoTest.HC")
    put(raw, f"{top}/Desktop/Gone.HC", b"Not in the new version\n")


def old_key(raw, key):
    """Let the older system accept KEY: its Update.HC is read again at every start."""
    from cryptography.hazmat.primitives import serialization as ser
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
    public = Ed25519PrivateKey.from_private_bytes(key.read_bytes()).public_key().public_bytes(
        ser.Encoding.Raw, ser.PublicFormat.Raw)
    name = "::/System/Update/Update.HC"
    source = (ROOT / "src" / name[3:]).read_bytes()  # OLD's is the same, but for the key
    sv.run("mdel", "-i", f"{raw}@@{sv.C*512}", name + ".Z", ok=False)
    new = "U8 upd_key[32]={\n  " + ",".join(f"0x{b:02X}" for b in public) + "};"
    source, n = re.subn(rb"U8 upd_key\[32\]=\{[^}]*\};", new.encode(), source)
    if n != 1:
        raise RuntimeError("no upd_key in Update.HC")
    put(raw, name[3:], source)


def dictionary(bad, label, raw, image, folder):
    """The files of every system on the disk are the image's own, and small."""
    for name in ("ACDefs.DATA", "ACWords.DATA.Z"):
        want = sv.run("mtype", "-i", f"{image}@@{sv.C*512}", "::/System/Adam/AutoComplete/" + name)
        for at, top in ((sv.C, "System"), (sv.C, "SystemB"), (D, "System")):
            have = get(raw, f"{top}/Adam/AutoComplete/{name}", at)
            if have != want:
                bad.append(f"{label}: {'D:' if at == D else 'C:'}/{top}: {name} has {len(have)} bytes")
        for at, top in ((sv.C, "System"), (sv.C, "SystemB"), (D, "System")):
            other = name[:-2] if name.endswith(".Z") else name + ".Z"
            if get(raw, f"{top}/Adam/AutoComplete/{other}", at):
                bad.append(f"{label}: {top}: {other} is still there")


def package(image, key, version, where):
    """VERSION must be newer than the image's own, or the updater refuses it: so 999."""
    shutil.rmtree(where, ignore_errors=True)
    subprocess.run([sys.executable, "-B", ROOT / "tools/make_update.py", "make", image, where, "--key", key,
                    "--version", version, "--date", "2026-12-30", "--allow-missing-notes"], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


class Server:
    def __init__(self, where, log):
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            self.port = s.getsockname()[1]
        self.log = open(log, "ab")
        self.process = subprocess.Popen([sys.executable, "-B", ROOT / "tools/update_server.py", where,
                                         "--port", str(self.port)], stdout=self.log, stderr=self.log)

    def stop(self):
        self.process.kill()
        self.process.wait()
        self.log.close()


def step(label, bad, raw, folder, where, seconds, until):
    server = Server(where, folder / "server.log")
    try:
        put(raw, "etc/Update.TXT", f"10.0.2.2 {server.port}\n".encode())
        gave_up = lambda s, w: until(s, w) or get(raw, "Logs/Upd.TXT").startswith(b"no:")
        took = sv.start(raw, folder, seconds, gave_up, nic="user,model=e1000")
    finally:
        server.stop()
    said = get(raw, "Logs/Upd.TXT").decode(errors="replace")
    print(f"{label}: after {took:.0f} s {sv.state(raw)}, said {said!r}", flush=True)
    return said


def same(bad, label, raw, folder, top, want):
    have = tree(raw, folder, top)
    for name in sorted(have.keys() | want.keys()):
        if have.get(name) != want.get(name):
            bad.append(f"{label}: {top}/{name} " + ("missing" if name not in have else
                                                    "too many" if name not in want else "different"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("--key", type=Path, required=True)
    parser.add_argument("--keep", action="store_true")
    parser.add_argument("--old", type=Path)
    args = parser.parse_args()
    folder = ROOT / "build/updatevm"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw, bad = folder / "disk.raw", []
    package(args.image, args.key, "999.0.0", folder / "one")
    package(args.image, args.key, "999.0.1", folder / "two")
    want = tree(args.image, folder, "System")
    sv.tagged(args.image, raw)
    kernel = get(raw, "Kernel.BIN.C")
    if args.old:
        sv.tagged(args.old, raw)
        old_key(raw, args.key)
        before = len(get(raw, "System/Adam/AutoComplete/ACDefs.DATA"))
        print(f"starting from {args.old.name}: meanings of {before} bytes", flush=True)

    # 1. A signature that isn't ours
    with tempfile.TemporaryDirectory() as d:  # The package tool takes no keys from a repository
        other = Path(d) / "other.key"
        other.write_bytes(b"\x07"*32)
        package(args.image, other, "999.0.2", folder / "false")
    ask(raw, "System", "update")
    said = step("false key", bad, raw, folder, folder / "false", 150, lambda s, w: get(raw, "Logs/Upd.TXT"))
    if "signed" not in said or sv.state(raw) is not None or b"SystemB" in sv.run("mdir", "-b", "-i", f"{raw}@@{sv.C*512}", "::/"):
        bad.append("a false signature wasn't refused, or something changed")

    # 2. A fetches B
    spoil(raw, "System")
    ask(raw, "System", "update")
    step("A to B", bad, raw, folder, folder / "one", 1200, lambda s, w: s == ("B", "settled"))
    if sv.state(raw) != ("B", "settled"):
        bad.append("B isn't the system in use")
    else:
        same(bad, "A to B", raw, folder, "SystemB", want)
        for at in (sv.C, sv.ESP):
            if get(raw, "KernelB.BIN.C", at) != kernel:
                bad.append(f"B's kernel at {at} is wrong")

        if args.old:
            dictionary(bad, "after the update", raw, args.image, folder)

        # 3. B fetches A
        spoil(raw, "SystemB")
        ask(raw, "SystemB", "update")
        step("B to A", bad, raw, folder, folder / "two", 1200, lambda s, w: s == ("A", "settled"))
        if sv.state(raw) != ("A", "settled"):
            bad.append("A isn't the system in use")
        else:
            same(bad, "B to A", raw, folder, "System", want)
            for at in (sv.C, sv.ESP):
                if get(raw, "Kernel.BIN.C", at) != kernel:
                    bad.append(f"A's kernel at {at} is wrong")

            # 4. Go back
            ask(raw, "System", "back")
            step("go back", bad, raw, folder, folder / "two", 120, lambda s, w: s == ("B", "settled"))
            if sv.state(raw) != ("B", "settled"):
                bad.append("going back didn't choose B")
    for line in bad[:20]:
        print("FAIL", line)
    print("FAILED" if bad else "all passed")
    if not args.keep and not bad:
        shutil.rmtree(folder)
    return int(bool(bad))


if __name__ == "__main__":
    sys.exit(main())
