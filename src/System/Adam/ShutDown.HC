#help_index "Shutdown"
//ShutDown.HC - the one way to switch CalicOS off or restart it. See docs/SHUTDOWN.md.
//
//  ShutDown(SD_OFF);			//Switch off, after the wait set in the Control Panel (5 s)
//  ShutDown(SD_RESTART,0,"my program");	//Restart without a wait
//
//Everything that restarts or switches off comes through here: the Start menu, the power button,
//Ctrl-Alt-Del, the updater, and Reboot itself (the kernel's Reboot calls SdReboot below), so SSH
//and old programs too. The order:
// 1 A line in the log: who asked, and for what.
// 2 At the desktop: the screen dims, and a box counts down. Cancel or Esc stops it, Now or Enter
//   goes on at once. Windows with text that isn't saved are named, and then nothing counts down.
// 3 Programs end: unsaved text of the development windows is kept aside, each window is asked
//   to close, ring 3 programs are stopped, and what is left after its time is ended. The SSH
//   server stops listening and tells a session in one line.
// 4 The disks: from here only the log and this task begin a file (the gate, SdGate). The writes
//   that run finish. Every disk is locked in turn, what is held back is written, and each disk
//   empties its own cache. Then the log stops, with its line "Clean stop".
// 5 Only then the reset, or the power goes off (Power.HC).
//Each step has a time limit, and all together have one. What was skipped is in the log and in
//the box.
//
//No file is cut: a task that is to be ended, by this file or because its parent ends, first
//finishes the FileWrite it is inside (the kernel, KTask.HC and Sched.HC).
//
//This file is part of Adam, so it is there in every kind of start. What is loaded later (SSH,
//the settings, the desktop) is looked up by name when it is needed.

#define SD_OFF		0
#define SD_RESTART	1
#define SD_HOW		0xFF
#define SDF_PERSON	0x100	//A person asked at this computer: unsaved text is shown even without a wait
#define SDF_MUST	0x200	//The system needs this restart (a failed trial): when it waited with another request
				//and a person cancelled that one, it asks again

#define SDS_IDLE	0
#define SDS_BOX		1	//The box waits: it counts down, or names what isn't saved
#define SDS_DOWN	2	//Going down, no way back
#define SDS_SAFE	3	//"It's now safe to turn off your computer"

//The limits, in milliseconds
#define SD_MS_CHECK	1500	//Unsaved text compared with its files, all windows together
#define SD_MS_KEEP	5000	//Unsaved text kept aside: so long for a window that doesn't begin
#define SD_MS_KEEPING	15000	//and so long for one that has begun. Ended before that, its text is lost
#define SD_MS_LOST	5000	//The shutdown's own task is gone for so long: somebody else tidies up
#define SD_MS_ASK	3000	//Windows close by themselves
#define SD_MS_R3	1000	//Ring 3 programs after their stop flag
#define SD_MS_LOCK	5000	//Writes that run finish, and all disks are locked, before what is left is ended
#define SD_MS_KILL	2000	//Ended tasks are gone
#define SD_MS_SSH	1000	//An SSH session is told
#define SD_MS_SSH_OUT	200	//And its last line leaves the computer
#define SD_MS_DISK	5000	//One disk written out
#define SD_MS_DISKS	12000	//All disks together
#define SD_MS_HOLD	1000	//One disk locked for the end
#define SD_MS_STICK	10000	//A stick that doesn't confirm a flush gets so long by itself, see SdStick
#define SD_MS_ALL	40000	//Steps 3 and 4 together. Each wait ends then at the latest

#define SDG_OPEN	0
#define SDG_ALL		2	//Nobody begins a file, but the log and the shutdown itself. Bit 1: see SdGateSet

#define SDR_CANCEL	0	//A person cancelled it, or it waited with one that was cancelled
#define SDR_GOING	1	//It runs, and the caller has to go on working for it (the window manager)
#define SDR_NOT		2	//Not possible here (the debugger, interrupts off), or it couldn't be started

#define SD_T_MAX	128
#define SD_BLOCK_MAX	4

I64 sd_busy=0;			//Bit 0: a shutdown is asked for or running
I64 sd_state=SDS_IDLE;
I64 sd_how=0,sd_secs=0,sd_left=0,sd_sel=0;
Bool sd_person=FALSE,sd_ui=FALSE,sd_blocked=FALSE;
U8 sd_who[64],sd_step[96],sd_skip[160],sd_done[256];	//sd_done: what the steps did, for one line in the log
CTask *sd_task=NULL,*sd_asker=NULL;
I64 sd_task_num=0,sd_lost_at=0,sd_lost_busy=0;	//See SdLostChk
CTask *sd_watch=NULL;		//The task "Power": Ctrl-Alt-Del, the power button, the dark screen
I64 sd_asker_num=0;
CTask *sd_t[SD_T_MAX];		//The programs: every window, tab and ring 3 program
I64 sd_tnum[SD_T_MAX],sd_tn=0;	//task_num: the address may be used again by another task
Bool sd_win[SD_T_MAX];		//It has a window or is a tab: it can be asked to close
CTask *sd_bl_t[SD_T_MAX];	//Those with text that isn't saved, all of them
I64 sd_bl_num[SD_T_MAX],sd_bl_n=0;
U8 sd_block[SD_BLOCK_MAX][40];	//The names of the first ones, for the box
I64 sd_block_n=0,sd_block_more=0;
I64 sd_gate=SDG_OPEN;
Bool sd_stick=FALSE;		//SdStick waits
Bool sd_press=FALSE;		//The power button was pressed again meanwhile: the task "Power" can see it first
I64 sd_end_by=0;		//Steps 3 and 4 end by then, in jiffies
Bool sd_unsafe=FALSE;		//A program was still in a file or on a disk: the disks don't count as written out
I64 sd_cut0=0;			//The kernel's fs_cut when the steps began
CTask **sd_logp=NULL;		//The kernel's log_task: who writes the log files
Bool sd_fs_task=FALSE;		//This kernel counts the file writes in each task (CTask.fs_wr)
public I64 sd_count=0;		//How many shutdowns were begun and cancelled since the start

//What the desktop had in front of the windows, while the box is there
CTask *sd_old_task=NULL;
U0 (*sd_old_draw)(CDC *dc)=NULL;
Bool (*sd_old_hit)(I64 x,I64 y)=NULL;
Bool (*sd_old_keys)(Bool toggle)=NULL;

U8 *SdKernel(U8 *name)
{//A function or value of the kernel, looked up by name. NULL on an older kernel.
//A name that is in no header is an export. A variable that KernelC.HH declares (log_task,
//log_stop) isn't found as one any more: it is a global variable with the same address.
  CHashExport *e=HashFind(name,adam_task->hash_table,HTT_EXPORT_SYS_SYM);
  CHashGlblVar *v;
  if (e) return e->val;
  v=HashFind(name,adam_task->hash_table,HTT_GLBL_VAR);
  if (v) {
    if (v->data_addr(I64)>=0x1000) return v->data_addr;
  }
  return NULL;
}

U8 *SdVar(U8 *name)
{//A global of something that is loaded after Adam, or NULL. The desktop's own are in its task
  CHashGlblVar *v;
  CTask *t=adam_task;
  if (sd_ui) {
    if (TaskValidate(sd_old_task)) t=sd_old_task;
  } else if (TaskValidate(wmTopTask)) t=wmTopTask;
  v=HashFind(name,t->hash_table,HTT_GLBL_VAR);
  if (!v && t!=adam_task) v=HashFind(name,adam_task->hash_table,HTT_GLBL_VAR);
  if (v) return v->data_addr;
  return NULL;
}

U8 *SdFun(U8 *name)
{//The same for a function
  CHashFun *f=HashFind(name,adam_task->hash_table,HTT_FUN);
  if (f) {
    if (!Bt(&f->flags,Cf_EXTERN)) return f->exe_addr;
  }
  return NULL;
}

I64 SdSet(U8 *name,I64 dft,I64 lo,I64 hi)
{//A saved setting (Settings/Settings.HC), or dft before that is loaded
  I64 (*num)(U8 *name,I64 dft,I64 lo,I64 hi);
  num=SdFun("SetNum");
  if (num) return (*num)(name,dft,lo,hi);
  return dft;
}

U8 *SdWord()
{
  if (sd_how==SD_RESTART) return "Restart";
  return "Power off";
}

Bool sd_failed=FALSE;	//One of the things in sd_skip didn't take too long, it failed: the box has other words then

U0 SdSkip(U8 *what,Bool failed=FALSE)
{//A step gave up at its limit, or (failed) couldn't be done
  if (failed) sd_failed=TRUE;
  LogPut(LP_START,LL_WARNING,"Shutdown: skipped: %s",what);
  if (StrLen(sd_skip)+StrLen(what)+3<sizeof(sd_skip)) {
    if (*sd_skip) CatPrint(sd_skip,", ");
    CatPrint(sd_skip,"%s",what);
  }
}

U0 SdStep(U8 *what)
{
  StrCpy(sd_step,what);
  LogPut(LP_START,LL_DETAIL,"Shutdown: %s",what);
}

U0 SdSkipBox(U8 *what,Bool failed=FALSE)
{//The same after the log has stopped: only the box can say it
  if (failed) sd_failed=TRUE;
  if (StrLen(sd_skip)+StrLen(what)+3<sizeof(sd_skip)) {
    if (*sd_skip) CatPrint(sd_skip,", ");
    CatPrint(sd_skip,"%s",what);
  }
}

U0 SdSkipSwap(U8 *old,U8 *now)
{//What the box says about one thing has changed. Where now is longer than old it is added instead
  U8 *p=StrFind(old,sd_skip),rest[160];
  if (p && StrLen(now)<=StrLen(old)) {
    StrCpy(rest,p+StrLen(old));
    StrCpy(p,now);
    CatPrint(sd_skip,"%s",rest);
  } else
    SdSkipBox(now);
}

I64 SdUntil(I64 ms)
{//When a step that may take ms has to end: not after the end of all steps, but it gets a moment
  I64 end=cnts.jiffies+ms;
  if (sd_end_by && end>sd_end_by) end=sd_end_by;
  if (end<cnts.jiffies+100) end=cnts.jiffies+100;
  return end;
}

U0 SdTitle(U8 *dst,CTask *t)
{//A task's title for the box and the log: 39 plain letters at most. dst has 40 bytes
  I64 j,n;
  MemSet(dst,0,40);
  n=MinI64(39,StrLen(t->task_title));
  MemCpy(dst,t->task_title,n);
  for (j=0;j<n;j++)
    if (dst[j]<32 || dst[j]>126) dst[j]=' ';
}

//------------------------------- the box

#define SD_W	440
#define SD_H	196

Bool SdDesk()
{//Is there a desktop to show the box on?
  if (!Bt(&sys_run_level,RLf_VGA) || !desktop_drawn) return FALSE;
  if (sd_ui) return TRUE;
  return wmTopDraw && TaskValidate(wmTopTask);
}

U0 SdBtn(CDC *dc,I64 x,I64 y,I64 w,U8 *st,Bool sel)
{
  ThRect(dc,x,y,w,28,TH_FRAME);
  ThRect(dc,x,y,w-1,27,TH_LIGHT);
  ThRect(dc,x+1,y+1,w-2,26,TH_SHADOW);
  ThRect(dc,x+2,y+2,w-4,24,TH_BUTTON);
  if (sel) {	//The one Enter takes
    ThRect(dc,x+5,y+5,w-10,1,TH_BUTTON_TEXT);
    ThRect(dc,x+5,y+22,w-10,1,TH_BUTTON_TEXT);
    ThRect(dc,x+5,y+5,1,18,TH_BUTTON_TEXT);
    ThRect(dc,x+w-6,y+5,1,18,TH_BUTTON_TEXT);
  }
  GrSmooth(dc,x+(w-GrSmoothLen(st,FALSE))/2,y+6,st,TH_BUTTON_TEXT,FALSE);
}

I64 SdBtnX(I64 i)
{//Two buttons, 150 wide
  return (GR_WIDTH-SD_W)/2+SD_W/2-158+i*166;
}

I64 SdBtnY()
{
  return (GR_HEIGHT-SD_H)/2+SD_H-44;
}

U0 SdDim(CDC *dc)
{//Every second dot black, in both kinds of screen
  I64 x,y;
  U8 *p;
  for (y=0;y<GR_HEIGHT;y++) {
    p=dc->body+y*dc->width_internal;
    for (x=y&1;x<GR_WIDTH;x+=2) p[x]=BLACK;
  }
}

I64 SdUnsure()
{//The drive of a stick that was written to and never confirmed that it has put that down (Kernel/BlkDev/DskUsb.HC,
//UsbFlush). 0: none
  I64 i;
  for (i=0;i<BLKDEVS_NUM;i++)
    if (blkdev.blkdevs[i].bd_signature==BD_SIGNATURE_VAL && blkdev.blkdevs[i].flags&BDF_FLUSH_UNSURE)
      return blkdev.blkdevs[i].first_drv_let;
  return 0;
}

U0 SdUnsureDraw(CDC *dc,I64 y)
{
  I64 l=SdUnsure;
  U8 st[96];
  if (!l) return;
  StrPrint(st,"Wait half a minute first: drive %C doesn't confirm that all is stored.",l);
  GrSmooth(dc,(GR_WIDTH-GrSmoothLen(st,FALSE))/2,y,st,BROWN,FALSE);
}

U0 SdDraw(CDC *dc)
{//In the window manager's task, in front of all windows
  I64 i,k,w,x=(GR_WIDTH-SD_W)/2,y=(GR_HEIGHT-SD_H)/2;
  U8 st[200],sk[160],*p;
  if (sd_state==SDS_SAFE) {
    ThRect(dc,0,0,GR_WIDTH,GR_HEIGHT,BLACK);
    if (*sd_skip) {	//Not "safe": something wasn't written
      GrSmooth(dc,(GR_WIDTH-GrSmoothLen("You can turn off your computer."))/2,GR_HEIGHT/2-24,
	    "You can turn off your computer.",BROWN);
      GrSmooth(dc,(GR_WIDTH-GrSmoothLen("Not everything could be finished first:",FALSE))/2,GR_HEIGHT/2+8,
	    "Not everything could be finished first:",BROWN,FALSE);
      i=GrSmoothFit(sd_skip,GR_WIDTH-40,FALSE);
      MemCpy(st,sd_skip,i);
      st[i]=0;
      GrSmooth(dc,(GR_WIDTH-GrSmoothLen(st,FALSE))/2,GR_HEIGHT/2+28,st,BROWN,FALSE);
      SdUnsureDraw(dc,GR_HEIGHT/2+56);
      return;
    }
    GrSmooth(dc,(GR_WIDTH-GrSmoothLen("It's now safe to turn off"))/2,GR_HEIGHT/2-24,
	  "It's now safe to turn off",BROWN);
    GrSmooth(dc,(GR_WIDTH-GrSmoothLen("your computer."))/2,GR_HEIGHT/2+4,"your computer.",BROWN);
    SdUnsureDraw(dc,GR_HEIGHT/2+40);
    return;
  }
  if (sd_old_draw && TaskValidate(sd_old_task)) {
    wmTopTask=sd_old_task;	//The desktop's own things, drawn as they were
    (*sd_old_draw)(dc);
    wmTopTask=sd_task;
  }
  if (sd_state==SDS_IDLE) return;
  SdDim(dc);
  ThRect(dc,x,y,SD_W,SD_H,TH_FRAME);
  ThRect(dc,x,y,SD_W-1,SD_H-1,TH_LIGHT);
  ThRect(dc,x+1,y+1,SD_W-2,SD_H-2,TH_SHADOW);
  ThRect(dc,x+2,y+2,SD_W-4,SD_H-4,TH_BUTTON);
  ThRect(dc,x+3,y+3,SD_W-6,22,TH_TITLE);
  if (sd_how==SD_RESTART) GrSmooth(dc,x+9,y+6,"Restarting CalicOS",TH_TITLE_TEXT);
  else GrSmooth(dc,x+9,y+6,"Shutting down CalicOS",TH_TITLE_TEXT);
  if (sd_state==SDS_BOX) {
    if (sd_blocked) {
      GrSmooth(dc,x+20,y+36,"Text in these windows isn't saved:",TH_BUTTON_TEXT,FALSE);
      for (i=0;i<sd_block_n;i++) {	//As much of each name as fits
	w=SD_W-36-20;
	if (sd_block_more && i==SD_BLOCK_MAX-1) w=250-36-12;
	k=GrSmoothFit(sd_block[i],w);
	MemCpy(st,sd_block[i],k);
	st[k]=0;
	if (k<StrLen(sd_block[i]) && k>3) st[k-1]=st[k-2]='.';
	GrSmooth(dc,x+36,y+58+i*18,st,TH_BUTTON_TEXT);
      }
      if (sd_block_more) {
	StrPrint(st,"and %d more",sd_block_more);
	GrSmooth(dc,x+250,y+58+(SD_BLOCK_MAX-1)*18,st,TH_BUTTON_TEXT,FALSE);
      }
      GrSmooth(dc,x+20,y+132,"Cancel to save it. It is lost if you go on.",TH_BUTTON_TEXT,FALSE);
      SdBtn(dc,SdBtnX(0),SdBtnY,150,"Cancel",sd_sel==0);
      if (sd_how==SD_RESTART) SdBtn(dc,SdBtnX(1),SdBtnY,150,"Restart anyway",sd_sel==1);
      else SdBtn(dc,SdBtnX(1),SdBtnY,150,"Shut down anyway",sd_sel==1);
    } else {
      i=(sd_left+999)/1000;
      if (sd_how==SD_RESTART) StrPrint(st,"CalicOS restarts in %d second",i);
      else StrPrint(st,"CalicOS shuts down in %d second",i);
      if (i!=1) CatPrint(st,"s");
      CatPrint(st,".");
      GrSmooth(dc,x+20,y+52,st,TH_BUTTON_TEXT);
      GrSmooth(dc,x+20,y+84,"Programs are asked to close first.",TH_BUTTON_TEXT,FALSE);
      GrSmooth(dc,x+20,y+104,"Esc cancels, Enter goes on now.",TH_BUTTON_TEXT,FALSE);
      if (sd_how==SD_RESTART) SdBtn(dc,SdBtnX(0),SdBtnY,150,"Restart now",sd_sel==0);
      else SdBtn(dc,SdBtnX(0),SdBtnY,150,"Shut down now",sd_sel==0);
      SdBtn(dc,SdBtnX(1),SdBtnY,150,"Cancel",sd_sel==1);
    }
  } else {
    GrSmooth(dc,x+20,y+52,"Please wait.",TH_BUTTON_TEXT);
    GrSmooth(dc,x+20,y+84,sd_step,TH_BUTTON_TEXT,FALSE);
    if (sd_stick && !*sd_skip) GrSmooth(dc,x+20,y+104,"It doesn't say when it is done. Enter goes on now.",TH_BUTTON_TEXT,FALSE);
    if (*sd_skip) {
      if (sd_failed) GrSmooth(dc,x+20,y+116,"This couldn't be finished:",TH_BUTTON_TEXT,FALSE);
      else GrSmooth(dc,x+20,y+116,"Skipped, it took too long:",TH_BUTTON_TEXT,FALSE);
      MemCpy(sk,sd_skip,sizeof(sk));	//The shutdown's task may add to it meanwhile
      sk[sizeof(sk)-1]=0;
      p=sk;
      for (k=0;k<3 && *p;k++) {	//Three lines at most, broken between words
	i=GrSmoothFit(p,SD_W-40,FALSE);
	if (p[i]) {
	  w=i;
	  while (w>0 && p[w-1]!=' ') w--;
	  if (w>0) i=w;
	}
	MemCpy(st,p,i);
	st[i]=0;
	GrSmooth(dc,x+20,y+136+k*20,st,TH_BUTTON_TEXT,FALSE);
	p+=i;
      }
    }
  }
}

Bool SdHit(I64,I64)
{//The whole screen is the box's while it shows
  return TRUE;
}

Bool SdKeys(Bool)
{
  return TRUE;
}

U0 SdUiOn()
{
  if (sd_ui || !SdDesk) return;
  sd_old_task=wmTopTask;
  sd_old_draw=wmTopDraw;
  sd_old_hit=wmTopHit;
  sd_old_keys=wmTopKeys;
  PUSHFD
  CLI
  wmTopTask=Fs;
  wmTopDraw=&SdDraw;
  wmTopHit=&SdHit;
  wmTopKeys=&SdKeys;
  sd_ui=TRUE;
  POPFD
}

U0 SdUiOff()
{
  if (!sd_ui) return;
  PUSHFD
  CLI
  sd_ui=FALSE;
  wmTopDraw=sd_old_draw;
  wmTopHit=sd_old_hit;
  wmTopKeys=sd_old_keys;
  wmTopTask=sd_old_task;
  POPFD
}

Bool SdHeld()
{//Enter or the space bar is down
  if (Bt(kbd.down_bitmap,SC_ENTER)) return TRUE;
  return Bt(kbd.down_bitmap,0x39);
}

I64 SdBoxRun()
{//The box until somebody chooses or the time is over. 1: go on. 0: cancelled
  I64 a1,a2,t0=cnts.jiffies,res=-1,i,x,y,
	up_at=-1;	//The picture's number (winmgr.updates) when the held key was seen let go
  Bool lb=ms.lb,down=FALSE,held=SdHeld,	//held: the Enter that opened the box is still down, and repeats
	over;
  sd_sel=0;	//Enter takes the first button: Cancel when text isn't saved, else "now"
  while (ScanMsg(&a1,&a2,1<<MSG_KEY_DOWN));	//Keys from before
  while (res<0) {
    if (!sd_blocked) {
      sd_left=sd_secs*1000-(cnts.jiffies-t0);
      if (sd_left<=0) res=1;
    }
    //Let go: but the window manager notes that one picture before it hands out the key presses
    //(KbdHndlr, then WinKeys in the next round). So a repeat from while it was down can still
    //come. "held" ends two pictures later, after the presses that are there by then were read
    if (held && !SdHeld) {
      if (up_at<0) up_at=winmgr.updates;
    } else
      up_at=-1;
    over=FALSE;
    if (up_at>=0) {
      if (winmgr.updates-up_at>=2) over=TRUE;
    }
    while (res<0 && ScanMsg(&a1,&a2,1<<MSG_KEY_DOWN)) {
      if (a1==CH_ESC || a1==CH_SHIFT_ESC) res=0;
      else if (a1=='\n' || a1==13 || a1==CH_SPACE) {
	if (!held) {
	  if (sd_blocked) res=sd_sel;
	  else res=!sd_sel;
	}
      } else if (a1=='\t' || a2.u8[0]==SC_CURSOR_LEFT || a2.u8[0]==SC_CURSOR_RIGHT)
	sd_sel=!sd_sel;
    }
    if (over) held=FALSE;
    if (ms.lb && !lb) down=TRUE;
    if (!ms.lb && lb && down && res<0) {	//A click: pressed and let go while the box was there
      x=ms.pos.x;
      y=ms.pos.y;
      for (i=0;i<2;i++)
	if (SdBtnX(i)<=x<SdBtnX(i)+150 && SdBtnY<=y<SdBtnY+28) {
	  if (sd_blocked) res=i;
	  else res=!i;
	}
    }
    lb=ms.lb;
    if (res<0) Sleep(20);
  }
  return res;
}

//------------------------------- the programs

Bool SdSystemTask(CTask *t)
{//Never ended here
  I64 c;
  if (t==adam_task || t==sys_winmgr_task || t==Fs || t==sd_old_task) return TRUE;
  for (c=0;c<mp_cnt;c++)
    if (t==cpu_structs[c].seth_task || t==cpu_structs[c].idle_task)
      return TRUE;
  return FALSE;
}

Bool SdIsWin(CTask *t)
{//As the taskbar sees it
  if (Bt(&t->display_flags,DISPLAYf_NO_BORDER)) return FALSE;
  if (Bt(&t->display_flags,DISPLAYf_SHOW)) return TRUE;
  return WinFrameMinimised(t);
}

U0 SdCollectAdd(CTask *t,Bool win)
{
  I64 i;
  for (i=0;i<sd_tn;i++)
    if (sd_t[i]==t && sd_tnum[i]==t->task_num) {
      if (win) sd_win[i]=TRUE;
      return;
    }
  if (sd_tn<SD_T_MAX) {
    sd_t[sd_tn]=t;
    sd_win[sd_tn]=win;
    sd_tnum[sd_tn++]=t->task_num;
  }
}

U0 SdCollect()
{//Every task with a window, every ring 3 program, and every tab: a tab that doesn't show just now
//is a window like the others, with text that may not be saved (WinTabs.HC)
  I64 c,i,guard;
  CTask *t,*t0;
  sd_tn=0;
  for (c=0;c<mp_cnt;c++) {
    PUSHFD
    CLI
    t0=t=cpu_structs[c].seth_task;
    guard=0;
    do {
      if (TaskValidate(t)) {
	if (!SdSystemTask(t) && t!=sd_asker) {
	  if (SdIsWin(t)) SdCollectAdd(t,TRUE);
	  else if (t->r3_proc) SdCollectAdd(t,FALSE);
	}
	t=t->next_task;
      } else
	t=t0;
    } while (t!=t0 && ++guard<4096);
    POPFD
  }
  PUSHFD
  CLI
  for (i=0;i<wt_n;i++) {
    t=wt[i].task;
    if (TaskValidate(t)) {
      if (t->task_num==wt[i].num && !SdSystemTask(t) && t!=sd_asker) SdCollectAdd(t,TRUE);
    }
  }
  POPFD
}

Bool SdAlive(I64 i)
{
  CTask *t=sd_t[i];
  if (!TaskValidate(t)) return FALSE;
  return t->task_num==sd_tnum[i];
}

I64 SdAliveCnt()
{
  I64 i,n=0;
  for (i=0;i<sd_tn;i++)
    if (SdAlive(i)) n++;
  return n;
}

Bool SdWaitGone(I64 ms)
{//Until every collected task has ended. FALSE: some are left after ms
  I64 end=SdUntil(ms);
  while (SdAliveCnt) {
    if (cnts.jiffies>=end) return FALSE;
    Sleep(20);
  }
  return TRUE;
}

Bool SdBdTry(CBlkDev *bd,I64 ms)
{//BlkDevLock with a limit. TRUE: this task has the disk, and nobody is in the middle of a write to it
  I64 end=cnts.jiffies+ms;
  while (bd->lock_fwding) bd=bd->lock_fwding;
  if (Bt(&bd->locked_flags,BDlf_LOCKED) && bd->owning_task==Fs) return TRUE;
  while (LBts(&bd->locked_flags,BDlf_LOCKED)) {
    if (cnts.jiffies>=end) return FALSE;
    Yield;
  }
  bd->drv_locks=0;
  bd->owning_task=Fs;
  return TRUE;
}

CTask *sd_chk_t[SD_T_MAX];	//The windows whose text has marks of a change, for SdChkTask
I64 sd_chk_num[SD_T_MAX],sd_chk_n=0,
	sd_chk_gen=0;		//Goes up with every check, and when one is left behind: that one writes nothing more
U8 sd_chk_res[SD_T_MAX];	//0: not compared. 1: not the text of its file, or nobody can tell. 2: the same
U8 sd_chk_title[SD_T_MAX][40];
Bool sd_chk_done=FALSE,
	sd_chk_doc=FALSE;	//SdChkTask has a text's lock just now

Bool SdMarks(CTask *t)
{//Has its editor text with the marks "changed since it was opened"? Nothing is locked or read
  CDoc *doc;
  if (!TaskValidate(t)) return FALSE;
  doc=DocPut(t);
  if (!doc) return FALSE;
  if (doc->doc_signature!=DOC_SIGNATURE_VAL || doc->desc!='Edit') return FALSE;
  if (!doc->undo_cnt && !(doc->flags&DOCF_UNDO_DIRTY)) return FALSE;
  if (doc->filename.name[0]=='A' && doc->filename.name[2]==':') return FALSE;	//As DocUnsaved
  return TRUE;
}

I64 SdCompare(CTask *t,I64 num,I64 gen)
{//The marks stay set after saving, so the text is compared with its file. 2: the same. 1: not,
//or it can't be told. Never waits for a lock: not for the text, which another task may hold as
//long as it likes, and not for the disk. The read itself can take for ever on a disk that
//doesn't answer: that is why this runs in a task of its own (SdChkTask), which can be left.
  CDoc *doc;
  CBlkDev *bd=NULL;
  U8 *buf=NULL,*old=NULL;
  I64 size=0,size2=0,res=1;
  Bool doc_mine=FALSE,bd_mine=FALSE;
  if (!TaskValidate(t)) return 1;
  if (t->task_num!=num || !SdMarks(t)) return 1;
  doc=DocPut(t);
  try {
    sd_chk_doc=TRUE;	//Before the lock is taken: nobody ends this task with a text's lock
    if (!LBts(&doc->locked_flags,DOClf_LOCKED)) {	//What DocLock does, without its wait
      LBEqu(&doc->flags,DOCf_BREAK_UNLOCKED,BreakLock(Fs));
      if (doc->mem_task!=Fs) LBts(&Fs->task_flags,TASKf_DOC_OTHER);
      doc->owning_task=Fs;
      doc_mine=TRUE;
      buf=DocSave(doc,&size);
      DocUnlock(doc);	//Not held while the disk is read
      doc_mine=FALSE;
      sd_chk_doc=FALSE;
      if (gen==sd_chk_gen && doc->filename.name[1]==':') {	//Left behind meanwhile: no disk any more
	bd=Let2BlkDev(doc->filename.name[0]);
	while (bd->lock_fwding) bd=bd->lock_fwding;
	if (!(Bt(&bd->locked_flags,BDlf_LOCKED) && bd->owning_task==Fs)) {
	  if (SdBdTry(bd,0)) bd_mine=TRUE;
	  else bd=NULL;
	}
	if (bd) {
	  if (old=FileRead(doc->filename.name,&size2)) {
	    if (size==size2 && !MemCmp(buf,old,size)) res=2;
	  }
	}
      }
    }
  } catch
    Fs->catch_except=TRUE;	//Can't tell: it counts as not saved
  if (doc_mine)
    try DocUnlock(doc);
    catch Fs->catch_except=TRUE;
  sd_chk_doc=FALSE;
  if (bd_mine)
    try BlkDevUnlock(bd);
    catch Fs->catch_except=TRUE;
  Free(old);
  Free(buf);
  return res;
}

U0 SdChkTask(I64 gen)
{//Compares each marked text with its file, for SdUnsaved, which waits SD_MS_CHECK and no longer
  I64 i,r;
  for (i=0;i<sd_chk_n && gen==sd_chk_gen;i++) {
    r=SdCompare(sd_chk_t[i],sd_chk_num[i],gen);
    if (gen==sd_chk_gen) sd_chk_res[i]=r;
  }
  if (gen==sd_chk_gen) sd_chk_done=TRUE;
}

U0 SdUnsaved()
{//Which windows have text that isn't saved: sd_bl, and the names of the first ones for the box.
//The marks say which may have. The comparison with the disk, which can only take windows off
//the list, gets SD_MS_CHECK for all of them. After that the marks alone decide: asked once too
//often is better than a box that never comes.
  I64 i,end,gen,hn=0;
  CTask *t,*h=NULL;
  sd_bl_n=sd_block_n=sd_block_more=0;
  SdCollect;
  gen=++sd_chk_gen;
  sd_chk_n=0;
  sd_chk_done=FALSE;
  sd_chk_doc=FALSE;
  for (i=0;i<sd_tn;i++)
    if (SdAlive(i)) {
      t=sd_t[i];
      if (SdMarks(t)) {
	sd_chk_t[sd_chk_n]=t;
	sd_chk_num[sd_chk_n]=sd_tnum[i];
	sd_chk_res[sd_chk_n]=0;
	SdTitle(sd_chk_title[sd_chk_n++],t);	//Now: the window can close meanwhile
      }
    }
  if (!sd_chk_n) return;
  try {
    h=Spawn(&SdChkTask,gen,"ShutDown text");
    hn=h->task_num;
  } catch {
    Fs->catch_except=TRUE;
    h=NULL;
  }
  if (h) {
    end=cnts.jiffies+SD_MS_CHECK;
    while (!sd_chk_done && cnts.jiffies<end) Sleep(10);
    if (!sd_chk_done) {
      sd_chk_gen++;	//It is left behind, and writes no result any more
      //It may wait for a disk that doesn't answer, and has that disk's lock. Ended, it gives the
      //lock back. Not while it has a text's lock: that is short, and it stops by itself after it
      if (TaskValidate(h) && !sd_chk_doc) {
	if (h->task_num==hn) Kill(h,FALSE);
      }
      LogPut(LP_START,LL_WARNING,"Shutdown: unsaved text couldn't be compared with the disk in time");
    }
  }
  for (i=0;i<sd_chk_n;i++)
    if (sd_chk_res[i]!=2) {
      t=sd_chk_t[i];
      if (TaskValidate(t)) {
	if (t->task_num==sd_chk_num[i]) {
	  sd_bl_t[sd_bl_n]=t;
	  sd_bl_num[sd_bl_n++]=sd_chk_num[i];
	  if (sd_block_n<SD_BLOCK_MAX) MemCpy(sd_block[sd_block_n++],sd_chk_title[i],40);
	  else sd_block_more++;
	}
      }
    }
}

Bool SdIsBlocker(CTask *t)
{//t is a task that lives
  I64 i;
  for (i=0;i<sd_bl_n;i++)
    if (sd_bl_t[i]==t && sd_bl_num[i]==t->task_num) return TRUE;
  return FALSE;
}

class CSdDisk
{
  CBlkDev *bd;
  I64	state;	//0: waits for the disk. 1: writing. 2: done. 3: failed
  Bool	sync_only,
	held,	//The shutdown's task has its lock (SdLockAll)
	was,	//It was in use when the shutdown was asked for (SdDisksSeen)
	pad[5];
  I64	t0;	//When its task began, in jiffies
};
CSdDisk sd_disk[BLKDEVS_NUM];

U0 SdDisksSeen()
{//Which disks are in use now, when the shutdown is asked for. A disk loses BDF_INITIALIZED when
//the task that held it is ended (BlkDevUnlock), and gets it back with its next read or write. The
//shutdown ends such tasks itself, and then must not take the disk for one that was never used.
  I64 i;
  CBlkDev *bd;
  for (i=0;i<BLKDEVS_NUM;i++) {
    bd=&blkdev.blkdevs[i];
    sd_disk[i].was=FALSE;
    if (bd->bd_signature==BD_SIGNATURE_VAL) {
      if (bd->flags&BDF_INITIALIZED) sd_disk[i].was=TRUE;
    }
  }
}

Bool SdBdUse(CBlkDev *bd)
{//A disk that can hold something unwritten
  I64 i;
  CDrv *dv;
  Bool left=FALSE;
  if (bd->bd_signature!=BD_SIGNATURE_VAL) return FALSE;
  if (bd->flags&(BDF_READ_ONLY|BDF_EJECTED)) return FALSE;
  if (!(bd->flags&BDF_INITIALIZED)) {
    //It isn't in use now. It counts all the same if it was when the shutdown was asked for, or if
    //something of an earlier user is left: unwritten blocks, or a table block that is held back
    i=(bd(I64)-blkdev.blkdevs(I64))/sizeof(CBlkDev);
    if (0<=i<BLKDEVS_NUM) {
      if (sd_disk[i].was) left=TRUE;
    }
    if (bd->flags&(BDF_UNFLUSHED|BDF_FLUSH_FAILED)) left=TRUE;
    for (i=0;i<DRVS_NUM;i++) {
      dv=&blkdev.drvs[i];
      if (dv->dv_signature==DRV_SIGNATURE_VAL && dv->bd==bd) {
	if (Bt(&dv->fat_blk_dirty,0)) left=TRUE;
      }
    }
    if (!left) return FALSE;
  }
  return bd->type!=BDT_NULL && bd->type!=BDT_RAM && bd->type!=BDT_ISO_FILE_READ &&
	bd->type!=BDT_ISO_FILE_WRITE;
}

I64 SdLockAll(I64 ms,Bool say)
{//Every disk, for this task. How many couldn't be had in ms together
  I64 i,bad=0,end=SdUntil(ms),left;
  CBlkDev *bd;
  U8 st[64];
  for (i=0;i<BLKDEVS_NUM;i++) {
    bd=&blkdev.blkdevs[i];
    sd_disk[i].held=FALSE;
    if (SdBdUse(bd)) {
      left=MaxI64(50,end-cnts.jiffies);
      if (SdBdTry(bd,left))
	sd_disk[i].held=TRUE;
      else {
	bad++;
	//In the last pass (say is FALSE) a disk that didn't answer, or failed, is named already
	if (say || sd_disk[i].state!=1 && sd_disk[i].state!=3) {
	  StrPrint(st,"disk %C is busy",bd->first_drv_let);
	  if (say) SdSkip(st);
	  else SdSkipBox(st);
	}
      }
    }
  }
  return bad;
}

Bool SdHoldsDisk(CTask *t)
{//Has it a disk just now? Then it is in the middle of something there
  I64 i;
  CBlkDev *bd;
  for (i=0;i<BLKDEVS_NUM;i++) {
    bd=&blkdev.blkdevs[i];
    if (bd->bd_signature==BD_SIGNATURE_VAL) {
      while (bd->lock_fwding) bd=bd->lock_fwding;
      if (Bt(&bd->locked_flags,BDlf_LOCKED) && bd->owning_task==t) return TRUE;
    }
  }
  return FALSE;
}

U0 SdUnlockAll()
{
  I64 i;
  CBlkDev *bd;
  for (i=0;i<BLKDEVS_NUM;i++) {
    bd=&blkdev.blkdevs[i];
    if (bd->bd_signature==BD_SIGNATURE_VAL) {
      while (bd->lock_fwding) bd=bd->lock_fwding;
      if (Bt(&bd->locked_flags,BDlf_LOCKED) && bd->owning_task==Fs)
	try
	  BlkDevUnlock(bd);
	catch
	  Fs->catch_except=TRUE;
    }
  }
}

Bool sd_kill[SD_T_MAX];

Bool SdGateHolds(CTask *me)
{//Must this task wait before it begins a file? All but the shutdown and the log
  if (me==sd_task) return FALSE;
  if (sd_logp) {
    if (me==*sd_logp) return FALSE;
  }
  return TRUE;
}

Bool SdGate()
{//From the kernel's FileWrite, in the writer's task, when the write has been counted. TRUE: shut
//for this task. The kernel takes the write from the count again, waits and asks again. So
//whoever shuts the gate and then finds the count at 0 has nobody inside, on any processor.
  if (!sd_gate) return FALSE;
  return SdGateHolds(Fs);
}

U0 SdGateSet(Bool shut)
{//With a locked instruction, as the writer's count: so each side sees what the other wrote
  if (shut) LBts(&sd_gate,1);
  else LBtr(&sd_gate,1);
}

I64 SdOtherWrites()
{//How many tasks are inside a file write now. A task that waits for a disk counts as one too, since the
//drivers let other tasks run there (DskRest in the kernel). Not the shutdown's own disk tasks: one
//that was left behind with a slow disk is named as that disk already.
  I64 c,guard,n=0,*writes=SdKernel("fs_writes");
  CTask *t,*t0;
  if (!writes) return 0;
  if (*writes<=0) return 0;
  if (!sd_fs_task) return *writes;
  for (c=0;c<mp_cnt;c++) {
    PUSHFD
    CLI
    t0=t=cpu_structs[c].seth_task;
    guard=0;
    do {
      if (TaskValidate(t)) {
	if (t->fs_wr>0) {
	  if (StrCmp(t->task_name,"ShutDown disk")) n++;
	}
	t=t->next_task;
      } else
	t=t0;
    } while (t!=t0 && ++guard<4096);
    POPFD
  }
  return n;
}

U0 SdWriters()
{//The tasks that are inside a file write now, by name: in the log, and as skipped
  I64 c,guard,n=0,i;
  CTask *t,*t0;
  U8 name[4][40],st[128];
  if (sd_fs_task) {
    for (c=0;c<mp_cnt;c++) {
      PUSHFD
      CLI
      t0=t=cpu_structs[c].seth_task;
      guard=0;
      do {
	if (TaskValidate(t)) {
	  if (t->fs_wr>0 && n<4) {
	    if (StrCmp(t->task_name,"ShutDown disk")) SdTitle(name[n++],t);
	  }
	  t=t->next_task;
	} else
	  t=t0;
      } while (t!=t0 && ++guard<4096);
      POPFD
    }
  }
  for (i=0;i<n;i++) {
    MemSet(st,0,128);
    StrPrint(st,"Shutdown: still writing a file: ");
    MemCpy(st+StrLen(st),name[i],40);
    LogPut(LP_START,LL_WARNING,"%s",st);
  }
  SdSkip("a file that is still being written");
}

U0 SdKill(Bool blockers)
{//End what is left of the collected tasks; blockers: only the windows with unsaved text.
//No file is cut by it: nobody begins a new file (the gate), the writes that run get their
//time, and a task that is still inside one is ended by the kernel only when that is through
//(KTask.HC). With every disk locked nobody is in the middle of anything else on a disk either.
//A task that has a disk which couldn't be locked is left alone.
//After the blockers the gate opens again: the other windows are still to be asked, and may
//save. After the rest it stays shut until the end.
  I64 i,end,n=0,bad,t0,*writes=SdKernel("fs_writes");
  Bool held=TRUE;
  CTask *t;
  U8 st[128],title[40];
  try {
    SdStep("waiting for writes to finish");
    SdGateSet(TRUE);
    if (writes) {
      end=SdUntil(SD_MS_LOCK);
      while (*writes>0 && cnts.jiffies<end) Sleep(10);
      if (*writes>0) SdWriters;
    }
    bad=SdLockAll(SD_MS_LOCK,TRUE);
    SdStep("programs that are left are ended");
    for (i=0;i<sd_tn;i++) {
      sd_kill[i]=FALSE;
      if (SdAlive(i)) {
	t=sd_t[i];
	if (!blockers || SdIsBlocker(t)) {
	  SdTitle(title,t);
	  MemSet(st,0,128);
	  if (bad && SdHoldsDisk(t)) {
	    StrPrint(st,"Shutdown: not ended, it is using a disk: ");
	    MemCpy(st+StrLen(st),title,40);
	    LogPut(LP_START,LL_WARNING,"%s",st);
	    sd_unsafe=TRUE;
	  } else {
	    if (!blockers) {
	      StrPrint(st,"Shutdown: ended without its answer: ");
	      MemCpy(st+StrLen(st),title,40);
	      LogPut(LP_START,LL_WARNING,"%s",st);
	    }
	    sd_kill[i]=TRUE;
	    Kill(t,FALSE);
	  }
	}
      }
    }
    t0=cnts.jiffies;
    end=SdUntil(SD_MS_KILL);
    do {
      n=0;
      for (i=0;i<sd_tn;i++)
	if (sd_kill[i] && SdAlive(i)) n++;
      if (n) {
	if (held && cnts.jiffies-t0>=150) {
	  //Who is still there is inside a file, and the kernel lets it finish: it needs the disk
	  SdUnlockAll;
	  held=FALSE;
	}
	Sleep(20);
      }
    } while (n && cnts.jiffies<end);
    if (n) {
      StrPrint(st,"%d programs that don't end",n);
      SdSkip(st);
    }
  } catch {
    Fs->catch_except=TRUE;
    SdSkip("ending the programs (a fault)",TRUE);
  }
  SdUnlockAll;	//Also after a fault: the disks are needed again
  if (blockers) SdGateSet(FALSE);	//Who waits at the gate asks again
}

U0 SdKeep()
{//Unsaved text of development windows goes aside, and comes back at the next start (Develop.HC).
//Each window answers when it has done it. SD_MS_KEEP for all of them, and SD_MS_KEEPING if one has
//begun: on a slow disk it may have made the folder and not begun the file, and SdKill lets nobody begin one.
  I64 i,n=0,left,busy,bad=0,end,last,r;
  CJob *job[WT_MAX];
  CTask *srv[WT_MAX];
  I64 num[WT_MAX];
  U8 st[96];
  for (i=0;i<wt_n && n<WT_MAX;i++)
    if (wt[i].plus==WT_DEVELOP && wt[i].file && TaskValidate(wt[i].task)) {
      if (*wt[i].file!='*' && wt[i].task->task_num==wt[i].num && SdIsBlocker(wt[i].task)) {
	srv[n]=wt[i].task;
	num[n]=wt[i].num;
	if (job[n]=TaskExe(srv[n],Fs,"DevKeepNow;",0)) n++;
	else bad++;
      }
    }
  if (n) SdStep("unsaved text is kept aside");
  end=SdUntil(SD_MS_KEEP);
  last=SdUntil(SD_MS_KEEPING);
  do {
    left=busy=0;
    for (i=0;i<n;i++)
      if (job[i]) {
	if (!TaskValidate(srv[i])) {	//The window is gone, and its jobs with it
	  job[i]=NULL;
	  bad++;
	} else if (srv[i]->task_num!=num[i]) {
	  job[i]=NULL;
	  bad++;
	} else if (JobResScan(job[i],&r)) {
	  job[i]=NULL;
	  if (!r) bad++;	//It answered that the text couldn't be written
	} else {
	  left++;
	  if (Bt(&job[i]->flags,JOBf_DISPATCHED)) busy++;
	}
      }
    if (left) Sleep(20);
    if (busy) end=last;
  } while (left && cnts.jiffies<end);
  if (left+bad) {
    StrPrint(st,"keeping the unsaved text of %d development windows",left+bad);
    SdSkip(st);
  }
}

Bool SdAskerEnds(CTask *t)
{//The task that asked waits in ShutDown. It is ended too, so that what it holds (a disk, files)
//is given back. Not the ones the shutdown still needs.
  CTask **ssh=SdVar("ssh_task");
  if (!TaskValidate(t)) return FALSE;
  if (t->task_num!=sd_asker_num || SdSystemTask(t) || t==sd_watch) return FALSE;
  if (ssh) {
    if (*ssh==t) return FALSE;	//It tells its session first: SdNetwork
  }
  return TRUE;
}

U0 SdPrograms()
{
  I64 i,n,r3=0,forced=0,end;
  CTask *t;
  CR3Proc *p;
  SdStep("programs are asked to close");
  t=sd_asker;	//First: a disk it holds is free for the others then
  if (SdAskerEnds(t)) {
    Kill(t,FALSE);
    end=SdUntil(500);
    while (TaskValidate(t) && cnts.jiffies<end) Sleep(10);
  }
  if (sd_bl_n) SdKeep;
  SdCollect;
  n=sd_tn;
  if (sd_bl_n) {	//Asked to close they would ask a question that nobody answers
    SdKill(TRUE);
    SdCollect;
  }
  for (i=0;i<sd_tn;i++)
    if (SdAlive(i)) {
      t=sd_t[i];
      if (sd_win[i])
	TaskMsg(t,0,MSG_KEY_DOWN,CH_SHIFT_ESC,0,0);	//As its close button does
      else if (p=t->r3_proc)
	R3Stop(p);
    }
  if (!SdWaitGone(SD_MS_ASK)) {
    for (i=0;i<sd_tn;i++)
      if (SdAlive(i)) {
	if (p=sd_t[i]->r3_proc) {	//Ends it at its next tick or system call
	  R3Stop(p);
	  r3++;
	}
      }
    if (r3) SdWaitGone(SD_MS_R3);
    forced=SdAliveCnt;
    if (forced) SdKill(FALSE);
  }
  CatPrint(sd_done,"%d programs closed",n);
  if (r3) CatPrint(sd_done,", %d in ring 3 stopped",r3);
  if (forced) CatPrint(sd_done,", %d ended without their answer",forced);
}

U0 SdNetwork()
{//SSH: no new logins, and a session hears of it in one line (Network/Ssh/Ssh.HC)
  Bool *down=SdVar("ssh_down"),*on=SdVar("ssh_on");
  I64 *cur=SdVar("ssh_cur"),end;
  Bool was=FALSE;
  CTask **task=SdVar("ssh_task");
  U0 (*stop)();
  stop=SdFun("SshStop");
  if (!on || !stop) return;
  if (!*on) return;
  SdStep("the SSH server stops");
  if (down) *down=TRUE;	//A session is told and ended, and a new one is turned away
  if (down && cur && task) {
    end=SdUntil(SD_MS_SSH);
    if (*cur) was=TRUE;
    while (*cur && *task!=sd_asker && cnts.jiffies<end) Sleep(20);
    if (*cur && *task!=sd_asker) SdSkip("an SSH session that is busy");
    else if (was) Sleep(SD_MS_SSH_OUT);	//Its last line is handed to the network: let it leave
  }
  //Only now: the firewall lets the server's own answers out only while it listens (Network/Fw.HC)
  (*stop)();
  CatPrint(sd_done,", SSH stopped");
}

U0 SdDatabases()
{//A database closes when its window's task ends (Sql/SqlShell.HC, SqlTaskEnd). What is open now
//belongs to a task that didn't end. SQLite wrote each finished change to the disk already.
  I64 *shells=SdVar("sql_shells");
  if (shells) {
    if (*shells) SdSkip("a database that is still open");
  }
}

//------------------------------- the disks


U0 SdDiskTask(CSdDisk *d)
{//One disk: what is held back is written, then the disk empties its own cache. In a task of its
//own, so that a disk that doesn't answer can be left behind.
  CBlkDev *bd=d->bd;
  CDrv *dv;
  I64 i;
  Bool ok=TRUE,unlock=FALSE;
  Bool (*sync)(CBlkDev *bd,Bool eject);
  U0 (*clean)(CDrv *dv,I64 fat_sel);
  sync=SdKernel("DiskSync");
  clean=SdKernel("DrvFATBlkClean");
  try {
    if (!d->sync_only) {
      unlock=BlkDevLock(bd);
      d->state=1;
      for (i=0;i<DRVS_NUM;i++) {
	dv=&blkdev.drvs[i];
	if (dv->dv_signature==DRV_SIGNATURE_VAL && dv->bd==bd && clean) {
	  if (Bt(&dv->fat_blk_dirty,0)) {
	    (*clean)(dv,3);
	    BlkDevLock(bd);	//A write inside can give the lock back
	  }
	}
      }
    }
    d->state=1;
    if (sync) ok=(*sync)(bd,FALSE);
  } catch {
    Fs->catch_except=TRUE;
    ok=FALSE;
  }
  if (unlock)
    try
      BlkDevUnlock(bd);
    catch
      Fs->catch_except=TRUE;
  if (ok) d->state=2;
  else d->state=3;
}

U0 SdDisks(Bool sync_only)
{//Every disk in turn, SD_MS_DISK each and SD_MS_DISKS together.
//sync_only: the last time, after the log has stopped. Only the disks that were written out and
//that this task holds now: a disk somebody else has is left alone.
  I64 i,end,all=SdUntil(SD_MS_DISKS),n=0;
  CBlkDev *bd;
  CSdDisk *d;
  U8 st[64];
  if (!sync_only) {
    if (sd_unsafe) CatPrint(sd_done,", disks NOT counted as written out (a program was still writing), caches emptied:");
    else CatPrint(sd_done,", disks written out:");
  }
  for (i=0;i<BLKDEVS_NUM;i++) {
    bd=&blkdev.blkdevs[i];
    d=&sd_disk[i];
    if (!sync_only) d->state=0;
    if (SdBdUse(bd) && !(sync_only && (d->state!=2 || !d->held))) {
      d->bd=bd;
      d->state=0;
      d->sync_only=sync_only;
      if (!sync_only) {
	StrPrint(st,"disk %C is written out",bd->first_drv_let);
	SdStep(st);
      }
      d->t0=cnts.jiffies;
      Spawn(&SdDiskTask,d,"ShutDown disk");
      //Half a second at least, also when the time for all disks is over: a healthy disk after
      //a slow one gets its try, and "busy" is only said of a disk that was asked
      end=MaxI64(cnts.jiffies+500,MinI64(all,SdUntil(SD_MS_DISK)));
      while (d->state<2 && cnts.jiffies<end) Sleep(5);
      if (d->state!=2) {
	if (d->state==3) StrPrint(st,"disk %C: its cache couldn't be emptied",bd->first_drv_let);
	else if (d->state==1) StrPrint(st,"disk %C doesn't answer",bd->first_drv_let);
	else StrPrint(st,"disk %C is busy",bd->first_drv_let);
	if (sync_only) SdSkipBox(st,d->state==3);	//The log has stopped
	else SdSkip(st,d->state==3);
      } else {
	n++;
	if (!sync_only && StrLen(sd_done)<sizeof(sd_done)-32) {
	  CatPrint(sd_done," %C",bd->first_drv_let);
	  if (bd->flags&BDF_FLUSH_UNSURE) CatPrint(sd_done," (it doesn't confirm)");	//Kernel/BlkDev/DskUsb.HC, UsbFlush
	}
      }
    }
  }
  if (!sync_only && !n) CatPrint(sd_done," none");
}

U0 SdLate()
{//Before the power goes, not before a restart (there a disk keeps its power): a disk that is
//still emptying its cache gets the 30 s the kernel allows it, counted from its start.
  I64 i;
  CSdDisk *d;
  U8 was[64];
  for (i=0;i<BLKDEVS_NUM;i++) {
    d=&sd_disk[i];
    if (d->state==1 && d->bd) {
      StrPrint(sd_step,"waiting for disk %C, 30 s at most",d->bd->first_drv_let);
      while (d->state==1 && cnts.jiffies-d->t0<30000) Sleep(20);
      if (d->state==2) {
	StrPrint(was,"disk %C doesn't answer",d->bd->first_drv_let);
	StrPrint(sd_step,"disk %C answered late",d->bd->first_drv_let);
	SdSkipSwap(was,sd_step);	//The log has stopped: only the box can say it
      }
    }
  }
}

U0 SdStick()
{//After the last flush, while a stick that doesn't confirm one still has power: time to put down what it holds.
//Enter, the space bar or the power button goes on at once. Nothing can be logged any more
  I64 l=SdUnsure,t0=cnts.jiffies,left=SD_MS_STICK,a1,a2;
  Bool held=SdHeld;	//The Enter that began all this is still down, and repeats
  if (!l) return;
  while (ScanMsg(&a1,&a2,1<<MSG_KEY_DOWN));	//Keys and a press from before
  PowerButton;
  sd_press=FALSE;
  sd_stick=TRUE;
  if (!sd_ui) AdamLog("Waiting for the stick in drive %C, it doesn't say when it is done.\n",l);
  while (left>0) {
    StrPrint(sd_step,"Waiting for the stick in drive %C: %d",l,(left+999)/1000);
    Sleep(50);
    while (ScanMsg(&a1,&a2,1<<MSG_KEY_DOWN))
      if ((a1=='\n' || a1==13 || a1==CH_SPACE) && !held) left=0;
    if (held && !SdHeld) {
      Sleep(100);	//Its last repeats come a moment later
      while (ScanMsg(&a1,&a2,1<<MSG_KEY_DOWN));
      held=FALSE;
    }
    if (PowerButton || sd_press) left=0;
    if (left>0) left=SD_MS_STICK-(cnts.jiffies-t0);
  }
  sd_stick=FALSE;
  if (sd_how==SD_RESTART) StrCpy(sd_step,"restarting");
  else StrCpy(sd_step,"switching off");
}

U0 SdEnd()
{//The last step. Never comes back
  U0 (*now)();
  try SdStick;
  catch Fs->catch_except=TRUE;
  now=SdKernel("RebootNow");
  if (sd_how==SD_RESTART) {
    if (now) (*now)();
    Reboot;	//An older kernel: its Reboot is the bare reset
  }
  PowerOff;
  //Still on: this computer can't be switched off from here
  sd_state=SDS_SAFE;
  if (sd_ui) gr.fp_draw_ms=NULL;
  else AdamLog("\nIt's now safe to turn off your computer.\n");
  while (TRUE) Sleep(1000);
}

U0 SdWrites()
{//From here only the log and this task begin a file. The writes that run get their time.
  I64 end,*writes=SdKernel("fs_writes"),*cut=SdKernel("fs_cut");
  SdGateSet(TRUE);
  SdStep("waiting for writes to finish");
  if (writes) {
    end=SdUntil(SD_MS_LOCK);
    while (SdOtherWrites>0 && cnts.jiffies<end) Sleep(10);
    if (SdOtherWrites>0) {
      sd_unsafe=TRUE;
      SdWriters;
    }
  }
  if (cut) {
    if (*cut!=sd_cut0) {	//The kernel wrote which task it was (KTask.HC)
      sd_unsafe=TRUE;
      SdSkip("a file that was cut when its program was ended",TRUE);
    }
  }
}

U0 SdDown()
{//Steps 3 to 5. Each in its own try: a fault in one must not keep the computer on
  I64 t0=cnts.jiffies,*cut=SdKernel("fs_cut"),*stop=SdKernel("log_stop");
  sd_state=SDS_DOWN;
  sd_end_by=t0+SD_MS_ALL;
  sd_unsafe=FALSE;
  if (cut) sd_cut0=*cut;
  *sd_skip=0;
  sd_failed=FALSE;
  *sd_done=0;
  LogPut(LP_START,LL_NOTE,"Shutdown begins: %s",SdWord);
  try SdPrograms;
  catch {Fs->catch_except=TRUE; SdSkip("ending the programs (a fault)",TRUE);}
  try SdNetwork;
  catch {Fs->catch_except=TRUE; SdSkip("stopping the network services (a fault)",TRUE);}
  try SdDatabases;
  catch Fs->catch_except=TRUE;
  try SdWrites;
  catch {Fs->catch_except=TRUE; SdGateSet(TRUE); sd_unsafe=TRUE;}
  try SdDisks(FALSE);
  catch {Fs->catch_except=TRUE; SdSkip("writing out the disks (a fault)",TRUE);}
  if (*sd_skip) LogPut(LP_START,LL_WARNING,"Shutdown steps: %s; %d ms; skipped: %s",sd_done,cnts.jiffies-t0,sd_skip);
  else LogPut(LP_START,LL_NOTE,"Shutdown steps: %s; %d ms; nothing skipped",sd_done,cnts.jiffies-t0);
  StrCpy(sd_step,"the log stops");
  LogStop;	//Its line "Clean stop", and the start after this one knows. 3 s at most
  if (stop) {	//0: all of the log is on the disk. Anything else: the next start says "incomplete"
    if (*stop) SdSkipBox("the log: not all of it got to the disk",TRUE);
  }
  StrCpy(sd_step,"the disks are closed");
  try {
    SdLockAll(SD_MS_HOLD,FALSE);	//From here nothing is written to the disks this task could get
    if (SdOtherWrites>0) SdSkipBox("a file that is still being written");
    SdDisks(TRUE);
  } catch
    Fs->catch_except=TRUE;
  if (sd_how!=SD_RESTART)
    try SdLate;
    catch Fs->catch_except=TRUE;
  if (sd_how==SD_RESTART) StrCpy(sd_step,"restarting");
  else StrCpy(sd_step,"switching off");
  if (sd_ui && *sd_skip) Sleep(1500);	//Long enough to read what was skipped
  SdEnd;
}

U0 SdCancel(U8 *how)
{//Back to the desktop. Every request that waited with this one is cancelled with it: a second
//call of ShutDown, and a Ctrl-Alt-Del that was pressed once in the meantime.
  I64 *key=SdKernel("shut_key");
  LogPut(LP_START,LL_NOTE,"%s cancelled %s",SdWord,how);
  SdUiOff;
  sd_state=SDS_IDLE;
  if (key) *key=0;
  sd_task=NULL;
  sd_count++;
  LBtr(&sd_busy,0);
}

U0 SdTask(I64)
{
  I64 go=1;
  Bool asked=FALSE,	//A person sees the box
	sure=FALSE;	//They let it go on, or nobody is asked
  sd_task_num=Fs->task_num;
  sd_task=Fs;
  try {
    SdDisksSeen;
    LogPut(LP_START,LL_NOTE,"%s asked for by %s, wait %d s",SdWord,sd_who,sd_secs);
    sd_blocked=FALSE;
    sd_bl_n=sd_block_n=sd_block_more=0;
    if (SdDesk && (sd_secs>0 || sd_person)) {
      asked=TRUE;
      SdUiOn;
      SdUnsaved;
      sd_blocked=sd_bl_n>0;
      if (sd_secs>0 || sd_blocked) {
	sd_state=SDS_BOX;
	go=SdBoxRun;
      }
    } else if (sd_secs>0)
      LogPut(LP_START,LL_DETAIL,"Shutdown: nobody is at a desktop, no wait");
    sure=TRUE;
  } catch {
    Fs->catch_except=TRUE;
    if (asked) go=0;	//A fault before the person said yes: then it is no
  }
  if (!go) {	//First of all: nothing else is done after a Cancel
    if (sure) SdCancel("at the desktop");
    else SdCancel("by a fault in the box, before anybody said yes");
    return;
  }
  //No way back from here, and a fault stops nothing
  try {
    if (sd_blocked)
      LogPut(LP_START,LL_WARNING,"Shutdown: going on with unsaved text in %d windows",sd_bl_n);
    else if (!asked) {
      SdUnsaved;	//Nobody was asked: it is at least in the log
      if (sd_bl_n)
	LogPut(LP_START,LL_WARNING,"Shutdown: unsaved text in %d windows, first: %s",sd_bl_n,sd_block[0]);
    }
    if (SdDesk) SdUiOn;	//The steps show in the box, also without a wait
  } catch
    Fs->catch_except=TRUE;
  sd_state=SDS_DOWN;
  SdDown;
}

U0 SdLost()
{//The shutdown's own task is gone: it never started, a fault ended it, or somebody did.
  I64 *key=SdKernel("shut_key");
  if (sd_state!=SDS_DOWN) {	//Before the point of no return: as after a Cancel
    LogPut(LP_START,LL_ERROR,"The shutdown's task is gone. %s is dropped",SdWord);
    SdGateSet(FALSE);
    SdUiOff;
    sd_state=SDS_IDLE;
    if (key) *key=0;
    sd_task=NULL;
    sd_count++;
    LBtr(&sd_busy,0);
    return;
  }
  //After it: programs are ended. This task does the rest, and doesn't come back
  LogPut(LP_START,LL_ERROR,"The shutdown's task is gone. %s is finished without it",SdWord);
  sd_task_num=Fs->task_num;
  sd_task=Fs;
  if (sd_ui) wmTopTask=Fs;
  SdGateSet(TRUE);
  sd_end_by=cnts.jiffies+SD_MS_LOCK+SD_MS_DISKS;
  *sd_done=0;
  try SdWrites;	//What is being written gets its time, and nothing new begins
  catch Fs->catch_except=TRUE;
  try SdDisks(FALSE);	//A try of its own: a fault in the step before must not skip the disks
  catch Fs->catch_except=TRUE;
  LogStop;
  SdEnd;
}

U0 SdLostChk()
{//Called five times a second by the task "Power", and by every task that waits for a shutdown
  CTask *t=sd_task;
  if (!Bt(&sd_busy,0) || sd_state==SDS_SAFE) {	//SDS_SAFE: all is done, nothing is left to tidy
    sd_lost_at=0;
    return;
  }
  if (TaskValidate(t)) {
    if (t->task_num==sd_task_num) {
      sd_lost_at=0;
      return;
    }
  }
  if (!sd_lost_at) {
    sd_lost_at=cnts.jiffies;
    return;
  }
  if (cnts.jiffies-sd_lost_at<SD_MS_LOST) return;
  if (LBts(&sd_lost_busy,0)) return;	//One does it
  sd_lost_at=0;
  try SdLost;
  catch Fs->catch_except=TRUE;
  LBtr(&sd_lost_busy,0);
}

I64 SdAsk(I64 how,I64 secs,U8 *who)
{//ShutDown, with the reason why it came back: SDR_*
  I64 i,n;
  CTask *task;
  Bool mine;
  if (IsDbgMode || !(GetRFlags&RFLAGG_NORMAL)) return SDR_NOT;
  while (TRUE) {
    if (Fs==sd_task) return SDR_GOING;
    task=NULL;
    mine=FALSE;
    n=sd_count;
    //sd_busy is taken inside the try: making the handler can fail too. And until the
    //shutdown's own task has it, a fault here must not leave sd_busy set for ever
    try {
      if (!LBts(&sd_busy,0)) {
	mine=TRUE;
	n=sd_count;
	sd_task=NULL;
	sd_lost_at=0;
	sd_how=how&SD_HOW;
	if (sd_how!=SD_RESTART) sd_how=SD_OFF;
	sd_person=ToBool(how&SDF_PERSON);
	if (secs<0) secs=SdSet("shut_secs",5,0,30);
	sd_secs=ClampI64(secs,0,30);
	if (!who) who=Fs->task_name;
	MemSet(sd_who,0,sizeof(sd_who));
	i=MinI64(sizeof(sd_who)-1,StrLen(who));
	MemCpy(sd_who,who,i);
	while (--i>=0)
	  if (sd_who[i]<32 || sd_who[i]>126) sd_who[i]=' ';
	sd_asker=Fs;
	sd_asker_num=Fs->task_num;
	sd_state=SDS_IDLE;
	if (Gs->num) task=Spawn(&SdTask,NULL,"ShutDown",0);	//Beside the window manager
	else task=Spawn(&SdTask,NULL,"ShutDown");
      }
    } catch {
      Fs->catch_except=TRUE;
      task=NULL;
    }
    if (mine) {
      if (!task) {	//No memory for a task, most likely
	sd_task=NULL;
	sd_count++;
	LBtr(&sd_busy,0);
	LogPut(LP_START,LL_ERROR,"The shutdown couldn't be started");
	return SDR_NOT;
      }
      if (Fs==sys_winmgr_task) return SDR_GOING;	//It draws the box: it can't wait for it
    } else {	//One is asked for or runs: this one waits with it, and is cancelled with it
      if (Fs==sys_winmgr_task || Fs==sd_old_task && sd_ui) return SDR_GOING;
    }
    while (Bt(&sd_busy,0) && n==sd_count) {
      Sleep(50);
      SdLostChk;
    }
    if (mine || !(how&SDF_MUST)) return SDR_CANCEL;
    Sleep(200);	//The system needs this one: it asks for itself now
  }
}

public Bool ShutDown(I64 how=SD_OFF,I64 secs=-1,U8 *who=NULL)
{//Switch off (SD_OFF) or restart (SD_RESTART), the orderly way. secs: how long the box at the
//desktop waits for Cancel, -1: as set in the Control Panel, 0: no wait. who: for the log.
//Add SDF_PERSON to how when a person asked at this computer and secs is 0.
//It comes back only when it doesn't happen: the person cancelled (FALSE). A second call while
//one runs waits with it, and a Cancel cancels both.
  SdAsk(how,secs,who);
  return FALSE;
}

Bool SdReboot()
{//From the kernel's Reboot: everything that calls it takes the orderly way, without a wait.
//TRUE: the caller goes on: the shutdown runs and needs it (the window manager), or a person
//cancelled. FALSE: it couldn't be started, and the kernel resets as it always did.
  U8 who[64];
  I64 *ran=SdVar("ssh_run_at");
  U8 **cap=SdVar("ssh_cap");
  CTask **ssh=SdVar("ssh_task");
  Bool is_ssh=FALSE;
  if (ssh) {
    if (*ssh==Fs) is_ssh=TRUE;
  }
  if (cap) {
    if (*cap) is_ssh=TRUE;
  }
  if (ran) {
    if (*ran && cnts.jiffies-*ran<3000) is_ssh=TRUE;	//Spawn(&Reboot,..), sent a moment ago
  }
  MemSet(who,0,64);
  if (is_ssh) StrPrint(who,"SSH (task ");
  else StrPrint(who,"a program (task ");
  MemCpy(who+StrLen(who),Fs->task_name,30);
  CatPrint(who,")");
  return SdAsk(SD_RESTART,0,who)!=SDR_NOT;
}

//------------------------------- Ctrl-Alt-Del, the power button, the dark screen

I64 sd_idle_at=0,sd_idle_x=0,sd_idle_y=0,sd_idle_key=0;
Bool sd_dark=FALSE;
U0 (*sd_old_final)(CDC *dc)=NULL;

U0 SdFinal(CDC *dc)
{//The last step of each picture. Nobody touched the computer for the time set: all black
  if (sd_dark && sd_state==SDS_IDLE) {
    dc->color=BLACK;
    GrRect(dc,0,0,GR_WIDTH,GR_HEIGHT);
    return;
  }
  if (sd_old_final) (*sd_old_final)(dc);
}

I64 SdFileSet(U8 *name,I64 dft)
{//A setting of one digit from the file itself, before Settings/Settings.HC is loaded
  U8 *txt=NULL,*s;
  I64 res=dft,n=StrLen(name);
  try {
    if (FileFind("::/etc/Settings.TXT")) txt=FileRead("::/etc/Settings.TXT");
    for (s=txt;s && *s;) {
      if (!StrNCmp(s,name,n)) {
	if (s[n]=='=' && '0'<=s[n+1]<='9' && !('0'<=s[n+2]<='9')) res=s[n+1]-'0';
      }
      while (*s && *s!='\n') s++;
      if (*s) s++;
    }
  } catch
    Fs->catch_except=TRUE;
  Free(txt);
  return res;
}

I64 sd_btn_set=0;	//What the file said at a start without a desktop, before the settings are loaded

U0 SdButton()
{//A short press of the power button, by the setting "power_button": 0 off, 1 restart, 2 ask, 3 nothing
  I64 what=SdSet("power_button",sd_btn_set,0,3);	//Nothing is read from the disk here: it may be stuck
  Bool *ask=SdVar("cdShut");
  I64 *sel=SdVar("sdSel");
  LogPut(LP_START,LL_DETAIL,"The power button was pressed");
  if (what==3) return;
  if (what==2 && ask && sel && SdDesk) {	//The Start menu's own question
    *sel=0;
    *ask=TRUE;
    return;
  }
  if (what==2 && !SdDesk) {	//Nobody can be asked: then nothing is switched off either
    LogPut(LP_START,LL_NOTE,"The power button is set to ask, and without a desktop there is no question: nothing done");
    return;
  }
  if (what==1) ShutDown(SD_RESTART,-1,"the power button");
  else ShutDown(SD_OFF,-1,"the power button");
}

U0 SdWatchTask(I64)
{//Five times a second: was Ctrl-Alt-Del pressed, or the power button? And how long has nobody
//touched anything?
  I64 *key=SdKernel("shut_key"),min,i,have=0;
  Bool btn=FALSE,tried=FALSE,moved,desk=sys_boot_blk!=2 && sys_boot_blk!=3;
  if (sys_boot_blk==2) {//No desktop comes, and the settings only in some seconds. The hardware keeps a press until
    //then. The press that switched the computer on is forgotten here, before anyone can have meant another one
    sd_btn_set=SdFileSet("power_button",0);
    if (sd_btn_set>3) sd_btn_set=0;
    if (sd_btn_set!=3) {
      tried=TRUE;
      btn=PowerButtonOn;
      LogPut(LP_START,LL_DETAIL,"Power: %s, button watched: %d",acpi.how,btn);
    }
  }
  for (i=0;i<100 && !desktop_drawn;i++) {	//The settings are loaded by then
    if (!desk) {
      if (SdFun("SetNum")) break;
    }
    Sleep(200);
  }
  Sleep(1000);
  sd_idle_at=cnts.jiffies;
  while (TRUE) {
    Sleep(200);
    try {
      //The power button. Safe mode leaves ACPI alone until something is switched off, and so
      //does the setting "do nothing": the way to keep CalicOS from the power hardware
      //And nothing before the settings are loaded (StartUp/CmdStart does it without a desktop): until
      //then nobody knows whether "do nothing" is set. They are there a moment after SetNum is
      if (!tried && sys_boot_blk!=3) {
	if (SdFun("SetNum")) {
	  if (++have>=3) {
	    if (SdSet("power_button",0,0,3)!=3) {
	      tried=TRUE;
	      btn=PowerButtonOn;
	      LogPut(LP_START,LL_DETAIL,"Power: %s, button watched: %d",acpi.how,btn);
	    }
	  }
	}
      }
      SdLostChk;
      if (key) {
	if (Bt(key,0) && !Bt(&sd_busy,0)) {
	  ShutDown(SD_RESTART,-1,"Ctrl-Alt-Del");
	  *key=0;	//Cancelled: the next press asks again
	}
      }
      if (btn) {
	if (PowerButton) {
	  if (Bt(&sd_busy,0)) sd_press=TRUE;
	  else SdButton;
	}
      }
      moved=ms.pos.x!=sd_idle_x || ms.pos.y!=sd_idle_y || ms.lb || ms.rb ||
	    kbd.timestamp!=sd_idle_key;
      if (moved) {
	sd_idle_x=ms.pos.x;
	sd_idle_y=ms.pos.y;
	sd_idle_key=kbd.timestamp;
	sd_idle_at=cnts.jiffies;
	sd_dark=FALSE;
      } else {
	min=SdSet("blank_minutes",0,0,120);
	if (min && cnts.jiffies-sd_idle_at>=min*60000) sd_dark=TRUE;
      }
    } catch
      Fs->catch_except=TRUE;
  }
}

U0 SdInit()
{//Reboot comes through here from now on, if this kernel knows how (a build's first stage runs
//on an older one)
  U8 **fp=SdKernel("shut_fp"),**gate=SdKernel("fs_shut");
  MemSet(sd_disk,0,sizeof(CSdDisk)*BLKDEVS_NUM);	//Nothing says that a new variable is empty
  if (fp && SdKernel("RebootNow")) {
    sd_logp=SdKernel("log_task");
    if (SdKernel("fs_cut")) sd_fs_task=TRUE;
    *fp=&SdReboot;
    if (gate) *gate=&SdGate;
    sd_old_final=gr.fp_final_scrn_update;
    gr.fp_final_scrn_update=&SdFinal;
    sd_watch=Spawn(&SdWatchTask,NULL,"Power");
  }
}
SdInit;
