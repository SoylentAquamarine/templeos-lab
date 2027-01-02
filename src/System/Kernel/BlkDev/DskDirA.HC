U0 DskOpIn()
{//Something begins that changes a disk in several steps: a file is written, a name or folder made, deleted or moved.
//Until DskOpOut this task isn't ended (5 s at most), and Ctrl-Alt-C waits: see KTask.HC and Sched.HC. They may be
//nested. Each DskOpIn that came back needs its DskOpOut, after an exception too.
  CTask *task=Fs;
  while (TRUE) {
    if (!task->fs_wr) {
      if (Bt(&task->task_flags,TASKf_KILL_TASK)) Yield;	//It is to be ended: here, not in the middle
      task->fs_wr_end=0;
    }
    task->fs_wr++;
    lock fs_writes++;
    //Counted first and asked then: who shuts the door and then finds the count at 0 has
    //nobody inside. One inside another one (fs_wr>1) never waits: the outer one is counted
    if (task->fs_wr!=1 || !fs_shut) return;
    if (!(*fs_shut)()) return;
    task->fs_wr--;	//Shut for this task: out of the counts, wait, ask again
    lock fs_writes--;
    Sleep(50);
  }
}

U0 DskOpOut()
{
  CTask *task=Fs;
  if (task->fs_wr>0) {	//0: TaskEnd took it out, its time was over, and then the task's task_end_cb threw
    task->fs_wr--;
    lock fs_writes--;
  }
  if (!task->fs_wr && Bt(&task->task_flags,TASKf_KILL_TASK)) Yield;	//Its end waited for this
  BreakLate;	//Throws, if a Ctrl-Alt-C came. Nothing after this
}

Bool DskOpStop()
{//For a long operation that can undo what it did, between its steps: should it do that now? The task is to be
//ended, Ctrl-Alt-C was pressed, or the shutdown lets nobody write. Inside another operation: never.
  CTask *task=Fs;
  if (task->fs_wr!=1) return FALSE;
  if (Bt(&task->task_flags,TASKf_KILL_TASK)) return TRUE;
  if (!Bt(&task->task_flags,TASKf_BREAK_LOCKED)) {
    if (Bt(&task->task_flags,TASKf_PENDING_BREAK)) return TRUE;
  }
  if (!fs_shut) return FALSE;
  return (*fs_shut)();
}

Bool DirNew1(CDrv *dv,U8 *cur_dir,CDirEntry *tmpde,Bool free_old_chain)
{//Makes a directory entry in the directory from a $LK,"CDirEntry",A="MN:CDirEntry"$ node.
  switch (dv->fs_type) {
    case FSt_REDSEA:
      return RedSeaDirNew(dv,cur_dir,tmpde,free_old_chain);
    case FSt_FAT32:
      return FAT32DirNew(dv,cur_dir,tmpde,free_old_chain);
    default:
      PrintErr("File System Not Supported\n");
      return FALSE;
  }
}

Bool DirNew(CDrv *dv,U8 *cur_dir,CDirEntry *tmpde,Bool free_old_chain=TRUE)
{
  Bool res=FALSE,in=FALSE;
  try {
    DskOpIn;
    in=TRUE;
    res=DirNew1(dv,cur_dir,tmpde,free_old_chain);
  } catch
    if (in) {
      in=FALSE;	//Once: an exception in here runs it again
      DskOpOut;
    }
  DskOpOut;
  return res;
}

U0 DirEntryDel(CDirEntry *tmpde)
{//Free node returned from $LK,"FilesFind",A="MN:FilesFind"$().  Doesn't Free user_data.
//Does not change the directory on disk.
  if (tmpde) {
    Free(tmpde->full_name);
    Free(tmpde);
  }
}

U0 DirEntryDel2(CDirEntry *tmpde)
{//Free node returned from $LK,"FilesFind",A="MN:FilesFind"$().  Frees user_data
//Does not change the directory on disk.
  if (tmpde) {
    Free(tmpde->full_name);
    Free(tmpde->user_data);
    Free(tmpde);
  }
}

U0 DirTreeDel(CDirEntry *tmpde)
{//Free tree returned from $LK,"FilesFind",A="MN:FilesFind"$().  Doesn't Free user_data.
//Does not change the directory on disk.
  CDirEntry *tmpde2;
  while (tmpde) {
    tmpde2=tmpde->next;
    if (tmpde->sub)
      DirTreeDel(tmpde->sub);
    DirEntryDel(tmpde);
    tmpde=tmpde2;
  }
}

U0 DirTreeDel2(CDirEntry *tmpde)
{//Free tree returned from $LK,"FilesFind",A="MN:FilesFind"$().  Frees user_data
//Does not change the directory on disk.
  CDirEntry *tmpde2;
  while (tmpde) {
    tmpde2=tmpde->next;
    if (tmpde->sub)
      DirTreeDel2(tmpde->sub);
    DirEntryDel2(tmpde);
    tmpde=tmpde2;
  }
}

I64 DirEntryCompareName(CDirEntry *e1,CDirEntry *e2)
{
  U8 buf1[CDIR_FILENAME_LEN],buf2[CDIR_FILENAME_LEN],
	buf3[CDIR_FILENAME_LEN],buf4[CDIR_FILENAME_LEN];
  I64 d1=0,d2=0;
  if (e1->attr & RS_ATTR_DIR)
    d1=1;
  if (e2->attr & RS_ATTR_DIR)
    d2=1;
  if (d1!=d2)
    return d2-d1;
  else {
    StrCpy(buf1,e1->name);
    StrCpy(buf2,e2->name);
    FileExtRem(buf1,buf3);
    FileExtRem(buf2,buf4);
    if (d1=StrCmp(buf3,buf4))
      return d1;
    return StrCmp(buf1,buf2);
  }
}

I64 DirEntryCompareClus(CDirEntry *e1,CDirEntry *e2)
{
  return e1->clus-e2->clus;
}

#define SK_NAME		0
#define SK_CLUS	1

U0 DirFilesSort(CDirEntry **_tmpde,I64 key)
{
  I64 i,cnt;
  CDirEntry *tmpde=*_tmpde,*tmpde1,**sort_buf;
  if (tmpde) {
    cnt=LinkedLstCnt(tmpde);
    if (cnt>1) {
      sort_buf=MAlloc(cnt*sizeof(U8 *));
      i=0;
      tmpde1=tmpde;
      while (tmpde1) {
	sort_buf[i++]=tmpde1;
	tmpde1=tmpde1->next;
      }
      switch [key] {
	case SK_NAME:
	  QSortI64(sort_buf,cnt,&DirEntryCompareName);
	  break;
	case SK_CLUS:
	  QSortI64(sort_buf,cnt,&DirEntryCompareClus);
	  break;
      }
      tmpde=sort_buf[0];
      *_tmpde=tmpde;
      for (i=0;i<cnt-1;i++) {
	tmpde1=sort_buf[i];
	tmpde1->next=sort_buf[i+1];
      }
      tmpde1=sort_buf[i];
      tmpde1->next=NULL;
      Free(sort_buf);

      tmpde1=tmpde;
      while (tmpde1) {
	if (tmpde1->sub)
	  DirFilesSort(&tmpde1->sub,key);
	tmpde1=tmpde1->next;
      }
    } else
      if (tmpde->sub)
	DirFilesSort(&tmpde->sub,key);
  }
}

CDirEntry *DirFilesFlatten(CDirEntry *tmpde,CDirEntry **_res,I64 fuf_flags)
{//Returns last node
  CDirEntry *tmpde1;
  Bool del;
  if (tmpde)
    while (TRUE) {
      tmpde1=tmpde->next;
      if (!(tmpde->attr&RS_ATTR_DIR)||!(fuf_flags&FUF_JUST_FILES)) {
	_res=*_res=tmpde;
	del=FALSE;
      } else
	del=TRUE;
      if (tmpde->sub) {
	_res=DirFilesFlatten(tmpde->sub,_res,fuf_flags);
	tmpde->sub=NULL;
      }
      if (del)
	DirEntryDel(tmpde);
      if (tmpde1)
	tmpde=tmpde1;
      else
	break;
    }
  *_res=NULL;
  return _res;
}

U0 PutFileLink(U8 *filename,U8 *full_name=NULL,I64 line=0,Bool plain_text=FALSE)
{//Put $LK,"DolDoc",A="FI:::/System/Help/DolDocOverview.DD"$ file,line link to StdOut, $LK,"DocPut",A="MN:DocPut"$.
  U8 *st;
  if (!filename) return;
  if (IsRaw) {
    if (line)
      "%s,%04d",filename,line;
    else
      "%s",filename;
  } else {
//LK_DOC,LK_DOC_ANCHOR,LK_DOC_FIND,LK_DOC_LINE
    if (filename[0]=='A'&&filename[2]==':') {
      if (line) //See $LK,"SpriteEdText",A="MN:SpriteEdText"$()
	"$$LK,\"%$$Q,%04d\",A=\"AL:%$$Q,%d\"$$",filename+3,line,filename+3,line;
      else
	"$$LK,\"%$$Q\",A=\"AI:%$$Q\"$$",filename+3,filename+3;
    } else {
      if (!full_name)
	full_name=st=FileNameAbs(filename);
      else
	st=NULL;
      if (plain_text) {
	if (line)
	  "$$LK,\"%$$Q,%04d\",A=\"PL:%$$Q,%d\"$$",filename,line,full_name,line;
	else
	  "$$LK,\"%$$Q\",A=\"PI:%$$Q\"$$",filename,full_name;
      } else {
	if (line)
	  "$$LK,\"%$$Q,%04d\",A=\"FL:%$$Q,%d\"$$",filename,line,full_name,line;
	else
	  "$$LK,\"%$$Q\",A=\"FI:%$$Q\"$$",filename,full_name;
      }
      Free(st);
    }
  }
}

U0 PutDirLink(U8 *dirname,U8 *full_name=NULL)
{//Put $LK,"DolDoc",A="FI:::/System/Help/DolDocOverview.DD"$ dir macro to StdOut, $LK,"DocPut",A="MN:DocPut"$.
  U8 *st,*cmd;
  if (!dirname) return;
  if (IsRaw)
    "%s",dirname;
  else {
    if (!full_name)
      full_name=st=DirNameAbs(dirname);
    else
      st=NULL;
//A name from a disk can hold $$ and quotation marks. Protect it twice: as a text in Calico C, and that in a command
    cmd=MStrPrint("Cd(\"%$$Q\");Dir;\n",full_name);
    "$$MA,T=\"%$$Q\",LM=\"%$$Q\"$$",dirname,cmd;
    Free(cmd);
    Free(st);
  }
}

Bool DirOnPath(CDirEntry *parent,I64 first,I64 c)
{//Compare clusters, not names. The starting folder has no parent entry in this tree.
  if (first==c) return TRUE;
  while (parent) {
    if (parent->clus==c) return TRUE;
    parent=parent->parent;
  }
  return FALSE;
}
