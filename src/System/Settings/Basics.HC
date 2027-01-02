#help_index "Settings"
//Basics.HC - settings for things CalicOS always has: mouse, keyboard, clock. And "About".
//Each one is a picture and a menu. Mouse and keyboard also have a "Use" function that puts the
//saved value to work at start-up.

//================================ Mouse

I64 set_ms_speed,set_ms_dbl,set_scroll,set_pad_speed;

U0 SetMouseUse()
{
  set_ms_speed=SetNum("mouse_speed",10,1,25);	//Tenths. 10 is normal.
  set_ms_dbl=SetNum("double_click",350,150,1500);	//Thousandths of a second
  set_scroll=SetNum("scroll_bar",2,1,3);	//Columns of 8 pixels
  WFScrollSet(set_scroll);
  set_pad_speed=SetNum("pad_speed",10,3,30);	//Tenths. 10 is normal.
  ms_pad_speed=set_pad_speed/10.0;
  ms_hard.scale.x=set_ms_speed/10.0;
  ms_hard.scale.y=set_ms_speed/10.0;
  ms_hard.prescale.x=ms_hard.pos.x/ms_hard.scale.x/ms_grid.x_speed;	//Keep the pointer in place
  ms_hard.prescale.y=ms_hard.pos.y/ms_hard.scale.y/ms_grid.y_speed;
  ms.dbl_time=set_ms_dbl/1000.0;
}

U0 SetMousePic(CDC *dc,I64 x,I64 y,I64)
{
  IcwBox(dc,x+31,y,2,10,DKGRAY);		//Cable
  IcwBox(dc,x+19,y+8,26,32,BLACK);
  IcwBox(dc,x+20,y+9,24,30,WHITE);
  IcwBox(dc,x+20,y+20,24,1,BLACK);		//Two buttons
  IcwBox(dc,x+31,y+9,2,11,BLACK);
  IcwBox(dc,x+22,y+11,7,7,LTGRAY);
  IcwBox(dc,x+35,y+11,7,7,LTGRAY);
  IcwBox(dc,x+30,y+11,4,6,DKGRAY);		//Wheel
  IcwBox(dc,x+41,y+22,2,16,LTGRAY);
}

U0 SetMouseOpen(I64)
{
  CDoc *doc;
  I64 choice;
  do {
    doc=SetMenu("Mouse","Mouse speed        %d (normal is 10)\nTrackpad speed     %d (normal is 10)\nDouble-click time  %5.2f s\n"
	  "Scroll bars        %z\n",set_ms_speed,set_pad_speed,set_ms_dbl/1000.0,set_scroll-1,"narrow\0normal\0wide\0");
    DocPrint(doc,"$$MU,\"Faster mouse\",LE=1$$\n$$MU,\"Slower mouse\",LE=2$$\n"
	  "$$MU,\"Faster trackpad\",LE=8$$\n$$MU,\"Slower trackpad\",LE=9$$\n"
	  "$$MU,\"More time for a double-click\",LE=3$$\n"
	  "$$MU,\"Less time for a double-click\",LE=4$$\n$$MU,\"Wider scroll bars\",LE=6$$\n"
	  "$$MU,\"Narrower scroll bars\",LE=7$$\n$$MU,\"Normal settings\",LE=5$$\n");
    choice=SetMenuRun(doc);
    switch (choice) {
      case 1: SetNumPut("mouse_speed",MinI64(25,set_ms_speed+1)); break;
      case 2: SetNumPut("mouse_speed",MaxI64(1,set_ms_speed-1)); break;
      case 3: SetNumPut("double_click",MinI64(1500,set_ms_dbl+100)); break;
      case 4: SetNumPut("double_click",MaxI64(150,set_ms_dbl-100)); break;
      case 5:
	SetNumPut("mouse_speed",10);
	SetNumPut("pad_speed",10);
	SetNumPut("double_click",350);
	SetNumPut("scroll_bar",2);
	break;
      case 8: SetNumPut("pad_speed",MinI64(30,set_pad_speed+1)); break;
      case 9: SetNumPut("pad_speed",MaxI64(3,set_pad_speed-1)); break;
      case 6: SetNumPut("scroll_bar",MinI64(3,set_scroll+1)); break;
      case 7: SetNumPut("scroll_bar",MaxI64(1,set_scroll-1)); break;
    }
    SetMouseUse;
  } while (choice);
}

//================================ Keyboard

I64 set_kbd;

U0 SetKbdUse()
{//How fast a held key repeats: 1 slow, 2 normal, 3 fast. CalicOS starts with fast.
  set_kbd=SetNum("key_repeat",3,1,3);
  switch (set_kbd) {
    case 1: KbdTypeMatic(0x74); break;		//After 1 s, 5 a second
    case 2: KbdTypeMatic(0x2B); break;		//After 1/2 s, 11 a second
    case 3: KbdTypeMatic(0x00); break;		//After 1/4 s, 30 a second
  }
}

U0 SetKbdPic(CDC *dc,I64 x,I64 y,I64)
{
  I64 i,j;
  IcwBox(dc,x+2,y+9,60,26,BLACK);
  IcwBox(dc,x+3,y+10,58,24,DKGRAY);
  for (j=0;j<3;j++)
    for (i=0;i<9;i++)
      IcwBox(dc,x+6+i*6,y+13+j*5,4,3,WHITE);
  IcwBox(dc,x+16,y+28,32,3,WHITE);		//Space bar
}

U8 *SetKbdName()
{
  switch (set_kbd) {
    case 1: return "slow";
    case 2: return "normal";
  }
  return "fast";
}

U0 SetKbdOpen(I64)
{
  CDoc *doc;
  I64 choice;
  do {
    doc=SetMenu("Keyboard","A held key repeats: %s\n",SetKbdName);
    DocPrint(doc,"$$MU,\"Slow\",LE=1$$\n$$MU,\"Normal\",LE=2$$\n$$MU,\"Fast\",LE=3$$\n");
    if (choice=SetMenuRun(doc)) {
      SetNumPut("key_repeat",choice);
      SetKbdUse;
    }
  } while (choice);
}

//================================ Clock

//CalicOS always shows the time of the computer's own clock chip. So changing the time means
//setting that chip. It holds local time, or UTC when "clock_utc" is 1: Linux on the same computer
//keeps UTC in it. The kernel does the sum when it reads the chip (KDate.HC). It keeps running when the computer is off. A virtual machine has its own copy,
//which starts from the real time again at every power-on.

I64 Bin2Bcd(I64 n)
{
  return ((n/10)<<4)|(n%10);
}

U0 RTCWrite(I64 num,I64 val)
{
  OutU8(0x70,num);
  OutU8(0x71,val);
}

U0 ClockSetsUse()
{//Tell the kernel
  PUSHFD
  CLI
  clock_zone=SetNum("time_zone",-300,-720,840);
  clock_summer=SetNum("summer_time",1,0,1);
  clock_utc=SetNum("clock_utc",0,0,1);
  POPFD
}
ClockSetsUse;

public Bool ClockSet(CDateStruct *_ds,Bool utc=FALSE)
{//Set the computer's clock. Years 2000 to 2099. FALSE if the time makes no sense. utc: it is UTC, for a chip that holds that.
//NowDateTimeStruct() in ::/System/Kernel/KDate.HC is the matching reader.
  I64 b,v[6],i;
  CDateStruct ds2,*ds=&ds2;
  CDate cdt;
  MemCpy(ds,_ds,sizeof(CDateStruct));
  if (!(2000<=ds->year<=2099) || !(1<=ds->mon<=12) || !(1<=ds->day_of_mon<=31) ||
	ds->hour>23 || ds->min>59 || ds->sec>59)
    return FALSE;
  if (clock_utc && !utc) {
    cdt=Struct2Date(ds);
    i=ClockUTC(cdt.date*1440+ds->hour*60+ds->min);
    cdt=0;
    cdt.date=i/1440;
    Date2Struct(ds,cdt);
    ds->hour=i%1440/60;
    ds->min=i%60;
    ds->sec=_ds->sec;
    if (!(2000<=ds->year<=2099)) return FALSE;
  }
  v[0]=ds->sec;		v[1]=ds->min;	v[2]=ds->hour;
  v[3]=ds->day_of_mon;	v[4]=ds->mon;	v[5]=ds->year-2000;
  PUSHFD
  CLI
  while (LBts(&sys_semas[SEMA_SYS_DATE],0))	//Nobody may read it halfway
    PAUSE
  OutU8(0x70,0x0B);
  b=InU8(0x71);
  if (!(b&4))				//The chip wants decimal digits
    for (i=0;i<6;i++)
      v[i]=Bin2Bcd(v[i]);
  RTCWrite(0x0B,b|0x80);		//Hold the clock still
  RTCWrite(0,v[0]);
  RTCWrite(2,v[1]);
  RTCWrite(4,v[2]);
  RTCWrite(7,v[3]);
  RTCWrite(8,v[4]);
  RTCWrite(9,v[5]);
  RTCWrite(0x0B,b);			//Go
  LBtr(&sys_semas[SEMA_SYS_DATE],0);
  POPFD
  return TRUE;
}

public Bool ClockAdd(I64 mins)
{//Move the clock by this many minutes, also past midnight.
  CDateStruct now,ds;
  CDate day;
  Date2Struct(&now,Now+local_time_offset);
  day=Struct2Date(&now);
  day.time=0;
  mins+=now.hour*60+now.min;
  while (mins<0) {
    mins+=1440;
    day.date--;
  }
  while (mins>=1440) {
    mins-=1440;
    day.date++;
  }
  Date2Struct(&ds,day);
  ds.hour=mins/60;
  ds.min=mins%60;
  ds.sec=now.sec;
  return ClockSet(&ds);
}

U0 SetClockPic(CDC *dc,I64 x,I64 y,I64)
{//A clock that shows the real time
  CDateStruct ds;
  F64 a;
  I64 i,w;
  Date2Struct(&ds,Now);
  for (i=-19;i<=19;i++) {
    w=Sqrt(19*19-i*i);
    IcwBox(dc,x+32-w,y+20+i,2*w+1,1,BLUE);
  }
  for (i=-16;i<=16;i++) {
    w=Sqrt(16*16-i*i);
    IcwBox(dc,x+32-w,y+20+i,2*w+1,1,WHITE);
  }
  IcwBox(dc,x+32,y+5,1,3,BLACK);
  IcwBox(dc,x+32,y+33,1,3,BLACK);
  IcwBox(dc,x+17,y+20,3,1,BLACK);
  IcwBox(dc,x+45,y+20,3,1,BLACK);
  dc->color=BLACK;
  a=(ds.hour%12+ds.min/60.0)*pi/6;
  GrLine(dc,x+32,y+20,x+32+8*Sin(a),y+20-8*Cos(a));
  GrLine(dc,x+33,y+20,x+33+8*Sin(a),y+20-8*Cos(a));
  a=ds.min*pi/30;
  GrLine(dc,x+32,y+20,x+32+13*Sin(a),y+20-13*Cos(a));
  dc->color=RED;
  a=ds.sec*pi/30;
  GrLine(dc,x+32,y+20,x+32+14*Sin(a),y+20-14*Cos(a));
}

U0 SetClockStatus(U8 *st,I64)
{
  StrPrint(st,"%T",Now);
}

U0 (*set_clock_net)()=NULL;	//NetTime.HC sets this when the network is loaded

U8 *SetTzSt(U8 *dst,I64 mins)
{
  if (mins<0)
    StrPrint(dst,"UTC-%d:%02d",-mins/60,-mins%60);
  else
    StrPrint(dst,"UTC+%d:%02d",mins/60,mins%60);
  return dst;
}

U0 SetClockUTC()
{//Change what the chip holds. The time that is shown stays the same.
  CDateStruct ds;
  Date2Struct(&ds,Now+local_time_offset);
  SetNumPut("clock_utc",!SetNum("clock_utc",0,0,1));
  ClockSetsUse;
  ClockSet(&ds);
}

U0 SetClockOpen(I64)
{
  CDoc *doc;
  I64 choice,tz;
  U8 st[16];
  do {
    tz=SetNum("time_zone",-300,-720,840);
    doc=SetMenu("Date and time","%D  %T\n\nThis sets the computer's own clock.\n"
	  "Time zone %s, summer time %Z.\n",Now,Now,SetTzSt(st,tz),
	  SetNum("summer_time",1,0,1),"ST_OFF_ON");
    if (SetNum("clock_utc",0,0,1))
      DocPrint(doc,"The clock keeps world time (UTC), as Linux on\nthe same computer expects.\n");
    else
      DocPrint(doc,"The clock keeps local time. If Linux on the same\ncomputer shows a wrong time, change that here.\n");
    if (set_clock_net)
      DocPrint(doc,"$$MU,\"Set from the network now\",LE=7$$\n");
    DocPrint(doc,"$$MU,\"One hour later\",LE=1$$\n$$MU,\"One hour earlier\",LE=2$$\n"
	  "$$MU,\"One minute later\",LE=3$$\n$$MU,\"One minute earlier\",LE=4$$\n"
	  "$$MU,\"One day later\",LE=5$$\n$$MU,\"One day earlier\",LE=6$$\n"
	  "$$MU,\"Time zone one hour east\",LE=8$$\n$$MU,\"Time zone one hour west\",LE=9$$\n"
	  "$$MU,\"Summer time on or off\",LE=10$$\n"
	  "$$MU,\"Clock keeps world time (UTC): on or off\",LE=11$$\n");
    choice=SetMenuRun(doc);
    switch (choice) {
      case 1: ClockAdd(60); break;
      case 2: ClockAdd(-60); break;
      case 3: ClockAdd(1); break;
      case 4: ClockAdd(-1); break;
      case 5: ClockAdd(1440); break;
      case 6: ClockAdd(-1440); break;
      case 7: if (set_clock_net) (*set_clock_net)(); break;
      case 8: SetNumPut("time_zone",MinI64(840,tz+60)); break;
      case 9: SetNumPut("time_zone",MaxI64(-720,tz-60)); break;
      case 10: SetNumPut("summer_time",!SetNum("summer_time",1,0,1)); break;
      case 11: SetClockUTC; break;
    }
    ClockSetsUse;
  } while (choice);
}

//================================ About

U0 SetAboutPic(CDC *dc,I64 x,I64 y,I64)
{//The two calico cats
  LogoDraw(dc,logo_ico,LOGO_ICO_W,LOGO_ICO_H,x+(64-LOGO_ICO_W)/2,y);
}

U8 *SetAboutVer()
{//CalicOS version from the kernel (calicos_ver). Looked up, so an older kernel still works.
  CHashExport *e=HashFind("calicos_ver",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  if (e)
    return e->val;
  return "?";
}

U8 *SetAboutBuild()
{//", build 6" between versions
  CHashExport *e=HashFind("calicos_build",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  if (e)
    return e->val;
  return "";
}

U8 *SetAboutRev()
{//Which build this is: "KREV-abc1234" in the kernel, put there by tools/build.sh.
  CHashExport *e=HashFind("kernel_rev",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  U8 *st;
  if (e) {
    st=e->val;
    if (!StrNCmp(st,"KREV-",5))
      return st+5;
  }
  return "unknown";
}

U0 SetAboutText(CDC *dc,I64 w,I64 y,I64 color,U8 *fmt,...)
{//One line in the middle of a window w wide.
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  GrSmooth(dc,(w-GrSmoothLen(st,FALSE))/2,y,st,color,FALSE);
  Free(st);
}

U0 SetAboutDraw(CTask *task,CDC *dc)
{//The logo, the version and where CalicOS comes from.
  I64 w=task->pix_width,y=8+LOGO_H+12,used=sys_code_bp->used_u8s,all=sys_code_bp->alloced_u8s;
  if (sys_high_bp) {			//Only computers with more than 2 GB have a second pool
    used+=sys_high_bp->used_u8s;
    all+=sys_high_bp->alloced_u8s;
  }
  dc->color=BLUE;
  GrRect(dc,0,0,w,task->pix_height);
  LogoDraw(dc,logo_big,LOGO_W,LOGO_H,(w-LOGO_W)/2,8);
  SetAboutText(dc,w,y,WHITE,"CalicOS V%s%s (%s)",SetAboutVer,SetAboutBuild,SetAboutRev);
  SetAboutText(dc,w,y+20,LTCYAN,"Based on TempleOS V%5.3f by Terry A. Davis",sys_os_version);
  SetAboutText(dc,w,y+36,LTCYAN,"(public domain, 2003-2017)");
  SetAboutText(dc,w,y+58,WHITE,"%d processors, %d of %d MB used, up %d min",
	mp_cnt,used>>20,all>>20,ToI64(tS/60));
}

U0 SetAboutOpen(I64)
{
  I64 a1,a2;
  U8 *old=Fs->draw_it;	//Calico C: a function pointer local can't have an initializer
  Fs->draw_it=&SetAboutDraw;
  GetMsg(&a1,&a2,1<<MSG_KEY_DOWN|1<<MSG_MS_L_DOWN);
  Fs->draw_it=old;
}

//A white arrow with a black edge, twice the size of a classic 12x19 pointer.
U8 *set_ptr[19]={
"B","BB","BWB","BWWB","BWWWB","BWWWWB","BWWWWWB","BWWWWWWB","BWWWWWWWB","BWWWWWWWWB",
"BWWWWWWWWWB","BWWWWWWBBBBB","BWWWBWWB","BWWBBWWB","BWB BWWB","BB  BWWB","B    BWWB",
"     BWWB","      BB"};

U0 SetPtrDraw(CDC *dc,I64 x,I64 y)
{
  I64 r,c,c0,ch;
  U8 *s;
  dc->thick=1;
  dc->flags&=~(DCF_TRANSFORMATION|DCF_SYMMETRY);
  for (r=0;r<19;r++) {
    s=set_ptr[r];
    c=0;
    while (s[c]) {
      ch=s[c];
      c0=c;
      while (s[c]==ch) c++;
      if (ch!=' ') {
	if (ch=='B')
	  dc->color=BLACK;
	else
	  dc->color=WHITE;
	GrRect(dc,x+c0*2,y+r*2,(c-c0)*2,2);
      }
    }
  }
}

U0 SetBasicsInit()
{
  wm_ptr_usual=&SetPtrDraw;
  gr.fp_draw_ms=&SetPtrDraw;
  SetMouseUse;
  SetKbdUse;
  ex_show_hidden=SetNum("show_hidden",0,0,1);
  SettingAdd("Mouse","Pointer speed, double-click",&SetMousePic,&SetMouseOpen);
  SettingAdd("Keyboard","How fast a held key repeats",&SetKbdPic,&SetKbdOpen);
  SettingAdd("Date and time","Set the clock, summer time",&SetClockPic,&SetClockOpen,&SetClockStatus);
  SettingAdd("About","Version, memory, processors",&SetAboutPic,&SetAboutOpen);
}
SetBasicsInit;
