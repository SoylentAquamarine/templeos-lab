#help_index "Network/Capture"
//CapLib.HC - what a captured frame is, filters, and PCAP files in memory. The system uses this
//(NetCapture.HC), and the Packet Viewer, which is a program in ring 3 (PktView.HC).

#define CAP_COUNT	128	//Frames that the system keeps

public class CCapFrame
{
  I64 seq,usec,size;
  Bool sent;
  U8 data[NET_BUF];
};

I64 CapKind(U8 *proto)
{//A protocol name to the number CapMatch() takes. 53 stands for DNS. -1: unknown.
  if (!StrICmp(proto,"ARP")) return NET_TYPE_ARP;
  if (!StrICmp(proto,"IP")) return NET_TYPE_IP;
  if (!StrICmp(proto,"ICMP")) return NET_ICMP;
  if (!StrICmp(proto,"TCP")) return NET_TCP;
  if (!StrICmp(proto,"UDP")) return NET_UDP;
  if (!StrICmp(proto,"DNS")) return 53;
  return -1;
}

Bool CapMatch(CNetPkt *p,I64 kind,I64 host,I64 port)
{//Does a parsed frame pass a filter? 0 means "any". The packet viewer uses this for its
//own filter too. A refused frame has no fields, so it only passes an empty filter.
  if (p->reason)
    return !kind && !host && !port;
  if (kind==53) {
    if (p->src_port!=53 && p->dst_port!=53)
      return FALSE;
  } else if (kind && kind!=p->eth_type && kind!=p->ip_proto)
    return FALSE;
  if (host && host!=p->ip_src && host!=p->ip_dst &&
      host!=p->arp_src_ip && host!=p->arp_dst_ip)
    return FALSE;
  return !port || port==p->src_port || port==p->dst_port;
}

U0 CapDNS(CNetPkt *p,U8 *dst)
{//Describe the fixed header only, into dst (32 bytes). TCP has a two-byte message length.
  CPktRd rd;
  I64 n,id,flags;
  *dst=0;
  if (p->src_port!=53 && p->dst_port!=53)
    return;
  StrCpy(dst," DNS");
  PktRdInit(&rd,p->data,p->data_len);
  if (p->ip_proto==NET_TCP) {
    n=PktU16(&rd);
    if (rd.bad || n<12 || n>PktLeft(&rd))
      return;
  }
  if (!PktHas(&rd,12))
    return;
  id=PktU16(&rd);
  flags=PktU16(&rd);
  if (!rd.bad) {
    if (flags&0x8000)
      CatPrint(dst," reply %04X rc=%d",id,flags&15);
    else
      CatPrint(dst," query %04X",id);
  }
}

//---- PCAP files (classic format). The packet viewer saves and opens them with these too.
#define PCAP_HDR	24
#define PCAP_REC	16
#define PCAP_MAX_FILE	0x1000000	//16 MB: PcapLoad reads the whole file into memory

public class CPcapInfo
{
  I64 count,	//Frames stored
    cut,	//Frames longer than NET_BUF, of which only the start was kept
    more;	//TRUE: the file holds more frames than there was room for
  U8 msg[80];	//Why loading failed, or what is wrong with the file. "" if nothing.
};

U8 *PcapMake(CCapFrame *ring,I64 slots,I64 first,I64 n,I64 *_len)
{//n frames of a ring of "slots" frames, starting at slot "first", as a file: little-endian,
//microseconds, LINKTYPE_ETHERNET. Padded for block writes. NULL if that can't be. Free it.
  U8 *buf,*w;
  CCapFrame *f;
  I64 i,len=PCAP_HDR;
  *_len=0;
  if (!ring || n<0 || n>slots)
    return NULL;
  for (i=0;i<n;i++)
    len+=PCAP_REC+ring[(first+i)%slots].size;
  buf=CAlloc(len+BLK_SIZE);
  buf(U32 *)[0]=0xA1B2C3D4;
  buf(U16 *)[2]=2;
  buf(U16 *)[3]=4;
  buf(U32 *)[4]=NET_BUF;
  buf(U32 *)[5]=1;
  w=buf+PCAP_HDR;
  for (i=0;i<n;i++) {
    f=&ring[(first+i)%slots];
    w(U32 *)[0]=f->usec/1000000;
    w(U32 *)[1]=f->usec%1000000;
    w(U32 *)[2]=f->size;
    w(U32 *)[3]=f->size;
    MemCpy(w+PCAP_REC,f->data,f->size);
    w+=PCAP_REC+f->size;
  }
  *_len=len;
  return buf;
}

I64 PcapU32(U8 *p,Bool swap)
{//A 32-bit number in the file's byte order
  if (swap)
    return p[0]<<24+p[1]<<16+p[2]<<8+p[3];
  return p[3]<<24+p[2]<<16+p[1]<<8+p[0];
}

Bool PcapParse(U8 *buf,I64 size,CCapFrame *dst,I64 max,CPcapInfo *info)
{//The frames of a PCAP file that is in memory, up to max, into dst. The file is untrusted:
//every length is checked against what is really there before it is used. Results as PcapLoad's.
  U8 *p,*end;
  I64 magic,frac,keep,len,div=1;
  Bool swap=FALSE,res=FALSE;
  CCapFrame *f;
  MemSet(info,0,sizeof(CPcapInfo));
  if (size<PCAP_HDR) {
    StrCpy(info->msg,"Not a PCAP file: too short.");
  } else {
    magic=PcapU32(buf,FALSE);
    if (magic==0xD4C3B2A1 || magic==0x4D3CB2A1)
      swap=TRUE;
    magic=PcapU32(buf,swap);
    if (magic==0xA1B23C4D)		//Nanoseconds
      div=1000;
    if (magic!=0xA1B2C3D4 && magic!=0xA1B23C4D)
      StrCpy(info->msg,"Not a PCAP file (pcapng is not supported).");
    else if ((PcapU32(buf+20,swap)&0xFFFF)!=1)
      StrCpy(info->msg,"Not an Ethernet capture.");
    else
      res=TRUE;
  }
  if (res) {
    p=buf+PCAP_HDR;
    end=buf+size;
    while (p<end) {
      if (info->count>=max) {
	info->more=TRUE;
	break;
      }
      len=0;
      frac=0;
      if (end-p>=PCAP_REC) {
	len=PcapU32(p+8,swap);
	frac=PcapU32(p+4,swap)/div;
      }
      if (len<=0 || len>end-p-PCAP_REC || frac>=1000000) {
	StrPrint(info->msg,"Damaged file: bad record after frame %d.",info->count);
	break;
      }
      keep=len;
      if (keep>NET_BUF) {
	keep=NET_BUF;
	info->cut++;
      }
      f=&dst[info->count];
      f->seq=++info->count;
      f->usec=PcapU32(p,swap)*1000000+frac;
      f->sent=FALSE;
      f->size=keep;
      MemCpy(f->data,p+PCAP_REC,keep);
      p+=PCAP_REC+len;
    }
  }
  return res;
}
;
