//See $LK,"::/System/Help/TimeDate.DD"$

U16 mon_start_days1[12]={
0,31,59,90,120,151,181,212,243,273,304,334};
U16 mon_start_days2[12]={
0,31,60,91,121,152,182,213,244,274,305,335};

I64 YearStartDate(I64 year)
{//32-bit day since AD 0, given year number.
//Keep the existing leap-day count for year zero and earlier dates.
  I64 y1=year-1,yd4000=y1/4000,yd400=y1/400,yd100=y1/100,yd4=y1>>2;
  return year*365+yd4-yd100+yd400-yd4000;
}

CDate Struct2Date(CDateStruct *_ds)
{//Cvt CDateStruct to CDate.
  CDate cdt;
  I64 i1,i2;
  i1=YearStartDate(_ds->year);
  i2=YearStartDate(_ds->year+1);
  if (i2-i1==365)
    i1+=mon_start_days1[_ds->mon-1];
  else
    i1+=mon_start_days2[_ds->mon-1];
  cdt.date=i1+_ds->day_of_mon-1;
  cdt.time=(_ds->sec10000+100*(_ds->sec100+100*(_ds->sec
	+60*(_ds->min+60*_ds->hour))))<<21/(15*15*3*625);
  return cdt;
}

I64 DayOfWeek(I64 i)
{//Day of week, given 32-bit day since AD 0.
  i+=CDATE_BASE_DAY_OF_WEEK;
  if (i>=0)
    return i % 7;
  else
    return 6-(6-i)%7;
}

U0 Date2Struct(CDateStruct *_ds,CDate cdt)
{//Cvt CDate to CDateStruct.
  I64 i,k,date=cdt.date;
  _ds->day_of_week=DayOfWeek(date);
  _ds->year=(date+1)*100000/CDATE_YEAR_DAYS_INT;
  i=YearStartDate(_ds->year);
  while (i>date) {
    _ds->year--;
    i=YearStartDate(_ds->year);
  }
  date-=i;
  if (YearStartDate(_ds->year+1)-i==365) {
    k=0;
    while (date>=mon_start_days1[k+1] && k<11)
      k++;
    date-=mon_start_days1[k];
  } else {
    k=0;
    while (date>=mon_start_days2[k+1] && k<11)
      k++;
    date-=mon_start_days2[k];
  }
  _ds->mon=k+1;
  _ds->day_of_mon=date+1;
  k=(625*15*15*3*cdt.time)>>21+1;
  _ds->sec10000=ModU64(&k,100);
  _ds->sec100=ModU64(&k,100);
  _ds->sec=ModU64(&k,60);
  _ds->min=ModU64(&k,60);
  _ds->hour  =k;
}

I64 FirstDayOfMon(I64 i)
{//First day of month, given 32-bit day since AD 0.
  CDateStruct ds;
  CDate cdt=0;
  cdt.date=i;
  Date2Struct(&ds,cdt);
  ds.day_of_mon=1;
  cdt=Struct2Date(&ds);
  return cdt.date;
}

I64 LastDayOfMon(I64 i)
{//Last day of month, given 32-bit day since AD 0.
  CDateStruct ds;
  CDate cdt=0;
  cdt.date=i;
  Date2Struct(&ds,cdt);
  ds.mon++;
  if (ds.mon==13) {
    ds.mon=0;
    ds.year++;
  }
  ds.day_of_mon=1;
  cdt=Struct2Date(&ds);
  return cdt.date-1;
}

I64 FirstDayOfYear(I64 i)
{//First day of year, given 32-bit day since AD 0.
  CDateStruct ds;
  CDate cdt=0;
  cdt.date=i;
  Date2Struct(&ds,cdt);
  ds.day_of_mon=1;
  ds.mon=1;
  cdt=Struct2Date(&ds);
  return cdt.date;
}

I64 LastDayOfYear(I64 i)
{//Last day of year, given 32-bit day since AD 0.
  CDateStruct ds;
  CDate cdt=0;
  cdt.date=i;
  Date2Struct(&ds,cdt);
  ds.day_of_mon=1;
  ds.mon=1;
  ds.year++;
  cdt=Struct2Date(&ds);
  return cdt.date-1;
}

I64 Bcd2Bin(U64 b)
{
  I64 i,res=0;
  for (i=0;i<16;i++) {
    res=res*10+b>>60;
    b<<=4;
  }
  return res;
}

I64 ClockSunday(I64 year,I64 mon,I64 n)
{//The day of this month's nth Sunday
  CDateStruct ds;
  CDate cdt;
  MemSet(&ds,0,sizeof(CDateStruct));
  ds.year=year; ds.mon=mon; ds.day_of_mon=1;
  cdt=Struct2Date(&ds);
  return cdt.date+(7-DayOfWeek(cdt.date))%7+7*(n-1);
}

I64 ClockLocal(I64 mins)
{//From UTC to local time. Both are minutes: CDate's day*1440, and those of the day.
//Summer time as in NetTimeLocal (Network/NetTime.HC): from the second Sunday of March, 2:00, to the first of November.
  CDateStruct ds;
  CDate cdt=0;
  mins+=clock_zone;
  if (clock_summer) {
    cdt.date=mins/1440;
    Date2Struct(&ds,cdt);
    if (ClockSunday(ds.year,3,2)*1440+120<=mins<ClockSunday(ds.year,11,1)*1440+60) mins+=60;
  }
  return mins;
}

I64 ClockUTC(I64 mins)
{//Back. The hour that comes twice in November is taken for the first one.
  I64 t=mins-clock_zone;
  if (ClockLocal(t-60)==mins) return t-60;
  return t;
}

I64 ClockNum(U8 *txt,U8 *name,I64 dft,I64 lo,I64 hi)
{
  U8 *s=StrFind(name,txt);
  I64 n;
  if (!s) return dft;
  s+=StrLen(name);
  if (*s=='-') n=-Str2I64(s+1);
  else n=Str2I64(s);
  if (lo<=n<=hi) return n;
  return dft;
}

U0 ClockRead()
{//Once, when drive C is there: what the clock chip holds, from the saved settings (Settings/Settings.HC loads
//them much later). So files and the log have the right time from here on.
  U8 *txt;
  if (!FileFind("::/etc/Settings.TXT") || !(txt=FileRead("::/etc/Settings.TXT"))) return;
  clock_zone=ClockNum(txt,"time_zone=",-300,-720,840);
  clock_summer=ClockNum(txt,"summer_time=",1,0,1);
  clock_utc=ClockNum(txt,"clock_utc=",0,0,1);
  Free(txt);
}

U0 NowDateTimeStruct(CDateStruct *_ds)
{
  CDate cdt=0;
  I64 i,n=0;
  U8 *b=_ds;
  Bool is_bcd;

  MemSet(_ds,0,sizeof(CDateStruct));
  PUSHFD
  CLI
  while (LBts(&sys_semas[SEMA_SYS_DATE],0))
    PAUSE

  OutU8(0x70,0x0A);
  do {
    while (InU8(0x71)&0x80 && n++<20000)	//2 ms at most. Without this clock all reads are 0xFF
      PAUSE

    OutU8(0x70,0);
    b[2]=InU8(0x71);
    OutU8(0x70,2);
    b[3]=InU8(0x71);
    OutU8(0x70,4);
    b[4]=InU8(0x71);

    OutU8(0x70,6);
    b[5]=InU8(0x71);
    OutU8(0x70,7);
    b[6]=InU8(0x71);
    OutU8(0x70,8);
    b[7]=InU8(0x71);
    OutU8(0x70,9);
    b[8]=InU8(0x71);

    OutU8(0x70,0x0A);
  } while (InU8(0x71)&0x80 && n<20000);

  OutU8(0x70,0x0B);
  if (InU8(0x71) & 4)
    is_bcd=FALSE;
  else
    is_bcd=TRUE;

  LBtr(&sys_semas[SEMA_SYS_DATE],0);
  POPFD
  if (is_bcd)
    for (i=2;i<9;i++)
      b[i]=Bcd2Bin(b[i]);

  if (_ds->year>255)	_ds->year=255;
  _ds->year+=2000;
  if (_ds->mon>12)	_ds->mon=12;
  if (_ds->day_of_mon>31) _ds->day_of_mon=31;
  if (_ds->day_of_week>6) _ds->day_of_week=6;
  if (_ds->hour>23)	_ds->hour=23;
  if (_ds->min>59)	_ds->min=59;
  if (_ds->sec>59)	_ds->sec=59;
  if (clock_utc && _ds->mon && _ds->day_of_mon) {
    i=_ds->sec;
    cdt=Struct2Date(_ds);
    n=ClockLocal(cdt.date*1440+_ds->hour*60+_ds->min);
    cdt=0;
    cdt.date=n/1440;
    Date2Struct(_ds,cdt);
    _ds->hour=n%1440/60;
    _ds->min=n%60;
    _ds->sec=i;
    _ds->sec100=_ds->sec10000=0;
  }
}

CDate Now()
{//Current datetime.
  CDateStruct ds;
  NowDateTimeStruct(&ds);
  return Struct2Date(&ds)-local_time_offset;
}
