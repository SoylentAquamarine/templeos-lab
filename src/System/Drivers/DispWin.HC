#help_index "Devices;Display"
//DispWin.HC - Display settings, in the Settings folder: screen size, colours, display driver.
//Laid out like Windows 95's Display Properties, drawn with the system font.
//
//How a new screen size is used (docs/VIDEO.md, step 3):
//- "Screen size" is the size CalicOS draws at. The display driver enlarges it to fill the screen,
//  as a flat screen does, so the slider offers the usual sizes up to the screen's own.
//- Only the firmware can change the screen's own mode, and only before CalicOS starts. The UEFI
//  loader writes the modes it offers into TOSLOAD.TXT ("GOP modes"); those are on the slider
//  too, and the loader picks the smallest mode that holds the size asked for.
//- From 1920 by 1080 up there is a second choice with everything twice as large: "1920x1080/2". Only a
//  loader from 2027 on knows it, and says so with mode bit 7.
//- Apply writes VIDEONEW.TXT and restarts. The loader uses that file once and deletes it.
//- After the restart DispTrialCheck asks "Keep this screen size?". Yes writes VIDEO.TXT, which
//  the loader uses from then on. No, or no answer in 20 seconds, restarts with the old size.
//  So a size that leaves the screen dark goes away by itself at the next start.
//Boot menu 4 and 5 in the loader start with a plain 640x480 picture whatever is saved.

#include "::/System/Boot/BootPath"

#define DW_MODES	32
#define DW_MAX_W	1920	//GrSizeInit in the kernel draws at most this size
#define DW_MAX_H	1200
#define DW_HALF		128	//LDRm_HALF, CEfiFb.mode
#define DW_SLOW		0.15	//Seconds for a complete picture: above this moving a window is no fun
#define DW_W		448	//Window inside, pixels
#define DW_H		328

#define DW_HELP	"::/System/Help/Display.DD"

#define DW_STD	12
I64 dw_std[DW_STD*2]={640,480, 800,600, 1024,768, 1152,864, 1280,720, 1280,800,
	1280,960, 1280,1024, 1440,900, 1600,900, 1680,1050, 1920,1080};
I64 dw_n=0,dw_w[DW_MODES],dw_h[DW_MODES],dw_sel=0,dw_cur=0;
I64 dw_div[DW_MODES];	//Drawn at the size divided by this, so everything is that much larger
I64 dw_own_w=0,dw_own_h=0;	//The screen's own size, as far as the loader knew it
U8 dw_msg[80];

I64 DwRoom(I64 i)
{//How many dots are drawn
  return (dw_w[i]/dw_div[i])*(dw_h[i]/dw_div[i]);
}

U0 DwModeAdd(I64 w,I64 h,I64 div=1)
{
  I64 i;
  if (w/div<640 || h/div<480 || w/div>DW_MAX_W || h/div>DW_MAX_H || dw_n>=DW_MODES) return;
  for (i=0;i<dw_n;i++)
    if (dw_w[i]==w && dw_h[i]==h && dw_div[i]==div) return;
  i=dw_n++;
  while (i>0 && DwRoom(i-1)>(w/div)*(h/div)) { //Least room first
    dw_w[i]=dw_w[i-1];
    dw_h[i]=dw_h[i-1];
    dw_div[i]=dw_div[i-1];
    i--;
  }
  dw_w[i]=w;
  dw_h[i]=h;
  dw_div[i]=div;
}

I64 DwScrW()
{//The screen's own size, not the drawing size (which is in whole 8x8 cells).
  if (efi_fb) return efi_fb->width;
  return GR_WIDTH;
}

I64 DwScrH()
{
  if (efi_fb) return efi_fb->height;
  return GR_HEIGHT;
}

I64 DwDiv()
{//How many times the picture is enlarged, if that is a whole number and a size asked for. Else 1
  I64 d;
  if (efi_fb && efi_fb->draw_w)
    for (d=2;d<=4;d++)
      if (efi_fb->width/d==efi_fb->draw_w && efi_fb->height/d==efi_fb->draw_h) return d;
  return 1;
}

U0 DwSize(U8 *st)
{//The size in use, as VIDEO.TXT has it
  if (DwDiv>1)
    StrPrint(st,"%dx%d/%d\n",DwScrW,DwScrH,DwDiv);
  else if (efi_fb && efi_fb->draw_w)	//Not the screen's: the loader may have found only a larger mode
    StrPrint(st,"%dx%d\n",efi_fb->draw_w,efi_fb->draw_h);
  else
    StrPrint(st,"%dx%d\n",DwScrW,DwScrH);
}

U0 DwModes()
{//Read the loader's list: "GOP modes (current 2): 640x480/1 800x600/1 ...". /0 and /1 are
//the pixel layouts the kernel can draw into; others are left out.
  U8 path[32],*f,*p;
  I64 i,w,h,fmt,now=-1,n=0;
  BootFilePath(path,'C',"TOSLOAD.TXT");
  f=BootRead(path);
  dw_n=dw_own_w=dw_own_h=0;
  if (f && efi_fb) {
    p=StrMatch("GOP modes",f);
    if (p && !StrNCmp(p,"GOP modes (current ",19)) now=Str2I64(p+19,10);	//As the firmware had it
    if (p) p=StrFirstOcc(p,":");
    while (p && *p && *p!='\n' && *p!='\r') {
      while (*p==':' || *p==' ') p++;
      w=Str2I64(p,10,&p);
      if (*p!='x') break;
      p++;
      h=Str2I64(p,10,&p);
      fmt=9;
      if (*p=='/') {
	p++;
	fmt=Str2I64(p,10,&p);
      }
      if (fmt<=1) {
	DwModeAdd(w,h);
	if (h>=1080 && efi_fb->mode&DW_HALF) DwModeAdd(w,h,2);
      }
      if (n==now) {
	dw_own_w=w;
	dw_own_h=h;
      }
      n++;
    }
    p=StrMatch("Screen's own size ",f);	//A newer loader asks the monitor
    if (p) {
      dw_own_w=Str2I64(p+18,10,&p);
      dw_own_h=Str2I64(p+1,10);
    }
  }
  Free(f);
  if (efi_fb)
    for (i=0;i<DW_STD;i++)
      if (dw_std[i*2]<=DwScrW && dw_std[i*2+1]<=DwScrH)
	DwModeAdd(dw_std[i*2],dw_std[i*2+1]);
  if (DwDiv>1)
    DwModeAdd(DwScrW,DwScrH,DwDiv);
  else
    DwModeAdd(DwScrW,DwScrH);
  if (!dw_n) DwModeAdd(640,480);
  dw_cur=0;
  for (i=0;i<dw_n;i++) //The drawing size is in whole 8x8 cells: 1440x900 draws 1440x896
    if ((dw_w[i]/dw_div[i]&~7)==GR_WIDTH && (dw_h[i]/dw_div[i]&~7)==GR_HEIGHT && dw_div[i]==DwDiv)
      dw_cur=i;
  dw_sel=dw_cur;
}

//************************************ Drawing
U0 DwBox(CDC *dc,I64 x,I64 y,I64 w,I64 h,I64 c)
{
  ThRect(dc,x,y,w,h,c);
}

U0 DwRaised(CDC *dc,I64 x,I64 y,I64 w,I64 h)
{//A Windows 95 button face: light top-left, dark bottom-right.
  DwBox(dc,x,y,w,h,TH_FRAME);
  DwBox(dc,x,y,w-1,h-1,TH_LIGHT);
  DwBox(dc,x+1,y+1,w-2,h-2,TH_SHADOW);
  DwBox(dc,x+1,y+1,w-3,h-3,TH_BUTTON);
}

U0 DwSunken(CDC *dc,I64 x,I64 y,I64 w,I64 h,I64 c=TH_WINDOW)
{//A text box or list: dark top-left, light bottom-right.
  DwBox(dc,x,y,w,h,TH_LIGHT);
  DwBox(dc,x,y,w-1,h-1,TH_SHADOW);
  DwBox(dc,x+1,y+1,w-2,h-2,TH_BUTTON);
  DwBox(dc,x+1,y+1,w-3,h-3,TH_FRAME);
  DwBox(dc,x+2,y+2,w-4,h-4,c);
}

I64 DwLen(U8 *st)
{
  return GrSmoothLen(st,FALSE);
}

U0 DwText(CDC *dc,I64 x,I64 y,I64 c,U8 *fmt,...)
{//y is the top of an 8-dot letter; the smooth ones are taller and stand around the same line.
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  GrSmooth(dc,x,y-4,st,c,FALSE);
  Free(st);
}

U0 DwGroup(CDC *dc,I64 x,I64 y,I64 w,I64 h,U8 *title)
{//An etched frame with its title on the top line.
  DwBox(dc,x,y,w,h,TH_SHADOW);
  DwBox(dc,x+1,y+1,w-1,h-1,TH_LIGHT);
  DwBox(dc,x+1,y+1,w-3,h-3,TH_SHADOW);
  DwBox(dc,x+2,y+2,w-4,h-4,TH_BUTTON);
  DwBox(dc,x+6,y-4,DwLen(title)+4,9,TH_BUTTON);
  DwText(dc,x+8,y-4,TH_BUTTON_TEXT,"%s",title);
}

U0 DwButton(CDC *dc,I64 x,I64 y,U8 *text)
{
  DwRaised(dc,x,y,76,22);
  DwText(dc,x+38-DwLen(text)/2,y+7,TH_BUTTON_TEXT,"%s",text);
}

U0 DwMonitor(CDC *dc,I64 cx,I64 y)
{//A monitor whose screen has the shape of the chosen size.
  I64 sw=120,sh=120*dw_h[dw_sel]/dw_w[dw_sel],x=cx-sw/2-10;
  if (sh>84) {
    sh=84;
    sw=84*dw_w[dw_sel]/dw_h[dw_sel];
    x=cx-sw/2-10;
  }
  DwRaised(dc,x,y,sw+20,sh+20);
  DwBox(dc,x+8,y+8,sw+4,sh+4,BLACK);
  DwBox(dc,x+10,y+10,sw,sh,CYAN);
  DwBox(dc,x+10,y+10+sh-6,sw,6,LTGRAY);
  DwBox(dc,x+11,y+10+sh-5,10,4,BLUE);
  DwBox(dc,x+14,y+14,8,6,WHITE);
  DwBox(dc,x+14,y+24,8,6,YELLOW);
  DwBox(dc,cx-26,y+sh+20,32,6,DKGRAY);
  DwBox(dc,cx-36,y+sh+26,52,4,LTGRAY);
  DwBox(dc,x+sw+12,y+sh+12,4,3,LTGREEN);
}

U8 *DwDrvName()
{
  if (disp_drv) return disp_drv->name;
  return "none";
}

U0 DwDraw(CTask *,CDC *dc)
{
  I64 i,x;
  U8 *st;
  F64 slow;
  DwBox(dc,0,0,DW_W,DW_H,TH_BUTTON);
  DwRaised(dc,4,20,DW_W-8,DW_H-58);
  DwBox(dc,8,4,72,18,TH_BUTTON);	//The one tab, joined to the page
  DwBox(dc,8,4,72,1,TH_LIGHT);
  DwBox(dc,8,4,1,17,TH_LIGHT);
  DwBox(dc,79,5,1,16,TH_SHADOW);
  DwText(dc,12,9,TH_BUTTON_TEXT,"Settings");
  DwBox(dc,9,20,70,2,TH_BUTTON);
  DwMonitor(dc,DW_W/2,30);

  DwGroup(dc,12,160,200,92,"Colours");
  if (Gr32On)
    DwText(dc,22,180,TH_BUTTON_TEXT,"Full colour");
  else
    DwText(dc,22,180,TH_BUTTON_TEXT,"16 colours");
  for (i=0;i<16;i++)
    DwBox(dc,24+i*11,200,10,10,i);
  if (Gr32On)
    DwText(dc,22,222,TH_GRAY_TEXT,"For older programs");
  else
    DwText(dc,22,222,TH_GRAY_TEXT,"Full colour: start with UEFI");

  DwGroup(dc,224,160,212,92,"Screen size");
  DwText(dc,234,174,TH_BUTTON_TEXT,"Less");
  DwText(dc,392,174,TH_BUTTON_TEXT,"More");
  DwSunken(dc,240,196,180,4,TH_BUTTON);
  for (i=0;i<dw_n;i++) {
    x=240;
    if (dw_n>1) x=240+i*176/(dw_n-1);
    DwBox(dc,x+1,210,1,4,TH_BUTTON_TEXT);
  }
  x=240;
  if (dw_n>1) x=240+dw_sel*176/(dw_n-1);
  DwRaised(dc,x-4,188,11,20);
  if (dw_div[dw_sel]>1)
    st=MStrPrint("%d by %d, doubled",dw_w[dw_sel],dw_h[dw_sel]);
  else
    st=MStrPrint("%d by %d dots",dw_w[dw_sel],dw_h[dw_sel]);
  DwText(dc,330-DwLen(st)/2,222,TH_BUTTON_TEXT,"%s",st);
  Free(st);
  slow=efi_full_s;	//One complete picture, now and with the chosen size
  if (efi_fb) slow*=ToF64(dw_w[dw_sel]*dw_h[dw_sel])/(efi_fb->width*efi_fb->height);
  if (slow>DW_SLOW && dw_sel!=dw_cur)
    DwText(dc,234,238,ThInk(RED,TH_BUTTON,TH_BUTTON_TEXT),"Slow: %0.1f s for a full picture",slow);
  else if (dw_sel==dw_cur)
    DwText(dc,234,238,TH_GRAY_TEXT,"In use now");
  else if (dw_w[dw_sel]==dw_own_w && dw_h[dw_sel]==dw_own_h)
    DwText(dc,234,238,ThInk(BLUE,TH_BUTTON,TH_BUTTON_TEXT),"The screen's own. Takes a restart");
  else
    DwText(dc,234,238,ThInk(BLUE,TH_BUTTON,TH_BUTTON_TEXT),"A new size takes a restart");

  DwText(dc,14,262,TH_BUTTON_TEXT,"Display driver:");
  DwText(dc,142,262,TH_BUTTON_TEXT,"%s",DwDrvName);

  DwText(dc,14,278,ThInk(BLUE,TH_BUTTON,TH_BUTTON_TEXT),"%s",dw_msg);
  DwButton(dc,8,DW_H-30+8,"Help");
  DwButton(dc,DW_W-248,DW_H-30+8,"OK");
  DwButton(dc,DW_W-166,DW_H-30+8,"Cancel");
  DwButton(dc,DW_W-84,DW_H-30+8,"Apply");
}

//************************************ Choices
Bool DwApply()
{//TRUE if it is restarting.
  U8 st[32],path[32];
  if (dw_sel==dw_cur) {
    StrCpy(dw_msg,"Nothing to change.");
    return FALSE;
  }
  if (!efi_fb) {
    StrCpy(dw_msg,"Old BIOS start: 640x480 only.");
    return FALSE;
  }
  if (dw_div[dw_sel]>1)
    StrPrint(st,"%dx%d/%d\n",dw_w[dw_sel],dw_h[dw_sel],dw_div[dw_sel]);
  else
    StrPrint(st,"%dx%d\n",dw_w[dw_sel],dw_h[dw_sel]);
  BootFilePath(path,'C',"VIDEONEW.TXT");
  if (!FileWrite(path,st,StrLen(st))) {
    StrCpy(dw_msg,"Could not save the trial size.");
    return FALSE;
  }
  if (PopUpNoYes("Restart now to try the new screen size?\n\n"
	"If the screen stays dark, wait: it goes back\nto the old size by itself.\n")) {
    ShutDown(SD_RESTART|SDF_PERSON,0,"Display settings");
    return TRUE;
  }
  StrCpy(dw_msg,"Saved: the new size is tried at the next start.");
  return FALSE;
}

Bool DwClick(I64 x,I64 y)
{//A click inside the window. TRUE: close it.
  if (DW_H-22<=y<DW_H) {
    if (DW_W-248<=x<DW_W-172) { //OK
      DwApply;
      return TRUE;
    }
    if (DW_W-166<=x<DW_W-90) return TRUE; //Cancel
    if (DW_W-84<=x<DW_W-8) DwApply;
    if (8<=x<84) WFHelpOpen(StrNew(DW_HELP));
    return FALSE;
  }
  if (230<=x<430 && 184<=y<214 && dw_n>1) {
    dw_sel=ClampI64(((x-240)*(dw_n-1)+88)/176,0,dw_n-1);
    *dw_msg=0;
    return FALSE;
  }
  return FALSE;
}

public U0 DispWin()
{//The Display settings window. Run it in its own window: see DispOpen.
  I64 a1,a2;
  DwModes;
  *dw_msg=0;
  ProgHelp(DW_HELP);
  DocClear;
  DocCursor(OFF);
  Fs->draw_it=&DwDraw;
  while (TRUE) {
    switch (GetMsg(&a1,&a2,1<<MSG_KEY_DOWN|1<<MSG_MS_L_UP)) {
      case MSG_KEY_DOWN:
	if (a1==CH_ESC || a1==CH_SHIFT_ESC) goto dw_done;
	if (a1=='\n') {
	  DwApply;
	  goto dw_done;
	}
	if (a2.u8[0]==SC_CURSOR_LEFT && dw_sel>0) dw_sel--;
	if (a2.u8[0]==SC_CURSOR_RIGHT && dw_sel<dw_n-1) dw_sel++;
	break;
      case MSG_MS_L_UP:
	if (DwClick(a1,a2)) goto dw_done;
	break;
    }
  }
dw_done:
  ProgHelp;
  Fs->draw_it=NULL;
  DocCursor(ON);
}

U0 DispOpen(I64)
{//In the Control Panel's own window, sized to fit the page.
  WinHorz(Fs->win_left,Fs->win_left+DW_W/8-1);
  WinVert(Fs->win_top,Fs->win_top+DW_H/8-1);
  DispWin;
}

U0 DispPic(CDC *dc,I64 x,I64 y,I64)
{//The Settings icon: a small monitor, 64 by 40.
  IcwBox(dc,x+14,y+2,36,28,BLACK);
  IcwBox(dc,x+16,y+4,32,22,CYAN);
  IcwBox(dc,x+16,y+22,32,4,LTGRAY);
  IcwBox(dc,x+28,y+30,8,4,DKGRAY);
  IcwBox(dc,x+22,y+34,20,3,DKGRAY);
}

U0 DispStatus(U8 *st,I64)
{
  StrPrint(st,"%dx%d",DwScrW,DwScrH);
}

//************************************ A size on trial
I64 DwKeep1()
{//"Keep this screen size?" with a countdown. 1: keep. Click a line, or press Y or N.
  I64 msg,a1,a2,i,row;
  F64 end=tS+20;
  WinHorz(TEXT_COLS/2-20,TEXT_COLS/2+20);
  i=6*WinRowHeight(Fs)/FONT_HEIGHT;
  WinVert(TEXT_ROWS/2-i,TEXT_ROWS/2+i);
  WinToTop;
  WinFocus;
  while (tS<end) {
    DocClear;
    "$$PURPLE$$Display$$FG$$\n\n"
	"The screen is now %d by %d.\n\nKeep this size?\n\n"
	"$$BG,LTGREEN$$  Y   Yes, keep it  $$BG$$\n\n"
	"$$BG,LTRED$$  N   No, go back    $$BG$$\n\n"
	"Going back in %d seconds.\n",DwScrW,DwScrH,ToI64(end-tS);
    for (i=0;i<10;i++) {
      if (msg=ScanMsg(&a1,&a2,1<<MSG_KEY_DOWN|1<<MSG_MS_L_UP)) {
	if (msg==MSG_KEY_DOWN) {
	  if (a1=='y' || a1=='Y' || a1=='\n') return 1;
	  if (a1=='n' || a1=='N' || a1==CH_ESC) return 0;
	} else {
	  row=a2/WinRowHeight(Fs);	//Lines 6 and 8 are the two answers
	  if (row==6) return 1;
	  if (row==8) return 0;
	}
      }
      Sleep(100);
    }
  }
  return 0;
}

I64 DwKeep()
{//A question that can't be shown is a no: perhaps nobody can see this screen
  I64 res=0;
  try {
    WinTallNew;
    WinTitle("Display");
    res=DwKeep1;
  } catch {
    Fs->catch_except=TRUE;
    res=0;
  }
  return res;
}

U0 DwTrialBack()
{//Nobody said yes. Also when this task or its question ends in any other way: see DwTrialTask
  Fs->task_end_cb=NULL;
  if (!Bt(&sd_busy,0)) {	//Else it restarts or switches off already, and takes the old size then
    LogPut(LP_SCREEN,LL_NOTE,"The new screen size wasn't kept. Back to the old one, with a restart");
    ShutDown(SD_RESTART|SDF_MUST,0,"Display settings (back to the old size)");
  }
  Exit;
}

U0 DwTrialTask(I64)
{
  U8 st[32],path[32];
  Bool saved=FALSE;
  Fs->task_end_cb=&DwTrialBack;	//If the question's window is closed or ends by an error, this task ends with it
  Sleep(4000); //Let the desktop come up first
  if (PopUp("DwKeep;",Fs)!=1) DwTrialBack;
  Fs->task_end_cb=NULL;
  try {
    DwSize(st);
    BootFilePath(path,'C',"VIDEO.TXT");
    saved=FileWrite(path,st,StrLen(st))!=0;
  } catch
    Fs->catch_except=TRUE;
  if (!saved) PopUpOk("Could not save the screen size.");
}

U0 DispTrialCheck()
{//The loader marks a size from VIDEONEW.TXT as on trial (mode bit 1).
  if (efi_fb && efi_fb->mode&2)
    Spawn(&DwTrialTask,NULL,"Display trial");
}

SettingAdd("Display","Screen size, colours, driver",&DispPic,&DispOpen,&DispStatus);
DispTrialCheck;
