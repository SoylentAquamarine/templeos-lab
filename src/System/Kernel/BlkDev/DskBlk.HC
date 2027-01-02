#define ZERO_BUF_SIZE	2048
U0 BlkWriteZero(CDrv *dv,I64 blk,I64 cnt)
{//Fill blk cnt with zeros in Drv.
  I64 n;
  U8 *z=CAlloc(ZERO_BUF_SIZE<<BLK_SIZE_BITS);
  Bool show_progress;
  DrvFlush(dv);
  if (cnt>ZERO_BUF_SIZE && dv->bd->type!=BDT_RAM) {
    progress1=0; progress1_max=cnt;
    StrCpy(progress1_desc,"Zeroing");
    show_progress=TRUE;
  } else
    show_progress=FALSE;
  while (cnt>0) {
    n=cnt;
    if (n>ZERO_BUF_SIZE)
      n=ZERO_BUF_SIZE;
    BlkWriteLater(dv,z,blk,n);
    blk+=n;
    cnt-=n;
    if (show_progress)
      progress1+=n;
    Yield;  //Prevent locking
  }
  DrvFlush(dv);
  Free(z);
  if (show_progress) {
    *progress1_desc=0;
    progress1=progress1_max=0;
  }
}

Bool BlkRead(CDrv *dv,U8 *buf, I64 blk, I64 cnt)
{//Read blk cnt from Drv to buf.
  Bool res=TRUE,unlock;
  Bool (*nv_cb)(U8 *buf,I64 blk,I64 cnt,Bool wr);
  CBlkDev *bd=dv->bd;
  if (cnt<=0) return TRUE;
  DrvChk(dv);
  try {
    unlock=DrvLock(dv);
    if (Bt(&dv->fs_type,FStf_DISABLE)) throw('Drv');
    BlkDevInit(bd);
    if (dv->drv_offset && blk<dv->drv_offset ||
	  blk+cnt>dv->drv_offset+dv->size)
      throw('Drv');
    if (bd->flags & BDF_READ_CACHE)
      RCache(dv,&buf,&blk,&cnt);
    if (cnt>0) {
      switch (bd->type) {
	case BDT_NVME:
          if (!bd->RAM_dsk || blk<0 || cnt>bd->max_blk+1 || blk>bd->max_blk+1-cnt)
            throw('NvRange');
          nv_cb=bd->RAM_dsk;
          if (!(*nv_cb)(buf,blk,cnt,FALSE))
            throw('NvIO');
          break;
        case BDT_RAM:
	  MemCpy(buf,bd->RAM_dsk+blk<<BLK_SIZE_BITS,cnt<<BLK_SIZE_BITS);
	  break;
	case BDT_ISO_FILE_READ:
	case BDT_ISO_FILE_WRITE:
	  if (!FBlkRead(bd->file_dsk,buf,blk,cnt)) throw('File');
	  break;
	case BDT_ATA:
	case BDT_ATAPI:
	  res=ATARBlks(dv,buf,blk,cnt);
	  break;
      }
      bd->last_time=tS;
      if (bd->flags & BDF_READ_CACHE)
	DskCacheAdd(dv,buf,blk,cnt);
    }
    if (unlock)
      DrvUnlock(dv);
  } catch
    if (unlock)
      DrvUnlock(dv);
  return res;
}

U0 DrvFlush(CDrv *dv)
{//Everything BlkWriteLater wrote is on the disk itself when this returns. It costs nothing if
//there was nothing. If the disk fails at it, nobody knows what it kept: don't trust the cache. A second
//try that works would prove nothing: files of other tasks may have lost bytes that it had taken. So
//from then on the disk can only be read, until it is mounted again or the computer starts again.
  Bool (*cb)(U8 *buf,I64 blk,I64 cnt,Bool wr);
  CBlkDev *bd;
  CDrv *d;
  I64 i;
  U8 let;
  Bool unlock,asked=FALSE;
  DrvChk(dv);
  let=dv->drv_let;	//It may be pulled out meanwhile
  bd=dv->bd;
  if (bd->flags&BDF_FLUSH_FAILED) throw('NvIO');
  if (!(bd->flags&BDF_UNFLUSHED)) return;
  try {
    unlock=DrvLock(dv);
    if (bd->flags&BDF_FLUSH_FAILED) throw('NvIO');
    if (bd->flags&BDF_UNFLUSHED) {//Another task may have done it while we waited
      asked=TRUE;
      switch (bd->type) {
	case BDT_NVME:
	  cb=bd->RAM_dsk;
	  if (!(*cb)(NULL,0,0,TRUE)) throw('NvIO');
	  break;
	case BDT_ISO_FILE_READ:
	case BDT_ISO_FILE_WRITE:
	  DrvFlush(bd->file_dsk->dv);
	  break;
	case BDT_ATA:
	  ATAFlush(bd);
	  break;
      }
      bd->flags&=~BDF_UNFLUSHED;
      asked=FALSE;
    }
    if (unlock) DrvUnlock(dv);
  } catch {
    if (asked && Fs->except_ch!='Break') {//Not if it was pulled out while we waited, or Ctrl-Alt-C
      bd->flags|=BDF_FLUSH_FAILED;
      LogPut(LP_FILES,LL_ERROR,"Drive %C couldn't put down what was written. Nothing more is written to this disk",let);
    }
    for (i=0;i<DRVS_NUM;i++) {
      d=&blkdev.drvs[i];
      if (d->dv_signature==DRV_SIGNATURE_VAL && d->bd==bd) {
	DskCacheInvalidate2(d);
	if (!Bt(&d->fat_blk_dirty,0)) d->cur_fat_blk_num=-1;
      }
    }
    if (unlock) DrvUnlock(dv);
  }
}

U0 DrvsFlushIdle()
{//What may wait is never more than clusters of deleted files that aren't free yet. It waits for the next
//save; when none comes, for this, called now and then by a task with time. A disk in use is left alone.
  I64 i;
  CDrv *dv;
  CBlkDev *bd;
  for (i=0;i<DRVS_NUM;i++) {
    dv=&blkdev.drvs[i];
    if (dv->dv_signature==DRV_SIGNATURE_VAL && (bd=dv->bd) && bd->flags&BDF_UNFLUSHED &&
	  !(bd->flags&BDF_FLUSH_FAILED) && tS>bd->last_time+2 &&
	  !Bt(&dv->locked_flags,DVlf_LOCKED)) {
      while (bd->lock_fwding) bd=bd->lock_fwding;
      if (!Bt(&bd->locked_flags,BDlf_LOCKED))
	try
	  DrvFlush(dv);
	catch
	  Fs->catch_except=TRUE;	//It stays to be done, and the next save says so
    }
  }
}

I64 DrvsFlushAll(F64 secs=3)
{//Before the computer stops, when no program writes any more: all that waits goes down on all disks. Waits up to
//secs for disks that are in use. Returns how many disks are not safe, 0: all are. Not from an interrupt.
//A drive that is pulled out while this waits for it counts as not safe: it was in use.
  I64 i,j,id,bad=0;
  F64 end=DskNow+secs;	//Not tS: one odd value of it, and this waits far too long or not at all
  U8 let;
  CDrv *dv;
  CBlkDev *bd,*lk,*lost[DRVS_NUM];
  Bool ok,unlock;
  for (i=0;i<DRVS_NUM;i++) {
    dv=&blkdev.drvs[i];
    if (dv->dv_signature==DRV_SIGNATURE_VAL && (bd=dv->bd) && !(bd->flags&BDF_READ_ONLY) && !DrvReadOnlyFS(dv)) {
      id=drv_ids[i];
      let=Drv2Let(dv);	//Now: it throws when the drive is gone
      lk=bd;
      while (lk->lock_fwding) lk=lk->lock_fwding;
      while (DskNow<end && (Bt(&dv->locked_flags,DVlf_LOCKED) && dv->owning_task!=Fs ||
	    Bt(&lk->locked_flags,BDlf_LOCKED) && lk->owning_task!=Fs))
	Sleep(10);
      ok=FALSE;
      if (!(Bt(&dv->locked_flags,DVlf_LOCKED) && dv->owning_task!=Fs ||
	    Bt(&lk->locked_flags,BDlf_LOCKED) && lk->owning_task!=Fs)) {
	unlock=FALSE;
	try {
	  unlock=DrvLock(dv);
	  if (drv_ids[i]==id) {//Not another stick by now
	    DrvFATBlkClean(dv);
	    DrvFlush(dv);
	    ok=TRUE;
	  }
	} catch
	  Fs->catch_except=TRUE;
	if (unlock) DrvUnlock(dv);
      }
      if (!ok) {
	for (j=0;j<bad && lost[j]!=bd;j++);
	if (j==bad) lost[bad++]=bd;	//Once for each disk, not for each of its drives
	LogPut(LP_FILES,LL_ERROR,"Drive %C: not everything that was written is safe on the disk",let);
      }
    }
  }
  return bad;
}

Bool BlkWrite2(CDrv *dv,U8 *buf,I64 blk,I64 cnt,Bool later)
{
  Bool res=TRUE,unlock;
  Bool (*nv_cb)(U8 *buf,I64 blk,I64 cnt,Bool wr);
  CBlkDev *bd=dv->bd;
  I64 wr=TRUE;
  Bool flush=FALSE;
  if (DrvReadOnlyFS(dv)) return FALSE;
  if (cnt<=0) return TRUE;
  DrvChk(dv);
  try {
    unlock=DrvLock(dv);
    if (Bt(&dv->fs_type,FStf_DISABLE)) throw('Drv');
    BlkDevInit(bd);
    if (bd->flags&BDF_READ_ONLY && !(bd->flags & BDF_READ_ONLY_OVERRIDE))
      throw('BlkDev');
    if (bd->flags&BDF_FLUSH_FAILED) throw('NvIO');	//See DrvFlush
    if (dv->drv_offset && blk<dv->drv_offset ||
	  blk+cnt>dv->drv_offset+dv->size)
      throw('Drv');
    if (!later) DrvFlush(dv);	//What was written before this is on the disk before it
    if (!(bd->type==BDT_NVME && !(bd->flags&BDF_LATER) || bd->type==BDT_ATAPI || bd->type==BDT_RAM)) {
//(Those can't be told to wait.) The flush is a step of its own, so that DrvFlush sees it fail
      flush=!later;
      bd->flags|=BDF_UNFLUSHED;	//Before the write: if it fails, a part may be in the disk's memory
      wr=2;
    }
    if (cnt>0) {
      switch (bd->type) {
	case BDT_NVME:
          if (!bd->RAM_dsk || blk<0 || cnt>bd->max_blk+1 || blk>bd->max_blk+1-cnt)
            throw('NvRange');
          nv_cb=bd->RAM_dsk;
          if (!(*nv_cb)(buf,blk,cnt,wr))
            throw('NvIO');
          break;
        case BDT_RAM:
	  MemCpy(bd->RAM_dsk+blk<<BLK_SIZE_BITS,buf,cnt<<BLK_SIZE_BITS);
	  break;
	case BDT_ISO_FILE_READ:
	case BDT_ISO_FILE_WRITE:
	  if (!FBlkWrite(bd->file_dsk,buf,blk,cnt)) throw('File');
	  break;
	case BDT_ATA:
	case BDT_ATAPI:
	  res=ATAWBlks(dv,buf,blk,cnt,FALSE);
	  break;
      }
      bd->last_time=tS;
      if (bd->flags & BDF_READ_CACHE)
	DskCacheAdd(dv,buf,blk,cnt);
      if (flush) DrvFlush(dv);
    }
    if (unlock)
      DrvUnlock(dv);
  } catch {
    DskCacheForget(dv,blk,cnt);
    if (unlock)
      DrvUnlock(dv);
  }
  return res;
}

Bool BlkWrite(CDrv *dv,U8 *buf, I64 blk, I64 cnt)
{//Write blk cnt from buf to Drv. It is on the disk itself when this returns, after all that was
//written before it: a power cut can't change that order.
  return BlkWrite2(dv,buf,blk,cnt,FALSE);
}

Bool BlkWriteLater(CDrv *dv,U8 *buf,I64 blk,I64 cnt)
{//Write without waiting for the disk to put it down for good: many times faster. In a power cut each
//block written since the last DrvFlush or BlkWrite may be the new or the old one, in any mixture.
//It throws when nothing was written: many callers go on without looking at the result.
  if (!BlkWrite2(dv,buf,blk,cnt,TRUE)) throw('Drv');
  return TRUE;
}
