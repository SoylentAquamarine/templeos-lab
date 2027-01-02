Bool CopySingleZ(U8 *f1,U8 *f2) //Just one file
{
  U8 *file_buf=NULL;
  I64 size,attr=0,c;
  Bool bad=FALSE;
  CDirEntry de;
  if (FileFind(f1,&de,FUF_JUST_FILES)) {
    Free(de.full_name);
    try
      file_buf=FileRead(f1,&size,&attr);
    catch
      if (Fs->except_ch=='Compress') {//It has said so. The other files can still be copied
	Fs->catch_except=TRUE;
	bad=TRUE;
      }
    attr=FileAttr(f2,attr);
    if (file_buf) {
      "Copying %Q to %Q\n",f1,f2;
      c=FileWrite(f2,file_buf,size,de.datetime,attr);
      Free(file_buf);
      return ToBool(c);
    } else if (!bad)
      PrintErr("File not found: \"%Q\".\n",f1);
  } else
    PrintErr("File not found: \"%Q\".\n",f1);
  return FALSE;
}

public Bool FileSame(U8 *f1,U8 *f2)
{//Do two names mean the same file? On FAT, names that differ only in capitals do.
//Whoever copies and then deletes the original must ask this first.
  U8 *a=FileNameAbs(f1),*b=FileNameAbs(f2);
  CDrv *dv;
  Bool res=FALSE;
  if (!StrCmp(a,b))
    res=TRUE;
  else if (!StrICmp(a,b) && (dv=Let2Drv(*a,FALSE)) && dv->fs_type==FSt_FAT32)
    res=TRUE;
  Free(a);
  Free(b);
  return res;
}

public U8 *FileCaseTmp(U8 *f)
{//The name to go by when only the capitals of f change: in the same folder. Free it.
  U8 *a=FileNameAbs(f),*res;
  StrLastRem(a,"/");
  res=MStrPrint("%s/CaseRename.TMP",a);
  Free(a);
  return res;
}

#define COPY_BUF_BLKS	0x80
I64 CopySingle1(U8 *f1,U8 *f2)
{//A file that is already called f2 stays until the copy is complete. -1: stopped, and nothing is left of it (DskOpStop)
  U8 *buf,*flags;
  I64 cnt,n,size,attr1=FileAttr(f1),attr2=FileAttr(f2);
  CFile *in_file=NULL,*out_file=NULL,*tmpf;
  Bool ok=FALSE,stop=FALSE;
  buf=MAlloc(COPY_BUF_BLKS<<BLK_SIZE_BITS);
  try {
    flags="r";
    if (attr1 & RS_ATTR_CONTIGUOUS) flags="rc";
    if (in_file=FOpen(f1,flags)) {
      size=FSize(in_file);
      cnt=(size+BLK_SIZE-1)>>BLK_SIZE_BITS;
      flags="wsn";
      if (attr2 & RS_ATTR_CONTIGUOUS) flags="wcsn";
      if (out_file=FOpen(f2,flags,cnt)) {
	"Copying %Q to %Q\n",f1,f2;
	ok=TRUE;
	while (cnt>0 && ok && !stop) {
	  n=cnt;
	  if (n>COPY_BUF_BLKS) n=COPY_BUF_BLKS;
	  if (!FBlkRead(in_file,buf,FFB_NEXT_BLK,n) || !FBlkWrite(out_file,buf,FFB_NEXT_BLK,n)) {
	    PrintErr("Not copied, a read or write failed: \"%Q\".\n",f1);
	    ok=FALSE;
	  }
	  cnt-=n;
	  if (cnt>0) stop=DskOpStop;
	}
	out_file->flags|=FF_USE_OLD_DATETIME;
	out_file->de.datetime=in_file->de.datetime;
	out_file->de.size=size;
	out_file->de.attr=FileAttr(f2,in_file->de.attr);
	tmpf=out_file;
	out_file=NULL;	//Whatever happens in there, it isn't ours any more
	if (ok && !stop) FClose(tmpf);
	else FDiscard(tmpf);
      } else
	PrintErr("File not found: \"%Q\".\n",f2);
      tmpf=in_file;
      in_file=NULL;
      FClose(tmpf);
    } else
      PrintErr("File not found: \"%Q\".\n",f1);
  } catch {//Each only once: an exception in here runs all of this again
    tmpf=buf(CFile *);
    buf=NULL;
    Free(tmpf);
    tmpf=in_file;
    in_file=NULL;
    FClose(tmpf);
    tmpf=out_file;
    out_file=NULL;
    FDiscard(tmpf);
  }
  Free(buf);
  if (stop) return -1;
  return ok;
}

Bool CopySingle(U8 *f1,U8 *f2) //Just one file
{//A task that is to be ended, or got Ctrl-Alt-C, first gives the room of its unfinished copy back: in DskOpOut it ends.
//When the shutdown shuts the gate the copy is given up as well, and begins again if the gate opens.
  I64 res;
  Bool in;
  if (FileSame(f1,f2)) //onto self?
    return FALSE;
  if (FileAttr(f1)!=FileAttr(f2))
    return CopySingleZ(f1,f2);
  do {
    in=FALSE;
    try {
      DskOpIn;
      in=TRUE;
      res=CopySingle1(f1,f2);
    } catch
      if (in) {
	in=FALSE;
	DskOpOut;
      }
    DskOpOut;
  } while (res<0);
  return res;
}

I64 Del1(U8 *files_find_mask,Bool make_mask,Bool del_dir,Bool print_msg)
{//Delete files permanently in programs. For typed Del see $LK,"File Utils",A="FI:::/System/Help/FileUtils.DD"$.
  I64 res=0;
  CDirContext *dirc;
  if (dirc=DirContextNew(files_find_mask,make_mask)) {
    try {
      switch (dirc->dv->fs_type) {
        case FSt_REDSEA:
	  res=RedSeaFilesDel(dirc->dv,Fs->cur_dir,dirc->mask,
	        0,del_dir,print_msg);
	  break;
        case FSt_FAT32:
	  res=FAT32FilesDel(dirc->dv,Fs->cur_dir,dirc->mask,
	        0,del_dir,print_msg);
	  break;
        default:
	  PrintErr("File System Not Supported\n");
      }
    } catch {
      DirContextPop(&dirc);
    }
    DirContextPop(&dirc);
  }
  return res;
}

I64 Del(U8 *files_find_mask,Bool make_mask=FALSE,
	Bool del_dir=FALSE,Bool print_msg=TRUE)
{//Delete files permanently. A task isn't ended in the middle of it: see DskOpIn
  I64 res=0;
  Bool in=FALSE;
  try {
    DskOpIn;
    in=TRUE;
    res=Del1(files_find_mask,make_mask,del_dir,print_msg);
  } catch
    if (in) {
      in=FALSE;
      DskOpOut;
    }
  DskOpOut;
  return res;
}

Bool FileUnname1(U8 *name)
{//Remove a file's or folder's name from a FAT drive and leave its clusters alone, because another
//name has them. To delete a file use Del.
  CDirContext *dirc;
  CDirEntry de;
  Bool res=FALSE;
  if (!FileFind(name,&de)) return FALSE;
  Free(de.full_name);
  if (dirc=DirContextNew(name)) {
    try {
      if (dirc->dv->fs_type==FSt_FAT32) {
        FAT32FilesDel(dirc->dv,Fs->cur_dir,de.name,0,TRUE,FALSE,TRUE);
        res=TRUE;
      }
    } catch {
      DirContextPop(&dirc);
    }
    DirContextPop(&dirc);
  }
  if (res && FileFind(name)) res=FALSE;
  return res;
}

public Bool FileUnname(U8 *name)
{//Remove a name and leave its clusters alone, see FileUnname1
  Bool res=FALSE;
  Bool in=FALSE;
  try {
    DskOpIn;
    in=TRUE;
    res=FileUnname1(name);
  } catch
    if (in) {
      in=FALSE;
      DskOpOut;
    }
  DskOpOut;
  return res;
}

public Bool FileHide(U8 *name,Bool on=TRUE)
{//Hide a file or folder on a FAT drive, or show it again. Dir and Files leave hidden ones out;
//everything else finds them by their name as before. FALSE: not found, or not a FAT drive.
  CDirContext *dirc;
  Bool res=FALSE;
  on=ToBool(on);
  if (!FileFind(name)) return FALSE;
  if (dirc=DirContextNew(name)) {
    try {
      if (dirc->dv->fs_type==FSt_FAT32 && *dirc->mask)
        res=FAT32Hide(dirc->dv,Fs->cur_dir,dirc->mask,on);
    } catch
      DirContextPop(&dirc);
    DirContextPop(&dirc);
  }
  return res;
}

Bool RedSeaRename(CDrv *dv,I64 dir,U8 *old,U8 *leaf)
{//The fixed-size name fits in the original sector even on a full drive.
  I64 size,i;
  CDirEntry *buf=RedSeaDirRead(dv,dir,&size),*e=buf(U8 *)-offset(CDirEntry.start);
  Bool ok=FALSE;
  try {
    for (i=0;i<size/CDIR_SIZE && *e->name;i++) {
      if (i>=2 && !(e->attr&RS_ATTR_DELETED) && !StrCmp(e->name,old)) {
        CFileNameTo(e->name,leaf);
        i=i*CDIR_SIZE/BLK_SIZE;
        BlkWrite(dv,buf(U8 *)+i*BLK_SIZE,dir+i,1);
        ok=TRUE;
        break;
      }
      e(U8 *)+=CDIR_SIZE;
    }
  } catch
    Free(buf);
  Free(buf);
  return ok;
}

Bool FileMove1(U8 *src,U8 *dst)
{//One drive, unused destination. RedSea supports renames within one folder.
  U8 *a=FileNameAbs(src),*b=FileNameAbs(dst),*leaf=StrLastOcc(b,"/")+1,
     *old=StrLastOcc(a,"/")+1,*dir=StrNew(a+2);
  CFAT32DirEntry sector[16],*e;
  CDirContext *dirc=NULL;
  CDirEntry de;
  CDrv *dv;
  I64 parent,blk,n=StrLen(a),from;
  Bool res=FALSE,unlock=FALSE;
  StrLastRem(dir,"/");
  if (*a==*b && FileNameChk(leaf) && StrCmp(leaf,".") && StrCmp(leaf,"..") &&
      StrCmp(old,".") && StrCmp(old,"..") && *old && !StrOcc(a,';') && !StrOcc(b,';') &&
      (StrNICmp(a,b,n) || b[n]!='/') && (dirc=DirContextNew(b))) {
    dv=dirc->dv;
    try {
      unlock=DrvLock(dv);
      if (!FileFind(b)) {
        from=Name2DirClus(dv,dir);
        parent=Name2DirClus(dv,Fs->cur_dir);
        if (from && parent && dv->fs_type==FSt_REDSEA && from==parent)
          res=RedSeaRename(dv,from,old,leaf);
        if (from && parent && dv->fs_type==FSt_FAT32 &&
            FATLookup(dv,from,old,&de,0,&n)) {
          de.user_data=n; //Source short slot, relative to the volume.
          CFileNameTo(de.name,leaf);
          res=FAT32DirNew(dv,Fs->cur_dir,&de,FALSE,TRUE);
          if (res && de.attr&RS_ATTR_DIR) {
            if (parent==dv->root_clus) parent=0;
            blk=Clus2Blk(dv,de.clus);
            BlkRead(dv,sector,blk,1);
            if (sector[1].name[0]=='.' && sector[1].name[1]=='.') {
              sector[1].clus_lo=parent.u16[0];
              sector[1].clus_hi=parent.u16[1];
              BlkWrite(dv,sector,blk,1);
            }
          }
          if (res) res=FileUnname(a);
          if (res && de.clus) {
            //The source is gone. Restore the normal blank creation fields.
            blk=dv->drv_offset+de.user_data2/16;
            BlkRead(dv,sector,blk,1);
            e=&sector[de.user_data2&15];
            e->CrtTimeTenth=0;
            e->CrtTime(U32)=0;
            BlkWrite(dv,sector,blk,1);
          }
        }
      }
      if (unlock) DrvUnlock(dv);
    } catch {
      if (unlock) DrvUnlock(dv);
      DirContextPop(&dirc);
      Free(dir);
      Free(a);
      Free(b);
    }
    DirContextPop(&dirc);
  }
  Free(dir);
  Free(a);
  Free(b);
  return res;
}

public Bool FileMove(U8 *src,U8 *dst)
{//Move or rename on one drive, unused destination. A task isn't ended in the middle of it: see DskOpIn
  Bool res=FALSE;
  Bool in=FALSE;
  try {
    DskOpIn;
    in=TRUE;
    res=FileMove1(src,dst);
  } catch
    if (in) {
      in=FALSE;
      DskOpOut;
    }
  DskOpOut;
  return res;
}
