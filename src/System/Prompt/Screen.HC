//Screen.HC - the Command Prompt's text: its state and what the commands write to (docs/COMMAND-PROMPT.md).
//Nothing here draws. The text is plain letters in memory: no character in it means anything, so a name
//with a dollar sign or a percent sign is only a name. Window.HC shows it in a window; without a desktop
//another part can show the same text on the whole screen.

#define CMDP_LINES	1000		//Kept for looking back
#define CMDP_W		256		//A longer line goes on in the next
#define CMDP_IN		1024		//What can be typed on one line, with the 0
#define CMDP_PMT	(R3F_NAME_MAX+8)
#define CMDP_HIST	50
#define CMDP_KEYS	64		//Typed while a command runs

class CCmdp
{
  CR3Win *w;		//The folder, for the walled terminal's checks of paths: w->cwd, C:/Home
  U8	*dirs[26];	//Where we last were on each drive
  U8	*text;		//CMDP_LINES lines of CMDP_W bytes, used as a ring
  I64	first,lines;	//The oldest one, and how many. The last one is still being written to
  I64	col;		//How long that one is
  I64	cols,rows;	//The size of what shows it
  I64	back;		//How many rows up we look
  Bool	headless,	//Nobody looks: no waiting for keys
	yes,		//and then this is the answer to every question
	quit,stop,paging,
	copying;	//A file is being copied: Ctrl-C is looked for (Changes.HC)
  CTask	*task,		//The window's,
	*watch;		//and the one that looks beside it while a command copies
  I64	page_rows;	//Rows since the last pause of /p
  I64	keys_n,key_ch[CMDP_KEYS],key_sc[CMDP_KEYS];
  Bool	typing;		//The input line is shown
  U8	pmt[CMDP_PMT],in[CMDP_IN];
  I64	in_n,in_pos,blink;
  U8	*hist[CMDP_HIST];
  I64	hist_n,hist_at;
  U8	*tab_head,	//While Tab is pressed again: the line before the name it completes,
	*tab_tail,	//behind it,
	*tab_typed;	//and what was typed of the name
  I64	tab_i;
};

U8 *CmdpLineAt(CCmdp *c,I64 i)
{//Line i, 0 the oldest
  return c->text+(c->first+i)%CMDP_LINES*CMDP_W;
}

U0 CmdpCls(CCmdp *c)
{
  c->first=0;
  c->lines=1;
  c->col=0;
  c->back=0;
  c->page_rows=0;
  *c->text=0;
}

U0 CmdpNewLine(CCmdp *c)
{
  U8 *st;
  if (c->lines<CMDP_LINES) {
    st=CmdpLineAt(c,c->lines);
    *st=0;
    c->lines++;
  } else {
    st=CmdpLineAt(c,0);		//The oldest becomes the newest
    *st=0;
    c->first=(c->first+1)%CMDP_LINES;
  }
  c->col=0;
}

Bool CmdpNoDesktop()
{//Started by number 2 or 3 of the start menu
  return sys_boot_blk==2 || sys_boot_blk==3;
}

Bool CmdpStopped(CCmdp *c)
{//Did the person press Ctrl-C, or close the window, while a command runs? Other keys are kept for later
  I64 ch,sc;
  if (!c->headless)
    while (ScanKey(&ch,&sc)) {
      if (ch==CH_CTRLC) c->stop=TRUE;
      else if (ch==CH_SHIFT_ESC) c->stop=c->quit=TRUE;
      else if (c->keys_n<CMDP_KEYS) {
	c->key_ch[c->keys_n]=ch;
	c->key_sc[c->keys_n]=sc;
	c->keys_n++;
      }
    }
  return c->stop;
}

Bool CmdpKey(CCmdp *c,I64 *_ch,I64 *_sc)
{//The next key, if there is one: first those that came while a command ran
  I64 i;
  if (c->keys_n) {
    *_ch=c->key_ch[0];
    *_sc=c->key_sc[0];
    c->keys_n--;
    for (i=0;i<c->keys_n;i++) {
      c->key_ch[i]=c->key_ch[i+1];
      c->key_sc[i]=c->key_sc[i+1];
    }
    return TRUE;
  }
  return ScanKey(_ch,_sc);
}

U0 CmdpPause(CCmdp *c)
{//A page of /p is full: wait for a key
  I64 ch,sc;
  U8 *st;
  st=CmdpLineAt(c,c->lines-1);
  StrCpy(st,"Press a key to go on . . .");
  c->col=StrLen(st);
  while (!c->stop) {
    if (CmdpKey(c,&ch,&sc)) {
      if (ch==CH_CTRLC) c->stop=TRUE;
      else if (ch==CH_SHIFT_ESC) c->stop=c->quit=TRUE;
      if (ch || sc.u8[0]!=SC_SHIFT && sc.u8[0]!=SC_CTRL && sc.u8[0]!=SC_ALT) break;
    } else
      Sleep(20);
  }
  *st=0;
  c->col=0;
  c->page_rows=0;
}

U0 CmdpEnded(CCmdp *c)
{//A line is full or ends: count it for /p, and let the window show it now and then
  I64 n=c->col;
  CmdpNewLine(c);
  c->back=0;
  if (c->headless) return;
  if (c->paging) {
    if (c->cols>0) c->page_rows+=MaxI64(1,(n+c->cols-1)/c->cols);
    else c->page_rows++;
    if (c->page_rows>=c->rows-1) CmdpPause(c);
  }
  if (!(c->lines&15)) {
    CmdpStopped(c);
    Yield;
  }
}

U0 CmdpPut(CCmdp *c,U8 *s)
{//Write text, as it is. \n ends a line, a tab goes on to the next eighth column
  U8 *line;
  I64 ch,n;
  while ((ch=*s++) && !c->stop) {
    if (ch=='\n') CmdpEnded(c);
    else if (ch!='\r') {
      n=1;
      if (ch=='\t') {
	ch=CH_SPACE;
	n=8-(c->col&7);
      } else if (ch==CH_SHIFT_SPACE) ch=CH_SPACE;
      else if (ch<CH_SPACE || ch==127) ch='.';
      while (n--) {
	//With /p a line that wraps may not run over the page: it is ended where the page is full
	if (c->col>=CMDP_W-1 || c->paging && !c->headless && c->rows>1 && c->col==c->cols*(c->rows-1-c->page_rows))
	  CmdpEnded(c);
	line=CmdpLineAt(c,c->lines-1);
	line[c->col++]=ch;
	line[c->col]=0;
      }
    }
  }
}

U0 CmdpPrint(CCmdp *c,U8 *fmt,...)
{
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  CmdpPut(c,st);
  Free(st);
}

U8 *CmdpShow(U8 *path)
{//A path as it is shown here, with \. Free it
  U8 *res=StrNew(path),*s;
  for (s=res;*s;s++)
    if (*s=='/') *s='\\';
  return res;
}

U8 *CmdpTextGet(CCmdp *c)
{//Everything that is kept, as lines of text. Free it
  I64 i;
  U8 *res=MAlloc(c->lines*(CMDP_W+1)+1),*d=res,*s;
  for (i=0;i<c->lines;i++) {
    for (s=CmdpLineAt(c,i);*s;) *d++=*s++;
    if (i<c->lines-1) *d++='\n';
  }
  *d=0;
  return res;
}

CCmdp *CmdpNew()
{//A prompt in C:/Home
  CCmdp *c=CAlloc(sizeof(CCmdp));
  CR3Win *w=CAlloc(sizeof(CR3Win));
  U8 *home;
  w->cwd=StrNew("C:/");
  w->files=StrNew("C:/Home/Ring3/Files/CommandLine");
  //The person's files are on C, also when safe mode from BIOS started from D
  home=R3ShellAbs(w,StrNew("C:/Home"));
  if (!home || !FileFind(home,,FUF_JUST_DIRS)) {
    Free(home);
    home=R3ShellAbs(w,StrNew("~"));
  }
  if (home) {
    Free(w->cwd);
    w->cwd=home;
  }
  c->w=w;
  c->text=CAlloc(CMDP_LINES*CMDP_W);
  c->cols=80;
  c->rows=25;
  CmdpCls(c);
  return c;
}

U0 CmdpDel(CCmdp *c)
{
  I64 i;
  for (i=0;i<26;i++) Free(c->dirs[i]);
  for (i=0;i<c->hist_n;i++) Free(c->hist[i]);
  Free(c->tab_head);
  Free(c->tab_tail);
  Free(c->tab_typed);
  Free(c->w->cwd);
  Free(c->w->files);
  Free(c->w);
  Free(c->text);
  Free(c);
}
