CJob *MsgTake(CTask *task)
{//Called with irq's off. Takes the first message out of a task's queue, NULL if there is none. With the queue's
//lock: another processor may be putting one in. Jobs before it stay: a pop-up can't do its parent's, and an input
//filter that waits for a key can't begin the next text. To wait for them here was for ever.
  CJobCtrl *ctrl=&task->srv_ctrl;
  CJob *tmpc;
  while (LBts(&ctrl->flags,JOBCf_LOCKED))
    PAUSE
  tmpc=ctrl->next_waiting;
  while (tmpc!=&ctrl->next_waiting && tmpc->job_code!=JOBT_MSG)
    tmpc=tmpc->next;
  if (tmpc==&ctrl->next_waiting)
    tmpc=NULL;
  else
    QueRem(tmpc);
  LBtr(&ctrl->flags,JOBCf_LOCKED);
  return tmpc;
}

U0 MsgSleep()
{//The next Yield sleeps until a message or a job comes. First the flags, then a look at the queue. Those who send
//do it the other way round: first the queue, then the flags. So one of the two always sees the other. Irq's are
//off: the timer's interrupt doesn't come back to a task with this flag, and it would sleep before it has looked.
  CTask *task=Fs;
  CJobCtrl *ctrl;
  CJob *tmpc;
  Bool awake;
  PUSHFD
  CLI
  LBts(&Fs->task_flags,TASKf_IDLE);
  LBts(&Fs->task_flags,TASKf_AWAITING_MSG);
  //A Ctrl-Alt-C in a menu is only a flag, see ScanMsg
  awake=Bt(&Fs->task_flags,TASKf_BREAK_TO_SHIFT_ESC) && !Bt(&Fs->task_flags,TASKf_BREAK_LOCKED) &&
	Bt(&Fs->task_flags,TASKf_PENDING_BREAK);
  while (task && !awake) {
    ctrl=&task->srv_ctrl;
    while (LBts(&ctrl->flags,JOBCf_LOCKED))
      PAUSE
    tmpc=ctrl->next_waiting;
    if (task==Fs && tmpc!=&ctrl->next_waiting && tmpc->job_code!=JOBT_TEXT_INPUT)
      awake=TRUE;	//Our own job: JobsHndlr does it
    while (tmpc!=&ctrl->next_waiting && !awake) {
      if (tmpc->job_code==JOBT_MSG) awake=TRUE;
      tmpc=tmpc->next;
    }
    LBtr(&ctrl->flags,JOBCf_LOCKED);
    if (task->parent_task && task->parent_task->popup_task==task)
      task=task->parent_task;	//A pop-up gets its parent's messages too, see ScanMsg
    else
      task=NULL;
  }
  if (awake) {
    LBtr(&Fs->task_flags,TASKf_AWAITING_MSG);
    LBtr(&Fs->task_flags,TASKf_IDLE);
  }
  POPFD
}

U0 InputFilterTask()
{
  CJob *tmpc;
  I64 old_flags=GetRFlags;
  Fs->win_inhibit=WIG_USER_TASK_DFT;
  CLI
  TaskLinksLock;	//The one before us sends its messages on to us, and we to the next, if that is a filter too
  LBts(&Fs->task_flags,TASKf_INPUT_FILTER_TASK);
  LBts(&Fs->last_input_filter_task->task_flags,TASKf_FILTER_INPUT);
  if (Bt(&Fs->next_input_filter_task->task_flags,TASKf_INPUT_FILTER_TASK))
    LBts(&Fs->task_flags,TASKf_FILTER_INPUT);
  TaskLinksUnlock;
  SetRFlags(old_flags);
  while (TRUE) {
    CLI
    JobsHndlr(old_flags);
    while (LBts(&Fs->srv_ctrl.flags,JOBCf_LOCKED))
      PAUSE
    tmpc=Fs->srv_ctrl.next_waiting;
    if (tmpc!=&Fs->srv_ctrl.next_waiting && tmpc->job_code==JOBT_TEXT_INPUT)
      QueRem(tmpc);
    else {
      tmpc=NULL;
      LBts(&Fs->task_flags,TASKf_ENDING);	//With the lock: who sends now looks for another way, see TaskText
    }
    LBtr(&Fs->srv_ctrl.flags,JOBCf_LOCKED);
    if (!tmpc)
      break;
    SetRFlags(old_flags);
    try
	    ExePrint("%s",tmpc->aux_str);
    catch
      Fs->catch_except=TRUE;
    JobDel(tmpc);
  }
  TaskLinksLock;
  TaskFilterRem(Fs);
  TaskLinksUnlock;
  SetRFlags(old_flags);
}

I64 ScanMsg(I64 *_arg1=NULL,I64 *_arg2=NULL,I64 mask=~1,CTask *task=NULL)
{/*Check for a message of type specified by a one in the mask.
Throw-out messages not in mask.
If no message fit mask, return NULL immediately.
Remove desired message, return $LK,"msg_code",A="MN:MSG_CMD"$.
Note: This delivers messages from parent down to pop-up.
*/
  I64 res,sc,old_flags;
  CJob *tmpc;
  Bool other;
  if (!task) task=Fs;
  old_flags=GetRFlags;
  if (task==Fs && Bt(&Fs->task_flags,TASKf_BREAK_TO_SHIFT_ESC) &&
	!Bt(&Fs->task_flags,TASKf_BREAK_LOCKED) && LBtr(&Fs->task_flags,TASKf_PENDING_BREAK))
    Break;	//Ctrl-Alt-C in a menu: a message to ourselves. See BREAK_FOCUS_USER in Sched.HC
  while (TRUE) {
    CLI
    if (task==Fs)
      JobsHndlr(old_flags);
    if (!(tmpc=MsgTake(task)))
      break;
    SetRFlags(old_flags);
    res=tmpc->msg_code;
    if (_arg1)
      *_arg1=tmpc->aux1;
    sc=tmpc->aux2;
    if (_arg2)
      *_arg2=sc;
    other=Bt(&tmpc->flags,JOBf_FROM_PROG) && !Fs->r3_proc;	//The program has ended, or a pop-up of the system's asks here
    JobDel(tmpc);
    if (!other && 0<=res<64 && (res!=MSG_KEY_DOWN || !(sc&SCF_KEY_DESC) ||
	  !Bt(&task->win_inhibit,WIf_SELF_KEY_DESC)) && Bt(&mask,res))
      goto sm_done;
  }
  res=MSG_NULL;
  if (_arg1)
    *_arg1=0;
  if (_arg2)
    *_arg2=0;
  if (task->parent_task&&task->parent_task->popup_task==task) {
    SetRFlags(old_flags);
    return ScanMsg(_arg1,_arg2,mask,task->parent_task);
  }
sm_done:
  SetRFlags(old_flags);
  return res;
}

I64 FlushMsgs(CTask *task=NULL)
{//Throw away all messages.  Return count.
  I64 res=0,arg1,arg2;
  while (ScanMsg(&arg1,&arg2,~1,task))
    res++;
  return res;
}

I64 GetMsg(I64 *_arg1=NULL,I64 *_arg2=NULL,I64 mask=~1,CTask *task=NULL)
{//Wait for a message of type specified by a one in the mask.
//Throw-out all messages not in mask.
  //Returns $LK,"msg_code",A="MN:MSG_CMD"$. See $LK,"::/Programs/Examples/MsgLoop.HC"$.
  I64 res;
  if (!task) task=Fs;
  LBtr(&task->task_flags,TASKf_IDLE);
  while (!(res=ScanMsg(_arg1,_arg2,mask,task))) {
    if (task==Fs)
      MsgSleep;		//CalicOS: sleep until a message
    else	//It may be busy with something else: not put to sleep by us
      LBts(&task->task_flags,TASKf_IDLE);
    Yield;
  }
  LBtr(&task->task_flags,TASKf_IDLE);
  return res;
}

I64 ScanChar()
{//Checks for $LK,"MSG_KEY_DOWN",A="MN:MSG_KEY_DOWN"$ and returns 0 immediately if no key.
//Waits for $LK,"MSG_KEY_UP",A="MN:MSG_KEY_UP"$ of non-zero $LK,"ASCII",A="MN:CH_CTRLA"$ key and returns $LK,"ASCII",A="MN:CH_CTRLA"$ if key.
  //$LK,"ScanMsg",A="MN:ScanMsg"$() throws away other message types.
  I64 arg1a,arg2a,arg1b,arg2b;
  if (!ScanMsg(&arg1a,&arg2a,1<<MSG_KEY_DOWN)||!arg1a)
    return 0;
  else
    do GetMsg(&arg1b,&arg2b,1<<MSG_KEY_UP);
    while (!arg1b);  //Be careful of $LK,"SC_SHIFT",A="MN:SC_SHIFT"$ and $LK,"SC_CTRL",A="MN:SC_CTRL"$, etc.
  return arg1a;
}

Bool ScanKey(I64 *_ch=NULL,I64 *_scan_code=NULL,Bool echo=FALSE)
{//Checks for $LK,"MSG_KEY_DOWN",A="MN:MSG_KEY_DOWN"$ and returns FALSE immediately if no key.
//Sets $LK,"ASCII",A="MN:CH_CTRLA"$ and $LK,"scan_code",A="FI:::/System/Help/CharOverview.DD"$.
  //Removes key message and returns TRUE.
  //$LK,"ScanMsg",A="MN:ScanMsg"$() throws away other message types.
  I64 ch=0,sc=0;
  if (ScanMsg(&ch,&sc,1<<MSG_KEY_DOWN)) {
    if (_ch) *_ch=ch;
    if (_scan_code) *_scan_code=sc;
    if (echo)
      PutKey(ch,sc);
    return TRUE;
  } else {
    if (_ch) *_ch=0;
    if (_scan_code) *_scan_code=0;
    return FALSE;
  }
}

I64 GetKey(I64 *_scan_code=NULL,Bool echo=FALSE,Bool raw_cursor=FALSE)
{//Waits for $LK,"MSG_KEY_DOWN",A="MN:MSG_KEY_DOWN"$ message and returns $LK,"ASCII",A="MN:CH_CTRLA"$.
//Sets $LK,"scan_code",A="FI:::/System/Help/CharOverview.DD"$.
  //$LK,"ScanKey",A="MN:ScanKey"$() throws away other message types.
  I64 ch,sc;
  Bool cursor_on=FALSE;
  while (!ScanKey(&ch,&sc,FALSE)) {
    if (IsRaw && raw_cursor) {
      if (!cursor_on && ToI64(GetTSC*5/cnts.time_stamp_freq)&1) {
	'Û';
	cursor_on=TRUE;
      } else if (cursor_on && !(ToI64(GetTSC*5/cnts.time_stamp_freq)&1)) {
	'' CH_BACKSPACE;
	cursor_on=FALSE;
      }
    }
    LBts(&Fs->task_flags,TASKf_IDLE);
    if (IsDbgMode) {
//We don't want interrupt-driven keyboard when in debugger
      //because that could have side-effects or crash, so we poll
      //keyboard when in debugger with interrupts off.
      PUSHFD
      CLI
      KbdMsHndlr(TRUE,FALSE);
      KbdMsgsQue;
      POPFD
    } else {
      MsgSleep;
      Yield;
    }
    LBtr(&Fs->task_flags,TASKf_IDLE);
  }
  if (IsRaw && raw_cursor && cursor_on)
    '' CH_BACKSPACE;
  if (echo)
    PutKey(ch,sc);
  if (_scan_code) *_scan_code=sc;
  return ch;
}

I64 GetChar(I64 *_scan_code=NULL,Bool echo=TRUE,Bool raw_cursor=FALSE)
{//Waits for non-zero $LK,"ASCII",A="MN:CH_CTRLA"$ key.
//Sets $LK,"scan_code",A="FI:::/System/Help/CharOverview.DD"$.
  I64 ch1;
  do ch1=GetKey(_scan_code,FALSE,raw_cursor);
  while (!ch1);
  if (echo)
    "$$PT$$%c$$FG$$",ch1;
  return ch1;
}

U8 *GetStr(U8 *msg=NULL,U8 *dft=NULL,I64 flags=0)
{//Returns a $LK,"MAlloc",A="MN:MAlloc"$()ed prompted string.  See $LK,"Flags",A="MN:GSF_SHIFT_ESC_EXIT"$.
  U8 *st;
  if (msg)
    "" msg,dft;
  st=(*fp_getstr2)(flags);
  if (!*st) {
    Free(st);
    if (dft)
      return StrNew(dft);
    else
      return StrNew("");
  }
  return st;
}

I64 GetS(U8 *buf,I64 size,Bool allow_ext=TRUE)
{//Prompt into fixed length string. Size must include terminator.
  U8 *st;
  I64 ch,i=0;
  if (!size || !buf) return 0;
  if (allow_ext) {
    st=GetStr;
    if (StrLen(st)>size-1) {
      MemCpy(buf,st,size-1);
      buf[size-1]=0;
    } else
      StrCpy(buf,st);
    i=StrLen(buf);
    Free(st);
  } else {
    while (TRUE) {
      ch=GetChar(,FALSE,IsDbgMode);
      if (ch=='\n') {
	'' ch;
	break;
      } else if (ch==CH_BACKSPACE) {
	if (i>0) {
	  i--;
	  '' ch;
	}
      } else {
	if (i<size-1) {
	  buf[i++]=ch;
	  '' ch;
	}
      }
    }
    buf[i]=0;
  }
  return i;
}
