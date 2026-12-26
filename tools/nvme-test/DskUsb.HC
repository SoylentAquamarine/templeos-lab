//In-kernel USB for the kernel_overlay.py kernel.
//xHCI host controllers, root-hub ports only (no external hubs yet).
//USB mass storage (bulk-only, SCSI, 512-byte blocks) is a BDT_NVME-style
//callback block device, so the kernel can mount the stick it booted from.
//Boot-protocol USB keyboards are fed into the PS/2 scan code FIFO,
//boot-protocol USB mice into the PS/2 mouse packet FIFO.
//Polled, no interrupts. Taking a controller from the BIOS ends its
//legacy keyboard emulation, which is why the keyboard is handled here too.

#define USB_HC_MAX	4
#define USB_DEV_MAX	16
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
};

class CUsbDev
{
  CXhci *hc;
  I64 slot,port,speed,kind,iface,cfg;
  U8 *in_ctx,*out_ctx,*ctl,*buf;
  CUsbRing ep0,bin,bout,intr,ms;
  I64 dci_in,dci_out,dci_intr,ep_in,ep_out,tag,blks,dci_ms,ms_iface;
  U8 last[8];
  I64 rpt_key;
  Bool halted,ms_halted;
  F64 rpt_time;
};

CXhci *usb_hc=NULL;
CUsbDev *usb_dev=NULL,*usb_stor=NULL;
I64 usb_hc_cnt=0,usb_dev_cnt=0,usb_lock=0;
U32 usb_ev[4];
Bool usb_raw=FALSE; //During boot: print straight to the screen
#define USB_LOG_SIZE	0x8000
U8 *usb_log=NULL; //Copy of every UsbLog line, saved to the stick at boot
I64 usb_log_len=0,usb_let=0;

U0 UsbLog(U8 *fmt,...)
{
  U8 *buf=StrPrintJoin(NULL,fmt,argc,argv);
  I64 n=StrLen(buf);
  if (!usb_log) usb_log=CAlloc(USB_LOG_SIZE);
  if (usb_log_len+n<USB_LOG_SIZE-1) {
    MemCpy(usb_log+usb_log_len,buf,n);
    usb_log_len+=n;
    usb_log[usb_log_len]=0;
  }
  if (usb_raw)
    RawPrint(0,"%s",buf);
  else
    Print("%s",buf);
  Free(buf);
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
  r->trb=CAllocAligned(USB_TRBS*16,64);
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
{//Keep a TD from straddling the link TRB: pad with No-Op TRBs.
  while (r->idx+n>USB_TRBS-1)
    RingPut(r,0,0,0,8<<10);
}

U0 UsbLock()
{
  while (LBts(&usb_lock,0))
    Yield;
}

U0 UsbUnlock()
{
  LBtr(&usb_lock,0);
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
  RingPut(&d->intr,(d->ctl+128)(I64)&0xFFFFFFFF,(d->ctl+128)(I64)>>32,8,
	1<<10|1<<5);
  XWr(d->hc->db,d->slot*4,d->dci_intr);
}

U0 UsbMsQue(CUsbDev *d)
{
  RingPut(&d->ms,(d->ctl+192)(I64)&0xFFFFFFFF,(d->ctl+192)(I64)>>32,8,
	1<<10|1<<5);
  XWr(d->hc->db,d->slot*4,d->dci_ms);
}

I64 UsbS8(I64 b)
{
  if (b&0x80) return b-256;
  return b;
}

U0 UsbMsRep(U8 *r,I64 n)
{//Boot mouse report -> one 4-byte PS/2 IntelliMouse packet for MsHardHndlr.
  I64 dx,dy,dz=0,b0;
  if (n<3 || !ms_hard.fifo2) return;
  dx=UsbS8(r[1]);
  dy=-UsbS8(r[2]); //PS/2 y points up
  if (n>=4) dz=-UsbS8(r[3]);
  if (dz<-8) dz=-8;
  if (dz>7) dz=7;
  b0=8|r[0]&7;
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
  FifoU8Ins(ms_hard.fifo2,dz&15|(r[0]&0x18)<<1);
  POPFD
}

U0 UsbIntrEvt(CXhci *h,U32 *ev)
{
  I64 i,cc=ev[2]>>24,dci=ev[3]>>16&31;
  CUsbDev *d;
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    if (d->hc==h && d->slot==ev[3]>>24) {
    if (d->dci_intr && d->dci_intr==dci) {
      if (cc==1 || cc==13) {
	UsbKbdRep(d,d->ctl+128);
	UsbIntrQue(d);
      } else
	d->halted=TRUE; //UsbPoll resets it
      return;
    }
    if (d->dci_ms && d->dci_ms==dci) {
      if (cc==1 || cc==13) {
	UsbMsRep(d->ctl+192,8-ev[2]&0xFFFFFF);
	UsbMsQue(d);
      } else
	d->ms_halted=TRUE;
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

Bool EvtWait(CXhci *h,I64 type,I64 slot,I64 dci,F64 secs)
{//Wait for one event. Keyboard reports that arrive meanwhile are handled.
  I64 n=secs*10000;
  U32 *e;
  I64 ty;
  while (n-->0) {
    while (e=EvtNext(h)) {
      MemCpy(usb_ev,e,16);
      EvtPop(h);
      ty=usb_ev[3]>>10&63;
      if (ty==type && (type==33 ||
	    (usb_ev[3]>>24==slot && usb_ev[3]>>16&31==dci)))
	return TRUE;
      if (ty==32)
	UsbIntrEvt(h,usb_ev);
    }
    Busy(100);
  }
  return FALSE;
}

I64 XCmd(CXhci *h,I64 d0,I64 d1,I64 d2,I64 d3)
{//Returns the completion code, -1 on timeout.
  RingPut(&h->cmd,d0,d1,d2,d3);
  XWr(h->db,0,0);
  if (!EvtWait(h,33,0,0,2.0)) {
    UsbLog("USB command %d timeout\n",d3>>10&63);
    return -1;
  }
  return usb_ev[2]>>24;
}

U0 UsbEpReset(CUsbDev *d,I64 dci,CUsbRing *r)
{//Clear a halted endpoint and restart its ring where we stand.
  CXhci *h=d->hc;
  XCmd(h,0,0,0,14<<10|dci<<16|d->slot<<24);
  XCmd(h,(r->trb+r->idx*4)(I64)&0xFFFFFFFF|r->cyc,
	(r->trb+r->idx*4)(I64)>>32,0,16<<10|dci<<16|d->slot<<24);
}

Bool UsbCtl(CUsbDev *d,I64 rt,I64 req,I64 val,I64 idx,I64 len,U8 *buf)
{//Control transfer on endpoint 0. len<=512.
  CXhci *h=d->hc;
  U8 *b=d->ctl+512;
  I64 trt=0,dir=0,sdir=1<<16,cc;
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
  RingPut(&d->ep0,rt|req<<8|val<<16,idx|len<<16,8,1<<6|2<<10|trt<<16);
  if (len)
    RingPut(&d->ep0,b(I64)&0xFFFFFFFF,b(I64)>>32,len,3<<10|dir);
  RingPut(&d->ep0,0,0,0,4<<10|1<<5|sdir);
  XWr(h->db,d->slot*4,1);
  if (!EvtWait(h,32,d->slot,1,3.0))
    return FALSE;
  cc=usb_ev[2]>>24;
  if (cc!=1 && cc!=13) {
    if (cc==6) UsbEpReset(d,1,&d->ep0);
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
  if (!bar || bar+0x10000>mem_mapped_space) {
    UsbLog("xHCI BAR not mapped\n");
    return FALSE;
  }
  PCIWriteU16(h->bus,h->pdev,h->fun,4,PCIReadU16(h->bus,h->pdev,h->fun,4)|6);
  h->cap=dev.uncached_alias+bar;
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
  h->dcbaa=CAllocAligned(2048,64);
  v=XRd(h->cap,8);
  n=(v>>27&31)|(v>>21&31)<<5;
  if (n) {
    sp=CAllocAligned(n*8,64);
    for (i=0;i<n;i++)
      sp[i]=CAllocAligned(4096,4096)(I64);
    h->dcbaa[0]=sp(I64);
  }
  XWr64(h->op,0x30,h->dcbaa(I64));
  RingInit(&h->cmd);
  XWr64(h->op,0x18,h->cmd.trb(I64)|1);
  h->evt=CAllocAligned(USB_TRBS*16,64);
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
  if (v&2 && v>>10&15>=4) return v>>10&15; //USB 3 link is already up
  XWr(h->op,off,(v&0x0E00C3E0)|0x10|0x00FE0000);
  XWait(h->op,off,1<<21,1<<21,0.5);
  v=XRd(h->op,off);
  XWr(h->op,off,(v&0x0E00C3E0)|0x00FE0000);
  Busy(20000);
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
	} else if (pro==2 && !d->dci_ms) {
	  d->ms_iface=c[i+2]; cur=USBK_MS;
	}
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

Bool UsbBulk(CUsbDev *d,Bool in,U8 *buf,I64 len)
{
  CXhci *h=d->hc;
  CUsbRing *r=&d->bout;
  I64 dci=d->dci_out,cc;
  if (in) {
    r=&d->bin;
    dci=d->dci_in;
  }
  RingPut(r,buf(I64)&0xFFFFFFFF,buf(I64)>>32,len,1<<10|1<<5);
  XWr(h->db,d->slot*4,dci);
  if (!EvtWait(h,32,d->slot,dci,3.0)) {
    UsbLog("USB bulk timeout\n");
    return FALSE;
  }
  cc=usb_ev[2]>>24;
  if (cc==1 || cc==13)
    return TRUE;
  if (cc==6) {//Stall: clear it on both sides
    UsbEpReset(d,dci,r);
    if (in)
      UsbCtl(d,2,1,0,d->ep_in,0,NULL);
    else
      UsbCtl(d,2,1,0,d->ep_out,0,NULL);
  }
  return FALSE;
}

Bool UsbScsi(CUsbDev *d,U8 *cdb,I64 cl,I64 len,Bool in)
{//One bulk-only transport command. Data goes through d->buf (64 KiB).
  U8 *c=d->ctl,*w=d->ctl+64;
  U32 *cw=c,*ww=w;
  MemSet(c,0,128);
  cw[0]=0x43425355;
  cw[1]=++d->tag;
  cw[2]=len;
  if (in) c[12]=0x80;
  c[14]=cl;
  MemCpy(c+15,cdb,cl);
  if (!UsbBulk(d,FALSE,c,31))
    return FALSE;
  if (len)
    UsbBulk(d,in,d->buf,len); //On a stall the CSW still follows
  if (!UsbBulk(d,TRUE,w,13) && !UsbBulk(d,TRUE,w,13))
    return FALSE;
  return ww[0]==0x53425355 && ww[1]==d->tag && !w[12];
}

I64 UsbBE32(U8 *p)
{
  return p[0]<<24|p[1]<<16|p[2]<<8|p[3];
}

Bool UsbStorInit(CUsbDev *d)
{
  U8 cdb[16];
  I64 i;
  d->buf=CAllocAligned(65536,65536);
  MemSet(cdb,0,16);
  cdb[0]=0x12; cdb[4]=36; //INQUIRY
  if (UsbScsi(d,cdb,6,36,TRUE))
    UsbLog("USB disk: %.8s %.16s\n",d->buf+8,d->buf+16);
  for (i=0;i<8;i++) {
    UsbLog("USB disk: test unit ready %d\n",i);
    MemSet(cdb,0,16); //TEST UNIT READY
    if (UsbScsi(d,cdb,6,0,FALSE)) break;
    cdb[0]=3; cdb[4]=18; //REQUEST SENSE
    UsbScsi(d,cdb,6,18,TRUE);
    Busy(100000);
  }
  MemSet(cdb,0,16);
  cdb[0]=0x25; //READ CAPACITY(10)
  if (!UsbScsi(d,cdb,10,8,TRUE) && !UsbScsi(d,cdb,10,8,TRUE)) {
    UsbLog("USB disk: no capacity\n");
    return FALSE;
  }
  d->blks=UsbBE32(d->buf)+1;
  if (UsbBE32(d->buf+4)!=BLK_SIZE) {
    UsbLog("USB disk: block size %d unsupported\n",UsbBE32(d->buf+4));
    return FALSE;
  }
  UsbLog("USB disk: %d blocks\n",d->blks);
  return TRUE;
}

public Bool UsbXfer(U8 *buf,I64 blk,I64 cnt,Bool wr)
{//Block transport for the USB disk. Called under the BlkDev lock.
  CUsbDev *d=usb_stor;
  U8 cdb[16];
  I64 n,tries;
  Bool res=TRUE;
  if (!d || blk<0 || cnt<0 || blk+cnt>d->blks)
    return FALSE;
  UsbLock;
  while (cnt>0) {
    n=cnt;
    if (n>128) n=128;
    MemSet(cdb,0,16);
    if (wr) {
      cdb[0]=0x2A;
      MemCpy(d->buf,buf,n<<BLK_SIZE_BITS);
    } else
      cdb[0]=0x28;
    cdb[2]=blk>>24; cdb[3]=blk>>16; cdb[4]=blk>>8; cdb[5]=blk;
    cdb[7]=n>>8; cdb[8]=n;
    tries=3;
    while (!UsbScsi(d,cdb,10,n<<BLK_SIZE_BITS,!wr))
      if (!--tries) {
	UsbLog("USB disk I/O error at %d\n",blk);
	res=FALSE;
	goto xf_done;
      }
    if (!wr)
      MemCpy(buf,d->buf,n<<BLK_SIZE_BITS);
    buf+=n<<BLK_SIZE_BITS;
    blk+=n;
    cnt-=n;
  }
xf_done:
  UsbUnlock;
  return res;
}

Bool UsbAttach(CXhci *h,I64 port,I64 speed)
{
  CUsbDev *d;
  I64 cc,mps,len;
  U8 desc[512];
  U32 *ic,*s,*e;
  if (usb_dev_cnt>=USB_DEV_MAX) return FALSE;
  UsbLog("USB port %d: speed %d, enable slot\n",port+1,speed);
  cc=XCmd(h,0,0,0,9<<10); //Enable Slot
  if (cc!=1) {
    UsbLog("USB enable slot failed %d\n",cc);
    return FALSE;
  }
  d=&usb_dev[usb_dev_cnt];
  MemSet(d,0,sizeof(CUsbDev));
  d->hc=h;
  d->slot=usb_ev[3]>>24;
  d->port=port;
  d->speed=speed;
  d->in_ctx=CAllocAligned(33*h->csz,64);
  d->out_ctx=CAllocAligned(32*h->csz,64);
  d->ctl=CAllocAligned(1024,64);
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
  s[0]=speed<<20|1<<27;
  s[1]=(port+1)<<16;
  e=UsbCtx(d,1);
  e[1]=3<<1|4<<3|mps<<16;
  e[2]=d->ep0.trb(I64)&0xFFFFFFFF|1;
  e[3]=d->ep0.trb(I64)>>32;
  e[4]=8;
  if (XCmd(h,d->in_ctx(I64)&0xFFFFFFFF,d->in_ctx(I64)>>32,0,
	11<<10|d->slot<<24)!=1) {
    UsbLog("USB port %d: address failed\n",port+1);
    return FALSE;
  }
  Busy(10000);
  if (!UsbCtl(d,0x80,6,0x100,0,8,desc)) {
    UsbLog("USB port %d: no descriptor\n",port+1);
    return FALSE;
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
  if (!UsbCtl(d,0x80,6,0x200,0,9,desc)) return FALSE;
  len=desc[2]|desc[3]<<8;
  if (len>512) len=512;
  if (!UsbCtl(d,0x80,6,0x200,0,len,desc)) return FALSE;
  d->cfg=desc[5];
  if (!UsbCfgEps(d,desc,len)) {
    UsbLog("USB port %d: not a disk, keyboard or mouse\n",port+1);
    return FALSE;
  }
  UsbLog("USB port %d: kind %d, set config\n",port+1,d->kind);
  if (!UsbCtl(d,0,9,d->cfg,0,0,NULL)) return FALSE;
  usb_dev_cnt++;
  if (d->dci_intr) {
    UsbCtl(d,0x21,0x0B,0,d->iface,0,NULL); //Boot protocol
    UsbCtl(d,0x21,0x0A,0,d->iface,0,NULL); //No idle reports
    UsbLog("USB keyboard on port %d\n",port+1);
    UsbIntrQue(d);
  }
  if (d->dci_ms) {
    UsbCtl(d,0x21,0x0B,0,d->ms_iface,0,NULL);
    UsbCtl(d,0x21,0x0A,0,d->ms_iface,0,NULL);
    UsbLog("USB mouse on port %d\n",port+1);
    UsbMsQue(d);
  }
  if (d->kind==USBK_STOR && !usb_stor) {
    if (UsbStorInit(d))
      usb_stor=d;
  }
  return TRUE;
}

public U0 UsbPoll()
{//Called often from KbdMsHndlr: keyboard reports and key repeat.
  I64 i;
  U32 *e;
  CXhci *h;
  CUsbDev *d;
  if (LBts(&usb_lock,0)) return;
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
      d->halted=FALSE;
      UsbEpReset(d,d->dci_intr,&d->intr);
      UsbIntrQue(d);
    }
    if (d->dci_ms && d->ms_halted) {
      d->ms_halted=FALSE;
      UsbEpReset(d,d->dci_ms,&d->ms);
      UsbMsQue(d);
    }
    if (d->dci_intr && d->rpt_key && tS>d->rpt_time) {
      UsbKey(UsbKCode(d->rpt_key),FALSE);
      d->rpt_time=tS+0.033;
    }
  }
  LBtr(&usb_lock,0);
}

U0 UsbInit()
{
  I64 b,dv,f,p,sp;
  CXhci *h;
  UsbLog("USB: looking for xHCI controllers\n");
  usb_hc=CAlloc(USB_HC_MAX*sizeof(CXhci));
  usb_dev=CAlloc(USB_DEV_MAX*sizeof(CUsbDev));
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
  if (!usb_hc_cnt) return;
  Busy(300000); //Let links train after the reset
  for (b=0;b<usb_hc_cnt;b++) {
    h=&usb_hc[b];
    for (p=0;p<h->ports;p++)
      if (sp=XPortReset(h,p))
	UsbAttach(h,p,sp);
  }
  usb_poll_fp=&UsbPoll;
}

CDrv *UsbDrvAdd(CBlkDev *bd,U8 l,I64 offset,I64 size,I64 num,I64 pt)
{
  CDrv *dv=DrvMakeFreeSlot(l);
  CRedSeaBoot br;
  dv->bd=bd;
  dv->drv_offset=offset;
  dv->size=size;
  dv->prt_num=num;
  dv->dv_signature=DRV_SIGNATURE_VAL;
  UsbXfer(&br,offset,1,FALSE);
  if (pt==MBR_PT_REDSEA || br.signature==MBR_PT_REDSEA) {
    dv->fs_type=FSt_REDSEA;
    RedSeaInit(dv);
  } else {
    dv->fs_type=FSt_FAT32;
    FAT32Init(dv);
  }
  UsbLog("USB %C: offset %d size %d\n",l,offset,size);
  return dv;
}

I64 UsbMount2()
{
  CMasterBoot mbr;
  CBlkDev *bd=NULL;
  I64 i,pt,res=0,blks;
  U8 l;
  UsbInit;
  if (!usb_stor) return 0;
  blks=usb_stor->blks;
  if (!UsbXfer(&mbr,0,1,FALSE) || mbr.signature!=0xAA55)
    return 0;
//The stick boots us, so it is C (and D) unless a disk already is.
  l='C';
  if (blkdev.drvs[l-'A'].dv_signature==DRV_SIGNATURE_VAL)
    l=NVKNextLet('L');
  if (!l) return 0;
  for (i=0;i<BLKDEVS_NUM;i++)
    if (blkdev.blkdevs[i].bd_signature!=BD_SIGNATURE_VAL) {
      bd=&blkdev.blkdevs[i];
      break;
    }
  if (!bd) return 0;
  MemSet(bd,0,sizeof(CBlkDev));
  bd->first_drv_let=l;
  usb_let=l;
  bd->type=BDT_NVME;
  bd->flags=BDF_READ_CACHE;
  bd->blk_size=BLK_SIZE;
  bd->max_blk=blks-1;
  bd->RAM_dsk=&UsbXfer;
  bd->bd_signature=BD_SIGNATURE_VAL;
  for (i=0;i<4 && l;i++) {
    pt=mbr.p[i].type;
    if ((pt==MBR_PT_REDSEA || pt==MBR_PT_FAT32a || pt==MBR_PT_FAT32b ||
	  pt==MBR_PT_FAT32c || pt==MBR_PT_FAT32d || pt==MBR_PT_FAT32e ||
	  pt==MBR_PT_FAT32f) && mbr.p[i].offset &&
	  mbr.p[i].offset+mbr.p[i].size<=blks) {
      UsbDrvAdd(bd,l,mbr.p[i].offset,mbr.p[i].size,i,pt);
      res++;
      l=NVKNextLet(l+1);
    }
  }
  if (!res)
    bd->bd_signature=0;
  return res;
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

public I64 UsbLet()
{//Drive letter of the USB stick's first partition, 0 if none.
  return usb_let;
}

public U0 UsbRep()
{//Report USB controllers and devices.
  I64 i;
  CXhci *h;
  CUsbDev *d;
  for (i=0;i<usb_hc_cnt;i++) {
    h=&usb_hc[i];
    UsbLog("xHCI %02X:%02X.%d ports %d\n",h->bus,h->pdev,h->fun,h->ports);
  }
  for (i=0;i<usb_dev_cnt;i++) {
    d=&usb_dev[i];
    UsbLog("  port %d speed %d slot %d kind %d\n",d->port+1,d->speed,d->slot,d->kind);
  }
  if (usb_stor)
    UsbLog("USB disk %d blocks\n",usb_stor->blks);
}
