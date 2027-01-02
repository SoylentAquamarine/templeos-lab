//Picked.HC - files and folders outside a program's own, which the person picked in a window of the
//system (docs/ring3/README.md, "Files that the person picks"). The program gets a number. It can't name
//a file, and it isn't told the folder. The number belongs to this run of this program: it is looked up in the
//program's own list, so another program's means nothing, and no number is used twice.
//	to read: a file; or a folder, and the files right in it
//	to save: one file, where the person said
//	new: a new folder in C:/Documents, for new files only
//The window runs in a task of its own, a child of the program's. So the program goes on meanwhile.
class CR3Pick
{
  CR3Pick *next;
  I64	num;
  U8	*path;		//A folder has no / at the end, but for a whole drive
  Bool	dir,read,save,new,kept,shown;
  I64	files,bytes;	//What came into a new folder
};
class CR3Ask
{
  CTask	*task,*owner;
  I64	task_num,what;
  U8	*prog,*dir,*name,*path;	//Who asks; where it starts; what is proposed; the answer, or NULL
  Bool	done;
};
class CR3Give	//Opened in Files, and not taken yet
{
  CR3Give *next;
  CTask	*task;
  I64	task_num;
  U8	*file;
};
CR3Give *r3_gives=NULL;
class CR3One	//Programs that are open only once
{
  CTask	*task;
  I64	task_num;
  U8	*prog;
};
#define R3_ONES		16
CR3One r3_ones[R3_ONES];
MemSet(r3_ones,0,sizeof(r3_ones));
#define R3_GIVES_MAX	200

Bool R3PickOk(U8 *abs)
{//May a program have this at all, if the person picks it? Not where keys and passwords are
  U8 *st=StrNew(abs),*s,*e;
  I64 n;
  Bool res=TRUE;
  if (StrLen(st)<3 || st[1]!=':' || st[2]!='/' || StrLen(st)>=STR_LEN) res=FALSE;
  for (s=st+3;res && *s;s=e) {
    for (e=s;*e && *e!='/';e++);
    if (*e) *e++=0;
    for (n=StrLen(s);n && (s[n-1]==' ' || s[n-1]=='.');n--) s[n-1]=0;	//As FAT does
    if (!*s || !StrICmp(s,"etc") || !StrICmp(s,"ssh") || !StrNICmp(s,"Keys.HC",7)) res=FALSE;
  }
  Free(st);
  return res;
}

Bool R3SaveOk(U8 *dir)
{//May a program save in this folder? Not where anything runs by itself, or belongs to the system
  U8 *st=dir+3;
  I64 n;
  if (!R3PickOk(dir) || StrLen(dir)>R3F_NAME_MAX) return FALSE;
  if (!StrNICmp(dir,"C:/Documents",12) && (!dir[12] || dir[12]=='/')) return R3PathOk(st);
  for (n=0;st[n] && st[n]!='/';n++);
  if (n==8 && !StrNICmp(st,"Programs",8) || n==5 && !StrNICmp(st,"Games",5)) return FALSE;
  return R3FolderOk(dir);
}

Bool R3LeafOk(U8 *st)
{//One name, without a folder
  return *st && *st!='.' && !StrOcc(st,'/') && StrLen(st)<CDIR_FILENAME_LEN && R3PathOk(st);
}

U8 *R3Join(U8 *dir,U8 *leaf)
{
  if (dir[StrLen(dir)-1]=='/') return MStrPrint("%s%s",dir,leaf);
  return MStrPrint("%s/%s",dir,leaf);
}

U8 *R3DirOf(U8 *file)
{//The folder that a file is in. Free it
  U8 *res=StrNew(file),*st=StrLastOcc(res,"/");
  if (st==res+2) st++;
  *st=0;
  return res;
}

Bool R3There(U8 *path,Bool dir,CDirEntry *de=NULL)
{//Is it there now? A stick may be gone
  CDirEntry tmp;
  Bool res;
  if (!de) de=&tmp;
  MemSet(de,0,sizeof(CDirEntry));
  if (!Let2Drv(*path,FALSE)) return FALSE;
  if (StrLen(path)==3) return dir;
  if (dir) res=FileFind(path,de,FUF_JUST_DIRS);
  else res=FileFind(path,de,FUF_JUST_FILES);
  if (res) Free(de->full_name);
  de->full_name=NULL;
  return res;
}

//================================ The windows. All this runs in the asking task
I64 R3AskMenu(CDoc *doc)
{//PopUpMenu, but a key or click that was meant for something else doesn't count. Frees doc
  I64 res,t0;
  doc->flags|=DOCF_ESC_CANCELS;
  StrCpy(doc->filename.name,"Permission");
  do {
    t0=cnts.jiffies;
    res=PopUpMenu(doc);
  } while (res>0 && cnts.jiffies-t0<JIFFY_FREQ*7/10);
  DocDel(doc);
  return res;
}

U8 *R3AskFile(CR3Ask *a,Bool dir)
{//The system's file window. NULL: nothing chosen. Free it
  U8 *st,*res=NULL,*what="file",*mode="FM_PICK_FILE";
  I64 t0;
  Bool again;
  if (dir) {
    what="folder";
    mode="FM_PICK_DIR";
  }
  st=MStrPrint("WinTallNew;WinTitle(\"%$$Q asks for a %s: Enter\");Cd(\"%$$Q\");FileMgr(%s,Fs->parent_task);",
	a->prog,what,a->dir,mode);
  do {
    again=FALSE;
    Free(res);
    t0=cnts.jiffies;
    res=PopUp(st,Fs);
    if (res && !*res) {
      Free(res);
      res=NULL;
    }
    if (res) {
      if (StrLen(res)>3 && res[StrLen(res)-1]=='/') res[StrLen(res)-1]=0;
      if (cnts.jiffies-t0<JIFFY_FREQ*7/10) again=TRUE;
      else if (!R3PickOk(res)) {
	PopUpOk("\n A program can't have this one.\n\n");
	again=TRUE;
      }
    }
  } while (again);
  Free(st);
  return res;
}

Bool R3AskAround(CR3Ask *a)
{
  CDoc *doc=DocNew;
  U8 *st=R3Exact(a->dir);
  DocPrint(doc,"\n $$RED$$%s$$FG$$ wants to read all files in the folder\n $$RED$$%Q$$FG$$\n\n",a->prog,st);
  DocPrint(doc,"$$CM,2,1$$$$BT,\"Don't allow\",LE=0,RE=0$$$$CM,4,0$$$$BT,\"Allow\",LE=1,RE=1$$\n\n");
  Free(st);
  return R3AskMenu(doc)==1;
}

U8 *R3AskSave(CR3Ask *a)
{//Where and under what name. NULL: not at all. Free it
  CDoc *doc;
  CDirEntry de;
  U8 *st,*s1,*res;
  I64 i;
  while (TRUE) {
    doc=DocNew;
    st=R3Exact(a->dir);
    s1=R3Exact(a->name);
    DocPrint(doc,"\n $$RED$$%s$$FG$$ wants to save a file.\n\n Folder: $$RED$$%Q$$FG$$\n Name:   $$RED$$%Q$$FG$$\n\n",a->prog,st,s1);
    DocPrint(doc,"$$CM,2,1$$$$BT,\"Save\",LE=1,RE=1$$$$CM,3,0$$$$BT,\"Other name\",LE=2,RE=2$$");
    DocPrint(doc,"$$CM,3,0$$$$BT,\"Other folder\",LE=3,RE=3$$$$CM,3,0$$$$BT,\"Don't save\",LE=0,RE=0$$\n\n");
    Free(st);
    Free(s1);
    i=R3AskMenu(doc);
    if (i==2) {
      if (st=PopUpFileName(a->name)) {
	if (s1=StrLastOcc(st,"/")) s1++;
	else s1=st;
	if (R3LeafOk(s1)) {
	  Free(a->name);
	  a->name=StrNew(s1,a->owner);
	} else if (*s1)
	  PopUpOk("\n A file can't have that name.\n\n");
	Free(st);
      }
    } else if (i==3) {
      if (st=R3AskFile(a,TRUE)) {
	Free(a->dir);
	a->dir=StrNew(st,a->owner);
	Free(st);
      }
    } else if (i==1) {
      if (!R3SaveOk(a->dir))
	PopUpOk("\n A program can't save there: it belongs to the system,\n or things in it run by themselves.\n\n");
      else {
	res=R3Join(a->dir,a->name);
	if (!Let2Drv(*res,FALSE) || !R3PickOk(res)) {
	  PopUpOk("\n It can't be saved there.\n\n");
	  Free(res);
	} else if (!FileFind(res,&de,FUF_Z_OR_NOT_Z)) return res;
	else {
	  Free(res);
	  res=de.full_name;	//With its .Z, if it has one
	  if (de.attr&RS_ATTR_DIR) PopUpOk("\n There is a folder with that name.\n\n");
	  else {
	    st=R3Exact(res);
	    doc=DocNew;
	    DocPrint(doc,"\n There is such a file already:\n\n $$RED$$%Q$$FG$$\n\n",st);
	    DocPrint(doc,"$$CM,2,1$$$$BT,\"Keep it\",LE=0,RE=0$$$$CM,4,0$$$$BT,\"Replace it\",LE=1,RE=1$$\n\n");
	    Free(st);
	    if (R3AskMenu(doc)==1) return res;
	  }
	  Free(res);
	}
      }
    } else
      return NULL;
  }
}

U8 *R3AskNew(CR3Ask *a)
{//A new folder in C:/Documents. It isn't made yet. Free it
  CDoc *doc=DocNew;
  U8 *res=MStrPrint("C:/Documents/%s",a->name),*st;
  I64 n=1;
  while (FileFind(res,,FUF_Z_OR_NOT_Z)) {
    Free(res);
    res=MStrPrint("C:/Documents/%s-%d",a->name,++n);
  }
  st=R3Exact(res);
  DocPrint(doc,"\n $$RED$$%s$$FG$$ wants to make a new folder for its files:\n\n $$RED$$%Q$$FG$$\n\n",a->prog,st);
  DocPrint(doc,"$$CM,2,1$$$$BT,\"Don't make it\",LE=0,RE=0$$$$CM,4,0$$$$BT,\"Make it\",LE=1,RE=1$$\n\n");
  Free(st);
  if (R3AskMenu(doc)==1) return res;
  Free(res);
  return NULL;
}

U0 R3AskTask(CR3Ask *a)
{
  U8 *res=NULL;
  Silent;	//It has no window itself
  switch (a->what) {
    case R3K_ASK_FILE:
      res=R3AskFile(a,FALSE);
      break;
    case R3K_ASK_DIR:
      res=R3AskFile(a,TRUE);
      break;
    case R3K_ASK_AROUND:
      if (R3AskAround(a)) res=StrNew(a->dir);
      break;
    case R3K_ASK_SAVE:
      res=R3AskSave(a);
      break;
    case R3K_ASK_NEW:
      res=R3AskNew(a);
      break;
  }
  if (res) a->path=StrNew(res,a->owner);
  WinFocus(a->owner);	//The questions gave the keys back to this task, which has no window
  a->done=TRUE;
}

//================================ The program's list
CR3Pick *R3PickNum(CR3Win *w,I64 num)
{
  CR3Pick *k;
  for (k=w->picks;k && k->num!=num;k=k->next);
  return k;
}

CR3Pick *R3PickAdd(CR3Win *w,U8 *path,Bool dir)
{//The same file has the same number. NULL: too many
  CR3Pick *k,*last=NULL;
  I64 n=0;
  for (k=w->picks;k;k=k->next) {
    if (k->dir==dir && !k->new && !StrICmp(k->path,path)) return k;
    last=k;
    n++;
  }
  if (n>=R3K_MAX) return NULL;
  k=CAlloc(sizeof(CR3Pick));
  k->num=++w->pick_num;
  k->path=StrNew(path);
  k->dir=dir;
  if (last) last->next=k;
  else w->picks=k;
  return k;
}

U0 R3PickDel(CR3Win *w,CR3Pick *k)
{
  CR3Pick *p;
  if (w->picks==k) w->picks=k->next;
  else {
    for (p=w->picks;p->next!=k;p=p->next);
    p->next=k->next;
  }
  Free(k->path);
  Free(k);
}

U8 *R3KeptFile(CR3Win *w)
{//Where the system keeps what this program remembers. NULL: only programs that come with the system may. Free it
  U8 *name,*res;
  if (!w->parts || StrNICmp(w->parts,"C:/Programs/",12) && StrNICmp(w->parts,"C:/Games/",9)) return NULL;
  name=R3ProgFile(w->prog,CDIR_FILENAME_LEN-12);
  res=MStrPrint("::/etc/Picked-%s.TXT",name);
  Free(name);
  return res;
}

U0 R3KeptLoad(CR3Win *w)
{//One a line, a / behind a folder's
  CR3Pick *k;
  U8 *file,*buf=NULL,*st,*end;
  I64 n;
  Bool dir;
  if (w->kept_read) return;
  w->kept_read=TRUE;
  w->kept_gen=r3_kept_gen;
  if (!(file=R3KeptFile(w))) return;
  if (FileFind(file)) buf=FileRead(file);
  else if (!StrCmp(w->prog,"MusicPlayer") && FileFind("::/etc/Music.TXT"))
    buf=FileRead("::/etc/Music.TXT");	//Its own list, from when it ran in ring 0
  if (buf)
    for (st=buf;*st;st=end) {
      for (end=st;*end && *end!='\n' && *end!='\r';end++);
      if (*end) *end++=0;
      n=StrLen(st);
      dir=n>3 && st[n-1]=='/';
      if (dir) st[n-1]=0;
      if (*st && R3PickOk(st) && (k=R3PickAdd(w,st,dir))) k->read=k->kept=TRUE;
    }
  Free(buf);
  Free(file);
}

Bool R3MayKeep(CR3Win *w)
{
  U8 *st=R3KeptFile(w);
  Free(st);
  return st!=NULL;
}

Bool R3KeptSave(CR3Win *w)
{
  CR3Pick *k;
  U8 *file,*st,*d;
  I64 n=1;
  Bool res;
  if (!w->kept_new) return TRUE;
  if (!(file=R3KeptFile(w))) return FALSE;
  for (k=w->picks;k;k=k->next) n+=StrLen(k->path)+2;
  st=d=MAlloc(n);
  *d=0;
  for (k=w->picks;k;k=k->next)
    if (k->kept) {
      StrCpy(d,k->path);
      d+=StrLen(d);
      if (k->dir) *d++='/';
      *d++='\n';
    }
  try
    res=FileWrite(file,st,d-st)!=0;
  catch {
    Free(st);
    Free(file);
  }
  if (res) w->kept_new=FALSE;	//Not before: if the disk is full it can be written later
  Free(st);
  Free(file);
  return res;
}

U0 R3KeptForget(CR3Win *w)
{//Did someone take the list back in Settings?
  CR3Pick *k,*next;
  CDirEntry de;
  U8 *file;
  if (!w->kept_read || w->kept_gen==r3_kept_gen) return;
  w->kept_gen=r3_kept_gen;
  if (!w->kept_new && (file=R3KeptFile(w))) {
    if (R3There(file,FALSE,&de) && de.size<=1)	//Emptied
      for (k=w->picks;k;k=next) {
	next=k->next;
	if (k->kept) R3PickDel(w,k);
      }
    Free(file);
  }
}

//================================ From Files
U0 R3GiveDel(CTask *task)
{//Forget what this task didn't take, and what waits for tasks that are gone
  CR3Give *g,**_g=&r3_gives;
  while (g=*_g)
    if (g->task==task || !TaskValidate(g->task) || g->task->task_num!=g->task_num) {
      *_g=g->next;
      Free(g->file);
      Free(g);
    } else
      _g=&g->next;
}

U0 R3Give(CTask *task,U8 *file)
{//The program in this task may read this file: the person opened it with it
  CR3Give *g,**_g;
  I64 n=0;
  R3GiveDel(NULL);
  for (_g=&r3_gives;*_g;_g=&(*_g)->next) n++;
  if (n>=R3_GIVES_MAX) return;
  g=CAlloc(sizeof(CR3Give),adam_task);
  g->task=task;
  g->task_num=task->task_num;
  g->file=AStrNew(file);
  *_g=g;
}

CR3One *R3OneFind(U8 *prog)
{//Where this program is open, or NULL
  CR3One *o,*res=NULL;
  I64 i;
  for (i=0;i<R3_ONES;i++) {
    o=&r3_ones[i];
    if (o->task && (!TaskValidate(o->task) || o->task->task_num!=o->task_num)) {
      o->task=NULL;
      Free(o->prog);
      o->prog=NULL;
    }
    if (o->task && !StrCmp(o->prog,prog)) res=o;
  }
  return res;
}

Bool R3OneOpen(CR3Win *w)
{//TRUE: it is open in another window. That one comes to the front, and gets what this one was opened with
  CR3One *o=R3OneFind(w->prog);
  CR3Give *g;
  I64 i;
  if (o) {
    if (o->task==Fs) return FALSE;
    for (g=r3_gives;g;g=g->next)
      if (g->task==Fs) {
	g->task_num=o->task_num;
	g->task=o->task;
      }
    WinToTop(o->task);
    return TRUE;
  }
  for (i=0;i<R3_ONES;i++)
    if (!r3_ones[i].task) {
      o=&r3_ones[i];
      o->prog=AStrNew(w->prog);
      o->task_num=Fs->task_num;
      o->task=Fs;
      return FALSE;
    }
  return FALSE;
}

public U0 R3Open(U8 *src,U8 *file,Bool one=FALSE)
{//Open a file with a program in ring 3, in a new window. one: in the window that it has already, if it has one
  U8 *prog=R3ProgName(src),*look;
  CR3One *o=NULL;
  if (one) o=R3OneFind(prog);
  if (o) {
    R3Give(o->task,file);
    WinToTop(o->task);
  } else {
    look=WinNewLook;
    User("WinBorder(ON);%sDocClear;R3App(\"%Q\",,,\"%Q\");Exit;\n",look,src,file);
    Free(look);
  }
  Free(prog);
}

//================================ The calls
U0 R3AskDel(CR3Win *w)
{//Close the window, if it is still open
  CR3Ask *a=w->ask;
  if (!a) return;
  if (!a->done && TaskValidate(a->task) && a->task->task_num==a->task_num) Kill(a->task);
  w->ask=NULL;
  Free(a->prog);
  Free(a->dir);
  Free(a->name);
  Free(a->path);
  Free(a);
}

U0 R3PicksEnd(CR3Win *w)
{//The program ended
  CR3One *o;
  Bool okay=TRUE;
  R3AskDel(w);
  try {
    R3KeptForget(w);
    okay=R3KeptSave(w) || !R3MayKeep(w);
  } catch {
    R3Caught(TRUE);
    okay=FALSE;
  }
  if (!okay) "$$RED$$What this program remembers couldn't be written down: the disk is full, or it gives errors.$$FG$$\n";
  while (w->picks) R3PickDel(w,w->picks);
  R3GiveDel(Fs);
  if ((o=R3OneFind(w->prog)) && o->task==Fs) {
    o->task=NULL;
    Free(o->prog);
    o->prog=NULL;
  }
}

I64 R3PickAsk(CR3Proc *p,I64 what,I64 num,U8 *name)
{//Open the window. 0, or why not
  CR3Win *w=p->win;
  CR3Pick *k=NULL;
  CR3Ask *a;
  U8 *dir=NULL;
  if (Unattended("a file or folder to pick") || w->ask || Fs!=sys_focus_task) return R3_EACCES;	//One at a time, and only from the window in front
  if (num && !(k=R3PickNum(w,num))) return R3_EBADF;
  if (what==R3K_ASK_AROUND && (!k || k->dir)) return R3_EBADF;
  if ((what==R3K_ASK_SAVE || what==R3K_ASK_NEW) && !R3LeafOk(name)) return R3_EFAULT;
  if (k)
    if (k->dir) dir=StrNew(k->path);
    else dir=R3DirOf(k->path);
  if (what==R3K_ASK_AROUND) {
    if (!R3PickOk(dir)) {
      Free(dir);
      return R3_EACCES;
    }
  } else if (!dir || !R3There(dir,TRUE) || what==R3K_ASK_SAVE && !R3SaveOk(dir)) {
    Free(dir);
    if (what==R3K_ASK_SAVE) dir=StrNew("C:/Documents");
    else dir=StrNew("C:/");
  }
  if (what==R3K_ASK_SAVE && !StrICmp(dir,"C:/Documents") && !R3There(dir,TRUE)) R3DirMk(dir);
  a=CAlloc(sizeof(CR3Ask));
  a->owner=Fs;
  a->what=what;
  a->prog=R3Plain(w->prog,40);
  a->dir=dir;
  if (name) a->name=StrNew(name);
  a->task=Spawn(&R3AskTask,a,"Permission",,Fs);
  a->task_num=a->task->task_num;
  w->ask=a;
  return 0;
}

I64 R3PickAnswer(CR3Win *w)
{
  CR3Ask *a=w->ask;
  CR3Pick *k=NULL;
  I64 res=0;
  if (!a) return 0;
  if (!a->done && TaskValidate(a->task) && a->task->task_num==a->task_num) return R3K_WAIT;
  try if (a->done && a->path) {	//Not done and gone: the person ended the window
    res=R3_ENOMEM;
    if (a->what==R3K_ASK_NEW) {
      R3DirMk("C:/Documents");
      if (!FileFind(a->path,,FUF_Z_OR_NOT_Z)) {
	k=MStrPrint("%s/",a->path);
	if (DocWallAdd(k)) R3DirMk(a->path);
	Free(k);
	k=NULL;
	if (R3There(a->path,TRUE) && (k=R3PickAdd(w,a->path,TRUE))) k->new=TRUE;
      }
    } else if (k=R3PickAdd(w,a->path,a->what!=R3K_ASK_FILE && a->what!=R3K_ASK_SAVE)) {
      if (a->what==R3K_ASK_SAVE) k->save=TRUE;	//What is in it now isn't for the program
      else k->read=TRUE;
    }
    if (k) {
      res=k->num;
      w->held=TRUE;
    }
  } catch
    R3AskDel(w);	//Taken in any case, or the next question could never be asked
  R3AskDel(w);
  return res;
}

I64 R3PickList(CR3Proc *p,CR3Pick *k,CR3Picked *io)
{
  CDirEntry *list=NULL,*d;
  U8 *mask,*buf=NULL,*st;
  I64 i,res=0;
  if (!(0<io->size<=R3F_SIZE_MAX) || !R3UserOk(p,io->buf,io->size,TRUE)) return R3_EFAULT;
  if (!R3There(k->path,TRUE)) return R3_EBADF;
  mask=R3Join(k->path,"*");
  try {
    list=FilesFind(mask);
    buf=CAlloc(io->size);
  } catch {
    Free(mask);
    DirTreeDel(list);
  }
  Free(mask);
  for (d=list;d;d=d->next)
    if (*d->name!='.') {
      st=StrNew(d->name);
      if (d->attr&RS_ATTR_DIR) {
	Free(st);
	st=MStrPrint("%s/",d->name);
      }
      i=StrLen(st);
      if (res+i+2<=io->size) {
	StrPrint(buf+res,"%s\n",st);
	res+=i+1;
      }
      Free(st);
    }
  DirTreeDel(list);
  R3Arm(p);
  MemCpy(io->buf,buf,res+1);
  Free(buf);
  return res;
}

I64 R3PickSub(CR3Win *w,CR3Pick *k,U8 *name)
{//The number of a file in a picked folder. Only by the name that the folder really has for it
  CDirEntry *list,*d;
  U8 *path,*mask=NULL;
  I64 res=0;
  Bool ok=TRUE;
  if (!*name || *name=='.' || StrOcc(name,'/') || StrOcc(name,':') || StrOcc(name,'*') || StrOcc(name,'?')) return R3_EACCES;
  path=R3Join(k->path,name);
  try {
    if (!R3PickOk(path)) ok=FALSE;
    else if (StrOcc(name,'~') && R3There(k->path,TRUE)) {	//FAT has a second, short name with one for long names
      mask=R3Join(k->path,"*");
      list=FilesFind(mask);
      for (d=list;d && StrICmp(d->name,name);d=d->next);
      if (!d) ok=FALSE;
      DirTreeDel(list);
      Free(mask);
      mask=NULL;
    }
    if (!ok) res=R3_EACCES;
    else if (R3There(path,FALSE)) {
      if (k=R3PickAdd(w,path,FALSE)) {
	k->read=TRUE;
	res=k->num;
      } else
	res=R3_ENOMEM;
    }
  } catch {
    Free(mask);
    Free(path);
  }
  Free(path);
  return res;
}

I64 R3PickRead(CR3Proc *p,CR3Pick *k,CR3Picked *io)
{
  CDirEntry de;
  U8 *buf;
  I64 size;
  if (!(0<=io->size<=R3K_SIZE_MAX) || io->size && !R3UserOk(p,io->buf,io->size,TRUE)) return R3_EFAULT;
  if (!R3There(k->path,FALSE,&de)) return -1;
  size=R3FileLen(k->path,de.size);
  if (de.size>R3K_SIZE_MAX || size>R3K_SIZE_MAX) return R3_ENOMEM;
  if (size<0 || !io->size) return size;	//Only how long it is
  if (!(buf=FileRead(k->path,&size))) return -1;
  R3Arm(p);
  MemCpy(io->buf,buf,MinI64(size,io->size));
  Free(buf);
  return size;
}

I64 R3PickWrite(CR3Proc *p,CR3Pick *k,CR3Picked *io)
{//To the one file that the person named. 1: done, 0: not
  U8 *buf,*dir;
  I64 res=0;
  if (!(0<=io->size<=R3F_SIZE_MAX) || io->size && !R3UserOk(p,io->buf,io->size)) return R3_EFAULT;
  buf=R3IoBuf(p->win,io->size+1);
  MemCpy(buf,io->buf,io->size);
  dir=R3DirOf(k->path);
  try
    if (R3There(dir,TRUE) && !FileFind(k->path,,FUF_JUST_DIRS) && DocWallAdd(k->path))
      res=FileWrite(k->path,buf,io->size)!=0;
  catch
    Free(dir);
  Free(dir);
  R3IoFree(p->win);
  return res;
}

I64 R3PickPut(CR3Proc *p,CR3Pick *k,CR3Picked *io,U8 *name)
{//A new file or folder in a new folder. Nothing that is there changes, not even what it made itself
  U8 *path,*s,*buf=NULL;
  I64 n=StrLen(name),res=1,base=StrLen(k->path)+1;
  Bool dir=FALSE;
  if (!(0<=io->size<=R3F_SIZE_MAX) || io->size && !R3UserOk(p,io->buf,io->size)) return R3_EFAULT;
  if (n && name[n-1]=='/') {
    name[--n]=0;
    dir=TRUE;
  }
  if (!n || !R3PathOk(name) || n>2 && !StrICmp(name+n-2,".Z")) return R3_EACCES;
  path=MStrPrint("%s/%s",k->path,name);
  if (StrLen(path)>=STR_LEN) {
    Free(path);
    return R3_EACCES;
  }
  if (!dir) {
    buf=R3IoBuf(p->win,io->size+1);
    MemCpy(buf,io->buf,io->size);
  }
  try {
  if (!R3There(k->path,TRUE) || FileFind(path,,FUF_Z_OR_NOT_Z)) res=0;
  for (s=path+base;*s && res==1;s++)	//The folders on the way
    if (*s=='/') {
      *s=0;
      if (!R3There(path,TRUE))
	if (k->files>=R3K_NEW_FILES) res=R3_ENOMEM;
	else {
	  R3DirMk(path);
	  if (R3There(path,TRUE)) k->files++;	//Only what is there counts
	  else res=0;
	}
      *s='/';
    }
  if (res==1)
    if (k->files>=R3K_NEW_FILES || !dir && k->bytes+io->size>R3K_NEW_SIZE) res=R3_ENOMEM;
    else {
      if (dir) {
	R3DirMk(path);
	res=R3There(path,TRUE);
      } else
	res=FileWrite(path,buf,io->size)!=0;
      if (res || !dir && R3There(path,FALSE)) {//Also one that is there only in part
	k->files++;
	if (!dir) k->bytes+=io->size;
      }
    }
  } catch
    Free(path);
  R3IoFree(p->win);
  Free(path);
  return res;
}

I64 R3PickInfo(CR3Proc *p,CR3Pick *k,CR3Picked *io,I64 user)
{
  CDirEntry de;
  U8 *st=StrLastOcc(k->path,"/")+1;
  Bool res;
  if (!R3UserOk(p,user,sizeof(CR3Picked),TRUE) || !(0<io->size<=0x10000) || !R3UserOk(p,io->buf,io->size,TRUE))
    return R3_EFAULT;
  if (!*st) st=k->path;	//A whole drive
  res=R3There(k->path,k->dir,&de);
  R3Arm(p);
  MemCpy(io->buf,st,MinI64(StrLen(st),io->size-1));
  io->buf[MinI64(StrLen(st),io->size-1)]=0;
  io->size=de.size;
  io->attr=de.attr;
  io->date=de.datetime;
  if (k->dir) io->attr|=RS_ATTR_DIR;
  MemCpy(user,io,sizeof(CR3Picked));
  return res;
}

I64 R3Picked(CR3Proc *p,I64 what,I64 num,I64 user)
{
  CR3Win *w=p->win;
  CR3Picked io;
  CR3Pick *k;
  CR3Give *g;
  U8 *name=NULL,*look;
  I64 res;
  if (w->shell || w->strange) return R3_EACCES;	//A source from elsewhere: see Parts.HC
  R3KeptForget(w);	//That may read the disk, and others run meanwhile
  R3Arm(p);
  MemSet(&io,0,sizeof(CR3Picked));
  if (user) {
    if (!R3UserOk(p,user,sizeof(CR3Picked))) return R3_EFAULT;
    MemCpy(&io,user,sizeof(CR3Picked));	//Once. From here only this copy counts
  }
  switch (what) {	//Those without a number of a file
    case R3K_ANSWER: return R3PickAnswer(w);
    case R3K_ONE:    return R3OneOpen(w);
    case R3K_KEPT:   return R3KeptSave(w);
    case R3K_GIVEN:
      R3KeptLoad(w);	//So that one in both has one number
      do {
	for (g=r3_gives;g && (g->task!=Fs || g->task_num!=Fs->task_num);g=g->next);
	if (g) {
	  res=0;
	  if (R3PickOk(g->file) && (R3There(g->file,FALSE) || R3There(g->file,TRUE)) &&
		(k=R3PickAdd(w,g->file,R3There(g->file,TRUE)))) {
	    res=k->num;
	    k->read=w->held=TRUE;
	  }
	  g->task=NULL;		//Taken
	  R3GiveDel(NULL);
	  if (res) return res;
	}
      } while (g);
      return 0;
    case R3K_NEXT:
      R3KeptLoad(w);
      for (k=w->picks;k;k=k->next)
	if (k->kept && k->num>num) {
	  w->held=TRUE;
	  return k->num;
	}
      return 0;
  }
  if (what==R3K_ASK_SAVE || what==R3K_ASK_NEW || what==R3K_SUB || what==R3K_PUT)
    if (!(name=R3Copy(p,io.name,R3K_NAME_MAX))) return R3_EFAULT;
  try {
  if (what==R3K_ASK_FILE || what==R3K_ASK_DIR || what==R3K_ASK_AROUND || what==R3K_ASK_SAVE || what==R3K_ASK_NEW)
    res=R3PickAsk(p,what,num,name);
  else if (!(k=R3PickNum(w,num))) res=R3_EBADF;
  else {
    res=R3_EACCES;	//It has the number, but not for this
    switch (what) {
      case R3K_INFO:
	res=R3PickInfo(p,k,&io,user);
	break;
      case R3K_READ:
	if (!k->dir && k->read) res=R3PickRead(p,k,&io);
	break;
      case R3K_LIST:
	if (k->dir && !k->new) res=R3PickList(p,k,&io);
	break;
      case R3K_SUB:
	if (k->dir && !k->new) res=R3PickSub(w,k,name);
	break;
      case R3K_WRITE:
	if (k->save && (res=R3PickWrite(p,k,&io))==1) k->read=TRUE;	//Its own now
	break;
      case R3K_PUT:
	if (k->new) res=R3PickPut(p,k,&io,name);
	break;
      case R3K_CLOSE:
	if (k->kept) w->kept_new=TRUE;
	R3PickDel(w,k);
	res=0;
	break;
      case R3K_KEEP:
	if (!k->new && R3MayKeep(w)) {
	  R3KeptLoad(w);	//Else what is remembered already would be lost
	  if (k->kept!=(io.size!=0)) w->kept_new=TRUE;
	  k->kept=io.size!=0;
	  res=0;
	}
	break;
      case R3K_SHOW:
	if (k->new && !k->shown && Fs==sys_focus_task && !Unattended("a folder to look at")) {
	  k->shown=TRUE;
	  look=WinNewLook;
	  User("WinBorder(ON);WinTitle(\"Files\");%sDocClear;Explorer(\"%Q\");Exit;\n",look,k->path);
	  Free(look);
	  res=0;
	}
	break;
      default:
	res=R3_ENOSYS;
    }
  }
  } catch
    Free(name);
  Free(name);
  return res;
}
;
