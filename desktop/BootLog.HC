//Boot log: runs in the Adam task (via Once.HC) so the writer task lives on.
//Writes USB log, drives and mouse state to BootLog.TXT on the USB stick
//only (never the NVMe): at boot, then every 30 s for 10 minutes.

U0 BootLogSave()
{
  I64 i,l=UsbLet;
  U8 *s,*name,*t=UsbLogTxt;
  CDrv *dv;
  if (!l) return;
  s=CAlloc(StrLen(t)+8192);
  CatPrint(s,"TempleOS boot log, mode %d, %d CPU(s), uptime %.1fs\n\n",
	sys_boot_blk,mp_cnt,tS);
  CatPrint(s,"%s\nDrives:\n",t);
  for (i=0;i<26;i++) {
    dv=&blkdev.drvs[i];
    if (dv->dv_signature==DRV_SIGNATURE_VAL)
      CatPrint(s,"  %c: fs %d bd type %d offset %X size %X\n",
	    'A'+i,dv->fs_type,dv->bd->type,dv->drv_offset,dv->size);
  }
  CatPrint(s,"Home: %s\n",blkdev.home_dir);
  CatPrint(s,"Mouse: installed %d pkt %d pos %d,%d bttns %d%d%d\n",
	ms_hard.installed,ms_hard.pkt_size,ms.pos.x,ms.pos.y,
	ms_hard.bttns[0],ms_hard.bttns[1],ms_hard.bttns[2]);
  name=MStrPrint("%c:/BootLog.TXT",l);
  try
    FileWrite(name,s,StrLen(s));
  catch
    Fs->catch_except=TRUE;
  Free(name);
  Free(s);
}

U0 BootLogLater(I64 dummy=0)
{
  I64 i;
  no_warn dummy;
  for (i=0;i<20;i++) {//Every 30 s for 10 minutes: latest state on the stick
    Sleep(30000);
    BootLogSave;
  }
}

BootLogSave;
Spawn(&BootLogLater,NULL,"BootLog");
