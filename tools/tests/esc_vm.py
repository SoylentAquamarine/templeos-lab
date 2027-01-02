#!/usr/bin/env python3
"""Esc saves what was changed, and leaves a file that was only read as it is. Usage: esc_vm.py IMAGE

Every page of System/Help is opened in the editor and closed with Esc. Then files are changed in several ways."""
import argparse
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv  # noqa: E402

HOOK = b"    //USB hot-plug"
TREE = b'$TR,"Part"$\n$ID,2$in it\n$ID,-2$'
GUEST = r'''
CTask *ev_t;
U0 EvOpen(U8 *name,I64 flags=0)
{
  ev_t=User("Ed(\"%Q\",%d);FileWrite(\"::/Home/OUT/back.TXT\",\"x\",1);Exit;\n",name,flags);
  Sleep(250);
}
U0 EvKey(I64 ch,I64 sc=0)
{
  TaskMsg(ev_t,0,MSG_KEY_DOWN,ch,sc,0);
  Sleep(80);
}
U0 EvEsc()
{
  I64 i;
  EvKey(CH_ESC,SC_ESC);
  for (i=0;i<100 && !FileFind("::/Home/OUT/back.TXT");i++) Sleep(20);
  if (i==100) FileWrite("::/Home/OUT/stuck.TXT","x",1);
  Del("::/Home/OUT/back.TXT",,,FALSE);
}
U0 EvAll()
{
  CDirEntry *list,*de;
  Sleep(8000);
  DirMk("::/Home/OUT");
  list=FilesFind("::/System/Help/*.DD*");
  for (de=list;de;de=de->next) {
    EvOpen(de->full_name);
    EvEsc;
  }
  DirTreeDel(list);
  EvOpen("::/Home/E/read.TXT"); EvKey(0,SC_CURSOR_DOWN); EvKey(0,SC_END); EvEsc;
  EvOpen("::/Home/E/typed.TXT"); EvKey('X'); EvEsc;
  EvOpen("::/Home/E/back.TXT"); EvKey('X'); EvKey(CH_BACKSPACE,SC_BACKSPACE); EvEsc;
  EvOpen("::/Home/E/saved.TXT"); EvKey('X'); EvKey(CH_CTRLS,0x1F|SCF_CTRL); EvKey(CH_BACKSPACE,SC_BACKSPACE); EvEsc;
  EvOpen("::/Home/E/undo.TXT"); EvKey('X'); EvKey(CH_CTRLS,0x1F|SCF_CTRL); EvKey(CH_BACKSPACE,SC_BACKSPACE|SCF_ALT); EvEsc;
  EvOpen("::/Home/E/new.TXT"); EvEsc;
  EvOpen("::/Home/E/new2.TXT"); EvKey('X'); EvEsc;
  EvOpen("::/Home/E/box.DD"); EvKey(CH_SPACE,0x39); EvEsc;
  FileWrite("::/Home/OUT/END.TXT","x",1);
}
EvAll;
'''


def main():
    a = argparse.ArgumentParser()
    a.add_argument("image", type=Path)
    o = a.parse_args()
    folder = ROOT / "build/esc"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "d.raw"
    sv.tagged(o.image.resolve(), raw)
    c = f"{raw}@@{sv.C*512}"
    get = lambda f: sv.run("mtype", "-i", c, f, ok=False).decode("latin-1")  # noqa: E731
    put = lambda f, data: sv.run("mcopy", "-o", "-i", c, "-", "::/" + f, data=data)  # noqa: E731
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    assert once.count(HOOK) == 1
    sv.run("mmd", "-i", c, "::/Home/E")
    for n in ("read", "typed", "back", "saved", "undo"):
        put(f"Home/E/{n}.TXT", b"one\ntwo\n")
    put("Home/E/box.DD", TREE)
    put("Home/G.HC", GUEST.encode())
    put("System/StartUp/Once.HC", once.replace(HOOK, b'User("#include \\"::/Home/G\\";\\n");\n' + HOOK))

    def pages():
        top = folder / "help"
        shutil.rmtree(top, ignore_errors=True)
        sv.run("mcopy", "-s", "-Q", "-n", "-i", c, "::/System/Help", top)
        return {str(f.relative_to(top)): f.read_bytes() for f in top.rglob("*") if f.is_file()}
    before = pages()
    sv.start(raw, folder, 420, lambda *_: bool(get("::/Home/OUT/END.TXT")))
    failed = 0

    def check(what, good, more=""):
        nonlocal failed
        failed += not good
        print("ok  " if good else "FAIL", what + (": " + more if more else ""), flush=True)
    check("it came to its end, and every window closed", bool(get("::/Home/OUT/END.TXT")) and not get("::/Home/OUT/stuck.TXT"))
    after = pages()
    bad = [f for f in before if before[f] != after.get(f)]
    check(f"{len(before)} pages of the help, read and closed with Esc, are as they were", len(before) > 50 and not bad, str(bad[:12]))
    text = {n: get(f"::/Home/E/{n}.TXT").replace("\x05", "").rstrip("\0") for n in ("read", "typed", "back", "saved", "undo", "new2")}
    check("moved about in, not written", get("::/Home/E/read.TXT") == "one\ntwo\n", repr(get("::/Home/E/read.TXT")))
    check("a letter typed is saved", text["typed"] == "Xone\ntwo\n", repr(text["typed"]))
    check("typed and taken back", text["back"] == "one\ntwo\n", repr(text["back"]))
    check("saved with Ctrl-S, then taken back: that is saved too", text["saved"] == "one\ntwo\n", repr(text["saved"]))
    check("saved with Ctrl-S, then undone with Alt-Backspace: that is saved too", text["undo"] == "one\ntwo\n", repr(text["undo"]))
    there = sv.run("mdir", "-b", "-i", c, "::/Home/E", ok=False).decode("latin-1")
    check("a new file is made, also an empty one", "new.TXT" in there and text["new2"].startswith("X"), repr(text["new2"]))
    box = get("::/Home/E/box.DD")
    check("a part that was opened is saved", "$TR" in box and box.rstrip("\0\x05") != TREE.decode(), repr(box))
    print(f"{failed} failed" if failed else "all passed", "-", folder)
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
