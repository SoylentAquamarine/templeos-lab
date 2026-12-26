OnceExe;
//Kernel USB/NVMe reports, callable at the prompt.
Adam("public extern U0 UsbRep();public extern U0 NVKRep();"
      "public extern U8 *UsbLogTxt();public extern I64 UsbLet();");

U0 BootLogSave()
{//Write USB log, drives and mouse state to BootLog.TXT on the USB stick
//only (never the NVMe). Done at boot and again a minute later.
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
  no_warn dummy;
  Sleep(60000);
  BootLogSave;
}

try {
  BootLogSave;
  Spawn(&BootLogLater,NULL,"BootLog");
} catch
  Fs->catch_except=TRUE;
//Boot menu digit, passed by BootMHD2/BootHD in sys_boot_blk.
switch (sys_boot_blk) {
  case 2:
    "\nCommand line mode. Drivers are not loaded.\n"
	  "Type Help; for help.\n";
    break;
  case 3:
    "\nSAFE MODE: text screen, 1 CPU, 128 MB, no NVMe, no drivers.\n";
    break;
  default:
    Adam("#include \"C:/Home/Drivers/MakeDrivers\";"
	  "#include \"C:/Home/Net/MakeNetAll\";");
    ExeFile("~/Classic.HC");
}
