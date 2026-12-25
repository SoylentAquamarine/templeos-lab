#help_index "Sound;Devices"
//Sound for any card: a small mixer, and a few functions for programs to call.
//A card's driver calls HwSndFill() from its interrupt whenever it needs more samples.
//Everything in HwSndFill() is integer math, because interrupts don't save the FPU.

#define HS_RATE		44100
#define HS_VOICES	8

#define HS_OFF		0
#define HS_SINE		1
#define HS_SQUARE	2
#define HS_PCM		3	//Recorded sound: signed 16-bit, stereo, HS_RATE

public class CHwVoice
{
  I64	type,
	phase,step,	//Position in a wave, as a 32-bit fraction
	vol;		//0-256
  I16	*pcm;
  I64	pos,frames;
  Bool	loop;
};

CHwVoice hw_voices[HS_VOICES];
I16 hw_sine[1024];
CHwDev *hw_snd_dev=NULL;
public I64 hw_snd_blks=0; //Blocks sent to the card so far

U0 HwSndFill(I16 *dst,I64 frames)
{//Mix all voices into dst. Called from interrupts.
  I64 i,l,r,s;
  CHwVoice *v;
  while (frames--) {
    l=r=0;
    v=hw_voices;
    for (i=0;i<HS_VOICES;i++,v++) {
      if (v->type==HS_PCM) {
	l+=(v->pcm[v->pos*2]*v->vol)>>8;
	r+=(v->pcm[v->pos*2+1]*v->vol)>>8;
	if (++v->pos>=v->frames) {
	  v->pos=0;
	  if (!v->loop)
	    v->type=HS_OFF;
	}
      } else if (v->type) {
	if (v->type==HS_SINE)
	  s=hw_sine[v->phase>>22];
	else if (v->phase&0x80000000)
	  s=-32767;
	else
	  s=32767;
	s=(s*v->vol)>>8; //In HolyC >> comes before *
	l+=s;
	r+=s;
	v->phase=(v->phase+v->step)&0xFFFFFFFF;
      }
    }
    *dst++=ClampI64(l,-32768,32767);
    *dst++=ClampI64(r,-32768,32767);
  }
  hw_snd_blks++;
}

I64 HwVoiceFree()
{
  I64 i;
  for (i=0;i<HS_VOICES;i++)
    if (!hw_voices[i].type)
      return i;
  return -1;
}

public I64 HwTone(F64 freq,I64 type=HS_SINE,I64 vol=64)
{//Start a tone. Returns its voice number for HwToneOff(), or -1 if all are busy.
  I64 i=HwVoiceFree;
  CHwVoice *v;
  if (i>=0) {
    v=&hw_voices[i];
    v->phase=0;
    v->step=freq*4294967296.0/HS_RATE;
    v->vol=vol;
    v->type=type; //Last, because the interrupt looks at it
  }
  return i;
}

public I64 HwPlay(I16 *pcm,I64 frames,Bool loop=FALSE,I64 vol=256)
{//Play a recorded sound. Keep pcm in memory until it ends.
  I64 i=HwVoiceFree;
  CHwVoice *v;
  if (i>=0 && frames>0) {
    v=&hw_voices[i];
    v->pcm=pcm;
    v->pos=0;
    v->frames=frames;
    v->loop=loop;
    v->vol=vol;
    v->type=HS_PCM;
  }
  return i;
}

public U0 HwToneOff(I64 voice=-1)
{//Stop one voice, or all of them.
  I64 i;
  if (voice<0)
    for (i=0;i<HS_VOICES;i++)
      hw_voices[i].type=HS_OFF;
  else if (voice<HS_VOICES)
    hw_voices[voice].type=HS_OFF;
}

public U0 HwSndStop()
{
  HwToneOff;
  if (hw_snd_dev) {
    (*hw_snd_dev->driver->snd_stop)(hw_snd_dev);
    hw_snd_dev=NULL;
  }
}

public Bool HwSndStart()
{//Start the first sound card that has a driver.
  CHwDev *hw=hw_dev_head.next;
  HwSndStop;
  while (hw!=&hw_dev_head) {
    if (hw->driver && hw->driver->snd_start && (*hw->driver->snd_start)(hw)) {
      hw_snd_dev=hw;
      return TRUE;
    }
    hw=hw->next;
  }
  return FALSE;
}

U0 HwSndInit()
{
  I64 i;
  for (i=0;i<1024;i++)
    hw_sine[i]=32767.0*Sin(2*pi*i/1024);
  MemSet(hw_voices,0,sizeof(hw_voices));
}
HwSndInit;
