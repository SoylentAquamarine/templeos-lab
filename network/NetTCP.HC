#help_index "Network;Network/TCP"
//NetTCP.HC - connections that deliver every byte, in order, or tell you that they couldn't.
//Web pages, email and most of the internet use TCP (RFC 9293).
//
//HOW TO USE IT
//  I64 c=TCPConnect("test.temple",80);		//-1 if it fails. TCPError says why.
//  TCPSend(c,"GET / HTTP/1.0\r\n\r\n",18);
//  while ((n=TCPRecv(c,buf,sizeof(buf)))>0)	//0: the other side has finished. -1: trouble.
//    ...
//  TCPClose(c);				//Always. Also after an error.
//
//HOW IT WORKS
//  Every byte has a number. We send bytes with their numbers, and the other side answers with an
//  ACK: "I have everything below this number". What isn't acknowledged in time is sent again.
//  Each side also says how much room it has left (the window), so nobody is flooded.
//
//  Two tasks take part. The program puts bytes into the send ring and takes them out of the
//  receive ring. The Net task does the rest: TCPGot() for each segment that arrives, TCPTick()
//  about every millisecond. Neither ever waits, so they can't get in each other's way.
//
//ON PURPOSE LEFT OUT, because simple is safer. See the decisions in README.md:
// - Accepting connections. A stranger's request is dropped without an answer.
// - Urgent data, window scaling, time stamps, selective ACK.
//
//PIECES THAT ARRIVE TOO EARLY are put straight into their final place in the receive ring, behind
//the bytes that are ready. A list of at most 4 ranges says which places are filled. So there are
//no lists of packets to put together, nothing can overlap in a dangerous way, and no extra
//memory is used. When the 4 are in use, an early piece is dropped and will be sent again.

#define TCP_NUM		4		//Connections at once
#define TCP_RING	32768		//Bytes of room in each direction
#define TCP_EARLY	4		//Gaps we can remember for each connection
#define TCP_MSS_OURS	1460		//Largest piece we accept: 1500 less two headers of 20
#define TCP_MSS_LEAST	88		//Someone who claims less is trying to waste our time
#define TCP_RTO_FIRST	JIFFY_FREQ	//First wait before sending again. RFC 6298 says 1 second.
#define TCP_RTO_LEAST	(JIFFY_FREQ*3/10)	//RFC 6298 says 1 second here too. Linux uses 0.2.
#define TCP_RTO_MOST	(60*JIFFY_FREQ)
#define TCP_DEAD	(100*JIFFY_FREQ)	//No sign of life while we wait for an ACK
#define TCP_LINGER	(20*JIFFY_FREQ)	//Time to finish after TCPClose()
#define TCP_TIME_WAIT	(10*JIFFY_FREQ)	//Answer late repeats for this long after the end

#define TCPS_FREE	0
#define TCPS_CALLING	1	//We asked to connect. No answer yet.
#define TCPS_OPEN	2	//Both directions, or one of them, still in use
#define TCPS_WAIT	3	//All done. Only here to answer late repeats.
#define TCPS_BROKEN	4	//Ended badly. "why" says how. Waits for TCPClose().

class CTCP
{
  I64	state,gen;		//gen: changes with every use, so that an old handle is noticed
  Bool	closed;			//The program called TCPClose()
  U8	*why;

  I64	ip,port,		//The other side
	my_ip,my_port,mac;

  //Sending. Numbers wrap around at 32 bits: compare them only with TCPDiff().
  U8	*out;			//Ring. The first byte is number una.
  I64	out_at,out_len,		//Where the ring begins, and how many bytes are in it
	una,			//Oldest number not acknowledged
	nxt,			//Next number to send
	top,			//Highest number ever sent, plus 1
	wnd,wnd_seq,wnd_ack,	//Room the other side has, and which segment told us
	wnd_max,		//The most it ever had
	mss;			//Largest piece it accepts
  Bool	fin_want,		//Send "I have finished" after the last byte
	fin_done;		//It was acknowledged

  //Not flooding the network (RFC 5681)
  I64	cwnd,ssthresh,dup,	//dup: ACKs in a row that repeat the same number
	recover;		//Repairing until this number is acknowledged
  Bool	repairing;

  //When to send again (RFC 6298). Times are in jiffies.
  I64	rto,srtt,rttvar,
	rtt_seq,rtt_t0,		//The piece we are timing. rtt_t0 0: none
	again_at,		//0: nothing outstanding
	probe_at,		//When the window is closed: ask if it is open. 0: no need
	probe_wait,
	alive_t;		//Last good ACK

  //Receiving
  U8	*in;			//Ring
  I64	in_at,in_len,
	rcv,			//Next number we expect
	adv,			//End of the window we told the other side about
	early_from[TCP_EARLY],	//Numbers of pieces that came too early: from,
	early_to[TCP_EARLY];	//up to but not including. Equal: not in use.
  Bool	fin_got,		//The other side has finished
	ack_now;		//We owe an ACK

  I64	end_at;			//Deadline for LINGER and TIME_WAIT
};

CTCP tcp_conns[TCP_NUM];
U8 *tcp_err="";			//Why the last TCPConnect() failed
I64 tcp_challenge_t=0,tcp_challenge_n=0;

U0 TCPInit()
{//All memory is set aside here, once. Nothing a stranger does can make it grow.
  I64 i;
  MemSet(tcp_conns,0,sizeof(CTCP)*TCP_NUM);
  for (i=0;i<TCP_NUM;i++) {
    tcp_conns[i].out=MAlloc(TCP_RING,adam_task);
    tcp_conns[i].in=MAlloc(TCP_RING,adam_task);
  }
}
TCPInit;

I64 TCPDiff(I64 a,I64 b)
{//How far is number a past b? Negative if it is before. Works across the wrap at 32 bits.
  I64 d=(a-b)&0xFFFFFFFF;
  if (d>=0x80000000)
    d-=0x100000000;
  return d;
}

I64 TCPAdd(I64 a,I64 n)
{
  return (a+n)&0xFFFFFFFF;
}

U0 RingPut(U8 *ring,I64 at,U8 *src,I64 n)
{//Copy n bytes into a ring at a position. The caller has checked that there is room.
  I64 first;
  at%=TCP_RING;
  first=MinI64(n,TCP_RING-at);
  MemCpy(ring+at,src,first);
  if (n>first)
    MemCpy(ring,src+first,n-first);
}

U0 RingGet(U8 *dst,U8 *ring,I64 at,I64 n)
{//Copy n bytes out of a ring. The caller has checked that they are there.
  I64 first;
  at%=TCP_RING;
  first=MinI64(n,TCP_RING-at);
  MemCpy(dst,ring+at,first);
  if (n>first)
    MemCpy(dst+first,ring,n-first);
}

//================================ Sending segments

I64 TCPWindow(CTCP *c)
{//How much room do we tell the other side about? Never take back room we already offered. Don't
//offer tiny bits of new room either: that leads to a stream of tiny packets.
  I64 room=TCP_RING-c->in_len,offered=TCPDiff(c->adv,c->rcv);
  if (c->closed)
    room=TCP_RING;			//We throw it away on arrival, so there is always room
  if (room<offered+TCP_MSS_OURS && room<TCP_RING/2)
    room=MaxI64(offered,0);
  return MinI64(room,65535);
}

Bool TCPSegment(CTCP *c,I64 seq,I64 flags,I64 at,I64 len)
{//Send one segment with len bytes from the send ring, beginning "at" bytes after una.
  U8 data[TCP_MSS_OURS];
  I64 mac,wnd=0,mss=0,ack=0;
  if (mac=NetMACGet(NetNextHop(c->ip)))	//Asks again now and then. Until then: the old one.
    c->mac=mac;
  if (len)
    RingGet(data,c->out,c->out_at+at,len);
  if (flags&TCPF_SYN)
    mss=TCP_MSS_OURS;
  if (flags&TCPF_ACK) {
    ack=c->rcv;
    wnd=TCPWindow(c);
    c->adv=TCPAdd(c->rcv,wnd);
    c->ack_now=FALSE;
  } else
    wnd=TCP_RING;
  return NetSendFrame(net_tx,NetBuildTCP(net_tx,NET_BUF,net.mac,c->mac,c->my_ip,c->ip,
	c->my_port,c->port,seq,ack,flags,wnd,mss,data,len));
}

Bool TCPMayAnswer()
{//May we answer something that doesn't fit? At most 10 times in 5 seconds (RFC 5961), so that
//nobody can use us as a tool to flood others.
  if (cnts.jiffies-tcp_challenge_t>=5*JIFFY_FREQ) {
    tcp_challenge_t=cnts.jiffies;
    tcp_challenge_n=0;
  }
  return tcp_challenge_n++<10;
}

U0 TCPChallenge(CTCP *c)
{//Something doesn't fit: state our numbers again. An honest other side then corrects itself, and
//a forger learns nothing.
  if (TCPMayAnswer)
    TCPSegment(c,c->nxt,TCPF_ACK,0,0);
}

U0 TCPBreak(CTCP *c,U8 *why,Bool tell)
{//End a connection badly. tell: also send a reset to the other side.
  if (tell && c->state==TCPS_OPEN)
    TCPSegment(c,c->nxt,TCPF_RST|TCPF_ACK,0,0);
  c->why=why;
  if (c->closed)
    c->state=TCPS_FREE;			//Nobody is interested any more
  else
    c->state=TCPS_BROKEN;
}

U0 TCPOut(CTCP *c)
{//Send whatever may be sent now: as much as the other side has room for and the network can take.
  I64 flight,n,room,flags;
  Bool fin,more=TRUE;
  while (more && c->state==TCPS_OPEN) {
    more=FALSE;
    flight=TCPDiff(c->nxt,c->una);
    if (flight>c->out_len)		//Everything has been sent, "finished" too
      break;
    room=MinI64(c->cwnd,c->wnd)-flight;
    n=MinI64(c->out_len-flight,MinI64(c->mss,room));
    if (n<0)
      n=0;
    //Hold back a small piece while something is still under way (Nagle). It may grow.
    if (n<c->mss && n<c->out_len-flight && flight)
      n=0;				//Small because of the window
    else if (n && n<c->mss && flight && !c->fin_want)
      n=0;				//Small because there is no more
    fin=c->fin_want && flight+n==c->out_len && (n || c->out_len==flight);
    if (n || fin) {
      flags=TCPF_ACK;
      if (fin)
	flags|=TCPF_FIN;
      if (n && flight+n==c->out_len)
	flags|=TCPF_PSH;
      if (!TCPSegment(c,c->nxt,flags,flight,n))
	break;				//The card is busy. Next millisecond.
      if (!c->rtt_t0 && c->nxt==c->top) {	//Time a new piece, never a repeated one
	c->rtt_seq=TCPAdd(c->nxt,n+fin);
	c->rtt_t0=cnts.jiffies;
      }
      c->nxt=TCPAdd(c->nxt,n+fin);
      if (TCPDiff(c->nxt,c->top)>0)
	c->top=c->nxt;
      if (!c->again_at) {
	c->again_at=cnts.jiffies+c->rto;
	c->alive_t=cnts.jiffies;
      }
      more=!fin;
    }
  }
  //The window is closed and we have something to say. Ask now and then if it is open again: the
  //message that it opened could have been lost.
  if (c->state==TCPS_OPEN && c->out_len && !c->wnd && c->nxt==c->una) {
    if (!c->probe_at) {
      c->probe_wait=c->rto;
      c->probe_at=cnts.jiffies+c->probe_wait;
    }
  } else
    c->probe_at=0;
}

//================================ Receiving segments

U0 TCPRtt(CTCP *c,I64 r)
{//Learn how long an answer takes, and how much that varies (RFC 6298).
  I64 diff;
  if (r<1)
    r=1;
  if (!c->srtt) {
    c->srtt=r;
    c->rttvar=r/2;
  } else {
    diff=AbsI64(c->srtt-r);
    c->rttvar=(3*c->rttvar+diff)/4;
    c->srtt=(7*c->srtt+r+7)/8;
  }
  c->rto=ClampI64(c->srtt+MaxI64(1,4*c->rttvar),TCP_RTO_LEAST,TCP_RTO_MOST);
}

U0 TCPAgainOne(CTCP *c)
{//Send the oldest piece again.
  I64 n=MinI64(c->mss,c->out_len),flags=TCPF_ACK;
  if (c->fin_want && n==c->out_len && TCPDiff(c->top,c->una)>c->out_len)
    flags|=TCPF_FIN;
  c->rtt_t0=0;				//Can't tell which copy an answer belongs to (Karn)
  TCPSegment(c,c->una,flags,0,n);
}

U0 TCPAckGot(CTCP *c,CNetPkt *p,I64 a)
{//A good ACK. a: how many new numbers it covers.
  I64 bytes,flight=TCPDiff(c->nxt,c->una);
  c->alive_t=cnts.jiffies;
  if (a>0) {
    bytes=MinI64(a,c->out_len);		//One more than the bytes: our "finished"
    if (a>c->out_len)
      c->fin_done=TRUE;
    c->out_at=(c->out_at+bytes)%TCP_RING;
    c->out_len-=bytes;
    c->una=p->tcp_ack;
    if (TCPDiff(c->nxt,c->una)<0)
      c->nxt=c->una;			//It had more than we thought
    if (c->rtt_t0 && TCPDiff(c->una,c->rtt_seq)>=0) {
      TCPRtt(c,cnts.jiffies-c->rtt_t0);
      c->rtt_t0=0;
    }
    c->dup=0;
    if (c->repairing) {
      if (TCPDiff(c->una,c->recover)>=0) {
	c->repairing=FALSE;
	c->cwnd=c->ssthresh;
      } else
	TCPAgainOne(c);			//The next hole
    } else if (c->cwnd<c->ssthresh)
      c->cwnd+=MinI64(bytes,c->mss);	//Slow start: doubles every round trip
    else
      c->cwnd+=MaxI64(1,c->mss*c->mss/c->cwnd);	//Careful: one piece more every round trip
    c->cwnd=MinI64(c->cwnd,TCP_RING*2);
    if (c->nxt==c->una)
      c->again_at=0;
    else
      c->again_at=cnts.jiffies+c->rto;
  } else if (flight && !p->data_len && !(p->tcp_flags&TCPF_FIN) && p->tcp_win==c->wnd) {
    //The same ACK again: something after it arrived, but not the piece it waits for. The third
    //time we believe that the piece is lost, and don't wait for the timer.
    if (++c->dup==3 && !c->repairing) {
      c->ssthresh=MaxI64(flight/2,2*c->mss);
      c->cwnd=c->ssthresh;
      c->recover=c->top;
      c->repairing=TRUE;
      TCPAgainOne(c);
      c->again_at=cnts.jiffies+c->rto;
    }
  }
  //Believe the newest word about the window, not a late one.
  if (TCPDiff(p->tcp_seq,c->wnd_seq)>0 ||
	(p->tcp_seq==c->wnd_seq && TCPDiff(p->tcp_ack,c->wnd_ack)>=0)) {
    c->wnd=p->tcp_win;
    c->wnd_max=MaxI64(c->wnd_max,c->wnd);
    c->wnd_seq=p->tcp_seq;
    c->wnd_ack=p->tcp_ack;
  }
}

Bool TCPEarlyAdd(CTCP *c,I64 from,I64 to)
{//Remember that the ring is filled from "from" up to "to". FALSE if the list is full.
  I64 i,use=-1;
  for (i=0;i<TCP_EARLY;i++)
    if (c->early_from[i]==c->early_to[i])
      use=i;
    else if (TCPDiff(from,c->early_to[i])<=0 && TCPDiff(to,c->early_from[i])>=0) {
      if (TCPDiff(from,c->early_from[i])<0)	//It touches this one: make that longer
	c->early_from[i]=from;
      if (TCPDiff(to,c->early_to[i])>0)
	c->early_to[i]=to;
      return TRUE;
    }
  if (use<0)
    return FALSE;
  c->early_from[use]=from;
  c->early_to[use]=to;
  return TRUE;
}

U0 TCPEarlyUse(CTCP *c)
{//A gap may be closed now. Then early pieces behind it are ready too.
  I64 i,n;
  Bool again;
  do {
    again=FALSE;
    for (i=0;i<TCP_EARLY;i++)
      if (c->early_from[i]!=c->early_to[i] && TCPDiff(c->early_from[i],c->rcv)<=0) {
	n=TCPDiff(c->early_to[i],c->rcv);
	c->early_from[i]=c->early_to[i]=0;
	if (0<n<=TCP_RING-c->in_len) {	//Always true. But this guards the ring, so check.
	  c->rcv=TCPAdd(c->rcv,n);
	  c->in_len+=n;
	  again=TRUE;
	}
      }
  } while (again);
}

U0 TCPDataGot(CTCP *c,CNetPkt *p,I64 d)
{//Take the new part of the data. d: where the segment begins, compared to what we expect.
  U8 *src=p->data;
  I64 n=p->data_len,room,last;
  Bool fin=(p->tcp_flags&TCPF_FIN)!=0;
  if (d<0) {
    if (-d>=n+fin) {			//We have all of it. Our ACK was probably lost.
      c->ack_now=TRUE;
      return;
    }
    src-=d;				//Skip what we already have
    n+=d;
    d=0;
  }
  if (c->fin_got)			//Nothing can come after "finished"
    return;
  if (c->closed) {			//Nobody will read it: accept it and forget it
    if (d) {
      TCPSegment(c,c->nxt,TCPF_ACK,0,0);
      return;
    }
    room=n;
  } else
    room=TCP_RING-c->in_len;
  if (d+n>room) {
    c->ack_now=TRUE;			//Say how little room there is
    n=room-d;
    fin=FALSE;				//Its end didn't fit
    if (n<0)
      return;
  }
  if (n && !c->closed)
    if (!d || TCPEarlyAdd(c,TCPAdd(c->rcv,d),TCPAdd(c->rcv,d+n)))
      RingPut(c->in,c->in_at+c->in_len+d,src,n);
  if (d) {				//Something before it is missing. Say at once what we wait for:
    TCPSegment(c,c->nxt,TCPF_ACK,0,0);	//three of these make the other side send it again.
    return;
  }
  if (n) {
    c->rcv=TCPAdd(c->rcv,n);
    if (!c->closed)
      c->in_len+=n;
    c->ack_now=TRUE;
  }
  last=c->rcv;
  if (!c->closed)
    TCPEarlyUse(c);
  if (fin && c->rcv==last) {
    c->rcv=TCPAdd(c->rcv,1);
    c->fin_got=TRUE;
    c->ack_now=TRUE;
  }
}

U0 TCPNewPort(CTCP *c)
{//Choose our port and our first number for a new connection. Both must be hard to guess.
  I64 i;
  do {
    c->my_port=49152+NetRandN(16384);
    for (i=0;i<TCP_NUM;i++)
      if (&tcp_conns[i]!=c && tcp_conns[i].state && tcp_conns[i].my_port==c->my_port)
	c->my_port=0;			//In use
  } while (!c->my_port);
  c->una=NetRand&0xFFFFFFFF;
  c->nxt=c->top=TCPAdd(c->una,1);
}

U0 TCPCallGot(CTCP *c,CNetPkt *p)
{//An answer to our request to connect. It must acknowledge exactly our number, which a stranger
//can't know. Everything else is ignored.
  I64 f=p->tcp_flags;
  if (!(f&TCPF_ACK))
    return;
  if (p->tcp_ack!=TCPAdd(c->una,1)) {
    //The other side remembers an older connection with the same port numbers, and answers about
    //that one. Say that we don't know that connection (RFC 9293, 3.10.7.3). Some systems ignore
    //that on purpose (RFC 1337) and would refuse us for a minute. So we also call again at once
    //from another port. Limited like challenges, because a forger could cause this too.
    if (!(f&TCPF_RST) && TCPMayAnswer) {
      TCPSegment(c,p->tcp_ack,TCPF_RST,0,0);
      TCPNewPort(c);
      c->again_at=0;
      c->rto=TCP_RTO_FIRST;
    }
    return;
  }
  if (f&TCPF_RST) {
    TCPBreak(c,"The other machine refused the connection.",FALSE);
    return;
  }
  if (!(f&TCPF_SYN))
    return;
  if (c->rtt_t0)
    TCPRtt(c,cnts.jiffies-c->rtt_t0);
  else
    c->rto=3*JIFFY_FREQ;		//We had to ask twice: be careful (RFC 6298)
  c->rtt_t0=0;
  c->una=c->nxt=c->top=p->tcp_ack;
  c->rcv=TCPAdd(p->tcp_seq,1);
  c->adv=TCPAdd(c->rcv,TCP_RING);
  c->wnd=c->wnd_max=p->tcp_win;
  c->wnd_seq=p->tcp_seq;
  c->wnd_ack=p->tcp_ack;
  if (p->tcp_mss)
    c->mss=ClampI64(p->tcp_mss,TCP_MSS_LEAST,TCP_MSS_OURS);
  else
    c->mss=536;				//What the standard says when nothing is said
  c->cwnd=MinI64(4*c->mss,MaxI64(2*c->mss,4380));
  c->ssthresh=TCP_RING*2;
  c->again_at=0;
  c->alive_t=cnts.jiffies;
  c->state=TCPS_OPEN;
  TCPSegment(c,c->nxt,TCPF_ACK,0,0);
}

Bool TCPGot(CNetPkt *p)
{//The Net task has a good TCP packet for our address. FALSE if it belongs to no connection.
  CTCP *c=NULL;
  I64 i,d,a,len,wnd,f=p->tcp_flags;
  for (i=0;i<TCP_NUM;i++)
    if (1<=tcp_conns[i].state<=3 && tcp_conns[i].ip==p->ip_src && tcp_conns[i].port==p->src_port &&
	  tcp_conns[i].my_port==p->dst_port && tcp_conns[i].my_ip==p->ip_dst)
      c=&tcp_conns[i];
  if (!c)
    return FALSE;			//No answer at all: strangers learn nothing
  if (c->state==TCPS_CALLING) {
    TCPCallGot(c,p);
    return TRUE;
  }

  len=p->data_len;
  if (f&TCPF_FIN)
    len++;
  d=TCPDiff(p->tcp_seq,c->rcv);
  wnd=MaxI64(TCPDiff(c->adv,c->rcv),0);

  //1. Does it fall in the window? Checks in the order of RFC 9293 and RFC 5961.
  if (f&TCPF_RST) {
    if (!d)
      TCPBreak(c,"The other machine broke the connection.",FALSE);
    else if (0<d<wnd)
      TCPChallenge(c);			//Close, but not exact: perhaps forged
    return TRUE;
  }
  if (f&TCPF_SYN) {
    TCPChallenge(c);
    return TRUE;
  }
  if (!(d<=0 && d+len>=0) && !(0<d<wnd)) {
    if (d<0 && len)
      c->ack_now=TRUE;			//An old repeat: our ACK was lost
    else
      TCPChallenge(c);
    return TRUE;
  }
  if (!(f&TCPF_ACK))
    return TRUE;

  //2. Does it acknowledge something we sent, and not something ancient?
  a=TCPDiff(p->tcp_ack,c->una);
  if (a>TCPDiff(c->top,c->una) || a<-MaxI64(c->wnd_max,1)) {
    TCPChallenge(c);
    return TRUE;
  }
  if (a>=0)
    TCPAckGot(c,p,a);

  //3. The contents
  if (len && c->state!=TCPS_FREE)
    TCPDataGot(c,p,d);
  return TRUE;
}

//================================ The clock

U0 TCPTickOne(CTCP *c)
{
  I64 now=cnts.jiffies,n;
  switch (c->state) {
    case TCPS_CALLING:
      if (net.ip!=c->my_ip)
	TCPBreak(c,"Our address changed.",FALSE);
      else if (now>=c->again_at) {
	if (c->again_at) {		//Not the first time
	  c->rto=MinI64(c->rto*2,TCP_RTO_MOST);
	  c->rtt_t0=0;
	} else
	  c->rtt_t0=now;
	TCPSegment(c,c->una,TCPF_SYN,0,0);
	c->again_at=now+c->rto;
      }
      break;

    case TCPS_OPEN:
      if (net.ip!=c->my_ip) {
	TCPBreak(c,"Our address changed.",FALSE);
	return;
      }
      if (c->closed && now>=c->end_at) {
	TCPBreak(c,"It didn't finish in time.",TRUE);
	return;
      }
      if (c->fin_done && c->fin_got) {	//Both sides have finished
	if (c->ack_now)
	  TCPSegment(c,c->nxt,TCPF_ACK,0,0);
	c->state=TCPS_WAIT;
	c->end_at=now+TCP_TIME_WAIT;
	return;
      }
      if ((c->again_at || c->probe_at) && now-c->alive_t>=TCP_DEAD) {
	TCPBreak(c,"The other machine stopped answering.",TRUE);
	return;
      }
      if (c->again_at && now>=c->again_at) {
	//No answer in time. Go back to the oldest piece, and start slowly.
	c->ssthresh=MaxI64(TCPDiff(c->nxt,c->una)/2,2*c->mss);
	c->cwnd=c->mss;
	c->repairing=FALSE;
	c->dup=0;
	c->rtt_t0=0;
	c->rto=MinI64(c->rto*2,TCP_RTO_MOST);
	c->nxt=c->una;
	c->again_at=0;			//TCPOut sends it below and sets the timer
      }
      if (c->probe_at && now>=c->probe_at) {
	n=MinI64(1,c->out_len);
	TCPSegment(c,c->una,TCPF_ACK,0,n);	//One byte. The answer tells us the window.
	if (TCPDiff(TCPAdd(c->una,n),c->top)>0)
	  c->top=TCPAdd(c->una,n);
	c->probe_wait=MinI64(c->probe_wait*2,TCP_RTO_MOST);
	c->probe_at=now+c->probe_wait;
      } else
	TCPOut(c);
      //Tell the other side when a good amount of room has come free
      if (!c->closed && !c->fin_got && TCPWindow(c)-MaxI64(TCPDiff(c->adv,c->rcv),0)>=2*TCP_MSS_OURS)
	c->ack_now=TRUE;
      if (c->ack_now && c->state==TCPS_OPEN)
	TCPSegment(c,c->nxt,TCPF_ACK,0,0);
      break;

    case TCPS_WAIT:
      if (c->ack_now)			//Our last ACK was lost
	TCPSegment(c,c->nxt,TCPF_ACK,0,0);
      if (c->closed && now>=c->end_at)
	c->state=TCPS_FREE;
      break;
  }
}

U0 TCPTick()
{//Called by the Net task about every millisecond.
  I64 i;
  for (i=0;i<TCP_NUM;i++)
    if (tcp_conns[i].state)
      TCPTickOne(&tcp_conns[i]);
}

//================================ For programs

CTCP *TCPFind(I64 h)
{//From a handle to a connection. NULL if it is old or invalid.
  CTCP *c;
  if (h<0 || (h&0xFF)>=TCP_NUM)
    return NULL;
  c=&tcp_conns[h&0xFF];
  if (!c->state || c->closed || c->gen!=h>>8)
    return NULL;
  return c;
}

public U8 *TCPError(I64 h=-1)
{//Why did it go wrong? In words. Without a number: the last TCPConnect() that failed.
  CTCP *c;
  if (h<0)
    return tcp_err;
  if (!(c=TCPFind(h)))
    return "There is no such connection.";
  if (c->state==TCPS_BROKEN)
    return c->why;
  return "";
}

public U0 TCPClose(I64 h)
{//Finish politely. What you sent is still delivered, for at most 20 seconds. Doesn't wait.
  CTCP *c=TCPFind(h);
  if (c) {
    c->closed=TRUE;
    c->in_len=0;
    MemSet(c->early_from,0,sizeof(I64)*TCP_EARLY);
    MemSet(c->early_to,0,sizeof(I64)*TCP_EARLY);
    switch (c->state) {
      case TCPS_OPEN:
	c->fin_want=TRUE;
	c->end_at=cnts.jiffies+TCP_LINGER;
	break;
      case TCPS_WAIT:
	break;
      default:
	c->state=TCPS_FREE;
    }
  }
}

public U0 TCPAbort(I64 h)
{//Break it off at once. The other side is told.
  CTCP *c=TCPFind(h);
  if (c) {
    c->closed=TRUE;
    TCPBreak(c,"",TRUE);
  }
}

public I64 TCPConnect(U8 *name,I64 port,I64 ms=20000)
{//Connect to a name or an address like "10.77.0.1". Returns a number for the other functions, or
//-1. TCPError; then says why.
  I64 i,ip,mac,reason,t0=cnts.jiffies,res=-1,use=-1;
  CTCP *c;
  U8 *out,*in;
  tcp_err="";
  if (!net.up || !net.ip) {
    tcp_err="The network is off, or has no address yet.";
    return -1;
  }
  if (port<1 || port>65535) {
    tcp_err="A port is a number from 1 to 65535.";
    return -1;
  }
  if (!(ip=NetLookup(name,&reason))) {
    tcp_err="That name can't be found.";
    return -1;
  }
  if (!NetInFence(ip)) {
    tcp_err="That address is outside the test network.";
    return -1;
  }
  if (!(mac=NetARP(NetNextHop(ip)))) {
    tcp_err="That machine doesn't answer.";
    return -1;
  }
  while (TRUE) {			//A free place, or one that only waits for late repeats
    for (i=0;i<TCP_NUM;i++)
      if (!tcp_conns[i].state)
	use=i;
    for (i=0;i<TCP_NUM && use<0;i++)
      if (tcp_conns[i].state==TCPS_WAIT && tcp_conns[i].closed)
	use=i;
    if (use>=0 || !net.up || cnts.jiffies-t0>=ms)
      break;
    Sleep(1);				//One may just be finishing
  }
  //From here to TCPS_CALLING nothing may sleep, or two programs could take the same place.
  if (use<0) {
    tcp_err="Too many connections at once.";
    return -1;
  }
  c=&tcp_conns[use];
  out=c->out;
  in=c->in;
  i=c->gen;
  MemSet(c,0,sizeof(CTCP));
  c->out=out;
  c->in=in;
  c->gen=(i+1)&0xFFFFFF;
  c->ip=ip;
  c->port=port;
  c->mac=mac;
  c->my_ip=net.ip;
  TCPNewPort(c);
  c->mss=536;
  c->rto=TCP_RTO_FIRST;
  c->why="";
  c->state=TCPS_CALLING;		//The Net task takes over from here
  while (net.up && c->state==TCPS_CALLING && cnts.jiffies-t0<ms)
    Sleep(1);
  if (c->state==TCPS_CALLING)
    tcp_err="No answer.";
  else if (c->state==TCPS_BROKEN)
    tcp_err=c->why;
  else
    res=(c->gen<<8)|use;
  if (res<0)
    c->state=TCPS_FREE;
  return res;
}

public I64 TCPSend(I64 h,U8 *data,I64 len,I64 ms=30000)
{//Send bytes. Waits only when 32 KB are already on their way. Returns how many were accepted.
//Less than len means trouble: see TCPError(). Accepted doesn't mean that they have arrived.
  CTCP *c;
  I64 n,done=0,t0=cnts.jiffies;
  while (done<len) {
    if (!(c=TCPFind(h)) || c->state!=TCPS_OPEN || !net.up)
      break;
    n=MinI64(len-done,TCP_RING-c->out_len);
    if (n>0) {
      RingPut(c->out,c->out_at+c->out_len,data+done,n);
      c->out_len+=n;
      done+=n;
      t0=cnts.jiffies;			//ms is the time without any progress
    } else if (cnts.jiffies-t0>=ms)
      break;
    else
      Sleep(1);
  }
  return done;
}

public I64 TCPRecv(I64 h,U8 *dst,I64 max,I64 ms=30000)
{//Take up to max bytes. Waits until there is something. Returns how many, 0 when the other side
//has finished, or -1 for trouble or when nothing came in ms.
  CTCP *c;
  I64 n,t0=cnts.jiffies;
  if (max<1)
    return -1;
  while (net.up && (c=TCPFind(h))) {
    if (c->in_len) {
      n=MinI64(max,c->in_len);
      RingGet(dst,c->in,c->in_at,n);
      c->in_at=(c->in_at+n)%TCP_RING;
      c->in_len-=n;
      return n;
    }
    if (c->state==TCPS_BROKEN)
      return -1;
    if (c->fin_got)
      return 0;
    if (cnts.jiffies-t0>=ms)
      return -1;
    Sleep(1);
  }
  return -1;
}

public U0 TCPRep()
{//Show the connections.
  I64 i;
  U8 st[16],*what;
  CTCP *c;
  for (i=0;i<TCP_NUM;i++) {
    c=&tcp_conns[i];
    switch (c->state) {
      case TCPS_CALLING: what="calling"; break;
      case TCPS_OPEN:	 what="open"; break;
      case TCPS_WAIT:	 what="finished"; break;
      case TCPS_BROKEN:	 what="broken"; break;
      default:		 what=NULL;
    }
    if (what && c->closed && c->state==TCPS_OPEN)
      what="closing";
    if (what)
      "%s:%d %s, %d to send, %d to read\n",NetIPSt(st,c->ip),c->port,what,c->out_len,c->in_len;
  }
}
