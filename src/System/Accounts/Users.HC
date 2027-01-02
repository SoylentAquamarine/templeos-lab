//Users.HC - Settings > Users (docs/PROTECTION.md, "Managing the accounts"). StartUp/Once.HC loads it on a computer that
//has accounts. On another one nobody sees it: so far only who types this at a prompt with full rights can begin,
//  #include "::/System/Accounts/MakeAccounts"
//  Adam("#include \"::/System/Accounts/Users\";");  Settings;
class CAcctNew
{
  U8	*text,*say,first[ACCT_PASS_MAX+1],again[ACCT_PASS_MAX+1];
  Bool	second,ok;
};

U0 AcctNewShow(CAcctNew *n)
{
  I64 i;
  DocClear;
  "\n %s\n\n Password:    ",n->text;
  for (i=0;i<StrLen(n->first);i++) "*";
  if (!n->second) "_";
  "\n Once more:   ";
  for (i=0;i<StrLen(n->again);i++) "*";
  if (n->second) "_";
  "\n\n";
  if (n->say) " $$RED$$%s$$FG$$\n\n",n->say;
  " Write it down and keep it in a safe place. Esc: don't change anything.\n";
}

public I64 AcctNewRun(CAcctNew *n)
{//In this window: a new password, typed twice. The keys go into a buffer of our own, never into a document
  I64 ch,sc,k;
  U8 *buf;
  Bool end=FALSE;
  DocCursor;
  while (!end) {
    AcctNewShow(n);
    GetMsg(&ch,&sc,1<<MSG_KEY_DOWN);
    buf=n->first;
    if (n->second) buf=n->again;
    k=StrLen(buf);
    if (ch==CH_ESC || ch==CH_SHIFT_ESC) end=TRUE;
    else if (ch=='\n') {
      if (!n->second) {
	n->second=AcctPassNew(n->first);
	if (n->second) n->say=NULL;
	else n->say="At least 8 letters, digits or other signs.";
      }
      else if (!StrCmp(n->first,n->again)) end=n->ok=TRUE;
      else {
	n->say="They are not the same. Please type both again.";
	MemSet(n->first,0,ACCT_PASS_MAX+1);
	MemSet(n->again,0,ACCT_PASS_MAX+1);
	n->second=FALSE;
      }
    } else if (ch==CH_BACKSPACE) {
      if (k) buf[k-1]=0;
    } else if (CH_SPACE<=ch<=255 && ch!=127 && k<ACCT_PASS_MAX) buf[k]=ch;
  }
  return n->ok;
}

U0 AcctNewDel(CAcctNew *n)
{
  MemSet(n,0,sizeof(CAcctNew));
  Free(n);
}

CAcctNew *AcctNewAsk(U8 *text)
{//NULL: no. AcctNewDel it
  CAcctNew *n=CAlloc(sizeof(CAcctNew));
  n->text=text;
  PopUpPrint("WinTallNew;WinTitle(\"New password\");DocPut->flags|=DOCF_SIZE_MIN;AcctNewRun(0x%X);",n);
  if (n->ok) return n;
  AcctNewDel(n);
  return NULL;
}

U0 AcctNameRun(U8 *text,U8 *buf)
{//buf: 64 bytes of whoever asks. What GetStr gives goes away with this window
  U8 *st;
  "\n %s\n 1 to 20 letters or digits, no spaces. Enter alone: no.\n\n",text;
  st=GetStr(" Name: ");
  if (StrLen(st)<64) StrCpy(buf,st);
  else StrCpy(buf,"?");	//Too long: refused like any other wrong name
  Free(st);
}

U8 *AcctNameAsk(U8 *text)
{//NULL: no. Free it
  U8 *buf=CAlloc(64),*res=NULL;
  PopUpPrint("WinTallNew;WinTitle(\"Name\");DocPut->flags|=DOCF_SIZE_MIN;AcctNameRun(0x%X,0x%X);",text,buf);
  if (*buf) res=StrNew(buf);
  Free(buf);
  return res;
}

U0 AcctSay(I64 err)
{//Only what went wrong: that it worked can be seen in the list
  U8 *st;
  if (err==ACCTE_OK) return;
  st=MStrPrint("\n %s\n\n",AcctErr(err));
  PopUpOk(st);
  Free(st);
}

U0 AcctNewPass(I64 num,U8 *name)
{
  U8 *st=MStrPrint("A new password for %s",name);
  CAcctNew *n=AcctNewAsk(st);
  if (n) {
    AcctSay(AcctPass(num,n->first));
    AcctNewDel(n);
  }
  Free(st);
}

U0 AcctOwnPass()
{//For everybody: first the old one
  CAcctForm *f;
  CAccts *c=AcctGet;
  CAcct *a=AcctByNum(c,acct_who);
  if (a) {
    f=AcctFormNew(ACCTF_SELF,"First your password of today");
    f->only=acct_who;
    PopUpPrint("WinTallNew;WinTitle(\"Password\");DocPut->flags|=DOCF_SIZE_MIN;AcctFormRun(0x%X);",f);
    if (f->num==acct_who) AcctNewPass(a->num,a->name);
    AcctFormDel(f);
  }
  AcctFree(c);
}

U0 AcctAddAsk(Bool first)
{
  U8 *name,*st;
  I64 level=ACCTL_USER,num,res;
  CAcctNew *n;
  CAccts *c;
  CAcct *a;
  if (first) level=ACCTL_ADMIN;
  name=AcctNameAsk("Who is it?");
  if (!name) return;
  if (!AcctNameOk(name)) AcctSay(ACCTE_NAME);
  else {
    st=MStrPrint("A password for %s",name);
    if (n=AcctNewAsk(st)) {
      res=AcctAdd(name,n->first,level,&num);
      AcctSay(res);
      AcctNewDel(n);
      if (first && num) {//Whoever made the first account sits here
	c=AcctGet;
	acct_on=TRUE;
	if (a=AcctByNum(c,num)) AcctIs(a,"as the first");
	AcctFree(c);
      }
    }
    Free(st);
  }
  Free(name);
}

U0 AcctPersonOpen(I64 num)
{//One person, for an administrator
  CAccts *c;
  CAcct *a;
  CDoc *doc;
  I64 i;
  U8 *st,*by;
  do {
    i=0;
    c=AcctGet;
    if (a=AcctByNum(c,num)) {
      by="with a password";
      if (c->auto==num) by="BY ITSELF, without a password";
      doc=SetMenu(a->name,"Level: %s\nLogs in %s\nFolder: %s\n",AcctLevelName(a->level),by,a->dir);
      DocPrint(doc,"$$MU,\"New password\",LE=1$$\n$$MU,\"Another name\",LE=2$$\n");
      if (a->level==ACCTL_ADMIN) DocPrint(doc,"$$MU,\"Make a user\",LE=3$$\n");
      else DocPrint(doc,"$$MU,\"Make an administrator\",LE=4$$\n");
      if (a->on) DocPrint(doc,"$$MU,\"Switch off\",LE=5$$\n");
      else DocPrint(doc,"$$MU,\"Switch on\",LE=6$$\n");
      if (c->auto==num) DocPrint(doc,"$$MU,\"Ask for the password at the start\",LE=8$$\n");
      else DocPrint(doc,"$$MU,\"Log in by itself at the start\",LE=7$$\n");
      DocPrint(doc,"$$MU,\"Remove\",LE=9$$\n");
      i=SetMenuRun(doc);
      switch (i) {
	case 1: AcctNewPass(num,a->name); break;
	case 2:
	  if (st=AcctNameAsk("The new name. The folder keeps its name.")) {
	    AcctSay(AcctName(num,st));
	    Free(st);
	  }
	  break;
	case 3: AcctSay(AcctLevel(num,ACCTL_USER)); break;
	case 4: AcctSay(AcctLevel(num,ACCTL_ADMIN)); break;
	case 5: AcctSay(AcctOn(num,FALSE)); break;
	case 6: AcctSay(AcctOn(num,TRUE)); break;
	case 7:
	  if (PopUpNoYes("\n Then everybody who switches this computer on is this person.\n\n")) AcctSay(AcctAuto(num));
	  break;
	case 8: AcctSay(AcctAuto(0)); break;
	case 9:
	  st=MStrPrint("\n Remove %s? The files stay where they are.\n\n",a->name);
	  if (PopUpNoYes(st)) {
	    AcctSay(AcctDel(num));
	    i=0;	//Back to the list
	  }
	  Free(st);
	  break;
      }
    }
    AcctFree(c);
  } while (i);
}

U0 AcctUsersOpen(I64)
{
  CAccts *c;
  CAcct *a;
  CDoc *doc;
  I64 i,n;
  U8 *st;
  Bool may=acct_who && acct_who_level==ACCTL_ADMIN;	//Or an administrator has typed the password: for this window
  do {
    c=AcctGet;
    if (c->state==ACCTS_NONE)
      doc=SetMenu("Users","This computer has no accounts: whoever switches it on uses it.\n"
	    "With the first account a password is asked for at each start.\n"
	    "Without that password, and without a stick, nobody gets in.\n"
	    "So far this keeps honest people apart. Old programs can still go around it.\n");
    else if (c->state!=ACCTS_OK) doc=SetMenu("Users","%s\n",AcctErr(AcctStateErr(c)));
    else doc=SetMenu("Users","Who may use this computer.\n");
    if (DevMode) DocPrint(doc,"$$RED$$Development mode is on: this computer asks for no password at the start.$$FG$$\n\n");
    for (n=0;n<c->num;n++) {
      a=&c->a[n];
      st="";
      if (!a->on) st="off";
      else if (c->auto==a->num) st="logs in by itself";
      if (may) DocPrint(doc,"$$MU,\"%-20s %-14s %s\",LE=%d$$\n",a->name,AcctLevelName(a->level),st,1000+a->num);
      else DocPrint(doc,"%-20s %-14s %s\n",a->name,AcctLevelName(a->level),st);
    }
    DocPrint(doc,"\n");
    if (c->state==ACCTS_NONE) DocPrint(doc,"$$MU,\"Make the first account\",LE=1$$\n");
    else if (c->state==ACCTS_OK) {
      if (may) DocPrint(doc,"$$MU,\"Add somebody\",LE=2$$\n");
      if (acct_who) DocPrint(doc,"$$MU,\"My password\",LE=3$$\n");
      if (may) {
	if (DevMode) DocPrint(doc,"$$MU,\"Development mode: switch off\",LE=5$$\n");
	else DocPrint(doc,"$$MU,\"Development mode: switch on\",LE=6$$\n");
      }
      if (!may) DocPrint(doc,"$$MU,\"Change more, as an administrator\",LE=4$$\n");
    }
    AcctFree(c);
    i=SetMenuRun(doc);
    switch (i) {
      case 1:
	AcctAddAsk(TRUE);
	may=acct_who && acct_who_level==ACCTL_ADMIN;
	break;
      case 2: AcctAddAsk(FALSE); break;
      case 3: AcctOwnPass; break;
      case 5: DevModePut(FALSE); break;
      case 6:
	if (PopUpNoYes("\n Then nobody is asked for a password at the start of this\n computer any more. Only for a computer that CalicOS is\n developed on!\n\n"))
	  DevModePut(TRUE);
	break;
      case 4: may=AcctYes("change the accounts"); break;
    }
    if (i>1000 && may) AcctPersonOpen(i-1000);
  } while (i);
}

U0 AcctUsersPic(CDC *dc,I64 x,I64 y,I64)
{//Two people
  IcwBox(dc,x+17,y+8,12,12,BLACK);
  IcwBox(dc,x+18,y+9,10,10,YELLOW);
  IcwBox(dc,x+12,y+21,22,17,BLACK);
  IcwBox(dc,x+13,y+22,20,15,BLUE);
  IcwBox(dc,x+37,y+12,12,12,BLACK);
  IcwBox(dc,x+38,y+13,10,10,YELLOW);
  IcwBox(dc,x+32,y+25,22,13,BLACK);
  IcwBox(dc,x+33,y+26,20,11,RED);
}

U0 AcctUsersStatus(U8 *st,I64)
{
  CAccts *c=AcctGet;
  if (c->state==ACCTS_NONE) StrCpy(st,"No accounts");
  else if (c->state!=ACCTS_OK) StrCpy(st,"Damaged");
  else if (c->num==1) StrCpy(st,"1 person");
  else StrPrint(st,"%d people",c->num);
  AcctFree(c);
}

SettingAdd("Users","Who may use this computer, passwords",&AcctUsersPic,&AcctUsersOpen,&AcctUsersStatus);
;
