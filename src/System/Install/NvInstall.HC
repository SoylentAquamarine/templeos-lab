//NvInstall.HC - put CalicOS on the HP's NVMe: copy the USB stick we booted from to the
//NVMe, block for block, from block 0 to the end of the stick's last partition. On the way the
//CalicOS kernel's boot tag changes from USB! to NVME, so a kernel loaded from the
//NVMe mounts the NVMe first as C (see DskNVMe.HC, BootOnNVMe).
//
//ERASES the start of the NVMe. Run from the stick, over SSH:
//  ExeFile("C:/Home/NvInstall.HC");                (its own line: a line is compiled first)
//  NvInstall;                                      (starts a task, returns at once)
//  NvInstallRep;                                   (progress; "done" or "FAILED" at the end)
//Then reboot and pick the NVMe in the BIOS boot menu (F9).

#define NVI_CHUNK	128		//Blocks per step: 64 KB
#define NVI_TAG_LEN	16

I64 nvi_done=0,nvi_total=0,nvi_tags=0,nvi_bad=0,nvi_checked=0;
Bool nvi_busy=FALSE,nvi_ok=FALSE;
F64 nvi_t0=0;
U8 nvi_msg[256];
nvi_msg[0]=0;

I64 NvISym(U8 *name)
{//Address of a kernel function. The kernel's disk transports have no prototypes for us.
  CHashExport *e=HashFind(name,Fs->hash_table,HTT_EXPORT_SYS_SYM);
  if (e)
    return e->val;
  return 0;
}

Bool (*nvi_usb)(U8 *buf,I64 blk,I64 cnt,Bool wr)=NvISym("UsbXfer");
Bool (*nvi_nvk)(U8 *buf,I64 blk,I64 cnt,Bool wr)=NvISym("NVKXfer");
Bool (*nvi_onnvme)()=NvISym("BootOnNVMe");
I64 *nvi_nvk_blks=NvISym("nvk_blks");	//Size of the NVMe. Known even when it has no partitions
//Where NvRelayout puts CalicOS: the NVMe (NvRelayout) or the only SATA disk (SataRelayout).
Bool (*nvi_dst)(U8 *buf,I64 blk,I64 cnt,Bool wr)=nvi_nvk;
I64 nvi_dst_blks=0;
U8 nvi_dst_tag[5]="NVME";
Bool (*nvi_onsata)()=NvISym("BootOnSata");
Bool (*nvi_ahci0)(U8 *buf,I64 blk,I64 cnt,Bool wr)=NvISym("AhciXfer0");
I64 (*nvi_ahci_blks)(I64 k)=NvISym("AhciBlks");
I64 *nvi_ahci_cnt=NvISym("ahci_cnt");
Bool nvi_erased=FALSE;		//Has this install changed anything on the internal disk yet?

CBlkDev *NvIFind(Bool (*cb)(U8 *buf,I64 blk,I64 cnt,Bool wr))
{//The block device whose transport is cb.
  I64 i;
  for (i=0;i<BLKDEVS_NUM;i++)
    if (blkdev.blkdevs[i].bd_signature==BD_SIGNATURE_VAL && blkdev.blkdevs[i].RAM_dsk==cb)
      return &blkdev.blkdevs[i];
  return NULL;
}

U0 NvIForget(CBlkDev *bd)
{//Forget a disk's old drives and their cached blocks, before it gets new partitions.
//Two passes: DskCacheInvalidate re-initializes the disk, which looks up its first drive
//letter, so no drive may be gone yet while any is still being invalidated.
  I64 i;
  for (i=0;i<DRVS_NUM;i++)
    if (blkdev.drvs[i].dv_signature==DRV_SIGNATURE_VAL && blkdev.drvs[i].bd==bd)
      DskCacheInvalidate(&blkdev.drvs[i]);
  for (i=0;i<DRVS_NUM;i++)
    if (blkdev.drvs[i].dv_signature==DRV_SIGNATURE_VAL && blkdev.drvs[i].bd==bd)
      DrvDel(&blkdev.drvs[i]);
}

Bool NvIManyNVMe()
{//More than one NVMe disk? The kernel only knows the first one it finds, and nobody can tell
//which that is: so then none is erased.
  return PCIClassFind(0x010802,1)!=-1;
}

I64 NvITag(U8 *buf,I64 n)
{//Change every boot tag in n bytes. Returns how many.
  I64 i,res=0;
  for (i=0;i<=n-NVI_TAG_LEN;i++)
    //Written in two pieces, so this file itself is not a match when it is copied
    if (buf[i]=='C' && !MemCmp(buf+i,"CALICOS-DEV-",12) && !MemCmp(buf+i+12,"USB!",4)) {
      MemCpy(buf+i+12,nvi_dst_tag,4);
      res++;
    }
  return res;
}

Bool NvIStep(CBlkDev *src,CBlkDev *dst,U8 *buf,U8 *chk,I64 blk,I64 n,Bool verify)
{//Copy n blocks at blk. Each device is locked only for its own transfer.
  Bool ok;
  BlkDevLock(src);
  ok=(*nvi_usb)(buf,blk,n,FALSE);
  BlkDevUnlock(src);
  if (!ok) {
    StrPrint(nvi_msg,"reading the stick failed at block %d",blk);
    return FALSE;
  }
  nvi_tags+=NvITag(buf,n*BLK_SIZE);
  if (dst)				//A blank NVMe has no block device yet
    BlkDevLock(dst);
  ok=(*nvi_nvk)(buf,blk,n,TRUE);
  if (ok && verify) {
    ok=(*nvi_nvk)(chk,blk,n,FALSE);
    nvi_checked+=n;
    if (ok && MemCmp(buf,chk,n*BLK_SIZE))
      nvi_bad++;
  }
  if (dst)
    BlkDevUnlock(dst);
  if (!ok) {
    StrPrint(nvi_msg,"writing the NVMe failed at block %d",blk);
    return FALSE;
  }
  return TRUE;
}

U0 NvInstallTask(I64 dummy=0)
{
  CBlkDev *src=NvIFind(nvi_usb),*dst=NvIFind(nvi_nvk);
  CMasterBoot mbr;
  U8 *buf=MAlloc(NVI_CHUNK*BLK_SIZE),*chk=MAlloc(NVI_CHUNK*BLK_SIZE);
  I64 i,n,end=0,step=0;
  no_warn dummy;
  nvi_ok=FALSE;
  nvi_done=nvi_tags=nvi_bad=nvi_checked=0;
  nvi_t0=tS;
  if (!nvi_usb || !nvi_nvk || !nvi_onnvme || !nvi_nvk_blks) {
    StrPrint(nvi_msg,"this kernel has no NVMe install support");
    goto nvi_end;
  }
  if (!src || *nvi_nvk_blks<=0) {
    StrPrint(nvi_msg,"stick %X, NVMe blocks %d: both needed",src,*nvi_nvk_blks);
    goto nvi_end;
  }
  BlkDevLock(src);
  i=(*nvi_usb)(&mbr,0,1,FALSE);
  BlkDevUnlock(src);
  if (!i || mbr.signature!=0xAA55) {
    StrPrint(nvi_msg,"no partition table on the stick");
    goto nvi_end;
  }
  if ((*nvi_onnvme)() || Let2BlkDev('C',FALSE)!=src) {
    StrPrint(nvi_msg,"refused: CalicOS must be running from the stick (C)");
    goto nvi_end;
  }
  if (NvIManyNVMe) {
    StrPrint(nvi_msg,"refused: more than one NVMe disk, no telling which would be erased");
    goto nvi_end;
  }
  for (i=0;i<4;i++)
    if (mbr.p[i].type && mbr.p[i].offset+mbr.p[i].size>end)
      end=mbr.p[i].offset+mbr.p[i].size;
  if (end<1024 || end>*nvi_nvk_blks) {
    StrPrint(nvi_msg,"stick ends at block %d, NVMe has %d: refused",end,*nvi_nvk_blks);
    goto nvi_end;
  }
  if (dst)
    NvIForget(dst);
  nvi_erased=TRUE;
  nvi_total=end;
  StrPrint(nvi_msg,"copying %d blocks (%d MB)",end,end>>11);
  //The first chunk (block 0: the partition table) last, so an unfinished copy does not look
  //like a CalicOS disk.
  nvi_done=NVI_CHUNK;
  while (nvi_done<end) {
    n=end-nvi_done;
    if (n>NVI_CHUNK)
      n=NVI_CHUNK;
    if (!NvIStep(src,dst,buf,chk,nvi_done,n,!(step++&15)))
      goto nvi_end;
    nvi_done+=n;
    Yield;
  }
  n=NVI_CHUNK;
  if (n>end)
    n=end;
  if (!NvIStep(src,dst,buf,chk,0,n,TRUE))
    goto nvi_end;
  if (nvi_bad)
    StrPrint(nvi_msg,"FAILED: %d chunks read back different",nvi_bad);
  else if (nvi_tags<1)
    StrPrint(nvi_msg,"FAILED: no boot tag found (kernel without BootOnNVMe?)");
  else {
    nvi_ok=TRUE;
    StrPrint(nvi_msg,"done: %d blocks in %d s, %d tags changed, %d blocks verified",
	  end,ToI64(tS-nvi_t0),nvi_tags,nvi_checked);
  }
nvi_end:
  Free(buf);
  Free(chk);
  nvi_busy=FALSE;
}

Bool NvIYes(U8 *ask)
{//YES, then Enter. Esc or Shift-Esc cancels at once, whatever has been typed: GetStr would go on.
  U8 s[3];
  I64 ch,n=0;
  "%s",ask;
  while (TRUE) {
    ch=GetChar(,FALSE);
    if (ch==CH_ESC || ch==CH_SHIFT_ESC) {
      "\n";
      return FALSE;
    }
    if (ch=='\n')
      break;
    if (ch==CH_BACKSPACE) {
      if (n) {
	n--;
	"%c",CH_BACKSPACE;
      }
    } else if (ch>=CH_SPACE) {
      if (n<3)
	s[n]=ch;
      n++;
      if (ch=='$$')
	"$$$$";
      else
	"%c",ch;
    }
  }
  "\n";
  return n==3 && !MemCmp(s,"YES",3);
}

public U0 NvInstall(Bool sure=FALSE)
{//Start the copy in its own task. ERASES the start of the NVMe. sure: don't ask.
  if (nvi_busy) {
    "Already running\n";
    return;
  }
  if (!sure && !NvIYes("This ERASES the NVMe disk. Type YES to go on: ")) {
    "Cancelled. Nothing was changed.\n";
    return;
  }
  nvi_erased=FALSE;
  nvi_busy=TRUE;
  StrPrint(nvi_msg,"starting");
  Spawn(&NvInstallTask,NULL,"NvInstall");
  "Started. NvInstallRep; shows progress.\n";
}

public U0 NvInstallRep()
{//Progress of NvInstall.
  I64 s=ToI64(tS-nvi_t0);
  "%s\n",nvi_msg;
  if (!nvi_total)
    "busy %d, ok %d\n",nvi_busy,nvi_ok;
  else
    "%d of %d blocks (%d%%), %d s, tags %d, verified %d, bad %d, busy %d, ok %d\n",
	  nvi_done,nvi_total,nvi_done*100/nvi_total,s,nvi_tags,nvi_checked,nvi_bad,
	  nvi_busy,nvi_ok;
}

public U0 NvInstallWhere()
{//Which disk is C? After booting from the NVMe it should be the NVMe.
  CBlkDev *c=Let2BlkDev('C',FALSE);
  if (!nvi_onnvme) {
    "This kernel has no NVMe install support\n";
    return;
  }
  "Kernel loaded from the NVMe: %d\n",(*nvi_onnvme)();
  if (c)
    "C is the NVMe: %d\n",c->RAM_dsk==nvi_nvk;
}

//================================ New layout: C 27 GB, D 1 GB, EFI 32 MB, data (the rest)
//NvRelayout writes a new partition table on the NVMe, formats the partitions with CalicOS's
//own FAT32 formatter, copies the stick's C and D onto them file by file, marks their kernels,
//and copies the stick's EFI partition (block for block, kernel marked). ERASES the NVMe.
//Run from the stick, like NvInstall:  ExeFile(...);  then  NvRelayout;  then  NvInstallRep;
//After a reboot from the NVMe: C 27 GB, D 1 GB, E the data partition.
//
//Order, so a run that stops halfway never leaves a disk the firmware tries to boot:
// 1. block 0 of the NVMe is zeroed first: no partition table, so the firmware skips the NVMe
//    (legacy and UEFI) and boots the stick;
// 2. format, copy, mark the kernels;
// 3. the legacy boot chain is rebuilt for the new places. CalicOS's three boot stages find
//    each other by block number (MBR -> BootMHD2.BIN.C -> partition boot record ->
//    Kernel.BIN.C), and a file copy moves everything. BootHDIns and BootMHDIns can't be used:
//    they only talk to ATA disks. So their steps are done here through the NVMe transport;
// 4. the EFI partition, block for block;
// 5. the partition table last, read back and compared.

#define NVR_C_BLKS	52733952	//27 GB, a multiple of 2048 (1 MB)
#define NVR_D_BLKS	1951744		//1 GB
#define NVR_EFI_BLKS	65536		//32 MB
#define NVR_ALIGN	2048
#define NVR_BOOT_DIR	"0000Boot"	//Where BootMHDIns keeps stage 2 and the old MBR

U8 NvIFreeLet(U8 l)
{//First drive letter from l on that nobody uses. Nor may DrvMap have pointed it at another
//drive: we fill in the letter's own slot, but Fmt and the copy go by the letter.
  while (l<='Z' && (blkdev.drvs[l-'A'].dv_signature==DRV_SIGNATURE_VAL ||
	blkdev.let_to_drv[l-'A']!=&blkdev.drvs[l-'A']))
    l++;
  if (l>'Z')
    throw('Drv');
  return l;
}

U0 NvIPut(U8 *mbr,I64 i,I64 type,I64 start,I64 size,Bool active)
{//One partition table entry, LBA only.
  U8 *e=mbr+446+16*i;
  MemSet(e,0,16);
  e[0]=active*0x80;
  e[1]=0xFE; e[2]=0xFF; e[3]=0xFF;
  e[4]=type;
  e[5]=0xFE; e[6]=0xFF; e[7]=0xFF;
  *(e+8)(U32 *)=start;
  *(e+12)(U32 *)=size;
}

CDrv *NvIDrv(CBlkDev *bd,U8 l,I64 start,I64 size,I64 num)
{//Register a drive letter for a new, unformatted partition.
  CDrv *dv=DrvMakeFreeSlot(l);
  dv->bd=bd;
  dv->drv_offset=start;
  dv->size=size;
  dv->prt_num=num;
  dv->fs_type=FSt_FAT32;
  dv->dv_signature=DRV_SIGNATURE_VAL;
  return dv;
}

#include "::/System/Boot/BootPath"

I64 NvITagFile(U8 *name)
{//Mark one kernel file. Returns tags changed, 0 if the changed file isn't on the disk.
  I64 size,n,size2=0;
  U8 *b=BootRead(name,&size),*c;
  if (!b)
    return 0;
  if (n=NvITag(b,size)) {
    if (!FileWrite(name,b,size))
      n=0;
    else {
      c=BootRead(name,&size2);
      if (!c || size2!=size || MemCmp(b,c,size))
	n=0;
      Free(c);
    }
  }
  Free(b);
  return n;
}

Bool NvIHasTag(U8 *name)
{//Does this kernel file say it belongs to the new disk?
  I64 i,size=0;
  U8 *b=BootRead(name,&size);
  Bool res=FALSE;
  if (b)
    for (i=0;i<=size-NVI_TAG_LEN;i++)
      if (b[i]=='C' && !MemCmp(b+i,"CALICOS-DEV-",12) && !MemCmp(b+i+12,nvi_dst_tag,4))
	res=TRUE;
  Free(b);
  return res;
}

Bool NvIMarkKernels(U8 l)
{//The target volume chooses one directory for A and any B or test kernel.
  U8 path[32],*leaf;
  I64 i;
  BootFilePath(path,l,"Kernel.BIN.C");
  leaf=StrLastOcc(path,"/")+1;
  for (i=0;i<3;i++) {
    if (i==1) StrCpy(leaf,"KernelB.BIN.C");
    if (i==2) StrCpy(leaf,"KernelNew.BIN.C");
    if (!i || FileFind(path,,FUF_JUST_FILES)) {
      if (!NvIHasTag(path) && !NvITagFile(path)) return FALSE;
      nvi_tags++;
    }
  }
  return TRUE;
}

U0 NvICheckEfi(CBlkDev *bd,I64 start)
{//The copied EFI partition must hold what the firmware and the loader look for: identical
//blocks prove nothing if the stick's own were damaged. Throws if not.
  U0 (*init)(CDrv *dv);
  U8 name[64],l=NvIFreeLet('L'),*b;
  I64 size=0;
  Bool ok=FALSE;
  CDrv *dv;
  init=NvISym("FAT32Init");
  if (!init)
    throw('NoFAT');
  dv=NvIDrv(bd,l,start,NVR_EFI_BLKS,2);
  (*init)(dv);
  if (dv->fs_type==FSt_FAT32) {
    StrPrint(name,"%C:/EFI/BOOT/BOOTX64.EFI",l);
    if (b=FileRead(name,&size)) {
      if (size>4096 && b[0]=='M' && b[1]=='Z')
	ok=TRUE;
      Free(b);
    }
    if (ok) ok=NvIMarkKernels(l);
  }
  DskCacheInvalidate(dv);
  DrvDel(dv);
  if (!ok)
    throw('EfiFiles');
}

I64 NvIFileBlk(U8 *name,I64 *_size=NULL)
{//Disk block where a file starts, or 0. name begins with "X:/". Only for .C files: CalicOS
//keeps those in one piece (FileAttr: RS_ATTR_CONTIGUOUS), which the boot loaders rely on.
  CDirEntry de;
  I64 res;
  if (!FileFind(name,&de,FUF_JUST_FILES))
    return 0;
  res=Clus2Blk(Let2Drv(*name),de.clus);
  if (_size)
    *_size=de.size;
  Free(de.full_name);
  return res;
}

Bool NvIBootRec(U8 l)
{//BootHDIns's last step for drive l: its partition boot record loads its Kernel.BIN.C.
  CDrv *dv=Let2Drv(l,FALSE);
  CFAT32Boot br;
  U8 name[32];
  I64 i,size,blk;
  BootFilePath(name,l,"Kernel.BIN.C");
  if (!dv || !(blk=NvIFileBlk(name,&size)))
    return FALSE;
  if (!BlkRead(dv,&br,dv->drv_offset,1))
    return FALSE;
  br.jump_and_nop[0]=OC_JMP_REL8;
  br.jump_and_nop[1]=offset(CFAT32Boot.code)-2;
  br.jump_and_nop[2]=OC_NOP;
  *BHD_BLK_CNT(U16 *)=(size+BLK_SIZE-1)>>BLK_SIZE_BITS;
  *BHD_DAP_BLK(I64 *)=blk;
  for (i=0;i<BHD_END-BHD_CODE;i++)
    br.code[i]=BHD_CODE(U8 *)[i];
  for (;i<sizeof(CFAT32Boot.code);i++)
    br.code[i]=0;
  return BlkWrite(dv,&br,dv->drv_offset,1);
}

I64 NvIStage2(U8 lc,I64 sc,I64 sd,I64 c0,I64 d0)
{//The stick's boot menu (stage 2, copied to lc:) lists the stick's partitions by block.
//Write the running system's menu in its place, with the same text and numbering, each entry
//pointing at the same partition on the NVMe. The file on the stick may be of another size and
//version: an update doesn't renew it. Its text and entries are at the same place in every
//version, what comes behind the code is not, and NvIBootRec writes the running system's boot
//records, which the menu must fit.
//sc, sd: where the stick's C and D start. Returns where stage 2 now starts, 0 on failure.
  U8 name[64],old_name[64],new_name[64];
  I64 size,new_size,i,v,*a,old_mbr,new_mbr,head;
  U8 *b,*m;
  StrPrint(name,"%C:/" NVR_BOOT_DIR "/BootMHD2.BIN.C",lc);
  StrPrint(old_name,"C:/" NVR_BOOT_DIR "/OldMBR.BIN.C");
  StrPrint(new_name,"%C:/" NVR_BOOT_DIR "/OldMBR.BIN.C",lc);
  old_mbr=NvIFileBlk(old_name);
  new_mbr=NvIFileBlk(new_name);
  if (!(b=FileRead(name,&size)))
    return 0;
  head=BMHD2_BLK_ARRAY+8*sizeof(I64)-BMHD2_START;
  if (size<head || MemCmp(b,BMHD2_START,16)) {	//Not our menu
    Free(b);
    return 0;
  }
  new_size=BMHD2_END-BMHD2_START;
  m=MAlloc(new_size);
  MemCpy(m,BMHD2_START,new_size);
  i=BMHD2_BOOT_MSG-BMHD2_START;
  MemCpy(m+i,b+i,head-i);		//Its text and its entries
  Free(b);
  *(m+(BMHD2_VOLUME_SIZE-BMHD2_START))(U32 *)=Let2Drv(lc)->size;
  *(m+(BMHD2_COUNT_OFF-BMHD2_START))(U16 *)=offset(CFAT32Boot.code)+(BHD_BLK_CNT-BHD_CODE);
  *(m+(BMHD2_LBA_OFF-BMHD2_START))(U16 *)=offset(CFAT32Boot.code)+(BHD_DAP_BLK-BHD_CODE);
  a=m+(BMHD2_BLK_ARRAY-BMHD2_START);
  if (a[3] && !a[4]) {//A menu from before there were two safe modes. The text is BootMHDIns's
    a[4]=a[3];
    StrPrint(m+(BMHD2_BOOT_MSG-BMHD2_START),"\n\r\n\rCalicOS Boot Loader\n\r\n\r1. Start CalicOS\n\r"
	  "2. Command Prompt: no desktop\n\r3. Safe mode with Command Prompt\n\r"
	  "4. Safe mode with Calico C Shell\n\r\n\rSelection (1 in 5 s):");
  }
  for (i=0;i<8;i++) {
    v=a[i];
    if (v) {
      if (v==sc)
	a[i]=c0;
      else if (v==sd)
	a[i]=d0;
      else if (old_mbr && v==old_mbr && new_mbr)
	a[i]=new_mbr;
      else {
	Free(m);
	return 0;	//An entry we can't place: better no legacy boot than a wrong one
      }
    }
  }
  if (!FileWrite(name,m,new_size)) {
    Free(m);
    return 0;
  }
  Free(m);
  return NvIFileBlk(name);
}

U0 NvRelayoutRun()
{
  CBlkDev *src=NvIFind(nvi_usb),*bd=NvIFind(nvi_dst);
  CMasterBoot mbr,back;
  CDrv *sdc,*sdd;
  U8 *buf=MAlloc(NVI_CHUNK*BLK_SIZE),*chk=MAlloc(NVI_CHUNK*BLK_SIZE),lc,ld,lg,cs[32],ds[32],*mc;
  I64 i,n,c0,d0,e0,g0,gs,efi_src=0,blks,s2,s2_size;
  if (!nvi_usb || !nvi_dst || !nvi_onnvme || !nvi_dst_blks) {
    StrPrint(nvi_msg,"this kernel has no NVMe install support");
    goto nvr_end;
  }
  if ((*nvi_onnvme)() || (nvi_onsata && (*nvi_onsata)()) || !src || Let2BlkDev('C')!=src) {
    StrPrint(nvi_msg,"boot from the stick first (C must be the stick)");
    goto nvr_end;
  }
  sdc=Let2Drv('C',FALSE);
  sdd=Let2Drv('D',FALSE);
  if (!sdc || !sdd || sdd->bd!=src) {
    StrPrint(nvi_msg,"the stick needs drives C and D");
    goto nvr_end;
  }
  if (nvi_dst==nvi_nvk && NvIManyNVMe) {
    StrPrint(nvi_msg,"refused: more than one NVMe disk, no telling which would be erased");
    goto nvr_end;
  }
  blks=nvi_dst_blks;
  if (blks>0xFFFFFFFF) {		//MBR entries hold 32-bit block numbers
    StrPrint(nvi_msg,"NVMe over 2 TB: an MBR can't describe it");
    goto nvr_end;
  }
  c0=NVR_ALIGN;
  d0=c0+NVR_C_BLKS;
  e0=d0+NVR_D_BLKS;
  g0=e0+NVR_EFI_BLKS;
  gs=(blks-g0)&~(NVR_ALIGN-1);
  if (gs<NVR_ALIGN*1024) {
    StrPrint(nvi_msg,"NVMe too small: %d blocks",blks);
    goto nvr_end;
  }
  //The stick's partition table: boot code to keep, and where its EFI partition is.
  BlkDevLock(src);
  i=(*nvi_usb)(&mbr,0,1,FALSE);
  BlkDevUnlock(src);
  if (!i || mbr.signature!=0xAA55) {
    StrPrint(nvi_msg,"no partition table on the stick");
    goto nvr_end;
  }
  for (i=0;i<4;i++)
    if (mbr.p[i].type==0xEF && mbr.p[i].size==NVR_EFI_BLKS)
      efi_src=mbr.p[i].offset;
  if (!efi_src) {
    StrPrint(nvi_msg,"the stick has no 32 MB EFI partition");
    goto nvr_end;
  }
  if (bd) {
    NvIForget(bd);
  } else {//A blank NVMe: no block device yet. Make one, as the kernel would.
    for (i=0;i<BLKDEVS_NUM;i++)
      if (blkdev.blkdevs[i].bd_signature!=BD_SIGNATURE_VAL) {
	bd=&blkdev.blkdevs[i];
	break;
      }
    if (!bd) {
      StrPrint(nvi_msg,"no free block device slot");
      goto nvr_end;
    }
    MemSet(bd,0,sizeof(CBlkDev));
    bd->type=6;				//BDT_NVME
    bd->blk_size=BLK_SIZE;
    bd->max_blk=blks-1;
    bd->RAM_dsk=nvi_dst;
    bd->bd_signature=BD_SIGNATURE_VAL;
  }
  bd->flags&=~BDF_READ_CACHE;
  //1. No partition table: until step 5 the firmware won't try to boot the disk. The first and
  //the last megabyte: a disk from Windows has a GPT in blocks 1 to 33 and a copy of it in the
  //last 33. Left there, firmware and CalicOS would go on seeing the old partitions.
  StrPrint(nvi_msg,"wiping the old partition tables");
  nvi_erased=TRUE;
  MemSet(buf,0,NVI_CHUNK*BLK_SIZE);
  for (i=0;i<2*NVR_ALIGN;i+=NVI_CHUNK) {
    n=i;
    if (i>=NVR_ALIGN)
      n=blks-2*NVR_ALIGN+i;
    BlkDevLock(bd);
    s2=(*nvi_dst)(buf,n,NVI_CHUNK,TRUE);
    if (s2)
      s2=(*nvi_dst)(chk,n,NVI_CHUNK,FALSE);
    BlkDevUnlock(bd);
    if (!s2 || MemCmp(buf,chk,NVI_CHUNK*BLK_SIZE)) {
      StrPrint(nvi_msg,"FAILED: wiping the old partition tables, block %d",n);
      goto nvr_end;
    }
  }
  //2. Format, copy, mark.
  lc=NvIFreeLet('L');
  bd->first_drv_let=lc;
  ld=NvIFreeLet(lc+1);
  lg=NvIFreeLet(ld+1);
  StrPrint(nvi_msg,"formatting %C: %C: %C:",lc,ld,lg);
  NvIDrv(bd,lc,c0,NVR_C_BLKS,0);
  NvIDrv(bd,ld,d0,NVR_D_BLKS,1);
  NvIDrv(bd,lg,g0,gs,3);
  Fmt(lc,TRUE,FALSE,FSt_FAT32);
  Fmt(ld,TRUE,FALSE,FSt_FAT32);
  Fmt(lg,TRUE,FALSE,FSt_FAT32);
  StrPrint(cs,"%C:/",lc);
  StrPrint(ds,"%C:/",ld);
  StrPrint(nvi_msg,"copying C: to %s",cs);
  n=CopyTree("C:/",cs);
  i=copy_tree_errs;
  StrPrint(nvi_msg,"copying D: to %s",ds);
  n+=CopyTree("D:/",ds);
  i+=copy_tree_errs;
  if (i) {
    StrPrint(nvi_msg,"FAILED: %d files or folders could not be copied (%d were)",i,n);
    goto nvr_end;
  }
  nvi_tags=0;
  if (!NvIMarkKernels(lc) || !NvIMarkKernels(ld)) {
    StrPrint(nvi_msg,"FAILED: missing or unmarked kernel on %C: or %C:",lc,ld);
    goto nvr_end;
  }
  //3. Legacy boot chain. Boot records after the kernels are marked: marking rewrites them.
  StrPrint(nvi_msg,"boot records");
  if (!NvIBootRec(lc) || !NvIBootRec(ld)) {
    StrPrint(nvi_msg,"FAILED: writing the partition boot records");
    goto nvr_end;
  }
  if (!(s2=NvIStage2(lc,sdc->drv_offset,sdd->drv_offset,c0,d0))) {
    StrPrint(nvi_msg,"FAILED: boot menu (stage 2) on %C: missing or not understood",lc);
    goto nvr_end;
  }
  s2_size=BMHD2_END-BMHD2_START;
  mc=&mbr;
  mc+=offset(CMasterBoot.code);		//The stage 1 code, as BootMHDIns put it there
  *(mc+(BMHD_BLK_CNT-BMHD_CODE))(U16 *)=(s2_size+BLK_SIZE-1)>>BLK_SIZE_BITS;
  *(mc+(BMHD_DAP_BLK-BMHD_CODE))(I64 *)=s2;
  //4. EFI partition, block for block.
  StrPrint(nvi_msg,"copying the EFI partition");
  nvi_total=NVR_EFI_BLKS;
  for (nvi_done=0;nvi_done<NVR_EFI_BLKS;nvi_done+=NVI_CHUNK) {
    BlkDevLock(src);
    i=(*nvi_usb)(buf,efi_src+nvi_done,NVI_CHUNK,FALSE);
    BlkDevUnlock(src);
    BlkDevLock(bd);
    if (i)
      i=(*nvi_dst)(buf,e0+nvi_done,NVI_CHUNK,TRUE);
    if (i)
      i=(*nvi_dst)(chk,e0+nvi_done,NVI_CHUNK,FALSE);
    BlkDevUnlock(bd);
    if (!i || MemCmp(buf,chk,NVI_CHUNK*BLK_SIZE)) {
      StrPrint(nvi_msg,"FAILED: EFI partition copy at block %d",nvi_done);
      goto nvr_end;
    }
    nvi_checked+=NVI_CHUNK;
  }
  StrPrint(nvi_msg,"checking the EFI partition");
  NvICheckEfi(bd,e0);
  //5. The partition table, last: the stick's boot code (now pointing at the NVMe's stage 2)
  //and four entries.
  NvIPut(&mbr,0,0x0C,c0,NVR_C_BLKS,TRUE);
  NvIPut(&mbr,1,0x0C,d0,NVR_D_BLKS,FALSE);
  NvIPut(&mbr,2,0xEF,e0,NVR_EFI_BLKS,FALSE);
  NvIPut(&mbr,3,0x0C,g0,gs,FALSE);
  mbr.signature=0xAA55;
  mbr.media_id=RandU32;			//Its own number, not the stick's: firmware tells disks by it
  BlkDevLock(bd);
  i=(*nvi_dst)(&mbr,0,1,TRUE);
  if (i)
    i=(*nvi_dst)(&back,0,1,FALSE);
  BlkDevUnlock(bd);
  if (!i || MemCmp(&mbr,&back,BLK_SIZE)) {
    StrPrint(nvi_msg,"FAILED: writing the partition table");
    goto nvr_end;
  }
  nvi_ok=TRUE;
  StrPrint(nvi_msg,"done: %d files copied, %d kernels marked, %C: %d MB, %C: %d MB, "
	"%C: %d MB, legacy and UEFI boot, in %d s",n,nvi_tags,lc,NVR_C_BLKS>>11,ld,
	NVR_D_BLKS>>11,lg,gs>>11,ToI64(tS-nvi_t0));
nvr_end:
  //On failure block 0 stays zero (if step 1 ran): the NVMe doesn't boot, the stick does.
  Free(buf);
  Free(chk);
}

U0 NvRelayoutTask(I64 dummy=0)
{//An exception must not leave NvInstallRep saying "busy" for ever: catch it and say FAILED.
  U8 was[256];
  CBlkDev *bd;
  no_warn dummy;
  Silent;
  nvi_ok=nvi_erased=FALSE;
  nvi_done=nvi_tags=nvi_bad=nvi_checked=nvi_total=0;
  nvi_t0=tS;
  try
    NvRelayoutRun;
  catch {
    Fs->catch_except=TRUE;
    nvi_ok=FALSE;
    StrCpy(was,nvi_msg);
    StrPrint(nvi_msg,"FAILED: exception '%c' during \"%s\"",Fs->except_ch,was);
  }
  if (!nvi_ok && nvi_erased && (bd=NvIFind(nvi_dst)))
    try		//Its half-made drives must not stay around with letters
      NvIForget(bd);
    catch
      Fs->catch_except=TRUE;
  nvi_busy=FALSE;
}

public U0 NvRelayout()
{//New NVMe layout in its own task: C 27 GB, D 1 GB, EFI, data. ERASES the NVMe.
  if (nvi_busy) {
    "Already running\n";
    return;
  }
  nvi_dst=nvi_nvk;
  nvi_dst_blks=0;
  if (nvi_nvk_blks)
    nvi_dst_blks=*nvi_nvk_blks;
  StrCpy(nvi_dst_tag,"NVME");
  nvi_busy=TRUE;
  StrPrint(nvi_msg,"starting");
  Spawn(&NvRelayoutTask,NULL,"NvRelayout");
  "Started. NvInstallRep; shows progress.\n";
}

public U0 SataRelayout()
{//The same layout on the only SATA disk (a laptop's): C 27 GB, D 1 GB, EFI, data. ERASES it.
//Its kernels are marked ...SATA: loaded from that disk, the kernel mounts it first, as C.
  if (nvi_busy) {
    "Already running\n";
    return;
  }
  if (!nvi_ahci0 || !nvi_ahci_blks || !nvi_ahci_cnt || !nvi_onsata) {
    StrPrint(nvi_msg,"FAILED: this kernel has no SATA install support");
    "%s\n",nvi_msg;
    return;
  }
  if (*nvi_ahci_cnt!=1) {
    StrPrint(nvi_msg,"FAILED: %d SATA disks (this needs exactly one)",*nvi_ahci_cnt);
    "%s\n",nvi_msg;
    return;
  }
  nvi_dst=nvi_ahci0;
  nvi_dst_blks=(*nvi_ahci_blks)(0);
  StrCpy(nvi_dst_tag,"SATA");
  nvi_busy=TRUE;
  StrPrint(nvi_msg,"starting (SATA disk, %d MB)",nvi_dst_blks>>11);
  Spawn(&NvRelayoutTask,NULL,"SataRelayout");
  "Started. NvInstallRep; shows progress.\n";
}
