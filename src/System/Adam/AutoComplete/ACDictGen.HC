/*
This file is a stand-alone program which makes the two
dictionary files, ACDefs.DATA and ACWords.DATA, from
$LK,"Words.TXT",A="FI:::/System/Adam/AutoComplete/Words.TXT"$.  Every word and meaning there was written for CalicOS.

To add words, put lines of this shape in it, in
alphabetical order:

word|part of speech|meaning in one sentence

Lines with the same word, one after the other, give it
more meanings.  Then run this file and call $LK,"ACInit",A="MN:ACInit"$().

See $LK,"::/System/Help/AutoComplete.DD"$.
*/

U0 ACDGen(U8 *in_file)
{
  I64 size,words=0;
  U8 *in,*ptr,*line,*pos,*def,*last="",*defs,*d,*list,*l;
  U16 *blk;
  if (!(in=FileRead(in_file,&size))) return;
  d=defs=CAlloc(2*size+1);
  l=list=CAlloc(2*size+1);
  ptr=in;
  while (*ptr) {
    line=ptr;
    while (*ptr && *ptr!='\n') ptr++;
    if (*ptr) *ptr++=0;
    if ((pos=StrFirstOcc(line,"|")) && (def=StrFirstOcc(pos+1,"|"))) {
      *pos++=0;
      *def++=0;
      if (StrICmp(line,last)) {
	if (StrICmp(line,last)<0) {
	  "%s is out of order. Nothing was written.\n",line;
	  goto gen_done;
	}
	*l++=ACD_WORD_CHAR;
	StrCpy(l,line);
	l+=StrLen(line)+1;
	blk=l;
	*blk=(d-defs)/ACD_BLK_SIZE;
	l+=2;
	*d++=ACD_WORD_CHAR;
	StrCpy(d,line);
	d+=StrLen(line)+1;
	words++;
      }
      last=line;
      *d++=ACD_POS_CHAR;
      StrCpy(d,pos);
      d+=StrLen(pos)+1;
      *d++=ACD_DEF_CHAR;
      StrCpy(d,def);
      d+=StrLen(def)+1;
    }
  }
  *d++=ACD_END_CHAR;
  *l++=ACD_END_CHAR;
  FileWrite(ACD_DEF_FILENAME,defs,d-defs);
  FileWrite(ACD_WORD_FILENAME,list,l-list);
  "Word Count    :%d\n",words;
gen_done:
  Free(in);
  Free(defs);
  Free(list);
}

Cd(__DIR__);
ACDGen("Words.TXT");
