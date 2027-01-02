#!/usr/bin/env python3
"""Broken lines and damaged modules for the command line in ring 3:
python3 -B tools/tests/shell_fuzz.py IMAGE [--seed N] [--batches N] [--lines N] [--only BATCH]
The compiler and the loader run in ring 0, so whatever is typed, the system must go on. In QEMU.
"""
import argparse
import random
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv  # noqa: E402
from tools.tests.shell_vm import HOOK, LINES  # noqa: E402

# Lines that build on each other: what one leaves behind, the next ones use, change or spoil
MORE = r'''
class A {I64 x,y; A *next;};
class B:A {U8 name[16]; F64 f;};
union U {I64 i; U8 b[8]; F64 f;};
class A {I64 z;};
A one; one.x=1; one.y=2; one.next=&one;
B two; two.x=3; two.f=1.5;
one.next->next->x+two.x;
extern I64 Later(I64 n);
I64 Later(I64 n) {return n+1;}
I64 Later(I64 n,I64 m=5) {return n*m;}
Later(3);
I64 Uses(I64 n) {return Later(n)+Later(n+1);}
Uses(2);
U0 Pr(U8 *fmt,...) {I64 i; for (i=0;i<argc;i++) "%d ",argv[i];}
Pr("x",1,2,3);
I64 G(I64 a,I64 b=7,I64 c=sizeof(A)) {return a+b+c;}
G(1); G(1,2); G(1,,3);
I64 sw; switch (3) {case 1: sw=1; break; case 2...5: sw=2; break; default: sw=9;}
sw;
I64 tab[2][3]={{1,2,3},{4,5,6}}; tab[1][2];
U8 *names[3]={"a","bb","ccc"}; names[2];
F64 f=1.0/3; f*3;
I64 (*fn)(I64 n,I64 m); fn=&Later; (*fn)(2,3);
#define TWO 2
#define SUM(1+TWO)
TWO*TWO;
#ifdef TWO "yes\n"; #else "no\n"; #endif
#if 1+1==2 "two\n"; #endif
#undef TWO
asm {MYLAB:: MOV RAX,5 RET}
_extern MYLAB I64 MyLab();
MyLab;
I64 Asm1() {asm {MOV RAX,1}; return 3;}
I64 reg R12 q=5; q;
U0 Sub() {start: "["; end: "]";}
try {throw('Abc');} catch {Fs->catch_except=TRUE; Fs->except_ch;}
I64 huge=0x7FFFFFFFFFFFFFFF; huge+1;
-9223372036854775808/-1;
5/0; 5%0; 5.0/0;
1<<64; 1>>-1;
sizeof(B); offset(B.f);
&one; &two.name; &Later;
one.x++ + ++one.y;
!one.x && one.y || one.x;
(5+3)*2-1`2;
'ABCDEFGH'; 'A'+1;
"%s %d %5.3f %c %X %Q\n","st",1,2.5,'c',255,"q";
I64 a1,b1=3,*c1=&b1; *c1=9; b1;
c1[0]; c1(U8 *)[0]; c1(F64 *);
;;;
{I64 k=1; {I64 k=2; k;} k;}
lastclass; __LINE__; __FILE__; __DIR__;
public I64 pub=1; static I64 st1=2; pub+st1;
interrupt U0 Irq() {}
haserrcode argpop noargpop nostkchk I64 Odd() {return 1;}
_import MYLAB2 I64 Imp2(); Imp2;
import I64 Imp3(); Imp3;
lock {one.x++;}
no_warn one;
I64 Rec(I64 n) {if (n<=0) return 0; return Rec(n-1)+1;}
Rec(50);
#help_index "x"
#assert 1
#include "Nowhere"
#include "Part"
return 5;
break;
#define CIR CIR
CIR;
#define CI2 1+CI2
CI2;
#define CI3 CI3+1
switch (1) {case 0x7FFFFFFFFFFFFFFF...0x7FFFFFFFFFFFFFFF: 1;}
switch (1) {case 0x7FFFFFFFFFFFFF00...0x7FFFFFFFFFFFFFFF: 1;}
MAlloc(200000000); MAlloc(200000000);
I64 mm; for (mm=0;mm<100;mm++) MAlloc(10000000);
I64 w3[6000000]={1}; w3[0];
CI3;
union Un {I64 a,b,c,d,e,f,g,h;}; Un un={1,2,3,4,5,6,7,8};
class Sm {I64 a,b,c; $$=0; U8 d;}; Sm sm={1,2,3,4};
class Lg {$$=5000; }; Lg lg=5;
class Ng {$$=-5000; I64 x;}; Ng ng={5};
I64 wr[0x2000000000000000][8]={1,2,3,4,5,6,7,8};
I64 w2[4000000000000];
class Wc {U8 x[0x4000000000000000]; U8 y[0x4000000000000000];}; Wc wc[4]={1,2,3};
U8 st5[3]="longer than three";
I64 ar3[2]={1,2,3,4,5,6,7,8,9};
extern class Ca; class Cb:Ca {I64 x;}; class Ca:Cb {I64 y;}; Ca ca; ca.zz;
class Cs:Cs {I64 y;}; Cs cs; cs.zz;
switch (1) {case 0...0x7FFFFFFFFFFFFFFF: 1;}
switch (1) {case -9223372036854775807...9223372036854775807: 1;}
asm {ALIGN 0x100000000000,0}
asm {DU8 0x100000000000 DUP(0);}
Uses(Uses(Uses(Uses(Uses(1)))));
{{{{{{{{{{1;}}}}}}}}}}
'''.strip().splitlines()
SKIP = re.compile(r"Del\(|Copy\(|Move\(|FileWrite|while|goto|\bdo\b|exit|Sleep|Get|Press|Deep|Again", re.I)
TOKENS = """( ) [ ] { } ; , . -> :: : = == += ++ -- & && | || ^ ! ~ * / % ` << >> < > ... " ' \\ # $$ @ ? 0 1 -1 5 0x7FFFFFFF
0xFFFFFFFFFFFFFFFF 1.5 1e999 'A' "s" I64 U8 F64 U0 Bool class union extern _extern import public static reg noreg return if else
switch case default: break try catch throw sizeof offset asm #define #ifdef #if #endif #else #undef #exe lock start: end: no_warn
A B U one two Later Uses G fn tab names f a st pt CPt Twice Four fp NUM Fs Fs->task_flags ans this lastclass argc argv MYLAB
R12 RAX MOV RET DU8 DUP ALIGN IMPORT LIST BINFILE I32 U16 U32 I0 F64* I64** ();""".split()


def made(rng, count):
    base = [line for line, _ in LINES if not SKIP.search(line)] + MORE
    res = []
    for i in range(count):
        line = rng.choice(base)
        for _ in range(rng.choice((0, 0, 1, 1, 2, 4))):
            parts = re.findall(r"\w+|\s+|[^\w\s]", line) or [";"]
            k, how = rng.randrange(len(parts)), rng.randrange(9)
            if how == 0:
                del parts[k]
            elif how == 1:
                parts.insert(k, parts[k])
            elif how == 2:
                parts[k] = rng.choice(TOKENS)
            elif how == 3:
                parts.insert(k, " " + rng.choice(TOKENS) + " ")
            elif how == 4:
                parts = parts[:k]
            elif how == 5:
                m = rng.randrange(len(parts))
                parts[k], parts[m] = parts[m], parts[k]
            elif how == 6:
                parts += [" "] + re.findall(r"\w+|\s+|[^\w\s]", rng.choice(base))
            elif how == 7:
                parts.insert(k, rng.choice(("(", "[", "{", "*", "&", "-", "!", "~", "Uses(", "if (1) ", "{{", "sizeof(", "one.next->", "I64 (*", "((", "1+(", "union {")) * rng.choice((3, 40, 300, 3000)))
            else:
                parts[k] = chr(rng.choice((1, 2, 5, 9, 27, 36, 92, 127, 128, 200, 255)))
            line = "".join(parts)
        if not SKIP.search(line) and "\n" not in line and line.strip() and not ("for" in line and "for (mm" not in line):
            res.append(line[:20000])
    return res


GUEST = r'''
U8 *fz_bad;
U0 FzMods()
{//Good modules with some bytes changed: refused, or taken; never a crash here
  U8 *good,*bad,*prog;
  I64 size,i,j,n,max,took=0,no=0,more=0,seed=SEED;
  CR3Proc *p=NULL,*q;
  CBinFile *h;
  U8 *regs=NULL;
  CCmpNote *notes=NULL;
  Fs->cmp_keep=TRUE;
  R3Make("::/System/Ring3/ShellLoop","~/FzP",&regs,&notes);
  R3MakeLine("I64 mm=3; I64 Mf(I64 n) {return n*mm;} \"%d\\n\",Mf(4); DocSave(NULL);","C:/Home","~/FzL");
  Fs->cmp_type=RT_I0;
  good=FileRead("~/FzL.BIN.Z",&size);
  prog=StrNew("~/FzP.BIN.Z");
  Seed(seed);
  if (good) {
    for (i=0;i<MODS;i++) {
      bad=MAlloc(size+64);
      MemCpy(bad,good,size);
      h=bad;
      n=RandU16%6+1;
      for (j=0;j<n;j++) {
	max=size;
	if (RandU16&1) max=sizeof(CBinFile);
	if (RandU16%3==0 && h->patch_table_offset<size && 0<h->patch_table_offset)
	  bad[h->patch_table_offset+RandU32%(size-h->patch_table_offset)]=RandU16;
	else if (RandU16&1)
	  bad[RandU32%max]=RandU16;
	else
	  *(bad+RandU32%(max-8))(U32 *)=RandU32<<(RandU16&31);
      }
      max=size;
      if (RandU16%4==0) max=RandU32%size+1;
      FileWrite("~/FzD.BIN",bad,max);
      Free(bad);
      if (q=R3Load("~/FzD.BIN",FALSE)) {
	took++;
	R3ProcFree(q);
      } else
	no++;
      if (i%50==0) {
	if (p) R3ProcFree(p);
	p=R3Load(prog,TRUE);
      }
      if (p && R3LoadMore(p,"~/FzD.BIN")) more++;
    }
    if (p) R3ProcFree(p);
  }
  CmpNamesDel;
  Fs->cmp_keep=FALSE;
  good=MStrPrint("taken %d refused %d added %d of %d\n",took,no,more,MODS);
  FileWrite("::/Home/MODS.TXT",good,StrLen(good));
}
CTask *fz_task=NULL;
Bool fz_rest=FALSE,fz_rests=FALSE;	//While the memory is filled on purpose, the spy rests: it would get none either
U0 FzSpy(I64)
{//What every window says, for when it gets stuck
  CTask *t;
  CDoc *d,*o;
  U8 *b;
  I64 z,bp;
  while (TRUE) {
    for (z=0;z<100;z++) {
      Sleep(50);
      while (fz_rest) {fz_rests=TRUE; Sleep(50);}
      fz_rests=FALSE;
    }
    if (TaskValidate(fz_task) && sys_focus_task!=fz_task) WinToTop(fz_task);	//Ctrl-Alt-C goes to the window in front
    o=DocNew;
    DocPrint(o,"%T, %d s\n",Now,cnts.jiffies/JIFFY_FREQ);
    t=Fs->next_task;
    while (t!=Fs && TaskValidate(t)) {
      DocPrint(o,"=== %s, parent %s, rip %X\n",t->task_name,t->parent_task->task_name,t->rip);
      if (!StrCmp(t->task_name,"Unnamed Task")) {
	bp=t->rbp;
	for (z=0;z<14 && bp && !(bp&7) && bp>0x1000 && bp<0x80000000;z++) {
	  DocPrint(o,"  %P\n",*(bp+8)(I64 *));
	  bp=*bp(I64 *);
	}
      }
      if ((d=t->put_doc) && t!=adam_task && !StrMatch("Seth",t->task_name)) {
	b=DocSave(d,&z);
	if (z>1500) StrCpy(b,b+z-1500);
	DocPrint(o,"%$$Q\n",b);
	Free(b);
      }
      t=t->next_task;
    }
    b=DocSave(o,&z);
    FileWrite("::/Home/SPY.TXT",b,z);
    Free(b);
    DocDel(o);
  }
}
U0 FzSyms()
{
  CHashTable *t=adam_task->hash_table;
  CHashExport *e;
  CDoc *o=DocNew;
  U8 *b;
  I64 i,z;
  while (t) {
    for (i=0;i<=t->mask;i++)
      for (e=t->body[i];e;e=e->next)
	if (e->type&HTT_EXPORT_SYS_SYM) DocPrint(o,"%X %s\n",e->val,e->str);
    t=t->next;
  }
  b=DocSave(o,&z);
  FileWrite("::/Home/SYMS.TXT",b,z);
  Free(b);
  DocDel(o);
}
I64 FzHeap(CHeapCtrl *hc)
{//Are the lists of free memory whole? 0, or what is wrong
  I64 i,n,res=0;
  CMemUnused *m;
  if (hc->hc_signature!=HEAP_CTRL_SIGNATURE_VAL) return 1;
  PUSHFD
  CLI
  while (LBts(&hc->locked_flags,HClf_LOCKED)) PAUSE
  for (i=0;i<MEM_HEAP_HASH_SIZE/8 && !res;i++)
    for (m=hc->heap_hash[i],n=0;m && !res;m=m->next,n++) {
      if (m(I64)&7 || !(0x100000<=m(I64)<0x80000000)) res=0x1000000+i;
      else if (m->size!=i*8) res=0x2000000+i;
      else if (n>1000000) res=0x3000000+i;	//In a circle: freed twice
      if (res) fz_bad=m;
    }
  for (m=hc->malloc_free_lst,n=0;m && !res;m=m->next,n++) {
    if (m(I64)&7 || !(0x100000<=m(I64)<0x80000000)) res=0x4000000;
    else if (n>1000000) res=0x5000000;
  }
  LBtr(&hc->locked_flags,HClf_LOCKED);
  POPFD
  return res;
}
U0 FzFind()
{//Only compiles the lines, and looks at the memory after each
  U8 *b,*st,*end,*t;
  I64 i,n=0,bad=0;
  U8 *regs=NULL;
  CCmpNote *notes=NULL;
  for (i=0;i<BATCHES && !bad;i++) {
    Fs->cmp_keep=TRUE;
    R3Make("::/System/Ring3/ShellLoop","~/FzP",&regs,&notes);
    st=MStrPrint("::/Home/L%d.TXT",i);
    b=FileRead(st);
    for (st=b,n=0;*st && !bad;st=end,n++) {
      for (end=st;*end && *end!='\n';end++);
      if (*end) *end++=0;
      Fs->cmp_type=RT_I0;
      R3MakeLine(st,"C:/Home","~/FzL");
      if ((bad=FzHeap(Fs->data_heap)) || (bad=FzHeap(Fs->code_heap)) || (bad=FzHeap(adam_task->data_heap))) {
	t=MStrPrint("batch %d line %d: %X at %X (%X %X)\n%s\n",i,n,bad,fz_bad,
	      *fz_bad(I64 *),fz_bad(I64 *)[1],st);
	FileWrite("::/Home/FIND.TXT",t,StrLen(t));
      }
      if (n%40==39) DocClear;
    }
    CmpNamesDel;
    Fs->cmp_keep=FALSE;
    if (!bad && (bad=FzHeap(Fs->data_heap))) FileWrite("::/Home/FIND.TXT","CmpNamesDel\n",12);
  }
  if (!bad) FileWrite("::/Home/FIND.TXT","nothing\n",8);
}
U8 *fz_full=NULL;
U0 FzFull(I64)
{//Out of memory, by small requests and by large ones: an exception, and everything goes on
  I64 k,n,caught=0,**first,**m;
  U8 *more[20],*st=StrNew("caught 0",adam_task);	//Before it's full: what this task frees stays in pieces of 300
  fz_rest=TRUE;
  for (k=0;k<200 && !fz_rests;k++) Sleep(50);
  for (k=0;k<2;k++) {
    first=NULL;
    n=300;	//A size with the bit that is single-step in the flags
    if (k) n=100000;
    try
      while (TRUE) {
	m=MAlloc(n);
	*m=first;
	first=m;
      }
    catch {
      Fs->catch_except=TRUE;
      if (Fs->except_ch=='OutMem') caught++;
    }
    n=0;
    try	//The last 1/256 is Adam's: it can go on. Twenty blocks of 27,000; without this it got one
      while (n<20) more[n++]=MAlloc(27000,adam_task);
    catch {
      Fs->catch_except=TRUE;
      caught=-9;
      n--;
    }
    while (n>0) Free(more[--n]);
    while (first) {
      m=*first;
      Free(first);
      first=m;
    }
  }
  fz_rest=FALSE;
  st[7]='0'+caught;
  fz_full=st;
}
U0 FzGo()
{
  I64 i,r,z,t0;
  U8 *st,*b;
  fz_task=Fs;
  Spawn(&FzSpy,NULL,"Spy");
  FzSyms;
  FIND
  for (i=0;i<BATCHES;i++) {
    st=MStrPrint("::/Home/L%d.TXT",i);
    b=FileRead(st);
    Free(st);
    DocClear;
    st=MStrPrint("::/Home/S%d.TXT",i);
    FileWrite(st,"x",1);
    Free(st);
    t0=cnts.jiffies;
    r=R3Shell(b);
    Free(b);
    b=DocSave(DocPut,&z);
    st=MStrPrint("::/Home/O%d.TXT",i);
    FileWrite(st,b,z);
    Free(st);
    Free(b);
    st=MStrPrint("::/Home/R%d.TXT",i);
    b=MStrPrint("result %d, %d ms, memory %d KB, Adam %d KB\n",r,(cnts.jiffies-t0)*1000/JIFFY_FREQ,
	  Fs->data_heap->used_u8s>>10,adam_task->data_heap->used_u8s>>10);
    FileWrite(st,b,StrLen(b));
    Free(st);
    Free(b);
  }
  DocClear;
  FzMods;
  {
    CTask *full=Spawn(&FzFull,NULL,"Full");	//Its memory goes back when it ends
    I64 n=0;
    while (TaskValidate(full) && n++<2000) Sleep(10);
    Sleep(500);
    if (fz_full) FileWrite("::/Home/FULL.TXT",fz_full,StrLen(fz_full));
  }
  DocClear;
  R3Shell("I64 good=5;\n\"still good %d\\n\",good*2;");
  b=DocSave(DocPut,&z);
  FileWrite("::/Home/END.TXT",b,z);
}
WinToTop(Fs);
FzGo;
;
'''


def constants():
    """Every operator and function in every place where the compiler itself works out a constant. It does so in
    ring 0. `1`2` once called an address from the program's side there, and random lines hit it only in round 43."""
    ops = ["`","+","-","*","/","%","<<",">>","&","|","^","==","!=","<",">","<=",">=","&&","||","^^"]
    calls = ["Abs","AbsI64","Sqr","SqrI64","Sqrt","Sin","Cos","Tan","ATan","Sign","SignI64","ToBool","ToI64","ToF64","MinI64","MaxI64","MinU64","ModU64","SqrU64","Pow","Exp","Ln","Floor","Bsf","Bsr","Bt","StrLen","MAlloc","SwapI64","RandU32","GetRFlags","offset","sizeof","defined"]
    values = [f"5{o}2" for o in ops] + [f"5.5{o}2.5" for o in ops] + [f"(1`2){o}3" for o in ops]
    values += ["-5", "~5", "!5", "2`3`2", "-2`2", "1?2:3"] + [f"{f}(5)" for f in calls] + [f"{f}(5,2)" for f in calls]
    out = []
    for i, e in enumerate(values):
        out += [f"I64 ga{i}[4]={{{e},3}};", f"F64 gf{i}={e};", f"I64 gs{i}[{e}];", f"switch (5) {{case {e}: 1; break;}}",
                f"I64 Fa{i}(I64 a={e}) {{return a;}}", f"class Cc{i} {{I64 a[{e}];}};", f"class Cm{i} {{I64 a xx {e};}};",
                f"#if {e}\n1;\n#endif", f"asm {{ DU64 {e}; }}", f"asm {{ DU8 {e} DUP(1); }}", f"asm {{ MOV RAX,{e} }}"]
    return [out[i:i + 250] for i in range(0, len(out), 250)]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--batches", type=int, default=10)
    ap.add_argument("--lines", type=int, default=250)
    ap.add_argument("--mods", type=int, default=2000)
    ap.add_argument("--file", help="run the lines of this file as the only batch")
    ap.add_argument("--gdb", action="store_true", help="let a debugger in on port 1239")
    ap.add_argument("--find", action="store_true", help="first compile only, and look for damaged memory")
    ap.add_argument("--after-errors", action="store_true", help="is the line after a failed one all right?")
    ap.add_argument("--constants", action="store_true", help="no random lines: every operator in every constant")
    ap.add_argument("--split", action="store_true", help="with --file: every line by itself")
    a = ap.parse_args()
    folder = ROOT / f"build/fuzz-{a.seed}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "d.raw"
    sv.tagged(Path(a.image).resolve(), raw)
    c = f"{raw}@@{sv.C*512}"
    get = lambda f: sv.run("mtype", "-i", c, f"::/Home/{f}.TXT", ok=False).decode("latin-1")  # noqa: E731
    put = lambda f, data: sv.run("mcopy", "-o", "-i", c, "-", "::/" + f, data=data)  # noqa: E731
    rng = random.Random(a.seed)
    batches = [made(rng, a.lines) for _ in range(a.batches)]
    if a.after_errors:  # A failed line once left its calls to the next one, which then crashed or was lost
        # Braces are closed: an open one goes on in the next line, as a person types a block
        broken = ["I64 b{i}[2]={{2`3,}};", "I64 b{i}[2]={{v1,}};", "Twice(2)+;", "{{Twice(3);Twice(v1);)}}", "2`3+;", "Twice(v1)+();"]
        batches = [["I64 v1=5;", "I64 Twice(I64 n) {return 2*n;}"]]
        for i in range(30):
            batches[0] += [broken[i % len(broken)].format(i=i), f'"mark {i} %d %d %1.0f\\n",Twice({i}),v1,2`3;']
    if a.constants:
        batches = constants()
    if a.file:
        batches = [Path(a.file).read_text("latin-1").split("\n")]
        if a.split:
            batches = [[line] for line in batches[0]]
    for i, lines in enumerate(batches):
        text = "\n".join(lines).encode("latin-1")
        put(f"Home/L{i}.TXT", text)
        (folder / f"L{i}.txt").write_bytes(text)
    put("Home/Part.HC", b"I64 PartFun()\n{\n  return 31;\n}\n")
    guest = GUEST.replace("BATCHES", str(len(batches))).replace("SEED", str(a.seed)).replace("MODS;", f"{a.mods};").replace("  FIND\n", "  FzFind;\n" if a.find else "")
    guest = guest.replace(",MODS)", f",{a.mods})")
    guest, start = guest.split("WinToTop(Fs);\nFzGo;")
    put("Home/G.HC", (guest + ";\n").encode())
    # what the compiler says about the test itself goes to a file
    put("Home/G0.HC", b'''U0 FzPre()
{
  I64 z;
  U8 *b;
  ExeFile("::/Home/G");
  b=DocSave(DocPut,&z);
  FileWrite("::/Home/PRE.TXT",b,z);
}
FzPre;
WinToTop(Fs);
FzGo;
;
''')
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    put("System/StartUp/Once.HC", once.replace(HOOK, b'User("#include \\"::/Home/G0\\";\\n");\n' + HOOK))
    shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "v.fd")
    vm = subprocess.Popen(
        ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "2048", "-nic", "none",
         "-display", "none", "-monitor", "stdio",
         *(["-gdb", "tcp:127.0.0.1:1239"] if a.gdb else []),
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/v.fd",
         "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0"],
        stdin=subprocess.PIPE, stdout=(folder / "monitor.txt").open("wb"))

    def say_vm(text):
        vm.stdin.write(text.encode() + b"\n")
        vm.stdin.flush()
    try:
        last, seen, keys, pressed = time.time() + 40, "", 0, 0
        while time.time() < last + 40 and not get("END"):  # nothing new for 40 s: it hangs
            for _ in range(4):
                say_vm("info status")
                time.sleep(.25)
            now = sv.run("mdir", "-b", "-i", c, "::/Home", ok=False).decode("latin-1")
            now = "".join(sorted(x for x in now.split() if re.search(r"/[SOR]\d+\.TXT|MODS|FIND|FULL", x)))
            if now != seen:
                seen, last, keys = now, max(last, time.time()), 0
            elif seen and keys < 2 and not get(f"R{len(batches)-1}") and time.time() > last + 12 + 10*keys:
                # A program that goes in circles in ring 3 is no crash, if a person can stop it
                say_vm("sendkey ctrl-alt-c")
                keys += 1
                pressed += 1
        say_vm(f"screendump {folder}/end.ppm")
        if not get("END"):  # where is it? See SYMS.TXT and monitor.txt
            say_vm("info registers -a")
            for cpu in "01":
                for what in ("info registers", "x /160gx $rsp"):
                    say_vm("cpu " + cpu)
                    say_vm(what)
            time.sleep(1)
        time.sleep(1)
    finally:
        vm.kill()
        vm.wait()
    failed = 0
    if a.find:
        print("damaged memory:", get("FIND") or "didn't end")
    (folder / "spy.txt").write_text(get("SPY"), "latin-1")
    if not get("S0"):
        print("The test itself didn't start:", get("PRE")[-1500:])
    for i, lines in enumerate(batches):
        out = get(f"O{i}")
        (folder / f"O{i}.txt").write_text(out, "latin-1")
        r = get(f"R{i}").strip()
        failed += not r
        if a.split:
            if not r and get(f"S{i}"):
                print(f"stuck at line {i}: {lines[0]}")
            continue
        print("ok  " if r else "FAIL", f"batch {i}, {len(lines)} lines: {r or 'did not end'};",
              f"{out.count('Stopped')} stopped, {out.count('ERROR')} errors")
    if pressed:
        print(f"     Ctrl-Alt-C pressed {pressed} times: a line went in circles")
    if a.after_errors:
        lost = [i for i in range(30) if f"mark {i} {2*i} 5 8" not in get("O0")]
        print("FAIL lines after errors:" if lost else "ok   lines after errors", *lost)
        failed += bool(lost)
    mods, end = get("MODS").strip(), get("END")
    print("ok  " if mods else "FAIL", "damaged modules:", mods or "did not end")
    full = get("FULL")
    print("ok  " if full == "caught 2" else "FAIL", "out of memory is an exception:", full or "did not end")
    failed += full != "caught 2"
    good = "still good 10" in end
    print("ok  " if good else "FAIL", "the command line works as before afterwards")
    failed += (not mods) + (not good)
    print(f"{failed} failed, picture in {folder}/end.ppm" if failed else "all passed")
    return failed


if __name__ == "__main__":
    sys.exit(bool(main()))
