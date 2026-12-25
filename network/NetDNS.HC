#help_index "Network;Network/Packets"
//NetDNS.HC - DNS messages (RFC 1035): turning a name like test.temple into an address.
//This file only builds questions and reads answers. Asking is in NetCmd.HC.
//
//SAFETY: DNS is where small network programs are broken into most often. The dangerous part is
//names: a name inside a message may say "continue at byte so-and-so". Those jumps can point
//outside the message or in a circle. Here:
// - a jump may only go backwards, further each time, so it always ends;
// - names hold only letters, digits, - and _. That also keeps a name from containing a DolDoc
//   command, which would matter when we print it;
// - an answer must repeat our question exactly (RFC 5452).

#define DNS_NAME	256	//Buffer size for a name. The longest legal name is 253.

#define DNSR_OK		0
#define DNSR_NOT_OURS	1	//Not an answer to this question. Keep waiting.
#define DNSR_BAD	2	//Damaged or a trick. Keep waiting.
#define DNSR_NO_NAME	3	//The name doesn't exist
#define DNSR_NO_ADDR	4	//It exists, but has no IPv4 address
#define DNSR_SERVER	5	//The server couldn't or wouldn't answer

public Bool DNSNameOk(U8 *name)
{//Is this a legal name? Parts of 1 to 63 characters with dots between, 253 in all.
  I64 n=0,part=0,ch;
  while (ch=*name++) {
    if (++n>253)
      return FALSE;
    if (ch=='.') {
      if (!part)
	return FALSE;
      part=0;
    } else {
      if (!('a'<=ch<='z' || 'A'<=ch<='Z' || '0'<=ch<='9' || ch=='-' || ch=='_'))
	return FALSE;
      if (++part>63)
	return FALSE;
    }
  }
  return part>0;
}

I64 DNSLower(I64 ch)
{
  if ('A'<=ch<='Z')
    return ch+32;
  return ch;
}

public I64 DNSBuild(U8 *buf,I64 max,I64 id,U8 *name)
{//"What is the IPv4 address of this name?" Returns the size or 0.
  CPktWr w;
  I64 n;
  if (!DNSNameOk(name))
    return 0;
  PktWrInit(&w,buf,max);
  PktPut16(&w,id);
  PktPut16(&w,0x0100);			//Please do the whole search for me
  PktPut16(&w,1);			//One question
  PktPut16(&w,0);
  PktPut32(&w,0);
  while (*name) {
    n=0;
    while (name[n] && name[n]!='.')
      n++;
    PktPut8(&w,n);
    PktPutBytes(&w,name,n);
    name+=n;
    if (*name)
      name++;
  }
  PktPut8(&w,0);
  PktPut16(&w,1);			//Kind A: an IPv4 address
  PktPut16(&w,1);			//Internet
  if (w.bad)
    return 0;
  return w.pos;
}

Bool DNSNameRead(CPktRd *rd,U8 *dst)
{//Read a name, following jumps, into dst (DNS_NAME bytes), in lower case.
//rd must be a reader for the whole message, because jumps count from its first byte.
  CPktRd cur;
  I64 c,ch,to,n=0,limit=rd->pos;
  Bool jumped=FALSE;
  *dst=0;
  MemCpy(&cur,rd,sizeof(CPktRd));
  while (TRUE) {
    c=PktU8(&cur);
    if (cur.bad)
      return FALSE;
    if (!c)
      break;
    if ((c&0xC0)==0xC0) {		//A jump
      to=((c&0x3F)<<8)|PktU8(&cur);
      if (cur.bad || to>=limit)
	return FALSE;
      if (!jumped) {
	PktSeek(rd,cur.pos);		//The caller goes on after the first jump
	jumped=TRUE;
      }
      limit=to;
      PktSeek(&cur,to);
    } else {
      if (c&0xC0 || n+1+c>253)
	return FALSE;
      if (n)
	dst[n++]='.';
      while (c--) {
	ch=DNSLower(PktU8(&cur));
	if (!('a'<=ch<='z' || '0'<=ch<='9' || ch=='-' || ch=='_'))
	  return FALSE;			//Also when the message ends here: ch is 0 then
	dst[n++]=ch;
      }
    }
  }
  if (!jumped)
    PktSeek(rd,cur.pos);
  dst[n]=0;
  return TRUE;
}

public I64 DNSParse(U8 *data,I64 len,I64 id,U8 *name,I64 *_ip,I64 *_ttl)
{//Read an answer. Returns one of DNSR_. *_ip and *_ttl (seconds it stays valid) only for DNSR_OK.
//A name may be an alias (CNAME) for another. We follow those in the order they come.
  CPktRd rd,part;
  I64 i,got_id,flags,questions,answers,kind,class_num,ttl,min_ttl=0xFFFFFFFF,n,ip,alias=0;
  U8 want[DNS_NAME],owner[DNS_NAME];
  *_ip=0;
  *_ttl=0;
  if (!DNSNameOk(name))
    return DNSR_BAD;
  for (i=0;name[i];i++)
    want[i]=DNSLower(name[i]);
  want[i]=0;

  PktRdInit(&rd,data,len);
  got_id=PktU16(&rd);
  flags=PktU16(&rd);
  questions=PktU16(&rd);
  answers=PktU16(&rd);
  PktSkip(&rd,4);
  if (rd.bad)
    return DNSR_BAD;
  if (got_id!=id || !(flags&0x8000) || flags&0x7800)
    return DNSR_NOT_OURS;
  if (questions!=1 || !DNSNameRead(&rd,owner))
    return DNSR_BAD;
  kind=PktU16(&rd);
  class_num=PktU16(&rd);
  if (rd.bad)
    return DNSR_BAD;
  if (StrCmp(owner,want) || kind!=1 || class_num!=1)
    return DNSR_NOT_OURS;
  if ((flags&0xF)==3)
    return DNSR_NO_NAME;
  if (flags&0xF || flags&0x0200)	//An error, or an answer that was cut short
    return DNSR_SERVER;
  if (answers>64)
    return DNSR_BAD;

  for (i=0;i<answers;i++) {
    if (!DNSNameRead(&rd,owner))
      return DNSR_BAD;
    kind=PktU16(&rd);
    class_num=PktU16(&rd);
    ttl=PktU32(&rd);
    n=PktU16(&rd);
    PktSub(&rd,&part,n);
    if (rd.bad)
      return DNSR_BAD;
    if (class_num==1 && !StrCmp(owner,want)) {
      if (kind==1) {
	ip=PktU32(&part);
	if (part.bad || n!=4 || !NetIPOne(ip))
	  return DNSR_BAD;
	if (ttl<min_ttl)
	  min_ttl=ttl;
	*_ip=ip;
	*_ttl=min_ttl;
	return DNSR_OK;
      }
      if (kind==5) {			//Alias. Read it with the whole-message reader.
	PktInit2(&part,&rd,rd.pos-n);
	if (!DNSNameRead(&part,want) || part.pos!=rd.pos || ++alias>8)
	  return DNSR_BAD;
	if (ttl<min_ttl)
	  min_ttl=ttl;
      }
    }
  }
  return DNSR_NO_ADDR;
}
