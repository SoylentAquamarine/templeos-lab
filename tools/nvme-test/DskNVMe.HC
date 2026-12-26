//In-kernel NVMe block device (BDT_NVME), mounted by BlkDevsInitAll.
//Experimental, for the kernel_overlay.py kernel. Polled, no interrupts,
//one outstanding command, 16-entry admin and I/O queues, 4 KiB pages,
//512-byte logical blocks only. All DMA uses nvk_mem; caller buffers are
//copied through a one-page bounce buffer. The first command error
//stops all further I/O on the device.

U8 *nvk_reg=NULL,*nvk_mem=NULL;

public U8 *MmioMap(I64 phys,I64 size)
{//Uncached address for device registers anywhere in physical space.
//Below 4 GB: the uncached alias. Above (UEFI often puts 64-bit BARs there):
//map a 1 GB window of uncached 2 MB pages.
  I64 i=1,base,*pte;
  U8 *a,*v;
  if (phys+size<=1<<32) return dev.uncached_alias+phys;
  base=phys&~0x3FFFFFFF;
  if (phys+size-base>0x40000000 || mem_page_size!=0x200000) return NULL;
  if (!(v=Mem64DevAlloc(&i))) return NULL;
  for (a=v;a<v+0x40000000;a+=mem_page_size) {
    pte=MemPageTable(a);
    *pte=0x197+base+(a-v);
    InvlPg(a);
  }
  return v+(phys-base);
}

I64 nvk_pos[2],nvk_phase[2],nvk_id,nvk_blks,nvk_dstrd,nvk_to,
	nvk_bus=-1,nvk_dev,nvk_fun;
Bool nvk_failed=FALSE;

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
  F64 until_time=tS+nvk_to;
  I64 st;
  do {
    st=NVKRd(0x1C);
    if (st&2) break;
    if ((st&1)==want) return TRUE;
    Busy(100);
  } while (tS<until_time);
  "NVMe CSTS %X\n",st;
  return FALSE;
}

Bool NVKCmd(I64 q,I64 op,I64 ns,U8 *buf,I64 a,I64 b=0,I64 c=0)
{
  I64 idx=nvk_pos[q],v;
  U32 *sq=nvk_mem+q*8192+idx*64,*cq=nvk_mem+q*8192+4096+idx*16;
  F64 deadline;
  if (nvk_failed) return FALSE;
  MemSet(sq,0,64);
  nvk_id=(nvk_id+1)&65535;
  sq[0]=nvk_id<<16|op;
  sq[1]=ns;
  sq[6]=buf(I64)&0xFFFFFFFF;
  sq[7]=buf(I64)>>32;
  sq[10]=a;
  sq[11]=b;
  sq[12]=c;
  idx=(idx+1)&15;
  NVKDoorbell(q,FALSE,idx);
  deadline=tS+5;
  do {
    v=cq[3];
    if (v>>16&1==nvk_phase[q]) {
      NVKDoorbell(q,TRUE,idx);
      nvk_pos[q]=idx;
      if (!idx) nvk_phase[q]^=1;
      if (v&65535!=nvk_id || v>>17 || cq[2]>>16!=q) {
	"NVMe error q%d op%X status %X\n",q,op,v;
	nvk_failed=TRUE;
	return FALSE;
      }
      return TRUE;
    }
    Busy(10);
  } while (tS<deadline);
  "NVMe timeout q%d op%X\n",q,op;
  nvk_failed=TRUE;
  return FALSE;
}

public Bool NVKXfer(U8 *buf,I64 blk,I64 cnt,Bool wr)
{//Block transport for BDT_NVME. Called under the BlkDev lock.
  U8 *b=nvk_mem+16384;
  I64 n,op=2;
  if (wr) op=1;
  if (nvk_failed || !nvk_mem || blk<0 || cnt<0 || blk+cnt>nvk_blks)
    return FALSE;
  while (cnt>0) {
    n=cnt;
    if (n>8) n=8;
    if (wr) MemCpy(b,buf,n<<BLK_SIZE_BITS);
    if (!NVKCmd(1,op,1,b,blk,blk>>32,n-1))
      return FALSE;
    if (!wr) MemCpy(buf,b,n<<BLK_SIZE_BITS);
    buf+=n<<BLK_SIZE_BITS;
    blk+=n;
    cnt-=n;
  }
  if (wr && !NVKCmd(1,0,1,NULL,0))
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

Bool NVKStart()
{
  I64 bar,cap_lo,cap_hi,cmd;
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
  if (NVKRd(0x14)&1) {
    NVKWr(0x14,0);
    if (!NVKWaitRdy(0)) return FALSE;
  }
  if (!nvk_mem)
    nvk_mem=CAllocAligned(24576,4096);
  MemSet(nvk_mem,0,24576);
  nvk_pos[0]=nvk_pos[1]=0;
  nvk_phase[0]=nvk_phase[1]=1;
  nvk_id=0;
  nvk_failed=FALSE;
  NVKWr(0x0C,0xFFFFFFFF);
  NVKWr(0x24,0xF000F);
  NVKWr(0x28,nvk_mem(I64)&0xFFFFFFFF);
  NVKWr(0x2C,nvk_mem(I64)>>32);
  NVKWr(0x30,(nvk_mem+4096)(I64)&0xFFFFFFFF);
  NVKWr(0x34,(nvk_mem+4096)(I64)>>32);
  NVKWr(0x14,0x460001);
  if (!NVKWaitRdy(1)) return FALSE;
  p=nvk_mem+16384;
  if (!NVKCmd(0,6,0,p,1)) return FALSE;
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
  if (!NVKCmd(0,9,0,NULL,7,0)) return FALSE;
  if (!NVKCmd(0,5,0,nvk_mem+12288,0xF0001,1)) return FALSE;
  if (!NVKCmd(0,1,0,nvk_mem+8192,0xF0001,0x10001)) return FALSE;
  "NVMe namespace 1: %d blocks\n",nvk_blks;
  return TRUE;
}

U8 NVKNextLet(U8 l)
{
  while (l<='S') {
    if (blkdev.drvs[l-'A'].dv_signature!=DRV_SIGNATURE_VAL)
      return l;
    l++;
  }
  return 0;
}

CDrv *NVKDrvAdd(CBlkDev *bd,U8 l,I64 offset,I64 size,I64 num,I64 pt)
{
  CDrv *dv=DrvMakeFreeSlot(l);
  CRedSeaBoot br;
  dv->bd=bd;
  dv->drv_offset=offset;
  dv->size=size;
  dv->prt_num=num;
  dv->dv_signature=DRV_SIGNATURE_VAL;
  if (pt==MBR_PT_REDSEA) {
    dv->fs_type=FSt_REDSEA;
    RedSeaInit(dv);
  } else {
    NVKXfer(&br,offset,1,FALSE);
    if (br.signature==MBR_PT_REDSEA) {
      dv->fs_type=FSt_REDSEA;
      RedSeaInit(dv);
    } else {
      dv->fs_type=FSt_FAT32;
      FAT32Init(dv);
    }
  }
  "NVMe %C: offset %d size %d\n",l,offset,size;
  return dv;
}

I64 NVKMount2()
{
  CMasterBoot mbr;
  CBlkDev *bd=NULL;
  I64 i,pt,res=0;
  U8 l,*m=&mbr;
  if (!NVKStart()) {
    nvk_failed=TRUE;
    return 0;
  }
  if (!NVKXfer(&mbr,0,1,FALSE) || mbr.signature!=0xAA55)
    return 0;
  l='C';
  if (blkdev.drvs[l-'A'].dv_signature==DRV_SIGNATURE_VAL)
    l='L';
  if (!(l=NVKNextLet(l)))
    return 0;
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
  bd->flags=BDF_READ_CACHE;
  bd->blk_size=BLK_SIZE;
  bd->max_blk=nvk_blks-1;
  bd->RAM_dsk=&NVKXfer;
  bd->bd_signature=BD_SIGNATURE_VAL;
  if (!MemCmp(m+82,"FAT32",5)) {
    NVKDrvAdd(bd,l,0,nvk_blks,0,0);
    res++;
  } else
    for (i=0;i<4 && l;i++) {
      pt=mbr.p[i].type;
      if ((pt==MBR_PT_REDSEA || pt==MBR_PT_FAT32a || pt==MBR_PT_FAT32b ||
	    pt==MBR_PT_FAT32c || pt==MBR_PT_FAT32d || pt==MBR_PT_FAT32e ||
	    pt==MBR_PT_FAT32f) && mbr.p[i].offset &&
	    mbr.p[i].offset+mbr.p[i].size<=nvk_blks) {
	NVKDrvAdd(bd,l,mbr.p[i].offset,mbr.p[i].size,i,pt);
	res++;
	l=NVKNextLet(l+1);
      }
    }
  if (!res) {
    bd->bd_signature=0;
    "NVMe: no FAT32 or RedSea volume\n";
  }
  return res;
}

public I64 NVKMountAll()
{//Mount FAT32/RedSea partitions of NVMe namespace 1. C if free, else L.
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

public U0 DiagBeeps(I64 n,I64 hz=880,I64 ms=150)
{//Diagnostic boot stage code straight to the PC speaker: n beeps, then a pause.
  I64 d=1193180/hz;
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
