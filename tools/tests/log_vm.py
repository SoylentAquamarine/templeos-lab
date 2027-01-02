#!/usr/bin/env python3
"""The logs (docs/LOGGING.md), in QEMU: python3 -B tools/tests/log_vm.py IMAGE [typed] ...

typed: a made-up word is typed at a terminal, and at the start-up's end nothing of it is in any file of
the log or in the log's memory. early: the same while the system still starts. memory:
four processors and an interrupt write 100,000 numbered lines
while they are read: each is there or counted, none is mixed. Long texts, bad addresses, faults that
repeat, a part that never stops, and all that with memory full. show: dmesg, LogShow and the Console
window give the right lines. files: what is written when, a full disk, a disk that can't be written, a
part that never stops, the sizes, a clean stop and a crash. cut: the power goes after each write in turn.
slots: systems A and B have one folder System/Logs, and the updater leaves it alone.
crash, crash_uefi: five kinds of crash, a reset after each, then a power cut. programs: a program in ring 3
that cheats and floods. moved: the messages of the compiler, exceptions, SSH and the firewall are in the right
file only, and LogReport has no addresses. faults: what a review found (1 January 2027). late: the disk can't be written yet when the log begins.
Without names: all tests, one after another, about 2 minutes each.
"""
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import power_cut as pc, slot_vm as sv  # noqa: E402

HOOK = b"    //USB hot-plug"
WORD = "zebraquagga"


class VM:
    """A copy of the image, with files put in, started without a network."""

    def __init__(self, image, name, code="", smp=2, mem=2048, extra=(), both=False):
        self.folder = ROOT / "build" / f"log-{name}"
        shutil.rmtree(self.folder, ignore_errors=True)
        self.folder.mkdir(parents=True)
        self.raw = self.folder / "d.raw"
        if both:    # Systems A and B on one disk. B is on trial: it starts once, and A after that
            sv.prepare(image, self.raw, False)
        else:
            sv.tagged(image, self.raw)
        self.c = f"{self.raw}@@{sv.C*512}"
        self.smp, self.mem, self.extra, self.vm = smp, mem, extra, None
        self.drives = ["-drive", f"id=d,if=none,format=raw,cache=unsafe,file={self.raw}",
                       "-device", "ide-hd,drive=d,bus=ide.0"]
        if code:
            self.write("Home/G.HC", code.encode("latin-1"))
            for system in ("System", "SystemB")[:1 + both]:
                once = self.read(f"{system}/StartUp/Once.HC")
                assert once.count(HOOK) == 1
                self.write(f"{system}/StartUp/Once.HC", once.replace(
                    HOOK, b'User("#include \\"::/Home/G\\";\\nI64 gz;U8 *gs=DocSave(DocPut,&gz);'
                    b'FileWrite(\\"::/Home/WIN.TXT\\",gs,gz);\\n");\n' + HOOK))

    def read(self, name):
        return sv.run("mtype", "-i", self.c, "::/" + name, ok=False)

    def text(self, name):
        return self.read(name).decode("latin-1")

    def write(self, name, data):
        sv.run("mcopy", "-o", "-i", self.c, "-", "::/" + name, data=data)

    def names(self, folder):
        out = sv.run("mdir", "-b", "-i", self.c, "::/" + folder, ok=False).decode("latin-1")
        return [n.strip().rsplit("/", 1)[1] for n in out.splitlines() if n.strip() and not n.strip().endswith("/")]

    def start(self):
        self.vm = subprocess.Popen(
            ["qemu-system-x86_64", "-name", "log-" + self.folder.name, "-machine", "q35", "-accel", "kvm",
             "-smp", str(self.smp), "-m", str(self.mem), "-nic", "none", "-display", "none", "-monitor", "stdio",
             "-serial", f"file:{self.folder}/serial",
             *self.drives, *self.extra], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)

    def say(self, text):
        self.vm.stdin.write(text.encode() + b"\n")
        self.vm.stdin.flush()

    def wait(self, seconds, until=None):
        """At most SECONDS. QEMU on this PC misses finished disk reads unless it is spoken to."""
        end, n = time.time() + seconds, 0
        while time.time() < end and self.vm.poll() is None:
            self.say("info status")
            time.sleep(.25)
            n += 1
            if until and n % 8 == 0 and until():
                return True
        return False

    def keys(self, text):
        names = {" ": "spc", ";": "semicolon", '"': "shift-apostrophe", "\n": "ret", ".": "dot", "(": "shift-9",
                 ")": "shift-0"}
        for ch in text:
            self.say("sendkey " + names.get(ch, ch))
            time.sleep(.12)

    def stop(self, picture="end"):
        if self.vm and self.vm.poll() is None:
            self.say(f"screendump {self.folder}/{picture}.ppm")
            time.sleep(1)
            self.vm.kill()
        if self.vm:
            self.vm.wait()
        self.vm = None


def typed(image):
    code = r"""
U0 LtGo(I64)
{
  U8 *s;
  while (!FileFind("::/Home/STOP.TXT") && tS<100.0) Sleep(1000);
  s=MStrPrint("memory:\n%s",SysLogTxt);
  FileWrite("::/Home/MEM.TXT",s,StrLen(s));
}
FileWrite("::/Home/UP.TXT","x",1);
Spawn(&LtGo,NULL,"LogTest");
while (TRUE) Sleep(1000);
"""
    vm, bad = VM(image, "typed", code), []
    vm.start()
    try:
        if not vm.wait(90, lambda: vm.text("Home/UP.TXT")):
            return ["the system didn't start"]
        vm.wait(12)
        vm.say("sendkey ctrl-alt-t")
        vm.wait(4)
        vm.keys(f'"{WORD}";\n')
        vm.wait(2)
        vm.keys(f"{WORD}")  # Not even finished
        vm.wait(2)
        vm.say(f"screendump {vm.folder}/typed.ppm")
        vm.wait(35)
        vm.wait(60, lambda: vm.text("Home/MEM.TXT"))
    finally:
        vm.stop()
    if not vm.text("Home/MEM.TXT"):
        bad.append("the log's memory wasn't written out")
    files = vm.names("Logs")
    print("  files:", ", ".join(files))
    if "BootLog.TXT" not in files:
        bad.append("no BootLog.TXT")
    for name in ["Logs/" + n for n in files] + ["Home/MEM.TXT"]:
        if WORD in vm.text(name):
            bad.append(f"what was typed is in {name}")
    if "Start-up output:" not in vm.text("Logs/BootLog.TXT"):
        bad.append("BootLog.TXT has no start-up text")
    return bad


MEMORY = r"""
#define LT_VEC	0x55
#define LT_EACH	20000
I64 lt_done=0,lt_int=0,lt_part[5]={LP_SOUND,LP_SCREEN,LP_IDE,LP_NAMES,LP_CLOCK};
U8 *lt_out=CAlloc(0x20000);
Bool lt_stop=FALSE;
I64 lt_seen[5],lt_other=0,lt_mixed=0,lt_last[5],lt_num=0,lt_back=0,lt_read=0,lt_lost=0;
U0 LtSay(Bool ok,U8 *fmt,...)
{
  U8 *s=StrPrintJoin(NULL,fmt,argc,argv);
  if (ok) CatPrint(lt_out,"ok   %s\n",s);
  else CatPrint(lt_out,"FAIL %s\n",s);
  Free(s);
}
interrupt U0 LtInt()
{
  if (lt_int<LT_EACH) {
    LogPut(LP_CLOCK,LL_DEBUG,"%d:%d:%d the quick brown fox jumps over the lazy dog :%d\n",4,lt_int,lt_int*7919,lt_int);
    lt_int++;
  }
  *(dev.uncached_alias+LAPIC_EOI)(U32 *)=0;
}
U0 LtWrite(I64 n)
{
  I64 i;
  for (i=0;i<LT_EACH;i++) {
    LogPut(lt_part[n],LL_DEBUG,"%d:%d:%d the quick brown fox jumps over the lazy dog :%d\n",n,i,i*7919,i);
    if (n==1 && lt_int<LT_EACH) MPInt(LT_VEC,0);	//While processor 0 is somewhere in its own line
    if (!(i&63)) Yield;
  }
  while (n==1 && lt_int<LT_EACH) MPInt(LT_VEC,0);
  lock lt_done++;
}
U0 LtRead(CLogPos *pos,CLogLine *l)
{
  I64 n,i,k,j;
  U8 *s;
  while (LogNext(pos,l)) {
    lt_read++;
    if (l->num<=lt_num) lt_back++;
    lt_num=l->num;
    s=l->text;
    for (n=0;n<5 && l->part!=lt_part[n];n++);
    if (n==5 || !StrNCmp(s,"line ",5)) lt_other++;
    else if (StrFind("left out",s)) lt_other++;
    else {
      i=k=j=-1;
      if (*s-'0'!=n) lt_mixed++;
      i=Str2I64(s+2,10,&s);
      k=Str2I64(s+1,10,&s);
      s=StrFind(" the quick brown fox jumps over the lazy dog :",s);
      if (s) j=Str2I64(s+StrLen(" the quick brown fox jumps over the lazy dog :"),10,&s);
      if (k!=i*7919 || j!=i || !s || *s || i<=lt_last[n] || l->len!=StrLen(l->text)) lt_mixed++;
      lt_last[n]=i;
      lt_seen[n]++;
    }
  }
}
U0 LtSame(U8 *fmt,...)
{
  U8 *a=StrPrintJoin(NULL,fmt,argc,argv),b[200];
  I64 n=LogFmt(b,200,fmt,argc,argv);
  if (StrCmp(a,b) || n!=StrLen(b)) LtSay(FALSE,"format %s: '%s' and '%s'",fmt,a,b);
  Free(a);
}
U0 LtCut(U8 *fmt,...)
{
  U8 b[64];
  I64 i,n,bad=0;
  MemSet(b,0xAA,64);
  n=LogFmt(b,20,fmt,argc,argv);
  for (i=20;i<64;i++) if (b[i]!=0xAA) bad++;
  if (n>19 || b[n]) bad++;
  LtSay(!bad,"cut at 19 letters, nothing written behind: %d, '%s'",n,b);
}
U8 *LtFind(U8 *what,I64 *_len=NULL)
{//The last line in the log with this text, or NULL
  CLogPos *pos=CAlloc(sizeof(CLogPos));
  CLogLine *l=CAlloc(sizeof(CLogLine));
  U8 *res=NULL;
  while (LogNext(pos,l))
    if (StrFind(what,l->text)) {
      Free(res);
      res=StrNew(l->text);
      if (_len) *_len=l->len;
    }
  Free(pos);
  Free(l);
  return res;
}
U0 LtGo(I64)
{
  CLogPos *pos=CAlloc(sizeof(CLogPos));
  CLogLine *l=CAlloc(sizeof(CLogLine));
  I64 i,n,calls,left,fold,busy,own,num,first=0;
  U8 *s,*big=CAlloc(10001),**hold=CAlloc(8*4096);
  F64 t;
  MemSet(big,'x',10000);
  while (LogNext(pos,l)) if (!first) first=l->num;
  LtSay(first==1 && !pos->lost,"the log begins with line %d, %d up to now, %d lost",first,pos->num,pos->lost);
  for (i=0;i<5;i++) {//A global of a program isn't 0 by itself
    lt_last[i]=-1;
    lt_seen[i]=0;
  }
  lt_num=pos->num;
  IntEntrySet(LT_VEC,&LtInt);
  calls=log_calls;left=log_left;fold=log_folded;busy=log_busy;own=log_own;num=log_num;
  LtSay(mp_cnt==4,"%d processors",mp_cnt);
  for (i=1;i<mp_cnt && i<4;i++) Spawn(&LtWrite,i,"LtW",i);
  Spawn(&LtWrite,0,"LtW 0",0);
  while (lt_done<4) {
    LtRead(pos,l);
    Yield;
  }
  Sleep(100);
  LtRead(pos,l);
  calls=log_calls-calls;left=log_left-left;fold=log_folded-fold;busy=log_busy-busy;own=log_own-own;num=log_num-num;
  n=0;
  for (i=0;i<5;i++) n+=lt_seen[i];
  LtSay(lt_int==LT_EACH,"%d lines from inside an interrupt",lt_int);
  LtSay(calls+busy>=5*LT_EACH && calls+busy<5*LT_EACH+50,"%d asked for: %d in the log, %d left out, %d counted, %d gave up",
	calls+busy,num-own,left,fold,busy);
  LtSay(num-own+left+fold==calls,"each line is there or counted");
  LtSay(lt_read+pos->lost==num,"read %d, replaced before they were read %d, together %d",lt_read,pos->lost,num);
  LtSay(n+left+busy+fold+pos->lost>=5*LT_EACH && n<=5*LT_EACH,"seen %d of the test's lines",n);
  LtSay(!lt_mixed && !lt_back,"mixed %d, out of order %d",lt_mixed,lt_back);
  LtSame("%d %5d %05d %-6d| %d %06d",5,-42,42,-7,-123456789012,-12);
  LtSame("%X %08X %x %5X %b %u",0xBEEF,0x12,0xBEEF,10,5,77);
  LtSame("%s|%8s|%-8s|%3ts|%c%c %C",  "abc","abc","abc","abcdef",'x','yz','q');
  LtSame("%8.3f %.2f %5.1f %8.3f %.1f",3.14159,2.5,-7.25,0.0005,99.96);
  LtSame("%z 100%% %h5c %s",2,"zero\0one\0two\0",'-',"end");
  LtSame("%08.3f",12.5);
  LtSame("%p",&LogPut);
  LtCut("%s",big);
  LtCut("%5000d",5);
  LtCut("%h5000c",'z');
  LtCut("%d%d%d%d%d%d",123456,123456,123456,123456,123456,123456);
  LtCut(big);
  LogPut(LP_SOUND,LL_NOTE,"long %s",big);
  s=LtFind("long x",&n);
  LtSay(s && n==LOG_TEXT && StrLen(s)==LOG_TEXT,"a text of 10000 letters is cut at %d",n);
  LogPut(LP_SOUND,LL_NOTE,"missing %d %s",7);
  s=LtFind("missing");
  LtSay(s && !StrCmp(s,"missing 7 ?"),"a missing value: %s",s);
  LogPut(LP_SOUND,LL_NOTE,"wild %s %s %s %z",NULL,8,0x123456789ABCDEF0,1,0xFFFF800000000000);
  s=LtFind("wild");
  LtSay(s!=NULL,"bad addresses: %s",s);
  LogPut(LP_SOUND,LL_NOTE,"one\n2026-01-01 fake\rtwo\x1B[1m\n");
  s=LtFind("fake");
  LtSay(s && !StrCmp(s,"one?2026-01-01 fake?two?[1m"),"no second line: %s",s);
  LogPut(99999,77,"part %d",-1);
  LtSay(LtFind("part -1")!=NULL,"an unknown part and level");
  for (i=0;i<1000;i++) LogPut(LP_IDE,LL_ERROR,"the same fault again");
  LogPut(LP_IDE,LL_ERROR,"another");
  s=LtFind("repeated");
  LtSay(s && StrFind("repeated 999 times",s),"the same fault 1000 times: %s",s);
  for (i=0;i<5000;i++) LogPut(LP_FILES,LL_ERROR,"flood %d",i);
  Sleep(1500);
  LogTick;
  s=LtFind("left out");
  LtSay(s!=NULL,"a part that never stops: %s",s);
  t=tS;
  for (i=0;i<2000;i++) LogPut(LP_MOUSE,LL_DEBUG,"timing %d",i);
  LtSay(TRUE,"one line takes %5.2f microseconds, on average",(tS-t)*1000000/2000);
  log_level=LL_NOTE;
  t=tS;
  for (i=0;i<100000;i++) LogPut(LP_MOUSE,LL_DEBUG,"skipped %d",i);
  LtSay(LtFind("skipped")==NULL,"a debug line that nobody wants is skipped, %5.3f microseconds",(tS-t)*10);
  log_level=LL_DEBUG;
  for (n=0;n<4096;n++) {
    try hold[n]=MAlloc(4096*1024);
    catch {
      Fs->catch_except=TRUE;
      hold[n]=NULL;
    }
    if (!hold[n]) break;
  }
  i=n;
  for (;n<4096;n++) {
    try hold[n]=MAlloc(16000);
    catch {
      Fs->catch_except=TRUE;
      hold[n]=NULL;
    }
    if (!hold[n]) break;
  }
  num=log_num;
  for (first=0;first<100;first++) LogPut(LP_KEYBOARD,LL_WARNING,"memory is full %d",first);
  num=log_num-num;
  while (n-->0) Free(hold[n]);
  LtSay(num>=100 && LtFind("memory is full 99"),"memory full after %d large pieces: %d lines are in the log",i,num);
  s=SysLogTxt;
  FileWrite("::/Home/MEM.TXT",s,StrLen(s));
  CatPrint(lt_out,"end\n");
  FileWrite("::/Home/OUT.TXT",lt_out,StrLen(lt_out));
}
Sleep(8000);
log_level=LL_DEBUG;	//The test's lines are debug, and a new system is quiet
Spawn(&LtGo,NULL,"LogTest",0);
while (TRUE) Sleep(1000);
"""


def early(image):
    """A program that asks for something while the system starts: neither the question's answer nor its echo
    may be in the start-up log or in the log."""
    ask = r"""
U0 EaAsk()
{
  U8 *s;
  "BEFORE THE QUESTION\n";
  FileWrite("C:/Home/ASK.TXT","x",1);
  s=GetStr("say: ");
  "the answer was %s\n",s;
  FileWrite("C:/Home/GOT.TXT",s,StrLen(s));
}
EaAsk;
"""
    code = r"""
U0 LtGo(I64)
{
  U8 *s;
  Sleep(25000);
  s=MStrPrint("memory:\n%s",SysLogTxt);
  FileWrite("::/Home/MEM.TXT",s,StrLen(s));
}
Spawn(&LtGo,NULL,"LogTest");
while (TRUE) Sleep(1000);
"""
    vm, bad = VM(image, "early", code), []
    # In the shell that starts the system: only it has the focus then. A RunOnce.HC runs in a hidden window
    vm.write("Home/Ask.HC", ask.encode())
    once, at = vm.read("System/StartUp/Once.HC"), b'DirMk("::/Logs");\n'
    assert once.count(at) == 1
    vm.write("System/StartUp/Once.HC", once.replace(at, at + b'ExeFile("::/Home/Ask.HC");\n'))
    vm.start()
    try:
        if not vm.wait(90, lambda: vm.text("Home/ASK.TXT")):
            return ["the question didn't come"]
        vm.wait(2)
        vm.keys(WORD + "\n")
        vm.wait(2)
        vm.say(f"screendump {vm.folder}/typed.ppm")
        vm.wait(90, lambda: vm.text("Home/MEM.TXT"))
        vm.wait(12)
    finally:
        vm.stop()
    got, boot, mem = vm.text("Home/GOT.TXT"), vm.text("Logs/BootLog.TXT"), vm.text("Home/MEM.TXT")
    print(f"  typed: {got!r}")
    if WORD[2:] not in got:
        bad.append("the word wasn't typed, so this shows nothing")
    if "BEFORE THE QUESTION" not in boot or "BEFORE THE QUESTION" not in mem:
        bad.append("what was printed before the question is missing")
    for name in ["Logs/" + n for n in vm.names("Logs")] + ["Home/MEM.TXT"]:
        if WORD[2:] in vm.text(name):
            bad.append(f"what was typed is in {name}")
    return bad


SHOW = r"""
U8 *sh_out=CAlloc(0x40000);
U0 ShSay(Bool ok,U8 *fmt,...)
{
  U8 *s=StrPrintJoin(NULL,fmt,argc,argv);
  if (ok) CatPrint(sh_out,"ok   %s\n",s);
  else CatPrint(sh_out,"FAIL %s\n",s);
  Free(s);
}
I64 ShCount(U8 *st,U8 *what)
{
  I64 n=0;
  while (st=StrFind(what,st)) {
    n++;
    st+=StrLen(what);
  }
  return n;
}
U0 ShTry(U8 *what,I64 want,U8 *txt)
{//How many of the six known lines does each command give?
  U8 *a=LogMemText(what),*b=LogText(what);
  I64 n=ShCount(a,"KNOWN"),m=ShCount(b,"KNOWN"),i;
  Bool same=TRUE;
  for (i=0;i<6;i++) {
    U8 *w=MStrPrint("KNOWN%d",i);
    if ((StrFind(w,a)!=NULL)!=(Bt(&want,i)!=0)) same=FALSE;
    if ((StrFind(w,b)!=NULL)!=(Bt(&want,i)!=0)) same=FALSE;
    Free(w);
  }
  ShSay(same,"%s: \"%s\", dmesg %d, LogText %d",txt,what,n,m);
  Free(a);
  Free(b);
}
U0 ShGo(I64)
{
  U8 *s;
  I64 pos=0,i;
  Bool order=TRUE;
  LogPut(LP_USB,LL_ERROR,"KNOWN0 $$FG,4$$ costs 5$$");
  LogPut(LP_USB,LL_WARNING,"KNOWN1");
  LogPut(LP_USB,LL_DEBUG,"KNOWN2 is only there in debug");
  LogPut(LP_NVME,LL_NOTE,"KNOWN3");
  LogPut(LP_SSH,LL_DETAIL,"KNOWN4");
  LogPut(LP_CRASH,LL_ERROR,"KNOWN5");
  i=log_level;
  if (i<LL_DEBUG) pos=0x3B;
  else pos=0x3F;
  ShTry("",pos,"everything");
  ShTry("usb",pos&7,"a part");
  ShTry("warning",0x23,"a level and worse");
  ShTry("usb warning",3,"both");
  ShTry("nvme ssh",0x18,"two parts");
  ShTry("Devices",pos&7,"a file's name");
  ShTry("error crash",0x20,"level and part, turned round");
  ShTry("",pos,"everything again");
  s=LogText("start=9999");
  ShSay(s && !*s,"a start that never was: nothing");
  Free(s);
  s=LogText("1h usb");
  ShSay(ShCount(s,"KNOWN")>=2,"the last hour");
  Free(s);
  s=LogText("2020-01-01");
  ShSay(!ShCount(s,"KNOWN"),"another day");
  Free(s);
  s=LogText("today error");
  ShSay(ShCount(s,"KNOWN")==2,"today");
  Free(s);
  s=LogText("nonsense");
  ShSay(!s,"a word it doesn't know");
  s=LogText("max=3");
  ShSay(StrFind("older lines left out",s) && ShCount(s,"\n")==4,"only three lines");
  Free(s);
  s=LogText;
  FileWrite("::/Home/ALL.TXT",s,StrLen(s));
  Free(s);
  pos=0;
  s=SysLogSince(&pos);
  ShSay(StrFind("CalicOS V",s)!=NULL,"the first lines of the start are there");
  Free(s);
  s=SysLogSince(&pos);
  ShSay(!*s,"asked again: nothing twice");
  Free(s);
  LogPut(LP_USB,LL_ERROR,"LATER");
  s=SysLogSince(&pos);
  ShSay(ShCount(s,"\n")==1 && StrFind("usb error: LATER",s),"one new line: %s",s);
  Free(s);
  Console;
  Sleep(4000);
  s=DocSave(DocPut(con_task));
  FileWrite("::/Home/CON.TXT",s,StrLen(s));
  ShSay(ShCount(s,"LATER")==1 && ShCount(s,"KNOWN3")==1 && StrFind("CalicOS V",s),"the Console window has it all, once");
  LogPut(LP_USB,LL_ERROR,"LIVE");
  Sleep(4000);
  s=DocSave(DocPut(con_task));
  ShSay(ShCount(s,"LIVE")==1,"and a new line comes by itself");
  CatPrint(sh_out,"end\n");
  FileWrite("::/Home/OUT.TXT",sh_out,StrLen(sh_out));
}
Sleep(8000);
LogShow("usb");
dmesg("start");
FileWrite("::/Home/WIN2.TXT",DocSave(DocPut),StrLen(DocSave(DocPut)));
Spawn(&ShGo,NULL,"LogTest");
while (TRUE) Sleep(1000);
"""


def result(vm, seconds=180):
    """Run it until OUT.TXT is there, and what in it failed."""
    vm.start()
    try:
        vm.wait(seconds, lambda: vm.text("Home/OUT.TXT") or vm.text("Home/WIN.TXT"))
    finally:
        vm.stop()
    out = vm.text("Home/OUT.TXT")
    print("   ", (out or vm.text("Home/WIN.TXT")[-1500:]).replace("\n", "\n    "))
    return ([] if out.endswith("end\n") else ["it didn't finish"]) + [n for n in out.splitlines() if n.startswith("FAIL")]


def show(image):
    vm = VM(image, "show", SHOW)
    bad = result(vm)
    lines = vm.text("Home/ALL.TXT").splitlines()
    nums = [int(n.split(" ")[4]) for n in lines]
    if nums != sorted(set(nums)) or not nums or nums[0] != 1:
        bad.append("LogText's lines aren't in order, or one is there twice")
    return bad


def memory(image):
    return result(VM(image, "memory", MEMORY, smp=4))


FILES = r"""
#define FI_LIMIT	40000	//More than one write, LW_BUF
U8 *fi_out=CAlloc(0x40000);
Bool fi_go=TRUE;
U0 FiSay(Bool ok,U8 *fmt,...)
{
  U8 *s=StrPrintJoin(NULL,fmt,argc,argv);
  if (ok) CatPrint(fi_out,"ok   %s\n",s);
  else CatPrint(fi_out,"FAIL %s\n",s);
  Free(s);
}
Bool FiHas(U8 *file,U8 *what)
{
  U8 *s,*n=MStrPrint("%s/%s",LOG_DIR,file);
  Bool res=FALSE;
  if (FileFind(n) && (s=FileRead(n))) {
    res=StrFind(what,s)!=NULL;
    Free(s);
  }
  Free(n);
  return res;
}
F64 FiWait(U8 *file,U8 *what,F64 most)
{//Seconds until it is in the file, -1: not in time
  F64 t=tS;
  while (tS<t+most) {
    if (FiHas(file,what)) return tS-t;
    Sleep(100);
  }
  return -1;
}
U0 FiFlood(I64 n)
{
  I64 i=0;
  while (fi_go) {
    LogPut(n,LL_NOTE,"flood %d from %d, with some more words so that the line is about as long as others are",i++,n);
    if (!(i&15)) Yield;
  }
}
I64 FiSize()
{//All log files together
  I64 i,k,all=0,big=0;
  U8 name[80];
  CDirEntry de;
  for (i=0;i<LW_FILES;i++)
    for (k=0;k<=LW_KEEP_MAX;k++) {
      LwName(name,i,k);
      if (FileFind(name,&de)) {
	Free(de.full_name);
	all+=de.size;
	if (de.size>FI_LIMIT) big++;
      }
    }
  if (big) FiSay(FALSE,"%d files are larger than the limit",big);
  return all;
}
U0 FiGo(I64)
{
  F64 t;
  I64 i,n,w,beat,hold[16];
  U8 *s,*buf;
  CDrv *dv=Let2Drv(':');
  fi_out[0]=0;
  while (!desktop_drawn || tS<25) Sleep(500);
  FiSay(lw_start==1 && log_level==LL_NOTE,"start %d, level %z",lw_start,log_level,log_level_names);
  FiSay(FiWait("System.log","Start 1: CalicOS",10)>=0,"the start's own line is in System.log");
  FiSay(!FiHas("System.log"," detail "),"no detail in quiet");
  LogPut(LP_NVME,LL_ERROR,"an error now");
  t=FiWait("Storage.log","an error now",5);
  FiSay(0<=t<1.6,"an error is in Storage.log after %5.2f s",t);
  LogPut(LP_SSH,LL_NOTE,"a note now");
  t=FiWait("Security.log","a note now",40);
  FiSay(1<t<34,"a note is in Security.log after %5.2f s",t);
  w=lw_writes;
  Sleep(35000);
  FiSay(w==lw_writes,"nothing new, nothing written: %d",lw_writes-w);
  LogSet("usb debug");
  LogPut(LP_USB,LL_DEBUG,"usb in debug");
  LogPut(LP_SATA,LL_DEBUG,"sata not");
  LogPut(LP_USB,LL_ERROR,"push");
  FiSay(FiWait("Devices.log","usb in debug",3)>=0 && !LogMemText || !StrFind("sata not",LogMemText),"one part in debug");
  s=FileRead("::/etc/Log.TXT");
  FiSay(StrFind("all quiet",s) && StrFind("usb debug",s),"the setting is saved");
  LogSet("usb default");

//A part that never stops
  lw_limit=FI_LIMIT;
  Spawn(&FiFlood,LP_USB,"Flood1",0);
  Spawn(&FiFlood,LP_IDE,"Flood2",1);
  Spawn(&FiFlood,LP_SATA,"Flood3",1);
  Spawn(&FiFlood,LP_NVME,"Flood4",0);
  n=0;
  for (i=0;i<20;i++) {
    t=tS;
    Sleep(1000);
    if (tS-t>1.8) n++;
    if (i==10) LogPut(LP_IDE,LL_ERROR,"an error in the flood");
  }
  fi_go=FALSE;
  FiSay(n<3,"the system runs on: %d of 20 seconds were too long",n);
  FiSay(lw_file[2].left>0,"a flood uses up what a file takes in an hour: %d lines left out",lw_file[2].left);
  Sleep(31000);	//After ten writes in a minute an error waits with the rest. Before the hour is over: the reserve
  FiSay(FiHas("Storage.log","an error in the flood") || FiHas("Storage.1.log","an error in the flood") ||
	FiHas("Storage.2.log","an error in the flood") || FiHas("Storage.3.log","an error in the flood"),
	"an error in the flood is written all the same");
  lw_file[1].hour=lw_file[2].hour=0;	//As if an hour had passed
  Sleep(33000);
  i=FiSize;
  FiSay(i<=FI_LIMIT*LW_FILES*4,"all files together %d bytes",i);
  FiSay(!FileFind(LOG_DIR "/Devices.4.log"),"no more than three old files");
  FiSay(StrFind("left out",LogMemText)!=NULL,"what was too much is counted");
  for (i=0;i<LW_FILES;i++) lw_file[i].hour=0;

//A disk that can't be written
  dv->bd->flags|=BDF_READ_ONLY;
  LogPut(LP_SATA,LL_ERROR,"the disk is locked");
  Sleep(4000);
  n=log_num;
  FiSay(lw_bad,"a disk that can't be written is noticed");
  for (i=0;i<30;i++) LogPut(LP_SATA,LL_ERROR,"locked %d",i);
  w=log_num;
  Sleep(15000);
  FiSay(log_num-w<4,"and causes no lines about lines: %d",log_num-w);
  dv->bd->flags&=~BDF_READ_ONLY;
  lw_retry=0;
  t=FiWait("Storage.log","locked 29",5);
  FiSay(t>=0 && FiHas("Storage.log","the disk is locked"),"later all is written");
  FiSay(FiWait("System.log","written to the disk again",35)>=0,"with a line that says so");

//A full disk
  buf=MAlloc(0x800000);
  MemSet(buf,'x',0x800000);
  for (i=0;i<200;i++) {
    s=MStrPrint("::/Home/BIG%d.BIN",i);
    n=0;
    try n=FileWrite(s,buf,0x800000);
    catch Fs->catch_except=TRUE;
    Free(s);
    if (!n) break;
  }
  for (n=0x400000;n>=2048;n>>=1) {
    s=MStrPrint("::/Home/BIH%d.BIN",n);
    try FileWrite(s,buf,n);
    catch Fs->catch_except=TRUE;
    Free(s);
  }
  FiSay(!DrvRoom(':',8),"the disk is full, after %d pieces",i);
  lw_room_at=0;
  Sleep(3000);
  FiSay(lw_full,"that is noticed");
  FiSay(!FileFind(LOG_DIR "/Devices.1.log"),"the old log files go");
  for (i=0;i<200;i++) LogPut(LP_NVME,LL_ERROR,"full %d, with some words to make the line longer than it would be without",i);
  Sleep(5000);
  t=tS;
  Sleep(1000);
  FiSay(tS-t<1.5,"the system runs on");
  try Del("::/Home/BI*.BIN");
  catch Fs->catch_except=TRUE;
  lw_retry=lw_room_at=0;
  FiSay(FiWait("Storage.log","full 199",70)>=0,"with room again everything is written");
  Sleep(1000);
  FiSay(!lw_full && !lw_bad,"and it is as before");
  LogPut(LP_USB,LL_DETAIL,"last words");
  LogPut(LP_USB,LL_NOTE,"last note");
  CatPrint(fi_out,"end\n");
  FileWrite("::/Home/OUT.TXT",fi_out,StrLen(fi_out));
  Reboot;
}
U0 FiTwo(I64)
{//The second start: did the first one end well? Then this one crashes
  fi_out[0]=0;
  while (!desktop_drawn || tS<20) Sleep(500);
  FiSay(lw_start==2,"start %d",lw_start);
  FiSay(FiWait("System.log","Start 2: CalicOS",10)>=0 && FiHas("System.log","Clean stop"),"the first one ended with a clean stop");
  FiSay(FiHas("Devices.log","last note") && !FiHas("Devices.log","last words"),"and wrote its last note");
  FiSay(!FiHas("System.log","without a clean stop"),"no word of a crash");
  FiSay(StrFind("last note",LogText("start=-1"))!=NULL,"LogShow(\"start=-1\") has it");
  CatPrint(fi_out,"end\n");
  FileWrite("::/Home/OUT2.TXT",fi_out,StrLen(fi_out));
}
U0 FiThree(I64)
{
  fi_out[0]=0;
  while (!desktop_drawn || tS<20) Sleep(500);
  FiSay(FiWait("System.log","without a clean stop",10)>=0 && lw_start==3,"start %d says that the one before was cut off",lw_start);
  CatPrint(fi_out,"end\n");
  FileWrite("::/Home/OUT3.TXT",fi_out,StrLen(fi_out));
}
if (FileFind("::/Home/OUT2.TXT")) Spawn(&FiThree,NULL,"LogTest");
else if (FileFind("::/Home/OUT.TXT")) Spawn(&FiTwo,NULL,"LogTest");
else Spawn(&FiGo,NULL,"LogTest");
while (TRUE) Sleep(1000);
"""


def files(image):
    vm, bad = VM(image, "files", FILES), []
    for name, seconds in (("OUT", 420), ("OUT2", 100), ("OUT3", 100)):
        if not vm.vm:
            vm.start()
        vm.wait(seconds, lambda: vm.text(f"Home/{name}.TXT") or vm.text("Home/WIN.TXT"))
        if name != "OUT":
            vm.wait(1)
            vm.stop(name)
        out = vm.text(f"Home/{name}.TXT")
        print("   ", (out or vm.text("Home/WIN.TXT")[-1500:]).replace("\n", "\n    "))
        bad += [n for n in out.splitlines() if n.startswith("FAIL")]
        if not out.endswith("end\n"):
            bad.append(f"{name}: it didn't finish")
            break
    vm.stop()
    check = sv.run("sh", "-c", f"dd if={vm.raw} of={vm.folder}/c.part bs=512 skip={sv.C} count=307200 status=none; "
                   f"fsck.fat -n {vm.folder}/c.part; rm {vm.folder}/c.part", ok=False).decode()
    print("   ", check.strip().splitlines()[-1])
    for word in ("lost", "Bad ", "share ", "Unused", "orphan", "Reclaim"):
        if word in check:
            bad.append("the disk check: " + check)
            break
    return bad


CUT = r"""
U0 CuGo(I64)
{//Numbered lines, so many that the files change over to new ones a few times
  I64 i,k;
  while (!desktop_drawn || tS<25) Sleep(500);
  lw_limit=10000;	//All lines fit in the files that are kept
  LogPut(LP_SATA,LL_ERROR,"CUTGO");
  Sleep(1500);
  for (i=0;i<14;i++) {
    for (k=0;k<12;k++)
      LogPut(LP_SATA,LL_NOTE,"CUT %d, and more words so that the line has about the length that lines have",i*12+k);
    lw_file[2].hour=0;
    lw_urgents=0;
    LogPut(LP_SATA,LL_ERROR,"CUTPUSH %d",i);
    Sleep(1500);
  }
  FileWrite("::/Home/OUT.TXT","end\n",4);
}
Spawn(&CuGo,NULL,"LogTest");
while (TRUE) Sleep(1000);
"""


def twins(vm):
    """Two log files next to each other in number, with the same data: [(older name, newer name)]"""
    first = {}
    for n in vm.names("Logs"):
        if n.startswith("Storage"):
            out = sv.run("mshowfat", "-i", vm.c, "::/Logs/" + n, ok=False).decode("latin-1")
            m = re.search(r"<(\d+)", out)
            if m:
                first[n] = m.group(1)
    names = ["Storage.log"] + [f"Storage.{i}.log" for i in range(1, 9)]
    return [(a, b) for a, b in zip(names, names[1:]) if a in first and first.get(b) == first[a]]


def cut(image):
    """Every write is recorded. Then the power goes after each one in turn, and Linux looks at the disk."""
    vm, bad = VM(image, "cut", CUT), []
    log, overlay = vm.folder / "writes.log", vm.folder / "top.qcow2"
    base = vm.raw
    vm.drives = pc.qemu_args(base, overlay, log, "sata")
    vm.start()
    try:
        vm.wait(75)
    finally:
        vm.stop()
    entries = pc.read_log(log, base.stat().st_size)
    line = re.compile(r"(\d{4}-\d\d-\d\d|-{10}) (\d\d:\d\d:\d\d|-{8}) \d+ \d+\.\d{3} \d+ \w+ \w+ \S+ .*")
    going, had, cuts, disks, most, done = False, set(), 0, 0, 0, False
    halfway = vm.folder / "halfway.raw"
    with base.open("r+b") as disk, log.open("rb") as data:
        for k, e in enumerate(entries):
            if e.flags & (pc.DISCARD | pc.MARK) or not e.blocks:
                continue
            data.seek(e.offset)
            block = data.read(e.blocks * pc.BLOCK)
            disk.seek(e.sector * pc.BLOCK)
            disk.write(block)
            disk.flush()
            going = going or b"CUTGO" in block
            if not going:
                continue
            cuts += 1
            text = [vm.text(f"Logs/{n}") for n in ["Storage.log"] + [f"Storage.{i}.log" for i in range(1, 9)]]
            most = max(most, sum(1 for n in text if n))
            for part in text:
                for n in part.splitlines():
                    if not line.fullmatch(n.rstrip("\r")):
                        bad.append(f"after write {k} a line isn't whole: {n[:80]!r}")
            now = {int(n) for n in re.findall(r" CUT (\d+),", "".join(text))}
            gone = had - now
            if gone:
                bad.append(f"after write {k} lines are gone: {sorted(gone)[:5]}")
            had |= now
            pairs = twins(vm)
            if pairs and "Storage.log" in pairs[0] and not halfway.exists():
                shutil.copy(base, halfway)
            if cuts % 6 == 1 or pairs:
                disks += 1
                part = vm.folder / "c.part"
                sv.run("dd", f"if={base}", f"of={part}", "bs=512", f"skip={sv.C}", "count=307200", "status=none")
                said = sv.run("fsck.fat", "-n", str(part), ok=False).decode("latin-1")
                # A file that is just moving up has both names for one write. Any other pair is a fault
                shared = re.findall(r"^ *(/\S+) +and\n *(/\S+)\n +share clusters", said, re.M)
                if len(shared) != said.count("share clusters") or \
                        any(sorted(n.rsplit("/", 1)[1] for n in two) not in [sorted(p) for p in pairs] for two in shared):
                    bad.append(f"after write {k} files share their data: {shared} {pairs}")
                for word in ( "Bad ", "bad ", "Contains a free", "beyond"):
                    if word in said:
                        bad.append(f"after write {k} the disk check: {said[-300:]}")
                        break
            done = done or b"end\n" == block[:4]
            if done or len(bad) > 8:
                break
    print(f"  {cuts} places to cut the power, {disks} disk checks, {len(had)} of 168 lines seen, up to {most} files at once")
    if len(had) < 168 or most < 3 or not done:
        bad.append("the test didn't get far enough to count")
    if bad:
        return bad
    if not halfway.exists():
        return ["no cut in the middle of a move was found"]
    # And now a start from there: the log must still change over to new files
    vm = VM(halfway, "cut2")  # It has the program already
    before = twins(vm)
    bad = result(vm)
    text = "".join(vm.text("Logs/" + n) for n in vm.names("Logs") if n.startswith("Storage"))
    part = vm.folder / "c.part"
    sv.run("dd", f"if={vm.raw}", f"of={part}", "bs=512", f"skip={sv.C}", "count=307200", "status=none")
    said = sv.run("fsck.fat", "-n", str(part), ok=False).decode("latin-1")
    print(f"  started from {before}, now {twins(vm)}, {sorted(n for n in vm.names('Logs') if n.startswith('Storage'))}")
    for i in range(14):
        if not re.search(rf" 2 \d+\.\d+ \d+ error sata \S+ CUTPUSH {i}\b", text):
            bad.append(f"after a cut in a move, line {i} isn't written")
    if not before or twins(vm) or "share clusters" in said:
        bad.append("the file with two names is still there")
    return bad


SLOTS = r"""
U8 *sl_out=CAlloc(0x4000);
U0 SlSay(Bool ok,U8 *fmt,...)
{
  U8 *s=StrPrintJoin(NULL,fmt,argc,argv);
  if (ok) CatPrint(sl_out,"ok   %s\n",s);
  else CatPrint(sl_out,"FAIL %s\n",s);
  Free(s);
}
Bool SlIs(U8 *name,U8 *want)
{
  U8 *s=NULL;
  Bool res=FALSE;
  if (FileFind(name)) s=FileRead(name);
  if (s) res=!StrCmp(s,want);
  Free(s);
  return res;
}
U0 SlPut(U8 *name,U8 *st)
{
  FileWrite(name,st,StrLen(st));
}
U0 SlGo(I64)
{
  U0 (*use)(U8 drv_let,Bool b);
  I64 n;
  while (!desktop_drawn || tS<25) Sleep(500);
  Sleep(3000);
  use=LwExport("SlotUse");
  DirMk("C:/System/Logs");
  DirMk("C:/SystemB");
  DirMk("C:/SystemB/Logs");
  SlPut("C:/System/OnlyA.TXT","a");
  SlPut("C:/SystemB/OnlyB.TXT","b");
  SlPut("C:/System/Logs/One.log","from A");
  SlPut("C:/SystemB/Logs/Old.log","B's own");

  (*use)('C',TRUE);
  SlSay(FileFind("C:/System/OnlyB.TXT") && !FileFind("C:/System/OnlyA.TXT"),"B runs: System is SystemB");
  SlSay(SlIs("C:/System/Logs/One.log","from A"),"B reads A's log");
  SlSay(!FileFind("C:/System/Logs/Old.log"),"and not a folder of its own");
  SlPut("C:/System/Logs/Two.log","from B");
  SlPut("C:/System/Logs/One.log","from B too");
  SlSay(SlIs("C:/SystemA/Logs/Two.log","from B"),"what B writes is in the one folder");
  SlSay(Cd("C:/System/Logs") && FileFind("Two.log"),"Cd goes there too");
  Cd("C:/Home");
  Move("C:/System/Logs/Two.log","C:/System/Logs/Two.1.log");
  SlSay(SlIs("C:/System/Logs/Two.1.log","from B") && !FileFind("C:/System/Logs/Two.log"),"a file changes its name");
  SlSay(SlIs("C:/System/OnlyB.TXT","b"),"other files are still B's");
  (*use)('C',FALSE);

  SlSay(SlIs("C:/System/Logs/One.log","from B too") && SlIs("C:/System/Logs/Two.1.log","from B"),"back in A: all of it is there");
  SlSay(SlIs("C:/System/OnlyA.TXT","a") && !FileFind("C:/System/OnlyB.TXT"),"and System is A");
  SlSay(SlIs("C:/SystemB/Logs/Old.log","B's own"),"the other folder wasn't touched");
  (*use)('C',TRUE);
  SlSay(SlIs("C:/System/Logs/One.log","from B too"),"B once more");
  (*use)('C',FALSE);

//What the updater does with the folder that doesn't run
  DirMk("C:/SystemT");
  DirMk("C:/SystemT/Logs");
  DirMk("C:/SystemT/Old");
  SlPut("C:/SystemT/Logs/One.log","keep");
  SlPut("C:/SystemT/Old/Gone.HC","x");
  SlPut("C:/SystemT/Gone.HC","x");
  StrCpy(upd.dir,"C:/SystemT");
  upd.rows=NULL;
  UpdPrune;
  SlSay(SlIs("C:/SystemT/Logs/One.log","keep"),"the updater leaves the logs");
  SlSay(!FileFind("C:/SystemT/Gone.HC") && !FileFind("C:/SystemT/Old/Gone.HC"),"and deletes what the new version hasn't got");
  CatPrint(sl_out,"end\n");
  FileWrite("::/Home/OUT.TXT",sl_out,StrLen(sl_out));
}
Spawn(&SlGo,NULL,"LogTest");
while (TRUE) Sleep(1000);
"""


def slots(image):
    return result(VM(image, "slots", SLOTS))


PROGRAMS = r"""
U8 *pr_out=CAlloc(0x8000);
U0 PrSay(Bool ok,U8 *fmt,...)
{
  U8 *s=StrPrintJoin(NULL,fmt,argc,argv);
  if (ok) CatPrint(pr_out,"ok   %s\n",s);
  else CatPrint(pr_out,"FAIL %s\n",s);
  Free(s);
}
I64 PrCount(U8 *st,U8 *what)
{
  I64 n=0;
  while (st=StrFind(what,st)) {
    n++;
    st+=StrLen(what);
  }
  return n;
}
Sleep(15000);
CR3Proc *pr_p;
U8 *pr_s,*pr_t;
I64 pr_i,pr_n=R3Make("::/Home/Log.HC","::/Home/LogT");
PrSay(!pr_n,"it compiles: %d errors",pr_n);
if (pr_p=R3SpawnFile("::/Home/LogT.BIN.Z","Cheat")) {
  pr_i=R3Wait(pr_p,20000,TRUE);
  PrSay(!pr_i,"it ends: %d",pr_i);
}
pr_s=LogMemText("program");
PrSay(PrCount(pr_s,"note program Cheat plain 7")==1,"its line has its part, level and name");
PrSay(PrCount(pr_s,"a fake?2026-01-01")==1,"a line break doesn't make a second line");
PrSay(PrCount(pr_s,"LLLLLLLLLL")==20,"a long text is cut at 200 letters: %d",PrCount(pr_s,"LLLLLLLLLL")*10);
pr_n=PrCount(pr_s,"flood flood");
PrSay(5<pr_n<60,"of 20000 lines %d were taken",pr_n);
pr_t=LogMemText("error usb");
PrSay(!StrFind("second line",pr_t),"nothing of it is an error of another part");
for (pr_i=0;pr_i<12;pr_i++) R3SpawnFile("::/Home/LogT.BIN.Z","Many",,TRUE);
Sleep(8000);
pr_s=LogMemText("program");
PrSay(PrCount(pr_s," Many ")>20,"twelve more at once: %d lines",PrCount(pr_s," Many "));
pr_t=LogMemText;
PrSay(StrFind("Start 1: CalicOS",pr_t)!=NULL,"the system's own lines are still there");
Sleep(31000);
PrSay(FileFind("::/Logs/Programs.log") && StrFind("Cheat plain 7",FileRead("::/Logs/Programs.log")),"and it is in Programs.log");
CatPrint(pr_out,"end\n");
FileWrite("::/Home/OUT.TXT",pr_out,StrLen(pr_out));
"""


def programs(image):
    vm = VM(image, "programs", PROGRAMS)
    vm.write("Home/Log.HC", (ROOT / "tools/tests/ring3/Log.HC").read_bytes())
    return result(vm)


CRASH = r"""
interrupt U0 CrInt()
{
  *(0x123456789ABC000)(I64 *)=1;
}
U0 CrGo(I64 n)
{//Crash number n
  I64 *p;
  LogPut(LP_SOUND,LL_DETAIL,"BEFORE%d one",n);
  LogPut(LP_SOUND,LL_DETAIL,"BEFORE%d two",n);
  Sleep(1500);
  LogPut(LP_SOUND,LL_DETAIL,"BEFORE%d last",n);
  switch (n) {
    case 1: *(0x123456789ABC000)(I64 *)=1; break;
    case 2:
      IntEntrySet(0x56,&CrInt);
      MPInt(0x56,0);
      Sleep(1000);
      break;
    case 3: *(0x123456789ABC000)(I64 *)=1; break;	//On processor 1
    case 4:
      p=LwExport("log_lock");
      *p=1;
      *(0x123456789ABC000)(I64 *)=1;
      break;
    case 5: Panic("made up panic"); break;
  }
}
U0 CrMain(I64)
{
  I64 n=1;
  U8 *s;
  while (FileFind(s=MStrPrint("::/Home/CR%d.TXT",n))) {
    Free(s);
    n++;
  }
  while (!desktop_drawn || tS<20) Sleep(500);
  Sleep(3000);
  FileWrite(s,"x",1);
  if (n==3) Spawn(&CrGo,n,"CrashTest",1);
  else if (n<6) CrGo(n);
}
Spawn(&CrMain,NULL,"CrashTest",0);
while (TRUE) Sleep(1000);
"""
UEFI = ["-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd"]


def crash(image, name="crash", extra=()):
    """Five crashes, each followed by a reset, as with a computer's reset button. The next start must have the
    last line before each one in Crashes.log. Then the power goes: no record, but the start must say so."""
    vm, bad = VM(image, name, CRASH, extra=extra), []
    vm.start()
    try:
        for n in range(1, 7):
            if not vm.wait(120, lambda: vm.text(f"Home/CR{n}.TXT")):
                bad.append(f"start {n} didn't come")
                break
            vm.wait(5)
            vm.say(f"screendump {vm.folder}/crash{n}.ppm")
            if n < 6:
                vm.say("system_reset")
        else:
            vm.stop()
            vm.start()
            vm.wait(120, lambda: vm.text("Home/CR7.TXT"))
            vm.wait(5)
    finally:
        vm.stop()
    log, sys_log = vm.text("Logs/Crashes.log"), vm.text("Logs/System.log")
    for n, what in enumerate(("in a task", "in an interrupt", "on processor 1", "while a line is written", "Panic"), 1):
        lines = [k for k in log.splitlines() if re.match(r"\S+ \S+ %d " % n, k)]
        last = [k for k in lines if "Crash: fault" in k or "The system stopped" in k]
        where = [k for k in lines if " in " in k and "called from" in k]
        ok = any(f"BEFORE{n} last" in k for k in lines) and last
        print(f"    {'ok  ' if ok else 'FAIL'} {what}: {len(lines)} lines; {last[-1][:150] if last else 'nothing about the crash'}")
        print("        " + (where[-1][:170] if where else "without the places' names"))
        if ok and not (where and "CrGo" in where[-1]):
            bad.append(f"crash {what}: not who called it")
        if not ok:
            bad.append(f"crash {what}: no record")
    print("    " + "\n    ".join(k[:170] for k in sys_log.splitlines() if " warning start " in k))
    if not re.search(r"\S+ \S+ 7 .*without a clean stop", sys_log):
        bad.append("the start after a power cut doesn't say so")
    if re.search(r"\S+ \S+ 7 .*record of a crash", sys_log):
        bad.append("a power cut can't leave a record")
    return bad


def crash_uefi(image):
    return crash(image, "crash_uefi", UEFI)


PLACES = CRASH[:CRASH.index("U0 CrMain(I64)")] + r"""
#define PL_BAD 0x123456789ABC000
U8 *pl_out=CAlloc(0x4000);
CLogCrash **pl_place=LwExport("log_crash_place");
U0 PlSay(Bool ok,U8 *fmt,...)
{
  U8 *s=StrPrintJoin(NULL,fmt,argc,argv);
  if (ok) CatPrint(pl_out,"ok   %s\n",s);
  else CatPrint(pl_out,"FAIL %s\n",s);
  Free(s);
}
Bool PlUsable(I64 at)
{
  CMemE820 *m;
  Bool res=FALSE;
  for (m=MEM_E820;m->type;m++)
    if (m->base(I64)<at+LOG_CRASH_SIZE && at<m->base(I64)+m->len) {
      if (m->type!=1) return FALSE;
      if (m->base(I64)<=at && at+LOG_CRASH_SIZE<=m->base(I64)+m->len) res=TRUE;
    }
  return res;
}
Bool PlPool(CBlkPool *bp,I64 at)
{//Would somebody get this memory?
  CMemBlk *m;
  I64 j;
  Bool res=FALSE;
  if (!bp) return FALSE;
  PUSHFD
  CLI
  for (j=-1;j<MEM_FREE_PAG_HASH_SIZE+64-MEM_PAG_BITS;j++) {
    if (j<0) m=bp->mem_free_lst;
    else if (j<MEM_FREE_PAG_HASH_SIZE) m=bp->free_pag_hash[j];
    else m=bp->free_pag_hash2[j-MEM_FREE_PAG_HASH_SIZE];
    while (m) {
      if (m(I64)<at+LOG_CRASH_SIZE && at<m(I64)+m->pags<<MEM_PAG_BITS) res=TRUE;
      m=m->next;
    }
  }
  POPFD
  return res;
}
U0 PlLook(I64 n)
{
  I64 i,at;
  CMemE820 *m,*e;
  CLogCrash *(*low)(),*was;
  low=LwExport("LogLow");
  CatPrint(pl_out,"PLACES");
  for (i=0;i<3;i++) CatPrint(pl_out," %X",pl_place[i]);
  CatPrint(pl_out,"\n");
  for (i=0;i<3;i++)
    if (at=pl_place[i]) PlSay(PlUsable(at) && !PlPool(sys_code_bp,at) && !PlPool(sys_high_bp,at),"place %d is usable memory and in no pool",i);
  if (n==1) {//The HP has a reserved page at 0x8F000
    was=(*low)();
    for (e=MEM_E820;e->type;e++);
    e->base=0x8F000;
    e->len=0x1000;
    e->type=2;
    PlSay(!(*low)(),"with a reserved page at 8F000 the low place (%X) isn't used",was);
    MemSet(e,0,sizeof(CMemE820));
  }
}
U0 PlNewest()
{//Different records in two places: the newest good one counts, and none is left
  CLogCrash *old=log_crash_old,*a=pl_place[0],*b=pl_place[2];
  U0 (*look)();
  I64 (*sum)(CLogCrash *h);
  I64 i;
  look=LwExport("LogCrashLook");
  sum=LwExport("LogSum");
  if (!old || !a || !b) {
    PlSay(FALSE,"no record to try this with");
    return;
  }
  for (i=0;i<4;i++) {
    MemCpy(a,old,old->size);
    MemCpy(b,old,old->size);
    a->cnt=1000;
    b->cnt=2000;
    if (i&1) a->clock=old->clock+CDATE_FREQ*60;
    else b->clock=old->clock+CDATE_FREQ*60;
    a->sum=(*sum)(a);
    b->sum=(*sum)(b);
    if (i==2) b->sum++;
    if (i==3) a->sum++;
    log_crash_found=0;
    (*look)();
    PlSay(log_crash_found==1 && log_crash_old->cnt==1000+1000*(i==0 || i==3) && !a->mark && !b->mark,"two records, case %d: %d",i,log_crash_old->cnt);
  }
}
U0 PlMain(I64)
{
  I64 n=1,i,*at;
  U8 *s,*t;
  while (FileFind(s=MStrPrint("::/Home/CR%d.TXT",n))) {
    Free(s);
    n++;
  }
  while (!desktop_drawn || tS<20) Sleep(500);
  Sleep(3000);
  PlLook(n);
  if (n==4) PlNewest;
  t=MStrPrint("::/Home/PL%d.TXT",n);
  FileWrite(t,pl_out,StrLen(pl_out));
  FileWrite(s,"x",1);
  if (n==1) pl_place[2]=NULL;	//As on the HP: only the new places
  if (n==2) {//The best place can't be written to
    pl_place[0]=PL_BAD;
    at=LwExport("log_crash_at");
    *at=PL_BAD;
  }
  if (n==3) {//A copy can't
    i=1;
    if (!pl_place[1]) i=2;
    pl_place[i]=PL_BAD;
  }
  if (n<4) CrGo(1);
}
Spawn(&PlMain,NULL,"CrashTest",0);
while (TRUE) Sleep(1000);
"""


def places(image, name, mem, extra=(), both=False):
    """Where the record is kept: the same places at each start, in no pool. It survives without the one below 1 MB,
    and when one of them can't be written to."""
    vm, bad = VM(image, name, PLACES, mem=mem, extra=extra, both=both), []
    lost = b"Who called it is lost"

    def low_place(when):
        file = vm.folder / f"low-{when}.bin"
        vm.say(f'pmemsave 0x84000 0x10000 "{file}"')
        vm.wait(2)
        return file.read_bytes()
    alone = not extra and mem <= 2048   # An old BIOS clears the low place at a reset, and here it is the only one left
    vm.start()
    try:
        for n in range(1, 5):
            if not vm.wait(150, lambda: vm.text(f"Home/CR{n}.TXT")):
                bad.append(f"start {n} didn't come")
                break
            vm.wait(6)
            vm.say(f"screendump {vm.folder}/places{n}.ppm")
            if n == 2 and alone:
                there = lost in low_place("crash")
                print("   ", "ok  " if there else "FAIL", "the best place crashes: the record is in the low place")
                if not there:
                    bad.append("no record in the low place")
            if n == 3 and alone:
                print("    after the reset the text is", "still there" if lost in low_place("reset") else "gone: the BIOS cleared it")
            if n < 4:
                vm.say("system_reset")
    finally:
        vm.stop()
    log, seen = vm.text("Logs/Crashes.log"), []
    for n in range(1, 5):
        out = vm.text(f"Home/PL{n}.TXT")
        print("    " + out.rstrip().replace("\n", "\n    "))
        seen += re.findall(r"^PLACES.*", out, re.M)
        bad += re.findall(r"^FAIL (.*)", out, re.M)
    if len(set(seen)) != 1:
        bad.append("not the same places at each start")
    if not seen:
        return bad + ["the program in the guest said nothing"]
    first, high, low = (int(x, 16) for x in seen[0].split()[1:])
    if first & 0xFFFFFF or bool(high) != (mem > 2048):
        bad.append("not the places that this memory should have")
    for n, what in enumerate(("without the low place", "the best place crashes", "a copy crashes"), 1):
        if n == 2 and alone:
            continue
        lines = [k for k in log.splitlines() if re.match(r"\S+ \S+ %d " % n, k)]
        last = [k for k in lines if "Crash: fault" in k]
        names = [k for k in lines if "Who called it is lost" in k if n > 1] or [k for k in lines if "called from" in k and "CrGo" in k]
        ok = any("BEFORE1 last" in k for k in lines) and last and names
        ok = ok and ("is lost" in names[-1]) == (n > 1) and len(last) == 1
        print(f"    {'ok  ' if ok else 'FAIL'} {what}: {len(lines)} lines; {last[-1][:150] if last else 'no record'}")
        if not ok:
            bad.append(what)
    if both:
        text = vm.text("Logs/System.log")
        ran = re.findall(r"Start (\d+): CalicOS.*?system ([AB])", text)
        print("    systems:", *(a + b for a, b in ran))
        if [b for _, b in ran][:2] != ["B", "A"]:
            bad.append("the second start wasn't the other system")
    return bad


PLACE_TESTS = {
    "places_bios": lambda i: places(i, "places_bios", 2048),
    "places_1g": lambda i: places(i, "places_1g", 1024, UEFI),
    "places_4g": lambda i: places(i, "places_4g", 4096, UEFI),
    "places_8g": lambda i: places(i, "places_8g", 8192, UEFI),
    "places_bios8g": lambda i: places(i, "places_bios8g", 8192),
    "places_ab": lambda i: places(i, "places_ab", 2048, UEFI, True)}


MOVED = r"""
U8 *mo_out=CAlloc(0x8000);
U0 MoSay(Bool ok,U8 *fmt,...)
{
  U8 *s=StrPrintJoin(NULL,fmt,argc,argv);
  if (ok) CatPrint(mo_out,"ok   %s\n",s);
  else CatPrint(mo_out,"FAIL %s\n",s);
  Free(s);
}
U0 MoIn(U8 *file,U8 *what)
{//In this file, and in no other. Not counted: Crashes.log, it has the lines before a crash
  I64 i,n=0;
  Bool right=FALSE;
  U8 name[80],*st;
  for (i=0;i<LW_FILES;i++) {
    LwName(name,i);
    if (i!=LW_CRASH && FileFind(name)) {
      st=FileRead(name);
      if (StrFind(what,st)) {
	n++;
	if (StrFind(file,name)) right=TRUE;
      }
      Free(st);
    }
  }
  MoSay(right && n==1,"%s: %s, in %d files",file,what,n);
}
U0 MoFault()
{
  *(0x123456789ABC000)(I64 *)=1;
}
U0 MoGo(I64)
{
  CTask *who;
  U8 *s,*w,*cap,*got;
  while (!desktop_drawn || tS<25) Sleep(500);
  LogSet("verbose");
  w=DocSave(DocPut(adam_task));
  MoSay(!StrFind("BadFile",w),"start");
  Free(w);
  try throw('LogTest');
  catch Fs->catch_except=TRUE;
  FileWrite("::/Home/BadFile.HC","I64 mo_x=nothere;\n",18);
  try ExeFile("::/Home/BadFile.HC");
  catch Fs->catch_except=TRUE;
  LBts(&Fs->task_flags,TASKf_CATCH_FAULTS);
  try MoFault;
  catch Fs->catch_except=TRUE;
  LBtr(&Fs->task_flags,TASKf_CATCH_FAULTS);
  FwDrop(FALSE,6,0x0A010203,2323);
  FwDrop(TRUE,17,0x0A010204,2424);
  SshLog("made up SSH line");
  LogSet("debug");	//What a person types over SSH, with a mistake in it: as the SSH task runs it
  cap=ssh_cap;
  who=ssh_task;
  ssh_cap=CAlloc(0x80000);
  ssh_cap_len=0;
  ssh_task=Fs;
  try ExePrint("zebra%s=quagga;","quagga");
  catch Fs->catch_except=TRUE;
  ssh_task=who;
  got=ssh_cap;
  ssh_cap=cap;
  MoSay(StrFind("zebraquagga",got)!=NULL,"a faulty SSH command: the answer names the mistake");
  s=SysLogTxt;
  MoSay(!StrFind("zebraquagga",s),"and the log in memory doesn't");
  Free(s);
  LogPut(LP_NET,LL_WARNING,"card 00:11:22:aa:bb:cc at 10.1.2.3, then 10.1.2.4 and 10.1.2.3 again. Version 0.1.4");
  LogPut(LP_CRASH,LL_ERROR,"made up crash");
  Sleep(32000);
  MoIn("System","Except:LogTest");
  MoIn("Programs","Compile error: ");
  MoIn("Security","from 10.1.2.3 port 2323");
  MoIn("Security","to 10.1.2.4 port 2424");
  MoIn("Security","made up SSH line");
  s=FileRead("::/Logs/Crashes.log");
  MoSay(StrFind("A program crashed: fault",s)!=NULL,"Crashes: a crash of a program");
  MoSay(StrFind("made up SSH line",s)!=NULL,"and the lines before a crash");
  Free(s);
  w=DocSave(DocPut(adam_task));
  MoSay(!StrFind("LogTest",w) && !StrFind("BadFile",w),"nothing of it is on the main terminal");
  Free(w);
  s=LogReportText;
  FileWrite("::/Home/REP.TXT",s,StrLen(s));
  MoSay(!StrFind("10.1.2",s) && !StrFind("aa:bb",s),"the report has no address");
  MoSay(StrFind("card address 1 at address 2, then address 3 and address 2 again. Version 0.1.4",s)!=NULL ||
	StrFind("again. Version 0.1.4",s)!=NULL,"the same number for the same address, and a version stays");
  MoSay(StrFind("made up crash",s) && StrFind("PCI:",s),"the last crash and the devices are in it");
  Free(s);
  CatPrint(mo_out,"end\n");
  FileWrite("::/Home/OUT.TXT",mo_out,StrLen(mo_out));
}
Spawn(&MoGo,NULL,"LogTest");
while (TRUE) Sleep(1000);
"""


FAKE_KEYS = ("U8 ssh_host_seed[32]={%s};\nI64 ssh_auth_num=1;\nU8 ssh_auth_keys[32]={%s};\n"
             % (",".join(str(n) for n in range(32)), ",".join(str(n) for n in range(32))))


def moved(image):
    vm = VM(image, "moved", MOVED)
    # SSH is loaded only with keys. These are no real ones: nobody can log in with them, and there is no network
    sv.run("mmd", "-i", vm.c, "::/etc/ssh", ok=False)
    vm.write("etc/ssh/Keys.HC", FAKE_KEYS.encode())
    bad = result(vm)
    bad += [f"what was typed is in {n}" for n in vm.names("Logs") if WORD in vm.text("Logs/" + n)]
    print("    the report: " + vm.text("Home/REP.TXT")[:700].replace("\n", "\n    "))
    return bad


# Faults that a review found. Each part puts the kernel in the state of the fault and looks what it does
FAULTS = r"""
U8 *fa_out=CAlloc(0x8000);
Bool fa_go=TRUE;
I64 fa_n=0;
class CFaRing	//CLogRing of Kernel/Log.HC
{
  U8	*buf;
  I64	size,head,tail;
};
U0 FaSay(Bool ok,U8 *fmt,...)
{
  U8 *s=StrPrintJoin(NULL,fmt,argc,argv);
  if (ok) CatPrint(fa_out,"ok   %s\n",s);
  else CatPrint(fa_out,"FAIL %s\n",s);
  Free(s);
}
U0 FaCrash(I64 num=13)
{//A crash record, without a crash. A number of its own shows in the files which one it was
  U0 (*crash)(I64 num);
  I64 *us=LwExport("log_crash_us");
  crash=LwExport("LogCrash");
  *us=0;
  (*crash)(num);
}
CLogCrash *FaRec()
{
  CLogCrash **h=LwExport("log_crash_at");
  return *h;
}
U0 FaHammer(I64)
{//Another processor writes lines without end: line n has the letter and the length that belong to n
  Bool (*lock2)();
  U0 (*keep)(I64 part,I64 level,I64 us,U8 *task,U8 *text,I64 len);
  I64 *lk=LwExport("log_lock"),n=0,len;
  U8 text[LOG_TEXT+8],task[TASK_NAME_LEN];
  lock2=LwExport("LogLock");
  keep=LwExport("LogKeep");
  MemSet(task,0,TASK_NAME_LEN);
  StrCpy(task,"Hammer");
  while (fa_go) {
    len=40+n%300;
    MemSet(text,'A'+n%26,len);
    text[len]=0;
    PUSHFD
    CLI
    if ((*lock2)()) {
      (*keep)(LP_PROGRAM,LL_DETAIL,n,task,text,len);
      LBtr(lk,0);
    }
    POPFD
    for (len=0;len<100;len++) PAUSE	//Others want the lock too
    n++;
  }
  fa_n=n;
}
U0 FaTorn()
{
  CLogCrash *h=FaRec;
  CLogRec *(*room)(CFaRing *r,I64 size);
  CLogRec *rec;
  CFaRing *rings=LwExport("log_rings");
  I64 i,k,n,at,torn=0,seen=0,none=0;
  Bool bad;
//A processor that stopped in the middle of a line: number and length are there, the text isn't
  room=LwExport("LogRoom");
  LogPut(LP_SOUND,LL_DETAIL,"whole");
  rec=(*room)(&rings[LOGR_NEW],offset(CLogRec.text)+32);
  rec->part=LP_SOUND;
  rec->level=LL_DETAIL;
  rec->us=0;
  rec->num=n=++log_num;
  rec->len=20;
  MemSet(rec->text,'#',32);
  FaCrash;
  bad=FALSE;
  for (at=sizeof(CLogCrash);at<h->size;at+=rec->size) {
    rec=h(U8 *)+at;
    if (rec->num==n && *rec->text=='#') bad=TRUE;
    if (!rec->size) break;
  }
  FaSay(!bad,"a half written line isn't in the crash record");
//And for real, with another processor that never stops
  Spawn(&FaHammer,NULL,"Hammer",1);
  Sleep(200);
  for (i=0;i<100;i++) {
    FaCrash;
    Sleep(5);
    k=0;
    for (at=sizeof(CLogCrash);at<h->size;at+=rec->size) {
      rec=h(U8 *)+at;
      if (rec->size<48 || rec->size>LOG_TEXT+80) {
	torn++;
	break;
      }
      if (rec->part==LP_PROGRAM && !StrCmp(rec->task,"Hammer")) {
	k++;
	n=rec->us;
	bad=rec->len!=40+n%300 || rec->text[rec->len];
	if (!bad)
	  for (n=0;n<rec->len;n++)
	    if (rec->text[n]!='A'+rec->us%26) bad=TRUE;
	if (bad) torn++;
      }
    }
    seen+=k;
    if (!k) none++;
  }
  fa_go=FALSE;
  Sleep(200);
  FaSay(!torn && seen,"%d lines in 100 crash records while another processor wrote %d: %d torn, %d records without any",
	seen,fa_n,torn,none);
}
I64 FaLook(CLogCrash *h)
{//What the next start would say to this record. 1: good, 2: damaged
  Bool (*good)(CLogCrash *h);
  I64 (*sum)(CLogCrash *h);
  good=LwExport("LogCrashOk");
  sum=LwExport("LogSum");
  h->sum=(*sum)(h);
  if ((*good)(h)) return 1;
  return 2;
}
U0 FaDamaged()
{//The sum is right each time, but one line in it isn't
  CLogCrash *h=CAlloc(LOG_CRASH_SIZE),*good=FaRec;
  CLogRec *rec=h+1;
  I64 i;
  U8 *what="nothing wrong\0a size of 0\0a size behind the end\0a text without an end\0a task without an end\0a part that isn't there\0a level that isn't there\0";
  FaCrash;
  for (i=0;i<7;i++) {
    MemCpy(h,good,good->size);
    switch (i) {
      case 1: rec->size=0; break;
      case 2: rec->size=h->size; break;
      case 3: MemSet(rec->text,'x',rec->size-offset(CLogRec.text)); break;
      case 4: MemSet(rec->task,'x',TASK_NAME_LEN); break;
      case 5: rec->part=200; break;
      case 6: rec->level=99; break;
    }
    FaSay(FaLook(h)==1+(i!=0),"a crash record with %z",i,what);
  }
}
I64 FaProg(CR3Proc *p,I64 used)
{
  I64 (*prog)(CR3Proc *p,U8 *text,I64 len);
  U8 text[LOG_TEXT+8];
  prog=LwExport("LogProgram");
  MemSet(text,'y',200);
  text[200]=0;
  text[0]='a'+used%26;	//Not the same text again
  p->log_us=LogTime;
  p->log_may=20;
  if (used>=0) p->log_len=used;
  return (*prog)(p,text,200);
}
U0 FaAllow()
{
  CR3Proc *p=CAlloc(sizeof(CR3Proc));
  I64 n;
  FaSay(FaProg(p,0x10000-201)==1,"a program's line that just fits in 64 KB is taken");
  n=SysLogTotal;
  FaSay(FaProg(p,0x10000-200)==0,"one letter more isn't");
  FaSay(SysLogTotal==n+1,"one line says so");
  FaSay(FaProg(p,-1)==0 && SysLogTotal==n+1,"and it isn't said again");
}
class CFaPart	//CLogPart of Kernel/Log.HC
{
  I64	hash,num,count,first,last,wait,left,left_us,tok[2],tok_us[2],left_mem;
};
I64 fa_ask=0,fa_begun=0,fa_done=0;
Bool FaTill(I64 *what,I64 n)
{//Until the other processor is there, at most two seconds
  I64 end=LogTime+2000000;
  while (*what<n && LogTime<end) PAUSE
  return *what>=n;
}
U0 FaLate(I64)
{
  I64 n=0;
  while (n<100 && FaTill(&fa_ask,n+1)) {
    n++;
    fa_begun=n;
    LogPut(LP_BATTERY,LL_NOTE,"late %d",n);
    fa_done=n;
  }
}
U0 FaCredit()
{//Processor 1 takes the time and waits for the lock. Meanwhile somebody with a later time was there
  CFaPart *p=LwExport("log_parts");
  I64 i,n,t,end,bad=0,*lk=LwExport("log_lock");
  Bool ok=TRUE;
  p=p(U8 *)+LP_BATTERY*(sizeof(CFaPart)+3+TASK_NAME_LEN);
  LogPut(LP_BATTERY,LL_NOTE,"credit");
  FaSay(LogTime-p->tok_us[1]<1000000,"the test has the right place");
  Spawn(&FaLate,NULL,"Late",1);
  Sleep(100);
  for (i=1;i<=100 && ok;i++) {
    PUSHFD
    CLI
    end=LogTime+2000000;
    while (LBts(lk,0) && LogTime<end) PAUSE
    fa_ask=i;
    ok=FaTill(&fa_begun,i);
    end=LogTime+60;
    while (LogTime<end) PAUSE
    t=LogTime;
    p->tok_us[1]=t;
    LBtr(lk,0);
    POPFD
    for (n=0;n<2000 && fa_done<i;n++) Sleep(1);
    if (fa_done<i) ok=FALSE;
    if (p->tok_us[1]<t) bad++;
  }
  FaSay(ok,"the two processors met each time, %d times",i-1);
  FaSay(!bad,"a part's time went back %d times of 100",bad);
}
Bool FaHas(U8 *file,U8 *what,F64 most=40)
{//Is it in the file, or soon?
  F64 end=tS+most;
  U8 *s,*n=MStrPrint("%s/%s",LOG_DIR,file);
  Bool res=FALSE;
  do {
    if (FileFind(n) && (s=FileRead(n))) {
      res=StrFind(what,s)!=NULL;
      Free(s);
    }
    if (!res && tS<end) Sleep(200);
  } while (!res && tS<end);
  Free(n);
  return res;
}
U0 FaFill(I64 n,U8 *what)
{
  I64 i;
  for (i=0;i<n;i++) LogPut(LP_SATA,LL_NOTE,"%s %d, with some more words so that the line has about the length that lines have",what,i);
}
U0 FaStuck()
{//A folder has the name that the oldest Storage file needs: that file can't change over any more
  I64 i,was=lw_limit;
  CLogFile *f=&lw_file[lw_part_file[LP_SATA]];
  U8 *s;
  lw_limit=9000;
  FileWrite(LOG_DIR "/Storage.1.log","2027\n",5);	//With a free number it would only move there
  FileWrite(LOG_DIR "/Storage.2.log","2027\n",5);
  DirMk(LOG_DIR "/Storage.3.log");
  FaFill(60,"fill");
  LogPut(LP_SATA,LL_ERROR,"push 1");
  FaSay(FaHas("Storage.log","fill 59"),"the file is nearly full");
  FaFill(60,"over");
  LogPut(LP_SATA,LL_ERROR,"push 2");
  Sleep(3000);
  lw_file[lw_part_file[LP_SATA]].hour=-1000000;	//The limit for an hour isn't meant here
  LogPut(LP_PROGRAM,LL_WARNING,"another file 1");
  LogPut(LP_CRASH,LL_WARNING,"another file 2");
  LogPut(LP_START,LL_WARNING,"another file 3");
  FaSay(FaHas("Programs.log","another file 1",10) && FaHas("Crashes.log","another file 2",10) &&
	FaHas("System.log","another file 3",10),"one file is stuck, the others are written");
  for (i=0;i<3;i++) {
    FaFill(190,"much");
    Sleep(5500);
  }
  LogPut(LP_PROGRAM,LL_WARNING,"another file 4");
  FaSay(FaHas("Programs.log","another file 4",40),"also when its space in memory is full");
  FaSay(!FaHas("Storage.log","push 2",1),"it is still stuck");
  FaSay(f->retry>0 && f->len>LW_BUF-2*LW_LINE && f->lost>0,"its space is full: %d bytes, %d lines had none",f->len,f->lost);
  s=MStrPrint("Storage.log is written again. %d lines had no space",f->lost);
  DelTree(LOG_DIR "/Storage.3.log");
  FaSay(FaHas("Storage.log","over 59",70) || FaHas("Storage.1.log","over 59",1),"when it can again, its lines are written");
  FaSay(FaHas("System.log",s,40),"and System.log says so, with that number");
  lw_limit=was;
}
U0 FaStop()
{//After a crash somebody goes on and switches off. The record may go only when Crashes.log has it
  CLogCrash *h=FaRec;
  I64 *level=LwExport("log_crash_us");
  CHashGlblVar *v=HashFind("lw_ready",adam_task->hash_table,HTT_GLBL_VAR);
  Bool *ready=NULL;
  if (v) ready=v->data_addr;
  lw_writes=0;	//As if nothing was written yet
  FaCrash(41);
  LogStop;
  FaSay(FaHas("Crashes.log","Crash: fault 41 ",0),"a stop before the first write: the crash is in Crashes.log");
  FaSay(h->mark!=LOG_CRASH_MARK,"and the record is cleared");
  Sleep(1000);
  Del(LOG_DIR "/Start.TXT",FALSE,FALSE,FALSE);
  DirMk(LOG_DIR "/Start.TXT");
  FaCrash(42);
  LogStop;
  FaSay(h->mark==LOG_CRASH_MARK,"the stop can't be written in Start.TXT: the record stays");
  DelTree(LOG_DIR "/Start.TXT");
  if (ready) *ready=FALSE;
  lw_off=TRUE;
  FaCrash(43);
  LogStop;
  FaSay(h->mark==LOG_CRASH_MARK,"a disk that can't be written: the record stays");
  lw_off=FALSE;
  if (ready) *ready=TRUE;
  LogStop;
  FaSay(h->mark!=LOG_CRASH_MARK && FaHas("Crashes.log","Crash: fault 42 ",0) && FaHas("Crashes.log","Crash: fault 43 ",0),
	"with everything written it is cleared, and Crashes.log has both");
  *level=0;
}
Bool fa_no=FALSE,fa_throw=FALSE;
I64 fa_asked=0;
Bool FaNo(CBlkDev *bd,Bool eject)
{//Instead of DiskSync: the disk can't flush, and its driver says so, as DskAhci.HC does
  no_warn bd,eject;
  fa_asked++;
  if (fa_no) LogPut(LP_SATA,LL_ERROR,"made up flush error %d",fa_asked);
  if (fa_throw) throw('NvIO');
  return !fa_no;
}
U0 FaNo2(CDrv *dv)
{//The same for a system in which the log calls DrvFlush. That one can only throw
  no_warn dv;
  fa_asked++;
  if (fa_no) LogPut(LP_SATA,LL_ERROR,"made up flush error %d",fa_asked);
  if (fa_no || fa_throw) throw('NvIO');
}
U0 FaName(U8 *name,U8 *val)
{//LogFiles.HC looks the name up each time. The newest one is found
  CHashExport *e=CAlloc(sizeof(CHashExport),adam_task);
  e->str=StrNew(name,adam_task);
  e->type=HTT_EXPORT_SYS_SYM;
  e->val=val;
  HashAdd(e,adam_task->hash_table);
}
U0 FaFlush()
{
  CLogCrash *h=FaRec;
  I64 w;
  FaName("DiskSync",&FaNo);
  FaName("DrvFlush",&FaNo2);
  Sleep(61000);	//A new minute for the ten writes at once
  w=lw_writes;
  fa_asked=0;
  fa_no=TRUE;
  LogPut(LP_START,LL_ERROR,"one error");
  Sleep(8000);
  FaSay(fa_asked==1 && lw_writes-w<=2,"one error, and the disk can't flush: asked %d times, %d writes",fa_asked,lw_writes-w);
//The same at a stop: then nobody knows what the disk kept, so the crash record must stay
  FaCrash(44);
  LogStop;
  FaSay(h->mark==LOG_CRASH_MARK,"the last flush of a stop says no: the crash record stays");
  fa_no=FALSE;
  fa_throw=TRUE;
  FaCrash(45);
  LogStop;
  FaSay(h->mark==LOG_CRASH_MARK,"the last flush of a stop throws: the crash record stays");
  fa_throw=FALSE;
  LogStop;
  FaSay(h->mark!=LOG_CRASH_MARK,"the flush works: it is cleared");
}
U0 FaPart(U0 (*part)(),U8 *name)
{//What there is so far goes to PART.TXT: if a part hangs, it is seen which
  F64 t=tS;
  (*part)();
  CatPrint(fa_out,"     %s took %1.1f s\n",name,tS-t);
  FileWrite("::/Home/PART.TXT",fa_out,StrLen(fa_out));
}
U0 FaGo(I64)
{
  while (!desktop_drawn || tS<20) Sleep(500);
  LogSet("quiet");
  FaPart(&FaTorn,"FaTorn");
  FaPart(&FaDamaged,"FaDamaged");
  FaPart(&FaAllow,"FaAllow");
  FaPart(&FaCredit,"FaCredit");
  FaPart(&FaStuck,"FaStuck");
  FaPart(&FaStop,"FaStop");
  FaPart(&FaFlush,"FaFlush");
  CatPrint(fa_out,"end\n");
  FileWrite("::/Home/OUT.TXT",fa_out,StrLen(fa_out));
}
Spawn(&FaGo,NULL,"LogTest",0);
while (TRUE) Sleep(1000);
"""


def faults(image):
    vm = VM(image, "faults", FAULTS)
    bad = result(vm, 400)
    if "it didn't finish" in bad:
        print("    as far as it came:\n" + vm.text("Home/PART.TXT"))
    return bad


FAULTS2 = FAULTS[FAULTS.index("U8 *fa_out"):FAULTS.index("class CFaRing")] + FAULTS[FAULTS.index("U0 FaSay("):FAULTS.index("U0 FaHammer(")] + \
    FAULTS[FAULTS.index("Bool FaTill("):FAULTS.index("U0 FaLate(")] + FAULTS[FAULTS.index("Bool FaHas("):FAULTS.index("U0 FaFill(")] + \
    FAULTS[FAULTS.index("U0 FaName("):FAULTS.index("U0 FaFlush(")] + FAULTS[FAULTS.index("U0 FaPart("):FAULTS.index("U0 FaGo(")] + r"""
Bool FbStart(U8 *what)
{//What Start.TXT says
  U8 *s=FileRead(LOG_DIR "/Start.TXT");
  Bool res=FALSE;
  if (s) res=StrFind(what,s)!=NULL;
  Free(s);
  return res;
}
U0 FbCrash()
{//Much waits for Crashes.log already, then long lines, then a crash
  CLogCrash *h=FaRec;
  I64 i;
  U8 x[301];
  MemSet(x,'x',300);
  x[300]=0;
  Sleep(2000);
  for (i=0;i<60;i++) LogPut(LP_CRASH,LL_NOTE,"waits %d %s",i,x);
  for (i=0;i<45;i++) LogPut(LP_SATA,LL_NOTE,"before %d %s",i,x);
  FaCrash(51);	//Nothing yielded so far: the log's task hasn't seen any of it
  LogStop;
  FaSay(FaHas("Crashes.log","before 44 ",0),"what came before the crash is in Crashes.log");
  FaSay(FaHas("Crashes.log","Crash: fault 51 ",0),"the crash too, behind 60 waiting lines");
  FaSay(h->mark!=LOG_CRASH_MARK,"the record is cleared");
}
I64 fb_held=0;
U0 FbHold(I64)
{//Another processor has the log's lock for 0.7 seconds
  I64 *lk=LwExport("log_lock"),end=LogTime+2000000;
  while (LBts(lk,0) && LogTime<end) PAUSE
  fb_held=1;
  end=LogTime+700000;
  while (LogTime<end) PAUSE
  LBtr(lk,0);
  fb_held=2;
}
U0 FbBusy()
{
  CLogCrash *h=FaRec;
  I64 *lk=LwExport("log_lock");
  Bool got;
  Sleep(3000);
  FaCrash(52);
  Spawn(&FbHold,NULL,"Hold",1);
  got=FaTill(&fb_held,1);	//No Sleep before the stop: the log's task hasn't seen the crash yet
  LogStop;
  FaSay(got,"another processor had the lock when the stop began");
  FaSay(fb_held==2 && FaHas("Crashes.log","Crash: fault 52 ",0),"the stop waited for it, the crash is in Crashes.log");
  FaSay(h->mark!=LOG_CRASH_MARK,"and the record is cleared");
  Sleep(1000);
  while (LBts(lk,0)) PAUSE
  FaCrash(53);
  LBtr(lk,0);
  LogStop;
  FaSay(!FaHas("Crashes.log","Crash: fault 53 ",1),"a crash whose line couldn't be taken");
  FaSay(h->mark==LOG_CRASH_MARK,"its record stays");
  FaSay(!FbStart("stopped"),"and Start.TXT doesn't say that all is well");
  Sleep(1000);
  FaCrash(54);
  LogStop;
  FaSay(h->mark!=LOG_CRASH_MARK,"with the next crash it is as before");
}
CLogFile *fb_f=&lw_file[2];	//Storage.log
U0 FbLimit(I64 n)
{//A file may grow to n. What a file may take in an hour goes with it, and isn't meant here
  I64 i;
  lw_limit=n;
  for (i=0;i<LW_FILES;i++) lw_file[i].hour=-10000000;
}
U0 FbPush(U8 *what)
{//An error is written at once. The file's minute is over
  if (fb_f->retry) fb_f->retry=tS;
  LogPut(LP_SATA,LL_ERROR,what);
  Sleep(2500);
}
Bool FbAny(U8 *what)
{//Is it in one of the Storage files?
  U8 *s=MStrPrint("Storage.log");
  I64 i;
  Bool res=FaHas(s,what,0);
  Free(s);
  for (i=1;i<=LW_KEEP_MAX;i++) {
    s=MStrPrint("Storage.%d.log",i);
    if (FaHas(s,what,0)) res=TRUE;
    Free(s);
  }
  return res;
}
U0 FbTurn()
{//Storage.log can't become Storage.1.log, all older ones can move
  I64 i,was=lw_limit;
  FbPush("generation 0");
  FileWrite(LOG_DIR "/Storage.1.log","generation 1\n",13);
  FileWrite(LOG_DIR "/Storage.2.log","generation 2\n",13);
  FileWrite(LOG_DIR "/Storage.3.log","generation 3\n",13);
  FbLimit(100);
  lt_fail=1;
  for (i=0;i<4;i++) FbPush("turn");
  FaSay(fb_f->retry>0 && FbAny("generation 0"),"the change-over fails four times");
  FaSay(FbAny("generation 1") && FbAny("generation 2"),"only the oldest file is gone");
  lt_fail=0;
  FbPush("turned");
  FaSay(!fb_f->retry && FaHas("Storage.1.log","generation 0",5) && FaHas("Storage.log","turned",5),"then it works");
  FaSay(FaHas("Storage.2.log","generation 1",0) && FaHas("Storage.3.log","generation 2",0),"and the order is right");
  lw_limit=was;
}
U0 FbThrow()
{
  I64 was=lw_limit;
  FbLimit(100);
  lt_fail=2;
  FbPush("throws");
  LogPut(LP_PROGRAM,LL_WARNING,"beside 1");
  LogPut(LP_CRASH,LL_WARNING,"beside 2");
  FaSay(FaHas("Programs.log","beside 1",10) && FaHas("Crashes.log","beside 2",10),"the change-over throws: other files are written");
  FaSay(!lw_bad && fb_f->retry>0,"and it isn't taken for the disk");
  lt_fail=3;
  lw_limit=was;
  Sleep(2000);
  lw_bad=FALSE;
  lw_urgents=0;	//A new minute for the ten writes at once
  LogPut(LP_USB,LL_ERROR,"alone");
  LogPut(LP_PROGRAM,LL_WARNING,"beside 3");
  LogPut(LP_CRASH,LL_WARNING,"beside 4");
  FaSay(FaHas("Programs.log","beside 3",10) && FaHas("Crashes.log","beside 4",10),"Devices.log can't be written: other files are");
  FaSay(FaHas("System.log","Devices.log can't be written",10),"System.log says so");
//A stop with that
  LogStop;
  FaSay(log_stop==-1 && !FbStart("stopped"),"a stop with that doesn't say \"stopped\"");
  FaSay(FbStart("incomplete"),"but \"incomplete\"");
  Sleep(17000);
  LogPut(LP_START,LL_DETAIL,"nothing for the files");
  Sleep(3000);
  FaSay(FbStart("incomplete"),"a computer that only waits to be switched off keeps that");
  LogPut(LP_START,LL_ERROR,"still here");
  Sleep(3000);
  FaSay(FbStart("running"),"one that goes on says \"running\" again");
  lt_fail=0;
  LogStop;
  FaSay(!log_stop && FbStart("stopped") && FaHas("Devices.log","alone",0),"without the fault all is written and it says \"stopped\"");
}
U0 FbClose()
{//The lines of eight files are written, and then all new sizes together. One of them fails
  CLogFile *f=&lw_file[1];
  U8 *s;
  I64 n=0;
  Sleep(2000);
  lw_urgents=0;
  lt_fail=6;
  LogPut(LP_USB,LL_ERROR,"size lost");
  LogPut(LP_PROGRAM,LL_WARNING,"beside 5");
  FaSay(FaHas("Programs.log","beside 5",10),"the size of Devices.log can't be written: other files count");
  Sleep(2000);
  FaSay(f->retry>0 && f->len>0 && !FaHas("Devices.log","size lost",0),"its lines stay in memory");
  FaSay(!lw_bad && !lw_file[lw_part_file[LP_PROGRAM]].retry,"only that file is tried again");
  lt_fail=0;
  f->retry=tS;
  FaSay(FaHas("Devices.log","size lost",10) && !f->retry && !f->len,"then it works");
  s=FileRead(LOG_DIR "/Devices.log");
  while (s && (s=StrFind("size lost",s))) {
    s++;
    n++;
  }
  FaSay(n==1,"and the line is there once: %d",n);
}
Bool fb_no=FALSE;
I64 fb_asked=0;
Bool FbNo(CBlkDev *bd,Bool eject)
{//Instead of DiskSync. The driver says the same twice
  no_warn bd,eject;
  fb_asked++;
  if (fb_no) {
    LogPut(LP_SATA,LL_ERROR,"made up flush error");
    LogPut(LP_SATA,LL_ERROR,"made up flush error");
  }
  return !fb_no;
}
U0 FbNo2(CDrv *dv)
{//Instead of DrvFlush
  no_warn dv;
  fb_asked++;
  if (fb_no) {
    LogPut(LP_SATA,LL_ERROR,"made up flush error");
    LogPut(LP_SATA,LL_ERROR,"made up flush error");
    throw('NvIO');
  }
}
U0 FbFold()
{
  I64 i;
  FaName("DiskSync",&FbNo);
  FaName("DrvFlush",&FbNo2);
  Sleep(61000);	//A new minute for the ten writes at once
  fb_asked=0;
  fb_no=TRUE;
  LogPut(LP_START,LL_ERROR,"one more error");
  Sleep(35000);
  i=fb_asked;
  FaSay(StrFind("repeated 1 times",LogMemText)!=NULL,"the second one was counted");
  FaSay(i==1,"and caused no write: asked %d times",i);
  LogStop;
  FaSay(!FbStart("stopped"),"a stop whose flush fails doesn't say \"stopped\"");
  fb_no=FALSE;
}
U0 FbLeak()
{//The start of the log is tried again each minute
  I64 i,used;
  lt_fail=4;
  used=Fs->data_heap->used_u8s;
  for (i=0;i<200;i++)
    try LwLastStart;
    catch Fs->catch_except=TRUE;
  lt_fail=0;
  used=Fs->data_heap->used_u8s-used;
  FaSay(used<2000,"200 failed tries left %d bytes behind",used);
}
U0 FbMark()
{
  CTask *w=log_writer;
  U8 *s;
  Sleep(40000);	//What waits is written
  lt_fail=5;
  lt_tries=0;
  lw_stopped=FALSE;	//The part before ended with a stop. A start doesn't begin like that
  LwStartRead;
  lt_fail=0;
  s=MStrPrint("%d stopped\n",lw_start);
  FileWrite(LOG_DIR "/Start.TXT",s,StrLen(s));
  FaSay(lt_tries==1,"\"running\" couldn't be written at the start");
  Sleep(75000);
  FaSay(FbStart("running"),"a minute later it is, without a new line in the log");
  FileWrite(LOG_DIR "/Start.TXT","70 incomplete\n",14);
  LwStartRead;
  LwStartSay;
  log_writer=w;
  FaSay(lw_start==71 && StrFind("Start 71: CalicOS",LogMemText)!=NULL &&
	StrFind("but not all of its log got to the disk",LogMemText)!=NULL,
	"the next start tells of an incomplete one");
}
U0 FbOld()
{//Files of a hundred days ago
  CDate old=Now-100<<32;
  Sleep(1000);
  FileWrite(LOG_DIR "/Security.log","old\n",4,old);
  FileWrite(LOG_DIR "/Security.1.log","older\n",6,old);
  FileWrite(LOG_DIR "/Updates.log","new\n",4);
  lw_file[4].size=4;
  FaSay(!lw_file[4].len,"nothing waits for it");
  LwOld;
  FaSay(!FileFind(LOG_DIR "/Security.1.log"),"an old file goes");
  FaSay(!FileFind(LOG_DIR "/Security.log"),"also the current one");
  FaSay(FileFind(LOG_DIR "/Updates.log"),"a new one stays");
  LogPut(LP_SSH,LL_ERROR,"fresh");
  FaSay(FaHas("Security.log","fresh",10) && !FaHas("Security.log","old",0),"and it begins again");
}
U0 FbGo(I64)
{
  while (!desktop_drawn || tS<20) Sleep(500);
  LogSet("quiet");
  FaPart(&FbCrash,"FbCrash");
  FaPart(&FbBusy,"FbBusy");
  FaPart(&FbTurn,"FbTurn");
  FaPart(&FbThrow,"FbThrow");
  FaPart(&FbClose,"FbClose");
  FaPart(&FbLeak,"FbLeak");
  FaPart(&FbOld,"FbOld");
  FaPart(&FbFold,"FbFold");
  FaPart(&FbMark,"FbMark");
  CatPrint(fa_out,"end\n");
  FileWrite("::/Home/OUT.TXT",fa_out,StrLen(fa_out));
}
Spawn(&FbGo,NULL,"LogTest",0);
while (TRUE) Sleep(1000);
"""


def faults2(image):
    """The second review. Faults that can't be had from outside are put in the image's copy of LogFiles.HC:
    lt_fail says which. 1 and 2: Storage.log can't be renamed (FALSE, exception), 3: Devices.log can't be
    written, 4: reading System.log throws, 5: Start.TXT can't be written, 6: the lines of Devices.log are
    written, but not its new size."""
    vm, name = VM(image, "faults2", FAULTS2), "System/StartUp/LogFiles.HC"
    text = vm.read(name)
    for old, new in ((b"!FileMove(a,b)", b"!LtMove(a,b)"), (b"n=f->de.size;", b"n=f->de.size; if (lt_fail==4) throw('Test');"),
                     (b"if (!(f->open=LwAppend(name,f->buf,f->len)))", b"if (lt_fail==3 && i==1 || !(f->open=LwAppend(name,f->buf,f->len)))"),
                     (b"(*close)(c,LW_FILES);", b"LtClose(c,close);"),
                     (b"FileWrite(LOG_DIR \"/Start.TXT\",st,StrLen(st))", b"LtState(st)"),
                     (b"U0 LwDel(U8 *name)\n", b"""I64 lt_fail=0,lt_tries=0;
Bool LtMove(U8 *a,U8 *b)
{
  if (StrFind("Storage.log",a)) {
    if (lt_fail==1) return FALSE;
    if (lt_fail==2) throw('Test');
  }
  return FileMove(a,b);
}
I64 LtState(U8 *st)
{
  lt_tries++;
  if (lt_fail==5) return 0;
  return FileWrite(LOG_DIR "/Start.TXT",st,StrLen(st));
}
U0 LtClose(CFile **c,I64 (*close)(CFile **a,I64 n))
{
  CFile *f=NULL;
  if (lt_fail==6) {
    f=c[1];
    c[1]=NULL;
  }
  (*close)(c,LW_FILES);
  if (f) {
    LwDiscard(f);
    c[1]=INVALID_PTR;
  }
}
U0 LwDel(U8 *name)
""")):
        assert text.count(old) == 1, old
        text = text.replace(old, new)
    vm.write(name, text)
    bad = result(vm, 600)
    if "it didn't finish" in bad:
        print("    as far as it came:\n" + vm.text("Home/PART.TXT"))
    return bad


LATE = r"""
U0 LaEnd(I64)
{
  U8 *s=NULL,*out=CAlloc(0x1000);
  I64 n;
  while (tS<100) Sleep(500);
  if (la_was) CatPrint(out,"ok   the log began without a disk\n");
  else CatPrint(out,"FAIL the log didn't begin without a disk: the test says nothing\n");
  if (FileFind(LOG_DIR "/Start.TXT")) s=FileRead(LOG_DIR "/Start.TXT");
  if (s && !StrCmp(s,"1 running\n")) CatPrint(out,"ok   Start.TXT says that it runs\n");
  else CatPrint(out,"FAIL Start.TXT says %s\n",s);
  s=NULL;
  if (FileFind(LOG_DIR "/Security.log")) s=FileRead(LOG_DIR "/Security.log");
  if (s && StrFind("before the disk was there",s)) CatPrint(out,"ok   the line from before is in Security.log\n");
  else CatPrint(out,"FAIL the line from before isn't in Security.log\n");
  s=NULL;
  if (FileFind(LOG_DIR "/System.log")) s=FileRead(LOG_DIR "/System.log");
  if (s && StrFind("Start 1: CalicOS",s)) CatPrint(out,"ok   the start has its number\n");
  else CatPrint(out,"FAIL the start has no number\n");
  n=0;
  while (s && (s=StrFind(": CalicOS ",s))) {
    s++;
    n++;
  }
  if (n==1) CatPrint(out,"ok   its line is there once\n");
  else CatPrint(out,"FAIL its line is there %d times\n",n);
  CatPrint(out,"end\n");
  FileWrite("::/Home/OUT.TXT",out,StrLen(out));
}
Spawn(&LaEnd,NULL,"LogTest",0);
while (TRUE) Sleep(1000);
"""


def late(image):
    """In the image's copy of LogFiles.HC the disk is read-only just while the log looks at it. Longer would
    hit the system's own start."""
    vm, name = VM(image, "late", LATE), "System/StartUp/LogFiles.HC"
    text = vm.read(name)
    for old, new in ((b"Let the start go first\n", b"Let2BlkDev(':')->flags|=BDF_READ_ONLY;\n"),
                     (b"    LwStartSay;\n    LwCrashOld;\n", b"  la_was=lw_off;\n  Let2BlkDev(':')->flags&=~BDF_READ_ONLY;\n"
                      b"  Spawn(&LaSay,NULL,\"LaSay\");\n")):
        assert text.count(old) == 1, old
        text = text.replace(old, old + new if old.startswith(b"Let") else new + old)
    vm.write(name, b"Bool la_was=FALSE;\nU0 LaSay(I64)\n{//What the task Log says itself stays in memory\n"
             b"  LogPut(LP_SSH,LL_WARNING,\"before the disk was there\");\n}\n" + text)
    return result(vm, 200)


TESTS = {"typed": typed, "early": early, "memory": memory, "show": show, "files": files, "cut": cut, "slots": slots, "programs": programs,
         "crash": crash, "crash_uefi": crash_uefi, "moved": moved, "faults": faults, "faults2": faults2, "late": late, **PLACE_TESTS}


def main():
    image, failed = Path(sys.argv[1]).resolve(), 0
    for name in sys.argv[2:] or TESTS:
        bad = TESTS[name](image)
        failed += bool(bad)
        print("FAIL" if bad else "PASS", name, "; ".join(bad), flush=True)
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
