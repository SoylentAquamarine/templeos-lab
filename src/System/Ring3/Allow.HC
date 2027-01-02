//Allow.HC - what a program in ring 3 may do beyond its own window (docs/PROTECTION.md, "Programs ask").
//Its source says what it needs: #needs network "to fetch the forecast". That gives nothing yet. The
//first time it wants it, the system asks the person. A yes belongs to exactly these sources: the
//compiler hands over everything it took in, and the checksum of all that is what is written down.
#define R3_ALLOWED	"::/etc/allowed.txt"	//what checksum date program
#define R3_NOES_MAX	3
I64 r3_allow_gen=0;	//Goes up when someone takes a yes back
I64 r3_kept_gen=0;	//The same for a list of files that a program remembers: Picked.HC

U0 R3Hash(CR3Win *w,U8 *src)
{//The checksum of all sources, with their names from the program's folder on
  CSha256 c;
  CCmpNote *n;
  U8 *abs=FileNameAbs(src),sum[32];
  I64 i,dir=0;
  if (StrLastOcc(abs,"/")) dir=StrLastOcc(abs,"/")-abs;
  Sha256Init(&c);
  Sha256Upd(&c,w->prog,StrLen(w->prog)+1);
  for (n=w->notes;n;n=n->next)
    if (!n->type) {
      i=dir;
      if (StrLen(n->name)<i) i=0;	//From another folder, with a shorter name
      Sha256Upd(&c,n->name+i,StrLen(n->name+i)+1);
      Sha256Upd(&c,&n->size,sizeof(I64));
      Sha256Upd(&c,n->text,n->size);
    }
  Sha256Fin(&c,sum);
  for (i=0;i<32;i++) StrPrint(w->hash+2*i,"%02X",sum[i]);
  Free(abs);
}

U8 *R3Plain(U8 *st,I64 max)
{//Only letters that can't be a command or spoil the question. Free it
  U8 *res=CAlloc(max+1);
  I64 i;
  for (i=0;i<max && st[i];i++)
    if ('A'<=st[i]<='Z' || 'a'<=st[i]<='z' || '0'<=st[i]<='9' || StrOcc(" .,:;!?'()/+-_",st[i])) res[i]=st[i];
    else res[i]=' ';
  return res;
}

Bool R3PathOk(U8 *s)
{//As R3NameOk, but with every letter a file can have. No ~: FAT has a short name with one for long names
  U8 *s1;
  for (s1=s;*s1;s1++) {
    if (*s1!='/' && (*s1=='~' || !Bt(char_bmp_filename,*s1))) return FALSE;
    if (*s1=='.' && (s1==s || s1[-1]=='/')) return FALSE;
    if (*s1=='/' && (s1==s || s1[1]=='/')) return FALSE;
    if ((*s1==' ' || *s1=='.') && (!s1[1] || s1[1]=='/')) return FALSE;	//FAT drops these: "Ring3." is Ring3
  }
  return TRUE;
}

Bool R3FolderOk(U8 *abs)
{//May a program ask for this one at all? Not a whole drive, not what the system or another CalicOS keeps,
//not C:/Home itself: files right in there run in ring 0 at the start. FAT tells no A from a
  U8 *st=abs+3,*end;
  I64 n;
  if (StrLen(abs)<4 || abs[1]!=':' || abs[2]!='/' || !R3PathOk(st)) return FALSE;
  end=StrFirstOcc(st,"/");
  n=StrLen(st);
  if (end) n=end-st;
  if (n==4 && !StrNICmp(st,"Home",4)) {
    if (!end) return FALSE;
    st=end+1;
    if (!StrNICmp(st,"Ring3",5) && (!st[5] || st[5]=='/')) return FALSE;
    return *st!=0;
  }
  if (!StrNICmp(abs,"C:",2)) return FALSE;	//Everything else on C is the system's
  if (n==6 && !StrNICmp(st,"System",6) || n==3 && (!StrNICmp(st,"etc",3) || !StrNICmp(st,"EFI",3)) ||
	n==4 && (!StrNICmp(st,"Boot",4) || !StrNICmp(st,"Logs",4)) || n>=6 && !StrNICmp(st,"Backup",6)) return FALSE;
  return TRUE;
}

U8 *R3FolderAbs(U8 *st)
{//~/Music as C:/Home/Music. Works on the text alone, so nothing on the disk can change it. NULL if it isn't fit
  U8 *res;
  I64 n;
  if (!StrNCmp(st,"~/",2)) res=MStrPrint("C:/Home/%s",st+2);
  else if (!StrNCmp(st,"::/",3)) res=MStrPrint("C:/%s",st+3);
  else if (('A'<=*st<='Z' || 'a'<=*st<='z') && st[1]==':' && st[2]=='/') res=StrNew(st);
  else return NULL;
  if ('a'<=*res<='z') *res-=0x20;
  n=StrLen(res);
  if (n>3 && res[n-1]=='/') res[n-1]=0;
  if (StrLen(res)<=R3F_NAME_MAX && R3FolderOk(res)) return res;
  Free(res);
  return NULL;
}

U8 *R3Exact(U8 *st)
{//Every letter as it is, for print with %Q: a folder must look like what it is. Free it
  U8 *res=StrNew(st),*s;
  for (s=res;*s;s++)
    if (*s<' ' || *s==127) *s='?';
  return res;
}

I64 R3AskPerson(CR3Win *w,U8 *what,U8 *why)
{//0 no, 1 this time, 2 always
  U8 *name=R3Plain(w->prog,40),*reason=R3Plain(why,100),*thing;
  CDoc *doc;
  I64 res=0,t0;
  Bool again;
  do {
    doc=DocNew;
    doc->flags|=DOCF_ESC_CANCELS;
    StrCpy(doc->filename.name,"Permission");
    if (!StrNCmp(what,"read ",5)) {
      if (!(thing=R3FolderAbs(what+5))) {
	DocDel(doc);
	break;		//Not fit: a no
      }
      DocPrint(doc,"\n $$RED$$%s$$FG$$ wants to read your folder\n $$RED$$%Q$$FG$$\n and the folders in it.\n\n It says: %s\n\n",name,thing,reason);
      Free(thing);
    } else
      DocPrint(doc,"\n $$RED$$%s$$FG$$ wants to use the $$RED$$%s$$FG$$.\n\n It says: %s\n\n",name,what,reason);
    DocPrint(doc,"$$CM,2,1$$$$BT,\"Don't allow\",LE=0,RE=0$$");	//First, so Enter and Space mean no
    DocPrint(doc,"$$CM,4,0$$$$BT,\"Allow once\",LE=1,RE=1$$");
    DocPrint(doc,"$$CM,4,0$$$$BT,\"Always allow\",LE=2,RE=2$$\n\n");
    t0=cnts.jiffies;
    res=PopUpMenu(doc);
    DocDel(doc);
    again=res>0 && cnts.jiffies-t0<JIFFY_FREQ*7/10;	//That click was meant for something else
  } while (again);
  Free(name);
  Free(reason);
  if (res!=1 && res!=2) res=0;
  if (res) {
    thing=R3Plain(w->prog,40);	//A yes is an administrator's, where there are accounts
    reason=MStrPrint("%s wants to use: %s",thing,what);
    if (!AcctMay(reason)) res=0;
    Free(reason);
    Free(thing);
  }
  return res;
}

U8 *R3Word(U8 *what)
{//As one word for the list: a * for each blank. No file's name can have one. Free it
  U8 *res=StrNew(what),*st;
  for (st=res;*st;st++)
    if (*st==' ') *st='*';
  return res;
}

U0 R3AllowPut(CR3Win *w,U8 *what)
{//Write it down
  U8 *old=NULL,*name=R3Plain(w->prog,60),*st,*word=R3Word(what);
  if (FileFind(R3_ALLOWED)) old=FileRead(R3_ALLOWED);
  if (!old) old=StrNew("");
  st=MStrPrint("%s%s %s %D %s\n",old,word,w->hash,Now,name);
  Free(word);
  FileWrite(R3_ALLOWED,st,StrLen(st));
  Free(st);
  Free(name);
  Free(old);
}

Bool R3AllowGet(CR3Win *w,U8 *what)
{//Did someone say always?
  U8 *all=NULL,*word=R3Word(what),*line=MStrPrint("%s %s ",word,w->hash),*st;
  I64 n=StrLen(line);
  Bool res=FALSE;
  if (FileFind(R3_ALLOWED)) all=FileRead(R3_ALLOWED);
  if (all)
    for (st=all;*st;) {
      if (!StrNCmp(st,line,n)) res=TRUE;
      while (*st && *st!='\n') st++;
      if (*st) st++;
    }
  Free(all);
  Free(word);
  Free(line);
  return res;
}

CCmpNote *R3Need(CR3Win *w,U8 *what)
{//The line in its source, or NULL. Forgets every yes when someone took one back
  CCmpNote *n;
  if (w->gen!=r3_allow_gen) {
    w->gen=r3_allow_gen;
    for (n=w->notes;n;n=n->next) n->okay=FALSE;
  }
  for (n=w->notes;n && !(n->type==1 && !StrCmp(n->name,what));n=n->next);
  return n;
}

Bool R3Has(CR3Win *w,U8 *what)
{//Does its source have a line for this, with or without a folder?
  CCmpNote *n;
  I64 len=StrLen(what);
  for (n=w->notes;n;n=n->next)
    if (n->type==1 && !StrNCmp(n->name,what,len) && (!n->name[len] || n->name[len]==' ')) return TRUE;
  return FALSE;
}

Bool R3May(CR3Proc *p,CCmpNote *n)
{//May it? Asks if nobody has answered yet. Afterwards its memory needs R3Arm
  CR3Win *w=p->win;
  I64 res;
  if (!n) return FALSE;			//Its source doesn't say so
  if (R3Has(w,"packets")) return FALSE;	//It could send away what it sees: see Capture.HC
  if (w->strange) return FALSE;		//It runs a source from elsewhere: see Parts.HC. Not even what is always allowed
  if (n->okay) return TRUE;
  if (n->no) return FALSE;
  if (!R3AllowGet(w,n->name)) {
    if (Unattended("something its source says it needs") || w->noes>=R3_NOES_MAX || Fs!=sys_focus_task) return FALSE;	//Nobody there to ask
    res=R3AskPerson(w,n->name,n->text);
    if (!res) {
      w->noes++;
      if (!StrNCmp(n->name,"read ",5)) n->no=TRUE;	//It would ask again for every file
      return FALSE;
    }
    if (res==2) R3AllowPut(w,n->name);
  }
  n->okay=w->held=TRUE;
  return TRUE;
}

//================================ A person's folders, to read
U8 *R3FolderName(CR3Proc *p,I64 user,Bool *_said)
{//Where a file is, if it lies in a folder that its source names and the person allows. NULL if not.
//*_said: its source names the folder, whatever the person said
  CR3Win *w=p->win;
  CCmpNote *n;
  U8 *st,*abs,*dir,*res=NULL;
  I64 len;
  *_said=FALSE;
  if (!(st=R3Copy(p,user,R3F_NAME_MAX))) return NULL;
  if (abs=R3FolderAbs(st)) {
    for (n=w->notes;n && !*_said;n=n->next)
      if (n->type==1 && !StrNCmp(n->name,"read ",5) && (dir=R3FolderAbs(n->name+5))) {
	len=StrLen(dir);
	if (!StrNICmp(abs,dir,len) && (!abs[len] || abs[len]=='/')) {
	  *_said=TRUE;
	  R3Need(w,n->name);	//In case it was taken back
	  if (R3May(p,n)) res=StrNew(abs);
	}
	Free(dir);
      }
    Free(abs);
  }
  Free(st);
  return res;
}

#include "::/System/Ring3/AllowWin"

//================================ The network
//Its functions are looked for by name: without the network, ring 3 still works.
class CR3Conn	//A program's connection
{
  CTask	*task;
  I64	task_num,h;
};
#define R3_CONNS	32
CR3Conn r3_conns[R3_CONNS];
MemSet(r3_conns,0,sizeof(r3_conns));

I64 R3Fun(U8 *name)
{//Where a function of the system is, or 0
  CHashFun *f=HashFind(name,adam_task->hash_table,HTT_FUN);
  if (!f || Bt(&f->flags,Cf_EXTERN)) return 0;
  return f->exe_addr;
}

U0 R3NetEnd(CTask *task)
{//Close what this task has open, and what tasks left that are gone
  U0 (*fp)(I64 h);
  CR3Conn *c;
  I64 i;
  fp=R3Fun("TCPAbort");
  for (i=0;i<R3_CONNS;i++) {
    c=&r3_conns[i];
    if (c->task && (c->task==task || !TaskValidate(c->task) || c->task->task_num!=c->task_num)) {
      if (fp && c->h>=0) (*fp)(c->h);
      c->task=NULL;
    }
  }
}

CR3Conn *R3Conn(I64 num)
{//One of its own, or NULL
  if (!(0<=num<R3_CONNS) || r3_conns[num].task!=Fs || r3_conns[num].h<0 ||
	r3_conns[num].task_num!=Fs->task_num) return NULL;	//Left by a task that had this address before
  return &r3_conns[num];
}

I64 R3Net(CR3Proc *p,I64 what,I64 user)
{
  CR3Net io;
  CR3Conn *c;
  CCmpNote *need;
  I64 (*fl)(U8 *name,I64 *_reason);
  I64 (*fc)(U8 *name,I64 port,I64 ms);
  I64 (*fd)(I64 h,U8 *data,I64 len,I64 ms);
  U0 (*fe)(I64 h);
  U8 *(*fw)(I64 h);
  U8 *buf,*st;
  I64 i,n,res=R3_EFAULT;
  if (!R3UserOk(p,user,sizeof(CR3Net))) return R3_EFAULT;
  MemCpy(&io,user,sizeof(CR3Net));
  if (what==R3N_ERROR) {	//Only asking why doesn't bother anyone
    if (!(need=R3Need(p->win,"network")) || !need->okay) return R3_EACCES;
  } else if (!R3May(p,R3Need(p->win,"network"))) return R3_EACCES;
  io.ms=ClampI64(io.ms,0,20000);
  switch (what) {
    case R3N_ASK:
      return 0;
    case R3N_LOOKUP:
      if (!(fl=R3Fun("NetLookup"))) return 0;
      if (!(st=R3Copy(p,io.buf,255))) return R3_EFAULT;
      res=(*fl)(st,NULL);
      Free(st);
      break;
    case R3N_CONNECT:
      if (!(fc=R3Fun("TCPConnect"))) return -1;
      if (!(1<=io.port<=65535) || !(st=R3Copy(p,io.buf,255))) return R3_EFAULT;
      R3NetEnd(NULL);
      n=0;
      c=NULL;
      for (i=0;i<R3_CONNS;i++)
	if (r3_conns[i].task==Fs) n++;
	else if (!r3_conns[i].task && !c) c=&r3_conns[i];
      res=-1;
      if (c && n<R3N_MAX) {
	c->h=-1;	//The place is taken while it waits
	c->task_num=Fs->task_num;
	c->task=Fs;
	c->h=(*fc)(st,io.port,io.ms);
	if (c->h<0) c->task=NULL;
	else res=c-r3_conns;
      }
      Free(st);
      break;
    case R3N_SEND:
    case R3N_RECV:
      if (!(c=R3Conn(io.num))) return -1;
      if (!(0<io.size<=0x10000)) return R3_EFAULT;
      R3Arm(p);
      if (!R3UserOk(p,io.buf,io.size,what==R3N_RECV)) return R3_EFAULT;
      buf=MAlloc(io.size);
      if (what==R3N_SEND) {
	MemCpy(buf,io.buf,io.size);
	fd=R3Fun("TCPSend");
	res=(*fd)(c->h,buf,io.size,io.ms);
      } else {
	fd=R3Fun("TCPRecv");
	res=(*fd)(c->h,buf,io.size,io.ms);
	if (res>0) {
	  R3Arm(p);
	  MemCpy(io.buf,buf,res);
	} else if (res<0) {
	  fw=R3Fun("TCPError");
	  st=(*fw)(c->h);
	  if (!*st) res=R3N_NONE;	//Only nothing yet
	}
      }
      Free(buf);
      break;
    case R3N_ERROR:	//Without a connection of its own: the last one that failed
      if (!(fw=R3Fun("TCPError"))) st="The network isn't there.";
      else if (c=R3Conn(io.num)) st=(*fw)(c->h);
      else st=(*fw)(-1);
      if (!(0<io.size<=1000)) return R3_EFAULT;
      R3Arm(p);
      if (!R3UserOk(p,io.buf,io.size,TRUE)) return R3_EFAULT;
      for (i=0;i<io.size-1 && st[i];i++) io.buf[i]=st[i];
      io.buf[i]=0;
      res=0;
      break;
    case R3N_CLOSE:
      if (!(c=R3Conn(io.num))) return -1;
      fe=R3Fun("TCPClose");
      (*fe)(c->h);
      c->task=NULL;
      res=0;
      break;
  }
  return res;
}
;
