//Install.HC - install CalicOS from the USB stick it is running from onto this computer's
//internal disk. Start > System > Install CalicOS, or:  #include "::/System/Install/Install";
//
//It finds the internal disks the kernel's own drivers know and offers each:
//  NVMe  NvRelayout (NvInstall.HC): MBR with C 27 GB, D 1 GB (safe mode), a 32 MB EFI
//        partition and a data partition. Starts from the BIOS or UEFI. As on the HP.
//  SATA  MacInstall (MacInstall.HC): GPT with one 20 GB FAT32 EFI system partition holding
//        everything. Starts from UEFI, including Macs. As on the MacBook Pro.
//The chosen disk is ERASED, after you type YES. The partition table is written last, so an
//install that stops halfway leaves a disk the firmware ignores, and the stick still starts.

#include "::/System/Install/NvInstall"
#include "::/System/Install/MacInstall"

U0 InsShow(U8 *what,CBlkDev *bd,I64 blks,U8 *serial=NULL)
{//The disk that would be erased: which one it is and what is on it now.
  U8 model[41];
  I64 i;
  *model=0;
  if (bd) {
    DiskBus(bd,model);
    for (i=0;model[i];i++)
      model[i]=DiskChar(model[i]);
    while (i && model[i-1]==' ')	//Disks fill their name up with spaces
      model[--i]=0;
  }
  "\n$$RED$$This disk would be erased:$$FG$$ %s disk, %d GB, %s",what,blks>>21,model;
  if (serial && *serial) {
    " serial number ";
    for (i=0;serial[i];i++)
      "%c",DiskChar(serial[i]);
  }
  "\nOn it now (sizes in blocks, 2048 are 1 MB):\n";
  if (!bd)
    "  not known: CalicOS can't read it\n";
  else
    try
      DiskScan(bd,-1,blks);
    catch {
      Fs->catch_except=TRUE;
      "  can't be read\n";
    }
}

U0 CalicInstall()
{
  I64 nv=0,sata=0,nsata=0,ch;
  CBlkDev *stick=NULL;
  if (nvi_usb)
    stick=NvIFind(nvi_usb);
  "\n$$WW,1$$$$BLUE$$Install CalicOS$$FG$$\n\n";
  if (!stick || Let2BlkDev('C',FALSE)!=stick) {
    "CalicOS is not running from a USB stick here. Start the computer from the CalicOS "
	  "stick (pick it in the firmware's boot menu) and run the installer there.\n";
    return;
  }
  if (nvi_nvk_blks)
    nv=*nvi_nvk_blks;
  if (nvi_ahci_cnt)
    nsata=*nvi_ahci_cnt;
  if (nsata==1 && nvi_ahci_blks)
    sata=(*nvi_ahci_blks)(0);
  "Internal disks:\n";
  if (nv>0 && NvIManyNVMe) {
    "  (more than one NVMe disk: the installer can only use a computer's only NVMe disk)\n";
    nv=0;
  }
  if (nv>0)
    "  $$GREEN$$N$$FG$$  NVMe disk, %d GB: C 27 GB, D 1 GB (safe mode), EFI, and the rest as a "
	  "data drive. Starts from BIOS or UEFI.\n",nv>>21;
  if (sata>0)
    "  $$GREEN$$S$$FG$$  SATA disk, %d GB: one 20 GB partition (GPT). Starts from UEFI, "
	  "including Macs.\n",sata>>21;
  if (nsata>1)
    "  (%d SATA disks: the installer can only use a computer's only SATA disk)\n",nsata;
  if (nv<=0 && sata<=0) {
    "  none found that CalicOS can install to.\n";
    return;
  }
  "\nDisk to install to (Esc to cancel):";
  do {
    ch=ToUpper(GetChar(,FALSE));
    if (ch==CH_ESC || ch==CH_SHIFT_ESC) {
      "\nCancelled.\n";
      return;
    }
  } while (!(ch=='N' && nv>0) && !(ch=='S' && sata>0));
  "%c\n",ch;
  if (ch=='N')
    InsShow("NVMe",NvIFind(nvi_nvk),nv,NvISym("nvk_serial"));
  else
    InsShow("SATA",NvIFind(nvi_ahci0),sata);
  "\n$$RED$$Everything on that disk will be erased, Windows or Linux included.$$FG$$\n";
  if (!NvIYes("Type YES to install: ")) {
    "Cancelled. Nothing was changed.\n";
    return;
  }
  if (ch=='N')
    NvRelayout;
  else
    MacInstall;
  Sleep(500);
  while (nvi_busy) {
    "%s\n",nvi_msg;
    Sleep(3000);
  }
  "\n%s\n\n",nvi_msg;
  if (nvi_ok)
    "$$GREEN$$Installed.$$FG$$ Shut down, remove the stick and start the computer. On a Mac "
	  "that ran macOS, hold Cmd+Option+P+R at power-on once to reset its start-up disk.\n";
  else
  {
    "$$RED$$The install did not finish.$$FG$$ The stick still starts. ";
    if (nvi_erased)
      "The internal disk was already being erased: what was on it is lost, and it can't start "
	    "the computer until an install finishes.\n";
    else
      "Nothing was changed on the internal disk.\n";
  }
}

CalicInstall;
