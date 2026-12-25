#help_index "Network"
//Net.HC - turns the network on and off, sends, receives, finds machines (ARP) and pings.
//Load drivers/MakeDrivers.HC and MakeNet.HC first. Loading this does NOT turn the network on.
//
//  NetUp;				//On. Our address is 10.77.0.2 until DHCP exists.
//  NetPing(NetIP(10,77,0,1));		//Is TempleNet there?
//  NetRep;				//What happened so far
//  NetDown;				//Off
//
//TEMPORARY FENCE: the firewall isn't built yet. Until it is, this file refuses to send to or
//accept from anything outside the private test network 10.77.0.x. See NetInFence(). When
//Fw.HC exists it replaces the fence. Don't just remove the fence.
//
//LIMITS TODAY: packets are only collected while a command such as NetPing runs. There is no Net
//task yet, so we answer nobody in between. One command at a time.

#define NET_FENCE	0x0A4D00	//10.77.0, the first three parts of the address
#define NET_ARP_NUM	8
#define NET_ARP_TIME	(60*JIFFY_FREQ)	//Ask again after a minute
#define NET_BUF		2048

class CNetARP
{//One known machine.
  I64	ip,mac,time;
};

class CNetState
{
  Bool	up;
  CHwDev *hw;
  I64	mac,ip,
	arp_ask;		//The address we are asking about now, or 0
  CNetARP arp[NET_ARP_NUM];
  I64	arp_next,
	sent,got,
	card_drops,		//Refused by the driver
	refused[NETR_NUM],	//Not well formed, by reason
	unwanted;		//Well formed, but not for us or not asked for
};

CNetState net;
MemSet(&net,0,sizeof(CNetState));
U8 net_rx[NET_BUF],net_tx[NET_BUF];

public I64 NetIP(I64 a,I64 b,I64 c,I64 d)
{//NetIP(10,77,0,1) is 10.77.0.1. 0, an impossible address, if a part is out of range.
  if (a<0 || a>255 || b<0 || b>255 || c<0 || c>255 || d<0 || d>255)
    return 0;
  return (a<<24)|(b<<16)|(c<<8)|d;
}

Bool NetInFence(I64 ip)
{//Only the private test network. .0 and .255 mean the network itself and everyone on it.
  return (ip>>8)==NET_FENCE && (ip&0xFF)!=0 && (ip&0xFF)!=255;
}

Bool NetSendFrame(U8 *buf,I64 size)
{//The only way out. Every frame is checked here, whoever built it.
  CNetPkt p;
  I64 to;
  if (!net.up || size<=0)
    return FALSE;
  if (NetPktParse(&p,buf,size)!=NETR_OK)
    return FALSE;			//We don't send what we would refuse
  if (p.eth_src!=net.mac)
    return FALSE;			//Never pretend to be another card
  if (p.eth_type==NET_TYPE_ARP) {
    if (p.arp_src_ip!=net.ip)
      return FALSE;
    to=p.arp_dst_ip;
  } else {
    if (p.ip_src!=net.ip)
      return FALSE;
    to=p.ip_dst;
  }
  if (!NetInFence(to))
    return FALSE;
  if (!(*net.hw->driver->net_send)(net.hw,buf,size))
    return FALSE;
  net.sent++;
  return TRUE;
}

U0 NetARPSave(I64 ip,I64 mac)
{//Remember an answer. The oldest entry makes room.
  I64 i;
  for (i=0;i<NET_ARP_NUM;i++)
    if (net.arp[i].ip==ip)
      break;
  if (i==NET_ARP_NUM) {
    i=net.arp_next;
    net.arp_next=(net.arp_next+1)%NET_ARP_NUM;
  }
  net.arp[i].ip=ip;
  net.arp[i].mac=mac;
  net.arp[i].time=cnts.jiffies;
}

U0 NetARPGot(CNetPkt *p)
{//Someone asks for us: answer. Someone answers our question: remember. Nothing else counts.
  if (p->arp_op==1 && p->arp_dst_ip==net.ip && p->arp_src_ip!=net.ip) {
    //Others must be able to find us, or their answers never arrive.
    NetSendFrame(net_tx,NetBuildARP(net_tx,NET_BUF,2,net.mac,net.ip,p->arp_src_mac,
	  p->arp_src_ip));
  } else if (p->arp_op==2 && net.arp_ask && p->arp_src_ip==net.arp_ask &&
	p->arp_dst_ip==net.ip && p->eth_dst==net.mac) {
    NetARPSave(p->arp_src_ip,p->arp_src_mac);
    net.arp_ask=0;			//The first answer counts. Later ones are unwanted.
  } else
    net.unwanted++;
}

#define NETP_NONE	0	//Nothing waiting
#define NETP_DONE	1	//Took one, dealt with or dropped
#define NETP_PKT	2	//Took one, and it is in *p for the caller

I64 NetPoll(CNetPkt *p)
{//Collect one frame. p->data points into net_rx, so use it before the next NetPoll().
  I64 size;
  if (!net.up)
    return NETP_NONE;
  size=(*net.hw->driver->net_recv)(net.hw,net_rx,NET_BUF);
  if (!size)
    return NETP_NONE;
  net.got++;
  if (size<0) {
    net.card_drops++;
    return NETP_DONE;
  }
  if (NetPktParse(p,net_rx,size)!=NETR_OK) {
    net.refused[p->reason]++;
    return NETP_DONE;
  }
  if (p->eth_dst!=net.mac && p->eth_dst!=NET_MAC_ALL) {
    net.unwanted++;
    return NETP_DONE;
  }
  if (p->eth_type==NET_TYPE_ARP) {
    if (NetInFence(p->arp_src_ip))
      NetARPGot(p);
    else
      net.unwanted++;
    return NETP_DONE;
  }
  if (p->ip_dst!=net.ip || !NetInFence(p->ip_src)) {
    net.unwanted++;
    return NETP_DONE;
  }
  return NETP_PKT;
}

public I64 NetARP(I64 ip)
{//Which network card has this address? 0 if nobody answers within 3 seconds.
  I64 i,try_num,t0;
  CNetPkt p;
  for (i=0;i<NET_ARP_NUM;i++)
    if (ip && net.arp[i].ip==ip && cnts.jiffies-net.arp[i].time<NET_ARP_TIME)
      return net.arp[i].mac;
  for (try_num=0;try_num<3;try_num++) {
    net.arp_ask=ip;
    if (!NetSendFrame(net_tx,NetBuildARP(net_tx,NET_BUF,1,net.mac,net.ip,0,ip)))
      break;
    t0=cnts.jiffies;
    while (net.arp_ask && cnts.jiffies-t0<JIFFY_FREQ)
      if (NetPoll(&p)==NETP_NONE)
	Sleep(1);
      else if (p.reason==NETR_OK && p.eth_type==NET_TYPE_IP)
	net.unwanted++;			//Not an answer to this question
    if (!net.arp_ask) {
      for (i=0;i<NET_ARP_NUM;i++)
	if (net.arp[i].ip==ip)
	  return net.arp[i].mac;
    }
  }
  net.arp_ask=0;
  return 0;
}

public I64 NetPing(I64 ip,I64 cnt=4)
{//Ask another machine if it is there. Returns how many answers came back.
//An answer counts only if address, id, number, length and contents all match.
  I64 i,j,mac,id=RandU16,res=0,r;
  U8 data[32];
  F64 t0;
  Bool got;
  CNetPkt p;
  if (!net.up) {
    "The network is off. Use NetUp;\n";
    return 0;
  }
  if (!NetInFence(ip)) {
    "That address is outside the test network.\n";
    return 0;
  }
  if (!(mac=NetARP(ip))) {
    "Nobody has that address.\n";
    return 0;
  }
  for (i=1;i<=cnt;i++) {
    for (j=0;j<32;j++)
      data[j]=RandU16;
    got=FALSE;
    t0=tS;
    if (!NetSendFrame(net_tx,NetBuildPing(net_tx,NET_BUF,net.mac,mac,net.ip,ip,id,i,data,32))) {
      "Could not send.\n";
      return res;
    }
    while (!got && tS-t0<1.0) {
      r=NetPoll(&p);
      if (r==NETP_NONE)
	Sleep(1);
      else if (r==NETP_PKT) {
	if (p.ip_proto==NET_ICMP && !p.icmp_type && !p.icmp_code && p.ip_src==ip &&
	      p.icmp_rest==((id<<16)|i) && p.data_len==32 && !MemCmp(p.data,data,32))
	  got=TRUE;
	else
	  net.unwanted++;
      }
    }
    if (got) {
      "Answer %d in %5.2f ms\n",i,(tS-t0)*1000;
      res++;
      Sleep(200);
    } else
      "No answer to %d\n",i;
  }
  return res;
}

public I64 NetListen(I64 ms)
{//Collect and check whatever arrives for a while. For tests. Returns the number of frames.
  I64 n=0,r,t0=cnts.jiffies;
  CNetPkt p;
  while (cnts.jiffies-t0<ms) {
    r=NetPoll(&p);
    if (r==NETP_NONE)
      Sleep(1);
    else {
      n++;
      if (r==NETP_PKT)
	net.unwanted++;
      if (!(n&0xFF))
	Yield;
    }
  }
  return n;
}

public U0 NetDown()
{//Off. The card is reset and can't write to memory any more.
  if (net.up) {
    net.up=FALSE;
    (*net.hw->driver->net_stop)(net.hw);
  }
  net.arp_ask=0;
  MemSet(net.arp,0,sizeof(CNetARP)*NET_ARP_NUM);
}

public Bool NetUp(I64 ip=0x0A4D0002)
{//On, with a fixed address. 0x0A4D0002 is 10.77.0.2.
  CHwDev *hw=hw_dev_head.next;
  if (net.up)
    return TRUE;
  if (!NetInFence(ip)) {
    "Our address must be on the test network.\n";
    return FALSE;
  }
  while (hw!=&hw_dev_head && !(hw->driver && hw->driver->net_start))
    hw=hw->next;
  if (hw==&hw_dev_head) {
    "No network card with a driver.\n";
    return FALSE;
  }
  MemSet(&net,0,sizeof(CNetState));
  if (!(*hw->driver->net_start)(hw)) {
    "The network card didn't start.\n";
    return FALSE;
  }
  net.hw=hw;
  net.mac=hw->mac;
  net.ip=ip;
  net.up=TRUE;
  return TRUE;
}

public U0 NetRep()
{//Report. Fits a half-width window.
  I64 i;
  if (net.up)
    "Network ON, %d.%d.%d.%d\n",net.ip.u8[3],net.ip.u8[2],net.ip.u8[1],net.ip.u8[0];
  else
    "Network OFF\n";
  "Sent %d, received %d\n",net.sent,net.got;
  if (net.card_drops)
    "%7d dropped by the card driver\n",net.card_drops;
  for (i=1;i<NETR_NUM;i++)
    if (net.refused[i])
      "%7d %s\n",net.refused[i],NetReason(i);
  "%7d fine, but not asked for\n",net.unwanted;
}
