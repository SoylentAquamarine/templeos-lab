#help_index "AutoComplete/Dictionary"
acd.has_words=FileFind(ACD_WORD_FILENAME);
acd.has_defs =FileFind(ACD_DEF_FILENAME);

public U0 ACDWordsLoad()
{//Put words from word list into hash table.
  I64 size;
  CHashGeneric *tmph;
  U8 *in_ptr,*in_start,*st2;
  U16 *d;
  acd.num_words=0;
  if (in_ptr=FileReadOrNone(ACD_WORD_FILENAME,&size)) {
    in_start=in_ptr;
    Free(acd.word_lst);
    acd.word_lst=AMAlloc(size);
    MemCpy(acd.word_lst,in_start,size);
    acd.word_lst_size=size;

    while (in_ptr<in_start+size) {
      if (*in_ptr==ACD_WORD_CHAR)
	in_ptr++;
      if (*in_ptr) {
	st2=MStrUtil(in_ptr,SUF_TO_UPPER);
	tmph=ACAlloc(sizeof(CHashGeneric)+StrLen(st2)+1);
	StrCpy(tmph+1,st2);
	Free(st2);
	in_ptr+=StrLen(in_ptr)+1;
	tmph->str=tmph+1;
	tmph->use_cnt=1;
	tmph->type=HTT_DICT_WORD;
	d=in_ptr;
	tmph->user_data0=*d;
	in_ptr+=2;
	HashAdd(tmph,ac.hash_table);
	acd.num_words++;
      } else
	in_ptr+=3;
    }
    Free(in_start);
  }
}

#help_index "AutoComplete"
CHashAC *ACHashAdd(U8 *w)
{
  CHashAC *tmpw=HashFind(w,ac.hash_table,HTT_WORD);
  if (tmpw) {
    tmpw->hits++;
    return tmpw;
  }
  tmpw=ACAlloc(sizeof(CHashAC));
  tmpw->str=AStrNew(w);
  tmpw->type=HTT_WORD;
  tmpw->use_cnt=1;
  tmpw->hits=1;
  HashAdd(tmpw,ac.hash_table);
  ac.num_words++;
  return tmpw;
}

U0 ACSingleFileAdd(U8 *buf)
{
  I64 ch;
  U8 *ptr=buf,*ptr2,*ptr3;
  while (TRUE) {
    while (TRUE) {
      if (ch=*ptr++) {
	if (Bt(char_bmp_alpha_numeric,ch))
	  break;
      } else
	return;
    }
    ptr3=ptr;
    ptr2=ptr;
    ptr--;
    while (TRUE) {
      if (ch=*ptr2++) {
	if (Bt(char_bmp_alpha_numeric,ch))
	  *ptr3++=ch;
	else if (ch!=CH_CURSOR)
	  break;
      } else {
	ptr2--;
	break;
      }
    }
    *ptr3=0;
    ACHashAdd(ptr);
    ptr=ptr2;
  }
}

U0 ACMainFileLstTraverse(U8 *files_find_mask)
{
  U8 *buf;
  CDirEntry *tmpde,*tmpde1;
  try {
    tmpde=tmpde1=FilesFind(files_find_mask,
	  FUF_RECURSE|FUF_JUST_TXT|FUF_JUST_FILES|FUF_CLUS_ORDER);
    while (tmpde) {
      if (!StrMatch("/System/Sqlite/",tmpde->full_name)) {	//4 MB nobody types from, 1 MB of words
	"%Q\n",tmpde->full_name;
	if (buf=FileReadOrNone(tmpde->full_name)) ACSingleFileAdd(buf);
	Free(buf);
      }
      tmpde=tmpde->next;
    }
  } catch
    Fs->catch_except=TRUE;
  DirTreeDel(tmpde1);
}

#define ACD_OLD_MIN	0x10000	//The old files were far bigger, even packed. Ours are far smaller

Bool ACDOldFile(U8 *name)
{
  CDirEntry de;
  if (!FileFind(name,&de)) return FALSE;
  Free(de.full_name);
  return de.size>ACD_OLD_MIN;
}

U0 ACDOldSwap(U8 *dir,U8 *leaf)
{//Where an old file is, packed or not, put this system's. leaf is the name of ours
  U8 *new=MStrPrint("::/System/Adam/AutoComplete/%s",leaf),
	*dst=MStrPrint("%s/Adam/AutoComplete/%s",dir,leaf),
	*other=StrNew(dst);
  I64 len=StrLen(other);
  if (len>2 && !StrCmp(other+len-2,".Z")) other[len-2]=0;
  else {
    Free(other);
    other=MStrPrint("%s.Z",dst);
  }
  if ((ACDOldFile(dst) || ACDOldFile(other)) && !ACDOldFile(new)) {
    if (FileFind(dst)) Del(dst);
    if (FileFind(other)) Del(other);
    Copy(new,dst);
  }
  Free(new);
  Free(dst);
  Free(other);
}

U0 ACDOldGone()
{//An update leaves the version before on the disk, and never writes the rescue copy on D.
//Their dictionary and word list, from before CalicOS had its own, go out here.
  U8 *dir="C:/System\0C:/SystemA\0C:/SystemB\0D:/System\0";
  while (*dir) {
    try {
      if (Let2Drv(*dir,FALSE)) {
	ACDOldSwap(dir,"ACDefs.DATA");
	ACDOldSwap(dir,"ACWords.DATA.Z");
      }
    } catch
      Fs->catch_except=TRUE;	//A drive that can't be read or written keeps its files
    dir+=StrLen(dir)+1;
  }
}

public U0 ACInit(U8 *mask=NULL)
{//Read files and build AutoComplete statistics.
  LBtr(&sys_run_level,RLf_AUTO_COMPLETE);
  AutoComplete;
  while (LBts(&ac.flags,ACf_INIT_IN_PROGRESS))
    Yield;
  try {
    if (sys_boot_blk!=3) ACDOldGone;	//Safe mode changes no files

    HashTableDel(ac.hash_table);
    ac.hash_table=HashTableNew(2048,adam_task);

    ac.num_words=0;
    Free(ac.cur_word);
    ac.cur_word=NULL;

    if (mask)
      ACMainFileLstTraverse(mask);

    ACDWordsLoad;
  } catch
    LBtr(&ac.flags,ACf_INIT_IN_PROGRESS);	//Another task would wait for ever. The exception goes on
  LBtr(&ac.flags,ACf_INIT_IN_PROGRESS);
  LBts(&sys_run_level,RLf_AUTO_COMPLETE);
  AutoComplete(ON);
}

I64 AutoCompleteSize()
{
  if (ac.hash_table)
    return HashTableSize2(ac.hash_table)+MSize2(acd.word_lst);
  else
    return 0;
}
