#help_index "Devices;Sound"
//HDA.HC - Intel High Definition Audio, in every PC since about 2005 and in VirtualBox (ICH6,
//8086:2668) and QEMU (intel-hda). 16-bit stereo output at SND_RATE, through Sound.HC.
//
//HOW IT WORKS: the controller talks to one or more codec chips over a link. Commands go
//through a ring in memory (CORB), answers come back in another (RIRB). A codec is a graph
//of "widgets": converters (DAC), mixers, selectors and pins (the sockets). We find an output
//pin, follow its connections back to a DAC, unmute everything on the way, and give the DAC
//a stream number. The controller then plays our buffer to that stream by itself.
//
//We use no interrupts: a small task watches the play position, and keeps the buffer filled in
//small parts some way ahead of it. Register names are from
//Intel's "High Definition Audio Specification" rev 1.0a.

#define HDA_GCAP	0x00
#define HDA_GCTL	0x08	//Bit 0: out of reset
#define HDA_STATESTS	0x0E	//Codecs that answered
#define HDA_CORBLBASE	0x40
#define HDA_CORBUBASE	0x44
#define HDA_CORBWP	0x48
#define HDA_CORBRP	0x4A	//Bit 15: reset the read pointer
#define HDA_CORBCTL	0x4C	//Bit 1: run
#define HDA_CORBSIZE	0x4E
#define HDA_RIRBLBASE	0x50
#define HDA_RIRBUBASE	0x54
#define HDA_RIRBWP	0x58	//Bit 15: reset
#define HDA_RINTCNT	0x5A
#define HDA_RIRBCTL	0x5C	//Bit 1: run
#define HDA_RIRBSTS	0x5D	//Write 5 to clear
#define HDA_RIRBSIZE	0x5E
//Stream descriptor registers, from the stream's base
#define SD_CTL		0x00	//Bit 0 reset, bit 1 run, bits 20-23 stream number
#define SD_STS		0x03
#define SD_LPIB		0x04	//Play position in bytes
#define SD_CBL		0x08	//Buffer length in bytes
#define SD_LVI		0x0C	//Last entry of the buffer list
#define SD_FMT		0x12
#define SD_BDPL		0x18
#define SD_BDPU		0x1C

#define HDA_STREAM	1	//Our stream number, 1-15
#define HDA_RING		16384	//Frames in the buffer, a power of two: 372 ms
#define HDA_PIECES	32	//The card's list names it in so many pieces, of 12 ms. VirtualBox steps its place from piece to piece:
//with 2 pieces it stepped 4096 frames, more than HdaStep believes, and nothing was heard
#define HDA_PART		256	//It is filled in parts of 6 ms
#define HDA_AHEAD	4096	//So far ahead of the card, up to one part more: 93 to 99 ms. What a program plays is heard so much later
#define HDA_AHEAD_MAX	6144
#define HDA_ROUND	2048	//At most so many frames at a time: a program must get its turn to hand over more
#define HDA_SLACK	1024	//The card's place may be so much further than the clock says: it tells it in jumps
#define HDA_GUARD	512	//New sound goes in at least so far behind the place: the card may be further than it says
#define HDA_CLEAR	4096	//Played sound is cleared so much later: the place may be wrong by up to HDA_SLACK and hda_behind
#define HDA_STILL	(SND_RATE/4)	//No step for so long: the place says nothing any more
#define HDA_FMT		0x4011	//44.1 kHz, 16 bits, 2 channels

class CHdaBdl
{//Buffer list entry
  I64	addr;
  U32	len,ioc;
};

I64 hda_phys=0;	//Where hda_mmio really is
U8 *hda_mmio=NULL,*hda_sd=NULL,*hda_buf=NULL;
U32 *hda_corb=NULL;
I64 *hda_rirb=NULL;
CHdaBdl *hda_bdl=NULL;
I64 hda_rirb_rp,hda_cad,hda_dac,hda_pin;
CTask *hda_task=NULL;
I64 hda_ahead=HDA_AHEAD,
	hda_dry=0,	//So often nothing was left to play, because the feeder came too late
	hda_odd=0,	//Places that can't be, twice in a row
	hda_stalls=0,	//So often the place stood still
	hda_last,	//The last good place, in the buffer
	hda_played,	//The same, and not back to 0 at the buffer's end. The next two count with it
	hda_filled,hda_clear,	//Up to where sound was put in, and up to where it was cleared after it was played
	hda_tsc,	//When the place was read
	hda_behind,	//So many frames the card is behind the clock: it may make up for them
	hda_quiet;	//Frames of time since its last step
Bool hda_still;		//The place stands still, and the buffer is silent
U8 hda_diag[128];

U32 HdaRd32(I64 r) {return *(hda_mmio+r)(U32 *);}
U16 HdaRd16(I64 r) {return *(hda_mmio+r)(U16 *);}
U8  HdaRd8 (I64 r) {return *(hda_mmio+r)(U8 *);}
U0 HdaWr32(I64 r,I64 v) {*(hda_mmio+r)(U32 *)=v;}
U0 HdaWr16(I64 r,I64 v) {*(hda_mmio+r)(U16 *)=v;}
U0 HdaWr8 (I64 r,I64 v) {*(hda_mmio+r)(U8 *)=v;}

U0 HdaFlush(U8 *a,I64 n)
{//Push memory that the controller reads out of the processor's cache. Some controllers read past
//the cache: they would find old memory there, not what we wrote (see also RTL8168.HC).
  I64 i;
  for (i=a(I64)&~63;i<a(I64)+n;i+=64)
    CLFlush(i(U8 *));
}

U0 HdaCoherent(CHwDev *hw)
{//NVIDIA's controllers have switches in PCI configuration space for "look in the processor's cache
//too": 4E for all, 4D for input streams, 4C for output streams. Firmware may leave them off.
//44, bits 0-2: the traffic class, 0 for ordinary memory traffic.
  if (hw->vendor==0x10DE) {
    PCIWriteU8(hw->bus,hw->dev,hw->fun,0x44,PCIReadU8(hw->bus,hw->dev,hw->fun,0x44)&~7);
    PCIWriteU8(hw->bus,hw->dev,hw->fun,0x4E,PCIReadU8(hw->bus,hw->dev,hw->fun,0x4E)|0xF);
    PCIWriteU8(hw->bus,hw->dev,hw->fun,0x4D,PCIReadU8(hw->bus,hw->dev,hw->fun,0x4D)|1);
    PCIWriteU8(hw->bus,hw->dev,hw->fun,0x4C,PCIReadU8(hw->bus,hw->dev,hw->fun,0x4C)|1);
  }
}

I64 HdaCmd(I64 nid,I64 verb,I64 payload)
{//Send one command to the codec and wait for its answer. -1 if none comes.
//Verbs below 0x10 are 4-bit verbs with a 16-bit payload, the rest 12-bit with 8 bits.
  I64 c,wp,i;
  if (verb<0x10)
    c=(hda_cad<<28)|(nid<<20)|(verb<<16)|(payload&0xFFFF);
  else
    c=(hda_cad<<28)|(nid<<20)|(verb<<8)|(payload&0xFF);
  wp=(HdaRd16(HDA_CORBWP)+1)&0xFF;
  hda_corb[wp]=c;
  HdaWr16(HDA_CORBWP,wp);
  for (i=0;i<1000;i++) {
    if ((HdaRd16(HDA_RIRBWP)&0xFF)!=hda_rirb_rp) {
      hda_rirb_rp=(hda_rirb_rp+1)&0xFF;
      HdaWr8(HDA_RIRBSTS,5);		//Seen. QEMU's card takes no more commands until then
      return hda_rirb[hda_rirb_rp]&0xFFFFFFFF;
    }
    Busy(10);
  }
  return -1;
}

I64 HdaParam(I64 nid,I64 p) {return HdaCmd(nid,0xF00,p);}

I64 HdaWidgetType(I64 nid) {return (HdaParam(nid,9)>>20)&0xF;}

U0 HdaUnmute(I64 nid)
{//Output and input amplifiers on, both sides, at their 0 dB step (or the loudest).
  I64 cap=HdaParam(nid,0x12),g=(cap>>8)&0x7F;
  if (!g)
    g=cap&0x7F;
  HdaCmd(nid,0x3,0xB000|g);		//Output amp, left and right
  cap=HdaParam(nid,0xD);
  g=(cap>>8)&0x7F;
  if (!g)
    g=cap&0x7F;
  HdaCmd(nid,0x3,0x7000|g);		//Input amp 0, left and right
}

I64 HdaConn(I64 nid,I64 i)
{//The i-th node this widget takes its input from. Short form (4 per answer) only.
  I64 r=HdaCmd(nid,0xF02,i&~3);
  if ((HdaParam(nid,0xE)&0x80))
    return -1;				//Long form: not used by the codecs we know
  return (r>>((i&3)*8))&0xFF;
}

I64 HdaPath(I64 nid,I64 depth)
{//Follow nid's inputs back to a DAC, choosing and unmuting on the way. Returns the DAC or 0.
  I64 t=HdaWidgetType(nid),n,i,c,d;
  if (!t) {				//An output converter: found
    HdaCmd(nid,0x705,0);		//Power on
    return nid;
  }
  if (depth>4)
    return 0;
  n=HdaParam(nid,0xE)&0x7F;
  for (i=0;i<n;i++) {
    c=HdaConn(nid,i);
    if (c>0) {
      d=HdaPath(c,depth+1);
      if (d) {
        HdaCmd(nid,0x705,0);
        if (t!=2)			//Mixers take every input; others are told which
          HdaCmd(nid,0x701,i);
        HdaUnmute(nid);
        return d;
      }
    }
  }
  return 0;
}

Bool HdaCodec()
{//Find the audio function group, an output pin, and a DAC behind it.
  I64 r,afg=0,start,n,i,w,cfg,dev,best=-1,best_dev=99;
  r=HdaParam(0,4);
  start=(r>>16)&0xFF;
  n=r&0xFF;
  for (i=start;i<start+n && !afg;i++)
    if ((HdaParam(i,5)&0xFF)==1)
      afg=i;
  if (!afg) {
    StrCpy(hda_diag,"no audio function group");
    return FALSE;
  }
  HdaCmd(afg,0x705,0);			//Power on
  r=HdaParam(afg,4);
  start=(r>>16)&0xFF;
  n=r&0xFF;
  for (w=start;w<start+n;w++)		//The best output pin: line out, then speaker, then headphone
    if (HdaWidgetType(w)==4 && (HdaParam(w,0xC)&0x10)) {
      cfg=HdaCmd(w,0xF1C,0);
      dev=(cfg>>20)&0xF;
      if (((cfg>>30)&3)!=1 && dev<=2 && dev<best_dev) {	//Connected, and an output device
        best=w;
        best_dev=dev;
      }
    }
  if (best<0) {
    StrCpy(hda_diag,"no output pin");
    return FALSE;
  }
  hda_pin=best;
  hda_dac=HdaPath(hda_pin,0);
  if (!hda_dac) {
    StrPrint(hda_diag,"no DAC behind pin %d",hda_pin);
    return FALSE;
  }
  r=0x40;				//Output on
  if (best_dev==2)
    r|=0x80;				//Headphone amplifier
  HdaCmd(hda_pin,0x707,r);
  HdaCmd(hda_pin,0x70C,2);		//External amplifier on, where there is one
  HdaUnmute(hda_dac);
  HdaCmd(hda_dac,0x2,HDA_FMT);
  HdaCmd(hda_dac,0x706,HDA_STREAM<<4);	//Stream, channel 0
  if (HdaParam(0,0)==0x10134206) {	//Cirrus CS4206, in Macs: its GPIO pins 1 (headphones) and
    HdaCmd(afg,0x716,0xA);		//3 (speakers) switch the amplifiers. Use them, as outputs, on
    HdaCmd(afg,0x717,0xA);
    HdaCmd(afg,0x715,0xA);
  }
  StrPrint(hda_diag,"codec %d, pin %d (device %d), DAC %d",hda_cad,hda_pin,best_dev,hda_dac);
  return TRUE;
}

U0 HdaPut(I64 at,Bool fill)
{//One part of the buffer: the next sound, or silence
  U8 *d=hda_buf+(at&(HDA_RING-1))*4;
  if (fill) SoundFill(d,HDA_PART);
  else MemSet(d,0,HDA_PART*4);
  HdaFlush(d,HDA_PART*4);
}

I64 HdaPlace()
{
  return *(hda_sd+SD_LPIB)(U32 *)/4;
}

I64 (*hda_place)()=&HdaPlace;	//A test puts one here that is wrong now and then

I64 HdaStep(I64 most)
{//How far the card went since the last good place. -1: nowhere that it can be. Cards now and then say a place a little
//before the last one, 0, or one beyond the end. Taken for a whole round, that threw away what was still to be played.
  I64 p=(*hda_place)(),n=-1;
  if (p==HDA_RING) p=0;
  if (0<=p<HDA_RING) {
    n=(p-hda_last)&(HDA_RING-1);
    if (n>most) n=-1;
  }
  return n;
}

U0 HdaSilence()
{
  I64 i;
  for (i=0;i<HDA_RING;i+=HDA_PART) HdaPut(i,FALSE);
}

U0 HdaAgain()
{//Nothing is left to play, or nobody knows where the card is. Silence, and new sound from a little behind its place,
//which is read after the clearing, until two that follow each other fit.
  I64 i;
  HdaSilence;
  for (i=0;i<4;i++) {
    hda_last=(*hda_place)()&(HDA_RING-1);
    if (HdaStep(HDA_PART)>=0) i=4;
  }
  hda_played=hda_clear=hda_last;
  hda_clear&=~(HDA_PART-1);
  hda_filled=(hda_played+HDA_GUARD+HDA_PART-1)&~(HDA_PART-1);
  hda_tsc=GetTSC;
  hda_behind=hda_quiet=0;
  hda_still=FALSE;
}

U0 HdaRound()
{
  I64 i,n,most,now=GetTSC,passed=(now-hda_tsc)*SND_RATE/cnts.time_stamp_freq;
  hda_tsc=now;
  hda_behind+=passed;
  most=hda_behind+HDA_SLACK;
  n=HdaStep(most);
  if (!(0<=n<=passed+HDA_PART)) n=HdaStep(most);	//Odd: ask again
  if (n<0) {
    hda_odd++;
    n=0;
  }
  hda_last=(hda_last+n)&(HDA_RING-1);
  hda_played+=n;
  hda_behind=ClampI64(hda_behind-n,0,HDA_CLEAR-HDA_SLACK-HDA_PART);
  hda_behind-=hda_behind>>8;	//Or a card with a slower clock could jump anywhere after an hour
  if (n) hda_quiet=0;
  else hda_quiet+=passed;
  if (hda_still) {	//The programs' sound waits until the card takes a step that can be
    if (n) HdaAgain;
    else {
      i=(*hda_place)();
      if (0<=i<HDA_RING) hda_last=i;
      hda_behind=0;
    }
  } else if (passed>HDA_STILL || hda_played>hda_filled) {	//This came too late
    hda_dry++;
    hda_ahead=MinI64(hda_ahead+1024,HDA_AHEAD_MAX);
    HdaAgain;
  } else if (hda_quiet>HDA_STILL) {	//If the card plays on all the same, it would play the same again and again
    hda_stalls++;
    hda_still=TRUE;
    HdaSilence;
  } else if (hda_filled<hda_played+HDA_GUARD) {	//Nearly too late. What is there stays, and a little silence comes after it:
//the card may be there already, and would miss the beginning of what is put in now
    hda_dry++;
    hda_ahead=MinI64(hda_ahead+1024,HDA_AHEAD_MAX);
    hda_filled=(hda_played+HDA_GUARD+HDA_PART-1)&~(HDA_PART-1);
  }
  if (!hda_still) {
    while (hda_clear+HDA_CLEAR<=hda_played) {
      HdaPut(hda_clear,FALSE);
      hda_clear+=HDA_PART;
    }
    for (n=0;n<HDA_ROUND && hda_filled<hda_played+hda_ahead;n+=HDA_PART) {
      HdaPut(hda_filled,TRUE);
      hda_filled+=HDA_PART;
    }
  }
}

U0 HdaFeeder(I64)
{//Keep the buffer filled hda_ahead frames before the card's place. Tasks don't interrupt each other, so one that works for
//long without a Yield holds this one up. What was played is cleared 93 ms later: if this comes too late there is a short
//silence, not old sound once more. Then it stays further ahead from there on, for slow computers. Held up for longer than
//about 270 ms, the card comes round to old sound all the same.
  I64 err[2];
  err[0]=err[1]=0;
  while (TRUE) {
    try
      while (TRUE) {
	HdaRound;
	Sleep(5);
      }
    catch
      GoesOn("Sound",err);
    Sleep(1000);
  }
}

Bool HdaProbe(CHwDev *hw)
{
  if (hw->bar[0]&1 || !(hw->bar[0]&0xFFFFFFF0))
    return FALSE;			//Not a memory range
  StrPrint(hw->note,"MMIO %08X",hw->bar[0]&0xFFFFFFF0);
  return TRUE;
}

U0 HdaStop(CHwDev *)
{
  I64 i;
  if (hda_task) {
    Kill(hda_task);
    hda_task=NULL;
  }
  if (hda_sd) {
    *(hda_sd+SD_CTL)(U8 *)=0;		//Stop the stream
    for (i=0;i<100 && *(hda_sd+SD_CTL)(U8 *)&2;i++)
      Sleep(1);
  }
}

Bool HdaStart(CHwDev *hw)
{
  I64 i,iss,codecs;
  i=hw->bar[0]&0xFFFFFFF0;
  if ((hw->bar[0]&6)==4)
    i|=hw->bar[1]<<32;			//64-bit range. Above 4 GB on newer Intel computers
  if (i!=hda_phys) {			//Each mapping takes its room for good
    hda_mmio=MmioMap(i,0x4000);
    hda_phys=i;
  }
  if (!hda_mmio) {
    StrCpy(hda_diag,"its registers can't be mapped");
    hda_phys=0;
    return FALSE;
  }
  PCIWriteU16(hw->bus,hw->dev,hw->fun,4,PCIReadU16(hw->bus,hw->dev,hw->fun,4)|6);
  HdaStop(hw);
  hda_sd=NULL;
  HdaCoherent(hw);
  //Reset the controller
  HdaWr32(HDA_GCTL,HdaRd32(HDA_GCTL)&~1);
  for (i=0;i<100 && HdaRd32(HDA_GCTL)&1;i++)
    Sleep(1);
  HdaWr32(HDA_GCTL,HdaRd32(HDA_GCTL)|1);
  for (i=0;i<100 && !(HdaRd32(HDA_GCTL)&1);i++)
    Sleep(1);
  if (i==100) {
    StrCpy(hda_diag,"controller stays in reset");
    return FALSE;
  }
  Sleep(10);				//Codecs announce themselves
  codecs=HdaRd16(HDA_STATESTS);
  if (!codecs) {
    StrCpy(hda_diag,"no codec");
    return FALSE;
  }
  for (hda_cad=0;!(codecs&(1<<hda_cad));hda_cad++);
  //Command rings, 256 entries each. Memory below 2 GB, as the controller needs.
  if (!hda_corb) {
    hda_corb=CAllocAligned(1024,128,adam_task->code_heap);
    hda_rirb=CAllocAligned(2048,128,adam_task->code_heap);
    hda_bdl=CAllocAligned(HDA_PIECES*sizeof(CHdaBdl),128,adam_task->code_heap);
    hda_buf=CAllocAligned(HDA_RING*4,128,adam_task->code_heap);
  }
  HdaWr8(HDA_CORBCTL,0);
  HdaWr8(HDA_RIRBCTL,0);
  Sleep(1);
  HdaWr32(HDA_CORBLBASE,hda_corb);
  HdaWr32(HDA_CORBUBASE,0);
  HdaWr8(HDA_CORBSIZE,2);
  HdaWr16(HDA_CORBRP,0x8000);		//Reset the read pointer
  for (i=0;i<100 && !(HdaRd16(HDA_CORBRP)&0x8000);i++)
    Sleep(1);
  HdaWr16(HDA_CORBRP,0);
  for (i=0;i<100 && HdaRd16(HDA_CORBRP)&0x8000;i++)
    Sleep(1);
  HdaWr16(HDA_CORBWP,0);
  HdaWr32(HDA_RIRBLBASE,hda_rirb);
  HdaWr32(HDA_RIRBUBASE,0);
  HdaWr8(HDA_RIRBSIZE,2);
  HdaWr16(HDA_RIRBWP,0x8000);
  HdaWr16(HDA_RINTCNT,1);
  hda_rirb_rp=0;
  HdaWr8(HDA_CORBCTL,2);
  HdaWr8(HDA_RIRBCTL,3);		//Run, and flag each answer. No interrupt comes: they are off in INTCTL
  if (!HdaCodec())
    return FALSE;
  //First output stream, after the input streams
  iss=(HdaRd16(HDA_GCAP)>>8)&0xF;
  hda_sd=hda_mmio+0x80+iss*0x20;
  *(hda_sd+SD_CTL)(U8 *)=1;		//Reset the stream
  for (i=0;i<100 && !(*(hda_sd+SD_CTL)(U8 *)&1);i++)
    Sleep(1);
  *(hda_sd+SD_CTL)(U8 *)=0;
  for (i=0;i<100 && *(hda_sd+SD_CTL)(U8 *)&1;i++)
    Sleep(1);
  for (i=0;i<HDA_PIECES;i++) {
    hda_bdl[i].addr=hda_buf+i*(HDA_RING*4/HDA_PIECES);	//In bytes
    hda_bdl[i].len=HDA_RING*4/HDA_PIECES;
    hda_bdl[i].ioc=0;
  }
  for (i=0;i<HDA_RING;i+=HDA_PART) HdaPut(i,i<HDA_AHEAD);	//Before Run: the controller reads the list at once
  hda_ahead=hda_filled=HDA_AHEAD;
  hda_played=hda_clear=hda_last=hda_behind=hda_quiet=0;
  hda_still=FALSE;
  hda_tsc=GetTSC;
  HdaFlush(hda_bdl,HDA_PIECES*sizeof(CHdaBdl));
  *(hda_sd+SD_BDPL)(U32 *)=hda_bdl;
  *(hda_sd+SD_BDPU)(U32 *)=0;
  *(hda_sd+SD_CBL)(U32 *)=HDA_RING*4;
  *(hda_sd+SD_LVI)(U16 *)=HDA_PIECES-1;
  *(hda_sd+SD_FMT)(U16 *)=HDA_FMT;
  *(hda_sd+SD_STS)(U8 *)=0x1C;		//Clear old status
  *(hda_sd+SD_CTL+2)(U8 *)=HDA_STREAM<<4;
  hda_task=Spawn(&HdaFeeder,NULL,"HDA feeder",,Fs);
  *(hda_sd+SD_CTL)(U8 *)=2;		//Run
  return TRUE;
}

U0 HdaInit()
{//Any maker, class 4 (multimedia), type 3 (HD Audio)
  CHwDriver *d=HwDriverAdd("HDA",HW_BUS_PCI,&HdaProbe,,,4,3);
  d->snd_start=&HdaStart;
  d->snd_stop=&HdaStop;
}
HdaInit;
