//Window.HC - the Command Prompt's window: one colour on black, a plain font and a blinking underline, the
//line being typed, earlier lines, Tab for names of files. The text itself is in Screen.HC, and what the
//commands do in Commands.HC.

#define CMDP_FG		LTGRAY

CCmdp *cmdp_front=NULL;		//The one that was started last, and its task: CmdpScreenText
CTask *cmdp_front_task=NULL;
I64 cmdp_front_num;
Bool cmdp_drawn=FALSE;	//A prompt has drawn itself: CmdpBoot waits for that

//================================ The picture

U0 CmdpRow(CTask *task,CDC *dc,I64 x,I64 y,U8 *s,I64 n,Bool tall,Bool chars)
{//chars: a text screen (safe mode from BIOS). x and y are then places for letters, not dots
  I64 i;
  if (chars) {
    TextLenStr(task,x,y,n,(BLACK<<4|CMDP_FG)<<8,s);
    return;
  }
  for (i=0;i<n;i++)
    if (tall) GrPutCharTall(dc,x+i*FONT_WIDTH,y,s[i]);
    else GrPutChar(dc,x+i*FONT_WIDTH,y,s[i]);
}

U0 CmdpDraw(CTask *task,CDC *dc)
{//The window manager asks. The last line goes on with the prompt and what is typed
  CCmdp *c=task->user_data(CCmdp *);
  I64 x0=-task->scroll_x,y0=-task->scroll_y,h=FONT_HEIGHT,cols,rows,i,n,r,row,total,cur,last,skip,top;
  U8 *tail,*s;
  Bool tall=Bt(&task->display_flags,DISPLAYf_TALL_TEXT),chars=!Bt(&sys_run_level,RLf_VGA);
  I64 w=FONT_WIDTH;
  if (!c) return;
  if (tall) h*=2;
  if (chars) {
    tall=FALSE;
    w=h=1;
    x0=y0=0;
  }
  cols=ClampI64((task->pix_right-task->pix_left+1)/FONT_WIDTH,1,CMDP_W);
  rows=MaxI64((task->pix_bottom-task->pix_top+1)/h,1);
  if (chars) {
    cols=ClampI64(task->win_right-task->win_left+1,1,CMDP_W);
    rows=MaxI64(task->win_bottom-task->win_top+1,1);
  }
  c->cols=cols;
  c->rows=rows;
  if (chars)
    TextRect(task->win_left,task->win_right,task->win_top,task->win_bottom,(BLACK<<4|CMDP_FG)<<8+' ');
  else {
    dc->color=BLACK;
    GrRect(dc,x0,y0,task->pix_right-task->pix_left+1,task->pix_bottom-task->pix_top+1);
    dc->color=CMDP_FG;
  }
  tail=MAlloc(CMDP_W+CMDP_PMT+CMDP_IN);
  StrCpy(tail,CmdpLineAt(c,c->lines-1));
  cur=0;
  if (c->typing) {
    StrCpy(tail+StrLen(tail),c->pmt);
    cur=StrLen(tail)+c->in_pos;
    StrCpy(tail+StrLen(tail),c->in);
  }
  //Rows of all lines, to know where the top one is
  n=StrLen(tail);
  if (c->typing) n=MaxI64(n,cur+1);
  last=MaxI64(1,(n+cols-1)/cols);
  total=last;
  for (i=0;i<c->lines-1;i++)
    total+=MaxI64(1,(StrLen(CmdpLineAt(c,i))+cols-1)/cols);
  c->back=ClampI64(c->back,0,MaxI64(0,total-rows));
  top=MaxI64(0,total-rows-c->back);	//The first row shown
  row=0;
  for (i=0;i<c->lines && row<top+rows;i++) {
    if (i<c->lines-1) s=CmdpLineAt(c,i);
    else s=tail;
    n=StrLen(s);
    if (i<c->lines-1) r=MaxI64(1,(n+cols-1)/cols);
    else r=last;
    for (skip=MaxI64(0,top-row);skip<r && row+skip<top+rows;skip++)
      if (skip*cols<n)
	CmdpRow(task,dc,x0,y0+(row+skip-top)*h,s+skip*cols,MinI64(cols,n-skip*cols),tall,chars);
    if (i==c->lines-1 && c->typing && !((cnts.jiffies-c->blink)/(JIFFY_FREQ/2)&1) &&
	  row+cur/cols>=top && row+cur/cols<top+rows) {
      if (chars)
	TextLenStr(task,cur%cols,row+cur/cols-top,1,(BLACK<<4|CMDP_FG)<<8,"_");
      else
	GrRect(dc,x0+cur%cols*w,y0+(row+cur/cols-top+1)*h-2,FONT_WIDTH,2);
    }
    row+=r;
  }
  Free(tail);
  cmdp_drawn=TRUE;
}

//================================ Earlier lines and Tab

U0 CmdpSetLine(CCmdp *c,U8 *st)
{
  I64 n=MinI64(StrLen(st),CMDP_IN-1);
  MemCpy(c->in,st,n);
  c->in[n]=0;
  c->in_n=c->in_pos=n;
}

U0 CmdpTabEnd(CCmdp *c)
{
  Free(c->tab_head);
  Free(c->tab_tail);
  Free(c->tab_typed);
  c->tab_head=c->tab_tail=c->tab_typed=NULL;
}

U0 CmdpTab(CCmdp *c)
{//Complete the name that ends at the cursor. Again: the next one that fits
  U8 *s,*word=c->in,*dir,*leaf,*abs,*st,*head,*found,*open;
  Bool in=FALSE,quoted,dirs;
  CDirEntry *list=NULL,**ar;
  I64 n,i;
  if (!c->tab_head) {
    for (s=c->in;s<c->in+c->in_pos;s++)
      if (*s=='"') in=!in;
      else if (*s==CH_SPACE && !in) word=s+1;
    c->tab_head=CAlloc(word-c->in+1);
    MemCpy(c->tab_head,c->in,word-c->in);
    c->tab_tail=StrNew(c->in+c->in_pos);
    c->tab_i=-1;
    c->tab_typed=CAlloc(c->in_pos+1);	//The name as typed, without quotes
    for (s=word,open=c->tab_typed;s<c->in+c->in_pos;s++)
      if (*s!='"') *open++=*s;
  }
  head=c->tab_head;
  st=StrNew(c->tab_typed);
  for (s=st,leaf=st;*s;s++)
    if (*s=='/' || *s=='\\' || *s==':' && s==st+1) leaf=s+1;
  dir=CAlloc(leaf-st+2);
  MemCpy(dir,st,leaf-st);
  if (!*dir) StrCpy(dir,".");
  if (abs=CmdpAbs(c,dir)) {
    if (CmdpIsDir(abs)) {
      dirs=!StrNICmp(head,"cd ",3) || !StrNICmp(head,"chdir ",6);
      found=MStrPrint("%s*",leaf);
      ar=CmdpList(c,abs,found,&list,&n);
      Free(found);
      if (dirs)
	for (i=0;i<n;i++)
	  if (!(ar[i]->attr&RS_ATTR_DIR)) n=i;	//The folders come first
      if (n) {
	c->tab_i=(c->tab_i+1)%n;
	found=CAlloc(leaf-st+StrLen(CmdpLeaf(ar[c->tab_i]))+1);
	MemCpy(found,st,leaf-st);
	StrCpy(found+(leaf-st),CmdpLeaf(ar[c->tab_i]));
	quoted=StrOcc(found,CH_SPACE)>0;
	if (quoted) open="\"";
	else open="";
	s=MStrPrint("%s%s%s%s%s",head,open,found,open,c->tab_tail);
	if (StrLen(s)<CMDP_IN) {	//A name that doesn't fit whole is not put in
	  CmdpSetLine(c,s);
	  c->in_pos=MaxI64(0,c->in_n-StrLen(c->tab_tail));
	}
	Free(s);
	Free(found);
      }
      Free(ar);
      DirTreeDel(list);
    }
    Free(abs);
  }
  Free(dir);
  Free(st);
}

U0 CmdpRemember(CCmdp *c,U8 *line)
{
  I64 i;
  if (!*line || c->hist_n && !StrCmp(c->hist[c->hist_n-1],line)) return;
  if (c->hist_n==CMDP_HIST) {
    Free(c->hist[0]);
    for (i=1;i<CMDP_HIST;i++) c->hist[i-1]=c->hist[i];
    c->hist_n--;
  }
  c->hist[c->hist_n++]=StrNew(line);
}

//================================ Typing

U0 CmdpPromptSet(CCmdp *c)
{
  U8 *show=CmdpShow(c->w->cwd);
  StrPrint(c->pmt,"%.*s>",CMDP_PMT-2,show);
  Free(show);
}

U0 CmdpEnter(CCmdp *c)
{//The line is done: it stays on the screen, and is carried out
  U8 *line=StrNew(c->in),*s=line;
  c->typing=FALSE;
  c->back=0;
  CmdpPut(c,c->pmt);
  CmdpPut(c,line);
  CmdpPut(c,"\n");
  CmdpRemember(c,line);
  CmdpSetLine(c,"");
  c->hist_at=c->hist_n;
  CmdpRunLine(c,line);
  CmdpWatchEnd(c);
  while (*s==CH_SPACE) s++;
  if (*s && c->lines>1) {//An empty line behind what a command did. Not after cls
    if (c->col) CmdpPut(c,"\n");
    CmdpPut(c,"\n");
  }
  Free(line);
  CmdpPromptSet(c);
  c->typing=TRUE;
}

U0 CmdpInsert(CCmdp *c,I64 ch)
{//One letter into the line being typed
  I64 k;
  if (ch==CH_SHIFT_SPACE) ch=CH_SPACE;
  if (ch>=CH_SPACE && ch!=127 && c->in_n<CMDP_IN-1) {
    for (k=c->in_n+1;k>c->in_pos;k--) c->in[k]=c->in[k-1];	//From the end: the two overlap
    c->in[c->in_pos++]=ch;
    c->in_n++;
  }
}

U8 *CmdpClipText()
{//The clipboard as plain text, lines ended by \n: only its letters, nothing that does anything. Free it
  CDoc noreg *doc=sys_clip_doc;
  CDocEntry *e;
  Bool noreg unlock=DocLock(doc);
  U8 *res=NULL,*d,*st;
  I64 n=1;
  try {
    for (e=doc->head.next;e!=doc;e=e->next) {
      n++;
      if (e->de_flags&DOCEF_TAG && e->tag) n+=StrLen(e->tag);
    }
    d=res=MAlloc(n);
    for (e=doc->head.next;e!=doc;e=e->next)
      if (e->type_u8==DOCT_NEW_LINE) *d++='\n';
      else if (e->type_u8==DOCT_TAB) *d++=CH_SPACE;
      else if (e->de_flags&DOCEF_TAG && (st=e->tag))
	while (*st) *d++=*st++;
    *d=0;
  } catch
    if (unlock) DocUnlock(doc);
  if (unlock) DocUnlock(doc);
  return res;
}

U0 CmdpPaste(CCmdp *c)
{//The first line goes into the line being typed, and waits there for Enter. Nothing pasted runs by itself
  U8 *text=CmdpClipText(),*s;
  I64 more=0,n=0;
  Bool words=FALSE;
  if (!text) return;
  for (s=text;*s && *s!='\n';s++)
    if (*s>=CH_SPACE && *s!=127) n++;
  if (c->in_n+n>CMDP_IN-1) {//Cut off it could be another command: none of it then
    CmdpPut(c,"What was copied is too long for the line. Nothing was pasted.\n");
    Free(text);
    return;
  }
  for (s=text;*s && *s!='\n';s++) CmdpInsert(c,*s);
  for (;*s;s++)	//Lines with something on them behind the first
    if (*s=='\n') words=FALSE;
    else if (!words && *s>CH_SPACE) {
      words=TRUE;
      more++;
    }
  if (more==1) CmdpPut(c,"Only the first line was pasted. One more line was left out.\n");
  else if (more) CmdpPrint(c,"Only the first line was pasted. %d more lines were left out.\n",more);
  Free(text);
}

U0 CmdpKeyDo(CCmdp *c,I64 ch,I64 sc)
{
  I64 k=sc.u8[0];
  if (!ch && (k==SC_SHIFT || k==SC_CTRL || k==SC_ALT || k==SC_CAPS)) return;
  c->blink=cnts.jiffies;
  if (ch!='\t') CmdpTabEnd(c);
  if (!ch && (k==SC_PAGE_UP || k==SC_PAGE_DOWN)) {
    if (k==SC_PAGE_UP) c->back+=MaxI64(1,c->rows-1);
    else c->back=MaxI64(0,c->back-MaxI64(1,c->rows-1));
    return;
  }
  c->back=0;
  if (ch==CH_CTRLV && !(sc&SCF_SHIFT) || k==SC_INS && sc&SCF_SHIFT && !(sc&(SCF_CTRL|SCF_ALT))) {
    CmdpPaste(c);	//As in the editor
    return;
  }
  switch (ch) {
    case 0:
      switch (k) {
	case SC_CURSOR_UP:
	  if (c->hist_at>0) CmdpSetLine(c,c->hist[--c->hist_at]);
	  break;
	case SC_CURSOR_DOWN:
	  if (c->hist_at<c->hist_n) c->hist_at++;
	  if (c->hist_at<c->hist_n) CmdpSetLine(c,c->hist[c->hist_at]);
	  else CmdpSetLine(c,"");
	  break;
	case SC_CURSOR_LEFT:
	  if (c->in_pos>0) c->in_pos--;
	  break;
	case SC_CURSOR_RIGHT:
	  if (c->in_pos<c->in_n) c->in_pos++;
	  break;
	case SC_HOME: c->in_pos=0; break;
	case SC_END: c->in_pos=c->in_n; break;
	case SC_DELETE:
	  if (c->in_pos<c->in_n) {
	    MemCpy(c->in+c->in_pos,c->in+c->in_pos+1,c->in_n-c->in_pos);
	    c->in_n--;
	  }
	  break;
      }
      break;
    case '\n': CmdpEnter(c); break;
    case '\t': CmdpTab(c); break;
    case CH_ESC: CmdpSetLine(c,""); break;
    case CH_SHIFT_ESC: c->quit=TRUE; break;
    case CH_CTRLC:
      c->typing=FALSE;
      CmdpPut(c,c->pmt);
      CmdpPut(c,c->in);
      CmdpPut(c,"^C\n\n");
      CmdpSetLine(c,"");
      c->hist_at=c->hist_n;
      c->typing=TRUE;
      break;
    case CH_BACKSPACE:
      if (c->in_pos>0) {
	MemCpy(c->in+c->in_pos-1,c->in+c->in_pos,c->in_n-c->in_pos+1);
	c->in_pos--;
	c->in_n--;
      }
      break;
    default:
      CmdpInsert(c,ch);
  }
}

//================================ The window

U0 CmdpNoScrollBar()
{//The frame's scroll bar is for a document: hide it, and keep it from taking the wheel
  CCtrl *ctrl=Fs->next_ctrl;
  while (ctrl!=&Fs->next_ctrl) {
    if (ctrl->type==CTRLT_WIN_VSCROLL || ctrl->type==CTRLT_WIN_HSCROLL) {
      ctrl->flags&=~CTRLF_SHOW;
      ctrl->wheel_chg=NULL;
    }
    ctrl=ctrl->next;
  }
}

U0 CmdpGreet(CCmdp *c)
{
  CmdpVersion(c);
  CmdpPut(c,"Type help for a list of commands.\n\n");
}

public U0 CmdPromptHere()
{//Be a Command Prompt in this window, until exit or Shift-Esc
  CCmdp *c=CmdpNew;
  I64 ch,sc,z=ms.pos.z,old_user=Fs->user_data;
  Bool old_silent=Silent(ON);
  CmdpGreet(c);
  CmdpPromptSet(c);
  c->typing=TRUE;
  c->task=Fs;
  Fs->user_data=c;
  Fs->draw_it=&CmdpDraw;
  cmdp_front=c;
  cmdp_front_task=Fs;
  cmdp_front_num=Fs->task_num;
  while (!c->quit) {
    try {
      CmdpNoScrollBar;
      while (!c->quit && CmdpKey(c,&ch,&sc))
	CmdpKeyDo(c,ch,sc);
      if (ms.pos.z!=z) {//The wheel looks back
	if (Fs==sys_focus_task) c->back=MaxI64(0,c->back-3*(ms.pos.z-z));
	z=ms.pos.z;
      }
      if (!c->quit) Sleep(10);
    } catch {//Ctrl-Alt-C
      Fs->catch_except=TRUE;
      c->typing=TRUE;
    }
  }
  Fs->draw_it=NULL;
  Fs->user_data=old_user;
  if (cmdp_front==c) cmdp_front=NULL;
  Silent(old_silent);
  CmdpTabEnd(c);
  CmdpDel(c);
}

public Bool CmdpBoot()
{//The Command Prompt on the whole screen, when the computer starts without a desktop (StartUp/Once.HC).
//FALSE: it didn't come up, and its window is gone again
  CTask *task;
  I64 i,num;
  cmdp_drawn=FALSE;
  task=User("WinBorder(OFF);WinHorz(0,TEXT_COLS-1);WinVert(0,TEXT_ROWS-1);DocClear;CmdPromptHere;Exit;\n");
  num=task->task_num;
  for (i=0;i<1500 && !cmdp_drawn;i++)	//15 s at the most
    Sleep(10);
  Sleep(500);	//It has to live on
  if (cmdp_drawn && TaskValidate(task) && task->task_num==num && cmdp_front_task==task) {
    //No list of words over the prompt. The start-up's other half turns it on when its words are read
    //(AutoComplete/ACInit.HC): off again after that
    for (i=0;i<1500 && !Bt(&sys_run_level,RLf_AUTO_COMPLETE);i++)
      Sleep(10);
    Sleep(500);
    AutoComplete(OFF);
    return TRUE;
  }
  if (TaskValidate(task) && task->task_num==num) {
    task->draw_it=NULL;
    Kill(task);
  }
  return FALSE;
}

public U0 CmdPrompt()
{//The Command Prompt, in a window of its own
  U8 *look=WinNewLook;
  User("WinBorder(ON);WinSize(10,76,5,50);%sWinTitle(\"Command Prompt\");DocClear;CmdPromptHere;Exit;\n",look);
  Free(look);
}

//================================ Without a window

public U8 *CmdpRun(U8 *lines,Bool yes=FALSE)
{//What the window would show after these lines, typed into a new prompt in C:/Home, with no window: for
//tests. No waiting at /p. Every question is written down and answered with yes. Nothing is started. Free it
  CCmdp *c=CmdpNew;
  U8 *res,*s=lines,*e,*one;
  Bool old_silent=Silent(ON);
  c->headless=TRUE;
  c->yes=yes;
  CmdpPromptSet(c);
  while (*s && !c->quit) {
    for (e=s;*e && *e!='\n';e++);
    one=CAlloc(e-s+1);
    MemCpy(one,s,e-s);
    if (e-s<CMDP_IN) CmdpSetLine(c,one);
    else CmdpSetLine(c,"");
    if (e-s<CMDP_IN) CmdpEnter(c);
    else CmdpRunLine(c,one);	//Longer than can be typed: as the language takes it
    Free(one);
    if (*e) e++;
    s=e;
  }
  res=CmdpTextGet(c);
  Silent(old_silent);
  CmdpDel(c);
  return res;
}

public U8 *CmdpScreenText()
{//What the last started window holds. Free it
  U8 *res,*all,*in;
  CCmdp *c=cmdp_front;
  if (!c || !TaskValidate(cmdp_front_task) || cmdp_front_task->task_num!=cmdp_front_num)
    return StrNew("");		//A window that was ended took its text with it
  all=CmdpTextGet(c);
  if (c->typing) in=MStrPrint("%s%s%s",all,c->pmt,c->in);
  else in=StrNew(all);
  res=in;
  Free(all);
  return res;
}
