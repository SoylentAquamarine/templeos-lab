//Accounts.HC - who may use this computer: two text files in ::/etc (docs/PROTECTION.md, "Accounts").
//
//  users.txt	Everybody may read it: number, level, on or off, name, folder
//  secrets.txt	Only the system: what the slow calculation made of each password, and the wrong tries
//
//Each has a second copy, .bak, and ends with a checksum. The copy counts only when the file itself is damaged.
//No users.txt and no copy: there are no accounts, and CalicOS works as it did before there were any.
//
//These functions check the files and what must always be true (one administrator is left). WHO may call them is
//asked by the window or command in front of them. Each reads the files anew, so nothing here can be out of date.

#define ACCT_MAX	32	//People
#define ACCT_NUM_MAX	999999
#define ACCT_NAME_MAX	20
#define ACCT_PASS_MAX	128
#define ACCT_PASS_MIN	8	//Of a new one (Steve, 2 January 2027)
#define ACCT_FILE_MAX	0x10000
#define ACCT_MORE_MAX	200	//What a newer system wrote behind a line. It is kept
#define ACCT_MEM	19456	//KiB and rounds for a new password. Each line has its own, so these may change
#define ACCT_ROUNDS	2
#define ACCT_FREE_TRIES	3	//After so many wrong passwords there is a wait, twice as long each time
#define ACCT_WAIT_MAX	300	//Seconds

#define ACCTL_ADMIN	0
#define ACCTL_USER	1
#define ACCTL_GUEST	2

#define ACCTS_NONE	0	//There are no accounts
#define ACCTS_OK	1
#define ACCTS_DAMAGED	2	//Neither a file nor its copy can be used. Nobody gets in by that
#define ACCTS_NEWER	3	//Written by a newer CalicOS, in a way that this one can't read

#define ACCTE_OK	0
#define ACCTE_WRONG	1
#define ACCTE_WAIT	2
#define ACCTE_OFF	3
#define ACCTE_NONE	4
#define ACCTE_DAMAGED	5
#define ACCTE_NEWER	6
#define ACCTE_NAME	7
#define ACCTE_TAKEN	8
#define ACCTE_PASS	9
#define ACCTE_LEVEL	10
#define ACCTE_LAST	11
#define ACCTE_FULL	12
#define ACCTE_WHO	13
#define ACCTE_WRITE	14
#define ACCTE_MEM	15
#define ACCTE_FIRST	16
#define ACCTE_COPY	17	//Done, but the copy is an old one and can't be deleted either
#define ACCTE_FAILED	18

class CAcct
{
  I64	num,level;
  Bool	on;
  U8	name[ACCT_NAME_MAX+1],dir[ACCT_NAME_MAX+1],more[ACCT_MORE_MAX+1];
};

class CAcctSecret
{
  I64	num,mem,rounds,wrong;
  U8	salt[16],hash[32],more[ACCT_MORE_MAX+1];
};

class CAccts
{
  I64	state,num,next,auto,secrets;	//auto: who is logged in by itself, or 0
  Bool	mend_users,mend_secrets;	//A file or its copy isn't as it should be
  U8	*users_more,*secrets_more;	//Lines that only a newer system knows
  CAcct	a[ACCT_MAX];
  CAcctSecret s[ACCT_MAX];
};

class CAcctWait	//Wrong tries since the start: a disk that can't be written doesn't give more of them
{
  I64	num,wrong,at;
};

U8 *acct_dir="::/etc";
U8 *acct_mark="::/Accounts.TXT";	//Outside of etc: if all of that is lost, the computer still knows that it has accounts
Bool acct_stale=FALSE;		//A copy is old. For the one who is at the files
I64 acct_who=0,acct_who_level=ACCTL_USER;	//Who is logged in, 0: nobody. Only Who.HC and AcctChange set them
CAcctWait acct_waits[ACCT_MAX];
MemSet(acct_waits,0,sizeof(acct_waits));
#define ACCT_LOCK_MS	120000	//Nobody takes so long
CTask *acct_task=NULL;		//Who is at the files, and since when
I64 acct_task_num=0,acct_since=0,acct_lock=0,acct_take=0;
Bool acct_break=FALSE;

public U8 *AcctErr(I64 err)
{//In plain words
  switch (err) {
    case ACCTE_OK:	return "Done.";
    case ACCTE_WRONG:	return "The name or the password is wrong.";
    case ACCTE_WAIT:	return "Too many wrong passwords. Please wait a moment.";
    case ACCTE_OFF:	return "This account is switched off.";
    case ACCTE_NONE:	return "There are no accounts on this computer.";
    case ACCTE_DAMAGED:	return "The list of accounts is damaged.";
    case ACCTE_NEWER:	return "The list of accounts was written by a newer CalicOS.";
    case ACCTE_NAME:	return "A name has 1 to 20 letters, digits, - or _, and begins with a letter.";
    case ACCTE_TAKEN:	return "This name is taken.";
    case ACCTE_PASS:	return "A password has 8 to 128 letters.";
    case ACCTE_LEVEL:	return "There is no such level.";
    case ACCTE_LAST:	return "One administrator must be left.";
    case ACCTE_FULL:	return "There is no room for more accounts.";
    case ACCTE_WHO:	return "There is no such account.";
    case ACCTE_WRITE:	return "The list of accounts can't be written. Most likely nothing was changed.";
    case ACCTE_MEM:	return "There isn't enough memory to check a password.";
    case ACCTE_FIRST:	return "The first account must be an administrator.";
    case ACCTE_COPY:	return "Done, but the second copy of the list can't be written. Is the disk all right?";
  }
  return "Something went wrong.";
}

Bool AcctGone()
{//Did the one who is at the files end in there, or leave by an exception?
  CTask *t=acct_task;
  if (!t || t==Fs || !TaskValidate(t) || t->task_num!=acct_task_num ||
	cnts.jiffies-acct_since>ACCT_LOCK_MS*JIFFY_FREQ/1000) return TRUE;
  return FALSE;
}

U0 AcctIn()
{//One at a time. Ctrl-Alt-C waits until it is through
  Bool mine=FALSE;
  while (!mine && LBts(&acct_lock,0)) {
    Sleep(1);
    if (!LBts(&acct_take,0)) {
      if (acct_task && AcctGone) mine=TRUE;	//The place is taken over as it is
      if (mine) acct_task=NULL;
      LBtr(&acct_take,0);
    }
  }
  acct_since=cnts.jiffies;
  acct_task_num=Fs->task_num;
  acct_break=BreakLock;
  acct_stale=FALSE;
  acct_task=Fs;
}

Bool AcctMine()
{//FALSE: it took so long that somebody else has taken over. Then nothing may be written any more
  return acct_task==Fs && acct_task_num==Fs->task_num;
}

U0 AcctOut()
{
  Bool unlock=TRUE;
  if (AcctMine) {
    unlock=acct_break;
    acct_task=NULL;
    LBtr(&acct_lock,0);
  }
  if (unlock) BreakUnlock;	//May throw: everything secret is wiped before this
}

//================================ Reading

U0 AcctWipe(U8 *st,I64 size)
{//Free what may have held a secret
  if (st) {
    MemSet(st,0,size);
    Free(st);
  }
}

Bool AcctNameOk(U8 *st)
{//Also the name of a folder, so nothing that means something in a path
  I64 i;
  if (!('A'<=*st<='Z') && !('a'<=*st<='z')) return FALSE;
  for (i=0;st[i];i++)
    if (i>=ACCT_NAME_MAX || !('A'<=st[i]<='Z') && !('a'<=st[i]<='z') && !('0'<=st[i]<='9') &&
	  st[i]!='-' && st[i]!='_') return FALSE;
  return TRUE;
}

Bool AcctWord(U8 **_st,U8 *dst,I64 max)
{//The next word of a line. FALSE: there is none, or it is too long
  U8 *st=*_st;
  I64 i=0;
  while (*st==' ') st++;
  while (*st && *st!=' ') {
    if (i==max) return FALSE;
    dst[i++]=*st++;
  }
  dst[i]=0;
  *_st=st;
  return i>0;
}

I64 AcctNum(U8 **_st,I64 lo,I64 hi)
{//The next word as a number, or -1
  U8 w[10];
  I64 i,res=0;
  if (!AcctWord(_st,w,9)) return -1;
  for (i=0;w[i];i++) {
    if (!('0'<=w[i]<='9')) return -1;
    res=res*10+w[i]-'0';
  }
  if (!(lo<=res<=hi)) return -1;
  return res;
}

Bool AcctHex(U8 **_st,U8 *dst,I64 n)
{//The next word as n bytes
  U8 w[65];
  I64 i,k,v;
  Bool ok=FALSE;
  if (AcctWord(_st,w,64) && StrLen(w)==2*n) {
    ok=TRUE;
    for (i=0;i<2*n;i++) {
      k=w[i];
      v=0;
      if ('0'<=k<='9') v=k-'0';
      else if ('A'<=k<='F') v=k-'A'+10;
      else ok=FALSE;
      if (i&1) dst[i>>1]=dst[i>>1]*16+v;
      else dst[i>>1]=v;
    }
  }
  MemSet(w,0,sizeof(w));
  return ok;
}

Bool AcctMore(U8 *st,U8 *dst)
{//What is left of a line
  while (*st==' ') st++;
  if (StrLen(st)>ACCT_MORE_MAX) return FALSE;
  StrCpy(dst,st);
  return TRUE;
}

U8 *AcctPath(U8 *name)
{
  return MStrPrint("%s/%s",acct_dir,name);
}

Bool AcctThere(U8 *name)
{//A disk that can't be read isn't one without accounts: then yes, and AcctRead finds it damaged
  U8 *path=AcctPath(name);
  Bool res=TRUE;
  try
    res=FileFind(path,NULL,FUF_JUST_FILES);
  catch
    Fs->catch_except=TRUE;
  Free(path);
  return res;
}

Bool AcctFolder()
{
  Bool res=FALSE;
  try
    res=FileFind(acct_dir,NULL,FUF_JUST_DIRS);
  catch
    Fs->catch_except=TRUE;
  return res;
}

U8 *AcctByHand(U8 *b,I64 *_size)
{//Did somebody write this with an editor, and say so? CalicOS's own leaves a byte 5 where the cursor was, others end
//lines with \r\n, or not at all. The text without that, or NULL
  U8 *res=CAlloc(*_size+2);
  I64 i,n=0;
  for (i=0;i<*_size;i++)
    if (b[i]!=5 && b[i]!='\r') res[n++]=b[i];
  while (n && (res[n-1]=='\n' || res[n-1]==' ')) n--;
  res[n++]='\n';
  res[n]=0;
  if (n>13 && !StrCmp(res+n-13,"\nsum by-hand\n")) {
    *_size=n;
    return res;
  }
  AcctWipe(res,n);
  return NULL;
}

U8 *AcctRead(U8 *name,I64 *_size)
{//The text of a file without its last line, if that has the right checksum. NULL: there is none, or it is damaged
  U8 *path=AcctPath(name),*b=NULL,*last,*st,sum[32],hex[65];
  I64 size=0,i;
  CDirEntry de;
  Bool ok=FALSE;
  try {
    if (FileFind(path,&de,FUF_JUST_FILES)) {
      Free(de.full_name);
      if (0<de.size<=ACCT_FILE_MAX) b=FileRead(path,&size);
    }
  } catch {
    Fs->catch_except=TRUE;
    b=NULL;
  }
  Free(path);
  if (!b) return NULL;
  i=size;
  if (st=AcctByHand(b,&i)) {
    AcctWipe(b,size);
    b=st;
    size=i;
  }
  if (0<size<=ACCT_FILE_MAX && b[size-1]=='\n') {
    ok=TRUE;
    for (i=0;i<size;i++)
      if (b[i]!='\n' && (b[i]<' ' || b[i]>126)) ok=FALSE;
    if (ok) {
      b[size-1]=0;
      last=StrLastOcc(b,"\n");
      if (last && !StrNCmp(last+1,"sum ",4)) {
	last++;
	Sha256(b,last-b,sum);
	for (i=0;i<32;i++) StrPrint(hex+2*i,"%02X",sum[i]);
	if (StrCmp(last+4,hex)) {
	  ok=!StrCmp(last+4,"by-hand");	//Somebody repaired it with an editor, and says so
	  if (ok) LogPut(LP_PERMISSION,LL_WARNING,"Accounts: %s was changed by hand",name);
	}
	*last=0;
      } else ok=FALSE;
    }
  }
  if (!ok) {
    AcctWipe(b,size);
    return NULL;
  }
  *_size=size;
  return b;
}

U8 *AcctLine(U8 **_st)
{//The next line, its end made a zero. NULL: no more
  U8 *res=*_st,*st;
  if (!*res) return NULL;
  st=res;
  while (*st && *st!='\n') st++;
  if (*st) *st++=0;
  *_st=st;
  return res;
}

I64 AcctHead(U8 **_st,U8 *what)
{//The first line: what it is, and for whom. ACCTS_OK, _DAMAGED or _NEWER
  U8 *line=AcctLine(_st);
  I64 n=StrLen(what),v;
  if (!line || StrNCmp(line,what,n)) return ACCTS_DAMAGED;
  line+=n;
  v=AcctNum(&line,1,ACCT_NUM_MAX);
  if (v<0 || *line) return ACCTS_DAMAGED;
  if (v>1) return ACCTS_NEWER;
  return ACCTS_OK;
}

U0 AcctKeep(U8 **_more,U8 *line)
{//A line with a first word that only a newer system knows
  U8 *st=*_more;
  if (!st) st=StrNew("");
  *_more=MStrPrint("%s%s\n",st,line);
  Free(st);
}

CAcct *AcctByNum(CAccts *c,I64 num)
{
  I64 i;
  for (i=0;i<c->num;i++)
    if (c->a[i].num==num) return &c->a[i];
  return NULL;
}

CAcct *AcctByName(CAccts *c,U8 *name)
{//Large and small letters are the same
  I64 i;
  for (i=0;i<c->num;i++)
    if (!StrICmp(c->a[i].name,name)) return &c->a[i];
  return NULL;
}

CAcct *AcctByDir(CAccts *c,U8 *dir)
{
  I64 i;
  for (i=0;i<c->num;i++)
    if (!StrICmp(c->a[i].dir,dir)) return &c->a[i];
  return NULL;
}

CAcctSecret *AcctSecret(CAccts *c,I64 num)
{
  I64 i;
  for (i=0;i<c->secrets;i++)
    if (c->s[i].num==num) return &c->s[i];
  return NULL;
}

I64 AcctAdmins(CAccts *c,Bool secret)
{//Those who can do something. secret: and who have a password. While the list is read nobody knows that yet
  I64 i,res=0;
  for (i=0;i<c->num;i++)
    if (c->a[i].level==ACCTL_ADMIN && c->a[i].on && (!secret || AcctSecret(c,c->a[i].num))) res++;
  return res;
}

Bool AcctUser(CAccts *c,U8 *st)
{//user 1 administrator on Steve Steve
  CAcct a;
  U8 w[16];
  MemSet(&a,0,sizeof(CAcct));
  a.num=AcctNum(&st,1,ACCT_NUM_MAX);
  if (a.num<0 || c->num==ACCT_MAX || AcctByNum(c,a.num) || !AcctWord(&st,w,15)) return FALSE;
  if (!StrCmp(w,"administrator")) a.level=ACCTL_ADMIN;
  else if (!StrCmp(w,"user")) a.level=ACCTL_USER;
  else if (!StrCmp(w,"guest")) a.level=ACCTL_GUEST;
  else return FALSE;
  if (!AcctWord(&st,w,15)) return FALSE;
  if (!StrCmp(w,"on")) a.on=TRUE;
  else if (StrCmp(w,"off")) return FALSE;
  if (!AcctWord(&st,a.name,ACCT_NAME_MAX) || !AcctNameOk(a.name) || AcctByName(c,a.name)) return FALSE;
  if (!AcctWord(&st,a.dir,ACCT_NAME_MAX) || !AcctNameOk(a.dir) || AcctByDir(c,a.dir)) return FALSE;
  if (!AcctMore(st,a.more)) return FALSE;
  MemCpy(&c->a[c->num++],&a,sizeof(CAcct));
  return TRUE;
}

I64 AcctUsersRead(CAccts *c,U8 *name)
{//ACCTS_NONE: the file can't be used
  I64 size,res;
  U8 *b=AcctRead(name,&size),*st=b,*line;
  c->num=c->auto=0;
  c->next=-1;
  Free(c->users_more);
  c->users_more=NULL;
  if (!b) return ACCTS_NONE;
  res=AcctHead(&st,"CalicOS users ");
  while (res==ACCTS_OK && (line=AcctLine(&st))) {
    if (!StrNCmp(line,"user ",5)) {
      if (!AcctUser(c,line+5)) res=ACCTS_NONE;
    } else if (!StrNCmp(line,"next ",5)) {
      line+=5;
      c->next=AcctNum(&line,1,ACCT_NUM_MAX+1);
    } else if (!StrNCmp(line,"auto ",5)) {
      line+=5;
      c->auto=AcctNum(&line,0,ACCT_NUM_MAX);
    } else if (*line)
      AcctKeep(&c->users_more,line);
  }
  AcctWipe(b,size);
  if (res==ACCTS_NEWER) return res;
  if (res!=ACCTS_OK || c->next<0 || c->auto<0 || !AcctAdmins(c,FALSE)) return ACCTS_NONE;
  return ACCTS_OK;
}

Bool AcctSecretLine(CAccts *c,U8 *st)
{//secret 1 argon2id 19456 2 0 SALT HASH
  CAcctSecret s;
  U8 w[16];
  Bool ok=FALSE;
  MemSet(&s,0,sizeof(CAcctSecret));
  s.num=AcctNum(&st,1,ACCT_NUM_MAX);
  if (s.num<0 || c->secrets==ACCT_MAX || AcctSecret(c,s.num) || !AcctWord(&st,w,15) || StrCmp(w,"argon2id")) return FALSE;
  s.mem=AcctNum(&st,A2_MEM_MIN,A2_MEM_MAX);
  s.rounds=AcctNum(&st,1,A2_ROUNDS_MAX);
  s.wrong=AcctNum(&st,0,ACCT_NUM_MAX);
  if (s.mem>=0 && s.rounds>=0 && s.wrong>=0 && AcctHex(&st,s.salt,16) && AcctHex(&st,s.hash,32) && AcctMore(st,s.more)) {
    MemCpy(&c->s[c->secrets++],&s,sizeof(CAcctSecret));
    ok=TRUE;
  }
  MemSet(&s,0,sizeof(CAcctSecret));
  return ok;
}

I64 AcctSecretsRead(CAccts *c,U8 *name)
{
  I64 size,res;
  U8 *b=AcctRead(name,&size),*st=b,*line;
  c->secrets=0;
  Free(c->secrets_more);
  c->secrets_more=NULL;
  if (!b) return ACCTS_NONE;
  res=AcctHead(&st,"CalicOS secrets ");
  while (res==ACCTS_OK && (line=AcctLine(&st))) {
    if (!StrNCmp(line,"secret ",7)) {
      if (!AcctSecretLine(c,line+7)) res=ACCTS_NONE;
    } else if (*line)
      AcctKeep(&c->secrets_more,line);
  }
  AcctWipe(b,size);
  if (res==ACCTS_DAMAGED) res=ACCTS_NONE;
  return res;
}

Bool AcctSame(U8 *name,U8 *bak)
{
  I64 n1=0,n2=0;
  U8 *a=AcctRead(name,&n1),*b=AcctRead(bak,&n2);
  Bool res=FALSE;
  if (a && b && n1==n2 && !MemCmp(a,b,n1)) res=TRUE;
  AcctWipe(a,n1);
  AcctWipe(b,n2);
  return res;
}

Bool AcctMarked()
{
  Bool res=TRUE;	//As in AcctThere
  try
    res=FileFind(acct_mark,NULL,FUF_JUST_FILES);
  catch
    Fs->catch_except=TRUE;
  return res;
}

U0 AcctLoad(CAccts *c)
{//Both files as they are now, into an empty c
  I64 u,s,i;
  CAcct *a;
  if (!AcctThere("users.txt") && !AcctThere("users.bak")) {
    //No list. One secret alone, of number 1, is left when the power went while the first account was made: that is
    //none. More than that, the mark, or no etc folder (the start makes one, Once.HC) says that a list was lost
    c->next=1;
    if (AcctSecretsRead(c,"secrets.txt")!=ACCTS_OK) AcctSecretsRead(c,"secrets.bak");
    if (AcctMarked || !AcctFolder || c->secrets>1 || c->secrets && c->s[0].num>1) {
      c->state=ACCTS_DAMAGED;
      LogPut(LP_PERMISSION,LL_ERROR,"Accounts: the list and its copy are gone");
    }
    MemSet(c->s,0,sizeof(CAcctSecret)*ACCT_MAX);
    c->secrets=0;
    return;
  }
  u=AcctUsersRead(c,"users.txt");
  if (u==ACCTS_NONE) {
    c->mend_users=TRUE;
    u=AcctUsersRead(c,"users.bak");
    if (u==ACCTS_OK) LogPut(LP_PERMISSION,LL_WARNING,"Accounts: users.txt is damaged, its copy is used");
  } else if (u==ACCTS_OK && !AcctSame("users.txt","users.bak")) c->mend_users=TRUE;
  s=AcctSecretsRead(c,"secrets.txt");
  if (s==ACCTS_NONE) {
    c->mend_secrets=TRUE;
    s=AcctSecretsRead(c,"secrets.bak");
    if (s==ACCTS_OK) LogPut(LP_PERMISSION,LL_WARNING,"Accounts: secrets.txt is damaged, its copy is used");
  } else if (s==ACCTS_OK && !AcctSame("secrets.txt","secrets.bak")) c->mend_secrets=TRUE;
  if (u==ACCTS_NEWER || s==ACCTS_NEWER) c->state=ACCTS_NEWER;
  else if (u==ACCTS_OK && s==ACCTS_OK) c->state=ACCTS_OK;
  else {
    c->state=ACCTS_DAMAGED;
    LogPut(LP_PERMISSION,LL_ERROR,"Accounts: the files and their copies are damaged");
  }
  if (c->state!=ACCTS_OK) c->num=c->secrets=c->auto=0;
  for (i=0;i<c->num;i++)	//A number is never given out twice, whatever the file says
    if (c->a[i].num>=c->next) c->next=c->a[i].num+1;
  for (i=0;i<c->secrets;i++)
    if (c->s[i].num>=c->next) c->next=c->s[i].num+1;
  a=AcctByNum(c,c->auto);
  if (!a || !a->on) c->auto=0;	//Never somebody else, and nobody who is switched off
}

public U0 AcctFree(CAccts *c)
{
  if (c) {
    Free(c->users_more);
    if (c->secrets_more) AcctWipe(c->secrets_more,StrLen(c->secrets_more));
    MemSet(c,0,sizeof(CAccts));
    Free(c);
  }
}

//================================ Writing

Bool AcctPut1(U8 *name,U8 *st)
{//FileWrite puts the new one beside the old one and then changes the name over, so a power cut leaves one of the two
  U8 *path,*b=NULL;
  I64 size=0,n=StrLen(st);
  Bool res=FALSE;
  if (!AcctMine || n>ACCT_FILE_MAX) return FALSE;	//A longer one would be refused when it is read
  path=AcctPath(name);
  try {
    if (FileWrite(path,st,n) && FileFind(path,NULL,FUF_JUST_FILES)) b=FileRead(path,&size);	//Is it really there?
  } catch {
    Fs->catch_except=TRUE;
    b=NULL;
  }
  if (b) {
    if (size==n && !MemCmp(b,st,n)) res=TRUE;
    AcctWipe(b,size);
  }
  Free(path);
  return res;
}

Bool AcctLose(U8 *name)
{//Delete it. TRUE: it is gone
  U8 *path=AcctPath(name);
  Bool res=FALSE;
  try {
    Del(path,FALSE,FALSE,FALSE);
    res=!FileFind(path);
  } catch
    Fs->catch_except=TRUE;
  Free(path);
  return res;
}

U0 AcctMarkPut()
{
  U8 *st="This computer has accounts: their list is in the folder etc. If this file is here and the\n"
	"list is not, nobody can log in until the list is repaired from a CalicOS stick.\n";
  if (AcctMarked) return;
  try
    FileWrite(acct_mark,st,StrLen(st));
  catch
    Fs->catch_except=TRUE;
  if (!AcctMarked) LogPut(LP_PERMISSION,LL_WARNING,"Accounts: %s can't be written",acct_mark);
}

Bool AcctPut(U8 *name,U8 *bak,U8 *st)
{//The file, and when that is safe its copy. Frees st
  U8 sum[32],hex[65],*all;
  I64 i,n=StrLen(st);
  Bool res;
  Sha256(st,n,sum);
  for (i=0;i<32;i++) StrPrint(hex+2*i,"%02X",sum[i]);
  all=MStrPrint("%ssum %s\n",st,hex);
  AcctWipe(st,n);
  n=StrLen(all);
  res=AcctPut1(name,all);
  if (res) {
    if (!AcctPut1(bak,all)) {//An old copy must not count later: it could bring an old password back
      LogPut(LP_PERMISSION,LL_WARNING,"Accounts: %s can't be written",bak);
      if (!AcctLose(bak)) acct_stale=TRUE;
    }
  } else LogPut(LP_PERMISSION,LL_ERROR,"Accounts: %s can't be written",name);
  AcctWipe(all,n);
  return res;
}

U8 *AcctAppend(U8 *st,U8 *fmt,...)
{//A longer text. The old one is wiped
  U8 *line=StrPrintJoin(NULL,fmt,argc,argv),*res=MStrPrint("%s%s",st,line);
  AcctWipe(st,StrLen(st));
  AcctWipe(line,StrLen(line));
  return res;
}

U8 *AcctLevelName(I64 level)
{
  if (level==ACCTL_ADMIN) return "administrator";
  if (level==ACCTL_USER) return "user";
  return "guest";
}

Bool AcctUsersPut(CAccts *c)
{
  U8 *st=MStrPrint("CalicOS users 1\nnext %d\nauto %d\n",c->next,c->auto),*on;
  I64 i;
  CAcct *a;
  for (i=0;i<c->num;i++) {
    a=&c->a[i];
    on="off";
    if (a->on) on="on";
    st=AcctAppend(st,"user %d %s %s %s %s",a->num,AcctLevelName(a->level),on,a->name,a->dir);
    if (*a->more) st=AcctAppend(st," %s",a->more);
    st=AcctAppend(st,"\n");
  }
  if (c->users_more) st=AcctAppend(st,"%s",c->users_more);
  return AcctPut("users.txt","users.bak",st);
}

Bool AcctSecretsPut(CAccts *c)
{
  U8 *st=StrNew("CalicOS secrets 1\n"),salt[33],hash[65];
  I64 i,j;
  CAcctSecret *s;
  for (i=0;i<c->secrets;i++) {
    s=&c->s[i];
    for (j=0;j<16;j++) StrPrint(salt+2*j,"%02X",s->salt[j]);
    for (j=0;j<32;j++) StrPrint(hash+2*j,"%02X",s->hash[j]);
    st=AcctAppend(st,"secret %d argon2id %d %d %d %s %s",s->num,s->mem,s->rounds,s->wrong,salt,hash);
    if (*s->more) st=AcctAppend(st," %s",s->more);
    st=AcctAppend(st,"\n");
  }
  if (c->secrets_more) st=AcctAppend(st,"%s",c->secrets_more);
  MemSet(salt,0,sizeof(salt));
  MemSet(hash,0,sizeof(hash));
  return AcctPut("secrets.txt","secrets.bak",st);
}

//================================ Passwords

Bool AcctPassOk(U8 *pass)
{
  I64 i;
  for (i=0;pass[i];i++)
    if (i>=ACCT_PASS_MAX || pass[i]<' ' || pass[i]==127) return FALSE;
  return i>0;
}

Bool AcctPassNew(U8 *pass)
{//May this become somebody's password?
  return AcctPassOk(pass) && StrLen(pass)>=ACCT_PASS_MIN;
}

Bool AcctHash(CAcctSecret *s,U8 *pass,U8 *hash)
{//What is kept isn't the result itself but made from it. The key for the person's own store will be made from it in
//another way, so the file tells nothing about that key
  U8 k[32];
  CBlake2 c;
  Bool res=Argon2id(pass,StrLen(pass),s->salt,16,s->mem,s->rounds,k,32);
  if (res) {
    B2Init(&c,32);
    B2Upd(&c,"CalicOS login 1",15);
    B2Upd(&c,k,32);
    B2Fin(&c,hash);
  }
  MemSet(k,0,32);
  return res;
}

Bool AcctSecretSet(CAccts *c,I64 num,U8 *pass)
{//A new password, with new random bytes: two people with the same password have different lines
  CAcctSecret *s=AcctSecret(c,num);
  I64 x;
  if (!s) {
    if (c->secrets==ACCT_MAX) return FALSE;	//AcctTidy makes room before this
    s=&c->s[c->secrets++];
    MemSet(s,0,sizeof(CAcctSecret));
    s->num=num;
  }
  s->mem=ACCT_MEM;
  s->rounds=ACCT_ROUNDS;
  s->wrong=0;
  x=NetRand;
  MemCpy(s->salt,&x,8);
  x=NetRand;
  MemCpy(s->salt+8,&x,8);
  return AcctHash(s,pass,s->hash);
}

CAcctWait *AcctWaitOf(I64 num)
{//Its own place, or a free one, or the one that is oldest
  I64 i;
  CAcctWait *w=&acct_waits[0];
  for (i=0;i<ACCT_MAX;i++)
    if (acct_waits[i].num==num) return &acct_waits[i];
  for (i=0;i<ACCT_MAX;i++)
    if (acct_waits[i].at<w->at) w=&acct_waits[i];
  w->num=num;
  w->wrong=w->at=0;	//Since the start: then it waits again, however often it is switched off and on
  return w;
}

I64 AcctWaitMs(I64 wrong)
{//How long after the last wrong one
  if (wrong<ACCT_FREE_TRIES) return 0;
  wrong-=ACCT_FREE_TRIES-1;
  if (wrong>8) return ACCT_WAIT_MAX*1000;	//2, 4, 8 and so on to 256, then 300 seconds
  return (1<<wrong)*1000;
}

U0 AcctTidy(CAccts *c)
{//Secrets that belong to nobody, from a power cut: away
  I64 i,n=0;
  for (i=0;i<c->secrets;i++)
    if (AcctByNum(c,c->s[i].num)) {
      if (i!=n) MemCpy(&c->s[n],&c->s[i],sizeof(CAcctSecret));
      n++;
    }
  c->secrets=n;
}

//================================ What others call

I64 AcctStateErr(CAccts *c)
{
  switch (c->state) {
    case ACCTS_OK:	return ACCTE_OK;
    case ACCTS_NONE:	return ACCTE_NONE;
    case ACCTS_NEWER:	return ACCTE_NEWER;
  }
  return ACCTE_DAMAGED;
}

I64 AcctEnd(CAccts *c,I64 res)
{//The end of every function here, however it went
  Bool stale=acct_stale;
  AcctFree(c);
  AcctOut;
  if (res==ACCTE_OK && stale) return ACCTE_COPY;
  return res;
}

public CAccts *AcctGet()
{//The list, for a window to show: without the secrets. AcctFree it. state says if there is one
  CAccts *c=CAlloc(sizeof(CAccts));
  AcctIn;
  try
    AcctLoad(c);
  catch {
    Fs->catch_except=TRUE;
    c->state=ACCTS_DAMAGED;
    c->num=c->auto=0;
  }
  MemSet(c->s,0,sizeof(CAcctSecret)*ACCT_MAX);
  c->secrets=0;
  if (c->secrets_more) AcctWipe(c->secrets_more,StrLen(c->secrets_more));
  c->secrets_more=NULL;
  AcctOut;
  return c;
}

public I64 AcctState()
{//ACCTS_...
  CAccts *c=AcctGet;
  I64 res=c->state;
  AcctFree(c);
  return res;
}

I64 AcctCheck1(CAccts *c,U8 *name,U8 *pass,I64 *_num,I64 *_ms)
{
  CAcct *a=NULL;
  CAcctSecret *s=NULL,none;
  CAcctWait *w;
  U8 hash[32];
  I64 i,x,wrong,left,res;
  Bool bad=FALSE;
  AcctLoad(c);
  res=AcctStateErr(c);
  if (res==ACCTE_OK) {
    a=AcctByName(c,name);
    if (a) s=AcctSecret(c,a->num);
    if (!s || !AcctPassOk(pass)) {//As slow as for a real one
      MemSet(&none,0,sizeof(CAcctSecret));
      none.mem=ACCT_MEM;
      none.rounds=ACCT_ROUNDS;
      AcctHash(&none,"x",hash);
      res=ACCTE_WRONG;
    } else {
      w=AcctWaitOf(a->num);
      wrong=MaxI64(w->wrong,s->wrong);
      left=w->at+AcctWaitMs(wrong)-cnts.jiffies*1000/JIFFY_FREQ;
      if (left>0) {
	if (_ms) *_ms=left;
	res=ACCTE_WAIT;
      } else if (!AcctHash(s,pass,hash)) res=ACCTE_MEM;
      else {
	x=0;
	for (i=0;i<32;i++) x|=hash[i]^s->hash[i];	//All of them, so the time tells nothing
	if (x) {
	  bad=TRUE;
	  res=ACCTE_WRONG;
	  if (wrong<ACCT_NUM_MAX) wrong++;
	  s->wrong=w->wrong=wrong;
	  w->at=cnts.jiffies*1000/JIFFY_FREQ;
	  LogPut(LP_PERMISSION,LL_WARNING,"Accounts: wrong password for %s, %d in a row",a->name,wrong);
	} else {
	  if (s->wrong) bad=TRUE;
	  s->wrong=w->wrong=w->at=0;
	  if (!a->on) res=ACCTE_OFF;
	  else if (_num) *_num=a->num;
	}
	if (bad) AcctSecretsPut(c);	//If it can't be written, acct_waits still knows
      }
      MemSet(hash,0,32);
    }
  }
  return res;
}

public I64 AcctCheck(U8 *name,U8 *pass,I64 *_num=NULL,I64 *_ms=NULL)
{//Is this the person? ACCTE_OK, and who in *_num. With ACCTE_WAIT, how long in *_ms. About a quarter of a second on
//our ThinkStation. The buffer with the password is the caller's, here and below: wipe it
  CAccts *c=CAlloc(sizeof(CAccts));
  I64 res=ACCTE_FAILED;
  if (_num) *_num=0;
  if (_ms) *_ms=0;
  AcctIn;
  try
    res=AcctCheck1(c,name,pass,_num,_ms);
  catch {
    Fs->catch_except=TRUE;
    if (_num) *_num=0;
  }
  AcctEnd(c,res);	//An old copy doesn't matter here
  return res;
}

I64 AcctAdd1(CAccts *c,U8 *name,U8 *pass,I64 level,I64 *_num)
{//A new person. The first one is an administrator, and from then on this computer has accounts.
//First the secret, then the name: a power cut in between leaves a secret that belongs to nobody
  CAcct *a;
  I64 res;
  AcctLoad(c);
  res=AcctStateErr(c);
  if (res==ACCTE_NONE) {
    res=ACCTE_OK;
    if (level!=ACCTL_ADMIN) res=ACCTE_FIRST;
  }
  if (res==ACCTE_OK) {
    if (AcctByName(c,name) || AcctByDir(c,name)) res=ACCTE_TAKEN;	//Also as somebody's folder: theirs, from before a new name
    else if (c->num==ACCT_MAX || c->next>ACCT_NUM_MAX) res=ACCTE_FULL;
    else {
      AcctTidy(c);
      a=&c->a[c->num++];
      MemSet(a,0,sizeof(CAcct));
      a->num=c->next++;
      a->level=level;
      a->on=TRUE;
      StrCpy(a->name,name);
      StrCpy(a->dir,name);
      if (!AcctSecretSet(c,a->num,pass)) res=ACCTE_MEM;
      else if (!AcctSecretsPut(c) || !AcctUsersPut(c)) res=ACCTE_WRITE;
      else {
	AcctMarkPut;
	if (_num) *_num=a->num;
	LogPut(LP_PERMISSION,LL_NOTE,"Accounts: %s added, %s",a->name,AcctLevelName(level));
      }
    }
  }
  return res;
}

public I64 AcctAdd(U8 *name,U8 *pass,I64 level=ACCTL_USER,I64 *_num=NULL)
{//A new person. See AcctAdd1
  CAccts *c;
  I64 res=ACCTE_FAILED;
  if (_num) *_num=0;
  if (!AcctNameOk(name)) return ACCTE_NAME;
  if (!AcctPassNew(pass)) return ACCTE_PASS;
  if (level!=ACCTL_ADMIN && level!=ACCTL_USER) return ACCTE_LEVEL;	//A guest needs more than a line: see the plan
  c=CAlloc(sizeof(CAccts));
  AcctIn;
  try
    res=AcctAdd1(c,name,pass,level,_num);
  catch
    Fs->catch_except=TRUE;
  return AcctEnd(c,res);
}

#define ACCTC_NAME	0
#define ACCTC_LEVEL	1
#define ACCTC_ON	2
#define ACCTC_DEL	3
#define ACCTC_AUTO	4
#define ACCTC_PASS	5
I64 AcctChange1(CAccts *c,I64 num,I64 what,I64 val,U8 *st)
{//One change to one person
  CAcct *a,*b;
  I64 i,res;
  CAcctWait *w;
  AcctLoad(c);
  res=AcctStateErr(c);
  if (res==ACCTE_OK) {
    a=AcctByNum(c,num);
    if (!a && (what!=ACCTC_AUTO || num)) res=ACCTE_WHO;
    else switch (what) {
      case ACCTC_NAME:
	b=AcctByName(c,st);
	if (!b) b=AcctByDir(c,st);
	if (b && b!=a) res=ACCTE_TAKEN;
	else StrCpy(a->name,st);	//The folder keeps its name
	break;
      case ACCTC_LEVEL:
	a->level=val;
	break;
      case ACCTC_ON:
	a->on=val;
	if (!val && c->auto==num) c->auto=0;
	break;
      case ACCTC_DEL:
	if (c->auto==num) c->auto=0;
	c->num--;
	for (i=0;i<c->num;i++)
	  if (&c->a[i]>=a) MemCpy(&c->a[i],&c->a[i+1],sizeof(CAcct));
	break;
      case ACCTC_AUTO:
	if (num && !a->on) res=ACCTE_OFF;
	else c->auto=num;
	break;
      case ACCTC_PASS:
	AcctTidy(c);
	if (!AcctSecretSet(c,num,st)) res=ACCTE_MEM;
	break;
    }
    if (res==ACCTE_OK) {
      if (!AcctAdmins(c,TRUE)) res=ACCTE_LAST;
      else if (what==ACCTC_PASS) {
	if (!AcctSecretsPut(c)) res=ACCTE_WRITE;
	else {	//Who got a new one doesn't wait for the old one's mistakes
	  w=AcctWaitOf(num);
	  w->wrong=w->at=0;
	}
      } else if (!AcctUsersPut(c)) res=ACCTE_WRITE;
      else if (what==ACCTC_DEL) {//First the name, then the secret: see AcctAdd
	AcctTidy(c);
	AcctSecretsPut(c);
      }
    }
    if (res==ACCTE_OK && num && num==acct_who) {//What is taken away counts at once
      if (what==ACCTC_LEVEL) acct_who_level=val;
      if (what==ACCTC_DEL || what==ACCTC_ON && !val) acct_who_level=ACCTL_USER;
    }
    if (res==ACCTE_OK) LogPut(LP_PERMISSION,LL_NOTE,"Accounts: number %d, %s",num,
	  LstSub(what,"new name\0level\0on or off\0removed\0logs in by itself\0new password\0"));
  }
  return res;
}

I64 AcctChange(I64 num,I64 what,I64 val,U8 *st)
{
  CAccts *c=CAlloc(sizeof(CAccts));
  I64 res=ACCTE_FAILED;
  AcctIn;
  try
    res=AcctChange1(c,num,what,val,st);
  catch
    Fs->catch_except=TRUE;
  return AcctEnd(c,res);
}

public I64 AcctName(I64 num,U8 *name)
{//Another name. The folder stays
  if (!AcctNameOk(name)) return ACCTE_NAME;
  return AcctChange(num,ACCTC_NAME,0,name);
}

public I64 AcctLevel(I64 num,I64 level)
{
  if (level!=ACCTL_ADMIN && level!=ACCTL_USER) return ACCTE_LEVEL;
  return AcctChange(num,ACCTC_LEVEL,level,NULL);
}

public I64 AcctOn(I64 num,Bool on)
{//Switched off: everything stays, but nobody gets in with it
  return AcctChange(num,ACCTC_ON,ToBool(on),NULL);
}

public I64 AcctDel(I64 num)
{//Its files stay where they are
  return AcctChange(num,ACCTC_DEL,0,NULL);
}

public I64 AcctAuto(I64 num)
{//Who is logged in at the start without a password. 0: nobody
  return AcctChange(num,ACCTC_AUTO,0,NULL);
}

public I64 AcctPass(I64 num,U8 *pass)
{//A new password. Who asks for it must have shown the old one (AcctCheck), or be an administrator
  if (!AcctPassNew(pass)) return ACCTE_PASS;
  return AcctChange(num,ACCTC_PASS,0,pass);
}

I64 AcctMend1(CAccts *c)
{
  I64 res;
  AcctLoad(c);
  res=AcctStateErr(c);
  if (res==ACCTE_OK) {
    if (c->mend_secrets && !AcctSecretsPut(c)) res=ACCTE_WRITE;
    if (c->mend_users && !AcctUsersPut(c)) res=ACCTE_WRITE;
    AcctMarkPut;
  }
  return res;
}

public I64 AcctMend()
{//Write a damaged file anew from its copy, or the other way round. Nothing is written if both are as they should be
  CAccts *c=CAlloc(sizeof(CAccts));
  I64 res=ACCTE_FAILED;
  AcctIn;
  try
    res=AcctMend1(c);
  catch
    Fs->catch_except=TRUE;
  return AcctEnd(c,res);
}
;
