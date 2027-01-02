//Who.HC - who is logged in, and the window that asks for a password (docs/PROTECTION.md)
#define ACCTF_LOGIN	0	//Everybody's names. Nobody gets past it without a password
#define ACCTF_ADMIN	1	//Administrators' names. Esc is a no
#define ACCTF_SELF	2	//One person's. Esc is a no
#define ACCTF_SHELL	3	//Administrators', and nobody gets past it: before the Calico C Shell

I64 acct_asking=0;	//1 and the kind, while a window asks

class CAcctForm
{
  I64	kind,pick,num,level,n,only;	//num: who it was in the end. only: for ACCTF_SELF
  U8	*text;			//What it is about. Plain
  CAccts *list;
  U8	*say;			//The line below
  I64	until;			//A wait, until this jiffy
  U8	pass[ACCT_PASS_MAX+1],who[ACCT_NAME_MAX+1];
};

public I64 AcctWho(I64 *_level=NULL)
{//The number of the person who is logged in. 0: nobody, and then the level means nothing
  if (_level) *_level=acct_who_level;
  return acct_who;
}

U0 AcctIs(CAcct *a,U8 *how)
{
  acct_who_level=a->level;
  acct_who=a->num;
  LogPut(LP_PERMISSION,LL_NOTE,"Accounts: %s is logged in, %s",a->name,how);
}

Bool AcctStays(CAcctForm *f)
{//No Esc: who knows no password restarts the computer or switches it off
  return f->kind==ACCTF_LOGIN || f->kind==ACCTF_SHELL;
}

Bool AcctShown(CAcctForm *f,CAcct *a)
{
  if (!a->on) return FALSE;
  if ((f->kind==ACCTF_ADMIN || f->kind==ACCTF_SHELL) && a->level!=ACCTL_ADMIN) return FALSE;
  if (f->kind==ACCTF_SELF && a->num!=f->only) return FALSE;
  return TRUE;
}

CAcct *AcctPick(CAcctForm *f,I64 pick)
{//Number pick of those who are shown, or NULL
  I64 i;
  if (!f->list) return NULL;
  for (i=0;i<f->list->num;i++)
    if (AcctShown(f,&f->list->a[i]) && !pick--) return &f->list->a[i];
  return NULL;
}

U0 AcctFormLoad(CAcctForm *f)
{
  AcctFree(f->list);
  f->list=NULL;
  f->list=AcctGet;
  f->n=0;
  while (AcctPick(f,f->n)) f->n++;
  if (f->pick>=f->n) f->pick=0;
}

U0 AcctFormShow(CAcctForm *f)
{
  I64 i,left=f->until-cnts.jiffies;
  CAcct *a;
  DocClear;
  if (f->kind==ACCTF_ADMIN) "\n An administrator has to allow this:";
  "\n %Q\n\n",f->text;
  if (!f->n) {
    " $$RED$$%s$$FG$$\n\n",AcctErr(AcctStateErr(f->list));
    if (AcctStays(f))
      " Nothing of your files is lost by that, but nobody can log in.\n"
	    " Start this computer from a CalicOS stick to repair the list.\n\n";
  } else {
    for (i=0;i<f->n;i++) {
      a=AcctPick(f,i);
      if (i==f->pick) " $$RED$$> %s$$FG$$\n",a->name;
      else "   %s\n",a->name;
    }
    "\n Password: ";
    for (i=0;i<StrLen(f->pass);i++) "*";
    "_\n\n";
    if (left>0) " $$RED$$Too many wrong passwords. Please wait %d seconds.$$FG$$\n\n",(left+JIFFY_FREQ-1)/JIFFY_FREQ;
    else if (f->say) " $$RED$$%s$$FG$$\n\n",f->say;
    else "\n\n";
    if (f->n>1) " Arrows up and down choose the name.";
  }
  if (AcctStays(f)) "\n F2 restarts the computer, F3 switches it off.\n";
  else " Esc: no.\n";
}

U0 AcctFormTry(CAcctForm *f)
{//Enter
  CAcct *a=AcctPick(f,f->pick);
  I64 res,ms;
  f->say="One moment.";
  AcctFormShow(f);
  Sleep(50);	//So that it is seen
  res=AcctCheck(a->name,f->pass,&f->num,&ms);
  MemSet(f->pass,0,ACCT_PASS_MAX+1);
  f->say=NULL;
  if (res==ACCTE_OK) {//As the list is now, not as it was when the window opened
    AcctFormLoad(f);
    a=AcctByNum(f->list,f->num);
    if (!a || !AcctShown(f,a)) {
      f->num=0;
      f->say="This person may not do that any more.";
    } else {
      f->level=a->level;
      StrCpy(f->who,a->name);
    }
  } else {
    f->num=0;
    if (res==ACCTE_WAIT) f->until=cnts.jiffies+ms*JIFFY_FREQ/1000;
    else f->say=AcctErr(res);
  }
}

public I64 AcctFormRun(CAcctForm *f)
{//In this window, until somebody is known or says no. The keys are taken as they come: nothing in here is a command
  I64 ch,sc,n,shown=-1,left,t_load=cnts.jiffies;
  Bool end=FALSE;
  DocCursor;
  acct_asking=f->kind+1;
  AcctFormLoad(f);
  while (!end && !f->num) {
    try {
      left=MaxI64(0,f->until-cnts.jiffies+JIFFY_FREQ-1)/JIFFY_FREQ;
      if (left!=shown) {
	shown=left;
	AcctFormShow(f);
      }
      if (!f->n && cnts.jiffies-t_load>5*JIFFY_FREQ) {//Somebody may have repaired it, over SSH
	t_load=cnts.jiffies;
	AcctFormLoad(f);
	if (f->n) shown=-1;
      }
      if (ScanMsg(&ch,&sc,1<<MSG_KEY_DOWN)) {
	shown=-1;
	n=StrLen(f->pass);
	if (ch==CH_ESC || ch==CH_SHIFT_ESC) {
	  if (!AcctStays(f)) end=TRUE;
	  MemSet(f->pass,0,ACCT_PASS_MAX+1);
	} else if (ch=='\n') {
	  if (f->n && n && !left) AcctFormTry(f);
	} else if (ch==CH_BACKSPACE) {
	  if (n) f->pass[n-1]=0;
	} else if (!ch) {
	  if (sc.u8[0]==SC_CURSOR_UP && f->n) f->pick=(f->pick+f->n-1)%f->n;
	  if (sc.u8[0]==SC_CURSOR_DOWN && f->n) f->pick=(f->pick+1)%f->n;
	  if (AcctStays(f) && sc.u8[0]==SC_F2) ShutDown(SD_RESTART|SDF_PERSON,,"the login screen");
	  if (AcctStays(f) && sc.u8[0]==SC_F3) ShutDown(SD_OFF|SDF_PERSON,,"the login screen");
	} else if (CH_SPACE<=ch<=255 && ch!=127 && n<ACCT_PASS_MAX && f->n) {
	  f->pass[n]=ch;
	  f->say=NULL;
	}
      } else
	Sleep(10);
    } catch	//Ctrl-Alt-C, or a disk error
      Fs->catch_except=TRUE;
  }
  MemSet(f->pass,0,ACCT_PASS_MAX+1);
  acct_asking=0;
  return f->num;
}

CAcctForm *AcctFormNew(I64 kind,U8 *text)
{
  CAcctForm *f=CAlloc(sizeof(CAcctForm));
  f->kind=kind;
  f->text=text;
  return f;
}

U0 AcctFormDel(CAcctForm *f)
{//In a pop-up the list was that window's, and went with it
  if (AcctStays(f)) AcctFree(f->list);
  MemSet(f,0,sizeof(CAcctForm));
  Free(f);
}

public Bool AcctYes(U8 *what)
{//May this be done? Somebody has clicked Yes already. An administrator who is logged in needs no more than that; for
//anybody else an administrator types the password here, and the person stays logged in. Called by AcctMay (DocPopUp.HC)
  CAcctForm *f;
  Bool res=FALSE;
  if (acct_who && acct_who_level==ACCTL_ADMIN) return TRUE;
  if (Unattended("an administrator's password")) return FALSE;
  f=AcctFormNew(ACCTF_ADMIN,what);
  PopUpPrint("WinTallNew;WinTitle(\"Administrator\");DocPut->flags|=DOCF_SIZE_MIN;AcctFormRun(0x%X);",f);
  if (f->num && f->level==ACCTL_ADMIN) {
    res=TRUE;
    LogPut(LP_PERMISSION,LL_NOTE,"Accounts: %s allowed: %s",f->who,what);
  }
  AcctFormDel(f);
  return res;
}

U0 AcctKeys()
{//Which Ctrl-Alt keys work from now on. 1: none, nobody is in. 2: not the debugger, which is a shell with full rights
  if (acct_who && acct_who_level!=ACCTL_ADMIN) *wm_hold=2;
  else *wm_hold=0;
}

public U0 AcctText(Bool admin)
{//Ask in this very window, without a desktop: before the Command Prompt (anybody), or before the Calico C Shell (admin).
//Returns when it may go on. StartUp/CmdStart.HC
  CAcctForm *f;
  CAcct *a;
  Bool unlock,ok=FALSE;
  I64 kind=ACCTF_LOGIN;
  U8 *text="Welcome to CalicOS";
  if (admin) {
    kind=ACCTF_SHELL;
    text="The Calico C Shell has full rights. An administrator has to open it.";
  }
  if (!acct_on || acct_who && (!admin || acct_who_level==ACCTL_ADMIN)) {
    AcctKeys;
    return;
  }
  unlock=BreakLock;	//Ctrl-Alt-C must not end this and leave the command line
  while (!ok) {
    try {
      f=AcctFormNew(kind,text);
      if (AcctFormRun(f)) {
	a=AcctByNum(f->list,f->num);
	if (!acct_who) AcctIs(a,"with a password");
	else LogPut(LP_PERMISSION,LL_NOTE,"Accounts: %s opened the Calico C Shell",a->name);
	ok=TRUE;
      }
      AcctFormDel(f);
    } catch
      Fs->catch_except=TRUE;
  }
  DocClear;
  AcctKeys;
  if (unlock) BreakUnlock;
}

public U0 AcctStart()
{//Once at the start, when there is a list of people
  CAccts *c;
  CAcct *a;
  I64 i,res;
  AcctMend;
  c=AcctGet;
  res=AcctStateErr(c);
  if (res==ACCTE_OK) {
    LogPut(LP_PERMISSION,LL_DETAIL,"Accounts: %d people",c->num);
    if (a=AcctByNum(c,c->auto)) AcctIs(a,"by itself");
    else if (DevMode) {//The first administrator
      for (i=0;i<c->num && !acct_who;i++)
	if (c->a[i].on && c->a[i].level==ACCTL_ADMIN) AcctIs(&c->a[i],"without a password: development mode");
    }
  } else if (res==ACCTE_NONE) acct_on=FALSE;	//Only what an unfinished first account left
  else {
    LogPut(LP_PERMISSION,LL_ERROR,"Accounts: %s",AcctErr(res));
    if (DevMode) {
      LogPut(LP_PERMISSION,LL_ERROR,"Accounts: development mode, so this computer starts as if it had none");
      acct_on=FALSE;
    }
  }
  AcctFree(c);
}
;
