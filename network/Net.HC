#help_index "Network"
//Net.HC - the heart of the network: one task that collects every packet and hands it to whoever
//is waiting for it, and one function through which every packet leaves.
//Load it with MakeNetAll.HC, after the drivers. Loading does NOT turn the network on.
//
//HOW IT FITS TOGETHER
//  The Net task runs while the network is on. About 1000 times a second it empties the card
//  (NetTake) and moves the address settings along (NetCfgTick, in NetCfg.HC).
//  Someone who wants an answer opens a "slot" that says exactly which answer: from which
//  address and port, to which port. Whatever fits no slot is dropped and counted.
//  All sizes are fixed. A flood can fill the slots but can't take more memory.
//
//TASKS: TempleOS only switches tasks when one of them sleeps or yields. Nothing in NetTake() or
//NetSendFrame() does, so they can't get in each other's way. Keep it like that. Use them on
//processor 0 only.
//
//TEMPORARY FENCE: until the firewall exists, NetInFence() allows only the private test network
//10.77.0.x and private automatic addresses 169.254.x.x, which never leave the local network.
//When Fw.HC exists it replaces the fence. Don't just remove the fence.

#define NET_FENCE	0x0A4D00	//10.77.0, the first three parts of the address
#define NET_ARP_NUM	8
#define NET_ARP_TIME	(60*JIFFY_FREQ)	//Ask again after a minute
#define NET_BUF		2048
#define NET_UDP_NUM	4		//Conversations at once
#define NET_UDP_MAX	1472

class CNetARP
{//One machine on our network.
  I64	ip,mac,			//mac 0: asked, no answer yet
	time;			//Of the answer, or of the last question
};

class CNetUDPSlot
{//One UDP conversation. Holds one message.
  Bool	open,got;
  I64	my_port,from_ip,from_port,	//from_ip 0: anyone (only DHCP needs that)
	src_ip,			//Who really sent it
	len;
  U8	data[NET_UDP_MAX];
};

class CNetState
{
  Bool	up,task_on,crash;
  CHwDev *hw;
  I64	mac,
	ip,mask,gate,dns1,dns2;	//All 0 until NetCfg.HC sets them
  CNetARP arp[NET_ARP_NUM];

  //The ping we are waiting for
  Bool	ping_open,ping_got;
  I64	ping_ip,ping_rest,ping_len;
  U8	ping_data[32];

  //Is someone else using an address? See NetCfg.HC.
  I64	probe_ip;
  Bool	probe_hit;
  I64	conflicts;

  I64	sent,got,
	card_drops,		//Refused by the driver
	refused[NETR_NUM],	//Not well formed, by reason
	unwanted;		//Well formed, but not for us or not asked for
};

CNetState net;
CNetUDPSlot net_udp[NET_UDP_NUM];
MemSet(&net,0,sizeof(CNetState));
MemSet(net_udp,0,sizeof(CNetUDPSlot)*NET_UDP_NUM);
U8 net_rx[NET_BUF],net_tx[NET_BUF];

extern U0 NetCfgTick();		//In NetCfg.HC
extern U0 TCPTick();			//In NetTCP.HC
extern Bool TCPGot(CNetPkt *p);

//================================ Addresses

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

Bool NetIsPrivate(I64 ip)
{//An automatic private address, 169.254.1.0 to 169.254.254.255 (RFC 3927)
  return (ip>>16)==0xA9FE && (ip>>8&0xFF)!=0 && (ip>>8&0xFF)!=255;
}

Bool NetInFence(I64 ip)
{
  if (NetIsPrivate(ip))
    return TRUE;
  return (ip>>8)==NET_FENCE && (ip&0xFF)!=0 && (ip&0xFF)!=255;
}

Bool NetMaskOk(I64 mask)
{//A mask is a row of ones, then zeros. 8 to 30 ones make sense.
  I64 rest=mask^0xFFFFFFFF;
  return mask>=0xFF000000 && mask<=0xFFFFFFFC && !(rest&(rest+1));
}

Bool NetHostOk(I64 ip,I64 mask)
{//Can ip be one machine in this network? The first and last address have special meanings.
  I64 rest=mask^0xFFFFFFFF;
  return NetIPOne(ip) && (ip&rest)!=0 && (ip&rest)!=rest;
}

I64 NetNextHop(I64 ip)
{//Whom do we hand a packet for this address? Same network: the machine itself. Otherwise the
//gateway, or 0 without one. Private automatic addresses never go through a gateway.
  if (NetIsPrivate(ip) || (net.mask && (ip&net.mask)==(net.ip&net.mask)))
    return ip;
  if (NetIsPrivate(net.ip))
    return 0;
  return net.gate;
}

//================================ Sending

Bool NetSendFrame(U8 *buf,I64 size)
{//The only way out. Every frame is checked here, whoever built it.
  CNetPkt p;
  Bool ok;
  if (!net.up || size<=0)
    return FALSE;
  if (NetPktParse(&p,buf,size)!=NETR_OK)
    return FALSE;			//We don't send what we would refuse
  if (p.eth_src!=net.mac)
    return FALSE;			//Never pretend to be another card
  if (p.eth_type==NET_TYPE_ARP) {
    //Without an address (0) we may only ask. The answer to such a question goes to "0" too.
    if (p.arp_src_ip)
      ok=p.arp_src_ip==net.ip;
    else
      ok=p.arp_op==1;
    if (p.arp_dst_ip)
      ok=ok && NetInFence(p.arp_dst_ip);
  } else if (p.ip_dst==NET_IP_ALL)	//To everyone: DHCP and nothing else
    ok=p.ip_proto==NET_UDP && p.src_port==68 && p.dst_port==67 && !p.ip_src;
  else
    ok=net.ip && p.ip_src==net.ip && NetInFence(p.ip_dst);
  if (!ok)
    return FALSE;
  if (!(*net.hw->driver->net_send)(net.hw,buf,size))
    return FALSE;
  net.sent++;
  return TRUE;
}

//================================ Finding machines (ARP)

public I64 NetMACGet(I64 ip)
{//The card address for an IP address on our network, or 0 if it isn't known yet. Then it asks,
//at most once a second. Doesn't wait: call it again later.
  I64 i,use=0;
  CNetARP *a;
  if (ip==NET_IP_ALL)
    return NET_MAC_ALL;
  if (!ip || !net.ip)
    return 0;
  for (i=0;i<NET_ARP_NUM;i++)
    if (net.arp[i].ip==ip)
      break;
  if (i==NET_ARP_NUM) {			//Not in the list: the oldest makes room
    for (i=1;i<NET_ARP_NUM;i++)
      if (net.arp[i].time<net.arp[use].time)
	use=i;
    a=&net.arp[use];
    a->ip=ip;
    a->mac=0;
    a->time=-NET_ARP_TIME;
  } else
    a=&net.arp[i];
  if (a->mac) {
    if (cnts.jiffies-a->time<NET_ARP_TIME)
      return a->mac;
    a->mac=0;				//Too old. People swap cards and addresses.
    a->time=-NET_ARP_TIME;
  }
  if (cnts.jiffies-a->time>=JIFFY_FREQ) {
    a->time=cnts.jiffies;
    NetSendFrame(net_tx,NetBuildARP(net_tx,NET_BUF,1,net.mac,net.ip,0,ip));
  }
  return 0;
}

public I64 NetARP(I64 ip,I64 ms=3000)
{//The same, but waits for the answer. 0 if nobody answers.
  I64 mac,t0=cnts.jiffies;
  while (!(mac=NetMACGet(ip)) && net.up && cnts.jiffies-t0<ms)
    Sleep(1);
  return mac;
}

U0 NetARPGot(CNetPkt *p)
{//A question about us: answer. An answer to our question: remember. Nothing else counts.
  I64 i;
  if (p->arp_src_mac==net.mac) {
    net.unwanted++;			//An echo of ourselves
    return;
  }
  if (net.probe_ip && (p->arp_src_ip==net.probe_ip ||
	(!p->arp_src_ip && p->arp_op==1 && p->arp_dst_ip==net.probe_ip)))
    net.probe_hit=TRUE;			//The address we want is taken, or wanted by another too
  if (net.ip && p->arp_src_ip==net.ip)
    net.conflicts++;			//Someone else uses our address. NetRep shows it.
  if (p->arp_op==1 && net.ip && p->arp_dst_ip==net.ip && p->arp_src_ip!=net.ip)
    NetSendFrame(net_tx,NetBuildARP(net_tx,NET_BUF,2,net.mac,net.ip,p->arp_src_mac,
	  p->arp_src_ip));
  else if (p->arp_op==2 && p->arp_dst_ip==net.ip && p->eth_dst==net.mac && net.ip) {
    for (i=0;i<NET_ARP_NUM;i++)
      if (net.arp[i].ip==p->arp_src_ip && !net.arp[i].mac) {
	net.arp[i].mac=p->arp_src_mac;	//The first answer counts. Later ones are unwanted.
	net.arp[i].time=cnts.jiffies;
	return;
      }
    net.unwanted++;
  } else
    net.unwanted++;
}

//================================ UDP

public I64 NetUDPOpen(I64 from_ip,I64 from_port,I64 my_port=0)
{//Reserve a slot for one conversation. Without my_port, we take one that is hard to guess.
//Returns the slot number, or -1 if all are in use.
  I64 i,j;
  for (i=0;i<NET_UDP_NUM;i++)
    if (!net_udp[i].open) {
      if (!my_port)
	do {
	  my_port=49152+NetRandN(16384);
	  for (j=0;j<NET_UDP_NUM;j++)
	    if (net_udp[j].open && net_udp[j].my_port==my_port)
	      my_port=0;
	} while (!my_port);
      net_udp[i].got=FALSE;
      net_udp[i].my_port=my_port;
      net_udp[i].from_ip=from_ip;
      net_udp[i].from_port=from_port;
      net_udp[i].open=TRUE;
      return i;
    }
  return -1;
}

public U0 NetUDPClose(I64 slot)
{//End a conversation. Others can use the slot again.
  if (0<=slot<NET_UDP_NUM)
    net_udp[slot].open=net_udp[slot].got=FALSE;
}

public Bool NetUDPSend(I64 slot,U8 *data,I64 len)
{//Send to the other side of the conversation. May wait up to 3 seconds to find the machine.
  CNetUDPSlot *s=&net_udp[slot];
  I64 mac=NetARP(NetNextHop(s->from_ip));
  if (!mac)
    return FALSE;
  return NetSendFrame(net_tx,NetBuildUDP(net_tx,NET_BUF,net.mac,mac,net.ip,s->from_ip,
	s->my_port,s->from_port,data,len));
}

//================================ Receiving

Bool NetGive(CNetPkt *p)
{//Hand a good IP packet to whoever waits for it. FALSE if nobody does.
  I64 i;
  CNetUDPSlot *s;
  switch (p->ip_proto) {
    case NET_UDP:
      for (i=0;i<NET_UDP_NUM;i++) {
	s=&net_udp[i];
	if (s->open && !s->got && s->my_port==p->dst_port && s->from_port==p->src_port &&
	      (!s->from_ip || s->from_ip==p->ip_src) && p->data_len<=NET_UDP_MAX) {
	  if (p->udp_no_sum && s->from_port!=67)
	    return FALSE;		//Only DHCP may leave out the checksum
	  if (p->ip_dst==NET_IP_ALL && s->my_port!=68)
	    return FALSE;		//Only DHCP talks to everyone
	  MemCpy(s->data,p->data,p->data_len);
	  s->len=p->data_len;
	  s->src_ip=p->ip_src;
	  s->got=TRUE;
	  return TRUE;
	}
      }
      return FALSE;
    case NET_TCP:
      return TCPGot(p);
    case NET_ICMP:
      if (net.ping_open && !net.ping_got && !p->icmp_type && !p->icmp_code &&
	    p->ip_src==net.ping_ip && p->icmp_rest==net.ping_rest &&
	    p->data_len==net.ping_len && !MemCmp(p->data,net.ping_data,net.ping_len)) {
	net.ping_got=TRUE;
	return TRUE;
      }
      return FALSE;
  }
  return FALSE;
}

Bool NetTake()
{//Collect and deal with one frame. FALSE if none was waiting.
  CNetPkt p;
  I64 size=(*net.hw->driver->net_recv)(net.hw,net_rx,NET_BUF);
  if (!size)
    return FALSE;
  net.got++;
  if (size<0)
    net.card_drops++;
  else if (NetPktParse(&p,net_rx,size)!=NETR_OK)
    net.refused[p.reason]++;
  else if (p.eth_dst!=net.mac && p.eth_dst!=NET_MAC_ALL)
    net.unwanted++;
  else if (p.eth_type==NET_TYPE_ARP) {
    if (!p.arp_src_ip || NetInFence(p.arp_src_ip))
      NetARPGot(&p);
    else
      net.unwanted++;
  } else if ((p.ip_dst!=NET_IP_ALL && (!net.ip || p.ip_dst!=net.ip)) ||
	!NetInFence(p.ip_src) || !NetGive(&p))
    net.unwanted++;
  return TRUE;
}

U0 NetTask(U8 *)
{//The Net task. At most 256 frames in a row, so that a flood can't stop TempleOS.
  I64 n;
  net.task_on=TRUE;
  try {
    while (net.up) {
      n=0;
      while (n<256 && NetTake)
	n++;
      NetCfgTick;
      TCPTick;
      Sleep(1);
    }
  } catch {				//A mistake in our code: everything off
    net.up=FALSE;
    net.crash=TRUE;
    (*net.hw->driver->net_stop)(net.hw);
    Fs->catch_except=TRUE;
  }
  net.task_on=FALSE;
}

//================================ On and off

U0 NetForget()
{//Forget everything we learned about the network.
  MemSet(net.arp,0,sizeof(CNetARP)*NET_ARP_NUM);
  net.ip=net.mask=net.gate=net.dns1=net.dns2=0;
  net.probe_ip=0;
  net.probe_hit=FALSE;
}

public U0 NetDown()
{//Off. The card is reset and can't write to memory any more.
  I64 i;
  if (net.up) {
    net.up=FALSE;
    for (i=0;i<1000 && net.task_on;i++)
      Sleep(1);
    (*net.hw->driver->net_stop)(net.hw);
  }
  NetForget;
  for (i=0;i<NET_UDP_NUM;i++)
    NetUDPClose(i);
}

Bool NetCardOn(CHwDev *hw=NULL)
{//Start the card and the Net task. No address yet: that is up to NetCfg.HC.
  if (net.up)
    return TRUE;
  if (!hw) {				//The first card with a driver
    hw=hw_dev_head.next;
    while (hw!=&hw_dev_head && !(hw->driver && hw->driver->net_start))
      hw=hw->next;
    if (hw==&hw_dev_head) {
      "No network card with a driver.\n";
      return FALSE;
    }
  }
  NetDown;
  MemSet(&net,0,sizeof(CNetState));
  if (!(*hw->driver->net_start)(hw)) {
    "The network card didn't start. Is the cable connected?\n";
    return FALSE;
  }
  net.hw=hw;
  net.mac=hw->mac;
  net.up=TRUE;
  Spawn(&NetTask,NULL,"Net",,,0x20000);	//128 KB of stack: packets are built on it
  return TRUE;
}
