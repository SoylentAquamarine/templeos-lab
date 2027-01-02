//Macro.HC - what a document from elsewhere starts when somebody clicks in it. In Host.HC
//Folders, pages, reports and the system's windows are opened as always: they only show something. A program of
//the system that runs in ring 3 starts there. All else is compiled as a program of its own and runs in ring 3.
//What needs more than that is asked about, with its whole text: FullRightsText, Adam/DolDoc/DocPopUp.HC.

#define R3M_SHOW	"Dir\0Type\0Find\0F\0FD\0KeyMap\0CPURep\0" R3T_REPS R3T_LOGS
#define R3M_OPEN	"Cd\0Ed\0Plain\0Guide\0View\0ViewOnly\0DocTop\0DocBottom\0DocClear\0DocMax\0Settings\0Files\0Explorer\0FileMgr\0Hardware\0TaskMgr\0Console\0"
#define R3M_MAX		16
#define R3M_DIR		"~/Ring3/Macro"

Bool R3MacroProg(U8 *name)
{//A program that runs behind walls anyway. Not one of the system's that runs in ring 0 without a word
  U8 *st=ExtDft(name,"HC.Z");
  Bool res=ProgWalled(st) || !ProgSystem(st);
  res=res && FileFind(st,,FUF_Z_OR_NOT_Z|FUF_JUST_FILES);
  Free(st);
  return res;
}

Bool R3MacroInclude(U8 *text)
{//#include "name" and nothing else, as the personal menu starts games: the program in a window of its own
  U8 *st=text,*name,*st2;
  Bool res=FALSE;
  while (Bt(char_bmp_white_space,*st)) st++;
  if (StrNCmp(st,"#include",8)) return FALSE;
  for (st+=8;*st==CH_SPACE;st++);
  if (*st!='"' || !(name=R3SaidText(&st))) return FALSE;
  while (*st && (Bt(char_bmp_white_space,*st) || *st==';')) st++;
  if (!*st && R3MacroProg(name)) {
    st2=ExtDft(name,"HC.Z");
    PopUpFile(st2,FALSE);
    Free(st2);
    res=TRUE;
  }
  Free(name);
  return res;
}

Bool R3MacroOpen(U8 *text)
{//Nothing in it but commands that only show something: carry them out. FALSE: it is something else, and nothing was done
  CR3Said *c=CAlloc(R3M_MAX*sizeof(CR3Said));
  CR3Win *w;
  U8 *st=text;
  I64 n=0,i;
  Bool res=TRUE,show=FALSE;
  while (Bt(char_bmp_white_space,*st)) st++;
  if (!*st) res=FALSE;
  while (res && *st) {
    if (n==R3M_MAX) res=FALSE;
    else if (!(st=R3Said(st,&c[n++]))) res=FALSE;
    else if (LstMatch(c[n-1].name,R3M_SHOW,LMF_EXACT)>=0) show=TRUE;
    else if (LstMatch(c[n-1].name,R3M_OPEN,LMF_EXACT)>=0) {
      if (!StrNCmp(c[n-1].name,"View",4)) show=FALSE;	//It waits already
    } else if (StrCmp(c[n-1].name,"R3App") || !R3SaidOk(&c[n-1],1,1) || !R3MacroProg(c[n-1].arg[0])) res=FALSE;
  }
  if (res) {
    w=CAlloc(sizeof(CR3Win));
    w->shell=TRUE;
    w->cwd=DirCur;
    w->files=FileNameAbs("~/Ring3/Files/CommandLine");
    try {
      for (i=0;i<n && res;i++)
	if (!StrCmp(c[i].name,"Cd") && !c[i].n) R3TermCd(w,"~");
	else if (!(res=R3TermOne(w,&c[i],FALSE)) && i) {
	  "$$RED$$%s can't be used like this.$$FG$$\n",c[i].name;	//The others were carried out
	  show=res=TRUE;
	  i=n;
	}
      if (res && show) ViewOnly;
    } catch {
      R3Caught;
      "$$RED$$It didn't work: %c$$FG$$\n",Fs->except_ch;
    }
    Free(w->cwd);
    Free(w->files);
    Free(w);
  }
  R3SaidFree(c,n);
  Free(c);
  return res;
}

public Bool R3Macro(U8 *text)
{//In a new window: what a document wants to run there. TRUE: it can't work behind walls, and the person wants it to
//run with full rights. Then whoever called starts it that way
  I64 *on=FMKernelFun("r3_cpus"),res;
  U8 *name;
  Bool ran=FALSE;
  if (R3MacroInclude(text) || R3MacroOpen(text)) return FALSE;
  if (!on || !*on) "$$RED$$Programs can't run behind walls since this start of the computer.$$FG$$\n";
  else {
    R3DirMk("~/Ring3");
    R3DirMk(R3M_DIR);
    name=MStrPrint(R3M_DIR "/%X.HC",Fs);
    try {
      if (FileWrite(name,text,StrLen(text))) res=R3App(name,,,,,&ran);
    } catch
      R3Caught;
    R3DelSafe(name);
    Free(name);
    if (ran && res!=R3_NOT_THERE) {
      "\n$$BLUE$$It has ended. Esc closes this window.$$FG$$\n";
      ViewOnly;
      return FALSE;
    }
    "It can't run behind walls.\n";
  }
  return FullRightsText("Run this from a document",text);
}
