U0 PortNop()
{//Innoculous (reads IRQ Mask) which should take fixed time
//because it's an ISA-bus standard.  It takes 1.0uS-2.0uS.
  InU8(0x21);
}

U16 EndianU16(U16 d)
{//Swap big<-->little endian.
  I64 res=0;
  res.u8[1]=d.u8[0];
  res.u8[0]=d.u8[1];
  return res;
}

U32 EndianU32(U32 d)
{//Swap big<-->little endian.
  I64 res=0;
  res.u8[3]=d.u8[0];
  res.u8[2]=d.u8[1];
  res.u8[1]=d.u8[2];
  res.u8[0]=d.u8[3];
  return res;
}

I64 EndianI64(I64 d)
{//Swap big<-->little endian.
  U64 res;
  res.u8[7]=d.u8[0];
  res.u8[6]=d.u8[1];
  res.u8[5]=d.u8[2];
  res.u8[4]=d.u8[3];
  res.u8[3]=d.u8[4];
  res.u8[2]=d.u8[5];
  res.u8[1]=d.u8[6];
  res.u8[0]=d.u8[7];
  return res;
}

I64 BCnt(I64 d)
{//Count set bits in I64.
  I64 res=0,i;
  for (i=0;i<8;i++)
    res+=set_bits_table[d.u8[i]];
  return res;
}

U0 IntCore0TimerHndlr(CTask *)
{//Called from $LK,"IntCore0TimerHndlr",A="FF:::/System/Kernel/KInts.HC,IntCore0TimerHndlr"$
  I64 i;
  if (mp_cnt>1)
    while (LBts(&sys_semas[SEMA_SYS_TIMER],0))
      PAUSE
  lock cnts.jiffies++;
  cnts.timer+=SYS_TIMER0_PERIOD+1;
  LBtr(&sys_semas[SEMA_SYS_TIMER],0);
  //Slow computers keep the picture. 30 s without any output means start-up is stuck.
  if (boot_screen[0] && cnts.jiffies>=boot_progress+30*JIFFY_FREQ) BootReveal;
  BootBarTick;
  for (i=1;i<mp_cnt;i++)
    MPInt(I_TIMER,i);
  if (timer_tsc_hz) *(dev.uncached_alias+LAPIC_EOI)(U32 *)=0;
  else OutU8(0x20,0x20); //Acknowledge PIC Interrupt
}

I64 SysTimerRead()
{//System timer count with overflow already handled.
//The timer starts a new round and asks for its interrupt, which counts the round. While that is still waiting,
//because interrupts are off here, the round isn't counted yet: without the check below the time went back by a
//thousandth of a second (seen on the HP). Another core can also read between the two: it gets the last time again.
  static I64 last=0;
  I64 i,res;
  if (timer_tsc_hz) {//In two steps, or it would be too large after some days
    i=GetTSC-timer_tsc_0;
    return (i/timer_tsc_hz)*SYS_TIMER_FREQ+((i%timer_tsc_hz)*SYS_TIMER_FREQ)/timer_tsc_hz;
  }
  PUSHFD
  CLI
  if (mp_cnt>1)
    while (LBts(&sys_semas[SEMA_SYS_TIMER],0))
      PAUSE
  OutU8(0x43,0); //Latch Timer0
  i=InU8(0x40)+InU8(0x40)<<8;
  res=cnts.timer+SYS_TIMER0_PERIOD-i;
  if (i>SYS_TIMER0_PERIOD/2) {	//Early in a round
    OutU8(0x20,0x0A);		//Port 0x20 shows the waiting interrupts
    if (InU8(0x20)&1) res+=SYS_TIMER0_PERIOD+1;
  }
  if (last-2*SYS_TIMER0_PERIOD<res<last) res=last;
  last=res;
  LBtr(&sys_semas[SEMA_SYS_TIMER],0);
  POPFD
  return res;
}

U32 *hpet_cnt=NULL;	//A test can put its own counter here. Else the chip's

I64 HPET()
{//Get high precision event timer.
//Read in halves. Chips may split a read of all 64 bits, and the lower half starts again every 172 s (at
//25 MHz): a read at that moment was 172 s wrong. So the upper half is read before and after, and close to that
//moment, where the chip itself may not have passed on the carry yet, it is read again. No lock: also good in
//interrupts and on all processors. A counter that stands still can't hold it here.
  U32 *c=hpet_cnt;
  I64 hi,lo,hi2,i;
  if (!c) c=dev.uncached_alias+HPET_MAIN_CNT;
  hi=c[1];
  for (i=0;i<1000;i++) {
    lo=c[0];
    hi2=c[1];
    if (hi==hi2 && 32<=lo<0xFFFFFFE0) return hi<<32|lo;
    hi=hi2;
  }
  return hi<<32|lo;
}

I64 hpet_off=0;	//Where the HPET stood at tick 0, by the last reading that was believed

I64 HPETSure()
{//HPET for whoever keeps the time: one wrong reading isn't believed. The ticks are the witness: a reading may be up to
//1/16 s away from where they say it is. If it is further, it is read again, up to 8 times in all. When none fits, the ticks
//are wrong: there are none while interrupts are off, and a virtual machine that stood still loses some. Then
//two readings that agree are believed, and the ticks are counted from there. One number is kept, written in one
//piece, so no lock: also good in interrupts and on all processors. A stale one only costs a few readings.
  I64 i,t=0,last,off,past,f=cnts.HPET_freq;
  Bool agree=FALSE;
  for (i=0;i<8 || !agree && i<1000;i++) {
    last=t;
    t=HPET;
    off=t-cnts.jiffies*f/JIFFY_FREQ;
    past=off-hpet_off;
    if (i<8 && -f/16<past<f/16) {
      if (AbsI64(past)>f/500) hpet_off=off;	//Follow slowly: the ticks aren't exactly as long as they should be
      return t;
    }
    agree=i && 0<=t-last<f/100;
  }
  hpet_off=off;
  return t;
}

I64 TimeCal()
{
  static I64 time_stamp_start=0,timer_start=0,HPET_start=0;
  I64 i;
  if (time_stamp_start) {
    PUSHFD
    CLI
    if (HPET_start) {
      cnts.time_stamp_freq=cnts.HPET_freq*(GetTSC-time_stamp_start);
      i=HPETSure-HPET_start;
    } else {
      cnts.time_stamp_freq=SYS_TIMER_FREQ*(GetTSC-time_stamp_start);
      i=SysTimerRead-timer_start;
    }
    if (!i)
      AdamErr("Timer Cal Error");
    else {
      cnts.time_stamp_freq/=i;
      cnts.time_stamp_kHz_freq=cnts.time_stamp_freq/1000;
      cnts.time_stamp_calibrated=TRUE;
    }
    POPFD
  }
  PUSHFD
  CLI
  if (cnts.HPET_freq) {
    timer_start=0;
    HPET_start=HPETSure;
  } else {
    timer_start=SysTimerRead;
    HPET_start=0;
  }
  time_stamp_start=GetTSC;
  POPFD
  return cnts.time_stamp_freq;
}

F64 tS()
{//Time since boot in seconds as a float.
  if (cnts.HPET_freq)
    return ToF64(HPETSure-cnts.HPET_initial)/cnts.HPET_freq;
  else
    return SysTimerRead/ToF64(SYS_TIMER_FREQ);
}

Bool Blink(F64 Hz=2.5)
{//Return TRUE, then FALSE, then TRUE at given frequency.
  if (!Hz) return 0;
  return ToI64(cnts.jiffies*2*Hz/JIFFY_FREQ)&1;
}

U0 Busy(I64 æS)
{//Loosely timed, but not shorter. It adds up the steps from one reading to the next. With an end worked out once, one
//wrong reading made it wait for 43 s, or not at all. A step back, or over 10 ms at once, isn't counted: it was
//a wrong reading, or this processor stood still, and then the wait gets a little longer. (After 1000 of them they
//count, so that this ends on any computer.) No lock: also good in interrupts and on all processors.
  I64 i,last,step,left,odd=0;
  if (cnts.HPET_freq) {
    left=cnts.HPET_freq*æS/1000000;
    last=HPET;
    while (left>0) {
      i=HPET;
      step=i-last;
      last=i;
      if (step>cnts.HPET_freq/100 && odd<1000) odd++;
      else if (step>0) left-=step;
    }
  } else
    for (i=0;i<æS;i++)
      PortNop;
}

U0 SleepUntil(I64 wake_jiffy)
{//Not for power-saving.  It is to make a program pause without hogging the CPU.
  Bool old_idle=LBts(&Fs->task_flags,TASKf_IDLE);
  Fs->wake_jiffy=wake_jiffy;
  Yield;
  LBEqu(&Fs->task_flags,TASKf_IDLE,old_idle);
}

U0 Sleep(I64 mS)
{//Not for power-saving.  It is to make a program pause without hogging the CPU.
  if (!mS)
    Yield;
  else
    SleepUntil(cnts.jiffies+mS*JIFFY_FREQ/1000);
}

F64 Ona2Freq(I8 ona)
{//Ona to freq. Ona=60 is 440.0Hz.
  if (!ona)
    return 0;
  else
    return 440.0/32*2.0`(ona/12.0);
}

I8 Freq2Ona(F64 freq)
{//Freq to Ona. 440.0Hz is Ona=60.
  if (freq>0)
    return ClampI64(12*Log2(32.0/440.0*freq),1,I8_MAX);
  else
    return 0;
}

U0 Snd(I8 ona=0)
{//Play ona, a piano key num. 0 means rest.
  I64 period;
  CSndData *d;
  if (!Bt(&sys_semas[SEMA_MUTE],0) &&
	!LBts(&sys_semas[SEMA_SND],0)) { //Mutex. Just throw-out if in use
    if (!ona) {
      scrncast.ona=ona;
      OutU8(0x61,InU8(0x61)&~3);
    } else if (ona!=scrncast.ona) {
      scrncast.ona=ona;
      period=ClampI64(SYS_TIMER_FREQ/Ona2Freq(ona),1,U16_MAX);
      OutU8(0x43,0xB6);
      OutU8(0x42,period);
      OutU8(0x42,period.u8[1]);
      OutU8(0x61,3|InU8(0x61));
    }
    if (!IsDbgMode && scrncast.record) {
      d=ACAlloc(sizeof(CSndData));
      d->ona=ona;
      d->tS=tS;
      QueIns(d,scrncast.snd_head.last);
    }
    LBtr(&sys_semas[SEMA_SND],0);
  }
}

Bool ScrnCast(Bool val=ON,Bool just_audio=FALSE,U8 *print_fmt="B:/Temp/%X.GR")
{//WinMgr saves GR files to a dir.
  Bool old_val;
  scrncast.just_audio=just_audio;
  if (val) {
    if (!(old_val=LBtr(&scrncast.record,0))) {
      Free(scrncast.print_fmt);
      scrncast.print_fmt=AStrNew(print_fmt);
      scrncast.t0_now=Now;
      scrncast.snd_head.tS=scrncast.t0_tS=tS;
      scrncast.snd_head.ona=scrncast.ona;
      LBts(&scrncast.record,0);
    }
  } else
    old_val=LBtr(&scrncast.record,0);
  Snd;
  return old_val;
}

U0 SndRst()
{//Fix stuck sound.
  if (Bt(&sys_semas[SEMA_SND],0)) {
    Sleep(1);
    if (Bt(&sys_semas[SEMA_SND],0)) {
      Sleep(1);
      LBtr(&sys_semas[SEMA_SND],0);
    }
  }
  Snd;
}

U0 Beep(I8 ona=62,Bool busy=FALSE)
{//Make beep at given ona freq.
  Snd(ona);
  if (busy)
    Busy(500000);
  else
    Sleep(500);
  Snd;
  if (busy)
    Busy(200000);
  else
    Sleep(200);
}

Bool Mute(Bool val)
{//Turn-off sound.
  Bool res;
  if (val) {
    PUSHFD
    CLI
    Snd;
    res=LBts(&sys_semas[SEMA_MUTE],0);
    POPFD
  } else
    res=LBtr(&sys_semas[SEMA_MUTE],0);
  return res;
}

Bool IsMute()
{//Return is-mute flag.
  return Bt(&sys_semas[SEMA_MUTE],0);
}

Bool Silent(Bool val=ON)
{//Turn-off StdOut console text. (Not sound.)
  return LBEqu(&Fs->display_flags,DISPLAYf_SILENT,val);
}

Bool IsSilent()
{//Return StdOut turned-off?
  return Bt(&Fs->display_flags,DISPLAYf_SILENT);
}

Bool SysDbg(Bool val)
{//Set SysDbg bit you can use while debugging.
  return LBEqu(&sys_semas[SEMA_DEBUG],0,val);
}

Bool IsSysDbg()
{//Return SysDbg bit.
  return Bt(&sys_semas[SEMA_DEBUG],0);
}

Bool Raw(Bool val)
{//Set to direct scrn, BLACK & WHITE, non-windowed output mode.
  if (!val)
    VGAFlush;
  return !LBEqu(&Fs->display_flags,DISPLAYf_NOT_RAW,!val);
}

Bool IsRaw()
{//Are we in BLACK & WHITE raw scrn mode?
  return !Bt(&Fs->display_flags,DISPLAYf_NOT_RAW);
}

Bool SingleUser(Bool val)
{//Set single-user mode.
  return LBEqu(&sys_semas[SEMA_SINGLE_USER],0,val);
}

Bool IsSingleUser()
{//Return single-user mode.
  return Bt(&sys_semas[SEMA_SINGLE_USER],0);
}

Bool DbgMode(Bool val)
{//Set dbg-mode.
  return LBEqu(&sys_semas[SEMA_DBG_MODE],0,val);
}

Bool IsDbgMode()
{//Return dbg-mode.
  return Bt(&sys_semas[SEMA_DBG_MODE],0);
}

U0 ProgressBarsRst(U8 *path=NULL)
{//Reset all progress bars to zero.
  CallExtStr("ProgressBarsRegTf",path);
  MemSet(sys_progresses,0,sizeof(sys_progresses));
}
