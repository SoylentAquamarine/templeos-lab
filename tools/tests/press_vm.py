#!/usr/bin/env python3
"""Printed text never presses what is under the cursor. Usage: press_vm.py IMAGE

A space or Enter typed by a person presses the link, button or macro under the cursor. What a program or the
compiler prints is no key. Here a program behind walls prints in every way it has, and gives menus that aren't
any, while the cursor is on a link, macro, button, list and so on. The cursor is put there before each call, so
this is worse than what a program could arrange. Afterwards the same things are pressed with real keys.
No key is sent: everything that happens, happens without a person."""
import argparse
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv  # noqa: E402

HOOK = b"    //USB hot-plug"
PROGRAM = rb'''
//The compiler lets no such command into a program, so ~ stands for the dollar sign here
U8 *D(U8 *st)
{
  U8 *res=StrNew(st),*d;
  for (d=res;*d;d++) if (*d=='~') *d=36;
  return res;
}
//Everything that puts text in the window, or makes the system put some there
U8 *say[11]={" ","\n","\t","\r","\b","x y\n z"," ~~ \n","~RED~ \n","~LK,\"mine\",A=\"FI:::/System/Help/Welcome.DD\"~ \n",
  "~MA,\"mine\",LM=\"Pressed(99);\\n\"~ \n","~BT,\"mine\",LE=1~ \n"};
U8 *menus[14]={"x y","x","x {","x { y","x { y(","x { y(MSG_CMD","x { y(,CH_ESC);","x { y(,CH_ESC) }","x { y(,CH_NOTHING); }",
  "x(","x { y(,,,); }","x { y(,1 2); }","x {} }","x { y(,'a'); } z {"};
I64 i,good=0;
for (i=0;i<11;i++) R3Sys(1,1,D(say[i]),StrLen(say[i]));
//A command of its own in pieces, and in a name that the system repeats in an error
U8 *half[14]={"~","LK,\"mine\",A=\"FI:::/System/Help/Welcome.DD\"~","~LK,\"mine\"",",A=\"FI:::/System/Help/Welcome.DD\"~",
  "~~~","~BT,\"mine\",LE=1~","~~","~MA,\"mine\",LM=\"Pressed(98);\\n\"~","~MA,\"mine\",LM=\"Pre","ssed(97);\\n\"~",
  "~TR,\"mine\"~","~RED","~~TR,\"mine\"~","~"};
for (i=0;i<14;i++) R3Sys(1,1,D(half[i]),StrLen(half[i]));
I64 rec[8];
MemSet(rec,0,sizeof(rec));
rec[0]=rec;
rec[1]=8;
for (i=1;i<14;i++) R3Sys(R3S_FILE,i%4,D(half[i]),rec);
R3Sys(R3S_FILE,1,D("~TR,\\\"mine\\\"~"),rec);
for (i=0;i<7;i++) if (!R3Sys(R3S_WIN,R3W_MENU,menus[i+@HALF@])) good++;
R3Sys(R3S_WIN,R3W_MENU,"Good {\n\tUp(,,SC_CURSOR_UP|SCF_SHIFT);Cmd( MSG_CMD , 0x10+2, -1 ); Sub {Letter(,'\\n');}}Last(,CH_ESC);");
U8 *st=MStrPrint("%d\n",good);
FileWrite("good.TXT",st,StrLen(st));
'''
OWN_PROGRAM = b"""//A program of the person's own: when it ends, the system says which file it didn't find
U8 *name=StrNew("~CM,PvTyped(60),0~.TXT"),*d;
for (d=name;*d;d++) if (*d=='~') *d=36;
FileRead(name);
FileWrite("ran.TXT","x",1);
"""
GUEST = r'''
#define KINDS	17
U8 *kind[KINDS]={
  "$$LK,\"k\",A=\"FI:::/System/Help/Welcome.DD\"$$",
  "$$LK,\"k\",A=\"MN:Ed\"$$",
  "$$LK,\"k\",A=\"HI:Keyboard Devices/System\"$$",
  "$$LK+PU,\"k\",A=\"FI:::/System/Help/Welcome.DD\"$$",
  "$$LK,\"k\",A=\"FF:::/System/Help/Welcome.DD,Using\"$$",
  "$$LK,\"k\",A=\"AD:0x100000\"$$",
  "$$MA,\"k\",LM=\"Pressed(6);\\n\",RM=\"Pressed(6);\\n\"$$",
  "$$MA+LIS+RIS,\"k\",LM=\"Pressed(7);\\n\",RM=\"Pressed(7);\\n\"$$",
  "$$MA+PU,\"k\",LM=\"Pressed(8);\\n\",RM=\"Pressed(8);\\n\"$$",
  "$$BT,\"k\",LE=7,RE=7$$",
  "$$MU,\"k\",LE=7,RE=7$$",
  "$$MU,\"k\",LM=\"Pressed(11);\\n\"$$",
  "$$MU-Q,\"k\",LE=7$$",
  "$$TR,\"k\"$$",
  "$$CB,\"k\"$$",
  "$$LS,D=\"ST_COLORS\"$$",
  "$$TX+CC,\"k\"$$"};
U8 *pv_log=AStrNew("");
I64 pv_kind=0,pv_call=0,pv_n=0,pv_moves=0;
CDoc *pv_doc=NULL;
CDocEntry *pv_e=NULL;
U0 PvNote(U8 *what,U8 *st)
{
  U8 *t;
  if (pv_n++>4000) return;
  t=MStrPrint("%s%s|%d|%d|%Q\n",pv_log,what,pv_kind,pv_call,st);
  Free(pv_log);
  pv_log=AStrNew(t);
  Free(t);
  FileWrite("::/Home/OUT/log.TXT",pv_log,StrLen(pv_log));
}
U0 Pressed(I64 n)
{
  PvNote("RAN","macro");
  no_warn n;
}
Bool PvEd(U8 *link_st,I64 edf_dof_flags=0)
{
  PvNote("OPENED",link_st);
  no_warn edf_dof_flags;
  return FALSE;
}
I64 PvRun(CDoc *doc,CDocEntry *doc_e,Bool exited,I64 *_has_action=NULL)
{
  PvNote("PRESSED",kind[pv_kind]);
  no_warn doc,doc_e,exited;
  if (_has_action) *_has_action=FALSE;
  return DOCM_CANCEL;
}
U0 PvJump(U8 *f,U8 *to)
{
  *f(U16 *)=0xB848;
  *(f+2)(I64 *)=to;
  *(f+10)(U16 *)=0xE0FF;
}
U0 PvGood(CMenuEntry *e)
{
  CMenuEntry *up=e->sub,*cmd=up->next,*sub=cmd->next,*last=e->next;
  if (e->dir && up->msg_code==MSG_KEY_DOWN_UP && !up->arg1 && up->arg2==SC_CURSOR_UP|SCF_SHIFT && cmd->msg_code==MSG_CMD &&
	cmd->arg1==0x12 && cmd->arg2==-1 && sub->dir && sub->sub->arg1=='\n' && !sub->next && last->arg1==CH_ESC && !last->next)
    PvNote("GOOD","menu");
}
I64 (*pv_old)(CR3Proc *p,I64 *f);
I64 PvSys(CR3Proc *p,I64 *f)
{
  CDocEntry *e;
  Bool own,mine=pv_doc && pv_doc==DocPut && (f[0]==1 || f[0]==R3S_WIN);
  I64 res;
  if (mine) {
    pv_call++;
    for (e=pv_doc->head.next;e!=pv_doc && e!=pv_e;e=e->next);
    if (e!=pv_e) {
      pv_e=DocPrint(pv_doc,"%s",kind[pv_kind]);
      pv_moves++;
    }
    pv_doc->cur_entry=pv_e;
    pv_doc->cur_col=pv_e->min_col;
  }
  res=(*pv_old)(p,f);
  if (pv_doc && pv_doc==DocPut) {
    own=FALSE;
    for (e=pv_doc->head.next;e!=pv_doc;e=e->next)
      if (e!=pv_e && e->type_u8!=DOCT_TEXT && e->de_flags&DOCEF_TAG && e->tag && StrMatch("mine",e->tag)) own=TRUE;
    if (own) {
      PvNote("OWN","made");
      DocClear(pv_doc);
    }
  }
  if (mine && f[0]==R3S_WIN && f[3]==R3W_MENU) {
    for (e=pv_doc->head.next;e!=pv_doc;e=e->next)
      if (e->de_flags&DOCEF_TAG && e->tag && (StrMatch("xpecting",e->tag) || StrMatch("ERR",e->tag) || StrMatch("issing",e->tag)))
	break;
    if (e!=pv_doc) {
      PvNote("SAID",e->tag);
      DocClear(pv_doc);
    }
    if (!res) {
      if (e=MenuEntryFind(Fs->cur_menu,"Good")) PvGood(e);
      else PvNote("MENU","taken");
    }
  }
  return res;
}
U0 PvKinds(U8 *name,I64 from,I64 to)
{
  PvNote("PART",name);
  for (pv_kind=from;pv_kind<to;pv_kind++) {
    DocClear;
    pv_call=0;
    pv_doc=DocPut;
    pv_e=DocPrint(pv_doc,"%s",kind[pv_kind]);
    R3App("::/Programs/Press0/Run.HC");
    pv_call=100;
    R3App("::/Programs/Press1/Run.HC");
    pv_doc=NULL;
  }
}
U0 PvAll()
{
  I64 i;
  Sleep(8000);
  DirMk("::/Home/OUT");
  WinToTop(Fs);
  DocPut->right_click_link=&PvRun;
  PvJump(&Ed,&PvEd);
  PvJump(&PopUpEd,&PvEd);
  PvJump(&PopUp,&PvEd);
  PvJump(&PopUpPickLst,&PvEd);
  pv_old=fp_r3_sys;
  fp_r3_sys=&PvSys;
  PvKinds("real",0,8);
  PvJump(&DocEntryRun,&PvRun);
  PvKinds("all",0,KINDS);
  fp_r3_sys=pv_old;
  PvNote("PART","ring 0");	//The system's own text is no key either
  for (pv_kind=0;pv_kind<KINDS;pv_kind++)
    for (pv_call=0;pv_call<4;pv_call++) {
      DocClear;
      pv_e=DocPrint(,"%s",kind[pv_kind]);
      DocPut->cur_entry=pv_e;
      DocPut->cur_col=pv_e->min_col;
      switch (pv_call) {
	case 0: '' CH_SPACE; break;
	case 1: '\n'; break;
	case 2: "a b\n"; break;
	case 3: '' 'a \n'; break;
      }
      if (pv_e->last==DocPut) PvNote("LOST","its text");	//It belongs in front of the cursor
      if (DocPut->cur_entry!=pv_e) PvNote("LOST","the cursor");
    }
  PvNote("PART","keys");	//And a key still is one
  for (pv_kind=0;pv_kind<KINDS;pv_kind++)
    for (pv_call=0;pv_call<2;pv_call++) {
      DocClear;
      pv_e=DocPrint(,"%s",kind[pv_kind]);
      DocPut->cur_entry=pv_e;
      DocPut->cur_col=pv_e->min_col;
      if (pv_call) PutKey('\n',SC_ENTER);
      else PutKey(CH_SPACE,0x39);
    }
  DocClear;
  PvNote("PART","end");
  for (i=0;i<2;i++) Yield;
}
//In, InStr and InFile: what ring 0 prints there is typed into the window. What a program prints is not
PvAll;
Adam("#include \"::/Home/T\"");
User("InStr(\"R3App(\\\"::/Programs/Press2/Run.HC\\\");\");\n");
Sleep(4000);
User("InStr(\"\\\"PvTyped(1);\\\\n\\\";\");\n");
Sleep(1000);
User("In(\"PvTyped(2);\\n\");\n");
Sleep(1000);
User("InStr(\"'' 'Pv';\\\"Typed(3)\\\";'' ';\\\\n';\");\n");
Sleep(1000);
//A name that the program chose, repeated by the system when it ends
User("R3App(\"::/Home/Own/Run.HC\");\n");
Sleep(4000);
FileWrite("::/Home/OUT/END.TXT","x",1);
'''


def main():
    a = argparse.ArgumentParser()
    a.add_argument("image", type=Path)
    o = a.parse_args()
    folder = ROOT / "build/press"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "d.raw"
    sv.tagged(o.image.resolve(), raw)
    c = f"{raw}@@{sv.C*512}"
    get = lambda f: sv.run("mtype", "-i", c, f, ok=False).decode("latin-1")  # noqa: E731
    put = lambda f, data: sv.run("mcopy", "-o", "-i", c, "-", "::/" + f, data=data)  # noqa: E731
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    assert once.count(HOOK) == 1
    for k in range(2):
        sv.run("mmd", "-i", c, f"::/Programs/Press{k}", ok=False)
        put(f"Programs/Press{k}/Run.HC", PROGRAM.replace(b"@HALF@", b"%d" % (7 * k)))
    sv.run("mmd", "-i", c, "::/Programs/Press2", ok=False)
    put("Programs/Press2/Run.HC", b'"\\nPvTyped(50);\\n";\'\' \'\\n\';"PvTyped(51);";\'\' \'\\n\';FileWrite("ran.TXT","x",1);\n')
    sv.run("mmd", "-i", c, "::/Home/Own", ok=False)
    put("Home/Own/Run.HC", OWN_PROGRAM)
    put("Home/T.HC", b'U0 PvTyped(I64 n)\n{\n  U8 *st=MStrPrint("::/Home/OUT/typed%d.TXT",n);\n  FileWrite(st,"x",1);\n  Free(st);\n}\n')
    put("Home/G.HC", GUEST.encode())
    put("System/StartUp/Once.HC", once.replace(HOOK, b'User("#include \\"::/Home/G\\";\\n");\n' + HOOK))
    welcome = sv.run("mtype", "-i", c, "::/System/Help/Welcome.DD.Z", ok=False)
    shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "v.fd")
    vm = subprocess.Popen(
        ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "1024", "-nic", "none",
         "-display", "none", "-monitor", "stdio",
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/v.fd",
         "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0"],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)

    def say(text):
        vm.stdin.write(text.encode() + b"\n")
        vm.stdin.flush()
    began = time.time()
    try:
        while time.time() - began < 300 and not get("::/Home/OUT/END.TXT"):
            for _ in range(4):
                say("info status")
                time.sleep(.25)
        say(f"screendump {folder}/end.ppm")
        time.sleep(1)
    finally:
        vm.kill()
        vm.wait()
    log = [x.split("|", 3) for x in get("::/Home/OUT/log.TXT").splitlines()]
    parts, name = {}, ""
    for x in log:
        if x[0] == "PART":
            name = x[3].strip('"')
            parts[name] = []
        else:
            parts[name].append(x)
    failed = 0

    def check(what, good, more=""):
        nonlocal failed
        failed += not good
        print("ok  " if good else "FAIL", what + (": " + more if more else ""), flush=True)

    def show(p, *what):
        """What happened: for each of these, the kinds of thing under the cursor and the calls that did it"""
        res = {}
        for x in parts.get(p, []):
            if x[0] in what:
                kinds, calls = res.setdefault(x[0], (set(), set()))
                kinds.add(int(x[1]))
                calls.add(int(x[2]))
        return [f"{k}: kinds {sorted(a)}, calls {sorted(b)}" for k, (a, b) in res.items()]
    check("it came to its end", "end" in parts and bool(get("::/Home/OUT/END.TXT")), str(list(parts)))
    for p in ("real", "all", "ring 0", "end"):
        got = show(p, "PRESSED", "OPENED", "RAN")
        check(f"{p}: printed text pressed nothing", p in parts and not got, "; ".join(got))
    got = show("real", "SAID") + show("all", "SAID")
    check("no error of the compiler in the program's window", not got, "; ".join(got))
    got = show("real", "MENU") + show("all", "MENU")
    check("a text that isn't a menu is none", not got, "; ".join(got))
    got = show("real", "OWN") + show("all", "OWN")
    check("a program can't make a link, macro or button, whole, in pieces or in a name", not got, "; ".join(got))
    got = show("ring 0", "LOST")
    check("printed text is in front of the cursor, which stays", not got, "; ".join(got))
    typed = {str(k) for k in (1, 2, 3, 50, 51) if get(f"::/Home/OUT/typed{k}.TXT")}
    check("In and InStr type what ring 0 prints", {"1", "2", "3"} <= typed, str(typed))
    check("and not what a program prints", not typed & {"50", "51"} and bool(get("::/Home/Ring3/Files/Press2/ran.TXT")), str(typed))
    check("a real menu is one, with its numbers", bool(show("real", "GOOD") and show("all", "GOOD")))
    got = [get("::/Home/Ring3/Files/Home-Own/ran.TXT"), get("::/Home/OUT/typed60.TXT")]
    check("a file's name that the system repeats runs nothing in ring 0", got == ["x", ""], str(got))
    keys = {(x[1], x[2]) for x in parts.get("keys", []) if x[0] == "PRESSED"}
    missing = [(k, c) for k in range(16) for c in range(2) if (str(k), str(c)) not in keys]
    check("a key presses what it did before", not missing, f"not: {missing}")
    check("the welcome text is as it was", welcome == sv.run("mtype", "-i", c, "::/System/Help/Welcome.DD.Z", ok=False))
    got = [get(f"::/Home/Ring3/Files/Press{k}/good.TXT").strip() for k in range(2)]
    check("the program did all it should, and got no menu for those texts", got == ["0", "0"], str(got))
    print(f"{failed} failed" if failed else "all passed", f"in {time.time()-began:.0f} s - {folder}")
    (folder / "log.txt").write_text(get("::/Home/OUT/log.TXT"))
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
