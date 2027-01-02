#help_index "Devices;Disk"
//VirtioBlk.HC - the virtio block device, QEMU's usual disk: 1AF4:1001 (transitional) or
//1AF4:1042 (modern), virtio 1.0 over PCI memory (VirtioPci.HC).
//
//HOW IT WORKS: each read or write is a chain of three buffers in queue 0: a 16-byte header
//(read, write or flush, and the first block), the data, and one status byte the device fills in.
//We add the chain, ring the doorbell and wait for it in the used ring. The disk is handed to
//Scsi.HC as if it were a SCSI disk: VirtioBlkCmd answers the few SCSI commands Scsi.HC sends
//(TEST UNIT READY, INQUIRY, READ CAPACITY, READ and WRITE), so partitions and drive letters
//are handled the same way for every kind of disk.
//
//SAFETY: the device writes only into the bounce buffer and the status byte, both set up here.
//Data is copied between the bounce buffer and the caller's buffer, checked against the length.

#define VB_MAX		4	//Disks
#define VB_QN		16	//Entries in each request queue
#define VB_BOUNCE	(SCSI_CHUNK*BLK_SIZE)
#define VB_F_FLUSH	0x200	//Feature 9: the device may keep writes in its memory, and has a flush command
#define VB_T_FLUSH	4

class CVbDesc
{
  I64	addr;
  U32	len;
  U16	flags,next;	//flags: 1 more follows, 2 the device writes this buffer
};

class CVbDisk
{
  CVio	v;
  I64	blks,last_used;
  CVbDesc *desc;
  U16	*avail,*used;
  U8	*hdr,*status,*bounce;
  Bool	dead;	//It didn't answer once. A late answer would pass for that of the next command
};

CVbDisk *vb_disk=NULL;
I64 vb_cnt=0;

Bool VirtioBlkRW(CVbDisk *b,I64 blk,I64 n,I64 type)
{//Move n blocks between the disk and b->bounce. type: 0 a read, 1 a write, VB_T_FLUSH without data.
  I64 steps=0,began=cnts.jiffies;	//30 s, as for other disks: a flush can take long. Not by tS: one odd value of that
//clock gave up a good disk. The steps count for when interrupts are off: there are no ticks then
  if (b->dead) return FALSE;
  MemSet(b->hdr,0,16);
  b->hdr[0]=type;
  *(b->hdr+8)(I64 *)=blk;
  *b->status=0xFF;
  b->desc[0].addr=b->hdr;
  b->desc[0].len=16;
  b->desc[0].flags=1;
  b->desc[0].next=1;
  if (type==VB_T_FLUSH) b->desc[0].next=2;	//Only the header and the status
  b->desc[1].addr=b->bounce;
  b->desc[1].len=n*BLK_SIZE;
  b->desc[1].flags=1;
  if (!type)
    b->desc[1].flags=3;
  b->desc[1].next=2;
  b->desc[2].addr=b->status;
  b->desc[2].len=1;
  b->desc[2].flags=2;
  b->avail[2+(b->avail[1]%VB_QN)]=0;	//The chain starts at descriptor 0
  b->avail[1]=b->avail[1]+1;
  VioNotify(&b->v,0);
  while (b->used[1]==b->last_used && steps<30000000 && cnts.jiffies-began<30*JIFFY_FREQ) {
    Busy(1);
    steps++;
  }
  if (b->used[1]==b->last_used) {
    b->dead=TRUE;
    ScsiNote("virtio-blk: no answer (status %X)",VioStatusGet(&b->v));
    return FALSE;
  }
  b->last_used=(b->last_used+1)&0xFFFF;
  return !*b->status;			//VIRTIO_BLK_S_OK is 0
}

Bool VirtioBlkCmd(CScsiDisk *d,U8 *cdb,I64 cdb_len,U8 *buf,I64 len,Bool wr)
{//The SCSI commands Scsi.HC sends, answered for a virtio disk. d->hba is our disk number.
  CVbDisk *b;
  I64 blk,n;
  no_warn cdb_len;
  if (d->hba<0 || d->hba>=vb_cnt)
    return FALSE;
  b=&vb_disk[d->hba];
  switch (cdb[0]) {
    case 0x35:				//SYNCHRONIZE CACHE. A device without the feature "flush" finishes each
					//write for good before it answers (virtio 1.0, 5.2.6)
      if (b->v.features&VB_F_FLUSH) return VirtioBlkRW(b,0,0,VB_T_FLUSH);
      return TRUE;
    case 0x00:				//TEST UNIT READY
      return TRUE;
    case 0x12:				//INQUIRY: a disk (type 0)
      if (len<36)
	return FALSE;
      MemSet(buf,0,36);
      buf[2]=5;
      buf[4]=31;
      MemCpy(buf+8,"VIRTIO  virtio-blk      ",24);
      return TRUE;
    case 0x25:				//READ CAPACITY(10): last block and block size
      if (len<8)
	return FALSE;
      blk=b->blks-1;
      if (blk>0xFFFFFFFE)
	blk=0xFFFFFFFE;			//Disks over 2 TB: only the first 2 TB
      buf[0]=blk>>24; buf[1]=blk>>16; buf[2]=blk>>8; buf[3]=blk;
      buf[4]=0; buf[5]=0; buf[6]=BLK_SIZE>>8; buf[7]=BLK_SIZE&0xFF;
      return TRUE;
    case 0x28:				//READ(10)
    case 0x2A:				//WRITE(10)
      blk=cdb[2]<<24|cdb[3]<<16|cdb[4]<<8|cdb[5];
      n=cdb[7]<<8|cdb[8];
      if (n*BLK_SIZE!=len || len>VB_BOUNCE || blk+n>b->blks)
	return FALSE;
      if (wr)
	MemCpy(b->bounce,buf,len);
      if (!VirtioBlkRW(b,blk,n,wr))
	return FALSE;
      if (!wr)
	MemCpy(buf,b->bounce,len);
      return TRUE;
  }
  return FALSE;
}

U0 VirtioBlkInit(CHwDev *hw)
{//Start one virtio disk and hand it to Scsi.HC.
  CVbDisk *b;
  U8 *mem;
  if (vb_cnt>=VB_MAX)
    return;
  b=&vb_disk[vb_cnt];
  MemSet(b,0,sizeof(CVbDisk));
  if (!VioCaps(hw,&b->v)) {
    ScsiNote("virtio-blk: registers not found");
    return;
  }
  if (!VioStart(hw,&b->v,VB_F_FLUSH)) {
    ScsiNote("virtio-blk: features refused");
    return;
  }
  b->blks=*(b->v.devcfg)(I64 *);	//Capacity, in 512-byte blocks
  mem=CAllocAligned(4096,4096,adam_task->code_heap);	//Below 2 GB: the device can reach it
  b->desc=mem;
  b->avail=mem+1024;
  b->used=mem+2048;
  b->hdr=CAllocAligned(16,16,adam_task->code_heap);
  b->status=CAllocAligned(16,16,adam_task->code_heap);
  b->bounce=CAllocAligned(VB_BOUNCE,16,adam_task->code_heap);
  if (!VioQueue(&b->v,0,VB_QN,b->desc,b->avail,b->used)) {
    ScsiNote("virtio-blk: queue too small");
    return;
  }
  VioStatus(&b->v,15);			//DRIVER_OK
  StrCpy(hw->note,"disk");
  vb_cnt++;
  ScsiDiskAdd(&VirtioBlkCmd,vb_cnt-1,0,0,"virtio-blk");
}

U0 VirtioBlkFind()
{//Every virtio disk. Called from MakeDrivers after HwScan.
  CHwDev *hw=hw_dev_head.next;
  if (!vb_disk)
    vb_disk=CAlloc(VB_MAX*sizeof(CVbDisk),adam_task);
  vb_cnt=0;
  while (hw!=&hw_dev_head) {
    if (VioModern(hw,0x1001,0x1042))
      VirtioBlkInit(hw);
    hw=hw->next;
  }
}
