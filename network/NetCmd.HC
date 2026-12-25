#help_index "Network"
//NetCmd.HC - what a person types. The Windows and Linux commands they match:
//
//  NetUp;		 on			ifup
//  NetDown;		 off			ifdown
//  NetRep;		 addresses in use	ipconfig /all, ip addr
//  NetSetup;		 change the settings	Network settings
//  NetRenew;		 ask for an address	ipconfig /renew
//  NetRelease;		 give it back		ipconfig /release
//  NetPing("test.temple"); is it there?	ping
//  NetName("test.temple"); look up a name	nslookup
//  NetARPRep;		 known machines		arp -a
//  DNSRep; DNSFlush;	 remembered names	ipconfig /displaydns, /flushdns
//  NetStats;		 packet counts		netstat -s

#define DNS_CACHE_NUM	16

class CDNSCache
{
  I64	ip,until;		//until: jiffies
  U8	name[DNS_NAME];
};

CDNSCache dns_cache[DNS_CACHE_NUM];
MemSet(dns_cache,0,sizeof(CDNSCache)*DNS_CACHE_NUM);
I64 dns_cache_next=0;

//================================ Names

public I64 NetLookup(U8 *name,I64 *_reason=NULL)
{//Name or "10.77.0.1" to an address. 0 if it can't be found, and *_reason says why (DNSR_).
//Every try uses a new random port and a new random number (RFC 5452).
  U8 msg[512],low[DNS_NAME];
  I64 i,try_num,id,server,slot,len,t0,ip,ttl,reason=DNSR_SERVER,r;
  if (ip=NetIPParse(name)) {
    if (_reason)
      *_reason=DNSR_OK;
    return ip;
  }
  if (!DNSNameOk(name)) {
    if (_reason)
      *_reason=DNSR_BAD;
    return 0;
  }
  for (i=0;name[i];i++)
    low[i]=DNSLower(name[i]);
  low[i]=0;
  for (i=0;i<DNS_CACHE_NUM;i++)
    if (dns_cache[i].ip && cnts.jiffies<dns_cache[i].until && !StrCmp(dns_cache[i].name,low)) {
      if (_reason)
	*_reason=DNSR_OK;
      return dns_cache[i].ip;
    }

  for (try_num=0;try_num<4 && net.up;try_num++) {	//First server, second, first, second
    server=net.dns1;
    if (try_num&1)
      server=net.dns2;
    if (server) {
      id=NetRand&0xFFFF;
      slot=NetUDPOpen(server,53);
      if (slot<0)
	break;
      len=DNSBuild(msg,512,id,low);
      if (NetUDPSend(slot,msg,len)) {
	t0=cnts.jiffies;
	while (net.up && cnts.jiffies-t0<2*JIFFY_FREQ) {
	  if (net_udp[slot].got) {
	    r=DNSParse(net_udp[slot].data,net_udp[slot].len,id,low,&ip,&ttl);
	    if (r==DNSR_NOT_OURS || r==DNSR_BAD)
	      net_udp[slot].got=FALSE;		//Perhaps forged. The real one may still come.
	    else {
	      reason=r;
	      break;
	    }
	  }
	  Sleep(1);
	}
      }
      NetUDPClose(slot);
      if (reason==DNSR_OK) {		//Remember it, 30 seconds to 1 hour
	i=dns_cache_next;
	dns_cache_next=(dns_cache_next+1)%DNS_CACHE_NUM;
	StrCpy(dns_cache[i].name,low);
	dns_cache[i].ip=ip;
	dns_cache[i].until=cnts.jiffies+ClampI64(ttl,30,3600)*JIFFY_FREQ;
      }
      if (reason!=DNSR_SERVER)
	break;
    }
  }
  if (_reason)
    *_reason=reason;
  if (reason==DNSR_OK)
    return ip;
  return 0;
}

public U0 DNSFlush()
{//Forget all names.
  MemSet(dns_cache,0,sizeof(CDNSCache)*DNS_CACHE_NUM);
}

public U0 DNSRep()
{//Show the names we remember, with their addresses.
  I64 i;
  U8 st[16];
  for (i=0;i<DNS_CACHE_NUM;i++)
    if (dns_cache[i].ip && cnts.jiffies<dns_cache[i].until)
      "%-15ts %s\n",NetIPSt(st,dns_cache[i].ip),dns_cache[i].name;
}

I64 NetFind(U8 *name)
{//Look up a name for a command, and explain it when that fails.
  I64 ip,reason;
  if (!net.up) {
    "The network is off. Use NetUp;\n";
    return 0;
  }
  if (!net.ip) {
    "We have no address yet. See NetRep;\n";
    return 0;
  }
  if (!(ip=NetLookup(name,&reason)))
    switch (reason) {
      case DNSR_BAD:
	"That isn't a valid name or address.\n";
	break;
      case DNSR_NO_NAME:
	"That name doesn't exist.\n";
	break;
      case DNSR_NO_ADDR:
	"That name has no IPv4 address.\n";
	break;
      default:
	if (net.dns1 || net.dns2)
	  "The name server doesn't answer.\n";
	else
	  "No name server is set.\n";
    }
  return ip;
}

public I64 NetName(U8 *name)
{//Look up a name and show the address.
  U8 st[16];
  I64 ip=NetFind(name);
  if (ip)
    "%s\n",NetIPSt(st,ip);
  return ip;
}

//================================ Ping

public I64 NetPing(U8 *name,I64 cnt=4)
{//Ask a machine if it is there. Returns how many answers came back.
  I64 i,j,ip,mac,id=NetRand&0xFFFF,res=0;
  U8 st[16];
  F64 t0;
  if (!(ip=NetFind(name)))
    return 0;
  if (!NetInFence(ip)) {
    "%s is outside the test network.\n",NetIPSt(st,ip);
    return 0;
  }
  if (ip==net.ip) {
    "That's us.\n";
    return 0;
  }
  if (!(mac=NetARP(NetNextHop(ip)))) {
    "%s doesn't answer.\n",NetIPSt(st,ip);
    return 0;
  }
  for (i=1;i<=cnt && net.up;i++) {
    for (j=0;j<32;j++)
      net.ping_data[j]=NetRand;
    net.ping_ip=ip;
    net.ping_rest=(id<<16)|i;
    net.ping_len=32;
    net.ping_got=FALSE;
    net.ping_open=TRUE;
    t0=tS;
    if (!NetSendFrame(net_tx,NetBuildPing(net_tx,NET_BUF,net.mac,mac,net.ip,ip,id,i,
	  net.ping_data,32))) {
      "Could not send.\n";
      break;
    }
    while (!net.ping_got && net.up && tS-t0<1.0)
      Sleep(1);
    if (net.ping_got) {
      "Answer %d from %s in %5.2f ms\n",i,NetIPSt(st,ip),(tS-t0)*1000;
      res++;
      if (i<cnt)
	Sleep(200);
    } else
      "No answer to %d\n",i;
  }
  net.ping_open=FALSE;
  return res;
}

//================================ Reports

U0 NetRepIP(U8 *what,I64 ip)
{
  U8 st[16];
  if (ip)
    "%-13ts%s\n",what,NetIPSt(st,ip);
  else
    "%-13ts-\n",what;
}

public U0 NetRep()
{//Addresses and settings in use. Fits a half-width window.
  I64 left;
  if (net.crash)
    "$$RED$$The network code crashed and was stopped.$$FG$$\n";
  if (!net.up) {
    "Network OFF\n";
    return;
  }
  "Network ON   %s\n",net.hw->driver->name;
  "%-13ts%s\n","Card",net.hw->note;
  "%-13ts%s\n","This machine",net_cfg.host;
  NetRepIP("Address",net.ip);
  switch (net_cfg_src) {
    case NSRC_DHCP:
      left=net_cfg_offer.lease-(cnts.jiffies-net_cfg_lease_t0)/JIFFY_FREQ;
      "             automatic, %d s left\n",left;
      break;
    case NSRC_PRIVATE:
      "             private, no DHCP server\n";
      break;
    case NSRC_FIXED:
      "             fixed\n";
      break;
    default:
      if (net_cfg_state==NC_OFF)
	"             given back. NetRenew gets a new one\n";
      else if (net_cfg_state!=NC_FAILED)
	"             still looking\n";
  }
  NetRepIP("Mask",net.mask);
  NetRepIP("Gateway",net.gate);
  NetRepIP("Name server",net.dns1);
  if (net.dns2)
    NetRepIP("",net.dns2);
  if (*net_cfg_msg)
    "$$RED$$%s$$FG$$\n",net_cfg_msg;
  if (net.conflicts)
    "$$RED$$Another machine uses our address!$$FG$$\n";
  if (net_rand_weak)
    "$$RED$$Weak random numbers: easier to fool.$$FG$$\n";
}

public U0 NetStats()
{//Packet counts, and why packets were refused.
  I64 i;
  "Sent %d, received %d\n",net.sent,net.got;
  if (net.card_drops)
    "%7d dropped by the card driver\n",net.card_drops;
  for (i=1;i<NETR_NUM;i++)
    if (net.refused[i])
      "%7d %s\n",net.refused[i],NetReason(i);
  "%7d fine, but not asked for\n",net.unwanted;
}

public U0 NetARPRep()
{//Machines we have found on our network.
  I64 i;
  U8 st[16];
  for (i=0;i<NET_ARP_NUM;i++)
    if (net.arp[i].mac)
      "%-15ts %012X\n",NetIPSt(st,net.arp[i].ip),net.arp[i].mac;
}

//================================ On, off, settings

Bool NetSettle()
{//Wait until there is an address, at most 40 seconds.
  I64 t0=cnts.jiffies;
  while (net.up && net_cfg_state!=NC_BOUND && net_cfg_state!=NC_FAILED &&
	net_cfg_state!=NC_WAIT && cnts.jiffies-t0<40*JIFFY_FREQ)
    Sleep(10);
  return net.ip!=0;
}

public Bool NetUp(CHwDev *hw=NULL)
{//Turn the network on and get an address.
  if (!net.up) {
    if (!NetCardOn(hw))
      return FALSE;
    NetCfgStart;
  }
  if (NetSettle)
    return TRUE;
  "No address. %s\n",net_cfg_msg;
  return FALSE;
}

public Bool NetRenew()
{//Start over and get an address again.
  if (!net.up)
    return NetUp;
  NetCfgStart;
  return NetSettle;
}

public U0 NetRelease()
{//Give an automatic address back to the server and stay without one. NetRenew gets a new one.
  if (net.up && net_cfg_src==NSRC_DHCP) {
    net_cfg_xid=NetRand&0xFFFFFFFF;
    NetARP(NetNextHop(net_cfg_offer.server));
    NetCfgSend(DHCP_RELEASE);
  }
  net_cfg_state=NC_OFF;
  net_cfg_src=NSRC_NONE;
  NetForget;
}

public Bool NetSetup()
{//Show the settings to change. Saves them, and uses them at once if the network is on.
  CNetCfg c;
  U8 *err;
  MemCpy(&c,&net_cfg,sizeof(CNetCfg));
  while (TRUE) {
    if (!PopUpForm(&c,"CNetCfg",,"$$PURPLE$$Network settings$$FG$$\n\n",
	  "$$GREEN$$ESC$$FG$$ saves, $$GREEN$$SHIFT-ESC$$FG$$ cancels\n"))
      return FALSE;			//Cancelled
    if (!(err=NetCfgCheck(&c)))
      break;
    PopUpOk(err);
  }
  MemCpy(&net_cfg,&c,sizeof(CNetCfg));
  NetCfgSave;
  if (net.up)
    NetCfgStart;
  return TRUE;
}
