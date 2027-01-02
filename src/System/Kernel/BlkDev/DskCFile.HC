I64 FSize(CFile *f)
{//Report size of opened file in bytes.
  if (f)
    return f->de.size;
  else
    return 0;
}

Bool FATOnePiece(CDrv *dv,CDirEntry *de)
{//Do a FAT file's clusters lie one after the other? Its name (.C) only says they should.
  I64 c=de->clus,n=(de->size+dv->spc<<BLK_SIZE_BITS-1)/(dv->spc<<BLK_SIZE_BITS);
  while (--n>0) {
    if (ClusNumNext(dv,c)!=c+1) return FALSE;
    c++;
  }
  return TRUE;
}

U0 FZeroAllocation(CDrv *dv,I64 c,I64 blocks)
{//A preallocated file exposes its whole size, even if the first write
//is near the end. Follow fragmented FAT chains in whole cluster batches.
  I64 n;
  U8 *zeros;
  if (dv->fs_type==FSt_REDSEA) {
    BlkWriteZero(dv,c,blocks);
    return;
  }
  zeros=CAlloc(MinI64(blocks,CLUS_RUN_BLKS)*BLK_SIZE);
  try {
    while (blocks>0) {
      n=MinI64(blocks,CLUS_RUN_BLKS);
      c=ClusBlkWriteLater(dv,zeros,c,n);
      blocks-=n;
    }
  } catch
    Free(zeros);
  Free(zeros);
}

I64 FDrvId(CDrv *dv)
{//DrvId, for a drive instead of a letter
  return drv_ids[(dv(I64)-blkdev.drvs(I64))/sizeof(CDrv)];
}

Bool FDrvGone(CFile *f)
{//Was the drive of an open file taken away since? Another stick may have its letter now.
  CDrv *dv=f->dv;
  if (!DrvChk(dv,FALSE)) return TRUE;
  if (!f->drv_id) return FALSE;
  return FDrvId(dv)!=f->drv_id;
}

CFile *f_open=NULL;	//All files that are open for writing. When a task ends, TaskEnd gives back what its own hold
I64 f_open_lock=0;	//For a moment only, with interrupts off, and nothing else is taken inside

U0 FOpenAdd(CFile *f)
{
  f->open_task=Fs;
  f->old_size=f->de.size;
  PUSHFD
  CLI
  while (LBts(&f_open_lock,0)) PAUSE
  f->next_open=f_open;
  f_open=f;
  LBtr(&f_open_lock,0);
  POPFD
}

Bool FOpenRem(CFile *f)
{//Before it is closed or dropped. Whatever happens in there, nobody does it again
  CFile **p=&f_open;
  Bool res=FALSE;
  PUSHFD
  CLI
  while (LBts(&f_open_lock,0)) PAUSE
  while (*p && *p!=f) p=&(*p)->next_open;
  if (*p) {
    *p=f->next_open;
    res=TRUE;
  }
  LBtr(&f_open_lock,0);
  POPFD
  return res;
}

CFile *FOpenOf(CTask *task)
{//A file that this task left open, or NULL
  CFile *f;
  PUSHFD
  CLI
  while (LBts(&f_open_lock,0)) PAUSE
  f=f_open;
  while (f && f->open_task!=task) f=f->next_open;
  LBtr(&f_open_lock,0);
  POPFD
  return f;
}

CFile *FOpen1(U8 *filename,U8 *flags,I64 cnt)
{//Allows flags "r","w","w+". "c" for contiguous.
//"s" with "w": safe. A file of that name stays until FClose puts the new one in its
//place, and FDiscard drops the new one. Needs room for both.
//"n" with "s" and cnt: no zeros first. Only for who writes all of it, or drops it.
//(It uses $LK,"StrOcc",A="MN:StrOcc"$() for 'w', 'r', '+', 'c', 's', 'n')
  CFile *f=CAlloc(sizeof(CFile));
  CDirContext *dirc;
  U8 *full_name;
  I64 allocated;
  Bool failed=FALSE,contiguous=StrOcc(flags,'c'),safe=ToBool(StrOcc(flags,'s'));

  f->clus=INVALID_CLUS;
  f->fblk_num=0;
  if (cnt>0)
    f->max_blk=cnt-1;
  else
    f->max_blk=I64_MAX;
  f->file_clus_num=INVALID_CLUS;
  full_name=FileNameAbs(filename);
  f->dv=Let2Drv(*full_name);
  f->drv_id=FDrvId(f->dv);
  if (f->dv->fs_type==FSt_ISO9660 && StrOcc(flags,'w') ||
	DrvReadOnlyFS(f->dv) && (contiguous || StrOcc(flags,'w') || StrOcc(flags,'+'))) {
    Free(full_name);
    Free(f);
    return NULL;
  }
  if (f->dv->fs_type==FSt_REDSEA)
    contiguous=TRUE;
  if (contiguous) {
    f->flags|=FF_CONTIGUOUS;
    if (f->dv->fs_type!=FSt_REDSEA &&
	  !(FileAttr(filename) & RS_ATTR_CONTIGUOUS))
      throw('File');
  }
  if (f->dv->fs_type!=FSt_EXFAT)
    f->clus_buf=CAlloc(f->dv->spc<<BLK_SIZE_BITS);
//Before anything is deleted: a name that can't be, or a folder's.
  if (StrOcc(flags,'w') && (!FileNameChk(StrLastOcc(full_name,"/")+1) ||
	FileFind(full_name,,FUF_JUST_DIRS))) {
    Free(f->clus_buf);
    Free(full_name);
    Free(f);
    return NULL;
  }
  if (StrOcc(flags,'w')) {
    f->flags=f->flags|FF_WRITE|FF_NEEDS_WRITE;
    if (StrOcc(flags,'+')) {
      if (FileFind(full_name,&f->de,FUF_JUST_FILES)) {
	Free(full_name);
	if (contiguous && f->dv->fs_type==FSt_FAT32 && !FATOnePiece(f->dv,&f->de))
	  f->flags&=~FF_CONTIGUOUS;
	if (contiguous && f->dv->fs_type!=FSt_REDSEA)
	  f->max_blk=((FSize(f)+BLK_SIZE-1)>>BLK_SIZE_BITS)-1;
	return f;
      }
    } else if (!safe)
      Del(full_name,,,FALSE);
    f->de.full_name=full_name;
    f->flags|=FF_NEW_FILE;
    if (dirc=DirContextNew(full_name)) {
      try {
        StrCpy(f->de.name,dirc->mask);
        if (cnt>0) {//We pre-alloc the whole thing.
	  f->de.clus=ClusAlloc(f->dv,0,
	        (cnt+f->dv->spc-1)/f->dv->spc,contiguous);
	  f->de.size=cnt<<BLK_SIZE_BITS;
	  if (f->dv->fs_type==FSt_FAT32 && f->de.size==0x100000000)
	    f->de.size--;	//Rounded up: one byte less still fits
          try
            if (!safe || !StrOcc(flags,'n')) FZeroAllocation(f->dv,f->de.clus,cnt);
          catch {
            if (f->de.clus) {
              allocated=f->de.clus;
              f->de.clus=0;
              if (f->dv->fs_type==FSt_REDSEA) RedSeaFreeClus(f->dv,allocated,cnt);
              else FAT32FreeClus(f->dv,allocated);
            }
          }
          if (!safe) {
            if (!DirNew(dirc->dv,Fs->cur_dir,&f->de,TRUE) &&
                dirc->dv->fs_type==FSt_FAT32)
              failed=TRUE;
            f->flags&=~FF_NEW_FILE;
          }
        }
      } catch {
        if (dirc) {
          DirContextPop(&dirc);
          Free(f->clus_buf);
          Free(f->de.full_name);
          Free(f);
        }
      }
      DirContextPop(&dirc);
      if (!failed) return f;
    }
  } else {
    if (FileFind(full_name,&f->de,FUF_JUST_FILES)) {
      Free(full_name);
      if (contiguous && f->dv->fs_type==FSt_FAT32 && !FATOnePiece(f->dv,&f->de))
	f->flags&=~FF_CONTIGUOUS;
      f->max_blk=((FSize(f)+BLK_SIZE-1)>>BLK_SIZE_BITS)-1;
      return f;
    }
  }
  Free(f->clus_buf);
  Free(full_name);
  Free(f);
  return NULL;
}

CFile *FOpen(U8 *filename,U8 *flags,I64 cnt=0)
{//Opens a file for blocks, see FOpen1. A task isn't ended in the middle of making one: see DskOpIn. Later it can be,
//between two blocks: then FGiveBackAll gives back the room of what was never closed.
  CFile *f=NULL;
  Bool in=FALSE;
  if (!StrOcc(flags,'w')) return FOpen1(filename,flags,cnt);
  try {
    DskOpIn;
    in=TRUE;
    f=FOpen1(filename,flags,cnt);
    if (f) FOpenAdd(f);
  } catch
    if (in) {
      in=FALSE;
      DskOpOut;
    }
  DskOpOut;
  return f;
}

U0 FDiscard1(CFile *f)
{//Close a file opened with "ws" without keeping it: its room is free again, and an older file of
//that name is still there.
  Bool unlock=FALSE,ok=FALSE;
  if (f) {
    if (f->flags & FF_NEW_FILE && f->de.clus && !FDrvGone(f)) {
      try {
	unlock=DrvLock(f->dv);
	ok=TRUE;
      } catch	//Pulled out while we waited
	Fs->catch_except=TRUE;
      if (ok && !FDrvGone(f))	//Only with the lock is it sure to stay the same disk
	try
	  switch (f->dv->fs_type) {
	    case FSt_REDSEA:
	      RedSeaFreeClus(f->dv,f->de.clus,(f->de.size+BLK_SIZE-1)>>BLK_SIZE_BITS);
	      break;
	    case FSt_FAT32:
	      FAT32FreeClus(f->dv,f->de.clus);
	      break;
	  }
	catch
	  if (unlock) DrvUnlock(f->dv);
      if (unlock) DrvUnlock(f->dv);
    }
    Free(f->clus_buf);
    Free(f->de.full_name);
    Free(f);
  }
}

U0 FDiscard(CFile *f)
{//See FDiscard1. A task isn't ended in the middle of it
  Bool in=FALSE;
  try {
    DskOpIn;
    in=TRUE;
    if (f) FOpenRem(f);
    FDiscard1(f);
  } catch
    if (in) {
      in=FALSE;
      DskOpOut;
    }
  DskOpOut;
}

U0 FClose1(CFile *f)
{//Close CFile, updating directory.
  CDirContext *dirc;
  Bool failed=FALSE;
  CFile *drop;
  if (f && FDrvGone(f)) {//Nothing of it may go to another stick
    failed=ToBool(f->flags & (FF_BUF_DIRTY|FF_NEEDS_WRITE));
    Free(f->clus_buf);
    Free(f->de.full_name);
    Free(f);
    if (failed) throw('File');
    return;
  }
  if (f) {
    if (f->flags & FF_WRITE) {
      //The last buffered write can fail here, and the flush of all the others. A private
      //allocation is still safe to discard until directory publication begins.
      try {
        if (f->flags & FF_BUF_DIRTY)
          ClusBlkWriteLater(f->dv,f->clus_buf,f->clus,f->dv->spc);
        if (!(f->flags & FF_LATER)) DrvFlush(f->dv);
      } catch {
        if (f) {
          drop=f;
          f=NULL;
          FDiscard(drop);
        }
      }
      f->flags&=~FF_BUF_DIRTY;
    }
    if (f->flags & FF_NEEDS_WRITE) {
      if (dirc=DirContextNew(f->de.full_name)) {
	try {
	  if (!(f->flags & FF_USE_OLD_DATETIME))
	    f->de.datetime=Now;
          if (f->flags & FF_LATER && dirc->dv->fs_type==FSt_FAT32)
            failed=!FAT32DirNew(dirc->dv,Fs->cur_dir,&f->de,ToBool(f->flags & FF_NEW_FILE),FALSE,TRUE);
          else if (!DirNew(dirc->dv,Fs->cur_dir,&f->de,ToBool(f->flags & FF_NEW_FILE)) &&
              dirc->dv->fs_type==FSt_FAT32)
            failed=TRUE;
	} catch {
	  if (dirc) {
	    DirContextPop(&dirc);
	    Free(f->clus_buf);
	    Free(f->de.full_name);
	    Free(f);
	  }
	}
	DirContextPop(&dirc);
      } else
	throw('File');
    }
    Free(f->clus_buf);
    Free(f->de.full_name);
    Free(f);
    if (failed) throw('File');
  }
}

U0 FClose(CFile *f)
{//See FClose1. Once begun it is done to the end: the data, and the name with its size
  Bool in=FALSE;
  if (!f) return;
  if (!(f->flags & FF_WRITE)) {
    FClose1(f);
    return;
  }
  try {
    DskOpIn;
    in=TRUE;
    FOpenRem(f);
    FClose1(f);
  } catch
    if (in) {
      in=FALSE;
      DskOpOut;
    }
  DskOpOut;
}

I64 FSetClus(CFile *f,I64 c,I64 blk,Bool read)
{
  CDrv *dv=f->dv;
  I64 i;
  if (f->clus!=c) {
    if (f->flags & FF_BUF_DIRTY) {
      i=dv->spc;
      if (f->max_blk!=I64_MAX) {
	i=f->max_blk+1-f->file_clus_num*dv->spc;
	if (i>dv->spc)
	  i=dv->spc;
      }
      ClusBlkWriteLater(dv,f->clus_buf,f->clus,i);
      f->flags=f->flags & ~FF_BUF_DIRTY;
    }
    f->clus=c;
    f->file_clus_num=blk/dv->spc;
    if (read) {
      i=dv->spc;
      if (f->max_blk!=I64_MAX) {
	i=f->max_blk+1-f->file_clus_num*dv->spc;
	if (i>dv->spc)
	  i=dv->spc;
      }
      c=ClusBlkRead(dv,f->clus_buf,c,i);
    }
  } else if (read)
    c=ClusNumNext(dv,c); //Cached partial cluster may precede more reads.
  return c;
}

Bool FBlkRead(CFile *f,U8 *buf,I64 blk=FFB_NEXT_BLK,I64 cnt=1)
{//Read [nth,n+cnt) blks of file.
  CDrv *dv=f->dv;
  I64 spc=dv->spc,i,j,c=f->de.clus;
  if (!f || !dv) return FALSE;
  if (FDrvGone(f)) throw('Drv');
  if (blk==FFB_NEXT_BLK)
    blk=f->fblk_num;
  //An unbounded RedSea writer can grow, but must never read its neighbour.
  if (dv->fs_type==FSt_REDSEA &&
      (blk<0 || cnt<0 || blk>(f->de.size+BLK_SIZE-1)/BLK_SIZE-cnt)) return FALSE;
  if (dv->fs_type==FSt_ISO9660 && dv->iso_mode==3) {
    if (blk<0 || cnt<=0 || blk>f->max_blk || cnt>f->max_blk-blk+1 ||
          !UDFFileBlks(dv,c,buf,blk*BLK_SIZE,cnt*BLK_SIZE)) return FALSE;
    f->fblk_num=blk+cnt;
    return TRUE;
  }
  if (dv->fs_type==FSt_EXFAT) {
    if (blk<0 || cnt<=0 || blk>f->max_blk || cnt>f->max_blk-blk+1 ||
          !ExFatRead(dv,&f->de,buf,blk*BLK_SIZE,cnt*BLK_SIZE)) return FALSE;
    f->fblk_num=blk+cnt;
    return TRUE;
  }
  if (dv->fs_type==FSt_EXT) {
    if (blk<0 || cnt<=0 || blk>f->max_blk || cnt>f->max_blk-blk+1 ||
          !ExtRead(dv,c,buf,blk*BLK_SIZE,cnt*BLK_SIZE)) return FALSE;
    f->fblk_num=blk+cnt;
    return TRUE;
  }
  if (dv->fs_type==FSt_HFS) {
    if (blk<0 || cnt<=0 || blk>f->max_blk || cnt>f->max_blk-blk+1 ||
          !HfsRead(dv,c,buf,blk*BLK_SIZE,cnt*BLK_SIZE)) return FALSE;
    f->fblk_num=blk+cnt;
    return TRUE;
  }
  if (blk+cnt-1>f->max_blk)
    return FALSE;
  if (cnt<=0) return TRUE;

  if (f->flags & FF_CONTIGUOUS) {
    BlkRead(dv,buf,Clus2Blk(dv,c)+blk,cnt);
    blk+=cnt;
  } else {
    i=blk/spc;
    if (0<=f->file_clus_num<=i) {
      c=f->clus;
      i-=f->file_clus_num;
    }
    if (i>0)
      c=ClusNumNext(dv,c,i);

    if (i=blk%spc) {
      c=FSetClus(f,c,blk,TRUE);
      if (cnt<spc-i)
	j=cnt;
      else
	j=spc-i;
      MemCpy(buf,f->clus_buf+i<<BLK_SIZE_BITS,j<<BLK_SIZE_BITS);
      buf+=j<<BLK_SIZE_BITS;
      cnt-=j;
      blk+=j;
    }
    while (cnt>=spc) {
      c=FSetClus(f,c,blk,TRUE);
      MemCpy(buf,f->clus_buf,spc<<BLK_SIZE_BITS);
      buf+=spc<<BLK_SIZE_BITS;
      cnt-=spc;
      blk+=spc;
    }
    if (cnt>0) {
      c=FSetClus(f,c,blk,TRUE);
      MemCpy(buf,f->clus_buf,cnt<<BLK_SIZE_BITS);
      buf+=cnt<<BLK_SIZE_BITS;
      blk+=cnt;
    }
  }
  f->fblk_num=blk;
  return TRUE;
}

Bool FWriteBlocks(CFile *f,U8 *buf,I64 blk,I64 cnt)
{//Write [nth,n+cnt) blks of file.
  CDrv *dv=f->dv;
  I64 spc=dv->spc,i,j,c=f->de.clus,c1,n;
  if (f->flags & FF_CONTIGUOUS) {
    if (c<=0) return FALSE;	//It never got any room: this would be the drive's first block
    BlkWriteLater(dv,buf,Clus2Blk(dv,c)+blk,cnt);
    blk+=cnt;
  } else {
    if (!c) {
      c=ClusAlloc(dv,0,1,FALSE);
      f->file_clus_num=0;
      f->clus=c;
      f->de.clus=c;
      f->flags|=FF_NEEDS_WRITE|FF_NEW_FILE;
    }
    i=blk/spc;
    if (0<=f->file_clus_num<=i) {
      c=f->clus;
      i-=f->file_clus_num;
    }
    while (i>0) {
      c1=c;
      c=ClusNumNext(dv,c1,1);
      if (c==INVALID_CLUS) {
	c=ClusAlloc(dv,c1,i,FALSE);
	if (i>1)
	  c=ClusNumNext(dv,c,i-1);
	break;
      } else
	i--;
    }

    if (i=blk%spc) {
      FSetClus(f,c,blk,TRUE);
      if (cnt<spc-i)
	j=cnt;
      else
	j=spc-i;
      MemCpy(f->clus_buf+BLK_SIZE*i,buf,j<<BLK_SIZE_BITS);
      f->flags|=FF_BUF_DIRTY;
      buf+=j<<BLK_SIZE_BITS;
      cnt-=j;
      blk+=j;
      if (cnt>0) {
	c1=c;
	c=ClusNumNext(dv,c1,1);
	if (c==INVALID_CLUS)
	  c=ClusAlloc(dv,c1,(cnt+spc-1)/spc,FALSE); //All that is left, in one table update
      }
    }
    while (cnt>=spc) {
      FSetClus(f,c,blk,FALSE);
      n=1;
      while ((n+1)*spc<=cnt && ClusNumNext(dv,c,1)==c+1) {
	c++;
	n++;
      }
      if (n>1) {//Neighbours go out as one write
	BlkWriteLater(dv,buf,Clus2Blk(dv,c-n+1),n*spc);
	f->clus=c;
	f->file_clus_num=blk/spc+n-1;
	MemCpy(f->clus_buf,buf+((n-1)*spc)<<BLK_SIZE_BITS,spc<<BLK_SIZE_BITS);
	f->flags&=~FF_BUF_DIRTY;
      } else {
	MemCpy(f->clus_buf,buf,spc<<BLK_SIZE_BITS);
	f->flags|=FF_BUF_DIRTY;
      }
      buf+=(n*spc)<<BLK_SIZE_BITS;
      cnt-=n*spc;
      blk+=n*spc;
      if (cnt>0) {
	c1=c;
	c=ClusNumNext(dv,c1,1);
	if (c==INVALID_CLUS)
	  c=ClusAlloc(dv,c1,(cnt+spc-1)/spc,FALSE); //All that is left, in one table update
      }
    }
    if (cnt>0) {
      FSetClus(f,c,blk,TRUE);
      MemCpy(f->clus_buf,buf,cnt<<BLK_SIZE_BITS);
      f->flags|=FF_BUF_DIRTY;
      buf+=cnt<<BLK_SIZE_BITS;
      blk+=cnt;
    }
    if (f->de.size<blk<<BLK_SIZE_BITS)
      f->de.size=blk<<BLK_SIZE_BITS;
    if (f->de.size==0x100000000) f->de.size--;	//As in FOpen: FAT can't say 4 GB
  }
  f->fblk_num=blk;
  return TRUE;
}

U0 FRedSeaGrow(CFile *f,I64 blocks)
{//An unbounded RedSea handle needs a new contiguous extent. Keep the
//published one until close. Only an earlier private extent can go now.
  CDrv *dv=f->dv;
  I64 old=f->de.clus,n=(f->de.size+BLK_SIZE-1)/BLK_SIZE,
      c=ClusAlloc(dv,0,blocks,TRUE),i,k,left=f->de.size%BLK_SIZE;
  U8 *buf=NULL;
  try {
    buf=MAlloc(CLUS_RUN_BLKS*BLK_SIZE);
    for (i=0;i<n;i+=k) {//No name leads there before FClose, and that flushes
      k=MinI64(n-i,CLUS_RUN_BLKS);
      BlkRead(dv,buf,old+i,k);
      if (i+k==n && left) MemSet(buf+(k-1)*BLK_SIZE+left,0,BLK_SIZE-left);
      BlkWriteLater(dv,buf,c+i,k);
    }
    MemSet(buf,0,CLUS_RUN_BLKS*BLK_SIZE);
    for (;i<blocks;i+=k) {
      k=MinI64(blocks-i,CLUS_RUN_BLKS);
      BlkWriteLater(dv,buf,c+i,k);
    }
    Free(buf);
  } catch {
    Free(buf);
    buf=NULL;
    if (c) {
      i=c;
      c=0;
      RedSeaFreeClus(dv,i,blocks);
    }
  }
  if (!(f->flags&FF_NEW_FILE)) n=0;	//The published one stays
  f->flags|=FF_NEW_FILE;
  f->de.clus=c;
  f->de.size=blocks*BLK_SIZE;
  if (n) RedSeaFreeClus(dv,old,n);	//Last: if this fails, nobody takes the old one for the file's
}

Bool FBlkWrite1(CFile *f,U8 *buf,I64 blk,I64 cnt)
{//Fill a gap through the same cache as the caller's data. The old last
//sector may have a live prefix, even when no whole blocks are skipped.
  I64 first,left;
  U8 zero[BLK_SIZE];
  if (!f || !f->dv || !(f->flags&FF_WRITE)) return FALSE;
  if (FDrvGone(f)) throw('Drv');
  if (blk==FFB_NEXT_BLK) blk=f->fblk_num;
  if (!cnt) return TRUE;
  if (blk<0 || cnt<0 || blk>f->max_blk || cnt-1>f->max_blk-blk) return FALSE;
  if (f->dv->fs_type==FSt_REDSEA) {
    if (blk>f->dv->size-cnt) return FALSE;
    if (blk+cnt>(f->de.size+BLK_SIZE-1)/BLK_SIZE)
      FRedSeaGrow(f,blk+cnt);
  } else {
    if (blk>0x800000-cnt) return FALSE;
    first=f->de.size/BLK_SIZE;
    left=f->de.size%BLK_SIZE;
    if (first<blk) {
      if (left) {
        if (!FBlkRead(f,zero,first)) return FALSE;
        MemSet(zero+left,0,BLK_SIZE-left);
        if (!FWriteBlocks(f,zero,first++,1)) return FALSE;
      }
      MemSet(zero,0,BLK_SIZE);
      while (first<blk)
        if (!FWriteBlocks(f,zero,first++,1)) return FALSE;
    }
  }
  return FWriteBlocks(f,buf,blk,cnt);
}

Bool FBlkWrite(CFile *f,U8 *buf,I64 blk=FFB_NEXT_BLK,I64 cnt=1)
{//Write [blk,blk+cnt) blks of a file. A task isn't ended in the middle of it (see DskOpIn): the file may just get new
//room, and who gives that back must know which it is.
  Bool res=FALSE,in=FALSE;
  if (!f || !f->dv || !(f->flags&FF_WRITE)) return FALSE;
  try {
    DskOpIn;
    in=TRUE;
    f->flags|=FF_BUSY;
    res=FBlkWrite1(f,buf,blk,cnt);
    f->flags&=~FF_BUSY;
  } catch
    if (in) {
      in=FALSE;
      f->flags&=~FF_BUSY;
      DskOpOut;
    }
  DskOpOut;
  return res;
}

U0 FGiveBack(CFile *f)
{//Of a file that its task left open: the room that no name leads to
  CDrv *dv=f->dv;
  CDirEntry de;
  I64 old=f->old_size,clus=dv->spc<<BLK_SIZE_BITS;
  Bool unlock;
  if (f->flags&FF_NEW_FILE) {
    FDiscard1(f);
    return;
  }
  //Opened with "w+" and longer now, but its name still says the old size. Only if it is the same file still
  if (dv->fs_type!=FSt_FAT32 || !f->de.full_name || !old || f->de.size<=old || FDrvGone(f)) return;
  unlock=DrvLock(dv);
  try
    if (!FDrvGone(f) && FileFind(f->de.full_name,&de,FUF_JUST_FILES)) {
      Free(de.full_name);
      if (de.clus==f->de.clus && de.size==old) FAT32ShortenClus(dv,de.clus,(old+clus-1)/clus);
    }
  catch
    if (unlock) DrvUnlock(dv);
  if (unlock) DrvUnlock(dv);
}

U0 FGiveBackAll()
{//The last thing a task does that ended with files open for writing. TaskEnd sends it here, as to a task_end_cb: in its own
//task, with interrupts on. It is not ended in here (the ending was taken back), and each file is tried once. Nothing
//is written once the shutdown has shut the gate (fs_shut), and a file that was cut in the middle of a write is left as it is.
  CFile *f;
  Bool shut;
  BreakLock;
  while (f=FOpenOf(Fs)) {
    FOpenRem(f);
    Fs->fs_wr_end=0;
    Fs->fs_wr++;	//Counted, as in DskOpIn, but this one doesn't wait at the gate
    lock fs_writes++;
    shut=FALSE;
    if (fs_shut) shut=(*fs_shut)();
    if (shut || f->flags&FF_BUSY)
      LogPut(LP_FILES,LL_WARNING,"This task ended with a file open for writing. Some room on the disk may stay marked");
    else
      try {
	LogPut(LP_FILES,LL_NOTE,"This task ended with a file open for writing. What had no name yet is given back");
	FGiveBack(f);
      } catch {
	Fs->catch_except=TRUE;
	LogPut(LP_FILES,LL_WARNING,"The room of an open file couldn't be given back: %c",Fs->except_ch);
      }
    if (Fs->fs_wr>0) {
      Fs->fs_wr--;
      lock fs_writes--;
    }
  }
  Exit;
}

I64 FCloseAll(CFile **a,I64 n)
{//Close n files that were written for little more than the price of one: the data of all, a flush, the new
//sizes of all, a flush. (Each FClose needs two.) Returns how many aren't safe on the disk. Their places in a
//are INVALID_PTR then, the others NULL.
  I64 i,step,bad=0,*ids=CAlloc(n*sizeof(I64));	//ids: which disk it was. Another stick can have its place by now
  CDrv **dv=CAlloc(n*sizeof(CDrv *));
  CFile *f;
  Bool ok;
  for (i=0;i<n;i++)
    if (a[i]) {
      dv[i]=a[i]->dv;
      ids[i]=a[i]->drv_id;
    }
  for (step=0;step<4;step++)
    for (i=0;i<n;i++)
      if (dv[i]) {
	f=a[i];
	ok=FALSE;
	try {
	  if (step<2 && FDrvGone(f)) throw('Drv');
	  if (!step) {
	    if (f->flags&FF_BUF_DIRTY) ClusBlkWriteLater(f->dv,f->clus_buf,f->clus,f->dv->spc);
	    f->flags=f->flags&~FF_BUF_DIRTY|FF_LATER;
	  } else if (step==2) {
	    a[i]=NULL;	//FClose frees it, also when it fails
	    FClose(f);
	  } else {
	    if (ids[i] && FDrvId(dv[i])!=ids[i]) throw('Drv');
	    DrvFlush(dv[i]);
	  }
	  ok=TRUE;
	} catch
	  Fs->catch_except=TRUE;
	if (!ok) {
	  dv[i]=NULL;
	  bad++;
	  a[i]=INVALID_PTR;
	  if (step<2)
	    try
	      FDiscard(f);
	    catch
	      Fs->catch_except=TRUE;
	}
      }
  Free(dv);
  Free(ids);
  return bad;
}
