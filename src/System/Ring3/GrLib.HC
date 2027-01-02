//GrLib.HC - drawing, mouse, keys and the window for programs in ring 3. The drawing sources are the
//system's own, compiled into the program. It draws in its own memory; Refresh hands the picture over.
//Its window begins at 0,0 for it, wherever it is on the screen.
#define TEXT_ROWS	(GR_HEIGHT/FONT_HEIGHT)
#define TEXT_COLS	(GR_WIDTH/FONT_WIDTH)
#include "::/System/Adam/Gr/GrCls"
#define GR_DC	R3_DC
#include "::/System/Adam/Gr/Gr.HH"
extern U0 Refresh(I64 cnt=1,Bool force=FALSE);
extern I64 GrBlot3(CDC *dc,I64 x1,I64 y1,I64 z1,CDC *img);
extern I64 *Mat4x4New(I64 *src,CTask *mem_task=NULL);
#include "::/System/Adam/Gr/GrPalStd"
U0 GrPaletteGet(CBGR48 *bgr48)
{//The screen's colors are the system's: a program gets the usual ones
  MemCpy(bgr48,gr_palette_std,COLORS_NUM*sizeof(CBGR48));
}
#include "::/System/Adam/Gr/GrAsm"
#include "::/System/Adam/Gr/GrDC"
#include "::/System/Adam/Gr/GrMath"
Bool Option(I64 num,Bool val)
{//The drawing files set compiler options for the system. Here R3Make did, before them
  no_warn num,val;
  return FALSE;
}
#include "::/System/Adam/AMath"
#include "::/System/Adam/Gr/GrBitMap"
#include "::/System/Adam/Gr/GrBrush"
#include "::/System/Adam/Gr/GrPrimatives"
#include "::/System/Adam/Gr/GrComposites"

CR3Io r3_io;
//Full color: the program has a layer of its own, and the system's sources draw in it
#define TC_MARK	0x80
U32 *gr32=NULL;		//Made when something is drawn in it
U8 *gr32_dirty=NULL;
CBGR48 efi_bgr[COLORS_NUM];
Bool Gr32On()
{//Does the screen show full color?
  if (!r3_io.color) return FALSE;
  if (!gr32) {
    GrPaletteGet(efi_bgr);
    gr32_dirty=CAlloc(GR_HEIGHT);
    gr32=CAlloc(GR_WIDTH*GR_HEIGHT*sizeof(U32));
  }
  return TRUE;
}
Bool IsPixCovered0(CTask *task,I64 x,I64 y)
{//The system looks after what lies over its window
  no_warn task,x,y;
  return FALSE;
}
#include "::/System/Adam/Gr/Gr32"
#include "::/System/Adam/Gr/GrFont"
#include "::/System/Adam/Gr/GrBox"
I64 r3_theme=0;
U32 r3_colors[TH_NUM];
U0 (*fp_r3_odes)()=NULL;	//AppLib: what moves by itself
#include "::/System/Ring3/TaskLib"
Bool r3_ctrl_busy=FALSE,r3_was_lb=FALSE,r3_was_rb=FALSE;
CCtrl *r3_ctrl_l=NULL,*r3_ctrl_r=NULL;	//The buttons went down on these
I64 r3_was_z=0;
CCtrl *R3CtrlAt(CCtrl *it=NULL)
{//The control under the mouse, or 'it' if it's still there
  CCtrl *c,*head=&adam_task->next_ctrl;
  for (c=head->next;c!=head;c=c->next)
    if (it) {
      if (c==it) return c;
    } else if (c->flags&CTRLF_SHOW) {
      if (c->inside_ctrl) {
	if ((*c->inside_ctrl)(c,ms.pos.x,ms.pos.y)) return c;
      } else if (c->scrn_left<=ms.pos.x<=c->scrn_right && c->scrn_top<=ms.pos.y<=c->scrn_bottom)
	return c;
    }
  return NULL;
}
U0 R3Ctrls()
{//The program's own controls in its window: where they are, and clicks on them, as WinMgr does it
  CCtrl *c,*head=&adam_task->next_ctrl;
  Bool first;
  if (r3_ctrl_busy) return;
  r3_ctrl_busy=TRUE;
  for (c=head->next;c!=head;c=c->next) {
    if (c->update_derived_vals) (*c->update_derived_vals)(c);
    c->scrn_left=c->left;
    c->scrn_right=c->right;
    c->scrn_top=c->top;
    c->scrn_bottom=c->bottom;
  }
  first=ms.lb && !r3_was_lb;
  if (first) r3_ctrl_l=R3CtrlAt;
  else if (r3_ctrl_l) r3_ctrl_l=R3CtrlAt(r3_ctrl_l);
  r3_was_lb=ms.lb;
  if (c=r3_ctrl_l) {
    if (!ms.lb) r3_ctrl_l=NULL;
    if (c->left_click && (first || !ms.lb || c->flags&CTRLF_CAPTURE_LEFT_MS))
      (*c->left_click)(c,ms.pos.x,ms.pos.y,ms.lb);
  }
  first=ms.rb && !r3_was_rb;
  if (first) r3_ctrl_r=R3CtrlAt;
  else if (r3_ctrl_r) r3_ctrl_r=R3CtrlAt(r3_ctrl_r);
  r3_was_rb=ms.rb;
  if (c=r3_ctrl_r) {
    if (!ms.rb) r3_ctrl_r=NULL;
    if (c->right_click && (first || !ms.rb || c->flags&CTRLF_CAPTURE_RIGHT_MS))
      (*c->right_click)(c,ms.pos.x,ms.pos.y,ms.rb);
  }
  if (r3_was_z!=ms.pos.z) {
    for (c=head->next;c!=head;c=c->next)
      if (c->wheel_chg) {
	(*c->wheel_chg)(c,ms.pos.z-r3_was_z);
	break;
      }
    r3_was_z=ms.pos.z;
  }
  r3_ctrl_busy=FALSE;
}
U0 R3State(U8 *buf=NULL,I64 stride=0,I64 w=0,I64 h=0)
{//Hand over a picture (and wait for the refresh) or none; then the mouse, the keys and the window
  CTask *t;
  I64 i;
  r3_io.buf=buf;
  r3_io.stride=stride;
  r3_io.w=w;
  r3_io.h=h;
  r3_io.full=gr32;
  r3_io.draws=adam_task->draw_it!=NULL;
  r3_io.attr=adam_task->text_attr;
  R3Sys(R3S_FRAME,&r3_io);
  if (r3_theme!=r3_io.theme) {
    r3_theme=r3_io.theme;
    R3Sys(R3S_WIN,R3W_THEME,r3_colors);
    ThemeSet(r3_colors);
  }
  t=adam_task;	//Its other tasks have the same window
  t->text_attr=r3_io.attr;	//The window's, until the program sets its own
  if (r3_io.win_w) {
    t->pix_right=MinI64(r3_io.win_w,GR_WIDTH)-1;
    t->pix_bottom=MinI64(r3_io.win_h,GR_HEIGHT)-1;
  } else {	//No window: the whole picture
    t->pix_right=GR_WIDTH-1;
    t->pix_bottom=GR_HEIGHT-1;
  }
  t->pix_width=t->pix_right+1;
  t->pix_height=t->pix_bottom+1;
  t->win_right=t->pix_right/FONT_WIDTH;
  t->win_bottom=t->pix_bottom/FONT_HEIGHT;
  t->win_width=t->win_right+1;
  t->win_height=t->win_bottom+1;
  if (Fs!=t) {
    Fs->pix_right=t->pix_right;
    Fs->pix_bottom=t->pix_bottom;
    Fs->pix_width=t->pix_width;
    Fs->pix_height=t->pix_height;
    Fs->win_right=t->win_right;
    Fs->win_bottom=t->win_bottom;
    Fs->win_width=t->win_width;
    Fs->win_height=t->win_height;
  }
  ms.pos.x=r3_io.ms_x;
  ms.pos.y=r3_io.ms_y;
  ms.pos.z=r3_io.ms_z;
  ms.pos_text.x=ms.pos.x/FONT_WIDTH;
  ms.pos_text.y=ms.pos.y/FONT_HEIGHT;
  ms.lb=r3_io.lb;
  ms.rb=r3_io.rb;
  cnts.jiffies=r3_io.jiffies;
  for (i=0;i<8;i++)
    kbd.down_bitmap[i]=r3_io.keys[i];
  R3Ctrls;
}

I64 R3Peek(CDC *dc=GR_DC,I64 x,I64 y)
{//GrPeek of a program: a dot where nothing was drawn has the window's color, as in the system
  I64 c=GrPeek(dc,x,y);
  if (c==TRANSPARENT) c=adam_task->text_attr>>4&15;
  return c;
}

#include "::/System/Adam/Gr/ProgressBars"
U0 ProgressBarsRst(U8 *path=NULL)
{//None any more
  no_warn path;
  MemSet(sys_progresses,0,sizeof(sys_progresses));
}

Bool r3_in_picture=FALSE;
I64 r3_text_empty=-1;	//What an empty cell of gr.text_base is; -1: not filled yet
U0 R3TextBase(CDC *dc,I64 empty)
{//Letters that draw_it put in gr.text_base the last time. As in the system, pictures go over them.
//A cell that is still empty was left alone
  U32 *src=gr.text_base;
  I64 row,col,ch,c=dc->color;
  U8 st[2];
  st[1]=0;
  for (row=0;row<TEXT_ROWS;row++)
    for (col=0;col<TEXT_COLS;col++,src++)
      if ((ch=*src)!=empty) {
	if (ch&ATTRF_INVERT) ch=ch&0xFF|(ch>>8&15)<<12|(ch>>12&15)<<8;
	dc->color=ch>>12&15;
	GrRect(dc,col*FONT_WIDTH,row*FONT_HEIGHT,FONT_WIDTH,FONT_HEIGHT);
	dc->color=ch>>8&15;
	st[0]=ch;
	if (st[0]>CH_SPACE) GrPrint(dc,col*FONT_WIDTH,row*FONT_HEIGHT,"%s",st);
      }
  dc->color=c;
}

U0 R3Picture(Bool nowait)
{//Show what was drawn. The picture that stays (gr.dc) lies over the one draw_it makes each time
  CDC *dc;
  CCtrl *c,*head=&adam_task->next_ctrl;
  U8 *src,*dst;
  I64 x,y,w,h,empty=(adam_task->text_attr>>4&15)<<12;
  if (r3_in_picture) return;	//draw_it waits for something
  r3_in_picture=TRUE;
  if (!r3_io.win_w) R3State;	//The first time: how large is the window?
  w=MinI64(r3_io.win_w,GR_WIDTH);
  h=MinI64(r3_io.win_h,GR_HEIGHT);
  if (fp_r3_odes) (*fp_r3_odes)();
  if (adam_task->draw_it || head->next!=head) {
    DCFill(gr.dc2);
    dc=DCAlias(gr.dc2,adam_task);
    if (r3_text_empty==empty) R3TextBase(dc,empty);
    r3_text_empty=empty;
    MemSetU32(gr.text_base,empty,TEXT_ROWS*TEXT_COLS);
    if (adam_task->draw_it) (*adam_task->draw_it)(adam_task,dc);
    DCDel(dc);
    for (y=0;y<h;y++) {
      src=gr.dc->body+y*gr.dc->width_internal;
      dst=gr.dc2->body+y*gr.dc2->width_internal;
      for (x=0;x<w;x++,src++,dst++)
	if (*src!=TRANSPARENT) *dst=*src;
    }
    dc=DCAlias(gr.dc2,adam_task);
    DrawProgressBars(dc);
    DCDel(dc);
    if (head->next!=head) {//Its controls lie over everything
      dc=DCAlias(gr.dc2,adam_task);
      for (c=head->next;c!=head;c=c->next)
	if (c->flags&CTRLF_SHOW && c->draw_it) (*c->draw_it)(dc,c);
      DCDel(dc);
    }
    dc=gr.dc2;
  } else
    dc=gr.dc;
  r3_io.nowait=nowait;
  if (w) R3State(dc->body,dc->width_internal,w,h);
  r3_picture_at=cnts.jiffies+JIFFY_FREQ/30;
  r3_in_picture=FALSE;
}

U0 Refresh(I64 cnt=1,Bool force=FALSE)
{
  no_warn force;	//It always comes at once
  do {
    R3Picture(FALSE);
    if (Fs->next_task!=Fs) Yield;	//The others had to wait
  } while (--cnt>0);
}

I64 ScanMsg(I64 *_arg1=NULL,I64 *_arg2=NULL,I64 mask=~1,CTask *task=NULL)
{//The next message, or 0
  I64 a[2],res=R3Sys(R3S_MSG,mask,FALSE,a);
  no_warn task;
  if (_arg1) *_arg1=a[0];
  if (_arg2) *_arg2=a[1];
  return res;
}
I64 GetMsg(I64 *_arg1=NULL,I64 *_arg2=NULL,I64 mask=~1,CTask *task=NULL)
{//Wait for a message. Its picture goes on meanwhile
  I64 res;
  while (!(res=ScanMsg(_arg1,_arg2,mask,task)))
    Refresh;
  return res;
}
Bool ScanKey(I64 *_ch=NULL,I64 *_scan_code=NULL,Bool echo=FALSE)
{
  no_warn echo;
  return ScanMsg(_ch,_scan_code,1<<MSG_KEY_DOWN)!=0;
}
I64 GetKey(I64 *_scan_code=NULL,Bool echo=FALSE,Bool raw_cursor=FALSE)
{
  I64 ch;
  no_warn raw_cursor;
  GetMsg(&ch,_scan_code,1<<MSG_KEY_DOWN);
  if (echo) PutChars(ch);
  return ch;
}
I64 FlushMsgs(CTask *task=NULL)
{
  I64 n=0;
  no_warn task;
  while (ScanMsg) n++;
  return n;
}

CScrnCastGlbls scrncast;	//Only ona, its note that sounds: some wait for the end of it
U0 Snd(I8 ona=0)
{
  scrncast.ona=ona;
  R3Sys(R3S_SND,ona);
}
U0 Beep(I8 ona=62,Bool busy=FALSE)
{
  no_warn busy;
  Snd(ona);
  Sleep(500);
  Snd;
  Sleep(200);
}
F64 tS()
{//Seconds since the start
  R3State;
  if (!r3_io.win_w) {	//No window
    R3Time;
    return ToF64(cnts.jiffies)/JIFFY_FREQ;
  }
  return r3_io.time;
}
CDate R3Now()
{//Lib.HC: Now
  R3State;
  return r3_io.now;
}

U0 WinMax(CTask *task=NULL)
{
  no_warn task;
  R3Sys(R3S_WIN,R3W_MAX);
  R3State;
}
Bool WinHorz(I64 left,I64 right,CTask *task=NULL)
{
  Bool res=R3Sys(R3S_WIN,R3W_HORZ,left,right);
  no_warn task;
  R3State;
  return res;
}
Bool WinVert(I64 top,I64 bottom,CTask *task=NULL)
{
  Bool res=R3Sys(R3S_WIN,R3W_VERT,top,bottom);
  no_warn task;
  R3State;
  return res;
}
Bool WinBorder(Bool val=OFF,CTask *task=NULL)
{
  Bool res=R3Sys(R3S_WIN,R3W_BORDER,val);
  no_warn task;
  R3State;
  return res;
}
U0 ProgHelp(U8 *filename=NULL)
{//The page for Help on This Program
  R3Sys(R3S_WIN,R3W_HELP,filename);
}
U0 WinTallNew()
{
  R3Sys(R3S_WIN,R3W_TALL);
}
U0 WinSize(I64 l,I64 r,I64 t,I64 b)
{
  R3Sys(R3S_WIN,R3W_SIZE,l&0xFFFF|(r&0xFFFF)<<16|(t&0xFFFF)<<32|b<<48);
  R3State;
}
U0 DocClear(CDoc *doc=NULL,Bool clear_holds=FALSE)
{
  no_warn doc,clear_holds;
  R3Sys(R3S_WIN,R3W_CLEAR);
}
U0 WinTitle(U8 *st)
{
  R3Sys(R3S_WIN,R3W_TITLE,st);
}

U0 R3GrInit()
{
  gr.scrn_zoom=1;
  gr.to_8_bits	=MAlloc(256*sizeof(I64));
  gr.to_8_colors=MAlloc(256*sizeof(I64));
  gr.win_z_buf=CAlloc(TEXT_ROWS*TEXT_COLS*sizeof(U16));
  gr.text_base=CAlloc(TEXT_ROWS*TEXT_COLS*sizeof(U32));
  gr.tall_font=CAlloc(R3_FONT_SIZE);	//GrPutCharTall
  R3Sys(R3S_WIN,R3W_FONT,gr.tall_font);
  GrBrushesInit;
  gr.dc=R3_DC;
  MemCpy(gr.dc,DCNew(GR_WIDTH,GR_HEIGHT),sizeof(CDC));
  gr.dc->flags|=DCF_SCRN_BITMAP|DCF_ON_TOP;
  gr.dc2=DCNew(GR_WIDTH,GR_HEIGHT);
  gr.dc2->flags|=DCF_SCRN_BITMAP;
  DCFill;
  Fs->next_ode=Fs->last_ode=&Fs->next_ode;
  LBts(&Fs->display_flags,DISPLAYf_SHOW);
  R3State;
  if (r3_io.win_w) fp_r3_picture=&R3Picture;
}
R3GrInit;
#include "::/System/Ring3/AppLib"
;
