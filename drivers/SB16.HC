#help_index "Devices;Sound"
//Sound Blaster 16: 16-bit stereo output.
//Ports: https://wiki.osdev.org/Sound_Blaster_16
//
//The card fetches samples by itself (DMA) from a buffer with two halves. Each time it
//finishes a half it raises an interrupt, and we refill that half while it plays the other.
//
//DMA only reaches the first 16 MB of memory, and TempleOS hands out memory from higher up.
//So the buffer is at a fixed address in the first 1 MB. The kernel file ends near 0x36200
//and the start-up stack sits just below 0x97000. Nothing in 5.03 uses this part after boot.

#define SB_BUF		0x80000
#define SB_HALF_FRAMES	2048		//46 ms
#define SB_HALF_BYTES	(SB_HALF_FRAMES*4)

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

I64 sb_io,sb_irq,sb_half;

interrupt U0 IRQSB16()
{
  I64 i;
  CLD
  OutU8(sb_io+SB_MIXER_ADDR,0x82);	//Why did it interrupt?
  i=InU8(sb_io+SB_MIXER_DATA);
  if (i&1)
    InU8(sb_io+SB_READ_STATUS);		//8-bit: just acknowledge
  if (i&2) {
    InU8(sb_io+0xF);			//16-bit: acknowledge, then refill
    HwSndFill(SB_BUF+sb_half*SB_HALF_BYTES,SB_HALF_FRAMES);
    sb_half^=1;
  }
  if (sb_irq>=8)
    OutU8(0xA0,0x20);
  OutU8(0x20,0x20);
}

U0 SB16IRQMask(Bool masked)
{
  I64 port=0x21,bit=sb_irq;
  if (sb_irq>=8) {
    port=0xA1;
    bit-=8;
  }
  if (masked)
    OutU8(port,InU8(port)|1<<bit);
  else
    OutU8(port,InU8(port)&~(1<<bit));
}

U0 SB16DMASetup(I64 ch)
{//16-bit channels 5-7 count in words.
  I64 words=SB_HALF_BYTES,		//two halves, two bytes a word
	addr=SB_BUF>>1,page_port;
  if (ch==5)      page_port=0x8B;
  else if (ch==6) page_port=0x89;
  else            page_port=0x8A;
  OutU8(0xD4,ch);			//Mask: 4+(ch-4)
  OutU8(0xD8,0);			//Reset byte order
  OutU8(0xD6,0x58+ch-4);		//Repeat for ever, memory to card
  OutU8(0xC0+(ch-4)*4,addr);
  OutU8(0xC0+(ch-4)*4,addr>>8);
  OutU8(page_port,SB_BUF>>16);
  OutU8(0xC2+(ch-4)*4,words-1);
  OutU8(0xC2+(ch-4)*4,(words-1)>>8);
  OutU8(0xD4,ch-4);			//Unmask
}

U0 SB16Stop(CHwDev *hw)
{
  SB16IRQMask(TRUE);
  SB16Write(hw->io,0xD5);		//Pause
  SB16Write(hw->io,0xD9);		//Leave repeat mode
  OutU8(0xD4,hw->dma16);
  SB16Reset(hw->io);
}

Bool SB16Start(CHwDev *hw)
{
  I64 i,n=SB_HALF_FRAMES*2-1;		//Samples in a half, left and right, minus 1
  if (hw->irq<0 || !(5<=hw->dma16<=7) || !SB16Reset(hw->io))
    return FALSE;
  sb_io=hw->io;
  sb_irq=hw->irq;
  sb_half=0;
  for (i=0x30;i<=0x33;i++) {		//Master and voice volume
    OutU8(sb_io+SB_MIXER_ADDR,i);
    OutU8(sb_io+SB_MIXER_DATA,0xF8);
  }
  HwSndFill(SB_BUF,SB_HALF_FRAMES*2);
  IntEntrySet(0x20+sb_irq,&IRQSB16);
  SB16IRQMask(FALSE);
  SB16DMASetup(hw->dma16);
  SB16Write(sb_io,0xD1);		//Speaker on
  SB16Write(sb_io,0x41);		//Output rate
  SB16Write(sb_io,HS_RATE>>8);
  SB16Write(sb_io,HS_RATE&0xFF);
  SB16Write(sb_io,0xB6);		//16-bit output, repeating
  SB16Write(sb_io,0x30);		//Signed, stereo
  SB16Write(sb_io,n&0xFF);
  return SB16Write(sb_io,n>>8);
}

U0 SB16Init()
{
  CHwDriver *d=HwDriverAdd("SB16",HW_BUS_ISA,&SB16Probe);
  d->snd_start=&SB16Start;
  d->snd_stop=&SB16Stop;
}
SB16Init;
