#!/usr/bin/env python3
"""One odd value of the clock must not close a good disk. python3 -B tools/tests/clock_vm.py IMAGE [CASE...]

On the MacBook the lower half of the HPET started again at 1717.987 s. At 1717.986 s a wait for a disk ended
at once, and the disk was closed for writing. The disk here is good, but putting down for good what it keeps in its own
memory (a flush) takes FLUSH_MS (20), as on a real one. So each flush is a wait in which other tasks run.
  none     the clock is asked through the test's own function, which never lies. Must pass, or the rest proves nothing
  back     while a flush waits, the clock is 2^32 counts too low for the task that waits
  forward  the same, too high
  step     the same, as if the flush had just begun
  nvme     forward, with an NVMe disk
  ide, usb forward, with an IDE disk and with a USB stick
  busy     Busy() by a made-up clock that reads quickly: how long 1, 10 and 1000 microseconds take with a good clock, and
           with one wrong reading, too high or too low, as the first to the fourth one. Never shorter, never far longer
  virtio   a second disk, of the kind virtio-blk: 200 wrong readings in a row during a flush of 20 ms must not end the wait
  time     tS between two readings of the chip, on two processors at once: with wrong readings (1 and 5 in a row, far and less far,
           high and low), after 3 s without interrupts, and while QEMU stands still for 3 s, twice. Also how long tS takes
  hz       the processor's speed as the start measures it (TscHz), with a wrong reading at each place in turn
  halves   the clock's counter is a place in memory that another processor counts up, over the moment when the lower half
           starts again, 2000 times. HPET() must never be wrong. Reading all 64 bits at once is counted too:
           that must go wrong, or the test proves nothing
  pit      a computer without HPET: the other clock must not go back either. Interrupts are off for some ms each time
  wild     without HPET, and the clock as it is: ROUNDS (400) flushes of about 2.3 ms
  ended    no odd clock: a task is ended in the middle of a flush of 9 s. Its command is still on its way then. The next
           one must wait for it, and the disk must stay good
  endednvme  the same with an NVMe disk
The odd values are counted. Logs and pictures: build/clock/CASE. An image from before the repair fails here, with
"doesn't answer" in its log: that is the proof.
none, back, forward and step say how long their 30 saves took. More than MUCH (15) seconds above "none" is a fault: one wrong
reading made Busy() wait 43 s. "longest busy" is the longest single call in the task that waits. gcc is needed, for the slow flush.
"""
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT), str(ROOT / "tools/qemu"), str(ROOT / "tools")]
from tools.tests import disk_error_vm as de, slot_vm as sv  # noqa: E402

WORK = ROOT / "build/clock"
ROUNDS = int(os.environ.get("ROUNDS", "400"))
MUCH = 15

GUEST = r'''
I64 ck_mode=0,ck_odd=0,ck_waits=0,ck_given=0,ck_t0=0,ck_go=0,ck_done=0,ck_base=0;
Bool ck_end=FALSE;
CTask *ck_task=NULL;
U32 *ck_cell=NULL;
I64 CkSym(U8 *name)
{
  CHashExport *e=HashFind(name,adam_task->hash_table,HTT_EXPORT_SYS_SYM);
  if (e) return e->val;
  return 0;
}
I64 CkReal()
{
  U32 *c=dev.uncached_alias+0xFED000F0;
  I64 hi,lo;
  do {
    hi=c[1];
    lo=c[0];
  } while (c[1]!=hi);
  return hi<<32|lo;
}
I64 ck_busy0=0,ck_busy9=0,ck_site=0,ck_from=0,ck_us=0,ck_long=0,ck_long_us=0;	//The task's calls of Busy()
U0 CkInBusy(I64 *bp,I64 t)
{//bp: the frame of whoever asks for the clock. Busy() asks at two places, the first one only once in each call
  I64 ret=bp[1],*busy=bp[0];
  if (ck_busy0<=ret<ck_busy9) {
    if (!ck_site || ret<ck_site) ck_site=ret;
    if (ret==ck_site) {
      ck_from=t;
      ck_us=busy[2];
    } else if (ck_from && t-ck_from>ck_long) {
      ck_long=t-ck_from;
      ck_long_us=ck_us;
    }
  }
}
I64 CkClock()
{//Instead of HPET()
  I64 t=CkReal;
  if (Fs==ck_task) CkInBusy(GetRBP,t);
  if (ck_odd && Fs==ck_task) {
    ck_given++;
    if (ck_mode==1) t-=0x100000000;
    if (ck_mode==2) t+=0x100000000;
    if (ck_mode==3) t=ck_t0;
  }
  return t;
}
Bool CkWaits()
{//Is a command on its way?
  U8 **port;
  Bool *open;
  CTask **has;
  if (KIND==2) return ToBool(InU8(0x3F6)&0x80);	//IDE: the disk is busy. This port has no side effects
  if (KIND==3) {	//USB: our task has the stick
    has=CkSym("usb_lock_task");
    return *has==ck_task && ck_task;
  }
  if (KIND==1) {
    open=CkSym("nvk_open");
    return *open;
  }
  port=CkSym("ahci_disk");
  return *(*port+0x38)(U32 *)&1;
}
U0 CkWatch(I64)
{//On the other processor. When a command has been on its way for 5 ms, the clock is odd for 1 ms. A disk driver asks
//it only in the first 2 ms of a wait, in Busy(). So it is odd for 0.3 ms there too, until the task got such a value once
  I64 t,f=cnts.HPET_freq;
  while (!ck_end) {
    t=CkReal;
    if (CkWaits) {
      ck_t0=t;
      if (ck_mode && !ck_given) {
	while (CkWaits && CkReal<t+f/2000);
	if (CkWaits) {
	  ck_odd=1;
	  while (CkReal<t+f/1250);
	  ck_odd=0;
	}
      }
      while (CkWaits && CkReal<t+f/200);
      if (CkWaits) {
	ck_waits++;
	if (ck_mode) {
	  ck_odd=1;
	  t=CkReal;
	  while (CkReal<t+f/1000);
	  ck_odd=0;
	}
	while (CkWaits && !ck_end) Yield;
      }
    }
    Yield;
  }
}
U0 CkFlushes(I64 rounds)
{
  U8 *b=CAlloc(5000);
  I64 i,ok=0;
  for (i=0;i<rounds;i++) {
    b[0]=i;
    try
      if (FileWrite("C:/Home/CkTest.DAT",b,5000)) ok++;
    catch
      Fs->catch_except=TRUE;
  }
  Free(b);
  SmSerial("DISK|rounds|%d\nDISK|rounds saved|%d\n",rounds,ok);
}
U0 CkPut(U8 *to)
{//From now on HPET() is this function
  U8 *f=&HPET;
  f[1]=0xFE;	//Hold whoever calls it, change the rest, let go
  *f(U16 *)=0xFEEB;
  *(f+2)(I64 *)=to;
  *(f+10)(U16 *)=0xE0FF;
  *f(U16 *)=0xB848;
}
U0 CkLie(I64 mode)
{
  CTask *t;
  I64 t0;
  ck_mode=mode;
  ck_task=Fs;
  ck_busy0=&Busy;
  ck_busy9=&SleepUntil;	//The next function in KMisc.HC
  CkPut(&CkClock);
  t=Spawn(&CkWatch,NULL,"ClockWatch",mp_cnt-1);
  t0=CkReal;
  CkFlushes(30);
  SmSerial("DISK|saves took ms|%d\n",(CkReal-t0)*1000/cnts.HPET_freq);
  ck_end=TRUE;
  Sleep(200);
  SmSerial("DISK|longest busy us|%d\nDISK|it was asked for us|%d\n",ck_long*1000000/cnts.HPET_freq,ck_long_us);
  SmSerial("DISK|long waits|%d\nDISK|odd values given|%d\n",ck_waits,ck_given);
}
U0 CkWriter(I64)
{
  U8 *b=CAlloc(5000);
  MemSet(b,'w',5000);
  FileWrite("C:/Home/CkEnded.DAT",b,5000);
  SmSerial("DISK|the ended task finished|1\n");
}
U0 CkEnded()
{
  CTask *t;
  F64 began;
  I64 mid=0,wr=0;
  CkFlushes(3);
  SmSerial("LONG FLUSH PLEASE\n");
  Sleep(1000);
  t=Spawn(&CkWriter,NULL,"CkWriter");
  began=tS;
  while (!CkWaits && tS<began+5) Yield;
  Sleep(300);
  if (TaskValidate(t) && CkWaits) wr=t->fs_wr;
  Kill(t,FALSE);
  while (TaskValidate(t) && tS<began+20) Yield;
  if (!TaskValidate(t) && CkWaits) mid=1;
  SmSerial("DISK|was writing|%d\nDISK|ended in the middle|%d\nDISK|ended after ms|%d\n",wr,mid,ToI64((tS-began)*1000));
  CkFlushes(5);
  SmSerial("DISK|all after ms|%d\n",ToI64((tS-began)*1000));
}
I64 ck_nth=0,ck_off=0,ck_tsc0=0,ck_row=1;
F64 ck_ratio=0;
I64 CkQuick()
{//Instead of HPET(): by the processor's own counter. The ck_nth reading from now on is wrong by ck_off,
//and so are those after it, ck_row in all
  I64 t=(GetTSC-ck_tsc0)*ck_ratio;
  t+=0x200000000;
  if (ck_nth>0 && Fs==ck_task) {
    if (ck_nth<=ck_row) t+=ck_off;
    ck_nth--;
  }
  return t;
}
I64 CkTime(I64 us,I64 nth,I64 off)
{//How many nanoseconds Busy(us) takes
  I64 t;
  PUSHFD
  CLI
  ck_off=off;
  ck_nth=nth;	//ck_row is 1: counted down, the last one is wrong
  t=GetTSC;
  Busy(us);
  t=GetTSC-t;
  ck_nth=0;
  POPFD
  return ToI64(ToF64(t)*1000000000.0/cnts.time_stamp_freq);
}
U0 CkQuickPut()
{
  ck_task=Fs;
  ck_tsc0=GetTSC;
  ck_ratio=ToF64(cnts.HPET_freq)/cnts.time_stamp_freq;
  CkPut(&CkQuick);
}
U0 CkBusy1(U8 *name,I64 us)
{
  I64 i,n,t,least=I64_MAX,most=0,all=0,high=0,low=I64_MAX;
  for (i=0;i<500;i++) {
    t=CkTime(us,0,0);
    all+=t;
    least=MinI64(least,t);
  }
  SmSerial("DISK|%s least ns|%d\nDISK|%s mean ns|%d\n",name,least,name,all/500);
  for (n=1;n<=4;n++)
    for (i=0;i<10;i++) {
      t=CkTime(us,n,0x1000000<<(i&1));	//Some 0.2 and 0.3 s
      low=MinI64(low,t);
      high=MaxI64(high,t);
      t=CkTime(us,n,-0x100000000);
      low=MinI64(low,t);
      high=MaxI64(high,t);
    }
  SmSerial("DISK|%s odd least ns|%d\nDISK|%s odd most ns|%d\n",name,low,name,high);
}
U0 CkBusy()
{
  CkQuickPut;
  CkBusy1("one",1);
  CkBusy1("ten",10);
  CkBusy1("thousand",1000);
  SmSerial("DISK|full step high ms|%d\n",CkTime(1000,1,0x100000000)/1000000);
}
I64 ck_gave=0;
I64 CkOnce()
{//Instead of HPET(): the chip, but ck_row readings from the ck_nth on are wrong for our task
  I64 t=CkReal;
  if (ck_nth>0 && Fs==ck_task) {
    if (ck_nth<=ck_row) {
      t+=ck_off;
      ck_gave++;
    }
    ck_nth--;
  }
  return t;
}
I64 ck_reads[2],ck_wrong[2],ck_worst[2];
U0 CkSee(I64 who)
{//tS must lie between the chip's own readings before and after it
  I64 a,b,v;
  a=CkReal;
  v=tS*cnts.HPET_freq;
  b=CkReal;
  v+=cnts.HPET_initial;
  ck_reads[who]++;
  if (!(a-1000<=v<=b+1000)) {
    ck_wrong[who]++;
    ck_worst[who]=MaxI64(ck_worst[who],MaxI64(a-v,v-b));
  }
}
U0 CkOther(I64)
{
  while (!ck_end) {
    CkSee(1);
    Yield;
  }
  ck_done=TRUE;
}
U0 CkTell(U8 *name)
{
  Sleep(20);
  SmSerial("DISK|%s reads|%d\nDISK|%s wrong|%d\nDISK|%s wrong there|%d\nDISK|%s worst ms|%d\n",name,ck_reads[0]+ck_reads[1],
	name,ck_wrong[0],name,ck_wrong[1],name,MaxI64(ck_worst[0],ck_worst[1])*1000/cnts.HPET_freq);
  ck_reads[0]=ck_reads[1]=ck_wrong[0]=ck_wrong[1]=ck_worst[0]=ck_worst[1]=0;
}
U0 CkFor(I64 ms)
{
  I64 t=CkReal;
  while (CkReal-t<ms*cnts.HPET_freq/1000) {
    CkSee(0);
    Yield;
  }
}
U0 CkTimes()
{
  I64 i,j,k,t,a,b;
  F64 f;
  ck_task=Fs;
  MemSet(ck_reads,0,sizeof(ck_reads));	//Such lists aren't empty by themselves
  MemSet(ck_wrong,0,sizeof(ck_wrong));
  MemSet(ck_worst,0,sizeof(ck_worst));
  Spawn(&CkOther,NULL,"ClockOther",mp_cnt-1);
  CkFor(1000);
  CkTell("good");
  CkPut(&CkOnce);
  for (k=0;k<4;k++)
    for (j=1;j<=5;j+=4)
      for (i=0;i<100;i++) {
	ck_off=0x100000000;
	if (k&1) ck_off=0x2000000;	//A third of a second
	if (k&2) ck_off=-ck_off;
	ck_row=j;
	ck_nth=j+(i&1);	//The first one, or the second
	CkSee(0);
	CkSee(0);
	ck_nth=0;
	if (!(i&7)) Sleep(1);
      }
  SmSerial("DISK|lies told|%d\n",ck_gave);
  CkTell("lied");
  for (i=0;i<2;i++) {
    PUSHFD
    CLI
    t=CkReal;
    while (CkReal-t<3*cnts.HPET_freq);
    CkSee(0);
    CkSee(0);
    POPFD
    CkFor(500);
  }
  CkTell("stopped");
  for (i=0;i<2;i++) {
    SmSerial("STAND STILL %d\n",i);
    CkFor(6000);
  }
  CkTell("still");
  ck_end=TRUE;
  while (!ck_done) Sleep(10);
  CkQuickPut;		//The chip takes 27 us here, which would hide what tS adds
  tS;
  PUSHFD
  CLI
  a=b=I64_MAX;
  for (i=0;i<2000;i++) {
    t=GetTSC;
    HPET;
    t=GetTSC-t;
    a=MinI64(a,t);
    t=GetTSC;
    f=tS;
    t=GetTSC-t;
    b=MinI64(b,t);
  }
  POPFD
  SmSerial("DISK|chip ns|%d\nDISK|time ns|%d\n",a*1000000/cnts.time_stamp_kHz_freq,b*1000000/cnts.time_stamp_kHz_freq);
}
U0 CkHz()
{
  I64 (*hz)();
  I64 i,v,good,bad=0,worst=0,n,g;
  hz=CkSym("TscHz");
  ck_task=Fs;
  SmSerial("DISK|has hz|%d\n",hz!=NULL);
  CkPut(&CkOnce);
  PUSHFD
  CLI
  good=(*hz)();
  POPFD
  SmSerial("DISK|good khz|%d\nDISK|known khz|%d\n",good/1000,cnts.time_stamp_kHz_freq);
  for (i=0;i<24;i++) {
    ck_row=1;
    ck_off=0x1000000;	//0.17 s: 2^32 would hold up the old one for 43 s each time
    if (i&1) ck_off=-0x100000000;
    n=i/2+1;		//The first readings, then those that follow
    if (n>6) n=1<<n;
    ck_nth=n;
    g=ck_gave;
    PUSHFD
    CLI
    v=(*hz)();
    POPFD
    ck_nth=0;
    if (ck_gave>g) {
      v=AbsI64(v-good)*1000000/good;
      if (v>2000) bad++;
      worst=MaxI64(worst,v);
    }
    Sleep(1);
  }
  SmSerial("DISK|lies told|%d\nDISK|speeds wrong|%d\nDISK|worst millionths|%d\n",ck_gave,bad,worst);
}
U0 CkVirtio()
{//200 readings in a row are wrong while the disk works. It must not be given up
  CVbDisk *b=vb_disk;
  I64 i,ok=0,n=0;
  I64 t;
  SmSerial("DISK|virtio disks|%d\n",vb_cnt);
  if (vb_cnt) {
    for (i=0;i<4;i++) {
      if (VirtioBlkRW(b,100,1,1)) n++;
      if (!i) CkQuickPut;
      ck_off=0x100000000*40;	//More than 30 s
      ck_row=200;
      ck_nth=300;
      t=cnts.jiffies;
      if (VirtioBlkRW(b,0,0,VB_T_FLUSH)) ok++;
      SmSerial("DISK|a flush took jiffies|%d\n",cnts.jiffies-t);
      ck_nth=0;
    }
    SmSerial("DISK|virtio writes|%d\nDISK|virtio flushes|%d\nDISK|virtio dead|%d\n",n,ok,b->dead);
  }
}
I64 ck_edge=0;	//So long the last edge took with the 32 steps on both sides of it, in the processor's steps
U0 CkCount(I64)
{//Counts the made-up counter over the edge. Every other time the upper half is late, then early.
//Near the edge it counts in sixteens: HPET() waits there, 1000 tries at the most. A chip is past it after 5 or so, but 64
//single steps with their PAUSE take longer than 1000 tries on some computers
  I64 r,i,t;
  for (r=1;r<=2000;r++) {
    while (ck_go!=r) PAUSE
    for (i=0;i<0x40;i++) {
      ck_cell[0]++;
      PAUSE
    }
    t=GetTSC;
    for (i=0;i<2;i++) {	//To FFFFFFFF
      ck_cell[0]+=16;
      PAUSE
    }
    if (r&1) {
      ck_cell[0]=0;
      PAUSE PAUSE PAUSE
      ck_cell[1]++;
    } else {
      ck_cell[1]++;
      PAUSE PAUSE PAUSE
      ck_cell[0]=0;
    }
    for (i=0;i<2;i++) {
      ck_cell[0]+=16;
      PAUSE
    }
    ck_edge=GetTSC-t;
    for (i=0;i<0x40;i++) {
      ck_cell[0]++;
      PAUSE
    }
    ck_done=r;
  }
}
U0 CkHalves()
{
  I64 r,v,last,n,bad[2],reads[2],which,stood=0,stood_bad=0,lo=0xFFFFFF9F,wait=I64_MAX,sum=0;
  U32 **cnt=CkSym("hpet_cnt");
  bad[0]=bad[1]=reads[0]=reads[1]=0;
  ck_cell=CAllocAligned(64,64);
  if (cnt) {	//How long does HPET() wait for a counter that stands at the edge?
    ck_cell[0]=0xFFFFFFF0;
    for (r=0;r<50;r++) {
      PUSHFD
      CLI
      *cnt=ck_cell;
      v=GetTSC;
      HPET;
      v=GetTSC-v;
      *cnt=NULL;
      POPFD
      wait=MinI64(wait,v);
    }
  }
  Spawn(&CkCount,NULL,"ClockCount",mp_cnt-1);
  for (r=1;r<=2000;r++) {
    which=r>>1&1;	//0: HPET(), 1: all 64 bits at once
    if (!which && !cnt) which=1;
    PUSHFD
    CLI
    ck_base=CkReal>>32;
    ck_cell[1]=ck_base;
    ck_cell[0]=lo;
    last=ck_base<<32|lo;
    if (!which) *cnt=ck_cell;
    ck_go=r;
    n=0;
    while (ck_done!=r) {
      if (which)
	v=*ck_cell(I64 *);
      else
	v=HPET;
      if (v<last || v>(ck_base+1)<<32+0x100) n++;
      else last=v;
      reads[which]++;
    }
    if (!which) *cnt=NULL;
    POPFD
    sum+=MinI64(ck_edge,wait);
    if (!which && ck_edge>wait) {//HPET() may have given up, never sooner: the host let the made-up clock stand there
      stood++;
      if (n) stood_bad++;
    } else if (n) bad[which]++;
    if (!(r&15)) Yield;
  }
  SmSerial("DISK|halves|%d\nDISK|times wrong|%d\nDISK|reads|%d\nDISK|times wrong at once|%d\nDISK|reads at once|%d\n"
	"DISK|edges that stood|%d\nDISK|wrong in those|%d\nDISK|edge steps|%d\nDISK|gives up after|%d\n",
	cnt!=NULL,bad[0],reads[0],bad[1],reads[1],stood,stood_bad,sum/2000,wait);
}
U0 CkPit()
{
  I64 i,j,v,last,back=0,reads=0;
  SmSerial("DISK|no hpet|%d\n",!cnts.HPET_freq);
  for (i=0;i<300;i++) {
    PUSHFD
    CLI
    last=SysTimerRead;
    for (j=0;j<300;j++) {
      v=SysTimerRead;
      if (v<last) back++;
      last=v;
      reads++;
    }
    POPFD
    Yield;
  }
  SmSerial("DISK|times back|%d\nDISK|clock reads|%d\n",back,reads);
}
'''

SLOW = r'''
#include <unistd.h>
#include <stdlib.h>
#include <sys/syscall.h>
int fdatasync(int fd)
{
  char *t=getenv("FLUSH_US"),*once=getenv("FLUSH_LONG");
  if (once && !unlink(once)) usleep(9000000);
  usleep(t ? atoi(t) : 20000);
  return 0;
}
int fsync(int fd) { return fdatasync(fd); }
'''

CASES = {"none": ("CkLie(0)", "ahci"), "back": ("CkLie(1)", "ahci"), "forward": ("CkLie(2)", "ahci"), "step": ("CkLie(3)", "ahci"),
         "nvme": ("CkLie(2)", "nvme"), "ide": ("CkLie(2)", "ide"), "usb": ("CkLie(2)", "usb"), "busy": ("CkBusy", "ahci"), "time": ("CkTimes", "ahci"), "hz": ("CkHz", "ahci"), "virtio": ("CkVirtio", "ahci"),
         "halves": ("CkHalves", "ahci"), "pit": ("CkPit", "ahci"),
         "wild": (f"CkFlushes({ROUNDS})", "ahci"), "ended": ("CkEnded", "ahci"), "endednvme": ("CkEnded", "nvme")}

none_ms = []    # How long the saves of "none" took


def one(image, case, say):
    call, kind = CASES[case]
    folder = WORK / case
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw, port = folder / "disk.raw", folder / "serial.txt"
    (folder / "slow.c").write_text(SLOW)
    subprocess.run(["gcc", "-shared", "-fPIC", "-o", folder / "slow.so", folder / "slow.c"], check=True)
    guest = (GUEST if case == "virtio" else re.sub(r"U0 CkVirtio\(\).*?\n}\n", "", GUEST, flags=re.S)).replace("KIND", str(["ahci", "nvme", "ide", "usb"].index(kind))) + f"U0 DeVBox()\n{{\n  {call};\n}}\n"
    de.prepare(image, kind, raw, guest)
    shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "vars.fd")
    # The extra part runs before the disk is judged: see GUEST in disk_error_vm
    graph = {"driver": "raw", "node-name": "bad", "file": {"driver": "file", "filename": str(raw)}}
    machine = de.MACHINE[kind] + (",hpet=off" if case in ("pit", "wild") else ",hpet=on")
    log = (folder / "qemu.txt").open("wb")
    extra = []
    if case == "virtio":
        with (folder / "second.raw").open("wb") as f:
            f.truncate(64 << 20)
        extra = ["-drive", f"if=none,id=second,format=raw,file={folder}/second.raw", "-device", "virtio-blk-pci,drive=second"]
    p = subprocess.Popen(
        ["qemu-system-x86_64", "-name", f"clock-{case}", "-machine", machine, "-accel", "kvm", "-smp", "2", "-m", "2048",
         "-nic", "none", "-display", "none", "-monitor", "none", "-qmp", "stdio", "-serial", f"file:{port}",
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/vars.fd",
         "-blockdev", json.dumps(graph), *de.DEVICE[kind], *extra],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=log, text=True,
        env=dict(os.environ, LD_PRELOAD=str(folder / "slow.so"), FLUSH_LONG=str(folder / "long"), FLUSH_US="2300" if case == "wild" else
                 str(int(os.environ.get("FLUSH_MS", "20")) * 1000)))
    began, text, asked, stood = time.time(), "", False, 0

    def ask(command, **more):
        p.stdin.write(json.dumps({"execute": command, **({"arguments": more} if more else {})}) + "\n")
        p.stdin.flush()
        for line in p.stdout:
            got = json.loads(line)
            if "return" in got or "error" in got:
                return got.get("return")
        raise BrokenPipeError("QEMU is gone")
    try:
        json.loads(p.stdout.readline())
        ask("qmp_capabilities")
        while time.time() < began + 120 and "DISK|END" not in text and p.poll() is None:
            time.sleep(0.1)
            ask("query-status")
            text = port.read_text("latin-1") if port.exists() else ""
            if "LONG FLUSH PLEASE" in text and not asked:
                asked = True
                (folder / "long").touch()
            if f"STAND STILL {stood}" in text:      # First QEMU's own stop, in which its clock stands, then the whole process
                time.sleep(1)
                if stood:
                    p.send_signal(signal.SIGSTOP)
                    time.sleep(3)
                    p.send_signal(signal.SIGCONT)
                else:
                    ask("stop")
                    time.sleep(3)
                    ask("cont")
                stood += 1
        took = time.time() - began
        ask("human-monitor-command", **{"command-line": f"screendump {folder}/end.ppm"})
        ask("quit")
        p.wait(10)
    except (BrokenPipeError, subprocess.TimeoutExpired, ValueError) as x:
        say(False, f"{case}: {x!r}")
        took = time.time() - began
    finally:
        p.kill()
        p.wait()
        log.close()
    de.judge(text, folder / "end.ppm", case, True, took, say)
    got = de.answers(text)
    print(f"     {case}: " + ", ".join(f"{k} {v}" for k, v in got.items()))
    if "rounds" in got:
        say(got["rounds"] == got.get("rounds saved"), f"{case}: {got.get('rounds saved')} of {got['rounds']} files were saved")
        say("doesn't answer" not in text and "No answer" not in text, f"{case}: no disk was called silent")
    if call.startswith("CkLie"):
        say(got.get("long waits", 0) > 0, f"{case}: proof: {got.get('long waits')} waits took over 5 ms" + (
            f", and the clock was odd in them. The waiting task asked it {got.get('odd values given')} times (0: its waits don't need this clock)" if case != "none" else ""))
    if case == "none":
        none_ms.append(got.get("saves took ms", 0))
    if case in ("none", "back", "forward", "step"):
        ms, limit = got.get("saves took ms"), (none_ms[-1] if none_ms else 3000) + MUCH * 1000
        say(ms is not None and ms < limit, f"{case}: 30 saves took {(ms or 0) / 1000:.1f} s (less than {limit / 1000:.1f}). The longest "
            f"Busy() took {got.get('longest busy us')} us and was asked for {got.get('it was asked for us')}")
    if case == "busy":
        for name, us in (("one", 1), ("ten", 10), ("thousand", 1000)):
            a, b, c, d = (got.get(f"{name} {k} ns", 0) for k in ("least", "mean", "odd least", "odd most"))
            say(a >= us * 990, f"{case}: Busy({us}) with a good clock: at least {a / 1000:.2f} us, {b / 1000:.2f} on average")
            say(c >= us * 990 and 0 < d < us * 1000 + 5000000, f"{case}: Busy({us}) with one wrong reading: {c / 1000:.2f} to {d / 1000:.2f} us")
        say(0 < got.get("full step high ms", 0) < 10, f"{case}: Busy(1000) with a first reading 2^32 too high: {got.get('full step high ms')} ms")
    if case == "time":
        say(got.get("lies told", 0) >= 800, f"{case}: proof: {got.get('lies told')} wrong readings were given")
        say(stood == 2, f"{case}: proof: QEMU stood still {stood} times")
        for name, what in (("good", "a good clock"), ("lied", "wrong readings"), ("stopped", "3 s without interrupts"), ("still", "QEMU standing still")):
            say(got.get(f"{name} reads", 0) > 100 and got.get(f"{name} wrong") == 0 and got.get(f"{name} wrong there") == 0,
                f"{case}: {what}: tS was wrong {got.get(f'{name} wrong')} times here and {got.get(f'{name} wrong there')} times on the other processor in "
                f"{got.get(f'{name} reads')} reads, at worst by {got.get(f'{name} worst ms')} ms")
        print(f"     {case}: with a clock that reads quickly HPET() takes {got.get('chip ns')} ns, tS {got.get('time ns')} ns")
    if case == "hz":
        say(got.get("lies told", 0) >= 12, f"{case}: proof: {got.get('lies told')} of 24 measurements got a wrong reading")
        say(got.get("speeds wrong") == 0 and abs(got.get("good khz", 0) - got.get("known khz", 1)) * 200 < got.get("known khz", 1),
            f"{case}: {got.get('speeds wrong')} measurements were wrong, at worst by {got.get('worst millionths')} millionths ({got.get('good khz')} kHz)")
    if case == "virtio":
        say(got.get("virtio writes") == 4 and got.get("virtio flushes") == 4 and got.get("virtio dead") == 0,
            f"{case}: {got.get('virtio writes')} writes and {got.get('virtio flushes')} flushes of 4 went well, the disk is "
            + ("given up" if got.get("virtio dead") else "in use"))
    if case in ("back", "forward", "step", "nvme"):
        say(got.get("odd values given", 0) > 0, f"{case}: proof: the waiting task got {got.get('odd values given')} odd values")
    if case.startswith("ended"):
        say(got.get("was writing", 0) > 0 and got.get("ended in the middle") == 1 and "the ended task finished" not in got,
            f"{case}: proof: the task was ended after {got.get('ended after ms')} ms, with its flush still on its way")
    if case == "halves":
        say(got.get("times wrong at once", 0) > 0, f"{case}: proof: all 64 bits at once were wrong {got.get('times wrong at once')} times")
        say(got.get("halves") == 1 and got.get("times wrong") == 0 and got.get("reads", 0) > 1000 and got.get("edges that stood", 1000) < 200,
            f"{case}: HPET() was wrong {got.get('times wrong')} times in {got.get('reads')} reads. "
            f"The host let the made-up clock stand at {got.get('edges that stood')} of 1000 edges: wrong at {got.get('wrong in those')} of those")
    if case == "pit":
        say(got.get("no hpet") == 1, f"{case}: proof: this computer has no HPET")
        say(got.get("times back") == 0, f"{case}: the clock went back {got.get('times back')} times in {got.get('clock reads')} reads")
    raw.unlink()


def main():
    args = sys.argv[1:]
    if not args or any(c not in CASES for c in args[1:]):
        sys.exit(__doc__)
    lines = []

    def say(ok, text):
        lines.append(bool(ok))
        print("ok  " if ok else "FAIL", text, flush=True)
    for case in args[1:] or CASES:
        try:
            one(Path(args[0]).resolve(), case, say)
        except Exception as x:  # noqa: BLE001
            say(False, f"{case}: {x!r}")
        if case == "none" and not all(lines):
            print("     fails without any odd value, so the rest would prove nothing")
            break
    print("all passed" if all(lines) else f"{lines.count(False)} failed")
    return not all(lines)


if __name__ == "__main__":
    sys.exit(main())
