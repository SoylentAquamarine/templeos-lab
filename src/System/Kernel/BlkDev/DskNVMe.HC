//In-kernel NVMe block device (BDT_NVME), mounted by BlkDevsInitAll.
//Experimental. Polled, no interrupts,
//one outstanding command, 16-entry admin and I/O queues, 4 KiB pages,
//512-byte logical blocks only. All DMA uses nvk_mem; caller buffers are
//copied through a 64 KiB bounce buffer. The first command error
//stops all further I/O on the device.

U8 *nvk_reg=NULL,*nvk_mem=NULL;

//nvk_mem: four pages of queues, the data buffer, a page with the addresses of the buffer's pages
#define NVK_BUF		16384
#define NVK_SECTS	128	//The data buffer
#define NVK_LIST	(NVK_BUF+NVK_SECTS*BLK_SIZE)
#define NVK_MEM		(NVK_LIST+4096)
I64 nvk_max=8;	//Most blocks in one command: what the drive allows, and fits

//Which disk loaded this kernel? The installer (tools/nvme-install) copies the stick to the NVMe
//and changes these 16 bytes in the NVMe's Kernel.BIN.C to "CALICOS-DEV-NVME". Then the NVMe is
//mounted first and becomes C, even with the stick still plugged in.
U8 boot_dev_tag[17]="CALICOS-DEV-USB!";

public Bool BootOnNVMe()
{//TRUE if this kernel was loaded from the NVMe (its tag was changed by the installer).
  return !MemCmp(boot_dev_tag+12,"NVME",4);
}

public Bool BootOnSata()
{//TRUE if this kernel was loaded from a SATA disk (tag "...SATA", same installer).
  return !MemCmp(boot_dev_tag+12,"SATA",4);
}

I64 nvk_pos[2],nvk_phase[2],nvk_id,nvk_blks,nvk_dstrd,nvk_to,
	nvk_bus=-1,nvk_dev,nvk_fun;
Bool nvk_failed=FALSE,
	nvk_open=FALSE;	//A command of queue 1 is on its way
I64 nvk_status=0;	//The drive's last answer, 0 is good

//A wait for a disk. It doesn't look at tS: one odd value of that clock closed a good disk. It counts its own
//steps and the timer's ticks, and takes what is more: the steps take longer than they should, and with interrupts
//off there are no ticks. In tenths of a microsecond.
class CDskWait
{
  I64 used,max,steps,began;
};

U0 DskWaitInit(CDskWait *w,I64 ms)
{
  w->used=w->steps=0;
  w->max=ms*10000;
  w->began=cnts.jiffies;
}

Bool DskWaitMore(CDskWait *w,I64 step)
{
  w->steps+=step;
  w->used=MaxI64(w->steps,(cnts.jiffies-w->began)*(10000000/JIFFY_FREQ));
  return w->used<w->max;
}

Bool DskRest(CDskWait *w,I64 us)
{//One step of waiting for a disk that is asked again and again. Most answers come at once. After 2 ms the other
//tasks on this processor get their turn, or a slow disk would stop the desktop and the keyboard.
//FALSE: the time is over. Look at the disk once more then, the others may have had the processor for long.
//The task counts as writing a file: it isn't ended in here, 5 s at most
//(Sched.HC). Ctrl-Alt-C waits too: half a file would be the price. See AhciIdle and NVKIdle.
  Bool brk;
  if (w->used<20000 || !(sys_run_level&RLF_WINMGR && GetRFlags&(1<<RFLAGf_INT))) {
    Busy(us);
    return DskWaitMore(w,us*10);
  }
  brk=BreakLock;
  if (!Fs->fs_wr) Fs->fs_wr_end=0;
  Fs->fs_wr++;
  lock fs_writes++;
  Yield;
  Fs->fs_wr--;
  lock fs_writes--;
  if (brk) {
    LBtr(&Fs->task_flags,TASKf_BREAK_LOCKED);
    if (LBtr(&Fs->task_flags,TASKf_PENDING_BREAK))
      LBts(sys_ctrl_alt_flags,CTRL_ALT_C);	//As if it was pressed now
  }
  return DskWaitMore(w,1);	//A step counts too, so it ends also if the ticks stop
}

U32 NVKRd(I64 off)
{
  return *(nvk_reg+off)(U32 *);
}

U0 NVKWr(I64 off,U32 val)
{
  *(nvk_reg+off)(U32 *)=val;
}

U0 NVKDoorbell(I64 q,Bool cq,U32 val)
{
  NVKWr(0x1000+(2*q+cq)<<(2+nvk_dstrd),val);
}

Bool NVKWaitRdy(I64 want)
{
  I64 st,n=nvk_to*10000;
  do {
    st=NVKRd(0x1C);
    if (st&2) break;
    if ((st&1)==want) return TRUE;
    Busy(100);
  } while (n-->0);
  "NVMe CSTS %X\n",st;
  return FALSE;
}

#define NVK_OK		0
#define NVK_ERR		1	//The drive says it can't, and that trying again may help
#define NVK_NEVER	2	//The same, but trying again won't help
#define NVK_LATE	3	//No answer, or one that makes no sense

I64 NVKCmdTry(I64 q,I64 op,I64 ns,U8 *buf,I64 a,I64 b=0,I64 c=0)
{
  I64 idx=nvk_pos[q],v;
  U32 *sq=nvk_mem+q*8192+idx*64,*cq=nvk_mem+q*8192+4096+idx*16;
  CDskWait w;
  Bool more=TRUE,last=FALSE;
  MemSet(sq,0,64);
  nvk_id=(nvk_id+1)&65535;
  sq[0]=nvk_id<<16|op;
  sq[1]=ns;
  sq[6]=buf(I64)&0xFFFFFFFF;
  sq[7]=buf(I64)>>32;
  if (q && buf && c>=8) {//More than one page: the address of the second, or of the list of all but the first
    v=buf(I64)+4096;
    if (c>=16) v=(nvk_mem+NVK_LIST)(I64);
    sq[8]=v&0xFFFFFFFF;
    sq[9]=v>>32;
  }
  sq[10]=a;
  sq[11]=b;
  sq[12]=c;
  idx=(idx+1)&15;
  if (q) nvk_open=TRUE;
  NVKDoorbell(q,FALSE,idx);
  if (q)
    DskWaitInit(&w,30000); //As Linux. A drive tidying itself up can be slow
  else
    DskWaitInit(&w,5000);
  do {
    v=cq[3];
    if (v>>16&1==nvk_phase[q]) {
      NVKDoorbell(q,TRUE,idx);
      nvk_pos[q]=idx;
      if (!idx) nvk_phase[q]^=1;
      if (q) nvk_open=FALSE;
      nvk_status=v>>17&0x7FF;
      if (v&65535!=nvk_id || v>>17 || cq[2]>>16!=q) {
	LogPut(LP_NVME,LL_ERROR,"Error q%d op%X status %X",q,op,v);
	if (v&65535!=nvk_id || cq[2]>>16!=q) return NVK_LATE;
	if (v>>31) return NVK_NEVER; //Its "do not retry" bit
	return NVK_ERR;
      }
      return NVK_OK;
    }
    last=!more;	//That was the look after the end
    if (more) more=DskRest(&w,10);
  } while (!last);
  LogPut(LP_NVME,LL_ERROR,"No answer q%d op%X in %d ms",q,op,w.used/10000);
  return NVK_LATE;
}

Bool NVKQueues()
{//(Re)start the controller with empty queues. Keeps the data buffer.
  if (NVKRd(0x14)&1) {
    NVKWr(0x14,0);
    if (!NVKWaitRdy(0)) return FALSE;
  }
  MemSet(nvk_mem,0,NVK_BUF);
  nvk_open=FALSE;
  nvk_pos[0]=nvk_pos[1]=0;
  nvk_phase[0]=nvk_phase[1]=1;
  nvk_id=0;
  NVKWr(0x0C,0xFFFFFFFF);
  NVKWr(0x24,0xF000F);
  NVKWr(0x28,nvk_mem(I64)&0xFFFFFFFF);
  NVKWr(0x2C,nvk_mem(I64)>>32);
  NVKWr(0x30,(nvk_mem+4096)(I64)&0xFFFFFFFF);
  NVKWr(0x34,(nvk_mem+4096)(I64)>>32);
  NVKWr(0x14,0x460001);
  return NVKWaitRdy(1);
}

Bool NVKQueue1()
{//One pair of queues for reading and writing.
  if (NVKCmdTry(0,9,0,NULL,7,0) || NVKCmdTry(0,5,0,nvk_mem+12288,0xF0001,1) ||
	NVKCmdTry(0,1,0,nvk_mem+8192,0xF0001,0x10001)) return FALSE;
  return TRUE;
}

Bool NVKCmd(I64 q,I64 op,I64 ns,U8 *buf,I64 a,I64 b=0,I64 c=0)
{//A command, tried again after an error. One bad block must not take the whole drive away, so
 //only a drive that no longer answers is given up (nvk_failed).
  I64 i,res,late=0;
  if (nvk_failed) return FALSE;
  for (i=0;i<3;i++) {
    res=NVKCmdTry(q,op,ns,buf,a,b,c);
    if (res==NVK_OK) return TRUE;
    if (res==NVK_NEVER) return FALSE;
    if (res==NVK_LATE && (!q || ++late==2 || !NVKQueues || !NVKQueue1)) {
      LogPut(LP_NVME,LL_ERROR,"The drive is given up");
      nvk_failed=TRUE;
      return FALSE;
    }
  }
  return FALSE;
}

U0 NVKIdle()
{//A task that was ended while it waited (DskRest) left a command behind. Its data would land in the buffer
//of the next one
  U32 *cq;
  I64 idx;
  Bool more=TRUE;
  CDskWait w;
  DskWaitInit(&w,30000);
  while (nvk_open && !nvk_failed) {
    cq=nvk_mem+8192+4096+nvk_pos[1]*16;
    if (cq[3]>>16&1==nvk_phase[1]) {
      idx=(nvk_pos[1]+1)&15;
      NVKDoorbell(1,TRUE,idx);
      nvk_pos[1]=idx;
      if (!idx) nvk_phase[1]^=1;
      nvk_open=FALSE;
    } else if (!more) {
      if (!NVKQueues || !NVKQueue1) nvk_failed=TRUE;
      return;
    } else
      more=DskRest(&w,10);
  }
}

Bool NVKFlush()
{//The drive puts down for good what it has in its own memory. An error, or no answer, can mean that it lost
//some of that, and a second flush that works would hide it. So it is asked again only when it says that it
//didn't carry out the command: aborted (7, 8), interrupted (21), not ready yet (82).
  I64 i,res;
  if (nvk_failed) return FALSE;
  NVKIdle;
  if (nvk_failed) return FALSE;
  for (i=0;i<3;i++) {
    res=NVKCmdTry(1,0,1,NULL,0);
    if (res==NVK_OK) return TRUE;
    if (res==NVK_LATE) {
      if (!NVKQueues || !NVKQueue1) {	//Else it can still be read
	LogPut(LP_NVME,LL_ERROR,"The drive is given up");
	nvk_failed=TRUE;
      }
      return FALSE;
    }
    if (nvk_status!=7 && nvk_status!=8 && nvk_status!=0x21 && nvk_status!=0x82) return FALSE;
  }
  return FALSE;
}

public Bool NVKXfer(U8 *buf,I64 blk,I64 cnt,Bool wr)
{//Block transport for BDT_NVME. Called under the BlkDev lock. wr: TRUE write and flush, 2 only
//write, see BlkWriteLater.
  U8 *b=nvk_mem+NVK_BUF;
  I64 n,op=2;
  if (wr) op=1;
  if (nvk_failed || !nvk_mem || blk<0 || cnt<0 || blk+cnt>nvk_blks)
    return FALSE;
  NVKIdle;
  while (cnt>0) {
    n=cnt;
    if (n>nvk_max) n=nvk_max;
    if (wr) MemCpy(b,buf,n<<BLK_SIZE_BITS);
    if (!NVKCmd(1,op,1,b,blk,blk>>32,n-1))
      return FALSE;
    if (!wr) MemCpy(buf,b,n<<BLK_SIZE_BITS);
    buf+=n<<BLK_SIZE_BITS;
    blk+=n;
    cnt-=n;
  }
  if (wr==TRUE && !NVKFlush)
    return FALSE;
  return TRUE;
}

Bool NVKFind()
{
  I64 b,d,f;
  for (b=0;b<256;b++)
    for (d=0;d<32;d++)
      for (f=0;f<8;f++)
	if (PCIReadU16(b,d,f,0)!=0xFFFF &&
	      PCIReadU32(b,d,f,8)>>8==0x010802) {
	  nvk_bus=b; nvk_dev=d; nvk_fun=f;
	  return TRUE;
	}
  return FALSE;
}

U8 nvk_model[41],nvk_serial[21];

Bool NVKStart()
{
  I64 bar,cap_lo,cap_hi,cmd,i,*list;
  U8 *p;
  if (!NVKFind()) return FALSE;
  bar=PCIReadU32(nvk_bus,nvk_dev,nvk_fun,0x10);
  if (bar&1) return FALSE;
  if (bar>>1&3==2)
    bar|=PCIReadU32(nvk_bus,nvk_dev,nvk_fun,0x14)<<32;
  bar&=~0xF;
  "NVMe %02X:%02X.%d BAR0 %X\n",nvk_bus,nvk_dev,nvk_fun,bar;
  if (!bar || !(nvk_reg=MmioMap(bar,0x2000))) {
    "NVMe BAR not mapped\n";
    return FALSE;
  }
  cmd=PCIReadU16(nvk_bus,nvk_dev,nvk_fun,4);
  PCIWriteU16(nvk_bus,nvk_dev,nvk_fun,4,cmd|6);
  cap_lo=NVKRd(0);
  cap_hi=NVKRd(4);
  nvk_dstrd=cap_hi&15;
  nvk_to=(cap_lo>>24&255)/2+1;
  if (nvk_to<2) nvk_to=2;
  if (cap_lo&0xFFFF<15 || cap_hi>>16&15 || !(cap_hi&0x20)) {
    "NVMe CAP %X %X unsupported\n",cap_hi,cap_lo;
    return FALSE;
  }
  if (!nvk_mem)
    nvk_mem=CAllocAligned(NVK_MEM,4096);
  MemSet(nvk_mem,0,NVK_MEM);
  list=nvk_mem+NVK_LIST;
  for (i=1;i<NVK_SECTS/8;i++)
    list[i-1]=nvk_mem+NVK_BUF+i*4096;
  nvk_max=8;
  nvk_failed=FALSE;
  if (!NVKQueues) return FALSE;
  p=nvk_mem+NVK_BUF;
  if (!NVKCmd(0,6,0,p,1)) return FALSE;
  MemCpy(nvk_model,p+24,40);
  nvk_model[40]=0;
  MemCpy(nvk_serial,p+4,20);	//To tell two disks of one model apart
  nvk_serial[20]=0;
  i=p[77];	//Largest transfer: 2 to the power of this, in pages. 0 is no limit
  if (!i || i>4)
    nvk_max=NVK_SECTS;
  else
    nvk_max=8<<i;
  "NVMe %.40s\n",p+24;
  MemSet(p,0,4096);
  if (!NVKCmd(0,6,1,p,0)) return FALSE;
  nvk_blks=*p(I64 *);
  cmd=128+4*(p[26]&15);
  if (!nvk_blks || p[cmd+2]!=BLK_SIZE_BITS || p[cmd] || p[cmd+1]) {
    "NVMe namespace 1 format unsupported\n";
    nvk_failed=TRUE;
    return FALSE;
  }
  if (!NVKQueue1) return FALSE;
  "NVMe namespace 1: %d blocks\n",nvk_blks;
  return TRUE;
}

Bool boot_lost=FALSE;	//We know the partition we were started from, and it can't be mounted: nothing else becomes C

U8 NVKNextLet(U8 l)
{
  if (boot_lost && l=='C') l='D';
  while (l<='S') {
    if (blkdev.drvs[l-'A'].dv_signature!=DRV_SIGNATURE_VAL)
      return l;
    l++;
  }
  return 0;
}

#include "DskExtMount"

CDrv *NVKDrvAdd(CBlkDev *bd,U8 l,I64 offset,I64 size,I64 num,I64 pt)
{//Drivers/Scsi.HC uses it too, so read through the disk's own function: bd isn't always the NVMe disk
  Bool (*cb)(U8 *buf,I64 blk,I64 cnt,Bool wr);
  CDrv *dv=DrvMakeFreeSlot(l);
  CRedSeaBoot br;
  cb=bd->RAM_dsk;
  dv->bd=bd;
  dv->drv_offset=offset;
  dv->size=size;
  dv->prt_num=num;
  dv->dv_signature=DRV_SIGNATURE_VAL;
  no_warn pt;
  if (!(*cb)(&br,offset,1,FALSE)) {
    dv->dv_signature=0;
    return NULL;
  }
//What is on it counts, not the type in the partition table: Fmt to FAT32 leaves that alone.
  if (br.signature==MBR_PT_REDSEA) {
    dv->fs_type=FSt_REDSEA;
    RedSeaInit(dv);
  } else {
    dv->fs_type=FSt_FAT32;
    FAT32Init(dv);
  }
  "NVMe %C: offset %d size %d\n",l,offset,size;
  return dv;
}

I64 NVKMount2()
{
  CMasterBoot mbr;
  CBlkDev *bd=NULL;
  I64 i,pt,res=0,first,size;
  U8 l,*m=&mbr;
  if (!NVKStart()) {
    nvk_failed=TRUE;
    return 0;
  }
  if (!NVKXfer(&mbr,0,1,FALSE))
    return 0;
  l='C';
  if (blkdev.drvs[l-'A'].dv_signature==DRV_SIGNATURE_VAL)
    l='L';
  l=NVKNextLet(l);
  for (i=0;i<BLKDEVS_NUM;i++)
    if (blkdev.blkdevs[i].bd_signature!=BD_SIGNATURE_VAL) {
      bd=&blkdev.blkdevs[i];
      break;
    }
  if (!bd)
    return 0;
  MemSet(bd,0,sizeof(CBlkDev));
  bd->first_drv_let=l;
  bd->type=BDT_NVME;
  bd->flags=BDF_READ_CACHE|BDF_LATER;
  bd->blk_size=BLK_SIZE;
  bd->max_blk=nvk_blks-1;
  bd->RAM_dsk=&NVKXfer;
  bd->bd_signature=BD_SIGNATURE_VAL;
  if (!l) return 0;
  if (FATBits(m,nvk_blks)) {
    NVKDrvAdd(bd,l,0,nvk_blks,0,0);
    return 1;
  }
  //Of a GPT only the partition we were started from, beside another system. It comes first: a hybrid disk
  //has some of its partitions in the old table too
  first=-1;
  i=BootPartFind(bd,&first,&size);
  if (i>=0 && BootKind==1) {//Its copy, and we were started from a SATA disk
    first=-1;
    bd->first_drv_let=l=NVKNextLet('L');
  } else if (i>=0 && l) {
    if (NVKDrvAdd(bd,l,first,size,i,0)) {
      res++;
      l=NVKNextLet(l+1);
    } else {
      BootLost;
      bd->first_drv_let=l=NVKNextLet('L');
    }
  }
  if (mbr.signature==0xAA55)
    for (i=0;i<4 && l;i++) {
      pt=mbr.p[i].type;
      if ((pt==MBR_PT_REDSEA || pt==MBR_PT_FAT12 || pt==MBR_PT_FAT16a ||
          pt==MBR_PT_FAT16b || pt==MBR_PT_FAT16c || pt==MBR_PT_FAT32a || pt==MBR_PT_FAT32b ||
	    pt==MBR_PT_FAT32c || pt==MBR_PT_FAT32d || pt==MBR_PT_FAT32e ||
	    pt==MBR_PT_FAT32f) && mbr.p[i].offset && mbr.p[i].offset!=first &&
	    mbr.p[i].offset+mbr.p[i].size<=nvk_blks) {
	if (NVKDrvAdd(bd,l,mbr.p[i].offset,mbr.p[i].size,i,pt)) {
	  res++;
	  l=NVKNextLet(l+1);
	}
      }
    }
  res+=ExtMountDisk(bd,&mbr,res);
  if (!res) {
    "NVMe: no supported volume\n";
  }
  return res;
}

public I64 NVKMountAll()
{//Mount native volumes first, then read-only ext on namespace 1.
  I64 res=0;
  try
    res=NVKMount2;
  catch {
    "NVMe mount failed\n";
    nvk_failed=TRUE;
    Fs->catch_except=TRUE;
  }
  return res;
}

public U0 NVKRep()
{//Report the in-kernel NVMe state.
  if (nvk_bus<0)
    "No NVMe controller\n";
  else
    "NVMe %02X:%02X.%d blocks %d failed %d\n",
	  nvk_bus,nvk_dev,nvk_fun,nvk_blks,nvk_failed;
}

public U0 NVKBeeps(I64 n,I64 ona=74)
{//Diagnostic boot stage code: n short beeps, then a pause.
  while (n-->0) {
    Snd(ona);
    Busy(150000);
    Snd;
    Busy(150000);
  }
  Busy(500000);
}

U0 DiagDelay(I64 ms)
{//Port 0x80 reads take about 1 us each. Needs no timer.
  I64 i;
  for (i=0;i<ms*1000;i++)
    InU8(0x80);
}

I64 diag_marks=0;

U0 DiagMark(I64 n,I64 hz)
{//The same stage code on a UEFI screen, for machines without a PC speaker
//(Macs): one square per call along the top, white for a normal tone, cyan
//for a high one, red for a low one, with n dots under it.
  U32 *f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+
	46*sizeof(CMemE820),*fb;
  I64 x,y,x0,c=0xFFFFFF,p,i;
  if (f[0]!='TEFI') return;
  p=f[6];
  if (raw_efi_state==1) fb=raw_efi_fb(U32 *);
  else if (f[3]) return;	//Above 4 GB, and not mapped
  else if (dev.uncached_alias) fb=(dev.uncached_alias+f[2])(U32 *);
  else fb=f[2](U32 *);
  x0=16+diag_marks*24;
  diag_marks++;
  if (x0+16>f[4]) return;
  if (hz>1000) c=0x00FFFF;
  if (hz<500) c=0xFF0000;
  for (y=0;y<16;y++)
    for (x=0;x<16;x++)
      fb[(16+y)*p+x0+x]=c;
  for (i=0;i<n && i<15;i++)
    for (y=0;y<2;y++)
      for (x=0;x<2;x++)
	fb[(36+(i/5)*4+y)*p+x0+(i%5)*3+x]=c;
}

public U0 DiagBeeps(I64 n,I64 hz=880,I64 ms=150)
{//Diagnostic boot stage code straight to the PC speaker: n beeps, then a pause.
  I64 d=1193180/hz;
  DiagMark(n,hz);
  while (n-->0) {
    OutU8(0x43,0xB6);
    OutU8(0x42,d);
    OutU8(0x42,d>>8);
    OutU8(0x61,InU8(0x61)|3);
    DiagDelay(ms);
    OutU8(0x61,InU8(0x61)&~3);
    DiagDelay(150);
  }
  DiagDelay(700);
}

public U8 kernel_rev[32]="KREV-dev";
//The version stands only here. calicos_build: ", build 6" between versions, "" for a version
public U8 calicos_ver[16]="0.1.4";
public U8 calicos_build[16]=", build 14";
