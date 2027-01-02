//Open.HC - the Command Prompt's edit and find, and what happens to a word that isn't a command: a program
//by that name is started, a file is opened with what Files opens it with. Both get a window of their own.
//What is typed is still only text: the new window is given the address of the name, never the name inside
//a line of Calico C.

#define CMDP_HITS	500		//What find keeps and shows
#define CMDP_LOOK_MAX	0x400000	//find /t reads files up to 4 MB

#define CMDP_EDIT	1
#define CMDP_PLAIN	2
#define CMDP_PROGRAM	3
#define CMDP_ATARI	4
#define CMDP_SONG	5

//================================ In the new window

U0 CmdpWaitKey()
{//What a program wrote stays until it has been read
  CDoc *doc=DocPut;
  CDocEntry *e;
  Bool wrote=FALSE;
  for (e=doc->head.next;e!=doc && !wrote;e=e->next)
    if (e->type_u8==DOCT_TEXT && e->de_flags&DOCEF_TAG && e->tag && *e->tag) wrote=TRUE;
  if (wrote) {
    "\nPress a key to close this window.\n";
    GetChar(,FALSE);
  }
}

public U0 CmdpProgramHere(U8 *path)
{//A program, as Files runs it: behind walls, and with full rights only after the system's own question
  try {
    if (ProgWalled(path)) R3App(path);
    else if (R3RunFile(path)) ExeFile2(path,CCF_CMD_LINE);
  } catch {
    Fs->catch_except=TRUE;
    "\nThe program stopped with an error.\n";
  }
  CmdpWaitKey;
  Free(path);
}

public U0 CmdpEditHere(U8 *path,Bool plain)
{
  ExEd(path,plain);
  Free(path);
}

U0 CmdpStart(CCmdp *c,U8 *path,I64 how)
{//Open path in a window of its own. Without a window (tests) only say so
  U8 *look,*p,*word;
  if (c->headless) {
    switch (how) {
      case CMDP_EDIT: word="editor"; break;
      case CMDP_PLAIN: word="editor, plain"; break;
      case CMDP_PROGRAM: word="program"; break;
      case CMDP_ATARI: word="old disk reader"; break;
      default: word="music player";
    }
    CmdpPrint(c,"[%s: %s]\n",word,path);
    return;
  }
  if (how==CMDP_ATARI) R3Open("::/Programs/OldDisks/Run.HC",path,FALSE);
  else if (how==CMDP_SONG) R3Open("::/Programs/MusicPlayer/Run.HC",path,TRUE);
  else {
    p=StrNew(path,adam_task);	//Freed by the window that gets it
    look=WinNewLook;
    if (how==CMDP_PROGRAM) User("WinBorder(ON);%sDocClear;CmdpProgramHere(0x%X);Exit;\n",look,p);
    else User("WinBorder(ON);%sDocClear;CmdpEditHere(0x%X,%d);Exit;\n",look,p,how==CMDP_PLAIN);
    Free(look);
  }
}

//================================ Files and programs by name

Bool CmdpHasExt(U8 *path,U8 *ext)
{//a.HC and a.HC.Z end in HC
  U8 *st=StrNew(path),*dot;
  Bool res=FALSE;
  if (IsDotZ(st)) st[StrLen(st)-2]=0;
  if (dot=StrLastOcc(st,".")) res=!StrICmp(dot+1,ext);
  Free(st);
  return res;
}

U0 CmdpOpenFile(CCmdp *c,U8 *real)
{//A file in what Files would open it with. real: its true name, that passed the checks
  if (CmdpHasExt(real,"ATR") || CmdpHasExt(real,"XFD")) CmdpStart(c,real,CMDP_ATARI);
  else if (CmdpHasExt(real,"MOD")) CmdpStart(c,real,CMDP_SONG);
  else if (StrOcc(real,','))
    CmdpPut(c,"The editor can't be given a name with a comma from here. Open it in Files.\n");
  else if (!CmdpMayPath(c,real))
    CmdpPut(c,"That file can't be changed from here, so it isn't opened in the editor. type shows it.\n");
  else if (!StrNICmp(real+1,":/Documents/",12)) CmdpStart(c,real,CMDP_PLAIN);	//Not made here: $$ is only a letter
  else CmdpStart(c,real,CMDP_EDIT);
}

U8 *CmdpFileAt(CCmdp *c,U8 *name)
{//The true name of the file that a typed name means. NULL: none, or not for here. Nothing is said. Free it
  U8 *path=CmdpAbs(c,name),*res=NULL;
  CDirEntry de;
  if (path && Let2Drv(*path,FALSE) && CmdpFile(path,&de)) res=de.full_name;
  Free(path);
  return res;
}

U8 *CmdpProgramAt(CCmdp *c,U8 *base)
{//base.HC, or the Run.HC in the folder base. With .HC typed, that file. Free it
  U8 *st,*res;
  if (CmdpHasExt(base,"HC")) return CmdpFileAt(c,base);
  st=MStrPrint("%s.HC",base);
  res=CmdpFileAt(c,st);
  Free(st);
  if (!res) {
    st=MStrPrint("%s/Run.HC",base);
    res=CmdpFileAt(c,st);
    Free(st);
  }
  return res;
}

U0 CmdpProgram(CCmdp *c,CCmdpLine *a)
{//The word isn't a command
  U8 *places="C:/Programs\0C:/Games\0C:/Programs/Demos\0",*word=a->word,*real=NULL,*path,*st;
  Bool has_path=StrOcc(word,'/') || StrOcc(word,'\\') || StrOcc(word,':');
  I64 i;
  if (CmdpWild(word)) {
    CmdpUnknown(c,word);
    return;
  }
  real=CmdpProgramAt(c,word);		//In this folder, or where the path says
  if (!real && !has_path) {
    for (i=0;i<3 && !real;i++) {
      st=MStrPrint("%s/%s",places,word);
      real=CmdpProgramAt(c,st);
      Free(st);
      places+=StrLen(places)+1;
    }
  }
  if (!real) real=CmdpFileAt(c,word);	//Not a program: a file by that name
  if (!real) {
    if (StrOcc(word,'(') || StrOcc(word,';'))	//Calico C: that message says what this is
      CmdpUnknown(c,word);
    else if (path=CmdpAbs(c,word)) {
      if (Let2Drv(*path,FALSE) && CmdpIsDir(path))
	CmdpPrint(c,"%s is a folder. To go there: cd %s\n",word,word);
      else if (has_path) CmdpPrint(c,"There is no program or file called %s.\n",word);
      else CmdpUnknown(c,word);
      Free(path);
    } else if (has_path) CmdpRefused(c,word);
    else CmdpUnknown(c,word);
    return;
  }
  if (a->argc || a->switches) CmdpPrint(c,"%s takes nothing after it.\n",word);
  else if (!CmdpHasExt(real,"HC")) CmdpOpenFile(c,real);
  else if (ProgSystem(real))
    CmdpPut(c,"That is a part of the system, or a file that it runs by itself. It isn't started from here.\n");
  else CmdpStart(c,real,CMDP_PROGRAM);
  Free(real);
}

//================================ edit

U0 CmdpEdit(CCmdp *c,CCmdpLine *a)
{
  U8 *path=NULL,*real=NULL,*name;
  if (a->argc!=1) {
    CmdpPut(c,"Say which file, for instance: edit notes.txt\n");
    return;
  }
  name=a->argv[0];
  if (CmdpWild(name) || !(path=CmdpAbs(c,name))) CmdpRefused(c,name);
  else if (CmdpIsDir(path)) CmdpPrint(c,"%s is a folder.\n",name);
  else {
    real=CmdpFileAt(c,name);
    if (!real) {//A new one
      if (StrOcc(path,',')) CmdpPut(c,"A name with a comma can't be given to the editor.\n");
      else if (!CmdpMayPath(c,path)) CmdpPut(c,CMDP_SYSTEM);
      else if (CmdpWritable(c,path) && CmdpParentThere(c,path)) {
	if (!StrNICmp(path+1,":/Documents/",12)) CmdpStart(c,path,CMDP_PLAIN);
	else CmdpStart(c,path,CMDP_EDIT);
      }
    } else if (!CmdpMayPath(c,real) || CmdpWritable(c,real))
      CmdpOpenFile(c,real);	//Which says why not
  }
  Free(real);
  Free(path);
}

//================================ find

class CCmdpHit
{
  U8	*path;
  I64	rank;
  CDate	t;
  Bool	dir;
};

class CCmdpFound
{
  I64	n,		//Found
	kept,		//and kept to be shown
	big;		//Files too big to look into
  CCmdpHit *hit[CMDP_HITS];
};

I64 CmdpHitCompare(I64 e1,I64 e2)
{//The best first, and of those the newer
  CCmdpHit *a=e1(CCmdpHit *),*b=e2(CCmdpHit *);
  if (a->rank!=b->rank) return a->rank-b->rank;
  if (a->t>b->t) return -1;
  if (a->t<b->t) return 1;
  return StrICmp(a->path,b->path);
}

U0 CmdpLookIn(CCmdp *c,CDirEntry *de,U8 **words,I64 n,CCmdpFound *f)
{//find /t: every word is in the file. Its first lines with one of them are shown
  U8 *text=NULL,*s,*e,*show,line[160];
  I64 size=0,i,num=1,shown=0,ch;
  Bool has;
  if (de->size>CMDP_LOOK_MAX) {
    f->big++;
    return;
  }
  try
    text=FileRead(de->full_name,&size);
  catch
    Fs->catch_except=TRUE;
  if (!text) return;
  if (StrLen(text)>=size || CmdpDocName(de->full_name)) {
    has=TRUE;
    for (i=0;i<n && has;i++) has=StrFind(words[i],text,SFF_IGNORE_CASE)!=NULL;
    if (has) {
      f->n++;
      show=CmdpShow(de->full_name);
      CmdpPrint(c,"%s\n",show);
      Free(show);
      for (s=text;*s && shown<3 && !c->stop;s=e) {
	for (e=s;*e && *e!='\n';e++);
	ch=*e;
	*e=0;
	has=FALSE;
	for (i=0;i<n && !has;i++) has=StrFind(words[i],s,SFF_IGNORE_CASE)!=NULL;
	if (has) {
	  i=MinI64(e-s,159);
	  MemCpy(line,s,i);
	  line[i]=0;
	  CmdpPrint(c,"  %d: %s\n",num,line);
	  shown++;
	}
	*e=ch;
	if (ch) e++;
	num++;
      }
    }
  }
  Free(text);
}

U0 CmdpSearch(CCmdp *c,U8 *dir,U8 **words,I64 n,Bool text,CCmdpFound *f)
{//dir and the folders in it. Only what dir would show: nothing hidden, no keys, no Recycle Bin
  CDirEntry *list=NULL,**ar;
  CCmdpHit *h;
  I64 i,count,rank;
  if (StrLen(dir)>R3F_NAME_MAX-2 || CmdpStopped(c)) return;
  ar=CmdpList(c,dir,"*",&list,&count);
  for (i=0;i<count && !CmdpStopped(c);i++)
    if (StrLen(ar[i]->full_name)<=R3F_NAME_MAX && !(ar[i]->attr&RS_ATTR_DIR &&
	  StrLen(dir)==3 && !StrICmp(CmdpLeaf(ar[i]),"RecycleBin"))) {
      if (text) {
	if (!(ar[i]->attr&RS_ATTR_DIR)) CmdpLookIn(c,ar[i],words,n,f);
      } else if ((rank=CmdpNameRank(words,n,CmdpLeaf(ar[i])))>=0) {
	f->n++;
	if (f->kept<CMDP_HITS) {
	  h=CAlloc(sizeof(CCmdpHit));
	  h->path=StrNew(ar[i]->full_name);
	  h->rank=rank;
	  h->t=ar[i]->datetime;
	  h->dir=ToBool(ar[i]->attr&RS_ATTR_DIR);
	  f->hit[f->kept++]=h;
	}
      }
      if (ar[i]->attr&RS_ATTR_DIR) CmdpSearch(c,ar[i]->full_name,words,n,text,f);
    }
  Free(ar);
  DirTreeDel(list);
}

U0 CmdpFindCmd(CCmdp *c,CCmdpLine *a)
{//find words [where], and find /t "some words" [where]
  I64 n=a->argc,i;
  U8 *where=".",*dir,*show,*s;
  Bool text=Bt(&a->switches,'t'-'a');
  CCmdpFound *f;
  CCmdpHit **order;
  if (n>1) {
    s=a->argv[n-1];
    if (StrOcc(s,'/') || StrOcc(s,'\\') || s[StrLen(s)-1]==':') {
      where=s;
      n--;
    }
  }
  if (!n) {
    CmdpPut(c,"Say what to look for, for instance: find letter\nor, for words inside files: find /t \"dear Anna\"\n");
    return;
  }
  for (i=0;i<n;i++)
    if (!*a->argv[i]) {
      CmdpPut(c,"There is nothing between the quotes.\n");
      return;
    }
  if (!(dir=CmdpAbs(c,where))) {
    CmdpRefused(c,where);
    return;
  }
  if (!CmdpIsDir(dir)) CmdpPrint(c,"There is no folder called %s.\n",where);
  else {
    c->paging=Bt(&a->switches,'p'-'a');
    show=CmdpShow(dir);
    CmdpPrint(c,"Looking in %s and the folders in it.\n",show);
    Free(show);
    f=CAlloc(sizeof(CCmdpFound));
    CmdpSearch(c,dir,a->argv,n,text,f);
    if (f->kept>1) {
      order=&f->hit[0];
      QSortI64(order(I64 *),f->kept,&CmdpHitCompare);
    }
    for (i=0;i<f->kept;i++) {
      if (!c->stop) {
	show=CmdpShow(f->hit[i]->path);
	CmdpPrint(c,"%s",show);
	if (f->hit[i]->dir) CmdpPut(c,"\\");
	CmdpPut(c,"\n");
	Free(show);
      }
      Free(f->hit[i]->path);
      Free(f->hit[i]);
    }
    if (!text && f->n>f->kept) CmdpPrint(c,"and %d more. Give more of the name, or a folder.\n",f->n-f->kept);
    if (f->big) CmdpPrint(c,"Too big to look into: %d.\n",f->big);
    if (!f->n) CmdpPut(c,"Nothing found.\n");
    else CmdpPrint(c,"%d found.\n",f->n);
    Free(f);
  }
  Free(dir);
}

//================================ Starting and ending

Bool CmdpNoDesktop()
{//Started by number 2 or 3 of the start menu
  return sys_boot_blk==2 || sys_boot_blk==3;
}

U0 CmdpDesktop(CCmdp *c,CCmdpLine *a)
{//Drivers aren't loaded without a desktop, and loading them late is a risk: the computer starts again
  if (!CmdpNoDesktop)
    CmdpPut(c,"The desktop is running already.\n");
  else {
    CmdpPut(c,"The desktop starts with the computer: it restarts now. In the start menu choose 1, Start CalicOS,\n"
	  "or wait: that is what it does by itself.\n");
    if (!CmdpYes(c,"restart the computer, to start the desktop",""))
      CmdpPut(c,"Nothing was done.\n");
    else if (c->headless) CmdpPut(c,"[restart]\n");
    else ShutDown(SD_RESTART|SDF_PERSON,0,"the Command Prompt");
  }
}

U0 CmdpShell(CCmdp *c,CCmdpLine *a)
{
  if (c->headless) CmdpPut(c,"[shell]\n");
  else CtrlAltTerm(0);	//As the key does it: Adam/DolDoc/DocTerm.HC
}

U0 CmdpShutdown(CCmdp *c,CCmdpLine *a)
{
  if (c->headless) CmdpPut(c,"[shut down]\n");
  else ShutDown(SD_OFF,-1,"the Command Prompt");
}

U0 CmdpRestart(CCmdp *c,CCmdpLine *a)
{
  if (c->headless) CmdpPut(c,"[restart]\n");
  else ShutDown(SD_RESTART,-1,"the Command Prompt");
}

CmdpAdd("desktop","",&CmdpDesktop,"","desktop","Starts the desktop, when there is none.","desktop");
CmdpAdd("restart","",&CmdpRestart,"","restart","Starts the computer again.","restart");
CmdpAdd("shell","",&CmdpShell,"","shell","Opens the Calico C Shell.","shell");
CmdpAdd("shutdown","",&CmdpShutdown,"","shutdown","Switches the computer off.","shutdown");
CmdpAdd("edit","",&CmdpEdit,"","edit file","Opens a file in the editor, or starts one.","edit notes.txt");
CmdpAdd("find","",&CmdpFindCmd,"tp","find words [folder] [/t]","Finds files by name. /t: words inside them.","find /t \"dear Anna\"");
