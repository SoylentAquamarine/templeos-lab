//Shared by the tree manager and Files. Both pass absolute paths.
//Only conditions stop at the first && or || that decides: a stored or returned one runs both
//sides. So the checks here that guard something are written as ifs.
Bool FMCanWrite(U8 *path)
{
  CDrv *dv=Let2Drv(*path,FALSE);
  if (dv && (dv->fs_type==FSt_REDSEA || dv->fs_type==FSt_FAT32) &&
	DrvIsWritable(*path)!=NULL) return TRUE;
  return FALSE;
}

Bool FMWriteCheck(U8 *path)
{
  if (FMCanWrite(path)) return TRUE;
  PopUpOk("Read-only or unavailable drive.");
  return FALSE;
}

U8 *FMJoin(U8 *dir,U8 *name)
{
  if (dir[StrLen(dir)-1]=='/')
    return MStrPrint("%s%s",dir,name);
  return MStrPrint("%s/%s",dir,name);
}

CDirEntry *FMChildren(U8 *mask)
{//Nonrecursive FilesFind includes the self and parent records on RedSea and FAT.
  CDirEntry *head=FilesFind(mask),**link=&head,*p;
  while (p=*link) {
    if (!StrCmp(p->name,".") || !StrCmp(p->name,"..")) {
      *link=p->next;
      DirEntryDel(p);
    } else
      link=&p->next;
  }
  return head;
}

Bool FMConfirm(U8 *verb,U8 *path)
{
  U8 *safe=MStrUtil(path,SUF_SAFE_DOLLAR),*msg=MStrPrint("%s %s?\n",verb,safe);
  Bool ok=PopUpCancelOk(msg);
  Free(msg);
  Free(safe);
  return ok;
}

Bool FMSameDisk(U8 *path,I64 id)
{//id: the DrvId of this path's letter when the person saw what is there. A stick can be swapped while a
//window is open or a question is on the screen. The letter and even the names can be the same then.
  if (DrvId(*path)==id) return TRUE;
  PopUpOk("This drive was pulled out, or another disk has its letter now.\nNothing more is changed.\n");
  return FALSE;
}

Bool FMLeafOK(U8 *name)
{//Del takes a mask. Never let one name select multiple objects.
  return FileNameChk(name) && StrCmp(name,".") && StrCmp(name,"..") && StrCmp(name,"~") &&
	*name!='!' && *name!=' ' && name[StrLen(name)-1]!=' ' &&
	!StrFirstOcc(name,";*?/:");
}

Bool FMEqualFiles(U8 *src,U8 *dst)
{//CopySingle doesn't report every block I/O failure. Read back before removing a source.
  I64 n=0,m=0;
  U8 *a,*b;
  CFile *f,*g;
  Bool ok;
  if (!FileFind(src,,FUF_JUST_FILES) || !FileFind(dst,,FUF_JUST_FILES))
    return FALSE;
  if (FileAttr(src)==FileAttr(dst)) {
    f=FOpen(src,"r");
    g=FOpen(dst,"r");
    ok=FALSE;
    if (f && g && FSize(f)==FSize(g)) ok=TRUE;
    a=MAlloc(BLK_SIZE);
    b=MAlloc(BLK_SIZE);
    if (ok) n=FSize(f);
    while (ok && n>0) {
      if (!FBlkRead(f,a) || !FBlkRead(g,b) || MemCmp(a,b,MinI64(n,BLK_SIZE))) ok=FALSE;
      n-=BLK_SIZE;
    }
    FClose(f);
    FClose(g);
  } else {//Renaming to or from .Z can change the representation.
    a=FileRead(src,&n);
    b=FileRead(dst,&m);
    ok=FALSE;
    if (a && b && n==m && !MemCmp(a,b,n)) ok=TRUE;
  }
  Free(a);
  Free(b);
  return ok;
}

U0 FMHideLike(U8 *src,U8 *dst)
{//A copied folder is hidden if the first one is. Files take the mark along by themselves.
  CDirEntry de;
  Bool (*hide)(U8 *name,Bool on);
  hide=FMKernelFun("FileHide");
  if (!hide || !FileFind(src,&de)) return;
  Free(de.full_name);
  if (de.attr&RS_ATTR_HIDDEN) (*hide)(dst,TRUE);
}

I64 FMHiddenIn(CDirEntry *p)
{//How many hidden files and folders are in this tree?
  I64 n=0;
  while (p) {
    if (p->attr&RS_ATTR_HIDDEN) n++;
    n+=FMHiddenIn(p->sub);
    p=p->next;
  }
  return n;
}

Bool FMCopyEntry(U8 *src,U8 *dst,Bool dir,Bool verify,I64 src_id,I64 dst_id)
{
  CDirEntry *head,*p;
  U8 *mask,*child;
  Bool ok;
  if (!FMSameDisk(src,src_id) || !FMSameDisk(dst,dst_id)) return FALSE;
  if (FileFind(dst)) {
    if (dir!=ToBool(FileFind(dst,,FUF_JUST_DIRS))) {
      PopUpOk("A file and a folder cannot replace each other.");
      return FALSE;
    }
    if (dir) {
      if (!FMConfirm("Merge into",dst)) return FALSE;
    } else if (!FMConfirm("Overwrite",dst)) return FALSE;
    if (!FMSameDisk(src,src_id) || !FMSameDisk(dst,dst_id)) return FALSE;
  } else if (dir) {
    if (!DirMk(dst)) return FALSE;
    FMHideLike(src,dst);
  }
  if (!dir) {
    if (!CopySingle(src,dst)) return FALSE;
    if (verify) return FMEqualFiles(src,dst);
    return TRUE;
  }

  mask=FMJoin(src,"*");
  head=p=FMChildren(mask);
  Free(mask);
  ok=TRUE;
  while (p && ok) {
    child=FMJoin(dst,p->name);
    ok=FALSE;
    if (FMLeafOK(p->name))
      ok=FMCopyEntry(p->full_name,child,ToBool(p->attr&RS_ATTR_DIR),verify,src_id,dst_id);
    Free(child);
    p=p->next;
  }
  DirTreeDel(head);
  return ok;
}

Bool FMRemoveCopied(U8 *src,U8 *dst,Bool dir,I64 src_id,I64 dst_id)
{//Recheck before removal. A fresh DelTree could also delete newly arrived files.
  CDirEntry *head,*p;
  U8 *mask,*child;
  Bool ok=TRUE;
  if (dir) {
    if (!FileFind(dst,,FUF_JUST_DIRS)) return FALSE;
    mask=FMJoin(src,"*");
    head=p=FMChildren(mask);
    Free(mask);
    while (p && ok) {
      child=FMJoin(dst,p->name);
      ok=FALSE;
      if (FMLeafOK(p->name))
	ok=FMRemoveCopied(p->full_name,child,ToBool(p->attr&RS_ATTR_DIR),src_id,dst_id);
      Free(child);
      p=p->next;
    }
    DirTreeDel(head);
  } else
    ok=FMEqualFiles(src,dst);
  if (!ok || !FMSameDisk(src,src_id) || !FMSameDisk(dst,dst_id)) return FALSE;
  //Del counts only files, even when it successfully removes a directory.
  Del(src,FALSE,dir);
  return !FileFind(src);
}

Bool FMInside(U8 *src,U8 *dst)
{//Is dst src itself, or something in it? On FAT whatever the capitals, elsewhere only exactly.
  I64 n=StrLen(src);
  U8 *st;
  Bool res=FALSE;
  if (StrLen(dst)>=n && (!dst[n] || dst[n]=='/')) {
    st=StrNew(dst);
    st[n]=0;
    res=!StrCmp(src,st) || FileSame(src,st);
    Free(st);
  }
  return res;
}

Bool FMTransfer(U8 *src,U8 *dst,Bool move,I64 src_id=0,I64 dst_id=0)
{//The numbers: see FMSameDisk. 0: what is there now.
  I64 n=StrLen(src);
  U8 *tmp;
  Bool ok,dir,old;
  if (!src_id) src_id=DrvId(*src);
  if (!dst_id) dst_id=DrvId(*dst);
  if (!FMSameDisk(src,src_id) || !FMSameDisk(dst,dst_id)) return FALSE;
  if (move && FileSame(src,dst) && StrCmp(src,dst)) {
//Only the capitals change. For FAT it's one file, so go by way of another name.
    tmp=FileCaseTmp(src);
    ok=FALSE;
    if (FileFind(tmp)) PopUpOk("Choose a different name.");
    else if (FMTransfer(src,tmp,TRUE,src_id,dst_id)) ok=FMTransfer(tmp,dst,TRUE,src_id,dst_id);
    Free(tmp);
    return ok;
  }
  if (move && !FMWriteCheck(src)) return FALSE;	//Copying from a CD is fine
  if (!FMWriteCheck(dst)) return FALSE;
  if (n<=3 || StrOcc(src,';') || StrOcc(dst,';') || !FMLeafOK(StrLastOcc(src,"/")+1) ||
	!FMLeafOK(StrLastOcc(dst,"/")+1) || !FileFind(src) ||
	FMInside(src,dst)) {
    PopUpOk("Choose a different name or destination outside the source.");
    return FALSE;
  }
  dir=FileFind(src,,FUF_JUST_DIRS);
  old=Silent;
  ok=FMCopyEntry(src,dst,dir,move,src_id,dst_id);
  if (ok && move)
    ok=FMRemoveCopied(src,dst,dir,src_id,dst_id);
  Silent(old);
  if (!ok) PopUpOk("Transfer incomplete. Check both locations.");
  return ok;
}

#include "RecycleBin"

U0 FMRemove(U8 *path,Bool dir,Bool for_good=FALSE,I64 id=0)
{//Into the Recycle Bin, or for_good after a question. id: see FMSameDisk. 0: what is there now.
  Bool old;
  I64 why,n;
  U8 *verb="Delete for good:",*st;
  CDirEntry *head;
  if (!id) id=DrvId(*path);
  if (StrLen(path)<=3 || StrOcc(path,';') || !FMSameDisk(path,id) || !FMWriteCheck(path)) return;
  if (!FMLeafOK(StrLastOcc(path,"/")+1)) {
    PopUpOk("Unsafe deletion mask.");
    return;
  }
  if (!FileFind(path) || dir!=ToBool(FileFind(path,,FUF_JUST_DIRS))) {
    PopUpOk("Selection changed. Refresh and select again.");
    return;
  }
  if (StrLen(path)>=3+StrLen(BIN_DIR) && !StrNICmp(path+3,BIN_DIR,StrLen(BIN_DIR)))
    for_good=TRUE;	//It is in the bin, or is the bin
  if (!for_good) {
    if (BinSystem(path)) {
      if (!FMConfirm("The system may need this. Delete",path) || !FMSameDisk(path,id)) return;
    }
    why=BinThrow(path);
    if (why==BIN_OK) return;
    if (why==BIN_NO_FAT) verb="This drive has no Recycle Bin. Delete for good:";
    else verb="The Recycle Bin can't take it, is the drive full? Delete for good:";
  }
  n=0;
  if (dir) {
    st=FMJoin(path,"*");
    head=FilesFind(st,FUF_RECURSE);
    n=FMHiddenIn(head);
    DirTreeDel(head);
    Free(st);
  }
  if (n) st=MStrPrint("Hidden files inside: %d. %s",n,verb);
  else st=StrNew(verb);
  if (FMConfirm(st,path) && FMSameDisk(path,id)) {
    old=Silent;
    if (dir) DelTree(path);
    else Del(path);
    Silent(old);
    if (FileFind(path)) PopUpOk("Could not remove the entire selection.");
  }
  Free(st);
}

U0 FMNameDialog(U8 *dir,CDirEntry *source=NULL,I64 id=0)
{//id: see FMSameDisk. 0: what is there now.
  CEdFileName fn;
  U8 *dst;
  if (!FMWriteCheck(dir) || StrOcc(dir,';')) return;
  *fn.name=0;
  if (!id) id=DrvId(*dir);
  if (source) StrCpy(fn.name,source->name);
  if (DocForm(&fn,,,"Enter a name. Esc accepts, Shift-Esc cancels.\n") && *fn.name) {
    if (!FMLeafOK(fn.name)) {
      PopUpOk("Enter a single valid name.");
      return;
    }
    if (!FMSameDisk(dir,id)) return;
    dst=FMJoin(dir,fn.name);
    if (source) {
      if (StrCmp(source->name,fn.name))
	FMTransfer(source->full_name,dst,TRUE,id,id);
    } else if (FileFind(dst) || !DirMk(dst))
      PopUpOk("Cannot create folder. Check the name and free space.");
    Free(dst);
  }
}
