#!/usr/bin/env python3
"""The tests written in HolyC that run inside CalicOS: python3 -B tools/tests/hc_vm.py build/calicos-REV.raw

BgLogT.HC: what a task without a window prints goes to the system log. SlotAliasT.HC: the name System follows the
running system. SlotRecT.HC: SlotRec.HC gives the answers of slot_rec.py in the cases of slot_rec_vectors.py. One
virtual machine, one terminal, one after the other; what each printed is read from the disk. About a minute.
"""
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv  # noqa: E402

CASES = 3000
TESTS = ("BgLogT", "SlotAliasT", "SlotRecT")
# Runs in a terminal of its own. Each test's output is what the terminal shows afterwards
RUNNER = r'''
U0 HcOne(U8 *name)
{
  U8 *file=MStrPrint("::/Home/%s.HC",name),*out=MStrPrint("::/Home/%s.TXT",name),*s;
  I64 size;
  DocClear;
  ExeFile(file);
  s=DocSave(DocPut,&size);
  FileWrite(out,s,size);
  Free(s);
  Free(out);
  Free(file);
}
while (!desktop_drawn || tS<25) Sleep(500);
Sleep(3000);
''' + "".join(f'HcOne("{name}");\n' for name in TESTS) + 'FileWrite("::/Home/HcDone.TXT","done",4);\n'


def clear(raw):
    """Take out what an earlier run left: an image can come from one, and its results would count."""
    for name in (*TESTS, "HcDone"):
        sv.run("mdel", "-i", f"{raw}@@{sv.C*512}", f"::/Home/{name}.TXT", ok=False)


def verdicts(said):
    """-> {test: what is wrong, or None}"""
    bg, alias, rec = (said[name] for name in TESTS)
    oks = sum(line.startswith("ok ") for line in alias.splitlines())
    return {
        "BgLogT": None if "PASS" in bg and "FAIL" not in bg else bg[-600:],
        "SlotAliasT": None if oks == 12 and "done" in alias and "FAIL" not in alias else f"{oks} of 12: {alias[-600:]}",
        "SlotRecT": None if f"{CASES} cases" in rec and " 0 wrong" in rec else rec[-600:],
    }


def main():
    image, folder = Path(sys.argv[1]).resolve(), ROOT / "build/hcvm"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "disk.raw"
    sv.tagged(image, raw)
    clear(raw)
    c = f"{raw}@@{sv.C*512}"
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    if once.count(sv.MARK) != 1:
        raise RuntimeError("Once.HC has changed: no place for the test")
    sv.run("mcopy", "-o", "-i", c, "-", "::/System/StartUp/Once.HC",
           data=once.replace(sv.MARK, b'User("#include \\"::/Home/HcT\\";\\n");\n' + sv.MARK))
    sv.run("mmd", "-i", c, "::/Temp", ok=False)
    vectors = folder / "SlotRec.DAT"
    subprocess.run([sys.executable, "-B", "-m", "tools.tests.slot_rec_vectors", str(vectors), str(CASES)],
                   cwd=ROOT, check=True)
    sv.run("mcopy", "-o", "-i", c, vectors, "::/Temp/SlotRec.DAT")
    # The image's own SlotRec.HC is what is tested
    sv.run("mcopy", "-o", "-i", c, "-", "::/Temp/SlotRec.HC",
           data=sv.run("mtype", "-i", c, "::/System/Boot/SlotRec.HC"))
    for name in TESTS:
        sv.run("mcopy", "-o", "-i", c, ROOT / f"tools/tests/{name}.HC", f"::/Home/{name}.HC")
    sv.run("mcopy", "-o", "-i", c, "-", "::/Home/HcT.HC", data=RUNNER.encode())

    def read(name):
        return sv.run("mtype", "-i", c, f"::/Home/{name}", ok=False).replace(b"\0", b"").decode("latin-1")

    sv.start(raw, folder, 240, lambda s, w: read("HcDone.TXT") == "done")
    said = {name: read(f"{name}.TXT") for name in TESTS}
    failed = read("HcDone.TXT") != "done"
    if failed:
        print(f"FAIL the tests didn't finish (disk: {raw})")
    for name, why in verdicts(said).items():
        print(f"FAIL {name}: {why!r}" if why is not None else f"ok   {name}", flush=True)
        failed |= why is not None
    if not failed:
        shutil.rmtree(folder)
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
