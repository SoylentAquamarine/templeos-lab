#!/usr/bin/env python3
"""Tasks that end, or get a Ctrl-Alt-C, at a bad moment: python3 -B tools/tests/kern_vm.py IMAGE [PART...]
Each part starts the image once in QEMU, with two processors, and a task in there does what once stopped the system:
filter    an input filter calls Exit, or is ended; then its window gets a key
breakread Ctrl-Alt-C while a task copies blocks from the disk cache, 150 times
killread  the same with Ctrl-Alt-X, 60 times
gap       no test: how long the first processor has its interrupts off while it reads from the cache
master    a task is ended while Adam works for it, and its memory is used again
dying     Ctrl-Alt-X while the window manager frees an ended task
count     a file write is over its time, and the task's task_end_cb throws
write     Ctrl-Alt-C while a file is saved, 150 times; then fsck.fat
spawn     Spawn without enough memory gives all back
nospawn   a task that calls Spawn without enough memory, and doesn't catch it, ends; the system goes on
notext    text without enough memory for an input filter: who sends it gets NULL
shortmem  when memory is short, ended tasks give theirs back sooner
spawncpu  as spawn, on the other processor
menu      Ctrl-Alt-C in a task that is computing with TASKf_BREAK_TO_SHIFT_ESC, as a menu does
menuwait  the same while it waits for a message
messages  one processor sends numbered messages, a task on the other reads them with GetMsg
popmsgs   the same, sent to a window while its pop-up waits for them
wakes     a task on the second processor lets Adam work, 20000 times
order     the one who waits for a job is asleep before the job can be seen
dead      a task ends while another is about to send it a message, or text
seth      a message to the second processor's own task; then that processor gets a job
family    children of one task start and end on both processors
negative  MAlloc with a negative size
stkgrow   an exception leaves a function that CallStkGrow called
heapend   the heap of an ended task no longer counts as one
longwait  a message, sent while a pop-up with thousands of parents falls asleep, and the timer comes in between
longbreak the same with Ctrl-Alt-C in a menu
popjob    a pop-up waits for a message while its parent has a job that it can't do itself
servant   a task ends before it has done the job that another one waits for, and while it does it
orphans   a task ends while the other processor gives it a child
lasttext  text for a window, sent just when its input filter has decided to end (three processors)
newfilter an old input filter ends when a new one is at work already
dyingap   tasks that end on the second processor give their memory back though no job comes there
gone      text, a message and a job for a task that is gone, and its memory says "locked" for ever
texts     both processors send text to one window: each text is run, and no filter stays
uncaught  an exception for no memory or a bad file, disk or text that nobody catches ends the task, and the log says so
uncaughtbad one that may mean damaged memory stops the system, as before (so this machine must stop)
uncaughtdoc the task holds its own text: it ends
uncaughtlock the task holds another task's text: the system must stop, or that window would wait for ever
diskerr   tasks that end by read and write errors: others can use that drive afterwards
openfile  tasks end in every way with files open for writing: fsck.fat finds no lost space, and no other file is touched
locks     Fix and Mem32DevAlloc don't keep their lock when memory is full
services  SSH, DiskWatch, the start's watchdog: an exception, and they go on. The log isn't filled
trial     a new screen size that nobody keeps goes back, however its question ends
soundes, soundhda, soundvio  an exception in a sound card's task: the sound goes on
ownspawn, ownjob, owntext  the first task of each processor (Adam, Seth) starts a task there, or waits for a job or text in its own queue
onebit    TaskExe doesn't touch the memory of a task that has just ended
crashplace the crash record is found again when the firmware's list of memory changed a little
The guest writes its results to QEMU's debug port: they come out also when no disk works any more.
"""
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
COMMON = r'''
U0 Say(U8 *fmt,...)
{
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv),*s;
  for (s=st;*s;s++) OutU8(0xE9,*s);
  OutU8(0xE9,'\n');
  Free(st);
}
U0 Check(Bool ok,U8 *what,I64 a=0,I64 b=0)
{
  U8 *st=MStrPrint(what,a,b);
  if (ok) Say("ok   %s",st);
  else Say("FAIL %s",st);
  Free(st);
}
I64 *KVar(U8 *name)
{
  CHashExport *e=HashFind(name,adam_task->hash_table,HTT_EXPORT_SYS_SYM);
  if (e) return e->val;
  return NULL;
}
//The other processor presses the keys: so they come in the middle of what the first one does
Bool g_stop=FALSE,g_arm=FALSE,g_dying=FALSE,g_off=FALSE;
I64 g_key=CTRL_ALT_C,g_wait=3000000;
I64 Presser(U8 *)
{
  I64 t,seed=GetTSC;
  while (!g_stop) {
    if (g_arm) {
      if (g_dying)
	while (!Bt(&cpu_structs[0].cpu_flags,CPUf_DYING_TASK_QUE) && g_arm) PAUSE
      else {
	seed=seed*6364136223846793005+1442695040888963407;
	t=GetTSC+(seed>>33&0x7FFFFFFF)%g_wait;
	while (GetTSC<t) PAUSE
      }
      if (g_arm) LBts(sys_ctrl_alt_flags,g_key);
      g_arm=FALSE;
    }
    PAUSE
  }
  g_off=TRUE;
  return 0;
}
CTask *FreeAgain(CTask *t)
{//Wait until an ended task's memory was given back
  while (TaskValidate(t)) Sleep(1);
  Sleep(700);
  return t;
}
'''
PARTS = {}
PARTS["filter"] = (60, r'''
U0 Main()
{
  I64 i;
  CTask *t,*f;
  for (i=0;i<2;i++) {
    t=User;
    TaskWait(t);
    Sleep(500);
    if (!i) {
      Say("an input filter calls Exit");
      XTalkStr(t,"Exit;");
    } else {
      Say("an input filter is ended");
      XTalkStr(t,"while (TRUE) Sleep(10);");
      Sleep(500);
      f=t->next_input_filter_task;
      Check(f!=t,"there is a filter");
      Kill(f);
    }
    Sleep(500);
    Check(t->next_input_filter_task==t,"the filter is gone");
    Say("now a key");
    PostMsg(t,MSG_KEY_DOWN,' ',0);
    Check(TRUE,"the system goes on");
    XTalk(t,"OutU8(0xE9,'K');\n");
    Sleep(1500);
    Say("  (a K: the window took text)");
    Check(!Bt(&t->task_flags,TASKf_FILTER_INPUT),"no filter is expected");
    Kill(t);
  }
}
''')
READER = r'''
I64 g_reads=0,g_breaks=0;
Bool g_in=FALSE;
CDrv *g_dv;
U8 *g_buf;
I64 g_blk;
U0 Reader(I64)
{
  Fs->win_inhibit=WIG_USER_TASK_DFT;
  while (!g_stop)
    try {
      while (!g_stop) {
	g_in=TRUE;
	BlkRead(g_dv,g_buf,g_blk,8192);
	g_reads++;
      }
    } catch {
      g_in=FALSE;
      g_breaks++;
      Fs->catch_except=TRUE;
    }
}
Bool Stuck()
{//Nobody holds it for 300 ms
  I64 i;
  for (i=0;i<30;i++) {
    if (!Bt(&sys_semas[SEMA_DSK_CACHE],0)) return FALSE;
    Sleep(10);
  }
  return TRUE;
}
U0 ReadInit()
{
  g_dv=Let2Drv('C');
  g_blk=g_dv->drv_offset;
  g_buf=MAlloc(8192*BLK_SIZE);
  BlkRead(g_dv,g_buf,g_blk,8192);
}
Bool CacheWhole()
{//Every block once in the list, both ways
  CCacheBlk *c=blkdev.cache_ctrl->next_lru;
  I64 n=0,m=blkdev.cache_size/BLK_SIZE;
  while (c!=blkdev.cache_ctrl && n<=m) {
    if (c->next_lru->last_lru!=c || c->next_hash->last_hash!=c) return FALSE;
    n++;
    c=c->next_lru;
  }
  return n==m;
}
'''
PARTS["breakread"] = (150, READER + r'''
U0 Main()
{
  I64 i,b,r,end;
  CTask *t;
  ReadInit;
  t=Spawn(&Reader,NULL,"Reader");
  JobQue(&Presser,NULL,1);
  for (i=0;i<150;i++) {
    r=g_reads;
    while (g_reads<r+2) Sleep(1);
    sys_focus_task=t;
    b=g_breaks;
    g_arm=TRUE;
    end=cnts.jiffies+2000;
    while (g_breaks==b && cnts.jiffies<end) Sleep(1);
    if (Stuck) {
      Check(FALSE,"the disk cache stays locked after Ctrl-Alt-C number %d",i+1);
      return;
    }
    if (g_breaks==b) {
      Check(FALSE,"Ctrl-Alt-C number %d did nothing",i+1);
      return;
    }
  }
  Check(TRUE,"%d times Ctrl-Alt-C, %d reads",g_breaks,g_reads);
  g_stop=TRUE;
  FreeAgain(t);
  Check(CacheWhole,"the cache's lists are whole");
  Check(BlkRead(g_dv,g_buf,g_blk,8192),"the disk can be read");
}
''')
PARTS["killread"] = (150, READER + r'''
U0 Main()
{
  I64 i,r;
  CTask *t;
  ReadInit;
  g_key=CTRL_ALT_X;
  JobQue(&Presser,NULL,1);
  for (i=0;i<60;i++) {
    t=Spawn(&Reader,NULL,"Reader");
    r=g_reads;
    while (g_reads<r+2) Sleep(1);
    sys_focus_task=t;
    g_arm=TRUE;
    while (TaskValidate(t)) Sleep(1);
    if (Stuck) {
      Check(FALSE,"the disk cache stays locked after Ctrl-Alt-X number %d",i+1);
      return;
    }
  }
  Check(TRUE,"%d times Ctrl-Alt-X, %d reads",i,g_reads);
  Check(CacheWhole,"the cache's lists are whole");
  Check(BlkRead(g_dv,g_buf,g_blk,8192),"the disk can be read");
}
''')
PARTS["gap"] = (90, READER + r'''
I64 g_h[2048],g_max;
I64 Watch(U8 *)
{//The first processor's timer counts cnts.jiffies. Longer than a tick between two: it had its interrupts off
  I64 j,t,t0,us;
  while (!g_stop) {
    j=cnts.jiffies;
    while (cnts.jiffies==j) PAUSE
    t0=GetTSC;
    j=cnts.jiffies;
    while (cnts.jiffies==j) PAUSE
    t=GetTSC;
    us=(t-t0)*1000000/cnts.time_stamp_freq;
    if (us>g_max) g_max=us;
    g_h[MinI64(us/10,2047)]++;
  }
  g_off=TRUE;
  return 0;
}
I64 g_hold=0,g_holds=0;
Bool g_hstop=FALSE;
I64 Hold(U8 *)
{//How long the cache's lock is held: in there the first processor's interrupts are off
  I64 t;
  while (!g_hstop) {
    while (!Bt(&sys_semas[SEMA_DSK_CACHE],0) && !g_hstop);
    t=GetTSC;
    while (Bt(&sys_semas[SEMA_DSK_CACHE],0) && !g_hstop);
    t=(GetTSC-t)*1000000/cnts.time_stamp_freq;
    if (t>g_hold) g_hold=t;
    g_h[MinI64(t,2047)]++;
    g_holds++;
  }
  return 0;
}
U0 HoldSay(U8 *what)
{
  I64 i,n=0;
  for (i=2047;i>0 && n+g_h[i]<=g_holds/1000;i--) n+=g_h[i];
  Say("%s: the lock was seen held %d times, 999 of 1000 for %d us or less, longest %d us",what,g_holds,i,g_hold);
  MemSet(g_h,0,sizeof(g_h));
  g_hold=g_holds=0;
}
U0 Look(U8 *what)
{
  I64 i,n=0,all=0;
  for (i=0;i<2048;i++) all+=g_h[i];
  for (i=2047;i>0 && n+g_h[i]<=all/1000;i--) n+=g_h[i];
  Say("%s: %d ticks, 999 of 1000 below %d us, longest %d us",what,all,(i+1)*10,g_max);
  MemSet(g_h,0,sizeof(g_h));
  g_max=0;
}
U0 Main()
{
  I64 i,t0,n;
  ReadInit;
  JobQue(&Watch,NULL,1);
  Sleep(100);
  Look("start");
  Sleep(8000);
  Look("idle");
  t0=cnts.jiffies;
  n=0;
  while (cnts.jiffies<t0+8000) {
    BlkRead(g_dv,g_buf,g_blk,8192);
    n++;
  }
  Look("reading 4 MB from the cache");
  Say("%d MB/s",n*4/8);
  t0=cnts.jiffies;
  for (i=0;i<20;i++) {
    BlkRead(g_dv,g_buf,g_blk,8192);
    DskCacheInvalidate(g_dv);
  }
  Look("emptying the cache");
  Say("%d ms each, with reading it again; %d blocks",(cnts.jiffies-t0)/20,blkdev.cache_size/BLK_SIZE);
  g_stop=TRUE;
  Sleep(50);
  MemSet(g_h,0,sizeof(g_h));
  JobQue(&Hold,NULL,1);
  for (i=0;i<1000;i++) BlkRead(g_dv,g_buf,g_blk,8192);
  HoldSay("reading");
  for (i=0;i<20;i++) {
    DskCacheInvalidate(g_dv);
    BlkRead(g_dv,g_buf,g_blk,8192);
  }
  HoldSay("emptying and filling");
  g_hstop=TRUE;
  Check(TRUE,"measured");
}
''')
PARTS["master"] = (90, r'''
U0 Asks(I64)
{
  Adam("Sleep(2500);");
}
U0 Main()
{
  I64 i,j,bad=0,n=600,at=-1;
  U8 **b=CAlloc(n*8);
  CJob *job;
  CTask *t=Spawn(&Asks,NULL,"Asks");
  Sleep(300);
  Kill(t);
  FreeAgain(t);
  for (i=0;i<n;i++) {
    b[i]=MAlloc(sizeof(CTask),adam_task->code_heap);
    MemSet(b[i],0xFF,sizeof(CTask));
    if (b[i]<=t && t<b[i]+sizeof(CTask)) at=i;
  }
  Check(at>=0,"the ended task's memory is used again, block %d",at);
  Say("Adam's job ends now");
  Sleep(2500);
  for (i=0;i<n;i++)
    for (j=0;j<sizeof(CTask);j++)
      if (b[i][j]!=0xFF) bad++;
  Check(!bad,"%d bytes of it were changed",bad);
  job=TaskExe(adam_task,Fs,"1;",0);
  for (i=0;i<300 && !Bt(&job->flags,JOBf_DONE);i++) Sleep(10);
  Check(Bt(&job->flags,JOBf_DONE),"Adam takes jobs");
}
''')
PARTS["dying"] = (150, r'''
U0 Big(I64)
{
  I64 i;
  for (i=0;i<40000;i++) MAlloc(1100);
  while (TRUE) Sleep(1000);
}
U0 Small(I64)
{
  Fs->win_inhibit=WIG_USER_TASK_DFT;
  while (TRUE) Sleep(1);
}
U0 Main()
{
  I64 i,hit=0;
  CTask *a,*b;
  g_key=CTRL_ALT_X;
  g_dying=TRUE;
  JobQue(&Presser,NULL,1);
  for (i=0;i<40;i++) {
    a=Spawn(&Big,NULL,"Big");
    b=Spawn(&Small,NULL,"Small");
    Sleep(150);
    sys_focus_task=b;
    Kill(a);
    Sleep(100);
    g_arm=TRUE;
    Sleep(700);
    if (TaskValidate(b)) {
      g_arm=FALSE;
      Kill(b);
    } else
      hit++;
    Say("  round %d, %d of them by the key",i+1,hit);
  }
  Check(hit>0,"%d of %d times the key came while ended tasks were freed",hit,i);
}
''')
PARTS["count"] = (90, r'''
I64 *g_writes;
I64 g_left=1,g_threw=0;
U0 EndCB()
{
  throw;
}
U0 Writer(I64)
{
  U8 *buf=CAlloc(0x800000);
  Fs->task_end_cb=&EndCB;
  try
    FileWrite("::/Home/LONG.BIN",buf,0x800000);
  catch {
    g_threw++;
    Fs->catch_except=TRUE;
  }
  g_left=Fs->fs_wr;
}
U0 Main()
{
  CTask *t;
  g_writes=KVar("fs_writes");
  Check(g_writes!=NULL,"the kernel counts writes");
  Sleep(3000);
  t=Spawn(&Writer,NULL,"Writer");
  while (t->fs_wr<1) Yield;
  Sleep(5);
  t->fs_wr_end=1;	//Its 5 seconds are over
  LBts(&t->task_flags,TASKf_KILL_TASK);
  FreeAgain(t);
  Check(g_threw==1,"its callback threw inside the write");
  Check(!g_left,"the task's count is %d",g_left);
  Sleep(2000);
  Check(!*g_writes,"the count of all is %d",*g_writes);
}
''')
PARTS["write"] = (600, r'''
I64 g_n=0,g_done=0,g_breaks=0,g_bad=0,g_size=0x200000;
Bool g_go=FALSE;
U0 Saver(I64)
{
  I64 i,size;
  U8 *buf=MAlloc(g_size),*b;
  Fs->win_inhibit=WIG_USER_TASK_DFT;
  while (!g_stop) {
    while (!g_go && !g_stop) Sleep(1);
    if (!g_stop) {
      g_n++;
      MemSet(buf,g_n,g_size);
      try {
	g_arm=TRUE;
	FileWrite("::/Home/SAVE.BIN",buf,g_size);
	while (g_arm) Sleep(1);	//It came after the write
	Sleep(20);
      } catch {
	g_breaks++;
	Fs->catch_except=TRUE;
      }
      BreakLock;
      b=FileRead("::/Home/SAVE.BIN",&size);
      i=0;
      if (b && size==g_size) for (;i<g_size && b[i]==g_n&255;i++);
      if (i<g_size) g_bad++;
      Free(b);
      LBtr(&Fs->task_flags,TASKf_PENDING_BREAK);
      LBtr(&Fs->task_flags,TASKf_BREAK_LOCKED);
      g_go=FALSE;
      g_done++;
    }
  }
}
U0 Main()
{
  I64 i;
  CTask *t=Spawn(&Saver,NULL,"Saver");
  g_wait=cnts.time_stamp_freq/@PART@;
  JobQue(&Presser,NULL,1);
  for (i=0;i<150;i++) {
    sys_focus_task=t;
    g_go=TRUE;
    while (g_done<=i) Sleep(1);
  }
  g_stop=TRUE;
  Check(g_breaks>100,"%d of %d writes got a Ctrl-Alt-C",g_breaks,i);
  Check(!g_bad,"%d of them didn't save the file",g_bad);
  Sleep(1000);
}
'''.replace("@PART@", "10"))
SPAWN = r'''
U0 Nothing(I64)
{
}
U0 Fill()
{//Everything but the reserve and a little
  I64 size=0x1000000;
  Bool more;
  while (size>=0x20000) {
    more=TRUE;
    while (more)
      try
	MAlloc(size);
      catch {
	more=FALSE;
	Fs->catch_except=TRUE;
      }
    size>>=1;
  }
}
I64 Tries(I64 n,I64 cpu)
{
  I64 i,res=0;
  for (i=0;i<n;i++)
    try
      Spawn(&Nothing,NULL,"Nothing",cpu);
    catch {
      if (Fs->except_ch=='OutMem') res++;
      Fs->catch_except=TRUE;
    }
  return res;
}
'''
PARTS["spawn"] = (90, SPAWN + r'''
U0 Main()
{
  I64 used,n;
  Fill;
  Tries(5,-1);
  used=sys_code_bp->used_u8s;
  n=Tries(300,-1);
  used=sys_code_bp->used_u8s-used;
  Check(n==300,"%d of 300 were refused",n);
  Check(used<0x8000,"%d KB more in use than before",used/1024);
  Say("END");	//There is no memory to compile the next line
}
''')
PARTS["spawncpu"] = (60, SPAWN + r'''
U0 Main()
{
  I64 n;
  Fill;
  Say("now on the other processor");
  n=Tries(20,1);
  Check(n==20,"%d of 20 were refused, and the one who asked was told",n);
  Say("END");
}
''')
PARTS["nospawn"] = (60, SPAWN + r'''
Bool g_go=FALSE,g_after=FALSE;
U0 Bare(I64)
{
  while (!g_go) Sleep(1);
  Spawn(&Nothing,NULL,"Nothing");
  g_after=TRUE;
}
U0 Main()
{
  CTask *t=Spawn(&Bare,NULL,"Bare");
  Fill;
  Say("now Spawn in a task that doesn't catch it");
  g_go=TRUE;
  Sleep(1000);
  Check(!g_after,"it was refused");
  Check(!TaskValidate(t),"that task has ended, and the system goes on");
  Say("END");
}
''')
PARTS["notext"] = (60, SPAWN + r'''
Bool g_go=FALSE,g_after=FALSE;
CJob *g_res=1;
CTask *g_win;
U0 Window(I64)
{
  while (TRUE) Sleep(1000);
}
U0 Bare(I64)
{
  while (!g_go) Sleep(1);
  g_res=TaskText(g_win,NULL,"1;",0);
  g_after=TRUE;
  while (TRUE) Sleep(1000);
}
U0 Main()
{
  CTask *t;
  g_win=Spawn(&Window,NULL,"Window");
  t=Spawn(&Bare,NULL,"Bare");
  Fill;
  Say("now text");
  g_go=TRUE;
  Sleep(1000);
  Check(g_after && TaskValidate(t),"the one who sent it goes on");
  Check(!g_res,"and was told");
  Check(g_win->next_input_filter_task==g_win,"the window is as before");
  Say("END");
}
''')
PARTS["shortmem"] = (60, SPAWN + r'''
U0 Main()
{
  U8 *room=MAlloc(0x400000);	//For about 12 tasks. 40 of them end in the time they keep their memory
  I64 i,n=0;
  Fill;
  Free(room);
  for (i=0;i<300;i++) {
    n+=Tries(1,-1);
    Sleep(5);
  }
  Check(!n,"%d of 300 tasks were refused",n);
  Say("END");
}
''')
PARTS["menu"] = (60, r'''
I64 g_sum=0,g_esc=0,g_code=0;
U0 Busy3(I64)
{
  I64 i,sum=0,end,a,b,c;
  Fs->win_inhibit=WIG_USER_TASK_DFT;
  LBts(&Fs->task_flags,TASKf_BREAK_TO_SHIFT_ESC);
  end=cnts.jiffies+1500;
  i=0;
  sys_focus_task=Fs;	//Here: nobody else runs on this processor until it is done
  g_arm=TRUE;
  while (cnts.jiffies<end) {
    sum+=i*i^sum>>3;
    i++;
  }
  for (c=0;c<i;c++) sum-=c;	//Registers in use
  g_sum=i;
  while ((c=ScanMsg(&a,&b,~1))) {
    g_code=c;
    if (c==MSG_KEY_DOWN && a==CH_SHIFT_ESC) g_esc++;
  }
}
U0 Main()
{
  I64 i;
  CTask *t;
  JobQue(&Presser,NULL,1);
  for (i=0;i<5;i++) {
    g_sum=g_esc=0;
    t=Spawn(&Busy3,NULL,"Menu");
    Say("  number %d begins",i+1);
    Sleep(2500);
    Check(!TaskValidate(t),"number %d: the task ended by itself",i+1);
    Check(g_sum>0,"number %d: it computed to its end",i+1);
    Check(g_esc==1,"number %d: %d times Shift-Esc",i+1,g_esc);
  }
}
''')
PARTS["menuwait"] = (60, r'''
I64 g_esc=0;
U0 Waits(I64)
{
  I64 a,b,c;
  Fs->win_inhibit=WIG_USER_TASK_DFT;
  LBts(&Fs->task_flags,TASKf_BREAK_TO_SHIFT_ESC);
  c=GetMsg(&a,&b,1<<MSG_KEY_DOWN);
  if (a==CH_SHIFT_ESC) g_esc=1;
}
U0 Main()
{
  CTask *t=Spawn(&Waits,NULL,"Menu");
  Sleep(300);
  sys_focus_task=t;
  LBts(sys_ctrl_alt_flags,CTRL_ALT_C);
  Sleep(1000);
  Check(g_esc,"a menu that waits gets Shift-Esc at once");
}
''')
MESSAGES = r'''
#define MSGS	200000
I64 g_sent=0,g_got=0,g_lost=0,g_late=0,g_order=0,g_flags=0;
Bool g_all=FALSE;
CTask *g_to,*g_sleeps;
I64 Sender(U8 *)
{//Half of them one at a time, each at another moment after the last one was read: then the reader is just
//going to sleep. The others in bursts
  I64 i,t,seed=GetTSC;
  for (i=1;i<=MSGS && !g_stop;i++) {
    TaskMsg(g_to,NULL,MSG_CMD,i,0,g_flags);
    g_sent=i;
    if (i&1024)
      while (i-g_got>200 && !g_stop) PAUSE
    else {
      t=GetTSC+cnts.time_stamp_freq;
      while (g_got<i && !g_stop) {
	PAUSE
	if (GetTSC>t) {
	  if (LBtr(&g_sleeps->task_flags,TASKf_AWAITING_MSG)) g_lost++;	//It sleeps, and its message waits
	  else g_late++;	//It only didn't get the processor: a slow computer
	  t=GetTSC+cnts.time_stamp_freq;
	}
      }
      seed=seed*6364136223846793005+1442695040888963407;
      t=GetTSC+(seed>>33&0x7FFFFFFF)%4000;
      while (GetTSC<t) PAUSE
    }
  }
  g_all=TRUE;
  return 0;
}
U0 Reads(I64)
{
  I64 a,b;
  while (g_got<MSGS) {
    GetMsg(&a,&b,1<<MSG_CMD);
    if (a!=g_got+1) g_order++;
    g_got=a;
  }
  while (TRUE) Sleep(1000);
}
U0 Watch()
{
  I64 i,old=-1,same=0;
  JobQue(&Sender,NULL,1);
  for (i=0;i<280 && g_got<MSGS && same<12;i++) {//A busy computer may take long. Only a count that stands still is wrong
    Sleep(1000);
    if (g_got==old) same++;
    else same=0;
    old=g_got;
    if (i%10==9) Say("  %d read",g_got);
  }
  g_stop=TRUE;
  Check(same<12,"the count never stood still: %d of %d messages were read",g_got,MSGS);
  if (g_got<MSGS && same<12) Say("  this computer was too busy for the rest");
  Check(!g_order,"%d were missing or not in order",g_order);
  Check(!g_lost,"%d times the reader slept while a message waited",g_lost);
  if (g_late) Say("  %d times it was awake, but took more than a second",g_late);
}
'''
PARTS["messages"] = (340, MESSAGES + r'''
U0 Main()
{
  g_to=g_sleeps=Spawn(&Reads,NULL,"Reads");
  Sleep(200);
  Watch;
}
''')
PARTS["popmsgs"] = (340, MESSAGES + r'''
U0 Parent(I64)
{
  while (TRUE) Sleep(1000);
}
U0 Main()
{
  g_to=Spawn(&Parent,NULL,"Parent");
  g_sleeps=Spawn(&Reads,NULL,"Reads",,g_to);
  g_to->popup_task=g_sleeps;
  LBts(&g_to->task_flags,TASKf_FILTER_INPUT);	//With these two the window itself gets them
  g_flags=1<<JOBf_DONT_FILTER;
  Sleep(200);
  Watch;
}
''')
PARTS["wakes"] = (130, r'''
#define WAKES	20000
I64 g_n=0,g_i=0,g_end=FALSE;
U0 Asks(I64)
{
  I64 i,t,seed=GetTSC;
  for (i=0;i<WAKES && !g_stop;i++) {
    Adam("(*%d(I64 *))++;",&g_n);
    g_i++;
    seed=seed*6364136223846793005+1442695040888963407;
    t=GetTSC+(seed>>33&0x7FFFFFFF)%20000;
    while (GetTSC<t) PAUSE
  }
  g_end=TRUE;
}
U0 Main()
{
  I64 i,old=-1,same=0,adam=0,master=0;
  CTask *t=Spawn(&Asks,NULL,"Asks",1);
  for (i=0;i<1100 && !g_end;i++) {
    Sleep(100);
    if (g_i!=old) same=0;
    else if (++same==20) {//Two seconds
      same=0;
      if (adam_task->srv_ctrl.next_waiting!=&adam_task->srv_ctrl) {
	adam++;
	LBtr(&adam_task->task_flags,TASKf_AWAITING_MSG);
      } else if (Bt(&t->task_flags,TASKf_SUSPENDED)) {
	master++;
	Suspend(t,FALSE);
      }
    }
    old=g_i;
    if (i%100==99) Say("  %d done",g_i);
  }
  g_stop=TRUE;
  Check(g_i==WAKES && g_n==WAKES,"%d asked, Adam did %d",g_i,g_n);
  Check(!adam,"%d times Adam slept while a job waited",adam);
  Check(!master,"%d times the one who asked wasn't woken",master);
}
''')
PARTS["order"] = (60, r'''
#define ORDERS	20000
I64 g_early=0,g_seen=0;
Bool g_go=FALSE;
CTask *g_srv,*g_master;
U0 Servant(I64)
{//Takes a job only when the other processor has looked
  while (TRUE) {
    if (g_go) {
      JobsHndlr(GetRFlags);
      g_go=FALSE;
    }
    Yield;
  }
}
I64 Looks(U8 *)
{
  CJobCtrl *c=&g_srv->srv_ctrl;
  while (!g_stop) {
    while (c->next_waiting==c && !g_stop) PAUSE
    if (!g_stop) {
      if (!Bt(&g_master->task_flags,TASKf_SUSPENDED)) g_early++;
      g_seen++;
      g_go=TRUE;
      while (g_go && !g_stop) PAUSE
    }
  }
  return 0;
}
U0 Main()
{
  I64 i;
  g_master=Fs;
  g_srv=Spawn(&Servant,NULL,"Servant");
  Sleep(100);
  JobQue(&Looks,NULL,1);
  for (i=0;i<ORDERS;i++)
    TaskExe(g_srv,Fs,"",1<<JOBf_WAKE_MASTER|1<<JOBf_FREE_ON_COMPLETE);
  Check(g_seen>=ORDERS,"%d jobs of %d seen",g_seen,ORDERS);
  Check(!g_early,"%d of them while the one who waits wasn't asleep yet",g_early);
}
''')
PARTS["dead"] = (60, r'''
Bool g_held=FALSE;
CTask *g_t;
U0 Sleeps(I64)
{
  while (TRUE) Sleep(10);
}
I64 Ends(U8 *)
{//What TaskEnd does on another processor: with the lock, the signature goes
  while (LBts(&g_t->srv_ctrl.flags,JOBCf_LOCKED)) PAUSE
  g_held=TRUE;
  Busy(200000);
  g_t->task_signature=0;
  LBtr(&g_t->srv_ctrl.flags,JOBCf_LOCKED);
  return 0;
}
U0 Try(U8 *what,CTask *srv,CTask *t,Bool text)
{
  CJob *j;
  g_t=t;
  g_held=FALSE;
  JobQue(&Ends,NULL,1);
  while (!g_held) PAUSE
  if (text) j=TaskText(srv,NULL,";",0);
  else j=TaskMsg(srv,NULL,MSG_CMD,1,2,0);
  Say("%s",what);
  Check(!t->task_signature,"it ended in between");
  Check(!j,"nothing was sent");
  Check(!Bt(&t->srv_ctrl.flags,JOBCf_LOCKED),"its lock is free");
  LBtr(&t->srv_ctrl.flags,JOBCf_LOCKED);
  t->task_signature=TASK_SIGNATURE_VAL;
}
U0 Main()
{
  CTask *t=Spawn(&Sleeps,NULL,"Sleeps"),*w;
  Sleep(100);
  Try("a message",t,t,FALSE);
  w=User;
  TaskWait(w);
  XTalkStr(w,"while (TRUE) Sleep(10);");
  Sleep(500);
  Check(w->next_input_filter_task!=w,"there is a filter");
  Try("text",w,w->next_input_filter_task,TRUE);
}
''')
PARTS["seth"] = (60, r'''
I64 g_n=0;
I64 Inc(U8 *)
{
  g_n++;
  return 0;
}
U0 Main()
{
  I64 i;
  CTask *seth=cpu_structs[1].seth_task;
  JobQue(&Inc,NULL,1);
  Sleep(300);
  Check(g_n==1,"the second processor takes jobs");
  TaskMsg(seth,NULL,MSG_CMD,1,2,0);
  Sleep(300);
  for (i=0;i<5;i++) JobQue(&Inc,NULL,1);
  Sleep(1500);
  Check(g_n==6,"after a message to its task it did %d of 5",g_n-1);
}
''')
PARTS["family"] = (150, r'''
#define KIDS	12000
CTask *g_parent;
I64 g_born=0,g_ended=0,g_makers=0;
U0 Parent(I64)
{
  while (TRUE) Sleep(1000);
}
U0 Child(I64)
{
  lock g_ended++;
}
U0 Maker(I64)
{//They start and end on the processor it runs on
  I64 i;
  for (i=1;i<=KIDS && !g_stop;i++) {
    Spawn(&Child,NULL,"Child",,g_parent,0x1000);
    lock g_born++;
    if (i&7) Yield;
    if (!(i%100)) Sleep(250);	//Ended tasks keep their memory for a while
  }
  lock g_makers++;
}
U0 Main()
{
  I64 i,n=0,m=0;
  CTask *t,*head;
  g_parent=Spawn(&Parent,NULL,"Parent");
  Spawn(&Maker,NULL,"Maker",0);
  Spawn(&Maker,NULL,"Maker",1);
  for (i=0;i<100 && g_makers<2;i++) {
    Sleep(1000);
    if (i%10==9) Say("  %d started, %d ended",g_born,g_ended);
  }
  g_stop=TRUE;
  Sleep(2000);
  Check(g_makers==2 && g_born==g_ended,"%d started, %d ended",g_born,g_ended);
  head=(&g_parent->next_child_task)(U8 *)-offset(CTask.next_sibling_task);
  for (t=head->next_sibling_task;t!=head && n<1000;t=t->next_sibling_task) n++;
  for (t=head->last_sibling_task;t!=head && m<1000;t=t->last_sibling_task) m++;
  Check(!n && !m,"the parent's list is empty: %d, backwards %d",n,m);
}
''')
PARTS["negative"] = (60, r'''
U0 Try(I64 size,I64 align=0)
{
  Bool threw=FALSE;
  U8 *p=NULL;
  I64 msize=0;
  try {
    if (align) p=MAllocAligned(size,align);
    else p=MAlloc(size);
  } catch {
    threw=Fs->except_ch=='OutMem';
    Fs->catch_except=TRUE;
  }
  if (p) {
    msize=MSize(p);
    Free(p);
  }
  if (align) Check(threw,"MAllocAligned of %d is refused (%d bytes)",size,msize);
  else Check(threw,"MAlloc of %d is refused (%d bytes)",size,msize);
}
U0 Main()
{
  U8 *p;
  I64 i,used;
  p=MAlloc(8);
  used=Fs->data_heap->used_u8s;
  Try(-1); Try(-8); Try(-23); Try(-24); Try(-500); Try(-600); Try(-100000); Try(I64_MIN); Try(I64_MIN+100);
  Try(-1,16); Try(-500,4096); Try(I64_MIN,16); Try(I64_MAX,16);
  Check((GetRFlags>>RFLAGf_INT)&1,"interrupts are on");
  Check(Fs->data_heap->used_u8s==used,"no memory is missing");
  Free(p);
  for (i=0;i<2000;i+=7) {
    p=CAlloc(i);
    if (MSize(p)<i) Check(FALSE,"%d bytes asked, %d given",i,MSize(p));
    Free(p);
  }
  Check(TRUE,"MAlloc of 0 to 2000 works");
}
''')
PARTS["stkgrow"] = (60, r'''
I64 g_in=0;
I64 Deep(I64 n)
{
  g_in++;
  if (n) return 1+CallStkGrow(0x10000000,0x100000,&Deep,n-1);
  throw('Deep',TRUE);
  return 0;
}
I64 Inner(I64 n)
{//Catches on a grown stack, and goes on there
  CTaskStk *stk=Fs->stk;
  try
    CallStkGrow(0x10000000,0x100000,&Deep,n);
  catch
    Fs->catch_except=TRUE;
  return Fs->stk==stk;
}
I64 Passes(I64 n)
{//Doesn't catch: on to the next one
  try
    CallStkGrow(0x10000000,0x100000,&Deep,n);
  catch
    g_in++;
  return 0;
}
U0 Main()
{
  I64 i,used,ok=0;
  CTaskStk *stk=Fs->stk;
  Check(CallStkGrow(0x10000000,0x100000,&Inner,2)==1,"a catch on a grown stack keeps that one");
  Check(Fs->stk==stk,"after it the old stack counts again");
  used=Fs->data_heap->used_u8s;
  for (i=0;i<50;i++)
    try
      CallStkGrow(0x10000000,0x100000,&Deep,i%3);
    catch {
      Fs->catch_except=TRUE;
      ok++;
    }
  Check(ok==50,"%d of 50 exceptions caught",ok);
  Check(Fs->stk==stk,"Fs->stk is the task's own again");
  Check(0<UnusedStk<stk->stk_size,"UnusedStk is %d",UnusedStk);
  Check(Fs->data_heap->used_u8s-used<0x10000,"%d bytes are missing",Fs->data_heap->used_u8s-used);
  used=Fs->data_heap->used_u8s;
  try
    CallStkGrow(0x10000000,0x100000,&Passes,1);
  catch
    Fs->catch_except=TRUE;
  Check(Fs->stk==stk,"also when a catch in between passes it on");
  Check(Fs->data_heap->used_u8s-used<0x10000,"%d bytes are missing",Fs->data_heap->used_u8s-used);
  while (Fs->stk!=stk) Fs->stk=Fs->stk->next_stk;
}
''')
PARTS["heapend"] = (60, r'''
U0 Main()
{
  I64 sig;
  CHeapCtrl *hc=HeapCtrlInit(,Fs,Fs->data_heap->bp);
  MAlloc(100,hc);
  MAlloc(100000,hc);
  Check(hc->hc_signature==HEAP_CTRL_SIGNATURE_VAL,"a heap has its mark");
  PUSHFD
  CLI
  HeapCtrlDel(hc);
  sig=hc->hc_signature;
  POPFD
  Check(sig!=HEAP_CTRL_SIGNATURE_VAL,"after its end it has none");
}
''')
LONG = r'''
#define LINKS	15000
CTask *g_fakes,*g_root,*g_reader,*g_real;
I64 g_got=0,g_lost=0,g_sent=0;
U0 Chain()
{//Pop-up over pop-up: GetMsg looks at all of them. So falling asleep takes longer than from one tick to the next
  I64 i;
  CTask *t;
  g_fakes=ACAlloc(LINKS*sizeof(CTask));
  for (i=0;i<LINKS;i++) {
    t=&g_fakes[i];
    t->addr=t;
    t->task_signature=TASK_SIGNATURE_VAL;
    t->next_input_filter_task=t->last_input_filter_task=t;
    QueInit(&t->srv_ctrl.next_waiting);
    QueInit(&t->srv_ctrl.next_done);
    if (i) {
      t->popup_task=&g_fakes[i-1];
      g_fakes[i-1].parent_task=t;
    }
  }
  g_root=&g_fakes[LINKS-1];
  LBts(&g_root->task_flags,TASKf_FILTER_INPUT);
}
U0 Join()
{
  g_reader=Fs;
  g_real=Fs->parent_task;
  g_fakes[0].popup_task=Fs;
  Fs->parent_task=&g_fakes[0];
}
U0 Leave()
{
  Fs->parent_task=g_real;
}
U0 Result(I64 n,U8 *what)
{
  I64 i;
  for (i=0;i<100 && !g_stop;i++) Sleep(1000);
  Say("  %d of %d %s",g_got,n,what);
  Check(g_got==n && !g_lost,"%d times it slept beside one",g_lost);
}
'''
PARTS["longwait"] = (130, LONG + r'''
#define LONGS	3000
U0 Send(I64 i)
{//As TaskMsg. But that looks for the sleeper along the whole chain, and comes to it only when all is over
  CJob *j=ACAlloc(sizeof(CJob));
  CJobCtrl *c=&g_root->srv_ctrl;
  j->job_code=JOBT_MSG;
  j->msg_code=MSG_CMD;
  j->aux1=i;
  j->ctrl=c;
  PUSHFD
  CLI
  while (LBts(&c->flags,JOBCf_LOCKED)) PAUSE
  QueIns(j,c->last_waiting);
  LBtr(&g_reader->task_flags,TASKf_IDLE);
  LBtr(&g_reader->task_flags,TASKf_AWAITING_MSG);
  LBtr(&c->flags,JOBCf_LOCKED);
  POPFD
}
I64 Sender(U8 *)
{
  I64 i,t,seed=GetTSC;
  for (i=1;i<=LONGS;i++) {
    seed=seed*6364136223846793005+1442695040888963407;
    t=GetTSC+(seed>>33&0x7FFFFFFF)%(cnts.time_stamp_freq/200);
    while (GetTSC<t) PAUSE
    Send(i);
    t=GetTSC+cnts.time_stamp_freq/2;
    while (g_got<i) {
      PAUSE
      if (GetTSC>t) {
	g_lost++;
	LBtr(&g_reader->task_flags,TASKf_AWAITING_MSG);
	t=GetTSC+cnts.time_stamp_freq/2;
      }
    }
  }
  return 0;
}
U0 Reads(I64)
{
  I64 a,b;
  Join;
  while (g_got<LONGS) {
    GetMsg(&a,&b,1<<MSG_CMD);
    g_got=a;
  }
  Leave;
  g_stop=TRUE;
}
U0 Main()
{
  Chain;
  Spawn(&Reads,NULL,"Reads",,,0x2000000);
  Sleep(300);
  JobQue(&Sender,NULL,1);
  Result(LONGS,"messages read");
}
''')
PARTS["longbreak"] = (130, LONG + r'''
#define LONGS	1000
I64 Presses(U8 *)
{
  I64 i,t,seed=GetTSC;
  for (i=1;i<=LONGS;i++) {
    seed=seed*6364136223846793005+1442695040888963407;
    t=GetTSC+(seed>>33&0x7FFFFFFF)%(cnts.time_stamp_freq/200);
    while (GetTSC<t) PAUSE
    sys_focus_task=g_reader;
    LBts(sys_ctrl_alt_flags,CTRL_ALT_C);
    t=GetTSC+cnts.time_stamp_freq/2;
    while (g_got<i) {
      PAUSE
      if (GetTSC>t) {
	g_lost++;
	LBtr(&g_reader->task_flags,TASKf_AWAITING_MSG);
	t=GetTSC+cnts.time_stamp_freq/2;
      }
    }
  }
  return 0;
}
U0 Menu(I64)
{
  I64 a,b;
  Fs->win_inhibit=WIG_USER_TASK_DFT;
  LBts(&Fs->task_flags,TASKf_BREAK_TO_SHIFT_ESC);
  Join;
  while (g_got<LONGS) {
    GetMsg(&a,&b,1<<MSG_KEY_DOWN);
    if (a==CH_SHIFT_ESC) g_got++;
  }
  Leave;
  g_stop=TRUE;
}
U0 Main()
{
  Chain;
  Spawn(&Menu,NULL,"Menu",,,0x2000000);
  Sleep(300);
  JobQue(&Presses,NULL,1);
  Result(LONGS,"times Shift-Esc");
}
''')
PARTS["popjob"] = (60, r'''
I64 g_ran=0,g_step=0,g_code=0;
U0 Pop(I64)
{
  I64 a,b;
  g_step=1;
  ScanMsg(&a,&b);
  g_step=2;
  g_code=GetMsg(&a,&b,1<<MSG_CMD);
  g_step=3;
  while (TRUE) Sleep(1000);
}
U0 Parent(I64)
{
  U8 *st=MStrPrint("(*%d(I64 *))++;",&g_ran);
  CTask *pop;
  TaskExe(Fs,NULL,st,1<<JOBf_FREE_ON_COMPLETE);
  pop=Spawn(&Pop,NULL,"Pop",,Fs);
  Fs->popup_task=pop;
  Suspend;
  Yield;
  Fs->popup_task=NULL;
  Kill(pop);
  JobsHndlr(GetRFlags);
  while (TRUE) Sleep(1000);
}
U0 Main()
{
  CTask *t=Spawn(&Parent,NULL,"Parent");
  Say("  the pop-up looks for messages");
  Sleep(500);
  Check(g_step==2,"it found none and waits");
  if (t->popup_task) Check(Bt(&t->popup_task->task_flags,TASKf_AWAITING_MSG),"it sleeps");
  LBts(&t->task_flags,TASKf_FILTER_INPUT);
  TaskMsg(t,NULL,MSG_CMD,1,2,1<<JOBf_DONT_FILTER);
  LBtr(&t->task_flags,TASKf_FILTER_INPUT);
  Sleep(300);
  Check(g_step==3 && g_code==MSG_CMD,"it gets a message that is behind the job");
  Check(!g_ran,"the job waits for the parent");
  Suspend(t,FALSE);
  Sleep(300);
  Check(g_ran==1,"and then the parent does it");
}
''')
PARTS["servant"] = (60, r'''
I64 g_back,g_res,g_flags;
CTask *g_srv;
U0 Master(I64)
{
  I64 r=-1;
  CJob *j=TaskExe(g_srv,Fs,"Sleep(100000);7;",g_flags);
  if (!Bt(&g_flags,JOBf_WAKE_MASTER)) r=JobResGet(j);
  else if (!Bt(&g_flags,JOBf_FREE_ON_COMPLETE)) JobResScan(j,&r);
  g_res=r;
  g_back=1;
  while (TRUE) Sleep(1000);
}
U0 Try(U8 *what,Bool busy,I64 flags,I64 want=0)
{
  CTask *m;
  Say("%s",what);
  g_back=0;
  g_res=-2;
  g_flags=flags;
  g_srv=Spawn(&SrvCmdLine,NULL,"Srv");
  TaskWait(g_srv);
  if (busy) {
    TaskExe(g_srv,NULL,"Sleep(100000);",1<<JOBf_FREE_ON_COMPLETE);
    Sleep(50);
  }
  m=Spawn(&Master,NULL,"Master");
  Sleep(200);
  Check(!g_back,"the master waits");
  Kill(g_srv);
  Sleep(500);
  Check(g_back,"its servant ended, and it goes on");
  Check(g_res==want,"the result is %d",g_res);
  Kill(m);
  Sleep(600);
}
U0 Main()
{
  I64 w=1<<JOBf_WAKE_MASTER;
  Try("the job waits behind another",TRUE,w);
  Try("the job runs",FALSE,w);
  Try("nobody wants its result",FALSE,w|1<<JOBf_FREE_ON_COMPLETE,-1);
  Try("JobResGet, the job waits",TRUE,0);
  Try("JobResGet, the job runs",FALSE,0);
  Adam("1;");
  Check(TRUE,"Adam takes jobs");
}
''')
PARTS["orphans"] = (130, r'''
#define ROUNDS	400
CTask *g_parent=NULL,*g_last=NULL;
I64 g_num=0,g_born=0,g_tries=0;
Bool g_idle=FALSE;
U0 Lives(I64)
{
  while (TRUE) Sleep(1);
}
U0 Makes(I64)
{//One child after another, as long as the parent is there
  CTask *p,*c;
  while (!g_stop) {
    p=g_parent;
    if (p && TaskValidate(p)) {
      c=Spawn(&Lives,NULL,"Child",,p,0x1000);
      g_num=c->task_num;
      g_last=c;
      g_born++;
      while (TaskValidate(c) && TaskValidate(p)) Yield;
    } else {
      g_idle=TRUE;
      Yield;
    }
  }
}
U0 Main()
{
  I64 i,bad=0,t;
  CTask *p;
  Spawn(&Makes,NULL,"Makes",1);
  for (i=0;i<ROUNDS && bad<5;i++) {
    p=Spawn(&Lives,NULL,"Parent");
    g_parent=p;
    Sleep(5);
    Kill(p);
    t=cnts.jiffies+3*JIFFY_FREQ;
    while (TaskValidate(p) && cnts.jiffies<t) Yield;
    if (TaskValidate(p)) {
      Check(FALSE,"round %d: the parent doesn't end",i);
      break;
    }
    g_parent=NULL;
    g_idle=FALSE;
    while (!g_idle) Yield;
    Sleep(20);
    if (TaskValidate(g_last) && g_last->task_num==g_num) {
      bad++;
      Kill(g_last);
      Sleep(20);
    }
  }
  Check(!bad,"%d children were left without their parent, %d rounds",bad,i);
  Say("  %d children",g_born);
}
''')
PARTS["lasttext"] = (60, r'''
I64 g_a=0,g_b=0,g_c=0,g_d=0,g_sent=0,*g_links;
CTask *g_win;
U0 Window(I64)
{
  while (TRUE) Sleep(1000);
}
I64 Holds(U8 *)
{//Without this lock the filter can't leave its window: it waits there
  while (!g_a) PAUSE;	//Without the ; the next two lines are part of the loop
  PUSHFD
  CLI
  while (LBts(g_links,0)) PAUSE
  g_b=1;
  Busy(20000);
  g_c=1;
  Busy(20000);
  LBtr(g_links,0);
  POPFD
  return 0;
}
I64 Sends(U8 *)
{
  U8 *st=MStrPrint("*%d(I64 *)=1;",&g_d);
  while (!g_c) PAUSE
  if (TaskText(g_win,NULL,st,0)) g_sent=1;
  return 0;
}
U0 Main()
{
  U8 *st;
  g_links=KVar("task_links");
  Check(g_links && mp_cnt>=3,"%d processors",mp_cnt);
  g_win=Spawn(&Window,NULL,"Window");
  Sleep(100);
  JobQue(&Holds,NULL,1);
  JobQue(&Sends,NULL,2);
  Sleep(100);
  st=MStrPrint("*%d(I64 *)=1;while (!*%d(I64 *)) PAUSE",&g_a,&g_b);
  TaskText(g_win,NULL,st,0);
  Sleep(1000);
  Check(g_b && g_c,"the filter was held when it had no text left");
  Check(g_sent,"the text was accepted");
  Check(g_d,"and it was run");
}
''')
PARTS["newfilter"] = (60, r'''
I64 g_a=0,g_flag=-1,g_end=0,g_held=0;
CTask *g_win,*g_old;
U0 Window(I64)
{
  while (TRUE) Sleep(1000);
}
U0 Second(I64)
{//On the other processor: the old filter is held in TaskEnd until the new one is at work. The first processor
//stands still meanwhile, and with it the clock that Sleep needs
  CTask *f;
  I64 t;
  while (g_win->next_input_filter_task==g_win) PAUSE
  g_old=f=g_win->next_input_filter_task;
  g_a=1;
  while (g_win->next_input_filter_task!=g_win) PAUSE
  while (LBts(&f->task_flags,TASKf_TASK_LOCK)) PAUSE
  Busy(1000);
  g_held=TaskValidate(f);
  TaskText(g_win,NULL,"Sleep(1500);",0);
  t=GetTSC+cnts.time_stamp_freq/20;
  while (GetTSC<t) Yield;
  LBtr(&f->task_flags,TASKf_TASK_LOCK);
  while (TaskValidate(f)) PAUSE
  Sleep(100);
  g_flag=Bt(&g_win->task_flags,TASKf_FILTER_INPUT);
  g_end=1;
}
U0 Main()
{
  I64 i;
  U8 *st=MStrPrint("while (!*%d(I64 *)) Yield;",&g_a);
  for (i=1;i<=30 && !g_held;i++) {//The old filter is caught in the short time between leaving the window and its end
    g_a=g_end=0;
    g_win=Spawn(&Window,NULL,"Window");
    Sleep(100);
    Spawn(&Second,NULL,"Second",1);
    Sleep(50);
    TaskText(g_win,NULL,st,0);
    Sleep(700);
  }
  Check(g_end && g_held,"the old filter ended after the new one began, try %d",i-1);
  Check(g_win->next_input_filter_task!=g_win,"the new one is there");
  Check(g_flag==1,"and the window's keys go to it");
  Sleep(2500);
  Check(g_win->next_input_filter_task==g_win && !Bt(&g_win->task_flags,TASKf_FILTER_INPUT),"at the end there is none");
}
''')
PARTS["dyingap"] = (60, r'''
#define ENDS	60
I64 g_ended=0;
Bool g_made=FALSE;
U0 Ends(I64)
{
  lock g_ended++;
}
U0 Maker(I64)
{//Started here, not by the first processor: that would be a job, and wakes the one who gives back
  I64 i;
  for (i=0;i<ENDS;i++) {
    Spawn(&Ends,NULL,"Ends");
    Yield;
  }
  g_made=TRUE;
  while (!g_stop) Sleep(10);
}
I64 Waiting()
{
  I64 n=0;
  CCPU *p=cpu_structs+1;
  CTaskDying *t;
  PUSHFD
  CLI
  while (LBts(&p->cpu_flags,CPUf_DYING_TASK_QUE)) PAUSE;
  t=p->next_dying;
  while (t!=&p->next_dying) {
    n++;
    t=t->next;
  }
  LBtr(&p->cpu_flags,CPUf_DYING_TASK_QUE);
  POPFD
  return n;
}
U0 Main()
{
  I64 i,n,used;
  Spawn(&Maker,NULL,"Maker",1);
  while (!g_made) Sleep(1);
  used=sys_code_bp->used_u8s;
  Sleep(2000);
  n=Waiting;
  Check(g_ended==ENDS,"%d tasks ended on the second processor",g_ended);
  Check(!n,"2 s later %d of them still have their memory; %d KB came back",n,(used-sys_code_bp->used_u8s)>>10);
}
''')
PARTS["gone"] = (60, r'''
I64 g_back=0,g_what,g_ran=0;
U8 *g_text;
CTask *g_win,*g_t;
U0 Window(I64)
{
  while (TRUE) Sleep(1000);
}
U0 Sends(I64)
{
  while (!g_what) Sleep(1);
  if (g_what==1) TaskText(g_win,NULL,g_text,0);
  else if (g_what==2) TaskMsg(g_win,NULL,MSG_CMD,1,2,0);
  else TaskExe(g_t,NULL,"1;",1<<JOBf_FREE_ON_COMPLETE);
  g_back=g_what;
}
U0 Main()
{
  I64 i;
  U8 *names[4];
  g_text=MStrPrint("lock (*%d(I64 *))++;",&g_ran);
  names[1]="TaskText";
  names[2]="TaskMsg";
  names[3]="TaskExe";
  g_win=Spawn(&Window,NULL,"Window");
  Sleep(100);
  for (i=1;i<4;i++) {
    g_what=g_back=0;
    g_t=CAlloc(sizeof(CTask),adam_task->code_heap);	//Like a task that another processor holds the jobs of
    g_t->addr=g_t;
    g_t->task_signature=TASK_SIGNATURE_VAL;
    QueInit(&g_t->srv_ctrl.next_waiting);
    QueInit(&g_t->srv_ctrl.next_done);
    LBts(&g_t->srv_ctrl.flags,JOBCf_LOCKED);
    if (i<3) {
      g_t->next_input_filter_task=g_t->last_input_filter_task=g_win;
      g_win->next_input_filter_task=g_win->last_input_filter_task=g_t;
      LBts(&g_win->task_flags,TASKf_FILTER_INPUT);
    }
    Spawn(&Sends,NULL,"Sends",1);
    g_what=i;
    Sleep(300);
    Check(!g_back,"%s waits for its lock",names[i]);
    //It ends, and the lock stays: its memory is somebody else's now
    if (i<3) {
      g_win->next_input_filter_task=g_win->last_input_filter_task=g_win;
      LBtr(&g_win->task_flags,TASKf_FILTER_INPUT);
    }
    g_t->task_signature=0;
    Sleep(500);
    Check(g_back==i,"%s doesn't wait for it any more",names[i]);
    LBtr(&g_t->srv_ctrl.flags,JOBCf_LOCKED);
    Sleep(500);
  }
  Check(g_ran==1,"the text was run by a new filter: %d",g_ran);
}
''')
PARTS["texts"] = (150, r'''
#define TEXTS	4000
I64 g_ran=0,g_sent=0,g_ends=0;
CTask *g_win;
U0 Window(I64)
{
  while (TRUE) Sleep(1000);
}
U0 Sends(I64)
{
  I64 i,k,t,seed=GetTSC;
  U8 *st=MStrPrint("lock (*%d(I64 *))++;",&g_ran);
  for (i=0;i<TEXTS && !g_stop;i++) {
    if (TaskText(g_win,NULL,st,0)) lock g_sent++;
    seed=seed*6364136223846793005+1442695040888963407;
    if (i&3) Yield;
    for (k=seed>>33&0xFFF;k>0;k--) PAUSE
    if (!(i%50)) Sleep(250);	//Ended filters keep their memory for a while
  }
  lock g_ends++;
}
U0 Main()
{
  I64 i;
  g_win=Spawn(&Window,NULL,"Window");
  Sleep(100);
  Spawn(&Sends,NULL,"Sends",0);
  Spawn(&Sends,NULL,"Sends",1);
  for (i=0;i<100 && g_ends<2;i++) {
    Sleep(1000);
    if (i%10==9) Say("  %d sent, %d run",g_sent,g_ran);
  }
  g_stop=TRUE;
  Sleep(2000);
  Check(g_ends==2,"both are through");
  Check(g_ran==g_sent,"%d texts sent, %d run",g_sent,g_ran);
  Check(g_win->next_input_filter_task==g_win && g_win->last_input_filter_task==g_win,"no filter is left");
  Check(!Bt(&g_win->task_flags,TASKf_FILTER_INPUT),"and none is expected");
  LBtr(&g_win->task_flags,TASKf_FILTER_INPUT);
}
''')
PARTS["uncaught"] = (150, r'''
I64 g_names[16]={'OutMem','Compress','BlkDev','Drv','File','NvIO','NvRange','SqIO','FUF','Scan','ScanFlag','Compiler','UndefExt','BinModul',0,0};
I64 g_after=0;
U0 Throws(I64 ch)
{
  throw(ch);
  g_after++;
}
U0 Damaged(I64)
{
  FileRead("::/Home/Bad.TXT.Z");
  g_after++;
}
U0 Main()
{
  I64 i,cpu;
  CTask *t;
  U8 *log,*name;
  U8 **part=KVar("except_ended_part");
  for (cpu=0;cpu<2;cpu++)
    for (i=0;g_names[i];i++) {
      name=MStrPrint("Bare%d_%d",cpu,i);
      Say("now %c, processor %d",g_names[i],cpu);
      t=Spawn(&Throws,g_names[i],name,cpu);
      Sleep(150);
      if (TaskValidate(t) || g_after) Check(FALSE,"it ended");
      Free(name);
    }
  Say("now a damaged packed file");
  t=Spawn(&Damaged,NULL,"Unpacks");
  Sleep(1000);
  Check(!TaskValidate(t) && !g_after,"the tasks ended, the system goes on");
  Spawn(&Throws,'Drv',"Battery");	//The name of a part of the system. This machine has none
  Sleep(1000);
  if (!part) Check(FALSE,"the kernel keeps the part's name");
  for (i=0;i<15 && part && *part;i++) Sleep(1000);
  Check(part && !*part,"DiskWatch has taken it, for its window");
  log=NULL;
  for (i=0;i<50 && !(log && StrMatch("(task Battery)",log));i++) {	//Many errors at once are written later, in half a minute
    Sleep(1000);
    log=FileRead("::/Logs/Crashes.log");
  }
  Check(log && StrMatch("Bare0_1 ended: nobody caught the exception Compress",log),"Crashes.log: a task of the first processor");
  Check(log && StrMatch("Bare1_3 ended: nobody caught the exception Drv",log),"Crashes.log: one of the second");
  Check(log && StrMatch("Unpacks ended: nobody caught the exception Compress",log),"Crashes.log: the one with the file");
  Check(log && StrMatch("A part of the system has ended: the battery display (task Battery)",log),"Crashes.log: the part of the system");
}
''')
PARTS["uncaughtbad"] = (45, r'''
U0 Throws(I64 ch)
{
  throw(ch);
}
U0 Main()
{
  Say("now Fault");
  Spawn(&Throws,'Fault',"Bare");
  Sleep(1000);
}
''')
DOCS = r'''
U0 Throws(CTask *other)
{
  DocTermNew;
  DocLock(DocPut);		//Its own first: that one holds Ctrl-Alt-C back, and the other must be seen all the same
  if (other) DocLock(DocPut(other));
  throw('Drv');
}
'''
PARTS["uncaughtdoc"] = (60, DOCS + r'''
U0 Main()
{
  CTask *t=Spawn(&Throws,NULL,"Bare");
  Sleep(1500);
  Check(!TaskValidate(t),"it ended");
}
''')
PARTS["uncaughtlock"] = (45, DOCS + r'''
U0 Main()
{
  CTask *w=User;
  TaskWait(w);
  Say("now");
  Spawn(&Throws,w,"Bare");
  Sleep(1000);
  "%d\n",w->task_num;
}
''')
PARTS["diskerr"] = (110, r'''
Bool (*g_real)(U8 *buf,I64 blk,I64 cnt,Bool wr);
CTask *g_bad=NULL;
I64 g_what,g_blk,g_after=0,g_fine=0,g_read=0,g_failed=0;
Bool Faulty(U8 *buf,I64 blk,I64 cnt,Bool wr)
{//The disk, but for one task it fails
  if (Fs==g_bad && buf && (wr!=0)==(g_what&1)) {
    g_failed++;
    return FALSE;
  }
  return (*g_real)(buf,blk,cnt,wr);
}
U0 Bare(I64)
{
  U8 *b=CAlloc(BLK_SIZE);
  CDrv *dv=Let2Drv('C');
  DskCacheInvalidate(dv);
  g_bad=Fs;
  switch (g_what) {
    case 0: FileRead("C:/Home/Err.TXT"); break;
    case 1: FileWrite("C:/Home/Err.TXT",b,BLK_SIZE); break;
    case 2: BlkRead(dv,b,g_blk,1); break;
    case 3: BlkWrite(dv,b,g_blk,1); break;
    case 4:
      DrvLock(dv);	//Held when it throws, with no catch on the way
      BlkRead(dv,b,g_blk,1);
      break;
    case 5:
      DrvLock(dv);
      BlkWrite(dv,b,g_blk,1);
      break;
  }
  g_after++;
}
U0 Reads(I64)
{
  U8 *b;
  DskCacheInvalidate(Let2Drv('C'));
  b=FileRead("C:/Home/Read.TXT");
  if (b && !StrCmp(b,"Still here")) g_read++;
}
U0 Fine(I64)
{
  U8 *b;
  I64 n;
  FileWrite("C:/Home/Fine.TXT","It works",9);
  DskCacheInvalidate(Let2Drv('C'));
  b=FileRead("C:/Home/Fine.TXT",&n);
  if (b && n==9 && !StrCmp(b,"It works")) g_fine++;
}
U0 Main()
{
  I64 i;
  CTask *t;
  CDirEntry de;
  CDrv *dv=Let2Drv('C');
  CBlkDev *bd=dv->bd;
  U8 *names[6];
  names[0]="FileRead"; names[1]="FileWrite"; names[2]="BlkRead";
  names[3]="BlkWrite"; names[4]="BlkRead, drive locked"; names[5]="BlkWrite, drive locked";
  FileWrite("C:/Home/Err.TXT","One block",10);
  FileWrite("C:/Home/Read.TXT","Still here",11);
  FileFind("C:/Home/Err.TXT",&de);
  g_blk=Clus2Blk(dv,de.clus);
  g_real=bd->RAM_dsk;
  bd->RAM_dsk=&Faulty;
  for (i=0;i<6;i++) {
    g_what=i;
    g_after=g_fine=g_read=g_failed=0;
    Say("now %s",names[i]);
    t=Spawn(&Bare,NULL,"Bare");
    Sleep(2000);
    Check(g_failed>0 && !TaskValidate(t),"the disk failed %d times, and the task is gone",g_failed);
    Say("  (it came back from the call: %d)",g_after);
    g_bad=NULL;
    Check(!Bt(&dv->locked_flags,DVlf_LOCKED) && !Bt(&bd->locked_flags,BDlf_LOCKED),"the drive and the disk aren't locked");
    Spawn(&Reads,NULL,"Reads");
    Sleep(2000);
    Check(g_read==1,"another task reads the same drive");
    if (bd->flags&BDF_FLUSH_FAILED) {	//After a failed write nothing more is written to it, on purpose
      Say("  (the disk was closed for writing. This opens it again)");
      bd->flags&=~BDF_FLUSH_FAILED;
    }
    Spawn(&Fine,NULL,"Fine");
    Sleep(3000);
    Check(g_fine==1,"another task writes and reads the same drive");
  }
  bd->RAM_dsk=g_real;
}
''')
PATCH = r'''
I64 FunAddr(U8 *name)
{
  CHashExport *e=HashFind(name,adam_task->hash_table,HTT_EXPORT_SYS_SYM);
  CHashFun *f;
  if (e) return e->val;
  if (f=HashFind(name,adam_task->hash_table,HTT_FUN)) return f->exe_addr;
  return 0;
}
U8 g_was[8][12],*g_at[8];
Bool Patch(I64 n,U8 *name,U8 *to)
{//Whoever calls that function gets ours instead
  U8 *a=FunAddr(name);
  if (!a) {
    Say("FAIL there is no %s",name);
    return FALSE;
  }
  g_at[n]=a;
  PUSHFD
  CLI
  MemCpy(g_was[n],a,12);
  a[0]=0x48; a[1]=0xB8;
  *(a+2)(I64 *)=to;
  a[10]=0xFF; a[11]=0xE0;
  POPFD
  return TRUE;
}
U0 Back(I64 n)
{
  PUSHFD
  CLI
  MemCpy(g_at[n],g_was[n],12);
  POPFD
}
CTask *TaskOf(U8 *name)
{
  I64 i;
  CTask *t,*t0,*res=NULL;
  for (i=0;i<mp_cnt && !res;i++) {
    PUSHFD
    CLI
    t=t0=cpu_structs[i].seth_task;
    do {
      if (!StrCmp(t->task_name,name)) res=t;
      t=t->next_task;
    } while (t!=t0);
    POPFD
  }
  return res;
}
Bool InLog(U8 *what)
{
  U8 *log=FileRead("::/Logs/System.log");
  Bool res=log && StrMatch(what,log);
  Free(log);
  return res;
}
'''
PARTS["openfile"] = (200, r'''
I64 g_what,g_ready=0;
U8 *Buf(I64 seed,I64 blks)
{
  I64 i,n=blks*BLK_SIZE;
  U8 *b=MAlloc(n);
  for (i=0;i<n;i++) b[i]=seed+i*7+i>>9;
  return b;
}
Bool Same(U8 *name,I64 seed,I64 blks)
{
  I64 n=0;
  U8 *b=Buf(seed,blks),*c=FileRead(name,&n);
  Bool res=c && n==blks*BLK_SIZE && !MemCmp(b,c,n);
  Free(b);
  Free(c);
  return res;
}
U0 Opens(I64)
{
  CFile *f[3];
  f[0]=f[1]=f[2]=NULL;
  switch (g_what) {
    case 0: case 1: case 2: case 3: case 5:
      f[0]=FOpen("C:/Home/Of/New.BIN","w");
      FBlkWrite(f[0],Buf(1,100),0,100);
      f[1]=FOpen("C:/Home/Of/Safe.BIN","ws",100);	//The old one stays
      FBlkWrite(f[1],Buf(2,40),0,40);
      f[2]=FOpen("C:/Home/Of/Longer.BIN","w+");
      FBlkWrite(f[2],Buf(3,200),40,200);
      break;
    case 4:
      f[2]=FOpen("C:/Home/Of/Longer.BIN","w+");
      FBlkWrite(f[2],Buf(3,200),40,200);
      break;
  }
  g_ready++;
  switch (g_what) {
    case 0: return;
    case 1: Exit;
    case 2: throw('Drv');
  }
  while (TRUE) Sleep(10);
}
U0 Parent(I64)
{
  Spawn(&Opens,NULL,"Opens",,Fs);
  while (TRUE) Sleep(10);
}
U0 Main()
{
  I64 i,k,*head=KVar("f_open");
  CTask *t[8];
  U8 *names[6];
  names[0]="it returns"; names[1]="Exit"; names[2]="nobody catches its exception"; names[3]="Kill";
  names[4]="Kill, and its file was replaced meanwhile"; names[5]="the end of its parent, eight at once";
  for (g_what=0;g_what<6;g_what++) {
    DirMk("C:/Home/Of");
    FileWrite("C:/Home/Of/Safe.BIN",Buf(7,30),30*BLK_SIZE);
    FileWrite("C:/Home/Of/Longer.BIN",Buf(8,40),40*BLK_SIZE);
    Say("now %s",names[g_what]);
    g_ready=0;
    k=1;
    if (g_what==5) {
      k=8;
      for (i=0;i<k;i++) {
	t[i]=Spawn(&Parent,NULL,"Parent");
	while (g_ready<=i) Sleep(5);
      }
      Sleep(100);
    } else {
      t[0]=Spawn(&Opens,NULL,"Opens",g_what&1);
      while (!g_ready) Sleep(1);
    }
    if (g_what==4) {	//The room it holds is somebody else's now
      Del("C:/Home/Of/Longer.BIN");
      FileWrite("C:/Home/Of/Longer.BIN",Buf(9,300),300*BLK_SIZE);
      FileWrite("C:/Home/Of/Other.BIN",Buf(10,300),300*BLK_SIZE);
    }
    if (g_what>2)
      for (i=0;i<k;i++) Kill(t[i],FALSE);
    for (i=0;i<k;i++)
      while (TaskValidate(t[i])) Sleep(5);
    Sleep(500);
    DskCacheInvalidate(Let2Drv('C'));
    if (g_what==4)
      Check(Same("C:/Home/Of/Longer.BIN",9,300) && Same("C:/Home/Of/Other.BIN",10,300),"the files that have its room now are whole");
    else {
      Check(Same("C:/Home/Of/Safe.BIN",7,30),"the old file is still there");
      Check(Same("C:/Home/Of/Longer.BIN",8,40),"the one that grew is as it was");
    }
  }
  if (head) Check(!*head,"no file is counted as open");
  DelTree("C:/Home/Of");
  DrvsFlushAll;
}
''')
PARTS["locks"] = (60, PATCH + r'''
I64 g_n=0,g_when=0;
Bool g_held=FALSE;
U8 *MyStrNew(U8 *st,CTask *mem_task=NULL)
{
  U8 *res;
  if (Bt(&sys_semas[SEMA_FIX],0)) throw('OutMem');
  if (!st) st="";
  res=MAlloc(StrLen(st)+1,mem_task);
  StrCpy(res,st);
  return res;
}
U8 *MyAMAlloc(I64 size)
{
  if (++g_n==g_when) throw('OutMem');
  return CAlloc(size,adam_task);
}
U0 Main()
{
  I64 i;
  CMemRange *r;
  U8 *a,*(*get)();
  Mem32DevAlloc(0x1000,0x1000);
  for (i=1;i<3;i++) {
    r=CAlloc(sizeof(CMemRange),adam_task);
    r->type=MRT_UNUSED;
    r->base=0xF1000800+i<<20;
    r->size=0x10000;
    QueIns(r,&dev.mem32_head);	//First, so that it is taken
    g_n=0;
    g_when=i;
    Patch(0,"AMAlloc",&MyAMAlloc);
    try
      a=Mem32DevAlloc(0x1000,0x1000);
    catch
      Fs->catch_except=TRUE;
    Back(0);
    Check(g_n==i,"memory was asked for %d times, and the last time there was none",g_n);
    Check(!LBtr(&sys_semas[SEMA_DEV_MEM],0),"Mem32DevAlloc doesn't keep the lock");
  }
  a=Mem32DevAlloc(0x1000,0x1000);
  Check(a && !(a&0xFFF) && !Bt(&sys_semas[SEMA_DEV_MEM],0),"and it works: %X",a);
  FixSet("C:/Home/None.HC",3);
  Patch(1,"StrNew",&MyStrNew);
  try
    if (get=FunAddr("FixGet")) a=(*get)();
    else Fix;
  catch
    Fs->catch_except=TRUE;
  Back(1);
  Check(!LBtr(&sys_semas[SEMA_FIX],0),"Fix doesn't keep the lock");
}
''')
PARTS["services"] = (170, PATCH + r'''
I64 g_accept=0,g_disk=0,g_dog=0;
I64 MyAccept(I64 ms)
{
  no_warn ms;
  if (++g_accept<5) throw('OutMem');
  Sleep(200);
  return -1;
}
CBlkDev *MyDisk(I64,I64)
{
  g_disk++;
  throw('Drv');
  return NULL;
}
I64 g_popup=0;
I64 NoPopUp(U8 *,CTask *,CTask **)
{
  g_popup++;
  throw('OutMem');
  return 0;
}
CTask *Window()
{//DiskWatch's window, once it shows its text
  I64 i;
  for (i=0;i<80;i++) {
    if (TaskValidate(dkw_task) && dkw_task->popup_task && dkw_shown) return dkw_task->popup_task;
    Sleep(200);
  }
  return NULL;
}
U0 MyDog()
{
  if (++g_dog<3) throw('OutMem');
}
U0 Main()
{
  I64 i,n;
  CTask *w,*ssh,*dog,*dw=TaskOf("DiskWatch");
  if (!HashFind("SshTask",adam_task->hash_table,HTT_FUN)) Adam("#include \"::/System/Network/Ssh/MakeSsh\";\n");
  Patch(0,"TCPAccept",&MyAccept);
  Patch(1,"DkwDisk",&MyDisk);
  Patch(2,"SlotDogStop",&MyDog);
  ExePutS("ssh_on=TRUE;");
  ssh=Spawn(FunAddr("SshTask"),NULL,"SSH",,,0x80000);
  dog=Spawn(FunAddr("StartDogTask"),NULL,"Watchdog");
  Sleep(40000);
  Check(TaskValidate(ssh) && g_accept>4,"SSH still listens, it asked %d times",g_accept);
  Check(TaskValidate(dw) && g_disk>5,"DiskWatch still looks, it met %d exceptions",g_disk);
  Check(!TaskValidate(dog) && g_dog==3,"the watchdog was switched off at try %d",g_dog);
  Back(1);
  for (i=0;i<45 && !InLog("Warnings about disks: an exception, Drv");i++) Sleep(1000);
  Check(InLog("Warnings about disks: an exception, Drv") && InLog("SSH logins to this computer: an exception, OutMem"),"the log names them");
  Check(InLog("Number 8 in a row") && !InLog("Number 3 in a row") && !InLog("Number 5 in a row"),"but not each time");
  n=g_disk;
  Sleep(5000);
  Check(g_disk==n && TaskValidate(dw),"DiskWatch works as before");
  Patch(1,"PopUp",&NoPopUp);
  registry_damaged_st="First message";
  Sleep(7000);
  Check(TaskValidate(dw) && g_popup && registry_damaged_st,"no memory for a message: DiskWatch keeps it (%d tries)",g_popup);
  Back(1);
  w=Window;
  Check(w!=NULL && !registry_damaged_st,"the message comes later");
  if (w) {
    Sleep(1500);
    Check(AbsI64(w->win_left+w->win_right-TEXT_COLS)<6,"it is in the middle: columns %d to %d",w->win_left,w->win_right);
    Kill(w);
  }
  Sleep(1000);
  Check(TaskValidate(dw) && !TaskValidate(w),"its window was ended, and DiskWatch goes on");
  registry_damaged_st="Second message";
  w=Window;
  Check(w!=NULL && !registry_damaged_st,"the next message comes too");
}
''')
PARTS["trial"] = (100, PATCH + r'''
I64 g_shut=0;
Bool MyShut(I64,I64,U8 *)
{
  g_shut++;
  return FALSE;
}
I64 MyPopUp(U8 *,CTask *,CTask **)
{
  throw('OutMem');
  return 0;
}
U0 Waits(CTask *t)
{
  I64 i;
  for (i=0;i<400 && TaskValidate(t);i++) Sleep(20);
}
U0 Main()
{
  CTask *t;
  I64 i,how;
  Patch(0,"ShutDown",&MyShut);
  Patch(1,"PopUp",&MyPopUp);
  t=Spawn(FunAddr("DwTrialTask"),NULL,"Display trial");
  Waits(t);
  Back(1);
  Check(g_shut==1 && !TaskValidate(t),"no memory for the question: the old size comes back (%d)",g_shut);
  for (how=0;how<4;how++) {
    g_shut=0;
    t=Spawn(FunAddr("DwTrialTask"),NULL,"Display trial");
    for (i=0;i<400 && !t->popup_task;i++) Sleep(20);
    Sleep(2000);
    switch (how) {
      case 0: Kill(t->popup_task,FALSE); break;
      case 1: Kill(t,FALSE); break;
      case 2: TaskMsg(t->popup_task,NULL,MSG_KEY_DOWN,'n',0,0); break;
      case 3: TaskMsg(t->popup_task,NULL,MSG_KEY_DOWN,'y',0,0); break;
    }
    Waits(t);
    Say("way %d",how);
    Check(!TaskValidate(t) && g_shut==(how<3),"its window is closed, its task ended, no, yes: a restart only after the first three (%d)",g_shut);
  }
  Back(0);
}
''')
SOUND = PATCH + r'''
I64 g_fills=0;
U0 MyFill(U8 *buf,I64 n)
{
  MemSet(buf,0,n*4);
  if (++g_fills<4) throw('OutMem');
}
U0 Main()
{
  I64 n;
  CTask *t=TaskOf("@@ feeder");
  Check(t!=NULL,"the card's task runs");
  Patch(0,"SoundFill",&MyFill);
  Sleep(8000);
  n=g_fills;
  Sleep(3000);
  Check(TaskValidate(t) && n>3 && g_fills>n,"after three exceptions the sound goes on: %d pieces, then %d",n,g_fills);
  Back(0);
}
'''
PARTS["soundes"] = (60, SOUND.replace("@@", "ES1370"))
PARTS["soundhda"] = (60, SOUND.replace("@@", "HDA"))
PARTS["soundvio"] = (60, SOUND.replace("@@", "virtio sound"))
ARGS = {"soundes": ["ES1370,audiodev=a"], "soundhda": ["intel-hda", "hda-duplex,audiodev=a"], "soundvio": ["virtio-sound-pci,audiodev=a"]}
OWN = r'''
I64 g_got[2],g_ints=0,g_first=0,g_ran=0,g_seen_first=0;
CTask *g_new=NULL;
U0 Small(I64)
{
  g_ran++;
  while (!g_stop) Sleep(10);
}
I64 First(I64) {g_first++; return 73;}
I64 Sum(I64 n)
{
  g_seen_first=g_first;
  if (GetRFlags&RFLAGG_NORMAL) g_ints++;
  return n+1;
}
@@
U0 Main()
{//Adam last: if he hangs, nothing much goes on
  I64 cpu,i;
  CJob *j;
  for (cpu=1;cpu>=0;cpu--) {
    g_new=NULL;
    g_ran=g_seen_first=g_first=g_ints=g_got[cpu]=0;
    j=JobQue(&Ask,cpu,cpu,0);
    for (i=0;i<800 && !Bt(&j->flags,JOBf_DONE);i++) Sleep(10);
    Check(Bt(&j->flags,JOBf_DONE),"processor %d: its first task comes back",cpu);
    if (Bt(&j->flags,JOBf_DONE)) {
      JobResGet(j);
      Sleep(200);
      Result(cpu);
    }
  }
  for (i=0;i<2;i++) {	//Both still work
    j=JobQue(&Sum,41,i,0);
    for (cpu=0;cpu<800 && !Bt(&j->flags,JOBf_DONE);cpu++) Sleep(10);
    Check(Bt(&j->flags,JOBf_DONE),"processor %d still takes jobs",i);
    if (Bt(&j->flags,JOBf_DONE)) JobResGet(j);
  }
}
'''
PARTS["ownspawn"] = (60, OWN.replace("@@", r'''
I64 Ask(I64 cpu)
{
  g_new=Spawn(&Small,NULL,"Small",cpu);
  g_got[cpu]=SpawnQue(&Small,NULL,"Queued",cpu);
  return 0;
}
U0 Result(I64 cpu)
{
  CJob *j;
  I64 i;
  CTask *child;
  Check(g_ran==2 && TaskValidate(g_got[cpu]),"direct SpawnQue returns and both children run");
  Check(TaskValidate(g_new) && g_new->gs->num==cpu && g_new->parent_task==cpu_structs[cpu].seth_task,"the new task runs there, as a child of it");
  if (!cpu) {
    child=Spawn(&Small,NULL,NULL,Gs->num);
    Check(!StrCmp(child->task_name,"Unnamed"),"ordinary local numbered Spawn uses the queued name");
    j=TaskExe(adam_task,NULL,"CPURep(TRUE);",0);
    for (i=0;i<1000 && !Bt(&j->flags,JOBf_DONE);i++) Sleep(10);
    Check(Bt(&j->flags,JOBf_DONE),"Adam can do CPURep(TRUE)");
    if (Bt(&j->flags,JOBf_DONE)) JobResGet(j);
  }
}'''))
PARTS["ownjob"] = (60, OWN.replace("@@", r'''
CJob *g_self;
I64 g_any,g_active,g_stack;
I64 Active(I64)
{
  Bool caught=FALSE;
  try
    JobResGet(g_self);
  catch {
    Fs->catch_except=TRUE;
    caught=Fs->except_ch=='JobWait';
  }
  return caught;
}
I64 Stack(I64 old) {return Fs->stk!=old;}
I64 Shallow(I64 cpu)
{
  CTaskStk *old=Fs->stk;
  I64 grew=JobResGet(JobQue(&Stack,old,cpu,0));
  return grew && Fs->stk==old;
}
I64 Ask(I64 cpu)
{
  if (cpu) {
    TaskMsg(Fs,NULL,MSG_KEY_DOWN,0,0,1<<JOBf_DONT_FILTER);
    JobQue(&First,NULL,cpu,0);
    g_any=JobResGet;
    g_first=0;
  }
  g_self=JobQue(&Active,NULL,cpu,0);
  g_active=JobResGet(g_self);
  g_stack=CallStkGrow(0x10000000,0x8000,&Shallow,cpu);
  JobQue(&First,NULL,cpu);
  g_got[cpu]=JobResGet(JobQue(&Sum,41,cpu,0));
  return 0;
}
U0 Result(I64 cpu)
{
  Check(g_got[cpu]==42 && g_ints==1,"the result is %d, with interrupts on (%d)",g_got[cpu],g_ints);
  Check(g_seen_first==1 && g_first==1,"Sum saw First already done once (%d)",g_seen_first);
  if (cpu) Check(g_any==73,"wait for any result ran the job behind a message");
  Check(g_active,"a job cannot wait for itself");
  Check(g_stack,"nested dispatch grows and restores a short stack");
}'''))
PARTS["owntext"] = (60, OWN.replace("@@", r'''
I64 Ask(I64 cpu)
{
  I64 res=0;
  CJob *j;
  g_new=Spawn(&Small);
  TaskExe(Fs,g_new,"1;",1<<JOBf_WAKE_MASTER|1<<JOBf_FREE_ON_COMPLETE);
  g_seen_first=IsSuspended(g_new);
  j=TaskExe(Fs,Fs,"1;",1<<JOBf_WAKE_MASTER|1<<JOBf_FREE_ON_COMPLETE);
  g_first=!j;
  j=TaskExe(Fs,Fs,"41+1;",1<<JOBf_WAKE_MASTER);
  JobResScan(j,&res);
  g_got[cpu]=res*1000+JobResGet(TaskExe(Fs,Fs,"(GetRFlags&RFLAGG_NORMAL)!=0;",0));
  return 0;
}
U0 Result(I64 cpu)
{
  Check(g_first,"a self request freed on completion leaves no dangling handle");
  Check(g_seen_first && !IsSuspended(g_new),"a different master sleeps until completion");
  Check(g_got[cpu]==42001,"the results are 42 and 1: %d",g_got[cpu]);
}'''))
PARTS["onebit"] = (90, r'''
CTask *g_t;
I64 g_calls=0;
U0 Calls(I64)
{
  while (!g_stop) {
    TaskExe(g_t,NULL,"1;",1<<JOBf_FREE_ON_COMPLETE);
    g_calls++;
  }
}
U0 Main()
{//A made-up task ends and begins again and again. It ends as TaskEnd does it, and is somebody else's memory then
  I64 i,k,hits=0,rounds=0,seed=GetTSC,end,*links=KVar("task_links");
  CJob *j,*n;
  CJobCtrl *c;
  g_t=CAlloc(sizeof(CTask),adam_task->code_heap);
  g_t->addr=g_t;
  c=&g_t->srv_ctrl;
  QueInit(&c->next_waiting);
  QueInit(&c->next_done);
  Spawn(&Calls,NULL,"Calls",1);
  end=cnts.jiffies+30000;
  while (cnts.jiffies<end) {
    for (i=0;i<200;i++) {
      g_t->task_signature=TASK_SIGNATURE_VAL;
      seed=seed*6364136223846793005+1442695040888963407;
      for (k=seed>>33&0x3FF;k>0;k--) PAUSE;
      PUSHFD
      CLI
      while (LBts(&c->flags,JOBCf_LOCKED)) PAUSE;
      j=c->next_waiting;
      c->last_waiting->next=NULL;
      QueInit(&c->next_waiting);
      g_t->task_signature=0;
      while (LBts(links,0)) PAUSE;
      LBtr(links,0);
      LBtr(&c->flags,JOBCf_LOCKED);
      for (k=0;k<400;k++)
	if (c->flags) {
	  hits++;
	  k=400;
	}
      POPFD
      while (j && j!=&c->next_waiting) {
	n=j->next;
	Free(j->aux_str);
	Free(j);
	j=n;
      }
      rounds++;
    }
    Yield;
  }
  g_stop=TRUE;
  Sleep(500);
  Check(rounds>10000 && g_calls>10000,"%d ends, %d calls",rounds,g_calls);
  Check(!hits,"%d times its memory was touched afterwards",hits);
}
''')
# Parts whose machine must stop after the line "now", and files that a part finds on the disk
STOPS = {"uncaughtbad", "uncaughtlock"}
FILES = {"uncaught": {"Home/Bad.TXT.Z": b"\xff\xff\xff\x7f"*64},
         "services": {"etc/ssh/Keys.HC": b"U8 ssh_host_seed[32]={%s};\nI64 ssh_auth_num=1;\nU8 ssh_auth_keys[32]={%s};\n" % ((b",".join([b"1"]*32),)*2)}}
PARTS["crashplace"] = (60, r'''
U0 (*g_look)(I64 from,I64 to);
U0 Main()
{
  I64 *places=KVar("mem_crash_places"),*ranges=KVar("mem_crash_ranges"),p0=places[0],r0=ranges[0],old,i,lo,m=0x1000000;
  g_look=KVar("MemCrashLook");
  Check(g_look && p0>m,"the record's place is %X",p0);
  old=*p0(I64 *);
  lo=p0-m;
  for (i=0;i<2;i++) {
    *p0(I64 *)=LOG_CRASH_MARK;
    ranges[0]=0;
    (*g_look)(lo,lo+4*m);
    Check(places[0]==p0,"the usual range: %X",places[0]);
    ranges[0]=0;
    (*g_look)(lo,lo+4*m+0x1000);	//One page more: the next 16 MB
    Check(places[0]==p0,"one page more, with a record: %X",places[0]);
    *p0(I64 *)=0;
    ranges[0]=0;
    (*g_look)(lo,lo+4*m+0x1000);
    Check(places[0]==p0+m,"one page more, without a record: %X",places[0]);
  }
  *p0(I64 *)=LOG_CRASH_MARK;
  ranges[0]=0;
  (*g_look)(lo-m-0x1000,lo-m-0x1000+4*m+0x1000);	//Its own place would be 16 MB below
  Check(places[0]==p0,"it begins earlier, with a record: %X",places[0]);
  *p0(I64 *)=old;
  places[0]=p0;
  ranges[0]=r0;
}
''')

def part(image, name, keep):
    limit, guest = PARTS[name]
    folder = ROOT / f"build/kern-{image.stem}-{name}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw, port = folder / "d.raw", folder / "port.txt"
    sv.tagged(image, raw)
    c = f"{raw}@@{sv.C*512}"
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    assert once.count(HOOK) == 1
    put = lambda f, data: sv.run("mcopy", "-o", "-i", c, "-", "::/" + f, data=data)  # noqa: E731
    put("Home/K.HC", (COMMON + guest + '\nSleep(8000);\nSay("BEGIN %s");\nMain;\ng_stop=TRUE;\nSay("END");\n' % name).encode())
    for f, data in FILES.get(name, {}).items():
        put(f, data)
    put("System/StartUp/Once.HC", once.replace(HOOK, b'User("#include \\"::/Home/K\\";\\n");\n' + HOOK))
    shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "v.fd")
    vm = subprocess.Popen(
        ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "3" if name == "lasttext" else "2", "-m", "1024", "-nic", "none",
         "-display", "none", "-monitor", "stdio", "-debugcon", f"file:{port}", "-global", "isa-debugcon.iobase=0xe9",
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/v.fd",
         "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0",
         *(["-audiodev", "none,id=a"] if name in ARGS else []), *(x for d in ARGS.get(name, []) for x in ("-device", d))],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)

    def say(text):
        vm.stdin.write(text.encode() + b"\n")
        vm.stdin.flush()

    def read():
        """What the test wrote. Not what the firmware did, before it."""
        text = port.read_text("latin-1") if port.exists() else ""
        at = text.find(f"BEGIN {name}\n")
        return text[at:].split("\n")[1:] if at >= 0 else None
    began, lines = time.time(), None
    since = began                            # when its own time begins: a slow start of the system isn't the part's fault
    try:
        while time.time() - since < (150 if lines is None else limit + 15):
            for _ in range(3):  # QEMU on this PC misses finished disk reads unless it is spoken to
                say("info status")
                time.sleep(.2)
            was, lines = lines, read()
            if was is None and lines is not None:
                since = time.time()
            if lines and "END" in lines:
                break
        say(f"screendump {folder}/end.ppm")
        time.sleep(1)
    finally:
        vm.kill()
        vm.wait()
    started = lines is not None
    lines = [x for x in lines or [] if x]
    if "END" in lines:
        lines = lines[:lines.index("END") + 1]
    bad = sum("FAIL" in x for x in lines)
    print(f"{name}:")
    for x in lines:
        if x != "END":
            print("  " + x)
    if name in STOPS:
        good = "END" not in lines and any(x.startswith("now") for x in lines)
        bad += not good
        print("  ok   the system stopped" if good else "  FAIL the system went on, or never got there")
    elif "END" not in lines:
        bad += 1
        print(f"  FAIL it stopped here: no answer {time.time()-since:.0f} s after it began, {since-began:.0f} s after the power came on" if started else "  FAIL it never began")
    if name in ("write", "openfile"):
        part_file = folder / "c.raw"
        with raw.open("rb") as f, part_file.open("wb") as g:
            f.seek(sv.C*512)
            g.write(f.read(307200*512))
        res = subprocess.run(["fsck.fat", "-n", part_file], capture_output=True, text=True).stdout
        lost = [x.strip() for x in res.split("\n") if "eclaimed" in x or "unused" in x or "orphan" in x]
        bad += bool(lost)
        print("  FAIL lost space: " + "; ".join(lost) if lost else "  ok   fsck.fat finds no lost space")
        part_file.unlink()
    if not bad and not keep:
        raw.unlink()
    sys.stdout.flush()
    return bad


def main():
    a = argparse.ArgumentParser()
    a.add_argument("image", type=Path)
    a.add_argument("parts", nargs="*", default=list(PARTS))
    a.add_argument("--keep", action="store_true", help="keep the disk also when nothing failed")
    o = a.parse_args()
    bad = sum(bool(part(o.image.resolve(), name, o.keep)) for name in o.parts)
    print(f"{bad} of {len(o.parts)} parts failed" if bad else f"all {len(o.parts)} parts passed")
    return bad


if __name__ == "__main__":
    sys.exit(bool(main()))
