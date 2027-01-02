//Commands.HC - the Command Prompt's commands that only read. A new one is a function and a CmdpAdd line at
//the end. Which files may be seen is the walled terminal's business (Ring3/Term.HC and Host.HC): keys,
//passwords and the log stay closed here in the same way.

#define CMDP_TYPE_MAX	0x1000000	//type shows files up to 16 MB

//================================ Paths

U8 *CmdpShort(U8 *path)
{//The walled terminal's checks don't list a folder with a longer path: refuse it here, with a message
  if (path && StrLen(path)>R3F_NAME_MAX) {
    Free(path);
    return NULL;
  }
  return path;
}

U8 *CmdpAbs(CCmdp *c,U8 *name)
{//What a typed name means, whole, as C:/Home/a.TXT. NULL: it isn't for here. Nothing is said. Free it
  U8 *st,*s,*dir=NULL;
  I64 d;
  if (!*name || StrLen(name)>R3F_NAME_MAX) return NULL;
  st=StrNew(name);
  for (s=st;*s;s++)
    if (*s=='\\') *s='/';
  if (st[1]==':' && st[2]!='/') {//D:a.TXT is seen from where we were on D
    d=ToUpper(*st)-'A';
    if (0<=d<26) {
      if (ToUpper(*c->w->cwd)==ToUpper(*st)) dir=c->w->cwd;
      else dir=c->dirs[d];
    }
    if (dir) {
      s=StrNew(st+2);
      if (!*s) {
	Free(s);
	s=StrNew(".");
      }
      Free(st);
      return CmdpShort(R3ShellAbs(c->w,s,dir));
    }
  }
  return CmdpShort(R3ShellAbs(c->w,st));
}

U0 CmdpRefused(CCmdp *c,U8 *name)
{//Why CmdpAbs said NULL
  if (name[1]==':' && 'A'<=ToUpper(*name)<='Z' && !Let2Drv(ToUpper(*name),FALSE))
    CmdpPrint(c,"There is no drive %c:.\n",ToUpper(*name));
  else
    CmdpPrint(c,"\"%s\" can't be used here.\nIt is not a name a file can have, or the path is too long, or it is\nkept closed (keys, passwords, the log).\n",name);
}

Bool CmdpIsDir(U8 *path)
{
  CDirEntry de;
  if (!Let2Drv(*path,FALSE)) return FALSE;
  if (StrLen(path)==3) return TRUE;	//C:/
  MemSet(&de,0,sizeof(CDirEntry));
  if (!FileFind(path,&de,FUF_JUST_DIRS)) return FALSE;
  Free(de.full_name);
  return TRUE;
}

Bool CmdpFile(U8 *path,CDirEntry *de)
{//Is there such a file, packed or not? de->full_name has its true name: free that
  MemSet(de,0,sizeof(CDirEntry));
  return StrLen(path)>3 && FileFind(path,de,FUF_Z_OR_NOT_Z|FUF_JUST_FILES);
}

U8 *CmdpTrueCase(U8 *path)
{//The folder's names as the disk writes them: cd home says C:\Home. Free it
  U8 *res=StrNew(path),*s,*e;
  I64 ch;
  CDirEntry de;
  for (s=res+3;*s;s=e) {
    for (e=s;*e && *e!='/';e++);
    ch=*e;
    *e=0;
    MemSet(&de,0,sizeof(CDirEntry));
    if (FileFind(res,&de,FUF_JUST_DIRS)) {
      if (!StrICmp(de.name,s)) MemCpy(s,de.name,e-s);
      Free(de.full_name);
    }
    *e=ch;
    if (ch) e++;
  }
  return res;
}

U0 CmdpGoTo(CCmdp *c,U8 *path)
{//path is a folder, and now the one we are in. Frees path
  I64 d=ToUpper(*c->w->cwd)-'A';
  if (0<=d<26) {
    Free(c->dirs[d]);
    c->dirs[d]=StrNew(c->w->cwd);
  }
  Free(c->w->cwd);
  c->w->cwd=CmdpTrueCase(path);
  Free(path);
}

//================================ Words for numbers

#define CMDP_COUNT_MAX	0x2000000	//Sectors, 16 GB. Counting the free room of more takes too long

I64 CmdpFree(CDrv *dv)
{//Bytes free, -1 if we can't say, -2 if it would take reading the whole FAT of a big drive
  I64 res=-1;
  if (dv->fs_type!=FSt_FAT32 && dv->fs_type!=FSt_REDSEA) return -1;
  try {
    if (dv->fs_type==FSt_FAT32 && dv->fat_bits!=12 && dv->fat_bits!=16 && dv->fis && dv->fis->free_clus!=0xFFFFFFFF)
      res=dv->fis->free_clus*dv->spc*BLK_SIZE;
    else if (dv->size>CMDP_COUNT_MAX)
      res=-2;
    else
      res=DrvUnused(Drv2Let(dv));
  } catch
    Fs->catch_except=TRUE;
  return res;
}

U0 CmdpStamp(CCmdp *c,CDate t)
{//01/02/2027  01:20 AM
  CDateStruct ds;
  I64 h;
  U8 *m="AM";
  Date2Struct(&ds,t);
  h=ds.hour;
  if (h>=12) m="PM";
  h%=12;
  if (!h) h=12;
  CmdpPrint(c,"%02d/%02d/%04d  %02d:%02d %s",ds.mon,ds.day_of_mon,ds.year,h,ds.min,m);
}

//================================ Lists of files

U8 *CmdpLeaf(CDirEntry *de)
{
  U8 *st=StrLastOcc(de->full_name,"/");
  if (st) return st+1;
  return de->name;
}

I64 CmdpCompare(I64 e1,I64 e2)
{//Folders first, then by name
  CDirEntry *a=e1(CDirEntry *),*b=e2(CDirEntry *);
  I64 da=a->attr&RS_ATTR_DIR,db=b->attr&RS_ATTR_DIR;
  if (da!=db) {
    if (da) return -1;
    return 1;
  }
  return StrICmp(CmdpLeaf(a),CmdpLeaf(b));
}

CDirEntry **CmdpList(CCmdp *c,U8 *dir,U8 *mask,CDirEntry **_list,I64 *_n,Bool hidden=FALSE)
{//What is in the folder and fits the mask, sorted. Only what the walled terminal shows.
//Free the array, and *_list with DirTreeDel
  U8 *all=R3Join(dir,"*");
  CDirEntry *list=R3TermFiles(c->w,all),*de,**res;
  I64 n=0;
  Free(all);
  if (!StrCmp(mask,"*.*")) mask="*";		//As in DOS: everything
  for (de=list;de;de=de->next) n++;
  res=MAlloc((n+1)*sizeof(CDirEntry *));
  n=0;
  for (de=list;de;de=de->next)
    if ((hidden || !(de->attr&RS_ATTR_HIDDEN)) && CmdpMatch(mask,CmdpLeaf(de)))
      res[n++]=de;
  if (n>1) QSortI64(res(I64 *),n,&CmdpCompare);
  *_list=list;
  *_n=n;
  return res;
}

Bool CmdpWild(U8 *name)
{
  return StrOcc(name,'*') || StrOcc(name,'?');
}

Bool CmdpSplit(CCmdp *c,U8 *name,U8 **_dir,U8 **_mask)
{//Music/*.txt as the folder and the mask. FALSE: it can't be, and that was said. Free both
  U8 *st=StrNew(name),*s,*dir=NULL,*mask;
  for (s=st;*s;s++)
    if (*s=='\\') *s='/';
  if (s=StrLastOcc(st,"/")) {
    mask=StrNew(s+1);
    s[1]=0;
  } else if (st[1]==':') {
    mask=StrNew(st+2);
    st[2]=0;
  } else {
    mask=StrNew(st);
    StrCpy(st,".");
  }
  if (CmdpWild(st)) CmdpPut(c,"* and ? can only be in the last part of a name.\n");
  else if (!(dir=CmdpAbs(c,st))) CmdpRefused(c,name);
  else if (!CmdpIsDir(dir)) {
    s=CmdpShow(st);
    if (StrLen(s)>1 && s[StrLen(s)-1]=='\\') s[StrLen(s)-1]=0;
    CmdpPrint(c,"There is no folder called %s.\n",s);
    Free(s);
    Free(dir);
    dir=NULL;
  }
  Free(st);
  if (!dir) {
    Free(mask);
    mask=NULL;
  }
  *_dir=dir;
  *_mask=mask;
  return dir!=NULL;
}

//================================ dir

U0 CmdpDirLong(CCmdp *c,CDirEntry **a,I64 n,U8 *dir)
{
  I64 i,files=0,folders=0,bytes=0,free;
  CDrv *dv;
  for (i=0;i<n && !CmdpStopped(c);i++) {
    CmdpStamp(c,a[i]->datetime+local_time_offset);
    if (a[i]->attr&RS_ATTR_DIR) {
      CmdpPut(c,"    <DIR>          ");
      folders++;
    } else {
      CmdpPrint(c,"%18,d ",a[i]->size);
      files++;
      bytes+=a[i]->size;
    }
    CmdpPut(c,CmdpLeaf(a[i]));
    CmdpPut(c,"\n");
  }
  if (c->stop) return;
  free=-1;
  if (dv=Let2Drv(*dir,FALSE)) free=CmdpFree(dv);
  if (files==1) CmdpPrint(c,"%15d file   %14,d bytes\n",files,bytes);
  else CmdpPrint(c,"%15d files  %14,d bytes\n",files,bytes);
  if (folders==1) CmdpPrint(c,"%15d folder ",folders);
  else CmdpPrint(c,"%15d folders",folders);
  if (free>=0) CmdpPrint(c," %14,d bytes free",free);
  else if (free==-2) CmdpPut(c,"    (free room not counted on a big drive)");
  CmdpPut(c,"\n");
}

U0 CmdpDirWide(CCmdp *c,CDirEntry **a,I64 n)
{//Only names, in columns. A folder is in [ ]
  I64 i,w=0,per,len;
  U8 *st;
  for (i=0;i<n;i++) {
    len=StrLen(CmdpLeaf(a[i]));
    if (a[i]->attr&RS_ATTR_DIR) len+=2;
    w=MaxI64(w,len);
  }
  w+=2;
  per=MaxI64(1,(c->cols-1)/w);
  for (i=0;i<n && !CmdpStopped(c);i++) {
    if (a[i]->attr&RS_ATTR_DIR) st=MStrPrint("[%s]",CmdpLeaf(a[i]));
    else st=StrNew(CmdpLeaf(a[i]));
    len=StrLen(st);
    CmdpPut(c,st);
    Free(st);
    if (i%per==per-1 || i==n-1) CmdpPut(c,"\n");
    else
      while (len++<w) CmdpPut(c," ");
  }
}

I64 CmdpUnusable(U8 *dir)
{//How many names in the folder CalicOS can't use here (another system made them)
  U8 *all=R3Join(dir,"*");
  CDirEntry *list=FilesFind(all),*de;
  I64 n=0;
  Free(all);
  for (de=list;de;de=de->next)
    if (StrCmp(de->name,".") && StrCmp(de->name,"..") && !(de->attr&RS_ATTR_HIDDEN) &&
	  !R3PathOk(de->name)) n++;
  DirTreeDel(list);
  return n;
}

U0 CmdpDir(CCmdp *c,CCmdpLine *a)
{
  U8 *path=NULL,*dir=NULL,*mask=NULL,*name=".",*show;
  CDirEntry de,*list=NULL,**ar;
  I64 n;
  Bool hidden=FALSE;
  if (a->argc>1) {
    CmdpPut(c,"dir lists one folder or name at a time.\nA name with a space goes in double quotes.\n");
    return;
  }
  if (a->argc) name=a->argv[0];
  if (CmdpWild(name)) {
    CmdpSplit(c,name,&dir,&mask);
  } else if (!(path=CmdpAbs(c,name))) CmdpRefused(c,name);
  else if (CmdpIsDir(path)) {
    dir=StrNew(path);
    mask=StrNew("*");
  } else if (CmdpFile(path,&de)) {//One file, hidden or not
    dir=R3DirOf(de.full_name);
    mask=StrNew(CmdpLeaf(&de));
    Free(de.full_name);
    hidden=TRUE;
  } else CmdpPrint(c,"There is no file or folder called %s.\n",name);
  if (dir) {
    ar=CmdpList(c,dir,mask,&list,&n,hidden);
    c->paging=Bt(&a->switches,'p'-'a');
    show=CmdpShow(dir);
    CmdpPrint(c," Folder %s\n\n",show);
    Free(show);
    if (!n && StrCmp(mask,"*") && StrCmp(mask,"*.*")) CmdpPrint(c,"No file here fits %s.\n",mask);
    else if (Bt(&a->switches,'w'-'a')) CmdpDirWide(c,ar,n);
    else CmdpDirLong(c,ar,n,dir);
    if (!hidden && !c->stop) {
      n=CmdpUnusable(dir);
      if (n==1) CmdpPut(c,"1 name can't be used here and isn't shown.\n");
      else if (n) CmdpPrint(c,"%d names can't be used here and aren't shown.\n",n);
    }
    Free(ar);
    DirTreeDel(list);
  }
  Free(mask);
  Free(dir);
  Free(path);
}

//================================ cd and drives

U0 CmdpPwd(CCmdp *c)
{
  U8 *show=CmdpShow(c->w->cwd);
  CmdpPrint(c,"%s\n",show);
  Free(show);
}

U0 CmdpCd(CCmdp *c,CCmdpLine *a)
{
  U8 *path,*name;
  CDirEntry de;
  if (!a->argc) {
    CmdpPwd(c);
    return;
  }
  name=a->argv[0];
  if (a->argc>1) {
    CmdpPut(c,"cd goes to one folder. A name with a space goes in double quotes,\nas in: cd \"My Notes\"\n");
    return;
  }
  if (StrOcc(name,'*') || StrOcc(name,'?')) CmdpPut(c,"cd needs the whole name of the folder, without * or ?.\n");
  else if (!(path=CmdpAbs(c,name))) CmdpRefused(c,name);
  else if (CmdpIsDir(path)) CmdpGoTo(c,path);
  else {
    if (CmdpFile(path,&de)) {
      CmdpPrint(c,"%s is a file, not a folder. To read it: type %s\n",name,name);
      Free(de.full_name);
    } else
      CmdpPrint(c,"There is no folder called %s.\n",name);
    Free(path);
  }
}

U0 CmdpDriveTo(CCmdp *c,CCmdpLine *a)
{//C: or D:
  I64 d;
  U8 *path;
  if (!CmdpIsDrive(a->word) || a->argc) {
    CmdpPut(c,"To go to another drive type its letter and a colon, alone, as in: D:\n");
    return;
  }
  d=ToUpper(*a->word)-'A';
  if (!Let2Drv(d+'A',FALSE)) {
    CmdpPrint(c,"There is no drive %c:.\n",d+'A');
    return;
  }
  if (ToUpper(*c->w->cwd)==d+'A') return;
  if (c->dirs[d] && CmdpIsDir(c->dirs[d])) path=StrNew(c->dirs[d]);
  else path=MStrPrint("%c:/",d+'A');
  CmdpGoTo(c,path);
}

U0 CmdpDrives(CCmdp *c,CCmdpLine *a)
{
  I64 l,free,usb=0,(*usb_let)();
  CDrv *dv;
  CBlkDev *usb_bd=NULL;
  U8 *kind,*model,*fs;
  if (a->argc) {
    CmdpPut(c,"drives takes nothing after it.\n");
    return;
  }
  if (usb_let=FMKernelFun("UsbLet")) usb=(*usb_let)();
  if (usb && (dv=Let2Drv(usb,FALSE))) usb_bd=dv->bd;
  CmdpPut(c,"Drive  Kind   Format              Free          Name\n");
  for (l='A';l<='Z' && !CmdpStopped(c);l++) {
    if ((dv=Let2Drv(l,FALSE)) && !Bt(&dv->fs_type,FStf_DISABLE)) {
    kind="Disk";
    if (dv->bd==usb_bd) kind="USB";
    else if (dv->bd->type==BDT_RAM) kind="RAM";
    else if (dv->fs_type==FSt_ISO9660) kind="CD";
    fs=MStrPrint("%Z",dv->fs_type&FSG_TYPE_MASK,"ST_DRV_TYPES");
    model=NULL;
    free=-1;
    try {
      model=DrvModelNum(l);
      free=CmdpFree(dv);
    } catch
      Fs->catch_except=TRUE;
    CmdpPrint(c,"%c:     %-6s %-8s",l,kind,fs);
    if (free>=0) CmdpPrint(c,"%20,d bytes free",free);
    else if (free==-2) CmdpPrint(c,"%31s","(not counted)  ");
    else CmdpPrint(c,"%31s","");
    if (model) CmdpPrint(c,"  %s",model);
    CmdpPut(c,"\n");
    Free(model);
    Free(fs);
    }
  }
}

//================================ type

Bool CmdpDocName(U8 *path)
{//A document or a source: text, with pictures behind a 0
  U8 *st=StrNew(path),*dot;
  Bool res=FALSE;
  if (IsDotZ(st)) st[StrLen(st)-2]=0;
  if (dot=StrLastOcc(st,".")) res=LstMatch(dot+1,"DD\0HC\0HH\0",LMF_EXACT|LMF_IGNORE_CASE)>=0;
  Free(st);
  return res;
}

U0 CmdpType(CCmdp *c,CCmdpLine *a)
{
  U8 *path,*name,*text=NULL,buf[CMDP_W],*s,*end;
  CDirEntry de;
  I64 size=0,i,n;
  if (!a->argc) {
    CmdpPut(c,"Which file? For instance: type letter.txt\n");
    return;
  }
  if (a->argc>1) {
    CmdpPut(c,"type shows one file. A name with a space goes in double quotes,\nas in: type \"my letter.txt\"\n");
    return;
  }
  name=a->argv[0];
  if (StrOcc(name,'*') || StrOcc(name,'?')) {
    CmdpPut(c,"type shows one file: give its whole name, without * or ?.\n");
    return;
  }
  if (!(path=CmdpAbs(c,name))) {
    CmdpRefused(c,name);
    return;
  }
  if (CmdpIsDir(path)) CmdpPrint(c,"%s is a folder. dir lists what is in it.\n",name);
  else if (!CmdpFile(path,&de)) CmdpPrint(c,"There is no file called %s.\n",name);
  else {
    if (de.size>CMDP_TYPE_MAX) CmdpPrint(c,"%s is too big to show: %,d bytes.\n",name,de.size);
    else {
      try
	text=FileRead(de.full_name,&size);
      catch {
	Fs->catch_except=TRUE;
	CmdpPrint(c,"%s couldn't be read. It may be damaged.\n",name);
      }
      if (text) {
	n=StrLen(text);
	if (size>CMDP_TYPE_MAX) CmdpPrint(c,"%s is too big to show: %,d bytes.\n",name,size);
	else if (n<size && !CmdpDocName(de.full_name)) CmdpPrint(c,"%s isn't a text file.\n",name);
	else {
	  c->paging=Bt(&a->switches,'p'-'a');
	  //A piece at a time, so Ctrl-C is looked at
	  for (s=text,end=text+n;s<end && !CmdpStopped(c);s+=i) {
	    i=MinI64(end-s,CMDP_W-1);
	    MemCpy(buf,s,i);
	    buf[i]=0;
	    CmdpPut(c,buf);
	  }
	  if (c->col && !c->stop) CmdpPut(c,"\n");
	}
	Free(text);
      }
    }
    Free(de.full_name);
  }
  Free(path);
}

//================================ The rest

Bool CmdpAlone(CCmdp *c,CCmdpLine *a)
{//The command takes nothing after it
  if (!a->argc) return TRUE;
  CmdpPrint(c,"%s takes nothing after it.\n",a->word);
  return FALSE;
}

U0 CmdpClsCmd(CCmdp *c,CCmdpLine *a)
{
  if (CmdpAlone(c,a)) CmdpCls(c);
}

U0 CmdpDate(CCmdp *c,CCmdpLine *a)
{
  CDateStruct ds;
  if (!CmdpAlone(c,a)) return;
  Date2Struct(&ds,Now);
  CmdpPrint(c,"The date is %Z %02d/%02d/%04d.\n",ds.day_of_week,"ST_DAYS_OF_WEEK",ds.mon,ds.day_of_mon,ds.year);
}

U0 CmdpTime(CCmdp *c,CCmdpLine *a)
{
  CDateStruct ds;
  I64 h;
  U8 *m="AM";
  if (!CmdpAlone(c,a)) return;
  Date2Struct(&ds,Now);
  h=ds.hour;
  if (h>=12) m="PM";
  h%=12;
  if (!h) h=12;
  CmdpPrint(c,"The time is %02d:%02d:%02d %s.\n",h,ds.min,ds.sec,m);
}

U0 CmdpVersion(CCmdp *c)
{
  CmdpPrint(c,"CalicOS Command Prompt, version %s%s\n",SysExportSt("calicos_ver"),SysExportSt("calicos_build"));
}

U0 CmdpVer(CCmdp *c,CCmdpLine *a)
{
  if (CmdpAlone(c,a)) CmdpVersion(c);
}

U0 CmdpBytes(CCmdp *c,I64 n)
{
  if (n>=1024*1024*1024) CmdpPrint(c,"%0.1f GB",n/1073741824.0);
  else CmdpPrint(c,"%d MB",n>>20);
}

U0 CmdpMem(CCmdp *c,CCmdpLine *a)
{
  I64 used=sys_code_bp->used_u8s,all=sys_code_bp->alloced_u8s;
  if (!CmdpAlone(c,a)) return;
  if (sys_data_bp) {
    used+=sys_data_bp->used_u8s;
    all+=sys_data_bp->alloced_u8s;
  }
  if (sys_high_bp) {
    used+=sys_high_bp->used_u8s;
    all+=sys_high_bp->alloced_u8s;
  }
  CmdpPut(c,"Memory for CalicOS: ");
  CmdpBytes(c,all);
  CmdpPut(c,"\n            in use: ");
  CmdpBytes(c,used);
  CmdpPut(c,"\n              free: ");
  CmdpBytes(c,all-used);
  CmdpPut(c,"\n");
}

U0 CmdpExit(CCmdp *c,CCmdpLine *a)
{
  if (CmdpAlone(c,a)) c->quit=TRUE;
}

CmdpAdd("cd","chdir",&CmdpCd,"","cd [folder]","Goes to a folder. Alone, says where you are.","cd Notes");
CmdpAdd("C:","",&CmdpDriveTo,"","C:","Goes to another drive.","D:");
CmdpAdd("cls","",&CmdpClsCmd,"","cls","Empties the window.","cls");
CmdpAdd("date","",&CmdpDate,"","date","Shows the date.","date");
CmdpAdd("dir","",&CmdpDir,"wp","dir [name] [/w] [/p]","Lists a folder. /w in columns, /p a page at a time.","dir *.txt /p");
CmdpAdd("drives","",&CmdpDrives,"","drives","Shows the drives and the room on them.","drives");
CmdpAdd("exit","",&CmdpExit,"","exit","Closes the window.","exit");
CmdpAdd("help","",&CmdpHelp,"","help [command]","Shows the commands, or more about one.","help dir");
CmdpAdd("mem","",&CmdpMem,"","mem","Shows how much memory is in use.","mem");
CmdpAdd("time","",&CmdpTime,"","time","Shows the time.","time");
CmdpAdd("type","",&CmdpType,"p","type file [/p]","Shows a text file. /p a page at a time.","type letter.txt");
CmdpAdd("ver","",&CmdpVer,"","ver","Shows the version.","ver");
