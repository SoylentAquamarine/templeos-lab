//Login.HC - the login screen: before the desktop, when nobody is logged in yet (docs/PROTECTION.md, "Then the login screen")
CTask *acct_login_task=NULL;
Bool acct_login_seen=FALSE;

U0 AcctLoginWin()
{//The window, over the whole screen. It stays until the desktop is there, so that nothing flashes in between
  CAcctForm *f=AcctFormNew(ACCTF_LOGIN,"Welcome to CalicOS");
  CAcct *a;
  I64 i;
  acct_login_seen=TRUE;
  if (AcctFormRun(f)) {
    a=AcctByNum(f->list,f->num);
    DocClear;
    "\n Welcome, %s.\n",a->name;
    AcctIs(a,"with a password");
  }
  AcctFormDel(f);
  for (i=0;i<300 && !wmTopDraw;i++) Sleep(50);
  Sleep(200);
}

public U0 AcctLogin()
{//Returns when somebody is logged in. What runs without a person (network, SSH, logs) goes on meanwhile
  I64 i,num;
  CTask *t;
  if (acct_who || !acct_on) {	//By itself, or there are none
    *wm_hold=0;
    return;
  }
  *wm_hold=1;	//As since the start: Once.HC
  while (!acct_who) {
    try {
      AutoComplete;	//Its window has menus. The desktop closes it too
      acct_login_seen=FALSE;
      t=User("WinBorder(OFF);WinHorz(0,TEXT_COLS-1);WinVert(0,TEXT_ROWS-1);AcctLoginWin;Exit;\n");
      num=t->task_num;
      acct_login_task=t;
      for (i=0;i<100 && !acct_login_seen;i++) Sleep(50);
      Sleep(200);
      if (acct_login_seen) desktop_drawn=TRUE;	//For SlotWatch: this start is good, whether anybody comes or not
      BootDesktopReady;
      while (!acct_who && TaskValidate(t) && t->task_num==num) {
	if (TaskValidate(ac.task)) AutoComplete;
	if (sys_focus_task!=t && !wmTopDraw) WinToTop(t);	//Not while the shutdown shows its box
	Sleep(50);
      }
      if (!acct_who) Sleep(500);	//It ended without a login: again
    } catch
      Fs->catch_except=TRUE;
  }
  FlushMsgs;	//What was typed here while the other window wasn't in front yet
  *wm_hold=0;
}
;
