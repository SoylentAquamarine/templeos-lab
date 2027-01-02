#help_index "DolDoc/Link"

/* See $LK,"CalicOS Link Types",A="MN:ST_LINK_TYPES"$.
"filename"
"FI:filename"
"FA:haystack_filename,needle_anchor_str"
"FF:haystack_filename,needle_str"
"FF:haystack_filename,needle_str:occurnum"
"FL:filename,linenum"
"MN:SymName"
"PI:filename"
"PF:haystack_filename,needle_str"
"PF:haystack_filename,needle_str:occurnum"
"PL:filename,linenum"
"DN:word"
"DN:word,defnum"
"HI:index"
"AD:code_address_number"
"AD:SymName"

To edit a doc structure already in memory. See $LK,"SpriteEdText",A="MN:SpriteEdText"$().
"AI:doc_address"
"AA:haystack_doc_address,needle_anchor_str"
"AF:haystack_doc_address,needle_str"
"AF:haystack_doc_address,needle_str:occurnum"
"AL:doc_address,linenum"
*/

#define LK_FILE 	0
#define LK_FILE_ANCHOR	1
#define LK_FILE_FIND	2
#define LK_FILE_LINE	3
#define LK_MAN_PAGE	4
#define LK_PLAIN	5
#define LK_PLAIN_FIND	6
#define LK_PLAIN_LINE	7
#define LK_RETIRED	8 //"BF:", was Bible links. Keeps the numbers after it.
#define LK_DEF		9
#define LK_HELP_INDEX	10
#define LK_ADDR		11
#define LK_DOC		12 //See $LK,"SpriteEdText",A="MN:SpriteEdText"$()
#define LK_DOC_ANCHOR	13
#define LK_DOC_FIND	14
#define LK_DOC_LINE	15
#define LK_PLACE_ANCHOR	16

public U8 *DocEntryLink(CDoc *doc,CDocEntry *doc_e)
{//MAlloc new str, either tag or aux_str if link.
  if (doc_e->de_flags&DOCEF_LINK) {
    if (doc_e->de_flags & DOCEF_AUX_STR)
      return StrNew(doc_e->aux_str,doc->mem_task);
    else if (doc_e->de_flags & DOCEF_TAG)
      return StrNew(doc_e->tag,doc->mem_task);
  }
  return NULL;
}

Bool DocLinkMem(U8 *st)
{//Does this link lead to a document in memory, by its address? A file can't know one
  return StrLen(st)>3 && st[2]==':' && ToUpper(*st)=='A' && StrOcc("IAFL",ToUpper(st[1]));
}

extern I64 PopUp2(U8 *b1,I64 n1,U8 *b2,I64 n2,U8 *header=NULL,U8 *footer=NULL);

Bool DocUnsaved(CDoc *doc)
{//Was it changed, and is it different from the file?
  I64 size,size2=0;
  U8 *buf,*old;
  Bool res=TRUE;
  if (!doc->undo_cnt && !(doc->flags&DOCF_UNDO_DIRTY)) return FALSE;
  if (doc->filename.name[0]=='A' && doc->filename.name[2]==':') return FALSE;
  buf=DocSave(doc,&size);
  if (old=FileReadOrNone(doc->filename.name,&size2)) {	//A damaged one differs: ask, so that the text isn't lost
    if (size==size2 && !MemCmp(buf,old,size)) res=FALSE;
    Free(old);
  }
  Free(buf);
  return res;
}

Bool DocSame(CDoc *doc,U8 *was,I64 size)
{//Esc: is it still what it was when it was opened? Then its file stays as it is, and whoever only reads changes
//nothing. Written with Ctrl-S and changed back, or a new file: no
  I64 size2;
  U8 *buf;
  Bool res;
  if (!was || doc->flags&DOCF_WRITTEN || !FileFind(doc->filename.name,,FUF_JUST_FILES)) return FALSE;
  buf=DocSaveText(doc,&size2);
  res=size==size2 && !MemCmp(was,buf,size);
  Free(buf);
  return res;
}

I64 DocSaveAsk(CDoc *doc)
{//1: save. 0: don't. Below 0: go on editing
  U8 *name=StrLastOcc(doc->filename.name,"/"),*st;
  I64 res;
  if (name) name++;
  else name=doc->filename.name;
  st=MStrPrint("\n Save the changes in %s?\n",name);
  res=PopUp2("Save",1,"Don't save",0,st);
  Free(st);
  return res;
}

Bool DocFileEd(I64 _type,U8 *filename,
	U8 *needle_str,I64 *_num,I64 edf_dof_flags)
{
  I64 type=_type,flags=0,old_border_src=Fs->border_src,ask;
  CDocEntry *doc_e;
  CDoc *doc;
  Bool old_silent=Bt(&Fs->display_flags,DISPLAYf_SILENT),
	res=FALSE,other_found=FALSE;
  U8 *st1,*st2,*was=NULL;
  I64 was_size;
  try {
    switch (type) {
      case LK_PLAIN:
	flags=DOCF_PLAIN_TEXT|DOCF_NO_CURSOR;
      case LK_DOC:
	type=LK_FILE;
	break;
      case LK_DOC_ANCHOR:
	type=LK_FILE_ANCHOR;
	break;
      case LK_PLAIN_FIND:
	flags=DOCF_PLAIN_TEXT|DOCF_NO_CURSOR;
      case LK_DOC_FIND:
	type=LK_FILE_FIND;
	break;
      case LK_PLAIN_LINE:
	flags=DOCF_PLAIN_TEXT|DOCF_NO_CURSOR;
      case LK_DOC_LINE:
	type=LK_FILE_LINE;
	break;
    }

    flags|=DOCF_ALLOW_UNDO;

    if (LK_DOC<=_type<=LK_DOC_LINE) {
      doc=Str2I64(filename);//See $LK,"SpriteEdText",A="MN:SpriteEdText"$()
      res=TRUE;
    } else {
      st1=StrNew(filename);
      st2=StrNew(filename);
      StrLastRem(st1,"/",st2); //st2 is name without dir
      if (!FileNameChk(st2))
	doc=NULL;
      else {
	Silent;
	if (Bt(&edf_dof_flags,EDf_BAIL)) //if bail, scan parents
	  res=FileFind(filename,,
		FUF_JUST_FILES|FUF_Z_OR_NOT_Z|FUF_SCAN_PARENTS);
	else if (!(res=FileFind(filename,,FUF_JUST_FILES)))
	  other_found=FileFind(filename,,
		FUF_JUST_FILES|FUF_Z_OR_NOT_Z|FUF_SCAN_PARENTS);
	doc=DocRead(filename,flags);
	doc->desc='Edit';
	Silent(old_silent);
	Fs->border_src=BDS_ED_FILENAME_DRV;
      }
      Free(st1);
      Free(st2);
    }
    if (!doc||doc->doc_signature!=DOC_SIGNATURE_VAL)
      res=FALSE;
    else {
      if (Bt(&edf_dof_flags,EDf_COLLAPSE))
	DocCollapse(TRUE,doc);
      else if (Bt(&edf_dof_flags,EDf_UNCOLLAPSE))
	DocCollapse(FALSE,doc);

      if (res || other_found)
	switch (type) {
	  case LK_FILE_LINE:
	    res=DocGoToLine(doc,*_num);
	    break;
	  case LK_FILE_ANCHOR:
	    res=DocAnchorFind(doc,needle_str);
	    break;
	  case LK_FILE_FIND:
	    res=DocFind(doc,,needle_str,*_num);
	    break;
	  default:
	    DocCenter(doc);
	}
      *_num=doc->cur_entry->y+1;

      if (edf_dof_flags&EDF_WAS_WRITE)
	res=FALSE;
      if (!(edf_dof_flags&EDF_BAIL)) {
	if (*doc->filename.name)
	  doc->filename.dirc=DirContextNew(doc->filename.name);
	else
	  doc->filename.dirc=NULL;
	if (wt_keep_fp && !(LK_DOC<=_type<=LK_DOC_LINE)) (*wt_keep_fp)(doc,FALSE);
	if (!(LK_DOC<=_type<=LK_DOC_LINE)) {
	  doc->flags&=~DOCF_WRITTEN;
	  was=DocSaveText(doc,&was_size);
	}
dfe_again:
	if (DocEd(doc,edf_dof_flags|DOF_DONT_HOME)) {
	  DocLock(doc);
	  doc_e=doc->cur_entry;
	  if (doc_e!=doc && DocChosen(doc,doc_e))
	    DocEntryRun(doc,doc_e,TRUE);
	  DocUnlock(doc);
	  if (!(LK_DOC<=_type<=LK_DOC_LINE)) {
	    if (!DocSame(doc,was,was_size)) DocWrite(doc);
	    if (edf_dof_flags&EDF_WAS_WRITE)
	      res=TRUE;
	  }
	} else if (!(LK_DOC<=_type<=LK_DOC_LINE) && DocUnsaved(doc)) {//Closed with X
	  ask=DocSaveAsk(doc);
	  if (ask<0) goto dfe_again;
	  if (ask) DocWrite(doc);
	}
	if (wt_keep_fp && !(LK_DOC<=_type<=LK_DOC_LINE)) (*wt_keep_fp)(doc,TRUE);
	DirContextDel(doc->filename.dirc);
      }
      if (!(LK_DOC<=_type<=LK_DOC_LINE))
	DocDel(doc);
    }
  } catch {
    Silent(old_silent);
    Fs->border_src=old_border_src;
    if (Fs->except_ch=='Compress') PrintErr("This file is damaged and can't be opened:\n%Q\n",filename);	//FileRead was silent
    res=FALSE;
  }
  Free(was);
  Fs->border_src=old_border_src;
  return res;
}

#define DFT_ADDR_LINK_BIN_SIZE	64

Bool DocLinkAddr(U8 *_st,U8 **_addr)
{//The address in an "AD:" link: a number, or the name of one function, variable or label, with or
//without "&". Nothing else, and never compiled: the document may come from a stranger.
  U8 *st=MStrUtil(_st,SUF_REM_SPACES),*name=st,*end;
  CHashSrcSym *tmph;
  Bool res=FALSE;
  if ('0'<=*name<='9') {
    *_addr=Str2I64(name,,&end);
    res=!*end;
  } else {
    if (*name=='&') name++;
    if (tmph=HashFind(name,Fs->hash_table,HTT_FUN|HTT_GLBL_VAR|HTT_EXPORT_SYS_SYM)) {
      res=TRUE;
      if (tmph->type&HTT_FUN) {
	*_addr=tmph(CHashFun *)->exe_addr;
	if (Bt(&tmph(CHashFun *)->flags,Cf_EXTERN)) res=FALSE;
      } else if (tmph->type&HTT_GLBL_VAR)
	*_addr=tmph(CHashGlblVar *)->data_addr;
      else
	*_addr=tmph(CHashExport *)->val;
    }
  }
  Free(st);
  return res;
}

public I64 EdLinkCvt(U8 *link_st,U8 **_filename=NULL,U8 **_needle_str=NULL,
	I64 *_num=NULL,I64 edf_dof_flags=0,Bool checking=FALSE)
{//$LK,"Editor Link",A="MN:LK_FILE"$--> filename, needle_str and line number.
  U8 *st,*ptr,*filename=NULL,*needle_str=NULL,*filename2,*addr;
  I64 res,i,num=1;
  CHashSrcSym *tmph;
  if (!link_st||!*link_st) {
    if (edf_dof_flags&EDF_BAIL)
      return -1;
    link_st=blkdev.tmp_filename;
  }
  st=StrNew(link_st);
  res=LK_FILE;
  if (StrLen(st)>3 && st[2]==':') {
    st[2]=0;
    filename2=st+3;
    switch (res=DefineMatch(st,"ST_LINK_TYPES",LMF_IGNORE_CASE)) {
      case LK_MAN_PAGE:
	if (tmph=HashFind(filename2,Fs->hash_table,HTG_SRC_SYM))
	  res=EdLinkCvt(tmph->src_link,&filename,
		&needle_str,&num,edf_dof_flags,checking);
	else
	  res=-1;
	goto lc_done;
      case LK_ADDR:
	if (checking) goto lc_done;
	if (ptr=StrLastOcc(filename2,",")) {
	  *ptr=0;
	  i=Str2I64(ptr+1);
	} else
	  i=DFT_ADDR_LINK_BIN_SIZE;
	if (DocLinkAddr(filename2,&addr) && (ptr=SrcEdLink(addr,i))) {
	  res=EdLinkCvt(ptr,&filename,&needle_str,&num,edf_dof_flags);
	  Free(ptr);
	} else
	  res=-1;
	goto lc_done;
      case LK_DEF:
	if (ptr=StrLastOcc(filename2,",")) {
	  *ptr=0;
	  i=Str2I64(ptr+1);
	} else
	  i=-1;
	filename=StrNew(filename2);
	num=i;
	goto lc_done;
      case LK_HELP_INDEX:
	filename=StrNew(filename2);
	goto lc_done;
      case LK_RETIRED:
	res=-1;
	break;
      case LK_FILE_LINE:
      case LK_PLAIN_LINE:
      case LK_DOC_LINE:
	if (ptr=StrLastOcc(filename2,",")) {
	  *ptr=0;
	  num=Str2I64(ptr+1);
	}
	break;
      case LK_FILE_ANCHOR:
      case LK_DOC_ANCHOR:
	if (ptr=StrLastOcc(filename2,",")) {
	  *ptr=0;
	  needle_str=StrNew(ptr+1);
	}
	break;
      case LK_FILE_FIND:
      case LK_PLAIN_FIND:
      case LK_DOC_FIND:
	if (ptr=StrLastOcc(filename2,",")) {
	  *ptr=0;
	  needle_str=StrNew(ptr+1);
	  if (ptr=StrLastOcc(needle_str,":")) {
	    *ptr=0;
	    num=Str2I64(ptr+1);
	  }
	}
	break;
    }
  } else
    filename2=st;
  if (res>=0) {
    if (LK_DOC<=res<=LK_DOC_LINE)
      filename=StrNew(filename2); //Holds document address as number.
    else
      filename=FileNameAbs(filename2,FUF_Z_OR_NOT_Z);
  }
lc_done:
  Free(st);
  if (_filename)
    *_filename=filename;
  else
    Free(filename);
  if (_needle_str)
    *_needle_str=needle_str;
  else
    Free(needle_str);
  if (_num)
    *_num=num;
  return res;
}

extern Bool HelpIndexExists(U8 *idx);

public Bool DocLinkChk(CDoc *doc,U8 *link_st,I64 *_unchecked=NULL)
{//Check for bad $LK,"Editor Link",A="MN:LK_FILE"$.
  U8 *filename=NULL,*needle=NULL,*st;
  I64 type,num;
  Bool res=FALSE;
  CDirContext *dirc;
  if (_unchecked) *_unchecked=-1;
  if (link_st) {
    st=FileNameAbs(doc->filename.name);
    dirc=DirContextNew(st);
    Free(st);
    switch (type=EdLinkCvt(link_st,&filename,&needle,&num,EDF_BAIL,TRUE)) {
      case -1:
	break;
      case LK_FILE_LINE:
      case LK_PLAIN_LINE:
      case LK_PLAIN:
      case LK_FILE:
//We don't check line number
	res=FileFind(filename,,
	      FUF_JUST_FILES|FUF_Z_OR_NOT_Z|FUF_SCAN_PARENTS);
	break;
      case LK_HELP_INDEX:
	res=HelpIndexExists(filename);
	break;
      case LK_FILE_ANCHOR:
      case LK_FILE_FIND:
      case LK_PLAIN_FIND:
	if (needle && *needle)
	  res=DocFileEd(type,filename,needle,&num,EDF_BAIL);
	break;
      default://Dictionary, address and live document links.
	if (_unchecked) *_unchecked=type;
    }
    Free(needle);
    Free(filename);
    DirContextDel(dirc);
  }
  return res;
}

public U8 *DocLinkFile(U8 *link_st,CTask *mem_task=NULL)
{//Return the file for an $LK,"Editor Link Types",A="MN:LK_FILE"$.
  U8 *filename=NULL,*st,*res=NULL;
  if (link_st) {
    switch (EdLinkCvt(link_st,&filename)) {
      case LK_FILE:
      case LK_FILE_ANCHOR:
      case LK_FILE_FIND:
      case LK_FILE_LINE:
      case LK_PLAIN:
      case LK_PLAIN_FIND:
      case LK_PLAIN_LINE:
	st=FileNameAbs(filename,FUF_Z_OR_NOT_Z|FUF_SCAN_PARENTS);
	res=StrNew(st);
	Free(st);
	break;
    }
    Free(filename);
  }
  return res;
}
