#help_index "Settings"
//IconWin.HC - a window with pictures to double-click. Settings and Hardware both use it.
//
//Fill in a list of CIcon and a CIconWin, then call IconWinRun(). It uses the current window
//until ESC, and adapts to its width. It can be used inside itself: Settings opens Hardware.
//
//The draw functions (pic, status) run in the window manager's task many times a second. Keep them
//short, and never wait or print in them.

#define ICW_W		120	//One icon takes this much room
#define ICW_H		84
#define ICW_HEAD	24	//Title bar
#define ICW_FOOT	26

public class CIcon
{
  U8	*name,*info;		//info: the line at the bottom. May be NULL.
  U0	(*pic)(CDC *dc,I64 x,I64 y,I64 data);	//Picture, 64 by 40
  U0	(*status)(U8 *st,I64 data);		//Text below the name, at most 14 characters. NULL: none
  U0	(*open)(I64 data);			//Double-click
  I64	data;			//For the functions above
};

public class CIconWin
{
  U8	*title;
  CIcon *icons;
  I64	num,sel,cols;
  Bool	(*key)(CIconWin *w,I64 ch);	//Other keys. NULL: none
};

public U0 IcwBox(CDC *dc,I64 x,I64 y,I64 w,I64 h,I64 color)
{//Draw a filled box.
  dc->color=color;
  GrRect(dc,x,y,w,h);
}

U0 IcwPanel(CDC *dc,I64 x,I64 y,I64 w,I64 h)
{//Raised gray panel, like the classic desktop
  IcwBox(dc,x,y,w,h,LTGRAY);
  IcwBox(dc,x,y,w,1,WHITE);
  IcwBox(dc,x,y,1,h,WHITE);
  IcwBox(dc,x,y+h-1,w,1,DKGRAY);
  IcwBox(dc,x+w-1,y,1,h,DKGRAY);
}

U0 IcwText(CDC *dc,I64 x,I64 y,U8 *st,I64 color)
{//Centered in one icon's room
  dc->color=color;
  GrPrint(dc,x+(ICW_W-StrLen(st)*FONT_WIDTH)/2,y,"%s",st);
}

I64 IcwLeft(CTask *task,CIconWin *w)
{//Left edge, so that the icons sit in the middle
  return (task->pix_width-w->cols*ICW_W)/2;
}

U0 IcwDraw(CTask *task,CDC *dc)
{
  CIconWin *w=task->user_data;
  CIcon *c;
  I64 i,x,y,pw=task->pix_width,ph=task->pix_height,left;
  U8 st[64];
  if (!w)
    return;
  w->cols=MaxI64(1,pw/ICW_W);
  left=IcwLeft(task,w);
  IcwBox(dc,0,0,pw,ph,WHITE);
  IcwBox(dc,0,0,pw,ICW_HEAD-4,BLUE);
  dc->color=WHITE;
  GrPrint(dc,8,6,"%s",w->title);
  for (i=0;i<w->num;i++) {
    c=&w->icons[i];
    x=left+(i%w->cols)*ICW_W;
    y=ICW_HEAD+(i/w->cols)*ICW_H;
    if (i==w->sel) {
      IcwBox(dc,x+3,y,ICW_W-6,ICW_H-4,BLUE);
      IcwBox(dc,x+5,y+2,ICW_W-10,ICW_H-8,LTGRAY);
    }
    (*c->pic)(dc,x+(ICW_W-64)/2,y+8,c->data);
    IcwText(dc,x,y+54,c->name,BLACK);
    if (c->status) {
      *st=0;
      (*c->status)(st,c->data);
      IcwText(dc,x,y+66,st,BLUE);
    }
  }
  IcwPanel(dc,0,ph-ICW_FOOT,pw,ICW_FOOT);
  dc->color=BLACK;
  if (0<=w->sel<w->num && w->icons[w->sel].info)
    GrPrint(dc,6,ph-ICW_FOOT+4,"%s",w->icons[w->sel].info);
  dc->color=DKGRAY;
  GrPrint(dc,6,ph-ICW_FOOT+14,"Double-click: open  ESC: close");
}

U0 IcwOpen(CIconWin *w)
{
  if (0<=w->sel<w->num && w->icons[w->sel].open)
    (*w->icons[w->sel].open)(w->icons[w->sel].data);
}

public U0 IconWinRun(CIconWin *w)
{//Show the window until ESC. Mouse, or arrows and ENTER.
  I64 a1,a2,msg,sc,i,old_data=Fs->user_data;
  Bool quit=FALSE;
  w->cols=1;
  SettingsPush;
  AutoComplete;
  DocCursor;
  DocClear;
  Fs->user_data=w;
  Fs->draw_it=&IcwDraw;
  try {
    while (!quit) {
      msg=GetMsg(&a1,&a2,1<<MSG_KEY_DOWN|1<<MSG_MS_L_DOWN|1<<MSG_MS_L_D_DOWN);
      switch (msg) {
	case MSG_MS_L_DOWN:
	case MSG_MS_L_D_DOWN:
	  i=-1;
	  a1-=IcwLeft(Fs,w);
	  if (ICW_HEAD<=a2<Fs->pix_height-ICW_FOOT && 0<=a1<w->cols*ICW_W)
	    i=(a2-ICW_HEAD)/ICW_H*w->cols+a1/ICW_W;
	  if (0<=i<w->num) {
	    w->sel=i;
	    if (msg==MSG_MS_L_D_DOWN) {
	      IcwOpen(w);
	      FlushMsgs;
	    }
	  }
	  break;
	case MSG_KEY_DOWN:
	  sc=a2.u8[0];
	  switch (a1) {
	    case CH_ESC:
	    case CH_SHIFT_ESC:
	      quit=TRUE;
	      break;
	    case '\n':
	      IcwOpen(w);
	      break;
	    case 0:
	      i=w->sel;
	      if (sc==SC_CURSOR_RIGHT)
		i++;
	      else if (sc==SC_CURSOR_LEFT)
		i--;
	      else if (sc==SC_CURSOR_DOWN)
		i+=w->cols;
	      else if (sc==SC_CURSOR_UP)
		i-=w->cols;
	      if (0<=i<w->num)
		w->sel=i;
	      break;
	    default:
	      if (w->key)
		(*w->key)(w,a1);
	  }
	  break;
      }
    }
  } catch
    Fs->catch_except=TRUE;		//CTRL-ALT-C also closes it
  Fs->draw_it=NULL;
  Fs->user_data=old_data;
  SettingsPop;
}
