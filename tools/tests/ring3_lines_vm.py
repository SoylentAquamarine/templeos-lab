#!/usr/bin/env python3
"""Lines for the command line in ring 3 that once stopped the computer, or got out: each alone, then a good one.

python3 -B tools/tests/ring3_lines_vm.py build/calicos-REV.raw [--only NAME,NAME] [--dump]

The compiler is in ring 0. Whatever a line is made of, the system goes on and nothing of it runs there. With an image
without ring 3 it can't say anything. Names besides the lines: names (of sources), rules (the firewall's), limits (of a
program's text), packed (damaged .Z files). --dump: the guest's memory in build/ring3-lines/mem.bin when it has stopped.
"""
import re
import shutil
import struct
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests.ssh_guest import Guest  # noqa: E402

RAN = b'FileWrite("::/Home/RING0.TXT","ran",3)'
PART = b"5;\n"
# name: the lines. A file's end inside a statement, and commands of a document in the line itself
CASES = {
    "dollar": b'U8 *w=DirCur;$"in %s\\n",w;',
    "dollar-num": b'I64 q=5;$"in %d\\n",q;',
    "no-enter": b"U8 *w=DirCur;",
    "cut": b"I64 q=$",
    "cut-sum": b"I64 q=1+$",
    "cut-call": b"U8 *w=DirCur$",
    "cut-array": b"I64 q[3]={1,2$",
    "cut-open": b"I64 q[]={1,2,$",
    "cut-text": b'U8 *q="abc$',
    "cut-static": b"U0 Fq() {static I64 q=ToI64(Sqrt(4))$",
    "part": b'I64 q=\n#include "Part"\n"%d\\n",q;',
    "part-call": b'I64 q=ToI64(Sqrt(4))+\\\n#include "Part"',
    "command": b'$MU,"x",LE=' + RAN + b'$ "no\\n";',
    "command-exe": b'$TX,"x"#exe {' + RAN + b';}$ "no\\n";',
    "array-text": b"I64 ar3[2] LIST ={1,2,3,4,5,6,7,8,9};",
    "bool-in-list": b'U8 *st=StrNew("kept"); I64 arrarr[4]={1, Bool 2,3,4};',
    "stars": b"U8 *st=StrNew(" + b"*" * 3000 + b'"kept");',
    "braces": b"F64 f=1.0/3;" + b"{" * 6000 + b" f*3;",
}

# Sources whose file has a document command in its name: no message of the compiler may run it. What each brings up
SOURCES = {
    "size": b"U0 F()\n{\n  asm {\n    INC [RAX]\n  }\n}\n",
    "size-top": b"asm {\nAA_BB::\n  INC [RAX]\n  ADD [RAX],1\n  RET\n}\n",
    "reg-try": b"U0 F()\n{\n  I64 reg RSI i=1;\n  try i++;\n  catch i=2;\n  \"%d\\n\",i;\n}\nF;\n",
    "reg-twice": b"U0 F()\n{\n  I64 reg RSI i=1,reg RSI j=2;\n  \"%d\\n\",i+j;\n}\nF;\n",
    "error": b"U0 F()\n{\n  I64 i=nothere;\n}\nF;\n",
    "unused": b"U0 F(I64 i)\n{\n  I64 k;\n}\nF(1);\n",
    "label": b"U0 F()\n{\n  goto nowhere;\n}\nF;\n",
}
# Bare in the text; inside the quotes of a link; begun only: the next dollar of anyone ends it; one dollar
NAMES = ("P$$FG,R0Mark()$$", "P$$ER$$FG,R0Mark()$$", "P$$FG,R0Mark(),", "P$$x")
HELP = b'#help_index "Zzz"\npublic U0 HcF()\n{//Says $$FG,R0Mark()$$ it\n}\n'

MORE = ("names", "rules", "limits", "packed")


def packed_file(codes, expanded, kind=3, size=None):
    """A .Z file of these codes (number, bits), or of these bytes"""
    body = codes if isinstance(codes, bytes) else b""
    if not body:
        n = at = 0
        for code, bits in codes:
            n |= code << at
            at += bits
        body = n.to_bytes((at + 7) // 8, "little")
    return struct.pack("<qqB", 17 + len(body) if size is None else size, expanded, kind) + body


# A file and what reading it has to give: its letters, or a refusal
PACKED = {
    "good": (packed_file([(65, 9), (256, 9), (66, 9)], 4), "AAAB"),
    "good, as it is": (packed_file(b"AAAB", 4, 1), "AAAB"),
    "empty": (packed_file(b"", 0, 1, 17), ""),
    "longer than its bytes": (packed_file(b"A" * 20, 100000, 1), None),
    "codes end too early": (packed_file([(65, 9), (66, 9)], 5000), None),
    "less than nothing": (packed_file([(65, 9), (66, 9)], -1), None),
    "more than the file holds": (packed_file([(65, 9), (66, 9)], 5000, size=1 << 20), None),
    "shorter than its header": (packed_file([(65, 9), (66, 9)], 2, size=5), None),
    "a header and no more": (packed_file(b"", 2, 1, 17)[:12], None),
    "900 MB": (packed_file([(65, 9), (66, 9)], 900000000), None),
    "begins with no letter": (packed_file([(300, 9), (66, 9)], 2), None),
    "a phrase in itself": (packed_file([(65, 9), (257, 9), (66, 9), (257, 9), (66, 9)], 50), None),
}
PK = rb"""
U0 Pk(U8 *name)
{
  I64 n=0;
  U8 *b=NULL;
  try {
    b=FileRead(name,&n);
    if (!b) rb=StrNew("none");
    else rb=MStrPrint("read %d %Q",n,b);
  } catch {
    Fs->catch_except=TRUE;
    rb=MStrPrint("refused %c",Fs->except_ch);
  }
  Free(b);
}
U0 PkRound()
{//What was packed comes back as it was: at every length where a code gets one bit longer
  I64 i,k,n,bad=0;
  U8 *a=MAlloc(71000),*b;	//The last length is 70462. With 70001 bytes the end was somebody else's memory
  CArcCompress *arc;
  for (k=0;k<4;k++) {
    for (i=0;i<71000;i++)
      switch (k) {
	case 0: a[i]=RandU16&1; break;
	case 1: a[i]='a'+RandU16%20; break;
	case 2: a[i]=RandU16; break;
	case 3: a[i]=200+(i>>9&1); break;
      }
    for (n=0;n<70000;n++) {
      if (n>1600) n+=997;
      arc=CompressBuf(a,n);
      try {
	b=ExpandBuf(arc);
	if (MemCmp(a,b,n) || b[n]) bad++;
	Free(b);
      } catch {
	Fs->catch_except=TRUE;
	bad++;
      }
      Free(arc);
    }
  }
  Free(a);
  rb=MStrPrint("bad %d",bad);
}
U0 PkFuzz(I64 seed,I64 times)
{//Any bytes, and packed files with some changed: unpacked to the end or refused
  I64 i,j,n,whole=0,no=0;
  U8 *a=MAlloc(30000),*b;
  CArcCompress *arc;
  Seed(seed);
  for (i=0;i<30000;i++) a[i]=RandU16%5+65+(RandU16&1)<<7;
  for (i=0;i<times;i++) {
    n=RandU32%(1<<(RandU16%15))+1;
    if (i&1) {
      arc=CompressBuf(a,n);
      if (arc->compressed_size>sizeof(CArcCompress))
	for (j=RandU16&7;j>=0;j--) (&arc->body)(U8 *)[RandU32%(arc->compressed_size-sizeof(CArcCompress))]=RandU16;
    } else {
      arc=MAlloc(n+sizeof(CArcCompress));
      for (j=0;j<n;j++) (&arc->body)(U8 *)[j]=RandU16;
      arc->compressed_size=n+sizeof(CArcCompress);
      arc->compression_type=CT_7_BIT+(RandU16&1);
      arc->expanded_size=RandU32%(n*6+1);
    }
    try {
      b=ExpandBuf(arc);
      Free(b);
      whole++;
    } catch {
      Fs->catch_except=TRUE;
      no++;
    }
    Free(arc);
  }
  Free(a);
  rb=MStrPrint("%d whole, %d refused",whole,no);
}
U0 PkPicture(I64 rows)
{//A picture that says it has more rows than there are in it
  CDC *dc=DCNew(16,16),*d;
  U8 *b;
  I64 n;
  DCFill(dc,RED);
  GRWrite("::/Home/PkPic",dc);
  DCDel(dc);
  b=FileRead("::/Home/PkPic.GR.Z",&n);
  d=b-offset(CDC.start);
  d->height=rows;
  FileWrite("::/Home/PkPic.GR.Z",b,n);
  Free(b);
  try {
    dc=GRRead("::/Home/PkPic");
    rb=MStrPrint("read %d %d",dc->height,MSize(dc->body)>=dc->width_internal*dc->height);
    DCDel(dc);
  } catch {
    Fs->catch_except=TRUE;
    rb=MStrPrint("refused %c",Fs->except_ch);
  }
}
I64 PkHeap() {return Fs->data_heap->used_u8s;}
"""
# R3TermOpen from the computer itself, but its memory has a + in front
OPEN = r"""
U8 *TAlloc(I64 n) {U8 *b=CAlloc(n+1);*b='+';return b+1;}
U0 TFre(U8 *b) {Free(b-1);}
U8 *ts=FileRead("::/System/Ring3/Term.HC"),*ta=StrFind("Bool R3TermOpen",ts),*tb=StrFind("
}
",ta),*tc;
tb[3]=0;
while (tc=StrFind("MAlloc(",ta)) MemCpy(tc,"TAlloc",6);
while (tc=StrFind("Free(",ta)) MemCpy(tc,"TFre",4);
MemCpy(StrFind("R3TermOpen",ta),"T3TermOpen",10);
ExePutS(ta);
"""


def main():
    args = [a for a in sys.argv[1:] if a[0] != "-"]
    only = args[1].split(",") if "--only" in sys.argv else [*CASES, *MORE]
    more = [n for n in MORE if n in only]
    only = [n for n in only if n not in MORE]
    folder = ROOT / "build/ring3-lines"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    bad = 0

    def say(ok, text):
        nonlocal bad
        bad += not ok
        print("ok  " if ok else "FAIL", text, flush=True)

    def start():
        return Guest(Path(args[0]).resolve(), folder, extra=[("Home/Part.HC", PART)] + [
            (f"Home/L{i}.TXT", CASES[n]) for i, n in enumerate(only)] + [
            (f"Home/N{i}.TXT", s) for i, s in enumerate(SOURCES.values())] + [("Home/Hc.HC", HELP)] + [
            (f"Home/B{i}.BIN.Z", b) for i, (b, _) in enumerate(PACKED.values())] + [("Home/Pk.HC", PK)])

    def marked():
        return g.ask('rb=MStrPrint("%d",FileFind("::/Home/RING0.TXT"));if (*rb!=\'0\') Del("::/Home/RING0.TXT");') != "0"

    def names():
        g.do('I64 R0Mark() {FileWrite("::/Home/RING0.TXT","ran",3);return 4;}')
        g.do('"$$FG,R0Mark()$$here\\n";')
        say(marked(), "a print in ring 0 does run it, so this can be seen")
        for i, (n, src) in enumerate(SOURCES.items()):
            for j, name in enumerate(NAMES):
                f = f'"::/Home/{name}{i}.HC"'
                out = g.do(f'FileWrite({f},FileRead("::/Home/N{i}.TXT"),{len(src)});"E=%d\\n",R3Make({f},"::/Home/NOut");')
                (folder / f"name-{n}-{j}.txt").write_text(out)
                said = "WARNING" in out or "ERROR" in out
                g.do('"$$FG,8$$ a plain print $$FG$$\\n";')
                say(said and not marked(), f"a command in the file's name, {n} {j}: shown, not run")
        g.do('PrintWarn("%s\\n","$$FG,R0Mark()$$");PrintErr("%s\\n","$$FG,R0Mark()$$");')
        say(not marked(), "nor in any warning or error")
        g.do('PrintWarn("%s\\n","$$FG,R0Mark(),");"rest $$FG$$\\n";PrintErr("%s\\n","$$FG,R0Mark(),");"rest $$FG$$\\n";')
        say(not marked(), "nor in one that is begun there and ended by another print")
        g.do('"$$FG,";PrintWarn("R0Mark()$$ %s\\n","R0Mark()$$");"$$FG$$\\n";')
        say(not marked(), "nor in one that is begun before and goes on there")
        g.do('#include "::/Home/Hc"\nWho("+p",,"Zzz");')
        say(not marked(), "nor in a comment that the help shows")
        g.do('class CZz {U8 *a,b[64];};CZz zz;zz.a="$$FG,R0Mark()$$ 5";MemSet(zz.b,\'x\',60);zz.b[60]=0;')
        out = g.do('ClassRep(&zz,"CZz");')
        (folder / "classrep.txt").write_text(out)
        say(not marked() and "$$FG,R0Mark()$$ 5" in out, "nor in a text that ClassRep shows: it is shown as it is")
        say("x" * 40 in out and "x" * 41 not in out, "ClassRep shows 40 letters")
        g.do('"$$FG,R0Mark()$$here\\n";')
        say(marked(), "afterwards the system's own prints are as before")

    def rules():
        """A rule's reason, which the list of the rules shows"""
        g.do('I64 R0Mark() {FileWrite("::/Home/RING0.TXT","ran",3);return 4;}')
        g.do('U8 *rs=FileRead("::/etc/Firewall.TXT"),*rt=MStrPrint("%s\n%s\n%s\n",rs,'
             '"allow tcp 10.77.0.1 9 x$$FG,R0Mark()$$y","allow tcp 10.77.0.2 9 x$$FG,R0Mark(),");'
             'FileWrite("::/etc/Firewall.TXT",rt,StrLen(rt));"%d\n",FwLoad;')
        out = g.do('FwRep;"rest$$FG$$\n";')
        (folder / "rules.txt").write_text(out)
        say(not marked(), "a command in a rule's reason isn't carried out")
        say("x$$FG,R0Mark()$$y" in out and "x$$FG,R0Mark()," in out, "it is shown as it is")

    def limits():
        """What a program's text and lines may say"""
        g.do(OPEN)
        said = g.ask('rb=MStrPrint("%d%d%d%d%d%d",R3TermOpen("+"),R3TermOpen("-"),R3TermOpen("1+"),R3TermOpen("i++"),R3TermOpen("++"),R3TermOpen("i;"));')
        say(said == "111000", f"which lines go on in the next one: {said}")
        said = g.do('"T%d%d%d%d%d%d\n",T3TermOpen("+"),T3TermOpen("-"),T3TermOpen("1+"),T3TermOpen("i++"),T3TermOpen("++"),T3TermOpen("i;");')
        say("T111000" in said, "also when there is a + in front of them in memory")
        for cmd, want in (("FG,4", 1), ("FG,15", 1), ("BG,RED", 1), ("ID,2", 1), ("ID,-2", 1), ("UL,1", 1), ("WW,0", 1), ("RED", 1), ("FG", 1),
                          ("FG,16", 0), ("FG,-1", 0), ("FG,4294967300", 0), ("ID,99999999999", 0), ("ID,-32768", 0), ("UL,18446744073709551617", 0)):
            said = g.ask(f'rb=MStrPrint("%d",R3Cmd("{cmd}",{len(cmd)})!=0);')
            say(said == str(want), f"{cmd}: {'allowed' if want else 'text, no command'}")
        for n in ("99999999999", "-99999999999", "30000", "-30000", "99", "-99"):
            out = g.do(r'''R3Shell("I64 q;for (q=0;q<400;q++) \"$$$$ID,%s$$$$word\\tword %%d\\n\",q;\n");R3Shell("\"still %%d\\n\",6*7;\n");''' % n, 60)
            say("still 42" in out, f"400 indents of {n}: the system goes on")

    def packed():
        """Packed files that someone made up or that are damaged"""
        nonlocal g
        g.ask('#include "::/Home/Pk"\nrb=StrNew("ok");')
        said = g.ask("PkRound;", 300)
        say(said == "bad 0", f"packed and unpacked again: {said}")
        said = g.ask("PkPicture(16);")
        say(said == "read 16 1", f"a picture: {said}")
        said = g.ask("PkPicture(4000);")
        say(said.startswith("refused"), f"a picture with more rows than it has: {said}")
        said = g.ask("PkPicture(-16);")
        say(said.startswith("refused"), f"a picture with rows below zero: {said}")
        for i, (n, (_, want)) in enumerate(PACKED.items()):
            try:
                said = g.ask(f'Pk("::/Home/B{i}.BIN.Z");', 20)
                ok = said.startswith("refused") if want is None else said == f'read {len(want)} {want}'
                say(ok, f"packed, {n}: {said[:60]!r}")
                if want is None and ok:
                    g.ask(f'Pk("::/Home/B{i}.BIN.Z");')
                    said = g.ask(f'I64 ph{i}=PkHeap,pi{i};for (pi{i}=0;pi{i}<50;pi{i}++) {{Pk("::/Home/B{i}.BIN.Z");Free(rb);}}rb=MStrPrint("%d",PkHeap-ph{i});')
                    say(int(said) < 4096, f"   and keeps no memory: {said} bytes after 50 times")
            except (TimeoutError, RuntimeError, OSError, ValueError) as e:
                say(False, f"packed, {n}: the computer stopped ({type(e).__name__})")
                g.stop()
                g = start()
                g.ask('#include "::/Home/Pk"\nrb=StrNew("ok");')
        said = g.ask("PkFuzz(1,20000);", 300)
        say(re.fullmatch(r"[1-9]\d* whole, [1-9]\d* refused", said), f"20000 with any bytes in them: {said}")
        said = g.ask("PkRound;", 300)
        say(said == "bad 0", f"and good ones are unpacked as before: {said}")

    g = start()
    try:
        for i, n in enumerate(only):
            try:
                out = g.do(f'Cd("::/Home");U8 *ls{i}=FileRead("::/Home/L{i}.TXT");R3Shell(ls{i});'
                           f'R3Shell("\\"still %d\\\\n\\",6*7;\\n");', 40)
                (folder / f"{n}.txt").write_text(out)
                ran = g.ask('rb=MStrPrint("%d",FileFind("::/Home/RING0.TXT"));if (*rb!=\'0\') Del("::/Home/RING0.TXT");')
                say(ran == "0", f"{n}: nothing of it ran in the compiler")
                if n in ("dollar", "no-enter"):
                    say("ERROR" not in out, f"{n}: it is compiled")
                say("still 42" in out, f"{n}: the system goes on, and a good line runs")
            except (TimeoutError, RuntimeError, OSError) as e:
                say(False, f"{n}: the computer stopped ({type(e).__name__})")
                g.shot(f"{n}-stopped")
                if "--dump" in sys.argv:
                    g.monitor(f"pmemsave 0 0x40000000 {folder}/mem.bin")
                    time.sleep(5)
                    return 1
                g.stop()
                g = start()
        for n in more:
            {"names": names, "rules": rules, "limits": limits, "packed": packed}[n]()
    finally:
        g.stop()
    print(f"{bad} failed, see {folder}" if bad else "all passed")
    return bool(bad)


if __name__ == "__main__":
    sys.exit(main())
