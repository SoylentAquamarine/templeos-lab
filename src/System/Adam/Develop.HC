#help_index "Programs;Compiler"
//Develop.HC - the development window: a terminal, the files you work on and what your program
//prints, each in a tab (WinTabs.HC). See docs/DEVELOPMENT.md.
//
//Every tab is a task of its own. F5 runs the program in the Output tab, so a program that hangs or
//crashes leaves the code alone; the next F5 ends it first.

#define DEV_LIST	"::/etc/Develop.TXT"	//The files that were open, one on each line
#define DEV_MAX		8
#define DEV_HIDE	"*no file list"		//A line in it: the list at the left was closed
U8 *dev_out="*output";		//CWinTab.file of the Output tab

U8 *DevName(U8 *file)
{//The last part of a path. Not a copy
  U8 *st=StrLastOcc(file,"/");
  if (st) return st+1;
  return file;
}

I64 DevFind(I64 grp,U8 *file)
{//The group's tab with that file, or -1
  I64 i;
  for (i=0;i<wt_n;i++)
    if (wt[i].grp==grp && wt[i].file && !StrICmp(wt[i].file,file)) return i;
  return -1;
}

U0 DevSave(I64 grp)
{//Keep the names of the open files for next time
  I64 i,n=0;
  U8 *st=CAlloc(DEV_MAX*STR_LEN*2);
  if (WTDockFind(grp,WD_LEFT)<0) CatPrint(st,"%s\n",DEV_HIDE);
  for (i=0;i<wt_n;i++)
    if (wt[i].grp==grp && wt[i].file && *wt[i].file!='*' && StrLen(wt[i].file)<STR_LEN && n++<DEV_MAX)
      CatPrint(st,"%s\n",wt[i].file);
  try
    FileWrite(DEV_LIST,st,StrLen(st));
  catch
    Fs->catch_except=TRUE;
  Free(st);
}

U0 DevLater(I64 grp)
{//A file was closed. If the whole window goes, its files are those for next time: keep the list.
  Sleep(1000);
  if (WTCount(grp)) DevSave(grp);
}

U0 DevFileSet(U8 *file)
{//The current tab holds that file; NULL: none
  I64 i=WTFind(Fs);
  U8 *old;
  if (i<0) return;
  old=wt[i].file;
  if (file) wt[i].file=AStrNew(file);
  else wt[i].file=NULL;
  Free(old);
}

public U0 DevEdit(U8 *name)
{//Edit a file in the current tab, or go to the tab that has it already.
  I64 i=WTFind(Fs),j,grp;
  U8 *file=FileNameAbs(name);
  if (i<0)
    Ed(file);
  else {
    grp=wt[i].grp;
    if ((j=DevFind(grp,file))>=0)
      WTShow(j);
    else {
      WinTitle(DevName(file));
      DevFileSet(file);
      DevSave(grp);
      Ed(file);
      DevFileSet(NULL);
      Spawn(&DevLater,grp,"Develop");
    }
  }
  Free(file);
}

//Unsaved text is kept aside every minute, for when the system stops before it was saved.
#define DEV_KEEP	"::/etc/Develop"
CTask *dev_keeper=NULL;

U8 *DevKeepName()
{//Where this tab's text is kept aside. NULL: this tab has no file. Free it.
  I64 i=WTFind(Fs);
  if (i<0 || wt[i].plus!=WT_DEVELOP || !wt[i].file || *wt[i].file=='*') return NULL;
  return MStrPrint(DEV_KEEP "/%08X.TXT",HashStr(wt[i].file)&0xFFFFFFFF);
}

public Bool DevKeepNow()
{//Runs in the tab's own task, sent by DevKeeper. What it prints would land in the text: silent.
//FALSE: there is unsaved text and it couldn't be written. The shutdown asks (Adam/ShutDown.HC).
  CDoc *doc=DocPut;
  U8 *name,*buf;
  I64 size;
  Bool old=Silent,ok=TRUE;
  try {
    if (doc && doc->desc=='Edit' && (name=DevKeepName)) {
      if (DocUnsaved(doc)) {
	if (!FileFind(DEV_KEEP,,FUF_JUST_DIRS)) DirMk(DEV_KEEP);
	buf=DocSave(doc,&size);
	if (!FileWrite(name,buf,size) && size) ok=FALSE;
	Free(buf);
      } else if (FileFind(name))
	Del(name,,,FALSE);
      Free(name);
    }
  } catch {
    Fs->catch_except=TRUE;		//A full disk, for example: try again in a minute
    ok=FALSE;
  }
  Silent(old);
  return ok;
}

U0 DevKeeper(I64)
{//One for all development windows; ends with the last
  I64 i,n;
  do {
    Sleep(60000);
    n=0;
    for (i=0;i<wt_n;i++)
      if (wt[i].plus==WT_DEVELOP) {
	n++;
	if (wt[i].file && *wt[i].file!='*')
	  TaskExe(wt[i].task,NULL,"DevKeepNow;",1<<JOBf_FREE_ON_COMPLETE);
      }
  } while (n);
  dev_keeper=NULL;
}

U0 DevKeepDoc(CDoc *doc,Bool closed)
{//The editor opened a file, or closed it after asking about unsaved text
  U8 *name=DevKeepName,*buf,*old,*st;
  I64 size=0,size2=0,flags,i;
  if (!name) return;
  if (FileFind(name)) {
    if (!closed && (buf=FileRead(name,&size))) {
      old=FileRead(doc->filename.name,&size2);
      if (!old || size!=size2 || MemCmp(buf,old,size)) {
	i=WTFind(Fs);
	st=MStrPrint("\n %s has changes that were not saved\n when CalicOS stopped.\n",DevName(wt[i].file));
	if (PopUp2("Get them back",1,"Forget them",0,st)) {
	  DocLock(doc);
	  flags=doc->flags;
	  DocRst(doc,TRUE);
	  doc->flags=flags&~DOCF_NO_CURSOR;
	  doc->flags|=DOCF_WALLED;
	  DocLoad(doc,buf,size);
	  doc->flags=flags|DOCF_UNDO_DIRTY;	//Not saved yet
	  DocUnlock(doc);
	  Free(st); Free(old); Free(buf); Free(name);
	  return;			//Stays aside until it is saved
	}
	Free(st);
      }
      Free(old);
      Free(buf);
    }
    Del(name,,,FALSE);
  }
  Free(name);
}

U0 DevTab(CTask *with,U8 *title,U8 *cmd,I64 dock=WD_TAB,I64 size=0)
{//A new tab beside task "with" that runs cmd, or a dock
  U8 *look=WinNewLook;
  try
    if (dock) User("WinBorder(ON);WinTitle(\"%Q\");%sWinDock(0x%X,%d,%d);DocClear;%s\n",title,look,with,dock,size,cmd);
    else User("WinBorder(ON);WinTitle(\"%Q\");%sWinTabJoin(0x%X);DocClear;%s\n",title,look,with,cmd);
  catch
    Fs->catch_except=TRUE;
  Free(look);
}

U0 DevOpen(CTask *with,U8 *file)
{
  U8 *cmd=MStrPrint("DevEdit(\"%Q\");Exit;",file);
  DevTab(with,DevName(file),cmd);
  Free(cmd);
}

Bool dev_again=FALSE;		//The file lists look at the disk again

U0 DevFilesAgain()
{
  I64 i;
  for (i=0;i<wt_n;i++)
    if (wt[i].plus==WT_DEVELOP && wt[i].dock==WD_LEFT && TaskValidate(wt[i].task)) {
      dev_again=TRUE;
      TaskMsg(wt[i].task,0,MSG_KEY_DOWN,CH_SHIFT_ESC,0,0);	//Not CH_ESC: that chooses the line it is on
    }
}

public U0 DevFiles()
{//The list at the left: a click opens a file in a tab, or goes into a folder.
  U8 *dir=StrNew("C:/Home"),*st;
  CDoc *doc;
  CDirEntry *list,*de,*pick;
  I64 i,n,res,pass;
  while (TRUE) {
    WinTitle(DevName(dir));
    dev_again=FALSE;
    st=MStrPrint("%s/*",dir);
    list=FilesFind(st);
    Free(st);
    doc=DocNew;
    doc->flags|=DOCF_FORM|DOCF_ESC_CANCELS;
    if (StrLen(dir)>2) DocPrint(doc,"$$MU,\"[..]\",LE=0,RE=0$$\n");
    for (pass=0;pass<2;pass++) {	//Folders first
      n=0;
      for (de=list;de;de=de->next) {
	n++;
	if (*de->name!='.')
	  if (de->attr&RS_ATTR_DIR) {
	    if (!pass) DocPrint(doc,"$$MU,\"[%$$Q]\",LE=%d,RE=%d$$\n",de->name,n,n);
	  } else if (pass)
	    DocPrint(doc,"$$MU,\"%$$Q\",LE=%d,RE=%d$$\n",de->name,n,n);
      }
    }
    res=DocMenu(doc);
    DocDel(doc);
    pick=NULL;
    n=0;
    for (de=list;de;de=de->next)
      if (++n==res) pick=de;
    if (!res) {				//One folder up
      if (st=StrLastOcc(dir,"/")) *st=0;
    } else if (pick) {
      if (pick->attr&RS_ATTR_DIR) {
	st=MStrPrint("%s/%s",dir,pick->name);
	Free(dir);
	dir=st;
      } else {
	st=MStrPrint("%s/%s",dir,pick->name);
	i=WTMain(WTFind(Fs));
	if (i>=0) DevOpen(wt[i].task,st);
	Free(st);
      }
    } else if (!dev_again) {		//Closed
      DirTreeDel(list);
      break;
    }
    DirTreeDel(list);
  }
  Free(dir);
  i=WTFind(Fs);
  if (i>=0) Spawn(&DevLater,wt[i].grp,"Develop");
}

U0 DevShowFiles(CTask *with)
{
  I64 i=WTFind(with);
  if (i>=0 && WTDockFind(wt[i].grp,WD_LEFT)<0) DevTab(with,"Files","DevFiles;Exit;",WD_LEFT,17);
}

U8 *DevNewFile()
{//Program1.HC, or the first number that is free, with a small example in it. Free the name.
  I64 i=1;
  U8 *name=NULL,*st=
	"//My program. F5 saves and runs it.\n\n"
	"U0 Hello(I64 times)\n"
	"{\n"
	"  I64 i;\n"
	"  for (i=1;i<=times;i++)\n"
	"    \"Hello %d\\n\",i;\n"
	"}\n\n"
	"Hello(5);\n";
  do {
    Free(name);
    name=MStrPrint("C:/Home/Program%d.HC",i++);
  } while (FileFind(name));
  FileWrite(name,st,StrLen(st));
  DevFilesAgain;
  return name;
}

public U0 DevNew()
{//What the + opens: choose what this tab will be.
  U8 *file=NULL;
  switch (PopUpPickLst("New program\0Open a file\0Calico C Shell\0List of files at the left\0")) {
    case 0:
      file=DevNewFile;
      break;
    case 1:
      file=PopUpPickFile("C:/Home");
      break;
    case 2:
      WinTitle("Calico C Shell");
      DocClear;
      TermStart;
      return;			//Only with full rights: to the prompt
    case 3:
      DevShowFiles(Fs);
      break;
  }
  if (file && *file) DevEdit(file);
  Free(file);
  Exit;
}

U0 DevAdd(CTask *with)
{//The + was clicked. A task of its own: the window manager can't wait
  if (TaskValidate(with)) DevTab(with,"New tab","DevNew;");
}

public U0 DevOutput(U8 *file)
{//Run a program in the current tab, the one where programs print. A crash ends only the program.
  CHashFun *f=HashFind("R3RunFile",adam_task->hash_table,HTT_FUN);	//Loaded after this
  Bool (*fp)(U8 *name);
  DevFileSet(dev_out);
  if (f && (fp=f->exe_addr) && !ProgSystem(file) && !(*fp)(file))
    return;			//It ran in ring 3, or it can't and the person said no
  LBts(&Fs->task_flags,TASKf_CATCH_FAULTS);
  try
    ExeFile(file);
  catch {
    if (Fs->except_ch=='Fault') {
      "$$RED$$The program crashed$$FG$$ at %P: %Z\n",crash_rip,crash_num,"ST_INT_NAMES";
      "It used memory that isn't there, or a wrong pointer. The other tabs are fine.\n";
    } else if (Fs->except_ch=='DivZero')
      "$$RED$$The program divided by zero$$FG$$ at %P\n",Fs->except_callers[0];
    else if (Fs->except_ch!='Compiler')	//The compiler has said what is wrong
      "$$RED$$The program stopped$$FG$$: %c at %P\n",Fs->except_ch,Fs->except_callers[0];
    Fs->catch_except=TRUE;
  }
}

class CDevRun
{
  CTask *with;
  U8 *file;
};

U0 DevRunTask(CDevRun *r)
{
  I64 i=WTFind(r->with),j;
  U8 *cmd;
  if (i>=0) {
    if ((j=DevFind(wt[i].grp,dev_out))>=0 && TaskValidate(wt[j].task)) {
      Kill(wt[j].task,TRUE);		//The last run, which may still be at it
      Sleep(50);
    }
    cmd=MStrPrint("DevOutput(\"%Q\");",r->file);
    DevTab(r->with,"Output",cmd,WD_BELOW,9);	//Below the code. If it draws, it gets a tab
    Free(cmd);
  }
  Free(r->file);
  Free(r);
}

Bool DevRun(U8 *file)
{//F5 in the editor. FALSE: not in a development window
  I64 i=WTFind(Fs);
  CDevRun *r;
  if (i<0 || wt[i].plus!=WT_DEVELOP) return FALSE;
  r=ACAlloc(sizeof(CDevRun));
  r->with=Fs;
  r->file=AStrNew(file);
  Spawn(&DevRunTask,r,"Run");
  return TRUE;
}

public U0 DevFirst()
{//In the terminal of a new window: open the files of last time, or a new program.
  U8 *st=NULL,*s,*next;
  I64 n=0;
  Bool files=TRUE;
  if (FileFind(DEV_LIST) && (st=FileRead(DEV_LIST))) {
    s=st;
    while (*s && n<DEV_MAX) {
      next=s;
      while (*next && *next!='\n') next++;
      if (*next) *next++=0;
      if (!StrCmp(s,DEV_HIDE)) files=FALSE;
      else if (*s && FileFind(s)) {
	DevOpen(Fs,s);
	n++;
      }
      s=next;
    }
  }
  Free(st);
  if (!n) {
    st=DevNewFile;
    DevOpen(Fs,st);
    Free(st);
  }
  if (files) DevShowFiles(Fs);
}

public U0 Develop()
{//Open the development window.
  U8 *look=WinNewLook;
  if (!TaskValidate(dev_keeper)) dev_keeper=Spawn(&DevKeeper,,"Develop");
  User("WinBorder(ON);WinTitle(\"Calico C Shell\");%sWinSize(4,76,6,50);WinTabs(%d);DocClear;Cd(\"C:/Home\");DevFirst;TermStart;\n",
	look,WT_DEVELOP);
  Free(look);
}

wt_add_fp=&DevAdd;
wt_run_fp=&DevRun;
wt_keep_fp=&DevKeepDoc;
