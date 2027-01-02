//The log (docs/LOGGING.md). Every part of CalicOS writes its messages with LogPut. They are kept in
//memory here; StartUp/LogFiles.HC writes them to files.
//
//LogPut works everywhere in ring 0: any task, any processor, also inside interrupts. It never waits
//for a disk or a window, never asks for memory and never throws. Three spaces, taken once at the
//start: the first lines, which stay; the newest lines; and the lines of ring 3 programs, so that
//those can't push out the system's.

#define LOG_FIRST_SIZE	0x40000
#define LOG_NEW_SIZE	0xC0000
#define LOG_PROG_SIZE	0x10000
#define LOG_EARLY_SIZE	0x2000	//Until LogInit
#define LOG_SPIN	0x100000	//Tries to get the lock: some hundredths of a second
#define LOG_RATE	50	//Lines a second from one part, after LOG_BURST at once. In debug ten times
#define LOG_BURST	200
#define LOG_FOLD	10000000	//Microseconds in which the same text again is only counted
#define LOG_FOLD_MAX	3600000000

class CLogRing	//head and tail count bytes since the start. Lines are at tail and later
{
  U8	*buf;
  I64	size,head,tail;
};

class CLogPart	//What a part wrote last, and how much it still may
{
  I64	hash,num,count,first,last,wait,left,left_us,
	tok[2],tok_us[2],	//[0]: errors and warnings, so that the others can't use up their share
	left_mem;	//So many of those left out came from the log's own writing
  U8	level;
  Bool	started[2];
  U8	task[TASK_NAME_LEN];
};

U8 *log_part_names="loader\0start\0kernel\0memory\0clock\0settings\0log\0usb\0mouse\0keyboard\0"
	"screen\0sound\0battery\0nvme\0sata\0ide\0files\0partition\0eject\0netcard\0net\0names\0"
	"ssh\0firewall\0intrusion\0permission\0update\0trial\0install\0desktop\0compiler\0program\0"
	"crash\0";
U8 *log_level_names="error\0warning\0note\0detail\0debug\0";

I64 log_lock=0,log_num=0,	//Lines kept since the start. The last one's number
	log_calls=0,log_folded=0,log_left=0,log_busy=0,	//All lines asked for: calls+busy=
	log_own=0;		//kept-own+folded+left+busy. own: lines the log wrote about itself
I64 log_urgent=0;		//Goes up with each error and warning: LogFiles.HC writes those at once
CTask *log_writer=NULL;	//The task that writes the files, while it uses the disk: what goes wrong
			//there stays in memory. Else each fault would cause the next write
CTask *log_task=NULL;		//It, always
I64 log_stop=0,		//1: everything to the disk now, the computer stops. The task sets it to 0, or -1 if it can't
	log_stop_end=0;	//Until then, in jiffies. Later the disks may be closed
I64 log_level=LL_DEBUG;		//The setting. Everything, until it has been read
U8 log_part_level[LP_NUM];	//0: as log_level. Else the level+1, for this part alone
Bool log_serial=FALSE;		//Each line to the first serial port too: only for test machines
I64 log_serial_lock=0;
CLogRing log_rings[LOG_RINGS];
Bool log_first_full=FALSE;
CLogPart log_parts[LP_NUM];
U8 log_early[LOG_EARLY_SIZE];

//------------------------------- text of a limited length

class CLogFmt
{
  U8	*d,*end;
};

U0 LfCh(CLogFmt *f,I64 ch,I64 n=1)
{
  while (n-->0 && f->d<f->end)
    *f->d++=ch;
}

Bool LfPtr(U8 *p)
{//May text be read here? Asked again at each new page
  if (p<0x1000) return FALSE;
  return ChkPtr(p);
}

U0 LfStr(CLogFmt *f,U8 *s,I64 len,I64 max,I64 flags)
{
  I64 n=0;
  if (!s) max=0;
  else if (!LfPtr(s)) {
    s="(bad address)";
    max=13;
  }
  while (n<max) {
    if (!((s+n)(I64)&0xFFF) && !LfPtr(s+n)) max=n;
    else if (!s[n]) max=n;
    else n++;
  }
  if (flags&PRTF_TRUNCATE && n>len) n=len;
  if (!(flags&PRTF_LEFT_JUSTIFY)) LfCh(f,CH_SPACE,len-n);
  for (max=0;max<n;max++)
    LfCh(f,s[max]);
  if (flags&PRTF_LEFT_JUSTIFY) LfCh(f,CH_SPACE,len-n);
}

U0 LfNum(CLogFmt *f,U64 m,I64 radix,I64 len,I64 flags,I64 dec=0,I64 ten='A')
{//dec: this many digits stand behind a point
  U8 buf[96];
  I64 k=0,i;
  do {
    if (dec && k==dec) buf[k++]='.';
    i=ModU64(&m,radix);
    if (i<10) buf[k++]='0'+i;
    else buf[k++]=ten+i-10;
  } while ((m || k<=dec && dec) && k<90);
  i=k;
  if (flags&PRTF_NEG) i++;
  if (flags&PRTF_PAD_ZERO) {
    if (flags&PRTF_NEG) LfCh(f,'-');
    LfCh(f,'0',len-i);
  } else {
    LfCh(f,CH_SPACE,len-i);
    if (flags&PRTF_NEG) LfCh(f,'-');
  }
  while (k-->0)
    LfCh(f,buf[k]);
}

U0 LfF64(CLogFmt *f,F64 d,I64 len,I64 dec,I64 flags)
{
  I64 i;
  F64 p=1.0;
  if (dec>9) dec=9;
  if (d<0) {
    flags|=PRTF_NEG;
    d=-d;
  }
  for (i=0;i<dec;i++) p*=10;
  if (d*p<9.0e17) LfNum(f,ToI64(Round(d*p)),10,len,flags,dec);
  else LfStr(f,"(big)",len,5,0);	//Also what is no number
}

U0 LfAddr(CLogFmt *f,U8 *addr)
{//A place in the code, by name. "%p" of Print asks for memory
  I64 off=0;
  CHash *h;
  if (h=FunSegFind(addr,&off)) {
    if (h->type&HTT_FUN) LfCh(f,'&');
    LfStr(f,h->str,0,64,0);
    LfCh(f,'+');
    LfCh(f,'0');
    LfCh(f,'x');
    LfNum(f,off,16,4,PRTF_PAD_ZERO);
  } else
    LfNum(f,addr,16,0,0);
}

U0 LfDate(CLogFmt *f,CDate cdt,Bool time)
{
  CDateStruct ds;
  Date2Struct(&ds,cdt+local_time_offset);
  if (time) {
    LfNum(f,ds.hour,10,2,PRTF_PAD_ZERO);
    LfCh(f,':');
    LfNum(f,ds.min,10,2,PRTF_PAD_ZERO);
    LfCh(f,':');
    LfNum(f,ds.sec,10,2,PRTF_PAD_ZERO);
  } else {
    LfNum(f,ds.year,10,4,PRTF_PAD_ZERO);
    LfCh(f,'-');
    LfNum(f,ds.mon,10,2,PRTF_PAD_ZERO);
    LfCh(f,'-');
    LfNum(f,ds.day_of_mon,10,2,PRTF_PAD_ZERO);
  }
}

U8 *LfDefine(I64 sub,U8 *name)
{//A text from a list with a name, or NULL. Define() writes an error if there is none
  CHashDefineStr *h=NULL;
  if (LfPtr(name)) h=HashFind(name,Fs->hash_table,HTT_DEFINE_STR);
  if (!h) return NULL;
  if (sub<0) return h->data;
  if (sub<h->cnt) return h->sub_idx[sub];
  return NULL;
}

public I64 LogFmt(U8 *dst,I64 size,U8 *fmt,I64 argc,I64 *argv)
{//StrPrint for places where nothing may go wrong: it never writes more than size bytes, the 0 at
//the end included, asks for no memory and throws nothing. A missing value is a "?". It knows
//Print's letters, but e, g and n are written as f, and F (a whole file) isn't done.
//The length without the 0 comes back.
  CLogFmt f;
  I64 ch,flags,len,dec,n,arg=0,a=0,b;
  Bool have;
  if (size<1) return 0;
  f.d=dst;
  f.end=dst+size-1;
  if (LfPtr(fmt))
    while (f.d<f.end && (ch=*fmt++)) {
      if (ch!='%') LfCh(&f,ch);
      else if (*fmt=='%') {
	LfCh(&f,'%');
	fmt++;
      } else {
	flags=len=0;
	dec=-1;
	n=1;
	if (*fmt=='-') {
	  flags|=PRTF_LEFT_JUSTIFY;
	  fmt++;
	}
	if (*fmt=='0') {
	  flags|=PRTF_PAD_ZERO;
	  fmt++;
	}
	while ('0'<=*fmt<='9')
	  len=len*10+ *fmt++ -'0';
	if (*fmt=='*') {
	  fmt++;
	  if (arg<argc) len=argv[arg++];
	}
	if (*fmt=='.') {
	  fmt++;
	  dec=0;
	  while ('0'<=*fmt<='9')
	    dec=dec*10+ *fmt++ -'0';
	  if (*fmt=='*') {
	    fmt++;
	    if (arg<argc) dec=argv[arg++];
	  }
	}
	while (*fmt=='$$' || *fmt=='/' || *fmt==',' || *fmt=='t' || *fmt=='l') {
	  if (*fmt=='t') flags|=PRTF_TRUNCATE;
	  fmt++;
	}
	if (*fmt=='h') {//Repeat a letter; for numbers it is left out
	  fmt++;
	  n=0;
	  if (*fmt=='?' || *fmt=='-') fmt++;
	  if (*fmt=='*') {
	    fmt++;
	    if (arg<argc) n=argv[arg++];
	  }
	  while ('0'<=*fmt<='9')
	    n=n*10+ *fmt++ -'0';
	}
	len=ClampI64(len,0,size);
	ch=*fmt;
	if (ch) fmt++;
	have=arg<argc;
	if (have) a=argv[arg++];
	if (!have) LfCh(&f,'?');
	else
	  switch (ch) {
	    case 's':
	    case 'q':
	    case 'Q':
	      if (dec<0) dec=size;
	      LfStr(&f,a,len,dec,flags);
	      break;
	    case 'S':
	      LfStr(&f,LfDefine(-1,a),len,size,flags);
	      break;
	    case 'z':
	    case 'Z':
	      b=0;
	      if (arg<argc) b=argv[arg++];
	      if (ch=='Z') b=LfDefine(MaxI64(a,0),b);
	      else if (LfPtr(b)) b=LstSub(a,b);
	      LfStr(&f,b,len,size,flags);
	      break;
	    case 'c':
	    case 'C':
	      n=ClampI64(n,0,size);
	      while (n-->0) {
		b=a;
		while (b && b!=-1) {
		  if (ch=='C') LfCh(&f,ToUpper(b&0xFF));
		  else LfCh(&f,b&0xFF);
		  b>>=8;
		}
	      }
	      break;
	    case 'd':
	      if (a<0) {
		flags|=PRTF_NEG;
		a=-a;
	      }
	    case 'u':
	      LfNum(&f,a,10,len,flags);
	      break;
	    case 'X':
	      LfNum(&f,a,16,len,flags);
	      break;
	    case 'x':
	      LfNum(&f,a,16,len,flags,0,'a');
	      break;
	    case 'b':
	    case 'B':
	      LfNum(&f,a,2,len,flags);
	      break;
	    case 'f':
	    case 'e':
	    case 'g':
	    case 'n':
	      if (dec<0) dec=0;
	      LfF64(&f,a(F64),len,dec,flags);
	      break;
	    case 'p':
	    case 'P':
	      LfAddr(&f,a);
	      break;
	    case 'D':
	    case 'T':
	      LfDate(&f,a,ch=='T');
	      break;
	    default:
	      LfCh(&f,'?');
	  }
      }
    }
  *f.d=0;
  return f.d-dst;
}

I64 LogFmtF(U8 *dst,I64 size,U8 *fmt,...)
{
  return LogFmt(dst,size,fmt,argc,argv);
}

//------------------------------- the lines in memory

public I64 LogTime()
{//Microseconds since the start. Without floating point: an interrupt would spoil a task's numbers
  I64 t,f;
  if (cnts.HPET_freq) {
    t=HPETSure-cnts.HPET_initial;
    f=cnts.HPET_freq;
  } else {
    t=SysTimerRead;
    f=SYS_TIMER_FREQ;
  }
  return t/f*1000000+t%f*1000000/f;
}

Bool LogLock()
{//With interrupts off. Not for ever: if whoever holds it was stopped by an error or is another
//processor that was switched off, the line is lost, not the computer.
  I64 i;
  if (!log_rings[LOGR_NEW].size) {//The very first line: nothing else runs yet
    log_rings[LOGR_NEW].buf=log_early;
    log_rings[LOGR_NEW].size=LOG_EARLY_SIZE;
    log_first_full=TRUE;	//There is no space for them yet
  }
  for (i=0;i<LOG_SPIN;i++) {
    if (!LBts(&log_lock,0)) return TRUE;
    PAUSE
  }
  return FALSE;
}

CLogRec *LogRoom(CLogRing *r,I64 size)
{//A place for size bytes in one piece. The oldest lines go
  CLogRec *rec;
  I64 rest=r->size-r->head%r->size,need=size;
  if (rest<size) need+=rest;
  while (r->head+need-r->tail>r->size) {
    rec=r->buf+r->tail%r->size;
    r->tail+=rec->size;
  }
  rec=r->buf+r->head%r->size;
  if (rest<size) {
    rec->size=rest;
    rec->len=0xFFFF;
    r->head+=rest;
    rec=r->buf;
  }
  rec->size=size;
  return rec;	//The caller adds size to the head when all is in it: LogCrash reads without the lock
}

U0 LogKeep(I64 part,I64 level,I64 us,U8 *task,U8 *text,I64 len)
{//With the lock
  CLogRing *r=&log_rings[LOGR_NEW];
  CLogRec *rec;
  I64 size=(offset(CLogRec.text)+len+8)&~7;
  if (part==LP_PROGRAM && log_rings[LOGR_PROG].size) r=&log_rings[LOGR_PROG];
  else if (!log_first_full) {
    if (log_rings[LOGR_FIRST].head+size<=log_rings[LOGR_FIRST].size) r=&log_rings[LOGR_FIRST];
    else log_first_full=TRUE;
  }
  if (level<=LL_WARNING) log_urgent++;	//With LOGF_MEMORY it is more
  rec=LogRoom(r,size);
  rec->part=part;
  rec->level=level;
  rec->us=us;
  rec->num=++log_num;
  rec->len=len;
  MemCpy(rec->task,task,TASK_NAME_LEN);
  MemCpy(rec->text,text,len);
  rec->text[len]=0;
  r->head+=size;	//Now it is there
}

U0 LogFold(CLogPart *p,I64 part,I64 us)
{//How often the last line came again. With the lock
  U8 buf[96];
  I64 n,t=(p->last-p->first)/100000;
  if (p->count) {
    n=LogFmtF(buf,96,"line %d repeated %d times in %d.%d s",p->num,p->count,t/10,t%10);
    log_own++;
    LogKeep(part,p->level,us,p->task,buf,n);
    p->count=0;
    p->first=us;
  }
}

U0 LogLeftOut(CLogPart *p,I64 part,I64 us)
{//With the lock
  U8 buf[96];
  I64 n,level=LL_WARNING;
  if (p->left) {
    if (p->left==p->left_mem) level|=LOGF_MEMORY;
    n=LogFmtF(buf,96,"%d lines left out, they came too fast",p->left);
    log_own++;
    LogKeep(part,level,us,p->task,buf,n);
    p->left=p->left_mem=0;
    p->left_us=us;
  }
}

public Bool LogWants(I64 part,I64 level)
{//Does the setting ask for this level from this part?
  I64 l=log_level;
  if (!(0<=part<LP_NUM)) part=LP_KERNEL;
  if (log_part_level[part]) l=log_part_level[part]-1;
  return level<=l;
}

U0 LogSerial(I64 us,I64 part,I64 level,U8 *task,U8 *text)
{
  U8 buf[LOG_TEXT+128],*s=buf;
  I64 i;
  LogFmtF(buf,LOG_TEXT+128,"LOG %d.%06d %z %z %s %s\n",us/1000000,us%1000000,level,log_level_names,
	part,log_part_names,task,text);
  PUSHFD
  CLI
  for (i=0;i<LOG_SPIN && LBts(&log_serial_lock,0);i++)
    PAUSE
  if (i<LOG_SPIN) {
    while (*s) {
      for (i=0;i<10000 && !(InU8(0x3FD)&0x20);i++)
	PAUSE
      OutU8(0x3F8,*s++);
    }
    LBtr(&log_serial_lock,0);
  }
  POPFD
}

U0 LogTask(U8 *dst,U8 *name)
{//One word, TASK_NAME_LEN bytes with the 0
  I64 i,ch;
  MemSet(dst,0,TASK_NAME_LEN);
  for (i=0;i<TASK_NAME_LEN-1 && (ch=name[i]);i++) {
    if (ch==CH_SPACE) ch='_';
    else if (ch<CH_SPACE || ch==127) ch='?';
    dst[i]=ch;
  }
  if (!i) *dst='-';
}

U0 LogLater(I64 *t,I64 us)
{//Times are taken before the lock, so another processor can come first with a later one. That one stays.
//More than a second back: the clock itself changed
  if (us>*t || *t-us>1000000) *t=us;
}

public Bool (*fp_log_aside)(I64 part,I64 level,I64 us,U8 *text,I64 len)=NULL;	//TRUE: it keeps the line, and the log
	//doesn't. Called everywhere, also in interrupts. Never for errors. See Worker/Worker.HC

U0 LogPutTxt(I64 part,I64 level,U8 *name,U8 *text,I64 len,I64 *num=NULL)
{//text is the caller's own, LOG_TEXT+1 bytes: it is made clean here. *num gets the line's number if it
//is taken, before anybody can read it
  I64 i,k,rate=LOG_RATE,us=LogTime,hash=level+1,mem=0;
  U8 task[TASK_NAME_LEN];
  CLogPart *p;
  if (!(0<=part<LP_NUM)) part=LP_KERNEL;
  level=ClampI64(level,0,LL_NUM-1);
  if (log_writer && log_writer==Fs) {
    mem=LOGF_MEMORY;
    hash+=mem;	//Never counted as a repeat of somebody else's line
  }
  while (len && (text[len-1]=='\n' || text[len-1]==CH_SPACE || text[len-1]=='\r'))
    len--;
  text[len]=0;
  LogTask(task,name);
  for (i=0;i<len;i++) {
    if (text[i]=='\t') text[i]=CH_SPACE;
    else if (text[i]<CH_SPACE || text[i]==127) text[i]='?';	//Nobody writes a second line
    hash=(hash^text[i])*0x100000001B3;
  }
  for (i=0;i<TASK_NAME_LEN;i++)
    hash=(hash^task[i])*0x100000001B3;
  if (fp_log_aside && level>LL_ERROR && !num && (*fp_log_aside)(part,level,us,text,len)) return;
  k=level>LL_WARNING;
  if (LogWants(part,LL_DEBUG)) rate*=10;
  PUSHFD
  CLI
  if (!LogLock) {
    lock log_busy++;
    POPFD
    return;
  }
  log_calls++;
  p=&log_parts[part];
  if (p->num && p->hash==hash && us-p->last<LOG_FOLD && (part!=LP_CRASH || level!=LL_ERROR)) {//Each crash has its line
    p->count++;
    LogLater(&p->last,us);
    log_folded++;
  } else {
    if (!p->started[k]) {
      p->started[k]=TRUE;
      p->tok[k]=LOG_BURST/LOG_RATE*rate*1000000;
    } else if (us>p->tok_us[k])
      p->tok[k]=MinI64(p->tok[k]+MinI64(us-p->tok_us[k],100000000)*rate,LOG_BURST/LOG_RATE*rate*1000000);
    LogLater(&p->tok_us[k],us);
    if (p->tok[k]<1000000) {
      p->left++;
      if (mem) p->left_mem++;
      log_left++;
    } else {
      p->tok[k]-=1000000;
      LogFold(p,part,us);
      if (us-p->left_us>1000000) LogLeftOut(p,part,us);
      LogKeep(part,level|mem,us,task,text,len);
      p->hash=hash;
      p->num=log_num;
      if (num) *num=log_num;
      p->level=level|mem;
      p->first=p->last=us;
      p->wait=LOG_FOLD;
      MemCpy(p->task,task,TASK_NAME_LEN);
    }
  }
  LBtr(&log_lock,0);
  POPFD
  if (log_serial) LogSerial(us,part,level,task,text);
}

public U0 LogPut(I64 part,I64 level,U8 *fmt,...)
{//Write a line in the log: LogPut(LP_USB,LL_WARNING,"Port %d: the stick doesn't answer\n",port);
//Works everywhere in ring 0, also in interrupts. Never waits, never throws. What must never be in
//it: passwords, keys, what a person types, what is in files. See docs/LOGGING.md.
  U8 text[LOG_TEXT+8];
  I64 n;
  if (level>=LL_DEBUG && !LogWants(part,LL_DEBUG)) return;
  n=LogFmt(text,LOG_TEXT+1,fmt,argc,argv);
  LogPutTxt(part,level,Fs->task_name,text,n);
}

public U0 LogTick()
{//Now and then: what was only counted gets its line, also when the part writes nothing more
  I64 i,us=LogTime;
  CLogPart *p=log_parts;
  PUSHFD
  CLI
  if (LogLock) {
    for (i=0;i<LP_NUM;i++,p++) {
      if (p->count && us-p->first>p->wait) {
	LogFold(p,i,us);
	p->wait=MinI64(p->wait*2,LOG_FOLD_MAX);	//A fault that never ends: less and less often
      }
      if (us-p->left_us>1000000) LogLeftOut(p,i,us);
    }
    LBtr(&log_lock,0);
  }
  POPFD
}

public Bool LogNext(CLogPos *pos,CLogLine *l)
{//The next line after *pos, from memory, in the order they were written. *pos all 0: the first line
//there is. FALSE: no more. pos->lost: lines that were replaced before they were read.
  I64 i,best,steps;
  CLogRing *r;
  CLogRec *rec,*res;
ln_again:
  res=NULL;
  best=-1;
  steps=0;
  pos->busy=FALSE;
  PUSHFD
  CLI
  if (!LogLock) {
    pos->busy=TRUE;
    POPFD
    return FALSE;
  }
  if (pos->gen!=log_rings[LOGR_FIRST].size) {//LogInit moved them since
    MemSet(pos->at,0,sizeof(I64)*LOG_RINGS);
    pos->gen=log_rings[LOGR_FIRST].size;
  }
  for (i=0;i<LOG_RINGS;i++) {
    r=&log_rings[i];
    if (pos->at[i]<r->tail) pos->at[i]=r->tail;
    rec=NULL;
    while (pos->at[i]<r->head && !rec && steps<100) {
      steps++;
      rec=r->buf+pos->at[i]%r->size;
      if (rec->len==0xFFFF || rec->num<=pos->num) {
	pos->at[i]+=rec->size;
	rec=NULL;
      }
    }
    if (rec && (!res || rec->num<res->num)) {
      res=rec;
      best=i;
    }
  }
  if (steps<100 && res) {
    pos->at[best]+=res->size;
    pos->lost+=res->num-pos->num-1;
    pos->num=res->num;
    l->num=res->num;
    l->us=res->us;
    l->part=res->part;
    l->level=res->level&~LOGF_MEMORY;
    l->memory=(res->level&LOGF_MEMORY)!=0;
    l->len=res->len;
    MemCpy(l->task,res->task,TASK_NAME_LEN);
    MemCpy(l->text,res->text,res->len+1);
  }
  LBtr(&log_lock,0);
  POPFD
  if (steps>=100) goto ln_again;	//Far to go: the lock is free in between
  return res!=NULL;
}

//------------------------------- a crash

I64 log_start=0,log_clock_us=0;	//Which start this is, and the clock at one moment: from LogFiles.HC
CDate log_clock=0;
CLogCrash *log_crash_old=NULL;	//What the start before this one left, for LogFiles.HC
I64 log_crash_found=0;		//1: a good one. 2: one that is damaged
I64 log_crashing=0,log_crash_us=0,
	log_crash_num=0;	//The line of the crash that is in the record. -1: it has none. 0: no crash
/*Up to three places with the same in them, the best one first. LogInit finds them when nothing else runs yet. Two are kept
out of the pools for this (MemCrashLook in Mem/BlkPool.HC). Without those, the first is ordinary memory: then a
start may have cleared it before anybody looks. The third is below 1 MB, and an old BIOS may clear that.*/
#define LOG_PLACES	3
CLogCrash *log_crash_at=NULL,	//The record is made here, then copied to the others
	*log_crash_place[LOG_PLACES]={NULL,NULL,NULL};
I64 log_crash_turn=0,	//While a record is written: LOG_MAKING, or the place that gets its copy
	log_crash_cpu=0,
	log_crash_rip=0,log_crash_what=0;	//Of the crash itself. Writing the record may crash as well
Bool log_crash_again=FALSE;
#define LOG_MAKING	-1
CLogRec *log_crash_last;

I64 LogSum(CLogCrash *h)
{//Of everything behind the first three fields
  I64 i,n=h->size/8,*p=h,sum=h->size;
  for (i=3;i<n;i++)
    sum=(sum^p[i])*0x100000001B3;
  return sum;
}

Bool LogRecOk(CLogRec *rec)
{//Another processor may have stopped in the middle of one
  return offset(CLogRec.text)<rec->size<=offset(CLogRec.text)+LOG_TEXT+16 && !(rec->size&7) &&
	rec->len<rec->size-offset(CLogRec.text) && rec->part<LP_NUM;
}

Bool LogRecWhole(CLogRec *rec,I64 rest)
{//A copy that nobody changes any more, with rest bytes up to its end: does everything in it fit?
  if (rest<offset(CLogRec.text)+8 || !LogRecOk(rec)) return FALSE;
  if (rec->size>rest || rec->len>LOG_TEXT || rec->text[rec->len]) return FALSE;
  if (rec->task[TASK_NAME_LEN-1] || (rec->level&~LOGF_MEMORY)>=LL_NUM) return FALSE;
  return TRUE;
}

U0 LogCrashSay(U8 *fmt,...)
{//One more line at the record's end
  CLogCrash *h=log_crash_at;
  CLogRec *rec=h(U8 *)+h->size;
  I64 n;
  if (h->size>LOG_CRASH_SIZE-0x400) return;
  n=LogFmt(rec->text,LOG_TEXT+1,fmt,argc,argv);
  rec->len=n;
  rec->size=(offset(CLogRec.text)+n+8)&~7;
  rec->part=LP_CRASH;
  rec->level=LL_ERROR;
  rec->us=log_crash_us;
  rec->num=log_num+(++h->cnt);
  LogTask(rec->task,Fs->task_name);
  h->size+=rec->size;
  h->sum=LogSum(h);
}

CLogCrash *LogLow()
{//The second place, if the kernel doesn't reach up to it and the memory map calls it normal memory
  CBinFile *k=(mem_boot_base&0xFFFFFFFF)-sizeof(CBinFile);
  CMemE820 *m=MEM_E820;
  CLogCrash *res=NULL;
  if (k(I64)+k->file_size>LOG_CRASH_AT) return NULL;
  while (m->type) {
    if (m->base<LOG_CRASH_AT+LOG_CRASH_SIZE && m->base+m->len>LOG_CRASH_AT) {
      if (m->type!=1) return NULL;
      if (m->base<=LOG_CRASH_AT && m->base+m->len>=LOG_CRASH_AT+LOG_CRASH_SIZE) res=LOG_CRASH_AT;
    }
    m++;
  }
  return res;
}

U0 LogCrashCopy()
{//To the places from log_crash_turn on. It is in memory itself after each, so a later one can't spoil it
  CLogCrash *h;
  while (0<=log_crash_turn<LOG_PLACES) {
    h=log_crash_place[log_crash_turn];
    if (h && h!=log_crash_at) {
      MemCpy(h,log_crash_at,log_crash_at->size);
      WBINVD
    }
    log_crash_turn++;
  }
  log_crash_turn=0;
}

U0 LogCrashOut()
{
  WBINVD
  log_crash_turn=0;
  LogCrashCopy;
}

U0 LogCrashClear()
{
  I64 i;
  for (i=0;i<LOG_PLACES;i++)
    if (log_crash_place[i]) log_crash_place[i]->mark=0;
  WBINVD
}

U0 LogPutCrash(U8 *fmt,...)
{//A crash's own line. log_crash_num gets its number
  U8 text[LOG_TEXT+8];
  I64 n=LogFmt(text,LOG_TEXT+1,fmt,argc,argv);
  LogPutTxt(LP_CRASH,LL_ERROR,Fs->task_name,text,n,&log_crash_num);
}

U0 LogCrashLine(I64 num)
{//Also as a line like all others: from the debugger the system can go on
  if (num==I_DBG) LogPutCrash("The system stopped: %s %c",dbg.msg,Fs->except_ch);
  else LogPutCrash("Crash: fault %d at %X, processor %d",num,log_crash_rip,Gs->num);
}

U0 LogCrashMake(I64 num)
{//The system stops here, or the debugger opens. Disks can't be trusted now, so nothing is written to one:
//what happened and the last lines go to a place in memory that is kept for this. The next start looks there. No lock
//is waited for, and no memory asked for. num: the fault, or I_DBG for Panic.
//Another processor may still write lines. It moves the tail before it replaces old ones and the head after
//a new one is complete. So what was read or copied is right if the tail hasn't passed it afterwards
  CLogCrash *h=log_crash_at;
  CLogRing *r;
  CLogRec *rec;
  Bool ok,skip;
  I64 i,n,num2,at,us,first,steps,size=sizeof(CLogCrash),
	last[LOG_CRASH_LINES];	//Where: at*LOG_RINGS+ring+1, 0: not found
  us=cnts.jiffies*(1000000/JIFFY_FREQ);
  if (cnts.HPET_freq) us=LogTime;	//Without it, reading the time takes a lock
  if (h && (!log_crash_us || us-log_crash_us>2000000)) {//Else: the first processor tells of the
    log_crash_us=us;						//same crash on another
    log_crash_num=-1;
    log_crash_turn=LOG_MAKING;
    h->mark=0;
    MemSet(last,0,sizeof(I64)*LOG_CRASH_LINES);
    first=log_num-LOG_CRASH_LINES+1;
    for (i=0;i<LOG_RINGS;i++) {
      r=&log_rings[i];
      at=r->tail;
      for (steps=0;at<r->head && steps<20000;steps++) {
	rec=r->buf+at%r->size;
	n=rec->size;
	num2=0;
	skip=rec->len==0xFFFF;
	ok=LogRecOk(rec);
	if (!skip) num2=rec->num;
	if (at<r->tail) at=r->tail;	//It was replaced while it was read
	else if (skip && 8<=n<=r->size) at+=n;
	else if (skip || !ok) at=r->head;
	else {
	  //Not log_num: another processor may still add lines
	  if (first<=num2<first+LOG_CRASH_LINES) last[num2-first]=at*LOG_RINGS+i+1;
	  at+=n;
	}
      }
    }
    for (i=0;i<LOG_CRASH_LINES;i++)
      if (last[i]) {
	at=(last[i]-1)/LOG_RINGS;
	r=&log_rings[(last[i]-1)%LOG_RINGS];
	rec=r->buf+at%r->size;
	n=rec->size;
	if (n<=offset(CLogRec.text)+LOG_TEXT+16) {
	  MemCpy(h(U8 *)+size,rec,n);
	  if (at>=r->tail && LogRecWhole(h(U8 *)+size,n)) size+=n;
	}
      }
    h->size=size;
    h->cnt=0;
    h->start=log_start;
    h->clock=log_clock;
    h->clock_us=log_clock_us;
    h->mark=LOG_CRASH_MARK;
    if (num==I_DBG) LogCrashSay("The system stopped: %s %c",dbg.msg,Fs->except_ch);
    else LogCrashSay("Crash: fault %d at %X, processor %d",num,log_crash_rip,Gs->num);
    LogCrashOut;
    LogCrashLine(num);
  }
}

Bool LogCrashNext()
{//Writing to a place crashed. That one is left out from now on. FALSE: it was the last, or it wasn't that
  I64 i;
  if (log_crash_turn==LOG_MAKING) {
    log_crash_turn=0;
    for (i=0;i<LOG_PLACES;i++)
      if (log_crash_place[i]==log_crash_at) log_crash_place[i]=NULL;
    log_crash_at=NULL;
    for (i=LOG_PLACES-1;i>=0;i--)
      if (log_crash_place[i]) log_crash_at=log_crash_place[i];
    return log_crash_at!=NULL;
  }
  if (!(0<log_crash_turn<LOG_PLACES)) return FALSE;
  log_crash_place[log_crash_turn++]=NULL;
  return TRUE;
}

U0 LogCrash(I64 num)
{
  Bool making;
  if (!LBts(&log_crashing,0)) {
    log_crash_cpu=Gs->num;
    log_crash_rip=Fs->rip;
    log_crash_what=num;
    log_crash_again=FALSE;
    LogCrashMake(num);
  } else {//A crash in here. Each time there is one place less
    if (Gs->num!=log_crash_cpu) return;
    making=log_crash_turn==LOG_MAKING;
    if (!LogCrashNext) return;
    log_crash_again=TRUE;
    if (making) {
      log_crash_us=0;
      LogCrashMake(log_crash_what);
    } else {
      LogCrashCopy;
      LogCrashLine(log_crash_what);
    }
  }
  LBtr(&log_crashing,0);
}

U0 LogCrashNames(I64 num)
{//Later, when the screen has it already: the places' names. Looking for them could crash too
  CLogCrash *h=log_crash_at;
  U8 *a[6];
  I64 i;
  if (!h) return;
  if (h->mark!=LOG_CRASH_MARK || h->cnt!=1 || LBts(&log_crashing,0)) return;
  for (i=0;i<6;i++)
    if (num==I_DBG && Fs->except_ch) a[i]=Fs->except_callers[i];	//Of the exception nobody caught
    else a[i]=TaskCaller(Fs,i,TRUE);
  if (log_crash_again) LogCrashSay("in %p. Who called it is lost: a place for this record crashed too",log_crash_rip);
  else LogCrashSay("in %p, called from %p, %p, %p, %p, %p",a[0],a[1],a[2],a[3],a[4],a[5]);
  LogCrashOut;
  LBtr(&log_crashing,0);
}

Bool LogCrashOk(CLogCrash *h)
{//The sum says only that nothing changed since. Each line must fit too: LwCrashOld goes through them
  CLogRec *rec;
  I64 at;
  if (!(sizeof(CLogCrash)<h->size<=LOG_CRASH_SIZE) || h->size&7 || h->sum!=LogSum(h)) return FALSE;
  for (at=sizeof(CLogCrash);at<h->size;at+=rec->size) {
    rec=h(U8 *)+at;
    if (!LogRecWhole(rec,h->size-at)) return FALSE;
  }
  return TRUE;
}

I64 LogCrashWhen(CLogCrash *h)
{//The time of its last line, in that start
  CLogRec *rec;
  I64 at,res=0;
  for (at=sizeof(CLogCrash);at<h->size;at+=rec->size) {
    rec=h(U8 *)+at;
    res=rec->us;
  }
  return res;
}

U0 LogCrashLook()
{//At the start: did the one before leave a record? The newest good one counts. Afterwards all places are empty
  CLogCrash *h,*best=NULL;
  I64 i;
  Bool bad=FALSE;
  for (i=0;i<LOG_PLACES;i++) {
    h=log_crash_place[i];
    if (h && h->mark==LOG_CRASH_MARK) {
      if (!LogCrashOk(h)) bad=TRUE;
      else if (!best) best=h;
      else if (h->clock>best->clock || h->clock==best->clock && LogCrashWhen(h)>LogCrashWhen(best)) best=h;
    }
  }
  if (best) {
    log_crash_old=AMAlloc(best->size);
    MemCpy(log_crash_old,best,best->size);
    log_crash_found=1;
  } else if (bad)
    log_crash_found=2;
  LogCrashClear;
}

U0 LogInit()
{//Once, as soon as there is memory. Without it the lines stay in the small space in the kernel
  CLogRing old,*r=&log_rings[LOGR_FIRST];
  U8 *m=NULL;
  I64 at;
  CLogRec *rec;
  try {
    log_crash_at=mem_crash_places[0];	//Not cleared, see above
    if (!log_crash_at) log_crash_at=MAlloc(LOG_CRASH_SIZE);
    log_crash_place[0]=log_crash_at;
    log_crash_place[1]=mem_crash_places[1];
    log_crash_place[2]=LogLow;
    LogCrashLook;
    m=CAlloc(LOG_FIRST_SIZE+LOG_NEW_SIZE+LOG_PROG_SIZE);
  } catch
    Fs->catch_except=TRUE;
  if (sys_boot_blk==2 || sys_boot_blk==3) log_level=LL_DEBUG;	//Command line, safe mode
  if (!m) return;
  PUSHFD
  CLI
  if (LogLock) {
    MemCpy(&old,&log_rings[LOGR_NEW],sizeof(CLogRing));
    MemSet(&log_rings[LOGR_NEW],0,sizeof(CLogRing));
    r->buf=m;
    r->size=LOG_FIRST_SIZE;
    for (at=old.tail;at<old.head;at+=rec->size) {
      rec=old.buf+at%old.size;
      if (rec->len!=0xFFFF) {
	MemCpy(r->buf+r->head,rec,rec->size);
	r->head+=rec->size;
      }
    }
    log_rings[LOGR_NEW].buf=m+LOG_FIRST_SIZE;
    log_rings[LOGR_NEW].size=LOG_NEW_SIZE;
    log_rings[LOGR_PROG].buf=m+LOG_FIRST_SIZE+LOG_NEW_SIZE;
    log_rings[LOGR_PROG].size=LOG_PROG_SIZE;
    log_first_full=FALSE;
    LBtr(&log_lock,0);
  }
  POPFD
}

public U0 LogStop()
{//Before a restart or switching off: the log goes to the disk, with a line that this was no crash.
//At most 3 seconds, and only if the system still works.
  I64 crash=log_crash_num;
  if (!log_task || log_task==Fs || IsDbgMode || !(GetRFlags&RFLAGG_NORMAL)) return;
  if (!TaskValidate(log_task)) return;
  log_stop_end=cnts.jiffies+3*JIFFY_FREQ;
  log_stop=1;
  while (log_stop>0 && cnts.jiffies<log_stop_end)
    Sleep(5);
  if (!log_stop && crash==log_crash_num) LogCrashClear;	//The system went on after a crash, and Crashes.log has it
}

//------------------------------- the names from before: SysLog and its readers

I64 LogProgram(CR3Proc *p,U8 *text,I64 len)
{//A program in ring 3 says something: always part "program" and level "note", with the name that the
//system gave its task. 20 lines at once, then 5 a second, and 64 KB until it ends. All programs
//together have the limit of a part, see LogWants. 1: taken. 0: left out
  I64 us=LogTime,n;
  U8 st[80];
  if (!p->log_us) {
    p->log_us=us;
    p->log_may=20;
  }
  n=(us-p->log_us)/200000;
  if (n>0) {
    p->log_us+=n*200000;
    p->log_may=MinI64(20,p->log_may+n);
  }
  if (p->log_len>0x10000) return 0;	//It was told below
  if (p->log_may<1) {
    p->log_left++;
    return 0;
  }
  p->log_may--;
  if (p->log_left) {
    n=LogFmtF(st,80,"%d lines left out, they came too fast",p->log_left);
    p->log_left=0;
    LogPutTxt(LP_PROGRAM,LL_NOTE,Fs->task_name,st,n);
  }
  p->log_len+=len+1;
  if (p->log_len>0x10000) {//This one doesn't fit any more
    n=LogFmtF(st,80,"This program has written 64 KB. The rest is left out");
    LogPutTxt(LP_PROGRAM,LL_NOTE,Fs->task_name,st,n);
    return 0;
  }
  LogPutTxt(LP_PROGRAM,LL_NOTE,Fs->task_name,text,len);
  return 1;
}

public U0 SysLog(U8 *fmt,...)
{//For what has no part and level yet
  U8 text[LOG_TEXT+8];
  I64 n=LogFmt(text,LOG_TEXT+1,fmt,argc,argv);
  LogPutTxt(LP_KERNEL,LL_DETAIL,Fs->task_name,text,n);
}

public I64 SysLogTotal()
{//Lines since the start. Larger than before: there are new messages.
  return log_num;
}

public U8 *SysLogSince(I64 *_pos)
{//What was logged after line *_pos (0: everything still kept), as text: Free it after.
//*_pos becomes the last line's number.
  CLogPos *pos=CAlloc(sizeof(CLogPos));
  CLogLine *l=MAlloc(sizeof(CLogLine));
  I64 n=0,size=0x4000;
  U8 *res=MAlloc(size),*big;
  pos->num=*_pos;
  while (LogNext(pos,l)) {
    if (n+LOG_TEXT+256>size) {
      big=MAlloc(size*2);
      MemCpy(big,res,n);
      Free(res);
      res=big;
      size*=2;
    }
    if (pos->lost) {
      n+=LogFmtF(res+n,64,"(%d older lines are no longer in memory)\n",pos->lost);
      pos->lost=0;
    }
    n+=LogFmtF(res+n,LOG_TEXT+64,"%4d.%03d %z",l->us/1000000,l->us/1000%1000,l->part,log_part_names);
    if (l->level<=LL_WARNING) n+=LogFmtF(res+n,LOG_TEXT+64," %z",l->level,log_level_names);
    n+=LogFmtF(res+n,LOG_TEXT+64,": %s\n",l->text);
  }
  res[n]=0;
  *_pos=pos->num;
  Free(l);
  Free(pos);
  return res;
}

public U8 *SysLogTxt()
{//The lines in memory as one text: Free it after.
  I64 pos=0;
  return SysLogSince(&pos);
}
