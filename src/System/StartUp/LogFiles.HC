//The log's files (docs/LOGGING.md). LogPut (Kernel/Log.HC) keeps every message in memory. The task
//"Log" here writes them to eight text files. Nobody else writes them, so nobody else ever waits.
//Runs in the Adam task (Once.HC), in safe mode too. LogShow.HC reads the files.

#define LOG_DIR		"::/Logs"	//The one place where it is said. See "Building it" in LOGGING.md
#define LW_FILES	8
#define LW_BUF		0x8000	//Lines for one file that wait for the disk
#define LW_CRASH	(LW_FILES-1)	//Crashes.log: its space is three times as large, for the lines before a crash
#define LW_BEFORE	40	//So many
#define LW_LINE		(LOG_TEXT+160)
#define LW_FILE_SIZE	0x80000	//A file grows to this, in debug to twice as much
#define LW_KEEP		3	//Older ones that stay: Storage.1.log is the newest of them. In debug 7
#define LW_KEEP_MAX	7
#define LW_DAYS_FILE	30
#define LW_DAYS		90	//Older files are deleted
#define LW_URGENT	10	//Errors are written at once this often in a minute, then with the rest
#define LW_ROOM		0x20000	//Blocks: with less than 64 MB free the log saves room

U8 *lw_names="System\0Devices\0Storage\0Network\0Security\0Updates\0Programs\0Crashes\0";
U8 lw_part_file[LP_NUM]={0,0,0,0,0,0,0, 1,1,1,1,1,1, 2,2,2,2,2,2, 3,3,3, 4,4,4,4, 5,5,5, 6,6,6, 7};

class CLogFile
{
  U8	*buf;
  I64	space,		//Its size
	len,lines,	//Waiting in buf
	size,		//On the disk, -1: not looked yet
	hour,left;	//Bytes in this hour, and lines that were too many
  CDate	first;		//The oldest line's time, 0: not known
  F64	retry;		//Not 0: it alone can't be written. Tried again then
  I64	lost;		//Lines that had no space meanwhile
  CFile	*open;		//Its new lines are written, its size in the folder not yet
};

CLogFile *lw_file=CAlloc(LW_FILES*sizeof(CLogFile));
CLogPos *lw_pos=CAlloc(sizeof(CLogPos));
CLogLine *lw_l=CAlloc(sizeof(CLogLine)),*lw_before=CAlloc(sizeof(CLogLine));
U8 *lw_line=CAlloc(LW_LINE);
I64 lw_start=0,		//Which start this is, counted since the logs began
    lw_limit=LW_FILE_SIZE,
    lw_told=0,		//The last line that Crashes.log has
    lw_crash_num=0,	//As log_crash_num, when that line was taken for Crashes.log
    lw_lost=0,lw_seen_urgent=0,lw_urgents=0,lw_clock_us=0,lw_writes=0,lw_every=0;
CDate lw_clock=0;
F64 lw_next=0,lw_retry=0,lw_minute=0,lw_hour=0,lw_room_at=20;
Bool lw_bad=FALSE,	//The last write failed
     lw_full=FALSE,	//The disk is nearly full: only errors and warnings
     lw_off=FALSE,	//Nothing can be written here, a CD for example. Looked at again each minute
     lw_ready=FALSE,	//LwStartRead went through
     lw_stopped=FALSE;	//Start.TXT says "stopped" or "incomplete". The computer may stay on like that for hours
F64 lw_mark_at=0;	//Not 0: "running" has to be written in Start.TXT, but not before
U8 *lw_was=NULL;	//How the start before this one ended

I64 LwFmt(U8 *dst,I64 size,U8 *fmt,...)
{
  return LogFmt(dst,size,fmt,argc,argv);
}

U8 *LwExport(U8 *name)
{//A function or value of the kernel that is in no header
  CHashExport *e=HashFind(name,Fs->hash_table,HTT_EXPORT_SYS_SYM);
  if (e) return e->val;
  return NULL;
}

U0 LwSay(I64 part,I64 level,U8 *fmt,...)
{//What the task "Log" says on purpose. All else that is logged while it runs comes from its own writing and
//stays in memory (log_writer): a disk that reports an error would cause the next write
  U8 text[LOG_TEXT+8];
  CTask *writer=log_writer;
  LogFmt(text,LOG_TEXT+1,fmt,argc,argv);
  log_writer=NULL;
  LogPut(part,level,"%s",text);
  log_writer=writer;
}

Bool LwClockOk(CDate cdt)
{
  CDateStruct ds;
  Date2Struct(&ds,cdt);
  return 2026<=ds.year<2100;
}

CDate LwDate(I64 us,I64 now_us,CDate now)
{//When was that, by the clock as it is set now?
  return now-(now_us-us)/1000*CDATE_FREQ/1000;
}

I64 LwLine(U8 *dst,CLogLine *l,I64 start,CDate cdt)
{//One line as it stands in the files. LW_LINE bytes are enough. Its length comes back
  CDateStruct ds;
  I64 n;
  if (LwClockOk(cdt)) {
    Date2Struct(&ds,cdt+local_time_offset);
    n=LwFmt(dst,LW_LINE,"%04d-%02d-%02d %02d:%02d:%02d",ds.year,ds.mon,ds.day_of_mon,ds.hour,ds.min,ds.sec);
  } else
    n=LwFmt(dst,LW_LINE,"---------- --------");
  return n+LwFmt(dst+n,LW_LINE-n," %d %d.%03d %d %z %z %s %s\n",start,l->us/1000000,l->us/1000%1000,l->num,
	l->level,log_level_names,l->part,log_part_names,l->task,l->text);
}

U0 LwName(U8 *dst,I64 i,I64 k=0)
{//File i, k: 0 the one that grows, 1 the one before it
  if (k) StrPrint(dst,"%s/%z.%d.log",LOG_DIR,i,lw_names,k);
  else StrPrint(dst,"%s/%z.log",LOG_DIR,i,lw_names);
}

//------------------------------- the setting

Bool LogSetWord(U8 *part,U8 *level)
{//"all" or a part; quiet, verbose, debug, or default for a part
  I64 p=-1,l=-1;
  if (!StrICmp(level,"quiet")) l=LL_NOTE;
  else if (!StrICmp(level,"verbose")) l=LL_DETAIL;
  else if (!StrICmp(level,"debug")) l=LL_DEBUG;
  if (!StrICmp(part,"serial")) {
    log_serial=!StrICmp(level,"on");
    return TRUE;
  }
  if (!StrICmp(part,"all")) {
    if (l<0) return FALSE;
    log_level=l;
    return TRUE;
  }
  p=LstMatch(part,log_part_names,LMF_EXACT);
  if (p<0 || l<0 && StrICmp(level,"default")) return FALSE;
  log_part_level[p]=l+1;	//0: like all others
  return TRUE;
}

U0 LogSetRead()
{//etc/Log.TXT, a line for each: "all quiet", "usb debug". Without the file: quiet
  U8 *txt=NULL,*st,*a,*b;
  log_level=LL_NOTE;
  try {
    if (FileFind("::/etc/Log.TXT")) txt=FileRead("::/etc/Log.TXT");
    if (st=txt)
      while (*st) {
	a=st;
	while (*st && *st!='\n') {
	  if (*st=='\r' || *st=='\t') *st=CH_SPACE;
	  st++;
	}
	if (*st) *st++=0;
	while (*a==CH_SPACE) a++;
	b=a;
	while (*b && *b!=CH_SPACE) b++;
	while (*b==CH_SPACE) *b++=0;
	if (StrFirstOcc(b," ")) *StrFirstOcc(b," ")=0;
	if (*a && *a!='#' && !LogSetWord(a,b))
	  LogPut(LP_SETTINGS,LL_WARNING,"etc/Log.TXT has a line that means nothing here");
      }
  } catch
    Fs->catch_except=TRUE;
  Free(txt);
  if (sys_boot_blk==2 || sys_boot_blk==3) log_level=LL_DEBUG;	//Command line, safe mode: always
}

public Bool LogSet(U8 *st)
{//How much goes in the log's files: LogSet("quiet"); LogSet("verbose"); LogSet("debug");
//One part alone: LogSet("usb debug"); LogSet("usb default"); It counts at once and stays.
  U8 *a=StrNew(st),*b,*txt=CAlloc(4096),*names="?\0?\0quiet\0verbose\0debug\0";
  I64 i;
  Bool ok;
  if (b=StrFirstOcc(a," ")) {
    *b++=0;
    ok=LogSetWord(a,b);
  } else
    ok=LogSetWord("all",a);
  if (ok) {
    CatPrint(txt,"#How much goes in the log: quiet, verbose or debug. See LogSet\nall %z\n",log_level,names);
    for (i=0;i<LP_NUM;i++)
      if (log_part_level[i])
	CatPrint(txt,"%z %z\n",i,log_part_names,log_part_level[i]-1,names);
    if (log_serial) CatPrint(txt,"serial on\n");
    FileWrite("::/etc/Log.TXT",txt,StrLen(txt));
    LogPut(LP_SETTINGS,LL_NOTE,"The log's setting: %s",st);
  } else
    "Say quiet, verbose or debug. For one part: \"usb debug\" or \"usb default\".\n";
  Free(a);
  Free(txt);
  return ok;
}

//------------------------------- the disk

U0 LwDiscard(CFile *f)
{
  U0 (*discard)(CFile *f);
  discard=LwExport("FDiscard");
  if (f && discard)
    try
      (*discard)(f);
    catch
      Fs->catch_except=TRUE;
}

CFile *LwAppend(U8 *name,U8 *src,I64 n)
{//Add n bytes at the end of a file: only the last piece of it is written. They count when the
//file's new size is written. That comes later, for all files together: LwCloseAll. NULL: no
  CFile *f=NULL;
  U8 *m=NULL;
  I64 size,b,k;
  Bool ok=FALSE;
  try {
    if (f=FOpen(name,"w+")) {
      size=f->de.size;
      b=size/BLK_SIZE;
      k=size%BLK_SIZE;
      m=CAlloc(k+n+BLK_SIZE);
      if (!k || FBlkRead(f,m,b,1)) {
	MemCpy(m+k,src,n);
	if (FBlkWrite(f,m,b,(k+n+BLK_SIZE-1)/BLK_SIZE)) {
	  f->de.size=size+n;
	  f->flags|=FF_NEEDS_WRITE;
	  ok=TRUE;
	}
      }
    }
  } catch
    Fs->catch_except=TRUE;
  Free(m);
  if (!ok) {
    LwDiscard(f);
    f=NULL;
  }
  return f;
}

U0 LwClose(CFile *f)
{//After reading, also when that threw
  if (f)
    try
      FClose(f);
    catch
      Fs->catch_except=TRUE;
}

CDate LwFirst(U8 *name)
{//The time of a file's first line, 0: none
  U8 buf[BLK_SIZE+1];
  CFile *f=NULL;
  CDate res=0;
  CDateStruct ds;
  try {
    f=FOpen(name,"r");
    if (f && f->de.size>=20 && FBlkRead(f,buf,0,1)) {
      buf[BLK_SIZE]=0;
      if ('0'<=*buf<='9' && buf[4]=='-' && buf[7]=='-') {
	MemSet(&ds,0,sizeof(CDateStruct));
	ds.year=Str2I64(buf);
	ds.mon=Str2I64(buf+5);
	ds.day_of_mon=Str2I64(buf+8);
	if (1<=ds.mon<=12 && 1<=ds.day_of_mon<=31) res=Struct2Date(&ds);
      }
    }
  } catch
    Fs->catch_except=TRUE;
  LwClose(f);
  return res;
}

I64 LwKeep()
{
  if (log_level>=LL_DEBUG) return LW_KEEP_MAX;
  return LW_KEEP;
}

I64 LwLimit()
{
  if (log_level>=LL_DEBUG) return 2*lw_limit;
  return lw_limit;
}

U0 LwDel(U8 *name)
{
  if (FileFind(name)) Del(name,FALSE,FALSE,FALSE);
}

I64 LwClus(U8 *name)
{
  CDirEntry de;
  if (!FileFind(name,&de)) return 0;
  Free(de.full_name);
  return de.clus;
}

U0 LwTwins(I64 i)
{//The power went while a file moved up: then it has both names, and FileMove refuses it from then on.
//The old name goes. Del sees that the other one still has the data, and frees nothing
  U8 a[80],b[80];
  I64 k,c;
  for (k=0;k<LW_KEEP_MAX;k++) {
    LwName(a,i,k);
    LwName(b,i,k+1);
    if ((c=LwClus(a)) && c==LwClus(b)) LwDel(a);
  }
}

Bool LwTurn(I64 i,Bool old_go=FALSE)
{//File i is full: it becomes .1, the older ones move up as far as there is a free number. Only if there is
//none the oldest goes. So one that stopped half-way goes on there, and deletes no other old file.
//old_go: all older ones go
  U8 a[80],b[80];
  I64 k,keep=LwKeep;
  LwTwins(i);
  if (old_go) keep=0;
  for (k=LW_KEEP_MAX;k>keep;k--) {
    LwName(a,i,k);
    LwDel(a);
  }
  if (old_go) return TRUE;
  for (k=1;k<keep;k++) {
    LwName(a,i,k);
    if (!FileFind(a)) break;
  }
  LwName(a,i,k);
  LwDel(a);	//There is one only if no number was free
  for (k--;k>=0;k--) {
    LwName(a,i,k);
    LwName(b,i,k+1);
    if (FileFind(a) && !FileMove(a,b)) return FALSE;
  }
  lw_file[i].size=0;
  lw_file[i].first=0;
  return TRUE;
}

U0 LwOld()
{//Files that nobody wrote in for 90 days
  U8 a[80];
  I64 i,k;
  CDirEntry de;
  if (LwClockOk(Now))
    for (i=0;i<LW_FILES;i++)
      for (k=lw_file[i].len!=0;k<=LW_KEEP_MAX;k++) {//Not one that gets new lines just now
	LwName(a,i,k);
	if (FileFind(a,&de)) {
	  Free(de.full_name);
	  if (LwClockOk(de.datetime) && Now-de.datetime>LW_DAYS<<32) {
	    LwDel(a);
	    if (!k) {
	      lw_file[i].size=-1;
	      lw_file[i].first=0;
	    }
	  }
	}
      }
}

U0 LwRoomLook()
{//Is the disk nearly full? Then the older files go first. Then only errors and warnings are written
  CDrv *dv=Let2Drv(':',FALSE);
  I64 i,need=LW_ROOM;
  Bool was=lw_full;
  if (dv) {
    need=MinI64(need,dv->size/20);
    lw_full=!DrvRoom(':',need);
    if (lw_full && !was) {
      for (i=0;i<LW_FILES;i++)
	try
	  LwTurn(i,TRUE);
	catch
	  Fs->catch_except=TRUE;
      lw_full=!DrvRoom(':',need);
    }
    if (lw_full && !was)
      LwSay(LP_LOG,LL_WARNING,"The disk is nearly full: only errors and warnings are written in the log");
    if (!lw_full && was) LwSay(LP_LOG,LL_NOTE,"There is room on the disk again");
  }
}

Bool LwSync()
{//The disk writes out its own memory too: a power cut can't take an error's line
  U0 (*flush)(CDrv *dv);	//Each FClose did it already, so this costs something only for what others left
  Bool ok=FALSE;
  CDrv *dv=Let2Drv(':',FALSE);
  flush=LwExport("DrvFlush");
  if (dv && flush)
    try {
      (*flush)(dv);
      ok=TRUE;
    } catch
      Fs->catch_except=TRUE;
  return ok;
}

//------------------------------- the start's number

I64 LwLastStart()
{//From the last line of System.log. 0: it can't be read. Then Start.TXT alone counts
  U8 a[80],b[3*BLK_SIZE+1],*st;
  CFile *f=NULL;
  I64 res=0,n,blk;
  LwName(a,0);
  try {
    if (FileFind(a) && (f=FOpen(a,"r"))) {
      n=f->de.size;
      blk=MaxI64(0,n/BLK_SIZE-1);
      if (n && FBlkRead(f,b,blk,(n+BLK_SIZE-1)/BLK_SIZE-blk)) {
	n-=blk*BLK_SIZE;
	if (n && b[n-1]=='\n') n--;
	b[n]=0;
	while (n && b[n-1]!='\n') n--;
	st=b+n;
	if (StrLen(st)>20) res=Str2I64(st+20);
      }
    }
  } catch
    Fs->catch_except=TRUE;
  LwClose(f);
  return res;
}

Bool LwState(U8 *word)
{//Start.TXT: "41 running", and after a clean stop "41 stopped". "41 incomplete": it stopped, but
//something didn't get to the disk. Never throws
  U8 st[64];
  Bool ok=FALSE;
  LwFmt(st,64,"%d %s\n",lw_start,word);
  try
    ok=FileWrite(LOG_DIR "/Start.TXT",st,StrLen(st))!=0;
  catch
    Fs->catch_except=TRUE;
  return ok;
}

U0 LwMark()
{
  lw_mark_at=tS+60;
  if (LwState("running")) lw_mark_at=0;
}

U0 LwStartRead()
{
  U8 *st=NULL,*s;
  I64 i;
  lw_start=0;
  if (!FileFind(LOG_DIR)) DirMk(LOG_DIR);
  for (i=0;i<LW_FILES;i++)
    try
      LwTwins(i);
    catch
      Fs->catch_except=TRUE;
  if (FileFind(LOG_DIR "/Start.TXT") && (st=FileRead(LOG_DIR "/Start.TXT"))) {
    lw_start=Str2I64(st,10,&s);
    if (StrFind("stopped",s)) lw_was="stopped";
    else if (StrFind("incomplete",s)) lw_was="incomplete";
    else lw_was="running";
    Free(st);
  }
  lw_start=ClampI64(MaxI64(lw_start,LwLastStart),0,1000000000)+1;
  log_start=lw_start;	//For a crash record
  lw_ready=TRUE;
  LwMark;
}

U0 LwStartSay()
{//As long as the start has no number the line stays in memory. It comes again with the number
  I64 (*flags)();
  I64 f=0;
  U8 *how="normal",*sys="A",num[32];
  flags=LwExport("SlotFlags");
  if (flags) f=(*flags)();
  if (f&8) sys="B";
  if (sys_boot_blk==2) how="command prompt";
  else if (sys_boot_blk==3) how="safe mode";
  else if (f&16) how="trying a new system";
  if (lw_ready) {
    StrPrint(num,"%d",lw_start);
    log_writer=NULL;	//For the files. See LwSay
  } else
    StrCpy(num,"without a number");
  LogPut(LP_START,LL_NOTE,"Start %s: CalicOS %s%s, system %s, %s, %d processors",num,
	LwExport("calicos_ver"),LwExport("calicos_build"),sys,how,mp_cnt);
  log_writer=Fs;
  if (lw_was && !StrCmp(lw_was,"running"))
    LwSay(LP_START,LL_WARNING,"The start before this one ended without a clean stop: a crash, a power cut or the power button");
  if (lw_was && !StrCmp(lw_was,"incomplete"))
    LwSay(LP_START,LL_WARNING,"The start before this one was stopped, but not all of its log got to the disk");
}

U0 LwReadMe()
{
  U8 *st=
	"The logs of CalicOS\n\n"
	"Each line: date, time, number of the start, seconds since that start, number of the line in\n"
	"that start, level, part, task, and the text. The first eight words never contain a space.\n"
	"Start and line number give the true order, also between the files and when the clock was wrong.\n\n"
	"Levels: error, warning, note, detail, debug.\n\n"
	"System.log    start, kernel, memory, clock, settings, the log itself\n"
	"Devices.log   USB, mouse, keyboard, screen, sound, battery\n"
	"Storage.log   disks and file systems\n"
	"Network.log   network cards, addresses, names, connections\n"
	"Security.log  logins over SSH, firewall, alerts, a yes or no to a program's request\n"
	"Updates.log   updates and installing\n"
	"Programs.log  desktop, compiler, programs\n"
	"Crashes.log   crashes\n\n"
	"Storage.1.log is the file before Storage.log, .2 the one before that.\n"
	"At the prompt: LogShow; or LogShow(\"usb warning 1h\"); and dmesg; for the lines in memory.\n"
	"How much is written: LogSet(\"quiet\"); LogSet(\"verbose\"); LogSet(\"debug\");\n",*old=NULL;
  if (FileFind(LOG_DIR "/ReadMe.TXT")) old=FileRead(LOG_DIR "/ReadMe.TXT");
  if (!old || StrCmp(old,st)) FileWrite(LOG_DIR "/ReadMe.TXT",st,StrLen(st));
  Free(old);
}

//------------------------------- from memory to the files

U0 LwCrashLines(I64 num,I64 now_us,CDate now)
{//What came before a crash, also what the setting leaves out elsewhere
  CLogPos *pos=CAlloc(sizeof(CLogPos));
  CLogFile *f=&lw_file[LW_CRASH];
  I64 tries=0;
  pos->num=MaxI64(lw_told,num-LW_BEFORE-1);
  //One line stays free: for the crash itself
  while (pos->num<num-1 && f->len<f->space-2*LW_LINE && tries<5)
    if (LogNext(pos,lw_before)) {
      if (pos->num<num && !lw_before->memory) {
	f->len+=LwLine(f->buf+f->len,lw_before,lw_start,LwDate(lw_before->us,now_us,now));
	f->lines++;
      }
    } else if (pos->busy) tries++;
    else tries=5;
  lw_told=num;
  Free(pos);
}

U0 LwCrashOld()
{//The start before this one crashed and left a record in memory: see LogCrash in Kernel/Log.HC
  CLogCrash *h=log_crash_old;
  CLogRec *rec=h+1;
  CLogFile *f=&lw_file[LW_CRASH];
  if (log_crash_found==1) {
    while (rec(U8 *)<h(U8 *)+h->size && f->len<f->space-2*LW_LINE) {
      lw_l->num=rec->num;
      lw_l->us=rec->us;
      lw_l->part=rec->part;
      lw_l->level=rec->level&~LOGF_MEMORY;
      StrCpy(lw_l->task,rec->task);
      StrCpy(lw_l->text,rec->text);
      f->len+=LwLine(f->buf+f->len,lw_l,h->start,LwDate(rec->us,h->clock_us,h->clock));
      f->lines++;
      rec=rec(U8 *)+rec->size;
    }
    LwSay(LP_START,LL_WARNING,"The start before this one left the record of a crash. It is in Crashes.log");
  } else if (log_crash_found==2)
    LwSay(LP_START,LL_WARNING,"The start before this one left the record of a crash, but it was damaged");
}

U0 LwStuck(I64 i,Bool stuck)
{//One file can't be written or can't change over, or can again. The other files go on
  CLogFile *f=&lw_file[i];
  U8 name[16];
  StrPrint(name,"%z",i,lw_names);
  if (!stuck) {
    LwSay(LP_LOG,LL_NOTE,"%s.log is written again. %d lines had no space meanwhile",name,f->lost);
    f->retry=f->lost=0;
  } else if (!f->retry)
    LwSay(LP_LOG,LL_WARNING,"%s.log can't be written. Tried again each minute",name);
  if (stuck) f->retry=tS+60;
}

Bool LwGather(I64 now_us,CDate now)
{//Lines from memory, each to its file's space. FALSE: a space is full, write first
  I64 i,n,most;
  CLogFile *f;
  while (TRUE) {
    for (i=0;i<LW_FILES;i++)
      if (lw_file[i].len>LW_BUF-LW_LINE && !lw_file[i].retry) return FALSE;
    if (!LogNext(lw_pos,lw_l)) return TRUE;
    if (!lw_l->memory && LogWants(lw_l->part,lw_l->level) && (!lw_full || lw_l->level<=LL_WARNING)) {
      if (lw_l->part==LP_CRASH && lw_l->num>lw_told) LwCrashLines(lw_l->num,now_us,now);
      f=&lw_file[lw_part_file[lw_l->part]];
      n=LwLine(lw_line,lw_l,lw_start,LwDate(lw_l->us,now_us,now));
      most=4*LwLimit;	//In an hour: even a part that never stops wears no disk out
      if (lw_l->level<=LL_WARNING) most+=LwLimit;	//It mustn't hide the errors
      if (f->hour+n>most) f->left++;
      else if (f->len+n>f->space) f->lost++;
      else {
	MemCpy(f->buf+f->len,lw_line,n);
	f->len+=n;
	f->hour+=n;
	f->lines++;
	if (lw_l->num==log_crash_num) lw_crash_num=log_crash_num;
      }
    }
  }
}

Bool LwPut(I64 i,CDate now)
{//One file's lines to the disk. LwCloseAll makes them count
  CLogFile *f=&lw_file[i];
  U8 name[80];
  CDirEntry de;
  Bool turned=FALSE;
  if (!f->len || f->retry>tS) return TRUE;
  LwName(name,i);
  if (f->size<0) {
    f->size=0;
    if (FileFind(name,&de)) {
      Free(de.full_name);
      f->size=de.size;
      f->first=LwFirst(name);
    }
  }
  if (f->size && (f->size+f->len>LwLimit ||
	f->first && LwClockOk(now) && now-f->first>LW_DAYS_FILE<<32)) {
    try
      turned=LwTurn(i);
    catch
      Fs->catch_except=TRUE;
    if (!turned) {
      f->size=-1;
      LwStuck(i,TRUE);
      return TRUE;
    }
  }
  if (!f->first && LwClockOk(now)) f->first=now;
  if (!(f->open=LwAppend(name,f->buf,f->len))) {
    f->size=-1;
    return FALSE;
  }
  return TRUE;
}

I64 LwCloseAll()
{//The new sizes of all files that got lines. The kernel does that for all together: each FClose would have
//the disk put down everything for good twice, and on a USB stick that is what takes time. Only now the
//lines are safe and leave the memory. Returns a bit for each file that failed
  I64 (*close)(CFile **a,I64 n);
  I64 i,bad=0,size[LW_FILES];
  CFile *c[LW_FILES];
  CLogFile *f;
  for (i=0;i<LW_FILES;i++) {
    f=&lw_file[i];
    c[i]=f->open;
    f->open=NULL;	//It is freed, also when it fails
    if (c[i]) {
      size[i]=c[i]->de.size;
      f->size=-1;	//If it fails: look again
    } else
      size[i]=-1;
  }
  close=LwExport("FCloseAll");
  try
    (*close)(c,LW_FILES);
  catch
    Fs->catch_except=TRUE;	//No memory: nothing was closed
  for (i=0;i<LW_FILES;i++)
    if (c[i])
      bad|=1<<i;
    else if (size[i]>=0) {
      f=&lw_file[i];
      f->size=size[i];
      f->len=f->lines=0;
      lw_writes++;
      if (f->retry) LwStuck(i,FALSE);
    }
  return bad;
}

Bool LwWrite()
{//Everything there is. FALSE: the disk doesn't take it. The lines stay, in memory
  I64 i,n=0,us,bad,writes;
  CDate now;
  Bool all=FALSE,ok=TRUE;
  while (!all && ok && n++<64) {
    us=LogTime;
    now=Now;
    all=LwGather(us,now);
    bad=0;
    writes=lw_writes;
    for (i=0;i<LW_FILES;i++) {
      try
	if (!LwPut(i,now)) bad|=1<<i;
      catch {
	Fs->catch_except=TRUE;
	lw_file[i].size=-1;
	bad|=1<<i;
      }
    }
    bad|=LwCloseAll;	//Also after an error: what is open must be closed
    if (lw_writes==writes)
      for (i=0;i<LW_FILES;i++)
	if (Bt(&bad,i) && !lw_file[i].retry) ok=FALSE;	//Nothing works: that is the disk
    if (ok)
      for (i=0;i<LW_FILES;i++)
	if (Bt(&bad,i)) LwStuck(i,TRUE);	//Only these files don't
  }
  if (!ok) {
    lw_retry=tS+60;
    if (!lw_bad) LwSay(LP_LOG,LL_WARNING,"The log can't be written to the disk. Its lines stay in memory, tried again each minute");
    lw_bad=TRUE;
  } else {
    if (lw_bad) LwSay(LP_LOG,LL_NOTE,"The log is written to the disk again");
    lw_bad=FALSE;
    if (lw_pos->lost>lw_lost) {
      LwSay(LP_LOG,LL_WARNING,"%d lines were replaced in memory before they could be written",lw_pos->lost-lw_lost);
      lw_lost=lw_pos->lost;
    }
  }
  return ok;
}

U0 LwClockLook()
{//Has somebody set the clock?
  I64 us=LogTime,d;
  CDate now=Now;
  if (lw_clock) {
    d=(now-lw_clock)/CDATE_FREQ-(us-lw_clock_us)/1000000;
    if (AbsI64(d)>5) LwSay(LP_CLOCK,LL_NOTE,"The clock was set: %d seconds",d);
  }
  log_clock=lw_clock=now;
  log_clock_us=us;
  lw_clock_us=us;
}

U0 LwStop()
{//The computer stops. Everything out that is there now, and a line that it was no crash. Start.TXT says
//"stopped" only when all the rest is on the disk
  Bool ok=FALSE;
  I64 i,last;
  if (cnts.jiffies>=log_stop_end) {//Too late: whoever asked didn't wait, and may have closed the disks
    log_stop=-1;
    return;
  }
  LwSay(LP_START,LL_NOTE,"Clean stop");
  last=log_num;
  for (i=0;i<LW_FILES;i++)
    if (lw_file[i].retry) lw_file[i].retry=tS;	//Now, not in a minute
  try {
    ok=LwWrite;
    while (ok && lw_pos->num<last && cnts.jiffies<log_stop_end) {//Another processor had the lock, or it was a lot
      Sleep(5);
      ok=LwWrite;
    }
  } catch {
    Fs->catch_except=TRUE;
    ok=FALSE;
  }
  if (lw_pos->num<last || lw_crash_num!=log_crash_num) ok=FALSE;
  for (i=0;i<LW_FILES;i++)
    if (lw_file[i].len) ok=FALSE;
  if (ok && cnts.jiffies<log_stop_end && !LwSync) ok=FALSE;
  if (cnts.jiffies<log_stop_end) {
    lw_stopped=TRUE;
    lw_mark_at=tS+15;	//See LwTick
    if (!ok) LwState("incomplete");
    else if (!LwState("stopped") || !LwSync) ok=FALSE;
  } else
    ok=FALSE;
  if (ok) log_stop=0;
  else log_stop=-1;	//Not everything is on the disk: a crash record stays
}

U0 LwHour()
{
  I64 i;
  U8 name[16];
  for (i=0;i<LW_FILES;i++) {
    lw_file[i].hour=0;
    if (lw_file[i].left) {
      StrPrint(name,"%z",i,lw_names);
      LwSay(LP_LOG,LL_WARNING,"%s.log: %d lines left out, too much for one hour",name,lw_file[i].left);
      lw_file[i].left=0;
    }
  }
}

U0 LwTick()
{
  Bool urgent=FALSE,due=FALSE;
  I64 i,writes;
  if (log_stop>0) LwStop;
  else {
    if (tS>lw_minute) {
      lw_minute=tS+60;
      lw_urgents=0;
    }
    if (lw_mark_at && !lw_stopped && tS>lw_mark_at) LwMark;
    if (lw_bad) due=tS>lw_retry;
    else {
      if (log_urgent!=lw_seen_urgent && lw_urgents<LW_URGENT) urgent=TRUE;
      due=urgent || log_num!=lw_pos->num && tS>lw_next;
      for (i=0;i<LW_FILES;i++)
	if (lw_file[i].retry && tS>lw_file[i].retry) due=TRUE;
    }
    if (due) {
      if (urgent) lw_urgents++;
      lw_seen_urgent=log_urgent;
      LwClockLook;
      writes=lw_writes;
      if (LwWrite && urgent) LwSync;
      if (lw_stopped && lw_writes!=writes && tS>lw_mark_at) {//It was going to stop, and still runs
	lw_stopped=FALSE;
	LwMark;
      }
      lw_next=tS+lw_every;
      if (lw_pos->busy) lw_next=tS+1;	//Another processor had the lock: that wasn't all
      else if (!lw_every) {
	lw_next=tS+30;
	if (log_level>=LL_DEBUG) lw_next=tS+5;
	if (UsbLet && UsbLet==blkdev.boot_drv_let) lw_next=tS+60;	//A stick
      }
    }
    if (tS>lw_hour) {
      lw_hour=tS+3600;
      LwHour;
    }
    if (tS>lw_room_at && !lw_bad) {
      lw_room_at=tS+600;
      try {
	LwRoomLook;
	LwOld;
      } catch
	Fs->catch_except=TRUE;	//Again in ten minutes. The files are written all the same
    }
  }
}

U0 LwBegin()
{//Once, or again each minute until the disk can be used. Until then the lines wait in memory
  lw_retry=tS+60;
  try {
    lw_off=!DrvIsWritable(':');
    if (!lw_off) LwStartRead;
  } catch
    Fs->catch_except=TRUE;
  lw_bad=!lw_off && !lw_ready;
}

U0 LwTask(I64)
{
  I64 ticks=0;
  U0 (*flush)();
  log_task=Fs;
  log_writer=Fs;	//See LwSay
  Sleep(1500);		//Let the start go first
  LwBegin;
  try {	//This task also puts down what the drives hold back (DrvsFlushIdle): nothing may end it
    LwStartSay;
    LwCrashOld;
    LwClockLook;
    if (lw_off) LwSay(LP_LOG,LL_NOTE,"This disk can't be written: the log stays in memory");
    else LwReadMe;
  } catch
    Fs->catch_except=TRUE;
  lw_next=tS+5;
  flush=LwExport("DrvsFlushIdle");
  while (TRUE) {
    Sleep(200);
    if (flush && !(ticks&7)) (*flush)();
    try {
      if (!(ticks++&3)) LogTick;
      if (!lw_ready) {
	if (log_stop>0) log_stop=-1;	//A crash record stays
	if (tS>lw_retry) {
	  LwBegin;
	  if (lw_ready) LwStartSay;	//With its number now
	}
      } else
	LwTick;
    } catch {
      Fs->catch_except=TRUE;	//No memory just now, or a disk that went away: again later
      lw_bad=TRUE;
      lw_retry=tS+60;
    }
  }
}

U0 LwInit()
{
  I64 i;
  for (i=0;i<LW_FILES;i++) {
    lw_file[i].space=LW_BUF;
    if (i==LW_CRASH) lw_file[i].space=3*LW_BUF;
    lw_file[i].buf=MAlloc(lw_file[i].space);
    lw_file[i].size=-1;
  }
  LogSetRead;
  if (!FileFind("::/Temp/SelfBuild.HC"))	//A finished system starts without the build's own logs
    Spawn(&LwTask,NULL,"Log");
}
LwInit;
