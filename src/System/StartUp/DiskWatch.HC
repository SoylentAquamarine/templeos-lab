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

U0 DkwText(U8 *st)
{//In the window's own task. Not PopUpOk: what somebody is just typing would go into its text, and Enter would close it
//unread. Here only Esc or the window's X does, and not in the first second
  WinTitle("Message");
  DocPut->flags|=DOCF_SIZE_MIN;
  DocPrint(,"%s\nPress Esc to close this message.\n",st);
  Sleep(1000);
  FlushMsgs;
  ViewOnly;
}

U0 DkwSay(U8 *st)
{//Without memory for the window there is none. The task must go on: later warnings matter too
  try
    PopUpPrint("WinTallNew;DkwText(0x%X);",st);
  catch
    Fs->catch_except=TRUE;
  Free(st);
}

U8 *DkwPart()
{//The part of the system that has ended, once
  CHashExport *e=HashFind("except_ended_part",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  U8 **p,*res;
  if (!e) return NULL;
  p=e->val;
  res=*p;
  *p=NULL;
  return res;
}

CBlkDev *DkwDisk(I64 i,I64 flag)
{//The disk of drive place i, if it has that flag
  CDrv *dv=&blkdev.drvs[i];
  CBlkDev *bd=dv->bd;
  if (dv->dv_signature==DRV_SIGNATURE_VAL && bd && bd->bd_signature==BD_SIGNATURE_VAL && bd->flags&flag) return bd;
  return NULL;
}

U0 DiskWatchTask(I64)
{
  I64 i,l;
  U8 *st;
  CBlkDev *bd,*told[BLKDEVS_NUM],*unsure[BLKDEVS_NUM];
  MemSet(told,0,sizeof(told));
  MemSet(unsure,0,sizeof(unsure));
  if (sys_boot_blk!=2 && sys_boot_blk!=3)	//Else there is no desktop
    for (i=0;i<120 && !desktop_drawn;i++)	//It would cover the window. A minute at most: it may never come
      Sleep(500);
  Sleep(1000);
  while (TRUE) {
    for (i=0;i<DRVS_NUM;i++) {
      bd=DkwDisk(i,BDF_FLUSH_FAILED);
      if (bd && told[bd-blkdev.blkdevs]!=bd) {
	Sleep(4000);	//A stick that was pulled out fails first, and is taken away a moment later
	if (DkwDisk(i,BDF_FLUSH_FAILED)==bd) {
	  told[bd-blkdev.blkdevs]=bd;
	  DkwSay(MStrPrint("Drive %C can't be written any more.\n\n"
		"The disk reported an error while something was\nsaved. To keep your files safe, CalicOS writes\n"
		"nothing more to this disk. You can still read it.\n\n"
		"Save open work to another drive. Then restart.\nIf this comes again, the disk may be failing.\n",bd->first_drv_let));
	}
      }
      bd=DkwDisk(i,BDF_FLUSH_UNSURE);
      if (bd && unsure[bd-blkdev.blkdevs]!=bd) {
	unsure[bd-blkdev.blkdevs]=bd;
	DkwSay(MStrPrint("Drive %C doesn't confirm that it has stored\nwhat was saved. You can go on using it.\n\n"
	      "Before you pull it out, shut the computer down,\nor wait half a minute after the last saving.\n",bd->first_drv_let));
      }
    }
    if (registry_damaged_st && desktop_drawn) {
      st=registry_damaged_st;
      registry_damaged_st=NULL;
      DkwSay(StrNew(st));	//Not st itself: it may be another task's
    }
    if (desktop_drawn && (st=DkwPart))
      DkwSay(MStrPrint("A part of CalicOS has stopped after an error:\n%s.\n\n"
	    "Everything else goes on. Save your work and\nrestart when it suits you.\n\n"
	    "What happened is in the log, in Crashes.log.\n",st));
    if (l=DkwLost)
      DkwSay(MStrPrint("Drive %C was pulled out while something was\nbeing saved on it. That may be missing now.\n\n"
	    "When you put it in again, look whether your\nfiles are complete, and save them once more.\n\n"
	    "Next time, click the USB stick beside the clock\nand choose Eject first.\n",l));
    for (i=0;i<BLKDEVS_NUM;i++) {	//Another stick by now?
      bd=&blkdev.blkdevs[i];
      if (bd->bd_signature!=BD_SIGNATURE_VAL || !(bd->flags&BDF_FLUSH_FAILED)) told[i]=NULL;
      if (bd->bd_signature!=BD_SIGNATURE_VAL || !(bd->flags&BDF_FLUSH_UNSURE)) unsure[i]=NULL;
    }
    Sleep(2000);
  }
}
Spawn(&DiskWatchTask,NULL,"DiskWatch");
