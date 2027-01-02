#help_index "Info;File/Cmd Line (Typically);Cmd Line (Typically)"
Bool ChkDskConfirm(Bool *_fix,Bool *_confirm)
{
  if (*_fix && *_confirm) {
    "Fix ";
    if (!YorN)
      *_fix=FALSE;
    *_confirm=FALSE;
  }
  return *_fix;
}

I64 RedSeaChkDskLst(CDrv *dv,CDirEntry *tmpde1,
	U8 *bits,U8 *bits2,I64 size,I64 bpc)
{
  CDirEntry *tmpde2;
  I64 i,j,errs=0;
  while (tmpde1) {
    tmpde2=tmpde1->next;
    if (tmpde1->attr & RS_ATTR_DIR && tmpde1->sub)
      errs+=RedSeaChkDskLst(dv,tmpde1->sub,bits,bits2,size,bpc);
    j=(tmpde1->size+bpc-1)/bpc;
    for (i=0;i<j;i++) {
      if (i+tmpde1->clus-dv->data_area>size) {
	PrintErr("Invalid Clus:%Q Clus:%X\n",tmpde1->full_name,
	      i+tmpde1->clus);
	errs++;
	break;
      }
      if (LBts(bits,i+tmpde1->clus-dv->data_area)) {
	PrintErr("Dbl Alloc:%Q Clus:%X\n",tmpde1->full_name,
	      i+tmpde1->clus);
	errs++;
      }
      if (!LBtr(bits2,i+tmpde1->clus-dv->data_area)) {
	PrintErr("UnAlloc:%Q Clus:%X\n",tmpde1->full_name,
	      i+tmpde1->clus);
	errs++;
      }
    }
    DirEntryDel(tmpde1);
    tmpde1=tmpde2;
  }
  return errs;
}

I64 RedSeaChkDsk(U8 drv_let,Bool *_fix,Bool *_confirm)
{
  I64 i,j,bpc,size,errs=0;
  CDrv *dv=Let2Drv(drv_let),*old_dv=Fs->cur_dv;
  U8 *files_find_mask=MStrPrint("%c:/*",Drv2Let(dv)),
	*old_dir=StrNew(Fs->cur_dir),
	*bits,*bits2;
  CDirEntry *ptr,*ptr2;

  Drv(drv_let);
  "Scanning...\n";
  size=(dv->size-(dv->data_area-dv->drv_offset))/dv->spc;
  bpc=dv->spc<<BLK_SIZE_BITS;
  bits=CAlloc((size+7)>>3);
  bits2=CAlloc((size+7)>>3+BLK_SIZE);
  BlkRead(dv,bits2,dv->fat1,((size+7)>>3+BLK_SIZE-1)>>BLK_SIZE_BITS);

  //Get Root Dir size
  ptr2=MAlloc(bpc);
  BlkRead(dv,ptr2,dv->root_clus,1);
  ptr=ptr2(U8 *)-offset(CDirEntry.start);
  j=(ptr->size+bpc-1)/bpc;
  Free(ptr2);

  for (i=0;i<j;i++) {
    if (i+dv->root_clus-dv->data_area>size) {
      PrintErr("Invalid Clus: RootDir Clus:%X\n",i+dv->root_clus);
      errs++;
      break;
    }
    if (LBts(bits,i+dv->root_clus-dv->data_area)) {
      PrintErr("Dbl Alloc: RootDir Clus:%X\n",i+dv->root_clus);
      errs++;
    }
    if (!LBtr(bits2,i+dv->root_clus-dv->data_area)) {
      PrintErr("UnAlloc: RootDir Clus:%X\n",i+dv->root_clus);
      errs++;
    }
  }

  errs+=RedSeaChkDskLst(dv,FilesFind(files_find_mask,FUF_RECURSE),
	bits,bits2,size,bpc);
  for (i=1;i<size;i++)
    if (Bt(bits2,i)) {
      PrintWarn("Shouldn't Alloc Clus:%0X\n",i+dv->data_area);
      errs++;
      if (ChkDskConfirm(_fix,_confirm))
	RedSeaFreeClus(dv,i+dv->data_area,1);
    }

  Free(files_find_mask);
  Free(bits);
  Free(bits2);
  Drv(Drv2Let(old_dv));
  Cd(old_dir);
  Free(old_dir);
  return errs;
}

I64 FAT32ChkDskLst(CDrv *dv,CDirEntry *tmpde1,
	U8 *bits,U32 *bits2,I64 size,I64 bpc)
{
  CDirEntry *tmpde2;
  I64 i,c,errs=0;
  while (tmpde1) {
    tmpde2=tmpde1->next;
    if (tmpde1->attr & RS_ATTR_DIR && tmpde1->sub)
      errs+=FAT32ChkDskLst(dv,tmpde1->sub,bits,bits2,size,bpc);
    i=0;
    c=tmpde1->clus;
    while (0<c<0x0FFFFFF8) {
      if (c>=size) {
	PrintErr("Invalid Clus:%Q Clus:%X\n",tmpde1->full_name,c);
	errs++;
	break;
      }
      if (LBts(bits,c)) {
	PrintErr("Dbl Alloc:%Q Clus:%X\n",tmpde1->full_name,c);
	errs++;
      }
      if (!bits2[c]) {
	PrintErr("UnAlloc:%Q Clus:%X\n",tmpde1->full_name,c);
	errs++;
      } else
	bits2[c]=0;
      c=ClusNumNext(dv,c);
      i++;
    }
    if (!(tmpde1->attr & RS_ATTR_DIR)) {
      i*=bpc;
      if (tmpde1->size>i) {
	PrintErr("Alloced File Too Short:%Q\n",tmpde1->full_name);
	errs++;
      }
      if (i>tmpde1->size+bpc-1) {
	PrintWarn("Alloced File Too Long:%Q\n",tmpde1->full_name);
	errs++;
      }
    }
    DirEntryDel(tmpde1);
    tmpde1=tmpde2;
  }
  return errs;
}

U32 *FATBitmap(CDrv *dv)
{
  I64 i;
  U32 *map=CAlloc(dv->fat_limit*4+BLK_SIZE);
  Bool unlock=DrvLock(dv);
  try {
    if (dv->fat_bits==32) {
      BlkRead(dv,map,dv->fat1,(dv->fat_limit*4+BLK_SIZE-1)>>BLK_SIZE_BITS);
      for (i=2;i<dv->fat_limit;i++) map[i]&=0x0FFFFFFF;
    } else
      for (i=2;i<dv->fat_limit;i++)
        map[i]=FATEntryRead(dv,i);
    map[0]=map[1]=1;
    if (unlock) DrvUnlock(dv);
  } catch {
    Free(map);
    if (unlock) DrvUnlock(dv);
  }
  return map;
}

I64 FAT32ChkDsk(U8 drv_let,Bool *_fix,Bool *_confirm)
{
  I64 i,bpc,size,c,errs=0;
  CDrv *dv=Let2Drv(drv_let),*old_dv=Fs->cur_dv;
  U8 *files_find_mask=MStrPrint("%c:/*",Drv2Let(dv)),
	*old_dir=StrNew(Fs->cur_dir),
	*bits;
  U32 *bits2;
  Drv(drv_let);
  "Scanning...\n";
  size=dv->fat_limit;
  bpc=dv->spc<<BLK_SIZE_BITS;
  bits=CAlloc((size+7)>>3);
  bits2=FATBitmap(dv);

  c=dv->root_clus;
  while (0<c<0x0FFFFFF8) {
    if (c>=size) {
      PrintErr("Invalid Clus: RootDir Clus:%X\n",c);
      errs++;
      break;
    }
    if (LBts(bits,c)) {
      PrintErr("Dbl Alloc: RootDir Clus:%X\n",c);
      errs++;
    }
    if (!bits2[c]) {
      PrintErr("UnAlloc: RootDir Clus:%X\n",c);
      errs++;
    } else
      bits2[c]=0;
    c=ClusNumNext(dv,c);
  }

  errs+=FAT32ChkDskLst(dv,FilesFind(files_find_mask,FUF_RECURSE),
	bits,bits2,size,bpc);

  for (i=2;i<size;i++)
    if (bits2[i] && !(dv->fat_bits==12 && bits2[i]==0xFF7) &&
        !(dv->fat_bits==16 && bits2[i]==0xFFF7) &&
        !(dv->fat_bits==32 && bits2[i]==0x0FFFFFF7)) {
      PrintWarn("Shouldn't Alloc Clus:%0X\n",i);
      errs++;
      if (ChkDskConfirm(_fix,_confirm))
	FAT32FreeClus(dv,i);
    }
  Free(files_find_mask);
  Free(bits);
  Free(bits2);
  Drv(Drv2Let(old_dv));
  Cd(old_dir);
  Free(old_dir);
  return errs;
}

public I64 DirUpFix(U8 drv_let=0,Bool fix=FALSE)
{//Folders in the main folder of a FAT32 drive whose '..' names the main folder's
//own cluster. The standard wants 0 there. Older versions wrote it wrong.
//Returns how many are still wrong. Nothing else is changed, whatever else '..' says.
  CDrv *dv=Let2Drv(drv_let);
  CDirEntry *all,*de;
  CFAT32DirEntry sector[FAT32_ENTRIES_PER_BLK];
  I64 blk,c,errs=0;
  Bool unlock=FALSE;
  U8 *mask;
  if (dv->fs_type!=FSt_FAT32 || dv->fat_bits!=32)
    return 0;
  mask=MStrPrint("%c:/*",Drv2Let(dv));
  all=FilesFind(mask,FUF_JUST_DIRS);
  Free(mask);
  for (de=all;de;de=de->next)
    if (de->name[0]!='.' && 2<=de->clus<dv->fat_limit) {
      try {
	unlock=DrvLock(dv);
	blk=Clus2Blk(dv,de->clus);
	BlkRead(dv,sector,blk,1);
	c=sector[1].clus_lo|sector[1].clus_hi<<16;
	if (!MemCmp(sector[1].name,"..         ",11) &&
	      sector[1].attr&RS_ATTR_DIR && c==dv->root_clus) {
	  if (fix) {
	    sector[1].clus_lo=0;
	    sector[1].clus_hi=0;
	    BlkWrite(dv,sector,blk,1);
	    "%Q: the entry for the folder above is repaired\n",de->full_name;
	  } else {
	    "%Q: the entry for the folder above should be 0\n",de->full_name;
	    errs++;
	  }
	}
	if (unlock) DrvUnlock(dv);
      } catch {
	if (unlock) DrvUnlock(dv);
	if (Fs->except_ch=='NvIO' || Fs->except_ch=='BlkDev') {	//The other folders can still be looked at
	  Fs->catch_except=TRUE;
	  "%Q: can't be read or written\n",de->full_name;
	  errs++;
	}
      }
      unlock=FALSE;
    }
  DirTreeDel(all);
  return errs;
}

class CTwoName
{//One of several names for the same clusters
  CTwoName *next;
  I64 clus;
  Bool dir,done,fail;
  U8 *name;
};

class CTwoNames
{
  I64 pass,limit;
  U8 *seen,*twice;	//A bit for each cluster that a file or folder begins with
  CTwoName *first,*last;
};

U0 TwoNamesWalk(CTwoNames *t)
{//The current folder and those in it, one folder's list at a time. Pass 0 finds clusters with more than one name,
//pass 1 the names. Each folder is read once, whatever leads to it: so a folder inside itself ends too.
  CDirEntry *all=FilesFind("*"),*e;
  CTwoName *n;
  Bool old;
  for (e=all;e;e=e->next)
    if (StrCmp(e->name,".") && StrCmp(e->name,"..") && 2<=e->clus<t->limit) {
      old=LBts(t->seen,e->clus);
      if (!t->pass) {
	if (old) LBts(t->twice,e->clus);
      } else if (Bt(t->twice,e->clus)) {
	n=CAlloc(sizeof(CTwoName));
	n->clus=e->clus;
	n->dir=ToBool(e->attr&RS_ATTR_DIR);
	n->name=StrNew(e->full_name);
	if (t->last) t->last->next=n;
	else t->first=n;
	t->last=n;
      }
      if (!old && e->attr&RS_ATTR_DIR)
	if (Cd(e->name)) {
	  TwoNamesWalk(t);
	  Cd("..");
	}
    }
  DirTreeDel(all);
}

U0 TwoNamesFree(CTwoNames *t)
{
  CTwoName *n;
  while (n=t->first) {
    t->first=n->next;
    Free(n->name);
    Free(n);
  }
  Free(t->seen);
  Free(t->twice);
  MemSet(t,0,sizeof(CTwoNames));
}

U0 TwoNamesRead(CTwoNames *t,CDrv *dv)
{
  U8 *old_dir=StrNew(Fs->cur_dir);
  CDrv *old_dv=Fs->cur_dv;
  MemSet(t,0,sizeof(CTwoNames));
  try {
    t->limit=dv->fat_limit;
    t->seen=MAlloc((t->limit+7)>>3);
    t->twice=CAlloc((t->limit+7)>>3);
    Drv(Drv2Let(dv));
    for (t->pass=0;t->pass<2;t->pass++) {
      MemSet(t->seen,0,(t->limit+7)>>3);
      if (2<=dv->root_clus<t->limit) LBts(t->seen,dv->root_clus);
      Cd("/");
      TwoNamesWalk(t);
    }
  } catch {
    TwoNamesFree(t);
    Drv(Drv2Let(old_dv));
    Cd(old_dir);
    Free(old_dir);
  }
  Drv(Drv2Let(old_dv));
  Cd(old_dir);
  Free(old_dir);
}

I64 DirUpClus(CDrv *dv,I64 clus)
{//Where a folder's '..' leads to
  CFAT32DirEntry sector[FAT32_ENTRIES_PER_BLK];
  I64 res;
  BlkRead(dv,sector,Clus2Blk(dv,clus),1);
  res=sector[1].clus_lo|sector[1].clus_hi<<16;
  if (!res) res=dv->root_clus;
  return res;
}

I64 DirOfClus(CDrv *dv,U8 *name)
{//The first cluster of the folder that a file or folder is in
  U8 *dir=StrNew(name+2);
  I64 res;
  StrLastRem(dir,"/");
  res=Name2DirClus(dv,dir);
  Free(dir);
  return res;
}

Bool TwoNamesPart(CDrv *dv,CTwoName *a,CTwoName *b)
{//A folder keeps one name: the one in the folder that its '..' leads to. A file's second name gets a copy of its own,
//as it may be another file by now that got the same room.
  U8 *tmp,*leaf;
  Bool (*unname)(U8 *name);
  Bool (*move)(U8 *src,U8 *dst);
  CTwoName *drop=NULL;
  I64 up;
  Bool res=FALSE,named=FALSE;
  unname=FMKernelFun("FileUnname");
  move=FMKernelFun("FileMove");
  if (!unname || !move) return FALSE;
  if (a->dir) {
    up=DirUpClus(dv,b->clus);
    if (DirOfClus(dv,a->name)==up) drop=b;
    else if (DirOfClus(dv,b->name)==up) drop=a;
    if (drop) {
      if (res=(*unname)(drop->name)) "%Q: this second name of the folder is taken away\n",drop->name;
    }
    return res;
  }
  leaf=StrLastOcc(b->name,"/")+1;
  tmp=StrNew(b->name);
  StrLastRem(tmp,"/");
  leaf=MStrPrint("%s/TwoNames-%s",tmp,leaf);
  Free(tmp);
  tmp=leaf;
  if (!FileFind(tmp)) {
    try {
      if (CopySingle(b->name,tmp))
	if (res=(*unname)(b->name)) named=(*move)(tmp,b->name);
    } catch
      if (Fs->except_ch!='Break') Fs->catch_except=TRUE;	//No room, or it can't be read
  }
  if (named) "%Q: has its own copy now\n",b->name;
  else if (res) PrintErr("\"%Q\" is whole and has its own copy now, but under another name: \"%Q\"\n",b->name,tmp);
  Free(tmp);
  return res;
}

public I64 DskTwoNames(U8 drv_let=0,Bool fix=FALSE,Bool confirm=TRUE)
{//Two names for one file or folder on a FAT drive. Up to build 12 a program that was ended while it renamed or
//moved something could leave them. If one is deleted, the other one's contents are lost. Names them all. Returns
//how many names too many are left.
  CDrv *dv=Let2Drv(drv_let);
  CTwoNames t;
  CTwoName *a,*b;
  Bool again=TRUE,said=FALSE;
  I64 left=0;
  if (dv->fs_type!=FSt_FAT32) return 0;
  while (again) {
    again=FALSE;
    left=0;
    TwoNamesRead(&t,dv);
    if (!said)
      for (a=t.first;a;a=a->next)
	for (b=t.first;b!=a;b=b->next)
	  if (b->clus==a->clus && b->dir==a->dir) {
	    PrintErr("Two names for the same clusters: \"%Q\" and \"%Q\"\n",b->name,a->name);
	    break;
	  }
    said=TRUE;
    for (a=t.first;a && !again;a=a->next)
      if (!a->done)
	for (b=a->next;b && !again;b=b->next)
	  if (b->clus==a->clus && b->dir==a->dir) {
	    b->done=b->fail=TRUE;
	    left++;
	    if (ChkDskConfirm(&fix,&confirm)) {
	      if (TwoNamesPart(dv,a,b)) {
		b->fail=FALSE;
		left--;
		if (a->dir) again=TRUE;	//Other names found here may have led through the one that is gone
	      }
	    }
	  }
    if (fix && !again)
      for (b=t.first;b;b=b->next)
	if (b->fail) PrintErr("This name can't be separated from the other one: \"%Q\"\n",b->name);
    TwoNamesFree(&t);
  }
  return left;
}

public I64 DskChk(U8 drv_let=0,Bool fix=FALSE,Bool confirm=TRUE)
{//Check disk for allocation errors and, optionally, fix.
//You probably want to reformat and reinstall.
  I64 errs=0,n,two=DskTwoNames(drv_let,fix,confirm);
  CDrv *dv=Let2Drv(drv_let);
  switch (dv->fs_type) {
    case FSt_REDSEA:
      errs=RedSeaChkDsk(drv_let,&fix,&confirm);
      break;
    case FSt_FAT32:
      errs=FAT32ChkDsk(drv_let,&fix,&confirm);
      break;
    default:
      PrintErr("File System Not Supported\n");
  }
  if (errs) {
    if (fix)
      "It might be a little better.  ";
    "Copy files to another partition or CD/DVD, "
	  "reformat, and copy back.  "
	  "Or, copy from a back-up.\n";
  }
  if (n=DirUpFix(drv_let)) {
    if (ChkDskConfirm(&fix,&confirm))
      n=DirUpFix(drv_let,TRUE);
  }
  return errs+n+two;
}

U0 RedSeaDrvView(U8 drv_let=0)
{
  CDrv *dv=Let2Drv(drv_let);
  I64 lohi,c1,i,x,y,l=(GR_HEIGHT-3*FONT_HEIGHT)*(GR_WIDTH-FONT_WIDTH<<1),
	s=dv->size+dv->drv_offset-dv->data_area;
  U8 *bitmap;
  CDC *dc=DCAlias;

  SettingsPush; //See $LK,"SettingsPush",A="MN:SettingsPush"$
  WinMax;
  WinBorder(ON);
  DocCursor;
  DocClear;
  DCFill;
  try {
    i=((s+7)>>3+BLK_SIZE-1)>>BLK_SIZE_BITS;
    bitmap=MAlloc(i<<BLK_SIZE_BITS);
    BlkRead(dv,bitmap,dv->fat1,i);
    i=0;
    for (y=0;y<GR_HEIGHT-3*FONT_HEIGHT;y++) {
      if (ScanKey)
	break;
      for (x=0;x<GR_WIDTH-FONT_WIDTH<<1;x++) {
	lohi=i*s;
	c1=lohi/l;
	if (Bt(bitmap,c1))
	  dc->color=ROP_XOR+BLUE^TRANSPARENT;
	else
	  dc->color=ROP_XOR+WHITE^TRANSPARENT;
	GrPlot(dc,x,y);
	i++;
      }
    }
    Free(bitmap);
  } catch
    DrvUnlock(dv);
  GetChar;

  SettingsPop;
  DCFill;
  DCDel(dc);
}
U0 FAT32DrvView(U8 drv_let=0)
{
  CDrv *dv=Let2Drv(drv_let);
  I64 lohi,c1,i,x,y,l=(GR_HEIGHT-3*FONT_HEIGHT)*(GR_WIDTH-FONT_WIDTH<<1),
	s=dv->fat_limit;
  U32 *bitmap;
  CDC *dc=DCAlias;

  SettingsPush; //See $LK,"SettingsPush",A="MN:SettingsPush"$
  WinMax;
  WinBorder(ON);
  DocCursor;
  DocClear;
  DCFill;
  try {
    bitmap=FATBitmap(dv);
    i=0;
    for (y=0;y<GR_HEIGHT-3*FONT_HEIGHT;y++) {
      if (ScanKey)
	break;
      for (x=0;x<GR_WIDTH-FONT_WIDTH<<1;x++) {
	lohi=i*s;
	c1=lohi/l;
	if (bitmap[c1])
	  dc->color=ROP_XOR+BLUE^TRANSPARENT;
	else
	  dc->color=ROP_XOR+WHITE^TRANSPARENT;
	GrPlot(dc,x,y);
	i++;
      }
    }
    Free(bitmap);
  } catch
    DrvUnlock(dv);
  GetChar;

  SettingsPop;
  DCFill;
  DCDel(dc);
}
public U0 DrvView(U8 drv_let=0)
{//Drive view. Graph the allocation map's fragmentation.
  CDrv *dv=Let2Drv(drv_let),*old_dv=Fs->cur_dv;
  Drv(drv_let);
  switch (dv->fs_type) {
    case FSt_REDSEA:
      RedSeaDrvView(drv_let);
      break;
    case FSt_FAT32:
      FAT32DrvView(drv_let);
      break;
    default:
      PrintErr("File System Not Supported\n");
  }
  Drv(Drv2Let(old_dv));
}

public U0 DskView(U8 drv_let=0)
{//Disk view. Pie chart of partition sizes.
  I64 i,j,attr,
	h=Fs->pix_width,
	v=Fs->pix_height,
	radius;
  CDrv *dv;
  CBlkDev *bd=Let2BlkDev(drv_let);
  CDC *dc=DCAlias;
  F64 sect_start,sect_end;

  SettingsPush; //See $LK,"SettingsPush",A="MN:SettingsPush"$
  DocCursor;
  DocClear;
  DCFill;
  if (h<v)
    radius=0.4*h;
  else
    radius=0.4*v;
  dc->color=BLACK;
  GrCircle(dc,h>>1,v>>1,radius);

  j=1;
  for (i=0;i<DRVS_NUM;i++) {
    dv=&blkdev.drvs[i];
    if (bd==dv->bd && dv->fs_type) {
      sect_start=-(dv->drv_offset*2*ã/(bd->max_blk+1));
      sect_end	=-((dv->drv_offset+dv->size)*2*ã/(bd->max_blk+1));
      dc->color=BLACK;
      GrLine(dc,h>>1,v>>1,
	    h>>1+radius*Cos(sect_start),
	    v>>1+radius*Sin(sect_start));
      GrLine(dc,h>>1,v>>1,
	    h>>1+radius*Cos(sect_end),
	    v>>1+radius*Sin(sect_end));

      attr=DrvTextAttrGet(Drv2Let(dv));
      dc->color=attr&15;
      GrPrint(dc,0,v-FONT_HEIGHT*j,"%C %-8Z",Drv2Let(dv),
	    dv->fs_type,"ST_DRV_TYPES");
      dc->color.c1=attr>>4;
      dc->color|=ROPF_DITHER;
      GrFloodFill(dc,
	    h>>1+(radius-4)*Cos((sect_start+sect_end)/2),
	    v>>1+(radius-4)*Sin((sect_start+sect_end)/2),FALSE);
      j++;
    }
  }

  GetChar(,FALSE);
  SettingsPop;
  DCFill;
  DCDel(dc);
}

I64 RedSeaUnusedDrvSpace(U8 drv_let=0)
{
  CDrv *dv=Let2Drv(drv_let);
  I64 res=0,i,l;
  U8 *bitmap;
  try {
    l=dv->size+dv->drv_offset-dv->data_area;
    i=((l+7)>>3+BLK_SIZE-1)>>BLK_SIZE_BITS;
    bitmap=MAlloc(i<<BLK_SIZE_BITS);
    BlkRead(dv,bitmap,dv->fat1,i);
    for (i=0;i<l;i++)
      if (!Bt(bitmap,i))
	res++;
    Free(bitmap);
  } catch
    DrvUnlock(dv);
  return res*BLK_SIZE*dv->spc;
}
I64 FAT32UnusedDrvSpace(U8 drv_let=0)
{
  CDrv *dv=Let2Drv(drv_let);
  I64 res=0,i,l;
  U32 *bitmap;
  try {
    l=dv->fat_limit;
    bitmap=FATBitmap(dv);
    for (i=0;i<l;i++)
      if (!bitmap[i])
	res++;
    Free(bitmap);
  } catch
    DrvUnlock(dv);
  return res*BLK_SIZE*dv->spc;
}
public I64 DrvUnused(U8 drv_let=0)
{//Returns unused size in bytes.
  CDrv *dv=Let2Drv(drv_let),*old_dv=Fs->cur_dv;
  U8 *old_dir=StrNew(Fs->cur_dir);
  I64 res=0;
  Drv(drv_let);
  switch (dv->fs_type) {
    case FSt_REDSEA:
      res=RedSeaUnusedDrvSpace(drv_let);
      break;
    case FSt_FAT32:
      res=FAT32UnusedDrvSpace(drv_let);
      break;
    default:
      PrintErr("File System Not Supported\n");
  }
  Drv(Drv2Let(old_dv));
  Cd(old_dir);
  Free(old_dir);
  return res;
}
