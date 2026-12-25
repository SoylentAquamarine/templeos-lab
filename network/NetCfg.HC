#help_index "Network"
//NetCfg.HC - the network settings, and how TempleOS gets an address.
//
//SETTINGS are the usual ones from Windows and Linux: automatic or fixed address, mask, gateway,
//two name servers, this machine's name. They live in C:/Home/NetCfg.TXT as plain text. The file
//is only read, never run. Change them with NetSetup; or edit the file.
//
//AUTOMATIC works like Windows:
// 1. Ask a DHCP server for an address.
// 2. No server answers: choose a private address, 169.254.x.x (RFC 3927). Windows calls this
//    APIPA. Machines on the same network can then still talk to each other.
// 3. Keep asking for a server every 5 minutes, and move to a proper address when one answers.
//Before using ANY address we ask the network if someone already has it.
//
//NetCfgTick() is called all the time by the Net task. It must never wait, only look at the
//clock and do the next small thing. net_cfg_state says where it is:
//
//  DISCOVER --offer--> REQUEST --ack--> PROBE --free--> BOUND --half time--> RENEW --ack--> BOUND
//     |  no answer                       ^ |taken: DISCOVER or another private address
//     +--> choose a private address -----+

#define NET_CFG_FILE	"C:/Home/NetCfg.TXT"

class CNetCfg
{//The settings. The "format" parts are what NetSetup shows.
  Bool	auto_ip		format "$$CB,\"Get an address automatically\"$$\n";
  Bool	auto_private	format "$$CB,\"Private address if that fails\"$$\n\n";
  U8	ip[16]		format "$$DA-P,LEN=15,A=\"Address     :%s\"$$\n";
  U8	mask[16]	format "$$DA-P,LEN=15,A=\"Mask        :%s\"$$\n";
  U8	gate[16]	format "$$DA-P,LEN=15,A=\"Gateway     :%s\"$$\n\n";
  U8	dns1[16]	format "$$DA-P,LEN=15,A=\"Name server :%s\"$$\n";
  U8	dns2[16]	format "$$DA-P,LEN=15,A=\"Second one  :%s\"$$\n\n";
  U8	host[16]	format "$$DA-P,LEN=15,A=\"This machine:%s\"$$\n\n";
};

#define NC_OFF		0
#define NC_DISCOVER	1
#define NC_REQUEST	2
#define NC_PROBE	3
#define NC_BOUND	4
#define NC_RENEW	5
#define NC_WAIT		6	//Pause, then DISCOVER
#define NC_FAILED	7	//Needs a person

#define NSRC_NONE	0
#define NSRC_DHCP	1
#define NSRC_PRIVATE	2
#define NSRC_FIXED	3

CNetCfg net_cfg;
I64 net_cfg_state=NC_OFF,net_cfg_step,net_cfg_next,	//next: when to act (jiffies)
	net_cfg_src=NSRC_NONE,		//Where the address in use came from
	net_cfg_probe_src,		//Where the address being checked came from
	net_cfg_slot=-1,net_cfg_xid,net_cfg_rounds,net_cfg_tries,
	net_cfg_lease_t0;		//When the lease began
CDHCPMsg net_cfg_offer;			//What the server gave us
U8 *net_cfg_msg="";			//Last problem, for NetRep

//================================ The settings

public U8 *NetCfgCheck(CNetCfg *c)
{//Are these settings usable? NULL if so, otherwise what is wrong.
  I64 i,ip,mask,gate;
  for (i=0;c->host[i];i++)
    if (!('a'<=c->host[i]<='z' || 'A'<=c->host[i]<='Z' || '0'<=c->host[i]<='9' ||
	  (c->host[i]=='-' && i)))
      return "The machine name may only have letters, digits and -";
  if (*c->dns1 && !NetIPOne(NetIPParse(c->dns1)))
    return "The name server is not a valid address";
  if (*c->dns2 && !NetIPOne(NetIPParse(c->dns2)))
    return "The second name server is not a valid address";
  if (c->auto_ip)
    return NULL;
  ip=NetIPParse(c->ip);
  mask=NetIPParse(c->mask);
  if (!NetMaskOk(mask))
    return "The mask is not valid. The usual one is 255.255.255.0";
  if (!NetHostOk(ip,mask))
    return "The address is not valid";
  if (!NetInFence(ip))
    return "For now only 10.77.0.x, the test network, is allowed";
  if (*c->gate) {
    gate=NetIPParse(c->gate);
    if (!NetHostOk(gate,mask) || (gate&mask)!=(ip&mask) || gate==ip)
      return "The gateway must be another machine on the same network";
  }
  return NULL;
}

public U0 NetCfgDefault(CNetCfg *c)
{//Fill in the normal settings: everything automatic.
  MemSet(c,0,sizeof(CNetCfg));
  c->auto_ip=TRUE;
  c->auto_private=TRUE;
  StrCpy(c->mask,"255.255.255.0");
  StrCpy(c->host,"TEMPLEOS");
}

U0 NetCfgField(U8 *file,U8 *key,U8 *dst)
{//Copy the value of one "key=value" line, at most 15 characters.
  I64 i,n=StrLen(key);
  while (*file) {
    if (!StrNCmp(file,key,n) && file[n]=='=') {
      file+=n+1;
      for (i=0;i<15 && file[i]>' ';i++)
	dst[i]=file[i];
      dst[i]=0;
      return;
    }
    while (*file && *file!='\n')
      file++;
    if (*file)
      file++;
  }
}

public U0 NetCfgLoad()
{//Read the settings file. Anything wrong in it: use the normal settings instead.
  U8 *file,yes[16],*err;
  NetCfgDefault(&net_cfg);
  if (!FileFind(NET_CFG_FILE))
    return;
  if (!(file=FileRead(NET_CFG_FILE)))
    return;
  StrCpy(yes,"yes");
  NetCfgField(file,"automatic",yes);
  net_cfg.auto_ip=!StrCmp(yes,"yes");
  StrCpy(yes,"yes");
  NetCfgField(file,"private",yes);
  net_cfg.auto_private=!StrCmp(yes,"yes");
  NetCfgField(file,"address",net_cfg.ip);
  NetCfgField(file,"mask",net_cfg.mask);
  NetCfgField(file,"gateway",net_cfg.gate);
  NetCfgField(file,"dns1",net_cfg.dns1);
  NetCfgField(file,"dns2",net_cfg.dns2);
  NetCfgField(file,"name",net_cfg.host);
  Free(file);
  if (err=NetCfgCheck(&net_cfg)) {
    "Network settings not used: %s\n",err;
    NetCfgDefault(&net_cfg);
  }
}

U8 *NetYes(Bool b)
{
  if (b)
    return "yes";
  return "no";
}

public U0 NetCfgSave()
{//Write the settings to NetCfg.TXT.
  U8 *st=MStrPrint("automatic=%s\nprivate=%s\naddress=%s\nmask=%s\ngateway=%s\n"
	"dns1=%s\ndns2=%s\nname=%s\n",NetYes(net_cfg.auto_ip),NetYes(net_cfg.auto_private),
	net_cfg.ip,net_cfg.mask,net_cfg.gate,net_cfg.dns1,net_cfg.dns2,net_cfg.host);
  FileWrite(NET_CFG_FILE,st,StrLen(st));
  Free(st);
}

//================================ Getting an address

U0 NetCfgGo(I64 state,I64 wait=0)
{//Move to another state and act there after "wait" jiffies.
  net_cfg_state=state;
  net_cfg_step=0;
  net_cfg_next=cnts.jiffies+wait;
}

U0 NetCfgProbe(I64 ip,I64 src)
{//Check if an address is free. When it is, we take it.
  net.probe_ip=ip;
  net.probe_hit=FALSE;
  net_cfg_probe_src=src;
  NetCfgGo(NC_PROBE);
}

U0 NetCfgPrivate()
{//Choose a private address. The first choice comes from the card's address, so we usually get
//the same one again. After a clash we take a random one.
  I64 n;
  if (net_cfg_tries++)
    n=NetRandN(254*256);
  else
    n=((net.mac*0x9E3779B1)>>8&0xFFFFFF)%(254*256);
  NetCfgProbe(0xA9FE0100+n,NSRC_PRIVATE);
}

U0 NetCfgNoServer()
{//Nobody gives out addresses.
  net_cfg_rounds=0;
  if (net_cfg_src==NSRC_PRIVATE)
    NetCfgGo(NC_BOUND,2);		//Keep the private one and try again later
  else if (net_cfg.auto_private) {
    net_cfg_tries=0;
    NetCfgPrivate;
  } else {
    net_cfg_msg="No DHCP server answers. Trying again every 30 seconds.";
    NetCfgGo(NC_WAIT,30*JIFFY_FREQ);
  }
}

Bool NetCfgSend(I64 type)
{//Send a DHCP message. In RENEW it goes straight to our server, otherwise to everyone.
  U8 msg[600];
  I64 len,have=0,want=0,server=0,mac=NET_MAC_ALL,to=NET_IP_ALL;
  switch (type) {
    case DHCP_REQUEST:
      if (net_cfg_state==NC_RENEW) {
	have=net.ip;
	to=net_cfg_offer.server;
      } else {
	want=net_cfg_offer.ip;
	server=net_cfg_offer.server;
      }
      break;
    case DHCP_DECLINE:
      want=net_cfg_offer.ip;
      server=net_cfg_offer.server;
      break;
    case DHCP_RELEASE:
      have=net.ip;
      server=net_cfg_offer.server;
      to=server;
      break;
  }
  if (to!=NET_IP_ALL && !(mac=NetMACGet(NetNextHop(to))))
    return FALSE;			//Not found yet. NetMACGet has asked. Try again soon.
  len=DHCPBuild(msg,600,type,net_cfg_xid,net.mac,have,want,server,net_cfg.host);
  return NetSendFrame(net_tx,NetBuildUDP(net_tx,NET_BUF,net.mac,mac,have,to,68,67,msg,len));
}

Bool NetCfgGood(CDHCPMsg *m)
{//Does the server offer something sensible?
  return NetMaskOk(m->mask) && NetHostOk(m->ip,m->mask) && NetInFence(m->ip) &&
	!NetIsPrivate(m->ip) && NetInFence(m->server) && m->ip!=m->server && m->lease>=60;
}

U0 NetCfgTake()
{//The address is free. Use it.
  I64 ip=net.probe_ip;
  net.probe_ip=0;
  if (net.ip!=ip)
    NetForget;
  net_cfg_src=net_cfg_probe_src;
  net_cfg_rounds=0;
  net_cfg_msg="";
  net.ip=ip;
  switch (net_cfg_src) {
    case NSRC_DHCP:
      net.mask=net_cfg_offer.mask;
      net.gate=net_cfg_offer.gate;
      //A gateway outside our own network can't be reached. Ignore it.
      if (!NetHostOk(net.gate,net.mask) || (net.gate&net.mask)!=(ip&net.mask) || net.gate==ip)
	net.gate=0;
      net.dns1=net_cfg_offer.dns1;
      net.dns2=net_cfg_offer.dns2;
      break;
    case NSRC_PRIVATE:
      net.mask=0xFFFF0000;
      break;
    case NSRC_FIXED:
      net.mask=NetIPParse(net_cfg.mask);
      net.gate=NetIPParse(net_cfg.gate);
      break;
  }
  if (*net_cfg.dns1) {			//Our own choice goes before the server's
    net.dns1=NetIPParse(net_cfg.dns1);
    net.dns2=NetIPParse(net_cfg.dns2);
  }
  NetCfgGo(NC_BOUND);
}

U0 NetCfgTick()
{//One small step. Called by the Net task about every millisecond.
  CDHCPMsg m;
  Bool have=FALSE,due=cnts.jiffies>=net_cfg_next;
  CNetUDPSlot *s;
  I64 age,left;

  if (net_cfg_slot>=0) {
    s=&net_udp[net_cfg_slot];
    if (s->got) {
      //It must be about our question, for our card, and from the server it claims to be from
      have=DHCPParse(&m,s->data,s->len) && m.xid==net_cfg_xid && m.mac==net.mac &&
	    m.server==s->src_ip;
      s->got=FALSE;
    }
  }

  switch (net_cfg_state) {
    case NC_DISCOVER:
      if (have && m.type==DHCP_OFFER && net_cfg_step && NetCfgGood(&m)) {
	MemCpy(&net_cfg_offer,&m,sizeof(CDHCPMsg));	//The first good offer wins
	NetCfgGo(NC_REQUEST);
      } else if (due) {
	if (net_cfg_step==3)
	  NetCfgNoServer;
	else {
	  if (!net_cfg_step)
	    net_cfg_xid=NetRand&0xFFFFFFFF;
	  NetCfgSend(DHCP_DISCOVER);
	  net_cfg_step++;		//Wait 2, 3, 4 seconds
	  net_cfg_next=cnts.jiffies+(net_cfg_step+1)*JIFFY_FREQ;
	}
      }
      break;

    case NC_REQUEST:
      if (have && m.type==DHCP_ACK && NetCfgGood(&m) && m.ip==net_cfg_offer.ip &&
	    m.server==net_cfg_offer.server) {
	MemCpy(&net_cfg_offer,&m,sizeof(CDHCPMsg));
	net_cfg_lease_t0=cnts.jiffies;
	if (net.ip==m.ip)
	  NetCfgGo(NC_BOUND,2);		//We have it already
	else
	  NetCfgProbe(m.ip,NSRC_DHCP);
      } else if ((have && m.type==DHCP_NAK) || (due && net_cfg_step==3)) {
	if (++net_cfg_rounds>=3)	//It offers but never agrees. Don't go on forever.
	  NetCfgNoServer;
	else
	  NetCfgGo(NC_DISCOVER);
      } else if (due) {
	NetCfgSend(DHCP_REQUEST);
	net_cfg_step++;
	net_cfg_next=cnts.jiffies+2*JIFFY_FREQ;
      }
      break;

    case NC_PROBE:			//Ask "who has it?" three times. Silence means free.
      if (net.probe_hit) {
	net.probe_hit=FALSE;
	switch (net_cfg_probe_src) {
	  case NSRC_DHCP:
	    net_cfg_msg="The DHCP server gave us an address that is in use.";
	    net.probe_ip=0;
	    NetCfgSend(DHCP_DECLINE);
	    NetCfgGo(NC_WAIT,10*JIFFY_FREQ);
	    break;
	  case NSRC_PRIVATE:
	    if (net_cfg_tries>10) {	//Someone claims everything. Slow down.
	      net_cfg_msg="Every private address we try is taken.";
	      net.probe_ip=0;
	      NetCfgGo(NC_WAIT,60*JIFFY_FREQ);
	    } else
	      NetCfgPrivate;
	    break;
	  case NSRC_FIXED:
	    net_cfg_msg="Another machine already uses this address.";
	    net.probe_ip=0;
	    NetCfgGo(NC_FAILED);
	    break;
	}
      } else if (due) {
	if (net_cfg_step==3)
	  NetCfgTake;
	else {
	  NetSendFrame(net_tx,NetBuildARP(net_tx,NET_BUF,1,net.mac,0,0,net.probe_ip));
	  net_cfg_step++;
	  if (net_cfg_probe_src==NSRC_PRIVATE)	//Times from RFC 3927
	    net_cfg_next=cnts.jiffies+JIFFY_FREQ+NetRandN(JIFFY_FREQ);
	  else
	    net_cfg_next=cnts.jiffies+300;
	}
      }
      break;

    case NC_BOUND:
      if (due && net_cfg_step<2) {	//Tell everyone twice that this address is ours now
	NetSendFrame(net_tx,NetBuildARP(net_tx,NET_BUF,1,net.mac,net.ip,0,net.ip));
	net_cfg_step++;
	net_cfg_next=cnts.jiffies+2*JIFFY_FREQ;
      } else if (due && net_cfg_src==NSRC_PRIVATE && net_cfg.auto_ip) {
	if (net_cfg_step==2) {
	  net_cfg_step++;
	  net_cfg_next=cnts.jiffies+300*JIFFY_FREQ;
	} else
	  NetCfgGo(NC_DISCOVER);	//Is there a server by now?
      } else if (net_cfg_src==NSRC_DHCP &&
	    cnts.jiffies-net_cfg_lease_t0>=net_cfg_offer.lease*JIFFY_FREQ/2) {
	net_cfg_xid=NetRand&0xFFFFFFFF;
	NetCfgGo(NC_RENEW);
      }
      break;

    case NC_RENEW:			//Half the time is over. Ask to keep the address.
      age=cnts.jiffies-net_cfg_lease_t0;
      left=net_cfg_offer.lease*JIFFY_FREQ-age;
      if (have && m.type==DHCP_ACK && NetCfgGood(&m) && m.ip==net.ip) {
	MemCpy(&net_cfg_offer,&m,sizeof(CDHCPMsg));
	net_cfg_lease_t0=cnts.jiffies;
	NetCfgGo(NC_BOUND);
	net_cfg_step=2;			//No need to tell everyone again
      } else if ((have && m.type==DHCP_NAK) || left<=0) {
	NetForget;			//It isn't ours any more. Stop using it now.
	net_cfg_src=NSRC_NONE;
	NetCfgGo(NC_DISCOVER);
      } else if (due) {
	if (NetCfgSend(DHCP_REQUEST))
	  net_cfg_next=cnts.jiffies+ClampI64(left/4,5*JIFFY_FREQ,3600*JIFFY_FREQ);
	else
	  net_cfg_next=cnts.jiffies+JIFFY_FREQ;
      }
      break;

    case NC_WAIT:
      if (due)
	NetCfgGo(NC_DISCOVER);
      break;
  }
}

U0 NetCfgStart()
{//Begin with the current settings.
  NetForget;
  net_cfg_src=NSRC_NONE;
  net_cfg_rounds=net_cfg_tries=0;
  net_cfg_msg="";
  if (net_cfg_slot>=0)
    NetUDPClose(net_cfg_slot);
  net_cfg_slot=-1;
  if (net_cfg.auto_ip) {
    net_cfg_slot=NetUDPOpen(0,67,68);
    NetCfgGo(NC_DISCOVER);
  } else
    NetCfgProbe(NetIPParse(net_cfg.ip),NSRC_FIXED);
}

NetCfgLoad;
