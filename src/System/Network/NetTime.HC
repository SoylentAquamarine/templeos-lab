#help_index "Network"
//NetTime.HC - set the clock from the network, with SNTP (RFC 4330).
//
//  NetTime;	//Ask a time server and set the clock. TRUE if it was set.
//
//TIME SERVERS are number addresses, so the firewall's rules can name them (FwRules.TXT):
//  162.159.200.1  time.cloudflare.com
//  216.239.35.0   time.google.com
//THE CLOCK holds local time, as CalicOS always did, or UTC ("clock_utc", Settings/Basics.HC). Local time is UTC, plus the time zone, plus an hour of
//summer time when it applies. Both are in Settings > Date and time, saved as "time_zone" (minutes
//from UTC, -300 is US Eastern, the default) and "summer_time" (1: US rules, from the second Sunday
//of March, 2:00, to the first Sunday of November, 2:00; 0: never).
//CHECKS on the answer: it must come from the server we asked, to our port (Net.HC's UDP slot),
//repeat the random number we sent, be a server's answer (mode 4) that is in sync (stratum 1 to
//15, leap indicator not 3), and give a year from 2026 to 2099. Anything else is ignored.

#define NTP_PORT	123
#define NTP_UNIX	2208988800	//Seconds from 1900 (NTP) to 1970 (Unix)

I64 ntp_servers[2]={0xA29FC801,0xD8EF2300};
U8 ntp_last[64];		//What happened the last time, for reports
StrCpy(ntp_last,"not asked yet");

I64 NtpDays(I64 y,I64 m,I64 d)
{//Days from 1 January 1970 to this date.
  I64 era,yoe,mp,doy,doe;
  if (m<=2)
    y--;
  era=y/400;
  yoe=y-era*400;
  if (m>2)
    mp=m-3;
  else
    mp=m+9;
  doy=(153*mp+2)/5+d-1;
  doe=yoe*365+yoe/4-yoe/100+doy;
  return era*146097+doe-719468;
}

U0 NtpCivil(I64 days,CDateStruct *ds)
{//The date that is this many days after 1 January 1970.
  I64 z=days+719468,era,doe,yoe,y,doy,mp;
  era=z/146097;
  doe=z-era*146097;
  yoe=(doe-doe/1460+doe/36524-doe/146096)/365;
  y=yoe+era*400;
  doy=doe-(365*yoe+yoe/4-yoe/100);
  mp=(5*doy+2)/153;
  ds->day_of_mon=doy-(153*mp+2)/5+1;
  if (mp<10)
    ds->mon=mp+3;
  else
    ds->mon=mp-9;
  if (ds->mon<=2)
    y++;
  ds->year=y;
}

I64 NtpSunday(I64 y,I64 m,I64 n)
{//The day number of the nth Sunday of this month.
  I64 d=NtpDays(y,m,1);
  d+=(7-(d+4)%7)%7;			//1 January 1970 was a Thursday
  return d+7*(n-1);
}

public I64 NetTimeLocal(I64 utc)
{//Unix seconds, UTC, to the same count in local time.
  I64 t=utc+SetNum("time_zone",-300,-720,840)*60,y,start,end;
  CDateStruct ds;
  if (SetNum("summer_time",1,0,1)) {
    NtpCivil(t/86400,&ds);
    y=ds.year;
    start=NtpSunday(y,3,2)*86400+2*3600;	//In standard time
    end=NtpSunday(y,11,1)*86400+1*3600;	//2:00 summer time is 1:00 standard time
    if (start<=t<end)
      t+=3600;
  }
  return t;
}

I64 NtpAsk(I64 server,I64 *_unix)
{//One question to one server. TRUE with *_unix (UTC) if a good answer came.
  U8 msg[48],*a;
  I64 slot,t0,i,sec;
  Bool res=FALSE;
  MemSet(msg,0,48);
  msg[0]=0x23;				//Version 4, a client
  for (i=40;i<48;i++)
    msg[i]=NetRand;			//Our random number; the answer must repeat it
  if ((slot=NetUDPOpen(server,NTP_PORT))<0) {
    StrCpy(ntp_last,"no free UDP slot");
    return FALSE;
  }
  net_udp[slot].until=cnts.jiffies+10*JIFFY_FREQ;	//We need 6 seconds at most
  if (NetUDPSend(slot,msg,48)) {
    t0=cnts.jiffies;
    while (net.up && cnts.jiffies-t0<3*JIFFY_FREQ) {
      if (net_udp[slot].got) {
	a=net_udp[slot].data;
	if (net_udp[slot].len>=48 && (a[0]&7)==4 && a[0]>>6!=3 && 1<=a[1]<=15 &&
	      !MemCmp(a+24,msg+40,8)) {
	  sec=a[40]<<24|a[41]<<16|a[42]<<8|a[43];
	  if (a[44]>=0x80)
	    sec++;				//Round to the nearest second
	  *_unix=sec-NTP_UNIX;
	  res=TRUE;
	  break;
	}
	net_udp[slot].got=FALSE;		//Not a good answer: wait for another
      }
      Sleep(1);
    }
    if (!res)
      StrCpy(ntp_last,"no good answer");
  } else
    StrCpy(ntp_last,"couldn't send (firewall rule, or no route)");
  NetUDPClose(slot);
  return res;
}

public Bool NetTime(Bool quiet=FALSE)
{//Set the clock from a time server.
  I64 i,utc,t;
  CDateStruct ds,chip;
  U8 st[16];
  if (!net.up || !net.ip) {
    StrCpy(ntp_last,"the network is off");
    if (!quiet) "Time: %s.\n",ntp_last;
    return FALSE;
  }
  for (i=0;i<2;i++)
    if (NtpAsk(ntp_servers[i],&utc)) {
      t=NetTimeLocal(utc);
      MemSet(&ds,0,sizeof(CDateStruct));
      NtpCivil(t/86400,&ds);
      t%=86400;
      ds.hour=t/3600;
      ds.min=t/60%60;
      ds.sec=t%60;
      MemCpy(&chip,&ds,sizeof(CDateStruct));
      if (clock_utc) {	//As it is: in November an hour of local time comes twice
	NtpCivil(utc/86400,&chip);
	chip.hour=utc%86400/3600;
	chip.min=utc/60%60;
      }
      if (ds.year<2026 || !ClockSet(&chip,clock_utc))	//(Calico C has no "continue")
	StrCpy(ntp_last,"the answer made no sense");
      else {
	StrPrint(ntp_last,"set from %s at %02d:%02d:%02d",NetIPSt(st,ntp_servers[i]),
	      ds.hour,ds.min,ds.sec);
	if (!quiet) "Time: %s.\n",ntp_last;
	return TRUE;
      }
    }
  if (!quiet) "Time: %s.\n",ntp_last;
  return FALSE;
}

U0 NetTimeMenu()
{//Settings > Date and time calls this for "Set from the network now".
  NetTime(TRUE);
  PopUpOk(ntp_last);
}
set_clock_net=&NetTimeMenu;
