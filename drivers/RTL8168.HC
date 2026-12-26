#help_index "Devices;Network"
//RTL8168.HC - Realtek RTL8111/8168 gigabit network chip (HP EliteDesk 705 G4: RTL8168ep,
//PCI 10ec:8168 rev 0e, XID 502).
//
//WHAT IT DOES: the same four jobs as E1000.HC: start, stop, send one frame, collect one frame.
//It knows nothing about what is inside a frame. That is the job of network/.
//
//HOW THE CHIP WORKS: like the Intel card, it uses two rings of 16-byte entries in memory, one
//for receiving and one for sending. Each entry has an OWN bit. While OWN is set the entry
//belongs to the chip; the chip clears it when the buffer is filled (receive) or sent (send).
//The last entry has EOR set, so the chip wraps back to the first.
//
//SAFETY, the same rules as E1000.HC:
// - The chip writes only to buffers we put in the receive ring in RTL8168Start().
// - A received frame is COPIED out before anyone looks at it.
// - No interrupts. The interrupt mask stays 0.
// - After RTL8168Stop() the chip is reset and may not touch memory.
//
//Registers are reached through the chip's I/O port range (the first PCI range that is ports),
//so 64-bit memory windows don't matter. Register names and bits follow Realtek's RTL8111/8168
//datasheets and the Linux r8169 driver. NOT YET TESTED ON HARDWARE: the HP is the first test.

#define RTL_IDR0	0x00	//Card address, 6 bytes
#define RTL_MAR0	0x08	//Group address filter, 8 bytes
#define RTL_TNPDS	0x20	//Send ring address, 64-bit
#define RTL_CMD		0x37	//Bit 4: reset. Bit 3: receive on. Bit 2: send on.
#define RTL_TPPOLL	0x38	//Bit 6: look at the send ring now
#define RTL_IMR		0x3C	//Interrupt mask, 16-bit
#define RTL_ISR		0x3E	//Interrupt status, 16-bit. Write 1s to clear.
#define RTL_TCR		0x40	//Send settings
#define RTL_RCR		0x44	//Receive settings
#define RTL_9346	0x50	//0xC0 unlocks the settings registers, 0 locks them
#define RTL_PHYSTAT	0x6C	//Bit 1: cable connected and link up
#define RTL_RMS		0xDA	//Longest frame to receive, 16-bit
#define RTL_RDSAR	0xE4	//Receive ring address, 64-bit
#define RTL_ETTHR	0xEC	//Early send threshold

#define RTL_OWN		0x80000000
#define RTL_EOR		0x40000000
#define RTL_FS		0x20000000
#define RTL_LS		0x10000000
#define RTL_RX_ERR	0x00200000	//Receive: some error in this frame

#define RTL_NUM		32	//Entries in each ring
#define RTL_BUF		2048	//Bytes for each buffer
#define RTL_FRAME_MAX	1514

class CRtlDesc
{//One ring entry. The layout is fixed by the chip.
  U32	opts1,opts2;
  I64	addr;
};

CRtlDesc *rtl_rx=NULL,*rtl_tx=NULL;
U8 *rtl_rx_buf=NULL,*rtl_tx_buf=NULL;
I64 rtl_rx_pos,rtl_tx_pos;

U0 RTL8168DMA(CHwDev *hw,Bool on)
{//May the chip read and write memory? Bit 2 of the PCI command register.
  I64 cmd=PCIReadU16(hw->bus,hw->dev,hw->fun,4);
  if (on)
    cmd|=4;
  else
    cmd&=~4;
  PCIWriteU16(hw->bus,hw->dev,hw->fun,4,cmd);
}

Bool RTL8168Probe(CHwDev *hw)
{//Is this a chip we can use? Reads only. Changes nothing on the chip.
  I64 i;
  U8 m[6];
  if (!hw->io)
    return FALSE;			//No port range
  if (!(PCIReadU16(hw->bus,hw->dev,hw->fun,4)&1))
    return FALSE;			//The BIOS left its ports switched off
  for (i=0;i<6;i++)
    m[i]=InU8(hw->io+RTL_IDR0+i);
  if (!(m[0]|m[1]|m[2]|m[3]|m[4]|m[5]) || m[0]&1)
    return FALSE;			//No usable address
  hw->mac=0;
  for (i=0;i<6;i++)
    hw->mac=hw->mac<<8|m[i];
  StrPrint(hw->note,"%02X:%02X:%02X:%02X:%02X:%02X",m[0],m[1],m[2],m[3],m[4],m[5]);
  return TRUE;
}

U0 RTL8168Stop(CHwDev *hw)
{//Everything off, and no more access to memory.
  I64 i;
  OutU16(hw->io+RTL_IMR,0);
  OutU8(hw->io+RTL_CMD,0);
  Sleep(10);				//Let a transfer that is under way finish
  OutU8(hw->io+RTL_CMD,0x10);		//Reset
  for (i=0;i<100 && InU8(hw->io+RTL_CMD)&0x10;i++)
    Sleep(1);
  OutU16(hw->io+RTL_IMR,0);
  OutU16(hw->io+RTL_ISR,0xFFFF);
  RTL8168DMA(hw,FALSE);
}

Bool RTL8168Start(CHwDev *hw)
{
  I64 i;
  RTL8168Stop(hw);
  if (!rtl_rx) {
    //The code heap is below 2 GB. Memory addresses are real addresses in TempleOS.
    rtl_rx=CAllocAligned(RTL_NUM*sizeof(CRtlDesc),0x1000,adam_task->code_heap);
    rtl_tx=CAllocAligned(RTL_NUM*sizeof(CRtlDesc),0x1000,adam_task->code_heap);
    rtl_rx_buf=CAllocAligned(RTL_NUM*RTL_BUF,0x1000,adam_task->code_heap);
    rtl_tx_buf=CAllocAligned(RTL_NUM*RTL_BUF,0x1000,adam_task->code_heap);
  }
  for (i=0;i<RTL_NUM;i++) {
    rtl_rx[i].addr=rtl_rx_buf+i*RTL_BUF;
    rtl_rx[i].opts2=0;
    rtl_rx[i].opts1=RTL_OWN|RTL_BUF;
    rtl_tx[i].addr=rtl_tx_buf+i*RTL_BUF;
    rtl_tx[i].opts2=0;
    rtl_tx[i].opts1=0;			//Free
  }
  rtl_rx[RTL_NUM-1].opts1|=RTL_EOR;
  rtl_tx[RTL_NUM-1].opts1=RTL_EOR;
  rtl_rx_pos=rtl_tx_pos=0;

  RTL8168DMA(hw,TRUE);
  OutU8(hw->io+RTL_9346,0xC0);		//Unlock
  OutU16(hw->io+RTL_RMS,RTL_BUF);
  OutU8(hw->io+RTL_ETTHR,0x3F);
  OutU32(hw->io+RTL_TNPDS,rtl_tx(I64)&0xFFFFFFFF);
  OutU32(hw->io+RTL_TNPDS+4,rtl_tx(I64)>>32);
  OutU32(hw->io+RTL_RDSAR,rtl_rx(I64)&0xFFFFFFFF);
  OutU32(hw->io+RTL_RDSAR+4,rtl_rx(I64)>>32);
  OutU8(hw->io+RTL_CMD,0x0C);		//Receive and send on
  //Normal gap between frames, unlimited DMA bursts, automatic send FIFO.
  OutU32(hw->io+RTL_TCR,0x03000780);
  //Unlimited DMA bursts, no early receive, our own address and "everyone". No groups.
  OutU32(hw->io+RTL_RCR,0x0000CF0A);
  OutU32(hw->io+RTL_MAR0,0);
  OutU32(hw->io+RTL_MAR0+4,0);
  OutU8(hw->io+RTL_9346,0);		//Lock
  OutU16(hw->io+RTL_IMR,0);		//No interrupts
  OutU16(hw->io+RTL_ISR,0xFFFF);
  //A real cable can take a few seconds to agree on a speed.
  for (i=0;i<6000 && !(InU8(hw->io+RTL_PHYSTAT)&2);i++)
    Sleep(1);
  if (i==6000) {			//No cable
    RTL8168Stop(hw);
    return FALSE;
  }
  return TRUE;
}

Bool RTL8168Send(CHwDev *hw,U8 *buf,I64 size)
{//Send one frame. FALSE if it can't be sent or the chip still owns this entry.
  CRtlDesc *t=&rtl_tx[rtl_tx_pos];
  U8 *b=rtl_tx_buf+rtl_tx_pos*RTL_BUF;
  I64 eor=t->opts1&RTL_EOR;
  if (size<14 || size>RTL_FRAME_MAX || t->opts1&RTL_OWN)
    return FALSE;
  MemCpy(b,buf,size);
  if (size<60) {			//Pad short frames ourselves
    MemSet(b+size,0,60-size);
    size=60;
  }
  t->opts2=0;
  t->opts1=RTL_OWN|RTL_FS|RTL_LS|eor|size;
  rtl_tx_pos=(rtl_tx_pos+1)%RTL_NUM;
  OutU8(hw->io+RTL_TPPOLL,0x40);	//Go
  return TRUE;
}

I64 RTL8168Recv(CHwDev *hw,U8 *dst,I64 max)
{//Collect one frame. Returns its size, 0 if none is waiting, or -1 if one was thrown away.
  CRtlDesc *r=&rtl_rx[rtl_rx_pos];
  I64 res=-1,o=r->opts1,len;		//Read once. Check and use the same value.
  no_warn hw;
  if (o&RTL_OWN)
    return 0;
  len=(o&0x3FFF)-4;			//The chip counts the 4 check bytes
  if (o&RTL_FS && o&RTL_LS && !(o&RTL_RX_ERR) &&
	len>=14 && len<=RTL_FRAME_MAX && len<=max) {
    MemCpy(dst,rtl_rx_buf+rtl_rx_pos*RTL_BUF,len);
    res=len;
  }
  r->opts2=0;
  r->opts1=RTL_OWN|o&RTL_EOR|RTL_BUF;	//Give this buffer back to the chip
  rtl_rx_pos=(rtl_rx_pos+1)%RTL_NUM;
  return res;
}

U0 RTL8168Status(CHwDev *hw,U8 *st)
{//For the Hardware window.
  if (InU8(hw->io+RTL_PHYSTAT)&2)
    StrPrint(st,"%s, cable connected",hw->note);
  else
    StrPrint(st,"%s, no cable",hw->note);
}

U0 RTL8168Add(I64 dev_id)
{
  CHwDriver *d=HwDriverAdd("RTL8168",HW_BUS_PCI,&RTL8168Probe,0x10EC,dev_id);
  d->net_start=&RTL8168Start;
  d->net_stop=&RTL8168Stop;
  d->net_send=&RTL8168Send;
  d->net_recv=&RTL8168Recv;
  d->status=&RTL8168Status;
}
RTL8168Add(0x8168);	//RTL8111/8168 family, including the HP's RTL8168ep
