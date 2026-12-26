// TempleStorage only. Registers NVMe namespace 1 as drive L (block type 6).
// Requires the kernel_overlay.py kernel. Compile in Adam so the code and the
// DMA pages stay resident until reboot:  Adam("#include \"T:/NvBlk\";");
// Polled, one outstanding command, 16-entry queues, 4 KiB pages, DSTRD=0.
// All DMA goes through nb_mem (below 1 GiB); caller buffers are copied.
#define NB_BDT	6
#define NB_LET	'L'
#define NB_BLKS	262144

U32 *nb_reg=NULL;
U8 *nb_mem=NULL;
I64 nb_pos[2],nb_phase[2],nb_id,nb_blks,nb_bus,nb_dev,nb_fun,nb_cmd;
Bool nb_failed=FALSE;

Bool NbWait(I64 want)
{
  F64 until_time=tS+6;
  I64 st;
  do {
    st=nb_reg[7];
    if (st&2) break;
    if ((st&1)==want) return TRUE;
    Sleep(1);
  } while (tS<until_time);
  "NVMe CSTS %X\n",st;
  return FALSE;
}

Bool NbCmd(I64 q,I64 op,I64 ns,U8 *buf,I64 a,I64 b=0,I64 c=0)
{
  I64 idx=nb_pos[q],v;
  U32 *sq=nb_mem+q*8192+idx*64,*cq=nb_mem+q*8192+4096+idx*16;
  F64 deadline;
  if (nb_failed) return FALSE;
  MemSet(sq,0,64);
  nb_id=(nb_id+1)&65535;
  sq[0]=(nb_id<<16)|op;
  sq[1]=ns;
  sq[6]=buf;
  sq[10]=a;
  sq[11]=b;
  sq[12]=c;
  idx=(idx+1)&15;
  nb_reg[1024+2*q]=idx;
  deadline=tS+5;
  do {
    v=cq[3];
    if (((v>>16)&1)==nb_phase[q]) {
      nb_reg[1025+2*q]=idx;
      nb_pos[q]=idx;
      if (!idx) nb_phase[q]^=1;
      if ((v&65535)!=nb_id || v>>17 || (cq[2]>>16)!=q) {
        "NVMe CQ error q%d op%X %X\n",q,op,v;
        nb_failed=TRUE;
        return FALSE;
      }
      return TRUE;
    }
    Sleep(1);
  } while (tS<deadline);
  "NVMe timeout q%d op%X CSTS %X\n",q,op,nb_reg[7];
  nb_failed=TRUE;
  return FALSE;
}

Bool NbXfer(U8 *buf,I64 blk,I64 cnt,Bool wr)
{//Block transport called by the patched BlkRead/BlkWrite under the drive lock.
  U8 *b=nb_mem+16384;
  I64 n,op=2;
  if (wr) op=1;
  if (nb_failed || !nb_reg || blk<0 || cnt<0 || blk+cnt>nb_blks)
    return FALSE;
  while (cnt>0) {
    n=cnt;
    if (n>8) n=8;
    if (wr) MemCpy(b,buf,n<<9);
    if (!NbCmd(1,op,1,b,blk,blk>>32,n-1))
      return FALSE;
    if (!wr) MemCpy(buf,b,n<<9);
    buf+=n<<9;
    blk+=n;
    cnt-=n;
  }
  if (wr && !NbCmd(1,0,1,NULL,0))
    return FALSE;
  return TRUE;
}

Bool NbFind()
{
  I64 d,found=0;
  for (d=0;d<32;d++)
    if (PCIReadU32(0,d,0,0)!=0xFFFFFFFF &&
          PCIReadU32(0,d,0,8)>>8==0x010802) {
      nb_bus=0; nb_dev=d; nb_fun=0;
      found++;
    }
  if (found!=1) {
    "Expected one NVMe controller, found %d\n",found;
    return FALSE;
  }
  if (PCIReadU32(nb_bus,nb_dev,nb_fun,0)!=0x4E5680EE) {
    "Not the VirtualBox NVMe controller\n";
    return FALSE;
  }
  return TRUE;
}

U0 NbStop()
{
  nb_reg[5]=0;
  if (NbWait(0)) {
    PCIWriteU16(nb_bus,nb_dev,nb_fun,4,nb_cmd);
    Free(nb_mem);
    nb_mem=NULL;
  } else
    "STOP failed, DMA pages retained\n";
  nb_reg=NULL;
}

Bool NbIdentify()
{
  U8 *p=nb_mem+16384;
  I64 i;
  if (!NbCmd(0,6,0,p,1)) return FALSE;
  "Model %.40s\n",p+24;
  if (p(U32 *)[129]!=1) {
    "Expected one namespace\n";
    return FALSE;
  }
  MemSet(p,0,4096);
  if (!NbCmd(0,6,1,p,0)) return FALSE;
  nb_blks=*p(I64 *);
  i=128+4*(p[26]&15);
  "NS1 %d blocks shift %d\n",nb_blks,p[i+2];
  if (nb_blks!=NB_BLKS || p[i+2]!=9 || p[i] || p[i+1] || p[29]&7) {
    "Not the disposable 128 MiB scratch namespace\n";
    return FALSE;
  }
  if (!NbCmd(0,9,0,NULL,7,0)) return FALSE;
  if (!NbCmd(0,5,0,nb_mem+12288,0xF0001,1)) return FALSE;
  if (!NbCmd(0,1,0,nb_mem+8192,0xF0001,0x10001)) return FALSE;
  return TRUE;
}

Bool NbStart()
{
  I64 bar;
  if (!NbFind()) return FALSE;
  nb_cmd=PCIReadU16(nb_bus,nb_dev,nb_fun,4);
  bar=PCIReadU32(nb_bus,nb_dev,nb_fun,16);
  "NVMe %02X:%02X.%d BAR0 %08X command %04X\n",
        nb_bus,nb_dev,nb_fun,bar,nb_cmd;
  if (bar&7 || !(bar&~0xF) || !(nb_cmd&2)) {
    "BAR0 not 32-bit memory or decode off\n";
    return FALSE;
  }
  nb_reg=dev.uncached_alias+(bar&~0xF);
  if (nb_reg[1]&0xF000F || (nb_reg[0]&65535)<15 || nb_reg[7]&2) {
    "Unexpected CAP/CSTS %X %X %X\n",nb_reg[0],nb_reg[1],nb_reg[7];
    nb_reg=NULL;
    return FALSE;
  }
  if (nb_reg[5]&1) {
    nb_reg[5]=0;
    if (!NbWait(0)) {
      nb_reg=NULL;
      return FALSE;
    }
  }
  nb_mem=CAllocAligned(24576,4096,adam_task);
  if (!nb_mem || nb_mem(I64)>0x3FFF0000 || nb_mem(I64)&4095) {
    "DMA allocation rejected\n";
    Free(nb_mem);
    nb_mem=NULL;
    nb_reg=NULL;
    return FALSE;
  }
  nb_pos[0]=nb_pos[1]=0;
  nb_phase[0]=nb_phase[1]=1;
  nb_id=0;
  nb_failed=FALSE;
  PCIWriteU16(nb_bus,nb_dev,nb_fun,4,nb_cmd|4);
  nb_reg[3]=0xFFFFFFFF;
  nb_reg[9]=0xF000F;
  nb_reg[10]=nb_mem;
  nb_reg[11]=0;
  nb_reg[12]=nb_mem+4096;
  nb_reg[13]=0;
  nb_reg[5]=0x460001;
  if (NbWait(1) && NbIdentify())
    return TRUE;
  nb_failed=FALSE;
  NbStop;
  return FALSE;
}

Bool NbMount()
{
  CBlkDev *bd;
  CDrv *dv;
  U8 sec[512];
  U0 (*fat_init)(CDrv *d);
  if (blkdev.drvs[NB_LET-'A'].dv_signature==DRV_SIGNATURE_VAL) {
    "Drive L already in use\n";
    return FALSE;
  }
  if (!NbStart()) return FALSE;
  if (!NbXfer(sec,0,1,FALSE)) {
    NbStop;
    return FALSE;
  }
  bd=BlkDevNextFreeSlot(NB_LET,NB_BDT);
  bd->RAM_dsk=&NbXfer;
  bd->max_blk=nb_blks-1;
  bd->drv_offset=0;
  bd->bd_signature=BD_SIGNATURE_VAL;
  dv=DrvMakeFreeSlot(NB_LET);
  dv->bd=bd;
  dv->drv_offset=0;
  dv->size=nb_blks;
  dv->prt_num=0;
  dv->fs_type=FSt_NULL;
  dv->dv_signature=DRV_SIGNATURE_VAL;
  if (sec[510]==0x55 && sec[511]==0xAA && !MemCmp(sec+82,"FAT32",5)) {
    dv->fs_type=FSt_FAT32;
    fat_init=&FAT32Init; //Not public: a direct call does not parse in Adam.
    (*fat_init)(dv);
    "L: FAT32 mounted, %d blocks\n",dv->size;
  } else
    "L: registered, not formatted. LBA0 first bytes %X\n",sec(I64 *)[0];
  return TRUE;
}

NbMount;
