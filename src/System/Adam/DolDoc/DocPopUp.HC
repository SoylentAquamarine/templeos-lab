#help_index "DolDoc/Output;StdOut/DolDoc"
public CTask *PopUpViewDoc(CDoc *doc,I64 dof_flags=0)
{//Pass doc to PopUp win task for viewing.
  U8 *buf=MStrPrint("WinTallNew;DocEd(0x%X,0x%X);",doc,dof_flags);
  CTask *task=Spawn(&SrvCmdLine,NULL,"View",,Fs);
  TaskExe(task,NULL,buf,1<<JOBf_EXIT_ON_COMPLETE|1<<JOBf_FREE_ON_COMPLETE);
  Free(buf);
  return task;
}

public CTask *PopUpViewPrint(U8 *fmt,...)
{//View Print stmt in PopUp win task.
  CTask *task=Spawn(&SrvCmdLine,NULL,"View",,Fs);
  U8 *buf=StrPrintJoin(NULL,fmt,argc,argv);
  CDoc *doc=DocNew(,task);
  DocPrint(doc,buf);
  Free(buf);
  buf=MStrPrint("WinTallNew;DocEd(0x%X);",doc);
  TaskExe(task,NULL,buf,1<<JOBf_EXIT_ON_COMPLETE|1<<JOBf_FREE_ON_COMPLETE);
  Free(buf);
  return task;
}

#help_index "DolDoc/Input;File/FileNames;StdIn/DolDoc"
public U8 *PopUpPickFile(U8 *dir=NULL)
{//Filename chooser.  Uses $LK,"FileMgr",A="MN:FileMgr"$().
  U8 *res,*st,*st2;
  if (Unattended("the choice of a file")) return NULL;
  if (dir)
    st=MStrPrint("WinTallNew;WinTitle(\"Choose a File: Enter\");Cd(\"%Q\");FileMgr(FM_PICK_FILE,Fs->parent_task);",dir);
  else {
    st2=DirCur;
    st=MStrPrint("WinTallNew;WinTitle(\"Choose a File: Enter\");Cd(\"%Q\");FileMgr(FM_PICK_FILE,Fs->parent_task);",st2);
    Free(st2);
  }
  res=PopUp(st,Fs);
  Free(st);
  return res;
}

public U8 *PopUpPickDir(U8 *dir=NULL)
{//File dir name chooser.  Uses $LK,"FileMgr",A="MN:FileMgr"$().
  U8 *res,*st,*st2;
  if (Unattended("the choice of a folder")) return NULL;
  if (dir)
    st=MStrPrint("WinTallNew;WinTitle(\"Choose a Folder: Enter\");Cd(\"%Q\");FileMgr(FM_PICK_DIR,Fs->parent_task);",dir);
  else {
    st2=DirCur;
    st=MStrPrint("WinTallNew;WinTitle(\"Choose a Folder: Enter\");Cd(\"%Q\");FileMgr(FM_PICK_DIR,Fs->parent_task);",st2);
    Free(st2);
  }
  res=PopUp(st,Fs);
  Free(st);
  return res;
}

public U8 *FileNameForm(U8 *dft=NULL,I64 dof_flags=0,CTask *mem_task=NULL)
{//Text filename form in cur win, not PopUp.
  CEdFileName fn;
  if (dft)
    StrCpy(fn.name,dft);
  else
    *fn.name=0;
  if (DocForm(&fn,,dof_flags))
    return StrNew(fn.name,mem_task);
  else
    return NULL;
}

public U8 *PopUpFileName(U8 *dft=NULL,I64 dof_flags=0)
{//Filename chooser. Uses form, not $LK,"FileMgr",A="MN:FileMgr"$().
  U8 *st,*res;
  if (Unattended("the name of a file")) return NULL;
  st=MStrPrint("WinTallNew;FileNameForm(\"%Q\",0x%X,Fs->parent_task);",dft,dof_flags|DOF_SIZE_MIN);
  res=PopUp(st,Fs);
  Free(st);
  return res;
}

#help_index "DolDoc"
Bool PopUpCd()
{
  Bool res;
  U8 *st=PopUpPickDir;
  if (st) {
    res=Cd(st);
    Free(st);
  } else
    res=FALSE;
  return res;
}

#help_index "DolDoc/Input;Char/Lists;StdIn/DolDoc"
public I64 PopUpPickLst(U8 *lst)
{//Prompt for lst entry in PopUp win task.
  I64 res,i=0;
  CDoc *doc=DocNew;
  DocPrint(doc,"$$LTBLUE$$");
  while (*lst) {
    if (*lst=='@') {//Check for '@' alias lst entry
      i--;
      lst++;
    }
    DocPrint(doc,"$$MU,\"%$$Q\",LE=%d$$\n",lst,i++);
    lst+=StrLen(lst)+1;
  }
  DocPrint(doc,"\n$$MU,\"CANCEL\",LE=DOCM_CANCEL$$\n");
  res=PopUpMenu(doc);
  DocDel(doc);
  return res;
}

#help_index "DolDoc/Input;Char/Lists;Char/Define;StdIn/DolDoc"
public U8 *PopUpPickDefineSub(U8 *dname)
{//Prompt for $LK,"Define",A="HI:Define"$ lst entry in PopUp win task.
  return PopUpPickLst(Define(dname));
}

#help_index "DolDoc/Input;StdIn/DolDoc"
public I64 PopUp1(U8 *b1,I64 n1,U8 *header=NULL,U8 *footer=NULL)
{//Make PopUp win task with one bttn.
  I64 i,l1=StrLen(b1);
  CDoc *doc=DocNew;
  StrCpy(doc->filename.name,"Message");	//The window title
  if (header) DocPrint(doc,"%s",header);
  //LE is a click or Space, RE is Enter.
  DocPrint(doc,"$$CM+CX,%d,4$$$$BT,\"%s\",LE=%d,RE=%d$$\n",-l1/2,b1,n1,n1);
  if (footer) DocPrint(doc,"%s",footer);
  i=PopUpMenu(doc,DOF_BUTTON_ONLY);
  DocDel(doc);
  return i;
}

public I64 PopUp2(U8 *b1,I64 n1,U8 *b2,I64 n2,U8 *header=NULL,U8 *footer=NULL)
{//Make PopUp win task with two bttns.
  I64 i,l1=StrLen(b1),l2=StrLen(b2),y;
  CDoc *doc=DocNew;
  doc->flags|=DOCF_ESC_CANCELS;
  StrCpy(doc->filename.name,"Question");	//The window title
  if (header) {
    DocPrint(doc,"%s",header);
    y=4;
  } else {
    DocPrint(doc,"%*s\n",l1+l2+10,"");
    y=3;
  }
  DocPrint(doc,"$$CM+CX,%d,%d$$$$BT,\"%s\",LE=%d,RE=%d$$",-(l1+l2+3)>>1,y,b1,n1,n1);
  DocPrint(doc,"$$CM+CX,%d,0$$$$BT,\"%s\",LE=%d,RE=%d$$\n" ,-(l1+l2+3)>>1+l1+6,b2,n2,n2);
  if (footer) DocPrint(doc,"%s",footer);
  i=PopUpMenu(doc);
  DocDel(doc);
  return i;
}

public Bool PopUpOk(U8 *header=NULL,U8 *footer=NULL)
{//Make PopUp win task with OKAY bttn.
  return PopUp1("OKAY",1,header,footer)>0;
}

public Bool PopUpNoYes(U8 *header=NULL,U8 *footer=NULL)
{//Make PopUp win task with NO/YES bttns.
  return $WW,0$PopUp2("YES",1,"NO",0,header,footer)>0;
}

public Bool PopUpCancelOk(U8 *header=NULL,U8 *footer=NULL)
{//Make PopUp win task CANCEL/OKAY bttns.
  return PopUp2("OKAY",1,"CANCEL",0,header,footer)>0;
}

U8 *PopUpGetStr2(U8 *header,CTask *mem_task)
{
  U8 *res,*st;
  if (header)
    "%s",header;
  st=GetStr(,,GSF_WITH_NEW_LINE);
  res=StrNew(st,mem_task);
  Free(st);
  return res;
}

public U8 *PopUpGetStr(U8 *header=NULL)
{//Prompt for text str in PopUp win task.
  U8 *st,*res;
  if (Unattended("text to type")) return NULL;
  st=MStrPrint("WinTallNew;WinTitle(\"Question\");PopUpGetStr2(0x%X,0x%X);",header,Fs);
  res=PopUp(st,Fs);
  Free(st);
  return res;
}

public I64 PopUpGetI64(U8 *msg,I64 dft,I64 lo=I64_MIN,I64 hi=I64_MAX)
{//Prompt for I64 text expression in PopUp win task.
  U8 *st;
  I64 res;
  if (Unattended("a number to type")) return dft;
  st=MStrPrint("WinTallNew;WinTitle(\"Question\");GetI64(0x%X,0x%X,0x%X,0x%X);",msg,dft,lo,hi);
  res=PopUp(st,Fs);
  Free(st);
  return res;
}

public F64 PopUpGetF64(U8 *msg,F64 dft,F64 lo=F64_MIN,F64 hi=F64_MAX)
{//Prompt for F64 text expression in PopUp win task.
  U8 *st;
  F64 res;
  if (Unattended("a number to type")) return dft;
  st=MStrPrint("WinTallNew;WinTitle(\"Question\");GetF64(0x%X,0x%X(F64),0x%X(F64),0x%X(F64));",msg,dft,lo,hi);
  res=PopUp(st,Fs)(F64);
  Free(st);
  return res;
}

public I64 PopUpRangeI64(I64 lo,I64 hi,I64 step=1,
	U8 *header=NULL,U8 *footer=NULL)
{//Evenly-spaced I64 range chooser in PopUp win task.
  I64 i;
  CDoc *doc=DocNew;
  if (header)
    DocPrint(doc,"%s",header);
  DocPrint(doc,"$$LTBLUE$$");
  for (i=lo;i<=hi;i+=step)
    DocPrint(doc,"$$MU,\"%d\",LE=%d$$\n",i,i);
  if (footer)
    DocPrint(doc,"%s",footer);
  i=PopUpMenu(doc);
  DocDel(doc);
  return i;
}

public F64 PopUpRangeF64(F64 lo,F64 hi,F64 step,
    U8 *fmt="%9.4f",U8 *header=NULL,U8 *footer=NULL)
{//Evenly-spaced F64 range chooser in PopUp win task.
  F64 d;
  I64 i;
  U8 buf[STR_LEN];
  CDoc *doc=DocNew;
  if (header)
    DocPrint(doc,"%s",header);
  DocPrint(doc,"$$LTBLUE$$");
  for (d=lo;d<=hi;d+=step) {
    StrPrint(buf,fmt,d);
    DocPrint(doc,"$$MU,\"%s\",LE=0x%X$$\n",buf,d);
  }
  if (footer)
    DocPrint(doc,"%s",footer);
  i=PopUpMenu(doc);
  DocDel(doc);
  return i(F64);
}

public F64 PopUpRangeF64Exp(F64 lo,F64 hi,F64 factor,
    U8 *fmt="%9.4f",U8 *header=NULL,U8 *footer=NULL)
{//Exp-spaced F64 range chooser in PopUp win task.
  F64 d;
  I64 i;
  U8 buf[STR_LEN];
  CDoc *doc=DocNew;
  if (header)
    DocPrint(doc,"%s",header);
  DocPrint(doc,"$$LTBLUE$$");
  for (d=lo;d<=hi;d*=factor) {
    StrPrint(buf,fmt,d);
    DocPrint(doc,"$$MU,\"%s\",LE=0x%X$$\n",buf,d);
  }
  if (footer)
    DocPrint(doc,"%s",footer);
  i=PopUpMenu(doc);
  DocDel(doc);
  return i(F64);
}

public F64 PopUpRangeF64Log(F64 lo,F64 hi,I64 steps,
    U8 *fmt="%9.4f",U8 *header=NULL,U8 *footer=NULL)
{//Log-spaced F64 range chooser in PopUp win task.
  return PopUpRangeF64Exp(lo,hi,Exp(Ln(hi/lo)/(steps-1)),fmt,header,footer);
}

#help_index "Job/Exe;Task/Job/Exe;Compiler"
public I64 AdamFile(U8 *filename,Bool warn_ext=TRUE)
{//Make adam_task execute file.
  Bool okay=TRUE;
  U8 *name=FileNameAbs(filename),
	*name2=ExtDft(name,"HC.Z");
  I64 res=0;
  if (warn_ext &&
	!FilesFindMatch(name2,FILEMASK_JIT) &&
	!PopUpCancelOk(ST_WARN_ST "Not .HC File\n\n"))
    okay=FALSE;
  if (okay)
    res=Adam("#include \"%$$Q\";",name2);
  Free(name2);
  Free(name);
  return res;
}

public Bool acct_on=FALSE;	//This computer has accounts: StartUp/Once.HC found their list

public Bool AcctMay(U8 *what)
{//Somebody said yes to this. On a computer with accounts that must be an administrator: Accounts/Who.HC asks.
//If that couldn't be loaded the answer is no
  CHashFun *f;
  Bool (*fp)(U8 *what);
  if (!acct_on) return TRUE;
  f=HashFind("AcctYes",adam_task->hash_table,HTT_FUN);
  if (!f || Bt(&f->flags,Cf_EXTERN)) return FALSE;
  fp=f->exe_addr;
  return (*fp)(what);
}

public Bool FullRightsAsk(U8 *what)
{//May this run in ring 0, without walls? The person says so by hand each time, and No comes first. what: plain text
  CDoc *doc;
  I64 res,t0;
  Bool again;
  do {
    doc=DocNew;
    doc->flags|=DOCF_ESC_CANCELS;
    StrCpy(doc->filename.name,"Full rights");
    DocPrint(doc,"\n $$RED$$%Q$$FG$$\n\n This runs with full rights, without walls: it can read, change\n"
	  " and delete everything on this computer, and stop it.\n\n Do you want that?\n",what);
    DocPrint(doc,"\n$$CM,2,0$$$$BT,\"No\",LE=0,RE=0$$");	//First, so Enter and Space mean no
    DocPrint(doc,"$$CM,6,0$$$$BT,\"Yes, with full rights\",LE=1,RE=1$$\n\n");
    t0=cnts.jiffies;
    res=PopUpMenu(doc);
    DocDel(doc);
    again=res>0 && cnts.jiffies-t0<JIFFY_FREQ*7/10;	//That key was meant for something else
  } while (again);
  if (res!=1) return FALSE;
  return AcctMay(what);
}

#define FRT_WIDTH	70
#define FRT_LINES	9
public Bool FullRightsText(U8 *what,U8 *text)
{//As FullRightsAsk, and shows the whole of the text that would run, never as a document: a stranger wrote it. Yes
//is there only when all of it was shown
  CDoc *doc,*all;
  U8 *st=MStrPrint("%Q",text),*s,buf[FRT_WIDTH+1];	//No dollar sign and no control character is left in it
  I64 i,res,t0,n=(StrLen(st)+FRT_WIDTH-1)/FRT_WIDTH;
  Bool again,seen=n<=FRT_LINES;
  do {
    doc=DocNew;
    all=DocNew;
    doc->flags|=DOCF_ESC_CANCELS;
    StrCpy(doc->filename.name,"Full rights");
    DocPrint(doc,"\n %Q:\n\n",what);
    for (s=st,i=0;*s;i++) {
      StrCpy(buf,"");
      MemCpy(buf,s,MinI64(FRT_WIDTH,StrLen(s)));
      buf[MinI64(FRT_WIDTH,StrLen(s))]=0;
      s+=StrLen(buf);
      if (i<FRT_LINES) DocPrint(doc," $$RED$$%s$$FG$$\n",buf);
      DocPrint(all," %s\n",buf);
    }
    if (n>FRT_LINES) DocPrint(doc," It goes on: %d lines in all.\n",n);
    DocPrint(doc,"\n It would have full rights, without walls: it could read, change\n"
	  " and delete everything on this computer, and stop it.\n\n Do you want that?\n");
    DocPrint(doc,"\n$$CM,2,0$$$$BT,\"No\",LE=0,RE=0$$");	//First, so Enter and Space mean no
    if (n>FRT_LINES) DocPrint(doc,"$$CM,4,0$$$$BT,\"Show all of it\",LE=2,RE=2$$");
    if (seen) DocPrint(doc,"$$CM,4,0$$$$BT,\"Yes, with full rights\",LE=1,RE=1$$");
    DocPrint(doc,"\n\n");
    t0=cnts.jiffies;
    res=PopUpMenu(doc);
    again=res>0 && cnts.jiffies-t0<JIFFY_FREQ*7/10;	//That key was meant for something else
    if (res==2 && !again) {
      PopUpPrint("WinTallNew;WinTitle(\"All of it: Esc closes\");DocInsDoc(DocPut,0x%X);ViewOnly;",all);
      seen=again=TRUE;
    }
    DocDel(doc);
    DocDel(all);
  } while (again);
  Free(st);
  if (res!=1) return FALSE;
  return AcctMay(what);
}

#define PW_PROGS	"Budget\0GrModels\0Vocabulary\0Eyes\0Logic\0Span\0Strut\0TimeClock\0MusicPlayer\0OldDisks\0CalicoMusic\0"	//Of C:/Programs
public Bool ProgWalled(U8 *filename)
{//Does this program run in ring 3, behind walls? All games do. A few programs still need parts of the system that a program there doesn't have.
  U8 *abs=FileNameAbs(filename),*st;
  Bool res=FALSE;
  if (DocWalled(abs)) {	//Written by a program in ring 3: it must not get out this way
    res=TRUE;
    goto pw_done;
  }
  if (!StrICmp(abs,"C:/System/Network/PacketView.HC") || !StrICmp(abs,"C:/System/Network/PacketView.HC.Z")) {
    res=TRUE;
    goto pw_done;
  }
  if (!StrNICmp(abs,"C:/Programs/",12)) {
    if (IsDotZ(abs)) abs[StrLen(abs)-2]=0;
    st=abs+12;
    if (st=StrFirstOcc(st,"/")) {
      *st++=0;
      if ((!StrICmp(st,"Run.HC") || !StrICmp(st,"Run")) && LstMatch(abs+12,PW_PROGS,LMF_EXACT)>=0) res=TRUE;
    }
    goto pw_done;
  }
  if (StrNICmp(abs,"C:/Games/",9)) goto pw_done;
  st=abs+9;
  if (IsDotZ(st)) st[StrLen(st)-2]=0;
  if (StrOcc(st,'/')) {//A game with a folder of its own
    st=StrLastOcc(st,"/")+1;
    if (!StrICmp(st,"Run.HC") || !StrICmp(st,"Run") || !StrICmp(st,"Stadium.HC")) res=TRUE;
  } else if ((st=StrLastOcc(st,".")) && !StrICmp(st,".HC"))
    res=TRUE;
pw_done:
  Free(abs);
  return res;
}

//Of C:/Programs/Examples: those that do the same behind walls. Why the others don't: docs/ring3/STILL-RING-0.md
#define PW_EXAMPLES	"Asm/BuzzFizz\0Asm/DivByHand\0Asm/MulByHand\0Asm/PutDec\0DateTime\0Define\0Exceptions\0Graphics/3DPoly\0Graphics/BSpline\0Graphics/Bounce\0Graphics/Box\0Graphics/Collision\0Graphics/CommonAncestor\0Graphics/Elephant\0Graphics/Extents\0Graphics/Life\0Graphics/Lines\0Graphics/LowPassFilter\0Graphics/MathAudioDemo\0Graphics/MouseDemo\0Graphics/NetOfDots\0Graphics/Pick\0Graphics/Pick3D\0Graphics/PredatorPrey\0Graphics/RotateTank\0Graphics/ScrollBars\0Graphics/Shadow\0Graphics/Slider\0Graphics/SpritePlot\0Graphics/SpritePlot3D\0Graphics/Symmetry\0KeyBitMap\0MsgLoop\0NullCase\0Print\0RadixSort\0RandDemo\0ScrnCodes\0Snd/OhGreat\0SubIntAccess\0SubSwitch\0Templates/Game1\0Templates/Registry1\0"
Bool ProgExample(U8 *st)
{//Is this example, a name in C:/Programs/Examples, one for ring 3? st is cut
  if (IsDotZ(st)) st[StrLen(st)-2]=0;
  if (StrLen(st)>3 && !StrICmp(st+StrLen(st)-3,".HC")) st[StrLen(st)-3]=0;
  return LstMatch(st,PW_EXAMPLES,LMF_EXACT|LMF_IGNORE_CASE)>=0;
}

#define PW_START	"HomeLocalize\0HomeWrappers\0HomeKeyPlugIns\0HomeSys\0Once\0RunOnce\0MakeHome\0Registry\0DoDistro\0PersonalMenu\0"
public Bool ProgSystem(U8 *filename)
{//Is this source a part of the system, or an example that needs all of it, or a start file? Those run in ring 0
//as ever. Programs in ring 3 can't write any of them
  U8 *abs=FileNameAbs(filename),*st;
  Bool res=FALSE;
  if (!StrNICmp(abs,"C:/",3) && !DocWalled(abs)) {
    st=abs+3;
    if (!StrNICmp(st,"System/",7) || !StrOcc(st,'/')) res=TRUE;
    else if (!StrNICmp(st,"Programs/Examples/",18)) res=!ProgExample(st+18);
    else if (!StrNICmp(st,"Home/",5) && !StrOcc(st+5,'/')) {
      st+=5;
      if (StrFirstOcc(st,".")) *StrFirstOcc(st,".")=0;
      res=LstMatch(st,PW_START,LMF_EXACT|LMF_IGNORE_CASE)>=0;
    }
  }
  Free(abs);
  return res;
}

public U8 *ProgStart(U8 *filename)
{//The command that runs a program, where it belongs. Free it.
  if (ProgWalled(filename)) return MStrPrint("R3App(\"%$$Q\");",filename);
  return MStrPrint("#include \"%$$Q\";",filename);
}

public I64 PopUpFile(U8 *filename,Bool warn_ext=TRUE,
	CTask *parent=NULL,CTask **_pu_task=NULL)
{//$LK,"ExeFile2",A="MN:ExeFile2"$() in $LK,"PopUp",A="MN:PopUp"$ task. Cont as User.
  Bool okay=TRUE;
  U8 *st,*cmd,*name,*name2;
  I64 res=0;
  if (Unattended("a program in a window of its own")) return 0;	//That stays open until somebody closes it
  name=FileNameAbs(filename);
  name2=ExtDft(name,"HC.Z");
  if (warn_ext &&
	!FilesFindMatch(name2,FILEMASK_JIT) &&
	!PopUpCancelOk(ST_WARN_ST "Not .HC File\n\n"))
    okay=FALSE;
  if (okay) {
    if (ProgWalled(filename))
      st=MStrPrint("\"$$$$WW+H,1$$$$\";R3App(\"%$$Q\");UserTaskCont;",name);
    else {
      cmd=MStrPrint("ExeFile2(\"%$$Q\",CCF_CMD_LINE);\n",name2);
      if (!ProgSystem(name2) && HashFind("R3RunFile",adam_task->hash_table,HTT_FUN))
	//A person's own: in ring 3. If it can't, and the answer to the question is yes, as before
	st=MStrPrint("\"$$$$WW+H,1$$$$\";if (R3RunFile(\"%$$Q\")) In(\"%%s\",\"%$$Q\");UserTaskCont;",name2,cmd);
      else
        st=MStrPrint("\"$$$$WW+H,1$$$$\";In(\"%%s\",\"%$$Q\");UserTaskCont;",cmd);
      Free(cmd);
    }
    res=PopUp(st,parent,_pu_task);
    Free(st);
  }
  Free(name2);
  Free(name);
  return res;
}

public I64 PopUpRunFile(U8 *filename,I64 ccf_flags=0,...)
{//$LK,"ExeFile",A="MN:ExeFile"$() with args using $LK,"LastFun",A="MN:LastFun"$() in $LK,"PopUp",A="MN:PopUp"$ task.
  U8 *st,*name=FileNameAbs(filename),
	*name2=ExtDft(name,"HC.Z");
  I64 res=0;
  st=MStrPrint(
	"\"$$$$WW+H,1$$$$\";ExeFile2(\"%$$Q\",0x%X);LastFun(0x%X,0x%X);",
	name2,ccf_flags,argc,argv);
  res=PopUp(st,Fs);
  Free(st);
  Free(name2);
  Free(name);
  return res;
}
