#help_index "Sound;Devices"
//Sound for any card: a small mixer, and a few functions for programs to call.
//A card's driver calls SoundFill() from its interrupt whenever it needs more samples.
//Everything in SoundFill() is integer math, because interrupts don't save the FPU.

#define SND_RATE		44100
#define SND_VOICES	8

#define SND_OFF		0
#define SND_SINE		1
#define SND_SQUARE	2
#define SND_PCM		3	//Recorded sound: signed 16-bit, stereo, SND_RATE

public class CSoundVoice
{
  I64	type,
	phase,step,	//Position in a wave, as a 32-bit fraction
	vol;		//0-256
  I16	*pcm;
  I64	pos,frames;
  Bool	loop;
};

CSoundVoice sound_voices[SND_VOICES];
I16 sound_sine[1024];
CHwDev *sound_dev=NULL;
public I64 sound_volume=100;	//0-100, for everything together. Set in SoundWin.HC.
public I64 sound_blks=0; //Blocks sent to the card so far

U0 SoundFill(I16 *dst,I64 frames)
{//Mix all voices into dst. Called from interrupts.
  I64 i,l,r,s;
  CSoundVoice *v;
  while (frames--) {
    l=r=0;
    v=sound_voices;
    for (i=0;i<SND_VOICES;i++,v++) {
      if (v->type==SND_PCM) {
	l+=(v->pcm[v->pos*2]*v->vol)>>8;
	r+=(v->pcm[v->pos*2+1]*v->vol)>>8;
	if (++v->pos>=v->frames) {
	  v->pos=0;
	  if (!v->loop)
	    v->type=SND_OFF;
	}
      } else if (v->type) {
	if (v->type==SND_SINE)
	  s=sound_sine[v->phase>>22];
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
    *dst++=ClampI64((l*sound_volume)/100,-32768,32767);
    *dst++=ClampI64((r*sound_volume)/100,-32768,32767);
  }
  sound_blks++;
}

I64 SoundVoiceFree()
{
  I64 i;
  for (i=0;i<SND_VOICES;i++)
    if (!sound_voices[i].type)
      return i;
  return -1;
}

public I64 SoundTone(F64 freq,I64 type=SND_SINE,I64 vol=64)
{//Start a tone. Returns its voice number for SoundOff(), or -1 if all are busy.
  I64 i=SoundVoiceFree;
  CSoundVoice *v;
  if (i>=0) {
    v=&sound_voices[i];
    v->phase=0;
    v->step=freq*4294967296.0/SND_RATE;
    v->vol=vol;
    v->type=type; //Last, because the interrupt looks at it
  }
  return i;
}

public I64 SoundPlay(I16 *pcm,I64 frames,Bool loop=FALSE,I64 vol=256)
{//Play a recorded sound. Keep pcm in memory until it ends.
  I64 i=SoundVoiceFree;
  CSoundVoice *v;
  if (i>=0 && frames>0) {
    v=&sound_voices[i];
    v->pcm=pcm;
    v->pos=0;
    v->frames=frames;
    v->loop=loop;
    v->vol=vol;
    v->type=SND_PCM;
  }
  return i;
}

public U0 SoundOff(I64 voice=-1)
{//Stop one voice, or all of them.
  I64 i;
  if (voice<0)
    for (i=0;i<SND_VOICES;i++)
      sound_voices[i].type=SND_OFF;
  else if (voice<SND_VOICES)
    sound_voices[voice].type=SND_OFF;
}

public U0 SoundStop()
{//Stop all sounds and the sound card.
  SoundOff;
  if (sound_dev) {
    (*sound_dev->driver->snd_stop)(sound_dev);
    sound_dev=NULL;
  }
}

public Bool SoundStart()
{//Start the first sound card that has a driver.
  CHwDev *hw=hw_dev_head.next;
  SoundStop;
  while (hw!=&hw_dev_head) {
    if (hw->driver && hw->driver->snd_start && (*hw->driver->snd_start)(hw)) {
      sound_dev=hw;
      return TRUE;
    }
    hw=hw->next;
  }
  return FALSE;
}

U0 SoundInit()
{
  I64 i;
  for (i=0;i<1024;i++)
    sound_sine[i]=32767.0*Sin(2*pi*i/1024);
  MemSet(sound_voices,0,sizeof(sound_voices));
}
SoundInit;
