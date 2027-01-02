#help_index "Windows;Task/Delay"

public U0 Refresh(I64 cnt=1,Bool force=FALSE)
{//Wait for 30fps WinMgr to start & finish scrn refresh.
  //0,FALSE Cnt Sync to WinMgr.
  //0,TRUE  Pump Msgs.
  //1 Cnt Wait and Pump Msgs.
  //2 Cnt Make Sure to do a Full Refresh
  //and Set Cur Pos.
  Bool	old_full_refresh,
	old_idle=LBts(&Fs->task_flags,TASKf_IDLE);
  CDoc *old_doc=DocPut;
  I64 update_cnt;
  if (!cnt&&force)
    LBts(&sys_semas[SEMA_JUST_PUMP_MSGS],0);
  while (Bt(&sys_semas[SEMA_REFRESH_IN_PROGRESS],0)) {
    if (force && sys_winmgr_task)
      sys_winmgr_task->wake_jiffy=cnts.jiffies;
    Yield;
  }
  if (cnt>1 && old_doc)
    old_full_refresh=LBts(&old_doc->flags,DOCf_DO_FULL_REFRESH);
  update_cnt=winmgr.updates+cnt;
  while (winmgr.updates<update_cnt) {
    if (force && sys_winmgr_task)
      sys_winmgr_task->wake_jiffy=cnts.jiffies;
    Sleep(1);
  }
  if (old_doc)
    LBEqu(&old_doc->flags,DOCf_DO_FULL_REFRESH,old_full_refresh);
  LBEqu(&Fs->task_flags,TASKf_IDLE,old_idle);
}

#help_index "Windows"

I64 WinQueIPMsgs(Bool que)
{
  static CD3I64 single_ms={0,0,0};
  F64 time=tS;
  I64 msg_code=0,arg1,arg2,single_arg1,single_arg2;
  CTask *task_focus=sys_focus_task;

  if (task_focus && !winmgr.grab_scroll) {
    arg1=ms.pos.x-task_focus->pix_left-task_focus->scroll_x;
    arg2=ms.pos.y-task_focus->pix_top-task_focus->scroll_y;
    single_arg1=single_ms.x-task_focus->pix_left-task_focus->scroll_x;
    single_arg2=single_ms.y-task_focus->pix_top-task_focus->scroll_y;
    if (old_ms.presnap.x!=ms.presnap.x || old_ms.presnap.y!=ms.presnap.y) {
      if (que)
	TaskMsg(task_focus,0,
	      MSG_MS_MOVE,arg1,arg2,0);
      msg_code=MSG_MS_MOVE;
    }
//TODO que msg for ms.pos.z?
    if (ms.left_dbl_time) {
      if (time>ms.left_dbl_time) {
	if (ms.left_dbl) {
	  if (!ms.left_down_sent) {
	    if (que)
	      TaskMsg(task_focus,0,
		    MSG_MS_L_D_DOWN,arg1,arg2,0);
	    ms.left_down_sent=TRUE;
	    msg_code=MSG_MS_L_D_DOWN;
	  }
	  if (!ms.lb) {
	    if (que)
	      TaskMsg(task_focus,0,
		    MSG_MS_L_D_UP,arg1,arg2,0);
	    ms.left_dbl_time=0;
	    msg_code=MSG_MS_L_D_UP;
	  }
	} else {
	  if (!ms.left_down_sent) {
	    if (que)
	      TaskMsg(task_focus,0,
		    MSG_MS_L_DOWN,single_arg1,single_arg2,0);
	    ms.left_down_sent=TRUE;
	    msg_code=MSG_MS_L_DOWN;
	  }
	  if (!ms.lb) {
	    if (que)
	      TaskMsg(task_focus,0,
		    MSG_MS_L_UP,arg1,arg2,0);
	    ms.left_dbl_time=0;
	    msg_code=MSG_MS_L_UP;
	  }
	}
      } else {
	if (ms.lb && !ms_last.lb) {
	  ms.left_dbl_time=time;
	  ms.left_dbl=TRUE;
	}
      }
    } else {
      if (TaskValidate(task_focus) &&
	    Bt(&task_focus->win_inhibit,WIf_FOCUS_TASK_MS_L_D)) {
	if (ms.lb  && !ms_last.lb) {
	  if (que)
	    TaskMsg(task_focus,0,
		  MSG_MS_L_DOWN,arg1,arg2,0);
	  msg_code=MSG_MS_L_DOWN;
	} else if (!ms.lb && ms_last.lb) {
	  if (que)
	    TaskMsg(task_focus,0,
		  MSG_MS_L_UP,arg1,arg2,0);
	  msg_code=MSG_MS_L_UP;
	}
      } else {
	if (ms.lb  && !ms_last.lb) {
	  ms.left_dbl=FALSE;
	  ms.left_down_sent=FALSE;
	  ms.left_dbl_time=time+ms.dbl_time;
	  single_ms.x=ms.pos.x;
	  single_ms.y=ms.pos.y;
	}
      }
    }

    if (ms.right_dbl_time) {
      if (time>ms.right_dbl_time) {
	if (ms.right_dbl) {
	  if (!ms.right_down_sent) {
	    if (que)
	      TaskMsg(task_focus,0,
		    MSG_MS_R_D_DOWN,arg1,arg2,0);
	    ms.right_down_sent=TRUE;
	    msg_code=MSG_MS_R_D_DOWN;
	  }
	  if (!ms.rb) {
	    if (que)
	      TaskMsg(task_focus,0,
		    MSG_MS_R_D_UP,arg1,arg2,0);
	    ms.right_dbl_time=0;
	    msg_code=MSG_MS_R_D_UP;
	  }
	} else {
	  if (!ms.right_down_sent) {
	    if (que)
	      TaskMsg(task_focus,0,
		    MSG_MS_R_DOWN,single_arg1,single_arg2,0);
	    ms.right_down_sent=TRUE;
	    msg_code=MSG_MS_R_DOWN;
	  }
	  if (!ms.rb) {
	    if (que)
	      TaskMsg(task_focus,0,
		    MSG_MS_R_UP,arg1,arg2,0);
	    ms.right_dbl_time=0;
	    msg_code=MSG_MS_R_UP;
	  }
	}
      } else {
	if (ms.rb && !ms_last.rb) {
	  ms.right_dbl_time=time;
	  ms.right_dbl=TRUE;
	}
      }
    } else {
      if (TaskValidate(task_focus) &&
	    Bt(&task_focus->win_inhibit,WIf_FOCUS_TASK_MS_R_D)) {
	if (ms.rb  && !ms_last.rb) {
	  if (que)
	    TaskMsg(task_focus,0,
		  MSG_MS_R_DOWN,arg1,arg2,0);
	  msg_code=MSG_MS_R_DOWN;
	} else if (!ms.rb && ms_last.rb) {
	  if (que)
	    TaskMsg(task_focus,0,
		  MSG_MS_R_UP,arg1,arg2,0);
	  msg_code=MSG_MS_R_UP;
	}
      } else {
	if (ms.rb  && !ms_last.rb) {
	  ms.right_dbl=FALSE;
	  ms.right_down_sent=FALSE;
	  ms.right_dbl_time=time+ms.dbl_time;
	  single_ms.x=ms.pos.x;
	  single_ms.y=ms.pos.y;
	}
      }
    }

    MemCpy(&ms_last,&ms,sizeof(CMsStateGlbls));
    MemCpy(&old_ms,&ms,sizeof(CMsStateGlbls));
  }
  return msg_code;
}

U0 WinCalcIdles()
{
  F64 calc_idle_time;
  I64 i,k,total_jiffies,total_jiffies_delta,idle_pt_hits[MP_PROCESSORS_NUM];
  CCPU *c;
  CWinMgrTimingGlbls *t=winmgr.t;

  if ((t->calc_idle_delta_time=
	(calc_idle_time=tS)-t->last_calc_idle_time)>.25) {
    PUSHFD
    CLI
    total_jiffies=cpu_structs[0].total_jiffies;
    for (i=0;i<mp_cnt;i++)
      idle_pt_hits[i]=cpu_structs[i].idle_pt_hits;
    POPFD

    total_jiffies_delta=total_jiffies-t->last_total_jiffies;
    for (i=0;i<mp_cnt;i++) {
      c=&cpu_structs[i];
      if (total_jiffies_delta && (k=idle_pt_hits[i]-t->last_idle_pt_hits[i])>=0)
	c->idle_factor=Clamp(ToF64(k)/total_jiffies_delta,0.01,0.99);
      else
	c->idle_factor=0.01;
      t->last_idle_pt_hits[i]=idle_pt_hits[i];
    }
    t->last_total_jiffies=total_jiffies;
    t->last_calc_idle_time=calc_idle_time;
    t->calc_idle_cnt++;
  }
}

extern Bool WFHelpKey(I64 sc);
extern Bool WTKey(I64 sc);
I64 wm_hold_none=0,*wm_hold=&wm_hold_none;	//The kernel's sys_key_hold. The seed kernel has none
CHashExport *wm_hold_sym=HashFind("sys_key_hold",adam_task->hash_table,HTT_EXPORT_SYS_SYM);;
if (wm_hold_sym) wm_hold=wm_hold_sym->val;;
U0 WinKeys()
{//Route each event in order. A GUI release can change who gets the next key.
  I64 sc,code;
  Bool top,done;	//No continue: the compiler that starts a build is older than that
  while (FifoI64Rem(kbd.scan_code_fifo,&sc)) {
    top=done=FALSE;
    if (wmTopKeys && TaskValidate(wmTopTask)) {
      top=(*wmTopKeys)(sc&SCF_GUI_TAP!=0);
      if (sc.u8[0]==SC_GUI) done=TRUE;
      //Space alone is also a Start shortcut on the desktop.
      if (sc&SCF_GUI_HELD && (top || sys_focus_task==wmTopTask) &&
          ScanCode2Char(sc)==CH_SPACE) done=TRUE;
    }
    sc&=~(SCF_GUI_TAP|SCF_GUI_HELD);
    if (done)
      top=FALSE;
    else if (top) {
      if (!(sc&SCF_KEY_UP))
        TaskMsg(wmTopTask,0,MSG_KEY_DOWN,ScanCode2Char(sc),sc,0);
    } else if (*wm_hold==1 || !WFHelpKey(sc) && !WTKey(sc)) {
      code=MSG_KEY_DOWN;
      if (sc&SCF_KEY_UP) code=MSG_KEY_UP;
      if (sys_focus_task)
	TaskMsg(sys_focus_task,0,code,ScanCode2Char(sc),sc,0);
    }
  }
}

I64 WinMgrSleep(Bool flush_msgs=FALSE)
{
  I64 timeout_val,msg_code=0;
  CCtrl *c;
  Bool que;
  F64 t,t_delta;
  U8 *st;
  CDC *diff;
  CDate cdt;

  TimeCal;
  if ((t_delta=(t=tS)-winmgr.last_refresh_tS)>0.01)
    winmgr.fps=Max(1.0/t_delta,1);
  else
    winmgr.fps=99;
  winmgr.last_refresh_tS=t;
  WinCalcIdles;

  if (flush_msgs) {
    if (!wmCtxOpen) FifoI64Flush(kbd.scan_code_fifo);
  } else if (TaskValidate(sys_focus_task)) {
    WinKeys;

    que=!WinTopAt(ms.pos.x,ms.pos.y);
    if (TaskValidate(sys_focus_task) &&
	  !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_CTRLS)) {
      c=sys_focus_task->next_ctrl;
      while (c!=&sys_focus_task->next_ctrl) {
	if (CtrlInside(c,ms.pos.x,ms.pos.y)) {
	  que=FALSE;
	  break;
	}
	c=c->next;
      }
    }
    msg_code=WinQueIPMsgs(que);
  } else {
    WinRefocus(sys_focus_task);
    if (!TaskValidate(sys_focus_task))
      FifoI64Flush(kbd.scan_code_fifo);
  }
  if (sys_focus_task)
    LBtr(&sys_focus_task->task_flags,TASKf_HAS_SONG);
  WinMsUpdate;

  if (!LBtr(&sys_semas[SEMA_JUST_PUMP_MSGS],0)) {
    t=tS+WINMGR_PERIOD/8;
    while (winmgr.ideal_refresh_tS<t)
      winmgr.ideal_refresh_tS+=WINMGR_PERIOD;
    timeout_val=cnts.jiffies+(winmgr.ideal_refresh_tS-tS)*JIFFY_FREQ;
    LBts(&sys_semas[SEMA_REFRESH_IN_PROGRESS],0);
    GrUpdateScrn;
    LBtr(&sys_semas[SEMA_REFRESH_IN_PROGRESS],0);
    if (scrncast.record  && !scrncast.just_audio) {
      cdt=scrncast.t0_now(I64)+ToI64(CDATE_FREQ*(tS-scrncast.t0_tS));
      if (!scrncast.dc) {
	scrncast.dc=DCCopy(scrncast.dc2_alias);
	scrncast.dc->cdt=cdt;
	st=MStrPrint(scrncast.print_fmt,cdt);
	GRWrite(st,scrncast.dc);
	Free(st);
      } else if (MemCmp(scrncast.dc->body,
	    scrncast.dc2_alias->body,MSize(scrncast.dc2_alias->body))) {
	diff=DCDiff(scrncast.dc,scrncast.dc2_alias);
	diff->cdt=cdt;
	st=MStrPrint(scrncast.print_fmt,cdt);
	GRWrite(st,diff);
	Free(st);
	DCDel(diff);
	Free(scrncast.dc->body);
	scrncast.dc->body=MAllocIdent(scrncast.dc2_alias->body);
      }
    } else if (scrncast.dc) {
      DCDel(scrncast.dc); //TODO: $LK,"MemRep",A="MN:MemRep"$ can crash.
      scrncast.dc=NULL;
    }
    if (sys_focus_task && !Bt(&sys_focus_task->task_flags,TASKf_HAS_SONG)) {
      Free(music.cur_song);
      music.cur_song=NULL;
    }
    if (music.song_new && music.cur_song_task) {
      Kill(music.cur_song_task);
      music.cur_song_task=NULL;
    }
    music.song_new=FALSE;
    if (music.cur_song) {
      if (!music.cur_song_task)
	music.cur_song_task=Spawn(&CurSongTask,NULL,"Song");
    } else if (music.cur_song_task) {
      Kill(music.cur_song_task);
      music.cur_song_task=NULL;
    }
    winmgr.updates++;
    if (ms_hard.install_attempts) //Don't call before boot mouse install attempt
      KbdMsHndlr(FALSE,TRUE);
    WinPtrSleep(timeout_val);
  }
  return msg_code;
}

CDoc *WinCursorPosSet(CTask *task,I64 msx,I64 msy,Bool set_cursor=TRUE)
{
  CDoc *res=NULL;
  Bool unlock;
  I64 x0,y0;
  if (!task) task=Fs;
  if (WinInside(msx,msy,task)) {
    if ((res=DocDisplay(task)) && res->flags&DOCF_DONT_SHOW)
      res=NULL;
    else if (set_cursor) {
      unlock=DocLock(res);
      if (res->doc_signature!=DOC_SIGNATURE_VAL)
	res=NULL;
      else {
	x0=res->line_start_col;
	y0=res->top_line_num;
	DocRecalc(res,RECALCF_HAS_CURSOR);
	//A pixel just left of the text belongs to the preceding column.
	res->x=((msx-task->pix_left-task->scroll_x)>>3)+x0;
	res->y=(msy-task->pix_top -task->scroll_y)/WinRowHeight(task)+y0;
	DocRecalc(res,RECALCt_FIND_CURSOR);
	task->scroll_x=0;
	task->scroll_y=0;
	task->scroll_z=0;
	if (unlock)
	  DocUnlock(res);
      }
    }
    WinToTop(task);
  }
  return res;
}

I64 wf_h;
//CalicOS standard window frame (ROADMAP item 10). Every window with a border gets, in place of
//CalicOS's one-row text border: a title bar with a menu button and minimise, maximise and
//close buttons, a menu row (File, Tools, Help) and a status bar. The window's own text area and
//everything in it are untouched: the frame only uses rows outside it (wf_top above, wf_bot
//below, which WinZBufFill gives to the window) and is drawn before the window's controls, so
//scroll bars and the like stay on top and keep working. What CalicOS writes into the border
//rows (the document's name, Line and Col) is read back from the text layer and shown in the
//status bar, so nothing it reported is lost.

#define WFH_NONE	0
#define WFH_SYS		1	//the menu button left of the title: what CalicOS's MENU did
#define WFH_TITLE	2
#define WFH_MIN		3
#define WFH_MAX		4
#define WFH_CLOSE	5
#define WFH_SCROLL	8	//the scroll bar beside its slider: the arrows, or a page
#define WFH_LEFT	9
#define WFH_RIGHT	10
#define WFH_BOTTOM	11
#define WFH_SIZE	12
#define WFH_MENU	16	//and up: the names in the menu row, from the left
#define WFH_TAB		64	//and up: the tabs, see WinTabs.HC
#define WFH_TAB_X	120
#define WFH_TAB_ADD	121

#define WF_MAX_N	16
//Every height comes from the letters' and some room (Steve, 31 Dec 2026)
#define WF_LETTER	16	//GrSmooth's letters, from top to bottom
#define WF_TITLE_H	(WF_LETTER+11)	//title bar, pixels from the frame's top; the menu row is below it
#define WF_TITLE_Y	(3+(WF_TITLE_H-5-WF_LETTER)/2)	//its letters
#define WF_MENU_H	(WF_LETTER+4)	//a name in the menu row, lit while its menu is open
#define WF_BTN_W	21	//minimise, maximise and close buttons
#define WF_BTN_H	(WF_LETTER+1)
#define WF_BTN_Y	(3+(WF_TITLE_H-5-WF_BTN_H)/2)
#define WF_BTN_STEP	23
#define WF_BTNS_W	(3*WF_BTN_STEP)
CTask *wf_max_task[WF_MAX_N];	//maximised windows and where they were before
I64 wf_max_l[WF_MAX_N],wf_max_r[WF_MAX_N],wf_max_t[WF_MAX_N],wf_max_b[WF_MAX_N];

CTask *wf_dbl_task=NULL;	//last title bar press, for double-clicks
F64 wf_dbl_t=0;
CTask *wf_min_task[WF_MAX_N];	//minimised windows, for the desktop's taskbar
U0 (*wf_scroll_init_fp)(CTask *task)=NULL;	//WinScrollsInit, set by Adam/Ctrls/CtrlsA.HC
U0 (*wf_options_fp)(U8 *data)=NULL;	//Tools > colours, set by Settings/WinOptions.HC
I64 wf_options_what=0;	//WFO_*: what was chosen there
#define WFO_BACK	0
#define WFO_TEXT	1
#define WFO_STANDARD	2
#define WFO_TALL	3
#define WFO_KEEP	4
#define WFO_LIGHT	5	//Light letters, in every window
Bool wf_light=FALSE;
//How new terminals and help pages look. Saved with Tools > Use for New Windows.
I64 wf_new_attr=WHITE<<4|BLUE;	//Background and text colour
Bool wf_new_tall=TRUE;		//Larger text, see WinTall

U8 *WinNewLook()
{//Calico C text that gives the task running it that look, for User(). Free it.
  if (wf_new_tall)
    return MStrPrint("Fs->text_attr=%d;LBts(&Fs->display_flags,DISPLAYf_TALL_TEXT);",wf_new_attr);
  return MStrPrint("Fs->text_attr=%d;",wf_new_attr);
}

//Help pages of running programs, for the Help menu (see ProgHelp)
#define WF_HELP_N	32
CTask *wf_help_task[WF_HELP_N];
I64 wf_help_num[WF_HELP_N];
U8 *wf_help_file[WF_HELP_N];

U8 *WFHelpFile(CTask *task)
{//task's own help page, or NULL
  I64 i;
  for (i=0;i<WF_HELP_N;i++)
    if (wf_help_task[i]==task && wf_help_num[i]==task->task_num)
      return wf_help_file[i];
  return NULL;
}

public U0 ProgHelp(U8 *filename=NULL)
{//A program names its help page: Help on This Program, in its window's Help menu.
//Without a name: the program ends. Usually both in its Run.HC, around the program.
  I64 i,f=-1;
  U8 *st;
  for (i=WF_HELP_N-1;i>=0;i--)
    if (!wf_help_task[i] || wf_help_task[i]==Fs || !TaskValidate(wf_help_task[i]) ||
	  wf_help_task[i]->task_num!=wf_help_num[i]) {
      if (f<0 || wf_help_task[f]!=Fs) f=i;
    }
  if (f<0) return;
  wf_help_task[f]=NULL;
  Free(wf_help_file[f]);
  wf_help_file[f]=NULL;
  if (filename) {
    st=FileNameAbs(filename);
    wf_help_file[f]=AStrNew(st);
    Free(st);
    wf_help_num[f]=Fs->task_num;
    wf_help_task[f]=Fs;
  }
}

public U0 WinSize(I64 l,I64 r,I64 t,I64 b)
{//Place and size of a new window, given for a screen of 640x480. On a larger screen it grows
//along, up to 113 letters wide and 80 rows high: longer lines are hard to read.
  I64 w=r-l,h=b-t,bottom=WinAreaBot-wf_bot;
  w=MaxI64(w,MinI64(w*TEXT_COLS/80,112));
  h=MaxI64(h,MinI64(h*TEXT_ROWS/60,80));
  l+=WinAreaLeft;
  t+=WinAreaTop;
  if (l+w>WinAreaRight-1-wf_rgt) l=MaxI64(WinAreaLeft+1,WinAreaRight-1-wf_rgt-w);
  if (t+h>bottom) t=MaxI64(WinAreaTop+wf_top,bottom-h);
  WinHorz(l,MinI64(l+w,WinAreaRight-wf_rgt));
  WinVert(t,MinI64(t+h,bottom));
}

public U0 WinTallNew()
{//The current window gets the larger letters, if new windows have them (Tools > Larger Text), and
//the theme's colours.
  if (wf_new_tall)
    LBts(&Fs->display_flags,DISPLAYf_TALL_TEXT);
  if (Fs->text_attr==WHITE<<4|BLUE)	//Not given its own colours
    Fs->text_attr=th_attr;
}

public U0 WinTitle(U8 *st)
{//Give the current window a fixed title, instead of the command it runs.
  I64 n=MinI64(StrLen(st),STR_LEN-1);
  Fs->title_src=TTS_LOCKED_CONST;
  MemCpy(Fs->task_title,st,n);
  Fs->task_title[n]=0;
}

U0 WFHelpOpen(U8 *file)
{//A task of its own: the window manager can't wait. The page gets its own window.
  U8 *look=WinNewLook;
  User("WinBorder(ON);WinSize(17,75,10,46);%sWinTitle(\"Help\");"
	"DocClear;Type(\"%$$Q\");DocTop;View;Exit;\n",look,file);
  Free(look);
  Free(file);
}

F64 wf_help_t=0;	//When F1 last opened a page

Bool WFHelpKey(I64 sc)
{//F1 with a program in front that named its help page. The only way to it for games that
//fill the screen: they have no menus. The key isn't passed on. Held down, it opens one page.
  U8 *st;
  if (sc.u8[0]==SC_F1 && sc&SCF_KEY_UP)
    wf_help_t=0;	//The next press is a new one
  if (sc.u8[0]!=SC_F1 || sc&(SCF_SHIFT|SCF_CTRL|SCF_ALT) || !TaskValidate(sys_focus_task) ||
	!(st=WFHelpFile(sys_focus_task)))
    return FALSE;
  if (!(sc&SCF_KEY_UP) && tS>wf_help_t+1) {
    wf_help_t=tS;
    Spawn(&WFHelpOpen,AStrNew(st),"Help");
  }
  return TRUE;
}

Bool WinFramed(CTask *task)
{
  return win_frame_fp && !Bt(&task->display_flags,DISPLAYf_NO_BORDER);
}

#include "::/System/Adam/Gr/GrBox"

U0 WFRowTxt(U8 *buf,I64 max,I64 row,I64 l,I64 r)
{//The letters CalicOS wrote in one border row, without the border lines.
  I64 i,n=0;
  U8 c;
  Bool sp=TRUE;
  if (0<=row<TEXT_ROWS)
    for (i=l;i<=r && n<max-2;i++)
      if (0<=i<TEXT_COLS) {
	c=gr.text_base[row*TEXT_COLS+i]&0xFF;
	if (32<c<127) {
	  buf[n++]=c;
	  sp=FALSE;
	} else if (!sp) {
	  buf[n++]=' ';
	  sp=TRUE;
	}
      }
  while (n && buf[n-1]==' ')
    n--;
  buf[n]=0;
}

U0 WFCut(U8 *buf,U8 *word)
{//Take a word CalicOS draws in its border (MENU, [X]) out of buf.
  U8 *p=StrMatch(word,buf);
  if (p)
    StrCpy(p,p+StrLen(word));
}

Bool WFHasCtrl(CTask *task,I64 type)
{//(CtrlFindUnique is compiled after the window manager.)
  CCtrl *c=task->next_ctrl;
  while (c!=&task->next_ctrl) {
    if (c->type==type) return TRUE;
    c=c->next;
  }
  return FALSE;
}

Bool WFScrollBar(CTask *task)
{//Has it a scroll bar in its frame? A program with its own hides that one (PacketView).
  CCtrl *c=task->next_ctrl;
  while (c!=&task->next_ctrl) {
    if (c->type==CTRLT_WIN_VSCROLL) return ToBool(c->flags&CTRLF_SHOW);
    c=c->next;
  }
  return FALSE;
}

//The menu row: File, the program's own groups (Fs->cur_menu, see MenuPush), Tools and Help.
//Groups there is no room for are under More.
#define WF_ROW_N	16
U8 *wfRowName[WF_ROW_N];
I64 wfRowX[WF_ROW_N],wfRowGrp[WF_ROW_N],wfRowN;
#define WFG_FILE	-1	//wfRowGrp: one of these, or the number of a program's group
#define WFG_TOOLS	-2
#define WFG_HELP	-3
#define WFG_MORE	-4
extern U0 WinFrameMenu(CTask *task,I64 i);
CTask *wmDropTask=NULL;		//The window whose menu is open
I64 wmDropI=-1,wmDropN=0;	//Which name in its row, and how many lines the menu has

CMenuEntry *WFGroup(CTask *task,I64 n)
{//Group n of the program's own menu, not counting File, Tools and Help. NULL if none.
  CMenuEntry *e;
  if (!task->cur_menu) return NULL;
  for (e=task->cur_menu->sub;e;e=e->next)
    if (StrCmp(e->name,"File") && StrCmp(e->name,"Tools") && StrCmp(e->name,"Help"))
      if (!n--) return e;
  return NULL;
}

U0 WFRowAdd(U8 *name,I64 grp)
{
  I64 x=12;
  if (wfRowN>=WF_ROW_N) return;
  if (wfRowN) x=wfRowX[wfRowN-1]+GrSmoothLen(wfRowName[wfRowN-1],FALSE)+12;
  wfRowName[wfRowN]=name;
  wfRowX[wfRowN]=x;
  wfRowGrp[wfRowN++]=grp;
}

I64 WFRowSet(CTask *task,I64 w)
{//Lay out task's menu row for a frame w pixels wide. Returns the first group under More.
  I64 n,shown=0,room=w-12-44-52-44,used=0;	//File, Tools and Help always fit
  CMenuEntry *e;
  wfRowN=0;
  WFRowAdd("File",WFG_FILE);
  for (n=0;e=WFGroup(task,n);n++)
    used+=GrSmoothLen(e->name,FALSE)+12;
  if (used>room || n>WF_ROW_N-4) room-=44;	//More
  used=0;
  while (shown<n && shown<WF_ROW_N-4) {
    e=WFGroup(task,shown);
    used+=GrSmoothLen(e->name,FALSE)+12;
    if (used>room) break;
    WFRowAdd(e->name,shown++);
  }
  if (shown<n) WFRowAdd("More",WFG_MORE);
  WFRowAdd("Tools",WFG_TOOLS);
  WFRowAdd("Help",WFG_HELP);
  return shown;
}

I64 WFRowAt(CTask *task,I64 x,I64 y)
{//Which name in task's menu row is at pixel (x,y)? -1 if none.
  I64 i;
  x-=task->pix_left-FONT_WIDTH;
  y-=task->pix_top-wf_top*FONT_HEIGHT;
  if (!(WF_TITLE_H<=y<wf_top*FONT_HEIGHT)) return -1;
  WFRowSet(task,task->pix_right-task->pix_left+1+(1+wf_rgt)*FONT_WIDTH);
  for (i=0;i<wfRowN;i++)
    if (wfRowX[i]-4<=x<wfRowX[i]+GrSmoothLen(wfRowName[i],FALSE)+8) return i;
  return -1;
}

#include "WinTabs"

I64 WFArrowH(CTask *task)
{//How high the scroll bar's arrow buttons are. None in a window too low for them.
  I64 h=wf_rgt*FONT_WIDTH;
  if (task->win_height*FONT_HEIGHT<4*h) return 0;
  return h;
}

U0 WFArrow(CDC *dc,I64 x,I64 y,I64 dir)
{//An arrow button of the scroll bar: up is -1, down 1
  I64 i,n=wf_rgt*FONT_WIDTH,c=x+n/2-1,k=n/4;
  WFBox(dc,x,y,n,n,TH_BUTTON);
  WFBevel(dc,x,y,n,n);
  for (i=0;i<k;i++)
    if (dir<0) WFBox(dc,c-i,y+(n-k)/2+i,2*i+2,1,TH_BUTTON_TEXT);
    else WFBox(dc,c-i,y+(n+k)/2-1-i,2*i+2,1,TH_BUTTON_TEXT);
}

U0 WFScrollPress(CTask *task)
{//Pressed on the scroll bar beside the slider: a line for an arrow, half a window between them.
//Held down, it goes on until the slider is there.
  CCtrl *c=task->next_ctrl;
  CWinScroll *s=&task->vert_scroll;
  I64 y,d,way=0,n=0,a=WFArrowH(task),num=task->task_num;
  F64 t=0;
  while (c!=&task->next_ctrl && c->type!=CTRLT_WIN_VSCROLL) c=c->next;
  if (c==&task->next_ctrl) return;
  while (ms.lb && TaskValidate(task) && task->task_num==num) {
    if (tS>=t) {
      if (c->update_derived_vals)	//Where the slider is by now
	(*c->update_derived_vals)(c);
      y=ms.pos.y-task->pix_top;
      d=0;
      if (y<a) d=-1;
      else if (y>=task->pix_height-a) d=1;
      else if (y<gr.pan_text_y+c->top-FONT_HEIGHT) d=-MaxI64(1,task->win_height/2);
      else if (y>gr.pan_text_y+c->bottom-FONT_HEIGHT) d=MaxI64(1,task->win_height/2);
      if (!way) way=SignI64(d);
      if (d*way>0) {			//Not back again when the slider has gone past
	LBts(&s->flags,WSSf_SET_TO_POS);
	s->pos=ClampI64(s->pos+d,s->min,MaxI64(s->min,s->max));
      }
      if (n++) t=tS+0.05;
      else t=tS+0.35;
    }
    WinMgrSleep;
  }
}

U0 WinFrameDraw(CTask *task)
{//Called by GrUpdateTaskWin for each bordered window, 30 times a second.
  CDC *dc;
  I64 pl,pr,pt,pb,sx,sy,w,h,c,bx,i,n,y0;
  I64 old_flags=GetRFlags;
  U8 st[STR_LEN],top[STR_LEN],tt[STR_LEN];
  if (task->win_left<=WinAreaLeft+1 && WinAreaRight-wf_rgt<task->win_right<WinAreaRight) {
    WinHorz(task->win_left,WinAreaRight-wf_rgt,task);	//As wide as the screen: with its scroll bar
    return;
  }
  if (desk_side>=2) {	//A taskbar at the side: beside it, not over it
    pl=task->win_left;
    pr=task->win_right;
    if (desk_side==2 && pl<WinAreaLeft+1) {
      pr=MinI64(pr+WinAreaLeft+1-pl,WinAreaRight-wf_rgt);
      pl=WinAreaLeft+1;
    } else if (desk_side==3 && pr>WinAreaRight-wf_rgt) {
      pl=MaxI64(1,pl-(pr-(WinAreaRight-wf_rgt)));
      pr=WinAreaRight-wf_rgt;
    }
    if (pl!=task->win_left || pr!=task->win_right) {
      WinHorz(pl,pr,task);
      return;	//drawn at the new place next time
    }
  }
  n=WinAreaTop+wf_top;
  pt=task->win_top;	//Room for the frame: on screen, clear of the desktop's taskbar
  pb=task->win_bottom;
  if (pt<n || pb>WinAreaBot-wf_bot) {
    if (pt<n) {
      pb+=n-pt;
      pt=n;
    }
    if (pb>WinAreaBot-wf_bot) {
      pt-=pb-(WinAreaBot-wf_bot);
      pb=WinAreaBot-wf_bot;
      if (pt<n) pt=n;
    }
    WinVert(pt,pb,task);
    return;	//drawn at the new place next time
  }
  if (wf_scroll_init_fp && DocPut(task) && !WFHasCtrl(task,CTRLT_WIN_VSCROLL))
    (*wf_scroll_init_fp)(task);	//Scroll bars for every window showing a document
  WFRowTxt(st,STR_LEN,task->win_bottom+1,task->win_left,task->win_right);
  WFRowTxt(top,STR_LEN,task->win_top-1,task->win_left,task->win_right);
  WFCut(top,"MENU");
  WFCut(top,"[X]");
  if (*top && StrLen(st)+StrLen(top)+3<STR_LEN) {
    if (*st) CatPrint(st,"   ");
    CatPrint(st,"%s",top);
  }
  CLI	//The frame is drawn with the window's pixel box widened to the frame's:
  pl=task->pix_left;	//no-one may change it in between.
  pr=task->pix_right;
  pt=task->pix_top;
  pb=task->pix_bottom;
  sx=task->scroll_x;
  sy=task->scroll_y;
  task->pix_left=pl-FONT_WIDTH;
  task->pix_right=pr+wf_rgt*FONT_WIDTH;
  task->pix_top=pt-wf_top*FONT_HEIGHT;
  task->pix_bottom=pb+wf_bot*FONT_HEIGHT;
  task->scroll_x=0;
  task->scroll_y=0;
  w=task->pix_right-task->pix_left+1;
  h=task->pix_bottom-task->pix_top+1;
  dc=DCAlias(gr.dc2,task);

  if (task==sys_focus_task) c=TH_BORDER;
  else c=TH_BORDER_I;
  WFBox(dc,0,0,w,WF_TITLE_H,c);
  WFBox(dc,0,0,FONT_WIDTH,h,c);
  WFBox(dc,w-wf_rgt*FONT_WIDTH,0,wf_rgt*FONT_WIDTH,h,c);
  WFBox(dc,3,WF_TITLE_H-1,w-6,wf_top*FONT_HEIGHT-WF_TITLE_H+1,TH_MENU);
  WFBox(dc,0,h-wf_bot*FONT_HEIGHT,w,wf_bot*FONT_HEIGHT,TH_BUTTON);
  WFBevel(dc,0,0,w,h);
  WFBevel(dc,FONT_WIDTH-1,wf_top*FONT_HEIGHT-1,w-(1+wf_rgt)*FONT_WIDTH+2,
	h-(wf_top+wf_bot)*FONT_HEIGHT+2,TRUE);

  if (task==sys_focus_task) c=TH_TITLE;
  else c=TH_TITLE_I;
  WFBox(dc,3,3,w-6,WF_TITLE_H-5,c);	//title bar
  WFBox(dc,5,WF_BTN_Y,18,WF_BTN_H,TH_BUTTON);	//menu button
  WFBevel(dc,5,WF_BTN_Y,18,WF_BTN_H);
  for (i=0;i<3;i++)
    WFBox(dc,9,WF_BTN_Y+4+i*4,10,2,TH_BUTTON_TEXT);
  n=MinI64(STR_LEN-1,GrSmoothFit(task->task_title,w-32-WF_BTNS_W));
  MemCpy(tt,task->task_title,n);
  tt[n]=0;
  if (task==sys_focus_task) c=TH_TITLE_TEXT;
  else c=TH_TITLE_I_TEXT;
  i=WTFind(task);
  if (WTShown(i)) {
    if (task==sys_focus_task) WTDraw(dc,i,w,c,TH_TITLE);
    else WTDraw(dc,i,w,c,TH_TITLE_I);
  } else
    GrSmooth(dc,28,WF_TITLE_Y,tt,c);
  for (i=0;i<3;i++) {		//minimise, maximise, close
    bx=w-4-(3-i)*WF_BTN_STEP;
    WFBox(dc,bx,WF_BTN_Y,WF_BTN_W,WF_BTN_H,TH_BUTTON);
    WFBevel(dc,bx,WF_BTN_Y,WF_BTN_W,WF_BTN_H);
    y0=WF_BTN_Y+(WF_BTN_H-15)/2;	//The signs are drawn 15 high
    if (i==0)
      WFBox(dc,bx+6,y0+10,9,3,TH_BUTTON_TEXT);
    else if (i==1) {
      WFBox(dc,bx+5,y0+3,11,3,TH_BUTTON_TEXT);
      WFBox(dc,bx+5,y0+3,1,10,TH_BUTTON_TEXT);
      WFBox(dc,bx+15,y0+3,1,10,TH_BUTTON_TEXT);
      WFBox(dc,bx+5,y0+12,11,1,TH_BUTTON_TEXT);
    } else {
      dc->color=ThC(TH_BUTTON_TEXT);
      GrLine(dc,bx+6,y0+3,bx+14,y0+11);
      GrLine(dc,bx+7,y0+3,bx+15,y0+11);
      GrLine(dc,bx+14,y0+3,bx+6,y0+11);
      GrLine(dc,bx+15,y0+3,bx+7,y0+11);
    }
  }
  WFRowSet(task,w);		//menu row
  for (i=0;i<wfRowN;i++) {
    if (wmDropN && wmDropTask==task && wmDropI==i) {
      WFBox(dc,wfRowX[i]-5,WF_TITLE_H,GrSmoothLen(wfRowName[i],FALSE)+10,WF_MENU_H,TH_SELECT);
      c=TH_SELECT_TEXT;
    } else
      c=TH_MENU_TEXT;
    GrSmooth(dc,wfRowX[i],WF_TITLE_H+(WF_MENU_H-WF_LETTER)/2,wfRowName[i],c,FALSE);
  }

  if (WFScrollBar(task)) {	//track for CalicOS's scroll thumb
    WFBox(dc,w-wf_rgt*FONT_WIDTH,wf_top*FONT_HEIGHT,wf_rgt*FONT_WIDTH,h-(wf_top+wf_bot)*FONT_HEIGHT,TH_SCROLLBAR);
    if (WFArrowH(task)) {
      WFArrow(dc,w-wf_rgt*FONT_WIDTH,wf_top*FONT_HEIGHT,-1);
      WFArrow(dc,w-wf_rgt*FONT_WIDTH,h-wf_bot*FONT_HEIGHT-WFArrowH(task),1);
    }
  }
  y0=h-wf_bot*FONT_HEIGHT;	//status bar
  WFPrint(dc,16,y0+(wf_bot*FONT_HEIGHT-WF_LETTER)/2,st,w-40);	//Right of the corner marker

  DCDel(dc);
  task->pix_left=pl;
  task->pix_right=pr;
  task->pix_top=pt;
  task->pix_bottom=pb;
  task->scroll_x=sx;
  task->scroll_y=sy;
  SetRFlags(old_flags);
}

I64 WinFrameHit(CTask *task,I64 x,I64 y)
{//What part of task's frame pixel (x,y) is on: WFH_*.
  I64 l,t,w,h,i;
  if (!WinFramed(task)) return WFH_NONE;
  l=task->pix_left-FONT_WIDTH;
  t=task->pix_top-wf_top*FONT_HEIGHT;
  w=task->pix_right+wf_rgt*FONT_WIDTH-l+1;
  h=task->pix_bottom+wf_bot*FONT_HEIGHT-t+1;
  x-=l;
  y-=t;
  if (!(0<=x<w && 0<=y<h)) return WFH_NONE;
  if (y<WF_TITLE_H) {
    if (x>=w-4-WF_BTNS_W && WF_BTN_Y<=y<WF_BTN_Y+WF_BTN_H) return WFH_MIN+(x-(w-4-WF_BTNS_W))/WF_BTN_STEP;
    if (x<24 && WF_BTN_Y<=y<WF_BTN_Y+WF_BTN_H) return WFH_SYS;
    i=WTFind(task);
    if (WTShown(i)) return WTHit(i,x,w);
    return WFH_TITLE;
  }
  if (y<wf_top*FONT_HEIGHT) {
    i=WFRowAt(task,x+l,y+t);
    if (i>=0) return WFH_MENU+i;
    return WFH_NONE;
  }
  if (y>=h-wf_bot*FONT_HEIGHT) {
    if (x>=w-16) return WFH_SIZE;
    return WFH_BOTTOM;
  }
  if (x<FONT_WIDTH) return WFH_LEFT;
  if (x>=w-wf_rgt*FONT_WIDTH) {
    if (x<w-3 && WFScrollBar(task)) return WFH_SCROLL;	//The outermost pixels size the window
    return WFH_RIGHT;
  }
  return WFH_NONE;
}

Bool WinFrameInside(I64 x,I64 y,CTask *task)
{//WinInside, counting the frame's rows.
  if (WinFramed(task) && TaskValidate(task) && Bt(&task->display_flags,DISPLAYf_SHOW))
    return task->pix_left-FONT_WIDTH<=x<=task->pix_right+wf_rgt*FONT_WIDTH &&
	  task->pix_top-wf_top*FONT_HEIGHT<=y<=task->pix_bottom+wf_bot*FONT_HEIGHT;
  return WinInside(x,y,task,FONT_WIDTH);
}

U0 WinFrameFill(CTask *task)
{//All of the free part of the screen
  WinHorz(WinAreaLeft+1,WinAreaRight-wf_rgt,task);
  WinVert(WinAreaTop+wf_top,WinAreaBot-wf_bot,task);
}

U0 WFScrollSet(I64 cols)
{//How wide the scroll bars are. Windows at the screen's right edge stay on the screen.
  I64 i,was=wf_rgt;
  CTask *task=sys_winmgr_task->next_task;
  if (cols==was) return;
  wf_rgt=cols;
  for (i=0;i<WF_MAX_N;i++)
    if (wf_max_task[i] && TaskValidate(wf_max_task[i]))
      WinFrameFill(wf_max_task[i]);
  while (task!=sys_winmgr_task) {
    if (WinFramed(task) && WinAreaRight-cols<task->win_right<=WinAreaRight-was)
      WinHorz(task->win_left,WinAreaRight-cols,task);
    task=task->next_task;
  }
  LBts(&sys_semas[SEMA_UPDATE_WIN_Z_BUF],0);
}

U0 WinFrameMax(CTask *task)
{//Maximise, or put back. The taskbar stays free.
  I64 i,f=-1;
  for (i=0;i<WF_MAX_N;i++)
    if (wf_max_task[i]==task) f=i;
  if (f>=0) {
    wf_max_task[f]=NULL;
    WinHorz(wf_max_l[f],wf_max_r[f],task);
    WinVert(wf_max_t[f],wf_max_b[f],task);
  } else {
    for (i=WF_MAX_N-1;i>=0;i--)
      if (!wf_max_task[i] || !TaskValidate(wf_max_task[i])) f=i;
    if (f<0) f=0;
    wf_max_task[f]=task;
    wf_max_l[f]=task->win_left;
    wf_max_r[f]=task->win_right;
    wf_max_t[f]=task->win_top;
    wf_max_b[f]=task->win_bottom;
    WinFrameFill(task);
  }
  WinToTop(task);
}

public U0 WinAreaSet(I64 side)
{//The taskbar goes to another side of the screen. Full-size windows follow; WinFrameDraw moves
//others only when they would cover it.
  I64 i;
  desk_side=side;
  for (i=0;i<WF_MAX_N;i++)
    if (wf_max_task[i] && TaskValidate(wf_max_task[i])) WinFrameFill(wf_max_task[i]);
}

Bool WinFrameMinimised(CTask *task)
{
  I64 i;
  for (i=0;i<WF_MAX_N;i++)
    if (wf_min_task[i]==task) return TRUE;
  return FALSE;
}

U0 WinFrameRestore(CTask *task)
{//Show a window again (it may be minimised) and put it in front.
  I64 i;
  for (i=0;i<WF_MAX_N;i++)
    if (wf_min_task[i]==task) wf_min_task[i]=NULL;
  if (TaskValidate(task)) {
    LBts(&task->display_flags,DISPLAYf_SHOW);
    WinToTop(task);
    LBts(&sys_semas[SEMA_UPDATE_WIN_Z_BUF],0);
  }
}

Bool WinFrameClick(CTask *task,I64 h)
{//A click (button released) on part h of the frame. TRUE if it was used.
  I64 i,j,f=-1;
  i=WTFind(task);
  if (i>=0 && wt[i].dock) {	//Attached to another window: only its close button is its own
    if (h==WFH_CLOSE) {
      WTClose(task);
      return TRUE;
    }
    if ((h==WFH_MIN || h==WFH_MAX) && (i=WTMain(i))>=0) task=wt[i].task;
  }
  switch (h) {
    case WFH_TAB_X:
      WTClose(task);
      return TRUE;
    case WFH_TAB_ADD:
      i=WTFind(task);
      if (i>=0 && wt[i].plus==WT_DEVELOP && wt_add_fp) Spawn(wt_add_fp,task,"Tab");
      else Spawn(&WTNew,task,"Tab");
      return TRUE;
    case WFH_SYS:
      TaskMsg(task,0,MSG_KEY_DOWN,CH_CTRLM,0x43200000432,0);
      return TRUE;
    case WFH_CLOSE:	//All its tabs
      i=WTFind(task);
      if (i<0) WTClose(task);
      else
	for (j=0;j<wt_n;j++)
	  if (wt[j].grp==wt[i].grp) WTClose(wt[j].task);
      return TRUE;
    case WFH_MAX:
      WinFrameMax(task);
      return TRUE;
    case WFH_MIN:	//Hidden; the desktop's taskbar brings it back (WinFrameRestore).
      for (i=WF_MAX_N-1;i>=0;i--)
	if (!wf_min_task[i] || !TaskValidate(wf_min_task[i])) f=i;
      if (f<0) f=0;
      wf_min_task[f]=task;
      LBtr(&task->display_flags,DISPLAYf_SHOW);
      LBts(&sys_semas[SEMA_UPDATE_WIN_Z_BUF],0);
      return TRUE;
  }
  return FALSE;
}

Bool WinFrameDrag(CTask *task,I64 h)
{//Mouse button pressed on part h of the frame: move or size the window while it is held.
//TRUE if h is a button, which then acts when the mouse button is let go.
  I64 x=ms.pos_text.x-task->win_left,y=ms.pos_text.y-task->win_top,t,i,wide,high,
	past_x=ms.pos_text.x-task->win_right,past_y=ms.pos_text.y-task->win_bottom;	//Its edge stays that far
  if (h==WFH_SYS || WFH_MIN<=h<=WFH_CLOSE || h==WFH_TAB_X || h==WFH_TAB_ADD)
    return TRUE;
  i=WTFind(task);
  if (i>=0 && wt[i].dock && (h==WFH_TITLE || h==WFH_LEFT) && (i=WTMain(i))>=0) {//Moves all of it
    task=wt[i].task;
    x=ms.pos_text.x-task->win_left;
    y=ms.pos_text.y-task->win_top;
  }
  if (WFH_TAB<=h<WFH_TAB_X) {//The tab comes up, and the window can be moved by it
    t=WTNth(wt[WTFind(task)].grp,h-WFH_TAB);
    h=WFH_TITLE;
    if (t>=0 && wt[t].task!=task) {
      WTShow(t);
      task=wt[t].task;
      wf_dbl_task=NULL;
    }
  }
  if (h==WFH_SCROLL) {
    WinToTop(task);
    WFScrollPress(task);
    return FALSE;
  }
  if (h>=WFH_MENU) {//Menus open on the press, not on the release
    WinFrameMenu(task,h-WFH_MENU);
    return FALSE;
  }
  if (h==WFH_TITLE) {//Double-click: maximise, or put back, as in Windows
    if (task==wf_dbl_task && tS-wf_dbl_t<ms.dbl_time) {
      wf_dbl_task=NULL;
      WinFrameMax(task);
      while (ms.lb) WinMgrSleep;
      return FALSE;
    }
    wf_dbl_task=task;
    wf_dbl_t=tS;
  }
  WinToTop(task);
  i=WTFind(task);
  while (ms.lb && TaskValidate(task)) {
    wide=task->win_right-task->win_left+1;
    high=task->win_bottom-task->win_top+1;
    if (h==WFH_TITLE || h==WFH_LEFT) {
      t=ms.pos_text.y-y;
      if (t<wf_top) t=wf_top;
      WinHorz(ms.pos_text.x-x,task->win_width-1+ms.pos_text.x-x,task);
      WinVert(t,task->win_height-1+t,task);
    } else if (h==WFH_RIGHT)
      WinHorz(task->win_left,ms.pos_text.x-past_x,task);
    else if (h==WFH_BOTTOM)
      WinVert(task->win_top,ms.pos_text.y-past_y,task);
    else if (h==WFH_SIZE) {
      WinHorz(task->win_left,ms.pos_text.x-past_x,task);
      WinVert(task->win_top,ms.pos_text.y-past_y,task);
    }
    if (i>=0) WTSized(i,task->win_right-task->win_left+1-wide,task->win_bottom-task->win_top+1-high);
    WinMgrSleep;
  }
  return FALSE;
}

wf_top=(WF_TITLE_H+WF_MENU_H+FONT_HEIGHT)/FONT_HEIGHT;	//title bar and menu row, and a line below them
wf_bot=(WF_LETTER+4+FONT_HEIGHT-1)/FONT_HEIGHT;	//status bar
wf_rgt=2;		//scroll bar
win_frame_fp=&WinFrameDraw;

Bool WinKeyNavMenu()
{
  I64 i,old_key_cnt;
  CD3I64 old_pos,new_pos;
  CMenu *m;
  CMenuEntry *tmpme;
  CTask *focus=MenuTask;
  if (Bt(kbd.down_bitmap,SC_F12) && focus && (m=focus->cur_menu)) {
    winmgr.show_menu=TRUE;
    sys_cur_submenu_entry=NULL;
    old_pos.x=ms.pos.x; old_pos.y=ms.pos.y;
    ms.pos.x=new_pos.x=ms.pos.y=new_pos.y=0;
    while (Bt(kbd.down_bitmap,SC_F12)) {
      old_key_cnt=kbd.cnt;
      if (Bt(kbd.down_bitmap,SC_CURSOR_LEFT)) {
	while (Bt(kbd.down_bitmap,SC_CURSOR_LEFT) && kbd.cnt==old_key_cnt)
	  WinMgrSleep(TRUE);
	if (new_pos.x) {
	  i=0;
	  tmpme=m->sub;
	  while (tmpme) {
	    if (i+MenuEntryWidth(tmpme)*FONT_WIDTH==new_pos.x) {
	      new_pos.x=i;
	      break;
	    }
	    i+=MenuEntryWidth(tmpme)*FONT_WIDTH;
	    tmpme=tmpme->next;
	  }
	}
	new_pos.y=0;
      } else if (Bt(kbd.down_bitmap,SC_CURSOR_RIGHT)) {
	while (Bt(kbd.down_bitmap,SC_CURSOR_RIGHT) && kbd.cnt==old_key_cnt)
	  WinMgrSleep(TRUE);
	i=0;
	tmpme=m->sub;
	while (tmpme) {
	  if (i==new_pos.x) {
	    if (tmpme->next)
	      new_pos.x=i+MenuEntryWidth(tmpme)*FONT_WIDTH;
	    break;
	  }
	  i+=MenuEntryWidth(tmpme)*FONT_WIDTH;
	  tmpme=tmpme->next;
	}
	new_pos.y=0;
      } else if (Bt(kbd.down_bitmap,SC_CURSOR_UP)) {
	while (Bt(kbd.down_bitmap,SC_CURSOR_UP) && kbd.cnt==old_key_cnt)
	  WinMgrSleep(TRUE);
	new_pos.y-=FONT_HEIGHT;
      } else if (Bt(kbd.down_bitmap,SC_CURSOR_DOWN)) {
	while (Bt(kbd.down_bitmap,SC_CURSOR_DOWN) && kbd.cnt==old_key_cnt)
	  WinMgrSleep(TRUE);
	new_pos.y+=FONT_HEIGHT;
      }
      new_pos.x=ClampI64(new_pos.x,0,GR_WIDTH-1);
      new_pos.y=ClampI64(new_pos.y,0,GR_HEIGHT-1);
      ms.pos.x=new_pos.x; ms.pos.y=new_pos.y;
      WinMgrSleep(TRUE);
      if (!sys_cur_submenu_entry)
	ms.pos.y=new_pos.y=0;
    }
    if (sys_cur_submenu_entry)
      MenuSendCur;
    winmgr.show_menu=FALSE;
    ms.pos.x=old_pos.x; ms.pos.y=old_pos.y;
    return TRUE;
  }
  return FALSE;
}

//Only WinMgr runs the menu. Keep refreshing all tasks and draw just before the cursor.
#define WM_CTX_W 160
#define WM_CTX_ROW 22
#define MSG_WIN_CONTEXT 13
#define WCX_CONSOLE	4	//MSG_WIN_CONTEXT to a prompt: new system messages (see ConFeed)

//The console: a terminal that shows the system log as it grows. DolDoc/DocTerm.HC opens it.
public extern I64 SysLogTotal();
CTask *con_task=NULL;
I64 con_num=0,		//its task_num: the address may be used again by another task
    con_pos=0;		//how much of the system log it has shown
F64 con_asked=0;

Bool ConValid()
{
  if (TaskValidate(con_task))	//Not joined with &&: as a value both sides are worked out
    return con_task->task_num==con_num;
  return FALSE;
}

U0 ConTick()
{//New messages: ask the console to show them, if it waits at its prompt. Asked again after a
//second, in case a program run there took the message.
  if (con_task && SysLogTotal!=con_pos && tS>con_asked+1 && ConValid &&
	Bt(&con_task->task_flags,TASKf_CMD_LINE_PMT)) {
    con_asked=tS;
    TaskMsg(con_task,0,MSG_WIN_CONTEXT,WCX_CONSOLE,0,0);
  }
}
I64 wmCtxX,wmCtxY,wmCtxN,wmCtxDisabled,wmCtxPick;
U8 **wmCtxLabels;

//The lines of the open drop-down menu: copies, as the program can change its menu meanwhile.
#define WM_DROP_MAX	32
#define WM_DROP_ROW	(WF_LETTER+6)
#define WMD_MSG		0	//Send the program its message
#define WMD_LINE	1	//A line between two parts
#define WMD_CLOSE	2
#define WMD_OPTIONS	3	//arg1: WFO_*
#define WMD_HELP	5	//The program's own help page
#define WMD_GROUP	4	//Under More: open group arg1
class CWMDrop
{
  U8	name[48],key[32];
  I64	kind,msg_code,arg1,arg2;
  Bool	checked,walled,pad[6];
};
CWMDrop wmDrop[WM_DROP_MAX];
I64 wmDropX,wmDropY,wmDropW,wmDropRow=WM_DROP_ROW;	//wmDropRow: height of a line

U0 WMDropDraw(CDC *dc)
{
  I64 i,y,c,h=wmDropN*wmDropRow+6;
  CWMDrop *d;
  WFBox(dc,wmDropX+3,wmDropY+3,wmDropW,h,BLACK);
  WFBox(dc,wmDropX,wmDropY,wmDropW,h,TH_MENU);
  WFBevel(dc,wmDropX,wmDropY,wmDropW,h);
  for (i=0;i<wmDropN;i++) {
    d=&wmDrop[i];
    y=wmDropY+3+i*wmDropRow;
    if (d->kind==WMD_LINE) {
      WFBox(dc,wmDropX+4,y+wmDropRow/2-1,wmDropW-8,1,TH_SHADOW);
      WFBox(dc,wmDropX+4,y+wmDropRow/2,wmDropW-8,1,TH_LIGHT);
    } else {
      c=TH_MENU_TEXT;
      if (i==wmCtxPick) {
	WFBox(dc,wmDropX+3,y,wmDropW-6,wmDropRow,TH_SELECT);
	c=TH_SELECT_TEXT;
      }
      if (d->checked) WFBox(dc,wmDropX+8,y+wmDropRow/2-2,5,5,c);
      WFPrint(dc,wmDropX+18,y+(wmDropRow-16)/2,d->name,wmDropW,c);
      WFPrint(dc,wmDropX+wmDropW-10-GrSmoothLen(d->key,FALSE),y+(wmDropRow-16)/2,d->key,wmDropW,c);
    }
  }
}

U0 WinContextDraw(CDC *dc)
{
  I64 i,y,c,h=wmCtxN*WM_CTX_ROW+6;
  if (!wmCtxOpen) return;
  if (wmDropN) {
    WMDropDraw(dc);
    return;
  }
  WFBox(dc,wmCtxX+3,wmCtxY+3,WM_CTX_W,h,BLACK);
  WFBox(dc,wmCtxX,wmCtxY,WM_CTX_W,h,TH_MENU);
  WFBevel(dc,wmCtxX,wmCtxY,WM_CTX_W,h);
  for (i=0;i<wmCtxN;i++) {
    y=wmCtxY+3+i*WM_CTX_ROW;
    if (i==wmCtxPick)
      WFBox(dc,wmCtxX+3,y,WM_CTX_W-6,WM_CTX_ROW,TH_SELECT);
    if (Bt(&wmCtxDisabled,i)) c=TH_GRAY_TEXT;
    else if (i==wmCtxPick) c=TH_SELECT_TEXT;
    else c=TH_MENU_TEXT;
    WFPrint(dc,wmCtxX+12,y+(WM_CTX_ROW-16)/2,wmCtxLabels[i],WM_CTX_W-18,c);
  }
}

I64 WinContextAt(I64 x,I64 y)
{
  I64 i;
  x-=wmCtxX+3;
  y-=wmCtxY+3;
  if (!(0<=x<WM_CTX_W-6 && 0<=y<wmCtxN*WM_CTX_ROW)) return -1;
  i=y/WM_CTX_ROW;
  if (Bt(&wmCtxDisabled,i)) return -1;
  return i;
}

I64 WinContextMenu(U8 **labels,I64 n,I64 disabled=0)
{//Called on right press. Consume the opening release and the dismissing click.
  I64 x=ms.pos.x,y=ms.pos.y,sc,step,i,res=-1;
  Bool rb=TRUE,done=FALSE;
  wmDropN=0;
  wmCtxLabels=labels;
  wmCtxN=n;
  wmCtxDisabled=disabled;
  wmCtxX=Clamp(x,0,GR_WIDTH-WM_CTX_W-3);
  wmCtxY=Clamp(y,0,GR_HEIGHT-n*WM_CTX_ROW-9);
  wmCtxPick=WinContextAt(x,y);
  wmCtxOpen=TRUE;
  while (!done) {
    WinMgrSleep(TRUE);
    if (x!=ms.pos.x || y!=ms.pos.y) {
      x=ms.pos.x;
      y=ms.pos.y;
      wmCtxPick=WinContextAt(x,y);
    }
    if (ms.lb || ms.rb && !rb) {
      if (ms.lb) res=WinContextAt(x,y);
      done=TRUE;
    }
    rb=ms.rb;
    while (!done && FifoI64Rem(kbd.scan_code_fifo,&sc))
      if (!(sc&SCF_KEY_UP)) {
        sc&=255;
        if (sc==SC_ESC) done=TRUE;
        else if (sc==SC_ENTER && wmCtxPick>=0) {
          res=wmCtxPick;
          done=TRUE;
        } else if (sc==SC_CURSOR_UP || sc==SC_CURSOR_DOWN) {
          step=1;
          if (sc==SC_CURSOR_UP) step=-1;
          if (wmCtxPick<0 && step<0) wmCtxPick=0;
          for (i=0;i<n;i++) {
            wmCtxPick=(wmCtxPick+n+step)%n;
            if (!Bt(&wmCtxDisabled,wmCtxPick)) break;
          }
          if (i==n) wmCtxPick=-1;
        }
      }
  }
  while (ms.lb || ms.rb) WinMgrSleep(TRUE);
  FifoI64Flush(kbd.scan_code_fifo);
  MemCpy(&ms_last,&ms,sizeof(CMsStateGlbls));
  MemCpy(&old_ms,&ms,sizeof(CMsStateGlbls));
  wmCtxOpen=FALSE;
  return res;
}

CWMDrop *WMDropAdd(I64 kind,U8 *name)
{//The name's words are run together in the menu files: SaveAs is shown as Save As.
  CWMDrop *d;
  I64 i=0,j=0;
  if (wmDropN>=WM_DROP_MAX) return NULL;
  d=&wmDrop[wmDropN];
  MemSet(d,0,sizeof(CWMDrop));
  d->kind=kind;
  while (name[i] && j<46) {
    if (i && 'A'<=name[i]<='Z' && 'a'<=name[i-1]<='z') d->name[j++]=CH_SPACE;
    d->name[j++]=name[i++];
  }
  wmDropN++;
  return d;
}

U0 WMDropGroup(CMenuEntry *g)
{//Add the lines of one group of a program's menu
  CMenuEntry *e;
  CWMDrop *d;
  U8 *st;
  if (!g) return;
  for (e=g->sub;e;e=e->next)
    if (d=WMDropAdd(WMD_MSG,e->name)) {
      d->msg_code=e->msg_code;
      d->arg1=e->arg1;
      d->arg2=e->arg2;
      d->checked=e->checked;
      d->walled=e->walled;
      if (d->msg_code==MSG_KEY_DOWN || d->msg_code==MSG_KEY_DOWN_UP) {
	if (!d->arg2) d->arg2=Char2ScanCode(d->arg1);
	st=ScanCode2KeyName(d->arg2);
	if (StrLen(st)<32) StrCpy(d->key,st);
	Free(st);
      }
    }
}

Bool WMDropFill(CTask *task,I64 row,I64 grp)
{//Set up the menu under name number row. FALSE if the window is gone.
  I64 i,n,first;
  CMenuEntry *m=NULL,*e;
  CWMDrop *d;
  wmDropN=0;
  wmCtxPick=-1;
  if (!TaskValidate(task)) return FALSE;
  first=WFRowSet(task,task->pix_right-task->pix_left+1+(1+wf_rgt)*FONT_WIDTH);
  if (task->cur_menu) m=task->cur_menu->sub;
  if (grp==WFG_FILE) {
    WMDropGroup(MenuSubEntryFind(m,"File"));
    if (wmDropN) WMDropAdd(WMD_LINE,"");
    WMDropAdd(WMD_CLOSE,"Close Window");
  } else if (grp==WFG_TOOLS) {
    WMDropGroup(MenuSubEntryFind(m,"Tools"));
    if (wmDropN) WMDropAdd(WMD_LINE,"");
    WMDropAdd(WMD_OPTIONS,"Background Colour...");
    if (d=WMDropAdd(WMD_OPTIONS,"Text Colour...")) d->arg1=WFO_TEXT;
    if (d=WMDropAdd(WMD_OPTIONS,"Standard Colours")) d->arg1=WFO_STANDARD;
    if (DocPut(task) && !task->draw_it) {	//Text it shows itself: see WinTall
      if (d=WMDropAdd(WMD_OPTIONS,"Larger Text")) {
	d->arg1=WFO_TALL;
	d->checked=Bt(&task->display_flags,DISPLAYf_TALL_TEXT);
      }
      if (Bt(&task->display_flags,DISPLAYf_TALL_TEXT) &&
	    (d=WMDropAdd(WMD_OPTIONS,"Light Letters Everywhere"))) {
	d->arg1=WFO_LIGHT;
	d->checked=wf_light;
      }
      WMDropAdd(WMD_LINE,"");
      if (d=WMDropAdd(WMD_OPTIONS,"Use for New Windows")) d->arg1=WFO_KEEP;
    }
  } else if (grp==WFG_HELP) {
    if (WFHelpFile(task)) {
      if (d=WMDropAdd(WMD_HELP,"Help on This Program")) StrCpy(d->key,"F1");
      WMDropAdd(WMD_LINE,"");
    }
    n=wmDropN;
    WMDropGroup(MenuSubEntryFind(m,"Help"));
    if (wmDropN==n) {
      d=WMDropAdd(WMD_MSG,"Help");
      d->msg_code=MSG_KEY_DOWN;
      d->arg2=SC_F1;
      StrCpy(d->key,"F1");
    }
  } else if (grp==WFG_MORE) {
    for (i=first;e=WFGroup(task,i);i++)
      if (d=WMDropAdd(WMD_GROUP,e->name)) {
	d->arg1=i;
	StrCpy(d->key,">");
      }
  } else
    WMDropGroup(WFGroup(task,grp));
  if (!wmDropN) WMDropAdd(WMD_LINE,"");
  wmDropTask=task;
  wmDropI=row;
  wmDropW=0;
  for (i=0;i<wmDropN;i++) {
    n=GrSmoothLen(wmDrop[i].name,FALSE)+GrSmoothLen(wmDrop[i].key,FALSE);
    if (n>wmDropW) wmDropW=n;
  }
  wmDropW+=52;
  wmDropRow=MinI64(WM_DROP_ROW,(GR_HEIGHT-9)/wmDropN);	//A long menu must fit the screen
  wmDropX=Clamp(task->pix_left-FONT_WIDTH+wfRowX[row]-5,0,GR_WIDTH-wmDropW-3);
  wmDropY=Clamp(task->pix_top-wf_top*FONT_HEIGHT+WF_TITLE_H+WF_MENU_H,0,
	GR_HEIGHT-wmDropN*wmDropRow-9);
  return TRUE;
}

I64 WMDropAt(I64 x,I64 y)
{//The line under (x,y), or -1
  I64 i;
  x-=wmDropX;
  y-=wmDropY+3;
  if (!(0<=x<wmDropW && 0<=y<wmDropN*wmDropRow)) return -1;
  i=y/wmDropRow;
  if (wmDrop[i].kind==WMD_LINE) return -1;
  return i;
}

U0 WinFrameMenu(CTask *task,I64 row)
{//The mouse went down on name number row in task's menu row. Works as in Windows: click, click;
//or hold, drag and let go; moving to a neighbour opens that one; arrow keys, Enter and Esc.
  I64 x=ms.pos.x,y=ms.pos.y,num=task->task_num,sc,i,step,res=-1;
  Bool lb=TRUE,done=FALSE;
  CWMDrop *d;
  U8 *st;
  WinToTop(task);
  if (!WMDropFill(task,row,wfRowGrp[row])) return;
  wmCtxOpen=TRUE;
  while (!done) {
    WinMgrSleep(TRUE);
    if (!TaskValidate(task) || task->task_num!=num) done=TRUE;
    else {
      if (x!=ms.pos.x || y!=ms.pos.y) {
	x=ms.pos.x;
	y=ms.pos.y;
	wmCtxPick=WMDropAt(x,y);
	i=WFRowAt(task,x,y);
	if (i>=0 && i!=wmDropI) WMDropFill(task,i,wfRowGrp[i]);
      }
      if (ms.lb && !lb) {//A press: on a line it waits for the release, elsewhere it closes
	if (WMDropAt(x,y)<0) {
	  done=TRUE;
	  if (WFRowAt(task,x,y)<0 && 0<=x-wmDropX<wmDropW && 0<=y-wmDropY<wmDropN*wmDropRow+6)
	    done=FALSE;	//on a dividing line
	}
      } else if (!ms.lb && lb) {
	res=WMDropAt(x,y);
	if (res>=0) done=TRUE;
      }
      if (ms.rb) done=TRUE;
      lb=ms.lb;
      while (!done && FifoI64Rem(kbd.scan_code_fifo,&sc))
	if (!(sc&SCF_KEY_UP)) {
	  sc&=255;
	  if (sc==SC_ESC) done=TRUE;
	  else if (sc==SC_ENTER && wmCtxPick>=0) {
	    res=wmCtxPick;
	    done=TRUE;
	  } else if (sc==SC_CURSOR_LEFT || sc==SC_CURSOR_RIGHT) {
	    WFRowAt(task,task->pix_left,task->pix_top-wf_top*FONT_HEIGHT+WF_TITLE_H);
	    if (sc==SC_CURSOR_LEFT) i=(wmDropI+wfRowN-1)%wfRowN;
	    else i=(wmDropI+1)%wfRowN;
	    WMDropFill(task,i,wfRowGrp[i]);
	  } else if (sc==SC_CURSOR_UP || sc==SC_CURSOR_DOWN) {
	    step=1;
	    if (sc==SC_CURSOR_UP) step=-1;
	    if (wmCtxPick<0 && step<0) wmCtxPick=0;
	    for (i=0;i<wmDropN;i++) {
	      wmCtxPick=(wmCtxPick+wmDropN+step)%wmDropN;
	      if (wmDrop[wmCtxPick].kind!=WMD_LINE) break;
	    }
	    if (i==wmDropN) wmCtxPick=-1;
	  }
	}
      if (done && res>=0 && wmDrop[res].kind==WMD_GROUP) {//More: open that group in its place
	i=wmDrop[res].arg1;
	res=-1;
	done=!WMDropFill(task,wmDropI,i);
      }
    }
  }
  while (ms.lb || ms.rb) WinMgrSleep(TRUE);
  FifoI64Flush(kbd.scan_code_fifo);
  MemCpy(&ms_last,&ms,sizeof(CMsStateGlbls));
  MemCpy(&old_ms,&ms,sizeof(CMsStateGlbls));
  wmCtxOpen=FALSE;
  wmDropN=0;
  wmDropTask=NULL;
  if (res<0 || !TaskValidate(task) || task->task_num!=num) return;
  d=&wmDrop[res];
  if (d->kind==WMD_MSG) MenuSend(task,d->msg_code,d->arg1,d->arg2,d->walled);
  else if (d->kind==WMD_CLOSE) WinFrameClick(task,WFH_CLOSE);
  else if (d->kind==WMD_HELP) {
    if (st=WFHelpFile(task)) Spawn(&WFHelpOpen,AStrNew(st),"Help");
  }
  else if (d->kind==WMD_OPTIONS && wf_options_fp) {
    wf_options_what=d->arg1;
    Spawn(wf_options_fp,task,"Window options");
  }
}

U8 *wmWindowItems[4]={"Restore","Minimise","Maximise","Close"};

U0 WinWindowMenu(CTask *task)
{
  I64 i,num=task->task_num,disabled=0;
  Bool small=WinFrameMinimised(task),big=FALSE;
  for (i=0;i<WF_MAX_N;i++)
    if (wf_max_task[i]==task) big=TRUE;
  if (!small && !big) disabled|=1;
  if (small) disabled|=2;
  if (big && !small) disabled|=4;
  i=WinContextMenu(wmWindowItems,4,disabled);
  if (i<0 || !TaskValidate(task) || task->task_num!=num) return;
  if (i==3) WinFrameClick(task,WFH_CLOSE);
  else if (i==1) WinFrameClick(task,WFH_MIN);
  else {
    WinFrameRestore(task);
    if (i==0 && big && !small || i==2 && !big) WinFrameMax(task);
    WinFocus(task);
  }
}

//The desktop owns its hit testing. Never run desktop code across a menu wait.
U0 (*wmDeskDraw)(CTask *task,CDC *dc)=NULL;
I64 (*wmDeskHit)(I64 x,I64 y,CTask **button)=NULL;
U8 *wmDeskItems[4]={"Command Prompt","Calico C Shell","Files","CalicOS Tools"};
U8 *wmIconItems[2]={"Open","Help"};

Bool WinDesktopMenu(CTask *task)
{
  CTask *button=NULL;
  I64 num=task->task_num,i,icon;
  if (!wmDeskDraw || task->draw_it!=wmDeskDraw || !wmDeskHit) return FALSE;
  icon=(*wmDeskHit)(ms.pos.x,ms.pos.y,&button);
  if (button && TaskValidate(button)) {
    WinWindowMenu(button);
    return TRUE;
  }
  if (icon< -1) return FALSE;
  if (icon<0) i=WinContextMenu(wmDeskItems,4);
  else i=WinContextMenu(wmIconItems,2);
  if (i>=0 && TaskValidate(task) && task->task_num==num && task->draw_it==wmDeskDraw) {
    TaskMsg(task,0,MSG_WIN_CONTEXT,icon,i,0);
  }
  return TRUE;
}

CDoc *wmSelDoc=NULL;	//The document whose selection was made with the mouse

U0 WinDocXY(CTask *task,CDoc *doc,I64 *_x,I64 *_y)
{//Place in the document nearest to the mouse. x is a gap between two letters.
//One line or column outside the window at most: the document then scrolls.
  I64 h=WinRowHeight(task);
  *_x=doc->line_start_col+ClampI64(
	(ms.pos.x-task->pix_left-task->scroll_x+FONT_WIDTH/2)>>3,-1,task->win_width);
  *_y=doc->top_line_num+ClampI64(
	(ms.pos.y-task->pix_top-task->scroll_y+h)/h-1,-1,task->win_height*FONT_HEIGHT/h);
}

Bool WinDragSel(CTask *task,CDoc *doc,I64 old_x,I64 old_y)
{//The left button just went down in doc: select text until it is let go.
//Returns FALSE for a plain click. old_x,old_y: the cursor before it.
  I64 px=ms.pos.x,py=ms.pos.y,x1,y1,x,y,last_x=I64_MIN,last_y=I64_MIN,top;
  Bool res=FALSE,unlock;
  if (task->draw_it || kbd.scan_code&SCF_CTRL || doc->flags&DOCF_FORM)
    return FALSE;
  unlock=DocLock(doc);
  if (doc->doc_signature!=DOC_SIGNATURE_VAL ||
	doc->cur_entry!=doc && doc->cur_entry->de_flags&DOCEF_HAS_BORDER) {
    if (unlock) DocUnlock(doc);
    return FALSE;
  }
  if (wmSelDoc==doc)
    EdSelAll(doc,FALSE);
  wmSelDoc=NULL;
  top=doc->top_line_num;
  WinDocXY(task,doc,&x1,&y1);
  if (unlock) DocUnlock(doc);
  while (ms.lb && TaskValidate(task) && DocDisplay(task)==doc) {
    if (res || AbsI64(ms.pos.x-px)>=FONT_WIDTH ||
	  AbsI64(ms.pos.y-py)>=WinRowHeight(task)) {
      unlock=DocLock(doc);
      WinDocXY(task,doc,&x,&y);
      if (x!=last_x || y!=last_y) {
	EdSelRange(doc,x1,y1,x,y);
	doc->x=x;
	doc->y=y;
	DocRecalc(doc,RECALCt_FIND_CURSOR);
	last_x=x;
	last_y=y;
      }
      if (unlock) DocUnlock(doc);
      wmSelDoc=doc;
      res=TRUE;
    }
    WinMgrSleep;
  }
  if (res && TaskValidate(task) && DocDisplay(task)==doc &&
	Bt(&task->task_flags,TASKf_CMD_LINE_PMT)) {
    unlock=DocLock(doc);
    if (doc->top_line_num==top) {	//Typing goes on where it was.
      doc->x=old_x;
      doc->y=old_y;
      DocRecalc(doc,RECALCt_FIND_CURSOR);
    }
    if (unlock) DocUnlock(doc);
  }
  return res;
}

U8 *wmTermItems[4]={"Copy","Paste","Select all","Clear"};

Bool WinTerminalMenu(CTask *task)
{//Only the shell waiting for a command. Keep right-click links and macros.
  CDoc *doc=DocPut(task);
  CDocEntry *e;
  I64 x,y,num=task->task_num,disabled=1,i;
  Bool unlock,link;
  if (!doc || doc!=DocDisplay(task) || doc->flags&DOCF_DONT_SHOW ||
        task->draw_it || task->popup_task || !WinInside(ms.pos.x,ms.pos.y,task))
    return FALSE;
  unlock=DocLock(doc);
  //Recalc can merge text entries, so keep coordinates instead of a pointer.
  DocRecalc(doc,RECALCF_HAS_CURSOR);
  x=doc->x;
  y=doc->y;
  WinCursorPosSet(task,ms.pos.x,ms.pos.y);
  e=doc->cur_entry;
  link=e!=doc && e->de_flags&(DOCEF_LINK|DOCEF_RIGHT_CB|DOCEF_RIGHT_MACRO|DOCEF_RIGHT_EXP);
  if (!link) {
    doc->x=x;
    doc->y=y;
    DocRecalc(doc,RECALCt_FIND_CURSOR);
    e=doc->head.next;
    while (e!=doc && !(e->type&DOCET_SEL)) e=e->next;
    if (e!=doc) disabled=0;
    if (!sys_clip_doc || sys_clip_doc->head.next==sys_clip_doc) disabled|=2;
  }
  if (unlock) DocUnlock(doc);
  if (link) {
    old_ms.rb=TRUE;
    return TRUE;
  }
  WinFocus(task);
  i=WinContextMenu(wmTermItems,4,disabled);
  if (i>=0 && TaskValidate(task) && task->task_num==num &&
        Bt(&task->task_flags,TASKf_CMD_LINE_PMT) && DocPut(task)==doc)
    TaskMsg(task,0,MSG_WIN_CONTEXT,i,0,0);
  return TRUE;
}

U0 WinMgrTask(I64)
{
  CTask *task=Fs;
  CDoc *doc;
  CDocEntry *doc_e;
  I64 x,y,z,msg_code,
	my_ms_z=0,left,top,
	old_flags=GetRFlags;
  Bool has_border;
  CCtrl *c;
  WinHorz(0,TEXT_COLS-1);
  WinVert(0,TEXT_ROWS-1);
  LBts(&Fs->display_flags,DISPLAYf_NO_BORDER);
  LBts(&Fs->display_flags,DISPLAYf_SHOW);
  gr.dc->win_task=Fs;
  Fs->win_inhibit&=~WIF_SELF_CTRLS;
  GrSetUpTables;
  scrncast.dc2_alias=DCAlias(gr.dc2);
  WinZBufUpdate;
  LBts(&sys_run_level,RLf_WINMGR);
  while (TRUE) {
    try {
wmt_start:
      if (Bt(&sys_run_level,RLf_ADAM_SERVER))
	TaskKillDying;
      WinMgrSleep;
      ConTick;
      WTTick;

      task=Fs->last_task;
      while (TRUE) {
	CLI
	if (!TaskValidate(task)) {
	  SetRFlags(old_flags);
	  goto wmt_start;
	}
	TaskDerivedValsUpdate(task,FALSE);
	task=task->last_task;
	SetRFlags(old_flags);
	if (task==Fs)
	  break;
      }
      TaskDerivedValsUpdate(Fs,FALSE);
      if (WinTopAt(ms.pos.x,ms.pos.y)) goto wmt_start;	//The desktop has the mouse

      task=Fs->last_task;
      while (TRUE) {
	CLI
	if (!TaskValidate(task)) {
	  SetRFlags(old_flags);
	  goto wmt_start;
	}
	if (WinFrameInside(ms.pos.x,ms.pos.y,task)) {
	  SetRFlags(old_flags);
	  break;
	}
	if (task==Fs) {	//Shouldn't happen
	  SetRFlags(old_flags);
	  goto wmt_start;
	}
	task=task->last_task;
	SetRFlags(old_flags);
      }

      if (Bt(&task->display_flags,DISPLAYf_NO_BORDER))
	has_border=FALSE;
      else
	has_border=TRUE;

      winmgr.show_menu=FALSE;
      sys_cur_submenu_entry=NULL;
      if (TaskValidate(sys_focus_task) &&
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_MENU)) {
	if (WinKeyNavMenu)
	  goto wmt_start;
	if (task==Fs && 0<=ms.pos.y<FONT_HEIGHT && ms_hard.installed) {
	  winmgr.show_menu=TRUE;
	  if (ms.lb && !old_ms.lb) {
	    winmgr.show_menu=TRUE;
	    while (ms.lb)
	      WinMgrSleep(TRUE);
	    if (sys_cur_submenu_entry)
	      MenuSendCur;
	    winmgr.show_menu=FALSE;
	    old_ms.lb=FALSE;
	    goto wmt_start;
	  }
	}
      }

      if (ms.rb && !old_ms.rb && !ms.lb && !(kbd.scan_code&SCF_CTRL) &&
            WinDesktopMenu(task))
        goto wmt_start;
      if (ms.rb && !old_ms.rb && !ms.lb && !(kbd.scan_code&SCF_CTRL) &&
            has_border && WinFrameHit(task,ms.pos.x,ms.pos.y)==WFH_TITLE &&
            !Bt(&task->win_inhibit,WIf_SELF_BORDER) &&
            (!TaskValidate(sys_focus_task) ||
            !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_BORDER))) {
        WinWindowMenu(task);
        goto wmt_start;
      }

      //grab scroll
      if (!Bt(&task->win_inhibit,WIf_SELF_GRAB_SCROLL) &&
	    (!TaskValidate(sys_focus_task)||
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_GRAB_SCROLL)) &&
	    kbd.scan_code&SCF_CTRL && TaskValidate(task)) {
	winmgr.grab_scroll_closed=FALSE;
	winmgr.grab_scroll=TRUE;
	while (kbd.scan_code&SCF_CTRL && TaskValidate(task) && (!ac.task ||
	      !WinInside(ms.pos.x,ms.pos.y,ac.task,FONT_WIDTH))) {
	  if (ms.lb) {
	    winmgr.grab_scroll_closed=TRUE;
	    x=ms.pos.x-task->scroll_x;
	    y=ms.pos.y-task->scroll_y;
	    z=ms.pos.z-task->scroll_z;
	    while (ms.lb && kbd.scan_code&SCF_CTRL && TaskValidate(task)) {
	      task->scroll_x=(ms.pos.x-x)&~7;
	      task->scroll_y=(ms.pos.y-y)&~7;
	      task->scroll_z=ms.pos.z-z;
	      WinMgrSleep(TRUE);
	    }
	    winmgr.grab_scroll_closed=FALSE;
	  } else if (ms.rb)  {
	    task->scroll_x=0;
	    task->scroll_y=0;
	    task->scroll_z=0;
	    WinMgrSleep(TRUE);
	  } else
	    WinMgrSleep;
	}
	winmgr.grab_scroll=FALSE;
	goto wmt_start;
      } else
	winmgr.grab_scroll=FALSE;

      if (!Bt(&task->win_inhibit,WIf_SELF_CTRLS) &&
	    (!TaskValidate(sys_focus_task)||
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_CTRLS))) {
	if (ms.lb && !old_ms.lb) {
	  c=task->next_ctrl;
	  while (c!=&task->next_ctrl) {
	    if (CtrlInside(c,ms.pos.x,ms.pos.y)) {
	      left=task->pix_left;
	      top =task->pix_top;
	      if (c->flags&CTRLF_BORDER) {
		left-=FONT_WIDTH;
		top -=FONT_HEIGHT;
	      }
	      if (c->flags&CTRLF_CAPTURE_LEFT_MS) {
		while (ms.lb && TaskValidate(task)) {
		  if (c->left_click)
		    (*c->left_click)(c,ms.pos.x-left,ms.pos.y-top,TRUE);
		  WinMgrSleep;
		}
		if (c->left_click)
		  (*c->left_click)(c,ms.pos.x-left,ms.pos.y-top,FALSE);
		old_ms.lb=FALSE;
		goto wmt_start;
	      } else {
		if (c->left_click)
		  (*c->left_click)(c,ms.pos.x-left,ms.pos.y-top,TRUE);
		old_ms.lb=TRUE;
		goto wmt_start;
	      }
	    }
	    c=c->next;
	  }
	}
	if (old_ms.lb && !ms.lb) {
	  c=task->next_ctrl;
	  while (c!=&task->next_ctrl) {
	    if (CtrlInside(c,ms.pos.x,ms.pos.y)) {
	      left=task->pix_left;
	      top =task->pix_top;
	      if (c->flags&CTRLF_BORDER) {
		left-=FONT_WIDTH;
		top -=FONT_HEIGHT;
	      }
	      if (c->left_click)
		(*c->left_click)(c,ms.pos.x-left,ms.pos.y-top,FALSE);
	      old_ms.lb=FALSE;
	      goto wmt_start;
	    }
	    c=c->next;
	  }
	}
	if (ms.rb && !old_ms.rb) {
	  c=task->next_ctrl;
	  while (c!=&task->next_ctrl) {
	    if (CtrlInside(c,ms.pos.x,ms.pos.y)) {
	      left=task->pix_left;
	      top =task->pix_top;
	      if (c->flags&CTRLF_BORDER) {
		left-=FONT_WIDTH;
		top -=FONT_HEIGHT;
	      }
	      if (c->flags&CTRLF_CAPTURE_RIGHT_MS) {
		while (ms.rb && TaskValidate(task)) {
		  if (c->right_click)
		    (*c->right_click)(c,ms.pos.x-left,ms.pos.y-top,TRUE);
		  WinMgrSleep;
		}
		if (c->right_click)
		  (*c->right_click)(c,ms.pos.x-left,ms.pos.y-top,FALSE);
		old_ms.rb=FALSE;
		goto wmt_start;
	      } else {
		if (c->right_click)
		  (*c->right_click)(c,ms.pos.x-left,ms.pos.y-top,TRUE);
		old_ms.rb=TRUE;
		goto wmt_start;
	      }
	    }
	    c=c->next;
	  }
	}
	if (old_ms.rb && !ms.rb) {
	  c=task->next_ctrl;
	  while (c!=&task->next_ctrl) {
	    if (CtrlInside(c,ms.pos.x,ms.pos.y)) {
	      left=task->pix_left;
	      top =task->pix_top;
	      if (c->flags&CTRLF_BORDER) {
		left-=FONT_WIDTH;
		top -=FONT_HEIGHT;
	      }
	      if (c->right_click)
		(*c->right_click)(c,ms.pos.x-left,ms.pos.y-top,FALSE);
	      old_ms.rb=FALSE;
	      goto wmt_start;
	    }
	    c=c->next;
	  }
	}
	if (ms.has_wheel && my_ms_z!=ms.pos.z) {
	  if (task==sys_focus_task) {
	    c=task->next_ctrl;
	    while (c!=&task->next_ctrl) {
	      if (c->wheel_chg) {
		(*c->wheel_chg)(c,ms.pos.z-my_ms_z);
		my_ms_z=ms.pos.z;
		goto wmt_start;
	      }
	      c=c->next;
	    }
	    my_ms_z=ms.pos.z;
	  } else if (!sys_focus_task)
	    my_ms_z=ms.pos.z;
	}
      }

      if (task==Fs)
	goto wmt_start;

      if (!Bt(&task->win_inhibit,WIf_SELF_MS_L)&&
	    (!TaskValidate(sys_focus_task)||
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_MS_L))) {
	if (!old_ms.lb && ms.lb) {
	  x=y=0;
	  if (doc=DocPut(task)) {
	    x=doc->x;
	    y=doc->y;
	  }
	  if (doc=WinCursorPosSet(task,ms.pos.x,ms.pos.y)) {
	    if (WinDragSel(task,doc,x,y)) {
	      old_ms.lb=FALSE;
	      goto wmt_start;
	    }
	    if (!TaskValidate(task) || DocDisplay(task)!=doc)
	      goto wmt_start;
	    DocLock(doc);
	    if (doc->doc_signature==DOC_SIGNATURE_VAL) {
	      doc_e=doc->cur_entry;
	      if (doc_e!=doc) {
		if (doc_e->de_flags & DOCEF_HAS_BORDER)
		  doc_e->de_flags|=DOCEF_SOLID_BORDER;
	      }
	    }
	    DocUnlock(doc);
	    old_ms.lb=TRUE;
	    if (ms.lb)	//Let go already? Then it's a click: see below, WinMgrSleep would lose it.
	      goto wmt_start;
	  }
	}
      }
      if (!Bt(&task->win_inhibit,WIf_SELF_MS_R)&&
	    (!TaskValidate(sys_focus_task)||
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_MS_R))) {
	if (!old_ms.rb && ms.rb) {
          if (Bt(&task->task_flags,TASKf_CMD_LINE_PMT) && WinTerminalMenu(task))
            goto wmt_start;
	  if (WinCursorPosSet(task,ms.pos.x,ms.pos.y)) {
	    old_ms.rb=TRUE;
	    goto wmt_start;
	  }
	}
      }
      if (!Bt(&task->win_inhibit,WIf_SELF_BORDER) && has_border &&
	    (!TaskValidate(sys_focus_task)||
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_BORDER))) {
	if (old_ms.lb && !ms.lb && WinFramed(task)) {
	  if (WinFrameClick(task,WinFrameHit(task,ms.pos.x,ms.pos.y))) {
	    old_ms.lb=FALSE;
	    goto wmt_start;
	  }
	} else if (old_ms.lb && !ms.lb) {
	  if (ms.pos_text.y==task->win_top-1) {
	    if (task->win_left<=ms.pos_text.x<task->win_left+4) {
	      TaskMsg(task,0,MSG_KEY_DOWN,CH_CTRLM,0x43200000432,0);
	      old_ms.lb=FALSE;
	      goto wmt_start;
	    } else if (task->win_right-2<=ms.pos_text.x<=task->win_right) {
	      WTClose(task);
	      old_ms.lb=FALSE;
	      goto wmt_start;
	    }
	  }
	}
      }
      if (!Bt(&task->win_inhibit,WIf_SELF_MS_L)&&
	    (!TaskValidate(sys_focus_task)||
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_MS_L))) {
	if (old_ms.lb && !ms.lb) {
	  if (doc=WinCursorPosSet(task,ms.pos.x,ms.pos.y,FALSE)) {
	    do msg_code=WinMgrSleep;
	    while (TaskValidate(task) && (ms.lb || ms.left_dbl_time));
	    if (TaskValidate(task)) {
	      if (msg_code==MSG_MS_L_UP) {
		if (doc->doc_signature==DOC_SIGNATURE_VAL) {
		  DocLock(doc);
		  if (TaskValidate(task)) {
		    if (doc->doc_signature==DOC_SIGNATURE_VAL) {
		      doc_e=doc->cur_entry;
		      if (doc_e!=doc) {
			if (doc_e->de_flags & DOCEF_HAS_BORDER)
			  doc_e->de_flags&=~DOCEF_SOLID_BORDER;
			if (doc_e->de_flags & (DOCEF_TREE|DOCEF_LST|
			      DOCEF_LINK|DOCEF_CHECK_COLLAPSABLE|
			      DOCEF_LEFT_CB|DOCEF_LEFT_MACRO|DOCEF_LEFT_EXP))
			  TaskMsg(task,0,MSG_KEY_DOWN,CH_SPACE,0,0);
		      }
		    }
		    DocUnlock(doc);
		  }
		}
	      } else if (msg_code==MSG_MS_L_D_UP)
		TaskMsg(task,0,MSG_KEY_DOWN,CH_ESC,0,0);
	    }
	    old_ms.lb=FALSE;
	    goto wmt_start;
	  }
	}
      }

      if (!Bt(&task->win_inhibit,WIf_SELF_MS_R)&&
	    (!TaskValidate(sys_focus_task)||
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_MS_R))) {
	if (old_ms.rb && !ms.rb) {
	  if (doc=WinCursorPosSet(task,ms.pos.x,ms.pos.y,FALSE)) {
	    do msg_code=WinMgrSleep;
	    while (TaskValidate(task) && (ms.rb || ms.right_dbl_time));
	    if (TaskValidate(task)) {
	      if (msg_code==MSG_MS_R_UP) {
		if (doc->doc_signature==DOC_SIGNATURE_VAL) {
		  DocLock(doc);
		  if (TaskValidate(task)) {
		    if (doc->doc_signature==DOC_SIGNATURE_VAL) {
		      doc_e=doc->cur_entry;
		      if (doc_e!=doc) {
			if (doc_e->de_flags&(DOCEF_LINK|
			      DOCEF_RIGHT_CB|DOCEF_RIGHT_MACRO|DOCEF_RIGHT_EXP))
			  TaskMsg(task,0,MSG_KEY_DOWN,'\n',0,0);
		      }
		    }
		    DocUnlock(doc);
		  }
		}
	      } else if (msg_code==MSG_MS_R_D_UP)
		TaskMsg(task,0,MSG_KEY_DOWN,CH_SHIFT_ESC,0,0);
	    }
	    old_ms.rb=FALSE;
	    goto wmt_start;
	  }
	}
      }

      if (!Bt(&task->win_inhibit,WIf_SELF_BORDER) && has_border &&
	    (!TaskValidate(sys_focus_task)||
	    !Bt(&sys_focus_task->win_inhibit,WIf_FOCUS_TASK_BORDER))) {
	if (ms.lb && !old_ms.lb && WinFramed(task)) {
	  if (wf_h=WinFrameHit(task,ms.pos.x,ms.pos.y)) {
	    old_ms.lb=WinFrameDrag(task,wf_h);
	    goto wmt_start;
	  }
	} else if (ms.lb && !old_ms.lb) {
	  if (task->win_top==ms.pos_text.y+1 &&
		task->win_left-1<=ms.pos_text.x<=task->win_right+1) {
	    if (task->win_left<=ms.pos_text.x<task->win_left+4) {
	      old_ms.lb=TRUE;
	      goto wmt_start;
	    }
	    if (task->win_right-2<=ms.pos_text.x<=task->win_right) {
	      old_ms.lb=TRUE;
	      goto wmt_start;
	    }
	    x=ms.pos_text.x-task->win_left;
	    if (ms.lb) {
	      WinToTop(task);
	      while (ms.lb && TaskValidate(task)) {
		WinHorz(ms.pos_text.x-x,task->win_width-1+ms.pos_text.x-x,task);
		WinVert(ms.pos_text.y+1,task->win_height+ms.pos_text.y,task);
		WinMgrSleep;
	      }
	    }
	    old_ms.lb=FALSE;
	    goto wmt_start;
	  }
	  if (task->win_left==ms.pos_text.x+1 &&
		task->win_top-1<=ms.pos_text.y<=task->win_bottom+1) {
	    y=ms.pos_text.y-task->win_top;
	    if (ms.lb) {
	      WinToTop(task);
	      while (ms.lb && TaskValidate(task)) {
		WinHorz(ms.pos_text.x+1,task->win_width+ms.pos_text.x,task);
		WinVert(ms.pos_text.y-y,
		      task->win_height-1+ms.pos_text.y-y,task);
		WinMgrSleep;
	      }
	    }
	    old_ms.lb=FALSE;
	    goto wmt_start;
	  }
	  if (task->win_right+1==ms.pos_text.x &&
		task->win_bottom+1==ms.pos_text.y) {
	    if (ms.lb) {
	      WinToTop(task);
	      while (ms.lb && TaskValidate(task)) {
		WinHorz(task->win_left,ms.pos_text.x-1,task);
		WinVert(task->win_top,ms.pos_text.y-1,task);
		WinMgrSleep;
	      }
	    }
	    old_ms.lb=FALSE;
	    goto wmt_start;
	  }
	  if (task->win_bottom==ms.pos_text.y-1 &&
		task->win_left<=ms.pos_text.x<=task->win_right) {
	    if (ms.lb) {
	      WinToTop(task);
	      while (ms.lb && TaskValidate(task)) {
		WinVert(task->win_top,ms.pos_text.y-1,task);
		WinMgrSleep;
	      }
	    }
	    old_ms.lb=FALSE;
	    goto wmt_start;
	  }
	  if (task->win_right==ms.pos_text.x-1 &&
		task->win_top<=ms.pos_text.y<=task->win_bottom) {
	    if (ms.lb) {
	      WinToTop(task);
	      while (ms.lb && TaskValidate(task)) {
		WinHorz(task->win_left,ms.pos_text.x-1,task);
		WinMgrSleep;
	      }
	    }
	    old_ms.lb=FALSE;
	    goto wmt_start;
	  }
	}
      }
    } catch {
      wmCtxOpen=FALSE;
      Beep;
      Fs->catch_except=TRUE;
      task=Fs;
    }
  }
}
