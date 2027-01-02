//DiskCheck - checker for FAT12, FAT16 and FAT32 volumes.
//Help: $LK,"Disk Check",A="FI:::/System/Help/DiskCheck.DD"$
//
//What it does: reads the boot sector, both FATs, FSInfo and every directory, and
//reports what does not fit together. It only ever calls BlkRead(), never a write, unless
//it is asked to put wrong '.' and '..' entries right (DChkDotFix).
//It does not use FATEntry(), because that works through the drive's one-sector FAT
//buffer (which it writes back if dirty) and it only reads the first FAT copy.
//
//Memory: one bit per cluster (a second one only when there are lost clusters), a
//few sectors of each FAT, and one small record per directory waiting to be read.
//Directories are queued, not recursed into, so depth can't overflow the stack.
//
//What can go wrong: the drive is not kept locked, so files written while the check
//runs can show up as problems. Run it again if in doubt.

#define DCHK_WIN	8	//FAT sectors kept per copy (plus one for FAT12 spill)
#define DCHK_HITS	16	//Cross-linked clusters whose first owner is named
#define DCHK_PRINT_MAX	100	//Problems printed. All are counted.
#define DCHK_PATH_MAX	200

class CDiskChkDir
{//A directory waiting to be read.
  CDiskChkDir *next;
  I64	clus,	//First cluster. 0 is the fixed root of FAT12/16.
	parent,	//What its ".." must hold (0 when the parent is the root)
	len;	//Clusters it owns: never read past them (they are another's)
  Bool	root;
  U8	*path;
};

class CDiskChk
{
  CDrv	*dv;
  I64	bits,cnt,limit,		//FAT width, data clusters, first invalid cluster
	spc,copies,fat_sects,	//Sectors per cluster, FAT copies, sectors per FAT
	fat_start,		//First sector of FAT 1 (absolute on the BlkDev)
	root_start,root_sects,	//Fixed root of FAT12/16
	data_start,		//Sector of cluster 2
	root_clus,		//Root cluster of FAT32
	mask,			//All ones for this width. EOC is >=mask-7, bad is mask-8
	problems,files,dirs,polls;
  U8	*win[2];		//FAT windows, one per copy
  I64	win_base[2];
  U8	*used;			//Bit per cluster: claimed by a file or directory
  CDiskChkDir *head,*tail;
  I64	hit_cnt,hits[DCHK_HITS];
  I64	fixed;			//'.' and '..' entries put right
  Bool	fix,quiet,		//Second pass: only name owners of cross-linked clusters
	stop;			//Esc was pressed
};

U0 DChkSafe(U8 *s)
{//Names come from the disk: '$$' would start a DolDoc command when printed.
  while (*s) {
    if (*s=='$$' || *s<32 || *s==127)
      *s='?';
    s++;
  }
}

U0 DChkProblem(CDiskChk *k,U8 *fmt,...)
{
  U8 *s;
  if (!k->quiet) {
    k->problems++;
    if (k->problems<=DCHK_PRINT_MAX) {
      s=StrPrintJoin(NULL,fmt,argc,argv);
      DChkSafe(s);
      "%s\n",s;
      Free(s);
    } else if (k->problems==DCHK_PRINT_MAX+1)
      "More problems follow. They are counted, not listed.\n";
  }
}

Bool DChkStop(CDiskChk *k)
{//Called inside every long loop. Ctrl-Alt-C needs nothing here: it throws 'Break'.
  I64 ch;
  if (!(++k->polls&63)) {
    while (ScanKey(&ch))
      if (ch==CH_ESC || ch==CH_SHIFT_ESC)
	k->stop=TRUE;
    Yield;
  }
  return k->stop;
}

I64 DChkFAT(CDiskChk *k,I64 copy,I64 c)
{//Entry c of one FAT copy. c may be 0 to limit-1.
  I64 pos,base,n;
  U8 *p;
  U16 *p16;
  U32 *p32;
  if (k->bits==12)
    pos=c+c/2;
  else
    pos=c*(k->bits/8);
  base=(pos/BLK_SIZE)/DCHK_WIN*DCHK_WIN;
  if (base!=k->win_base[copy]) {
    n=k->fat_sects-base;
    if (n>DCHK_WIN+1) n=DCHK_WIN+1;
    k->win_base[copy]=-1;
    BlkRead(k->dv,k->win[copy],k->fat_start+copy*k->fat_sects+base,n);
    k->win_base[copy]=base;
  }
  p=k->win[copy]+(pos-base*BLK_SIZE);
  if (k->bits==32) {
    p32=p;
    return *p32&0x0FFFFFFF; //The top 4 bits are reserved
  }
  p16=p;
  if (k->bits==16)
    return *p16;
  if (c&1)
    return *p16>>4;
  return *p16&0xFFF;
}

U0 DChkCompareFATs(CDiskChk *k)
{
  I64 c,a,b,flags=0,n=0,first=0;
  if (k->copies<2) return;
  //Bits of entry 1 that record "clean shutdown" may legitimately differ.
  if (k->bits==16)
    flags=0xC000;
  else if (k->bits==32)
    flags=0x0C000000;
  for (c=0;c<k->limit && !DChkStop(k);c++) {
    a=DChkFAT(k,0,c);
    b=DChkFAT(k,1,c);
    if (c==1) {
      a|=flags;
      b|=flags;
    }
    if (a!=b) {
      if (!n) first=c;
      n++;
    }
  }
  if (n)
    DChkProblem(k,"FAT copies differ in %d entries, first at cluster %d",n,first);
}

I64 DChkChain(CDiskChk *k,I64 first,U8 *path,Bool *_ok)
{//Follow and claim one chain. Returns how many clusters are usable (0 if the
//first one is bad). *_ok is FALSE if anything was reported.
  I64 c=first,n=0,next,i,j;
  Bool own;
  *_ok=FALSE;
  if (c<2 || c>=k->limit) {
    DChkProblem(k,"%s: first cluster %d is out of range",path,c);
    return 0;
  }
  while (!DChkStop(k)) {
    if (Bt(k->used,c)) {//Already claimed: by this chain (a loop) or another one?
      own=FALSE;
      j=first;
      for (i=0;i<n && !own;i++) {
	if (j==c)
	  own=TRUE;
	else
	  j=DChkFAT(k,0,j);
      }
      if (own)
	DChkProblem(k,"%s: cluster chain loops back to cluster %d",path,c);
      else {
	DChkProblem(k,"%s: cross-linked at cluster %d with an earlier file",path,c);
	if (!k->quiet && k->hit_cnt<DCHK_HITS)
	  k->hits[k->hit_cnt++]=c;
      }
      return n;
    }
    LBts(k->used,c);
    n++;
    if (k->quiet)
      for (i=0;i<k->hit_cnt;i++)
	if (k->hits[i]==c) {
	  DChkSafe(path);
	  "  Cluster %d belongs first to %s\n",c,path;
	}
    next=DChkFAT(k,0,c);
    if (next>=k->mask-7) {//End of chain
      *_ok=TRUE;
      return n;
    }
    if (!next) {
      DChkProblem(k,"%s: cluster %d is in use but marked free",path,c);
      return n;
    }
    if (next==k->mask-8) {
      DChkProblem(k,"%s: cluster %d is marked bad",path,c);
      return n;
    }
    if (next<2 || next>=k->limit) {
      DChkProblem(k,"%s: cluster %d links to invalid cluster %d",path,c,next);
      return n;
    }
    c=next;
  }
  return n;
}

U0 DChkQueue(CDiskChk *k,I64 clus,I64 len,I64 parent,Bool root,U8 *path)
{//Takes ownership of path.
  CDiskChkDir *d=CAlloc(sizeof(CDiskChkDir));
  d->clus=clus;
  d->parent=parent;
  d->len=len;
  d->root=root;
  d->path=path;
  if (k->tail)
    k->tail->next=d;
  else
    k->head=d;
  k->tail=d;
}

class CDiskChkLong
{//The long-name set being collected.
  Bool	open;	//A set is in progress
  I64	want,	//Next ordinal expected. 0 when complete.
	sum,	//Checksum of the short name it belongs to
	xsum;	//DirLongNameFill's own state
  CDirEntry name;
};

U0 DChkLongBroken(CDiskChk *k,CDiskChkLong *ln,U8 *path,U8 *why)
{
  DChkProblem(k,"%s: broken long name (%s)",path,why);
  MemSet(ln,0,sizeof(CDiskChkLong));
}

U0 DChkLongSlot(CDiskChk *k,CDiskChkLong *ln,CFAT32DirEntry *e,U8 *path)
{
  CFAT32DirEntryLong *l=e;
  I64 ord=l->ord&0x3F;
  if (l->ord&0x40) {
    if (ln->open)
      DChkLongBroken(k,ln,path,"set without its short entry");
    MemSet(ln,0,sizeof(CDiskChkLong));
    ln->open=TRUE;
    ln->sum=l->xsum;
    ln->want=ord;
  } else if (!ln->open) {//Report a headless set once, not once per slot
    DChkLongBroken(k,ln,path,"first part missing");
    ln->open=TRUE;
    ln->want=-1;
    return;
  }
  if (ln->want<0) return; //Already reported: skip the rest of this set
  if (!ord || ord>20 || ord!=ln->want || l->xsum!=ln->sum || l->type || l->zero) {
    DChkLongBroken(k,ln,path,"parts out of order or damaged");
    ln->open=TRUE;
    ln->want=-1;
  } else {
    ln->want--;
    DirLongNameFill(&ln->name,l,&ln->xsum);
  }
}

U0 DChkLongEnd(CDiskChk *k,CDiskChkLong *ln,U8 *path)
{//Something that can't own a long name follows.
  if (ln->open && ln->want>=0)
    DChkLongBroken(k,ln,path,"set without its short entry");
  MemSet(ln,0,sizeof(CDiskChkLong));
}

U0 DChkEntry(CDiskChk *k,CDiskChkDir *d,CDiskChkLong *ln,CFAT32DirEntry *e)
{//One short entry of a file or directory: check it, claim its clusters.
  U8 name[CDIR_FILENAME_LEN],*path,*s;
  I64 c,n,need,bpc=k->spc*BLK_SIZE;
  Bool ok,ext=FALSE,use_long=FALSE;
  if (ln->open && ln->want>=0) {
    if (ln->want)
      DChkLongBroken(k,ln,d->path,"parts missing");
    else if (ln->sum!=FATNameXSum(e->name))
      DChkLongBroken(k,ln,d->path,"checksum does not match the short name");
    else if (*ln->name.name && ln->xsum==ln->sum)
      use_long=TRUE;
  }
  if (use_long)
    StrCpy(name,ln->name.name);
  else {//Short name, also used when the long one is too long for CDirEntry
    FATFromName(name,e->name);
    if (e->NTres&0x18) {
      for (s=name;*s;s++) {
	if (*s=='.') ext=TRUE;
	if ('A'<=*s<='Z' && (!ext && e->NTres&0x08 || ext && e->NTres&0x10))
	  *s+='a'-'A';
      }
    }
  }
  MemSet(ln,0,sizeof(CDiskChkLong));
  DChkSafe(name);
  if (StrLen(d->path)>DCHK_PATH_MAX)
    path=MStrPrint("...deep.../%s",name);
  else
    path=MStrPrint("%s/%s",d->path,name);

  c=e->clus_lo;
  if (k->bits==32) //FAT12/16 don't use the high word
    c|=e->clus_hi<<16;
  if (e->attr&RS_ATTR_DIR) {
    k->dirs++;
    if (e->size)
      DChkProblem(k,"%s: directory has a size of %d bytes",path,e->size);
    //A directory sharing clusters is still read as far as it owns them,
    //so nothing is read twice and loops end.
    n=DChkChain(k,c,path,&ok);
    if (n) {
      if (d->root)
	DChkQueue(k,c,n,0,FALSE,path);
      else
	DChkQueue(k,c,n,d->clus,FALSE,path);
      return; //The queue owns path now
    }
  } else {
    k->files++;
    need=(e->size+bpc-1)/bpc;
    if (c) {
      n=DChkChain(k,c,path,&ok);
      if (ok && n!=need)
	DChkProblem(k,"%s: size %d needs %d clusters, chain has %d",path,e->size,need,n);
    } else if (need)
      DChkProblem(k,"%s: size %d but no clusters",path,e->size);
  }
  Free(path);
}

Bool DChkDotFix(CDiskChk *k,I64 sect,I64 idx,U8 *want,I64 target)
{//Put the right cluster into entry idx of this sector. Read again under the lock: others may write there.
  CFAT32DirEntry *buf=MAlloc(BLK_SIZE),*e=buf+idx;
  Bool res=FALSE,unlock=DrvLock(k->dv);
  try {
    BlkRead(k->dv,buf,sect,1);
    if (!MemCmp(e->name,want,11) && e->attr&RS_ATTR_DIR) {
      e->clus_lo=target;
      e->clus_hi=target>>16;
      res=BlkWrite(k->dv,buf,sect,1);
    }
  } catch
    Fs->catch_except=TRUE;
  if (unlock) DrvUnlock(k->dv);
  Free(buf);
  if (res) k->fixed++;
  return res;
}

Bool DChkDot(CDiskChk *k,CDiskChkDir *d,CFAT32DirEntry *e,I64 idx,I64 sect)
{//Entry 0 and 1 of a subdirectory. TRUE if this entry needs nothing more.
  U8 *want=".          ";
  I64 c,target=d->clus;
  if (idx) {
    want="..         ";
    target=d->parent;
  }
  if (MemCmp(e->name,want,11) || !(e->attr&RS_ATTR_DIR)) {
    if (idx)
      DChkProblem(k,"%s: '..' entry is missing or damaged",d->path);
    else
      DChkProblem(k,"%s: '.' entry is missing or damaged",d->path);
    return FALSE;
  }
  c=e->clus_lo;
  if (k->bits==32)
    c|=e->clus_hi<<16;
  if (c!=target && !(k->fix && !k->quiet && DChkDotFix(k,sect,idx,want,target))) {
    if (idx)
      DChkProblem(k,"%s: '..' points to cluster %d, should be %d",d->path,c,target);
    else
      DChkProblem(k,"%s: '.' points to cluster %d, should be %d",d->path,c,target);
  }
  return TRUE;
}

U0 DChkDirRead(CDiskChk *k,CDiskChkDir *d)
{
  CFAT32DirEntry *buf=MAlloc(BLK_SIZE),*e;
  CDiskChkLong *ln=CAlloc(sizeof(CDiskChkLong));
  I64 c=d->clus,sect,left,i,idx=0,n=1;
  Bool end=FALSE;
  if (!c) {
    sect=k->root_start;
    left=k->root_sects;
  } else {
    sect=k->data_start+(c-2)*k->spc;
    left=k->spc;
  }
  while (!end && !DChkStop(k)) {
    BlkRead(k->dv,buf,sect,1);
    for (i=0;i<BLK_SIZE/32 && !end;i++,idx++) {
      e=buf+i;
      if (!d->root && idx<2 && DChkDot(k,d,e,idx,sect)) {
      } else if (!*e->name)
	end=TRUE;
      else if (*e->name==0xE5)
	DChkLongEnd(k,ln,d->path);
      else if ((e->attr&RS_ATTR_LONG_NAME_MASK)==RS_ATTR_LONG_NAME)
	DChkLongSlot(k,ln,e,d->path);
      else if (e->attr&RS_ATTR_VOL_ID)
	DChkLongEnd(k,ln,d->path);
      else if (*e->name=='.') {
	DChkLongEnd(k,ln,d->path);
	DChkProblem(k,"%s: unexpected '.' or '..' entry",d->path);
      } else
	DChkEntry(k,d,ln,e);
    }
    if (!end) {
      sect++;
      if (!--left) {
	if (!c)
	  end=TRUE;
	else {
	  //Only the clusters DChkChain() accepted, so no bad links or loops.
	  if (++n>d->len)
	    end=TRUE;
	  else {
	    c=DChkFAT(k,0,c);
	    sect=k->data_start+(c-2)*k->spc;
	    left=k->spc;
	  }
	}
      }
    }
  }
  DChkLongEnd(k,ln,d->path);
  Free(ln);
  Free(buf);
}

U0 DChkQueueFree(CDiskChk *k)
{
  CDiskChkDir *d;
  while (d=k->head) {
    k->head=d->next;
    Free(d->path);
    Free(d);
  }
  k->tail=NULL;
}

U0 DChkTree(CDiskChk *k)
{//Read every directory, breadth first.
  CDiskChkDir *d;
  U8 *path=MStrPrint("%C:",Drv2Let(k->dv));
  Bool ok;
  I64 n;
  MemSet(k->used,0,(k->limit+63)/64*8);
  k->files=k->dirs=0;
  if (k->bits==32) {
    if (n=DChkChain(k,k->root_clus,path,&ok))
      DChkQueue(k,k->root_clus,n,0,TRUE,path);
    else
      Free(path);
  } else
    DChkQueue(k,0,0,0,TRUE,path);
  while ((d=k->head) && !DChkStop(k)) {
    //d stays at the head while it is read, so a throw still frees it.
    DChkDirRead(k,d);
    k->head=d->next;
    if (!k->head) k->tail=NULL;
    Free(d->path);
    Free(d);
  }
  DChkQueueFree(k);
}

U0 DChkLost(CDiskChk *k,I64 *_free,I64 *_bad)
{//Clusters allocated in the FAT that no file or directory claimed.
  I64 c,v,free=0,bad=0,lost=0,chains=0,shown=0;
  U8 *linked=NULL;
  for (c=2;c<k->limit && !DChkStop(k);c++) {
    v=DChkFAT(k,0,c);
    if (!v)
      free++;
    else if (v==k->mask-8)
      bad++;
    else if (!Bt(k->used,c))
      lost++;
  }
  *_free=free;
  *_bad=bad;
  if (lost && !k->stop) {
    //A lost chain starts at a lost cluster that no other lost cluster links to.
    linked=CAlloc((k->limit+63)/64*8);
    for (c=2;c<k->limit && !DChkStop(k);c++) {
      v=DChkFAT(k,0,c);
      if (v && v!=k->mask-8 && !Bt(k->used,c) && 2<=v<k->limit)
	LBts(linked,v);
    }
    for (c=2;c<k->limit && !DChkStop(k);c++) {
      v=DChkFAT(k,0,c);
      if (v && v!=k->mask-8 && !Bt(k->used,c) && !Bt(linked,c)) {
	chains++;
	if (shown++<8)
	  "Lost chain starting at cluster %d\n",c;
      }
    }
    Free(linked);
    if (!chains) chains=1; //Lost clusters that only form a ring
    DChkProblem(k,"%d lost clusters in %d chains (%d bytes)",lost,chains,
	  lost*k->spc*BLK_SIZE);
    k->problems+=chains-1; //Each chain is one problem
  }
}

U0 DChkFSInfo(CDiskChk *k,CFAT32Boot *br,I64 free)
{
  CFAT32FileInfoSect *fis;
  I64 s=br->file_system_info_sect;
  if (k->bits!=32 || !(0<s<br->reserved_sects)) return; //No FSInfo
  fis=MAlloc(BLK_SIZE);
  BlkRead(k->dv,fis,k->dv->drv_offset+s,1);
  if (fis->signature1!='RRaA' || fis->signature2!='rrAa' ||
	fis->signature3!=0xAA550000)
    DChkProblem(k,"FSInfo sector %d has a bad signature",s);
  else if (fis->free_clus!=0xFFFFFFFF && fis->free_clus!=free)
    //0xFFFFFFFF means "not known", which is allowed.
    DChkProblem(k,"FSInfo free count is %d, %d clusters are free",fis->free_clus,free);
  Free(fis);
}

U0 DChkRun(CDiskChk *k,CFAT32Boot *br)
{
  I64 free=0,bad=0,bytes;
  k->used=MAlloc((k->limit+63)/64*8);
  "Comparing the FAT copies\n";
  DChkCompareFATs(k);
  if (!k->stop) {
    "Reading directories\n";
    DChkTree(k);
  }
  if (k->hit_cnt && !k->stop) {//Walk again to name the files that were first
    k->quiet=TRUE;
    DChkTree(k);
    k->quiet=FALSE;
  }
  if (!k->stop) {
    "Looking for lost clusters\n";
    DChkLost(k,&free,&bad);
  }
  if (!k->stop) {
    DChkFSInfo(k,br,free);
    bytes=k->spc*BLK_SIZE;
    "%d files, %d directories, %d clusters of %d bytes, %d free, %d bad\n",
	  k->files,k->dirs,k->cnt,bytes,free,bad;
  }
}

U0 DChkDone(CDiskChk *k,CFAT32Boot *br)
{
  DChkQueueFree(k);
  Free(k->used);
  Free(k->win[0]);
  Free(k->win[1]);
  Free(br);
  Free(k);
}

public I64 DiskCheck(U8 drv_let=0,Bool fix=FALSE)
{//Check a FAT12/16/32 drive. Returns the number of problems, 0 for a clean volume, or -1 if
//the check could not be completed. Writes nothing, but with fix it puts wrong '.' and '..' entries right.
  CDrv *dv;
  CDiskChk *k;
  CFAT32Boot *br;
  I64 res=-1,type,f,n=0;
  if (!(dv=Let2Drv(drv_let,FALSE))) {
    "No such drive.\n";
    return -1;
  }
  type=dv->fs_type; //Has FStf_DISABLE set if unmounted
  if (type!=FSt_FAT32 && type!=FSt_UNKNOWN) {
    "DiskCheck only checks FAT12, FAT16 and FAT32.\n";
    return -1;
  }
  k=CAlloc(sizeof(CDiskChk));
  br=CAlloc(BLK_SIZE);
  k->dv=dv;
  k->fix=fix;
  k->win[0]=MAlloc((DCHK_WIN+1)*BLK_SIZE);
  k->win[1]=MAlloc((DCHK_WIN+1)*BLK_SIZE);
  k->win_base[0]=k->win_base[1]=-1;
  try {
    BlkRead(dv,br,dv->drv_offset,1);
    k->bits=FATBits(br,dv->size,&n);
    if (!k->bits) {
      "Boot sector is not a valid FAT volume. Nothing else was checked.\n";
      res=1;
    } else {
      f=br->old_sects_per_fat;
      if (!f) f=br->sects_per_fat;
      k->cnt=n;
      k->limit=n+2;
      k->spc=br->sects_per_clus;
      k->copies=br->copies_of_fat;
      k->fat_sects=f;
      k->fat_start=dv->drv_offset+br->reserved_sects;
      k->root_start=k->fat_start+k->copies*f;
      k->root_sects=(br->max_root_dir_entries+15)/16;
      k->data_start=k->root_start+k->root_sects;
      k->root_clus=br->root_clus;
      if (k->bits==12)
	k->mask=0xFFF;
      else if (k->bits==16)
	k->mask=0xFFFF;
      else
	k->mask=0x0FFFFFFF;
      "Checking %C: (FAT%d). ",Drv2Let(dv),k->bits;
      if (fix)
	"Wrong '.' and '..' entries are put right. Esc stops.\n";
      else
	"Nothing is written. Esc stops.\n";
      "If files change while this runs, the results can change: run it again.\n";
      DChkRun(k,br);
      if (k->fixed)
	"%d entries put right.\n",k->fixed;
      if (k->stop)
	"Stopped. %d problems found so far, the check is not complete.\n",k->problems;
      else {
	res=k->problems;
	if (res)
	  "%d problems found. None of them was changed.\n",res;
	else
	  "No problems found.\n";
      }
    }
  } catch {
    //'Break' (Ctrl-Alt-C) is not caught: free memory below and let it go on.
    if (Fs->except_ch!='Break') {
      "Check failed (%c) after %d problems, probably a read error or no memory.\n",
	    Fs->except_ch,k->problems;
      Fs->catch_except=TRUE;
    } else
      DChkDone(k,br);
  }
  DChkDone(k,br);
  return res;
}
