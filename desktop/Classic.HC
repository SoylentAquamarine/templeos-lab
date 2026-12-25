// Classic desktop for TempleOS 5.03. Run in a fresh terminal.
I64 cdPick=0;
Bool cdFramed=FALSE,cdPressed=FALSE;
Bool cdMenu=FALSE,cdShow=TRUE;
U8 *cdNames[6]={"Terminal","Files","Games","Music","Manual","System"};
U8 *cdInfo[6]={"HolyC command prompt","Browse local drives","Browse game sources","Open Psalmody","Read the welcome guide","View system resources"};

Bool cdRead=FALSE;
I64 cdLine=0;

U0 CDBox(CDC *d,I64 x,I64 y,I64 w,I64 h,I64 c)
{
  d->color=c;
  GrRect(d,x,y,w,h);
}

I64 CDWidth(U8 *s)
{
  I64 w=0;
  while (*s) w+=cdAdvance[*s++-32+95];
  return w;
}

U8 cdShades[4]={15,7,8,0};
U0 CDLabel(CDC *d,I64 x,I64 y,U8 *s,I64 c,Bool bold=TRUE)
{
  I64 i,j,k,b,v;

  d->color=c;
  while (*s) {
    k=*s++-32+95*bold;
    for (j=0;j<20;j++) {
      b=cdRows[k*20+j];
      i=0;
      while (b) {
        v=b&3;
        if (!bold && c==BLACK && v) {
          d->color=cdShades[v];
          GrPlot(d,x+i-1,y+j-2);
        } else if (v>=2) GrPlot(d,x+i-1,y+j-2);
        b=b>>2;
        i++;
      }
    }
    x+=cdAdvance[k];
  }
}

U0 CDPanel(CDC *d,I64 x,I64 y,I64 w,I64 h,Bool down=FALSE)
{
  CDBox(d,x,y,w,h,BLACK+down*(WHITE-BLACK));
  CDBox(d,x,y,w-1,h-1,WHITE+down*(DKGRAY-WHITE));
  CDBox(d,x+1,y+1,w-2,h-2,DKGRAY+down*(LTGRAY-DKGRAY));
  CDBox(d,x+2,y+2,w-4,h-4,LTGRAY);
}

U0 CDIcon(CDC *d,I64 x,I64 y,I64 n)
{
  I64 i;
  switch (n) {
    case 0:
      CDPanel(d,x,y,36,26);
      CDBox(d,x+4,y+4,28,18,BLACK);
      d->color=LTGREEN;
      GrPrint(d,x+7,y+8,">_");
      CDBox(d,x+10,y+26,16,4,DKGRAY);
      CDBox(d,x+5,y+30,26,2,WHITE);
      break;
    case 1:
      CDBox(d,x,y+3,16,8,BROWN);
      CDBox(d,x,y+8,36,23,BLACK);
      CDBox(d,x+1,y+8,34,21,YELLOW);
      CDBox(d,x+3,y+11,30,13,WHITE);
      CDBox(d,x+1,y+15,34,14,BROWN);
      CDBox(d,x+1,y+16,33,12,YELLOW);
      break;
    case 2:
      CDPanel(d,x,y+5,36,24);
      CDBox(d,x+4,y+15,13,5,BLACK);
      CDBox(d,x+8,y+11,5,13,BLACK);
      CDBox(d,x+20,y+17,5,5,BLUE);
      CDBox(d,x+27,y+12,5,5,RED);
      break;
    case 3:
      CDBox(d,x+10,y+2,22,6,BLACK);
      for (i=0;i<2;i++) {
        CDBox(d,x+10+i*18,y+4,4,24,BLACK);
        CDBox(d,x+2+i*18,y+24,12,7,BLACK);
        CDBox(d,x+3+i*18,y+24,8,4,LTCYAN);
      }
      break;
    case 4:
      CDBox(d,x+5,y,26,33,BLACK);
      CDBox(d,x+6,y+1,23,30,WHITE);
      CDBox(d,x+6,y+1,4,30,BLUE);
      for (i=0;i<4;i++) CDBox(d,x+13,y+6+i*5,13,2,DKGRAY);
      break;
    case 5:
      CDPanel(d,x,y,36,32);
      for (i=0;i<3;i++) {
        CDBox(d,x+5,y+7+i*8,26,2,BLACK);
        CDPanel(d,x+7+i*8,y+4+i*8,7,8);
      }
      break;
  }
}

// Five-pixel corner profile, drawn without a mask.
U0 CDRound(CDC *d,I64 x,I64 y,I64 w,I64 h,I64 c)
{
  CDBox(d,x+4,y,w-8,h,c);
  CDBox(d,x+2,y+1,w-4,h-2,c);
  CDBox(d,x+1,y+2,w-2,h-4,c);
  CDBox(d,x,y+4,w,h-8,c);
}

U0 CDDraw(CTask *task,CDC *d)
{
  I64 i,y;
  CDBox(d,0,0,640,480,CYAN);
  for (i=0;i<6;i++) {
    y=12+69*i;
    CDIcon(d,40,y,i);
    if (i==cdPick) CDBox(d,4,y+36,108,20,BLUE);
    CDLabel(d,59-CDWidth(cdNames[i])/2,y+40,cdNames[i],BLACK);
    CDLabel(d,58-CDWidth(cdNames[i])/2,y+39,cdNames[i],WHITE);
  }
  if (cdFramed || cdRead) {
    CDRound(d,124,42,504,367,BLACK);
    CDRound(d,120,38,504,367,WHITE);
    CDRound(d,122,40,502,365,DKGRAY);
    CDRound(d,122,40,500,363,LTGRAY);
    CDRound(d,125,43,494,27,BLUE);
    CDLabel(d,136,49,cdNames[cdPick],WHITE);
    CDPanel(d,591,46,23,21,cdPressed);
    CDLabel(d,597,49,"X",BLACK);
    CDPanel(d,130,74,484,308,TRUE);
    CDBox(d,132,76,480,304,WHITE);
    if (cdRead) {
      CDLabel(d,145,85,"Welcome to TempleOS",BLUE);
      CDBox(d,145,106,452,1,LTGRAY);
      for (i=0;i<12 && i+cdLine<CD_LINES;i++)
        CDLabel(d,145,113+i*22,cdLines[cdLine+i],BLACK,FALSE);
      d->color=BLACK;
      GrPrint(d,136,389,"Arrows: scroll   Enter: original   Esc: close");
    } else {
    d->color=BLACK;
    GrPrint(d,136,389,"TempleOS  /  %s",cdInfo[cdPick]);
    GrPrint(d,520,389,"Esc: close");
    }
    if (!cdRead && ms.lb)
      cdPressed=591<=ms.pos.x<614 && 46<=ms.pos.y<67;
    else if (cdPressed) {
      cdPressed=FALSE;
      if (591<=ms.pos.x<614 && 46<=ms.pos.y<67 && TaskValidate(task->popup_task))
        TaskMsg(task->popup_task,0,MSG_KEY_DOWN,CH_ESC,0,0);
    }
  } else if (cdShow) {
    CDRound(d,168,85,418,262,BLACK);
    CDRound(d,164,81,418,262,DKGRAY);
    CDRound(d,164,81,416,260,WHITE);
    CDRound(d,166,83,414,258,LTGRAY);
    CDRound(d,168,85,410,24,BLUE);
    CDLabel(d,176,90,"TempleOS Tools",WHITE);
    CDPanel(d,551,87,23,20);
    CDBox(d,556,101,12,2,BLACK);
    CDPanel(d,174,119,398,186,TRUE);
    CDBox(d,176,121,394,182,WHITE);
    for (i=0;i<6;i++) {
      y=122+i*30;
      if (i==cdPick) CDBox(d,177,y,392,29,BLUE);
      CDLabel(d,186,y+7,cdNames[i],(i==cdPick)*WHITE);
      d->color=(i==cdPick)*WHITE;
      CDLabel(d,304,y+7,cdInfo[i],(i==cdPick)*WHITE,FALSE);
    }
    d->color=BLACK;
    GrPrint(d,180,320,"Enter: open    Space: Start    Esc: leave");
  }
  CDPanel(d,0,428,640,52);
  CDPanel(d,4,434,100,32,cdMenu);
  for (i=0;i<3;i++) CDBox(d,12+i*6,448,4,9,BLUE);
  CDBox(d,10,444,20,3,BLUE);
  CDBox(d,10,458,20,2,BLUE);
  CDLabel(d,36,443,"Start",BLACK);
  CDPanel(d,112,434,176,32,cdShow);
  CDLabel(d,124,443,"Temple Tools",BLACK);
  CDPanel(d,550,436,84,28,TRUE);
  d->color=BLACK;
  GrPrint(d,560,446,"%T",Now);
  if (cdMenu) {
    CDPanel(d,3,210,194,218);
    CDBox(d,7,214,186,27,BLUE);
    CDLabel(d,18,221,"TempleOS",WHITE);
    for (i=0;i<6;i++) {
      y=243+i*30;
      if (i==cdPick) CDBox(d,7,y,186,29,BLUE);
      CDLabel(d,20,y+7,cdNames[i],(i==cdPick)*WHITE);
    }
  }
}

U0 CDOpen(U8 *cmd)
{
  cdFramed=TRUE;
  cdPressed=FALSE;
  try {
    PopUpPrint("WinBorder;WinHorz(17,75);WinVert(10,46);%s",cmd);
  } catch
    PutExcept;
  cdFramed=FALSE;
}

U0 CDLaunch()
{
  cdMenu=FALSE;
  switch (cdPick) {
    case 0: User; break;
    case 1: CDOpen("FileMgr;"); break;
    case 2: CDOpen("Cd(\"::/Demo/Games\");FileMgr;"); break;
    case 3: PopUp("#include \"::/Apps/Psalmody/Load\";Psalmody;"); break;
    case 4: cdLine=0; cdRead=TRUE; break;
    case 5: CDOpen("CPURep;DrvRep;PressAKey;"); break;
  }
}

U0 ClassicDesk()
{
  I64 x,y,msg,n;
  F64 last=-1;
  SettingsPush;
  AutoComplete;
  WinBorder;
  WinMax;
  WinVert(0,59);
  DocCursor;
  DocClear;
  Fs->win_inhibit=WIG_TASK_DFT-WIF_SELF_FOCUS-WIF_SELF_BORDER;
  Fs->draw_it=&CDDraw;
  try {
    while (TRUE) {
      msg=GetMsg(&x,&y,1<<MSG_KEY_DOWN+1<<MSG_MS_L_UP);
      if (cdRead) {
        if (msg==MSG_KEY_DOWN) {
          if (x==CH_ESC || x==CH_SHIFT_ESC) cdRead=FALSE;
          if (y.u8[0]==SC_CURSOR_DOWN && cdLine+12<CD_LINES) cdLine++;
          if (y.u8[0]==SC_CURSOR_UP && cdLine>0) cdLine--;
          if (x=='\n' || x==13) {
            cdRead=FALSE;
            CDOpen("Type(\"::/Doc/Welcome.DD\");DocTop;View;");
            cdRead=TRUE;
          }
        } else if (591<=x<614 && 46<=y<67) cdRead=FALSE;
      } else if (msg==MSG_KEY_DOWN) {
        if (x==CH_ESC || x==CH_SHIFT_ESC) {
          if (cdMenu) cdMenu=FALSE;
          else break;
        }
        if (x==CH_SPACE) cdMenu=!cdMenu;
        if (x=='\n' || x==13) CDLaunch;
        if (y.u8[0]==SC_CURSOR_UP) cdPick=(cdPick+5)%6;
        if (y.u8[0]==SC_CURSOR_DOWN) cdPick=(cdPick+1)%6;
      } else if (y>=428) {
        if (x<105) cdMenu=!cdMenu;
        else {
          cdMenu=FALSE;
          if (112<=x<288) cdShow=!cdShow;
        }
      } else if (cdMenu) {
        cdMenu=FALSE;
        if (7<=x<193 && 243<=y<423) {
          cdPick=(y-243)/30;
          CDLaunch;
        }
      } else if (cdShow && 551<=x<574 && 87<=y<107)
        cdShow=FALSE;
      else if (cdShow && 177<=x<569 && 122<=y<302) {
        cdPick=(y-122)/30;
        CDLaunch;
      } else if (x<112 && 12<=y<426) {
        n=(y-12)/69;
        if (cdPick==n && tS-last<0.5) CDLaunch;
        cdPick=n;
        last=tS;
      }
    }
  } catch
    PutExcept;
  Fs->draw_it=NULL;
  SettingsPop;
}
ClassicDesk;
