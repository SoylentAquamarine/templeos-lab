#help_index "Devices;Sound"
//Sound Blaster 16. So far this only finds the card and reads its settings.
//Ports: https://wiki.osdev.org/Sound_Blaster_16

#define SB_MIXER_ADDR	0x4
#define SB_MIXER_DATA	0x5
#define SB_RESET	0x6
#define SB_READ		0xA
#define SB_WRITE	0xC
#define SB_READ_STATUS	0xE

Bool SB16Reset(I64 io)
{//A working card answers a reset with 0xAA.
  I64 i;
  OutU8(io+SB_RESET,1);
  Sleep(1);
  OutU8(io+SB_RESET,0);
  for (i=0;i<20;i++) {
    if (InU8(io+SB_READ_STATUS)&0x80 && InU8(io+SB_READ)==0xAA)
      return TRUE;
    Sleep(1);
  }
  return FALSE;
}

Bool SB16Write(I64 io,I64 val)
{
  I64 i;
  for (i=0;i<100000;i++)
    if (!(InU8(io+SB_WRITE)&0x80)) {
      OutU8(io+SB_WRITE,val);
      return TRUE;
    }
  return FALSE;
}

I64 SB16Read(I64 io)
{//-1 if the card does not answer
  I64 i;
  for (i=0;i<100000;i++)
    if (InU8(io+SB_READ_STATUS)&0x80)
      return InU8(io+SB_READ);
  return -1;
}

I64 SB16Mixer(I64 io,I64 rg)
{
  OutU8(io+SB_MIXER_ADDR,rg);
  return InU8(io+SB_MIXER_DATA);
}

Bool SB16Probe(CHwDev *hw)
{
  I64 io,major,minor,i;
  for (io=0x220;io<=0x280;io+=0x20)
    if (SB16Reset(io) && SB16Write(io,0xE1)) {
      major=SB16Read(io);
      minor=SB16Read(io);
      if (major==4) {//4.xx is the SB16 family
	hw->io=io;
	i=SB16Mixer(io,0x80);
	if (i&1)      hw->irq=2;
	else if (i&2) hw->irq=5;
	else if (i&4) hw->irq=7;
	else if (i&8) hw->irq=10;
	i=SB16Mixer(io,0x81);
	if (i&1)      hw->dma8=0;
	else if (i&2) hw->dma8=1;
	else if (i&8) hw->dma8=3;
	if (i&0x20)      hw->dma16=5;
	else if (i&0x40) hw->dma16=6;
	else if (i&0x80) hw->dma16=7;
	StrPrint(hw->note,"v%d.%02d DMA %d/%d",major,minor,hw->dma8,hw->dma16);
	return TRUE;
      }
    }
  return FALSE;
}

HwDriverAdd("SB16",HW_BUS_ISA,&SB16Probe);
