//NetTest.HC - tests the packet code inside TempleOS. Needs no network card.
//Run it with tools/net-test.sh. Results go out through serial port 1 as text lines.
//
//Test 1, NetTestVecs: packets made on the laptop by tools/net_vectors.py. That program has
//  its own packet checker, written separately in Python. Both must agree on every field.
//Test 2, NetTestFuzz: packets damaged at random. Three things are checked for each:
//  - The answer may not depend on bytes outside the packet. We parse it twice with different
//    bytes around it. A read past the end that matters gives two different answers.
//  - Neither the packet nor the bytes around it may change.
//  - The data part of an accepted packet must lie inside the packet.
//
//Test 3, NetTestBuild: packets we build ourselves. NetPktParse must accept each one and read back
//  exactly what went in. A packet that is too big must be refused, with nothing written outside.
//
//Test 4, NetTestMsgs and NetTestMsgFuzz: the same as tests 1 and 2, for DHCP and DNS messages.
//
//LIMIT: a read past the end that has no effect on the answer is not noticed.

#define NT_PAD	2048	//Bytes watched on each side of the packet
#define NT_AREA	(NT_PAD+PKT_MAX+NT_PAD)

U8 *nt_area=MAlloc(NT_AREA),*nt_copy=MAlloc(NT_AREA);
U64 nt_rnd=88172645463325252;

U0 NtSerInit()
{//Serial port 1, 115200 baud, no interrupts.
  OutU8(0x3F9,0);
  OutU8(0x3FB,0x80);
  OutU8(0x3F8,1);
  OutU8(0x3F9,0);
  OutU8(0x3FB,3);
  OutU8(0x3FA,7);
}

U0 NtPrint(U8 *fmt,...)
{//Print to the serial port and to the screen.
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv),*ptr=st;
  I64 wait;
  while (*ptr) {
    for (wait=0;wait<1000000 && !(InU8(0x3FD)&0x20);wait++);
    OutU8(0x3F8,*ptr++);
  }
  "%s",st;
  Free(st);
}

I64 NtRnd(I64 n)
{//Repeatable random number, 0 to n-1 (xorshift). The same every run, so failures repeat.
  nt_rnd^=nt_rnd<<13;
  nt_rnd^=nt_rnd>>7;
  nt_rnd^=nt_rnd<<17;
  return (nt_rnd>>1)%n;
}

I64 NtHash(CNetPkt *p,U8 *buf)
{//One number for all fields. The order must match tools/net_vectors.py.
  I64 i,h=0x1234567,v[24];
  v[0]=p->reason;	v[1]=p->eth_dst;	v[2]=p->eth_src;
  v[3]=p->eth_type;	v[4]=p->arp_op;		v[5]=p->arp_src_mac;
  v[6]=p->arp_src_ip;	v[7]=p->arp_dst_ip;	v[8]=p->ip_src;
  v[9]=p->ip_dst;	v[10]=p->ip_proto;	v[11]=p->src_port;
  v[12]=p->dst_port;	v[13]=p->tcp_seq;	v[14]=p->tcp_ack;
  v[15]=p->tcp_flags;	v[16]=p->tcp_win;	v[17]=p->tcp_mss;
  v[18]=p->udp_no_sum;	v[19]=p->icmp_type;	v[20]=p->icmp_code;
  v[21]=p->data_len;
  v[22]=0;
  if (p->data)
    v[22]=p->data-buf;
  v[23]=p->icmp_rest;
  for (i=0;i<24;i++)
    h=(h^v[i])*0x100000001B3;
  return h;
}

I64 NtOne(U8 *pkt,I64 size,I64 *_reason)
{//Parse one packet twice and check the three rules above. Sets *_reason to -1 on a broken rule.
  I64 pass,h[2];
  U8 *buf;
  CNetPkt p;
  *_reason=0;
  for (pass=0;pass<2;pass++) {
    MemSet(nt_area,pass*0xFF,NT_AREA);
    buf=nt_area+NT_PAD;
    MemCpy(buf,pkt,size);
    MemCpy(nt_copy,nt_area,NT_AREA);
    NetPktParse(&p,buf,size);
    h[pass]=NtHash(&p,buf);
    if (MemCmp(nt_copy,nt_area,NT_AREA))
      *_reason=-1;			//Something was written
    if (p.data && (p.data<buf || p.data_len<0 || p.data+p.data_len>buf+size))
      *_reason=-1;			//Data points outside
  }
  if (h[0]!=h[1])
    *_reason=-1;			//The surroundings changed the answer
  if (*_reason>=0)
    *_reason=p.reason;
  return h[0];
}

U0 NetTestVecs(U8 *vecs,I64 size)
{//Record: U16 packet size, U16 expected reason, I64 expected hash, packet bytes.
  I64 pos=0,n=0,bad=0,len,want,reason,h;
  while (pos<size) {
    len=*(vecs+pos)(U16 *);
    want=*(vecs+pos+2)(U16 *);
    h=NtOne(vecs+pos+12,len,&reason);
    if (reason!=want || h!=*(vecs+pos+4)(I64 *)) {
      if (bad<5)
	NtPrint("  packet %d: got %d, wanted %d\n",n,reason,want);
      bad++;
    }
    n++;
    pos+=12+len;
  }
  NtPrint("VECTORS packets=%d wrong=%d\n",n,bad);
}

U0 NtFixSum(U8 *pkt,I64 off,I64 len,I64 sum_off,I64 sum0)
{//Write a correct checksum, so that damaged packets get past that check to the next one.
  CPktRd rd;
  I64 s;
  pkt[sum_off]=0;
  pkt[sum_off+1]=0;
  PktRdInit(&rd,pkt+off,len);
  s=PktSum(&rd,sum0)^0xFFFF;
  pkt[sum_off]=s>>8;
  pkt[sum_off+1]=s;
}

U0 NtFixSums(U8 *pkt,I64 size)
{
  I64 len=size-34,sum0,i;
  if (size<54 || pkt[12]!=8 || pkt[13])
    return;
  NtFixSum(pkt,14,20,24,0);
  if (pkt[16]*256+pkt[17]-20<len)
    len=pkt[16]*256+pkt[17]-20;
  if (len<20)
    return;
  sum0=pkt[23]+len;
  for (i=26;i<34;i+=2)
    sum0+=(pkt[i]<<8)+pkt[i+1];
  switch (pkt[23]) {
    case 1:  NtFixSum(pkt,34,len,36,0); break;
    case 6:  NtFixSum(pkt,34,len,50,sum0); break;
    case 17: NtFixSum(pkt,34,len,40,sum0); break;
  }
}

U0 NetTestFuzz(U8 *vecs,I64 size,I64 cnt)
{//Damage cnt packets at random and see that nothing breaks.
  I64 i,j,n=0,pos=0,len,reason,bad=0,*idx,by[NETR_NUM];
  U8 pkt[PKT_MAX];
  while (pos<size) {
    n++;
    pos+=12+*(vecs+pos)(U16 *);
  }
  idx=MAlloc(n*8);
  pos=0;
  for (i=0;i<n;i++) {
    idx[i]=pos;
    pos+=12+*(vecs+pos)(U16 *);
  }
  MemSet(by,0,sizeof(by));
  for (i=0;i<cnt;i++) {
    if (!NtRnd(20)) {			//1 in 20: pure noise
      len=NtRnd(PKT_MAX+1);
      for (j=0;j<len;j++)
	pkt[j]=NtRnd(256);
    } else {				//The rest: a prepared packet, damaged
      pos=idx[NtRnd(n)];
      len=*(vecs+pos)(U16 *);
      if (len>PKT_MAX)
	len=PKT_MAX;
      MemCpy(pkt,vecs+pos+12,len);
      if (!NtRnd(4))
	len=NtRnd(len+1);		//Cut short
      if (len)
	for (j=NtRnd(4);j>=0;j--)
	  if (NtRnd(2) && len>54)
	    pkt[NtRnd(54)]=NtRnd(256);	//Aim at the headers
	  else
	    pkt[NtRnd(len)]=NtRnd(256);
      if (NtRnd(4))
	NtFixSums(pkt,len);
    }
    NtOne(pkt,len,&reason);
    if (reason<0)
      bad++;
    else
      by[reason]++;
  }
  for (i=0;i<NETR_NUM;i++)
    NtPrint("  %7d %s\n",by[i],NetReason(i));
  NtPrint("FUZZ packets=%d broken=%d\n",cnt,bad);
  Free(idx);
}

U0 NetTestBuild(I64 cnt)
{//Build cnt random packets and read them back.
  I64 i,j,kind,bad=0,small=0,size,len,max,sm,dm,si,di,a,b;
  U8 *buf=nt_area+NT_PAD,data[1500];
  CNetPkt p;
  Bool ok;
  for (i=0;i<cnt;i++) {
    MemSet(nt_area,0xA5,NT_AREA);
    kind=NtRnd(3);
    max=PKT_MAX;
    if (!NtRnd(4))
      max=NtRnd(PKT_MAX+1);		//Sometimes the buffer is too small
    sm=0x080027000000+NtRnd(0x1000000);
    dm=0x080027000000+NtRnd(0x1000000);
    si=0x0A4D0000+NtRnd(100);
    di=0x0A4D0000+100+NtRnd(100);
    a=NtRnd(65535)+1;
    b=NtRnd(65535)+1;
    len=NtRnd(1473);
    for (j=0;j<len;j++)
      data[j]=NtRnd(256);
    switch (kind) {
      case 0:
	len=0;
	size=NetBuildARP(buf,max,1+NtRnd(2),sm,si,dm,di);
	break;
      case 1:
	size=NetBuildPing(buf,max,sm,dm,si,di,a,b,data,len);
	break;
      default:
	size=NetBuildUDP(buf,max,sm,dm,si,di,a,b,data,len);
    }
    ok=TRUE;
    if (size) {
      if (size>max || size<60 || NetPktParse(&p,buf,size)!=NETR_OK || p.eth_src!=sm)
	ok=FALSE;
      else if (!kind)
	ok=p.arp_src_ip==si && p.arp_dst_ip==di && p.arp_src_mac==sm;
      else {
	ok=p.ip_src==si && p.ip_dst==di && p.eth_dst==dm && p.data_len==len &&
	      !MemCmp(p.data,data,len);
	if (kind==1)
	  ok=ok && p.icmp_type==8 && p.icmp_rest==((a<<16)|b);
	else
	  ok=ok && p.src_port==a && p.dst_port==b && !p.udp_no_sum;
      }
    } else {
      small++;
      if (max>=42+len && max>=60)	//It would have fitted
	ok=FALSE;
    }
    for (j=0;j<NT_PAD;j++)
      if (nt_area[j]!=0xA5 || buf[max+j]!=0xA5)
	ok=FALSE;
    if (!ok)
      bad++;
  }
  NtPrint("BUILD packets=%d too-small=%d wrong=%d\n",cnt,small,bad);
}

I64 NtMsg(I64 kind,U8 *msg,I64 len,Bool *_ok)
{//Read one DHCP (1) or DNS (2) message twice, as NtOne() does for packets.
  I64 pass,i,h[2],v[11],ip,ttl;
  U8 *buf=nt_area+NT_PAD;
  CDHCPMsg m;
  *_ok=TRUE;
  for (pass=0;pass<2;pass++) {
    MemSet(nt_area,pass*0xFF,NT_AREA);
    MemCpy(buf,msg,len);
    MemCpy(nt_copy,nt_area,NT_AREA);
    MemSet(v,0,11*8);
    if (kind==1) {
      v[0]=DHCPParse(&m,buf,len);
      v[1]=m.type;	v[2]=m.xid;	v[3]=m.mac;	v[4]=m.ip;	v[5]=m.server;
      v[6]=m.mask;	v[7]=m.gate;	v[8]=m.dns1;	v[9]=m.dns2;	v[10]=m.lease;
    } else {
      v[0]=DNSParse(buf,len,0x1234,"WWW.test.temple",&ip,&ttl);
      v[1]=ip;
      v[2]=ttl;
    }
    if (MemCmp(nt_copy,nt_area,NT_AREA))
      *_ok=FALSE;
    h[pass]=0x1234567;
    for (i=0;i<11;i++)
      h[pass]=(h[pass]^v[i])*0x100000001B3;
  }
  if (h[0]!=h[1])
    *_ok=FALSE;
  return h[0];
}

U0 NetTestMsgs(U8 *vecs,I64 size)
{
  I64 pos=0,n=0,bad=0,len,kind,h;
  Bool ok;
  while (pos<size) {
    len=*(vecs+pos)(U16 *);
    kind=*(vecs+pos+2)(U16 *);
    h=NtMsg(kind,vecs+pos+12,len,&ok);
    if (!ok || h!=*(vecs+pos+4)(I64 *)) {
      if (bad<5)
	NtPrint("  message %d, kind %d, size %d: wrong\n",n,kind,len);
      bad++;
    }
    n++;
    pos+=12+len;
  }
  NtPrint("MESSAGES count=%d wrong=%d\n",n,bad);
}

U0 NetTestMsgFuzz(U8 *vecs,I64 size,I64 cnt)
{//Damage messages at random. Walks through the prepared ones again and again.
  I64 i,j,pos=0,len,kind,bad=0;
  U8 msg[PKT_MAX];
  Bool ok;
  for (i=0;i<cnt;i++) {
    if (pos>=size)
      pos=0;
    len=*(vecs+pos)(U16 *);
    kind=*(vecs+pos+2)(U16 *);
    MemCpy(msg,vecs+pos+12,len);
    pos+=12+len;
    if (len) {
      for (j=NtRnd(4);j>=0;j--)
	msg[NtRnd(len)]=NtRnd(256);
      if (!NtRnd(4))
	len=NtRnd(len+1);
    }
    NtMsg(kind,msg,len,&ok);
    if (!ok)
      bad++;
  }
  NtPrint("MSGFUZZ count=%d broken=%d\n",cnt,bad);
}

U0 NetTestAll(I64 cnt=1000000)
{
  I64 size,t0;
  U8 *vecs=FileRead("T:/Vectors.BIN",&size);
  NtSerInit;
  NetTestVecs(vecs,size);
  NetTestBuild(cnt/20);
  Free(vecs);
  vecs=FileRead("T:/Vectors2.BIN",&size);
  NetTestMsgs(vecs,size);
  NetTestMsgFuzz(vecs,size,cnt);
  Free(vecs);
  vecs=FileRead("T:/Vectors.BIN",&size);
  t0=cnts.jiffies;
  NetTestFuzz(vecs,size,cnt);
  NtPrint("SECONDS %d\n",(cnts.jiffies-t0)/JIFFY_FREQ);
  Free(vecs);
  NtPrint("DONE\n");
}
