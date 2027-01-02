#!/usr/bin/env python3
"""Pictures and songs in documents from elsewhere, in QEMU: python3 -B tools/tests/pictures_vm.py IMAGE [PART ...]

sizes    pictures whose counts and sizes don't fit their data: opening them stops nothing and shows none of the memory
slow     pictures that would take for ever to draw, and many big ones in one document
songs    songs without a note, with endless or very short notes, two in one document
keep     a bad picture stays in the document when that is saved; the picture editor and a copy of it do no harm
shipped  every picture and song that comes with CalicOS is fine; how long a big document takes
random   random pictures: what the check lets through is drawn in time and writes nothing outside; it reads nothing outside
"""
import math
import os
import shutil
import struct
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import attic  # noqa: E402
from tools.tests.ssh_guest import Guest  # noqa: E402

M = 0x7fffffff
END = b"\0"


def i(*a):
    return struct.pack(f"<{len(a)}i", *a)


def f(x):
    return struct.pack("<d", x)


def e(kind, data=b""):
    return bytes([kind]) + data


def doc(data, size=None, times=1):
    text = b"PICTURE\n\n" + b'$SP,"<1>",BI=1$\n' * times + b"\n\n\nEND\n\0"
    return text + struct.pack("<4I", 1, 0, len(data) if size is None else size, 1) + data


def song(*s):
    return ("SONG\n" + "".join(f'$SO,"<1>",A="{x}"$\n' for x in s) + "END\n").encode()


TRI = i(0, 0, 0, 50, 0, 0, 0, 50, 0)
GOOD = e(1, b"\4") + e(14, i(60, 40, 15)) + END
SIZES = {
    "good": doc(GOOD),
    "empty": doc(b""),
    "noend": doc(GOOD[:-1]),
    "badtype": doc(e(77) + END),
    "loop": doc(e(9, i(-37, 5, 5)) + END),
    "polyhuge": doc(e(11, i(M)) + END),
    "polyneg": doc(e(11, i(-1000)) + END),
    "bitmap": doc(e(23, i(0, 0, 600, 300)) + b"\1\2\3" + END),
    "bitmaphuge": doc(e(23, i(0, 0, M - 7, M)) + END),
    "meshindex": doc(e(24, i(3, 1)) + TRI + i(4, 0, 1, 100000000) + END),
    "meshcount": doc(e(24, i(M, 1)) + TRI + i(4, 0, 1, 2) + END),
    "meshneg": doc(e(24, i(-1, 1)) + TRI + i(4, 0, 1, 2) + END),
    "splinezero": doc(e(17, i(0)) + e(19, i(1)) + i(1, 1, 1) + e(18, i(0)) + e(20, i(0)) + END),
    "splineneg": doc(e(17, i(-1)) + END),
    "splinehuge": doc(e(19, i(100000000)) + END),
    "text": doc(e(27, i(5, 5)) + b"A" * 3000),
    "textempty": doc(e(29, i(5, 5)) + END + END),
    "binsize": doc(GOOD, size=0xFFFFFFF0),
    "nobin": b'PICTURE\n$SP,"<1>",BI=9$\nEND\n',
    "bpself": b'PICTURE\n$SP,"<1>",BI=1,BP="C:/Home/Xbpself.DD,1"$\nEND\n',
    "bpfile": b'PICTURE\n$SP,"<1>",BI=1,BP="C:/System/Kernel/KernelA.HH.Z,1"$\nEND\n',
    "bpdrive": b'PICTURE\n$SP,"<1>",BI=1,BP="Q:/Nothing/x.DD,1"$\nEND\n',
}
SLOW = {
    "meshtris": doc(e(24, i(3, M)) + TRI + i(4, 0, 1, 2) + END),
    "meshbig": doc(e(24, i(3, 1)) + i(-M, -M, 0, M, 0, 0, 0, M, 0) + i(4, 0, 1, 2) + END),
    "circle": doc(e(14, i(60, 20, M)) + END),
    "sides": doc(e(16, i(60, 20, 20, 20) + f(0) + i(M)) + END),
    "ellipse": doc(e(15, i(60, 20, 1 << 30, 1 << 30) + f(0)) + END),
    "nonumber": doc(e(15, i(60, 20, 20, 10) + f(math.nan)) + e(13, i(0, 0, 20, 20) + f(math.nan)) + END),
    "line": doc(e(10, i(-M, -M, M, M)) + END),
    "pen": doc(e(3, i(M)) + e(10, i(0, 0, 50, 50)) + END),
    "penneg": doc(e(3, i(-M)) + e(8, i(0, 0)) + END),
    "flood": doc(e(21, i(5, 5)) + END),
    "many": doc(e(3, i(63)) + e(14, i(60, 20, 600)) + END, times=400),
}
SONGS = {
    "song": song("4qCDEFG"), "songempty": song(""), "songties": song("((("), "songshort": song("t" * 400 + "ABC"),
    "songlong": song("." * 400 + "ABC"), "songmeter": song("M0/0qA"), "songodd": song("q!#AbZ#"),
    "songtwo": song("4qCDEFG", "5qGFEDC"),
}
# As much as the limits allow, twice in a document: the slowest that can still be drawn
BUDGET = {
    "maxflood": doc(e(21, i(5, 5)) * 29 + END, times=2),
    "maxcurve": doc(e(3, i(63)) + e(20, i(14)) + i(*[x * 97 % 300 for x in range(42)]) * 1 + END, times=40),
    "maxpolygon": doc(e(3, i(63)) + (e(16, i(60, 20, 150, 150) + f(1) + i(40))) * 5 + END, times=2),
    "maxcircle": doc(e(3, i(8)) + e(14, i(60, 20, 300)) * 190 + END, times=2),
    "maxpoints": doc((e(3, i(63)) + e(8, i(40, 40))) * 2450 + END, times=2),
}
DOCS = {**SIZES, **SLOW, **BUDGET, **SONGS}
SHOWN = ("good", "flood", "textempty", "splinezero", "many", *BUDGET)  # real pictures: these may be drawn
HELP = r'''
public Bool PsKept(U8 *name)
{//Read, saved, and the saved one saved again: is the picture's data there, and the command?
  I64 n1,n2,l1,l2;
  U8 *to="C:/Home/Xkept.DD",*a,*b;
  CDoc *d=DocRead(name);
  Bool res;
  StrCpy(d->filename.name,to);
  DocWrite(d);
  DocDel(d);
  d=DocRead(to);
  DocWrite(d);
  DocDel(d);
  a=FileRead(name,&n1);
  b=FileRead(to,&n2);
  l1=StrLen(a)+1+16; l2=StrLen(b)+1+16;
  res=StrMatch("$$SP",b) && n1-l1==n2-l2 && !MemCmp(a+l1,b+l2,n1-l1);
  Free(a);
  Free(b);
  return res;
}
public I64 ps_n=0,ps_bad=0,ps_cost=0,ps_songs=0,ps_doc=0;
public U8 *ps_list=NULL;
public F64 ps_ms=0;
public U0 PsSay(U8 *st)
{
  U8 *st2=MStrPrint("%s%s\n",ps_list,st);
  if (StrLen(ps_list)<1500) {
    Free(ps_list);
    ps_list=st2;
  } else Free(st2);
}
public U0 PsTree(CDirEntry *de)
{//Each picture of each document and source
  CDoc *d;
  CDocEntry *e;
  CDC *dc=DCNew(640,480);
  I64 k,sum;
  F64 t;
  for (;de;de=de->next)
    if (de->attr&RS_ATTR_DIR) PsTree(de->sub);
    else if (FilesFindMatch(de->full_name,"*.DD*;*.HC*;*.HH*")) {
      d=DocRead(de->full_name);
      sum=0;
      for (e=d->head.next;e!=d;e=e->next) {
	if (e->type_u8==DOCT_SONG) ps_songs++;
	if (e->type_u8==DOCT_SPRITE) {
	  ps_n++;
	  k=DocBinPic(e->bin_data);
	  if (k>ps_cost) ps_cost=k;
	  if (k<=0) {
	    ps_bad++;
	    PsSay(de->full_name);
	  } else {
	    sum+=k;
	    t=tS;
	    Sprite3(dc,300,200,0,e->bin_data->data);
	    DCRst(dc);
	    t=(tS-t)*1000;
	    if (t>ps_ms) ps_ms=t;
	  }
	}
      }
      DocDel(d);
      if (sum>ps_doc) ps_doc=sum;
      Yield;
    }
  DCDel(dc);
}
'''
RANDOM = r'''
#define SFG 0x100000
public I64 sf_n=0,sf_bad=0,sf_drawn=0,sf_reads=0,sf_cost=0,sf_cost_ms=0;
public F64 sf_ms=0;
I64 SfNum(I64 k)
{
  switch (k) {
    case 0: return RandI32%100;
    case 1: return RandI32%1000;
    case 2: return RandI32%3000;
    case 3: return RandI32>>12;
    case 4: return I32_MAX-RandU16%700;
    case 5: return I32_MIN+RandU16%700;
  }
  return RandU16%700;
}
public U0 SfRun(I64 type,I64 cnt,I64 kinds)
{//Pictures of one element of this type
  CDC *dc=DCNew(640,480);
  U8 *old=dc->body,*buf=MAlloc(SFG*2+640*480),*s=MAlloc(0x3000),*p;
  I64 i,j,c,bad,size,small;
  F64 t;
  MemSet(buf,0x5A,SFG*2+640*480);
  dc->body=buf+SFG;
  for (i=0;i<cnt;i++) {
    MemSet(s,0,0x3000);
    p=s;
    *p++=SPT_COLOR; *p++=RandU16&15;
    if (RandU16&1) {*p++=SPT_THICK; *p(I32 *)=RandU16%70; p+=4;}
    *p++=type;
    small=RandU16&1;	//Else pictures with many numbers are hardly ever let through
    for (j=0;j<100;j++)
      if (small) p(I32 *)[j]=SfNum(0);
      else p(I32 *)[j]=SfNum(RandU16%kinds);
    if (type==SPT_POLYLINE || SPT_BSPLINE2<=type<=SPT_BSPLINE3_CLOSED) p(I32 *)[0]=RandU16%15;
    if (type==SPT_POLYPT) p(I32 *)[0]=RandU16%600;
    if (type==SPT_ELLIPSE || type==SPT_POLYGON || type==SPT_ROTATED_RECT) (p+16)(F64 *)[0]=Rand*7;
    if (type==SPT_POLYGON) (p+24)(I32 *)[0]=RandU16%50;
    if (type==SPT_BITMAP) {
      p(I32 *)[2]=RandU16%90;
      p(I32 *)[3]=RandU16%80;
    }
    if (type==SPT_MESH) {
      p(I32 *)[0]=6; p(I32 *)[1]=4;
      for (j=0;j<16;j++) if (j&3) p(I32 *)[20+j]=RandU16%6; else p(I32 *)[20+j]=RandU16&15;
    }
    if (type==SPT_SHIFTABLE_MESH) {
      p(I32 *)[3]=6; p(I32 *)[4]=4;
      for (j=0;j<16;j++) if (j&3) p(I32 *)[23+j]=RandU16%6; else p(I32 *)[23+j]=RandU16&15;
    }
    size=p-1-s+SpriteElemSize(p-1-offset(CSprite.start));
    sf_n++;
    if (0<size<0x2F00) {
      MemSet(s+size,0,0x3000-size);	//The end
      c=SpriteCheck(s,size+1);
      for (j=0;j<8;j++) {//Cut off somewhere: what lies behind must make no difference
	bad=RandU16%(size+1);
	p=MAlloc(size+600);
	MemCpy(p,s,bad);
	MemSet(p+bad,0xFF,size+600-bad);
	if (SpriteCheck(p,bad)>0) sf_reads++;
	MemSet(p+bad,0,size+600-bad);
	if (SpriteCheck(p,bad)>0) sf_reads++;
	Free(p);
      }
      if (c>0) {
	sf_drawn++;
	t=tS;
	Sprite3(dc,RandU16%640,RandU16%480,0,s);
	t=(tS-t)*1000;
	if (c>sf_cost) sf_cost=c;
	if (t>sf_ms) {
	  sf_ms=t;
	  sf_cost_ms=c;
	}
	DCRst(dc);
	bad=0;
	for (j=0;j<SFG;j+=8)
	  if ((buf+j)(I64 *)[0]!=0x5A5A5A5A5A5A5A5A || (buf+SFG+640*480+j)(I64 *)[0]!=0x5A5A5A5A5A5A5A5A) bad++;
	if (bad) {
	  sf_bad++;
	  MemSet(buf,0x5A,SFG);
	  MemSet(buf+SFG+640*480,0x5A,SFG);
	}
      }
    }
    Yield;
  }
  dc->body=old;
  DCDel(dc);
  Free(buf);
  Free(s);
}
'''


class Test:
    def __init__(self, image, folder):
        self.image, self.folder, self.g, self.failed, self.said = image, folder, None, 0, 0

    def guest(self):
        if self.g is None:
            self.g = Guest(self.image, self.folder, extra=[(f"Home/X{k}.DD", v) for k, v in DOCS.items()] +
                           [("Home/Ps.HC", HELP.encode()), ("Home/Sf.HC", RANDOM.encode())])
            self.g.ask('while (!desktop_drawn) Sleep(100);Sleep(3000);Adam("CTask *xw=NULL;");', 120)
        return self.g

    def say(self, ok, what):
        self.said += 1
        self.failed += not ok
        print("ok  " if ok else "FAIL", what, flush=True)

    def stop(self):
        if self.g:
            self.g.stop()
        self.g = None

    def rate(self):
        """How often the screen is drawn in a second. None: nobody answers any more"""
        try:
            return int(self.g.ask('I64 a=winmgr.updates;Sleep(1000);rb=MStrPrint("%d",winmgr.updates-a);', 12))
        except (OSError, RuntimeError, ValueError):
            return None

    def opens(self, name):
        """Open the document. The screen must go on, and no more than a small sign may be in the picture's place"""
        g = self.guest()
        try:
            g.ask(f'xw=User("WinBorder(ON);Ed(\\"C:/Home/X{name}.DD\\");\\n");Sleep(1500);', 15)
        except (OSError, RuntimeError):
            pass
        n = self.rate()
        shot = g.shot("x-" + name)
        ok = n is not None and n > (2 if name in BUDGET else 8)
        self.say(ok, f"{name}: it opens, the screen goes on ({n} times a second)")
        if ok and name not in SHOWN and not name.startswith("song"):
            dots = marks(shot)
            self.say(dots < 900, f"{name}: nothing strange on the screen ({dots} dots)")
        if name == "good":
            self.say(marks(shot) > 900 or red(shot) > 60, "good: the picture is there")
        if ok:
            try:
                g.ask("if (TaskValidate(xw)) Kill(xw);Sleep(700);", 15)
                return
            except (OSError, RuntimeError):
                self.say(False, f"{name}: it can be closed again")
        self.stop()

    def sizes(self):
        for name in SIZES:
            self.opens(name)
        # What lies behind a picture's data is luck. Here it is red, and then comes an end: none of it may be seen
        g = self.guest()
        g.ask('xw=User("WinBorder(ON);Ed(\\"C:/Home/Xtext.DD\\");\\n");Sleep(1500);'
              'CDoc *to=DocPut(xw),*d=DocRead("C:/Home/Xbitmap.DD");CDocEntry *e=d->head.next;U8 *b=CAlloc(200000,xw);'
              'while (e->type_u8!=DOCT_SPRITE) e=e->next;'
              'MemSet(b,RED,180100);MemCpy(b,e->bin_data->data,e->bin_data->size-1);MemSet(b+180017,0,100);e->bin_data->data=b;'
              'DocLock(to);DocInsDoc(to,d);DocUnlock(to);Sleep(1500);')
        n = red(g.shot("x-behind"))
        self.say(n < 300, f"bitmap: nothing of the memory behind it is shown ({n} red dots)")
        self.stop()

    def slow(self):
        for name in SLOW:
            self.opens(name)
        for name in BUDGET:
            try:
                t = self.guest().ask(f'F64 t0;I64 c=0;CDocEntry *e;xw=User("WinBorder(ON);Ed(\\"C:/Home/X{name}.DD\\");\\n");Sleep(2500);'
                                     'e=DocPut(xw)->head.next;while (e->type_u8!=DOCT_SPRITE) e=e->next;c=e->bin_data->pic;'
                                     't0=tS;DocUpdateTaskDocs(xw);rb=MStrPrint("cost %d, %0.1f ms",c,(tS-t0)*1000);Kill(xw);Sleep(500);', 30)
            except (OSError, RuntimeError):
                t = "cost not told"
                self.stop()
            print(f"     {name}: one picture's {t} for the document", flush=True)
            self.opens(name)

    def songs(self):
        for name in SONGS:
            self.opens(name)
        g = self.guest()
        g.ask('xw=User("WinBorder(ON);Ed(\\"C:/Home/Xsongtwo.DD\\");\\n");Sleep(2500);')
        a = g.ask('U8 *st=NULL;CTask *t=music.cur_song_task;I64 i,n=0;if (music.cur_song) st=StrNew(music.cur_song);'
                  'for (i=0;i<20;i++) {Sleep(50);if (!st || !music.cur_song || StrCmp(st,music.cur_song) || t!=music.cur_song_task) n++;}'
                  'rb=MStrPrint("%d %d %s",t!=NULL,n,st);')
        self.say(a == "1 0 4qCDEFG", f"songtwo: the first one plays, and goes on ({a})")
        g.ask("Kill(xw);Sleep(1000);")
        self.say(g.num("music.cur_song_task!=NULL") == 0, "it ends with its window")
        g.ask('xw=User("WinBorder(ON);Ed(\\"C:/Home/Xsong.DD\\");\\n");Sleep(1000);')
        n = g.num("music.play_note_num")
        time.sleep(1)
        self.say(g.num("music.play_note_num") != n, "a song plays note after note")
        g.ask("Kill(xw);Sleep(1000);")

    def keep(self):
        g = self.guest()
        g.ask('Adam("#include \\"::/Home/Ps\\";");', 60)
        for name in ("good", "noend", "bitmap", "loop", "polyhuge", "meshindex", "circle", "text", "binsize"):
            try:
                got = g.num(f'PsKept("C:/Home/X{name}.DD")')
            except (OSError, RuntimeError, ValueError):
                got = None
            self.say(got == 1, f"{name}: saved twice, and all of its data is still there")
            if got is None:
                self.stop()
                g = self.guest()
                g.ask('Adam("#include \\"::/Home/Ps\\";");', 60)
        for name in ("bitmap", "loop"):
            g.ask(f'xw=User("WinBorder(ON);Ed(\\"C:/Home/Xgood.DD\\");\\n");Sleep(1500);')
            try:
                g.ask(f'CDoc *d=DocRead("C:/Home/X{name}.DD"),*to=DocPut(xw);DocLock(to);DocInsDoc(to,d);DocUnlock(to);DocDel(d);Sleep(1000);', 15)
                n = self.rate()
            except (OSError, RuntimeError):
                n = None
            g.shot("copy-" + name)
            self.say(n is not None and n > 8, f"{name}: put into another document")
            if n is None:
                self.stop()
                g = self.guest()
            else:
                g.ask("Kill(xw);Sleep(700);")
            try:
                g.ask(f'xw=User("WinBorder(ON);Ed(\\"C:/Home/X{name}.DD\\");\\n");Sleep(1500);', 15)
                g.ask('CDoc *d=DocPut(xw);CDocEntry *e=d->head.next;DocLock(d);while (e!=d && e->type_u8!=DOCT_SPRITE) e=e->next;'
                      'd->cur_entry=e;d->cur_col=e->min_col;DocUnlock(d);', 15)
                g.key("ctrl-r")
                time.sleep(2)
                front = g.ask('CDoc *d=DocPut(sys_focus_task);if (d) rb=DocSave(d);', 15)
            except (OSError, RuntimeError):
                front = "no answer"
            g.shot("editor-" + name)
            self.say("is damaged" in front, f"{name}: the picture editor says what is wrong")
            if front == "no answer":
                self.stop()
                g = self.guest()
            else:
                g.key("esc")
                time.sleep(1)
                g.ask("if (TaskValidate(xw)) Kill(xw);Sleep(700);")
        g.ask('xw=User("WinBorder(ON);Ed(\\"C:/Home/Xgood.DD\\");\\n");Sleep(1500);')
        g.ask('CDoc *d=DocPut(xw);CDocEntry *e=d->head.next;DocLock(d);while (e!=d && e->type_u8!=DOCT_SPRITE) e=e->next;'
              'd->cur_entry=e;d->cur_col=e->min_col;DocUnlock(d);')
        g.key("ctrl-r")
        time.sleep(3)
        front = g.ask('CDoc *d=DocPut(sys_focus_task);if (d) rb=DocSave(d);')
        g.shot("editor-good")
        self.say("Sprite Main Menu" in front, "good: the picture editor opens")
        self.stop()

    def shipped(self):
        g = self.guest()
        t = g.ask('F64 t0=tS,t1;CDoc *d=NULL;I64 i;for (i=0;i<20;i++) {DocDel(d);d=DocRead("C:/Programs/Examples/Graphics/SpriteText.HC.Z");}'
                  't1=tS;for (i=0;i<20;i++) DocRecalc(d);DocDel(d);'
                  'rb=MStrPrint("read %0.2f ms, worked out %0.2f ms",(t1-t0)*50,(tS-t1)*50);', 60)
        print("     a source with pictures:", t, flush=True)
        t = g.ask('F64 t0;I64 i;xw=User("WinBorder(ON);Ed(\\"C:/System/Help/Boot.DD\\");\\n");Sleep(2500);'
                  't0=tS;for (i=0;i<100;i++) DocUpdateTaskDocs(xw);rb=MStrPrint("drawn in %0.3f ms",(tS-t0)*10);Kill(xw);', 60)
        print("     the help page Boot.DD:", t, flush=True)
        t = g.ask('F64 t0=tS,t1;CDoc *d=NULL;I64 i;for (i=0;i<20;i++) {DocDel(d);d=DocRead("C:/Games/Titanium/Titanium.HC.Z");}'
                  't1=tS;for (i=0;i<20;i++) DocRecalc(d);DocDel(d);'
                  'rb=MStrPrint("read %0.2f ms, worked out %0.2f ms",(t1-t0)*50,(tS-t1)*50);', 60)
        print("     a game with big pictures:", t, flush=True)
        try:
            g.ask('Adam("#include \\"::/Home/Ps\\";");', 60)
            for top in ("System", "Programs", "Games"):
                g.ask(f'if (!ps_list) ps_list=StrNew("");CDirEntry *de=FilesFind("C:/{top}/*",FUF_RECURSE);PsTree(de);DirTreeDel(de);', 150)
            got = [g.num(x) for x in ("ps_n", "ps_bad", "ps_cost", "ps_songs", "ToI64(ps_ms*1000)", "ps_doc", "PIC_DOC_MAX")]
            self.say(got[0] > 150 and got[1] == 0 and got[5] < got[6], f"{got[0]} pictures, {got[1]} refused; the biggest costs {got[2]} and takes {got[4]} us, the fullest document {got[5]} of {got[6]}; {got[3]} songs")
            if got[1]:
                print(g.ask("rb=StrNew(ps_list);"), flush=True)
        except (OSError, RuntimeError, ValueError) as err:
            self.say(False, f"the pictures that come with CalicOS: {err}")

    def random(self):
        for kinds, count in ((4, 150), (7, 60)):
            for kind in range(4, 30):
                if kind in (5, 6):  # only a switch
                    continue
                g = self.guest()
                try:
                    g.ask('if (!HashFind("SfRun",adam_task->hash_table,HTT_FUN)) Adam("#include \\"::/Home/Sf\\";");', 60)
                    g.ask(f"sf_n=sf_bad=sf_drawn=sf_reads=sf_cost=sf_cost_ms=0;sf_ms=0;SfRun({kind},{count},{kinds});", 60)
                    n, bad, drawn, reads, cost, at, ms = (g.num(x) for x in ("sf_n", "sf_bad", "sf_drawn", "sf_reads", "sf_cost", "sf_cost_ms",
                                                                            "ToI64(sf_ms)"))
                except (OSError, RuntimeError, ValueError) as err:
                    self.say(False, f"kind {kind}, numbers {kinds}: {type(err).__name__}")
                    self.stop()
                    continue
                self.say(n == count and not bad and not reads and ms < 500 and drawn > count // 8,
                         f"kind {kind}, numbers {kinds}: {drawn} of {n} drawn, {bad} wrote outside, {reads} times read outside, "
                         f"at most {ms} ms (cost {at} of {cost})")


def dots(path, want):
    data = path.read_bytes()
    head, rest = data.split(b"\n255\n", 1)
    w = int(head.split()[1])
    k = 0
    for y in range(66, 410):  # below the title and the menu of a full window
        for x in range(34, 622):
            if want(*rest[(y * w + x) * 3:(y * w + x) * 3 + 3]):
                k += 1
    return k


def marks(path):
    return dots(path, lambda r, g, b: not (r == g == b == 255))


def red(path):
    return dots(path, lambda r, g, b: r > 120 and g < 60 and b < 60)


PARTS = ("sizes", "slow", "songs", "keep", "shipped", "random")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    parts = sys.argv[2:] or PARTS
    for part in parts:
        if part not in PARTS:
            sys.exit(f"no such part: {part}")
    folder = ROOT / f"build/pictures_vm-{os.getpid()}"  # its own: several can run in one worktree
    for old in folder.parent.glob("pictures_vm-*"):  # of runs that are over
        if old == folder or not Path("/proc", old.name.split("-")[1]).exists():
            shutil.rmtree(old, ignore_errors=True)
    folder.mkdir(parents=True)
    image = attic.image(Path(sys.argv[1]).resolve(), folder / "examples.raw")  # "shipped" checks their pictures too
    t = Test(image, folder)
    try:
        for part in parts:
            print("==", part, flush=True)
            before = t.said
            getattr(t, part)()
            if t.said == before:
                t.say(False, f"{part}: nothing was tested")
    finally:
        t.stop()
        (folder / "disk.raw").unlink(missing_ok=True)
        image.unlink(missing_ok=True)
    print(f"{t.failed} failed" if t.failed else f"all {t.said} passed" if t.said else "nothing was tested")
    return 1 if t.failed or not t.said else 0


if __name__ == "__main__":
    sys.exit(main())
