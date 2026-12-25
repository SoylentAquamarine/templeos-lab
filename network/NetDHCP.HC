#help_index "Network;Network/Packets"
//NetDHCP.HC - DHCP messages (RFC 2131, 2132): how a machine asks for an address.
//
//The conversation:	DISCOVER  "is anyone giving out addresses?"
//			OFFER     "you could have this one"
//			REQUEST   "I'll take it"
//			ACK       "it's yours for so many seconds"
//This file only builds and reads messages. When to send which is in NetCfg.HC.

#define DHCP_DISCOVER	1
#define DHCP_OFFER	2
#define DHCP_REQUEST	3
#define DHCP_DECLINE	4	//"Someone else already uses that address"
#define DHCP_ACK	5
#define DHCP_NAK	6	//"No"
#define DHCP_RELEASE	7	//"I don't need it any more"
#define DHCP_MAGIC	0x63825363

public class CDHCPMsg
{//A message from a server. 0 for anything it didn't say.
  I64	type,xid,mac,
	ip,			//The address for us
	server,mask,gate,dns1,dns2,
	lease;			//Seconds
};

public Bool DHCPParse(CDHCPMsg *m,U8 *data,I64 len)
{//Read a message. FALSE, and all zeros, if anything in it is wrong.
//The end mark is required: without it the message was cut off.
  CPktRd rd,o;
  I64 op,hw_type,hw_len,magic,code,n,ip_num;
  Bool done=FALSE,ok=TRUE;
  MemSet(m,0,sizeof(CDHCPMsg));
  PktRdInit(&rd,data,len);
  op=PktU8(&rd);
  hw_type=PktU8(&rd);
  hw_len=PktU8(&rd);
  PktSkip(&rd,1);
  m->xid=PktU32(&rd);
  PktSkip(&rd,8);
  m->ip=PktU32(&rd);
  PktSkip(&rd,8);
  m->mac=PktMAC(&rd);
  PktSkip(&rd,10+64+128);		//Rest of the card address, server name, file name
  magic=PktU32(&rd);
  if (rd.bad || op!=2 || hw_type!=1 || hw_len!=6 || magic!=DHCP_MAGIC)
    ok=FALSE;
  while (ok && !done && PktLeft(&rd)>0) {
    code=PktU8(&rd);
    if (code==255)
      done=TRUE;
    else if (code) {			//0 is filler
      n=PktU8(&rd);
      PktSub(&rd,&o,n);			//"o" can see this option and nothing else
      if (rd.bad)
	ok=FALSE;
      else {
	ip_num=n/4;
	switch (code) {
	  case 53:
	    if (n!=1)
	      ok=FALSE;
	    m->type=PktU8(&o);
	    break;
	  case 1:
	    if (n!=4)
	      ok=FALSE;
	    m->mask=PktU32(&o);
	    break;
	  case 51:
	    if (n!=4)
	      ok=FALSE;
	    m->lease=PktU32(&o);
	    break;
	  case 54:
	    if (n!=4)
	      ok=FALSE;
	    m->server=PktU32(&o);
	    break;
	  case 3:			//Gateways. We use the first.
	    if (!n || n!=ip_num*4)
	      ok=FALSE;
	    m->gate=PktU32(&o);
	    break;
	  case 6:			//Name servers. We use the first two.
	    if (!n || n!=ip_num*4)
	      ok=FALSE;
	    m->dns1=PktU32(&o);
	    m->dns2=0;
	    if (ip_num>1)
	      m->dns2=PktU32(&o);
	    break;
	}
      }
    }
  }
  if (!done || m->type<1 || m->type>8)
    ok=FALSE;
  if (!ok)
    MemSet(m,0,sizeof(CDHCPMsg));
  return ok;
}

public I64 DHCPBuild(U8 *buf,I64 max,I64 type,I64 xid,I64 mac,I64 have_ip,I64 want_ip,
	I64 server,U8 *host)
{//Build a message to a server. have_ip: the address we use now, or 0. want_ip and server: 0 to
//leave them out. Returns the size or 0.
  CPktWr w;
  I64 i;
  PktWrInit(&w,buf,max);
  PktPut8(&w,1);
  PktPut8(&w,1);
  PktPut8(&w,6);
  PktPut8(&w,0);
  PktPut32(&w,xid);
  PktPut16(&w,0);
  if (have_ip)
    PktPut16(&w,0);
  else
    PktPut16(&w,0x8000);		//"Answer to everyone, I have no address yet"
  PktPut32(&w,have_ip);
  for (i=0;i<3;i++)
    PktPut32(&w,0);
  PktPutMAC(&w,mac);
  for (i=0;i<10+64+128;i++)
    PktPut8(&w,0);
  PktPut32(&w,DHCP_MAGIC);
  PktPut8(&w,53);
  PktPut8(&w,1);
  PktPut8(&w,type);
  if (want_ip) {
    PktPut8(&w,50);
    PktPut8(&w,4);
    PktPut32(&w,want_ip);
  }
  if (server) {
    PktPut8(&w,54);
    PktPut8(&w,4);
    PktPut32(&w,server);
  }
  if (type==DHCP_DISCOVER || type==DHCP_REQUEST) {
    if (*host) {
      PktPut8(&w,12);			//Our name
      PktPut8(&w,StrLen(host));
      PktPutBytes(&w,host,StrLen(host));
    }
    PktPut8(&w,55);			//Please tell us: mask, gateway, name servers, lease
    PktPut8(&w,4);
    PktPut8(&w,1);
    PktPut8(&w,3);
    PktPut8(&w,6);
    PktPut8(&w,51);
  }
  PktPut8(&w,255);
  PktPad(&w,300);			//Some old servers ignore shorter messages
  if (w.bad)
    return 0;
  return w.pos;
}
