#help_index "Network;Network/Packets"
//NetPkt.HC - checks a whole received packet and turns it into plain numbers.
//
//INPUT:  the bytes from the network card.
//OUTPUT: a CNetPkt with every field filled in, or a reason why the packet was refused.
//
//RULES:
// 1. Check first, use second. A packet is either completely accepted or completely refused.
//    A refused packet leaves only "reason" set, so nobody can use half-checked fields.
// 2. This file only decides whether a packet is WELL FORMED. Whether it is WANTED (does it
//    answer something we asked?) is the firewall's job.
// 3. Read packet bytes only through PktRd.HC.
//
//Layers: Ethernet holds ARP or IPv4. IPv4 holds ICMP, TCP or UDP. One function for each.

#define NET_TYPE_IP	0x0800
#define NET_TYPE_ARP	0x0806
#define NET_ICMP	1
#define NET_TCP		6
#define NET_UDP		17
#define NET_MAC_ALL	0xFFFFFFFFFFFF	//Everyone on the local network
#define NET_IP_ALL	0xFFFFFFFF

#define NET_BUF		2048

#define TCPF_FIN	0x01	//I have finished sending
#define TCPF_SYN	0x02	//Start a connection
#define TCPF_RST	0x04	//Break the connection
#define TCPF_PSH	0x08
#define TCPF_ACK	0x10	//The ack number counts
#define TCPF_URG	0x20	//We ignore urgent data

//Why a packet was refused. The order matches NetReason().
#define NETR_OK		0
#define NETR_SIZE	1
#define NETR_ETH	2
#define NETR_KIND	3
#define NETR_ARP	4
#define NETR_IP_HDR	5
#define NETR_IP_LEN	6
#define NETR_IP_SUM	7
#define NETR_IP_FRAG	8
#define NETR_IP_ADDR	9
#define NETR_PROTO	10
#define NETR_L4_LEN	11
#define NETR_L4_SUM	12
#define NETR_PORT	13
#define NETR_TCP_FLAGS	14
#define NETR_TCP_OPT	15
#define NETR_NUM	16

public class CNetPkt
{//One checked packet. Fields that don't apply are 0.
  I64	reason,				//NETR_OK or why it was refused
	eth_dst,eth_src,eth_type,
	arp_op,				//1 question, 2 answer
	arp_src_mac,arp_src_ip,arp_dst_ip,
	ip_src,ip_dst,ip_proto,		//10.0.0.1 is 0x0A000001
	src_port,dst_port,
	tcp_seq,tcp_ack,tcp_flags,tcp_win,
	tcp_mss,			//0 if the packet didn't give one
	udp_no_sum,			//TRUE if the sender left the UDP checksum out
	icmp_type,icmp_code,
	icmp_rest,			//Bytes 4 to 7. For pings: id, then number.
	data_len;
  U8	*data;				//Points into the packet buffer. Not a copy!
};

public U8 *NetReason(I64 reason)
{//Refusal reason in words, for reports.
  switch (reason) {
    case NETR_OK:	return "ok";
    case NETR_SIZE:	return "frame too short or too long";
    case NETR_ETH:	return "bad Ethernet address";
    case NETR_KIND:	return "not ARP or IPv4";
    case NETR_ARP:	return "bad ARP";
    case NETR_IP_HDR:	return "bad IP header";
    case NETR_IP_LEN:	return "bad IP length";
    case NETR_IP_SUM:	return "bad IP checksum";
    case NETR_IP_FRAG:	return "split packet";
    case NETR_IP_ADDR:	return "impossible IP address";
    case NETR_PROTO:	return "not TCP, UDP or ICMP";
    case NETR_L4_LEN:	return "bad TCP, UDP or ICMP length";
    case NETR_L4_SUM:	return "bad TCP, UDP or ICMP checksum";
    case NETR_PORT:	return "port 0";
    case NETR_TCP_FLAGS:return "impossible TCP flags";
    case NETR_TCP_OPT:	return "bad TCP option";
    default:		return "?";
  }
}

public I64 NetIPParse(U8 *st)
{//"10.77.0.1" to a number. 0 if it isn't an address. Strict: four parts, no spaces, no extra
//zeros in front, because some systems read 010 as 8.
  I64 part,n,val,res=0;
  for (part=0;part<4;part++) {
    val=0;
    n=0;
    while ('0'<=*st<='9') {
      if (n && !val)
	return 0;
      val=val*10+*st++-'0';
      if (++n>3)
	return 0;
    }
    if (!n || val>255)
      return 0;
    res=(res<<8)|val;
    if (part<3 && *st++!='.')
      return 0;
  }
  if (*st)
    return 0;
  return res;
}

public U8 *NetIPSt(U8 *dst,I64 ip)
{//Number to "10.77.0.1". dst needs 16 bytes.
  StrPrint(dst,"%d.%d.%d.%d",ip.u8[3],ip.u8[2],ip.u8[1],ip.u8[0]);
  return dst;
}

public Bool NetIPOne(I64 ip)
{//Can this address belong to one machine on a network?
//Refuses 0.x ("this network"), 127.x (the machine itself) and 224.x up (groups, everyone).
  I64 top=ip>>24;
  return top!=0 && top!=127 && top<224;
}

I64 NetPktARP(CPktRd *rd,CNetPkt *p)
{//ARP: "who has this IP address?" (RFC 826). Fixed layout, 28 bytes.
//Short frames are padded to 60 bytes, so extra bytes at the end are normal.
  I64 hw_type,ip_type,hw_len,ip_len;
  hw_type=PktU16(rd);
  ip_type=PktU16(rd);
  hw_len=PktU8(rd);
  ip_len=PktU8(rd);
  p->arp_op=PktU16(rd);
  p->arp_src_mac=PktMAC(rd);
  p->arp_src_ip=PktU32(rd);
  PktMAC(rd);				//Target card. Means nothing in a question.
  p->arp_dst_ip=PktU32(rd);
  if (rd->bad || hw_type!=1 || ip_type!=NET_TYPE_IP || hw_len!=6 || ip_len!=4)
    return NETR_ARP;
  if (p->arp_op!=1 && p->arp_op!=2)
    return NETR_ARP;
  //The sender is named twice. A difference is a common sign of forgery.
  if (p->arp_src_mac!=p->eth_src)
    return NETR_ARP;
  //A machine without an address asks with sender 0, to check if an address is free (RFC 5227).
  //The answer to that goes to address 0.
  if (!NetIPOne(p->arp_src_ip) && (p->arp_src_ip || p->arp_op!=1))
    return NETR_ARP;
  if (!NetIPOne(p->arp_dst_ip) && (p->arp_dst_ip || p->arp_op!=2))
    return NETR_ARP;
  return NETR_OK;
}

I64 NetPktUDP(CPktRd *rd,CNetPkt *p,I64 pseudo)
{//UDP (RFC 768): 8 bytes of header, then data.
  I64 size=PktLeft(rd),len,sum,sum_all=PktSum(rd,pseudo);
  p->src_port=PktU16(rd);
  p->dst_port=PktU16(rd);
  len=PktU16(rd);
  sum=PktU16(rd);
  //UDP repeats the length that IP already gave. We insist that they agree.
  if (rd->bad || len!=size)
    return NETR_L4_LEN;
  if (!sum)
    p->udp_no_sum=TRUE;			//Allowed in IPv4. The caller may refuse it.
  else if (sum_all!=0xFFFF)
    return NETR_L4_SUM;
  if (!p->src_port || !p->dst_port)
    return NETR_PORT;
  return NETR_OK;
}

I64 NetPktTCPOpts(CPktRd *opts,CNetPkt *p)
{//TCP options: a list of kind, length, value. Kinds 0 and 1 have no length.
//The length counts the kind and length bytes too, so below 2 is a lie. Without that check
//a length of 0 would keep this loop going forever.
  I64 kind,len,val;
  while (PktLeft(opts)>0) {
    kind=PktU8(opts);
    if (!kind)
      break;				//End of list
    if (kind!=1) {			//1 is filler
      len=PktU8(opts);
      if (opts->bad || len<2)
	return NETR_TCP_OPT;
      if (kind==2) {			//Largest piece the other side accepts
	val=PktU16(opts);
	if (opts->bad || len!=4)
	  return NETR_TCP_OPT;
	if (p->tcp_flags&TCPF_SYN)	//Only counts at the start of a connection
	  p->tcp_mss=val;
      } else {
	PktSkip(opts,len-2);		//Unknown option: step over it
	if (opts->bad)
	  return NETR_TCP_OPT;
      }
    }
  }
  return NETR_OK;
}

I64 NetPktTCP(CPktRd *rd,CNetPkt *p,I64 pseudo)
{//TCP (RFC 9293): 20 bytes of header, options, then data.
  I64 hdr_len,f,sum_all=PktSum(rd,pseudo);
  CPktRd opts;
  p->src_port=PktU16(rd);
  p->dst_port=PktU16(rd);
  p->tcp_seq=PktU32(rd);
  p->tcp_ack=PktU32(rd);
  hdr_len=(PktU8(rd)>>4)*4;		//Given in units of 4 bytes
  p->tcp_flags=PktU8(rd)&0x3F;		//The top two bits are for congestion. Ignored.
  p->tcp_win=PktU16(rd);
  PktSkip(rd,4);			//Checksum (already in sum_all) and urgent pointer
  if (rd->bad || hdr_len<20)
    return NETR_L4_LEN;
  PktSub(rd,&opts,hdr_len-20);		//Refuses a header longer than the packet
  if (rd->bad)
    return NETR_L4_LEN;
  if (sum_all!=0xFFFF)
    return NETR_L4_SUM;
  if (!p->src_port || !p->dst_port)
    return NETR_PORT;
  //Combinations no honest computer sends. Scanners use them to look for weak spots.
  f=p->tcp_flags;
  if (!(f&(TCPF_SYN|TCPF_RST|TCPF_ACK)))
    return NETR_TCP_FLAGS;
  if ((f&TCPF_SYN) && (f&(TCPF_FIN|TCPF_RST)))
    return NETR_TCP_FLAGS;
  if ((f&TCPF_FIN) && (f&TCPF_RST))
    return NETR_TCP_FLAGS;
  return NetPktTCPOpts(&opts,p);
}

public Bool NetTraceQuote(U8 *data,I64 len,I64 src,I64 dst,I64 echo_len,I64 sum,I64 rest)
{//Time exceeded quotes at least the original IP and echo headers. The router
//may have decremented TTL to zero. Never parse the quote as a complete frame.
  CPktRd rd;
  PktRdInit(&rd,data,len);
  if (PktU8(&rd)!=0x45)
    return FALSE;
  PktSkip(&rd,1);
  if (PktU16(&rd)!=28+echo_len)
    return FALSE;
  PktSkip(&rd,2);
  if (PktU16(&rd)&0xBFFF)
    return FALSE;
  PktSkip(&rd,1);
  if (PktU8(&rd)!=NET_ICMP)
    return FALSE;
  PktSkip(&rd,2);
  if (PktU32(&rd)!=src || PktU32(&rd)!=dst)
    return FALSE;
  if (PktU16(&rd)!=0x0800 || PktU16(&rd)!=sum)
    return FALSE;
  return PktU32(&rd)==rest && !rd.bad;
}

I64 NetPktICMP(CPktRd *rd,CNetPkt *p)
{//ICMP (RFC 792): network error messages and pings. 8 bytes of header, then data.
  I64 sum_all=PktSum(rd);
  p->icmp_type=PktU8(rd);
  p->icmp_code=PktU8(rd);
  PktSkip(rd,2);			//Checksum, already in sum_all
  p->icmp_rest=PktU32(rd);
  if (rd->bad)
    return NETR_L4_LEN;
  if (sum_all!=0xFFFF)
    return NETR_L4_SUM;
  return NETR_OK;
}

I64 NetPktIP(CPktRd *rd,CNetPkt *p)
{//IPv4 (RFC 791). We accept only the plain 20-byte header.
  I64 ver_len,total,frag,ttl,sum_all,left=PktLeft(rd),pseudo,res;
  CPktRd hdr,body;
  PktSub(rd,&hdr,20);
  if (rd->bad)
    return NETR_IP_LEN;
  sum_all=PktSum(&hdr);
  ver_len=PktU8(&hdr);
  PktSkip(&hdr,1);			//Service type
  total=PktU16(&hdr);
  PktSkip(&hdr,2);			//Packet number. Only matters for split packets.
  frag=PktU16(&hdr);
  ttl=PktU8(&hdr);
  p->ip_proto=PktU8(&hdr);
  PktSkip(&hdr,2);			//Checksum, already in sum_all
  p->ip_src=PktU32(&hdr);
  p->ip_dst=PktU32(&hdr);
  //0x45 is version 4 with a header of 5 x 4 bytes. More would mean IP options, which are
  //hardly used and have a long history of trouble.
  if (hdr.bad || ver_len!=0x45 || !ttl)
    return NETR_IP_HDR;
  if (total<20 || total>left)		//The packet's claim against what really arrived
    return NETR_IP_LEN;
  if (sum_all!=0xFFFF)
    return NETR_IP_SUM;
  if (frag&0xBFFF)			//Anything except "don't split me"
    return NETR_IP_FRAG;
  //Sender 0 is a machine asking DHCP for an address, which goes to everyone by UDP.
  if (p->ip_src==p->ip_dst || (!NetIPOne(p->ip_src) &&
	!(!p->ip_src && p->ip_dst==NET_IP_ALL && p->ip_proto==NET_UDP)))
    return NETR_IP_ADDR;
  if (!NetIPOne(p->ip_dst) &&		//"To everyone" is only for UDP: DHCP needs it
	!(p->ip_dst==NET_IP_ALL && p->ip_proto==NET_UDP))
    return NETR_IP_ADDR;

  //Anything after "total" is padding. The body reader can't see it.
  PktSub(rd,&body,total-20);
  if (rd->bad)
    return NETR_IP_LEN;
  //TCP and UDP checksums also cover the addresses, so that a misdelivered packet is noticed.
  pseudo=(p->ip_src>>16)+(p->ip_src&0xFFFF)+(p->ip_dst>>16)+(p->ip_dst&0xFFFF)+
	p->ip_proto+(total-20);
  switch (p->ip_proto) {
    case NET_ICMP:
      res=NetPktICMP(&body,p);
      break;
    case NET_TCP:
      res=NetPktTCP(&body,p,pseudo);
      break;
    case NET_UDP:
      res=NetPktUDP(&body,p,pseudo);
      break;
    default:
      res=NETR_PROTO;
  }
  p->data=body.buf+body.pos;
  p->data_len=PktLeft(&body);
  return res;
}

I64 NetPktEth(CPktRd *rd,CNetPkt *p)
{//Ethernet: to, from, kind. 14 bytes.
  p->eth_dst=PktMAC(rd);
  p->eth_src=PktMAC(rd);
  p->eth_type=PktU16(rd);
  if (rd->bad)
    return NETR_SIZE;
  //Bit 40 marks a group of cards. A sender is never a group. We belong to no group except
  //"everyone".
  if (!p->eth_src || Bt(&p->eth_src,40))
    return NETR_ETH;
  if (!p->eth_dst || (Bt(&p->eth_dst,40) && p->eth_dst!=NET_MAC_ALL))
    return NETR_ETH;
  switch (p->eth_type) {
    case NET_TYPE_ARP: return NetPktARP(rd,p);
    case NET_TYPE_IP:  return NetPktIP(rd,p);
  }
  return NETR_KIND;
}

public I64 NetPktParse(CNetPkt *p,U8 *buf,I64 size)
{//Check one received frame. Returns NETR_OK or the reason it was refused.
//"size" is what the card says it received. The buffer is only read, never changed.
  CPktRd rd;
  CNetPkt tmp;
  MemSet(&tmp,0,sizeof(CNetPkt));
  PktRdInit(&rd,buf,size);
  if (rd.bad)
    tmp.reason=NETR_SIZE;
  else
    tmp.reason=NetPktEth(&rd,&tmp);
  MemSet(p,0,sizeof(CNetPkt));
  if (tmp.reason==NETR_OK)
    MemCpy(p,&tmp,sizeof(CNetPkt));
  else
    p->reason=tmp.reason;		//Hand over nothing else
  return p->reason;
}
