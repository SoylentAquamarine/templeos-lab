#help_index "Settings"
//Basics.HC - settings for things TempleOS always has: mouse, keyboard, clock. And "About".
//Each one is a picture and a menu. Mouse and keyboard also have a "Use" function that puts the
//saved value to work at start-up.

//================================ Mouse

I64 set_ms_speed,set_ms_dbl;

U0 SetMouseUse()
{
  set_ms_speed=SetNum("mouse_speed",5,1,20);	//Tenths. 5 is normal.
  set_ms_dbl=SetNum("double_click",350,150,1500);	//Thousandths of a second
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
    doc=SetMenu("Mouse","Pointer speed      %d (normal is 5)\nDouble-click time  %5.2f s\n",
	  set_ms_speed,set_ms_dbl/1000.0);
    DocPrint(doc,"$$MU,\"Faster pointer\",LE=1$$\n$$MU,\"Slower pointer\",LE=2$$\n"
	  "$$MU,\"More time for a double-click\",LE=3$$\n"
	  "$$MU,\"Less time for a double-click\",LE=4$$\n$$MU,\"Normal settings\",LE=5$$\n");
    choice=SetMenuRun(doc);
    switch (choice) {
      case 1: SetNumPut("mouse_speed",MinI64(20,set_ms_speed+1)); break;
      case 2: SetNumPut("mouse_speed",MaxI64(1,set_ms_speed-1)); break;
      case 3: SetNumPut("double_click",MinI64(1500,set_ms_dbl+100)); break;
      case 4: SetNumPut("double_click",MaxI64(150,set_ms_dbl-100)); break;
      case 5:
	SetNumPut("mouse_speed",5);
	SetNumPut("double_click",350);
	break;
    }
    SetMouseUse;
  } while (choice);
}

//================================ Keyboard

I64 set_kbd;

U0 SetKbdUse()
{//How fast a held key repeats: 1 slow, 2 normal, 3 fast. TempleOS starts with fast.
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

//TempleOS always shows the time of the computer's own clock chip. So changing the time means
//setting that chip. It keeps running when the computer is off. A virtual machine has its own copy,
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

public Bool ClockSet(CDateStruct *ds)
{//Set the computer's clock. Years 2000 to 2099. FALSE if the time makes no sense.
//NowDateTimeStruct() in ::/Kernel/KDate.HC is the matching reader.
  I64 b,v[6],i;
  if (!(2000<=ds->year<=2099) || !(1<=ds->mon<=12) || !(1<=ds->day_of_mon<=31) ||
	ds->hour>23 || ds->min>59 || ds->sec>59)
    return FALSE;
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

U0 SetClockOpen(I64)
{
  CDoc *doc;
  I64 choice;
  do {
    doc=SetMenu("Date and time","%D  %T\n\nThis sets the computer's own clock.\n",Now,Now);
    DocPrint(doc,"$$MU,\"One hour later\",LE=1$$\n$$MU,\"One hour earlier\",LE=2$$\n"
	  "$$MU,\"One minute later\",LE=3$$\n$$MU,\"One minute earlier\",LE=4$$\n"
	  "$$MU,\"One day later\",LE=5$$\n$$MU,\"One day earlier\",LE=6$$\n");
    choice=SetMenuRun(doc);
    switch (choice) {
      case 1: ClockAdd(60); break;
      case 2: ClockAdd(-60); break;
      case 3: ClockAdd(1); break;
      case 4: ClockAdd(-1); break;
      case 5: ClockAdd(1440); break;
      case 6: ClockAdd(-1440); break;
    }
  } while (choice);
}

//================================ About

U0 SetAboutPic(CDC *dc,I64 x,I64 y,I64)
{//A temple
  I64 i;
  for (i=0;i<12;i++)
    IcwBox(dc,x+32-i*2-2,y+2+i,i*4+4,1,YELLOW);
  IcwBox(dc,x+8,y+14,48,3,BROWN);
  for (i=0;i<5;i++) {
    IcwBox(dc,x+11+i*10,y+17,5,17,LTGRAY);
    IcwBox(dc,x+15+i*10,y+17,1,17,DKGRAY);
  }
  IcwBox(dc,x+6,y+34,52,3,BROWN);
  IcwBox(dc,x+3,y+37,58,3,BROWN);
}

U0 SetAboutOpen(I64)
{
  I64 used=sys_code_bp->used_u8s,all=sys_code_bp->alloced_u8s;
  U8 *st;
  if (sys_data_bp) {			//Only computers with more than 2 GB have a second pool
    used+=sys_data_bp->used_u8s;
    all+=sys_data_bp->alloced_u8s;
  }
  st=MStrPrint("TempleOS V%5.3f by Terry A. Davis\n\nProcessors    %d\nMemory used   %d MB of %d MB\n"
	"Running for   %d min\n",sys_os_version,mp_cnt,
	used>>20,all>>20,ToI64(tS/60));
  PopUpOk(st);
  Free(st);
}

U0 SetBasicsInit()
{
  SetMouseUse;
  SetKbdUse;
  SettingAdd("Mouse","Pointer speed, double-click",&SetMousePic,&SetMouseOpen);
  SettingAdd("Keyboard","How fast a held key repeats",&SetKbdPic,&SetKbdOpen);
  SettingAdd("Date and time","Set the clock, summer time",&SetClockPic,&SetClockOpen,&SetClockStatus);
  SettingAdd("About","Version, memory, processors",&SetAboutPic,&SetAboutOpen);
}
SetBasicsInit;
