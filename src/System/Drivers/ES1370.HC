#help_index "Sound;Devices"
//ES1370.HC - Ensoniq AudioPCI ES1370 (Creative Sound Blaster PCI64/128 of 1998), PCI 1274:5000,
//with its AK4531 mixer. Also in QEMU ("ES1370").
//
//HOW IT WORKS: playback channel DAC2 plays a ring in memory over and over: 16-bit stereo at
//44.1 kHz, in two halves. A task (like HDA.HC's) watches which half is playing and refills the
//other through Sound.HC's SoundFill. No interrupts. Names are from the ES1370 data sheet and
//Linux's es1370 driver.
//
//SAFETY: the card only reads, from the ring set up here; on stop DAC2 is switched off.

#define ES_CTRL		0x00
#define ES_STATUS	0x04
#define ES_MEMPAGE	0x0C
#define ES_CODEC	0x10
#define ES_SERIAL	0x20
#define ES_DAC2_CNT	0x28
#define ES_DAC2_ADDR	0x38	//On memory page 0x0C
#define ES_DAC2_SIZE	0x3C	//On page 0x0C: size in 4-byte words - 1; top half: where it is

#define ES_CTRL_DAC2	0x20
#define ES_CTRL_CDC	0x02	//Codec (mixer) interface on
#define ES_STAT_CBUSY	0x400	//A mixer write is still going

#define ES_FRAMES	2048	//Per half: 46 ms
#define ES_HALF		(ES_FRAMES*4)

U8 *es_buf=NULL;
I64 es_io=0;
CTask *es_task=NULL;

U0 EnsMixer(I64 r,I64 v)
{//Write one AK4531 register.
  I64 i;
  for (i=0;i<1000 && InU32(es_io+ES_STATUS)&ES_STAT_CBUSY;i++)
    Busy(10);
  OutU16(es_io+ES_CODEC,r<<8|v);
}

U0 EnsFeeder(I64)
{//Refill the half the card has just finished playing.
  I64 last=0,h,err[2];
  err[0]=err[1]=0;
  while (TRUE) {
    try
      while (TRUE) {
	OutU32(es_io+ES_MEMPAGE,0x0C);
	h=((InU32(es_io+ES_DAC2_SIZE)>>16)/ES_FRAMES)&1;	//Position in 4-byte frames
	if (h!=last) {
	  SoundFill(es_buf+last*ES_HALF,ES_FRAMES);
	  last=h;
	}
	Sleep(5);
      }
    catch
      GoesOn("Sound",err);
    Sleep(1000);
  }
}

Bool EnsProbe(CHwDev *hw)
{
  if (!hw->io)
    return FALSE;
  StrPrint(hw->note,"ports %04X",hw->io);
  return TRUE;
}

U0 EnsStop(CHwDev *hw)
{
  if (es_task) {
    Kill(es_task);
    es_task=NULL;
  }
  if (hw->io)
    OutU32(hw->io+ES_CTRL,InU32(hw->io+ES_CTRL)&~ES_CTRL_DAC2);
}

Bool EnsStart(CHwDev *hw)
{
  es_io=hw->io;
  PCIWriteU16(hw->bus,hw->dev,hw->fun,4,PCIReadU16(hw->bus,hw->dev,hw->fun,4)|5);
  EnsStop(hw);
  if (!es_buf)				//Below 2 GB, where the card can read
    es_buf=CAllocAligned(2*ES_HALF,64,adam_task->code_heap);
  OutU32(es_io+ES_CTRL,ES_CTRL_CDC|(1411200/SND_RATE-2)<<16);	//Mixer on; DAC2 clock
  Busy(100);
  EnsMixer(0x16,3);			//AK4531 out of reset
  EnsMixer(0x17,0);			//Its clock
  EnsMixer(0x00,0);			//Master, left and right: loudest, not muted
  EnsMixer(0x01,0);
  EnsMixer(0x02,0);			//Voice (our sound), left and right
  EnsMixer(0x03,0);
  EnsMixer(0x10,0);			//Output mixer: nothing but...
  EnsMixer(0x11,0x0C);			//...voice left and right
  SoundFill(es_buf,ES_FRAMES*2);
  OutU32(es_io+ES_SERIAL,0);		//DAC2 stopped while we set it up
  OutU32(es_io+ES_MEMPAGE,0x0C);
  OutU32(es_io+ES_DAC2_ADDR,es_buf);
  OutU32(es_io+ES_DAC2_SIZE,2*ES_FRAMES-1);
  OutU32(es_io+ES_DAC2_CNT,ES_FRAMES-1);
  OutU32(es_io+ES_SERIAL,0x0C);		//16 bits, stereo, loop, no interrupt
  es_task=Spawn(&EnsFeeder,NULL,"ES1370 feeder",,Fs);
  OutU32(es_io+ES_CTRL,InU32(es_io+ES_CTRL)|ES_CTRL_DAC2);	//Play
  return TRUE;
}

U0 EnsInit()
{
  CHwDriver *d=HwDriverAdd("ES1370",HW_BUS_PCI,&EnsProbe,0x1274,0x5000);
  d->snd_start=&EnsStart;
  d->snd_stop=&EnsStop;
}
EnsInit;
