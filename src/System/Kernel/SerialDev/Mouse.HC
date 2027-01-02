U0 GridInit()
{//Init mouse grid struct.
  ms_grid.x=ms_grid.y=ms_grid.z=8;
  ms_grid.x_offset=ms_grid.y_offset=ms_grid.z_offset=0;
  ms_grid.x_speed =ms_grid.y_speed =ms_grid.z_speed =1;
  ms_grid.show=ms_grid.snap=ms_grid.coord=FALSE;
}

U0 MsUpdate(I64 x,I64 y,I64 z,Bool l,Bool r)
{
  ms.presnap.x=ToI64(ms.scale.x*x)+ms.offset.x;
  ms.presnap.y=ToI64(ms.scale.y*y)+ms.offset.y;
  ms.presnap.z=ToI64(ms.scale.z*z)+ms.offset.z;
  if (ms_grid.snap) {
    ms.pos.x=Trunc(ms.presnap.x/ms_grid.x)*ms_grid.x+ms_grid.x_offset;
    ms.pos.y=Trunc(ms.presnap.y/ms_grid.y)*ms_grid.y+ms_grid.y_offset;
    ms.pos.z=Trunc(ms.presnap.z/ms_grid.z)*ms_grid.z+ms_grid.z_offset;
  } else {
    ms.pos.x=ms.presnap.x;
    ms.pos.y=ms.presnap.y;
    ms.pos.z=ms.presnap.z;
  }

  ms.pos.x=ClampI64(ms.pos.x,0,gr_width-1);
  ms.pos.y=ClampI64(ms.pos.y,0,gr_height-1);
  ms.pos_text.x=ms.pos.x/FONT_WIDTH;
  if (ms.pos_text.x>=text.cols) {
    ms.pos_text.x=text.cols-1;
    ms.pos.x=text.cols*FONT_WIDTH-1;
  }
  ms.pos_text.y=ms.pos.y/FONT_HEIGHT;
  if (ms.pos_text.y>=text.rows) {
    ms.pos_text.y=text.rows-1;
    ms.pos.y=text.rows*FONT_HEIGHT-1;
  }
  ms.lb=l;
  ms.rb=r;
  LBEqu(&kbd.scan_code,SCf_MS_L_DOWN,ms.lb);
  LBEqu(&kbd.scan_code,SCf_MS_R_DOWN,ms.rb);
}

U0 MsSet(I64 x=I64_MAX,I64 y=I64_MAX,I64 z=I64_MAX,I64 l=I64_MAX,I64 r=I64_MAX)
{//Note: Generates a message. See $LK,"MsSet",A="FF:::/Games/Zing.HC,MsSet"$().
  if (!(0<=x<gr_width))
    x=ms.pos.x;
  if (!(0<=y<gr_height))
    y=ms.pos.y;
  if (z==I64_MAX)
    z=ms.pos.z;

  if (!(FALSE<=l<=TRUE))
    l=ms.lb;
  if (!(FALSE<=r<=TRUE))
    r=ms.rb;

  x=(x-ms.offset.x)/ms.scale.x;
  y=(y-ms.offset.y)/ms.scale.y;
  z=(z-ms.offset.z)/ms.scale.z;
  MsUpdate(x,y,z,l,r);
  MsHardSet(x,y,z,l,r);
}

U0 MsInit()
{
  MemSet(&ms,0,sizeof(CMsStateGlbls));
  MemSet(&ms_last,0,sizeof(CMsStateGlbls));
  ms.offset.x=ms.offset.y=ms.offset.z=0;
  ms.scale.x=ms.scale.y=ms.scale.z=1.0;
  ms.pos_text.x=ms.pos_text.y=ms.pos_text.z=0;
  ms.has_wheel=FALSE;
  ms.show=TRUE;
  ms.speed=0;
  ms.timestamp=GetTSC;
  ms.dbl_time=0.350;
  GridInit;
}

U0 MsHardPktRead()
{
  U8 j;
  if (GetTSC>ms_hard.timestamp+cnts.time_stamp_freq>>3)
    FifoU8Flush(ms_hard.fifo);
  ms_hard.timestamp=GetTSC;
  FifoU8Ins(ms_hard.fifo,InU8(KBD_PORT));
  if (FifoU8Cnt(ms_hard.fifo)==ms_hard.pkt_size)
    while (FifoU8Rem(ms_hard.fifo,&j))
      FifoU8Ins(ms_hard.fifo2,j);
}

interrupt U0 IRQMsHard()
{
  CLD
  OutU8(0xA0,0x20);
  OutU8(0x20,0x20);
  ms_hard.irqs_working=TRUE;
  if (ms_hard.install_in_progress || !ms_hard.installed) {
    kbd.rst=TRUE;
    return;
  }
  MsHardPktRead;
}

U0 MsHardGetType()
{
  I64 b;
  KbdMsCmdAck(0xF2);
  b=KbdCmdRead;
  if (b==3)
    ms_hard.has_wheel=TRUE;
  else if (b==4)
    ms_hard.has_ext_bttns=TRUE;
}

Bool MsHardRst()
{
  U8 b,*_b;
  F64 timeout;
  Bool res=FALSE;

  ms_hard.has_wheel=FALSE;
  ms_hard.has_ext_bttns=FALSE;

  if (*0x40E(U16 *)==0x9FC0) {
    _b=0x9FC00+0x30;
    *_b=1; //This enables my mouse.  It might be for one machine.
//USB DMA packets, set-up by BIOS to make legacy PS/2?
  }

  try {
    KbdCmdFlush;
    KbdCmdSend(KBD_CTRL,0xAD); //Disable Kbd
    KbdCmdSend(KBD_CTRL,0xA8); //Enable Mouse

    KbdMsCmdAck(0xFF); //Rst

    timeout=tS+10.0;
    do
      try {
	KbdCmdRead;
	timeout=0; //force exit
      } catch
	Fs->catch_except=TRUE;
    while (tS<timeout);

    try
	    KbdCmdRead;
    catch
      Fs->catch_except=TRUE;

    KbdMsCmdAck(0xF3,200,0xF3,100,0xF3,80);
    MsHardGetType;
    KbdMsCmdAck(0xF3,10);
    MsHardGetType;
    KbdMsCmdAck(0xE8,0x03,0xE6,0xF3,100,0xF4);
    res=TRUE;

    //Enable IRQ 12
    KbdCmdSend(KBD_CTRL,0x20);
    b=KbdCmdRead;
    KbdCmdSend(KBD_CTRL,0x60);
    KbdCmdSend(KBD_PORT,(b|2)&~0x20);

  } catch
    Fs->catch_except=TRUE;

    //This is been added to override failure
    //because the mouse sometimes still works.
  res=TRUE;

  try
	  KbdCmdSend(KBD_CTRL,0xAE); //Enable Keyboard
  catch
    Fs->catch_except=TRUE;
  if (ms_hard.has_wheel || ms_hard.has_ext_bttns)
    ms_hard.pkt_size=4;
  else
    ms_hard.pkt_size=3;
  if (!res)
    try
	    KbdCmdSend(KBD_CTRL,0xA7); //Disable Mouse
    catch
      Fs->catch_except=TRUE;
  return res;
}

U0 MsHardSpeedSet()
{
  I64 dd,tmp;
  if ((dd=SqrI64(ms_hard_last.pos.x-ms_hard.pos.x)
	+SqrI64(ms_hard_last.pos.y-ms_hard.pos.y)) &&
	(tmp=ms_hard.timestamp-ms_hard_last.timestamp))
    ms_hard.speed=Sqrt(dd)*cnts.time_stamp_freq/tmp;
  ms_hard_last.timestamp=ms_hard.timestamp;
}

U0 MsHardSetPre()
{
  I64 old_timestamp=ms_hard_last.timestamp;
  MemCpy(&ms_hard_last,&ms_hard,sizeof(CMsHardStateGlbls));
  ms_hard_last.timestamp=old_timestamp;
}

U0 MsHardSetPost()
{
  I64 i;
  if (ms_hard_last.bttns[0] && !ms_hard.bttns[0])
    ms_l_ups++;
  ms_hard.pos.x=Round(ms_hard.prescale.x*ms_hard.scale.x*ms_grid.x_speed);
  ms_hard.pos.y=Round(ms_hard.prescale.y*ms_hard.scale.y*ms_grid.y_speed);
  ms_hard.pos.z=Round(ms_hard.prescale.z*ms_hard.scale.z*ms_grid.z_speed);

  i=ms.scale.x*ms_hard.pos.x;	//At the edges in steps of the grid only while it is on
  if (ms_grid.snap) i=Trunc(i/ms_grid.x)*ms_grid.x;
  i+=ms.offset.x;
//TODO ms_grid.x_offset?
  if (i<0)
    ms.offset.x-=i;
  else if (i>=gr_width)
    ms.offset.x+=gr_width-1-i;

  i=ms.scale.y*ms_hard.pos.y;
  if (ms_grid.snap) i=Trunc(i/ms_grid.y)*ms_grid.y;
  i+=ms.offset.y;
  if (i<0)
    ms.offset.y-=i;
  else if (i>=gr_height)
    ms.offset.y+=gr_height-1-i;

  if (ms_hard.pos.x!=ms_hard_last.pos.x || ms_hard.pos.y!=ms_hard_last.pos.y ||
	ms_hard.pos.z!=ms_hard_last.pos.z) {
    ms_hard.evt=TRUE;
    MsHardSpeedSet;
  } else
    for (i=0;i<5;i++)
      if (ms_hard.bttns[i]!=ms_hard_last.bttns[i]) {
	ms_hard.evt=TRUE;
	break;
      }
}

//VMware's own mouse: the pointer moves freely in and out of the virtual machine's window. VMware,
//QEMU and others with VMware's "back door" have it. It tells the position (0 to 65535 both ways)
//and buttons, and also sends a PS/2 packet without meaning each time so that the mouse interrupt
//comes. The back door is port 0x5658 with a magic number in EAX. A real computer isn't asked.
#define VMM_MAGIC	0x564D5868
#define VMM_DATA	39
#define VMM_STATUS	40
#define VMM_COMMAND	41

asm {
_VMM_CALL::
	PUSH	RBP
	MOV	RBP,RSP
	PUSH	RSI
	PUSH	RDI
	MOV	RAX,VMM_MAGIC
	MOV	RCX,U64 SF_ARG1[RBP]
	MOV	RBX,U64 SF_ARG2[RBP]
	MOV	RDX,0x5658
	XOR	RSI,RSI
	XOR	RDI,RDI
	IN	EAX,DX
	MOV	RSI,U64 SF_ARG3[RBP]
	MOV	U32 [RSI],EAX
	MOV	U32 4[RSI],EBX
	MOV	U32 8[RSI],ECX
	MOV	U32 12[RSI],EDX
	POP	RDI
	POP	RSI
	POP	RBP
	RET1	24
}
_extern _VMM_CALL U0 VmmCall(I64 cmd,I64 arg,U32 *res);

Bool vmm_on=FALSE;
I64 vmm_x=0,vmm_y=0,vmm_time=0,vmm_events=0; //vmm_events: for tests

U0 VmmStart()
{//After the PS/2 mouse, which it needs for its interrupt
  U32 r[4];
  CRAXRBCRCXRDX id;
  vmm_on=FALSE;
  CPUId(1,&id);
  if (!Bt(&id.rcx,31)) return;	//Not in a virtual machine
  VmmCall(10,~0,r);		//Is there a back door? (Its version)
  if (r[1]!=VMM_MAGIC) return;
  VmmCall(VMM_COMMAND,0x45414552,r);	//Turn it on. It answers with its version
  VmmCall(VMM_STATUS,0,r);
  if (!(r[0]&0xFFFF) || r[0]>>16==0xFFFF) return;
  VmmCall(VMM_DATA,1,r);
  if (r[0]!=0x3442554A) return;
  VmmCall(VMM_COMMAND,0x53424152,r);	//Positions, please, not movements
  vmm_x=vmm_y=0;
  vmm_on=TRUE;
}

U0 VmmPoll()
{
  U32 r[4];
  I64 n,x,y,z,b,most=64;
  while (most--) {
    VmmCall(VMM_STATUS,0,r);
    if (r[0]>>16==0xFFFF) {	//It lost count. Start again
      VmmStart;
      return;
    }
    n=r[0]&0xFFFF;
    if (n<4) return;
    VmmCall(VMM_DATA,4,r);
    vmm_events++;
    vmm_time=GetTSC;
    b=r[0];
    x=r[1];
    y=r[2];
    z=r[3]&255;
    if (z>127) z-=256;
    ms_hard.bttns[2]=b>>3&1;
    if (b&0x10000) {		//A movement all the same
      if (x>I32_MAX) x-=0x100000000;
      if (y>I32_MAX) y-=0x100000000;
      MsSet(ClampI64(ms.pos.x+x,0,gr_width-1),ClampI64(ms.pos.y+y,0,gr_height-1),
	    ms.pos.z+z,b>>5&1,b>>4&1);
    } else if (x!=vmm_x || y!=vmm_y) {
      vmm_x=x;
      vmm_y=y;
      MsSet((ClampI64(x,0,65535)*gr_width)>>16,(ClampI64(y,0,65535)*gr_height)>>16,
	    ms.pos.z+z,b>>5&1,b>>4&1);
    } else			//Only a button or the wheel
      MsSet(,,ms.pos.z+z,b>>5&1,b>>4&1);
  }
}

F64 ms_pad_speed=1;	//A trackpad's own speed, from the Control Panel
F64 ms_mouse_d=0;	//Steps since ms_mouse_t
F64 ms_mouse_v=0;	//Steps a millisecond, smoothed
I64 ms_mouse_t=0;

//The last 1024 movements, 8 numbers each: time, 1 a mouse or 2 a trackpad, what it said (x and y, in
//hundredths), where the pointer was then (x, y), 0, 0. To see how a real hand moves it: tools/pointer_log.py
public I32 *ms_rec=NULL;
public I64 ms_rec_cnt=0;

U0 MsRec(I64 kind,F64 dx,F64 dy)
{
  I32 *r;
  if (!ms_rec || !dx && !dy) return;
  r=ms_rec+(ms_rec_cnt++&1023)*8;
  r[0]=cnts.jiffies;
  r[1]=kind;
  r[2]=dx*100;
  r[3]=dy*100;
  r[4]=ms_hard.pos.x+ms.offset.x;
  r[5]=ms_hard.pos.y+ms.offset.y;
}

F64 MsMouseGain(I64 dx,I64 dy)
{//A mouse's step is one pixel when it moves slowly, whatever the speed in the Control Panel, and
//2.2 times that speed when it moves fast. With the speed at 2 the slowest step was two pixels. Reports come here several at a time, so the speed is taken over
//all that came since the last look at least 8 milliseconds ago.
  I64 t=cnts.jiffies-ms_mouse_t;
  F64 slow=ms_hard.scale.x*ms_grid.x_speed;
  if (t>100) ms_mouse_v=ms_mouse_d=0;	//It stood still
  if (t>=8) {
    ms_mouse_v=(ms_mouse_v+ms_mouse_d/MinI64(t,50))/2;
    ms_mouse_d=0;
    ms_mouse_t=cnts.jiffies;
  }
  ms_mouse_d+=Sqrt(dx*dx+dy*dy);
  if (slow>1) slow=1/slow;	//Undoes the speed
  else slow=1;
  return slow+(2.2-slow)*Clamp((ms_mouse_v-0.5)/2.5,0,1);
}

U0 MsMove(F64 dx,F64 dy)
{//Move the pointer by pixels and parts of pixels, whatever the mouse's speed is. For trackpads.
  PUSHFD
  CLI
  ms_hard.timestamp=GetTSC;
  MsHardSetPre;
  ms_hard.prescale.x+=dx/ms_hard.scale.x/ms_grid.x_speed;
  ms_hard.prescale.y+=dy/ms_hard.scale.y/ms_grid.y_speed;
  MsHardSetPost;
  MsRec(2,dx,dy);
  POPFD
}

U0 MsHardHndlr()
{
  I64 i,dx,dy,dz;
  F64 gain;
  U8 ms_buf[4];

  MsHardSetPre;
  for (i=0;i<4;i++)
    ms_buf[i]=0;
  for (i=0;i<ms_hard.pkt_size;i++)
    if (!FifoU8Rem(ms_hard.fifo2,&ms_buf[i]))
      ms_buf[i]=0;

  if (vmm_on) {//Its packets have no meaning. Others can still move the pointer, not press
    if (ms_buf[1]<=1 && !ms_buf[2] && !ms_buf[3] &&
	  GetTSC<vmm_time+cnts.time_stamp_freq>>2)
      return;
    ms_buf[0]=ms_buf[0]&~7|ms_hard.bttns[0]|ms_hard.bttns[1]<<1|ms_hard.bttns[2]<<2;
  }

  ms_hard.bttns[0] = ms_buf[0] & 1;
  ms_hard.bttns[1] = (ms_buf[0] & 2) >> 1;
  ms_hard.bttns[2] = (ms_buf[0] & 4) >> 2;
  ms_hard.bttns[3] = (ms_buf[3] & 0x10) >> 4;
  ms_hard.bttns[4] = (ms_buf[3] & 0x20) >> 5;
  if (ms_buf[0] & 0x10)
    dx=ms_buf[1]-256;
  else
    dx=ms_buf[1];
  if (ms_buf[0] & 0x20)
    dy=256-ms_buf[2];
  else
    dy=-ms_buf[2];
  if (ms_buf[3] & 0x08)
    dz=ms_buf[3]&7-8;
  else
    dz=ms_buf[3]&7;

  gain=MsMouseGain(dx,dy);
  ms_hard.prescale.x+=dx*gain;
  ms_hard.prescale.y+=dy*gain;
  ms_hard.prescale.z+=dz;

  MsHardSetPost;
  MsRec(1,dx,dy);
}

U0 MsHardSet(I64 x,I64 y,I64 z,I64 l,I64 r)
{
  ms_hard.timestamp=GetTSC;
  MsHardSetPre;
  ms_hard.prescale.x=x/ms_hard.scale.x/ms_grid.x_speed;
  ms_hard.prescale.y=y/ms_hard.scale.y/ms_grid.y_speed;
  ms_hard.prescale.z=z/ms_hard.scale.z/ms_grid.z_speed;
  ms_hard.bttns[0]=l;
  ms_hard.bttns[1]=r;
  MsHardSetPost;
}

U0 KbdMsRst()
{
  KbdCmdFlush;
  FifoU8Flush(kbd.fifo2);
  FifoU8Flush(ms_hard.fifo2);
  FifoI64Flush(kbd.scan_code_fifo);
  kbd.scan_code=0;
  kbd.rst=FALSE;
}

Bool MsHardDrvrInstall(I64 dummy=0) //can be spawned
{
  no_warn dummy;
  I64 i;
  ms_hard.install_in_progress=TRUE;
  OutU8(0xA1,InU8(0xA1)|0x10);
  ms_hard.installed=ms_hard.irqs_working=FALSE;
  IntEntrySet(0x2C,&IRQMsHard);
  for(i=0;i<5;i++)
    ms_hard.bttns[i]=0;
  if (i=MsHardRst)
    OutU8(0xA1,InU8(0xA1)&~0x10);
  KbdMsRst;
  ms_hard.install_attempts++;
  ms_hard.installed=ms_hard.evt=i;
  if (i) VmmStart;
  ms_hard.install_in_progress=FALSE;
  return ms_hard.installed;
}

U0 (*usb_poll_fp)()=NULL; //Set by DskUsb
U0 KbdMsHndlr(Bool poll_kbd,Bool poll_ms)
{
  if (usb_poll_fp) (*usb_poll_fp)();
  if (ms_hard.install_in_progress) {
    Yield;
    return;
  }
  if (kbd.rst)
    KbdMsRst;
  else {
    if (poll_ms && ms_hard.installed && !ms_hard.irqs_working &&
	  InU8(KBD_CTRL)!=0xFF) {
      PUSHFD
      CLI
      while (InU8(KBD_CTRL)&1)
	MsHardPktRead;
      POPFD
    }

    if (poll_kbd && InU8(KBD_CTRL)!=0xFF) //No 8042 once USB is ours
      while (InU8(KBD_CTRL)&1)
	KbdPktRead;

    if (kbd.rst)
      KbdMsRst;
    else {
      while (FifoU8Cnt(kbd.fifo2))
	KbdHndlr;
      if (vmm_on && ms_hard.installed) VmmPoll;
      while (FifoU8Cnt(ms_hard.fifo2))
	if (ms_hard.installed)
	  MsHardHndlr;
	else
	  KbdMsRst;
    }
  }
}

U0 KbdMsInit()
{
  MemSet(&kbd,0,sizeof(CKbdStateGlbls));
  kbd.fifo=FifoU8New(8);
  kbd.fifo2=FifoU8New(0x1000);
  kbd.scan_code_fifo=FifoI64New(0x1000);
  kbd.irqs_working=FALSE;
  MemSet(&ms_hard,0,sizeof(CMsHardStateGlbls));
  ms_hard.fifo=FifoU8New(8);
  ms_hard.fifo2=FifoU8New(0x1000);
  if (!ms_rec) ms_rec=CAlloc(1024*8*sizeof(I32));
  ms_hard.scale.x=0.5;
  ms_hard.scale.y=0.5;
  ms_hard.scale.z=1.0;
  ms_hard.prescale.x=gr_width/ms_hard.scale.x/2.0;
  ms_hard.prescale.y=gr_height/ms_hard.scale.y/2.0;
  ms_hard.prescale.z=0/ms_hard.scale.z;
  ms_hard.pos.x=gr_width>>1;
  ms_hard.pos.y=gr_height>>1;
  MemCpy(&ms_hard_last,&ms_hard,sizeof(CMsHardStateGlbls));
}
