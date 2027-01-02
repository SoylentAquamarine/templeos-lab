//Term.HC - what a person types at a command line in ring 3, before it is compiled. In Host.HC
//Some commands are the system's work: windows, reports, folders, the Recycle Bin. R3TermDo reads the line
//itself and carries them out, if the line has nothing but such commands with plain text in quotes. Nothing
//of it is compiled. A program has no call that leads here: only a line from the keyboard (or given to R3Shell)
//does. Whatever changes a file the person typed by name, or is asked about, with the whole path.

U8 *R3TermLine(CR3Win *w,Bool more)
{//Ask for a line, as the command line in ring 0 does (CmdLinePmt). Shift-Esc closes the window
//more: the line before isn't finished
  U8 *pmt,*line;
  if (more) pmt=StrNew("$$BLUE$$ and on>$$FG$$");
  else pmt=MStrPrint("%Q>",w->cwd);
  LBts(&Fs->task_flags,TASKf_CMD_LINE_PMT);
  try
    line=GetStr(pmt,,GSF_SHIFT_ESC_EXIT);
  catch {//Ctrl-Alt-C: it goes on to R3Here, and the loop starts again
    LBtr(&Fs->task_flags,TASKf_CMD_LINE_PMT);
    Free(pmt);
  }
  LBtr(&Fs->task_flags,TASKf_CMD_LINE_PMT);
  Free(pmt);
  return line;
}

Bool R3Letter(I64 ch)
{//In a name
  return 'A'<=ch<='Z' || 'a'<=ch<='z' || '0'<=ch<='9' || ch=='_';
}

Bool R3TermOpen(U8 *line)
{//Does this go on in the next line? An open bracket or comment, a function's first line without its {, and
//words that something has to follow
  U8 *code=MAlloc(StrLen(line)+1),*d=code,*st=line,*s,first[16];
  I64 depth=0,i=0,quote;
  Bool res=FALSE,pre;
  while (*st==CH_SPACE || *st=='\t') st++;
  pre=*st=='#';
  while (*st && !res) {
    if (*st=='/' && st[1]=='/') {
      while (*st && *st!='\n') st++;
    } else if (*st=='/' && st[1]=='*') {
      for (st+=2;*st && (*st!='*' || st[1]!='/');) st++;
      if (*st) st+=2;
      else res=TRUE;
    } else if (*st=='"' || *st=='\'') {//Without what is in it
      quote=*st++;
      while (*st && *st!=quote && *st!='\n') {
	if (*st=='\\' && st[1]) st++;
	st++;
      }
      if (*st==quote) st++;
      *d++='"';
    } else {
      if (*st=='{' || *st=='(' || *st=='[') depth++;
      if (*st=='}' || *st==')' || *st==']') depth--;
      *d++=*st++;
    }
  }
  while (d>code && Bt(char_bmp_white_space,d[-1])) d--;
  *d=0;
  if (pre) {//One line, unless it says otherwise
    if (!StrOcc(code,'\n')) res=d>code && d[-1]=='\\';
    else res=depth>0;
  } else if (depth>0) res=TRUE;
  else if (!res && d>code) {
    for (s=code;Bt(char_bmp_white_space,*s);s++);
    for (;R3Letter(*s) && i<15;s++) first[i++]=*s;
    first[i]=0;
    if (StrOcc(",=+-*/|&^<>%",d[-1]) && (d==code+1 || StrCmp(d-2,"++") && StrCmp(d-2,"--"))) res=TRUE;	//1+
    else if (d[-1]==')') {
      if (LstMatch(first,"if\0for\0while\0switch\0",LMF_EXACT)>=0) res=TRUE;
      else if (i && (*s==CH_SPACE || *s=='*') && LstMatch(first,"return\0goto\0do\0else\0throw\0",LMF_EXACT)<0) {
	while (*s==CH_SPACE || *s=='*') s++;	//I64 Twice(I64 n): two names, then a parenthesis
	while (R3Letter(*s) || *s==CH_SPACE || *s=='*') s++;
	res=*s=='(' && Bt(char_bmp_alpha_numeric,s[-1]) && !StrFirstOcc(code,";}");
      }
    } else if (d[-1]=='}') {
      if (!StrCmp(first,"do")) res=TRUE;
      else if (!StrCmp(first,"try")) res=!StrFind("catch",code);
    } else {
      for (s=d;s>code && R3Letter(s[-1]);s--);
      if (LstMatch(s,"else\0do\0try\0catch\0",LMF_EXACT)>=0) res=TRUE;
    }
  }
  Free(code);
  return res;
}

//================================ Files and folders

U0 R3TermNo(U8 *why)
{
  "$$RED$$%s$$FG$$\n",why;
}

#define R3T_NOT_HERE	"That isn't a file or folder you can use here."
#define R3T_SYSTEM	"Nothing can be changed there from here: it belongs to the system, or things in it run by themselves." \
	" A terminal with full rights can: TermFull;"

U8 *R3TermPath(CR3Win *w,U8 *name)
{//What a typed name means, whole. NULL: it isn't for here, and that was said. Free it
  U8 *res;
  if (StrLen(name)<=R3F_NAME_MAX && (res=R3ShellAbs(w,StrNew(name)))) return res;
  R3TermNo(R3T_NOT_HERE);
  return NULL;
}

Bool R3TermMay(CR3Win *w,U8 *path)
{
  if (R3ShellMay(w,path)) return TRUE;
  R3TermNo(R3T_SYSTEM);
  return FALSE;
}

Bool R3Secret(CDirEntry *de)
{//Is there something with keys or passwords in this list of files and folders?
  for (;de;de=de->next) {
    if (!StrICmp(de->name,"etc") || !StrICmp(de->name,"ssh") || !StrNICmp(de->name,"Keys.",5)) return TRUE;
    if (de->attr&RS_ATTR_DIR && R3Secret(de->sub)) return TRUE;
  }
  return FALSE;
}

I64 R3TreeCount(CDirEntry *de)
{//How many files
  I64 n=0;
  for (;de;de=de->next)
    if (de->attr&RS_ATTR_DIR) n+=R3TreeCount(de->sub);
    else n++;
  return n;
}

CDirEntry *R3TermTree(U8 *dir)
{//Everything in a folder, with what is in the folders in it
  U8 *mask=R3Join(dir,"*");
  CDirEntry *res=FilesFind(mask,FUF_RECURSE),*de,**link=&res;
  Free(mask);
  while (de=*link)
    if (*de->name=='.') {
      *link=de->next;
      DirEntryDel(de);
    } else
      link=&de->next;
  return res;
}

CDirEntry *R3TermFiles(CR3Win *w,U8 *name,I64 flags=0)
{//What fits Music/*.TXT, without what nobody may see here. An empty list: nothing, and that was said if the
//folder can't be used. With flags: for FilesFind
  U8 *dir=StrNew(name),*mask,*path,*st=StrLastOcc(dir,"/"),*whole;
  CDirEntry *res=NULL,*de,**link=&res;
  if (st) {
    mask=StrNew(st+1);
    st[1]=0;
  } else {
    mask=StrNew(dir);
    *dir=0;
  }
  if (!*mask) {
    Free(mask);
    mask=StrNew("*");
  }
  if (!*dir) {
    Free(dir);
    dir=StrNew(".");
  }
  if (path=R3TermPath(w,dir)) {
    whole=R3Join(path,mask);
    res=FilesFind(whole,flags);
    Free(whole);
    while (de=*link) {
      whole=NULL;
      if (*de->name=='.' || !(whole=R3ShellAbs(w,StrNew(de->full_name)))) {
	*link=de->next;
	de->next=NULL;
	DirTreeDel(de);
      } else
	link=&de->next;
      Free(whole);
    }
    Free(path);
  }
  Free(mask);
  Free(dir);
  return res;
}

Bool R3IsDir(U8 *path)
{
  if (StrLen(path)==3) return TRUE;
  return ToBool(FileFind(path,,FUF_JUST_DIRS));
}

Bool R3TermInto(U8 **_to,U8 *from)
{//A folder as the place to put it means: in there, with its own name. FALSE: it is the same one
  U8 *st;
  if (R3IsDir(*_to)) {
    st=R3Join(*_to,StrLastOcc(from,"/")+1);
    Free(*_to);
    *_to=st;
  }
  return StrICmp(*_to,from)!=0;
}

U0 R3TermGoLink(U8 *text,U8 *path)
{//A name that goes to a folder when clicked. Quoted once as a part of the line, and with it as a part of the link
  U8 *cmd=MStrPrint("Cd(\"%$$Q\");Dir;\n",path);
  "$$MA,T=\"%$$Q\",LM=\"%$$Q\"$$",text,cmd;
  Free(cmd);
}

U0 R3TermDir(CR3Win *w,U8 *name,Bool full)
{//What is in a folder, with links: a click on a folder goes there, one on a file opens it
  U8 *path=NULL,*mask,*mask2,*st;
  CDirEntry *list,*de;
  I64 n=0,hidden=0;
  Bool link;
  if (!StrFirstOcc(name,"*?;") && *name && !(path=R3TermPath(w,name))) return;
  if (path && R3IsDir(path)) mask=R3Join(name,"*");
  else if (*name) mask=StrNew(name);
  else mask=StrNew("*");
  list=R3TermFiles(w,mask);
  for (de=list;de;de=de->next) {
    n++;
    if (de->attr&RS_ATTR_HIDDEN && !full) hidden++;
    else {
      link=StrLen(de->full_name)<STR_LEN;
      "%D %T ",de->datetime,de->datetime;
      if (de->attr&RS_ATTR_DIR) {
	"%10s ","";
	if (link) {
	  R3TermGoLink(de->name,de->full_name);
	  "/\n";
	}
	else "$$BLUE$$%Q/$$FG$$\n",de->name;
      } else {
	"%10d ",de->size;
	if (link) "$$LK,\"%$$Q\",A=\"FI:%$$Q\"$$\n",de->name,de->full_name;
	else "%Q\n",de->name;
      }
    }
  }
  if (!n) "Nothing there.\n";
  if (hidden) "%d hidden. Dir(\"*\",TRUE); shows them.\n",hidden;
  if (!*name) path=StrNew(w->cwd);
  if (path && R3IsDir(path) && 3<StrLen(path)<STR_LEN) {
    st=R3DirOf(path);
    mask2=MStrPrint("Up to %s",st);
    R3TermGoLink(mask2,st);
    '\n';
    Free(mask2);
    Free(st);
  }
  DirTreeDel(list);
  Free(mask);
  Free(path);
}

U0 R3TermCd(CR3Win *w,U8 *name)
{
  U8 *path=R3TermPath(w,name);
  if (path) {
    if (R3IsDir(path)) {
      Free(w->cwd);
      w->cwd=StrNew(path);
      R3CdSafe(path);
    } else
      R3TermNo("There is no such folder.");
  }
  Free(path);
}

U0 R3TermDel(CR3Win *w,U8 *name,Bool tree,Bool good)
{//Del("a.TXT"); Del("*.TXT"); DelTree("Old"); into the Recycle Bin. With Good at the end: for good
  U8 *path=NULL,*what,*how;
  CDirEntry *list=NULL,*de;
  I64 n,done=0;
  Bool many=StrFirstOcc(name,"*?;")!=NULL,may=TRUE;
  if (many && tree) {
    R3TermNo("Give the name of one folder.");
    return;
  }
  if (many) {
    list=R3TermFiles(w,name,FUF_JUST_FILES);
    if (!list) {
      R3TermNo("There is no such file.");
      return;
    }
    for (de=list;de && may;de=de->next) may=R3TermMay(w,de->full_name);
    path=StrNew(list->full_name);
  } else if (!(path=R3TermPath(w,name))) return;
  else if (!R3IsDir(path) && !FileFind(path,,FUF_Z_OR_NOT_Z)) {
    R3TermNo("There is no such file or folder.");
    may=FALSE;
  } else if (tree!=R3IsDir(path)) {
    R3TermNo("Check the name. Del is for a file, DelTree for a folder with everything in it.");
    may=FALSE;
  } else {
    may=R3TermMay(w,path);
    if (may && tree && !R3FolderOk(path)) {
      R3TermNo(R3T_SYSTEM);
      may=FALSE;
    }
    if (tree) list=R3TermTree(path);
    else {
      list=CAlloc(sizeof(CDirEntry));	//A list of one. With its .Z, if it has one
      if (!FileFind(path,list,FUF_Z_OR_NOT_Z|FUF_JUST_FILES)) may=FALSE;
    }
  }
  if (may) {
    n=R3TreeCount(list);
    if (good) how="delete for good";
    else if (BinDrive(*path)) how="move to the Recycle Bin";
    else {
      how="delete for good (this drive has no Recycle Bin)";
      good=TRUE;
    }
    if (tree) what=MStrPrint("%s this folder with %d files in it",how,n);
    else if (many) what=MStrPrint("%s %d files that fit %s. The first is",how,n,name);
    else what=StrNew(how);
    if (!R3ShellAsk(what,path,NULL)) "Not done.\n";
    else if (tree) {
      if (good) {
	DelTree(path);
	if (!FileFind(path,,FUF_JUST_DIRS)) "Deleted.\n";
	else R3TermNo("Not everything could be deleted.");
      } else if (BinThrow(path)==BIN_OK)
	"The folder is in the Recycle Bin.\n";
      else
	R3TermNo("The Recycle Bin can't take it. DelTreeGood deletes for good.");
    } else {
      for (de=list;de;de=de->next)
	if (good) done+=Del(de->full_name,FALSE,FALSE,FALSE)>0;
	else done+=BinThrow(de->full_name)==BIN_OK;
      if (good) "%d of %d deleted.\n",done,n;
      else {
	"%d of %d in the Recycle Bin. You can put them back there.\n",done,n;
	if (done<n) R3TermNo("It couldn't take the rest. DelGood deletes for good.");
      }
    }
    Free(what);
  }
  DirTreeDel(list);
  Free(path);
}

U0 R3TermDirMk(CR3Win *w,U8 *name)
{
  U8 *path=R3TermPath(w,name),*dir;
  if (path) {
    dir=R3DirOf(path);
    if (StrLen(path)==3 || FileFind(path)) R3TermNo("That is there already.");
    else if (!R3IsDir(dir)) R3TermNo("The folder it should be in isn't there.");
    else if (R3TermMay(w,path)) {
      R3DirMk(path);
      if (R3IsDir(path)) "Made: %Q\n",path;
      else R3TermNo("It didn't work. Is the disk full, or can it only be read?");
    }
    Free(dir);
  }
  Free(path);
}

Bool R3TermRename(CR3Win *w,U8 *from,U8 *to,Bool always)
{//A new name or place, for a file or a folder. Not always: only for a folder, else FALSE and nothing is said
  U8 *src,*dst=NULL;
  Bool dir;
  if (!always && StrFirstOcc(from,"*?;")) return FALSE;
  if (!(src=R3TermPath(w,from))) return TRUE;
  dir=R3IsDir(src);
  if (!dir && !always) {
    Free(src);
    return FALSE;
  }
  if (!FileFind(src)) R3TermNo("There is no such file or folder.");
  else if (dst=R3TermPath(w,to)) {
    if (!StrCmp(src,dst) || StrICmp(src,dst) && !R3TermInto(&dst,src)) R3TermNo("It is there already.");
    else if (StrICmp(src,dst) && FileFind(dst,,FUF_Z_OR_NOT_Z)) R3TermNo("There is something with that name already.");
    else if (dir && !R3FolderOk(src)) R3TermNo(R3T_SYSTEM);
    else if (R3TermMay(w,src) && R3TermMay(w,dst)) {
      if (!R3ShellAsk("move or rename",src,dst)) "Not done.\n";
      else if (FMTransfer(src,dst,TRUE)) "Done.\n";
      else R3TermNo("It didn't work.");
    }
  }
  Free(dst);
  Free(src);
  return TRUE;
}

Bool R3TermCopy(CR3Win *w,U8 *from,U8 *to,Bool tree,Bool move=FALSE)
{//A whole folder, or the files that fit *.TXT, after one question. FALSE: a single file, for the program
  U8 *src=NULL,*dst=NULL,*what,*st;
  CDirEntry *list=NULL,*de;
  I64 n,done=0;
  Bool many=StrFirstOcc(from,"*?;")!=NULL,may=TRUE;
  if (!many) {
    if (!(src=R3TermPath(w,from))) return TRUE;
    if (!R3IsDir(src) && !tree) {
      Free(src);
      return FALSE;
    }
    if (!tree || !R3IsDir(src) || StrLen(src)==3) {
      if (tree) R3TermNo("Give the name of a folder.");
      else R3TermNo("That is a folder. CopyTree(\"from\",\"to\"); copies one.");
      Free(src);
      return TRUE;
    }
  } else if (tree) {
    R3TermNo("Give the name of one folder.");
    return TRUE;
  }
  if (dst=R3TermPath(w,to)) {
    if (many) {
      list=R3TermFiles(w,from,FUF_JUST_FILES);
      if (!list) R3TermNo("There is no such file.");
      else if (!R3IsDir(dst)) {
	R3TermNo("There is no such folder to put them in.");
	may=FALSE;
      }
      for (de=list;de && may;de=de->next) {
	st=R3Join(dst,de->name);
	may=R3TermMay(w,st);
	Free(st);
	if (may && move) may=R3TermMay(w,de->full_name);
      }
    } else {
      list=R3TermTree(src);
      R3TermInto(&dst,src);
      may=FALSE;
      if (R3Secret(list)) R3TermNo("There are keys or passwords in it. Files can copy it, or a terminal with full rights.");
      else if (FMInside(src,dst) || !StrICmp(src,dst)) R3TermNo("It can't go into itself.");
      else if (FileFind(dst)) R3TermNo("There is something with that name already.");
      else if (R3TermMay(w,dst)) {
	if (R3FolderOk(dst)) may=TRUE;
	else R3TermNo(R3T_SYSTEM);
      }
    }
    if (may && (list || tree)) {
      n=R3TreeCount(list);
      if (tree) what=MStrPrint("copy this folder with %d files in it",n);
      else {
	if (move) st="move";
	else st="copy";
	what=MStrPrint("%s %d files that fit %s (those with the same name are replaced). The first is",st,n,from);
	src=StrNew(list->full_name);
      }
      if (!R3ShellAsk(what,src,dst)) "Not done.\n";
      else if (tree) {
	done=CopyTree(src,dst);
	"%d of %d files copied.\n",done,n;
      } else {
	for (de=list;de;de=de->next) {
	  st=R3Join(dst,de->name);
	  if (StrICmp(st,de->full_name) && Copy(de->full_name,st))
	    if (!move || Del(de->full_name,FALSE,FALSE,FALSE)>0) done++;
	  Free(st);
	}
	"%d of %d done.\n",done,n;
      }
      Free(what);
    }
  }
  DirTreeDel(list);
  Free(dst);
  Free(src);
  return TRUE;
}

U0 R3TermFind(CR3Win *w,U8 *text,U8 *mask,U8 *flags)
{//Files with this text in them, as Find. Never one with keys
  I64 fuf_flags=0,n=0;
  I64 (*find)(U8 *needle_str,U8 *haystack_filename,I64 *_fuf_flags,U8 *replace_text);
  CDirEntry *list,*de;
  if (!*text || !(find=FMKernelFun("FindFile"))) return;
  ScanFlags(&fuf_flags,Define("ST_FILE_UTIL_FLAGS"),"+r+i+f+F+T");
  if (flags) ScanFlags(&fuf_flags,Define("ST_FILE_UTIL_FLAGS"),flags);
  fuf_flags&=FUF_RECURSE|FUF_JUST_FILES|FUF_JUST_TXT|FUF_FLATTEN_TREE|FUF_JUST_SRC|FUF_JUST_DD|FUF_IGNORE|FUF_WHOLE_LABELS|
	FUF_WHOLE_LABELS_BEFORE|FUF_WHOLE_LABELS_AFTER;
  fuf_flags|=FUF_JUST_FILES|FUF_FLATTEN_TREE;
  list=R3TermFiles(w,mask,fuf_flags&FUG_FILES_FIND);
  fuf_flags&=FUF_IGNORE|FUF_WHOLE_LABELS|FUF_WHOLE_LABELS_BEFORE|FUF_WHOLE_LABELS_AFTER;
  for (de=list;de && !Bt(&fuf_flags,FUf_CANCEL);de=de->next) n+=(*find)(text,de->full_name,&fuf_flags,NULL);
  "Found: %d\n",n;
  DirTreeDel(list);
}

//================================ Windows and reports

Bool R3TermWin(CR3Win *w,U8 *title,U8 *cmd,Bool text=FALSE)
{//cmd in a window of its own, in this folder. Only commands from this file, with names as addresses. FALSE: not
//in a test job. The caller frees what is in cmd
  U8 *look;
  if (Unattended("a window of its own")) return FALSE;
  if (text) look=WinNewLook;
  else look=StrNew("WinTallNew;");
  User("WinBorder(ON);WinSize(5,74,5,48);%sWinTitle(\"%$$Q\");DocClear;Cd(\"%$$Q\");%s;Exit;\n",look,title,w->cwd,cmd);
  Free(look);
  return TRUE;
}

Bool R3TermHas(U8 *name)
{//Some are only there when the drivers and the network have started
  CHashFun *f=HashFind(name,adam_task->hash_table,HTT_FUN);
  if (f && !Bt(&f->flags,Cf_EXTERN)) return TRUE;
  if (HashFind(name,adam_task->hash_table,HTT_EXPORT_SYS_SYM)) return TRUE;
  "$$RED$$%s isn't there since this start of the computer.$$FG$$\n",name;
  return FALSE;
}

#define R3T_WINS	"Settings\0Files\0Explorer\0FileMgr\0Hardware\0TaskMgr\0PacketView\0Reboot\0"
#define R3T_OWN		"Develop\0Console\0CmdPrompt\0"	//They open their own
#define R3T_REPS	"MemRep\0TaskRep\0NetRep\0ConnRep\0DrvRep\0DiskRep\0UsbRep\0RpComputer\0RpMemory\0RpUsb\0LogReport\0"
#define R3T_LOGS	"LogShow\0dmesg\0"
#define R3T_PINGS	"NetPing\0Ping\0"
#define R3T_FILES	"Cd\0Dir\0Type\0Ed\0Plain\0Del\0DelGood\0DelTree\0DelTreeGood\0DirMk\0Rename\0Move\0Copy\0CopyTree\0Find\0F\0FD\0"
#define R3T_REST	"TermFull\0Help\0Man\0Guide\0KeyMap\0CPURep\0TraceRoute\0Ssh\0View\0ViewOnly\0DocTop\0DocBottom\0DocClear\0DocMax\0R3App\0"
#define R3T_ALL		R3T_WINS R3T_OWN R3T_REPS R3T_LOGS R3T_PINGS R3T_FILES R3T_REST

Bool R3TermName(U8 *name)
{//Is it one that the system carries out? For the completion window too
  return LstMatch(name,R3T_ALL,LMF_EXACT)>=0;
}
ac_shell_name=&R3TermName;

class CR3Said
{//One command of a typed line
  U8	name[32];
  I64	n;
  U8	*arg[3];
  Bool	plain[3];	//A number or TRUE, not text in quotes
};

U0 R3SaidFree(CR3Said *c,I64 n)
{
  I64 i,j;
  for (i=0;i<n;i++)
    for (j=0;j<c[i].n;j++) Free(c[i].arg[j]);
}

U8 *R3SaidText(U8 **_st)
{//The text in quotes at *_st, read as the compiler does it: \d and two $$ are one $$. NULL: with something in it
//that only the compiler should read
  U8 *st=*_st+1,*res=MAlloc(StrLen(st)+1),*d=res;
  while (*st && *st!='"') {
    if (*st=='\\') {
      st++;
      if (*st=='d') *d++='$$';
      else if (*st=='\\' || *st=='"') *d++=*st;
      else {
	Free(res);
	return NULL;
      }
    } else {
      if (*st=='$$' && st[1]=='$$') st++;
      *d++=*st;
    }
    st++;
  }
  *d=0;
  if (*st!='"') {
    Free(res);
    return NULL;
  }
  *_st=st+1;
  return res;
}

U8 *R3Said(U8 *st,CR3Said *c)
{//Name; or Name("text",TRUE); at st. What is behind it, or NULL if it is anything else
  U8 *d,*s;
  I64 i=0;
  while (R3Letter(*st) && i<31) c->name[i++]=*st++;
  c->name[i]=0;
  while (*st==CH_SPACE) st++;
  if (*st=='(') {
    do {
      st++;
      while (*st==CH_SPACE) st++;
      if (*st==')' && !c->n) break;
      if (c->n==3) return NULL;
      if (*st=='"') {
	if (!(c->arg[c->n]=R3SaidText(&st))) return NULL;
      } else {
	for (s=st;R3Letter(*s);s++);
	if (s==st) return NULL;
	d=c->arg[c->n]=CAlloc(s-st+1);
	MemCpy(d,st,s-st);
	st=s;
	if (!StrCmp(d,"TRUE") || !StrCmp(d,"ON")) StrCpy(d,"1");
	if (!StrCmp(d,"FALSE") || !StrCmp(d,"OFF")) StrCpy(d,"0");
	c->plain[c->n]=TRUE;
	if (!('0'<=*d<='9')) {
	  c->n++;
	  return NULL;
	}
      }
      c->n++;
      while (*st==CH_SPACE) st++;
    } while (*st==',');
    if (*st++!=')') return NULL;
    while (*st==CH_SPACE) st++;
  }
  if (*st++!=';') return NULL;
  while (Bt(char_bmp_white_space,*st) || *st==';') st++;
  return st;
}

Bool R3SaidOk(CR3Said *c,I64 min,I64 max)
{//So many texts, and no numbers
  I64 i;
  if (!(min<=c->n<=max)) return FALSE;
  for (i=0;i<c->n;i++)
    if (c->plain[i]) return FALSE;
  return TRUE;
}

Bool R3TermOne(CR3Win *w,CR3Said *c,Bool alone)
{//Carry one out. FALSE: it is for the program after all, and nothing was done. That may only be so if it is alone
  U0 (*f0)();
  U0 (*f1)(U8 *a);
  I64 (*f2)(U8 *a,I64 n);
  U8 *st="",*path,*cmd,*name=c->name;
  if (c->n && !c->plain[0]) st=c->arg[0];
  if (LstMatch(name,R3T_WINS,LMF_EXACT)>=0) {
    if (c->n) return FALSE;
    if (!StrCmp(name,"Files")) name="Explorer";
    if (R3TermHas(name)) R3TermWin(w,c->name,name);
    return TRUE;
  }
  if (LstMatch(name,R3T_OWN R3T_REPS,LMF_EXACT)>=0) {
    if (c->n) return FALSE;
    if (LstMatch(name,R3T_OWN,LMF_EXACT)>=0 && Unattended("a window of its own")) return TRUE;
    if (R3TermHas(name) && (f0=FMKernelFun(name))) (*f0)();
    return TRUE;
  }
  if (LstMatch(name,R3T_LOGS,LMF_EXACT)>=0) {
    if (!R3SaidOk(c,0,1)) return FALSE;
    if (R3TermHas(name) && (f1=FMKernelFun(name))) (*f1)(st);
    return TRUE;
  }
  if (LstMatch(name,R3T_PINGS,LMF_EXACT)>=0) {
    if (!R3SaidOk(c,1,1)) return FALSE;
    if (R3TermHas(name) && (f2=FMKernelFun(name))) (*f2)(st,4);
    return TRUE;
  }
  switch [LstMatch(name,R3T_FILES,LMF_EXACT)+1] {
    case 0: break;
    case 1:	//Cd
      if (alone || !R3SaidOk(c,1,1)) return FALSE;	//Alone it has an answer
      R3TermCd(w,st);
      return TRUE;
    case 2:	//Dir
      if (c->n>2 || c->n && c->plain[0] || c->n==2 && !c->plain[1]) return FALSE;
      if (!StrCmp(st,"*")) st="";
      R3TermDir(w,st,c->n==2 && *c->arg[1]!='0');
      return TRUE;
    case 3:	//Type. Documents and pictures are the system's, text is the program's
      if (!R3SaidOk(c,1,1)) return FALSE;
      if (alone && !StrIMatch(".DD",st) && !StrIMatch(".GR",st) && !StrIMatch(".BMP",st)) return FALSE;
      if (path=R3TermPath(w,st)) {
	if (FileFind(path,,FUF_Z_OR_NOT_Z|FUF_JUST_FILES)) Type(path);
	else R3TermNo("There is no such file.");
      }
      Free(path);
      return TRUE;
    case 4:	//Ed
    case 5:	//Plain
      if (!R3SaidOk(c,1,1)) return FALSE;
      if (path=R3TermPath(w,st)) {
	st=AStrNew(path);
	cmd=MStrPrint("%s(0x%X);Free(0x%X)",name,st,st);
	if (!R3TermWin(w,path,cmd,TRUE)) Free(st);
	Free(cmd);
      }
      Free(path);
      return TRUE;
    case 6:	//Del
    case 7:	//DelGood
      if (!R3SaidOk(c,1,1)) return FALSE;
      R3TermDel(w,st,FALSE,name[3]=='G');
      return TRUE;
    case 8:	//DelTree
    case 9:	//DelTreeGood
      if (!R3SaidOk(c,1,1)) return FALSE;
      R3TermDel(w,st,TRUE,name[7]=='G');
      return TRUE;
    case 10:	//DirMk
      if (!R3SaidOk(c,1,1)) return FALSE;
      R3TermDirMk(w,st);
      return TRUE;
    case 11:	//Rename
      if (!R3SaidOk(c,2,2)) return FALSE;
      return R3TermRename(w,st,c->arg[1],TRUE);
    case 12:	//Move. A single file is the program's
      if (!R3SaidOk(c,2,2)) return FALSE;
      if (StrFirstOcc(st,"*?;")) return R3TermCopy(w,st,c->arg[1],FALSE,TRUE);
      return R3TermRename(w,st,c->arg[1],!alone);
    case 13:	//Copy. The same
      if (!R3SaidOk(c,1,2)) return FALSE;
      cmd=".";
      if (c->n==2) cmd=c->arg[1];
      if (R3TermCopy(w,st,cmd,FALSE)) return TRUE;
      if (!alone) R3TermNo("Copy has to be alone on its line.");
      return !alone;
    case 14:	//CopyTree
      if (!R3SaidOk(c,2,2)) return FALSE;
      return R3TermCopy(w,st,c->arg[1],TRUE);
    case 15:	//Find
      if (!R3SaidOk(c,1,3)) return FALSE;
      path="*";
      cmd=NULL;
      if (c->n>1) path=c->arg[1];
      if (c->n>2) cmd=c->arg[2];
      R3TermFind(w,st,path,cmd);
      return TRUE;
    case 16:	//F: on the whole drive
    case 17:	//FD: from this folder on
      if (!R3SaidOk(c,1,2)) return FALSE;
      path="/*";
      if (name[1]) path="*";
      cmd=NULL;
      if (c->n>1) cmd=c->arg[1];
      R3TermFind(w,st,path,cmd);
      return TRUE;
  }
  switch [LstMatch(name,R3T_REST,LMF_EXACT)+1] {
    case 0: break;
    case 1:	//TermFull
      if (c->n) return FALSE;
      if (!Unattended("a terminal with full rights")) TermFull;
      return TRUE;
    case 2:	//Help
    case 3:	//Man
      return FALSE;	//R3HelpLine does them
    case 4:	//Guide
      if (!R3SaidOk(c,1,1)) return FALSE;
      if (Unattended("a page to read")) return TRUE;
      for (path=st;R3Letter(*path);path++);
      if (*path || !*st || !R3TermHas(name) || !(f1=FMKernelFun(name))) R3TermNo("There is no such page.");
      else (*f1)(st);
      return TRUE;
    case 5:	//KeyMap
      if (c->n) return FALSE;
      if (f1=FMKernelFun(name)) (*f1)(NULL);
      return TRUE;
    case 6:	//CPURep
      if (c->n>1 || c->n && !c->plain[0]) return FALSE;
      if (f1=FMKernelFun(name)) (*f1)(c->n && *c->arg[0]!='0');
      return TRUE;
    case 7:	//TraceRoute
      if (!R3SaidOk(c,1,1)) return FALSE;
      if (R3TermHas(name) && (f1=FMKernelFun(name))) (*f1)(st);
      return TRUE;
    case 8:	//Ssh
      if (!R3SaidOk(c,1,1)) return FALSE;
      if (R3TermHas(name)) {
	path=AStrNew(st);
	cmd=MStrPrint("Ssh(0x%X);Free(0x%X)",path,path);
	if (!R3TermWin(w,st,cmd,TRUE)) Free(path);
	Free(cmd);
      }
      return TRUE;
    case 9:	//View
    case 10:	//ViewOnly
      if (c->n) return FALSE;
      ViewOnly;
      return TRUE;
    case 11: DocTop; return TRUE;
    case 12: DocBottom; return TRUE;
    case 13:	//DocClear
      if (alone) return FALSE;
      DocClear;
      return TRUE;
    case 14: DocMax; return TRUE;
    case 15:	//R3App: a program in a window of its own, as F5 does it
      if (!R3SaidOk(c,1,1)) return FALSE;
      if (path=R3TermPath(w,st)) {
	if (FileFind(path,,FUF_Z_OR_NOT_Z|FUF_JUST_FILES)) PopUpFile(path,FALSE);
	else R3TermNo("There is no such file.");
      }
      Free(path);
      return TRUE;
  }
  return FALSE;
}

Bool R3TermDo(CR3Win *w,U8 *line)
{//A typed line with nothing in it but commands for the system: carry them out. FALSE: compile it
  CR3Said *c=CAlloc(8*sizeof(CR3Said));
  U8 *st=line;
  I64 n=0,i;
  Bool res=TRUE,own;
  while (Bt(char_bmp_white_space,*st)) st++;
  if (!*st) res=FALSE;
  while (res && *st) {
    if (n==8) res=FALSE;
    else {
      st=R3Said(st,&c[n++]);
      if (!st || !R3TermName(c[n-1].name)) res=FALSE;
      else if (ShellName(Fs,c[n-1].name,&own) && own) res=FALSE;	//The person made one
    }
  }
  if (res)
    try
      for (i=0;i<n && res;i++) {
	res=R3TermOne(w,&c[i],n==1);
	if (!res && n>1) {
	  "$$RED$$%s has to be alone on its line, like this.$$FG$$\n",c[i].name;
	  res=TRUE;
	  i=n;
	}
      }
    catch {
      R3Caught;		//Not Ctrl-Alt-C: that ends the line in R3Line
      if (Fs->except_ch!='Break') "$$RED$$It didn't work: %c$$FG$$\n",Fs->except_ch;
      else {
	R3SaidFree(c,n);
	Free(c);
      }
    }
  R3SaidFree(c,n);
  Free(c);
  return res;
}

Bool R3TermHint(U8 *line)
{//A line that couldn't be used: is there something in it that only the system has? Then say where it is
  U8 *st=line,*s,name[64];
  I64 i;
  Bool res=FALSE;
  while (*st==CH_SPACE) st++;
  if (!StrNCmp(st,"#include",8)) {
    "#include takes what is in this folder. To start a program from elsewhere, in its own window: R3App(\"name\");\n";
    return TRUE;
  }
  while (*st && !res) {
    if (*st=='"') {
      for (st++;*st && *st!='"';st++)
	if (*st=='\\' && st[1]) st++;
      if (*st) st++;
    } else if (R3Letter(*st)) {
      for (s=st,i=0;R3Letter(*s);s++)
	if (i<63) name[i++]=*s;
      name[i]=0;
      st=s;
      if (!ShellName(Fs,name)) {
	if (R3TermName(name)) {
	  "%s is for the system: type it alone on a line, with plain text in quotes: %s;\n",name,name;
	  res=TRUE;
	} else if (HashFind(name,adam_task->hash_table,HTT_FUN|HTT_GLBL_VAR)) {
	  "%s isn't there for lines in ring 3. A terminal with full rights has it: TermFull;\n",name;
	  res=TRUE;
	}
      }
    } else
      st++;
  }
  return res;
}
