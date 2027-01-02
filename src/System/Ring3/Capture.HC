//Capture.HC - what goes over the network, for a program in ring 3 that came with the system: the Packet
//Viewer (docs/PROTECTION.md, "The packet viewer behind walls"). Passwords can be in it. So its source says
//	#needs packets "to show what goes over the network"
//and the person is asked at the start of a capture. No is ready. A yes is written down nowhere, and ends with the
//program. Never for a program that also asks for the network, or takes in sources while it runs.
//The network's functions are looked for by name: without the network, ring 3 still works.
#define R3_FRAME_DATA	2048	//NET_BUF
class CR3Frame	//As CCapFrame in Network/CapLib.HC
{
  I64	seq,usec,size;
  Bool	sent;
  U8	data[R3_FRAME_DATA];
};

Bool R3CaptureOk(CR3Win *w)
{//Is this a program that may ask at all? Only what is in C:/System, with every source it includes: a program in
//ring 3 can't write there
  CCmpNote *n;
  if (w->shell || w->is_song || w->strange || StrNCmp(w->prog,"System-",7)) return FALSE;
  if (R3Has(w,"network") || R3Has(w,"parts") || !R3Has(w,"packets")) return FALSE;
  for (n=w->notes;n;n=n->next)
    if (!n->type && StrNICmp(n->name,"C:/System/",10)) return FALSE;
  return TRUE;
}

Bool R3CaptureAsk(CR3Win *w)
{//Asks the person. No comes first, so Enter and Space mean no
  U8 *name=R3Plain(w->prog,60),*st=name,*end;
  CDoc *doc;
  I64 res,t0;
  Bool again;
  while (StrOcc(st,'-')) st=StrFirstOcc(st,"-")+1;	//Without its folder
  if (end=StrLastOcc(st,".")) *end=0;
  do {
    doc=DocNew;
    doc->flags|=DOCF_ESC_CANCELS;
    StrCpy(doc->filename.name,"Permission");
    DocPrint(doc,"\n $$RED$$%s$$FG$$ wants to see\n $$RED$$everything that this computer sends and receives$$FG$$.\n\n"
	  " Passwords can be in it, where a connection\n isn't encrypted.\n\n",st);
    DocPrint(doc,"$$CM,2,1$$$$BT,\"No\",LE=0,RE=0$$");
    DocPrint(doc,"$$CM,6,0$$$$BT,\"Yes, until this window closes\",LE=1,RE=1$$\n\n");
    t0=cnts.jiffies;
    res=PopUpMenu(doc);
    DocDel(doc);
    again=res>0 && cnts.jiffies-t0<JIFFY_FREQ*7/10;	//That click was meant for something else
  } while (again);
  Free(name);
  return res==1;
}

U0 R3CaptureEnd()
{//What this task captured is wiped. Does nothing if another one captures
  Bool (*fm)(),(*fc)();
  if (Gs->num || !(fm=R3Fun("CapMine")) || !(fc=R3Fun("CapClear"))) return;
  if ((*fm)()) (*fc)();
}

I64 R3Capture(CR3Proc *p,I64 what,I64 num,I64 user)
{
  CR3Win *w=p->win;
  CCmpNote *need;
  CR3Frame *f;
  I64 *on,res=FALSE;
  I64 (*fl)();
  Bool (*fs)(Bool on,U8 *proto,U8 *host,I64 port);
  Bool (*fr)(I64 seq,CR3Frame *dst);
  if (Gs->num) return R3_ENOSYS;	//The network runs on processor 0
  if (!R3CaptureOk(w)) return R3_EACCES;
  if (!(fs=R3Fun("Capture")) || !(fl=R3Fun("CapLast")) || !(fr=R3Fun("CapRead"))) return R3_ENOSYS;
  need=R3Need(w,"packets");
  if (what==R3C_NET) {
    if (!(fl=R3Fun("NetIsUp"))) return FALSE;	//Not with &&: as a value, both sides run
    return (*fl)();
  }
  if (what==R3C_START && !need->okay) {
    if (Unattended("a look at the network's traffic") || w->noes>=R3_NOES_MAX || Fs!=sys_focus_task) return R3_EACCES;	//Nobody there to ask
    if (!R3CaptureAsk(w)) {
      w->noes++;
      return R3_EACCES;
    }
    need->okay=w->held=TRUE;	//In this run only. R3AllowPut isn't for this
  }
  if (!need->okay) {//Also if someone took a yes back in the Control Panel: asked anew
    R3CaptureEnd;
    return R3_EACCES;
  }
  switch (what) {
    case R3C_START:
      return (*fs)(TRUE,NULL,NULL,0);
    case R3C_STOP:
      return (*fs)(FALSE,NULL,NULL,0);
    case R3C_LAST:
      return (*fl)();
    case R3C_READ:
      R3Arm(p);
      if (!R3UserOk(p,user,sizeof(CR3Frame),TRUE)) return R3_EFAULT;
      f=CAlloc(sizeof(CR3Frame));
      if ((*fr)(num,f) && 0<f->size<=R3_FRAME_DATA) {
	MemSet(f->data+f->size,0,R3_FRAME_DATA-f->size);	//An older frame may have been longer
	R3Arm(p);
	MemCpy(user,f,sizeof(CR3Frame));
	res=TRUE;
      }
      MemSet(f,0,sizeof(CR3Frame));
      Free(f);
      return res;
  }
  return R3_ENOSYS;
}

public U0 PacketView(U8 *filename=NULL)
{//The Packet Viewer, in this window until it is closed. filename: a PCAP file to open. It is a program in ring 3:
//Network/PacketView.HC. Here is what its window needs from the system
  CDoc *doc,*put=DocPut,*display=DocDisplay,*border=Fs->border_doc;
  CCtrl *c;
  I64 i,max=-1,res;
  if (Gs->num) {
    "Run PacketView from a normal terminal.\n";
    return;
  }
  SettingsPush;
  doc=DocNew;			//What is in the window stays as it is
  doc->parent_doc=put;
  Fs->put_doc=Fs->display_doc=doc;
  Fs->border_doc=NULL;		//Else the status bar shows the document's line and column
  WinBorder(ON);
  for (i=0;i<WF_MAX_N;i++)
    if (wf_max_task[i]==Fs) max=i;
  if (max<0)			//Start maximised: the columns need the width
    WinFrameMax(Fs);
  Fs->title_src=TTS_LOCKED_CONST;
  StrCpy(Fs->task_title,"Packet Viewer");
  for (c=Fs->next_ctrl;c!=&Fs->next_ctrl;c=c->next)
    if (c->type==CTRLT_WIN_VSCROLL || c->type==CTRLT_WIN_HSCROLL) {//Its panes have their own
      c->flags&=~CTRLF_SHOW;
      c->wheel_chg=NULL;
    }
  res=R3App("::/System/Network/PacketView.HC",,,filename);
  if (-5<=res<0 && res!=R3_STOPPED)	//What was said about it is in the document that goes now
    PopUpOk("The Packet Viewer had to stop.\nThe log says more.\n\n");
  Refresh;
  Fs->put_doc=put;
  Fs->display_doc=display;
  Fs->border_doc=border;
  if (max<0)			//SettingsPop puts the size back: forget that it was maximised
    for (i=0;i<WF_MAX_N;i++)
      if (wf_max_task[i]==Fs) wf_max_task[i]=NULL;
  SettingsPop;
  DocDel(doc);
}
;
