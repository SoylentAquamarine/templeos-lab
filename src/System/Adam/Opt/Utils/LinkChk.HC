#help_index "Debugging;Cmd Line (Typically)"

class CLinkChkCounts
{
  I64 checked,bad,unchecked,reported;
};

I64 LinkChkDoc(CDoc *doc,I64 *_fuf_flags,CLinkChkCounts *counts)
{
  U8 *st;
  Bool found,unlock=DocLock(doc);
  CDoc *old_doc;
  CDocEntry *doc_e=doc->head.next;
  I64 res=0,type,entries=0;
  while (doc_e!=doc) {
    if (!(++entries&63)) Yield;
    if (ScanKey) {
      LBts(_fuf_flags,FUf_CANCEL);
      break;
    }
    if (st=DocEntryLink(doc,doc_e)) {
      old_doc=DocPut;
      DocLock(old_doc);
      Fs->put_doc=doc;
      found=DocLinkChk(doc,st,&type);
      Fs->put_doc=old_doc;
      DocUnlock(old_doc);
      if (type>=0) {
	counts->unchecked++;
	if (!Bts(&counts->reported,type))
	  "%s: not checked\n",DefineSub(type,"ST_LINK_TYPES");
      } else
	counts->checked++;
      if (type<0 && !found) {
	counts->bad++;
	PutFileLink(doc->filename.name,,doc_e->y+1);
	"$$RED$$ %04d:%Q\n$$FG$$",doc_e->y+1,st;
	res++;
      }
      Free(st);
    } else if (doc_e->type_u8==DOCT_ERROR) {
      PutFileLink(doc->filename.name,,doc_e->y+1);
      "$$RED$$ Doc Error\n$$FG$$";
      res++;
    }
    doc_e=doc_e->next;
  }
  if (unlock) DocUnlock(doc);
  return res;
}

I64 LinkChkFile(U8 *filename,I64 *_fuf_flags,CLinkChkCounts *counts)
{
  I64 res;
  CDoc *doc=DocRead(filename,DOCF_NO_CURSOR);
  res=LinkChkDoc(doc,_fuf_flags,counts);
  DocDel(doc);
  return res;
}
public I64 LinkChk(U8 *files_find_mask="/*",U8 *fu_flags=NULL)
{//Check documents for broken file links.
  I64 fuf_flags=0,res=0;
  CDirEntry *tmpde,*tmpde1;
  U8 *st;
  CLinkChkCounts counts;
  MemSet(&counts,0,sizeof(CLinkChkCounts));
  progress2_max=1;
  ScanFlags(&fuf_flags,Define("ST_FILE_UTIL_FLAGS"),"+r+$$+f+F+O");
  ScanFlags(&fuf_flags,Define("ST_FILE_UTIL_FLAGS"),fu_flags);
  tmpde=tmpde1=FilesFind(files_find_mask,fuf_flags);
  while (tmpde && !Bt(&fuf_flags,FUf_CANCEL)) {

    st=MStrPrint("Before %s Broke:%d",tmpde->full_name,res);
    if (StrLen(st)>PROGRESS_DESC_LEN-1)
      st[PROGRESS_DESC_LEN-1]=0;
    StrCpy(progress2_desc,st);
    Free(st);
    Yield;

    res+=LinkChkFile(tmpde->full_name,&fuf_flags,&counts);

    st=MStrPrint("After %s Broke:%d",tmpde->full_name,res);
    if (StrLen(st)>PROGRESS_DESC_LEN-1)
      st[PROGRESS_DESC_LEN-1]=0;
    StrCpy(progress2_desc,st);
    Free(st);
    Yield;

    tmpde=tmpde->next;
  }
  DirTreeDel(tmpde1);
  progress2_max=0;
  "Links checked: %d, bad: %d, not checked: %d\n",
	counts.checked,counts.bad,counts.unchecked;
  return res;
}
