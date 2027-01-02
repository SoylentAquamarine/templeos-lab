//WinTabs.HC - tabs in the title bar of the standard window. Part of WinMgr.HC.
//
//A tab is a whole window: a task of its own, with its own menus. The windows of one group share a
//place on the screen, and one of them shows. So a program that stops, or crashes, takes only its
//own tab with it, and any program can be in a tab without knowing.
//
//WinTabs() gives the current window tabs, with a + for another terminal. WinTabJoin() puts the
//current window beside another one.
//
//WinDock() attaches the current window to the left edge of another one, or below it. It has no
//tab: it moves, hides and closes with that window, whichever of its tabs shows.

#define WT_MAX		32	//Tabs, in all windows together
#define WT_W		140	//A tab's width at most; they get narrower to fit
#define WT_X		28	//The first one starts here, right of the menu button
#define WT_ADD_W	20	//The +

class CWinTab
{
  CTask	*task;
  I64	num,grp,		//task_num: the address may be used again by another task
	l,r,t,b;		//Where it was when it last showed
  F64	when;			//and when that was
  U8	*file;			//For Develop.HC: the file in it. In Adam's memory
  Bool	on,plus,		//Showing (or minimised); what its + does: WT_*
	dock,pad;		//Not a tab but attached: WD_*
  I32	size;			//of a dock: columns at the left, rows below
};
#define WD_TAB		0
#define WD_LEFT		1
#define WD_BELOW	2
#define WT_NO_ADD	0
#define WT_TERMINAL	1	//The + opens a terminal
#define WT_DEVELOP	2	//The + offers a new program, a file or a terminal
U0 (*wt_add_fp)(CTask *with)=NULL;	//Set by Develop.HC
U0 (*wt_keep_fp)(CDoc *doc,Bool closed)=NULL;	//The same: the editor opened or closed a file
Bool (*wt_run_fp)(U8 *file)=NULL;	//The same: F5 in the editor. FALSE: not its window
CWinTab wt[WT_MAX];
I64 wt_n=0,wt_grp=0;		//The array has no gaps: a tab's place is its order

I64 WTFind(CTask *task)
{//Its number in wt, or -1
  I64 i;
  for (i=0;i<wt_n;i++)
    if (wt[i].task==task && wt[i].num==task->task_num) return i;
  return -1;
}

Bool WTDevelop()
{//Is this task a tab of a development window?
  I64 i=WTFind(Fs);
  if (i>=0 && wt[i].plus==WT_DEVELOP) return TRUE;
  return FALSE;
}

public Bool WinDocked(CTask *task)
{//Attached to another window? Then the taskbar leaves it out.
  I64 i=WTFind(task);
  if (i<0 || !wt[i].dock) return FALSE;
  return TRUE;
}

I64 WTCount(I64 grp)
{
  I64 i,n=0;
  for (i=0;i<wt_n;i++)
    if (wt[i].grp==grp && !wt[i].dock) n++;
  return n;
}

I64 WTNth(I64 grp,I64 n)
{//The group's tab n, from the left. -1: none
  I64 i;
  for (i=0;i<wt_n;i++)
    if (wt[i].grp==grp && !wt[i].dock && !n--) return i;
  return -1;
}

I64 WTMain(I64 i)
{//The tab that shows in the window that i is a tab or a dock of. -1: none left
  I64 j,k=-1;
  if (i<0 || !wt[i].dock) return i;
  for (j=0;j<wt_n;j++)
    if (wt[j].grp==wt[i].grp && !wt[j].dock)
      if (k<0 || wt[j].on && !wt[k].on || wt[j].on==wt[k].on && wt[j].when>wt[k].when) k=j;
  return k;
}

I64 WTDockFind(I64 grp,I64 side,I64 not_i=-1)
{
  I64 j;
  for (j=0;j<wt_n;j++)
    if (j!=not_i && wt[j].grp==grp && wt[j].dock==side) return j;
  return -1;
}

U0 WTPlace(I64 i)
{//Remember where it is
  CTask *task=wt[i].task;
  wt[i].l=task->win_left;
  wt[i].r=task->win_right;
  wt[i].t=task->win_top;
  wt[i].b=task->win_bottom;
}

U0 WTShow(I64 i)
{//Show tab i, in the place of the one that shows now
  CTask *task;
  I64 j,k;
  if (0<=i<wt_n) i=WTMain(i);
  if (!(0<=i<wt_n)) return;
  task=wt[i].task;
  if (!TaskValidate(task)) return;
  for (j=0;j<wt_n;j++)
    if (j!=i && wt[j].grp==wt[i].grp && !wt[j].dock && wt[j].on) {
      wt[j].on=FALSE;
      if (TaskValidate(wt[j].task)) {
	WTPlace(j);
	LBtr(&wt[j].task->display_flags,DISPLAYf_SHOW);
      }
      for (k=0;k<WF_MAX_N;k++) {
	if (wf_max_task[k]==wt[j].task) wf_max_task[k]=task;	//Full size stays full size
	if (wf_min_task[k]==wt[j].task) wf_min_task[k]=NULL;
      }
      wt[i].l=wt[j].l;
      wt[i].r=wt[j].r;
      wt[i].t=wt[j].t;
      wt[i].b=wt[j].b;
    }
  WinHorz(wt[i].l,wt[i].r,task);
  WinVert(wt[i].t,wt[i].b,task);
  wt[i].on=TRUE;
  wt[i].when=tS;
  LBts(&task->display_flags,DISPLAYf_SHOW);
  WinToTop(task);
  LBts(&sys_semas[SEMA_UPDATE_WIN_Z_BUF],0);
}

U0 WTStep(I64 i,I64 step)
{//The tab beside tab i, around the ends
  I64 k=0,g=wt[i].grp,n=WTCount(g);
  i=WTMain(i);
  if (i<0) return;
  while (WTNth(g,k)!=i) k++;
  WTShow(WTNth(g,(k+step+n)%n));
}

Bool WTMinimised(CTask *task)
{
  I64 k;
  for (k=0;k<WF_MAX_N;k++)
    if (wf_min_task[k]==task) return TRUE;
  return FALSE;
}

U0 WTSet(CTask *task,I64 l,I64 r,I64 t,I64 b)
{
  if (task->win_left!=l || task->win_right!=r) WinHorz(l,r,task);
  if (task->win_top!=t || task->win_bottom!=b) WinVert(t,b,task);
}

U0 WTDocks(I64 i)
{//Put the docks of the window that tab i shows in at its edges, and make room for them on the screen
  I64 k,l,r,t,b,dl=WTDockFind(wt[i].grp,WD_LEFT),db=WTDockFind(wt[i].grp,WD_BELOW),wl=0,hb=0;
  CTask *task=wt[i].task;
  Bool shows,big=FALSE;
  if (dl<0 && db<0) return;
  shows=Bt(&task->display_flags,DISPLAYf_SHOW);
  if (shows) {
    if (dl>=0) wl=wt[dl].size+1+wf_rgt;	//With its frame
    if (db>=0) hb=wt[db].size+wf_top+wf_bot;
    wl=MinI64(wl,WinAreaRight-wf_rgt-20-WinAreaLeft-1);	//The window keeps 21 columns and 4 rows,
    hb=MinI64(hb,WinAreaBot-wf_bot-3-WinAreaTop-wf_top);	//else WinFrameDraw moves it back each time
    l=task->win_left;
    r=task->win_right;
    t=task->win_top;
    b=task->win_bottom;
    for (k=0;k<WF_MAX_N;k++)
      if (wf_max_task[k]==task) big=TRUE;
    if (big) {				//As WinFrameFill
      l=WinAreaLeft+1+wl;
      r=WinAreaRight-wf_rgt;
      t=WinAreaTop+wf_top;
      b=WinAreaBot-wf_bot-hb;
    } else {
      if (wl && l-1-wl<WinAreaLeft) l=WinAreaLeft+1+wl;
      if (r<l+20) {
	r=MaxI64(WinAreaLeft+21+wl,MinI64(l+20,WinAreaRight-wf_rgt));
	l=r-20;
      }
      if (hb && b+wf_bot+hb>WinAreaBot) b=WinAreaBot-wf_bot-hb;
      if (b<t+3) {
	b=MinI64(t+3,WinAreaBot-wf_bot-hb);
	t=b-3;
      }
    }
    WTSet(task,l,r,t,b);
    if (db>=0) WTSet(wt[db].task,l,r,b+wf_bot+1+wf_top,b+hb);
    if (dl>=0) WTSet(wt[dl].task,l-1-wl,l-2-wf_rgt,t,b+hb);
  }
  for (k=0;k<wt_n;k++)
    if (wt[k].grp==wt[i].grp && wt[k].dock && TaskValidate(wt[k].task) &&
	  shows!=Bt(&wt[k].task->display_flags,DISPLAYf_SHOW)) {
      LBEqu(&wt[k].task->display_flags,DISPLAYf_SHOW,shows);
      LBts(&sys_semas[SEMA_UPDATE_WIN_Z_BUF],0);
    }
}

U0 WTRoom(I64 grp,I64 side,I64 size)
{//The window gives up room to a dock, or gets it back: size<0
  I64 i,k;
  CTask *task;
  for (i=0;i<wt_n;i++)
    if (wt[i].grp==grp && !wt[i].dock && wt[i].on && TaskValidate(task=wt[i].task)) {
      for (k=0;k<WF_MAX_N;k++)
	if (wf_max_task[k]==task) return;	//WTDocks does it
      if (side==WD_LEFT) WinHorz(task->win_left+size+(1+wf_rgt)*SignI64(size),task->win_right,task);
      else WinVert(task->win_top,task->win_bottom-size-(wf_top+wf_bot)*SignI64(size),task);
    }
}

U0 WTSized(I64 i,I64 dw,I64 dh)
{//Tab or dock i was dragged that much larger: the edge between a window and its dock moves
  I64 j;
  if (wt[i].dock==WD_LEFT) wt[i].size=ClampI64(wt[i].size+dw,10,50);
  else if (wt[i].dock==WD_BELOW) wt[i].size=ClampI64(wt[i].size+dh,3,40);
  else if (dh && (j=WTDockFind(wt[i].grp,WD_BELOW))>=0) wt[j].size=ClampI64(wt[j].size-dh,3,40);
  j=WTMain(i);
  if (wt[i].dock==WD_LEFT && j>=0 && dw)
    WinHorz(wt[j].task->win_left+dw,wt[j].task->win_right,wt[j].task);
  if (j>=0) WTDocks(j);
}

CTask *wt_front=NULL;

U0 WTRaise()
{//The window or a dock came to the front: the others with it
  CTask *front=sys_focus_task;
  I64 i,j;
  if (front==wt_front) return;
  wt_front=front;
  i=WTFind(front);
  if (i<0) return;
  if (WTDockFind(wt[i].grp,WD_LEFT)<0 && WTDockFind(wt[i].grp,WD_BELOW)<0) return;
  for (j=0;j<wt_n;j++)
    if (j!=i && wt[j].grp==wt[i].grp && TaskValidate(wt[j].task) &&
	  Bt(&wt[j].task->display_flags,DISPLAYf_SHOW))
      WinToTop(wt[j].task,FALSE);
  WinToTop(front);
}

U0 WTTick()
{//Once for each picture, in the window manager. A tab whose task is gone leaves; if it showed, the
//one used before it takes its place.
  I64 i=0,j,k,old_flags;
  CWinTab gone;
  Bool live,shows;
  while (i<wt_n) {
    live=FALSE;
    if (TaskValidate(wt[i].task))
      if (wt[i].task->task_num==wt[i].num) live=TRUE;
    if (live && wt[i].dock) {
      if (WTMain(i)<0) TaskMsg(wt[i].task,0,MSG_KEY_DOWN,CH_SHIFT_ESC,0,0); //Its window is gone
      else if (wt[i].task->draw_it && wt[i].dock==WD_BELOW) {	//It draws: a tab has more room
	k=wt[i].size;
	wt[i].dock=WD_TAB;
	if (WTDockFind(wt[i].grp,WD_BELOW)<0) WTRoom(wt[i].grp,WD_BELOW,-k);
	WTShow(i);
      }
      i++;
    } else if (live) {
      shows=Bt(&wt[i].task->display_flags,DISPLAYf_SHOW);
      if (shows && !wt[i].on) WTShow(i);	//Something else brought it up
      else if (shows) WTPlace(i);
      else if (wt[i].on && !WTMinimised(wt[i].task)) wt[i].on=FALSE;
      i++;
    } else {
      MemCpy(&gone,&wt[i],sizeof(CWinTab));
      old_flags=GetRFlags;
      CLI
      for (j=i;j<wt_n-1;j++)
	MemCpy(&wt[j],&wt[j+1],sizeof(CWinTab));
      wt_n--;
      SetRFlags(old_flags);
      Free(gone.file);
      if (gone.dock) {
	if (WTDockFind(gone.grp,gone.dock)<0) WTRoom(gone.grp,gone.dock,-gone.size);
      } else if (gone.on) {
	k=-1;
	for (j=0;j<wt_n;j++)
	  if (wt[j].grp==gone.grp && !wt[j].dock && (k<0 || wt[j].when>wt[k].when)) k=j;
	if (k>=0) {
	  wt[k].l=gone.l;
	  wt[k].r=gone.r;
	  wt[k].t=gone.t;
	  wt[k].b=gone.b;
	  WTShow(k);
	}
      }
    }
  }
  for (i=0;i<wt_n;i++)
    if (!wt[i].dock && wt[i].on && TaskValidate(wt[i].task)) WTDocks(i);
  WTRaise;
}

Bool WTAdd(CTask *task,I64 grp,I64 plus,I64 dock=WD_TAB,I64 size=0)
{
  CWinTab *w;
  I64 old_flags=GetRFlags;
  Bool res=FALSE;
  CLI
  if (wt_n<WT_MAX && WTFind(task)<0) {
    w=&wt[wt_n];
    MemSet(w,0,sizeof(CWinTab));
    w->task=task;
    w->num=task->task_num;
    w->grp=grp;
    w->plus=plus;
    w->dock=dock;
    w->size=size;
    w->when=tS;
    WTPlace(wt_n++);
    res=TRUE;
  }
  SetRFlags(old_flags);
  return res;
}

public Bool WinTabs(I64 kind=WT_TERMINAL)
{//The current window gets tabs: itself, and a + for more. kind: WT_*
  if (!WTAdd(Fs,++wt_grp,kind)) return FALSE;
  wt[WTFind(Fs)].on=TRUE;
  return TRUE;
}

public Bool WinTabJoin(CTask *with)
{//The current window becomes a tab in the window of task "with", and shows.
  I64 i;
  if (!TaskValidate(with) || with==Fs) return FALSE;
  i=WTFind(with);
  if (i<0) {			//It had none
    if (!WTAdd(with,++wt_grp,WT_NO_ADD)) return FALSE;
    i=WTFind(with);
    wt[i].on=TRUE;
  }
  if (!WTAdd(Fs,wt[i].grp,wt[i].plus)) return FALSE;
  WTShow(WTFind(Fs));
  return TRUE;
}

public Bool WinDock(CTask *with,I64 side,I64 size)
{//The current window is attached to the window of task "with": WD_LEFT, size columns wide, or
//WD_BELOW, size rows high.
  I64 i;
  Bool room;
  if (!TaskValidate(with) || with==Fs || (i=WTFind(with))<0) return FALSE;
  room=WTDockFind(wt[i].grp,side)<0;	//Else it takes the place of the one that is there
  if (!WTAdd(Fs,wt[i].grp,wt[i].plus,side,size)) return FALSE;
  if (room) WTRoom(wt[i].grp,side,size);
  return TRUE;
}

U0 WTNew(CTask *with)
{//A task of its own: the window manager can't wait. Another terminal, in the same folder.
  U8 *look=WinNewLook,*dir=NULL;
  try {
    if (TaskValidate(with) && with->cur_dir && with->cur_dv)
      dir=MStrPrint("%C:%s",Drv2Let(with->cur_dv),with->cur_dir);
    else
      dir=StrNew("::/Home");
    User("WinBorder(ON);WinTitle(\"Calico C Shell\");%sWinTabJoin(0x%X);DocClear;Cd(\"%$$Q\");TermStart;\n",look,with,dir);
  } catch
    Fs->catch_except=TRUE;
  Free(dir);
  Free(look);
}

CTask *wt_asked=NULL;	//The last one asked to end
I64 wt_asked_num=0,wt_asked_at=0;
Bool WTDeaf(CTask *task)
{//Asked to end two seconds ago or more, and it hasn't looked yet: it doesn't read keys
  CJob *j,*j0=&task->srv_ctrl.next_waiting;
  Bool res=FALSE;
  if (task!=wt_asked || task->task_num!=wt_asked_num || task->popup_task ||
	cnts.jiffies<wt_asked_at+2*JIFFY_FREQ)
    return FALSE;
  PUSHFD
  CLI
  while (LBts(&task->srv_ctrl.flags,JOBCf_LOCKED))
    PAUSE
  for (j=j0->next;j!=j0;j=j->next)
    if (j->job_code==JOBT_MSG && j->msg_code==MSG_KEY_DOWN && j->aux1==CH_SHIFT_ESC)
      res=TRUE;
  LBtr(&task->srv_ctrl.flags,JOBCf_LOCKED);
  POPFD
  return res;
}

U0 WTClose(CTask *task)
{//Ask it to end, as its close button would. Asked again, a program that never looks is ended.
  I64 i=WTFind(task);
  if (!TaskValidate(task)) return;
  if (i>=0 && wt[i].file && *wt[i].file=='*')	//A program being tried: it may never look at a key
    Kill(task,FALSE);
  else if (WTDeaf(task))
    Kill(task,FALSE);
  else if (DocPut(task)) {
    TaskMsg(task,0,MSG_KEY_DOWN,CH_SHIFT_ESC,0,0);
    if (task!=wt_asked || task->task_num!=wt_asked_num) {
      wt_asked=task;
      wt_asked_num=task->task_num;
      wt_asked_at=cnts.jiffies;
    }
  }
  else
    Kill(task,FALSE);
}

I64 WTWidth(I64 i,I64 w)
{//Of one tab, in a frame w wide
  return MinI64(WT_W,(w-WT_X-WF_BTNS_W-WT_ADD_W-24)/WTCount(wt[i].grp));
}

Bool WTShown(I64 i)
{//Are there tabs to draw?
  if (i<0 || wt[i].dock) return FALSE;
  if (wt[i].plus) return TRUE;
  return WTCount(wt[i].grp)>1;
}

U0 WTDraw(CDC *dc,I64 i,I64 w,I64 text,I64 back)
{//The tabs, in place of the title. Tab i shows.
  I64 k,j,x,tw=WTWidth(i,w),n=WTCount(wt[i].grp),c,room;
  U8 st[STR_LEN];
  for (k=0;k<n;k++) {
    j=WTNth(wt[i].grp,k);
    x=WT_X+k*tw;
    room=tw-12;
    if (j==i) {
      WFBox(dc,x,3,tw-2,WF_TITLE_H-5,TH_BUTTON);
      WFBox(dc,x,3,tw-2,1,TH_LIGHT);
      WFBox(dc,x,3,1,WF_TITLE_H-5,TH_LIGHT);
      WFBox(dc,x+tw-3,4,1,WF_TITLE_H-6,TH_SHADOW);
      c=TH_BUTTON_TEXT;
      if (tw>=56) {			//Its x
	room-=14;
	dc->color=ThC(TH_BUTTON_TEXT);
	GrLine(dc,x+tw-15,WF_TITLE_Y+4,x+tw-8,WF_TITLE_Y+11);
	GrLine(dc,x+tw-8,WF_TITLE_Y+4,x+tw-15,WF_TITLE_Y+11);
      }
    } else {
      WFBox(dc,x,5,tw-2,WF_TITLE_H-7,back);
      WFBox(dc,x+tw-3,8,1,WF_TITLE_H-15,text);
      c=text;
    }
    if (TaskValidate(wt[j].task) && room>8) {
      MemCpy(st,wt[j].task->task_title,STR_LEN);
      st[STR_LEN-1]=0;
      st[GrSmoothFit(st,room)]=0;
      GrSmooth(dc,x+6,WF_TITLE_Y,st,c);
    }
  }
  if (wt[i].plus) {
    x=WT_X+n*tw+4;
    WFBox(dc,x+2,WF_TITLE_Y+7,10,2,text);
    WFBox(dc,x+6,WF_TITLE_Y+3,2,10,text);
  }
}

I64 WTHit(I64 i,I64 x,I64 w)
{//What is at x in the title bar: WFH_TAB and up, WFH_TAB_X, WFH_TAB_ADD, or WFH_TITLE
  I64 k,tw=WTWidth(i,w),n=WTCount(wt[i].grp);
  if (x<WT_X || tw<1) return WFH_TITLE;
  k=(x-WT_X)/tw;
  if (k<n) {
    if (WTNth(wt[i].grp,k)==i && tw>=56 && x>=WT_X+(k+1)*tw-18) return WFH_TAB_X;
    return WFH_TAB+k;
  }
  if (wt[i].plus && x<WT_X+n*tw+WT_ADD_W) return WFH_TAB_ADD;
  return WFH_TITLE;
}

Bool WTKey(I64 sc)
{//Ctrl+Tab: the next tab; with Shift the one before. The key isn't passed on.
  I64 i,step=1;
  if (sc.u8[0]!=SC_TAB || !(sc&SCF_CTRL) || sc&SCF_ALT || !TaskValidate(sys_focus_task)) return FALSE;
  i=WTFind(sys_focus_task);
  if (i<0) return FALSE;
  if (WTCount(wt[i].grp)<2) return FALSE;
  if (sc&SCF_SHIFT) step=-1;
  if (!(sc&SCF_KEY_UP)) WTStep(i,step);
  return TRUE;
}
