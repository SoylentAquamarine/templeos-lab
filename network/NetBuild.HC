#help_index "Network;Network/Packets"
//NetBuild.HC - builds packets to send. The partner of NetPkt.HC.
//
//Each function returns the frame size, or 0 if it didn't fit. They only fill a buffer. Sending
//is the job of Net.HC, which also checks every frame with NetPktParse() first: what we would
//refuse from others, we never send.

#define NET_MIN_FRAME	60	//Ethernet needs at least this much, without its 4 check bytes

public I64 NetBuildARP(U8 *buf,I64 max,I64 op,I64 src_mac,I64 src_ip,I64 dst_mac,I64 dst_ip)
{//ARP (RFC 826). op 1: "who has dst_ip?", sent to everyone, dst_mac is ignored.
//op 2: "src_ip is at src_mac", sent to dst_mac only.
  CPktWr w;
  PktWrInit(&w,buf,max);
  if (op==1) {
    PktPutMAC(&w,NET_MAC_ALL);
    dst_mac=0;				//Unknown. That is what we are asking.
  } else
    PktPutMAC(&w,dst_mac);
  PktPutMAC(&w,src_mac);
  PktPut16(&w,NET_TYPE_ARP);
  PktPut16(&w,1);			//Ethernet
  PktPut16(&w,NET_TYPE_IP);
  PktPut8(&w,6);			//Address sizes
  PktPut8(&w,4);
  PktPut16(&w,op);
  PktPutMAC(&w,src_mac);
  PktPut32(&w,src_ip);
  PktPutMAC(&w,dst_mac);
  PktPut32(&w,dst_ip);
  PktPad(&w,NET_MIN_FRAME);
  if (w.bad)
    return 0;
  return w.pos;
}

public U0 NetIPBegin(CPktWr *w,I64 src_mac,I64 dst_mac,I64 proto,I64 src_ip,I64 dst_ip)
{//Ethernet and IPv4 headers, 34 bytes. Lengths and checksums stay 0 until NetIPEnd().
  PktPutMAC(w,dst_mac);
  PktPutMAC(w,src_mac);
  PktPut16(w,NET_TYPE_IP);
  PktPut8(w,0x45);			//Version 4, 20-byte header
  PktPut8(w,0);
  PktPut16(w,0);			//Total length, later
  PktPut16(w,0);			//Packet number. Not needed when splitting is forbidden.
  PktPut16(w,0x4000);			//Don't split this packet
  PktPut8(w,64);			//May pass through 64 routers
  PktPut8(w,proto);
  PktPut16(w,0);			//Checksum, later
  PktPut32(w,src_ip);
  PktPut32(w,dst_ip);
}

public I64 NetIPEnd(CPktWr *w)
{//Fill in lengths and checksums, and pad. Returns the frame size, or 0.
//The TCP, UDP or ICMP part must begin at byte 34, as NetIPBegin() leaves it.
  I64 total=w->pos-14,len=w->pos-34,at,sum0=0,sum,i;
  CPktRd rd;
  if (w->bad || len<8)
    return 0;
  PktPatch16(w,16,total);
  PktRdInit(&rd,w->buf+14,20);
  PktPatch16(w,24,PktSum(&rd)^0xFFFF);
  switch (w->buf[23]) {			//Where each protocol keeps its checksum
    case NET_ICMP: at=36; break;
    case NET_TCP:  at=50; break;
    case NET_UDP:
      at=40;
      PktPatch16(w,38,len);		//UDP says its length again
      break;
    default:
      return 0;
  }
  if (w->buf[23]!=NET_ICMP) {		//TCP and UDP include the addresses in the sum
    sum0=w->buf[23]+len;
    for (i=26;i<34;i+=2)
      sum0+=(w->buf[i]<<8)|w->buf[i+1];
  }
  PktRdInit(&rd,w->buf+34,len);
  sum=PktSum(&rd,sum0)^0xFFFF;
  if (!sum && w->buf[23]==NET_UDP)
    sum=0xFFFF;				//In UDP, 0 means "no checksum"
  PktPatch16(w,at,sum);
  PktPad(w,NET_MIN_FRAME);
  if (w->bad)
    return 0;
  return w->pos;
}

public I64 NetBuildPing(U8 *buf,I64 max,I64 src_mac,I64 dst_mac,I64 src_ip,I64 dst_ip,
	I64 id,I64 seq,U8 *data,I64 data_len)
{//ICMP echo request (RFC 792): "are you there?" The answer brings back id, seq and data.
  CPktWr w;
  PktWrInit(&w,buf,max);
  NetIPBegin(&w,src_mac,dst_mac,NET_ICMP,src_ip,dst_ip);
  PktPut8(&w,8);
  PktPut8(&w,0);
  PktPut16(&w,0);			//Checksum, later
  PktPut16(&w,id);
  PktPut16(&w,seq);
  PktPutBytes(&w,data,data_len);
  return NetIPEnd(&w);
}

public I64 NetBuildTCP(U8 *buf,I64 max,I64 src_mac,I64 dst_mac,I64 src_ip,I64 dst_ip,
	I64 src_port,I64 dst_port,I64 seq,I64 ack,I64 flags,I64 wnd,I64 mss,U8 *data,I64 data_len)
{//TCP (RFC 9293): one segment. mss: the largest piece we accept, only for the first one. 0: leave out.
  CPktWr w;
  PktWrInit(&w,buf,max);
  NetIPBegin(&w,src_mac,dst_mac,NET_TCP,src_ip,dst_ip);
  PktPut16(&w,src_port);
  PktPut16(&w,dst_port);
  PktPut32(&w,seq);
  PktPut32(&w,ack);
  if (mss)
    PktPut8(&w,0x60);			//Header of 6 x 4 bytes
  else
    PktPut8(&w,0x50);
  PktPut8(&w,flags);
  PktPut16(&w,wnd);
  PktPut32(&w,0);			//Checksum, later. No urgent data.
  if (mss) {
    PktPut16(&w,0x0204);
    PktPut16(&w,mss);
  }
  PktPutBytes(&w,data,data_len);
  return NetIPEnd(&w);
}

public I64 NetBuildUDP(U8 *buf,I64 max,I64 src_mac,I64 dst_mac,I64 src_ip,I64 dst_ip,
	I64 src_port,I64 dst_port,U8 *data,I64 data_len)
{//UDP (RFC 768): one short message.
  CPktWr w;
  PktWrInit(&w,buf,max);
  NetIPBegin(&w,src_mac,dst_mac,NET_UDP,src_ip,dst_ip);
  PktPut16(&w,src_port);
  PktPut16(&w,dst_port);
  PktPut32(&w,0);			//Length and checksum, later
  PktPutBytes(&w,data,data_len);
  return NetIPEnd(&w);
}
