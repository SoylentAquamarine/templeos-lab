//Says it in a window when a disk can't be written any more: it refused to put down what was written
//(Kernel/BlkDev/DskDrv.HC, DrvFlush). Files on it can still be read. Also, once, when a USB stick never confirms
//that it has put down what was written (Kernel/BlkDev/DskUsb.HC, UsbFlush).
// And once, when the registry was damaged and a new one was begun (Adam/ARegistry.HC).
// And when a task that is a part of the system has ended by an error that nobody caught (Kernel/KExcept.HC).
// And when a stick was pulled out while something was being saved on it.
//The names begin with Dkw: Dw belongs to Drivers/DispWin.HC. It is loaded later, and the command in DkwSay would reach its DwText
I64 DkwLost()
{//The kernel's UsbLost. Not by extern: a build's first stage runs on an older kernel
  CHashExport *e=HashFind("UsbLost",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  I64 (*lost)();
  if (!e) return 0;
  lost=e->val;
  return (*lost)();
}

Bool dkw_shown=FALSE;	//The window has its text
U0 DkwText(U8 *st)
{//In the window's own task. Not PopUpOk: what somebody is just typing would go into its text, and Enter would close it
//unread. Here only Esc or the window's X does, and not in the first second
  WinTitle("Message");
  DocPut->flags|=DOCF_SIZE_MIN;
  DocPrint(,"%s\nPress Esc to close this message.\n",st);
  dkw_shown=TRUE;
  Sleep(1000);
  FlushMsgs;
  ViewOnly;
}

CTask *dkw_task=NULL;	//The task of the window that is open now, and its text
I64 dkw_num=0;
U8 *dkw_st=NULL;

U0 DkwShow(U8 *st)
{//A task of its own, and the window is its pop-up: so the window opens in the middle of the screen. Closed with
//Ctrl-Alt-X, a pop-up ends its parent too: then that is this task, not DiskWatch
  try
    PopUpPrint("WinTallNew;DkwText(0x%X);",st);
  catch
    Fs->catch_except=TRUE;	//DkwSay sees that there is no window
}

Bool DkwOpen()
{
  return TaskValidate(dkw_task) && dkw_task->task_num==dkw_num;
}

U0 DkwSay(U8 *st)
{//One window after the other: it waits until the last one is closed, and then until the new one shows its text. Without
//memory for it there is an exception, and DiskWatchTask says it again later.
  while (DkwOpen) Sleep(200);
  dkw_task=NULL;
  Free(dkw_st);
  dkw_st=st;
  dkw_shown=FALSE;
  dkw_task=Spawn(&DkwShow,st,"DiskWatchSay",,Fs);	//It ends with DiskWatch, as the text does
  dkw_num=dkw_task->task_num;
  while (!dkw_shown && DkwOpen) Sleep(20);
  if (!dkw_shown) throw('OutMem');
}

U8 *DkwPart(Bool said=FALSE)
{//The part of the system that has ended, until it was said
  CHashExport *e=HashFind("except_ended_part",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  U8 **p,*res;
  if (!e) return NULL;
  p=e->val;
  res=*p;
  if (said) *p=NULL;
  return res;
}

CBlkDev *DkwDisk(I64 i,I64 flag)
{//The disk of drive place i, if it has that flag
  CDrv *dv=&blkdev.drvs[i];
  CBlkDev *bd=dv->bd;
  if (dv->dv_signature==DRV_SIGNATURE_VAL && bd && bd->bd_signature==BD_SIGNATURE_VAL && bd->flags&flag) return bd;
  return NULL;
}

U0 DkwLook(CBlkDev **told,CBlkDev **unsure,I64 *lost)
{//One round. What was said is marked afterwards: after an exception the next round says it again
  I64 i;
  U8 *st;
  CBlkDev *bd;
  for (i=0;i<DRVS_NUM;i++) {
    bd=DkwDisk(i,BDF_FLUSH_FAILED);
    if (bd && told[bd-blkdev.blkdevs]!=bd) {
      Sleep(4000);	//A stick that was pulled out fails first, and is taken away a moment later
      if (DkwDisk(i,BDF_FLUSH_FAILED)==bd) {
	DkwSay(MStrPrint("Drive %C can't be written any more.\n\n"
	      "The disk reported an error while something was\nsaved. To keep your files safe, CalicOS writes\n"
	      "nothing more to this disk. You can still read it.\n\n"
	      "Save open work to another drive. Then restart.\nIf this comes again, the disk may be failing.\n",bd->first_drv_let));
	told[bd-blkdev.blkdevs]=bd;
      }
    }
    bd=DkwDisk(i,BDF_FLUSH_UNSURE);
    if (bd && unsure[bd-blkdev.blkdevs]!=bd) {
      DkwSay(MStrPrint("Drive %C doesn't confirm that it has stored\nwhat was saved. You can go on using it.\n\n"
	    "Before you pull it out, shut the computer down,\nor wait half a minute after the last saving.\n",bd->first_drv_let));
      unsure[bd-blkdev.blkdevs]=bd;
    }
  }
  if (registry_damaged_st && desktop_drawn) {
    st=registry_damaged_st;
    DkwSay(StrNew(st));	//Not st itself: it may be another task's
    if (registry_damaged_st==st) registry_damaged_st=NULL;
  }
  if (desktop_drawn && (st=DkwPart)) {
    DkwSay(MStrPrint("A part of CalicOS has stopped after an error:\n%s.\n\n"
	  "Everything else goes on. Save your work and\nrestart when it suits you.\n\n"
	  "What happened is in the log, in Crashes.log.\n",st));
    if (DkwPart==st) DkwPart(TRUE);	//Another may have ended meanwhile
  }
  if (!*lost) *lost=DkwLost;	//It tells only once
  if (*lost) {
    DkwSay(MStrPrint("Drive %C was pulled out while something was\nbeing saved on it. That may be missing now.\n\n"
	  "When you put it in again, look whether your\nfiles are complete, and save them once more.\n\n"
	  "Next time, click the USB stick beside the clock\nand choose Eject first.\n",*lost));
    *lost=0;
  }
  for (i=0;i<BLKDEVS_NUM;i++) {	//Another stick by now?
    bd=&blkdev.blkdevs[i];
    if (bd->bd_signature!=BD_SIGNATURE_VAL || !(bd->flags&BDF_FLUSH_FAILED)) told[i]=NULL;
    if (bd->bd_signature!=BD_SIGNATURE_VAL || !(bd->flags&BDF_FLUSH_UNSURE)) unsure[i]=NULL;
  }
}

U0 DiskWatchTask(I64)
{
  I64 i,lost=0,err[2];
  CBlkDev *told[BLKDEVS_NUM],*unsure[BLKDEVS_NUM];
  err[0]=err[1]=0;
  MemSet(told,0,sizeof(told));
  MemSet(unsure,0,sizeof(unsure));
  if (sys_boot_blk!=2 && sys_boot_blk!=3)	//Else there is no desktop
    for (i=0;i<120 && !desktop_drawn;i++)	//It would cover the window. A minute at most: it may never come
      Sleep(500);
  Sleep(1000);
  while (TRUE) {
    try
      DkwLook(told,unsure,&lost);
    catch
      GoesOn("Warnings about disks",err);
    Sleep(2000);
  }
}
Spawn(&DiskWatchTask,NULL,"DiskWatch");
