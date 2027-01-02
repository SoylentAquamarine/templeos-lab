I64 boot_used=0,boot_writing=0,boot_len=0;
Bool boot_typed=FALSE;	//A key for a program was pressed during the start: from then on nothing is recorded
U8 boot_line[LOG_TEXT+8];	//A line of the start-up text being put together for the log

U0 LogPrinted(I64 part,U8 *src,I64 n)
{//A line that was printed, without DolDoc's commands ($$FG,4$$ and so on); $$$$ is a real dollar.
  U8 buf[LOG_TEXT+8];
  I64 i,k=0;
  Bool in=FALSE;
  for (i=0;i<n && k<LOG_TEXT;i++) {
    if (src[i]=='$$') {
      if (!in && i+1<n && src[i+1]=='$$') {
	buf[k++]='$$';
	i++;
      } else
	in=!in;
    } else if (!in)
      buf[k++]=src[i];
  }
  buf[k]=0;
  if (k) LogPutTxt(part,LL_DETAIL,Fs->task_name,buf,k);
}

U0 BootRecord(U8 *s)
{//Keep output before a document scrolls away or the desktop clears it. Its lines go in the log too.
  U8 *dst=boot_screen[2],line[LOG_TEXT+8];
  I64 ch,n;
  boot_progress=cnts.jiffies;
  if (boot_typed) return;	//It could be what a person types
  do {
    n=0;
    PUSHFD
    CLI
    while (LBts(&boot_writing,0))
      PAUSE
    while (!n && (ch=*s)) {
      s++;
      if (ch=='\n' || ch=='\t' || ch>=32) {
	if (boot_used<0x100000) dst[boot_used++]=ch;
	if (ch!='\n') boot_line[boot_len++]=ch;
	if (ch=='\n' || boot_len>=LOG_TEXT) {
	  n=boot_len;
	  MemCpy(line,boot_line,n);
	  boot_len=0;
	}
      }
    }
    LBtr(&boot_writing,0);
    POPFD
    if (n) LogPrinted(LP_START,line,n);
  } while (*s);
}

U0 PutKey(I64 ch=0,I64 sc=0)
{//See $LK,"Keyboard Devices",A="HI:Keyboard Devices/System"$.
  CKeyDevEntry *tmpk;
  if (ch||sc) {
    tmpk=keydev.put_key_head.next;
    if (!Bt(&Fs->display_flags,DISPLAYf_SILENT)) {
      if (boot_screen[1] && ch && ch<256) BootRecord(&ch);
      if (kbd.scan_code & SCF_SCROLL && sys_focus_task==Fs)
	while (kbd.scan_code & SCF_SCROLL)
	  Yield; //Wait on SCROLL LOCK Key
      while (tmpk!=&keydev.put_key_head) {
	if ((!(sc&SCF_KEY_DESC) || tmpk->flags & KDF_HAS_DESCS) &&
	      (*tmpk->put_key)(ch,sc))
	  break;
	tmpk=tmpk->next;
      }
    }
  }
}

U0 PutChars(U64 ch)
{//Output chars. Up to 8 chars in a single U64.
//Don't use this.  $LK,"See Print() shortcut.",A="FF:::/System/Help/HolyC.DD,DemoHolyC"$
  while (ch) {
    if (ch&255) PutKey(ch&255,SCF_PRINTED);
    ch>>=8;
  }
}

U0 PutS(U8 *st)
{//Use $LK,"Print",A="MN:Print"$(). See $LK,"Keyboard Devices",A="HI:Keyboard Devices/System"$.
//Don't use this.  $LK,"See Print() shortcut.",A="FF:::/System/Help/HolyC.DD,DemoHolyC"$
  I64 ch;
  U8 *ptr;
  Bool cont=TRUE;
  if (!st) return;
  CKeyDevEntry *tmpk=keydev.put_key_head.next;
  if (!Bt(&Fs->display_flags,DISPLAYf_SILENT)) {
    if (boot_screen[1]) BootRecord(st);
    if (kbd.scan_code & SCF_SCROLL && sys_focus_task==Fs)
      while (kbd.scan_code & SCF_SCROLL)
	Yield;
    while (cont && tmpk!=&keydev.put_key_head) {
      if (tmpk->put_s) {
	if ((*tmpk->put_s)(st))
	  break;
      } else {
	ptr=st;
	while (ch=*ptr++)
	  if ((*tmpk->put_key)(ch,SCF_PRINTED))
	    cont=FALSE;
      }
      tmpk=tmpk->next;
    }
  }
}

U0 KeyDescSet(U8 *fmt,...)
{//Call this from key hndlr to report desc in $LK,"KeyMap",A="MN:KeyMap"$().
  U8 *buf=StrPrintJoin(NULL,fmt,argc,argv);
  StrCpy(keydev.desc,buf);
  keydev.hndlr=Caller;
  Free(buf);
}

U0 KeyDevRem(CKeyDevEntry *tmpk)
{//Remove StdOut hook and free.
  QueRem(tmpk);
  Free(tmpk);
}

CKeyDevEntry *KeyDevAdd(Bool (*fp_put_key)(I64 ch,I64 sc),
	Bool (*fp_puts)(U8 *st),I64 priority,Bool key_descs=FALSE)
{//Places hook in StdOut chain. See $LK,"Keyboard Devices",A="HI:Keyboard Devices/System"$.
  CKeyDevEntry *tmpk=keydev.put_key_head.last,
	*tmpk1=ACAlloc(sizeof(CKeyDevEntry));
  tmpk1->put_key=fp_put_key;
  tmpk1->put_s=fp_puts;
  tmpk1->priority=priority;
  if (key_descs)
    tmpk1->flags|=KDF_HAS_DESCS;
  while (tmpk->priority>priority)
    tmpk=tmpk->last;
  QueIns(tmpk1,tmpk);
  if (tmpk->priority==priority)
    KeyDevRem(tmpk);
  return tmpk1;
}

#define BG_LINE_SIZE	256
U8 bg_line[BG_LINE_SIZE];	//A line being put together for the log
I64 bg_len=0,bg_lock=0;
CTask *bg_task=NULL;	//whose line it is

Bool KDBackground()
{//A task without a window, while the desktop is there. Its output goes to the system log: on the
//raw screen it would cover the whole desktop. The debugger still uses the screen.
  if (!Bt(&sys_run_level,RLf_ADAM_SERVER) || IsDbgMode) return FALSE;
  if (Fs->put_doc || Fs->display_doc) return FALSE;
  return TRUE;
}

U0 KDLogChar(I64 ch)
{//Whole lines, so that two tasks don't mix theirs. A line that is cut off by another task's
//output, or is too long, goes to the log as it is.
  U8 buf[2][BG_LINE_SIZE];
  I64 n[2],i;
  n[0]=n[1]=0;
  PUSHFD
  CLI	//Also called in interrupts: never wait for a lock our own CPU holds
  while (LBts(&bg_lock,0))
    PAUSE
  if (bg_len && (bg_task!=Fs || bg_len>=BG_LINE_SIZE-1)) {
    MemCpy(buf[0],bg_line,bg_len);
    n[0]=bg_len;
    bg_len=0;
  }
  bg_task=Fs;
  if (ch=='\n') {
    MemCpy(buf[1],bg_line,bg_len);
    n[1]=bg_len;
    bg_len=0;
  } else if (ch>=32 && ch<256 || ch=='\t')
    bg_line[bg_len++]=ch;
  LBtr(&bg_lock,0);
  POPFD
  for (i=0;i<2;i++)	//Not under the lock
    if (n[i]) LogPrinted(LP_KERNEL,buf[i],n[i]);
}

Bool KDRawPutKey(I64 ch,I64)
{
  if (KDBackground) {
    KDLogChar(ch);
    return TRUE;
  }
  if (IsRaw) {
    RawPutChar(ch);
    return TRUE;
  } else
    return FALSE;
}

Bool KDRawPutS(U8 *st)
{
  I64 ch;
  if (KDBackground) {
    while (ch=*st++)
      KDLogChar(ch);
    return TRUE;
  }
  if (IsRaw) {
    while (ch=*st++)
      RawPutChar(ch);
    return TRUE;
  } else
    return FALSE;
}

Bool KDInputFilter()
{//What In, InStr and InFile print is meant as keys. Not what a program behind walls says there, or an error with
//a name in it: as keys it would be typed into a command line. That is only shown
  return Bt(&Fs->task_flags,TASKf_INPUT_FILTER_TASK) && !Fs->r3_proc && !Bt(&Fs->display_flags,DISPLAYf_WALLED);
}

Bool KDInputFilterPutKey(I64 ch,I64 scan_code)
{
  if (KDInputFilter || Bt(&Fs->task_flags,TASKf_INPUT_FILTER_TASK) && !(scan_code&SCF_PRINTED)) {
    Msg(MSG_KEY_DOWN,ch,scan_code&~SCF_PRINTED);
    return TRUE;
  } else
    return FALSE;
}

Bool KDInputFilterPutS(U8 *st)
{
  I64 ch;
  if (KDInputFilter) {
    while (ch=*st++)
      Msg(MSG_KEY_DOWN,ch,0);
    return TRUE;
  } else
    return FALSE;
}

//The orderly way down is in Adam/ShutDown.HC (docs/SHUTDOWN.md). It puts itself in shut_fp, and
//Reboot goes through it. These names are in no header: Adam looks them up, because a build's first
//stage runs Adam on an older kernel.
Bool (*shut_fp)()=NULL;
//Bit 0: Ctrl-Alt-Del asked for a restart, and ShutDown.HC hasn't finished or cancelled it. It
//sets the whole number to 0 then.
//A key press comes here on two ways: from the interrupt, and later from the window manager's
//task (a USB keyboard only on the second). Each way has two bits of its own, way 0 and way 1:
//bit 4+way: it has seen the press that asked. Bit 8+way: it has seen Delete let go after that.
I64 shut_key=0;

U0 CtrlAltDelUp(Bool in_irq)
{//Delete was let go
  I64 way=0;
  if (in_irq) way=1;
  if (Bt(&shut_key,4+way)) LBts(&shut_key,8+way);
}

I64 sys_key_hold=0;	//Not 0: a login screen is up, and the Ctrl-Alt-letter keys do nothing. Restarting still works

U0 CtrlAltDel(I64,Bool in_irq=FALSE)
{//The first press asks for an orderly restart. A second one, or one before ShutDown.HC is loaded,
//resets at once as it always did: the way out when the system hangs.
//It is a second press only when the same way saw Delete let go in between. So a key that is held
//and repeats never resets, and neither does the same press arriving on the other way.
  I64 way=0;
  if (in_irq) way=1;
  if (shut_fp) {
    if (!LBts(&shut_key,0)) {
      LBts(&shut_key,4+way);
      return;
    }
    if (!LBts(&shut_key,4+way)) return;	//The press that asked, on the other way
    if (!Bt(&shut_key,8+way)) return;	//Still held
  }
  LBts(sys_ctrl_alt_flags,CTRL_ALT_DEL);
}

U0 CtrlAltC(I64)
{
  LBts(sys_ctrl_alt_flags,CTRL_ALT_C);
}

U0 CtrlAltD(I64)
{
  if (!IsDbgMode) {
    if (Fs==Gs->idle_task)
      BptS(sys_winmgr_task->rip,sys_winmgr_task);
    else
      BptS(*keydev.ctrl_alt_ret_addr);
  }
}

U0 CtrlAltF(I64)
{
  SwapI64(&text.font,&text.aux_font);
}

U0 CtrlAltM(I64)
{
  Mute(!IsMute);
}

U0 CtrlAltN(I64)
{
  LBts(sys_ctrl_alt_flags,CTRL_ALT_TAB);
}

U0 CtrlAltT(I64)
{
  User;
}

U0 CtrlAltV(I64)
{
  VGAFlush;
}

U0 CtrlAltX(I64)
{
  LBts(sys_ctrl_alt_flags,CTRL_ALT_X);
}

U0 CtrlAltCBSet(U8 ch,U0 (*fp_hndlr)(I64 sc),
	U8 *no_shift_desc=NULL,U8 *shift_desc=NULL,Bool in_irq=FALSE)
{//Set callback for <CTRL-ALT-letter>.
  ch=ToUpper(ch)-'A';
  if (ch<26) {
    keydev.fp_ctrl_alt_cbs[ch]=fp_hndlr;

    Free(keydev.ctrl_alt_no_shift_descs[ch]);
    if (no_shift_desc)
      keydev.ctrl_alt_no_shift_descs[ch]=AStrNew(no_shift_desc);
    else
      keydev.ctrl_alt_no_shift_descs[ch]=NULL;

    Free(keydev.ctrl_alt_shift_descs[ch]);
    if (shift_desc)
      keydev.ctrl_alt_shift_descs[ch]=AStrNew(shift_desc);
    else
      keydev.ctrl_alt_shift_descs[ch]=NULL;

    BEqu(&keydev.ctrl_alt_in_irq_flags,ch,in_irq);
  }
}

U0 KeyDevInit()
{
  keydev.fp_ctrl_alt_cbs	=CAlloc(26*sizeof(U8 *));
  keydev.ctrl_alt_no_shift_descs=CAlloc(26*sizeof(U8 *));
  keydev.ctrl_alt_shift_descs	=CAlloc(26*sizeof(U8 *));
  keydev.ctrl_alt_in_irq_flags	=0;
  MemSet(&keydev.put_key_head,0,sizeof(CKeyDevEntry));
  QueInit(&keydev.put_key_head);
  KeyDevAdd(&KDInputFilterPutKey,&KDInputFilterPutS,0x40000000,FALSE);
  KeyDevAdd(&KDRawPutKey,&KDRawPutS,0x60000000,FALSE);
  CtrlAltCBSet('C',&CtrlAltC,"Cmd /Break Execution",,TRUE);
  CtrlAltCBSet('D',&CtrlAltD,"Cmd /Enter Debugger",,TRUE);
  CtrlAltCBSet('F',&CtrlAltF,"Cmd /Toggle Aux Font");
  CtrlAltCBSet('M',&CtrlAltM,"Cmd /Toggle Mute");
  CtrlAltCBSet('N',&CtrlAltN,"Cmd /Next Focus Task",,TRUE);
  CtrlAltCBSet('T',&CtrlAltT,"Cmd /Terminal Window");
  CtrlAltCBSet('V',&CtrlAltV,"Cmd /VGA Flush",,TRUE);
  CtrlAltCBSet('X',&CtrlAltX,"Cmd /Kill Focused Task",,TRUE);
}
