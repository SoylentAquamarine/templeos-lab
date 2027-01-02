//DskAhci.HC: SATA disks on AHCI controllers.
//TempleOS itself drives only IDE (legacy ATA ports); nearly every PC since
//about 2008 runs its SATA ports in AHCI mode, and Macs always do.
//Each disk is a BDT_NVME-style callback block device (the transport sits in
//the RAM_dsk field). Polled, no interrupts, one command at a time in slot 0,
//LBA48 DMA, 512-byte logical sectors only. Caller buffers go through a
//64 KiB bounce buffer. Up to AHCI_MAX disks, mounted after NVMe and USB,
//with letters from L up, so the drives the system booted from keep theirs.

#define AHCI_MAX	4
#define AHCI_SECTS	128	//per command: the bounce buffer

class CAhciDisk
{
  U8 *port,*mem,*buf;
  I64 blks,bus,pdev,fun,num;
  U8 model[41];
  Bool failed,optical;
};

CAhciDisk ahci_disk[AHCI_MAX];
I64 ahci_cnt=0;
U8 ahci_let0='L';	//First letter for SATA drives: C when we were loaded from one
Bool ahci_started=FALSE;

Bool AhciWait(U8 *p,I64 off,I64 mask,I64 want,F64 secs)
{//Counted, not timed, like XWait: works before the timers do.
  I64 n=secs*10000;
  while (n-->0) {
    if ((*(p+off)(U32 *)&mask)==want)
      return TRUE;
    Busy(100);
  }
  return FALSE;
}

#define AHCI_IS_ERR	0x78000000	//PxIS: the disk reported an error, or the transfer failed

Bool AhciPortReset(CAhciDisk *a,Bool link=FALSE)
{//After an error or a command that never ended: stop the port, reset the link if the disk may still work
 //on a command, start again. link: always reset the link. FALSE if the disk doesn't come back.
 //Stopping the port makes the controller forget the command, not the disk. VirtualBox never shows a disk as
 //busy, and a new command while it works on the old one is an error there.
  U8 *p=a->port;
  U32 *r=p;
  I64 n;
  if (r[14]&1 && !(r[4]&AHCI_IS_ERR)) link=TRUE;
  r[6]=r[6]&~1;
  if (!AhciWait(p,0x18,1<<15,0,0.5) || r[8]&0x88 || link) {
    r[11]=r[11]&~0xF|1; //SCTL: COMRESET, for 1 ms at least
    Busy(2000);
    r[11]=r[11]&~0xF;
    if (!AhciWait(p,0x28,0xF,3,10.0) || !AhciWait(p,0x18,1<<15,0,0.5)) return FALSE;
  }
  r[12]=0xFFFFFFFF; //Clear SERR
  r[4]=0xFFFFFFFF;
  //Without FIS receive running (it is, since AhciPortStart) this would stay busy.
  n=AhciWait(p,0x20,0x88,0,10.0);
  if (n) r[6]=r[6]|1;
  return n;
}

#define AHCI_OK		0
#define AHCI_ERR	1	//The disk says it can't
#define AHCI_LATE	2	//No answer
#define AHCI_BUSY	3	//It never got the command

I64 AhciCmdTry(CAhciDisk *a,I64 cmd,I64 lba,I64 cnt,Bool wr,I64 bytes)
{//One ATA command in slot 0, data in a->buf.
  U8 *p=a->port,*t=a->mem+0x800,*f=t;
  U32 *h=a->mem,*prd=t+0x80;
  I64 is,key;
  Bool old,more=TRUE,last=FALSE;
  CDskWait w;
  if (!AhciWait(p,0x20,0x88,0,1.0)) {//BSY, DRQ
    LogPut(LP_SATA,LL_ERROR,"Disk %d is busy",a->num);
    return AHCI_BUSY;
  }
  MemSet(t,0,0x90);
  f[0]=0x27; //Register FIS, host to device
  f[1]=0x80;
  f[2]=cmd;
  f[4]=lba; f[5]=lba>>8; f[6]=lba>>16;
  f[7]=0x40; //LBA mode
  f[8]=lba>>24; f[9]=lba>>32; f[10]=lba>>40;
  f[12]=cnt; f[13]=cnt>>8;
  h[0]=5;
  if (cmd==ATA_PACKET) {
    h[0]|=1<<5; //ATAPI command table
    f[3]=1; //DMA
    MemSet(f+4,0,10);
    f[5]=bytes;
    f[6]=bytes>>8;
    if (!cnt)
      t[0x40]=0x25; //READ CAPACITY(10)
    else {
      t[0x40]=0x28; //READ(10)
      t[0x42](U32)=EndianU32(lba);
      t[0x47]=cnt>>8;
      t[0x48]=cnt;
    }
  }
  if (wr) h[0]|=1<<6;
  h[1]=0;
  if (bytes) {
    h[0]|=1<<16;
    prd[0]=a->buf(I64)&0xFFFFFFFF;
    prd[1]=a->buf(I64)>>32;
    prd[2]=0;
    prd[3]=bytes-1;
  }
  h[2]=t(I64)&0xFFFFFFFF;
  h[3]=t(I64)>>32;
  *(p+0x10)(U32 *)=0xFFFFFFFF; //Clear the interrupt status
  //The error of the command before can stay in PxTFD until this one is done (VirtualBox). Don't take it for a new one
  old=*(p+0x20)(U32 *)&1;
  *(p+0x38)(U32 *)=1; //Issue slot 0
  //A disk that was asleep takes 10 s or more. While looking for disks don't wait so long.
  if (cmd==0xEC || (cmd==ATA_PACKET && !cnt))
    DskWaitInit(&w,5000);
  else
    DskWaitInit(&w,30000);
  while (!last) {
    is=*(p+0x10)(U32 *);
    if (is&AHCI_IS_ERR || ((!a->optical && !old || !(*(p+0x38)(U32 *)&1)) && *(p+0x20)(U32 *)&1)) {
      key=*(p+0x20)(U32 *)>>12&15;	//What a CD drive says. 2, not ready, and 6, something changed, are no errors:
      if (!a->optical || key!=2 && key!=6)	//an empty drive answers so at every start
	LogPut(LP_SATA,LL_ERROR,"Disk %d error, TFD %X, IS %X, command %X at %X",a->num,*(p+0x20)(U32 *),is,cmd,lba);
      return AHCI_ERR;
    }
    if (!(*(p+0x38)(U32 *)&1)) {
      if (!a->optical || h[1]==bytes) return AHCI_OK;
      return AHCI_ERR;
    }
    last=!more;	//That was the look after the end
    if (more) more=DskRest(&w,100);
  }
  LogPut(LP_SATA,LL_ERROR,"Disk %d doesn't answer in %d ms, TFD %X, IS %X, command %X at %X",a->num,w.used/10000,
	*(p+0x20)(U32 *),*(p+0x10)(U32 *),cmd,lba);
  return AHCI_LATE;
}

Bool AhciCmd(CAhciDisk *a,I64 cmd,I64 lba,I64 cnt,Bool wr,I64 bytes)
{//A command, tried again after an error. One bad sector must not take the whole disk away, so
 //only a disk that no longer answers is given up (failed).
  I64 i,res,late=0;
  if (a->failed) return FALSE;
  for (i=0;i<3;i++) {
    res=AhciCmdTry(a,cmd,lba,cnt,wr,bytes);
    if (res==AHCI_OK) return TRUE;
    if (res>=AHCI_LATE) late++;
    if (!AhciPortReset(a,i>0) || late==2) {	//The second time the link too
      LogPut(LP_SATA,LL_ERROR,"Disk %d is given up",a->num);
      a->failed=TRUE;
      return FALSE;
    }
  }
  return FALSE;
}

U0 AhciIdle(CAhciDisk *a)
{//A task that was ended while it waited (DskRest) left a command behind. Its data would land in the buffer
//of the next one
  U8 *p=a->port;
  CDskWait w;
  if (!(*(p+0x38)(U32 *)&1)) return;
  DskWaitInit(&w,30000);
  while (*(p+0x38)(U32 *)&1 && !(*(p+0x10)(U32 *)&(1<<30)) && DskRest(&w,100));
  if (*(p+0x38)(U32 *)&1 && !AhciPortReset(a)) a->failed=TRUE;
}

Bool AhciFlush(CAhciDisk *a)
{//The disk puts down for good what it has in its own memory. Once: an error, or no answer, can mean that it
//lost some of that, and a second flush that works would hide it. Only a command that the disk never got is
//sent again.
  I64 i,res;
  if (a->failed) return FALSE;
  AhciIdle(a);
  for (i=0;i<2 && !a->failed;i++) {
    res=AhciCmdTry(a,0xEA,0,0,FALSE,0); //FLUSH CACHE EXT
    if (res==AHCI_OK) return TRUE;
    if (!AhciPortReset(a)) {	//Else it can still be read
      LogPut(LP_SATA,LL_ERROR,"Disk %d is given up",a->num);
      a->failed=TRUE;
    }
    if (res!=AHCI_BUSY) return FALSE;
  }
  return FALSE;
}

Bool AhciXfer(CAhciDisk *a,U8 *buf,I64 blk,I64 cnt,Bool wr)
{//Block transport. Called under the BlkDev lock. wr: TRUE write and flush, 2 only write, see BlkWriteLater.
  I64 n,cmd=0x25; //READ DMA EXT
  if (wr) cmd=0x35; //WRITE DMA EXT
  if (a->failed || blk<0 || cnt<0 || blk+cnt>a->blks)
    return FALSE;
  AhciIdle(a);
  if (a->optical) {
    if (wr) return FALSE;
    while (cnt>0) {
      //Leave room for a partial first sector and keep byte count below 64 KiB.
      n=MinI64(cnt,31*4-blk%4);
      if (!AhciCmd(a,ATA_PACKET,blk/4,(blk%4+n+3)/4,FALSE,
            ((blk%4+n+3)/4)*DVD_BLK_SIZE))
        return FALSE;
      MemCpy(buf,a->buf+(blk%4)*BLK_SIZE,n*BLK_SIZE);
      buf+=n*BLK_SIZE;
      blk+=n;
      cnt-=n;
    }
    return TRUE;
  }
  while (cnt>0) {
    n=cnt;
    if (n>AHCI_SECTS) n=AHCI_SECTS;
    if (wr) MemCpy(a->buf,buf,n<<BLK_SIZE_BITS);
    if (!AhciCmd(a,cmd,blk,n,wr,n<<BLK_SIZE_BITS))
      return FALSE;
    if (!wr) MemCpy(buf,a->buf,n<<BLK_SIZE_BITS);
    buf+=n<<BLK_SIZE_BITS;
    blk+=n;
    cnt-=n;
  }
  if (wr==TRUE) return AhciFlush(a);
  return TRUE;
}

//The block layer's callback has no device argument: one per disk.
Bool AhciXfer0(U8 *buf,I64 blk,I64 cnt,Bool wr)
{
  return AhciXfer(&ahci_disk[0],buf,blk,cnt,wr);
}
Bool AhciXfer1(U8 *buf,I64 blk,I64 cnt,Bool wr)
{
  return AhciXfer(&ahci_disk[1],buf,blk,cnt,wr);
}
Bool AhciXfer2(U8 *buf,I64 blk,I64 cnt,Bool wr)
{
  return AhciXfer(&ahci_disk[2],buf,blk,cnt,wr);
}
Bool AhciXfer3(U8 *buf,I64 blk,I64 cnt,Bool wr)
{
  return AhciXfer(&ahci_disk[3],buf,blk,cnt,wr);
}

Bool AhciPortStart(CAhciDisk *a,Bool woken)
{//woken: its link was reset just now. A disk that must first spin up takes its time
  U8 *p=a->port;
  U16 *id;
  U32 *r=p;
  I64 c=r[6];
  if (c&0xC011) {//Running (ST, FRE, CR, FR): stop it first
    r[6]=c&~1;
    if (!AhciWait(p,0x18,1<<15,0,0.5)) return FALSE;
    r[6]=r[6]&~0x10;
    if (!AhciWait(p,0x18,1<<14,0,0.5)) return FALSE;
  }
  a->mem=CAllocAligned(0x1000,0x1000);
  a->buf=CAllocAligned(AHCI_SECTS*BLK_SIZE,0x1000);
  r[0]=a->mem(I64)&0xFFFFFFFF;
  r[1]=a->mem(I64)>>32;
  r[2]=(a->mem+0x400)(I64)&0xFFFFFFFF;
  r[3]=(a->mem+0x400)(I64)>>32;
  r[12]=0xFFFFFFFF; //Clear SERR
  r[4]=0xFFFFFFFF;
  r[5]=0; //No interrupts
  r[6]=r[6]|0x10; //FIS receive on
  if (!AhciWait(p,0x20,0x88,0,1.0) && (!woken || !AhciWait(p,0x20,0x88,0,15.0))) return FALSE;
  r[6]=r[6]|1; //Start
  MemSet(a->buf,0,512);
  if (r[9]==0xEB140101) {
    a->optical=TRUE;
    r[6]=r[6]|(1<<24); //PxCMD.ATAPI
    if (!AhciCmd(a,ATA_PACKET,0,0,FALSE,8)) {
      //A media change can report unit attention on the first packet.
      r[6]=r[6]&~1;
      if (!AhciWait(p,0x18,1<<15,0,0.5)) return FALSE;
      r[12]=0xFFFFFFFF;
      r[4]=0xFFFFFFFF;
      r[6]=r[6]|1;
      a->failed=FALSE;
      if (!AhciCmd(a,ATA_PACKET,0,0,FALSE,8)) return FALSE;
    }
    if (EndianU32(a->buf[4](U32))!=DVD_BLK_SIZE) return FALSE;
    a->blks=(EndianU32(a->buf[0](U32))+1)*4;
    return a->blks>=68;
  }
  if (!AhciCmd(a,0xEC,0,0,FALSE,512)) //IDENTIFY DEVICE
    return FALSE;
  id=a->buf;
  for (c=0;c<40;c++)
    a->model[c]=a->buf[54+(c^1)];
  a->model[40]=0;
  if (id[83]&(1<<10))
    a->blks=id[100]|id[101]<<16|id[102]<<32|id[103]<<48;
  else
    a->blks=id[60]|id[61]<<16;
  if ((id[106]&0xC000)==0x4000 && id[106]&(1<<12)) {
    "AHCI disk %d: sectors larger than 512 bytes, unsupported\n",a->num;
    return FALSE;
  }
  return a->blks>0;
}

Bool AhciIs(I64 b,I64 dv,I64 f)
{//Is it an AHCI controller? Many Intel computers run theirs in "RAID mode": class 0104, the registers are the same.
  I64 cls=PCIReadU32(b,dv,f,8)>>8;
  if (cls==0x010601) return TRUE;
  if (cls>>8!=0x0104 || PCIReadU16(b,dv,f,0)!=0x8086) return FALSE;
  if ((PCIReadU32(b,dv,f,0x20)&7)==4) return FALSE;	//A 64-bit BAR 4: another kind (VMD), BAR 5 is its upper half
  return !(PCIReadU32(b,dv,f,0x24)&1);
}

Bool AhciMember(CAhciDisk *a)
{//Does the disk belong to an Intel RAID array? Writing to one disk of an array would damage it.
  U8 *buf;
  Bool res=TRUE;	//Not readable: better not used
  if (a->optical || a->blks<4) return FALSE;
  buf=CAlloc(BLK_SIZE+1);
  if (AhciXfer(a,buf,a->blks-2,1,FALSE))
    res=!StrNCmp(buf,"Intel Raid ISM Cfg Sig",22);
  Free(buf);
  return res;
}

U32 AhciLink(U32 *r)
{//3: there is a disk, and the link works
  return r[10]&0xF;
}

I64 AhciLinks(U8 *abar,I64 ports)
{//Wake up the ports without a link. Firmware may leave the disks alone that it didn't need for this start. Linux
//resets every link, so it finds them. Returns those that have one now. An empty port takes 0.1 s, all of them together.
  I64 i,n,off=0,wait,res=0;
  U32 *r;
  for (i=0;i<32;i++) {
    r=abar+0x100+i*0x80;
    if (ports&(1<<i) && AhciLink(r)!=3) {
      r[6]=r[6]&~1;
      if (AhciWait(r,0x18,1<<15,0,0.5)) {
	off|=1<<i;
	r[6]=r[6]&0x0FFFFFFF|0x10000006;	//Active, power on, spin up
	r[11]=0x301;	//COMRESET, and no sleeping
      }
    }
  }
  if (!off) return 0;
  Busy(2000);
  for (i=0;i<32;i++)
    if (off&(1<<i)) {
      r=abar+0x100+i*0x80;
      r[11]=0x300;
    }
  wait=off;
  for (n=0;n<200 && wait;n++) {	//2 s at most
    Busy(10000);
    for (i=0;i<32;i++)
      if (wait&(1<<i)) {
	r=abar+0x100+i*0x80;
	if (AhciLink(r)==3) {
	  res|=1<<i;
	  r[12]=0xFFFFFFFF;
	  wait&=~(1<<i);
	} else if (n>=10 && AhciLink(r)!=1)	//1: somebody is there, no link yet
	  wait&=~(1<<i);
      }
  }
  "AHCI ports %X, without a link %X, with one after a reset %X\n",ports,off,res;
  return res;
}

U0 AhciHba(I64 b,I64 dv,I64 f,Bool late)
{//Take one controller, start every port with an ATA disk on it. Late: only the ports that had no link and can be
//woken. All the others come first, on every controller, so that a disk the firmware left asleep never takes
//the letter or the place of the one we were started from.
  I64 bar,i,ports_impl,n=0,sig,ports;
  U8 *abar,*p;
  U32 *g;
  CAhciDisk *a;
  Bool raid=PCIReadU32(b,dv,f,8)>>8!=0x010601;
  bar=PCIReadU32(b,dv,f,0x24)&~0xF;
  if (!late) "AHCI %02X:%02X.%d ABAR %X\n",b,dv,f,bar;
  if (!bar || !(abar=MmioMap(bar,0x1100)))
    return;
  g=abar;
  if (g[4]>>16>1) {	//Its AHCI version: 0.95 to 1.3.1
    if (!late) "Not AHCI: version %08X\n",g[4];
    return;
  }
  PCIWriteU16(b,dv,f,4,PCIReadU16(b,dv,f,4)|6);
  if (!late && g[9]&1) {//BIOS/OS handoff
    g[10]=g[10]|2;
    while (n++<200 && g[10]&1)
      Busy(10000);
    Busy(25000);
    n=0;
    while (n++<200 && g[10]&0x10)
      Busy(10000);
  }
  g[1]=g[1]|(1<<31); //AHCI mode
  g[1]=g[1]&~2; //No interrupts
  ports_impl=g[3];
  ports=0;
  if (late) ports=AhciLinks(abar,ports_impl);
  else {
    for (i=0;i<32;i++)
      if (ports_impl&(1<<i) && AhciLink(abar+0x100+i*0x80)==3) ports|=1<<i;
  }
  for (i=0;i<32 && ahci_cnt<AHCI_MAX;i++)
    if (ports&(1<<i)) {
      p=abar+0x100+i*0x80;
      sig=*(p+0x24)(U32 *);
      //Connected, and not a port multiplier or enclosure. The signature
      //may still be unread (all ones) until FIS receive is on (QEMU): check again after port start.
      if (AhciLink(p)==3 && (sig==0x96690101 || sig==0xC33C0101))
	"AHCI port %d: no disk, signature %08X\n",i,sig;
      else if (AhciLink(p)==3) {
	a=&ahci_disk[ahci_cnt];
	MemSet(a,0,sizeof(CAhciDisk));
	a->port=p; a->bus=b; a->pdev=dv; a->fun=f; a->num=ahci_cnt;
	if (!AhciPortStart(a,late))
	  "AHCI port %d: no disk started (signature %08X)\n",i,sig;
	else if (raid && AhciMember(a))
	  "AHCI port %d: part of a RAID array or not readable, left alone\n",i;
	else {
	  "AHCI disk %d: port %d, %d blocks\n",a->num,i,a->blks;
	  ahci_cnt++;
	}
      }
    }
}

CDrv *AhciDrvAdd(CBlkDev *bd,CAhciDisk *a,U8 l,I64 offset,I64 size,I64 num,I64 pt)
{
  CDrv *dv;
  CRedSeaBoot br;
  if (pt==0x83)
    return ExtDrvAdd(bd,l,offset,size,num);
  dv=DrvMakeFreeSlot(l);
  dv->bd=bd;
  dv->drv_offset=offset;
  dv->size=size;
  dv->prt_num=num;
  dv->dv_signature=DRV_SIGNATURE_VAL;
  if (pt==0xAF) {
    if (!HfsInit(dv)) {
      DskCacheInvalidate(dv);
      dv->dv_signature=0;
      return NULL;
    }
    "AHCI %C: HFS+ read-only, offset %d size %d\n",l,offset,size;
    return dv;
  }
  if (!AhciXfer(a,&br,offset,1,FALSE)) {
    dv->dv_signature=0;
    return NULL;
  }
  if (pt==MBR_PT_NTFS || !MemCmp((&br)(U8 *)+3,"EXFAT   ",8)) {
    if (!ExFatInit(dv)) {
      DskCacheInvalidate(dv);
      dv->dv_signature=0;
      return NULL;
    }
    "AHCI %C: exFAT read-only, offset %d size %d\n",l,offset,size;
    return dv;
  }
  if (br.signature==MBR_PT_REDSEA) {	//Not by pt: Fmt to FAT32 leaves that alone
    dv->fs_type=FSt_REDSEA;
    RedSeaInit(dv);
  } else {
    dv->fs_type=FSt_FAT32;
    FAT32Init(dv);
  }
  "AHCI %C: offset %d size %d\n",l,offset,size;
  return dv;
}

//Apple HFS (48465300-0000-11AA-AA11-00306543ECAC).
U8 ahci_gpt_hfs[16]={0,0x53,0x46,0x48,0,0,0xAA,0x11,0xAA,0x11,0,0x30,0x65,0x43,0xEC,0xAC};
//GPT "basic data" partition type (EBD0A0A2-B9E5-4433-87C0-68B6B72699C7), as stored on disk.
U8 ahci_gpt_basic[16]={0xA2,0xA0,0xD0,0xEB,0xE5,0xB9,0x33,0x44,0x87,0xC0,0x68,0xB6,0xB7,0x26,0x99,0xC7};
//EFI system partition (C12A7328-F81F-11D2-BA4B-00A0C93EC93B). Mounted only when it is FAT32:
//the Mac install is one FAT32 partition of this type, so the firmware boots it as it would a
//Mac's own EFI partition. Leave other EFI partitions alone.
U8 ahci_gpt_esp[16]={0x28,0x73,0x2A,0xC1,0x1F,0xF8,0xD2,0x11,0xBA,0x4B,0x00,0xA0,0xC9,0x3E,0xC9,0x3B};

Bool AhciForeign(I64 pt)
{//Linux, Mac and exFAT partitions: read-only, letters from L up.
  return pt==0x83 || pt==0xAF || pt==MBR_PT_NTFS;
}

U8 *AhciCb(I64 k)
{
  switch (k) {
    case 0: return &AhciXfer0;
    case 1: return &AhciXfer1;
    case 2: return &AhciXfer2;
  }
  return &AhciXfer3;
}

Bool AhciHasBoot(I64 k)
{//Is the partition we were started from on this disk?
  CBlkDev *bd;
  Bool res;
  if (ahci_disk[k].optical) return FALSE;
  bd=CAlloc(sizeof(CBlkDev));
  bd->blk_size=BLK_SIZE;
  bd->max_blk=ahci_disk[k].blks-1;
  bd->RAM_dsk=AhciCb(k);
  res=BootPartFind(bd)>=0;
  Free(bd);
  return res;
}

I64 AhciBootDisk()
{//The disk we were started from, -1 if it is none of these. Of copies, the one in the place that the firmware named.
  I64 k,n=0,res=-1,place=BootPlace;
  CAhciDisk *a;
  if (BootKind==2) return -1;	//From the NVMe: one here with the same number is a copy
  for (k=0;k<ahci_cnt;k++)
    if (AhciHasBoot(k)) {
      a=&ahci_disk[k];
      if (!n++ || place==1+(((a->port&0xFFF)-0x100)>>7<<2)+(a->fun<<7)+(a->pdev<<10)) res=k;
    }
  if (n>1) "AHCI: %d disks are copies of one another\n",n;
  return res;
}

I64 AhciMountDisk(I64 k,Bool from=FALSE)
{//from: we were started from this one
  CAhciDisk *a=&ahci_disk[k];
  CMasterBoot mbr;
  CDrv *dv;
  CBlkDev *bd=NULL;
  I64 i,j,pt,res=0,fl,ll,entries;
  U8 l=NVKNextLet(ahci_let0),*g,*e,*boot=BootPart;
  Bool mine;
  if (a->optical) {
    for (l='T';l<='Z' && blkdev.drvs[l-'A'].dv_signature==DRV_SIGNATURE_VAL;l++);
    if (l>'Z') return 0;
  } else if (!AhciXfer(a,&mbr,0,1,FALSE))
    return 0;
  for (i=0;i<BLKDEVS_NUM;i++)
    if (blkdev.blkdevs[i].bd_signature!=BD_SIGNATURE_VAL) {
      bd=&blkdev.blkdevs[i];
      break;
    }
  if (!bd) return 0;
  MemSet(bd,0,sizeof(CBlkDev));
  bd->first_drv_let=l;
  bd->unit=k;
  bd->type=BDT_NVME;
  bd->flags=BDF_READ_CACHE|BDF_LATER;
  bd->blk_size=BLK_SIZE;
  bd->max_blk=a->blks-1;
  bd->RAM_dsk=AhciCb(k);
  bd->bd_signature=BD_SIGNATURE_VAL;
  if (a->optical) {
    bd->flags|=BDF_READ_ONLY;
    dv=DrvMakeFreeSlot(l);
    dv->bd=bd;
    dv->dv_signature=DRV_SIGNATURE_VAL;
    dv->size=a->blks;
    try {
      res=ISOInit(dv,64);
    } catch {
      "AHCI optical media error\n";
      Fs->catch_except=TRUE;
    }
    if (res) {
      "AHCI optical %C:\n",l;
      return 1;
    }
    dv->dv_signature=bd->bd_signature=0;
    return 0;
  }
  if (!l) return 0;
  if (!MemCmp((&mbr)(U8 *)+3,"EXFAT   ",8)) {
    if (!(l=NVKNextLet('L'))) return 0;
    bd->first_drv_let=l;
    return ToBool(AhciDrvAdd(bd,a,l,0,a->blks,0,MBR_PT_NTFS));
  }
  if (FATBits(&mbr,a->blks)) {
    AhciDrvAdd(bd,a,l,0,a->blks,0,0);
    return 1;
  }
  if (mbr.signature!=0xAA55) {//Maybe an unpartitioned ext or HFS+ disk. Else keep it listed for DiskRep
    if (!(l=NVKNextLet('L'))) return 0;
    bd->first_drv_let=l;
    if (AhciDrvAdd(bd,a,l,0,a->blks,0,0x83)) return 1;
    if (AhciDrvAdd(bd,a,l,0,a->blks,0,0xAF)) return 1;
    return 0;
  }
  //CalicOS's own kinds first. Linux and Mac partitions get letters from L up, as on NVMe
  //and USB disks, so they can't take C, whichever disk or place they are in.
  //Was our partition found in the GPT, a hybrid disk's old table doesn't count.
  for (j=0;j<8 && l && !from;j++) {
    i=j&3;
    if (j==4) {
      l=NVKNextLet('L');
      if (!res) bd->first_drv_let=l;
    }
    pt=mbr.p[i].type;
    if (AhciForeign(pt)==(j>=4) && (AhciForeign(pt) || pt==MBR_PT_REDSEA || pt==MBR_PT_FAT12 || pt==MBR_PT_FAT16a ||
          pt==MBR_PT_FAT16b || pt==MBR_PT_FAT16c || pt==MBR_PT_FAT32a || pt==MBR_PT_FAT32b ||
	  pt==MBR_PT_FAT32c || pt==MBR_PT_FAT32d || pt==MBR_PT_FAT32e ||
	  pt==MBR_PT_FAT32f) && mbr.p[i].offset &&
	  mbr.p[i].offset+mbr.p[i].size<=a->blks &&
          AhciDrvAdd(bd,a,l,mbr.p[i].offset,mbr.p[i].size,i,pt)) {
      res++;
      l=NVKNextLet(l+1);
    }
  }
  //A GPT disk (the MBR holds only the protective 0xEE entry, as on a Mac, whose firmware
  //boots BIOS mode from any disk with real MBR entries): mount its basic data partitions.
  //FAT16 EFI partitions are left alone. The first 16 entries (4 blocks from LBA 2) only.
  if (!res && (from || mbr.p[0].type==0xEE) && (g=CAlloc(BLK_SIZE*6))) {
    entries=DiskGptRead(bd,g);
    bd->first_drv_let=l=NVKNextLet(ahci_let0);
    //First the partition we were started from, if the loader said which. Then those of our kinds with the letters
    //after it, as with an older loader: programs and settings name them. Then Linux, Mac and exFAT, from L up.
    //When we know ours, another system's EFI partition isn't mounted: nothing of CalicOS belongs there. The letter
    //it had before stays free, so that the next ones keep theirs.
    for (j=0;j<3*entries && l;j++) {
	i=j%entries;
	if (j==entries && from && !res) {
	  BootLost;
	  l=NVKNextLet(l+1);
	  if (l) bd->first_drv_let=ahci_let0=l;
	}
	if (j==2*entries) {
	  l=NVKNextLet('L');
	  if (!res) bd->first_drv_let=l;
	}
	e=g+BLK_SIZE+i*128;
	mine=from && !MemCmp(e+16,boot,16);
	fl=*(e+32)(I64 *);
	ll=*(e+40)(I64 *);
	pt=0;
	if (!MemCmp(e,ext_gpt_linux,16)) pt=0x83;
	if (!MemCmp(e,ahci_gpt_hfs,16)) pt=0xAF;
	if (!pt && fl>0 && fl<a->blks && !MemCmp(e,ahci_gpt_basic,16) &&
	      AhciXfer(a,g+BLK_SIZE*5,fl,1,FALSE) &&
	      !MemCmp(g+BLK_SIZE*5+3,"EXFAT   ",8)) pt=MBR_PT_NTFS;
	if (mine) pt=0;
	if (mine==(j<entries) && (mine || (pt!=0)==(j>=2*entries)) && fl>0 && ll>=fl && ll<a->blks &&
	      (mine || pt || !MemCmp(e,ahci_gpt_basic,16) ||
	      (!MemCmp(e,ahci_gpt_esp,16) && AhciXfer(a,g+BLK_SIZE*5,fl,1,FALSE) &&
	      !MemCmp(g+BLK_SIZE*5+0x52,"FAT32",5)))) {
	  if (boot && !mine && !MemCmp(e,ahci_gpt_esp,16)) {
	    l=NVKNextLet(l+1);
	    if (l) ahci_let0=l;	//For the next disks too
	    if (!res) bd->first_drv_let=l;
	  } else if (AhciDrvAdd(bd,a,l,fl,ll-fl+1,i,pt)) {
	    res++;
	    l=NVKNextLet(l+1);
	  }
	}
      }
    Free(g);
  }
  return res;
}

public I64 AhciMountAll()
{//Start every AHCI controller, mount ext/FAT32/RedSea partitions of its disks.
  I64 b,dv,f,k,res=0,boot=-1,late;
  if (ahci_started) return 0;	//Once: loaded from SATA, it ran first
  ahci_started=TRUE;
  try {
    for (late=0;late<2;late++)
      for (b=0;b<256;b++)
	for (dv=0;dv<32;dv++)
	  for (f=0;f<8;f++)
	    if (ahci_cnt<AHCI_MAX && PCIReadU16(b,dv,f,0)!=0xFFFF && AhciIs(b,dv,f))
	      AhciHba(b,dv,f,late);
    if (BootPart) {
      boot=AhciBootDisk;
      if (boot>=0) {
	"AHCI: started from disk %d\n",boot;
	res+=AhciMountDisk(boot,TRUE);
      } else
	ahci_let0='L';	//C is on none of these
    }
    for (k=0;k<ahci_cnt;k++)
      if (!ahci_disk[k].optical && k!=boot)
        res+=AhciMountDisk(k);
    for (k=0;k<ahci_cnt;k++)
      if (ahci_disk[k].optical)
        res+=AhciMountDisk(k);
  } catch {
    "AHCI mount failed\n";
    Fs->catch_except=TRUE;
  }
  return res;
}

U0 StartTxt(U8 *at)
{//When the loader started its watchdog (STARTUP.TXT): what the screen has said so far goes to the disk, so that
//a start that gets stuck can be looked at from the other system. Not in other starts: it takes time.
  CDrv *dv=&blkdev.drvs[blkdev.boot_drv_let-'A'];
  U8 *b,*txt=boot_screen[2],*name;
  if (!(SlotFlags&256) || dv->dv_signature!=DRV_SIGNATURE_VAL || dv->fs_type!=FSt_FAT32) return;
  if (!txt) txt="";
  b=MStrPrint("The start-up came to: %s\n\n%s",at,txt);
  name=MStrPrint("%C:/Logs/Start.TXT",blkdev.boot_drv_let);
  try
    FileWrite(name,b,StrLen(b));
  catch
    Fs->catch_except=TRUE;
  Free(name);
  Free(b);
}

public U0 AhciRep()
{//Report SATA disks.
  I64 k;
  CAhciDisk *a;
  for (k=0;k<ahci_cnt;k++) {
    a=&ahci_disk[k];
    "AHCI disk %d: %02X:%02X.%d %d blocks failed %d\n",k,a->bus,a->pdev,a->fun,
	  a->blks,a->failed;
  }
}

public I64 AhciBlks(I64 k)
{//Size of SATA disk k in blocks, 0 if none.
  if (k<0 || k>=ahci_cnt) return 0;
  return ahci_disk[k].blks;
}
