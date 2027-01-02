#help_index "Network/Capture"
#include "CapLib"
//Like NetTake, all ring operations run on CPU 0 without yielding.

CCapFrame cap_ring[CAP_COUNT];
MemSet(cap_ring,0,sizeof(cap_ring));
CTask *cap_owner=NULL;
I64 cap_task,cap_seq=0,cap_proto,cap_host,cap_port,cap_epoch;
F64 cap_begin;

Bool CapAlive()
{
  if (!cap_owner || !TaskValidate(cap_owner)) return FALSE;
  return cap_owner->task_num==cap_task;
}

Bool CapMine()
{
  return !Gs->num && Fs==cap_owner && Fs->task_num==cap_task;
}

public Bool Capture(Bool on,U8 *proto=NULL,U8 *host=NULL,I64 port=0)
{//Validate before replacing a session. Stopping keeps the last frames.
  I64 kind=0,ip=0,t,utc;
  CDateStruct ds;
  F64 stamp;
  if (Gs->num || (CapAlive && !CapMine))
    return FALSE;
  if (!on) {
    cap_on=FALSE;
    return TRUE;
  }
  if (proto) {
    kind=CapKind(proto);
    if (kind<0)
      return FALSE;
  }
  if (host) {
    ip=NetIPParse(host);
    if (!ip)
      return FALSE;
  }
  if (port<0 || port>65535)
    return FALSE;

  //Invert NetTimeLocal once. Use elapsed time across subsequent clock changes.
  stamp=tS;
  Date2Struct(&ds,Now+local_time_offset);
  t=NtpDays(ds.year,ds.mon,ds.day_of_mon)*86400+ds.hour*3600+ds.min*60+ds.sec;
  utc=t-SetNum("time_zone",-300,-720,840)*60;
  utc+=t-NetTimeLocal(utc);
  if (utc<0 || utc>0xFFFFFFFF || (CapAlive && !CapMine))
    return FALSE;
  cap_begin=stamp;
  cap_epoch=utc*1000000+ds.sec100*10000+ds.sec10000*100;
  cap_owner=Fs;
  cap_task=Fs->task_num;
  cap_proto=kind;
  cap_host=ip;
  cap_port=port;
  cap_seq=0;
  MemSet(cap_ring,0,sizeof(CCapFrame)*CAP_COUNT);
  cap_on=TRUE;
  return TRUE;
}

public Bool CapClear()
{
  if (Gs->num || (CapAlive && !CapMine))
    return FALSE;
  cap_on=FALSE;
  cap_seq=0;
  MemSet(cap_ring,0,sizeof(CCapFrame)*CAP_COUNT);
  cap_owner=NULL;
  return TRUE;
}

U0 CapTick()
{//Whoever captured is gone: its frames go too. The Net task calls this
  if (cap_owner && !CapAlive)
    CapClear;
}

U0 CapRecord(CNetPkt *p,U8 *buf,I64 size,Bool sent)
{
  CCapFrame *f;
  if (!CapAlive) {
    CapClear;
    return;
  }
  if (size<=0 || size>NET_BUF || !CapMatch(p,cap_proto,cap_host,cap_port))
    return;
  f=&cap_ring[cap_seq%CAP_COUNT];
  f->seq=++cap_seq;
  f->usec=cap_epoch+ToI64((tS-cap_begin)*1000000.0);
  f->sent=sent;
  f->size=size;
  MemCpy(f->data,buf,size);
}

public I64 CapLast()
{//Sequence numbers start at one on each Capture(TRUE).
  if (!CapMine)
    return -1;
  return cap_seq;
}

public Bool CapRead(I64 seq,CCapFrame *dst)
{//Copy out. Never lend a pointer into the live ring.
  CCapFrame *f;
  if (!CapMine || !dst || seq<=0 || seq>cap_seq || seq<=cap_seq-CAP_COUNT)
    return FALSE;
  f=&cap_ring[(seq-1)%CAP_COUNT];
  MemCpy(dst,f,sizeof(CCapFrame));
  return TRUE;
}

U0 CapLine(CCapFrame *f)
{
  CNetPkt p;
  CPktRd rd;
  I64 src,dst,kind;
  U8 a[16],b[16],dns[32],*dir="RX",*name="UDP";
  if (f->sent)
    dir="TX";
  "%d %d.%06d %s %d ",f->seq,f->usec/1000000,f->usec%1000000,dir,f->size;
  if (NetPktParse(&p,f->data,f->size)!=NETR_OK) {
    PktRdInit(&rd,f->data,f->size);
    dst=PktMAC(&rd);
    src=PktMAC(&rd);
    kind=PktU16(&rd);
    if (!rd.bad)
      "Eth %012X>%012X %04X ",src,dst,kind;
    "%s",NetReason(p.reason);
  } else if (p.eth_type==NET_TYPE_ARP) {
    if (p.arp_op==1)
      "ARP who has %s? tell %s",NetIPSt(a,p.arp_dst_ip),NetIPSt(b,p.arp_src_ip);
    else
      "ARP %s is %012X",NetIPSt(a,p.arp_src_ip),p.arp_src_mac;
  } else {
    NetIPSt(a,p.ip_src);
    NetIPSt(b,p.ip_dst);
    if (p.ip_proto==NET_ICMP)
      "IPv4 ICMP %s>%s type=%d code=%d",a,b,p.icmp_type,p.icmp_code;
    else {
      if (p.ip_proto==NET_TCP)
	name="TCP";
      "IPv4 %s %s:%d>%s:%d",name,a,p.src_port,b,p.dst_port;
      if (p.ip_proto==NET_TCP)
	" flags=%02X",p.tcp_flags;
      CapDNS(&p,dns);
      "%s",dns;
    }
  }
  "\n";
}

public U0 CapRep(I64 last=CAP_COUNT)
{
  I64 i,n=CapLast;
  CCapFrame f;
  if (n<0) {
    "No capture in this task.\n";
    return;
  }
  if (last<1 || last>CAP_COUNT)
    last=CAP_COUNT;
  if (cap_on)
    "Live";
  else
    "Stopped";
  "  %d matched",n;
  if (n>CAP_COUNT)
    "  %d overwritten",n-CAP_COUNT;
  "\n";
  for (i=n-last+1;i<=n;i++)
    if (i>0) {
      if (CapRead(i,&f))
	CapLine(&f);
      else
	"%d overwritten\n",i;
    }
}

Bool PcapWrite(U8 *filename,CCapFrame *ring,I64 slots,I64 first,I64 n)
{//Write n frames of a ring. The snapshot is finished before FileWrite can yield.
  U8 *buf;
  I64 len,c=0;
  if (!filename || !*filename || !(buf=PcapMake(ring,slots,first,n,&len)))
    return FALSE;
  try {
    c=FileWrite(filename,buf,len);
  } catch {
    Fs->catch_except=TRUE;
  }
  Free(buf);
  return c!=0;
}

public Bool PcapSave(U8 *filename)
{//The capture ring to a file. Only for the task that owns the capture.
  I64 n=cap_seq,first=0;
  if (!CapMine)
    return FALSE;
  if (n>CAP_COUNT) {
    first=n%CAP_COUNT;	//Slot of the oldest frame still there
    n=CAP_COUNT;
  }
  return PcapWrite(filename,cap_ring,CAP_COUNT,first,n);
}

Bool PcapFind(U8 *filename,CDirEntry *de)
{//FileFind() for a name somebody typed: a drive that isn't there must not throw.
  Bool res=FALSE;
  try {
    res=FileFind(filename,de);
  } catch {
    Fs->catch_except=TRUE;
  }
  if (res)
    Free(de->full_name);	//Only the numbers are wanted
  return res;
}

public Bool PcapLoad(U8 *filename,CCapFrame *dst,I64 max,CPcapInfo *info)
{//Read up to max frames of an Ethernet PCAP file into dst[0..]. The file is untrusted:
//see PcapParse.
//FALSE: not loaded, see info->msg. TRUE with a msg: damaged, the frames before the
//damage were kept.
  CDirEntry de;
  U8 *buf=NULL;
  I64 size=0;
  Bool res;
  MemSet(info,0,sizeof(CPcapInfo));
  if (!filename || !*filename || !PcapFind(filename,&de)) {
    StrCpy(info->msg,"No such file.");
    return FALSE;
  }
  if (de.attr&RS_ATTR_DIR) {
    StrCpy(info->msg,"That is a folder.");
    return FALSE;
  }
  if (de.size>PCAP_MAX_FILE) {
    StrCpy(info->msg,"The file is larger than 16 MB.");
    return FALSE;
  }
  try {
    buf=FileRead(filename,&size);
  } catch {
    Fs->catch_except=TRUE;
    buf=NULL;
  }
  if (!buf) {
    StrCpy(info->msg,"The file can't be read.");
    return FALSE;
  }
  res=PcapParse(buf,size,dst,max,info);
  Free(buf);
  return res;
}
