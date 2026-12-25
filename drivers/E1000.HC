#help_index "Devices;Network"
//E1000.HC - Intel PRO/1000 network card, as imitated by VirtualBox, QEMU and VMware.
//
//WHAT IT DOES: finds the card, starts and stops it, sends one frame, collects one frame.
//It knows nothing about what is inside a frame. That is the job of network/.
//
//HOW THE CARD WORKS: we give it two lists in memory, one for receiving and one for sending. Each
//entry points at a buffer. The card reads and writes those buffers by itself (DMA). It sets
//"done" in an entry when finished with it. "Head" is where the card is, "tail" is how far it
//may go. The lists are rings: after the last entry comes the first.
//
//SAFETY:
// - The card writes only to addresses we put in the receive list. They are set once in
//   E1000Start() and never taken from a packet.
// - A received frame is COPIED out before anyone looks at it. The card could change its own
//   buffer after we checked it. It can't change the copy.
// - We use no interrupts. Someone asks with net_recv when they want a frame.
// - After E1000Stop() the card may not touch memory at all.
//
//The controls are memory addresses starting at bar[0]. We use TempleOS's uncached view of
//memory, so that every access really reaches the card. Names and bits are from Intel's
//"PCI/PCI-X Family of Gigabit Ethernet Controllers Software Developer's Manual".

#define E1K_CTRL	0x0000	//Bit 6: link on. Bit 26: reset.
#define E1K_STATUS	0x0008	//Bit 1: link is up
#define E1K_ICR		0x00C0	//Reading clears waiting interrupts
#define E1K_IMC		0x00D8	//Turns interrupts off
#define E1K_RCTL	0x0100	//Receive control
#define E1K_TCTL	0x0400	//Send control
#define E1K_TIPG	0x0410	//Pause between frames
#define E1K_RDBAL	0x2800	//Receive list: address, length, head, tail
#define E1K_RDBAH	0x2804
#define E1K_RDLEN	0x2808
#define E1K_RDH		0x2810
#define E1K_RDT		0x2818
#define E1K_TDBAL	0x3800	//Send list, the same
#define E1K_TDBAH	0x3804
#define E1K_TDLEN	0x3808
#define E1K_TDH		0x3810
#define E1K_TDT		0x3818
#define E1K_MTA		0x5200	//Group addresses to accept, 128 entries. We use none.
#define E1K_RAL		0x5400	//Card address, first 4 bytes
#define E1K_RAH		0x5404	//Card address, last 2 bytes. Bit 31: the address is valid.

#define E1K_NUM		32	//Entries in each list. Must be a multiple of 8.
#define E1K_BUF		2048	//Bytes for each buffer. RCTL below says the same.
#define E1K_FRAME_MAX	1514

class CE1000Rx
{//Receive list entry. The layout is fixed by the card.
  I64	addr;
  U16	len,sum;
  U8	status,errors;		//status bit 0: done. Bit 1: the frame ends here.
  U16	special;
};

class CE1000Tx
{//Send list entry
  I64	addr;
  U16	len;
  U8	sum_at,cmd,status,sum_from;	//status bit 0: done
  U16	special;
};

CE1000Rx *e1k_rx=NULL;
CE1000Tx *e1k_tx=NULL;
U8 *e1k_rx_buf=NULL,*e1k_tx_buf=NULL;
I64 e1k_rx_pos,e1k_tx_pos;

U32 E1000Rd(CHwDev *hw,I64 num)
{//Read one register.
  return *(dev.uncached_alias+(hw->bar[0]&0xFFFFFFF0)+num)(U32 *);
}

U0 E1000Wr(CHwDev *hw,I64 num,I64 val)
{//Write one register.
  *(dev.uncached_alias+(hw->bar[0]&0xFFFFFFF0)+num)(U32 *)=val;
}

U0 E1000DMA(CHwDev *hw,Bool on)
{//May the card read and write memory? Bit 2 of the PCI command register.
  I64 cmd=PCIReadU16(hw->bus,hw->dev,hw->fun,4);
  if (on)
    cmd|=4;
  else
    cmd&=~4;
  PCIWriteU16(hw->bus,hw->dev,hw->fun,4,cmd);
}

Bool E1000Probe(CHwDev *hw)
{//Is this a card we can use? Reads only. Changes nothing on the card.
  I64 lo,hi;
  if (hw->bar[0]&1 || !(hw->bar[0]&0xFFFFFFF0))
    return FALSE;			//Not a memory range
  if (!(PCIReadU16(hw->bus,hw->dev,hw->fun,4)&2))
    return FALSE;			//The BIOS left its memory range switched off
  lo=E1000Rd(hw,E1K_RAL);
  hi=E1000Rd(hw,E1K_RAH);
  if (!(hi&0x80000000))
    return FALSE;			//The card doesn't know its own address
  hw->mac=(EndianU32(lo)<<16)|EndianU16(hi&0xFFFF);
  StrPrint(hw->note,"%02X:%02X:%02X:%02X:%02X:%02X",
	lo.u8[0],lo.u8[1],lo.u8[2],lo.u8[3],hi.u8[0],hi.u8[1]);
  return TRUE;
}

U0 E1000Stop(CHwDev *hw)
{//Everything off, and no more access to memory.
  E1000Wr(hw,E1K_IMC,0xFFFFFFFF);
  E1000Wr(hw,E1K_RCTL,0);
  E1000Wr(hw,E1K_TCTL,0);
  Sleep(10);				//Let a transfer that is under way finish
  E1000DMA(hw,FALSE);
  E1000Wr(hw,E1K_CTRL,E1000Rd(hw,E1K_CTRL)|0x4000000);
  Sleep(20);
  E1000Wr(hw,E1K_IMC,0xFFFFFFFF);	//The reset turned them back to normal
  E1000Rd(hw,E1K_ICR);
}

Bool E1000Start(CHwDev *hw)
{
  I64 i;
  E1000Stop(hw);
  if (!e1k_rx) {
    //The code heap is below 2 GB. Memory addresses are real addresses in TempleOS.
    e1k_rx=CAllocAligned(E1K_NUM*sizeof(CE1000Rx),0x1000,adam_task->code_heap);
    e1k_tx=CAllocAligned(E1K_NUM*sizeof(CE1000Tx),0x1000,adam_task->code_heap);
    e1k_rx_buf=CAllocAligned(E1K_NUM*E1K_BUF,0x1000,adam_task->code_heap);
    e1k_tx_buf=CAllocAligned(E1K_NUM*E1K_BUF,0x1000,adam_task->code_heap);
  }
  MemSet(e1k_rx,0,E1K_NUM*sizeof(CE1000Rx));
  MemSet(e1k_tx,0,E1K_NUM*sizeof(CE1000Tx));
  for (i=0;i<E1K_NUM;i++) {
    e1k_rx[i].addr=e1k_rx_buf+i*E1K_BUF;
    e1k_tx[i].addr=e1k_tx_buf+i*E1K_BUF;
    e1k_tx[i].status=1;			//Free
  }
  e1k_rx_pos=e1k_tx_pos=0;

  //Accept frames for our own address and for everyone. No groups, no spying on others.
  E1000Wr(hw,E1K_RAL,EndianU32(hw->mac>>16));
  E1000Wr(hw,E1K_RAH,0x80000000|EndianU16(hw->mac&0xFFFF));
  for (i=0;i<128;i++)
    E1000Wr(hw,E1K_MTA+i*4,0);

  E1000Wr(hw,E1K_RDBAL,e1k_rx);
  E1000Wr(hw,E1K_RDBAH,0);
  E1000Wr(hw,E1K_RDLEN,E1K_NUM*sizeof(CE1000Rx));
  E1000Wr(hw,E1K_RDH,0);
  E1000Wr(hw,E1K_RDT,E1K_NUM-1);	//One less than all: head equal to tail means "none"
  E1000Wr(hw,E1K_TDBAL,e1k_tx);
  E1000Wr(hw,E1K_TDBAH,0);
  E1000Wr(hw,E1K_TDLEN,E1K_NUM*sizeof(CE1000Tx));
  E1000Wr(hw,E1K_TDH,0);
  E1000Wr(hw,E1K_TDT,0);

  E1000DMA(hw,TRUE);
  E1000Wr(hw,E1K_CTRL,E1000Rd(hw,E1K_CTRL)|0x40);
  E1000Wr(hw,E1K_TIPG,0x0060200A);	//Intel's values
  E1000Wr(hw,E1K_TCTL,0x000400FA);	//On, pad short frames, Intel's collision values
  //On, 2048-byte buffers, accept "everyone", remove the 4 check bytes. Long frames stay off.
  E1000Wr(hw,E1K_RCTL,0x04008002);
  //VirtualBox takes almost 5 seconds to report the cable after a reset.
  for (i=0;i<10000 && !(E1000Rd(hw,E1K_STATUS)&2);i++)
    Sleep(1);
  if (i==10000) {			//No cable
    E1000Stop(hw);
    return FALSE;
  }
  return TRUE;
}

Bool E1000Send(CHwDev *hw,U8 *buf,I64 size)
{//Send one frame. FALSE if it can't be sent or the card is still busy with the last 32.
  CE1000Tx *t=&e1k_tx[e1k_tx_pos];
  if (size<14 || size>E1K_FRAME_MAX || !(t->status&1))
    return FALSE;
  MemCpy(e1k_tx_buf+e1k_tx_pos*E1K_BUF,buf,size);
  t->len=size;
  t->sum_at=0;
  t->sum_from=0;
  t->special=0;
  t->status=0;
  t->cmd=0xB;				//Last part of the frame, add check bytes, say when done
  e1k_tx_pos=(e1k_tx_pos+1)%E1K_NUM;
  E1000Wr(hw,E1K_TDT,e1k_tx_pos);	//Go
  return TRUE;
}

I64 E1000Recv(CHwDev *hw,U8 *dst,I64 max)
{//Collect one frame. Returns its size, 0 if none is waiting, or -1 if one was thrown away.
  CE1000Rx *r=&e1k_rx[e1k_rx_pos];
  I64 res=-1,len;
  if (!(r->status&1))
    return 0;
  len=r->len;				//Read once. Check and use the same number.
  if (r->status&2 && !r->errors && len>=14 && len<=E1K_FRAME_MAX && len<=max) {
    MemCpy(dst,e1k_rx_buf+e1k_rx_pos*E1K_BUF,len);
    res=len;
  }
  r->status=0;
  r->errors=0;
  r->len=0;
  E1000Wr(hw,E1K_RDT,e1k_rx_pos);	//Give this buffer back to the card
  e1k_rx_pos=(e1k_rx_pos+1)%E1K_NUM;
  return res;
}

U0 E1000Add(I64 dev_id)
{
  CHwDriver *d=HwDriverAdd("E1000",HW_BUS_PCI,&E1000Probe,0x8086,dev_id);
  d->net_start=&E1000Start;
  d->net_stop=&E1000Stop;
  d->net_send=&E1000Send;
  d->net_recv=&E1000Recv;
}
E1000Add(0x100E);	//82540EM: VirtualBox, QEMU
E1000Add(0x100F);	//82545EM: VMware. Not tested.
