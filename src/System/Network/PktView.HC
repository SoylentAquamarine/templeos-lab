//PktView.HC - the Packet Viewer window: packet list, decoded detail and hex bytes. A program in ring 3, which
//PacketView.HC starts.
//
//The frames come from the system, which asks the person first (Ring3/Capture.HC). Filtering and PCAP files are
//CapLib.HC, decoding is NetPkt.HC: the system's own sources, compiled into this program.
//
//FRAMES ARE UNTRUSTED. Anyone on the network can choose their bytes. So nothing from a frame,
//or typed into the window, ever goes into a document (where a dollar sign is a command), and
//nothing is drawn with GrPrint() (which obeys two dollar commands of its own). It is all drawn
//one character at a time by PvText().

#define PV_MAX		512	//Frames kept, about 1 MB. The oldest makes room.
#define PV_ROW		16	//Height of a line of text
#define PV_BODY		44	//Buttons and the input line are above this
#define PV_HEAD		18	//The list's column names
#define PV_FOOT		36	//Two status lines
#define PV_SBW		12	//Scroll bar width, and height of its arrows
#define PV_BTN_W	60
#define PV_DET_N	64	//Lines of detail
#define PV_DET_W	100

#define PVM_NONE	0	//What the input line is for
#define PVM_FILTER	1

#define PVP_LIST	0	//The panes
#define PVP_DET		1
#define PVP_HEX		2

class CPvRow
{//One frame in words
  U8 src[18],dst[18],proto[8],info[128];
};

class CPktView
{
  CCapFrame *frames;		//A ring of PV_MAX. first is the oldest, count how many.
  I64 first,count,
    nview,			//Frames that pass the filter
    base_usec,			//Times are shown from the first frame
    last_seq,			//Newest capture number already copied
    dropped,			//Left the ring to make room
    missed,			//Overwritten in the capture ring before we read them
    kind,host,port,		//The filter, as CapMatch() takes it. 0: any
    sel_seq,			//Frame chosen in the list, 0 none
    focus,			//PVP_*
    mode,			//PVM_*
    ndet,
    near,			//The file last opened or saved, as the system numbers it. 0: none
    layout_ok,			//The rest is filled in by PvLayout()
    lrows,dy,drows,hy,hrows,per,
    top[3];			//First line shown in each pane
  Bool capturing,
    follow,			//The list shows the newest frames
    net_up,
    asking,			//The system's window for a file is open
    have_base,
    err;			//msg is a problem
  CCapFrame cur;		//A copy of the chosen frame: stays when the ring moves on
  U8 match[PV_MAX];
  I64 view[PV_MAX];		//Slots of the frames that pass the filter, oldest first
  U8 det[PV_DET_N*PV_DET_W],
    ftext[64],			//Filter in use
    input[64],
    msg[160];
};

U8 *pv_button[5]={"Start","Stop","Clear","Open","Save"};

//================================ Frames in words

U0 PvMAC(U8 *dst,I64 mac)
{//dst needs 18 bytes
  StrPrint(dst,"%02X:%02X:%02X:%02X:%02X:%02X",mac>>40&255,mac>>32&255,mac>>24&255,
	mac>>16&255,mac>>8&255,mac&255);
}

U0 PvShortMAC(U8 *dst,I64 mac)
{//13 characters, so it fits a column made for an IP address
  StrPrint(dst,"%06X:%06X",mac>>24&0xFFFFFF,mac&0xFFFFFF);
}

U0 PvFlags(U8 *dst,I64 f)
{//TCP flag names, dst needs 32 bytes
  *dst=0;
  if (f&TCPF_SYN) CatPrint(dst,",SYN");
  if (f&TCPF_ACK) CatPrint(dst,",ACK");
  if (f&TCPF_PSH) CatPrint(dst,",PSH");
  if (f&TCPF_FIN) CatPrint(dst,",FIN");
  if (f&TCPF_RST) CatPrint(dst,",RST");
  if (f&TCPF_URG) CatPrint(dst,",URG");
  if (*dst)
    StrCpy(dst,dst+1);
}

U8 *PvICMPName(I64 type)
{
  switch (type) {
    case 0:  return "echo reply";
    case 3:  return "unreachable";
    case 8:  return "echo request";
    case 11: return "time exceeded";
  }
  return "message";
}

U0 PvRaw(CCapFrame *f,I64 *_dst,I64 *_src,I64 *_type)
{//The Ethernet header of a frame the parser refused. -1: too short.
  CPktRd rd;
  PktRdInit(&rd,f->data,f->size);
  *_dst=PktMAC(&rd);
  *_src=PktMAC(&rd);
  *_type=PktU16(&rd);
  if (rd.bad)
    *_type=-1;
}

U0 PvSummary(CCapFrame *f,CPvRow *r)
{//The list's columns for one frame
  CNetPkt p;
  I64 dst,src,type;
  U8 a[16],b[16],t[32];
  MemSet(r,0,sizeof(CPvRow));
  if (NetPktParse(&p,f->data,f->size)!=NETR_OK) {
    PvRaw(f,&dst,&src,&type);
    if (type>=0) {
      PvShortMAC(r->src,src);
      PvShortMAC(r->dst,dst);
      if (type==NET_TYPE_IP)
	StrCpy(r->proto,"IPv4");
      else if (type==NET_TYPE_ARP)
	StrCpy(r->proto,"ARP");
      else
	StrPrint(r->proto,"%04X",type);
    } else
      StrCpy(r->proto,"?");
    StrPrint(r->info,"Not decoded: %s",NetReason(p.reason));
  } else if (p.eth_type==NET_TYPE_ARP) {
    NetIPSt(r->src,p.arp_src_ip);
    if (p.eth_dst==NET_MAC_ALL)
      StrCpy(r->dst,"broadcast");
    else
      NetIPSt(r->dst,p.arp_dst_ip);
    StrCpy(r->proto,"ARP");
    if (p.arp_op==1)
      StrPrint(r->info,"who has %s? tell %s",NetIPSt(a,p.arp_dst_ip),NetIPSt(b,p.arp_src_ip));
    else {
      PvMAC(t,p.arp_src_mac);
      StrPrint(r->info,"%s is at %s",NetIPSt(a,p.arp_src_ip),t);
    }
  } else {
    NetIPSt(r->src,p.ip_src);
    NetIPSt(r->dst,p.ip_dst);
    if (p.ip_proto==NET_ICMP) {
      StrCpy(r->proto,"ICMP");
      StrPrint(r->info,"%s type=%d code=%d",PvICMPName(p.icmp_type),p.icmp_type,p.icmp_code);
    } else {
      if (p.ip_proto==NET_TCP) {
	StrCpy(r->proto,"TCP");
	PvFlags(t,p.tcp_flags);
	StrPrint(r->info,"%d>%d [%s] len=%d",p.src_port,p.dst_port,t,p.data_len);
      } else {
	StrCpy(r->proto,"UDP");
	StrPrint(r->info,"%d>%d len=%d",p.src_port,p.dst_port,p.data_len);
      }
      CapDNS(&p,t);
      if (*t) {		//The DNS words first: the column is narrow
	StrCpy(r->proto,"DNS");
	StrPrint(r->info,"%s  %d>%d",t+1,p.src_port,p.dst_port);
      }
    }
  }
}

U8 *PvLine(CPktView *w)
{//A new, empty line of detail. Past the end, the last line is written over.
  U8 *res;
  if (w->ndet<PV_DET_N)
    w->ndet++;
  res=w->det+(w->ndet-1)*PV_DET_W;
  *res=0;
  return res;
}

U0 PvTime(U8 *dst,I64 usec,I64 digits)
{//Seconds with 6 or 3 decimals. File times can run backwards.
  U8 *sign="";
  if (usec<0) {
    sign="-";
    usec=-usec;
  }
  if (digits==6)
    StrPrint(dst,"%s%d.%06d",sign,usec/1000000,usec%1000000);
  else
    StrPrint(dst,"%s%d.%03d",sign,usec/1000000,usec%1000000/1000);
}

U0 PvDetail(CPktView *w)
{//The decoded lines for the chosen frame
  CCapFrame *f=&w->cur;
  CNetPkt p;
  I64 dst,src,type,i,j,n,ch,res;
  U8 a[32],b[32],*l;
  w->ndet=0;
  if (!w->sel_seq)
    return;
  PvTime(a,f->usec-w->base_usec,6);
  StrPrint(PvLine(w),"Frame %d: %d bytes, %s s after the first",f->seq,f->size,a);
  PvTime(a,f->usec,6);
  StrPrint(PvLine(w),"  Unix time %s%s",a,"");
  if (f->sent)
    StrPrint(PvLine(w),"  Sent by this computer");
  res=NetPktParse(&p,f->data,f->size);
  if (res==NETR_OK) {
    dst=p.eth_dst;
    src=p.eth_src;
    type=p.eth_type;
  } else
    PvRaw(f,&dst,&src,&type);
  if (type>=0) {
    StrCpy(PvLine(w),"Ethernet");
    PvMAC(a,dst);
    StrPrint(PvLine(w),"  Destination %s",a);
    PvMAC(a,src);
    StrPrint(PvLine(w),"  Source      %s",a);
    StrPrint(PvLine(w),"  Type        0x%04X",type);
  }
  if (res!=NETR_OK) {
    StrPrint(PvLine(w),"Not decoded: %s",NetReason(res));
    StrCpy(PvLine(w),"  The bytes are in the hex pane.");
    return;
  }
  if (p.eth_type==NET_TYPE_ARP) {
    if (p.arp_op==1)
      StrCpy(PvLine(w),"ARP request");
    else
      StrCpy(PvLine(w),"ARP reply");
    PvMAC(a,p.arp_src_mac);
    StrPrint(PvLine(w),"  Sender      %s  %s",NetIPSt(b,p.arp_src_ip),a);
    StrPrint(PvLine(w),"  Asked about %s",NetIPSt(b,p.arp_dst_ip));
    return;
  }
  StrCpy(PvLine(w),"Internet Protocol version 4");
  StrPrint(PvLine(w),"  Source      %s",NetIPSt(a,p.ip_src));
  StrPrint(PvLine(w),"  Destination %s",NetIPSt(a,p.ip_dst));
  StrPrint(PvLine(w),"  Protocol    %d",p.ip_proto);
  if (p.ip_proto==NET_ICMP) {
    StrCpy(PvLine(w),"ICMP");
    StrPrint(PvLine(w),"  Type %d code %d: %s",p.icmp_type,p.icmp_code,PvICMPName(p.icmp_type));
    StrPrint(PvLine(w),"  Identifier %d, number %d",p.icmp_rest>>16&0xFFFF,p.icmp_rest&0xFFFF);
  } else {
    if (p.ip_proto==NET_TCP)
      StrCpy(PvLine(w),"Transmission Control Protocol");
    else
      StrCpy(PvLine(w),"User Datagram Protocol");
    StrPrint(PvLine(w),"  Source port      %d",p.src_port);
    StrPrint(PvLine(w),"  Destination port %d",p.dst_port);
    if (p.ip_proto==NET_TCP) {
      StrPrint(PvLine(w),"  Sequence %u  acknowledges %u",p.tcp_seq,p.tcp_ack);
      PvFlags(a,p.tcp_flags);
      StrPrint(PvLine(w),"  Flags 0x%02X [%s]  window %d",p.tcp_flags,a,p.tcp_win);
      if (p.tcp_mss)
	StrPrint(PvLine(w),"  Largest segment %d",p.tcp_mss);
    } else if (p.udp_no_sum)
      StrCpy(PvLine(w),"  No checksum");
    CapDNS(&p,a);
    if (*a)
      StrPrint(PvLine(w),"Domain Name System:%s",a+4);
  }
  StrPrint(PvLine(w),"Data: %d bytes",p.data_len);
  //The data as text, 64 to a line. Only printable characters: the rest become dots.
  n=MinI64(p.data_len,64*(PV_DET_N-w->ndet));
  for (i=0;i<n;i+=64) {
    l=PvLine(w);
    *l++=' ';
    *l++=' ';
    for (j=i;j<n && j<i+64;j++) {
      ch=p.data[j];
      if (!(32<=ch<=126))
	ch='.';
      *l++=ch;
    }
    *l=0;
  }
}

//================================ The list

I64 PvSelRow(CPktView *w)
{//Line of the chosen frame in the list, -1 if it isn't there
  I64 i;
  for (i=0;i<w->nview;i++)
    if (w->frames[w->view[i]].seq==w->sel_seq)
      return i;
  return -1;
}

Bool PvMatch(CPktView *w,CCapFrame *f)
{
  CNetPkt p;
  if (!w->kind && !w->host && !w->port)
    return TRUE;
  NetPktParse(&p,f->data,f->size);
  return CapMatch(&p,w->kind,w->host,w->port);
}

U0 PvView(CPktView *w)
{//Rebuild the list from the ring. Unless it follows the newest, the top line stays on the
//same frame.
  I64 i,s,n=0,top_seq=0,top=w->top[PVP_LIST];
  if (0<=top<w->nview)
    top_seq=w->frames[w->view[top]].seq;
  for (i=0;i<w->count;i++) {
    s=(w->first+i)%PV_MAX;
    if (w->match[s])
      w->view[n++]=s;
  }
  w->nview=n;
  if (w->follow)
    top=n-w->lrows;
  else if (top_seq) {
    top=0;
    while (top<n-1 && w->frames[w->view[top]].seq<top_seq)
      top++;
  }
  w->top[PVP_LIST]=MaxI64(0,MinI64(top,n-w->lrows));
}

U0 PvEmpty(CPktView *w)
{//Forget the frames
  w->first=w->count=w->nview=w->sel_seq=w->ndet=0;
  w->dropped=w->missed=0;
  w->have_base=FALSE;
  w->follow=TRUE;
  MemSet(w->top,0,3*sizeof(I64));
}

U0 PvMsg(CPktView *w,U8 *text,Bool err=FALSE)
{
  I64 i=0;
  while (text[i] && i<sizeof(CPktView.msg)-1) {
    w->msg[i]=text[i];
    i++;
  }
  w->msg[i]=0;
  w->err=err;
}

//================================ Capture

I64 PvCap(I64 what,I64 num=0,CCapFrame *f=NULL)
{
  return R3Sys(R3S_CAPTURE,what,num,f);
}

U0 PvPoll(CPktView *w)
{//Copy what arrived since last time
  I64 n,seq,slot;
  Bool added=FALSE;
  w->net_up=PvCap(R3C_NET)==TRUE;
  if (!w->capturing)
    return;
  n=PvCap(R3C_LAST);
  if (n<0) {
    w->capturing=FALSE;
    PvMsg(w,"The capture was ended.",TRUE);
    return;
  }
  if (n-w->last_seq>CAP_COUNT) {
    w->missed+=n-w->last_seq-CAP_COUNT;
    w->last_seq=n-CAP_COUNT;
  }
  for (seq=w->last_seq+1;seq<=n;seq++) {
    if (w->count==PV_MAX) {
      w->first=(w->first+1)%PV_MAX;
      w->count--;
      w->dropped++;
    }
    slot=(w->first+w->count)%PV_MAX;
    if (PvCap(R3C_READ,seq,&w->frames[slot])==TRUE) {
      if (!w->have_base) {
	w->base_usec=w->frames[slot].usec;
	w->have_base=TRUE;
      }
      w->match[slot]=PvMatch(w,&w->frames[slot]);
      w->count++;
      added=TRUE;
    } else
      w->missed++;
  }
  w->last_seq=n;
  if (added)
    PvView(w);
}

U0 PvStart(CPktView *w)
{
  I64 res;
  if (w->capturing)
    return;
  PvMsg(w,"");
  res=PvCap(R3C_START);		//Asks the person the first time
  if (res==R3_EACCES) {
    PvMsg(w,"Not allowed. After three times No, close this window to be asked again.",TRUE);
    return;
  }
  if (res!=TRUE) {
    PvMsg(w,"Can't start: another window or terminal is capturing.",TRUE);
    return;
  }
  w->capturing=TRUE;
  w->last_seq=0;
  PvEmpty(w);
  PvPoll(w);
  if (w->net_up)
    PvMsg(w,"Capturing.");
  else
    PvMsg(w,"Capturing, but the network is off. Type NetUp; in a terminal.",TRUE);
}

U0 PvStop(CPktView *w)
{
  if (!w->capturing)
    return;
  PvPoll(w);
  PvCap(R3C_STOP);
  w->capturing=FALSE;
  PvMsg(w,"Stopped.");
}

//================================ Filter and files

Bool PvFilterSet(CPktView *w,U8 *text)
{//Words: a protocol (arp ip icmp tcp udp dns), "host" and an IPv4 address, "port" and a
//number. "host" and "port" may be left out. All must match. FALSE, with the reason in the
//message, leaves the old filter in place.
  I64 kind=0,host=0,port=0,n,i,val,want=0;
  U8 tok[24],*s=text,err[160];
  *err=0;
  while (*s && !*err) {
    while (*s==' ')
      s++;
    n=0;
    while (*s && *s!=' ') {
      if (n<23)
	tok[n++]=*s;
      s++;
    }
    tok[n]=0;
    if (n) {
      val=0;
      for (i=0;i<n && '0'<=tok[i]<='9' && i<6;i++)
	val=val*10+tok[i]-'0';
      if (want=='h') {
	if (host) StrCpy(err,"Only one host.");
	else if (!(host=NetIPParse(tok)))
	  StrPrint(err,"Not an IPv4 address: %s",tok);
	want=0;
      } else if (want=='p') {
	if (port) StrCpy(err,"Only one port.");
	else if (i<n || !(1<=val<=65535))
	  StrPrint(err,"Not a port (1-65535): %s",tok);
	else
	  port=val;
	want=0;
      } else if (!StrICmp(tok,"host"))
	want='h';
      else if (!StrICmp(tok,"port"))
	want='p';
      else if (CapKind(tok)>=0) {
	if (kind) StrCpy(err,"Only one protocol.");
	kind=CapKind(tok);
      } else if (NetIPParse(tok)) {
	if (host) StrCpy(err,"Only one host.");
	host=NetIPParse(tok);
      } else if (i==n && 1<=val<=65535) {
	if (port) StrCpy(err,"Only one port.");
	port=val;
      } else
	StrPrint(err,"Unknown word: %s",tok);
    }
  }
  if (!*err && want=='h')
    StrCpy(err,"An address must follow \"host\".");
  if (!*err && want=='p')
    StrCpy(err,"A number must follow \"port\".");
  if (*err) {
    PvMsg(w,err,TRUE);
    return FALSE;
  }
  w->kind=kind;
  w->host=host;
  w->port=port;
  StrCpy(w->ftext,text);	//text is w->input: shorter than 64, checked by the caller
  for (i=0;i<w->count;i++) {
    n=(w->first+i)%PV_MAX;
    w->match[n]=PvMatch(w,&w->frames[n]);
  }
  PvView(w);
  if (kind || host || port)
    PvMsg(w,"Filter applied.");
  else
    PvMsg(w,"No filter: all frames are shown.");
  return TRUE;
}

I64 PvAsk(CPktView *w,I64 what,U8 *name=NULL)
{//The system's window for a file. The capture goes on behind it. Its number, or 0
  I64 res;
  if (w->asking || PickSys(what,w->near,name))
    return 0;
  w->asking=TRUE;
  while ((res=PickSys(R3K_ANSWER))==R3K_WAIT) {
    PvPoll(w);
    Sleep(20);
  }
  w->asking=FALSE;
  return MaxI64(0,res);
}

U0 PvNear(CPktView *w,I64 num)
{//The next window for a file starts where this one is
  if (w->near && w->near!=num)
    PickClose(w->near);
  w->near=num;
}

U0 PvOpen(CPktView *w,I64 num)
{//A file that the person picked
  CCapFrame *tmp,*old;
  CPcapInfo info;
  U8 st[160],name[STR_LEN],*buf;
  I64 i,size=0;
  Bool res;
  if (!num)
    return;
  PvStop(w);
  PvNear(w,num);
  if (!PickInfo(num,name,&size)) {
    PvMsg(w,"No such file.",TRUE);
    return;
  }
  if (size>PCAP_MAX_FILE) {
    PvMsg(w,"The file is larger than 16 MB.",TRUE);
    return;
  }
  if (!(buf=PickRead(num,&size))) {
    PvMsg(w,"The file can't be read.",TRUE);
    return;
  }
  tmp=MAlloc(PV_MAX*sizeof(CCapFrame));
  res=PcapParse(buf,size,tmp,PV_MAX,&info);
  Free(buf);
  if (!res) {
    Free(tmp);
    PvMsg(w,info.msg,TRUE);
    return;
  }
  PvEmpty(w);
  old=w->frames;
  w->frames=tmp;
  Free(old);
  w->count=info.count;
  w->follow=FALSE;
  if (w->count) {
    w->base_usec=tmp[0].usec;
    w->have_base=TRUE;
  }
  for (i=0;i<w->count;i++)
    w->match[i]=PvMatch(w,&tmp[i]);
  PvView(w);
  w->top[PVP_LIST]=0;
  if (*info.msg)
    PvMsg(w,info.msg,TRUE);
  else {
    StrPrint(st,"Opened %d frames",info.count);
    if (info.more)
      CatPrint(st," (the file has more)");
    if (info.cut)
      CatPrint(st,", %d cut to %d bytes",info.cut,NET_BUF);
    if (StrLen(name)<80)
      CatPrint(st,": %s",name);
    PvMsg(w,st);
  }
}

U0 PvSave(CPktView *w)
{//All frames, also those the filter hides. The system asks before it replaces a file
  U8 st[300],name[STR_LEN],*buf;
  I64 num,len;
  if (!w->count) {
    PvMsg(w,"Nothing to save.",TRUE);
    return;
  }
  if (!(num=PvAsk(w,R3K_ASK_SAVE,"capture.pcap")))
    return;
  PvNear(w,num);
  PvPoll(w);
  buf=PcapMake(w->frames,PV_MAX,w->first,w->count,&len);
  if (buf && PickWrite(num,buf,len)) {
    PickInfo(num,name);
    StrPrint(st,"Saved %d frames",w->count);
    if (StrLen(name)<100)
      CatPrint(st,": %s",name);
    PvMsg(w,st);
  } else
    PvMsg(w,"Can't write the file. Check the folder and the free space.",TRUE);
  Free(buf);
}

//================================ Drawing

U0 PvText(CDC *dc,I64 x,I64 y,U8 *s,I64 max,I64 color)
{//The only way text is drawn here: character by character, so nothing in it is a command.
  I64 i,ch;
  dc->color=color;
  for (i=0;i<max && s[i];i++) {
    ch=s[i];
    if (!(32<=ch<=126))
      ch='.';
    GrPutCharTall(dc,x+i*FONT_WIDTH,y,ch);
  }
}

U0 PvLayout(CTask *task,CPktView *w)
{//Where the panes are, from the window's size. Also keeps the scroll positions in range.
  I64 ph=task->pix_height,body=ph-PV_BODY-PV_FOOT,lh,dh,hh,i,total,vis;
  w->layout_ok=task->pix_width>=320 && ph>=230;
  if (!w->layout_ok)
    return;
  lh=body*45/100;
  dh=body*30/100;
  hh=body-lh-dh;
  w->lrows=MaxI64(1,(lh-PV_HEAD)/PV_ROW);
  w->dy=PV_BODY+lh;
  w->drows=MaxI64(1,(dh-3)/PV_ROW);
  w->hy=w->dy+dh;
  w->hrows=MaxI64(1,(hh-3)/PV_ROW);
  w->per=8;
  if (task->pix_width-PV_SBW>=73*FONT_WIDTH)
    w->per=16;
  if (w->follow)
    w->top[PVP_LIST]=w->nview-w->lrows;
  for (i=0;i<3;i++) {
    switch (i) {
      case PVP_LIST: total=w->nview; vis=w->lrows; break;
      case PVP_DET:  total=w->ndet;  vis=w->drows; break;
      default:
	total=0;
	if (w->sel_seq)
	  total=(w->cur.size+w->per-1)/w->per;
	vis=w->hrows;
    }
    w->top[i]=MaxI64(0,MinI64(w->top[i],total-vis));
  }
}

U0 PvBarRange(CTask *task,CPktView *w,I64 pane,I64 *_y,I64 *_h,I64 *_total,I64 *_vis)
{//Place and contents of a pane's scroll bar
  switch (pane) {
    case PVP_LIST:
      *_y=PV_BODY;
      *_h=w->dy-PV_BODY;
      *_total=w->nview;
      *_vis=w->lrows;
      break;
    case PVP_DET:
      *_y=w->dy+2;
      *_h=w->hy-w->dy-2;
      *_total=w->ndet;
      *_vis=w->drows;
      break;
    default:
      *_y=w->hy+2;
      *_h=task->pix_height-PV_FOOT-w->hy-2;
      *_total=0;
      if (w->sel_seq)
	*_total=(w->cur.size+w->per-1)/w->per;
      *_vis=w->hrows;
  }
}

U0 PvThumb(I64 h,I64 pos,I64 total,I64 vis,I64 *_ty,I64 *_th)
{//The thumb of a scroll bar h high, from its top
  I64 track=h-2*PV_SBW,th=track,ty=PV_SBW;
  if (total>vis) {
    th=MaxI64(8,track*vis/total);
    ty+=(track-th)*pos/(total-vis);
  }
  *_ty=ty;
  *_th=MaxI64(0,th);
}

U0 PvBar(CDC *dc,I64 x,I64 y,I64 h,I64 pos,I64 total,I64 vis)
{
  I64 ty,th,i,c=BLACK;
  if (total<=vis)
    c=DKGRAY;
  WFBox(dc,x,y,PV_SBW,h,WHITE);
  for (i=PV_SBW;i<h-PV_SBW;i+=2)	//Dotted track
    WFBox(dc,x+1,y+i,PV_SBW-2,1,LTGRAY);
  for (i=0;i<2;i++) {
    WFBox(dc,x,y+i*(h-PV_SBW),PV_SBW,PV_SBW,LTGRAY);
    WFBevel(dc,x,y+i*(h-PV_SBW),PV_SBW,PV_SBW);
  }
  for (i=0;i<4;i++) {
    WFBox(dc,x+5-i,y+4+i,2*i+1,1,c);
    WFBox(dc,x+5-i,y+h-5-i,2*i+1,1,c);
  }
  if (total>vis) {
    PvThumb(h,pos,total,vis,&ty,&th);
    WFBox(dc,x,y+ty,PV_SBW,th,LTGRAY);
    WFBevel(dc,x,y+ty,PV_SBW,th);
  }
}

U0 PvDrawList(CDC *dc,CPktView *w,I64 pw)
{
  CPvRow r;
  CCapFrame *f;
  I64 i,n,y,x,ink,cols=(pw-PV_SBW-4)/FONT_WIDTH,aw=15,tw=8,digits=3;
  Bool full=cols>=70;		//A narrow window leaves out the time and length
  U8 st[32];
  if (cols>=90) {
    aw=17;
    tw=11;
    digits=6;
  }
  WFBox(dc,0,PV_BODY,pw,w->dy-PV_BODY,WHITE);
  WFBox(dc,0,PV_BODY,pw-PV_SBW,PV_HEAD,LTGRAY);
  WFBevel(dc,0,PV_BODY,pw-PV_SBW,PV_HEAD);
  y=PV_BODY+1;
  x=2;
  PvText(dc,x,y,"No.",5,BLACK);		x+=6*FONT_WIDTH;
  if (full) {
    PvText(dc,x,y,"Time",tw,BLACK);	x+=(tw+1)*FONT_WIDTH;
  }
  PvText(dc,x,y,"Source",aw,BLACK);	x+=(aw+1)*FONT_WIDTH;
  PvText(dc,x,y,"Destination",aw,BLACK);	x+=(aw+1)*FONT_WIDTH;
  PvText(dc,x,y,"Proto",5,BLACK);	x+=6*FONT_WIDTH;
  if (full) {
    PvText(dc,x,y,"Len",4,BLACK);	x+=5*FONT_WIDTH;
  }
  PvText(dc,x,y,"Info",(pw-PV_SBW-x)/FONT_WIDTH,BLACK);
  for (i=0;i<w->lrows && w->top[PVP_LIST]+i<w->nview;i++) {
    n=w->top[PVP_LIST]+i;
    f=&w->frames[w->view[n]];
    PvSummary(f,&r);
    y=PV_BODY+PV_HEAD+i*PV_ROW;
    ink=BLACK;
    if (f->seq==w->sel_seq) {
      WFBox(dc,0,y,pw-PV_SBW,PV_ROW,BLUE);
      ink=WHITE;
    }
    y++;
    x=2;
    StrPrint(st,"%5d",f->seq);
    PvText(dc,x,y,st,5,ink);		x+=6*FONT_WIDTH;
    if (full) {
      PvTime(st,f->usec-w->base_usec,digits);
      PvText(dc,x,y,st,tw,ink);		x+=(tw+1)*FONT_WIDTH;
    }
    PvText(dc,x,y,r.src,aw,ink);	x+=(aw+1)*FONT_WIDTH;
    PvText(dc,x,y,r.dst,aw,ink);	x+=(aw+1)*FONT_WIDTH;
    PvText(dc,x,y,r.proto,5,ink);	x+=6*FONT_WIDTH;
    if (full) {
      StrPrint(st,"%4d",f->size);
      PvText(dc,x,y,st,4,ink);		x+=5*FONT_WIDTH;
    }
    PvText(dc,x,y,r.info,(pw-PV_SBW-x)/FONT_WIDTH,ink);
  }
}

U0 PvDrawHex(CDC *dc,CPktView *w,I64 pw)
{
  CCapFrame *f=&w->cur;
  I64 i,j,o,y,x,ch,per=w->per;
  U8 st[8];
  if (!w->sel_seq)
    return;
  for (i=0;i<w->hrows;i++) {
    o=(w->top[PVP_HEX]+i)*per;
    if (o>=f->size)
      return;
    y=w->hy+3+i*PV_ROW;
    StrPrint(st,"%04X",o);
    PvText(dc,4,y,st,4,DKGRAY);
    for (j=0;j<per && o+j<f->size;j++) {
      ch=f->data[o+j];
      x=4+(6+j*3+j/8)*FONT_WIDTH;
      StrPrint(st,"%02X",ch);
      PvText(dc,x,y,st,2,BLACK);
      if (!(32<=ch<=126))
	ch='.';
      dc->color=BLUE;
      GrPutCharTall(dc,4+(7+per*3+per/8+j)*FONT_WIDTH,y,ch);
    }
  }
}

U0 PvDraw(CTask *task,CDC *dc)
{//Many times a second
  CPktView *w=task->user_data;
  I64 pw=task->pix_width,ph=task->pix_height,i,x,y,h,total,vis,cols,n,c;
  U8 st[200];
  if (!w)
    return;
  PvLayout(task,w);
  WFBox(dc,0,0,pw,ph,LTGRAY);
  if (!w->layout_ok) {
    PvText(dc,4,4,"Enlarge the window",pw/FONT_WIDTH,BLACK);
    return;
  }
  for (i=0;i<5;i++) {
    x=2+i*PV_BTN_W;
    c=BLACK;
    if (i==0 && w->capturing || i==1 && !w->capturing || i==4 && !w->count)
      c=DKGRAY;
    WFBevel(dc,x,1,PV_BTN_W-4,20);
    PvText(dc,x+(PV_BTN_W-4-StrLen(pv_button[i])*FONT_WIDTH)/2,3,pv_button[i],5,c);
  }
  PvText(dc,4,25,"Filter",7,BLACK);	//The line under the buttons
  WFBox(dc,64,23,pw-66,20,WHITE);
  WFBevel(dc,64,23,pw-66,20,TRUE);
  cols=(pw-80)/FONT_WIDTH;
  if (w->mode) {
    n=MaxI64(0,StrLen(w->input)-cols+1);	//Long names: show the end
    PvText(dc,68,25,w->input+n,cols,BLACK);
    WFBox(dc,68+(StrLen(w->input)-n)*FONT_WIDTH,25,1,16,BLACK);
  } else if (*w->ftext)
    PvText(dc,68,25,w->ftext,cols,BLACK);
  else
    PvText(dc,68,25,"click to filter, e.g. udp port 53",cols,DKGRAY);

  PvDrawList(dc,w,pw);

  WFBox(dc,0,w->dy,pw,2,DKGRAY);
  WFBox(dc,0,w->dy+2,pw,w->hy-w->dy-2,WHITE);
  for (i=0;i<w->drows && w->top[PVP_DET]+i<w->ndet;i++) {
    y=w->dy+3+i*PV_ROW;
    PvText(dc,4,y,w->det+(w->top[PVP_DET]+i)*PV_DET_W,(pw-PV_SBW-8)/FONT_WIDTH,BLACK);
  }
  if (!w->sel_seq)
    PvText(dc,4,w->dy+3,"Choose a packet in the list.",(pw-PV_SBW-8)/FONT_WIDTH,DKGRAY);

  WFBox(dc,0,w->hy,pw,2,DKGRAY);
  WFBox(dc,0,w->hy+2,pw,ph-PV_FOOT-w->hy-2,WHITE);
  PvDrawHex(dc,w,pw);

  for (i=0;i<3;i++) {
    PvBarRange(task,w,i,&y,&h,&total,&vis);
    PvBar(dc,pw-PV_SBW,y,h,w->top[i],total,vis);
    if (i==w->focus)		//The pane the arrow keys move
      WFBox(dc,0,y,2,h,BLUE);
  }

  WFBox(dc,0,ph-PV_FOOT,pw,PV_FOOT,LTGRAY);
  WFBevel(dc,0,ph-PV_FOOT,pw,PV_FOOT,TRUE);
  if (w->capturing)
    StrCpy(st,"Capturing");
  else
    StrCpy(st,"Stopped");
  CatPrint(st,"  %d packets, %d shown",w->count,w->nview);
  if (w->dropped)
    CatPrint(st,", %d old dropped",w->dropped);
  if (w->missed)
    CatPrint(st,", %d missed",w->missed);
  if (w->capturing && !w->net_up)
    CatPrint(st,"  (network off)");
  PvText(dc,4,ph-PV_FOOT+2,st,(pw-8)/FONT_WIDTH,BLACK);
  c=BLACK;
  if (w->err)
    c=RED;
  PvText(dc,4,ph-PV_FOOT+18,w->msg,(pw-8)/FONT_WIDTH,c);
}

//================================ Input

U0 PvSelect(CPktView *w,I64 row)
{//Choose the frame on this line of the list and bring it into view
  if (!w->nview)
    return;
  row=MaxI64(0,MinI64(row,w->nview-1));
  MemCpy(&w->cur,&w->frames[w->view[row]],sizeof(CCapFrame));
  w->sel_seq=w->cur.seq;
  if (row<w->top[PVP_LIST])
    w->top[PVP_LIST]=row;
  if (row>=w->top[PVP_LIST]+w->lrows)
    w->top[PVP_LIST]=row-w->lrows+1;
  w->follow=w->capturing && row==w->nview-1;
  w->top[PVP_DET]=w->top[PVP_HEX]=0;
  PvDetail(w);
}

U0 PvScroll(CPktView *w,I64 pane,I64 top)
{
  I64 y,h,total,vis;
  PvBarRange(Fs,w,pane,&y,&h,&total,&vis);
  w->top[pane]=MaxI64(0,MinI64(top,total-vis));
  if (pane==PVP_LIST)		//Scrolled to the end while capturing: keep following
    w->follow=w->capturing && w->top[pane]>=total-vis;
}

U0 PvBarPress(CPktView *w,I64 pane,I64 my)
{//The mouse went down on a scroll bar at height my. Arrows step, the track pages, the thumb
//drags while the button is held. Capturing goes on meanwhile.
  I64 y,h,total,vis,ty,th,grab,track;
  PvBarRange(Fs,w,pane,&y,&h,&total,&vis);
  if (total<=vis)
    return;
  PvThumb(h,w->top[pane],total,vis,&ty,&th);
  my-=y;
  if (my<PV_SBW)
    PvScroll(w,pane,w->top[pane]-1);
  else if (my>=h-PV_SBW)
    PvScroll(w,pane,w->top[pane]+1);
  else if (my<ty)
    PvScroll(w,pane,w->top[pane]-vis);
  else if (my>=ty+th)
    PvScroll(w,pane,w->top[pane]+vis);
  else {
    grab=my-ty;
    while (ms.lb) {
      PvPoll(w);
      PvBarRange(Fs,w,pane,&y,&h,&total,&vis);
      PvThumb(h,w->top[pane],total,vis,&ty,&th);
      track=h-2*PV_SBW-th;
      if (track>0 && total>vis) {
	my=ms.pos.y-y-grab-PV_SBW;
	PvScroll(w,pane,(MaxI64(0,MinI64(my,track))*(total-vis)+track/2)/track);
      }
      Sleep(20);
    }
  }
}

U0 PvBegin(CPktView *w)
{//Start typing in the line under the buttons
  w->mode=PVM_FILTER;
  StrCpy(w->input,w->ftext);
  PvMsg(w,"Enter: apply  Esc: cancel.  Words: arp ip icmp tcp udp dns host port");
}

U0 PvClear(CPktView *w)
{
  PvPoll(w);
  PvEmpty(w);
  PvMsg(w,"Cleared.");
}

Bool PvKey(CPktView *w,I64 ch,I64 sc)
{//TRUE: close the window
  I64 n,row,step=0,p=w->focus;
  if (ch==CH_SHIFT_ESC)		//Also what the close button sends
    return TRUE;
  if (w->mode) {
    n=StrLen(w->input);
    if (ch==CH_ESC) {
      w->mode=PVM_NONE;
      PvMsg(w,"");
    } else if (ch=='\n') {
      if (PvFilterSet(w,w->input))
	w->mode=PVM_NONE;
    } else if (ch==CH_BACKSPACE) {
      if (n) w->input[n-1]=0;
    } else if (32<=ch<=126 && n<sizeof(CPktView.ftext)-1) {
      w->input[n]=ch;
      w->input[n+1]=0;
    }
    return FALSE;
  }
  switch (ch) {
    case CH_ESC: return TRUE;
    case CH_CTRLO: PvOpen(w,PvAsk(w,R3K_ASK_FILE)); break;
    case CH_CTRLS: PvSave(w); break;
    case CH_CTRLF: PvBegin(w); break;
    case '\t': w->focus=(w->focus+1)%3; break;
    case 0:
      switch (sc.u8[0]) {
	case SC_F5: PvStart(w); break;
	case SC_F6: PvStop(w); break;
	case SC_F7: PvClear(w); break;
	case SC_CURSOR_UP: step=-1; break;
	case SC_CURSOR_DOWN: step=1; break;
	case SC_PAGE_UP:
	  step=-w->lrows;
	  if (p==PVP_DET) step=-w->drows;
	  if (p==PVP_HEX) step=-w->hrows;
	  break;
	case SC_PAGE_DOWN:
	  step=w->lrows;
	  if (p==PVP_DET) step=w->drows;
	  if (p==PVP_HEX) step=w->hrows;
	  break;
	case SC_HOME: step=-I32_MAX; break;
	case SC_END: step=I32_MAX; break;
      }
      if (step) {
	if (p!=PVP_LIST)
	  PvScroll(w,p,w->top[p]+step);
	else {
	  row=PvSelRow(w);
	  if (row<0 && step>-I32_MAX && step<I32_MAX)
	    row=w->top[PVP_LIST];
	  else
	    row+=step;
	  PvSelect(w,row);
	}
      }
      break;
  }
  return FALSE;
}

U0 PvClick(CPktView *w,I64 x,I64 y)
{//x,y in the window
  I64 pw=Fs->pix_width,ph=Fs->pix_height,pane,row,i;
  if (!w->layout_ok || !(0<=x<pw && 0<=y<ph))
    return;
  if (22<=y<PV_BODY) {		//The input line
    if (!w->mode)
      PvBegin(w);
    return;
  }
  if (w->mode) {		//A click elsewhere puts the input away
    w->mode=PVM_NONE;
    PvMsg(w,"");
  }
  if (y<22) {
    i=(x-2)/PV_BTN_W;
    switch (i) {
      case 0: PvStart(w); break;
      case 1: PvStop(w); break;
      case 2: PvClear(w); break;
      case 3: PvOpen(w,PvAsk(w,R3K_ASK_FILE)); break;
      case 4: PvSave(w); break;
    }
    return;
  }
  if (y>=ph-PV_FOOT)
    return;
  if (y<w->dy) pane=PVP_LIST;
  else if (y<w->hy) pane=PVP_DET;
  else pane=PVP_HEX;
  w->focus=pane;
  if (x>=pw-PV_SBW)
    PvBarPress(w,pane,y);
  else if (pane==PVP_LIST && y>=PV_BODY+PV_HEAD) {
    row=w->top[PVP_LIST]+(y-PV_BODY-PV_HEAD)/PV_ROW;
    if (row<w->nview && row<w->top[PVP_LIST]+w->lrows)
      PvSelect(w,row);
  }
}

//================================ The window

U8 *pvMenu=
	"File {"
	"  Open(,CH_CTRLO);"
	"  SaveAsPCAP(,CH_CTRLS);"
	"}"
	"Tools {"
	"  StartCapture(,,SC_F5);"
	"  StopCapture(,,SC_F6);"
	"  ClearList(,,SC_F7);"
	"  Filter(,CH_CTRLF);"
	"}";	//Help is the window's own: F1

U0 PacketViewer()
{//In this window until it is closed. What Files or PacketView("NAME") gave is opened
  CPktView *w=CAlloc(sizeof(CPktView));
  I64 a,b,msg,z,y,delta,pane;
  Bool quit=FALSE;
  w->frames=MAlloc(PV_MAX*sizeof(CCapFrame));
  w->lrows=w->drows=w->hrows=1;
  w->per=16;
  w->follow=TRUE;
  PvMsg(w,"F5 or Start captures. Ctrl-O opens a PCAP file. F1: help.");
  MenuPush(pvMenu);
  AutoComplete;
  WinTitle("Packet Viewer");
  DocCursor;
  DocClear;
  R3Sys(R3S_WIN,R3W_CLICKS,ON);	//Else a double-click is Esc, which closes this window
  Fs->user_data=w;
  Fs->draw_it=&PvDraw;
  Refresh;
  z=ms.pos.z;
  PvLayout(Fs,w);
  PvOpen(w,PickGiven);
  while (!quit) {
    while (!quit && (msg=ScanMsg(&a,&b,1<<MSG_KEY_DOWN|1<<MSG_MS_L_DOWN|1<<MSG_MS_L_D_DOWN))) {
      PvLayout(Fs,w);
      if (msg==MSG_KEY_DOWN)
	quit=PvKey(w,a,b);
      else
	PvClick(w,a,b);
    }
    PvLayout(Fs,w);
    PvPoll(w);
    delta=ms.pos.z-z;		//The wheel moves the pane under the mouse
    z=ms.pos.z;
    if (delta && r3_io.focus && w->layout_ok) {
      y=ms.pos.y;
      if (y<w->dy) pane=PVP_LIST;
      else if (y<w->hy) pane=PVP_DET;
      else pane=PVP_HEX;
      PvScroll(w,pane,w->top[pane]+3*delta);
    }
    Sleep(20);
  }
  Fs->draw_it=NULL;
  Refresh;
  MemSet(w->frames,0,PV_MAX*sizeof(CCapFrame));	//Frames can hold passwords. The system wipes its own
  Free(w->frames);
  MemSet(w,0,sizeof(CPktView));
  Free(w);
}
;
