#help_index "Sound;Devices"
//VirtioSnd.HC - virtio sound, PCI 1AF4:1059: QEMU's "virtio-sound-pci". Virtio 1.0 over PCI
//memory (VirtioPci.HC).
//
//HOW IT WORKS: two queues are used: control (0) for setting up a stream, and send (2) for
//sound. The first output stream is set to 16-bit stereo at 44.1 kHz. Four blocks of sound
//are always queued; when the device has played one, a task refills it through Sound.HC's
//SoundFill and queues it again. Each block is three pieces: the stream number, the sound,
//and a status the device writes back. No interrupts. From the virtio 1.2 specification.
//
//SAFETY: the device writes only into the answers and statuses set up here; on stop it is
//reset, after which it may not touch memory.

#define VSN_FRAMES	1024	//Per block: 23 ms
#define VSN_BLK		(VSN_FRAMES*4)
#define VSN_NB		4	//Blocks queued
#define VSN_QN		16	//Queue size

class CVsnDesc
{
  I64	addr;
  U32	len;
  U16	flags,next;
};

CVio vsn_v;
MemSet(&vsn_v,0,sizeof(CVio));	//Globals aren't zeroed by themselves
U8 *vsn_mem=NULL;		//Control queue page, send queue page, then buffers
CVsnDesc *vsn_cdesc,*vsn_tdesc;
U16 *vsn_cavail,*vsn_cused,*vsn_tavail,*vsn_tused;
U8 *vsn_req,*vsn_resp,*vsn_pcm,*vsn_hdr,*vsn_stat;
I64 vsn_stream=0,vsn_cused_last=0,vsn_tused_last=0,vsn_blocks=0;
CTask *vsn_task=NULL;

Bool VsnCtl(I64 req_len,I64 resp_len)
{//Send the control request in vsn_req, wait for the answer in vsn_resp. TRUE if it says OK.
  I64 i;
  vsn_cdesc[0].addr=vsn_req;
  vsn_cdesc[0].len=req_len;
  vsn_cdesc[0].flags=1;			//Another piece follows
  vsn_cdesc[0].next=1;
  vsn_cdesc[1].addr=vsn_resp;
  vsn_cdesc[1].len=resp_len;
  vsn_cdesc[1].flags=2;			//The device writes it
  *vsn_resp(U32 *)=0;
  vsn_cavail[2+vsn_cavail[1]%VSN_QN]=0;
  vsn_cavail[1]=vsn_cavail[1]+1;
  VioNotify(&vsn_v,0);
  for (i=0;i<1000 && vsn_cused[1]==vsn_cused_last;i++)
    Sleep(1);
  if (vsn_cused[1]==vsn_cused_last)
    return FALSE;
  vsn_cused_last=vsn_cused[1];
  return *vsn_resp(U32 *)==0x8000;	//VIRTIO_SND_S_OK
}

Bool VsnPcm(I64 code)
{//A request about our stream that has no more to it than its code.
  *vsn_req(U32 *)=code;
  *(vsn_req+4)(U32 *)=vsn_stream;
  return VsnCtl(8,4);
}

U0 VsnQueue(I64 b)
{//Queue block b: its three pieces are descriptors 3b, 3b+1, 3b+2.
  vsn_tavail[2+vsn_tavail[1]%VSN_QN]=3*b;
  vsn_tavail[1]=vsn_tavail[1]+1;
}

U0 VsnFeeder(I64)
{//Refill each block the device has finished playing.
  I64 id,err[2];
  Bool any;
  err[0]=err[1]=0;
  while (TRUE) {
    try
      while (TRUE) {
	any=FALSE;
	while (vsn_tused[1]!=vsn_tused_last) {
	  id=*(vsn_tused(U8 *)+4+8*(vsn_tused_last%VSN_QN))(U32 *);
	  if (id<3*VSN_NB && !(id%3)) {
	    SoundFill(vsn_pcm+id/3*VSN_BLK,VSN_FRAMES);
	    vsn_tused_last=(vsn_tused_last+1)&0xFFFF;	//Only now: after an exception this block comes again. Lost, it would be missing for good
	    VsnQueue(id/3);
	    vsn_blocks++;
	    any=TRUE;
	  } else
	    vsn_tused_last=(vsn_tused_last+1)&0xFFFF;
	}
	if (any)
	  VioNotify(&vsn_v,2);
	Sleep(5);
      }
    catch
      GoesOn("Sound",err);
    Sleep(1000);
  }
}

Bool VsnProbe(CHwDev *hw)
{
  CVio v;
  if (!VioCaps(hw,&v))
    return FALSE;
  StrPrint(hw->note,"%d stream(s)",*(v.devcfg+4)(U32 *));
  return TRUE;
}

U0 VsnStop(CHwDev *hw)
{
  no_warn hw;
  if (vsn_task) {
    Kill(vsn_task);
    vsn_task=NULL;
  }
  if (vsn_v.common)
    VioStatus(&vsn_v,0);		//Reset: the device lets go of our memory
}

Bool VsnStart(CHwDev *hw)
{
  I64 i,n;
  U8 *m;
  VsnStop(hw);
  if (!VioCaps(hw,&vsn_v) || !VioStart(hw,&vsn_v))
    return FALSE;
  if (!vsn_mem)				//Below 2 GB: the device can reach it
    vsn_mem=CAllocAligned(4*4096+VSN_NB*VSN_BLK,4096,adam_task->code_heap);
  m=vsn_mem;
  MemSet(m,0,4*4096);
  vsn_cdesc=m;
  vsn_cavail=m+1024;
  vsn_cused=m+2048;
  vsn_tdesc=m+4096;
  vsn_tavail=m+4096+1024;
  vsn_tused=m+4096+2048;
  vsn_req=m+8192;
  vsn_resp=m+8192+1024;
  vsn_hdr=m+12288;			//Stream number, read by the device for each block
  vsn_stat=m+12288+64;			//Statuses, 8 bytes for each block
  vsn_pcm=m+16384;
  vsn_cused_last=vsn_tused_last=0;
  if (!VioQueue(&vsn_v,0,VSN_QN,vsn_cdesc,vsn_cavail,vsn_cused) ||
	!VioQueue(&vsn_v,2,VSN_QN,vsn_tdesc,vsn_tavail,vsn_tused)) {
    VioStatus(&vsn_v,0);
    return FALSE;
  }
  VioStatus(&vsn_v,15);			//DRIVER_OK
  //Find the first output stream: PCM_INFO for up to 8 streams, 32 bytes each
  n=*(vsn_v.devcfg+4)(U32 *);
  if (n>8) n=8;
  vsn_stream=-1;
  *vsn_req(U32 *)=0x0100;
  *(vsn_req+4)(U32 *)=0;		//First stream
  *(vsn_req+8)(U32 *)=n;		//How many
  *(vsn_req+12)(U32 *)=32;		//Size of each answer
  if (n && VsnCtl(16,4+32*n))
    for (i=0;i<n && vsn_stream<0;i++)
      if (!*(vsn_resp+4+32*i+24)(U8 *))	//Direction 0: output
	vsn_stream=i;
  if (vsn_stream<0) {
    VioStatus(&vsn_v,0);
    return FALSE;
  }
  //SET_PARAMS: 16-bit (format 5), stereo, 44.1 kHz (rate 6)
  MemSet(vsn_req,0,32);
  *vsn_req(U32 *)=0x0101;
  *(vsn_req+4)(U32 *)=vsn_stream;
  *(vsn_req+8)(U32 *)=VSN_NB*VSN_BLK;
  *(vsn_req+12)(U32 *)=VSN_BLK;
  *(vsn_req+20)(U8 *)=2;
  *(vsn_req+21)(U8 *)=5;
  *(vsn_req+22)(U8 *)=6;
  if (!VsnCtl(24,4) || !VsnPcm(0x0102)) {	//...and PREPARE
    VioStatus(&vsn_v,0);
    return FALSE;
  }
  *vsn_hdr(U32 *)=vsn_stream;
  for (i=0;i<VSN_NB;i++) {
    vsn_tdesc[3*i].addr=vsn_hdr;
    vsn_tdesc[3*i].len=4;
    vsn_tdesc[3*i].flags=1;
    vsn_tdesc[3*i].next=3*i+1;
    vsn_tdesc[3*i+1].addr=vsn_pcm+i*VSN_BLK;
    vsn_tdesc[3*i+1].len=VSN_BLK;
    vsn_tdesc[3*i+1].flags=1;
    vsn_tdesc[3*i+1].next=3*i+2;
    vsn_tdesc[3*i+2].addr=vsn_stat+8*i;
    vsn_tdesc[3*i+2].len=8;
    vsn_tdesc[3*i+2].flags=2;
    SoundFill(vsn_pcm+i*VSN_BLK,VSN_FRAMES);
    VsnQueue(i);
  }
  VioNotify(&vsn_v,2);
  if (!VsnPcm(0x0104)) {		//START
    VioStatus(&vsn_v,0);
    return FALSE;
  }
  vsn_task=Spawn(&VsnFeeder,NULL,"virtio sound feeder",,Fs);
  return TRUE;
}

U0 VirtioSndInit()
{
  CHwDriver *d=HwDriverAdd("VirtioSnd",HW_BUS_PCI,&VsnProbe,0x1AF4,0x1059);
  d->snd_start=&VsnStart;
  d->snd_stop=&VsnStop;
}
VirtioSndInit;
