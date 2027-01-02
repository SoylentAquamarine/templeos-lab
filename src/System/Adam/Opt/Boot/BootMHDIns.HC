//See $LK,"Install Documentation",A="FI:::/System/Help/Install.DD"$.

#include "BootMHD"
#include "BootMHD2"

#help_index "Install"

#define BOOT_DIR	"/0000Boot"
//Stage 2 of master boot loader
#define BOOT_DIR_BOOTMHD2_BIN_C	BOOT_DIR "/BootMHD2.BIN.C"
//Old master boot record
#define BOOT_DIR_OLDMBR_BIN_C	BOOT_DIR "/OldMBR.BIN.C"

Bool BootMHDBlks(CBlkDev *bd,U8 *buf,I64 blk,I64 cnt,Bool wr)
{//Whole-disk blocks, past partition bounds. CalicOS's SATA, NVMe and USB disks (type 6,
//BDT_NVME, a kernel-only name) go through their own transport; IDE disks as before.
  Bool (*cb)(U8 *buf,I64 blk,I64 cnt,Bool wr);
  Bool (*put)(CBlkDev *bd,U8 *buf,I64 blk,I64 cnt);
  CHashExport *e;
  if (wr && (e=HashFind("BlkDevWrite",Fs->hash_table,HTT_EXPORT_SYS_SYM))) {//With the flushes. Not in kernels
    put=e->val;									//before January 2027
    return (*put)(bd,buf,blk,cnt);
  }
  if (bd->type==6) {
    cb=bd->RAM_dsk;
    if (!cb) return FALSE;
    return (*cb)(buf,blk,cnt,wr);
  }
  if (wr)
    ATAWriteBlks(bd,buf,blk,cnt);
  else
    ATAReadBlks(bd,buf,blk,cnt);
  return TRUE;
}

public U0 BootMHDOldRead(U8 src_drv,U8 dst_drv)
{//Reads MBR from disk drive containing src partition.
//Writes a single blk file to dst BOOT_DIR.
  CBlkDev *bd=Let2BlkDev(src_drv);
  CDrv *dv;
  CMasterBoot mbr;
  Bool ok;
  if (!Drv(dst_drv)) {
    PrintErr("Drive Not Available\n");
    return;
  }
  dv=Fs->cur_dv;
  if (dv->fs_type!=FSt_REDSEA && dv->fs_type!=FSt_FAT32)
    PrintErr("File System Not Supported\n");
  else {
//Bypass partition bounds-checking
    BlkDevLock(bd);
    ok=BootMHDBlks(bd,&mbr,0,1,FALSE);
    BlkDevUnlock(bd);
    if (!ok) {//Saving what we didn't read would make a backup that destroys the disk's table
      PrintErr("Can't Read the Master Boot Record\n");
      return;
    }

    Drv(dst_drv);
    DirMk(BOOT_DIR);
    FileWrite(BOOT_DIR_OLDMBR_BIN_C,&mbr,BLK_SIZE);
  }
}

public U0 BootMHDOldWrite(U8 src_drv,U8 dst_drv)
{//Reads OldMBR from src drive BOOT_DIR.
//writes it to the MBR of the drive with dst partition.
  CBlkDev *bd=Let2BlkDev(dst_drv);
  CMasterBoot *mbr;
  if (!Drv(src_drv)) {
    PrintErr("Drive Not Available\n");
    return;
  }
  if (mbr=FileRead(BOOT_DIR_OLDMBR_BIN_C)) {
//Bypass partition bounds-checking
    BlkDevLock(bd);
    if (!BootMHDBlks(bd,mbr,0,1,TRUE))
      PrintErr("Can't Write the Master Boot Record\n");
    BlkDevUnlock(bd);
  }
  Free(mbr);
}

public U0 BootMHDZero(U8 dst_drv)
{//Set MBR of disk with dst partition to zero.

  //This is dangerous!!
  //The CalicOS partitioner doesn't play well
  //with other operating systems at this time and you need
  //to do this on a drive partitioned by CalicOS
  //if you wish to partition with another operating system.
  CBlkDev *bd=Let2BlkDev(dst_drv);
  CMasterBoot mbr;
  MemSet(&mbr,0,BLK_SIZE);
//Bypass partition bounds-checking
  BlkDevLock(bd);
  if (!BootMHDBlks(bd,&mbr,0,1,TRUE))
    PrintErr("Can't Write the Master Boot Record\n");
  BlkDevUnlock(bd);
}

public Bool BootMHDIns(U8 drv_let,U8 *drv_lst=NULL)
{//Create new MBR on the disk that has drv_let as a partition.
//Puts stage 2 in BOOT_DIR of drv_let.
  CBlkDev *bd,*bd1;
  CDrv *dv,*p1;
  CMasterBoot mbr;
  CDirEntry de;
  I64 i,j,size,*_q;
  U8 *menu_ptr,*ptr,ch,buf[STR_LEN];
  Bool res=FALSE;

  try {
    if (drv_lst) {
      StrCpy(buf,drv_lst);
      StrUtil(buf,SUF_TO_UPPER);
    } else {
      j=0;
      for (i='A';i<='Z';i++)
	buf[j++]=i;
      buf[j++]=0;
    }
    if (!Drv(drv_let))	//Else we would go on with the drive we happen to be on
      throw('Drv');
    dv=Fs->cur_dv;
    if (dv->fs_type!=FSt_REDSEA && dv->fs_type!=FSt_FAT32)
      PrintErr("File System Not Supported\n");
    else {
      bd=dv->bd;
      if (!FileFind(BOOT_DIR_OLDMBR_BIN_C,,FUF_JUST_FILES))
	BootMHDOldRead(drv_let,drv_let);

      _q=BMHD2_BLK_ARRAY;
      MemSet(_q,0,sizeof(I64)*8);
      menu_ptr=BMHD2_BOOT_MSG;
      StrPrint(menu_ptr,"\n\r\n\rCalicOS Boot Loader\n\r\n\r");
      //BIOS reads every menu offset from the disk containing this MBR.
      _q[1]=_q[2]=dv->drv_offset;
      CatPrint(menu_ptr,"1. Start CalicOS\n\r2. Command Prompt: no desktop\n\r");
      for (i=0;buf[i];i++) {
        p1=Let2Drv(buf[i],FALSE);
        if (p1 && p1!=dv && p1->bd==bd && p1->drv_offset &&
              p1->prt_num==dv->prt_num+1 &&
              (p1->fs_type==FSt_REDSEA || p1->fs_type==FSt_FAT32)) {
          _q[3]=_q[4]=p1->drv_offset;	//4: the same, but BootMHD2 makes it 3 and leaves a mark
          CatPrint(menu_ptr,"3. Safe mode with Command Prompt\n\r4. Safe mode with Calico C Shell\n\r");
          break;
        }
      }
      CatPrint(menu_ptr,"\n\rSelection (1 in 5 s):");

      // Only RAM is patched at boot. The FAT32 sector keeps its original A.
      *BMHD2_VOLUME_SIZE(U32 *)=dv->size;
      *BMHD2_COUNT_OFF(U16 *)=offset(CFAT32Boot.code)+(BHD_BLK_CNT-BHD_CODE);
      *BMHD2_LBA_OFF(U16 *)=offset(CFAT32Boot.code)+(BHD_DAP_BLK-BHD_CODE);
      size=BMHD2_END-BMHD2_START;
      if (!FileWrite(BOOT_DIR_BOOTMHD2_BIN_C,BMHD2_START,size))
	throw('BootMenu');

      if (!FileFind(BOOT_DIR_BOOTMHD2_BIN_C,&de,FUF_JUST_FILES))
	"No Boot Loader Image\n";
      else {
	Free(de.full_name);
	*BMHD_BLK_CNT(U16 *)=(size+BLK_SIZE-1)>>BLK_SIZE_BITS;
	*BMHD_DAP_BLK(I64 *)=Clus2Blk(dv,de.clus);
//Bypass partition bounds-checking
	BlkDevLock(bd);
	if (!BootMHDBlks(bd,&mbr,0,1,FALSE)) {//No partition table in hand: don't write one
	  BlkDevUnlock(bd);
	  throw('MBRRead');
	}
	for (i=0;i<BMHD_END-BMHD_CODE;i++)
	  mbr.code[i]=BMHD_CODE(U8 *)[i];
#assert sizeof(CMasterBoot.code)>=BMHD_END-BMHD_CODE
	for (;i<sizeof(CMasterBoot.code);i++)
	  mbr.code[i]=0;
	if (!mbr.media_id)
	  mbr.media_id=RandU32;
	mbr.zero=0;
	mbr.signature=0xAA55;

	res=BootMHDBlks(bd,&mbr,0,1,TRUE);
	BlkDevUnlock(bd);
	if (!res)
	  PrintErr("Can't Write the Master Boot Record\n");
      }
    }
  } catch
    PutExcept;
  return res;
}
