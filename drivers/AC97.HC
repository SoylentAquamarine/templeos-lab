#help_index "Devices;Sound"
//AC97 sound, as built into Intel chipsets from about 1999 to 2004: 16-bit stereo output.
//Ports: https://wiki.osdev.org/AC97
//
//The card follows a list of 32 buffers by itself. All 32 entries point at two buffers in
//turn. Each time one ends we get an interrupt and refill it while the other plays, and we
//move the "last entry" mark, so the list never ends.

//Mixer ports, from the first port range
#define AC_RESET	0x00
#define AC_MASTER_VOL	0x02	//0 is loudest. Bit 15 is mute.
#define AC_PCM_VOL	0x18
#define AC_EXT_ID	0x28
#define AC_EXT_CTRL	0x2A
#define AC_RATE		0x2C
//Control ports, from the second port range. 0x1n is the output channel.
#define AC_LIST		0x10
#define AC_CUR		0x14
#define AC_LAST		0x15
#define AC_STATUS	0x16
#define AC_CTRL		0x1B
#define AC_GLBL_CTRL	0x2C
#define AC_GLBL_STATUS	0x30

#define AC_FRAMES	2048		//46 ms
#define AC_BYTES	(AC_FRAMES*4)

class CAC97Entry
{
  U32	addr;
  U16	samples,flags;			//Bit 15: interrupt when done
};

I64 ac_mix,ac_io,ac_irq;
U8 *ac_buf=NULL;
CAC97Entry *ac_list=NULL;

Bool AC97Probe(CHwDev *hw)
{
  if (hw->bar[0]&1 && hw->bar[1]&1 && hw->irq>=0) {
    StrPrint(hw->note,"mixer %04X control %04X",
	  hw->bar[0]&0xFFFC,hw->bar[1]&0xFFFC);
    return TRUE;
  }
  return FALSE;
}

interrupt U0 IRQAC97()
{//PCI interrupts can be shared, so first check that it is ours.
  I64 i;
  CLD
  i=InU16(ac_io+AC_STATUS);
  if (i&0x1C) {
    OutU16(ac_io+AC_STATUS,0x1C);	//Acknowledge
    if (i&8) {
      i=InU8(ac_io+AC_CUR);
      SoundFill(ac_buf+((i^1)&1)*AC_BYTES,AC_FRAMES);
      OutU8(ac_io+AC_LAST,(i-1)&31);
    }
  }
  if (ac_irq>=8)
    OutU8(0xA0,0x20);
  OutU8(0x20,0x20);
}

U0 AC97Stop(CHwDev *)
{
  I64 i;
  OutU8(ac_io+AC_CTRL,0);
  HwIRQMask(ac_irq,TRUE);
  OutU8(ac_io+AC_CTRL,2);		//Reset the output channel
  for (i=0;i<100 && InU8(ac_io+AC_CTRL)&2;i++)
    Sleep(1);
}

Bool AC97Start(CHwDev *hw)
{
  I64 i;
  ac_mix=hw->bar[0]&0xFFFC;
  ac_io =hw->bar[1]&0xFFFC;
  ac_irq=hw->irq;
  //Let the card use its ports and read memory
  PCIWriteU16(hw->bus,hw->dev,hw->fun,4,
	PCIReadU16(hw->bus,hw->dev,hw->fun,4)|5);

  OutU32(ac_io+AC_GLBL_CTRL,2);		//Out of reset
  for (i=0;i<1000 && !(InU32(ac_io+AC_GLBL_STATUS)&0x100);i++)
    Sleep(1);
  if (i==1000)
    return FALSE;			//Mixer chip never got ready
  AC97Stop(hw);

  OutU16(ac_mix+AC_RESET,0);
  Sleep(10);
  OutU16(ac_mix+AC_MASTER_VOL,0);
  OutU16(ac_mix+AC_PCM_VOL,0x0808);	//0 dB
  if (!(InU16(ac_mix+AC_EXT_ID)&1))
    return FALSE;			//Fixed at 48000. Not supported yet.
  OutU16(ac_mix+AC_EXT_CTRL,InU16(ac_mix+AC_EXT_CTRL)|1);
  OutU16(ac_mix+AC_RATE,SND_RATE);

  //The card needs addresses below 4 GB. The code heap is always below 2 GB.
  if (!ac_buf) {
    ac_buf =CAllocAligned(AC_BYTES*2,0x1000,adam_task->code_heap);
    ac_list=CAllocAligned(32*sizeof(CAC97Entry),0x1000,adam_task->code_heap);
  }
  for (i=0;i<32;i++) {
    ac_list[i].addr=ac_buf+(i&1)*AC_BYTES;
    ac_list[i].samples=AC_FRAMES*2;
    ac_list[i].flags=0x8000;
  }
  SoundFill(ac_buf,AC_FRAMES*2);
  IntEntrySet(0x20+ac_irq,&IRQAC97);
  HwIRQMask(ac_irq,FALSE);
  OutU32(ac_io+AC_LIST,ac_list);
  OutU8(ac_io+AC_LAST,31);
  OutU16(ac_io+AC_STATUS,0x1C);
  OutU8(ac_io+AC_CTRL,0x11);		//Run, and interrupt after each buffer
  return TRUE;
}

U0 AC97Init()
{//Intel, class 4 (sound), type 1 (AC97)
  CHwDriver *d=HwDriverAdd("AC97",HW_BUS_PCI,&AC97Probe,0x8086,,4,1);
  d->snd_start=&AC97Start;
  d->snd_stop=&AC97Stop;
}
AC97Init;
