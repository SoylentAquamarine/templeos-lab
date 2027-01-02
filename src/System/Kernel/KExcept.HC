asm {
#assert !((REGG_LOCAL_NON_PTR_VARS|REGG_LOCAL_VARS)&~0xFCC0)
_TEST_EXCEPT::
	XOR	RAX,RAX
	MOV	RAX,FS:U64 CTask.last_except[RAX]
	MOV	RBP,U64 CExcept.rbp[RAX]
	MOV	RSI,U64 CExcept.rsi[RAX]
	MOV	RDI,U64 CExcept.rdi[RAX]
	MOV	R10,U64 CExcept.r10[RAX]
	MOV	R11,U64 CExcept.r11[RAX]
	MOV	R12,U64 CExcept.r12[RAX]
	MOV	R13,U64 CExcept.r13[RAX]
	MOV	R14,U64 CExcept.r14[RAX]
	MOV	R15,U64 CExcept.r15[RAX]
	PUSH	U64 CExcept.rflags[RAX]
	POPFD
	JMP	U64 CExcept.hndlr_catch[RAX]

_TAKE_EXCEPT::
	XOR	RAX,RAX
	MOV	RAX,FS:U64 CTask.last_except[RAX]
	MOV	RSP,U64 CExcept.rsp[RAX]
//throw() has used these since the catch came back. A function with a try keeps no variables in
  //registers, but the ones that called it do.
	MOV	RBP,U64 CExcept.rbp[RAX]
	MOV	RSI,U64 CExcept.rsi[RAX]
	MOV	RDI,U64 CExcept.rdi[RAX]
	MOV	R10,U64 CExcept.r10[RAX]
	MOV	R11,U64 CExcept.r11[RAX]
	MOV	R12,U64 CExcept.r12[RAX]
	MOV	R13,U64 CExcept.r13[RAX]
	MOV	R14,U64 CExcept.r14[RAX]
	MOV	R15,U64 CExcept.r15[RAX]
	JMP	U64 CExcept.hndlr_untry[RAX]

_SAVE_EXCEPT_REGS::
	PUSH	RBP
	MOV	RBP,RSP
	MOV	RAX,U64 SF_ARG1[RBP]
	MOV	U64 CExcept.rsi[RAX],RSI
	MOV	U64 CExcept.rdi[RAX],RDI
	MOV	U64 CExcept.r10[RAX],R10
	MOV	U64 CExcept.r11[RAX],R11
	MOV	U64 CExcept.r12[RAX],R12
	MOV	U64 CExcept.r13[RAX],R13
	MOV	U64 CExcept.r14[RAX],R14
	MOV	U64 CExcept.r15[RAX],R15
	POP	RBP
	RET1	8
}

_extern _TEST_EXCEPT U0 TestExcept();
_extern _TAKE_EXCEPT U0 TakeExcept();
_extern _SAVE_EXCEPT_REGS U0 SaveExceptRegs(CExcept *t);

U0 PutExcept(Bool catch_it=TRUE)
{//Print exception msg and catch exception.
  BootReveal;
  "Except:%c:",Fs->except_ch;
  "%P:%P:%P:%P:%P:%P\n",Fs->except_callers[0],Fs->except_callers[1],
	Fs->except_callers[2],Fs->except_callers[3],Fs->except_callers[4],
	Fs->except_callers[5],Fs->except_callers[6],Fs->except_callers[7];
  Fs->catch_except=catch_it;
}

/*Nobody caught an exception. These names say that there is no memory, or that a file, a disk or a text is bad:
somebody looked first and then gave up, so the system itself is sound, and only the task ends. All others stop
everything, also names that aren't here: memory or code may be damaged. The rule is in docs/LOGGING.md.*/
I64 except_ends[16]={'OutMem','Compress','BlkDev','Drv','File','NvIO','NvRange','SqIO','FUF','Scan','ScanFlag',
	'Compiler','UndefExt','BinModul',0,0};

//Tasks that are a part of the system, and what is missing without them. For the log and for DiskWatch.HC
U8 *except_parts="Net\0the network\0SSH\0SSH logins to this computer\0NetBoot\0the network's start\0"
	"USB\0plugging in USB devices\0DiskWatch\0warnings about disks\0Log\0the log's files\0"
	"BootLog\0the start log\0Watchdog\0the watchdog of the start\0Update\0the trial of a new system\0"
	"Test worker\0the test worker\0Power\0the power button and the dark screen\0ShutDown\0the shutdown\0"
	"AutoComplete\0the word list (AutoComplete)\0Battery\0the battery display\0HDA feeder\0sound\0"
	"ES1370 feeder\0sound\0virtio sound feeder\0sound\0virtio input\0mouse and keyboard (virtio)\0";
U8 *except_ended_part=NULL;	//The last part that ended this way. DiskWatch.HC says it in a window, once

U8 *ExceptPart(U8 *name)
{
  U8 *s=except_parts,*what;
  while (*s) {
    what=s+StrLen(s)+1;
    if (!StrCmp(s,name)) return what;
    s=what+StrLen(what)+1;
  }
  return NULL;
}

Bool ExceptDocOwn(CDoc *doc)
{//Is it our own text that we hold? It goes with us, and nobody waits for it
  return doc && doc->doc_signature==DOC_SIGNATURE_VAL && Bt(&doc->locked_flags,DOClf_LOCKED) &&
	doc->owning_task==Fs && doc->mem_task==Fs && Bt(&doc->flags,DOCf_BREAK_UNLOCKED);
}

//See TaskEnd
I64 usb_lock=0,usb_lock_n=0,usb_lock_kill=0;	//kill: its task is to be ended. When that can't wait any longer, in jiffies
CTask *usb_lock_task=NULL; //UsbLock nests: the hot-plug task holds it while a disk it mounts reads

Bool ExceptEndsTask(I64 ch)
{//TRUE: only this task ends. Not one that the system can't do without, not with interrupts off, and not one that
//holds what nobody would give back after its end, or others would wait for ever without a word. Drives and disks are given back.
//Who holds something like that, such as another task's text, holds Ctrl-Alt-C back: BreakLock.
  I64 i;
  if (!Bt(&sys_run_level,RLf_ADAM_SERVER) || Fs==adam_task || Fs==sys_winmgr_task || Fs==Gs->seth_task ||
	Fs==Gs->idle_task || !(GetRFlags&RFLAGG_NORMAL) || usb_lock_task==Fs)
    return FALSE;
  if (Bt(&Fs->task_flags,TASKf_BREAK_LOCKED) &&
	(Bt(&Fs->task_flags,TASKf_DOC_OTHER) || !ExceptDocOwn(Fs->put_doc) && !ExceptDocOwn(Fs->display_doc)))
    return FALSE;
  for (i=0;except_ends[i];i++)
    if (except_ends[i]==ch) return TRUE;
  return FALSE;
}

#exe {Option(OPTf_NO_REG_VAR,ON);};

class CTryStk
{
  I64 rbp;
  I64 ret_rip;
  I64 arg1;
  I64 arg2;
};

U0 SysTry(U8 *catch_start,U8 *untry_start)
{
  I64 *rbp=GetRBP;
  CExcept *tmpt=MAlloc(sizeof(CExcept));
  tmpt->hndlr_catch=catch_start;
  tmpt->hndlr_untry=untry_start;
  tmpt->rsp=rbp(U8 *)+sizeof(CTryStk);
  tmpt->rbp=*rbp;
  tmpt->rflags=GetRFlags;
  tmpt->busy=FALSE;
  tmpt->stk=Fs->stk;
  SaveExceptRegs(tmpt);
  QueIns(tmpt,Fs->last_except);
}

U0 SysUntry()
{
  CExcept *tmpt=Fs->last_except;
  CTaskStk *stk;
  while (Fs->stk!=tmpt->stk && Fs->stk->next_stk) {
//An exception left a function that CallStkGrow had called. We are back on the stack of the try: the later ones
//are given back, as CallStkGrow does when the function returns.
    stk=Fs->stk;
    Fs->stk=stk->next_stk;
    Free(stk);
  }
  QueRem(tmpt);
  Free(tmpt);
}

I64 out_mem_ended=0;		//Tasks that ended because there was no memory
U8 out_mem_last[TASK_NAME_LEN];	//The last one's name

U0 throw(I64 ch=0,Bool no_log=FALSE)
{//ch can be up to 8 chars like $LK,"PutChars",A="MN:PutChars"$().
//In the catcher, fetch ch from Fs->except_ch.
  CExcept *tmpt=Fs->last_except;
  Bool was_raw;
  I64 i;
  U8 *part;
  //In memory: the option above doesn't keep the compiler from using registers, and a catch comes
  //back with others in them
  I64 noreg old_ch=Fs->except_ch,noreg old_catch=Fs->catch_except,noreg my_ch=ch;
  U8 *old_callers[TASK_EXCEPT_CALLERS];
  MemCpy(old_callers,Fs->except_callers,sizeof(U8 *)*TASK_EXCEPT_CALLERS);
  Fs->except_ch=ch;
  for (i=0;i<TASK_EXCEPT_CALLERS;i++)
    Fs->except_callers[i]=Caller(i+1);
  Fs->except_rbp=GetRBP;
  Fs->catch_except=FALSE;
  if (!no_log)	//Only a detail: most are caught. One that nobody catches is a crash, see Panic
    LogPut(LP_KERNEL,LL_DETAIL,"Except:%c:%p:%p:%p:%p:%p:%p",ch,Fs->except_callers[0],
	  Fs->except_callers[1],Fs->except_callers[2],Fs->except_callers[3],
	  Fs->except_callers[4],Fs->except_callers[5]);
  while (Fs->next_except!=&Fs->next_except) {
    tmpt=Fs->last_except;
    if (tmpt->busy) {
//The catch's own code threw: on to the one outside it. It was called again and again
      //once, each time deeper, until the stack ran through the page tables.
      QueRem(tmpt);
      Free(tmpt);
      goto th_next;
    }
    tmpt->busy=GetRBP;
    TestExcept;		//Comes back with the catch's RBP
    SetRBP(Fs->last_except->busy);	//This throw's own: the catch may have had one inside
    if (Fs->catch_except) {
      //Taken by a try inside a catch: that catch goes on with its own exception
      tmpt=Fs->last_except->last;
      while (tmpt!=&Fs->next_except && !tmpt->busy)
	tmpt=tmpt->last;
      if (tmpt!=&Fs->next_except) {
	Fs->except_ch=old_ch;
	Fs->catch_except=old_catch;
	MemCpy(Fs->except_callers,old_callers,sizeof(U8 *)*TASK_EXCEPT_CALLERS);
      }
      TakeExcept;
    }
    tmpt=Fs->last_except;
    QueRem(tmpt);
    Free(tmpt);
th_next:
  }
  if (ExceptEndsTask(my_ch)) {
    if (my_ch=='OutMem') {
      out_mem_ended++;	//Noted without asking for memory. See out_mem_last
      MemCpy(out_mem_last,Fs->task_name,TASK_NAME_LEN);
    }
    //LogPut asks for no memory either. Lines of this part are in Crashes.log too
    if (part=ExceptPart(Fs->task_name)) {
      LogPut(LP_CRASH,LL_ERROR,"A part of the system has ended: %s (task %s). Nobody caught the exception %c, from %p %p %p",
	    part,Fs->task_name,my_ch,Fs->except_callers[0],Fs->except_callers[1],Fs->except_callers[2]);
      except_ended_part=part;
    } else
      LogPut(LP_CRASH,LL_ERROR,"The task %s ended: nobody caught the exception %c, from %p %p %p. The system goes on",
	    Fs->task_name,my_ch,Fs->except_callers[0],Fs->except_callers[1],Fs->except_callers[2]);
    DrvsRelease();
    BlkDevsRelease();
    Exit;
  }
  was_raw=Raw(ON);
  PutExcept(FALSE);
  Panic("Unhandled Exception");
  Raw(was_raw);
}

#exe {Option(OPTf_NO_REG_VAR,OFF);};

U0 Break()
{//Send <CTRL-ALT-c>.
  if (Bt(&Fs->task_flags,TASKf_BREAK_TO_SHIFT_ESC))
    Msg(MSG_KEY_DOWN,CH_SHIFT_ESC,0x20100000201);
  else {
    Fs->wake_jiffy=0;
    TaskRstAwaitingMsg;
    DrvsRelease();
    BlkDevsRelease();
    FlushMsgs;
    throw('Break');
  }
}

Bool BreakLock(CTask *task=NULL)
{//Disables <CTRL-ALT-c>.
  if (!task) task=Fs;
  if (LBts(&task->task_flags,TASKf_BREAK_LOCKED)) return FALSE;
  LBtr(&task->task_flags,TASKf_DOC_OTHER);	//Left from the last time. DocLock sets it after this
  return TRUE;
}

U0 BreakLate()
{//At the end of a whole-file write (FileWrite): a <CTRL-ALT-c> that came in there is thrown now
  if (!Fs->fs_wr && !Bt(&Fs->task_flags,TASKf_BREAK_LOCKED) && LBtr(&Fs->task_flags,TASKf_PENDING_BREAK))
    Break;
}

Bool BreakUnlock(CTask *task=NULL)
{//Reenables <CTRL-ALT-c> and issues any pending breaks. Inside a whole-file write they wait for its end.
  Bool res;
  if (!task) task=Fs;
  res=LBtr(&task->task_flags,TASKf_BREAK_LOCKED);
  if (task->fs_wr<=0 && LBtr(&task->task_flags,TASKf_PENDING_BREAK)) {
    if (task==Fs)
      Break;
    else
      task->rip=&Break;
  }
  return res;
}
