#!/usr/bin/env python3
"""What a click in a document may start, in QEMU: python3 -B tools/tests/macros_vm.py IMAGE [PART ...]

ask      a document from elsewhere: each kind of click that needs full rights asks first, No is ready, Yes still works
walls    what it can do without: pages, folders, programs behind walls. Nobody is asked
file     what a file can't bring along: addresses, fields with a format, pieces of memory
keep     the mark stays: the clipboard, Type, undo, plain text and back, a copy of the text
system   the system's own documents, menus and help: as before, without a question. Also the programs and games that came
         with it, which don't count as its own
"""
import os
import shutil
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests.packetview_vm import press  # noqa: E402
from tools.tests.ssh_guest import Guest  # noqa: E402

HIT = r'Adam(\"mv_ran++;\");'
LONG = "mv_x=1;" * 200 + "mv_ran++;"
DOCS = {
    "Left": f'$MA+PU,"x",LM="{HIT}"$\n',
    "Right": f'$MA+PU,"x",LM="",RM="{HIT}"$\n',
    "Keys": '$MA+LIS,"x",LM="mv_ran++;"$\n',
    "Typed": '$MA,"x",LM="word"$\n',
    "Button": f'$BT+PU,"x",LM="{HIT}"$\n',
    "Text": f'$TX+PU,"x y",LM="{HIT}"$\n',
    "Long": f'$MA+PU,"x",LM="Adam(\\"{LONG}\\");"$\n',
    "Plain": '$MA,"x",LM="a"$ plain\n',
    "Folder": r'$MA+PU,"x",LM="Cd(\"C:/System/Help\");Dir;View;\n"$' + "\n",
    "Map": r'$MA+PU,"x",LM="KeyMap;"$' + "\n",
    "Game": r'$MA+PU,"x",LM="#include \"::/Games/Digits\""$' + "\n",
    "Own": r'$MA+PU,"x",LM="I64 i;for (i=0;i<3;i++) \"walled %d\\n\",i*7;"$' + "\n",
    "Line": r'$MA,"x",LM="\"six %d\\n\",6*7;\n"$' + "\n",
    "Source": r'$MA+PU,"x",LM="#include \"::/System/MvRing0\""$' + "\n",
    "Open": '$LK,"x",A="FI:C:/System/Help/Sound.DD"$\n',
    "Field": '$DA-P+LS,LEN=4,A="Name:%4000d"$\n',
    "Field2": '$DA,A="Name:%s",LEN=4000$\n',
    "Hex": '$HX,4096,16$\n',
}
HELP = r'''
public I64 mv_ran=0,mv_x=0;
public CDoc *mv_doc=NULL;
public CTask *mv_win=NULL;
public I64 MvHit(CDoc *,CDocEntry *)
{
  mv_ran++;
  return 0;
}
public U8 *MvFront()
{//The window in front: its title and what it says
  CTask *t=sys_focus_task;
  CDoc *d;
  U8 *st,*res;
  if (!TaskValidate(t) || !(d=DocPut(t))) return StrNew("none");
  st=DocSave(d);
  res=MStrPrint("%s|%s",t->task_title,st);
  Free(st);
  return res;
}
public CDocEntry *MvFind(CDoc *d)
{//The first thing in it that a click starts
  CDocEntry *e,*res=NULL;
  for (e=d->head.next;e!=d;e=e->next)
    if (e->de_flags&(DOCEF_LINK|DOCEF_LEFT_MACRO|DOCEF_RIGHT_MACRO)) {
      if (e->tag && *e->tag=='x') return e;	//Of this test
      if (!res) res=e;
    }
  return res;
}
public Bool MvMark(CDoc *d)
{
  CDocEntry *e=MvFind(d);
  return e && Bt(&e->de_flags,62);
}
public U0 MvClose()
{//Every window that a test left
  CTask *t,*t1;
  if (TaskValidate(mv_win)) {
    if (TaskValidate(mv_win->popup_task)) Kill(mv_win->popup_task);
    Kill(mv_win);
  }
  mv_win=NULL;
}
public U8 *mv_list=NULL;
public U0 MvStrange(CDirEntry *de)
{//Programs and games: the files, sources too, that hold a macro which didn't come with the system
  CDoc *d;
  CDocEntry *e;
  U8 *st;
  for (;de;de=de->next)
    if (de->attr&RS_ATTR_DIR) MvStrange(de->sub);
    else if (FilesFindMatch(de->full_name,"*.DD*;*.HC*")) {
      d=DocRead(de->full_name);
      for (e=d->head.next;e!=d;e=e->next)
	if (Bt(&e->de_flags,62) && e->de_flags&(DOCEF_LEFT_MACRO|DOCEF_RIGHT_MACRO)) {
	  st=MStrPrint("%s%s\n",mv_list,de->full_name);
	  Free(mv_list);
	  mv_list=st;
	}
      DocDel(d);
    }
}
public I64 mv_docs=0,mv_marks=0,mv_errs=0,mv_starts=0;
public U0 MvTree(CDirEntry *de)
{
  CDoc *d;
  CDocEntry *e;
  for (;de;de=de->next)
    if (de->attr&RS_ATTR_DIR) MvTree(de->sub);
    else if (FilesFindMatch(de->full_name,"*.DD*")) {
      d=DocRead(de->full_name);
      mv_docs++;
      for (e=d->head.next;e!=d;e=e->next) {
	if (e->type_u8==DOCT_ERROR) mv_errs++;
	if (Bt(&e->de_flags,62) && e->de_flags&(DOCEF_LEFT_MACRO|DOCEF_RIGHT_MACRO)) mv_marks++;
	if (e->de_flags&(DOCEF_LEFT_MACRO|DOCEF_RIGHT_MACRO)) mv_starts++;
      }
      DocDel(d);
    }
}
'''


class Test:
    def __init__(self, image, folder):
        extra = [(f"Home/M{k}.DD", v.encode()) for k, v in DOCS.items()]
        extra += [("Home/Mv.HC", HELP.encode()), ("System/MvSys.DD", DOCS["Left"].encode()),
                  ("System/MvRing0.HC", b'Adam("mv_ran++;");\n'), ("Home/MvLoad.HC", b"mv_ran++;\n"),
                  ("Home/MLoad.DD", b'$LK,"x",A="FI:C:/Home/MvLoad.HC"$\n')]
        self.g, self.failed = Guest(image, folder, extra=extra), 0
        self.g.ask('Adam("#include \\"::/Home/Mv\\";");while (!desktop_drawn) Sleep(100);Sleep(3000);', 120)

    def say(self, ok, what):
        self.failed += not ok
        print("ok  " if ok else "FAIL", what, flush=True)
        if not ok:
            self.g.shot(f"fail{self.failed}")
            print("     in front:", self.front()[:300].replace("\n", " / "), flush=True)

    def front(self):
        return self.g.ask("rb=MvFront;")

    def ran(self):
        return self.g.num("mv_ran")

    def open(self, name, where="C:/Home/M"):
        self.g.ask(f'MvClose;mv_ran=0;mv_win=User("WinBorder(ON);Ed(\\"{where}{name}.DD\\");\\n");Sleep(1500);')

    def wait(self, text, seconds=12):
        end = time.time() + seconds
        while time.time() < end:
            if text in self.front():
                return True
            time.sleep(.4)
        return False

    def asks(self, name, key="spc", where="C:/Home/M", title="Full rights|"):
        """Open, click, and look: it asks, and nothing ran"""
        self.open(name, where)
        self.g.key(key)
        return self.wait(title) and not self.ran()

    def no(self, what, key="ret"):
        time.sleep(1)
        self.g.key(key)
        time.sleep(1.5)
        self.say(not self.ran() and "Full rights|" not in self.front(), what)

    def yes(self, steps=1):
        time.sleep(1)
        for _ in range(steps):
            self.g.key("tab")
            time.sleep(.3)
        self.g.key("spc")
        time.sleep(2.5)

    def ask(self):
        for name, key in (("Left", "spc"), ("Right", "ret"), ("Keys", "spc"), ("Button", "spc"), ("Text", "spc")):
            self.say(self.asks(name, key), f"{name}: it asks, and nothing ran")
            self.say("mv_ran" in self.front(), f"{name}: the text is shown")
            self.g.shot("asks-" + name)
            self.no(f"{name}: Enter is no")
            self.asks(name, key)
            self.no(f"{name}: Esc is no", "esc")
            self.asks(name, key)
            self.yes()
            self.say(self.ran() == 1, f"{name}: yes runs it, once")
        self.say(self.asks("Typed"), "Typed: it asks")
        self.yes()
        front = self.front()
        self.say("word" in front and 'LM="word"' not in front, "Typed: yes types it")
        self.say(self.asks("Source"), "a source that runs in ring 0: it asks")
        self.no("a source that runs in ring 0: no")
        self.say(self.asks("Long"), "a long text: it asks")
        self.say("lines in all" in self.front() and "Yes, with" not in self.front(), "a long text: no Yes before all of it was shown")
        self.g.shot("asks-long")
        self.yes()
        self.say(self.wait("All of it", 4) and "mv_ran" in self.front(), "a long text: all of it")
        self.g.key("esc")
        self.say(self.wait("Yes, with", 6) and not self.ran(), "a long text: now with Yes")
        self.yes(2)
        self.say(self.ran() == 1, "a long text: yes runs it")
        self.open("Left")
        x, y = map(int, self.g.ask('CDocEntry *e=MvFind(DocPut(mv_win));rb=MStrPrint("%d %d",'
                                   'mv_win->pix_left+mv_win->scroll_x+e->x*FONT_WIDTH+4,'
                                   'mv_win->pix_top+mv_win->scroll_y+e->y*WinRowHeight(mv_win)+4);').split())
        press(self.g, x, y)
        self.say(self.wait("Full rights|") and not self.ran(), "a click with the mouse: it asks")
        self.no("a click with the mouse: no")
        self.open("Left")
        self.g.key("esc")
        time.sleep(2)
        self.say(not self.ran() and "Full rights|" not in self.front(), "closing with Esc starts nothing and asks nothing")
        self.open("Load")
        self.g.key("shift-f5")
        self.say(self.wait("Full rights|") and not self.ran(), "Shift-F5 on a link: it asks")
        self.no("Shift-F5: no")
        self.say(self.asks("Left", where="C:/System/../Home/M"), "a path through the system's folder: it asks")
        self.no("a path through the system's folder: no")
        for folder in ("C:/Programs/Something", "C:/Games/Something", "C:/Games"):  # where people put what they got elsewhere
            self.g.ask(f'DirMk("{folder}");Copy("C:/Home/MLeft.DD","{folder}/MvRead.DD");')
            self.say(self.asks("Read", where=folder + "/Mv"), f"a stranger's document in {folder}: it asks")
            self.no(f"a stranger's document in {folder}: no")
            self.g.ask(f'MvClose;Del("{folder}/MvRead.DD");')

    def walls(self):
        for name, text in (("Folder", "Sound.DD"), ("Map", "Key"), ("Own", "walled 14"), ("Open", "Sound")):
            self.open(name)
            self.g.key("spc")
            self.say(self.wait(text, 25) and "Full rights|" not in self.front(), f"{name}: it opens, nobody is asked")
            time.sleep(1)
            self.g.shot("walls-" + name)
        self.g.ask('DirMk("C:/Programs/Something");Copy("C:/Home/MOwn.DD","C:/Programs/Something/MvOwn.DD");')
        self.open("Own", "C:/Programs/Something/Mv")
        self.g.key("spc")
        self.say(self.wait("walled 14", 25) and "It has ended" in self.front(), "a stranger's document in C:/Programs: it runs behind walls")
        self.g.ask('MvClose;mv_win=User("WinBorder(ON);Type(\\"C:/Home/MLine.DD\\");TermStart;\\n");Sleep(6000);'
                   'CDoc *d=DocPut(mv_win);CDocEntry *e;DocLock(d);if (e=MvFind(d)) {d->cur_entry=e;d->cur_col=e->min_col;}DocUnlock(d);')
        self.g.key("spc")
        self.say(self.wait("six 42", 15) and "Full rights|" not in self.front(), "Line: a click types it at a usual command line")
        self.open("Game")
        self.g.key("spc")
        time.sleep(8)
        n = self.g.num("sys_focus_task->r3_proc!=NULL")
        self.say(n == 1, "Game: it runs in ring 3, nobody is asked")
        self.g.shot("walls-Game")
        self.g.ask("if (sys_focus_task->r3_proc) Kill(sys_focus_task);Sleep(500);")

    def file(self):
        g = self.g
        g.ask('U8 st[256];StrPrint(st,"%cBT+LC,\\"x\\",LE=%d%c\\n",36,&MvHit,36);FileWrite("C:/Home/MCall.DD",st,StrLen(st));')
        self.open("Call")
        g.key("spc")
        time.sleep(2)
        self.say(not self.ran(), "an address of a function isn't called")
        g.ask('U8 st[256];mv_doc=DocNew;DocPrint(mv_doc,"SECRET PAGE\\n");'
              'StrPrint(st,"%cLK,\\"x\\",A=\\"AI:%d\\"%c\\n",36,mv_doc,36);FileWrite("C:/Home/MMem.DD",st,StrLen(st));')
        self.open("Mem")
        g.key("spc")
        self.say(self.wait("address in memory", 5), "an address of a document isn't opened")
        g.key("ret")
        for name in ("Field", "Field2"):
            got = g.ask(f'CDoc *d=DocRead("C:/Home/M{name}.DD");CDocEntry *e=d->head.next;'
                        'while (e!=d && e->type_u8!=DOCT_DATA) e=e->next;'
                        'if (e==d) rb=StrNew("none");else rb=MStrPrint("%d %d %s",MSize(e->tag)>e->len+e->min_col,StrLen(e->tag),e->tag);DocDel(d);')
            self.say(got == "1 5 Name:", f"{name}: only its name is there ({got[:40]})")
        got = g.num('DocRead("C:/Home/MHex.DD")->head.next->type_u8==DOCT_ERROR')
        self.say(got == 1, "a piece of memory isn't shown")

    def keep(self):
        g = self.g
        mark = lambda code: g.ask('CDoc *d=DocRead("C:/Home/MLeft.DD"),*e;' + code)  # noqa: E731
        two = lambda s: s == "1 1"  # noqa: E731
        self.say(two(mark('EdSelAll(d,TRUE);ClipCopy(d);e=DocNew;ClipPaste(e);rb=MStrPrint("%d %d",MvMark(d)|1,MvMark(e));')), "the clipboard")
        self.say(two(mark('e=DocNew;DocType(e,"C:/Home/MLeft.DD");rb=MStrPrint("1 %d",MvMark(e));')), "Type")
        self.say(two(mark('d->flags|=DOCF_ALLOW_UNDO;DocCaptureUndo(d,TRUE);DocUndoRestore(d);rb=MStrPrint("%d %d",MvFind(d)!=NULL,MvMark(d));')), "undo")
        self.say(two(mark('DocFlagsToggle(d,DOCF_PLAIN_TEXT);DocFlagsToggle(d,DOCF_PLAIN_TEXT);rb=MStrPrint("%d %d",MvFind(d)!=NULL,MvMark(d));')),
                 "plain text and back")
        self.say(two(mark('e=DocNew;DocInsDoc(e,d);DocFlagsToggle(e,DOCF_PLAIN_TEXT);DocFlagsToggle(e,DOCF_PLAIN_TEXT);'
                          'rb=MStrPrint("%d %d",MvFind(e)!=NULL,MvMark(e));')), "pasted, then plain text and back")
        self.say(two(mark('DocTop(d);d->cur_entry=MvFind(d);DocEntryToggle(d);d->cur_entry=d->head.next;d->cur_col=2;DocEntryToggle(d);'
                          'rb=MStrPrint("%d %d",MvFind(d)!=NULL,MvMark(d));')), "one command as text and back")
        g.ask('U8 st[64];StrPrint(st,"%cBT,\\"x\\",LE=MvHit(0,0)%c\\n",36,36);FileWrite("C:/Home/MCalc.DD",st,StrLen(st));')
        g.ask('MvClose;mv_ran=0;mv_win=User("WinBorder(ON);Plain(\\"C:/Home/MCalc.DD\\");\\n");Sleep(1500);')
        g.key("ctrl-t")
        self.say(self.wait("Full rights|") and not self.ran(), "plain text with a calculation in it, Ctrl-T: it asks")
        self.no("plain text with a calculation: no")
        self.say("MvHit(0,0)" in self.front(), "plain text with a calculation: nothing of it is lost")
        g.key("ctrl-t")
        self.wait("Full rights|")
        self.yes()
        self.say(self.ran() == 1, "plain text with a calculation: yes works it out")
        got = g.ask('CDoc *d=DocNew;DocPrint(d,"%cMA+PU,\\"x\\",LM=\\"a\\"%c",36,36);rb=MStrPrint("%d %d",MvFind(d)!=NULL,MvMark(d));')
        self.say(got == "1 0", "what a program of the system prints has no mark")

    def system(self):
        g = self.g
        self.open("Sys", "C:/System/Mv")
        g.key("spc")
        time.sleep(3)
        self.say(self.ran() == 1 and "Full rights|" not in self.front(), "a document of the system: it runs at once")
        g.ask('CDirEntry *de=FilesFind("C:/System/*",FUF_RECURSE);MvTree(de);DirTreeDel(de);'
              'de=FilesFind("C:/Programs/*",FUF_RECURSE);MvTree(de);DirTreeDel(de);'
              'de=FilesFind("C:/Games/*",FUF_RECURSE);MvTree(de);DirTreeDel(de);', 120)
        got = g.ask('rb=MStrPrint("%d documents, %d macros, %d marked, %d refused",mv_docs,mv_starts,mv_marks,mv_errs);')
        self.say(got.endswith(" 0 marked, 0 refused") and g.num("mv_docs") > 50 and g.num("mv_starts") > 20, "the system's documents: " + got)
        g.ask('mv_list=StrNew("");CDirEntry *de=FilesFind("C:/Programs/*",FUF_RECURSE);MvStrange(de);DirTreeDel(de);'
              'de=FilesFind("C:/Games/*",FUF_RECURSE);MvStrange(de);DirTreeDel(de);', 170)
        got = g.ask('rb=StrNew(mv_list);').split()
        # A new one that isn't the system's: see that it still works, as below, and name it here
        self.say([x.removesuffix(".Z") for x in got] == ["C:/Games/Wenceslas.HC"], f"programs and games: macros that count as strange: {got}")
        for name in got:
            g.ask(f'MvClose;mv_win=User("WinBorder(ON);Ed(\\"{name}\\");\\n");Sleep(2500);')
            g.ask('CDoc *d=DocPut(mv_win);CDocEntry *e=d->head.next;DocLock(d);'
                  'while (e!=d && !(e->de_flags&DOCEF_LEFT_MACRO)) e=e->next;d->cur_entry=e;d->cur_col=e->min_col;DocUnlock(d);')
            g.key("spc")
            self.say(self.wait("Directory", 20) and "GrModels" in self.front() and "Full rights|" not in self.front(),
                     f"{name}: its macro opens the folder, nobody is asked")
        got = g.ask('CDoc *d=DocRead("~/PersonalMenu.DD");rb=MStrPrint("%d %d",MvFind(d)!=NULL,MvMark(d));')
        self.say(got == "1 0", "the personal menu has no marks")
        g.ask('MvClose;mv_win=User("WinBorder(ON);Ed(\\"C:/System/Help/HelpIndex.DD\\",1<<10);\\n");Sleep(2500);')
        g.ask('CDoc *d=DocPut(mv_win);CDocEntry *e=d->head.next;DocLock(d);'
              'while (e!=d && !(e->de_flags&DOCEF_LEFT_MACRO)) e=e->next;d->cur_entry=e;d->cur_col=e->min_col;DocUnlock(d);')
        g.key("spc")
        self.say(self.wait("Key", 8) and "Full rights|" not in self.front() and g.num("mv_win->popup_task!=NULL") == 1,
                 "the help index: its button opens the key map")
        g.shot("system-help")
        g.ask('MvClose;mv_win=User("WinBorder(ON);\\n");Sleep(1500);')
        g.key("ctrl-m")
        time.sleep(3)
        front = self.front()
        self.say("Titanium" in front and "Full rights|" not in front, "Ctrl-M: the personal menu opens")


def main():
    parts = sys.argv[2:] or ["ask", "walls", "file", "keep", "system"]
    folder = ROOT / f"build/macros_vm-{os.getpid()}"  # its own: several can run in one worktree
    for old in folder.parent.glob("macros_vm-*"):  # of runs that are over
        if old == folder or not Path("/proc", old.name.split("-")[1]).exists():
            shutil.rmtree(old, ignore_errors=True)
    folder.mkdir(parents=True)
    t = Test(Path(sys.argv[1]).resolve(), folder)
    try:
        for part in parts:
            print("==", part, flush=True)
            getattr(t, part)()
            t.g.ask("MvClose;Sleep(300);")
    finally:
        t.g.stop()
        (folder / "disk.raw").unlink(missing_ok=True)
    print(f"{t.failed} failed" if t.failed else "all passed")
    return bool(t.failed)


if __name__ == "__main__":
    sys.exit(main())
