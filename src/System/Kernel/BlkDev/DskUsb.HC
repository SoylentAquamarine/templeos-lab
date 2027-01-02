//In-kernel USB.
//xHCI host controllers: devices on the root ports, and on USB 2 and 1.1 hubs plugged into them
//(one level of hub; USB 3 hubs not yet).
//EHCI (USB 2.0), OHCI and UHCI (USB 1.1) controllers, with hubs, are in
//DskUsbL.HC, which plugs into UsbCtl, UsbBulk, UsbPoll and UsbInit here.
//USB mass storage (bulk-only, SCSI, 512-byte blocks) is a BDT_NVME-style
//callback block device, so the kernel can mount the stick it booted from.
//Boot-protocol USB keyboards are fed into the PS/2 scan code FIFO,
//boot-protocol USB mice into the PS/2 mouse packet FIFO.
//Polled, no interrupts. Taking a controller from the BIOS ends its
//legacy keyboard emulation, which is why the keyboard is handled here too.

#define USB_HC_MAX	4
#define USB_DEV_MAX	16
#define USB_HUB_MAX	16
#define USB_INIT_MAX	5	//How often a disk is asked for its size
#define USB_MNT_MAX	3	//How often its drives are mounted, when that fails
#define USB_TRBS	64

#define USBK_STOR	1
#define USBK_KBD	2
#define USBK_MS		3

class CUsbRing
{
  U32 *trb;
  I64 idx,cyc;
};

class CXhci
{
  U8 *cap,*op,*rt,*db;
  I64 bus,pdev,fun,ports,slots,csz;
  U64 *dcbaa;
  CUsbRing cmd;
  U32 *evt,*erst;
  I64 evt_idx,evt_cyc;
  I64 plug,bad;	//As in CUsbLHc
};

class CUsbLHc
{//An EHCI, OHCI or UHCI controller (DskUsbL.HC).
  I64 type,bus,pdev,fun,ports,io,next_addr,ncc;
  U8 *op;
  U32 *frames,*async,*periodic,*hcca,*ctl_ed,*bulk_ed,*intr_ed;
  U32 *e_stop;	//EHCI: where a short packet ends the queue, see EBulk
  I64 plug;	//UsbHotPlug: a bit for each root port that waits to be attached
  I64 bad;	//How often in a row it didn't answer, see UsbAnswered
  U8 addr_port[128];	//Whose each USB address is: root port+1, 0 free
  U8 addr_hub[128],addr_up[128];	//Behind a hub also: that hub's address, and its port
};

class CUsbDev
{
  CXhci *hc;
  I64 slot,port,speed,kind,iface,cfg;
  I64 x_route,x_tier,x_tt_slot,x_tt_port; //xHCI: place behind hubs, see UsbAttach
  U8 *in_ctx,*out_ctx,*ctl,*buf;
  CUsbRing ep0,bin,bout,intr,ms;
  I64 dci_in,dci_out,dci_intr,ep_in,ep_out,tag,blks,dci_ms,ms_iface;
  U8 model[25];
  U8 last[8];
  I64 rpt_key;
  Bool halted,ms_halted,ms_abs; //ms_abs: a tablet (absolute HID pointer), see UsbTabRep
  Bool pad;	//A game controller, in place of a tablet: see UsbPad.HC
  I64 ms_len;	//Room for its messages, xHCI. 0: 8 bytes
  Bool dead;	//A disk that stopped answering, see UsbXfer
  Bool no_sync,sync_ok;	//A disk that doesn't know the flush command, or has done it before: see UsbFlush
  Bool sync_asked;	//UsbSyncAsk was here
  Bool written;	//Since it is there. Who only read it has nothing to fear
  Bool unsure;	//It never confirmed a flush, and didn't say that it doesn't know the command: see UsbFlush
  F64 sync_max;	//The longest flush that the log has
  Bool torn;	//An exception came in the middle of its last command, see UsbXfer
  Bool no_csw;	//The last command got no valid answer, and the disk was reset: see UsbScsi
  Bool gone;	//Unplugged: the entry is free for the next device, see UsbHotPlug
  I64 timeouts;	//Bulk timeouts in a row, see XUsbBulk and LBulk
  I64 io_errs;	//Failed UsbXfer calls in a row
  F64 rpt_time;
//EHCI, OHCI, UHCI devices only (hc is NULL then):
  CUsbLHc *lhc;
  I64 addr,mps0,tt_hub,tt_port,mps_in,mps_out,mps_intr,mps_ms,ep_intr,ep_ms;
  I64 tog_in,tog_out,tog_intr,tog_ms,n_pool;
  U32 *q_ctl,*q_in,*q_out,*q_intr,*q_ms,*t_intr,*t_ms,*t_pool;
//Apple trackpad in its own touch mode (LTpRaw, DskUsbL.HC):
  I64 id;	//USB vendor<<16 | product
  Bool tp_on;
  U8 *tp_buf;
  I64 tp_nf,tp_ax,tp_ay,tp_fx,tp_fy,tp_sy,tp_t,tp_b;
  F64 tp_v,tp_mx,tp_my;	//Speed and movement, smoothed
  I64 tp_tries;	//LTpAgain
  F64 tp_time;
//The last command of a disk, see UsbScsi:
  I64 left;	//Bytes of its data that never went over the cable
  I64 residue;	//Bytes the disk itself says it didn't deliver or store
//The Apple trackpad's other channel, where it is a plain mouse (LTpMouse, DskUsbL.HC):
  U32 *tb_q,*tb_t;
  U8 *tb_buf;
  I64 tb_n,tp_n8;	//Mouse messages so far: from there, and on the touch channel
//Pulling out and plugging in, see UsbHotPlug:
  CUsbDev *up;	//The hub it hangs on, NULL: a root port
  I64 up_port;
  Bool pulled;	//Its port is empty. UsbTakeAway removes it
  Bool stor_ok;	//A disk that told its size
  I64 init_n,init_round;	//How often it was asked, and when last (usb_round): see UsbStorInit
  Bool mnt;	//It has a drive we can use
  I64 mnt_n;	//How often UsbMountStor tried. USB_MNT_MAX: not again
  U32 *q_old,*t_old;	//EHCI, OHCI, UHCI: the first queue and TDs, in use for a moment only
//A hub:
  I64 hub_n,hub_tier,hub_ep,hub_mps,hub_iv;	//Ports, depth, and the endpoint that tells of changes
  I64 hub_chg;	//xHCI: what that endpoint said, from UsbIntrEvt
  I64 hub_bad,plug;	//Errors in a row, and as in CUsbLHc
  Bool hub_on,hub_off;	//Being watched. Off: it doesn't tell of changes (any more), see UsbHubSlow
  I64 hub_rounds,hub_every,hub_port;	//For UsbHubSlow: since the last look, until the next, and where
  I64 hub_missed;	//Changes found there since the hub's last message
  I64 hub_again;	//A bit for each port whose device had its second try, see UsbPlug
};

//Which kinds of controller UsbHotPlug watches. Clear a bit to leave that kind alone.
#define USBW_XHCI	1
#define USBW_EHCI	2	//1<<LHC_EHCI, and so on
#define USBW_OHCI	4
#define USBW_UHCI	8
#define USBW_HUBS	16	//Hubs, behind any of them
public I64 usb_watch=USBW_XHCI|USBW_EHCI|USBW_OHCI|USBW_UHCI|USBW_HUBS;

CUsbDev **usb_hub=NULL;	//Every hub. Those on xHCI are in usb_dev too
CXhci *usb_hc=NULL;
I64 usb_round=0;	//Counts the calls of UsbHotPlug
Bool usb_mute=FALSE;	//Set while attaching: the new device didn't answer at all, see LPlug and UsbPlug
CUsbDev *usb_dev=NULL,*usb_stor=NULL;
I64 usb_hc_cnt=0,usb_dev_cnt=0;
I64 usb_left=0;		//Bytes the last bulk transfer was short of
I64 usb_stor_gen=0;	//Goes up when the disk is unplugged, see UsbXfer
I64 usb_ep_resets=0;	//For the log: how often an endpoint had to be restarted
U32 usb_ev[4];
Bool usb_raw=FALSE; //During boot: print straight to the screen
#define USB_LOG_SIZE	0x8000
U8 *usb_log=NULL; //Copy of every UsbLog line, saved to the stick at boot
I64 usb_log_len=0,usb_let=0;

U0 UsbLog(U8 *fmt,...)
{
  U8 buf[LOG_TEXT+8];
  I64 n=LogFmt(buf,LOG_TEXT+1,fmt,argc,argv);
  if (!usb_log && GetRFlags&RFLAGG_NORMAL) usb_log=CAlloc(USB_LOG_SIZE);	//Not in an interrupt
  if (usb_log && usb_log_len+n<USB_LOG_SIZE-1) {
    MemCpy(usb_log+usb_log_len,buf,n);
    usb_log_len+=n;
    usb_log[usb_log_len]=0;
  }
  if (usb_raw) //Start-up only. Afterwards the system log, never the window in front: on the
    RawPrint(0,"%s",buf); //Mac a pulled stick filled the desktop with I/O errors.
  LogPutTxt(LP_USB,LL_DETAIL,Fs->task_name,buf,n);
}

//HID usage to PS/2 set 1 scan code. 0x100 means an 0xE0 prefix.
U16 usb_kmap[0x66]={
0,0,0,0,0x1E,0x30,0x2E,0x20,0x12,0x21,0x22,0x23,0x17,0x24,0x25,0x26,
0x32,0x31,0x18,0x19,0x10,0x13,0x1F,0x14,0x16,0x2F,0x11,0x2D,0x15,0x2C,0x02,0x03,
0x04,0x05,0x06,0x07,0x08,0x09,0x0A,0x0B,0x1C,0x01,0x0E,0x0F,0x39,0x0C,0x0D,0x1A,
0x1B,0x2B,0x2B,0x27,0x28,0x29,0x33,0x34,0x35,0x3A,0x3B,0x3C,0x3D,0x3E,0x3F,0x40,
0x41,0x42,0x43,0x44,0x57,0x58,0x137,0x46,0,0x152,0x147,0x149,0x153,0x14F,0x151,0x14D,
0x14B,0x150,0x148,0x45,0x135,0x37,0x4A,0x4E,0x11C,0x4F,0x50,0x51,0x4B,0x4C,0x4D,0x47,
0x48,0x49,0x52,0x53,0x56,0x15D};
//Modifier bits 0-7: LCtrl LShift LAlt LGui RCtrl RShift RAlt RGui
U16 usb_mmap[8]={0x1D,0x2A,0x38,0x15B,0x11D,0x36,0x138,0x15C};

U32 XRd(U8 *p,I64 off)
{
  return *(p+off)(U32 *);
}

U0 XWr(U8 *p,I64 off,U32 v)
{
  *(p+off)(U32 *)=v;
}

U0 XWr64(U8 *p,I64 off,I64 v)
{
  XWr(p,off,v&0xFFFFFFFF);
  XWr(p,off+4,v>>32);
}

Bool XWait(U8 *p,I64 off,I64 mask,I64 want,F64 secs)
{//Counted, not timed: Busy() works before the timers do.
  I64 n=secs*10000;
  while (n-->0) {
    if ((XRd(p,off)&mask)==want)
      return TRUE;
    Busy(100);
  }
  return FALSE;
}

U0 RingInit(CUsbRing *r)
{
  U32 *l;
  r->trb=CAllocAligned(USB_TRBS*16,1024); //A ring may not cross a 64 KiB boundary
  r->idx=0;
  r->cyc=1;
  l=r->trb+(USB_TRBS-1)*4;
  l[0]=r->trb(I64)&0xFFFFFFFF;
  l[1]=r->trb(I64)>>32;
  l[2]=0;
  l[3]=6<<10|2; //Link TRB, toggle cycle
}

U0 RingPut(CUsbRing *r,I64 d0,I64 d1,I64 d2,I64 d3)
{
  U32 *t=r->trb+r->idx*4,*l;
  t[0]=d0;
  t[1]=d1;
  t[2]=d2;
  t[3]=(d3&~1)|r->cyc;
  r->idx++;
  if (r->idx==USB_TRBS-1) {
    l=r->trb+r->idx*4;
    l[3]=(l[3]&~1)|r->cyc;
    r->cyc^=1;
    r->idx=0;
  }
}

U0 RingRoom(CUsbRing *r,I64 n)
{//Keep a control transfer from straddling the link TRB: when it doesn't fit, the link comes earlier this
//time. Not No-Op TRBs: QEMU stops at one on endpoint 0, and the transfer behind it ran into its time limit.
  I64 i;
  U32 *t;
  if (r->idx+n<=USB_TRBS-1) return;
  for (i=r->idx+1;i<USB_TRBS;i++) {	//Passed over. Not valid the next time round either, until written
    t=r->trb+i*4;
    t[3]=(t[3]&~1)|r->cyc;
  }
  t=r->trb+r->idx*4;
  t[0]=r->trb(I64)&0xFFFFFFFF;
  t[1]=r->trb(I64)>>32;
  t[2]=0;
  t[3]=6<<10|2|r->cyc;
  r->cyc^=1;
  r->idx=0;
}

Bool usb_lock_break=FALSE;	//UsbLock holds <CTRL-ALT-c> back

U0 UsbLock()
{//A <CTRL-ALT-c> waits until UsbUnlock: thrown in the middle of a transfer it left the lock behind
  Bool brk;
  if (usb_lock_task==Fs) {
    usb_lock_n++;
    return;
  }
  while (TRUE) {
    brk=BreakLock;
    if (!LBts(&usb_lock,0)) break;
    if (brk) BreakUnlock;
    Yield;
  }
  usb_lock_task=Fs;
  usb_lock_n=1;
  usb_lock_break=brk;
}

U0 UsbUnlock()
{
  Bool brk=usb_lock_break;
  if (--usb_lock_n>0) return;
  usb_lock_task=NULL;
  if (usb_lock_kill) {	//It was to be ended meanwhile, see TaskEnd
    usb_lock_kill=0;
    LBts(&Fs->task_flags,TASKf_KILL_TASK);
  }
  LBtr(&usb_lock,0);
  if (brk) BreakUnlock;	//Throws, if one came. Nothing after this
}

U0 UsbKey(I64 code,Bool up)
{
  if (!code || !kbd.fifo2) return;
  PUSHFD
  CLI
  if (code&0x100)
    FifoU8Ins(kbd.fifo2,0xE0);
  if (up)
    FifoU8Ins(kbd.fifo2,(code&0x7F)|0x80);
  else
    FifoU8Ins(kbd.fifo2,code&0x7F);
  kbd.timestamp=GetTSC;
  POPFD
}

I64 UsbKCode(I64 u)
{
  if (u<0x66)
    return usb_kmap[u];
  return 0;
}

U0 UsbKbdRep(CUsbDev *d,U8 *r)
{
  I64 i,j;
  Bool f;
  if (r[2]==1) return; //Rollover error
  for (i=0;i<8;i++)
    if (r[0]&(1<<i)!=d->last[0]&(1<<i))
      UsbKey(usb_mmap[i],!(r[0]&(1<<i)));
  for (i=2;i<8;i++)
    if (d->last[i]) {
      f=FALSE;
      for (j=2;j<8;j++)
	if (r[j]==d->last[i]) f=TRUE;
      if (!f) {
	UsbKey(UsbKCode(d->last[i]),TRUE);
	if (d->rpt_key==d->last[i]) d->rpt_key=0;
      }
    }
  for (i=2;i<8;i++)
    if (r[i]) {
      f=FALSE;
      for (j=2;j<8;j++)
	if (d->last[j]==r[i]) f=TRUE;
      if (!f) {
	UsbKey(UsbKCode(r[i]),FALSE);
	d->rpt_key=r[i];
	d->rpt_time=tS+0.5;
      }
    }
  MemCpy(d->last,r,8);
}

U0 UsbIntrQue(CUsbDev *d)
{
  I64 n=8;
  if (d->hub_n) {//Not more than one packet: a full one doesn't end a longer transfer
    n=ClampI64(d->hub_mps,1,8);
    MemSet(d->ctl+128,0,8);
  }
  RingPut(&d->intr,(d->ctl+128)(I64)&0xFFFFFFFF,(d->ctl+128)(I64)>>32,n,
	1<<10|1<<5);
  XWr(d->hc->db,d->slot*4,d->dci_intr);
}

U0 UsbMsQue(CUsbDev *d)
{
  if (!d->ms_len) d->ms_len=8;
  RingPut(&d->ms,(d->ctl+192)(I64)&0xFFFFFFFF,(d->ctl+192)(I64)>>32,d->ms_len,
	1<<10|1<<5);
  XWr(d->hc->db,d->slot*4,d->dci_ms);
}

I64 UsbS8(I64 b)
{
  if (b&0x80) return b-256;
  return b;
}

//A click is held down for at least USB_MS_HOLD ms. The window manager looks at the buttons 30 times
//a second, so a shorter click (a MacBook trackpad's often is) could fall between two looks and be
//lost. A release that comes too early is sent later, by UsbMsTick from UsbPoll.
#define USB_MS_HOLD	80
I64 usb_ms_bttn=0,usb_ms_down_t=0;
Bool usb_ms_rel_due=FALSE;

U0 UsbMsPkt(I64 bttns,I64 dx,I64 dy,I64 dz)
{//One 4-byte PS/2 IntelliMouse packet for MsHardHndlr.
  I64 b0=8|bttns&7;
  if (dx<0) b0|=0x10;
  if (dy<0) b0|=0x20;
  PUSHFD
  CLI
  ms_hard.pkt_size=4;
  ms_hard.has_wheel=TRUE;
  ms_hard.has_ext_bttns=TRUE;
  ms_hard.installed=TRUE;
  ms_hard.timestamp=GetTSC;
  FifoU8Ins(ms_hard.fifo2,b0);
  FifoU8Ins(ms_hard.fifo2,dx&0xFF);
  FifoU8Ins(ms_hard.fifo2,dy&0xFF);
  FifoU8Ins(ms_hard.fifo2,dz&15|(bttns&0x18)<<1);
  POPFD
}

U0 UsbMsTick()
{//The held-back release of a short click, when its time has come.
  if (usb_ms_rel_due && cnts.jiffies-usb_ms_down_t>=USB_MS_HOLD && ms_hard.fifo2) {
    usb_ms_rel_due=FALSE;
    usb_ms_bttn&=~1;
    UsbMsPkt(usb_ms_bttn,0,0,0);
  }
}

U0 UsbMsRep(U8 *r,I64 n)
{//Boot mouse report -> one 4-byte PS/2 IntelliMouse packet for MsHardHndlr.
  I64 dx,dy,dz=0,b;
  if (n<3 || !ms_hard.fifo2) return;
  dx=UsbS8(r[1]);
  dy=-UsbS8(r[2]); //PS/2 y points up
  if (n>=4) dz=-UsbS8(r[3]);
  if (dz<-8) dz=-8;
  if (dz>7) dz=7;
  b=r[0]&0x1F;
  if (b&1) {
    if (!(usb_ms_bttn&1))
      usb_ms_down_t=cnts.jiffies;
    usb_ms_rel_due=FALSE;
  } else if (usb_ms_bttn&1 && cnts.jiffies-usb_ms_down_t<USB_MS_HOLD) {
    b|=1;				//Too soon: keep it down, UsbMsTick lets go
    usb_ms_rel_due=TRUE;
  }
  usb_ms_bttn=b;
  UsbMsPkt(b,dx,dy,dz);
}

//USB tablets (VirtualBox's default pointer, touch screens): not boot mice, so their report
//layout comes from their HID report descriptor. Only what a pointer needs is read: buttons,
//absolute X and Y, the wheel. One tablet at a time.
class CUsbTab
{
  Bool on;
  I64 id,bt_off,bt_n,x_off,x_size,x_max,y_off,y_size,y_max,w_off,w_size;
};
CUsbTab usb_tab;

I64 UsbTabBits(U8 *r,I64 n,I64 off,I64 size)
{//Little-endian bit field of a report; 0 if it lies past the end.
  I64 i,v=0;
  if (size<1 || size>32 || (off+size+7)/8>n) return 0;
  for (i=0;i<size;i++)
    if (r[(off+i)>>3]&(1<<((off+i)&7)))
      v|=1<<i;
  return v;
}

Bool UsbTabParse(U8 *d,I64 n)
{//Walk the report descriptor's short items. TRUE if it has absolute X and Y.
  I64 i=0,k,tag,sz,v,page=0,rsize=0,rcount=0,lmax=0,off=0,id=0,nu=0,umin=0,uu,u[16];
  MemSet(&usb_tab,0,sizeof(CUsbTab));
  while (i<n) {
    tag=d[i];
    if (tag==0xFE) break; //Long item: not used by pointers
    sz=tag&3;
    if (sz==3) sz=4;
    v=0;
    for (k=0;k<sz && i+1+k<n;k++)
      v|=d[i+1+k]<<(8*k);
    switch (tag&0xFC) {
      case 0x04: page=v; break; //Usage page
      case 0x74: rsize=v; break; //Report size
      case 0x94: rcount=v; break; //Report count
      case 0x24: lmax=v; break; //Logical maximum
      case 0x84: //Report ID: fields count from the byte after it
	if (!usb_tab.x_size) {
	  id=v;
	  off=0;
	}
	break;
      case 0x08: if (nu<16) u[nu++]=v; break; //Usage
      case 0x18: umin=v; break; //Usage minimum
      case 0x80: //Input
	if (!(v&1)) { //Data, not padding
	  if (page==9 && !usb_tab.bt_n) {
	    usb_tab.bt_off=off;
	    usb_tab.bt_n=rcount;
	  } else if (page==1)
	    for (k=0;k<rcount;k++) {
	      uu=umin+k;
	      if (k<nu) uu=u[k];
	      if (uu==0x30 && !(v&4) && !usb_tab.x_size) {
		usb_tab.x_off=off+k*rsize;
		usb_tab.x_size=rsize;
		usb_tab.x_max=lmax;
		usb_tab.id=id;
	      } else if (uu==0x31 && !(v&4) && !usb_tab.y_size) {
		usb_tab.y_off=off+k*rsize;
		usb_tab.y_size=rsize;
		usb_tab.y_max=lmax;
	      } else if (uu==0x38 && !usb_tab.w_size) {
		usb_tab.w_off=off+k*rsize;
		usb_tab.w_size=rsize;
	      }
	    }
	}
	off+=rsize*rcount;
	nu=0;
	umin=0;
	break;
      case 0x90: //Output
      case 0xB0: //Feature
      case 0xA0: //Collection
      case 0xC0: //End collection
	nu=0;
	umin=0;
	break;
    }
    i+=1+sz;
  }
  if (usb_tab.x_max<=0 && usb_tab.x_size) usb_tab.x_max=(1<<usb_tab.x_size)-1;
  if (usb_tab.y_max<=0 && usb_tab.y_size) usb_tab.y_max=(1<<usb_tab.y_size)-1;
  usb_tab.on=usb_tab.x_size && usb_tab.y_size;
  return usb_tab.on;
}

U0 UsbTabRep(U8 *r,I64 n)
{//Tablet report -> pointer position and buttons.
  I64 x,y,b=0,w=0,z=ms.pos.z;
  if (!usb_tab.on) return;
  if (usb_tab.id) {
    if (n<1 || r[0]!=usb_tab.id) return;
    r++;
    n--;
  }
  x=UsbTabBits(r,n,usb_tab.x_off,usb_tab.x_size);
  y=UsbTabBits(r,n,usb_tab.y_off,usb_tab.y_size);
  if (usb_tab.bt_n)
    b=UsbTabBits(r,n,usb_tab.bt_off,MinI64(usb_tab.bt_n,3));
  if (usb_tab.w_size) {
    w=UsbTabBits(r,n,usb_tab.w_off,usb_tab.w_size);
    if (w&(1<<(usb_tab.w_size-1))) w-=1<<usb_tab.w_size; //Signed
    z-=w;
  }
  if (x>usb_tab.x_max) x=usb_tab.x_max;
  if (y>usb_tab.y_max) y=usb_tab.y_max;
  MsSet(x*GR_WIDTH/(usb_tab.x_max+1),y*GR_HEIGHT/(usb_tab.y_max+1),z,b&1,(b>>1)&1);
}

#include "UsbPad"

U0 UsbAbsRep(CUsbDev *d,U8 *r,I64 n)
{
  if (d->pad) PadIn(d,r,n);
  else UsbTabRep(r,n);
}

Bool UsbTabSetup(CUsbDev *d,Bool (*ctl)(CUsbDev *d,I64 rt,I64 req,I64 val,I64 idx,I64 len,U8 *buf))
{//Read and parse a HID report descriptor: a game controller's, or else a tablet's. FALSE: neither.
  U8 *b=CAlloc(512);
  I64 n=256;
  Bool res=FALSE;
  if ((*ctl)(d,0x81,6,0x2100,d->ms_iface,9,b)) {//Its length. What lies after it isn't ours
    n=b[7]|b[8]<<8;
    if (!n || n>512) n=512;
  }
  if ((*ctl)(d,0x81,6,0x2200,d->ms_iface,n,b)) {
    d->pad=PadSetup(d,b,n,ctl);
    if (d->pad) res=TRUE;	//Not with ||: as a value, both sides run, and a gamepad took the tablet's place in usb_tab
    else res=UsbTabParse(b,n);
  }
  Free(b);
  return res;
}

U0 UsbIntrEvt(CXhci *h,U32 *ev)
{
  I64 i,cc=ev[2]>>24,dci=ev[3]>>16&31;
  CUsbDev *d;
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (d->hc==h && d->slot==ev[3]>>24) {
    if (d->dci_intr && d->dci_intr==dci) {
      if (d->hub_n) {//UsbHubLook reads it, and queues the next
	if (cc==1 || cc==13) d->hub_chg=1<<16|d->ctl[128]|d->ctl[129]<<8;
	else if (++d->hub_bad<8) d->halted=1+(cc==6);
      } else if (cc==1 || cc==13) {
	UsbKbdRep(d,d->ctl+128);
	UsbIntrQue(d);
      } else
	d->halted=1+(cc==6); //UsbPoll resets it. 2: a stall
      return;
    }
    if (d->dci_ms && d->dci_ms==dci) {
      if (cc==1 || cc==13) {
	if (d->ms_abs)
	  UsbAbsRep(d,d->ctl+192,d->ms_len-ev[2]&0xFFFFFF);
	else
	  UsbMsRep(d->ctl+192,8-ev[2]&0xFFFFFF);
	UsbMsQue(d);
      } else {
	if (!d->ms_halted && usb_ep_resets<8)
	  UsbLog("USB port %d: mouse transfer error, code %d\n",d->port+1,cc);
	d->ms_halted=1+(cc==6);
      }
      return;
    }
    }
  }
}

U32 *EvtNext(CXhci *h)
{
  U32 *e=h->evt+h->evt_idx*4;
  if (e[3]&1!=h->evt_cyc)
    return NULL;
  return e;
}

U0 EvtPop(CXhci *h)
{
  h->evt_idx++;
  if (h->evt_idx==USB_TRBS) {
    h->evt_idx=0;
    h->evt_cyc^=1;
  }
  XWr64(h->rt,0x38,(h->evt+h->evt_idx*4)(I64)|8);
}

Bool UsbCanYield()
{//Once the window manager runs, waits give the CPU away (Yield), so a USB device that stops
//answering can't hold up the other tasks on this CPU: SSH, the desktop. Never with interrupts
//off (inside a handler or a critical section) and never during start-up, where Busy() is all
//there is.
  return sys_run_level&RLF_WINMGR && GetRFlags&(1<<RFLAGf_INT);
}

F64 UsbWaitEnd(F64 secs)
{//0 means "count Busy(100) steps"; else the time to give up, waiting with Yield.
  if (UsbCanYield)
    return DskNow+secs;
  return 0;
}

I64 usb_polling=0;	//Reports of keyboards and mice are being collected. 1: UsbPollIn, 2: inside a wait
extern U0 LPoll();
extern U0 UsbPollIn();

Bool UsbPause(F64 end,I64 *_n)
{//One step of a wait loop counting down *_n. FALSE when the time is up.
  if (end) {
    if (DskNow>end) return FALSE;
    if (!usb_polling) {//The waiting task has usb_lock, so UsbPoll can't: no key may get lost. (Those on
      usb_polling=2;	//xHCI are served by EvtWait.)
      LPoll;
      UsbMsTick;
      usb_polling=0;
    }
    Yield;
    (*_n)++;
  } else
    Busy(100);
  return TRUE;
}

U0 UsbRest(I64 ms)
{//Wait with usb_lock held, between two transfers. Keyboards and mice go on working meanwhile.
  F64 end;
  if (!UsbCanYield) {
    Busy(ms*1000);
    return;
  }
  end=DskNow+ms*0.001;
  while (DskNow<end) {
    UsbPollIn;
    Sleep(1);
  }
}

Bool XRest(U8 *p,I64 off,I64 mask,I64 want,F64 secs)
{//XWait for once the system runs: with UsbRest.
  F64 end;
  if (!UsbCanYield) return XWait(p,off,mask,want,secs);
  end=DskNow+secs;
  while ((XRd(p,off)&mask)!=want) {
    if (DskNow>end) return FALSE;
    UsbRest(1);
  }
  return TRUE;
}

U0 UsbHubEp(CUsbDev *u,U8 *c,I64 len)
{//Find the endpoint on which a hub tells that something changed on its ports.
  I64 i=0;
  while (i+2<=len && c[i]) {
    if (c[i+1]==5 && i+7<=len && c[i+2]&0x80 && c[i+3]&3==3 && !u->hub_ep) {
      u->hub_ep=c[i+2];
      u->hub_mps=(c[i+4]|c[i+5]<<8)&0x7FF;
      u->hub_iv=c[i+6];
    }
    i+=c[i];
  }
}

U0 UsbHubAdd(CUsbDev *u)
{
  I64 i;
  for (i=0;i<USB_HUB_MAX;i++)
    if (!usb_hub[i]) {
      usb_hub[i]=u;
      return;
    }
  UsbLog("USB: too many hubs, one isn't watched\n");
}

Bool usb_l_timeout=FALSE; //Set by the EHCI/OHCI/UHCI waits, read by LBulk

Bool XHubSays(CUsbDev *d)
{//Did a hub on the way to d tell of a change on that port? UsbHubLook hasn't asked it yet.
  I64 n;
  for (n=0;n<8 && d && d->up;n++) {
    if (!d->up->hub_off && d->up->hub_chg&(1<<d->up_port)) return TRUE;
    d=d->up;
  }
  return FALSE;
}

Bool EvtWait(CXhci *h,I64 type,I64 slot,I64 dci,F64 secs,I64 first,I64 last,
	CUsbDev *d=NULL)
{//Wait for the event of a TRB from first to last. Keyboard reports that arrive meanwhile are
//handled. The late answer to something given up earlier is dropped: it isn't this one's.
//d: the device. Nothing more comes from it once its root port is empty. When its hub tells of a change
//it has a quarter of a second left: pulled out of a hub, it may end without an event.
  I64 n=secs*10000;
  F64 end=UsbWaitEnd(secs),cut=0;
  U32 *e;
  I64 ty,a;
  while (n-->0) {
    while (e=EvtNext(h)) {
      MemCpy(usb_ev,e,16);
      EvtPop(h);
      ty=usb_ev[3]>>10&63;
      a=usb_ev[0]|usb_ev[1]<<32;
      if (ty==type && first<=a<=last && (type==33 ||
	    (usb_ev[3]>>24==slot && usb_ev[3]>>16&31==dci)))
	return TRUE;
      if (ty==32)
	UsbIntrEvt(h,usb_ev);
    }
    if (d) {
      if (!(XRd(h->op,0x400+d->port*0x10)&1)) break;
      if (end && XHubSays(d)) {
	if (!cut) cut=DskNow+0.25;
	else if (DskNow>cut) break;
      }
    }
    if (!UsbPause(end,&n)) break;
  }
  return FALSE;
}

I64 XCmd(CXhci *h,I64 d0,I64 d1,I64 d2,I64 d3)
{//Returns the completion code, -1 on timeout.
  I64 a=(h->cmd.trb+h->cmd.idx*4)(I64);
  RingPut(&h->cmd,d0,d1,d2,d3);
  XWr(h->db,0,0);
  if (!EvtWait(h,33,0,0,2.0,a,a)) {
    UsbLog("USB command %d timeout\n",d3>>10&63);
    return -1;
  }
  return usb_ev[2]>>24;
}

U0 UsbEpReset(CUsbDev *d,I64 dci,CUsbRing *r)
{//Clear a halted endpoint and restart its ring where we stand. The first few are logged with
//both command results (1 is success), to find the HP's mouse that sometimes never moves.
  CXhci *h=d->hc;
  I64 a,b;
  a=XCmd(h,0,0,0,14<<10|dci<<16|d->slot<<24);
  b=XCmd(h,(r->trb+r->idx*4)(I64)&0xFFFFFFFF|r->cyc,
	(r->trb+r->idx*4)(I64)>>32,0,16<<10|dci<<16|d->slot<<24);
  if (usb_ep_resets++<8)
    UsbLog("USB port %d: endpoint %d restarted, reset %d, dequeue %d\n",d->port+1,dci,a,b);
}

U0 XEpSkip(CUsbDev *d,I64 dci,CUsbRing *r)
{//A transfer that timed out is still on the ring: stop the endpoint and move its ring past it,
//or the next transfer queues behind it and every one after that times out too.
  CXhci *h=d->hc;
  XCmd(h,0,0,0,15<<10|dci<<16|d->slot<<24); //Stop Endpoint
  XCmd(h,(r->trb+r->idx*4)(I64)&0xFFFFFFFF|r->cyc,
	(r->trb+r->idx*4)(I64)>>32,0,16<<10|dci<<16|d->slot<<24); //Set TR Dequeue Pointer
}

Bool XUsbCtl(CUsbDev *d,I64 rt,I64 req,I64 val,I64 idx,I64 len,U8 *buf)
{//xHCI control transfer on endpoint 0. len<=512.
  CXhci *h=d->hc;
  U8 *b=d->ctl+512;
  I64 trt=0,dir=0,sdir=1<<16,cc,first,last;
  if (len) {
    if (rt&0x80) {
      trt=3;
      dir=1<<16;
      sdir=0;
    } else {
      trt=2;
      MemCpy(b,buf,len);
    }
  }
  RingRoom(&d->ep0,3);
  first=(d->ep0.trb+d->ep0.idx*4)(I64);
  RingPut(&d->ep0,rt|req<<8|val<<16,idx|len<<16,8,1<<6|2<<10|trt<<16);
  if (len)
    RingPut(&d->ep0,b(I64)&0xFFFFFFFF,b(I64)>>32,len,3<<10|dir);
  last=(d->ep0.trb+d->ep0.idx*4)(I64);
  RingPut(&d->ep0,0,0,0,4<<10|1<<5|sdir);
  XWr(h->db,d->slot*4,1);
  if (!EvtWait(h,32,d->slot,1,3.0,first,last,d)) {
    XEpSkip(d,1,&d->ep0);
    return FALSE;
  }
  cc=usb_ev[2]>>24;
  if (cc!=1 && cc!=13) {//Not only a stall stops the endpoint: babble and lost packets do too
    UsbEpReset(d,1,&d->ep0);
    return FALSE;
  }
  if (len && rt&0x80)
    MemCpy(buf,b,len);
  return TRUE;
}

U32 *UsbCtx(CUsbDev *d,I64 i)
{//Input context entry: 0 slot, else endpoint DCI i.
  return (d->in_ctx+(i+1)*d->hc->csz)(U32 *);
}

Bool XhciInit(CXhci *h)
{
  I64 bar,i,x,v,n;
  U64 *sp;
  bar=PCIReadU32(h->bus,h->pdev,h->fun,0x10);
  if (bar&1) return FALSE;
  if (bar>>1&3==2)
    bar|=PCIReadU32(h->bus,h->pdev,h->fun,0x14)<<32;
  bar&=~0xF;
  UsbLog("xHCI %02X:%02X.%d BAR %X\n",h->bus,h->pdev,h->fun,bar);
  if (!bar || !(h->cap=MmioMap(bar,0x10000))) {
    UsbLog("xHCI BAR not mapped\n");
    return FALSE;
  }
  PCIWriteU16(h->bus,h->pdev,h->fun,4,PCIReadU16(h->bus,h->pdev,h->fun,4)|6);
  h->op=h->cap+(XRd(h->cap,0)&0xFF);
  h->rt=h->cap+(XRd(h->cap,0x18)&~0x1F);
  h->db=h->cap+(XRd(h->cap,0x14)&~3);
  v=XRd(h->cap,4);
  h->slots=v&0xFF;
  h->ports=v>>24&0xFF;
  if (h->slots>USB_DEV_MAX) h->slots=USB_DEV_MAX;
  v=XRd(h->cap,0x10);
  h->csz=32;
  if (v&4) h->csz=64;
  UsbLog("xHCI ports %d slots %d csz %d, BIOS handoff\n",h->ports,h->slots,h->csz);
//Take the controller from the BIOS (USB legacy support capability).
  x=(v>>16&0xFFFF)*4;
  while (x) {
    n=XRd(h->cap,x);
    if (n&0xFF==1) {
      if (n&(1<<16)) {
	*(h->cap+x+3)(U8 *)=1;
	if (!XWait(h->cap,x,1<<16,0,2.0))
	  UsbLog("xHCI BIOS did not let go\n");
      }
      XWr(h->cap,x+4,0xE0000000); //SMIs off, clear their status
      break;
    }
    if (!(n>>8&0xFF)) break;
    x+=(n>>8&0xFF)*4;
  }
  UsbLog("xHCI halt and reset\n");
  XWr(h->op,0,XRd(h->op,0)&~1);
  if (!XWait(h->op,4,1,1,1.0)) {
    UsbLog("xHCI will not halt\n");
    return FALSE;
  }
  XWr(h->op,0,2);
  Busy(2000);
  if (!XWait(h->op,0,2,0,2.0) || !XWait(h->op,4,1<<11,0,2.0)) {
    UsbLog("xHCI reset failed\n");
    return FALSE;
  }
  XWr(h->op,0x38,h->slots);
  h->dcbaa=CAllocAligned(2048,4096); //This, the next and the contexts: within one page
  v=XRd(h->cap,8);
  n=(v>>27&31)|(v>>21&31)<<5;
  if (n) {
    sp=CAllocAligned(n*8,4096);
    for (i=0;i<n;i++)
      sp[i]=CAllocAligned(4096,4096)(I64);
    h->dcbaa[0]=sp(I64);
  }
  XWr64(h->op,0x30,h->dcbaa(I64));
  RingInit(&h->cmd);
  XWr64(h->op,0x18,h->cmd.trb(I64)|1);
  h->evt=CAllocAligned(USB_TRBS*16,1024);
  h->evt_idx=0;
  h->evt_cyc=1;
  h->erst=CAllocAligned(64,64);
  h->erst[0]=h->evt(I64)&0xFFFFFFFF;
  h->erst[1]=h->evt(I64)>>32;
  h->erst[2]=USB_TRBS;
  XWr(h->rt,0x28,1);
  XWr64(h->rt,0x38,h->evt(I64));
  XWr64(h->rt,0x30,h->erst(I64));
  UsbLog("xHCI start, %d scratchpads\n",n);
  XWr(h->op,0,1);
  if (!XWait(h->op,4,1,0,1.0)) {
    UsbLog("xHCI will not run\n");
    return FALSE;
  }
  return TRUE;
}

I64 XPortReset(CXhci *h,I64 p)
{//Returns the port speed (1 FS, 2 LS, 3 HS, 4+ SS), 0 if nothing usable.
  I64 off=0x400+p*0x10,v=XRd(h->op,off);
  if (!(v&1)) return 0;
  UsbLog("USB port %d: PORTSC %08X\n",p+1,v);
  if (v&2 && v>>10&15>=4) {//USB 3 link is already up
    //Clear the change flags, as below: else UsbHotPlug takes "connected at start-up" for a
    //stick pulled out and put back, and the drive we started from loses its letter.
    XWr(h->op,off,(v&0x0E00C3E0)|0x00FE0000);
    return v>>10&15;
  }
  XWr(h->op,off,(v&0x0E00C3E0)|0x10|0x00FE0000);
  XRest(h->op,off,1<<21,1<<21,0.5);
  v=XRd(h->op,off);
  XWr(h->op,off,(v&0x0E00C3E0)|0x00FE0000);
  UsbRest(20);
  v=XRd(h->op,off);
  if (!(v&2)) return 0;
  return v>>10&15;
}

Bool UsbCfgEps(CUsbDev *d,U8 *c,I64 len)
{//Pick a storage interface, or boot keyboard and/or boot mouse interfaces.
  I64 i=0,cls,sub,pro,a,mps,iv,x,dci,maxdci=1,typ,cur=0;
  CUsbRing *r;
  U32 *ic=d->in_ctx,*e,*s;
  MemSet(d->in_ctx,0,33*d->hc->csz);
  while (i+2<=len && c[i]) {
    if (c[i+1]==4) {
      cls=c[i+5]; sub=c[i+6]; pro=c[i+7];
      cur=0;
      if (c[i+3]) {//Alternate setting: skip
      } else if (cls==8 && sub==6 && pro==0x50) {
	if (!d->kind && !d->dci_intr && !d->dci_ms) {
	  d->kind=USBK_STOR; d->iface=c[i+2]; cur=USBK_STOR;
	}
      } else if (cls==3 && sub==1 && d->kind!=USBK_STOR) {
	if (pro==1 && !d->dci_intr) {
	  d->iface=c[i+2]; cur=USBK_KBD;
	} else if (pro==2 && (!d->dci_ms || d->ms_abs)) {
	  //A boot mouse wins over a tablet guess (Apple's keyboard and trackpad device has both)
	  if (d->dci_ms) {
	    ic[1]&=~(1<<d->dci_ms);
	    d->dci_ms=0;
	  }
	  d->ms_iface=c[i+2]; cur=USBK_MS; d->ms_abs=FALSE;
	}
      } else if (cls==3 && !sub && !d->dci_ms && d->kind!=USBK_STOR) {
	d->ms_iface=c[i+2]; cur=USBK_MS; d->ms_abs=TRUE; //Maybe a tablet: checked after config
      }
    } else if (c[i+1]==5 && cur && c[i+3]&3>=2) {
      a=c[i+2];
      mps=(c[i+4]|c[i+5]<<8)&0x7FF;
      dci=(a&15)*2;
      if (a&0x80) dci++;
      typ=0;
      if (c[i+3]&3==2 && cur==USBK_STOR) {
	if (a&0x80) {
	  typ=6; d->dci_in=dci; d->ep_in=a; RingInit(&d->bin);
	  e=UsbCtx(d,dci); e[2]=d->bin.trb(I64)&0xFFFFFFFF|1;
	  e[3]=d->bin.trb(I64)>>32;
	} else {
	  typ=2; d->dci_out=dci; d->ep_out=a; RingInit(&d->bout);
	  e=UsbCtx(d,dci); e[2]=d->bout.trb(I64)&0xFFFFFFFF|1;
	  e[3]=d->bout.trb(I64)>>32;
	}
	e[4]=mps;
      } else if (c[i+3]&3==3 && a&0x80 &&
	    ((cur==USBK_KBD && !d->dci_intr) || (cur==USBK_MS && !d->dci_ms))) {
	if (cur==USBK_KBD) {
	  d->dci_intr=dci; r=&d->intr;
	} else {
	  d->dci_ms=dci; r=&d->ms;
	  if (d->ms_abs) d->ms_len=ClampI64(mps,8,64);
	  else d->ms_len=8;
	}
	typ=7; RingInit(r);
	e=UsbCtx(d,dci); e[2]=r->trb(I64)&0xFFFFFFFF|1;
	e[3]=r->trb(I64)>>32;
	x=c[i+6];
	if (d->speed>=3)
	  iv=x-1;
	else {
	  iv=3;
	  while (x>1) {x>>=1; iv++;}
	}
	if (iv<0) iv=0;
	if (iv>10) iv=10;
	e[0]=iv<<16;
	e[4]=mps|mps<<16;
      }
      if (typ) {
	e[1]=3<<1|typ<<3|mps<<16;
	ic[1]|=1<<dci;
	if (dci>maxdci) maxdci=dci;
      }
    }
    i+=c[i];
  }
  if (d->kind==USBK_STOR && (!d->dci_in || !d->dci_out)) d->kind=0;
  if (!d->kind) {
    if (d->dci_intr)
      d->kind=USBK_KBD;
    else if (d->dci_ms)
      d->kind=USBK_MS;
  }
  if (!d->kind) return FALSE;
  ic[1]|=1;
  s=UsbCtx(d,0);
  s[0]=d->speed<<20|maxdci<<27;
  s[1]=(d->port+1)<<16;
  return XCmd(d->hc,d->in_ctx(I64)&0xFFFFFFFF,d->in_ctx(I64)>>32,0,
	12<<10|d->slot<<24)==1;
}

Bool usb_patient=FALSE;	//UsbScsi asks again after a timeout: it isn't worth a line in the log
Bool XUsbBulk(CUsbDev *d,Bool in,U8 *buf,I64 len)
{
  CXhci *h=d->hc;
  CUsbRing *r=&d->bout;
  I64 dci=d->dci_out,cc,a;
  if (in) {
    r=&d->bin;
    dci=d->dci_in;
  }
  a=(r->trb+r->idx*4)(I64);
  RingPut(r,buf(I64)&0xFFFFFFFF,buf(I64)>>32,len,1<<10|1<<5);
  XWr(h->db,d->slot*4,dci);
  if (!EvtWait(h,32,d->slot,dci,3.0,a,a,d)) {
    if (!usb_patient) UsbLog("USB bulk timeout\n");
    XEpSkip(d,dci,r);
    d->timeouts++;
    return FALSE;
  }
  d->timeouts=0;
  cc=usb_ev[2]>>24;
  if (cc==1 || cc==13) {
    usb_left=usb_ev[2]&0xFFFFFF;
    return TRUE;
  }
//A stall, babble or lost packets: the endpoint stands still. Clear it on both sides.
  UsbEpReset(d,dci,r);
  if (in)
    XUsbCtl(d,2,1,0,d->ep_in,0,NULL);
  else
    XUsbCtl(d,2,1,0,d->ep_out,0,NULL);
  return FALSE;
}

#include "DskUsbL"

Bool UsbCtl(CUsbDev *d,I64 rt,I64 req,I64 val,I64 idx,I64 len,U8 *buf)
{//Control transfer on endpoint 0, any controller. len<=512.
  if (d->lhc)
    return LCtl(d,rt,req,val,idx,len,buf);
  return XUsbCtl(d,rt,req,val,idx,len,buf);
}

Bool UsbBulk(CUsbDev *d,Bool in,U8 *buf,I64 len)
{//Bulk transfer, any controller. len<=64 KiB. A short one is no error: see usb_left.
  usb_left=0;
  if (d->lhc)
    return LBulk(d,in,buf,len);
  return XUsbBulk(d,in,buf,len);
}

U0 XStorRenew(CUsbDev *d)
{//Both bulk endpoints of a disk from the start: packets count from 0 again on our side too.
//Only taking an endpoint out and putting it back does that when it isn't halted.
  U32 *ic=d->in_ctx,*e;
  I64 i,m=1<<d->dci_in|1<<d->dci_out,dci=d->dci_in,a;
  CUsbRing *r=&d->bin;
  for (i=0;i<2;i++) {
    XCmd(d->hc,0,0,0,15<<10|dci<<16|d->slot<<24); //Stop Endpoint
    a=(r->trb+r->idx*4)(I64);
    e=UsbCtx(d,dci);
    e[2]=a&0xFFFFFFFF|r->cyc;
    e[3]=a>>32;
    dci=d->dci_out;
    r=&d->bout;
  }
  ic[0]=m;
  ic[1]=m|1;
  if (XCmd(d->hc,d->in_ctx(I64)&0xFFFFFFFF,d->in_ctx(I64)>>32,0,
	12<<10|d->slot<<24)!=1)		//Configure Endpoint
    UsbLog("USB disk: endpoints not renewed\n");
  ic[0]=0;
}

U0 UsbStorReset(CUsbDev *d)
{//The disk and we no longer agree where in a command we are: "reset recovery" of the bulk-only
//transport. Without it a disk may refuse every command from here on.
  if (d->hc && !(XRd(d->hc->op,0x400+d->port*0x10)&1))
    return;				//Unplugged: nobody there to answer
  if (d->lhc && !LHere(d)) return;
  UsbLog("USB disk: transport reset\n");
  if (!UsbCtl(d,0x21,0xFF,0,d->iface,0,NULL))
    return;
  if (d->lhc) {
    LHaltClear(d,TRUE);
    LHaltClear(d,FALSE);
  } else {
    XUsbCtl(d,2,1,0,d->ep_in,0,NULL);
    XUsbCtl(d,2,1,0,d->ep_out,0,NULL);
    XStorRenew(d);
  }
}

Bool UsbScsi(CUsbDev *d,U8 *cdb,I64 cl,I64 len,Bool in,F64 secs=0)
{//One bulk-only transport command. Data goes through d->buf (64 KiB). TRUE: the disk says it
//went well. Whether all of the data came is in d->left and d->residue.
//secs: some commands take long. Only after so many seconds without an answer it counts as hanging.
  U8 *c=d->ctl,*w=d->ctl+64;
  U32 *cw=c,*ww=w;
  F64 t,end=DskNow+secs;
  Bool ok;
  if (d->torn) {
    d->torn=FALSE;
    UsbStorReset(d);
  }
  MemSet(c,0,128);
  cw[0]=0x43425355;
  cw[1]=++d->tag;
  cw[2]=len;
  if (in) c[12]=0x80;
  c[14]=cl;
  MemCpy(c+15,cdb,cl);
  d->left=0;
  d->residue=0;
  d->no_csw=FALSE;
  if (!UsbBulk(d,FALSE,c,31))
    goto us_reset;
  if (len) {
    if (UsbBulk(d,in,d->buf,len))
      d->left=usb_left;
    else {
      d->left=len;
      if (d->timeouts) goto us_reset; //A stall still sends the CSW; a timeout doesn't
    }
  }
us_status:
  t=DskNow;
  usb_patient=t+3<end;
  ok=UsbBulk(d,TRUE,w,13);
  usb_patient=FALSE;
  if (!ok) {
    if (d->timeouts && DskNow<end && DskNow>t+1) goto us_status;	//Still at work. (Pulled out: that fails at once)
    if (d->timeouts || !UsbBulk(d,TRUE,w,13)) goto us_reset;
  } else if (usb_left==13) {//Some disks send an empty packet first
    if (!UsbBulk(d,TRUE,w,13)) goto us_reset;
  }
//All 13 bytes, for this command, and not "phase error" (2)
  if (usb_left || ww[0]!=0x53425355 || ww[1]!=d->tag || w[12]>1)
    goto us_reset;
  d->residue=ww[2];
  return !w[12];
us_reset:
  d->no_csw=TRUE;
  UsbStorReset(d);
  return FALSE;
}

I64 UsbBE32(U8 *p)
{
  return p[0]<<24|p[1]<<16|p[2]<<8|p[3];
}

Bool UsbStorInit(CUsbDev *d)
{
  U8 cdb[16];
  I64 i;
  Bool empty=FALSE;
//UsbStorTake asks again later: some disks need seconds to start. Not when it gave no answer at all,
//because each of those waits takes seconds, and not when the answer was clear.
  d->init_n++;
  d->init_round=usb_round;
  if (!d->buf) {
    if (d->lhc)
      d->buf=LAlloc(65536,65536);
    else
      d->buf=CAllocAligned(65536,65536);
  }
  MemSet(cdb,0,16);
  cdb[0]=0x12; cdb[4]=36; //INQUIRY
  MemSet(d->model,0,25);
  if (UsbScsi(d,cdb,6,36,TRUE)) {
    MemCpy(d->model,d->buf+8,24);
    UsbLog("USB disk: %.8s %.16s\n",d->buf+8,d->buf+16);
  }
  for (i=0;i<8;i++) {
    UsbLog("USB disk: test unit ready %d\n",i);
    MemSet(cdb,0,16); //TEST UNIT READY
    if (UsbScsi(d,cdb,6,0,FALSE)) break;
    cdb[0]=3; cdb[4]=18; //REQUEST SENSE
    empty=FALSE;
    if (UsbScsi(d,cdb,6,18,TRUE) && d->buf[2]&15==2 && d->buf[12]==0x3A) empty=TRUE;
    UsbRest(100);
  }
  MemSet(cdb,0,16);
  cdb[0]=0x25; //READ CAPACITY(10)
  if ((!UsbScsi(d,cdb,10,8,TRUE) || d->left) && (!UsbScsi(d,cdb,10,8,TRUE) || d->left)) {
    UsbLog("USB disk: no capacity\n");
    if (d->timeouts || empty) d->init_n=USB_INIT_MAX;	//empty: a card reader without a card
    return FALSE;
  }
  d->blks=UsbBE32(d->buf)+1;
  if (UsbBE32(d->buf)==0xFFFFFFFF) {//Our commands can't reach further, and its end is unknown
    UsbLog("USB disk: over 2 TB, unsupported\n");
    d->init_n=USB_INIT_MAX;
    return FALSE;
  }
  if (UsbBE32(d->buf+4)!=BLK_SIZE) {
    UsbLog("USB disk: block size %d unsupported\n",UsbBE32(d->buf+4));
    d->init_n=USB_INIT_MAX;
    return FALSE;
  }
  UsbLog("USB disk: %d blocks\n",d->blks);
  d->stor_ok=TRUE;
  return TRUE;
}

I64 UsbSenseKey(CUsbDev *d)
{//Why did the last command fail? 0 to 15, or -1: the answer makes no sense.
  U8 cdb[16];
  I64 n;
  MemSet(cdb,0,16);
  cdb[0]=3; cdb[4]=18; //REQUEST SENSE
  MemSet(d->buf,0,18);
  if (!UsbScsi(d,cdb,6,18,TRUE)) return -1;
  n=18-d->left;
  if (d->residue>d->left) n=18-d->residue;
  if (n<8) return -1; //Both formats have 8 bytes at least
  switch (d->buf[0]&0x7F) {
    case 0x70:
    case 0x71: return d->buf[2]&15;
    case 0x72:
    case 0x73: return d->buf[1]&15;
  }
  return -1;
}

Bool UsbReady(CUsbDev *d)
{//After a reset: does it answer, and is it ready? The first answer may only say "I was reset".
  U8 cdb[16];
  I64 i;
  for (i=0;i<3;i++) {
    MemSet(cdb,0,16); //TEST UNIT READY
    if (UsbScsi(d,cdb,6,0,FALSE)) return TRUE;
    if (d->no_csw || UsbSenseKey(d)<0) return FALSE;
  }
  return FALSE;
}

extern U0 UsbUnsure(Bool on);

Bool UsbFlush(CUsbDev *d)
{//Have the disk write down what it still keeps in its own memory, as the SATA and NVMe drivers do
//after each write: else a power cut loses writes in any order. Under UsbLock. FALSE: it may not be
//written. Many sticks don't know the command, and have nothing to write down: those that say so clearly
//aren't asked again. A stick that hangs, or whose answer says nothing, may have lost what it had taken.
//One that never confirmed a flush is different: it may be a stick that answers nonsense to a command it
//doesn't know. It can be written, the user is told once, and it is asked again each time.
  U8 cdb[16];
  I64 key=0,code,tries;
  F64 t;
  Bool again=FALSE;
  if (d->no_sync) {
    if (d->unsure && d->written) UsbUnsure(TRUE);
    return TRUE;
  }
  for (tries=0;tries<2;tries++) {
    MemSet(cdb,0,16);
    cdb[0]=0x35; //SYNCHRONIZE CACHE(10)
    t=DskNow;
    if (UsbScsi(d,cdb,10,0,FALSE,30)) {
      t=DskNow-t;
      if (t>3 && t>d->sync_max*2) {//Few lines: each new one has BootLog.HC write its file again, which needs flushes
	d->sync_max=t;
	UsbLog("USB disk: it needed %d seconds for a flush\n",ToI64(t));
      }
      d->sync_ok=TRUE;	//That is true for all it was given before, too
      if (d->unsure) {
	d->unsure=FALSE;
	UsbUnsure(FALSE);
	UsbLog("USB disk: it confirms flushes now\n");
      }
      return TRUE;
    }
    if (d->no_csw) {
      if (UsbReady(d)) {
	d->timeouts=0;	//It can still be read
	UsbLog("USB disk: no answer to the flush command in %d seconds\n",ToI64(DskNow-t));
      } else
	UsbLog("USB disk: no answer to the flush command, nor after a reset\n");
      return FALSE;
    }
    key=UsbSenseKey(d);
    again=key==2;	//"Not ready": it did nothing yet
    if (key==6) {//Something has changed. 28: the medium, 29: it was reset. What it had taken may be gone
      if ((d->buf[0]&0x7F)<0x72) code=d->buf[12];
      else code=d->buf[2];
      again=code!=0x28 && code!=0x29;
    }
    if (key==5 && !d->sync_ok) {//"Illegal request"
      UsbLog("USB disk: it doesn't know the flush command. Not asked again\n");
      d->no_sync=TRUE;
      if (d->unsure) {
	d->unsure=FALSE;
	UsbUnsure(FALSE);
      }
      return TRUE;
    }
    if (!again) tries=2; //A second "fine" would be about what came after the loss, and hide it
  }
  if (!d->sync_ok && key!=3 && key!=4 && (key!=6 || again)) {//3 and 4: broken. 6 without again: a loss
    if (!d->unsure) {	//Once: each new line has BootLog.HC write its file again
      d->unsure=TRUE;
      UsbLog("USB disk: it doesn't confirm a flush, sense key %d. Written all the same\n",key);
    }
    if (d->written) UsbUnsure(TRUE);
    return TRUE;
  }
  UsbLog("USB disk: flush failed, sense key %d\n",key);
  return FALSE;
}

U0 UsbSyncAsk(CUsbDev *d)
{//Does it take the flush command? Asked while it is mounted: nothing was written yet, so nothing can
//be lost. Who says that it doesn't know the command isn't asked again. Nor is who hangs twice: each more
//try would cost seconds, and the reset after it what the stick had taken. Any other error may pass: UsbFlush
//asks again. Who did it once and fails later has failed.
  U8 cdb[16];
  I64 key=-1,tries;
  Bool again=TRUE;
  if (d->sync_asked) return;
  d->sync_asked=TRUE;
  for (tries=0;tries<2 && again;tries++) {
    again=FALSE;
    MemSet(cdb,0,16);
    cdb[0]=0x35; //SYNCHRONIZE CACHE(10)
    if (UsbScsi(d,cdb,10,0,FALSE)) {	//3 s at most
      d->sync_ok=TRUE;
      return;
    }
    if (d->no_csw) {
      if (!UsbReady(d)) {
	UsbLog("USB disk: no answer to the flush command, nor after a reset\n");
	return;
      }
      d->timeouts=0;
      key=-2;	//It hung
      again=TRUE;
    } else {
      key=UsbSenseKey(d);
      if (key==2 || key==6 || key==11) again=TRUE;
    }
  }
  if (key==3 || key==4) return;	//Its memory or the disk itself is broken: UsbFlush will refuse
  if (key==5) {
    UsbLog("USB disk: it doesn't know the flush command. Not asked again\n");
    d->no_sync=TRUE;
  } else if (key==-2) {
    UsbLog("USB disk: it hangs at the flush command. Not asked again\n");
    d->no_sync=TRUE;
    d->unsure=TRUE;
  } else
    UsbLog("USB disk: no good answer to the flush command, sense key %d. Asked again when it is written\n",key);
}

Bool usb_io_err=FALSE;	//Set when a block couldn't be read or written, for UsbMountStor

Bool UsbXferDo(CUsbDev *d,U8 *buf,I64 blk,I64 cnt,Bool wr)
{//Under UsbLock
  U8 cdb[16];
  I64 n,tries;
  while (cnt>0) {
    n=cnt;
    if (n>128) n=128;
    MemSet(cdb,0,16);
    if (wr) {
      d->written=TRUE;
      cdb[0]=0x2A;
      MemCpy(d->buf,buf,n<<BLK_SIZE_BITS);
    } else
      cdb[0]=0x28;
    cdb[2]=blk>>24; cdb[3]=blk>>16; cdb[4]=blk>>8; cdb[5]=blk;
    cdb[7]=n>>8; cdb[8]=n;
    tries=3;
//Less data than asked for is an error, also when the disk calls it a success: the rest of
//d->buf is still from an earlier read.
    while (!UsbScsi(d,cdb,10,n<<BLK_SIZE_BITS,!wr) || d->left || d->residue)
      if (!--tries || d->timeouts>=2) {
	UsbLog("USB disk I/O error at %d (missing %d, disk says %d)\n",blk,d->left,d->residue);
	if (d->timeouts || ++d->io_errs>=3) {
//Not answering, or failing every time (a pulled stick on EHCI/OHCI gives errors, not
//timeouts): give up on it, so each read fails at once instead of trying and logging again.
	  d->dead=TRUE;
	  UsbLog("USB disk stopped answering; it is off until unplugged or restart\n");
	}
	usb_io_err=TRUE;
	return FALSE;
      }
    d->io_errs=0;
    if (!wr)
      MemCpy(buf,d->buf,n<<BLK_SIZE_BITS);
    buf+=n<<BLK_SIZE_BITS;
    blk+=n;
    cnt-=n;
  }
  if (wr==TRUE) return UsbFlush(d);
  return TRUE;
}

public Bool UsbXfer(U8 *buf,I64 blk,I64 cnt,Bool wr)
{//Block transport for the USB disk. Called under the BlkDev lock. wr: TRUE write and flush, 2 only
//write, see BlkWriteLater.
  CUsbDev noreg *d;	//The catch needs them
  I64 noreg lock_n,noreg gen=usb_stor_gen;
  Bool noreg res=FALSE;
  if (!usb_stor)
    return FALSE;
  UsbLock;
  lock_n=usb_lock_n;
//While we waited for the lock the disk may have been pulled out and another put in: this
//block isn't for that one.
  d=usb_stor;
  if (gen==usb_stor_gen && d && !d->dead && blk>=0 && cnt>=0 && blk+cnt<=d->blks)
    try
      res=UsbXferDo(d,buf,blk,cnt,wr);
    catch {	//Not ours to take, but the lock mustn't stay behind
      if (usb_lock_task==Fs) {
	d->torn=TRUE;
	usb_patient=FALSE;
	if (usb_polling==2) usb_polling=0;
	usb_lock_n=lock_n;
	UsbUnlock;
      }
    }
  UsbUnlock;
  return res;
}

U0 UsbUnsure(Bool on)
{//For StartUp/DiskWatch.HC, which tells the user, and for who needs to know that a flush proves nothing
  I64 i;
  CBlkDev *bd;
  for (i=0;i<BLKDEVS_NUM;i++) {
    bd=&blkdev.blkdevs[i];
    if (bd->bd_signature==BD_SIGNATURE_VAL && bd->type==BDT_NVME && bd->RAM_dsk==&UsbXfer) {
      if (on) bd->flags|=BDF_FLUSH_UNSURE;
      else bd->flags&=~BDF_FLUSH_UNSURE;
    }
  }
}

U0 UsbSlotFree(CUsbDev *d)
{//An xHCI device is gone, or never worked: give back its slot (there are few) and its memory.
//If the controller doesn't confirm, the memory stays its own: it may still write there.
  PadGone(d);
  CXhci *h=d->hc;
  I64 cc=XCmd(h,0,0,0,10<<10|d->slot<<24); //Disable Slot
  if (cc!=1) {
    UsbLog("USB port %d: slot %d not given back, code %d\n",d->port+1,d->slot,cc);
    return;
  }
  h->dcbaa[d->slot]=0;
  Free(d->in_ctx);   d->in_ctx=NULL;
  Free(d->out_ctx);  d->out_ctx=NULL;
  Free(d->ctl);      d->ctl=NULL;
  Free(d->buf);      d->buf=NULL;
  Free(d->ep0.trb);  d->ep0.trb=NULL;
  Free(d->bin.trb);  d->bin.trb=NULL;
  Free(d->bout.trb); d->bout.trb=NULL;
  Free(d->intr.trb); d->intr.trb=NULL;
  Free(d->ms.trb);   d->ms.trb=NULL;
}

I64 XHubSetup(CUsbDev *d)
{//A hub: configure it, tell the controller it is a hub, power its ports.
//Returns the number of ports, 0 if it failed.
  U8 b[16];
  I64 n,i,wait;
  U32 *ic=d->in_ctx,*s;
  if (!UsbCtl(d,0,9,d->cfg,0,0,NULL)) return 0;
  if (!UsbCtl(d,0xA0,6,0x2900,0,9,b)) return 0;	//Hub descriptor
  n=b[2];
  if (n>15) n=15;
  wait=b[5]*2+100;				//Power on to power good, in ms
  MemSet(d->in_ctx,0,33*d->hc->csz);
  ic[1]=1;					//Change the slot context only
  s=UsbCtx(d,0);
  s[0]=d->x_route|d->speed<<20|1<<26|1<<27;	//Hub, one context entry
  s[1]=(d->port+1)<<16|n<<24;			//Root port, number of ports
  s[2]=d->x_tt_slot|d->x_tt_port<<8;
  if (XCmd(d->hc,d->in_ctx(I64)&0xFFFFFFFF,d->in_ctx(I64)>>32,0,
	12<<10|d->slot<<24)!=1)		//Configure Endpoint
    UsbLog("USB hub: controller refused the hub settings\n");
  for (i=1;i<=n;i++)
    UsbCtl(d,0x23,3,8,i,0,NULL);		//SET_FEATURE PORT_POWER
  UsbRest(wait);
  d->hub_n=n;
  UsbLog("USB hub on port %d, route %X: %d ports\n",d->port+1,d->x_route,n);
  return n;
}

I64 XHubPortReset(CUsbDev *d,I64 i)
{//Reset hub port i if something is plugged in. Returns its speed as xHCI numbers them
//(1 full, 2 low, 3 high), 0 if nothing usable.
  U8 st[4];
  I64 v,k;
  if (!UsbCtl(d,0xA3,0,0,i,4,st)) return 0;	//GET_STATUS
  v=st[0]|st[1]<<8;
  if (!(v&1)) return 0;				//Nothing connected
  UsbCtl(d,0x23,3,4,i,0,NULL);			//SET_FEATURE PORT_RESET
  for (k=0;k<50;k++) {
    UsbRest(10);
    if (!UsbCtl(d,0xA3,0,0,i,4,st)) return 0;
    if (!(st[0]&0x10) && st[2]&0x10) break;	//Reset over, and reported
  }
  UsbCtl(d,0x23,1,20,i,0,NULL);			//Clear C_PORT_RESET
  UsbCtl(d,0x23,1,16,i,0,NULL);			//Clear C_PORT_CONNECTION
  d->hub_chg&=~(1<<i);				//That was us. Bit 16 stays: UsbHubLook goes on from there
  v=st[0]|st[1]<<8;
  UsbLog("USB hub port %d: status %04X\n",i,v);
  if (!(v&2)) return 0;				//Not enabled
  UsbRest(20);
  if (v&0x200) return 2;
  if (v&0x400) return 3;
  return 1;
}

extern Bool UsbAttach(CXhci *h,I64 port,I64 speed,I64 route=0,I64 tt_slot=0,I64 tt_port=0,
	I64 tier=0,CUsbDev *up=NULL,I64 up_port=0);

U0 XHubPort(CUsbDev *u,I64 i)
{//Reset and attach what is on port i of hub u, if anything.
  I64 sp=XHubPortReset(u,i),r=u->x_route|i<<(4*u->x_tier),n=u->x_tier+1;
  if (!sp) return;
  usb_mute=FALSE;
  if (u->speed==3 && sp<3)		//Slow device, high-speed hub: its translator
    UsbAttach(u->hc,u->port,sp,r,u->slot,i,n,u,i);
  else if (sp<3)			//Translated further up, if at all
    UsbAttach(u->hc,u->port,sp,r,u->x_tt_slot,u->x_tt_port,n,u,i);
  else
    UsbAttach(u->hc,u->port,sp,r,0,0,n,u,i);
}

Bool UsbAttach(CXhci *h,I64 port,I64 speed,I64 route=0,I64 tt_slot=0,I64 tt_port=0,
	I64 tier=0,CUsbDev *up=NULL,I64 up_port=0)
{//A device on root port "port", or behind hubs on it: then route is the hub ports on the way,
//4 bits each, nearest the root first, and tier the number of hubs. A slow device behind a
//high-speed hub goes through that hub's translator (tt_slot, tt_port).
  CUsbDev *d;
  I64 cc,mps,len,i;
  Bool hub,reuse;
  U8 desc[512];
  U32 *ic,*s,*e;
  for (i=0;i<usb_dev_cnt;i++)	//An unplugged device's entry is free again
    if (usb_dev[i].gone) break;
  reuse=i<usb_dev_cnt;
  if (!reuse && usb_dev_cnt>=USB_DEV_MAX) return FALSE;
  UsbLog("USB port %d: speed %d, enable slot\n",port+1,speed);
  cc=XCmd(h,0,0,0,9<<10); //Enable Slot
  if (cc!=1) {
    UsbLog("USB enable slot failed %d\n",cc);
    return FALSE;
  }
  d=&usb_dev[i];
  MemSet(d,0,sizeof(CUsbDev));
  d->gone=TRUE; //Until it works: then the entry counts
  d->hc=h;
  d->slot=usb_ev[3]>>24;
  d->port=port;
  d->speed=speed;
  d->x_route=route;
  d->x_tier=tier;
  d->x_tt_slot=tt_slot;
  d->x_tt_port=tt_port;
  d->up=up;
  d->up_port=up_port;
  d->in_ctx=CAllocAligned(33*h->csz,4096);
  d->out_ctx=CAllocAligned(32*h->csz,4096);
  d->ctl=CAllocAligned(1024,1024);
  h->dcbaa[d->slot]=d->out_ctx(I64);
  RingInit(&d->ep0);
  switch (speed) {
    case 3: mps=64;  break;
    case 1:
    case 2: mps=8;   break;
    default: mps=512;
  }
  ic=d->in_ctx;
  ic[1]=3;
  s=UsbCtx(d,0);
  s[0]=route|speed<<20|1<<27;
  s[1]=(port+1)<<16;
  s[2]=tt_slot|tt_port<<8;
  e=UsbCtx(d,1);
  e[1]=3<<1|4<<3|mps<<16;
  e[2]=d->ep0.trb(I64)&0xFFFFFFFF|1;
  e[3]=d->ep0.trb(I64)>>32;
  e[4]=8;
  if (XCmd(h,d->in_ctx(I64)&0xFFFFFFFF,d->in_ctx(I64)>>32,0,
	11<<10|d->slot<<24)!=1) {
    UsbLog("USB port %d: address failed\n",port+1);
    usb_mute=TRUE;
    goto ua_fail;
  }
  UsbRest(10);
  if (!UsbCtl(d,0x80,6,0x100,0,8,desc)) {
    UsbLog("USB port %d: no descriptor\n",port+1);
    usb_mute=TRUE;
    goto ua_fail;
  }
  if (speed<3 && desc[7] && desc[7]!=mps) {//Full speed: fix EP0 size
    mps=desc[7];
    ic[0]=0;
    ic[1]=2;
    e[1]=e[1]&0xFFFF|mps<<16;
    XCmd(h,d->in_ctx(I64)&0xFFFFFFFF,d->in_ctx(I64)>>32,0,
	  13<<10|d->slot<<24);
  }
  UsbLog("USB port %d: class %d, EP0 %d bytes\n",port+1,desc[4],desc[7]);
  hub=desc[4]==9;
  if (!UsbCtl(d,0x80,6,0x200,0,9,desc)) goto ua_fail;
  len=desc[2]|desc[3]<<8;
  if (len>512) len=512;
  if (!UsbCtl(d,0x80,6,0x200,0,len,desc)) goto ua_fail;
  d->cfg=desc[5];
  if (hub) {
    if (tier>=5 || speed>3) {	//The route has room for 5 hubs
      UsbLog("USB port %d: a USB 3 hub, or more than 5 hubs deep: not supported yet\n",port+1);
      goto ua_fail;
    }
    UsbHubEp(d,desc,len);
    if (!XHubSetup(d)) goto ua_fail;
    d->gone=FALSE;
    if (!reuse) usb_dev_cnt++;
    UsbHubAdd(d);
    for (i=1;i<=d->hub_n;i++)
      XHubPort(d,i);
    return TRUE;
  }
  if (!UsbCfgEps(d,desc,len)) {
    UsbLog("USB port %d: not a disk, keyboard or mouse\n",port+1);
    goto ua_fail;
  }
  UsbLog("USB port %d: kind %d, set config\n",port+1,d->kind);
  if (!UsbCtl(d,0,9,d->cfg,0,0,NULL)) goto ua_fail;
  d->gone=FALSE;
  if (!reuse) usb_dev_cnt++;
  if (d->dci_intr) {
    UsbCtl(d,0x21,0x0B,0,d->iface,0,NULL); //Boot protocol
    UsbCtl(d,0x21,0x0A,0,d->iface,0,NULL); //No idle reports
    UsbLog("USB keyboard on port %d\n",port+1);
    UsbIntrQue(d);
  }
  if (d->dci_ms && d->ms_abs && !UsbTabSetup(d,&UsbCtl)) {
    UsbLog("USB port %d: HID device, not a pointer or game controller we know\n",port+1);
    d->dci_ms=0;
  }
  if (d->dci_ms) {
    if (!d->ms_abs && !UsbCtl(d,0x21,0x0B,0,d->ms_iface,0,NULL)) //Boot protocol: mice only
      UsbLog("USB port %d: mouse refused boot protocol\n",port+1);
    if (!UsbCtl(d,0x21,0x0A,0,d->ms_iface,0,NULL))
      UsbLog("USB port %d: mouse refused set idle\n",port+1);
    if (d->pad)
      UsbLog("USB game controller on port %d\n",port+1);
    else if (d->ms_abs)
      UsbLog("USB tablet on port %d\n",port+1);
    else
      UsbLog("USB mouse on port %d\n",port+1);
    UsbMsQue(d);
  }
  if (d->kind==USBK_STOR && !usb_stor) {
    if (UsbStorInit(d))
      usb_stor=d;
  }
  return TRUE;
ua_fail:
  UsbSlotFree(d);
  return FALSE;
}

U0 UsbStallClear(CUsbDev *d,I64 dci)
{//A keyboard or mouse that stalled goes on stalling until it is told to stop. If it doesn't
//even answer that three times, leave it: each time takes seconds.
  if (d->timeouts<3 && !XUsbCtl(d,2,1,0,dci>>1|0x80,0,NULL))
    d->timeouts++;
}

U0 UsbPollIn()
{//Keyboard and mouse reports, and key repeat. The caller has usb_lock, and no transfer under way.
  I64 i;
  Bool stall;
  U32 *e;
  CXhci *h;
  CUsbDev *d;
  if (usb_polling) return;
  usb_polling=1;
  for (i=0;i<usb_hc_cnt;i++) {
    h=&usb_hc[i];
    while (e=EvtNext(h)) {
      MemCpy(usb_ev,e,16);
      EvtPop(h);
      if (usb_ev[3]>>10&63==32)
	UsbIntrEvt(h,usb_ev);
    }
  }
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (d->dci_intr && d->halted) {
      stall=d->halted==2;
      d->halted=FALSE;
      UsbEpReset(d,d->dci_intr,&d->intr);
      if (stall) UsbStallClear(d,d->dci_intr);
      UsbIntrQue(d);
    }
    if (d->dci_ms && d->ms_halted) {
      stall=d->ms_halted==2;
      d->ms_halted=FALSE;
      UsbEpReset(d,d->dci_ms,&d->ms);
      if (stall) UsbStallClear(d,d->dci_ms);
      UsbMsQue(d);
    }
    if (d->dci_intr && d->rpt_key && tS>d->rpt_time) {
      UsbKey(UsbKCode(d->rpt_key),FALSE);
      d->rpt_time=tS+0.033;
    }
  }
  LPoll;
  UsbMsTick;
  usb_polling=0;
}

public U0 UsbPoll()
{//Called often from KbdMsHndlr. Whoever has the lock now collects the reports themselves.
  if (LBts(&usb_lock,0)) return;
  UsbPollIn;
  LBtr(&usb_lock,0);
}

U0 UsbInit()
{
  I64 b,dv,f,p,sp;
  CXhci *h;
  UsbLog("USB: looking for controllers\n");
  usb_hc=CAlloc(USB_HC_MAX*sizeof(CXhci));
  usb_dev=CAlloc(USB_DEV_MAX*sizeof(CUsbDev));
  usb_hub=CAlloc(USB_HUB_MAX*sizeof(CUsbDev *));
  for (b=0;b<256;b++)
    for (dv=0;dv<32;dv++)
      for (f=0;f<8;f++)
	if (usb_hc_cnt<USB_HC_MAX && PCIReadU16(b,dv,f,0)!=0xFFFF &&
	      PCIReadU32(b,dv,f,8)>>8==0x0C0330) {
	  h=&usb_hc[usb_hc_cnt];
	  h->bus=b; h->pdev=dv; h->fun=f;
	  if (XhciInit(h))
	    usb_hc_cnt++;
	}
  if (usb_hc_cnt) {
    Busy(300000); //Let links train after the reset
    for (b=0;b<usb_hc_cnt;b++) {
      h=&usb_hc[b];
      for (p=0;p<h->ports;p++)
	if (sp=XPortReset(h,p))
	  UsbAttach(h,p,sp);
    }
  }
  l_stor_init=&UsbStorInit;
  LInit; //EHCI, then OHCI/UHCI: after xHCI, so an xHCI stick stays the boot drive
  if (usb_hc_cnt || usb_lhc_cnt)
    usb_poll_fp=&UsbPoll;
}

CDrv *UsbDrvAdd(CBlkDev *bd,U8 l,I64 offset,I64 size,I64 num,I64 pt)
{
  CDrv *dv;
  CRedSeaBoot br;
  Bool ok=FALSE;
  if (!UsbXfer(&br,offset,1,FALSE)) {
    UsbLog("USB %C: its first block can't be read, not mounted\n",l);
    return NULL;
  }
  dv=DrvMakeFreeSlot(l);
  dv->bd=bd;
  dv->drv_offset=offset;
  dv->size=size;
  dv->prt_num=num;
  dv->dv_signature=DRV_SIGNATURE_VAL;
  no_warn pt;	//What is on it counts, not the type: Fmt to FAT32 leaves that alone
  try {
    if (br.signature==MBR_PT_REDSEA) {
      dv->fs_type=FSt_REDSEA;
      RedSeaInit(dv);
    } else {
      dv->fs_type=FSt_FAT32;
      FAT32Init(dv);
    }
    ok=TRUE;
  } catch
    Fs->catch_except=TRUE;
  if (!ok) {
    UsbLog("USB %C: its file system can't be read, not mounted\n",l);
    DskCacheInvalidate2(dv);
    DrvDel(dv);
    return NULL;
  }
  UsbLog("USB %C: offset %d size %d\n",l,offset,size);
  return dv;
}

CBlkDev *UsbBlkDev()
{
  I64 i;
  CBlkDev *bd;
  for (i=0;i<BLKDEVS_NUM;i++) {
    bd=&blkdev.blkdevs[i];
    if (bd->bd_signature==BD_SIGNATURE_VAL && bd->type==BDT_NVME && bd->RAM_dsk==&UsbXfer)
      return bd;
  }
  return NULL;
}

Bool UsbUsable(CBlkDev *bd)
{//Has it a drive with a file system we know?
  I64 i;
  CDrv *dv;
  for (i=0;i<DRVS_NUM;i++) {
    dv=&blkdev.drvs[i];
    if (dv->dv_signature==DRV_SIGNATURE_VAL && dv->bd==bd && dv->fs_type && dv->fs_type!=FSt_UNKNOWN)
      return TRUE;
  }
  return FALSE;
}

U0 UsbForget(CBlkDev *bd)
{//Take the disk's drives away, and its blocks out of the disk cache, so the next stick on the same
//letter can't be served the old one's. A lock on bd goes with it.
  I64 i;
  CDrv *dv;
  for (i=0;i<DRVS_NUM;i++) {
    dv=&blkdev.drvs[i];
    if (dv->bd==bd && dv->dv_signature==DRV_SIGNATURE_VAL) {
      UsbLog("USB %C: removed\n",Drv2Let(dv));
      DskCacheInvalidate2(dv);
    }
  }
  BlkDevDel(bd);
}

I64 UsbMountDrvs(CBlkDev *bd,CMasterBoot *mbr,U8 l)
{//Returns how many.
  I64 i,pt,res=0,blks=bd->max_blk+1;
  if (!l) return 0;
  if (FATBits(mbr,blks))
    return ToBool(UsbDrvAdd(bd,l,0,blks,0,0));
  for (i=0;mbr->signature==0xAA55 && i<4 && l;i++) {
    pt=mbr->p[i].type;
    if ((pt==MBR_PT_REDSEA || pt==MBR_PT_FAT12 || pt==MBR_PT_FAT16a ||
          pt==MBR_PT_FAT16b || pt==MBR_PT_FAT16c || pt==MBR_PT_FAT32a || pt==MBR_PT_FAT32b ||
	  pt==MBR_PT_FAT32c || pt==MBR_PT_FAT32d || pt==MBR_PT_FAT32e ||
	  pt==MBR_PT_FAT32f) && mbr->p[i].offset &&
	  mbr->p[i].offset+mbr->p[i].size<=blks) {
      if (UsbDrvAdd(bd,l,mbr->p[i].offset,mbr->p[i].size,i,pt)) {
	res++;
	l=NVKNextLet(l+1);
      }
    }
  }
  return res+ExtMountDisk(bd,mbr,res);
}

I64 usb_bd_last=-1;

I64 UsbMountStor(U8 l)
{//Mount usb_stor's partitions from drive letter l up. Returns how many.
//When a read fails all of it is taken back, and UsbStorTake tries again. After the last try the disk stays
//known without a drive, for the disk manager. So does one without a file system we know.
  CMasterBoot mbr;
  CBlkDev *bd=NULL;
  CUsbDev *d=usb_stor;
  I64 i,pt,res=0;
  Bool ok=FALSE;
  if (!d) return 0;
  d->mnt_n++;
  usb_io_err=FALSE;
  if (!UsbXfer(&mbr,0,1,FALSE))
    return 0;
  UsbSyncAsk(d);
//The next free place, not the one the last stick had: who still has a pointer to that one (the disk
//manager, a task that waits) finds nothing there, instead of another stick.
  for (i=1;i<=BLKDEVS_NUM && !bd;i++) {
    pt=(usb_bd_last+i)%BLKDEVS_NUM;
    if (blkdev.blkdevs[pt].bd_signature!=BD_SIGNATURE_VAL) bd=&blkdev.blkdevs[pt];
  }
  if (!bd) return 0;
  usb_bd_last=pt;
  MemSet(bd,0,sizeof(CBlkDev));
  bd->first_drv_let=l;
  bd->type=BDT_NVME;
  bd->flags=BDF_READ_CACHE|BDF_LATER;
  bd->blk_size=BLK_SIZE;
  bd->max_blk=d->blks-1;
  bd->RAM_dsk=&UsbXfer;
//Ours before anybody can see it. Everybody else takes the block device first and usb_lock after that. Here
//it is the other way round, so nobody may get hold of this one until its drives are finished.
  bd->owning_task=Fs;
  LBts(&bd->locked_flags,BDlf_LOCKED);
  bd->bd_signature=BD_SIGNATURE_VAL;
  try {
    res=UsbMountDrvs(bd,&mbr,l);
    ok=TRUE;
  } catch
    Fs->catch_except=TRUE;
  if (UsbUsable(bd)) d->mnt=TRUE;
  else if (ok && !usb_io_err) d->mnt_n=USB_MNT_MAX;
  else if (d->mnt_n<USB_MNT_MAX) {
    UsbForget(bd);	//The lock goes with it
    return 0;
  }
  if (res) usb_let=bd->first_drv_let;
  BlkDevUnlock(bd);
  return res;
}

I64 UsbMountNow(U8 l)
{//At start-up, when there is no later: all tries at once.
  I64 res=0;
  if (usb_stor)
    do res=UsbMountStor(l);
    while (!res && usb_stor->mnt_n<USB_MNT_MAX && !usb_stor->dead);
  return res;
}

U0 UsbUnmount()
{//The USB disk is gone, or another one gets its turn.
  CBlkDev *bd=UsbBlkDev;
  if (bd) UsbForget(bd);
  if (usb_stor) {
    usb_stor->mnt=FALSE;
    usb_stor->mnt_n=0;
  }
  usb_stor=NULL;
  usb_let=0;
}

#define BOOT_EARLY_USB 1
#include "../../Boot/BootPath"

_extern BIOS_SLOT_FLAGS U8 bios_slot_flags;

I64 SlotFlags()
{//What the loader chose (docs/UPDATE-SWAP.md): 8 the second system runs, 16 as a try,
//256 its watchdog runs (STARTUP.TXT).
//UEFI uses the second handoff word. KStart16 saves the same bits from BL.
  U32 *f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+
	46*sizeof(CMemE820);
  if (f[0]!='TEFI') return bios_slot_flags;
  return f[1]&(8|16|BOOTm_LAYOUT|256);
}

Bool UsbIsBoot()
{//Is drive C the disk this kernel was loaded from? Its Kernel.BIN.C must have the compile
//time of the kernel that runs now, as in BootDVDProbe. Two copies of one build look the same.
  CDrv *dv=&blkdev.drvs['C'-'A'];
  CDirEntry de;
  U8 *buf,*name="Kernel.BIN.C",path[32];
  I64 dir;
  Bool res=FALSE;
  if (SlotFlags&8) name="KernelB.BIN.C";
  if (dv->dv_signature!=DRV_SIGNATURE_VAL || dv->fs_type!=FSt_FAT32)
    return FALSE;
  buf=MAlloc(DVD_BLK_SIZE);
  MemSet(&de,0,sizeof(CDirEntry));
  try {
    BootFilePath(path,'C',name,&dir);
    if (FAT32FileFind(dv,dir,name,&de,FUF_JUST_FILES)) {
      Free(de.full_name);
      if (de.size>=DVD_BLK_SIZE &&
          BlkRead(dv,buf,Clus2Blk(dv,de.clus),DVD_BLK_SIZE>>BLK_SIZE_BITS)) {
	res=buf(CKernel *)->compile_time==sys_compile_time;
      }
    }
  } catch
    Fs->catch_except=TRUE;
  Free(buf);
  return res;
}

Bool UsbStorReady(CUsbDev *d)
{//At start-up, when there is no later: ask until it is ready, USB_INIT_MAX times in all, 0.8 s each.
  while (!d->stor_ok && d->init_n<USB_INIT_MAX)
    UsbStorInit(d);
  return d->stor_ok;
}

I64 UsbMountBoot()
{/*Mount the stick we started from as C and D. With one USB disk that is easy. With more, each
is mounted in turn until UsbIsBoot says yes: another disk's system files would be of another
version than this kernel, which ends in crashes that make no sense (HP, 30 Dec 2026).
If none fits, the first disk is used, as before.*/
  CUsbDev *first,*d;
  CDrv *dv=&blkdev.drvs['C'-'A'];
  CDirEntry de;
  Bool system=FALSE;
  I64 i,n=0,res;
  for (i=0;i<usb_dev_cnt && !usb_stor;i++) {//None was ready at once
    d=&usb_dev[i];
    if (d->kind==USBK_STOR && !d->gone && UsbStorReady(d)) usb_stor=d;
  }
  first=usb_stor;
  res=UsbMountNow('C');
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (d->kind==USBK_STOR && !d->gone && d!=first)
      n++;
  }
  if (first && !n && res && dv->fs_type==FSt_FAT32 && dv->fat_bits==32) {
    try {
      if (FAT32FileFind(dv,dv->root_clus,"System",&de,FUF_JUST_DIRS)) {
        Free(de.full_name);
        system=TRUE;
      }
    } catch
      Fs->catch_except=TRUE;
    if (!system) {
      UsbUnmount;
      usb_stor=first;
      return UsbMountNow(NVKNextLet('L'));
    }
  }
  if (!first || !n || UsbIsBoot)
    return res;
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (d->kind==USBK_STOR && !d->gone && d!=first && UsbStorReady(d)) {
      UsbLog("USB: not the disk we started from, trying another\n");
      UsbUnmount;
      usb_stor=d;
      res=UsbMountNow('C');
      if (UsbIsBoot)
	return res;
    }
  }
  UsbLog("USB: the disk we started from isn't there: using the first\n");
  UsbUnmount;
  usb_stor=first;
  return UsbMountNow('C');
}

I64 UsbMount2()
{
  UsbInit;
//The stick boots us, so it is C (and D) unless a disk already is.
  if (boot_lost || blkdev.drvs['C'-'A'].dv_signature==DRV_SIGNATURE_VAL)
    return UsbMountStor(NVKNextLet('L'));
//An ordinary data stick must leave C available to the internal disk.
  return UsbMountBoot;
}

//************************************ Plugging in and pulling out
//UsbHotPlug runs twice a second, in three steps. 1: look at the ports. That is one read for each root
//port; a hub tells by itself. What hangs on an empty port is marked. 2: UsbTakeAway removes what is
//marked. 3: what was plugged in is attached, never before step 2 is done: nothing meant for the old
//stick may reach the new one.
//A port that says "changed" but is still enabled was never empty: every controller and hub disables a
//port when its device is pulled, and only a reset enables it again.

Bool usb_hot_again=FALSE;	//Something was attached: look again soon

Bool UsbUnder(CUsbDev *d,CXhci *h,CUsbLHc *lh,I64 port,CUsbDev *u,I64 up)
{//Does d hang on port up of hub u, or behind it? u NULL: on root port "port" of h or lh.
  I64 n;
  if (!u) return d->hc==h && d->lhc==lh && d->port==port;
  for (n=0;n<8 && d;n++) {
    if (d->up==u && d->up_port==up) return TRUE;
    d=d->up;
  }
  return FALSE;
}

Bool UsbMarkOne(CUsbDev *d)
{
  U8 none[8];
  if (d->pulled) return FALSE;
  MemSet(none,0,8);
  UsbKbdRep(d,none);		//A key that was down doesn't stay down for ever
  if ((d->kind==USBK_MS || d->dci_ms || d->ep_ms) && usb_ms_bttn) {
    usb_ms_bttn=0;
    usb_ms_rel_due=FALSE;
    UsbMsPkt(0,0,0,0);
  }
  d->pulled=TRUE;
  d->dead=TRUE;			//Whoever uses the disk gets an error from now on
  d->dci_intr=0;		//The polls leave it alone
  d->dci_ms=0;
  d->ep_intr=0;
  d->ep_ms=0;
  d->rpt_key=0;
  if (d==usb_stor) usb_let=0;	//Its icons go at once
  return TRUE;
}

I64 UsbMark(CXhci *h,CUsbLHc *lh,I64 port,CUsbDev *u,I64 up)
{//A port is empty: mark everything on it (UsbUnder). Returns how many are new.
  I64 i,n=0;
  CUsbDev *d;
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (!d->gone && UsbUnder(d,h,lh,port,u,up) && UsbMarkOne(d)) n++;
  }
  for (i=0;i<USB_HUB_MAX;i++) {
    d=usb_hub[i];
    if (d && d->lhc && UsbUnder(d,h,lh,port,u,up) && UsbMarkOne(d)) n++;
  }
  return n;
}

I64 usb_lost=0;	//The letter of a stick that was pulled out while something was being saved on it

public I64 UsbLost()
{//Which one? Each is told once: see StartUp/DiskWatch.HC. 0: none
  I64 l=usb_lost;
  usb_lost=0;
  return l;
}

Bool UsbTakeStor()
{//The disk was pulled out. Get hold of it before its drives go: whoever is busy with it gets an
//error and lets go. FALSE: somebody still has it, try again next time.
  I64 i;
  CDrv *dv;
  CBlkDev *bd=UsbBlkDev;
  Bool boot=FALSE,drvs=FALSE,ok=TRUE;
  F64 end=DskNow+2;
  if (bd) {
    UsbUnlock;		//They may be waiting for this lock
    while (ok && LBts(&bd->locked_flags,BDlf_LOCKED))
      if (DskNow>end) ok=FALSE;
      else Sleep(1);
    UsbLock;
    if (!ok) return FALSE;
    bd->owning_task=Fs;
    bd->drv_locks=0;
    for (i=0;i<DRVS_NUM;i++) {
      dv=&blkdev.drvs[i];
      if (dv->dv_signature==DRV_SIGNATURE_VAL && dv->bd==bd) {
	drvs=TRUE;
	if (dv->drv_let==blkdev.boot_drv_let) boot=TRUE;
      }
    }
    if (drvs && !(bd->flags&BDF_EJECTED)) {
      if (bd->flags&(BDF_UNFLUSHED|BDF_FLUSH_FAILED)) usb_lost=bd->first_drv_let;
      if (boot) UsbLog("USB stick pulled out without Eject. CalicOS was running from it\n");
      else UsbLog("USB stick pulled out without Eject. What was saved last may be missing on it\n");
    }
  }
  usb_stor_gen++;
  UsbUnmount;		//The lock goes with it
  return TRUE;
}

Bool UsbTakeAway()
{//Remove what UsbMark marked. FALSE: not everything could go yet, so nothing may be attached.
  I64 i;
  CUsbDev *d;
  if (usb_stor && usb_stor->pulled && !UsbTakeStor) return FALSE;
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (d->pulled && !d->gone) {
      d->gone=TRUE;
      if (d->lhc) {
	d->lhc->addr_port[d->addr]=0;
	LDevFree(d);
      } else
	UsbSlotFree(d);
    }
  }
  for (i=0;i<USB_HUB_MAX;i++) {
    d=usb_hub[i];
    if (d && d->pulled) {
      usb_hub[i]=NULL;
      if (d->lhc) {
	LAddrsHub(d);
	d->lhc->addr_port[d->addr]=0;
	LDevFree(d);
	Free(d);
      }
    }
  }
  return TRUE;
}

Bool XHubWatch(CUsbDev *d)
{//xHCI: start the endpoint on which hub d tells of changes.
  I64 dci=(d->hub_ep&15)*2+1,iv,x=d->hub_iv,cc;
  U32 *ic=d->in_ctx,*s,*e;
  if (d->speed>=3)	//As in UsbCfgEps
    iv=x-1;
  else {
    iv=3;
    while (x>1) {x>>=1; iv++;}
  }
  iv=ClampI64(iv,0,10);
  MemSet(d->in_ctx,0,33*d->hc->csz);
  RingInit(&d->intr);
  ic[1]=1|1<<dci;
  s=UsbCtx(d,0);		//As in XHubSetup
  s[0]=d->x_route|d->speed<<20|1<<26|dci<<27;
  s[1]=(d->port+1)<<16|d->hub_n<<24;
  s[2]=d->x_tt_slot|d->x_tt_port<<8;
  e=UsbCtx(d,dci);
  e[0]=iv<<16;
  e[1]=3<<1|7<<3|d->hub_mps<<16;
  e[2]=d->intr.trb(I64)&0xFFFFFFFF|1;
  e[3]=d->intr.trb(I64)>>32;
  e[4]=d->hub_mps|d->hub_mps<<16;
  cc=XCmd(d->hc,d->in_ctx(I64)&0xFFFFFFFF,d->in_ctx(I64)>>32,0,12<<10|d->slot<<24);
  if (cc!=1) {
    UsbLog("USB hub: controller refused its messages, code %d\n",cc);
    return FALSE;		//UsbSlotFree gives the ring back
  }
  d->dci_intr=dci;
  UsbIntrQue(d);
  return TRUE;
}

Bool UsbHubStart(CUsbDev *u)
{//Not at start-up but here, once the system runs.
  if (!u->hub_ep || !u->hub_n) return FALSE;
  if (!u->lhc) return XHubWatch(u);
  u->ep_intr=u->hub_ep;
  u->mps_intr=u->hub_mps;
  u->tog_intr=0;
  u->t_intr=LAlloc(64,64);
  u->q_intr=LEpNew(u,u->ep_intr,u->mps_intr,2);
  LIntrQue(u,FALSE);
  return TRUE;
}

Bool UsbHubPort(CUsbDev *u,I64 i,Bool *_found=NULL)
{//Ask for port i, and mark what was pulled out or is to be attached. FALSE: no answer. _found: set when
//there was something new.
  U8 st[4];
  I64 k,v,c;
  Bool found;
  if (!UsbCtl(u,0xA3,0,0,i,4,st)) return FALSE;		//GET_STATUS
  v=st[0]|st[1]<<8;
  c=st[2]|st[3]<<8;
  for (k=0;k<5;k++)
    if (c&(1<<k)) UsbCtl(u,0x23,1,16+k,i,0,NULL);	//Clear that change
  if (!(v&1) || (c&1 && !(v&2))) {
    found=c&1;
    if (UsbMark(NULL,NULL,0,u,i)) {
      found=TRUE;
      UsbLog("USB hub port %d: unplugged\n",i);
    }
    if (u->lhc) LAddrsHub(u,i);
    u->hub_again&=~(1<<i);
    if (v&1) u->plug|=1<<i;
    else u->plug&=~(1<<i);
    if (found && _found) *_found=TRUE;
  }
  return TRUE;
}

U0 UsbHubSlow(CUsbDev *u)
{//The look that doesn't need the hub's own messages. Every 2 s: all ports once those have failed, before
//that one port in turn, because a hub can fall silent without an error. A hub that gives no answer is
//asked more and more seldom, from 8 s up to once a minute, because each question can take 3 s.
  I64 i;
  Bool ok=TRUE,found=FALSE;
  if (!u->hub_n || ++u->hub_rounds<u->hub_every) return;
  u->hub_rounds=0;
  if (u->hub_off) {
    for (i=1;i<=u->hub_n && ok;i++) ok=UsbHubPort(u,i);
  } else {
    u->hub_port=u->hub_port%u->hub_n+1;
    ok=UsbHubPort(u,u->hub_port,&found);
    if (found && ++u->hub_missed>1) {	//Once can be a message that is still on its way
      u->hub_off=TRUE;
      UsbLog("USB hub: it didn't tell of a change. From now on all its ports are looked at\n");
    }
  }
  if (ok) u->hub_every=4;
  else u->hub_every=MinI64(MaxI64(u->hub_every*2,16),128);
}

U0 UsbHubTold(CUsbDev *u)
{//Did this hub tell of a change? Then only the ports it names are asked.
  I64 chg,i,n;
  if (!u->hub_on) {
    u->hub_on=TRUE;
    u->hub_every=4;
    if (!UsbHubStart(u)) {
      u->hub_off=TRUE;
      UsbLog("USB hub: it can't tell of changes, so its ports are looked at\n");
    }
    return;
  }
  if (u->hub_bad>=3) {
    u->hub_off=TRUE;
    u->hub_every=4;
    UsbLog("USB hub: its messages fail. From now on its ports are looked at\n");
    return;
  }
  if (u->lhc) {
    n=LIntrDone(u,FALSE);
    if (n==-1) return;
    if (n<1) {
      u->hub_bad++;
      if (UsbCtl(u,2,1,0,u->hub_ep,0,NULL))	//Clear a stall. Packets count from 0 again
	switch (u->lhc->type) {
	  case LHC_EHCI: u->q_intr[6]=0; break;
	  case LHC_OHCI: u->q_intr[2]=u->q_intr[1]; break;
	  default:	 u->tog_intr=0;
	}
      LIntrQue(u,FALSE);
      return;
    }
    chg=u->ctl[128];
    if (n>1) chg|=u->ctl[129]<<8;
  } else {
    if (!u->hub_chg) return;
    chg=u->hub_chg&0xFFFF;
    u->hub_chg=0;
  }
  n=0;
  u->hub_missed=0;
  if (chg&1) {//The hub itself: its power, or too much current. Say that we saw it
    UsbCtl(u,0x20,1,0,0,0,NULL);
    UsbCtl(u,0x20,1,1,0,0,NULL);
  }
  for (i=1;i<=u->hub_n && !n;i++)
    if (chg&(1<<i) && !UsbHubPort(u,i)) n=1;	//No more questions this time: each can take seconds
  if (n) u->hub_bad++;
  else u->hub_bad=0;
  if (u->lhc) LIntrQue(u,FALSE);
  else UsbIntrQue(u);
}

U0 UsbHubLook(CUsbDev *u)
{//Has a port of this hub changed?
  if (u->pulled) return;
  if (!u->hub_off) UsbHubTold(u);
  UsbHubSlow(u);
}

Bool UsbAsk(I64 bad)
{//Look at a controller's ports now? One that was silent three times in a row is asked every 8 s only.
  return bad<3 || !(usb_round&15);
}

U0 UsbAnswered(I64 *_bad,Bool any,U8 *what,I64 num)
{//any: at least one of its ports could be read
  if (any) {
    if (*_bad>=3) UsbLog("%s %d: it answers again\n",what,num);
    *_bad=0;
  } else {
    *_bad=*_bad+1;
    if (*_bad==3) UsbLog("%s %d: it doesn't answer. From now on it is asked every 8 s\n",what,num);
  }
}

U0 UsbLook()
{//Step 1. Nothing here waits, except for a hub that has something to tell. A port that can't be read (all
//ones) is passed over this time.
  I64 i,p,v,off;
  Bool any;
  CXhci *h;
  CUsbLHc *lh;
  for (i=0;i<usb_hc_cnt && usb_watch&USBW_XHCI;i++) {
    h=&usb_hc[i];
    if (UsbAsk(h->bad)) {
      any=FALSE;
      for (p=0;p<h->ports && p<64;p++) {	//64 bits in plug
	off=0x400+p*0x10;
	v=XRd(h->op,off);
	if (v!=0xFFFFFFFF) {
	  any=TRUE;
	  if (v&1<<17) {//Also when it is back already: a quick swap is one change
	    XWr(h->op,off,(v&0x0E00C3E0)|1<<17); //Clear the change, keep the rest
	    if (UsbMark(h,NULL,p,NULL,0)) UsbLog("USB port %d: unplugged\n",p+1);
	    if (v&1) h->plug|=1<<p;
	    else h->plug&=~(1<<p);
	  }
	}
      }
      UsbAnswered(&h->bad,any,"xHCI",i+1);
    }
  }
  for (i=0;i<usb_lhc_cnt;i++) {
    lh=&usb_lhc[i];
    if (usb_watch&(1<<lh->type) && UsbAsk(lh->bad)) {
      any=FALSE;
      for (p=0;p<lh->ports;p++) {
	v=LPortRd(lh,p);
	if (v>=0) {
	  any=TRUE;
	  if (v&LP_CHANGED) LPortSeen(lh,p);
	  if (!(v&LP_LENT) && (!(v&LP_ON) || (v&LP_CHANGED && !(v&LP_WORKS)))) {
	    if (UsbMark(NULL,lh,p,NULL,0))
	      UsbLog("USB controller %d port %d: unplugged\n",i+1,p+1);
	    LAddrsFree(lh,p);	//Also those of devices we couldn't use
	    if (v&LP_ON) lh->plug|=1<<p;
	    else lh->plug&=~(1<<p);
	  }
	}
      }
      UsbAnswered(&lh->bad,any,"USB controller",i+1);
    }
  }
  if (usb_watch&USBW_HUBS)
    for (i=0;i<USB_HUB_MAX;i++)
      if (usb_hub[i]) UsbHubLook(usb_hub[i]);
}

U0 UsbPlug()
{//Step 3.
  I64 i,p,sp;
  CXhci *h;
  CUsbLHc *lh;
  CUsbDev *u;
  for (i=0;i<usb_hc_cnt;i++) {
    h=&usb_hc[i];
    for (p=0;p<h->ports && p<64 && h->plug;p++)
      if (h->plug&1<<p) {
	h->plug&=~(1<<p);
	UsbLog("USB port %d: plugged in\n",p+1);
	usb_hot_again=TRUE;
	UsbRest(200); //Let the contacts settle
	if (sp=XPortReset(h,p)) UsbAttach(h,p,sp);
      }
  }
  for (i=0;i<usb_lhc_cnt;i++) {
    lh=&usb_lhc[i];
    for (p=0;p<lh->ports && lh->plug;p++)
      if (lh->plug&1<<p) {
	lh->plug&=~(1<<p);
	UsbLog("USB controller %d port %d: plugged in\n",i+1,p+1);
	usb_hot_again=TRUE;
	LPlug(lh,p);
      }
  }
  for (i=0;i<USB_HUB_MAX;i++) {
    u=usb_hub[i];
    if (u)
      for (p=1;p<=u->hub_n && u->plug;p++)
	if (u->plug&1<<p) {
	  u->plug&=~(1<<p);
	  UsbLog("USB hub port %d: plugged in\n",p);
	  usb_hot_again=TRUE;
	  UsbRest(200);
	  usb_mute=TRUE;	//Until the port is reset and something there answers
	  if (u->lhc) LHubPort(u,p);
	  else XHubPort(u,p);
	  if (usb_mute && !(u->hub_again&1<<p)) {//It gets a second try in the next round, no more
	    u->hub_again|=1<<p;
	    u->plug|=1<<p;
	  }
	}
  }
}

Bool UsbStorLeave()
{//usb_stor has no drive we can use, so another disk may have its place. FALSE: not now.
  CUsbDev *d=usb_stor;
  CBlkDev *bd=UsbBlkDev;
  if (bd) {
    if (LBts(&bd->locked_flags,BDlf_LOCKED)) return FALSE;	//Somebody is formatting it, perhaps
    bd->owning_task=Fs;
    bd->drv_locks=0;
    if (UsbUsable(bd)) {		//It was formatted since
      d->mnt=TRUE;
      BlkDevUnlock(bd);
      return FALSE;
    }
  }
  UsbLog("USB: nothing usable on one disk, so another one gets its turn\n");
  usb_stor_gen++;
  UsbUnmount;
  d->mnt_n=USB_MNT_MAX;			//Not back to this one
  return TRUE;
}

U0 UsbStorTake()
{//One USB disk has drive letters at a time. When none has, or that one has nothing we can use: is there
//another?
  I64 i;
  CUsbDev *d,*next=NULL;
  if (d=usb_stor) {
    if (!d->mnt && !d->dead && d->mnt_n<USB_MNT_MAX)
      UsbLog("USB: %d drive(s) mounted\n",UsbMountStor(NVKNextLet('L')));
    if (d->mnt || (!d->dead && d->mnt_n<USB_MNT_MAX)) return;
  }
  for (i=0;i<usb_dev_cnt && !next;i++) {
    d=&usb_dev[i];
    if (d->kind==USBK_STOR && d!=usb_stor && !d->gone && !d->dead && d->mnt_n<USB_MNT_MAX &&
	  (d->stor_ok || (d->init_n<USB_INIT_MAX && d->init_round!=usb_round && UsbStorInit(d))))
      next=d;
  }
  if (!next || (usb_stor && !UsbStorLeave)) return;
  usb_stor=next;
  UsbLog("USB: %d drive(s) mounted\n",UsbMountStor(NVKNextLet('L')));
}

public U0 UsbHotPlug()
{//Anything plugged in or pulled out? See the top of this part.
  UsbLock;
  usb_round++;
  UsbLook;
  if (UsbTakeAway) {
    UsbPlug;
    UsbStorTake;
  }
  UsbUnlock;
}

public U0 UsbWatch(I64)
{//The "USB" task: hot-plug, twice a second. Started once the system runs (Once.HC).
  while (usb_hc_cnt || usb_lhc_cnt) {
    if (usb_hot_again) Sleep(50);
    else Sleep(500);
    usb_hot_again=FALSE;
    try
      UsbHotPlug;
    catch {
      UsbLog("USB hot-plug failed\n");
      Fs->catch_except=TRUE;
      if (usb_lock_task==Fs) {
	usb_polling=0;
	usb_lock_n=1;
	UsbUnlock;
      }
    }
  }
}

public I64 UsbMountAll()
{//Start every xHCI controller, attach keyboards, mount the first USB disk.
  I64 res=0;
  usb_raw=TRUE;
  try
    res=UsbMount2;
  catch {
    UsbLog("USB mount failed\n");
    Fs->catch_except=TRUE;
  }
  UsbLog("USB: %d drive(s) mounted\n",res);
  usb_raw=FALSE;
  return res;
}

public U8 *UsbLogTxt()
{//Every UsbLog line since boot.
  if (!usb_log) usb_log=CAlloc(USB_LOG_SIZE);
  return usb_log;
}

public Bool UsbMaker(I64 vendor)
{//Is a device of this maker attached? (Not yet for those on xHCI: their numbers aren't kept.)
  I64 i;
  for (i=0;i<usb_dev_cnt;i++)
    if (!usb_dev[i].gone && usb_dev[i].id>>16==vendor) return TRUE;
  return FALSE;
}

public I64 UsbLet()
{//Drive letter of the USB stick's first partition, 0 if none.
  return usb_let;
}

public U0 UsbNames()
{//What is attached, in plain words. UsbRep has the numbers.
  I64 i,n=0;
  CUsbDev *d;
  U8 *st;
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (!d->gone) {
      n++;
      switch (d->kind) {
	case USBK_STOR:
	  st=MStrUtil(d->model,SUF_REM_LEADING|SUF_REM_TRAILING|SUF_SINGLE_SPACE);
	  if (*st) Print("  %s: stick or disk, %d MB",st,d->blks*BLK_SIZE/1000000);
	  else Print("  Stick or disk, %d MB",d->blks*BLK_SIZE/1000000);
	  Free(st);
	  break;
	case USBK_KBD:
	  if (d->dci_ms || d->ms_iface) Print("  Keyboard, with a mouse or touchpad");
	  else Print("  Keyboard");
	  break;
	case USBK_MS:
	  if (d->pad) Print("  Game controller");
	  else if (d->ms_abs) Print("  Tablet or touch screen");
	  else Print("  Mouse");
	  break;
	default:
	  Print("  Something CalicOS can't use yet");
      }
      if (d->dead) Print(" (doesn't answer)");
      Print("\n");
    }
  }
  if (!n) Print("  None\n");
}

public U0 UsbRep()
{//Report USB controllers and devices.
  I64 i;
  CXhci *h;
  CUsbDev *d;
  for (i=0;i<usb_hc_cnt;i++) {
    h=&usb_hc[i];
    Print("xHCI %02X:%02X.%d ports %d\n",h->bus,h->pdev,h->fun,h->ports);
  }
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (!d->gone)
      Print("  port %d speed %d slot %d kind %d\n",d->port+1,d->speed,d->slot,d->kind);
  }
  if (usb_stor)
    Print("USB disk %d blocks\n",usb_stor->blks);
}
