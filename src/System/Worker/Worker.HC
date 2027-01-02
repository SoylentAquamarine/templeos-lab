#help_index "Settings;Network"
//Worker.HC - the test worker: this computer fetches test programs from one other computer, runs them and
//sends back what came out. For computers that CalicOS is tested on. See docs/BUILD.md, "The test worker".
//
//  WkRep;		//What it does now
//  WkSwitch(ON);	//On or off. Off ends a running job at once
//
//IT RUNS WHAT IT GETS WITH FULL RIGHTS. So: nothing happens until an address, a key and a name are set here,
//and it is switched on. It only ever calls that address, and never listens. Each job is signed with the other
//half of the key. Signed are its number, its kind, its limit, the sums of all its files, the name of the computer
//it is for and a number that we made up for this one question: an old answer fits no new question.
//
//A CRASH IS A RESULT. Before a job starts, its number is on the disk. If the computer starts again and
//the number is still there, the job is reported as the one that did it, and never runs again.
//
//The other side is tools/worker.py.

#define WK_SET_FILE	"::/etc/Worker.TXT"
#define WK_DIR		"::/Home/Worker"
#define WK_JOB_DIR	"::/Home/Worker/Job"
#define WK_STATE_FILE	"::/Home/Worker/State.TXT"
#define WK_OUT_MAX	0x40000
#define WK_OUT_HEAD	0x20000	//What stays when it is more: this much of its beginning, and at least as much
#define WK_OUT_TAIL	0x10000	//of its end
#define WK_NOTE_MAX	0x40000
#define WK_HDR_MAX	0x4000
#define WK_FILE_MAX	0x1000000
#define WK_FILES	64
#define WK_LIMIT_MAX	600	//Seconds
#define WK_QUIET	180	//Somebody used the keyboard or mouse: no new job for so many seconds
#define WK_CRASHES	3	//So many in a row, and it stops
#define WK_LAST		8	//Results that are remembered for the Control Panel

#define WK_LINES	256	//Lines of the log that are kept aside while a job runs: its last ones
#define WK_SUM		600	//Jobs that went well get one line together, after so many seconds
#define WK_STILL	100	//Tenths of a second. The clock stands still for so long while a job runs: the system hangs
#define WK_LEFT		0x100000 //So much memory gone after a job, and it is noted

#define WK_RING0	0
#define WK_RING3	1
#define WK_RESTART	2

#define WK_DOG_AT	0xFEB00000	//AMD's watchdog, as in Boot/UEFI/LdrExit.HC
#define WK_DOG_CHIP	0x790B1022

class CWkFile
{
  U8	name[40],sha[32];
  I64	size;
};

class CWk
{
  //What is set on this computer
  U8	host[32],name[32],key[32];
  I64	port;
  Bool	set,on;
  //What it does
  CTask	*task;
  U8	state[128],stop[128];
  I64	last,run,crashes;	//As in the state file. run: the job that was begun, 0: none
  Bool	restart;		//That one was only a restart
  I64	run_start,run_us;	//It began in this start of the system (log_start), at this time
  I64	touch_at,touch_key,touch_x,touch_y,used_at;
  //The job
  I64	num,kind,limit,files;
  U8	told[128];		//What the other side was told last about a pause. Empty: it is being asked
  I64	told_at;
  Bool	bye;			//It knows that we are off, or we tried
  I64	good,good_last,sum_at;	//Jobs that went well and aren't in the log yet
  I64	us,mem,mem_num,mem_at;	//When this job began; the memory in use when job mem_num began
  Bool	harmless,armed;		//armed: we set the watchdog
  U8	file[40],how[128];
  CWkFile *f;
  CTask *job;			//Looked at in the timer's interrupt
  I64	until,dead,began,ms,res;
  //What it printed
  U8	*out;
  I64	out_len,dollar;
  Bool	bad,err;		//It said FAIL or ERROR: in what was left out
  I64	asked;			//Questions that nobody was asked
  U8	ask[64];		//The first of them
  //A result that the other side doesn't have yet
  Bool	owed;
  I64	lasts;			//Results since the start
  U8	log[WK_LAST][160];
};
CWk wk;

class CWkLine
{
  I64	us,part,level;
  U8	text[LOG_TEXT+1];
};
CWkLine *wk_lines=MAlloc(WK_LINES*sizeof(CWkLine));
I64 wk_line_num=0,wk_line_lock=0;
MemSet(&wk,0,sizeof(CWk));
wk.used_at=-WK_QUIET*JIFFY_FREQ;
wk.f=CAlloc(WK_FILES*sizeof(CWkFile));
wk.out=MAlloc(WK_OUT_MAX+4);
U0 (*wk_reboot)()=UpdFun("RebootNow");

//================================ The settings: one file, read only here

U0 WkSetRead()
{/*Lines: "address 192.0.2.10 8771", "key" and 64 digits of hex, "name hp", "on". All of it must make
sense, or nothing counts.*/
  U8 *b,*s,*e,st[32];
  I64 n;
  Bool ok=TRUE,key=FALSE,on=FALSE;
  wk.set=wk.on=FALSE;
  *wk.host=*wk.name=0;
  wk.port=0;
  if (!FileFind(WK_SET_FILE) || !(b=FileRead(WK_SET_FILE))) return;
  s=b;
  while (*s && ok) {
    e=s;
    while (*e && *e!='\n') e++;
    if (*e) *e++=0;
    n=StrLen(s);
    if (n && s[n-1]=='\r') s[--n]=0;
    if (!StrNCmp(s,"address ",8)) {
      s+=8;
      n=0;
      while (n<31 && ('0'<=*s<='9' || *s=='.')) st[n++]=*s++;
      st[n]=0;
      StrCpy(wk.host,st);
      ok=*s++==' ' && n>=7;
      while (ok && '0'<=*s<='9' && wk.port<=0xFFFF) wk.port=wk.port*10+*s++-'0';
      if (*s || !(1<=wk.port<=0xFFFF)) ok=FALSE;
    } else if (!StrNCmp(s,"key ",4))
      ok=key=UpdHex(s+4,wk.key);
    else if (!StrNCmp(s,"name ",5)) {
      s+=5;
      n=0;
      while (n<31 && ('a'<=*s<='z' || '0'<=*s<='9' || *s=='-')) wk.name[n++]=*s++;
      wk.name[n]=0;
      if (*s) ok=FALSE;
    } else if (!StrCmp(s,"on")) on=TRUE;
    else if (*s && *s!='#' && StrCmp(s,"off")) ok=FALSE;
    s=e;
  }
  Free(b);
  wk.set=ok && key && *wk.host && *wk.name;
  wk.on=wk.set && on;
}

Bool WkSetWrite(Bool on)
{
  U8 *st,hex[65];
  I64 i;
  Bool ok;
  for (i=0;i<32;i++) StrPrint(hex+2*i,"%02x",wk.key[i]);
  st=MStrPrint("address %s %d\nname %s\nkey %s\n%s\n",wk.host,wk.port,wk.name,hex,"off");
  if (on) StrCpy(st+StrLen(st)-4,"on\n");
  ok=FileWrite(WK_SET_FILE,st,StrLen(st))!=0;
  Free(st);
  return ok;
}

//================================ What must survive a crash

Bool WkStateWrite()
{//On the disk itself when this comes back with TRUE
  U8 *st=MStrPrint("%d %d %d %d\n%s\n%d %d\n",wk.last,wk.run,wk.restart,wk.crashes,wk.stop,wk.run_start,wk.run_us);
  Bool (*flush)(),ok=FALSE;
  flush=UpdFun("SlotFlush");
  try {
    if (FileWrite(WK_STATE_FILE,st,StrLen(st)) && flush) ok=(*flush)();
  } catch {
    Fs->catch_except=TRUE;
    ok=FALSE;
  }
  Free(st);
  return ok;
}

U0 WkStop(U8 *why)
{
  StrCpy(wk.stop,why);
  LogPut(LP_UPDATE,LL_WARNING,"Test worker: stopped. %s",why);
  WkStateWrite;
}

U0 WkStateRead()
{
  U8 *b,*s,*e;
  I64 n;
  wk.last=wk.run=wk.crashes=wk.run_start=wk.run_us=0;
  wk.restart=FALSE;
  *wk.stop=0;
  if (!FileFind(WK_STATE_FILE)) return;
  b=FileRead(WK_STATE_FILE);
  s=b;
  if (!b || !('0'<=*b<='9') || !StrFirstOcc(b,"\n")) {
    //Nobody knows which job was the last one
    WkStop("The file " WK_STATE_FILE " can't be read.");
    Free(b);
    return;
  }
  wk.last=Str2I64(s,10,&s);
  wk.run=Str2I64(s,10,&s);
  wk.restart=Str2I64(s,10,&s)!=0;
  wk.crashes=Str2I64(s,10,&s);
  if (*s=='\n') {
    s++;
    if (e=StrFirstOcc(s,"\n")) {
      *e++=0;
      if ('0'<=*e<='9') {	//An older version didn't write these
	wk.run_start=Str2I64(e,10,&e);
	wk.run_us=Str2I64(e);
      }
    }
    n=StrLen(s);
    if (n>127) s[127]=0;
    StrCpy(wk.stop,s);
  }
  Free(b);
}

//================================ The watchdog: known by its chip, not by the computer

U32 *wk_dog=NULL;
if (PCIReadU32(0,0x14,0,0)==WK_DOG_CHIP) wk_dog=MmioMap(WK_DOG_AT,8);

U32 *WkDog()
{//NULL: this computer has none that we know, or the firmware switched it off
  if (!wk_dog || wk_dog[0]==0xFFFFFFFF || wk_dog[0]&8) return NULL;
  return wk_dog;
}

Bool WkDogRuns()
{//Somebody else has set it
  U32 *w=WkDog;
  if (!w) return FALSE;
  return w[0]&1;
}

Bool WkDogArm(I64 sec)
{
  U32 *w=WkDog,v;
  if (!w) return FALSE;
  v=w[0];
  w[0]=v;		//Clears "fired"
  v=w[0]&~6;
  w[0]=v&~1;
  w[1]=sec;
  w[0]=v|1;
  w[0]=v|0x81;		//A write of its own, or it won't count
  wk.armed=(w[0]&3)==1;
  return wk.armed;
}

U0 WkDogStop()
{//Only if it was us
  U32 *w=WkDog;
  if (w && wk.armed) w[0]=w[0]&~3;
  wk.armed=FALSE;
}

//================================ In the timer's interrupt, a thousand times a second, while a job runs

Bool WkOwnCode(CTask *task)
{//Is it in the job's own code, and not in the middle of something in the system?
  CHeapCtrl *hc=task->code_heap;
  CMemBlk *b;
  if (Bt(&hc->locked_flags,HClf_LOCKED)) return FALSE;
  for (b=hc->next_mem_blk;b!=&hc->next_mem_blk;b=b->next)
    if (b(U8 *)<=task->rip<b(U8 *)+b->pags*MEM_PAG_SIZE) return TRUE;
  return FALSE;
}

U0 WkReset()
{/*A job took the system down: start again, and keep the crash record in memory (Kernel/Log.HC) for WkRecord.
RebootNow's reset can be a full one, where memory loses its power (bit 3, as firmware leaves it on an HP). This is the
warm one. If nothing happens, RebootNow.*/
  I64 v;
  CLI
  WBINVD
  *0x472(U16 *)=0x1234;	//An old BIOS leaves memory alone then
  v=InU8(0xCF9)&~0xE;
  OutU8(0xCF9,v|2);
  Busy(50);
  OutU8(0xCF9,v|6);
  Busy(100000);
  if (wk_reboot) (*wk_reboot)();
}

I64 wk_still=0,wk_still_at=0,wk_lapic=0;

U0 WkWatch(CTask *)
{//In the second processor's timer interrupt, while a job runs. The first one counts the ticks (cnts.jiffies, not a
//clock that could be read wrongly). If they stand still, it hangs with interrupts off, perhaps while the debugger
//looks for the callers, and nobody else would notice
  if (!wk.job) return;
  if (cnts.jiffies!=wk_still_at) {
    wk_still_at=cnts.jiffies;
    wk_still=0;
  } else if (++wk_still>WK_STILL) WkReset;
}

I64 WkOwnTimer(U8 *on)
{//Runs on the second processor. Its ticks are sent by the first one, and a hang stops those too. So while a job runs
//it has its own timer as well, ten times a second. wk_lapic: what that counts in a tenth of a second
  U8 *a=dev.uncached_alias;
  *(a+LAPIC_LVT_TIMER)(U32 *)=0x10000;	//Masked
  *(a+LAPIC_BASE+0x3E0)(U32 *)=3;		//Divided by 16
  if (!wk_lapic) {
    *(a+LAPIC_BASE+0x380)(U32 *)=0xFFFFFFFF;
    Busy(20000);
    wk_lapic=5*(0xFFFFFFFF-*(a+LAPIC_BASE+0x390)(U32 *));
  }
  *(a+LAPIC_BASE+0x380)(U32 *)=0;
  if (on && wk_lapic) {
    *(a+LAPIC_LVT_TIMER)(U32 *)=0x20000|I_TIMER;	//Again and again
    *(a+LAPIC_BASE+0x380)(U32 *)=wk_lapic;
  }
  return 0;
}

U0 WkWatchSet(Bool on)
{//Not while the profiler has that place
  U0 (*f)(CTask *task);
  f=&WkWatch;
  if (mp_cnt<2) return;
  wk_still=0;
  if (on) {
    if (!cpu_structs[1].profiler_timer_irq) {
      cpu_structs[1].profiler_timer_irq=f;
      JobQue(&WkOwnTimer,1,1);
    }
  } else if (cpu_structs[1].profiler_timer_irq==f) {
    cpu_structs[1].profiler_timer_irq=NULL;
    JobQue(&WkOwnTimer,0,1);
  }
}

Bool WkTick(CTask *task)
{/*Programs with full rights are never interrupted for others. A job is: where it is in its own code, the next
task gets its turn, so the desktop and SSH go on while it works. And one that never ends is ended here.
TRUE: the next task's turn.*/
  Bool own;
  if (!wk.job) return FALSE;
  if (cnts.jiffies>wk.dead) WkReset;	//It couldn't be ended, or the system waits in the debugger
  if (task!=wk.job) return FALSE;
  own=WkOwnCode(task);
  if (cnts.jiffies>wk.until && (own || cnts.jiffies>wk.until+5*JIFFY_FREQ)) {
    LBts(&task->task_flags,TASKf_KILL_TASK);	//Ended when this interrupt goes back to it
    return FALSE;
  }
  return own && !Bt(&sys_semas[SEMA_SINGLE_USER],0);
}

asm {
_WK_TICK::		//IRQ_TIMER (Kernel/KInts.HC) goes on with the task in RSI
	PUSH	RSI
	CALL	&WkTick
	TEST	AL,AL
	JZ	@@05
	MOV	RSI,U64 CTask.next_task[RSI]
@@05:	RET1	8
}
_extern _WK_TICK U0 WkTickAsm(CTask *task);

//================================ What the job prints

Bool WkBad()
{//Does it say itself that something failed? "ERROR:" is the compiler. A test that provokes one says PASS
  wk.out[wk.out_len]=0;
  if (StrMatch("ERROR:",wk.out)) wk.err=TRUE;
  if (StrMatch("FAIL",wk.out)) wk.bad=TRUE;
  return wk.bad || wk.err && !StrMatch("PASS",wk.out);
}

U0 WkCut()
{//Too much was printed. The middle goes: how a test ended is in its last lines
  U8 *st="\n[more was printed here than there is room for]\n";
  I64 n=StrLen(st);
  WkBad;
  MemCpy(wk.out+WK_OUT_HEAD,st,n);
  MemCpy(wk.out+WK_OUT_HEAD+n,wk.out+wk.out_len-WK_OUT_TAIL,WK_OUT_TAIL);
  wk.out_len=WK_OUT_HEAD+n+WK_OUT_TAIL;
}

U0 WkChar(I64 ch)
{//Commands of documents ($$FG$$ and so on) are left out. $$$$ is a dollar sign. As in Ssh.HC
  if (ch=='$$') {
    if (wk.dollar==1) wk.dollar=0;
    else {
      wk.dollar=!wk.dollar;
      return;
    }
  } else if (wk.dollar) {
    wk.dollar=2;
    return;
  }
  if (ch>=32 || ch=='\n' || ch=='\t') {
    if (wk.out_len==WK_OUT_MAX) WkCut;
    wk.out[wk.out_len++]=ch;
  }
}

Bool WkMine()
{//The job, a task it started, or the worker itself. None of them has a window. (A ring 3 job has)
  return Fs==wk.task || wk.job && wk.kind==WK_RING0 && (Fs==wk.job || Fs->parent_task==wk.job);
}

Bool WkNobody(U8 *what)
{//For Unattended (DocForm.HC): is this the job, or a task below it? Then nobody is asked. WkRun adds a line to its output
  CTask *t=Fs;
  I64 i;
  if (!wk.job) return FALSE;
  for (i=0;i<16 && t && t!=wk.job;i++) t=t->parent_task;
  if (!t || t!=wk.job) return FALSE;
  if (!wk.asked++) {
    MemSet(wk.ask,0,64);
    MemCpy(wk.ask,what,MinI64(StrLen(what),63));
  }
  return TRUE;
}
fp_nobody=&WkNobody;

U0 WkAsked()
{
  U8 *st,*s;
  if (!wk.asked) return;
  st=MStrPrint("\nA test job asks nobody. Times it wanted to: %d, each taken as a no. The first was for %s.\n",wk.asked,wk.ask);
  wk.dollar=0;
  for (s=st;*s;s++) WkChar(*s);
  Free(st);
}

Bool WkAside(I64 part,I64 level,I64 us,U8 *text,I64 len)
{/*The log asks before it takes a line (LogPutTxt). Lines about the job's own code, from the job itself or a task
below it, wait here until it is known how the job ended: WkLogOut. Thousands of good jobs a day would push out what
is needed after a crash. Lines of anybody else go into the log as always. Also in interrupts: it never waits long.*/
  CTask *t=Fs;
  CWkLine *l;
  I64 i;
  if (!wk.job || part!=LP_COMPILER && part!=LP_PROGRAM && (part!=LP_KERNEL || StrNCmp(text,"Except:",7))) return FALSE;
  for (i=0;i<16 && t && t!=wk.job;i++) t=t->parent_task;
  if (!t || t!=wk.job) return FALSE;
  PUSHFD
  CLI
  for (i=0;i<100000 && LBts(&wk_line_lock,0);i++)
    PAUSE
  if (i<100000) {
    l=&wk_lines[wk_line_num++%WK_LINES];
    l->us=us;
    l->part=part;
    l->level=level;
    len=MinI64(len,LOG_TEXT);
    MemCpy(l->text,text,len);
    l->text[len]=0;
    LBtr(&wk_line_lock,0);
  }
  POPFD
  return i<100000;
}

U0 WkSum()
{//One line for all that went well
  if (wk.good) LogPut(LP_PROGRAM,LL_NOTE,"Test worker: %d test jobs, all ok. The last one was %d",wk.good,wk.good_last);
  wk.good=0;
}

U0 WkLogOut()
{//A job that didn't go well: all about it
  CWkLine *l;
  I64 i,n=wk_line_num;
  WkSum;
  if (wk.us) {
    LogPut(LP_PROGRAM,LL_NOTE,"Test worker: job %d began at %d.%03d, lines about it: %d",wk.num,
	  wk.us/1000000,wk.us/1000%1000,n);
    if (n>WK_LINES) LogPut(LP_PROGRAM,LL_NOTE,"Test worker: these are the last %d",WK_LINES);
  }
  for (i=MaxI64(n-WK_LINES,0);i<n;i++) {
    l=&wk_lines[i%WK_LINES];
    LogPut(l->part,l->level,"Job %d, %d.%03d: %s",wk.num,l->us/1000000,l->us/1000%1000,l->text);
    if (n>100) Sleep(25);	//The log takes 50 a second
  }
}

Bool WkPutKey(I64 ch,I64 sc)
{
  no_warn sc;
  if (!WkMine) return FALSE;
  if (Fs!=wk.task && 0<ch<256) WkChar(ch);
  return TRUE;
}

Bool WkPutS(U8 *st)
{
  //The debugger waits for somebody at the keyboard, with the clock stopped. Nobody is there: start again. The
  //crash record is complete by now, with the callers (Fault2), and WkCrashed reports it. If looking for them
  //crashed too, that brings us here a second time; if it hangs, WkWatch or the watchdog ends it
  if (wk.job && IsDbgMode && StrMatch("CalicOS Debugger",st)) WkReset;
  if (!WkMine) return FALSE;
  if (Fs!=wk.task)
    while (*st) WkChar(*st++);
  return TRUE;
}

//================================ One job

U0 WkJobTask(I64)
{
  LBts(&Fs->task_flags,TASKf_CATCH_FAULTS);
  while (Fs!=wk.job) Yield;
  try {
    Cd(WK_JOB_DIR);
    ExeFile(wk.file);
    StrCpy(wk.how,"ok");
  } catch {
    Fs->catch_except=TRUE;
    if (Fs->except_ch=='Fault') StrPrint(wk.how,"crashed: fault %d at %p",crash_num,crash_rip);
    else StrPrint(wk.how,"threw %c",Fs->except_ch);
  }
}

U0 WkDocOut(CTask *t)
{//What stands in the job's window
  U8 *b=NULL,*s;
  CDoc *doc=t->put_doc;
  if (!doc || doc->doc_signature!=DOC_SIGNATURE_VAL) return;
  try
    b=DocSave(doc);
  catch
    Fs->catch_except=TRUE;
  wk.out_len=wk.dollar=0;
  wk.bad=wk.err=FALSE;
  if (s=b)
    while (*s) WkChar(*s++);
  Free(b);
}

Bool WkLines()
{//A file of lines for the command line, not a program
  I64 n=StrLen(wk.file);
  return n>4 && !StrCmp(wk.file+MaxI64(n-4,0),".TXT");
}

//R3App and R3Shell are loaded after this file, so the window of a ring 3 job gets these two as text. A program runs
//there as any other of a person's, behind the walls. Lines are typed at the command line, which is behind them too.
#define WK_R3_PROG	"WkR3Begin;wk.res=R3App(\"" WK_JOB_DIR "/%s\");WkR3End;\n"
#define WK_R3_LINES	"WkR3Begin;wk.res=R3Shell(FileRead(\"" WK_JOB_DIR "/%s\"));WkR3End;\n"

U0 WkWindow(I64)
{/*The window of a ring 3 job, as User() makes one, but it never takes the keyboard from what the person is doing:
it can't have the focus, and it isn't put on top.*/
  Fs->win_inhibit=WIG_USER_TASK_DFT|WIF_SELF_FOCUS;
  DocTermNew;
  LBts(&Fs->display_flags,DISPLAYf_SHOW);
  WinZBufUpdate;
  UserTaskCont;
}

U0 WkR3Begin()
{
  while (Fs!=wk.job) Yield;
  WinTitle("Test job");
  DocClear;
}

U0 WkR3End()
{
  WkDocOut(Fs);
  if (wk.res==R3_FAULTED) StrCpy(wk.how,"crashed in ring 3");
  else if (wk.res==R3_STOPPED) StrCpy(wk.how,"stopped");
  else if (WkLines) StrCpy(wk.how,"ok, all lines");	//Lines may fail: that the system goes on is what counts
  else if (wk.res) StrPrint(wk.how,"failed: result %d",wk.res);
  else StrCpy(wk.how,"ok");
  Exit;
}

U0 WkSay(U8 *fmt,...)
{
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  st[MinI64(StrLen(st),127)]=0;
  StrCpy(wk.state,st);
  Free(st);
}

U0 WkDone()
{//The result is known. The other side gets it next
  U8 *st=wk.log[wk.lasts%WK_LAST];
  wk.owed=TRUE;
  WkSay("Waiting: job %d has ended",wk.num);
  wk.out[wk.out_len]=0;
  if (wk.kind!=WK_RESTART && !StrNCmp(wk.how,"ok",2)) {
    if (!wk.good++) wk.sum_at=cnts.jiffies;
    wk.good_last=wk.num;
  } else {
    WkLogOut;
    LogPut(LP_PROGRAM,LL_NOTE,"Test worker: job %d: %s, %d ms",wk.num,wk.how,wk.ms);
  }
  wk_line_num=0;
  StrPrint(st,"%d: %s, %d ms",wk.num,wk.how,wk.ms);
  wk.lasts++;
}

Bool WkGone(CTask *t,I64 num)
{
  return !TaskValidate(t) || t->task_num!=num;
}

U0 WkRun()
{//Everything about it was checked. It is noted on the disk, then it runs
  CTask *t;
  I64 num;
  U8 *why=NULL;
  wk.out_len=wk.dollar=wk.ms=wk_line_num=wk.asked=0;
  wk.us=LogTime;
  wk.bad=wk.err=FALSE;
  *wk.how=0;
  wk.last=wk.run=wk.num;
  wk.run_start=log_start;
  wk.run_us=wk.us;
  wk.restart=wk.kind==WK_RESTART;
  if (!WkStateWrite) {
    wk.run=0;
    StrCpy(wk.how,"not run: its number can't be written on the disk");
    WkDone;
    WkStop("The disk can't keep the number of a job.");
    return;
  }
  if (wk.kind==WK_RESTART) {
    WkSum;
    LogPut(LP_PROGRAM,LL_NOTE,"Test worker: job %d, a restart",wk.num);
    ShutDown(SD_RESTART|SDF_MUST,0,"the test worker");
    Sleep(120000);
    wk.run=0;
    StrCpy(wk.how,"the restart didn't happen");
    WkStateWrite;
    WkDone;
    return;
  }
  WkSay("Running job %d",wk.num);
  wk.began=cnts.jiffies;
  wk.until=wk.began+wk.limit*JIFFY_FREQ;
  wk.dead=wk.until+30*JIFFY_FREQ;
  if (!WkDogArm(wk.limit+45) && !wk.harmless) {
    wk.run=0;
    StrCpy(wk.how,"not run: the watchdog doesn't start");
    WkStateWrite;
    WkDone;
    return;
  }
  num=sys_code_bp->used_u8s;	//Only when nothing came between: then it was the job
  if (wk.mem_num && cnts.jiffies-wk.mem_at<10*JIFFY_FREQ && num-wk.mem>WK_LEFT)
    LogPut(LP_PROGRAM,LL_WARNING,"Test worker: job %d left %d KB of memory behind",wk.mem_num,(num-wk.mem)>>10);
  wk.mem=num;
  if (wk.kind==WK_RING3) {
    t=Spawn(&WkWindow,NULL,"Test job");
    TaskWait(t);
    if (WkLines) XTalk(t,WK_R3_LINES,wk.file);
    else XTalk(t,WK_R3_PROG,wk.file);
  }
  else t=Spawn(&WkJobTask,NULL,"Test job",,Fs,0x80000);
  num=t->task_num;
  wk.job=t;
  fp_log_aside=&WkAside;
  cpu_structs[0].profiler_timer_irq=&WkTickAsm;
  WkWatchSet(TRUE);
  while (!WkGone(t,num)) {
    if (!why) {
      if (!wk.on) why="stopped: the worker was switched off";
      else if (cnts.jiffies>wk.until) why="overran its time and was ended";
      if (why) {
	if (wk.kind==WK_RING3) WkDocOut(t);
	Kill(t,FALSE);
      }
    }
    Sleep(10);
  }
  cpu_structs[0].profiler_timer_irq=NULL;
  WkWatchSet(FALSE);
  fp_log_aside=NULL;
  wk.job=NULL;
  WkDogStop;
  wk.mem_num=wk.num;
  wk.mem_at=cnts.jiffies;
  wk.ms=(cnts.jiffies-wk.began)*1000/JIFFY_FREQ;
  WkAsked;
  wk.out[wk.out_len]=0;
  if (!*wk.how) {
    if (why) StrCpy(wk.how,why);
    else if (cnts.jiffies>wk.until) StrCpy(wk.how,"overran its time and was ended");
    else StrCpy(wk.how,"ended without a result: no memory, or it called Exit");
  } else if (!StrCmp(wk.how,"ok") && WkBad)
    StrCpy(wk.how,"failed");
  wk.run=wk.crashes=0;
  WkStateWrite;
  WkDone;
}

U8 *WkPlain(U8 *d,U8 *s,I64 max)
{//Text that may come from a program: one line, only ordinary signs. Where it ends
  while (*s && max-->0) {
    if (CH_SPACE<=*s<=126) *d++=*s;
    else *d++='.';
    s++;
  }
  *d=0;
  return d;
}

Bool WkRecord()
{/*The start before this one may have left a crash record in memory. LogCrashLook has checked its sum and each line.
It counts only if it is from the start in which the job began, and from after that. Then what happened goes into wk.how,
and all of its lines are the output.*/
  CLogCrash *h=log_crash_old;
  CLogRec *rec;
  I64 at,n=0;
  U8 *d;
  if (log_crash_found!=1 || !h || !wk.run_start || h->start!=wk.run_start) return FALSE;
  for (at=sizeof(CLogCrash);at<h->size;at+=rec->size) {
    rec=h(U8 *)+at;
    n++;
  }
  n-=h->cnt;	//These come before the crash's own lines
  for (at=sizeof(CLogCrash);at<h->size && n>0;at+=rec->size) {
    rec=h(U8 *)+at;
    n--;
  }
  if (n || at>=h->size) return FALSE;
  rec=h(U8 *)+at;
  if (rec->part!=LP_CRASH || rec->us+1000000<wk.run_us) return FALSE;	//Without an HPET its clock is a little off
  StrCpy(wk.how,"crashed the system: ");
  d=WkPlain(wk.how+20,rec->text,70);
  StrCpy(d,", in ");
  WkPlain(d+5,rec->task,30);
  d=wk.out;
  for (at=sizeof(CLogCrash);at<h->size && d<wk.out+WK_OUT_MAX-2*LOG_TEXT;at+=rec->size) {
    rec=h(U8 *)+at;
    StrPrint(d,"%d ms, ",rec->us/1000);
    d=WkPlain(d+StrLen(d),rec->task,TASK_NAME_LEN);
    *d++=':';
    *d++=CH_SPACE;
    d=WkPlain(d,rec->text,LOG_TEXT);
    *d++='\n';
  }
  *d=0;
  wk.out_len=d-wk.out;
  return TRUE;
}

U0 WkCrashed()
{//After a start: did the last job take the computer down?
  wk.num=wk.run;
  wk.ms=wk.out_len=wk.us=wk_line_num=0;
  wk.kind=WK_RING0;
  if (wk.restart) StrCpy(wk.how,"ok");
  else {
    wk.crashes++;
    if (!WkRecord) StrCpy(wk.how,"the computer hung or restarted");
    LogPut(LP_UPDATE,LL_WARNING,"Test worker: job %d: %s",wk.num,wk.how);
  }
  wk.run=0;
  wk.restart=FALSE;
  WkStateWrite;
  WkDone;
  if (wk.crashes>=WK_CRASHES) WkStop("Several jobs in a row took the computer down.");
}

//================================ The other computer

I64 wk_rule=-1;

I64 wk_conn=-1;

I64 WkCall(I64 ms=20000)
{
  wk_conn=TCPConnect(wk.host,wk.port,ms);
  return wk_conn;
}

U0 WkHangUp()
{//Ends the connection AND waits until that is done. The firewall's rule goes next: without it our last packets
//are refused, and the network's task tries them again, a thousand times a second, for 20 seconds
  CTCP *c;
  I64 gen,t=cnts.jiffies+3*JIFFY_FREQ;
  if (wk_conn<0) return;
  c=&tcp_conns[wk_conn&0xFF];
  gen=wk_conn>>8;
  TCPClose(wk_conn);
  wk_conn=-1;
  while (c->gen==gen && c->state==TCPS_OPEN && cnts.jiffies<t) Sleep(10);
  if (c->gen==gen && c->state==TCPS_OPEN) TCPBreak(c,"",TRUE);
}

U0 WkRuleAdd()
{//Only this address and port, and only while we talk. No rule may move: see SshcRuleDel
  U8 *st=MStrPrint("allow tcp %s %d Test worker",wk.host,wk.port);
  CFwRule r;
  I64 i;
  wk_rule=-1;
  if (FwParseLine(st,&r)) {
    for (i=0;i<fw.rule_num && fw_rules[i].proto!=0xFF;i++);
    if (i<FW_RULE_NUM) {
      MemCpy(&fw_rules[i],&r,sizeof(CFwRule));
      if (i==fw.rule_num) fw.rule_num++;
      wk_rule=i;
    }
  }
  Free(st);
}

U0 WkRuleDel()
{
  CFwRule *r;
  if (wk_conn>=0) {	//Only after an error, or when the task was ended
    TCPAbort(wk_conn);
    wk_conn=-1;
  }
  if (wk_rule<0) return;
  r=&fw_rules[wk_rule];
  if (wk_rule<fw.rule_num && !StrCmp(r->why,"Test worker")) {	//FwLoad may have thrown it away
    MemSet(r,0,sizeof(CFwRule));
    r->proto=0xFF;		//No packet has this
    r->mask=0xFFFFFFFF;
    while (fw.rule_num && fw_rules[fw.rule_num-1].proto==0xFF) fw.rule_num--;
  }
  wk_rule=-1;
}

Bool WkTake(I64 c,U8 *dst,I64 n)
{
  I64 k;
  while (n>0) {
    if (!wk.on || (k=TCPRecv(c,dst,n,20000))<=0) return FALSE;
    dst+=k;
    n-=k;
  }
  return TRUE;
}

Bool WkLine(I64 c,U8 *dst,I64 size)
{
  I64 n=0;
  while (n<size-1) {
    if (TCPRecv(c,dst+n,1,20000)!=1) return FALSE;
    if (dst[n]=='\n') {
      dst[n]=0;
      return TRUE;
    }
    n++;
  }
  return FALSE;
}

Bool WkSend()
{//The result we owe. TRUE: the other side has it
  U8 *ask,*note=NULL,st[16];
  I64 c,n=0;
  Bool ok=FALSE;
  if (wk.num && FileFind(WK_JOB_DIR "/Note.TXT")) note=FileRead(WK_JOB_DIR "/Note.TXT",&n);
  n=MinI64(n,WK_NOTE_MAX);
  if ((c=WkCall)>=0) {
    ask=MStrPrint("DONE %s %d %d %d %d %s-%s %s\n",wk.name,wk.num,wk.ms,wk.out_len,n,SetAboutVer,SetAboutRev,wk.how);
    //In an if: as a value all of it would be worked out, also after one that failed
    if (TCPSend(c,ask,StrLen(ask))==StrLen(ask) && TCPSend(c,wk.out,wk.out_len)==wk.out_len &&
	  (!n || TCPSend(c,note,n)==n) && WkLine(c,st,16) && !StrCmp(st,"OK")) ok=TRUE;
    Free(ask);
    WkHangUp;
  }
  Free(note);
  return ok;
}

Bool WkNum(U8 **_s,U8 *lit,I64 *_n)
{//A line: a word and a number
  U8 *s;
  I64 n=0,k=0;
  if (!UpdLit(_s,lit)) return FALSE;
  s=*_s;
  while ('0'<=*s<='9' && k<12) {
    n=n*10+*s++-'0';
    k++;
  }
  *_s=s;
  *_n=n;
  return k>0;
}

Bool WkName(U8 **_s,U8 *dst)
{//A file's name: no folder, nothing hidden
  U8 *s=*_s;
  I64 n=0;
  while (n<37 && ('a'<=*s<='z' || 'A'<=*s<='Z' || '0'<=*s<='9' || *s=='_' || *s=='-' || *s=='.' && n)) dst[n++]=*s++;
  dst[n]=0;
  *_s=s;
  return n>0;
}

U8 *WkRead(U8 *s,U8 *nonce)
{//What was signed. It is written in exactly one way. NULL: all of it is right
  U8 st[80];
  I64 i,n;
  CWkFile *f;
  if (!UpdLit(&s,"CalicOS-Job-1\nanswer ") || !UpdLit(&s,nonce)) return "it is an answer to another question";
  if (!UpdLit(&s,"\nfor ") || !UpdLit(&s,wk.name) || *s!='\n') return "it is for another computer";
  if (!WkNum(&s,"\nnumber ",&wk.num)) return "no number";
  if (wk.num<=wk.last) return "it is an old one";
  if (UpdLit(&s,"\nkind ring0\n")) wk.kind=WK_RING0;
  else if (UpdLit(&s,"\nkind ring3\n")) wk.kind=WK_RING3;
  else if (UpdLit(&s,"\nkind restart\n")) wk.kind=WK_RESTART;
  else return "this version doesn't know its kind";
  if (!WkNum(&s,"limit ",&wk.limit) || !(1<=wk.limit<=WK_LIMIT_MAX)) return "no good limit";
  if (!WkNum(&s,"\nharmless ",&n)) return "harmless or not?";
  wk.harmless=n==1;
  if (!wk.harmless && !WkDog) return "it may hang, and there is no watchdog here";
  if (!UpdLit(&s,"\nrun ") || !WkName(&s,wk.file)) return "no file to run";
  if (!WkNum(&s,"\nfiles ",&wk.files) || wk.files>WK_FILES) return "too many files";
  for (i=0;i<wk.files;i++) {
    f=&wk.f[i];
    if (!UpdLit(&s,"\nfile ") || !WkName(&s,f->name) || !WkNum(&s," ",&f->size) || f->size>WK_FILE_MAX ||
	  *s++!=' ') return "a file's line makes no sense";
    for (n=0;n<64 && *s;n++) st[n]=*s++;
    st[n]=0;
    if (!UpdHex(st,f->sha)) return "a file's sum makes no sense";
  }
  if (!UpdLit(&s,"\nend\n") || *s) return "there is more than there should be";
  return NULL;
}

U8 *WkJobGet(I64 c,I64 len,U8 *nonce)
{//NULL: a good job, and its files are in the folder
  U8 *b=CAlloc(len+1),sig[64],sha[32],*why=NULL,*to;
  I64 i;
  CWkFile *f;
  if (!WkTake(c,sig,64) || !WkTake(c,b,len)) why="the connection broke off";
  else if (!Ed25519Verify(sig,b,len,wk.key)) why="it isn't signed with our key";
  else if (StrLen(b)!=len) why="it makes no sense";
  else why=WkRead(b,nonce);
  Free(b);
  if (why) return why;
  if (!FileFind(WK_JOB_DIR,,FUF_JUST_DIRS)) DirMk(WK_JOB_DIR);
  Del(WK_JOB_DIR "/*");
  for (i=0;i<wk.files && !why;i++) {
    f=&wk.f[i];
    b=MAlloc(f->size+1);
    if (!WkTake(c,b,f->size)) why="the connection broke off";
    else {
      Sha256(b,f->size,sha);
      if (MemCmp(sha,f->sha,32)) why="a file isn't what was signed";
      else {
	to=MStrPrint("%s/%s",WK_JOB_DIR,f->name);
	if (!FileWrite(to,b,f->size)) why="the disk is full, or gives errors";
	Free(to);
      }
    }
    Free(b);
  }
  return why;
}

I64 WkAsk()
{//Is there a job? 0: yes, and all is checked. Otherwise: ask again in so many seconds
  U8 *ask,st[128],nonce[40],*why;
  I64 c,res=30,n;
  if ((c=WkCall)<0) {
    WkSay("Waiting: %s:%d doesn't answer",wk.host,wk.port);
    return res;
  }
  StrPrint(nonce,"%016X%016X",NetRand,NetRand);
  ask=MStrPrint("NEXT %s %s %d %s-%s\n",wk.name,nonce,WkDog!=NULL,SetAboutVer,SetAboutRev);
  TCPSend(c,ask,StrLen(ask));
  Free(ask);
  if (!WkLine(c,st,128)) WkSay("Waiting: %s:%d said nothing",wk.host,wk.port);
  else if (!StrNCmp(st,"NONE ",5)) {
    res=ClampI64(Str2I64(st+5),1,600);
    WkSay("Waiting: nothing to do");
  } else if (!StrNCmp(st,"JOB ",4)) {
    n=Str2I64(st+4);
    if (!(1<=n<=WK_HDR_MAX)) why="it is too long";
    else why=WkJobGet(c,n,nonce);
    if (why) {
      WkSay("Waiting: a job was refused, %s",why);
      LogPut(LP_UPDATE,LL_WARNING,"Test worker: a job was refused, %s",why);
    } else
      res=0;
  } else
    WkSay("Waiting: %s:%d isn't a test server",wk.host,wk.port);
  WkHangUp;
  return res;
}

Bool WkTell(U8 *what,I64 ms=5000)
{//That no job is wanted, and why. Or a pause looks like a computer that hangs. FALSE: nobody heard it
  U8 *ask,st[16];
  I64 c;
  Bool ok=FALSE;
  if (!wk.set) return FALSE;	//The settings were taken away meanwhile: then it calls nobody
  WkRuleAdd;
  if ((c=WkCall(ms))>=0) {
    ask=MStrPrint("SAYS %s %s-%s %s\n",wk.name,SetAboutVer,SetAboutRev,what);
    if (TCPSend(c,ask,StrLen(ask))==StrLen(ask) && WkLine(c,st,16) && !StrCmp(st,"OK")) ok=TRUE;
    Free(ask);
    WkHangUp;
  }
  WkRuleDel;
  return ok;
}

I64 WkPaused()
{//WkMay said no. Look again in so many seconds
  WkSum;
  if (!net.up || !net.ip) return 1;
  if (!StrCmp(wk.told,wk.state) && cnts.jiffies-wk.told_at<300*JIFFY_FREQ) return 1;
  StrCpy(wk.told,wk.state);
  wk.told_at=cnts.jiffies;
  if (!WkTell(wk.state)) {
    *wk.told=0;
    return 30;
  }
  return 1;
}

//================================ The task

U0 WkTouched()
{//Did somebody use the keyboard or the mouse?
  if (kbd.cnt!=wk.touch_key || ms.pos.x!=wk.touch_x || ms.pos.y!=wk.touch_y || ms.lb || ms.rb) {
    if (wk.touch_at) wk.used_at=cnts.jiffies;	//The first look only learns where the mouse is
    wk.touch_key=kbd.cnt;
    wk.touch_x=ms.pos.x;
    wk.touch_y=ms.pos.y;
  }
  wk.touch_at=cnts.jiffies;
}

Bool WkMay()
{//May it ask for a job now?
  I64 (*trying)();
  trying=UpdFun("SlotTrying");
  if (*wk.stop) WkSay("Stopped: %s",wk.stop);
  else if (!net.up || !net.ip) WkSay("Waiting for the network");
  else if (upd.busy) WkSay("Waiting: an update is running");
  else if (trying && (*trying)() || WkDogRuns) WkSay("Waiting: a new version is being tried, or a test uses the watchdog");
  else if (sd_state) WkSay("Waiting: the computer is shutting down");
  else if (cnts.jiffies-wk.used_at<WK_QUIET*JIFFY_FREQ) WkSay("Waiting: somebody uses this computer");
  else if (cpu_structs[0].profiler_timer_irq) WkSay("Waiting: the profiler runs");
  else return TRUE;
  return FALSE;
}

U0 WkNap(I64 sec)
{
  I64 t=cnts.jiffies+sec*JIFFY_FREQ;
  while (wk.on && cnts.jiffies<t) {
    WkTouched;
    Sleep(100);
  }
}

U0 WkClean()
{//However a job or the worker ended: nothing of it stays in the timer's interrupt, and no watchdog
  CTask *t;
  PUSHFD
  CLI
  t=wk.job;
  if (t) cpu_structs[0].profiler_timer_irq=fp_log_aside=NULL;
  wk.job=NULL;
  POPFD
  WkWatchSet(FALSE);
  WkDogStop;
  WkRuleDel;
  if (t) Kill(t,FALSE);
  if (wk.run && !wk.restart) {	//The shutdown ends this task too. That restart is the job, and isn't over
    wk.run=0;
    WkStateWrite;
  }
}

U0 WkEnded()
{//The last thing the worker's task does, also when somebody ends it in the task manager
  WkClean;
  if (wk.task==Fs) wk.task=NULL;
  Exit;
}

U0 WkTask(I64)
{
  I64 wait;
  while (Fs!=wk.task) Yield;
  Fs->task_end_cb=&WkEnded;
  if (wk.run) WkCrashed;
  WkNap(5);
  while (wk.on || wk.owed || !wk.bye) {
    wait=1;
    if (wk.good && cnts.jiffies-wk.sum_at>=WK_SUM*JIFFY_FREQ) WkSum;
    try {
      if (wk.owed) {
	wait=30;
	if (!net.up || !net.ip) wait=1;
	else {
	  WkRuleAdd;
	  if (WkSend) {
	    wk.owed=FALSE;
	    wait=2;		//Time for others who want this computer
	  } else
	    WkSay("Waiting: the result of job %d can't be sent",wk.num);
	  WkRuleDel;
	}
	if (!wk.on) wk.owed=FALSE;	//One try
      } else if (!wk.on) {
	wk.bye=TRUE;
	WkSum;
	*wk.told=0;
	if (net.up && net.ip) WkTell("Switched off",3000);
      } else if (!WkMay)
	wait=WkPaused;
      else {
	*wk.told=0;
	WkRuleAdd;
	wait=WkAsk;
	WkRuleDel;
	if (!wait && wk.on) {
	  WkTouched;
	  WkRun;
	}
      }
    } catch {
      Fs->catch_except=TRUE;
      WkRuleDel;
      WkClean;
      LogPut(LP_UPDATE,LL_WARNING,"Test worker: error %c",Fs->except_ch);
      wait=60;
    }
    WkNap(wait);
  }
}

U0 WkBegin(Bool again)
{//again: somebody switched it on, so what stopped it is forgotten
  if (!FileFind(WK_DIR,,FUF_JUST_DIRS)) DirMk(WK_DIR);
  if (!wk.task) WkStateRead;
  if (again && (*wk.stop || wk.crashes)) {
    *wk.stop=0;
    wk.crashes=0;
    WkStateWrite;
  }
  wk.on=TRUE;
  wk.bye=FALSE;
  if (wk.task) return;
  WkSay("Waiting");
  LogPut(LP_UPDATE,LL_NOTE,"Test worker: on, jobs come from %s:%d",wk.host,wk.port);
  wk.task=Spawn(&WkTask,NULL,"Test worker",,,0x20000);
}

public Bool WkSwitch(Bool on)
{//Switch the test worker on or off. Off ends a running job. TRUE: done, and it stays so after a restart
  if (on) {
    if (!wk.on) WkSetRead;
    if (!wk.set) return FALSE;
    WkBegin(TRUE);
  } else {
    if (wk.on) LogPut(LP_UPDATE,LL_NOTE,"Test worker: off");
    wk.on=FALSE;
    if (!wk.set) return TRUE;
  }
  return WkSetWrite(on);
}

public U0 WkRep()
{//What the test worker does
  I64 i;
  if (!wk.set) "Test worker: off. No address, key and name are set in %s.\n",WK_SET_FILE;
  else {
    if (wk.on) "Test worker: on. %s\n",wk.state;
    else "Test worker: off.\n";
    "This computer is %s, jobs come from %s:%d. The last one was %d.\n",wk.name,wk.host,wk.port,wk.last;
  }
  for (i=MaxI64(wk.lasts-WK_LAST,0);i<wk.lasts;i++)
    "  %$$Q\n",wk.log[i%WK_LAST];
}

//================================ Settings > Test Worker

U0 WkPic(CDC *dc,I64 x,I64 y,I64)
{//A test tube
  IcwBox(dc,x+22,y+2,20,4,LTGRAY);
  IcwBox(dc,x+25,y+6,14,32,WHITE);
  IcwBox(dc,x+27,y+18,10,18,LTGREEN);
}

U0 WkStatus(U8 *st,I64)
{
  if (!wk.on) StrCpy(st,"Off");
  else if (*wk.stop) StrCpy(st,"Stopped");
  else if (wk.job) StrPrint(st,"Job %d",wk.num%1000000);
  else StrCpy(st,"Waiting");
}

U0 WkOpen(I64)
{
  CDoc *doc;
  I64 choice,i;
  U8 *st;
  do {
    if (!wk.on) WkSetRead;
    if (wk.on && !wk.task) WkBegin(FALSE);	//Somebody wrote "on" into the file
    if (!wk.set)
      st=MStrPrint("Off. This computer can fetch test programs from another one in your network,\n"
	    "run them by itself and send the results back. That is for computers that\n"
	    "CalicOS is tested on. It does nothing until the file\n"
	    "%s names the other computer and its key.\n",WK_SET_FILE);
    else if (!wk.on) st=StrNew("Off. Nothing is fetched.\n");
    else st=MStrPrint("On. %s\n",wk.state);
    doc=SetMenu("Test Worker","%s",st);
    Free(st);
    if (wk.set) {
      DocPrint(doc,"Jobs come from %s, port %d. Here this computer is called %s.\n",wk.host,wk.port,wk.name);
      DocPrint(doc,"They run with full rights, if they are signed with the right key.\n\n");
      if (wk.on) {
	if (*wk.stop) DocPrint(doc,"$$MU,\"Go on\",LE=1$$\n");
	else if (wk.job) DocPrint(doc,"It began %d seconds ago.\n",(cnts.jiffies-wk.began)/JIFFY_FREQ);
	DocPrint(doc,"$$MU,\"Switch it off\",LE=2$$\n$$MU,\"Look again\",LE=3$$\n");
      } else
	DocPrint(doc,"$$MU,\"Switch it on\",LE=1$$\n");
      if (wk.lasts) DocPrint(doc,"\nThe last results:\n");
      for (i=MaxI64(wk.lasts-WK_LAST,0);i<wk.lasts;i++)
	DocPrint(doc,"  %$$Q\n",wk.log[i%WK_LAST]);
    }
    choice=SetMenuRun(doc);
    if (choice==1 && !WkSwitch(ON) || choice==2 && !WkSwitch(OFF))
      PopUpOk("That didn't work: the setting can't be saved.");
    if (choice==1 || choice==2) Sleep(300);	//It ends its job, or begins
  } while (choice);
}

SettingAdd("Test Worker","Runs test programs that another computer hands out",&WkPic,&WkOpen,&WkStatus);

U0 WkStart()
{
  WkSetRead;
  if (wk.on) WkBegin(FALSE);
}

KeyDevAdd(&WkPutKey,&WkPutS,0x10000002,FALSE);
