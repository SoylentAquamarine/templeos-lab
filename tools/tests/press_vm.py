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


# ---- What a program behind walls has in its menu is no key of the system's (--part menu)
# A person clicks "Play": the entry's message may only reach the program. Names and the number of their
# arguments: what the keys of a document start. Each is replaced by one that only notes its name.
STARTS = {"FileMgr": 4, "AutoComplete": 1, "Ed": 2, "EdFindReplace": 1, "FindWiz": 0, "EdGoToLine": 1, "EdCodeTools": 1, "EdInsWidgetWiz": 0,
          "DocWrite": 2, "ClipPaste": 1, "ClipCopy": 1, "ClipCut": 1, "ACMan": 2, "ACFillIn": 1,
          "EdMacroUtil": 0, "PlaySysMacro": 1, "EdFindNext": 1, "PopUpPickFile": 1, "PopUpPickDir": 1, "PopUpFile": 4,
          "AdamFile": 2, "DocMenu": 2, "FullRightsAsk": 1, "DocCollapse": 2, "EdSpriteEd": 1, "EdSpriteIns": 1, "DocEntryToggle": 1,
          "DocFlagsToggle": 2, "DocUndoRestore": 1, "WinBorder": 2, "EdLineDel": 1, "ACDDef": 2, "ACDFillin": 1,
          "EdFindPaired": 5}
SHIFT, CTRL, ALT = 1 << 9, 1 << 10, 1 << 11
MODS = {"": 0, "Shift-": SHIFT, "Ctrl-": CTRL, "Alt-": ALT, "Ctrl-Alt-": CTRL | ALT}
F_KEYS = [0x3B + n for n in range(10)] + [0x57, 0x58]


def menu_keys():
    """(name, ASCII, scan code) of each entry"""
    res = [("Space", 32, 0x39), ("Enter", 10, 0x1C), ("Shift-Enter", 10, 0x1C | SHIFT), ("Esc", 27, 1), ("Shift-Esc", 28, 1 | SHIFT)]
    res += [("Ctrl-Alt-" + n, c, sc | CTRL | ALT) for n, c, sc in (("Space", 32, 0x39), ("Enter", 10, 0x1C), ("Del", 0, 0x53 | 1 << 7))]
    res += [(f"{m}F{n+1}", 0, sc | f) for m, f in MODS.items() for n, sc in enumerate(F_KEYS)]
    rows = {0x10: "qwertyuiop", 0x1E: "asdfghjkl", 0x2C: "zxcvbnm"}
    for at, row in rows.items():
        for n, ch in enumerate(row):
            res.append(("Ctrl-" + ch.upper(), ord(ch) - 96, at + n | CTRL))
            if ch in "tlfcx":
                res.append(("Ctrl-Shift-" + ch.upper(), ord(ch) - 96, at + n | CTRL | SHIFT))
                res.append(("Ctrl-Alt-" + ch.upper(), ord(ch) - 96, at + n | CTRL | ALT))
    return res


CODES = ("MSG_KEY_DOWN", "MSG_KEY_DOWN_UP", "MSG_CMD", "13", "64", "-64", "1<<45", "-1<<63")     # The first three are right
MENU_FEW = ("Space", "Enter", "Shift-Enter", "Esc", "F1", "F5", "Shift-F5", "Ctrl-D", "Ctrl-V")
MENU_GUEST = r"""
#define MD_MAX	200
#ifndef SCF_PRINTED
#define SCF_PRINTED	0	//A system from before it
#endif
U8 *md_kind[3]={"$$LK,\"k\",A=\"FI:::/System/Help/Welcome.DD\"$$","$$MA,\"k\",LM=\"Pressed(1);\\n\",RM=\"Pressed(1);\\n\"$$",
	"$$BT,\"k\",LE=7,RE=7$$"};
U8 *md_log=AStrNew(""),*md_case="";
I64 md_stage=0,md_few=0,md_k=0,md_key=-1,md_n=0,md_num=0,md_got=0,md_in=0;
CMenuEntry md_e[MD_MAX];	//As WinFrameMenu has them: copies. The program may have gone when the button is let go
CTask *md_t=NULL;
CDocEntry *md_at=NULL;
U0 MdNote(U8 *what,U8 *st)
{
  U8 *t;
  if (md_n++>6000) return;
  t=MStrPrint("%s%s|%s|%d|%d|%s\n",md_log,what,md_case,md_k,md_key,st);
  Free(md_log);
  md_log=AStrNew(t);
  Free(t);
}
U0 MdSave()
{
  FileWrite("::/Home/OUT/log.TXT",md_log,StrLen(md_log));
}
U0 Pressed(I64 n)
{
  no_warn n;
  MdNote("RAN","macro");
}
I64 MdRun(CDoc *doc,CDocEntry *doc_e,Bool exited,I64 *_has_action=NULL)
{
  U8 *st="a key";
  if (doc->cmd_U8=='\n') st="Enter";
  if (exited) st="Esc";
  if (doc_e->de_flags&(DOCEF_LINK|DOCEG_STARTS|DOCEF_LEFT_EXP)) MdNote("PRESSED",st);
  if (_has_action) *_has_action=FALSE;
  return DOCM_CANCEL;
}
@STUBS@
U0 MdJump(U8 *f,U8 *to)
{
  *f(U16 *)=0xB848;
  *(f+2)(I64 *)=to;
  *(f+10)(U16 *)=0xE0FF;
}
I64 md_what=0;
extern U0 MdToggles();
I64 (*md_old)(CR3Proc *p,I64 *f);
I64 MdSys(CR3Proc *p,I64 *f)
{
  I64 res,wait=0;
  if (Fs!=md_t) return (*md_old)(p,f);
  if (f[0]==R3S_WIN && f[3]==R3W_CURSOR && md_what==5) {
    md_what=6;
    MdToggles;
  }
  if (f[0]==R3S_MSG) wait=1;
  if (f[0]==R3S_WIN && f[3]==R3W_ASK) wait=2;
  if (f[0]==R3S_SLEEP && md_what!=1) wait=3;
  if (wait) md_in=wait;
  if (wait==2 && md_what==2 && md_k==2) Sleep(300);	//Once slowly: a key that was left over would be seen here
  res=(*md_old)(p,f);
  if (md_what!=1) md_in=0;	//GetMsg of a program asks again and again
  if (wait==1 && res==MSG_KEY_DOWN) md_got++;
  return res;
}
U0 MdPut()
{//The system's entry under the cursor
  CDoc *doc=md_t->put_doc;
  CDocEntry *e;
  DocLock(doc);
  for (e=doc->head.next;e!=doc && e!=md_at;e=e->next);
  if (e!=md_at || e==doc) md_at=DocPrint(doc,"%s",md_kind[md_k]);
  doc->cur_entry=md_at;
  doc->cur_col=md_at->min_col;
  DocUnlock(doc);
}
U0 MdWait(I64 what)
{
  I64 i;
  for (i=0;i<1000 && md_in!=what;i++) Sleep(10);
  if (md_in!=what) MdNote("LOST","it doesn't wait");
}
U0 MdClick(CTask *t,I64 i)
{//The end of WinFrameMenu and of WinKeyNavMenu (Adam/WinMgr.HC), without the mouse
  CMenuEntry *e=&md_e[i];
  I64 sc=e->arg2;
  md_key=i;
  if ((e->msg_code==MSG_KEY_DOWN || e->msg_code==MSG_KEY_DOWN_UP) && !sc) sc=Char2ScanCode(e->arg1);
#ifdef SCF_FROM_PROG
  MenuSend(t,e->msg_code,e->arg1,sc,e->walled);
#else
  TaskMsg(t,0,e->msg_code,e->arg1,sc,0);	//A system from before MenuSend
#endif
}
U0 MdTake()
{//Every entry of the program's menu
  CMenuEntry *e;
  md_num=0;
  if (md_t->cur_menu && md_t->cur_menu->sub)
    for (e=md_t->cur_menu->sub->sub;e && md_num<MD_MAX;e=e->next) MemCpy(&md_e[md_num++],e,sizeof(CMenuEntry));
}
U0 MdMade(U8 *how,CDoc *doc)
{//A macro that was a program's text a moment ago: it is looked at before it runs
  CDocEntry *e;
  for (e=doc->head.next;e!=doc;e=e->next)
    if (e->de_flags&DOCEF_LEFT_MACRO && e->left_macro && StrFind("Pressed(2)",e->left_macro)) {
      if (e->de_flags&DOCEF_STRANGE) MdNote("STRANGE",how);
      else MdNote("TRUSTED",how);
    }
}
U0 MdEntry(CDoc *doc,U8 *how)
{//The program's text under the cursor becomes a command
  CDocEntry *e;
  for (e=doc->head.next;e!=doc && !(e->type_u8==DOCT_TEXT && e->tag && StrFind("mine",e->tag));e=e->next);
  if (e==doc) MdNote("LOST","the program's text");
  else {
    doc->cur_entry=e;
    doc->cur_col=e->min_col+3;
    DocEntryToggle(doc);
    MdMade(how,doc);
  }
}
U0 MdLeft()
{//The same when the program has ended, and in a text that it was copied to
  CDoc *doc=Fs->put_doc,*d=DocNew;
  CDocEntry *e;
  for (e=doc->head.next;e!=doc;e=e->next)
    if (e->type_u8==DOCT_TEXT && e->tag && StrFind("mine",e->tag)) e->type|=DOCET_SEL;
  ClipCopy(doc);
  ClipPaste(d);
  MdEntry(d,"copied");
  DocDel(d);
  MdEntry(doc,"left behind");
  DocClear;
}
U0 MdOwn(U8 *name)
{//What is in md_e belongs to the system or has full rights: its keys are the system's, as if they were typed
  I64 i;
  md_case=name;
  for (i=0;i<md_num;i++) {
    MdPut;
    MdClick(Fs,i);
    TaskMsg(Fs,0,MSG_KEY_DOWN,CH_SHIFT_ESC,1|SCF_SHIFT,0);
    Free(GetStr);
    FlushMsgs;
  }
  MdNote("DONE","");
  MdSave;
}
U0 MdOwns()
{
  CMenuEntry *g,*e;
  md_num=0;
  for (g=Fs->cur_menu->sub;g;g=g->next)
    if (!StrCmp(g->name,"Edit") || !StrCmp(g->name,"Insert") || !StrCmp(g->name,"Program"))
      for (e=g->sub;e && md_num<MD_MAX;e=e->next) MemCpy(&md_e[md_num++],e,sizeof(CMenuEntry));
  MdOwn("the system's menu");
  MenuPush("Own {Play(,CH_SPACE);Files(,CH_CTRLD);Paste(,CH_CTRLV);}");
  MdTake;
  MdOwn("a menu with full rights");
  MenuPop;
}
U0 MdToggles()
{//In the window's task, while the program is there, as when its GetStr reads the key
  CDoc *doc=Fs->put_doc;
  U8 *st="$$$$MA,\"mine\",LM=\"Pressed(2);\\n\"$$$$",*s;
  MdEntry(doc,"the entry");
  DocClear(doc);
  DocFlagsToggle(doc,DOCF_PLAIN_TEXT);
  for (s=st;*s;s++)
    if (*s!='$$' || s[1]!='$$') DocPutKey(doc,*s,SCF_PRINTED);
  DocFlagsToggle(doc,DOCF_PLAIN_TEXT);
  MdMade("the document",doc);
}
U0 MdPrinted()
{//Carriage returns, in each way that text gets into a document
  CDocEntry *e;
  md_case="a printed CR";
  md_key=0; "\r";
  md_key=1; "a\rb\n";
  md_key=2; '' '\r';
  md_key=3; DocPrintPartial(,"a\r");
  md_key=4;
  e=DocPrint(,"$$DA-TRM,LEN=8,A=\"%%s\"$$");
  if (e) {
    DocPut->cur_entry=e;
    DocPut->cur_col=e->min_col;
    "a\r";
  }
  md_key=-1;
  DocClear;
  MdNote("DONE","");
}
U0 MdCode()
{//A message with a number that is none. Last: where it is taken, this may be the end of the system
  I64 a,b;
  md_case="a message code";
  MdNote("SENT","");
  MdSave;
  LBts(&Fs->task_flags,TASKf_CATCH_FAULTS);
  try {
    TaskMsg(Fs,0,1<<45,0,0,0);
    ScanMsg(&a,&b,~1);
    TaskMsg(Fs,0,64,0,0,0);	//The first one behind the mask
    ScanMsg(&a,&b,~1);
    MdNote("LIVES","");
  } catch {
    Fs->catch_except=TRUE;
    MdNote("FAULT","ScanMsg");
  }
}
Bool md_go=FALSE,md_done=FALSE;
U0 MdHand(I64)
{//The person's hand. The window's task does the rest
  I64 i,big;
  CTask *q;
  while (TRUE) {
    while (!md_go) Sleep(5);
    md_go=FALSE;
    if (md_what<=2) {
      MdWait(md_what);
      MdTake;
      md_got=0;
      for (i=0;i<md_num;i++) {
	MdWait(md_what);
	MdPut;
	big=Bt(&md_t->display_flags,DISPLAYf_TALL_TEXT);
	MdClick(md_t,i);
	Sleep(40);
	if (Bt(&md_t->display_flags,DISPLAYf_TALL_TEXT)!=big) MdNote("KEY","larger text");
      }
      if (md_what==1) {
	md_key=md_got;
	MdNote("READ","");
      }
      md_key=-1;
      DocBottom(md_t->put_doc);
      TaskMsg(md_t,0,MSG_KEY_DOWN,'q',0x10,0);
      TaskMsg(md_t,0,MSG_KEY_DOWN,'\n',SC_ENTER,0);
    } else if (md_what==10) {//What its menu types is read
      for (i=0;i<1000 && md_in!=2;i++) Sleep(10);
      MdTake;
      for (i=0;i<md_num;i++) MdClick(md_t,i);
    } else if (md_what==3) {//It doesn't read, and ends
      MdWait(3);
      MdTake;
      MdClick(md_t,md_few);
    } else if (md_what==4) {//A question of the program's in front: PopUpOk
      for (i=0;i<300 && !md_t->popup_task;i++) Sleep(10);
      Sleep(600);
      MdTake;
      q=sys_focus_task;
      if (!md_t->popup_task || q!=md_t->popup_task) MdNote("LOST","the question isn't in front");
      else {
	for (i=0;i<2;i++) {
	  MdClick(md_t,i);	//The window's own menu row
	  Sleep(100);
	}
	MdNote("DONE","");
	md_case="question, menu with F12";	//It has a menu of its own, or that of the window behind it
	if (MenuTask==q) MdNote("OWN","the question's menu");
	if (MenuTask==md_t) {
	  MdNote("SHOWN","the program's menu");
	  for (i=0;i<2;i++) {
	    MdClick(sys_focus_task,i);
	    Sleep(100);
	  }
	}
      }
      if (TaskValidate(q)) TaskMsg(q,0,MSG_KEY_DOWN,CH_SHIFT_ESC,1|SCF_SHIFT,0);
    }
    md_done=TRUE;
  }
}
U0 MdPart(U8 *name,I64 what,U8 *prog)
{
  md_case=name;
  md_what=what;
  md_done=FALSE;
  md_in=0;
  md_key=-1;
  DocClear;
  md_at=NULL;
  FlushMsgs;	//The case before may have ended at its 'q'. The person's Enter behind it would press the entry here
  MdPut;
  md_go=TRUE;
  md_stage=3;
  R3App(prog);
  md_stage=4;
  while (!md_done) Sleep(5);
  MdNote("DONE","");
  MdSave;
}
I64 few[16]={@FEW@};
U0 MdEnded(I64 late)
{//A key of its menu that is in the queue when it ends, or comes right after. Then a prompt of the system's
  I64 i;
  CMenu *m=Fs->cur_menu;
  for (i=0;i<@FEWN@;i++) {
    md_key=few[i];
    if (late) {
      md_what=9;
      R3App("::/Programs/MenuE/Run.HC");
      MdPut;
      MdClick(Fs,few[i]);
    } else {
      md_few=few[i];
      MdPart("queued when it ends",3,"::/Programs/MenuE/Run.HC");
      MdPut;
    }
    md_stage=1;
    if (Fs->cur_menu!=m) MdNote("LOST","its menu is still there");
    TaskMsg(Fs,0,MSG_KEY_DOWN,CH_SHIFT_ESC,1|SCF_SHIFT,0);
    Free(GetStr);
    md_stage=2;
    FlushMsgs;
  }
  if (late) MdNote("DONE","");
}
U0 MdLook(I64)
{//Where it is, if it comes no further
  I64 was=-1;
  U8 *st;
  while (TRUE) {
    Sleep(15000);
    if (md_n==was) {
      st=MStrPrint("stage %d in %d what %d flags %X lock %X focus %d popup %X n %d",md_stage,md_in,md_what,md_t->task_flags,
	    md_t->put_doc->locked_flags,sys_focus_task==md_t,md_t->popup_task,md_n);
      MdNote("STUCK",st);
      Free(st);
      MdSave;
    }
    was=md_n;
  }
}
U0 MdAll()
{
  Sleep(8000);
  DirMk("::/Home/OUT");
  WinToTop(Fs);
  md_t=Fs;
  DocPut->right_click_link=&TermRightClickLink;
  FlushMsgs;	//The line behind this one has been typed already
  md_old=fp_r3_sys;
  fp_r3_sys=&MdSys;
  md_case="text made a command";
  md_what=5;
  R3App("::/Programs/MenuT/Run.HC");
  DocClear;
  DocPut->flags&=~DOCF_STRANGE;
  R3App("::/Programs/MenuT/Run.HC");
  MdLeft;
  R3App("::/Programs/MenuC/Run.HC");	//Menus with message codes that are none
  MdSave;
  DocClear;
  MdJump(&DocEntryRun,&MdRun);
  Spawn(&MdHand,NULL,"Hand");
  Spawn(&MdLook,NULL,"Look");
  MdPart("question, its own menu row",4,"::/Programs/MenuQ/Run.HC");
  MdSave;
@JUMPS@
  MdPrinted;
  for (md_k=0;md_k<3;md_k++) {
    MdPart("reads messages",1,"::/Programs/MenuR/Run.HC");
    MdPart("in GetStr",2,"::/Programs/MenuG/Run.HC");
    MdEnded(FALSE);
    md_case="comes right after its end";
    MdEnded(TRUE);
    MdSave;
  }
  md_case="a person's key";	//And one that is typed still does it
  for (md_k=0;md_k<3;md_k++) {
    md_key=0;
    MdPut;
    PutKey(CH_SPACE,0x39);
    FlushMsgs;
  }
  md_k=0;
  MdPart("types",10,"::/Programs/MenuW/Run.HC");
  md_key=-1;
  MdOwns;
  fp_r3_sys=md_old;
  MdCode;
  MdNote("END","");
  MdSave;
  FileWrite("::/Home/OUT/END.TXT","x",1);
}
MdAll;
"""


def menu_part(image):
    folder = ROOT / "build/press_menu"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "d.raw"
    sv.tagged(image, raw)
    c = f"{raw}@@{sv.C*512}"
    get = lambda f: sv.run("mtype", "-i", c, f, ok=False).decode("latin-1")  # noqa: E731
    put = lambda f, data: sv.run("mcopy", "-o", "-i", c, "-", "::/" + f, data=data)  # noqa: E731
    keys = menu_keys()
    text = "Play {" + "".join(f"K(,{ch},0x{sc:X});" for _, ch, sc in keys) + "}"
    assert len(text) < 4096, len(text)
    st = f'if (R3Sys(R3S_WIN,R3W_MENU,"{text}")) FileWrite("bad.TXT","x",1);\n'
    programs = {
        "MenuR": st + "I64 a,b;\ndo GetMsg(&a,&b,1<<MSG_KEY_DOWN); while (a!='q');\n",
        "MenuG": st + "U8 *s;\nBool end=FALSE;\nwhile (!end) {\n  s=GetStr;\n  end=StrOcc(s,'q')>0;\n  Free(s);\n}\n",
        "MenuE": st + "Sleep(300);\n",
        "MenuT": 'U8 *t=StrNew("~~MA,\\"mine\\",LM=\\"Pressed(2);\\\\n\\"~~"),*d;\nfor (d=t;*d;d++) if (*d==\'~\') *d=36;\n'
                 'R3Sys(1,1,t,StrLen(t));\nR3Sys(R3S_WIN,R3W_CURSOR,1);\n',
        "MenuC": "U8 *m[%d]={%s};\nI64 i;\n" % (len(CODES), ",".join(f'"x {{y({x},0,0);}}"' for x in CODES))
                 + 'U8 *r=CAlloc(32);\nfor (i=0;i<%d;i++) {\n  r[i]=\'n\';\n  if (!R3Sys(R3S_WIN,R3W_MENU,m[i])) {\n    r[i]=\'y\';\n'
                   '    R3Sys(R3S_WIN,R3W_MENU_POP);\n  }\n}\nFileWrite("codes.TXT",r,StrLen(r));\n' % len(CODES),
        "MenuW": "R3Sys(R3S_WIN,R3W_MENU,\"x {a(,'a');b(,CH_SPACE);c(,'B');d(,CH_CTRLV);e(,'\\n');}\");\n"
                 'U8 *s=GetStr;\nFileWrite("typed.TXT",s,StrLen(s));\n',
        "MenuQ": st + 'PopUpOk("Is it my turn?\\n");\n'}
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    assert once.count(HOOK) == 1
    for name, source in programs.items():
        sv.run("mmd", "-i", c, f"::/Programs/{name}", ok=False)
        put(f"Programs/{name}/Run.HC", source.encode())
    few = [next(i for i, k in enumerate(keys) if k[0] == n) for n in MENU_FEW]
    stubs = "".join(f'I64 Md{n}({",".join(f"I64 a{i}" for i in range(k))})\n{{\n'
                    + ("  no_warn " + ",".join(f"a{i}" for i in range(k)) + ";\n" if k else "")
                    + f'  MdNote("KEY","{n}");\n  return 0;\n}}\n' for n, k in STARTS.items())
    jumps = "".join(f"  MdJump(&{n},&Md{n});\n" for n in STARTS)
    guest = MENU_GUEST
    for a, b in (("@STUBS@", stubs), ("@JUMPS@", jumps), ("@FEWN@", str(len(few))), ("@FEW@", ",".join(map(str, few + [0] * (16 - len(few)))))):
        guest = guest.replace(a, b)
    put("Home/G.HC", guest.encode())
    put("Home/H.HC", b'DirMk("::/Home/OUT");\nI64 hn;\nU8 *hb=DocSave(DocPut,&hn);\nFileWrite("::/Home/OUT/err.TXT",hb,hn);\n')  # If G stopped
    put("System/StartUp/Once.HC", once.replace(HOOK, b'User("#include \\"::/Home/G\\";\\n#include \\"::/Home/H\\";\\n");\n' + HOOK))
    sv.start(raw, folder, 600, lambda *_: bool(get("::/Home/OUT/END.TXT") or get("::/Home/OUT/err.TXT")))
    log = [x.split("|", 4) for x in get("::/Home/OUT/log.TXT").splitlines()]
    (folder / "log.txt").write_text(get("::/Home/OUT/log.TXT"))
    failed = 0

    def check(what, good, more=""):
        nonlocal failed
        failed += not good
        print("ok  " if good else "FAIL", "menu: " + what + (": " + more if more else ""), flush=True)
    check("it came to its end", any(x[0] == "END" for x in log), "" if get("::/Home/OUT/END.TXT") else get("::/Home/OUT/err.TXT")[-900:])
    check("its menu was taken", not any(get(f"::/Home/Ring3/Files/{n}/bad.TXT") for n in programs))
    lost = [x for x in log if x[0] == "LOST"]
    check("every case was as it should be", not lost, str(lost[:6]))
    read = [int(x[3]) for x in log if x[0] == "READ"]
    check(f"a program that reads messages gets all {len(keys)}", read == [len(keys)] * 3, str(read))
    own = {x[2] for x in log if x[1] == "a person's key" and x[0] == "PRESSED"}
    check("a person's Space still presses a link, a macro and a button", own == {"0", "1", "2"}, str(own))
    made = [(x[0], x[4]) for x in log if x[1] == "text made a command" and x[0] != "LOST"]
    check("a program's text that becomes a macro is a stranger's", sorted(made) == [("STRANGE", x) for x in ("copied", "left behind", "the document", "the entry")], str(made))
    for case, want in (("the system's menu", {"ClipCut", "ClipCopy", "ClipPaste", "EdFindReplace", "EdGoToLine", "EdLineDel", "EdInsWidgetWiz", "EdCodeTools", "PopUpFile", "AdamFile"}),
                       ("a menu with full rights", {"FileMgr", "ClipPaste", "a key"})):
        did = {x[4] for x in log if x[1] == case and x[0] in ("KEY", "PRESSED")}
        if "FullRightsAsk" in did:
            did.add("AdamFile")  # Shift-F5 asks first, unless the cursor is on a link to one of the system's files
        check(f"{case} does what it did", want <= did, str(sorted(want - did)))
    got = get("::/Home/Ring3/Files/MenuW/typed.TXT").strip("\0")
    check("its menu types into what it reads", got == "a B", repr(got))
    got = get("::/Home/Ring3/Files/MenuC/codes.TXT").strip("\0")
    check("only messages that there are make a menu", got == "yyynnnnn", repr(got))
    check("a message's number that is none harms nobody", any(x[0] == "LIVES" for x in log), str([x for x in log if x[0] == "FAULT"]))
    for case in ("a printed CR", "reads messages", "in GetStr", "queued when it ends", "comes right after its end",
                 "question, its own menu row", "question, menu with F12"):
        did = {}
        if not any(x[1] == case and x[0] == "DONE" for x in log):
            check(f"{case}: it ran", False)
            continue
        for x in log:
            # Key -1: none of the menu's. And R3App itself sets back the border and the word list
            if x[1] == case and x[0] in ("PRESSED", "RAN", "KEY") and x[3] != "-1" and not (
                    "its end" in case or "it ends" in case) * (x[4] in ("WinBorder", "AutoComplete")):
                name = keys[int(x[3])][0] if 0 <= int(x[3]) < len(keys) else x[3]
                did.setdefault("presses" if x[0] != "KEY" else x[4], set()).add(name)
        check(f"{case}: reaches nothing of the system's", not did, "; ".join(f"{k}: {', '.join(sorted(v))}" for k, v in sorted(did.items())))
    print(f"menu: {failed} failed" if failed else "menu: all passed", "-", folder)
    return failed


def main():
    a = argparse.ArgumentParser()
    a.add_argument("image", type=Path)
    a.add_argument("--part", choices=("text", "menu", "all"), default="all")
    o = a.parse_args()
    bad = menu_part(o.image.resolve()) if o.part != "text" else 0
    if o.part == "menu":
        return bool(bad)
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
    return bool(failed or bad)


if __name__ == "__main__":
    sys.exit(main())
