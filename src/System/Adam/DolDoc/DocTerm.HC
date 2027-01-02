#help_index "DolDoc/Task;StdOut/Task"
public CDoc *DocBorderNew(CDoc *pdoc)
{//Make new std border doc.
  CDocEntry *doc_e;
  CDoc *bdoc;

  bdoc=DocNew;
  bdoc->flags|=DOCF_BORDER_DOC;
  if (pdoc) {
    DocPrint(bdoc,"$$CM+H+BY+RX+NC,-7,1$$");
    doc_e=DocPrint(bdoc,"$$TX+H+BD+TC,\" \"$$");
    doc_e->user_data=pdoc;
    doc_e->tag_cb=&EdFilterCB;
    doc_e=DocPrint(bdoc,"$$TX+H+BD+TC,\" \"$$");
    doc_e->user_data=pdoc;
    doc_e->tag_cb=&EdOverStrikeCB;
    doc_e=DocPrint(bdoc,"$$TX+H+BD+TC,\" \"$$");
    doc_e->user_data=pdoc;
    doc_e->tag_cb=&EdDollarCB;
    DocPrint(bdoc,"$$CM+H+BY+RX+NC,-18,1$$");
    doc_e=DocPrint(bdoc,"$$TX+BD+TC,\"     \"$$");
    doc_e->user_data=pdoc;
    doc_e->tag_cb=&EdMoreCB;
    doc_e=DocPrint(bdoc,"$$TX+H+BD+TC,\" \"$$");
    doc_e->user_data=pdoc;
    doc_e->tag_cb=&EdDollarTypeCB;
  }
  DocPrint(bdoc,"$$CM+H+TY+NC,0,-1$$");
  //The title is in the frame's title bar (WinFrameDraw). It doesn't scroll here too.
  DocPrint(bdoc,"$$CM+H+RX+NC,-14,0$$$$TX+H+BD+IV,\"%X\"$$",Fs);
  DocPrint(bdoc,"$$TX+H+RX+BD,\"[X]\"$$");
  DocPrint(bdoc,"$$BK,1$$$$TX+H+LX+BD,\"MENU\"$$$$BK,0$$");
  return bdoc;
}

public U0 DocTermNew()
{//Make into term win task with Put/Display/Border docs.
  CDoc *pdoc=DocNew;
  pdoc->right_click_link=&TermRightClickLink;
  pdoc->max_entries=4096;
  Fs->border_src=BDS_CUR_DRV;
  pdoc->desc='Term';
  Fs->put_doc=Fs->display_doc=pdoc;
  Fs->border_doc=DocBorderNew(pdoc);
  Fs->cur_menu=MenuFile("::/System/Help/EdPullDown.DD");
  WinScrollsInit(Fs);
  Raw(OFF);
}

#help_index "DolDoc"

#define RIGHT_INCLUDE	0
#define RIGHT_AINCLUDE	1
#define RIGHT_COPY	2
#define RIGHT_MOVE	3
#define RIGHT_DELETE	4
#define RIGHT_TYPE	5
#define RIGHT_ED	6
#define RIGHT_MOUNT	7
#define RIGHT_PLAIN	8
#define RIGHT_INFILE	9

I64 PopUpTermRight(U8 *header)
{
  I64 i;
  CDoc *doc=DocNew;
  if (header) DocPrint(doc,"%Q",header);	//A file's name
  DocPrint(doc,"\n\n"
	"TXT=%s\nDD =%s\nJIT=%s\nGR =%s"
	"$$CM+LX,1,3 $$$$BT,\"Include           JIT\",LE=RIGHT_INCLUDE$$"
	"$$CM+LX,25,0$$$$BT,\"Adam Include      JIT\",LE=RIGHT_AINCLUDE$$"
	"$$CM+LX,1,3 $$$$BT,\"Copy                 \",LE=RIGHT_COPY$$"
	"$$CM+LX,25,0$$$$BT,\"Move or Rename       \",LE=RIGHT_MOVE$$"
	"$$CM+LX,1,3 $$$$BT,\"Delete               \",LE=RIGHT_DELETE$$"
	"$$CM+LX,25,0$$$$BT,\"Type           TXT;GR\",LE=RIGHT_TYPE$$"
	"$$CM+LX,1,3 $$$$BT,\"DolDoc Edit        DD\",LE=RIGHT_ED$$"
	"$$CM+LX,25,0$$$$BT,\"Mount           ISO.C\",LE=RIGHT_MOUNT$$"
	"$$CM+LX,1,3 $$$$BT,\"Plain Text Edit   TXT\",LE=RIGHT_PLAIN$$"
	"$$CM+LX,25,0$$$$BT,\"Infile             IN\",LE=RIGHT_INFILE$$"
	"$$CM+LX,1,3 $$$$BT,\"Cancel               \",LE=DOCM_CANCEL$$\n",
	FILEMASK_TXT,FILEMASK_DD,FILEMASK_JIT,FILEMASK_GR);
  i=PopUpMenu(doc);
  DocDel(doc);
  return i;
}

I64 EdLeftClickLink(CDoc *doc,CDocEntry *doc_e)
{//Called with doc locked, exit unlocked
  Bool res;
  U8 *st;
  if (st=DocEntryLink(doc,doc_e)) {
    DocUnlock(doc);
    if (doc_e->de_flags&DOCEF_STRANGE && DocLinkMem(st)) {
      PopUpOk("\n This link leads to an address in memory.\n Only the system can make such links.\n\n");
      res=FALSE;
    } else if (doc_e->de_flags & DOCEF_POPUP)
      res=PopUpEd(st);
    else
      res=Ed(st);
    Free(st);
    return res;
  }
}

Bool TermRing0(U8 *what,U8 *st)
{//In a terminal whose lines run in ring 3, what a click would run in ring 0 needs a yes
  U8 *text;
  Bool res;
  if (!Fs->r3_proc) return TRUE;
  text=MStrPrint("%s %s",what,st);
  res=FullRightsAsk(text);
  Free(text);
  return res;
}

I64 TermRightClickLink(CDoc *doc,CDocEntry *doc_e)
{//Called with doc locked, exit unlocked
  Bool send_new_line=FALSE,res=FALSE;
  U8 *st,*st2,*cmd;
  I64 i;
  CEdFileName fn;
  if (st2=DocEntryLink(doc,doc_e)) {
    if (st=DocLinkFile(st2)) {
      DocUnlock(doc);
      if ((i=PopUpTermRight(st))>=0) {
	DocBottom(doc);
	switch (i) {
	  case RIGHT_INCLUDE:
	    if (FileExtDot(st) && !FilesFindMatch(st,FILEMASK_JIT)) {
	      if (!PopUpCancelOk(ST_WARN_ST "Not .HC File\n\n")) {
		send_new_line=TRUE;
		break;
	      }
	    }
	    if (Fs->r3_proc) {	//In a window of its own, in ring 3 too
	      PopUpFile(st,FALSE);
	      send_new_line=TRUE;
	      break;
	    }
	    "#include \"%$$Q\";\n$$PT$$$$FG$$$$BG$$",st;
	    WinZBufUpdate;
	    ExeFile(st,CCF_CMD_LINE);
	    res=TRUE;
	    break;
	  case RIGHT_AINCLUDE:
	    if (FileExtDot(st) && !FilesFindMatch(st,FILEMASK_JIT)) {
	      if (!PopUpCancelOk(ST_WARN_ST "Not .HC File\n\n")) {
		send_new_line=TRUE;
		break;
	      }
	    }
	    if (!TermRing0("Load into the system:",st)) {
	      send_new_line=TRUE;
	      break;
	    }
	    cmd=MStrPrint("#include \"%$$Q\"",st);
	    "Adam(\"%$$Q\" );\n$$PT$$$$FG$$$$BG$$",cmd;
	    Free(cmd);
	    WinZBufUpdate;
	    AdamFile(st,FALSE);
	    res=TRUE;
	    break;
	  case RIGHT_COPY:
	    StrCpy(fn.name,st);
	    if (DocForm(&fn)) {
	      res=ToBool(Copy(st,fn.name));
	    } else
	      send_new_line=TRUE;
	    break;
	  case RIGHT_MOVE:
	    StrCpy(fn.name,st);
	    if (DocForm(&fn))
	      res=Move(st,fn.name);
	    else
	      send_new_line=TRUE;
	    break;
	  case RIGHT_DELETE:
	    res=ToBool(Del(st));
	    break;
	  case RIGHT_TYPE:
	    res=Type(st);
	    break;
	  case RIGHT_ED:
	    if (FileExtDot(st) && !FilesFindMatch(st,FILEMASK_DD)) {
	      if (!PopUpCancelOk(ST_WARN_ST "Not DolDoc File\n\n")) {
		send_new_line=TRUE;
		break;
	      }
	    }
	    "Ed(\"%$$Q\");\n$$PT$$$$FG$$$$BG$$",st;
	    res=Ed(st);
	    break;
	  case RIGHT_MOUNT:
	    if (FileExtDot(st) && !FilesFindMatch(st,"*.ISO.C")) {
	      if (!PopUpCancelOk(ST_WARN_ST "Not .ISO.C File\n\n")) {
		send_new_line=TRUE;
		break;
	      }
	    }
	    "MountFile(\"%$$Q\");\n$$PT$$$$FG$$$$BG$$",st;
	    WinZBufUpdate;
	    MountFile(st);
	    res=TRUE;
	    break;
	  case RIGHT_PLAIN:
	    "Plain(\"%$$Q\");\n$$PT$$$$FG$$$$BG$$",st;
	    res=Plain(st);
	    break;
	  case RIGHT_INFILE:
	    if (FileExtDot(st) && !FilesFindMatch(st,"*.IN*")) {
	      if (!PopUpCancelOk(ST_WARN_ST "Not .IN File\n\n")) {
		send_new_line=TRUE;
		break;
	      }
	    }
	    if (!TermRing0("Type what is in",st)) {
	      send_new_line=TRUE;
	      break;
	    }
	    "InFile(\"%$$Q\");\n$$PT$$$$FG$$$$BG$$",st;
	    WinZBufUpdate;
	    InFile(st);
	    res=TRUE;
	    break;
	}
      } else
	send_new_line=TRUE;
      Free(st);
    } else
      send_new_line=TRUE;
    Free(st2);
  } else
    send_new_line=TRUE;
  DocBottom(doc);
  "$$PT$$$$FG$$$$BG$$";
  if (send_new_line)
    '\n';
  return res;
}

#help_index "Windows"
public U0 Console()
{//Messages and console: a terminal of its own that shows what drivers and services report,
//as it happens. Opens it, or brings it to the front. Start > System > Messages.
  U8 *look;
  if (ConValid)
    WinFrameRestore(con_task);
  else {
    if (!AcctMay("The console, a command line with full rights")) return;
    look=WinNewLook;
    con_pos=0;		//Show everything the log still has
    con_task=User("WinBorder(ON);WinSize(3,76,8,48);%s"
	  "WinTitle(\"Console\");DocClear;\n",look);
    con_num=con_task->task_num;
    con_asked=0;
    Free(look);
  }
}

CTask *con_opens=NULL;	//Opens it, and may be asking for an administrator
I64 con_opens_num=0;
U0 ConsoleOpen(I64)
{
  Console;
}

U0 CtrlAltL(I64)
{//Show the console, or hide it when it's in front. The task that reads the keyboard is in here: if it asked for a password
//itself, no key would ever reach the question, or anything else. So another one does
  if (ConValid && sys_focus_task==con_task && !WinFrameMinimised(con_task))
    WinFrameClick(con_task,WFH_MIN);
  else if (!acct_on || ConValid)
    Console;
  else if (!TaskValidate(con_opens) || con_opens->task_num!=con_opens_num) {
    con_opens=Spawn(&ConsoleOpen,NULL,"Console Opens");
    con_opens_num=con_opens->task_num;
  }
}
CtrlAltCBSet('L',&CtrlAltL,"Cmd /Messages and Console");

#define TERM_FULL	"Calico C Shell with full rights"
U0 TermFullLook()
{//A shell in ring 0 never looks like the usual one: another title, black on yellow
  Fs->title_src=TTS_LOCKED_CONST;
  StrCpy(Fs->task_title,TERM_FULL);
  Fs->text_attr=YELLOW<<4|BLACK;
  DocClear;
  "$$RED$$This command line has full rights.$$FG$$ What you type here can change and delete everything.\n"
	"For everyday work there is Start > Development > Calico C Shell.\n";
}

public U0 TermFullNew()
{//In a new window: ask, then be a terminal with full rights, or close. See TermFull
  if (!FullRightsAsk(TERM_FULL)) Exit;
  TermFullLook;
}

public U0 TermFull()
{//A new terminal whose lines run in ring 0, for what the usual one can't do. It asks first.
//Also Start > System > C Shell with full rights, and <CTRL-ALT-SHIFT-T>.
  U8 *look=WinNewLook;
  User("WinBorder(ON);WinSize(15,71,4,47);%sWinTitle(\"" TERM_FULL "\");DocClear;TermFullNew;\n",look);
  Free(look);
}

public U0 TermStart()
{//The last thing in a new terminal window: from here on its lines run in ring 3, behind walls, until it
//closes. Where ring 3 isn't running, as in safe mode, this returns, and the command line in ring 0 follows.
  CHashFun *f=HashFind("R3Terminal",adam_task->hash_table,HTT_FUN);
  Bool (*fp)();
  if (f && (fp=f->exe_addr) && (*fp)()) return;	//The person said yes to full rights
  if (!AcctMay(TERM_FULL)) Exit;
  TermFullLook;
  "Programs can't run behind walls since this start of the computer, so this is the only kind there is.\n";
}

U0 CtrlAltTerm(I64 sc)
{//A window with the same look and title as Start > Development > Calico C Shell. Before this file is loaded,
//the kernel's plain one answers the key.
//With Shift: the one with full rights.
  U8 *look;
  if (sc&SCF_SHIFT) {
    TermFull;
    return;
  }
  look=WinNewLook;
  User("WinBorder(ON);WinSize(15,71,4,47);%sWinTitle(\"Calico C Shell\");DocClear;"
	"Type(\"::/System/Help/Start.DD\");Dir;TermStart;\n",look);
  Free(look);
}
CtrlAltCBSet('T',&CtrlAltTerm,"Cmd /Calico C Shell","Cmd /Calico C Shell with full rights");
