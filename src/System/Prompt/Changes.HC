//Changes.HC - the Command Prompt's commands that change files: copy, move, ren, del, md and rd.
//
//Every path that is changed goes through the walled terminal's checks (R3ShellAbs by CmdpAbs, and
//R3ShellMay): keys, passwords, the log and what the system needs stay closed. Every name also has to pass
//FMLeafOK, as Del takes a mask: to it "!a" means every file but a. Copying is the kernel's (CopySingle),
//moving on one drive too (FileMove), deleting goes to the Recycle Bin where the system's own does.
//Replacing and deleting ask first, and No comes first in the question.

#define CMDP_SYSTEM	"Nothing can be changed there from here: it belongs to the system, or things in it\nrun by themselves.\n"

//================================ Checks

Bool CmdpAsk(CCmdp *c,U8 *what,U8 *st,U8 *to)
{//The question in the prompt's own window, for a start without a desktop: a window of its own can't be
//opened there. Only the word yes and Enter do it: No is the answer to everything else. What was typed or
//pasted ahead is thrown away first
  I64 ch,sc,n=0;
  U8 word[8],*line;
  if (Unattended("a change to files") || Fs!=sys_focus_task) return FALSE;	//Nobody there to ask
  CmdpPrint(c,"The command line wants to %s\n  %s\n",what,st);
  if (to) {
    CmdpPrint(c,"to\n  %s\n",to);
    if (FileFind(to,,FUF_Z_OR_NOT_Z)) CmdpPut(c,"There is such a file already. It would be replaced.\n");
  }
  Sleep(300);
  c->keys_n=0;
  while (ScanKey(&ch,&sc));
  word[0]=0;
  while (TRUE) {
    line=CmdpLineAt(c,c->lines-1);
    StrPrint(line,"Type yes and press Enter to do it (No): %s",word);
    c->col=StrLen(line);
    while (!ScanKey(&ch,&sc))
      Sleep(20);
    if (ch=='\n' || ch==CH_ESC) break;
    if (ch==CH_CTRLC || ch==CH_SHIFT_ESC) {
      c->stop=TRUE;
      if (ch==CH_SHIFT_ESC) c->quit=TRUE;
      break;
    }
    if (ch==CH_BACKSPACE) {
      if (n) word[--n]=0;
    } else if (' '<=ch<127 && n<sizeof(word)-1) {
      word[n++]=ch;
      word[n]=0;
    }
  }
  CmdpPut(c,"\n");
  return ch=='\n' && !StrICmp(word,"yes");
}

Bool CmdpYes(CCmdp *c,U8 *what,U8 *st,U8 *to=NULL)
{//The person says yes by hand, in a window of its own: nothing typed or pasted ahead can answer. Without a
//window (tests) the question is written down, and the answer is the one that was given to CmdpRun
  if (c->headless) {
    if (to) CmdpPrint(c,"[asks: %s | %s | %s]\n",what,st,to);
    else CmdpPrint(c,"[asks: %s | %s]\n",what,st);
    return c->yes;
  }
  if (CmdpNoDesktop)
    return CmdpAsk(c,what,st,to);
  return R3ShellAsk(what,st,to);
}

Bool CmdpMayPath(CCmdp *c,U8 *path)
{//May this file or folder be changed, made or taken away? Nothing is said
  if (StrLen(path)<=3 || StrLen(path)>R3F_NAME_MAX || !FMLeafOK(StrLastOcc(path,"/")+1)) return FALSE;
  if (!StrNICmp(path+3,"RecycleBin",10) && (!path[13] || path[13]=='/')) return FALSE;	//Its own window
  return R3ShellMay(c->w,path);
}

Bool CmdpMayFolder(CCmdp *c,U8 *path)
{//The same for a whole folder with what is in it
  if (!CmdpMayPath(c,path)) return FALSE;
  return R3FolderOk(path);
}

Bool CmdpWritable(CCmdp *c,U8 *path)
{
  if (FMCanWrite(path)) return TRUE;
  CmdpPrint(c,"Drive %c: can't be written to. It is read-only, or of a kind that CalicOS only reads.\n",*path);
  return FALSE;
}

Bool CmdpSameDisk(CCmdp *c,U8 *path,I64 id)
{//Is it still the disk that we looked at? A stick can be changed while a question waits
  if (DrvId(*path)==id) return TRUE;
  CmdpPrint(c,"Drive %c: was pulled out, or another disk has its letter now.\n",*path);
  return FALSE;
}

Bool CmdpParentThere(CCmdp *c,U8 *path)
{
  U8 *dir=R3DirOf(path);
  Bool res=CmdpIsDir(dir);
  if (!res) CmdpPut(c,"The folder it should be in isn't there.\n");
  Free(dir);
  return res;
}

Bool CmdpInIt(CCmdp *c,U8 *dir)
{//Are we in this folder, or in one inside it?
  I64 n=StrLen(dir);
  return !StrNICmp(c->w->cwd,dir,n) && (!c->w->cwd[n] || c->w->cwd[n]=='/');
}

U0 CmdpSayPath(CCmdp *c,U8 *fmt,U8 *path)
{//A message with one path in it, shown with \ in place of /
  U8 *show=CmdpShow(path);
  CmdpPrint(c,fmt,show);
  Free(show);
}

//================================ Ctrl-C in the middle of one big file

U0 CmdpWatch(CCmdp *c)
{//Runs beside a command that copies, in a window. At Ctrl-C the kernel's copy stops between two pieces, as at
//Ctrl-Alt-C: it gives the room of the unfinished file back and throws 'Break'
  I64 key=Char2ScanCode('c');
  Bool sent=FALSE;
  while (TRUE) {
    if (!c->copying) sent=FALSE;
    else {
      if (sys_focus_task==c->task && Bt(kbd.down_bitmap,SC_CTRL) && !Bt(kbd.down_bitmap,SC_ALT) &&
	    Bt(kbd.down_bitmap,key))
	c->stop=TRUE;
      //The key may be up again before the writing begins, while the file is still being read: remembered
      if (c->stop && !sent && c->task->fs_wr>0) {
	LBts(&c->task->task_flags,TASKf_PENDING_BREAK);
	sent=TRUE;
      }
    }
    Sleep(20);
  }
}

U0 CmdpWatchEnd(CCmdp *c)
{//The command is done
  if (c->watch) Kill(c->watch);
  c->watch=NULL;
  c->copying=FALSE;
}

Bool CmdpSayOn(CCmdp *c)
{//After Ctrl-C nothing is written any more: let what follows through, which says how far it got. Give what
//this returns to CmdpSayOff
  Bool res=c->stop;
  c->stop=FALSE;
  return res;
}

U0 CmdpSayOff(CCmdp *c,Bool stop)
{
  c->stop=stop;
}

//================================ One file

I64 CmdpCopyFile(CCmdp *c,U8 *src,U8 *dst)
{//1: copied. 0: not, and that was said. -1: stopped, and nothing is left of this one
  CDirEntry de,was;
  Bool had;
  I64 res=0,size=0,free=-1,src_id=DrvId(*src),dst_id=DrvId(*dst);
  CDrv *dv;
  if (CmdpStopped(c)) return -1;
  if (CmdpFile(src,&de)) {
    size=de.size;
    Free(de.full_name);
  }
  had=FileFind(dst,&was,FUF_JUST_FILES);
  if (had) Free(was.full_name);
  try {
    if (!DocWalled(src) || DocWallAdd(dst)) {	//What a program wrote stays marked as that
      if (!c->headless && !c->watch) c->watch=Spawn(&CmdpWatch,c,"Copy watch",,Fs);
      c->copying=TRUE;
      res=CopySingle(src,dst);
    }
  } catch {
    Fs->catch_except=TRUE;
    res=0;
    if (Fs->except_ch=='Break') {
      c->stop=TRUE;
      //It may have come when the file was written whole (a packed or unpacked copy, the last piece): then
      //it is there, and counts. An unfinished one is gone, and what was there before is as it was
      if (FileFind(dst,&de,FUF_JUST_FILES)) {
	res=!had || de.clus!=was.clus;
	Free(de.full_name);
      }
    }
  }
  c->copying=FALSE;
  LBtr(&Fs->task_flags,TASKf_PENDING_BREAK);
  if (res) return 1;
  if (c->stop) return -1;
  if (CmdpSameDisk(c,src,src_id) && CmdpSameDisk(c,dst,dst_id)) {
    if (dv=Let2Drv(*dst,FALSE)) free=CmdpFree(dv);
    if (free>=0 && free<size)
      CmdpPrint(c,"There isn't enough room on drive %c:. %,d bytes are free, %,d are needed.\n",*dst,free,size);
    else
      CmdpSayPath(c,"%s couldn't be copied. Is the drive full, or is something damaged?\n",src);
  }
  return 0;
}

Bool CmdpDelFile(U8 *path)
{//One exact file, for good. Never a mask: the callers have looked at its name with FMLeafOK
  if (!FMLeafOK(StrLastOcc(path,"/")+1)) return FALSE;
  return Del(path,FALSE,FALSE,FALSE)>0;
}

U0 CmdpTakeOld(U8 *old)
{//The file that a newer one replaced under another spelling (.Z or not): into the bin, or away
  if (BinThrow(old)!=BIN_OK) CmdpDelFile(old);
}

//================================ Folders with what is in them

U0 CmdpMarkTree(CDirEntry *de,U8 *dst)
{//A folder moves by its name alone: what a program wrote in it stays marked as that under the new one
  U8 *to;
  for (;de;de=de->next)
    if (StrCmp(de->name,".") && StrCmp(de->name,"..")) {
      to=R3Join(dst,de->name);
      if (de->attr&RS_ATTR_DIR) CmdpMarkTree(de->sub,to);
      else if (DocWalled(de->full_name)) DocWallAdd(to);
      Free(to);
    }
}

class CCmdpTree
{
  I64	done,all,left;	//Files copied, files there are, names that can't be used
  Bool	bad;		//Something failed or was stopped
};

I64 CmdpTreeFiles(CDirEntry *de)
{
  I64 n=0;
  for (;de;de=de->next)
    if (StrCmp(de->name,".") && StrCmp(de->name,"..")) {
      if (de->attr&RS_ATTR_DIR) n+=CmdpTreeFiles(de->sub);
      else n++;
    }
  return n;
}

U0 CmdpTreeWalk(CCmdp *c,CDirEntry *de,U8 *dst,CCmdpTree *t)
{//Make in dst what is in the list. Every new path goes through the checks again
  U8 *to,*ok;
  for (;de && !t->bad;de=de->next)
    if (StrCmp(de->name,".") && StrCmp(de->name,"..")) {
      to=R3Join(dst,de->name);
      ok=NULL;
      if (StrLen(to)<=R3F_NAME_MAX) ok=R3ShellAbs(c->w,StrNew(to));
      if (!ok || !CmdpMayPath(c,to)) t->left++;
      else if (CmdpStopped(c)) t->bad=TRUE;
      else if (de->attr&RS_ATTR_DIR) {
	if (!FileFind(to,,FUF_JUST_DIRS) && !DirMk(to)) {
	  CmdpSayPath(c,"The folder %s couldn't be made. Is the drive full?\n",to);
	  t->bad=TRUE;
	} else {
	  if (de->attr&RS_ATTR_HIDDEN) TreeHide(to);
	  CmdpTreeWalk(c,de->sub,to,t);
	}
      } else {
	if (CmdpCopyFile(c,de->full_name,to)>0) t->done++;
	else t->bad=TRUE;
      }
      Free(ok);
      Free(to);
    }
}

CDirEntry *CmdpTreeList(U8 *dir)
{
  U8 *mask=R3Join(dir,"*");
  CDirEntry *res=FilesFind(mask,FUF_RECURSE);
  Free(mask);
  return res;
}

Bool CmdpTreeOk(CCmdp *c,U8 *src,U8 *dst,CDirEntry *list)
{//May this folder be copied or moved to there?
  if (R3Secret(list)) CmdpPut(c,"There are keys or passwords in it. The Command Prompt doesn't copy or move those.\n");
  else if (FMInside(src,dst) || !StrICmp(src,dst)) CmdpPut(c,"A folder can't go into itself.\n");
  else if (FileFind(dst,,FUF_Z_OR_NOT_Z))
    CmdpSayPath(c,"There is something called %s already. The folder needs a new name there.\n",dst);
  else if (!CmdpMayFolder(c,dst)) CmdpPut(c,CMDP_SYSTEM);
  else if (CmdpWritable(c,dst)) return CmdpParentThere(c,dst);
  return FALSE;
}

U0 CmdpTreeCopy(CCmdp *c,U8 *src,U8 *dst)
{//copy /s: src is a folder, dst the one to make
  CDirEntry *list=CmdpTreeList(src);
  CCmdpTree t;
  Bool stop;
  MemSet(&t,0,sizeof(CCmdpTree));
  if (CmdpTreeOk(c,src,dst,list)) {
    t.all=CmdpTreeFiles(list);
    if (!DirMk(dst)) CmdpSayPath(c,"The folder %s couldn't be made. Is the drive full?\n",dst);
    else {
      CmdpTreeWalk(c,list,dst,&t);
      stop=CmdpSayOn(c);
      if (t.bad) CmdpPrint(c,"Stopped: %d of %d files were copied.\n",t.done,t.all);
      else if (t.done==1) CmdpPut(c,"1 file copied.\n");
      else CmdpPrint(c,"%d files copied.\n",t.done);
      if (t.left) CmdpPrint(c,"Left out, because their names can't be used here: %d.\n",t.left);
      CmdpSayOff(c,stop);
    }
  }
  DirTreeDel(list);
}

//================================ copy and move

U0 CmdpMoveFolder(CCmdp *c,U8 *src,U8 *dst)
{//A folder to a new name or place. On one drive only the name moves
  CDirEntry *list=NULL;
  CCmdpTree t;
  I64 src_id=DrvId(*src),dst_id=DrvId(*dst);
  Bool stop;
  MemSet(&t,0,sizeof(CCmdpTree));
  if (!CmdpMayFolder(c,src)) CmdpPut(c,CMDP_SYSTEM);
  else if (CmdpInIt(c,src)) CmdpPut(c,"You are in that folder. Go out of it first: cd ..\n");
  else if (CmdpWritable(c,src)) {
    list=CmdpTreeList(src);
    if (CmdpTreeOk(c,src,dst,list)) {
      if (*src==*dst) CmdpMarkTree(list,dst);
      if (*src==*dst && BinMove(src,dst)) CmdpPut(c,"1 folder moved.\n");
      else if (DirMk(dst)) {//Copy, look that it is all there, take the old one away
	t.all=CmdpTreeFiles(list);
	CmdpTreeWalk(c,list,dst,&t);
	stop=CmdpSayOn(c);
	if (t.bad || t.left)
	  CmdpSayPath(c,"Not everything could be copied. %s stays as it was.\n",src);
	else if (CmdpSameDisk(c,src,src_id) && CmdpSameDisk(c,dst,dst_id) &&
	      FMRemoveCopied(src,dst,TRUE,src_id,dst_id))
	  CmdpPut(c,"1 folder moved.\n");
	else
	  CmdpPut(c,"It was copied, but not all of the old folder could be taken away.\n");
	CmdpSayOff(c,stop);
      } else
	CmdpPut(c,"It couldn't be moved. Is the drive full?\n");
    }
    DirTreeDel(list);
  }
}

I64 CmdpMoveFile(CCmdp *c,U8 *src,U8 *dst,Bool over)
{//1: moved. 0: not, and that was said. -1: stopped
  U8 *tmp;
  I64 res;
  if (CmdpStopped(c)) return -1;
  if (!over && *src==*dst) {
    if (DocWalled(src) && !DocWallAdd(dst)) {
      CmdpSayPath(c,"%s couldn't be moved.\n",src);
      return 0;
    }
    if (StrCmp(src,dst) && !StrICmp(src,dst)) {//Only the capitals: by way of another name
      tmp=FileCaseTmp(src);
      res=0;
      if (!FileFind(tmp) && BinMove(src,tmp))
	if (!(res=BinMove(tmp,dst))) {//Back to the old name
	  if (!BinMove(tmp,src)) {
	    CmdpSayPath(c,"It couldn't be renamed, and not back either. It is now called %s.\n",tmp);
	    Free(tmp);
	    return 0;
	  }
	}
      Free(tmp);
      if (res) return 1;
      CmdpSayPath(c,"%s couldn't be renamed.\n",src);
      return 0;
    }
    if (BinMove(src,dst)) return 1;
  }
  if ((res=CmdpCopyFile(c,src,dst))<=0) return res;
  if (FMEqualFiles(src,dst) && CmdpDelFile(src)) return 1;
  CmdpSayPath(c,"%s was copied, but the old one couldn't be taken away.\n",src);
  return 0;
}

U0 CmdpCount(CCmdp *c,I64 done,I64 n,Bool move)
{//How it ended
  U8 *word="copied";
  Bool stop=CmdpSayOn(c);
  if (move) word="moved";
  if (stop && done<n) CmdpPrint(c,"Stopped: %d of %d files were %s.\n",done,n,word);
  else if (done<n) CmdpPrint(c,"%d of %d files %s.\n",done,n,word);
  else if (done==1) CmdpPrint(c,"1 file %s.\n",word);
  else CmdpPrint(c,"%d files %s.\n",done,word);
  CmdpSayOff(c,stop);
}

U8 *CmdpTarget(CCmdp *c,U8 *dir,U8 *real)
{//The file in dir with the name of real, if it may be made or replaced. NULL: no. Free it
  U8 *res=R3Join(dir,StrLastOcc(real,"/")+1),*ok=NULL;
  if (StrLen(res)<=R3F_NAME_MAX) ok=R3ShellAbs(c->w,StrNew(res));
  if (ok && CmdpMayPath(c,res) && !FileFind(res,,FUF_JUST_DIRS)) {
    Free(ok);
    return res;
  }
  Free(ok);
  Free(res);
  return NULL;
}

Bool CmdpTwins(CCmdp *c,CDirEntry **ar,I64 m)
{//a.txt and a.txt.Z are one name, .Z only says that it is packed: the second one moved or copied would
//take the first one's place. Said, and TRUE, if two of the files are such a pair
  I64 i,j,n,n2;
  U8 *a,*b;
  for (i=0;i<m;i++) {
    a=StrLastOcc(ar[i]->full_name,"/")+1;
    n=StrLen(a);
    if (IsDotZ(a)) n-=2;
    for (j=i+1;j<m;j++) {
      b=StrLastOcc(ar[j]->full_name,"/")+1;
      n2=StrLen(b);
      if (IsDotZ(b)) n2-=2;
      if (n==n2) {
	if (!StrNICmp(a,b,n)) {
	  CmdpPrint(c,"%s and %s would be one file there: .Z only says that it is packed.\n",a,b);
	  CmdpPut(c,"Nothing was changed. Give them one at a time.\n");
	  return TRUE;
	}
      }
    }
  }
  return FALSE;
}

U0 CmdpMany(CCmdp *c,U8 *from,U8 *dir,U8 *mask,U8 *dst,Bool move)
{//copy and move of the files that fit a mask, into the folder dst
  CDirEntry *list=NULL,**ar,old;
  I64 n,i,m=0,over=0,done=0,res,src_id=DrvId(*dir),dst_id=DrvId(*dst);
  U8 *to,*what,*word="copy",*show=CmdpShow(dst),**other,*there;
  ar=CmdpList(c,dir,mask,&list,&n);
  for (i=0;i<n;i++)
    if (!(ar[i]->attr&RS_ATTR_DIR)) ar[m++]=ar[i];
  other=CAlloc(m*sizeof(U8 *)+1);	//Older files there under the other spelling, .Z or not
  there=CAlloc(m+1);			//Which had a file there when we looked: only those may be replaced
  if (move) word="move";
  if (!m) CmdpPrint(c,"No file fits %s.\n",from);
  else if (!CmdpIsDir(dst))
    CmdpPrint(c,"There is no folder called %s to put them in.\n",show);
  else if (!StrICmp(dir,dst)) CmdpPrint(c,"They are there already.\n");
  else if (CmdpTwins(c,ar,m)) {}
  else if (CmdpWritable(c,dst) && (!move || CmdpWritable(c,dir))) {
    res=1;
    for (i=0;i<m && res;i++) {
      if (!(to=CmdpTarget(c,dst,ar[i]->full_name)) || move && !CmdpMayPath(c,ar[i]->full_name)) {
	CmdpPut(c,CMDP_SYSTEM);
	res=0;
      } else {
	MemSet(&old,0,sizeof(CDirEntry));
	if (FileFind(to,&old,FUF_Z_OR_NOT_Z|FUF_JUST_FILES)) {
	  over++;
	  there[i]=TRUE;
	  if (StrICmp(old.full_name,to)) other[i]=StrNew(old.full_name);
	  Free(old.full_name);
	}
      }
      Free(to);
    }
    if (res && over) {
      what=MStrPrint("%s %d files to %s, and replace %d there that have the same name. The first is",
	    word,m,dst,over);
      if (!CmdpYes(c,what,ar[0]->full_name)) {
	CmdpPut(c,"Nothing was changed.\n");
	res=0;
      }
      Free(what);
    }
    if (res && CmdpSameDisk(c,dir,src_id) && CmdpSameDisk(c,dst,dst_id)) {
      for (i=0;i<m && !CmdpStopped(c);i++) {
	if (!(to=CmdpTarget(c,dst,ar[i]->full_name))) break;
	if (!there[i] && FileFind(to,,FUF_Z_OR_NOT_Z|FUF_JUST_FILES)) {//Made while the question waited
	  CmdpSayPath(c,"%s has appeared meanwhile. It was left as it is, and nothing further was done.\n",to);
	  Free(to);
	  break;
	}
	if (move) res=CmdpMoveFile(c,ar[i]->full_name,to,FileFind(to,,FUF_Z_OR_NOT_Z|FUF_JUST_FILES));
	else res=CmdpCopyFile(c,ar[i]->full_name,to);
	Free(to);
	if (res<=0) break;
	if (other[i] && CmdpMayPath(c,other[i])) CmdpTakeOld(other[i]);
	CmdpPrint(c,"%s\n",CmdpLeaf(ar[i]));
	done++;
      }
      CmdpCount(c,done,m,move);
    }
  }
  for (i=0;i<m;i++) Free(other[i]);
  Free(other);
  Free(there);
  Free(show);
  Free(ar);
  DirTreeDel(list);
}

#define CMDP_UNPACKED	"A name that ends in .Z says that the file is packed, and this one isn't: it couldn't be\nread. copy packs it under such a name.\n"

U0 CmdpOne(CCmdp *c,U8 *name,U8 *src,U8 *dst,Bool move)
{//copy and move of one file. dst may be a folder. Neither is freed
  CDirEntry de,old;
  U8 *real=NULL,*to=NULL,*other=NULL,*what;
  I64 src_id,dst_id,res;
  Bool over=FALSE,same=FALSE;
  if (!CmdpFile(src,&de)) {
    CmdpPrint(c,"There is no file called %s.\n",name);
    return;
  }
  real=de.full_name;	//With its .Z, if it has one
  if (CmdpIsDir(dst)) to=R3Join(dst,StrLastOcc(real,"/")+1);
  else {
    to=StrNew(dst);
    if (move && IsDotZ(real) && !IsDotZ(to)) {//Only the name moves: it stays packed
      Free(to);
      to=MStrPrint("%s.Z",dst);
    }
  }
  src_id=DrvId(*real);
  dst_id=DrvId(*to);
  if (move && !StrCmp(real,to)) CmdpPut(c,"It is there already.\n");
  else if (!move && !StrICmp(real,to)) CmdpPut(c,"A file can't be copied onto itself.\n");
  else if (!CmdpMayPath(c,to) || move && !CmdpMayPath(c,real)) CmdpPut(c,CMDP_SYSTEM);
  else if (CmdpWritable(c,to) && (!move || CmdpWritable(c,real)) && CmdpParentThere(c,to)) {
    if (FileFind(to,,FUF_JUST_DIRS)) CmdpSayPath(c,"%s is a folder.\n",to);
    else {
      MemSet(&old,0,sizeof(CDirEntry));
      if (StrICmp(real,to) && FileFind(to,&old,FUF_Z_OR_NOT_Z|FUF_JUST_FILES)) {
	over=TRUE;
	same=!StrICmp(old.full_name,real);	//a.txt and a.txt.Z are one name: nothing older there
	if (StrICmp(old.full_name,to)) other=StrNew(old.full_name);
	Free(old.full_name);
      }
      if (move) what="move a file over another";
      else what="copy over a file";
      if (same) CmdpPut(c,"That is the same file: .Z only says that it is packed.\n");
      else if (move && !IsDotZ(real) && IsDotZ(to)) CmdpPut(c,CMDP_UNPACKED);	//Only the name would move
      else if (over && !CmdpYes(c,what,real,to)) CmdpPut(c,"Nothing was changed.\n");
      else if (CmdpSameDisk(c,real,src_id) && CmdpSameDisk(c,to,dst_id)) {
	if (move) res=CmdpMoveFile(c,real,to,over);
	else res=CmdpCopyFile(c,real,to);
	if (res>0 && other && CmdpMayPath(c,other)) CmdpTakeOld(other);
	CmdpCount(c,res>0,1,move);
      }
    }
  }
  Free(other);
  Free(to);
  Free(real);
}

U0 CmdpCopyMove(CCmdp *c,CCmdpLine *a,Bool move)
{
  U8 *from,*to=".",*src=NULL,*dst=NULL,*dir=NULL,*mask=NULL,*st;
  Bool tree=!move && Bt(&a->switches,'s'-'a');
  if (move && a->argc!=2 || !move && !(1<=a->argc<=2)) {
    if (move) CmdpPut(c,"Say what and where to, for instance: move notes.txt Letters\n");
    else CmdpPut(c,"Say what and where to, for instance: copy notes.txt D:\\\n");
    CmdpPut(c,"A name with a space goes in double quotes.\n");
    return;
  }
  from=a->argv[0];
  if (a->argc>1) to=a->argv[1];
  if (!(dst=CmdpAbs(c,to))) CmdpRefused(c,to);
  else if (CmdpWild(from)) {
    if (tree) CmdpPut(c,"copy /s takes the name of one folder.\n");
    else if (CmdpSplit(c,from,&dir,&mask)) CmdpMany(c,from,dir,mask,dst,move);
  } else if (!(src=CmdpAbs(c,from))) CmdpRefused(c,from);
  else if (CmdpIsDir(src)) {
    if (StrLen(src)<=3 && (tree || move)) CmdpPut(c,"That is a whole drive. Give the name of a folder.\n");
    else if (tree || move) {
      if (CmdpIsDir(dst) && StrICmp(src,dst)) {//Into it, with its own name
	st=R3Join(dst,StrLastOcc(src,"/")+1);
	Free(dst);
	dst=st;
      }
      if (StrLen(dst)>R3F_NAME_MAX) CmdpPut(c,"The path would be too long.\n");
      else if (move) CmdpMoveFolder(c,src,dst);
      else CmdpTreeCopy(c,src,dst);
    } else	//copy Notes D:\ is the files in it, as in DOS
      CmdpMany(c,from,src,"*",dst,FALSE);
  } else
    CmdpOne(c,from,src,dst,move);
  Free(mask);
  Free(dir);
  Free(src);
  Free(dst);
}

U0 CmdpCopy(CCmdp *c,CCmdpLine *a)
{
  CmdpCopyMove(c,a,FALSE);
}

U0 CmdpMoveCmd(CCmdp *c,CCmdpLine *a)
{
  CmdpCopyMove(c,a,TRUE);
}

//================================ ren

U0 CmdpRen(CCmdp *c,CCmdpLine *a)
{//A new name in the same folder. It never replaces anything
  U8 *src=NULL,*dst=NULL,*name,*new,*dir,*real=NULL,*st;
  CDirEntry de;
  Bool folder,same;
  if (a->argc!=2) {
    CmdpPut(c,"Say what and its new name, for instance: ren notes.txt old.txt\n");
    return;
  }
  name=a->argv[0];
  new=a->argv[1];
  if (CmdpWild(name) || CmdpWild(new)) CmdpPut(c,"ren renames one file or folder: without * or ?.\n");
  else if (StrOcc(new,'/') || StrOcc(new,'\\') || StrOcc(new,':'))
    CmdpPut(c,"ren takes only a new name. To put it somewhere else use move.\n");
  else if (!(src=CmdpAbs(c,name))) CmdpRefused(c,name);
  else if (StrLen(src)<=3) CmdpPut(c,"A drive can't be renamed.\n");
  else {
    folder=CmdpIsDir(src);
    if (!folder && CmdpFile(src,&de)) real=de.full_name;
    if (!folder && !real) CmdpPrint(c,"There is no file or folder called %s.\n",name);
    else {
      if (!real) real=StrNew(src);
      dir=R3DirOf(real);
      st=R3Join(dir,new);
      Free(dir);
      if (!folder && IsDotZ(real) && !IsDotZ(st)) {
	dir=MStrPrint("%s.Z",st);
	Free(st);
	st=dir;
      }
      if (StrLen(st)<=R3F_NAME_MAX) dst=R3ShellAbs(c->w,StrNew(st));
      if (!dst || StrICmp(dst,st)) CmdpRefused(c,new);
      else if (!folder && !IsDotZ(real) && IsDotZ(dst)) CmdpPut(c,CMDP_UNPACKED);
      else {
	same=!StrICmp(real,dst);
	if (!StrCmp(real,dst)) CmdpPut(c,"That is its name already.\n");
	else if (!same && FileFind(dst,,FUF_Z_OR_NOT_Z)) CmdpPrint(c,"There is something called %s already.\n",new);
	else if (folder && (!CmdpMayFolder(c,real) || !CmdpMayFolder(c,st))) CmdpPut(c,CMDP_SYSTEM);
	else if (folder && CmdpInIt(c,real)) CmdpPut(c,"You are in that folder. Go out of it first: cd ..\n");
	else if (!CmdpMayPath(c,real) || !CmdpMayPath(c,st)) CmdpPut(c,CMDP_SYSTEM);
	else if (CmdpWritable(c,real)) {
	  if (CmdpMoveFile(c,real,st,FALSE)<=0 && folder) CmdpPut(c,"The folder couldn't be renamed.\n");
	}
      }
      Free(st);
    }
  }
  Free(real);
  Free(dst);
  Free(src);
}

//================================ md and rd

U0 CmdpMd(CCmdp *c,CCmdpLine *a)
{
  U8 *path=NULL,*name;
  if (a->argc!=1) {
    CmdpPut(c,"Say which folder to make, for instance: md Letters\n");
    return;
  }
  name=a->argv[0];
  if (CmdpWild(name) || !(path=CmdpAbs(c,name))) CmdpRefused(c,name);
  else if (StrLen(path)<=3 || FileFind(path,,FUF_Z_OR_NOT_Z)) CmdpPrint(c,"%s is there already.\n",name);
  else if (!CmdpMayPath(c,path)) CmdpPut(c,CMDP_SYSTEM);
  else if (CmdpWritable(c,path) && CmdpParentThere(c,path)) {
    if (!DirMk(path) || !CmdpIsDir(path)) CmdpPrint(c,"%s couldn't be made. Is the drive full?\n",name);
  }
  Free(path);
}

U0 CmdpRd(CCmdp *c,CCmdpLine *a)
{//Only an empty folder
  U8 *path=NULL,*name,*mask,*what;
  CDirEntry *list,*de;
  I64 n=0,id;
  Bool bin,done=FALSE;
  if (a->argc!=1) {
    CmdpPut(c,"Say which empty folder to remove, for instance: rd Old\n");
    return;
  }
  name=a->argv[0];
  if (CmdpWild(name) || !(path=CmdpAbs(c,name))) CmdpRefused(c,name);
  else if (StrLen(path)<=3) CmdpPut(c,"A drive can't be removed.\n");
  else if (!CmdpIsDir(path)) CmdpPrint(c,"There is no folder called %s.\n",name);
  else if (!CmdpMayFolder(c,path)) CmdpPut(c,CMDP_SYSTEM);
  else if (CmdpInIt(c,path)) CmdpPut(c,"You are in that folder. Go out of it first: cd ..\n");
  else if (CmdpWritable(c,path)) {
    mask=R3Join(path,"*");
    list=FMChildren(mask);
    Free(mask);
    for (de=list;de;de=de->next) n++;
    DirTreeDel(list);
    if (n) CmdpPrint(c,"%s isn't empty. rd removes only empty folders. (dir shows what is in it;\nhidden files count too.)\n",name);
    else {
      bin=BinDrive(*path);
      what="delete this empty folder for good (this drive has no Recycle Bin)";
      id=DrvId(*path);
      if (!bin && !CmdpYes(c,what,path)) CmdpPut(c,"Nothing was changed.\n");
      else if (CmdpSameDisk(c,path,id)) {
	if (bin) done=BinThrow(path)==BIN_OK;
	else if (FMLeafOK(StrLastOcc(path,"/")+1)) {
	  Del(path,FALSE,TRUE,FALSE);
	  done=!FileFind(path);
	}
	if (!done) CmdpPrint(c,"%s couldn't be removed.\n",name);
      }
    }
  }
  Free(path);
}

//================================ del

U0 CmdpDelCmd(CCmdp *c,CCmdpLine *a)
{//One file, or those that fit a mask, into the Recycle Bin. One question for several, and whenever it
//would be for good
  U8 *name,*path=NULL,*dir=NULL,*mask=NULL,*what;
  CDirEntry de,*list=NULL,**ar=NULL;
  I64 n=0,m=0,i,id,done=0;
  Bool bin,stop,may=TRUE;
  if (a->argc!=1) {
    CmdpPut(c,"Say which file, or files, for instance: del old.txt or del *.tmp\n");
    return;
  }
  name=a->argv[0];
  if (CmdpWild(name)) {
    if (CmdpSplit(c,name,&dir,&mask)) {
      ar=CmdpList(c,dir,mask,&list,&n);
      for (i=0;i<n;i++)
	if (!(ar[i]->attr&RS_ATTR_DIR)) ar[m++]=ar[i];
      if (!m) CmdpPrint(c,"No file fits %s.\n",name);
    }
  } else if (!(path=CmdpAbs(c,name))) CmdpRefused(c,name);
  else if (CmdpIsDir(path))
    CmdpPrint(c,"%s is a folder. rd removes an empty folder; Files can delete one with things in it.\n",name);
  else if (!CmdpFile(path,&de)) CmdpPrint(c,"There is no file called %s.\n",name);
  else {
    ar=MAlloc(sizeof(CDirEntry *));
    list=CAlloc(sizeof(CDirEntry));
    MemCpy(list,&de,sizeof(CDirEntry));
    list->next=NULL;
    ar[0]=list;
    m=1;
  }
  for (i=0;i<m && may;i++)
    if (!CmdpMayPath(c,ar[i]->full_name)) {
      CmdpPut(c,CMDP_SYSTEM);
      may=FALSE;
    }
  if (m && may && CmdpWritable(c,ar[0]->full_name)) {
    bin=BinDrive(*ar[0]->full_name);
    id=DrvId(*ar[0]->full_name);
    if (m==1) what=StrNew("delete this file for good (this drive has no Recycle Bin)");
    else if (bin) what=MStrPrint("move %d files that fit %s to the Recycle Bin. The first is",m,name);
    else what=MStrPrint("delete %d files that fit %s for good (this drive has no Recycle Bin). The first is",m,name);
    if ((m>1 || !bin) && !CmdpYes(c,what,ar[0]->full_name)) CmdpPut(c,"Nothing was deleted.\n");
    else if (CmdpSameDisk(c,ar[0]->full_name,id)) {
      for (i=0;i<m && !CmdpStopped(c);i++) {
	if (DrvId(*ar[i]->full_name)!=id) break;
	if (bin) {
	  if (BinThrow(ar[i]->full_name)!=BIN_OK) break;
	} else if (!CmdpDelFile(ar[i]->full_name)) break;
	done++;
      }
      stop=CmdpSayOn(c);
      if (done<m) CmdpPrint(c,"Only %d of %d: ",done,m);
      if (bin && done==1) CmdpPut(c,"1 file is in the Recycle Bin.\n");
      else if (bin) CmdpPrint(c,"%d files are in the Recycle Bin.\n",done);
      else if (done==1) CmdpPut(c,"1 file deleted.\n");
      else CmdpPrint(c,"%d files deleted.\n",done);
      if (done<m && bin && !stop) CmdpPut(c,"The Recycle Bin can't take the rest. Is the drive full?\n");
      CmdpSayOff(c,stop);
    }
    Free(what);
  }
  if (CmdpWild(name)) DirTreeDel(list);
  else if (list) {
    Free(list->full_name);
    Free(list);
  }
  Free(ar);
  Free(mask);
  Free(dir);
  Free(path);
}

CmdpAdd("copy","",&CmdpCopy,"s","copy from [to] [/s]","Copies files. /s a folder with all in it.","copy notes.txt D:\\");
CmdpAdd("del","erase",&CmdpDelCmd,"","del file","Puts files in the Recycle Bin.","del *.tmp");
CmdpAdd("md","mkdir",&CmdpMd,"","md folder","Makes a folder.","md Letters");
CmdpAdd("move","",&CmdpMoveCmd,"","move from to","Moves files or a folder.","move *.txt Notes");
CmdpAdd("rd","rmdir",&CmdpRd,"","rd folder","Removes an empty folder.","rd Old");
CmdpAdd("ren","rename",&CmdpRen,"","ren name newname","Gives a file or folder a new name.","ren notes.txt old.txt");
