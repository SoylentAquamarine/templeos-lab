//Language.HC - a typed line taken apart, the table of commands, help and the messages
//(docs/COMMAND-PROMPT.md). What is typed is only ever text: it is never compiled, never run and never
//written into a document.

#define CMDP_ARGS	16
#define CMDP_CMDS	40

class CCmdpLine
{//A line, taken apart
  U8	word[CMDP_IN];		//The command, as it was typed
  I64	argc;
  U8	*argv[CMDP_ARGS];
  I64	switches;		//Bit 0 is /a, bit 25 /z, bit 26 /?
};

#define CMDPf_HELP	26

class CCmdpCmd
{
  U8	*name,*others,	//others: more names, with a space between
	*flags,		//The letters after / that it takes
	*usage,*help,*example;
  U0	(*fp)(CCmdp *c,CCmdpLine *a);
};

extern U0 CmdpProgram(CCmdp *c,CCmdpLine *a);	//Open.HC: the word isn't a command

CCmdpCmd cmdp_cmds[CMDP_CMDS];
I64 cmdp_cmds_n=0;

U0 CmdpAdd(U8 *name,U8 *others,U0 (*fp)(CCmdp *c,CCmdpLine *a),U8 *flags,U8 *usage,U8 *help,U8 *example)
{//One line in the table: help and /? know it at once
  CCmdpCmd *m;
  if (cmdp_cmds_n>=CMDP_CMDS) return;
  m=&cmdp_cmds[cmdp_cmds_n++];
  m->name=name;
  m->others=others;
  m->fp=fp;
  m->flags=flags;
  m->usage=usage;
  m->help=help;
  m->example=example;
}

U0 CmdpLineDel(CCmdpLine *a)
{
  I64 i;
  for (i=0;i<a->argc;i++) Free(a->argv[i]);
  Free(a);
}

U8 *CmdpWord(U8 **_s,Bool *_quoted,Bool *_open)
{//The next word. A part in double quotes may have spaces. Free it
  U8 *s=*_s,*res=MAlloc(StrLen(s)+1),*d=res;
  Bool in=FALSE;
  *_quoted=FALSE;
  while (*s && (in || *s!=CH_SPACE && *s!='\t')) {
    if (*s=='"') {
      in=!in;
      *_quoted=TRUE;
    } else
      *d++=*s;
    s++;
  }
  *d=0;
  *_s=s;
  *_open=in;
  return res;
}

Bool CmdpIsDrive(U8 *st)
{//C: or d:
  return StrLen(st)==2 && st[1]==':' && ('A'<=ToUpper(*st)<='Z');
}

Bool CmdpNamed(CCmdpCmd *m,U8 *word)
{
  U8 *s,*e,name[32];
  if (!StrICmp(m->name,word)) return TRUE;
  for (s=m->others;*s;s=e) {
    for (e=s;*e && *e!=CH_SPACE;e++);
    MemCpy(name,s,MinI64(e-s,31));
    name[MinI64(e-s,31)]=0;
    if (!StrICmp(name,word)) return TRUE;
    while (*e==CH_SPACE) e++;
  }
  return FALSE;
}

CCmdpCmd *CmdpFind(U8 *word)
{
  I64 i;
  for (i=0;i<cmdp_cmds_n;i++)
    if (CmdpNamed(&cmdp_cmds[i],word)) return &cmdp_cmds[i];
  return NULL;
}

Bool CmdpSwitch(CCmdpLine *a,U8 *st)
{//A / and one letter that stands alone
  I64 ch;
  if (StrLen(st)!=2 || *st!='/') return FALSE;
  ch=ToUpper(st[1]);
  if (ch=='?') Bts(&a->switches,CMDPf_HELP);
  else if ('A'<=ch<='Z') Bts(&a->switches,ch-'A');
  else return FALSE;
  return TRUE;
}

CCmdpLine *CmdpParse(U8 *line,U8 **_why)
{//Take it apart. NULL: nothing to do, or *_why says what is wrong (a constant text)
  CCmdpLine *a=CAlloc(sizeof(CCmdpLine));
  U8 *s=line,*w,*rest=NULL;
  Bool quoted,open,bad=FALSE;
  I64 i,n;
  *_why=NULL;
  while (*s==CH_SPACE || *s=='\t') s++;
  if (!*s) bad=TRUE;
  else if (StrLen(line)>=CMDP_IN) {
    *_why="That line is too long.";
    bad=TRUE;
  } else {
    w=CmdpWord(&s,&quoted,&open);
    if (open) *_why="A quote isn't closed.";
    //cd.. and cd\ and dir/w: the command ends where one of these begins. Only cd and dir take a path on like
    //that, every command a choice such as /w. del\x is a path: as a del of \x it would delete another file
    if (!quoted && !CmdpFind(w) && !CmdpIsDrive(w))
      for (i=StrLen(w)-1;i>0 && !rest;i--)
	if (w[i]=='/' || w[i]=='\\' || w[i]=='.') {
	  n=w[i];
	  w[i]=0;
	  if (CmdpFind(w) && !CmdpIsDrive(w) && (!StrICmp(w,"cd") || !StrICmp(w,"chdir") || !StrICmp(w,"dir") ||
		n=='/' && StrLen(w+i+1)==1)) {
	    w[i]=n;
	    rest=StrNew(w+i);
	    w[i]=0;
	  } else
	    w[i]=n;
	}
    StrCpy(a->word,w);
    Free(w);
    if (rest) {
      if (!CmdpSwitch(a,rest)) a->argv[a->argc++]=rest;
      else Free(rest);
    }
  }
  while (!bad && !*_why) {
    while (*s==CH_SPACE || *s=='\t') s++;
    if (!*s) break;
    w=CmdpWord(&s,&quoted,&open);
    if (open) {
      *_why="A quote isn't closed.";
      Free(w);
    } else if (!quoted && CmdpSwitch(a,w))
      Free(w);
    else if (a->argc==CMDP_ARGS) {
      *_why="That line has too many words.\nA name with spaces goes in double quotes.";
      Free(w);
    } else
      a->argv[a->argc++]=w;
  }
  if (bad || *_why) {
    CmdpLineDel(a);
    return NULL;
  }
  return a;
}

Bool CmdpMatch(U8 *mask,U8 *name)
{//* and ?, without regard to capital letters. Nothing else means anything
  U8 *star=NULL,*back;
  while (*name) {
    if (*mask=='*') {
      star=++mask;
      back=name;
    } else if (*mask=='?' || *mask && ToUpper(*mask)==ToUpper(*name)) {
      mask++;
      name++;
    } else if (star) {
      mask=star;
      name=++back;
    } else
      return FALSE;
  }
  while (*mask=='*') mask++;
  return !*mask;
}

Bool CmdpWordFits(U8 *word,U8 *name)
{//One word of a search: a part of the name, or with * or ? the whole name
  if (StrOcc(word,'*') || StrOcc(word,'?')) return CmdpMatch(word,name);
  return StrFind(word,name,SFF_IGNORE_CASE)!=NULL;
}

I64 CmdpNameRank(U8 **words,I64 n,U8 *name)
{//How well a name fits all the words, in any order: 0 it is the word, 1 it begins with it, 2 it has them. -1: no
  I64 i,len;
  for (i=0;i<n;i++)
    if (!CmdpWordFits(words[i],name)) return -1;
  if (n==1) {
    len=StrLen(words[0]);
    if (!StrNICmp(name,words[0],len)) {
      if (!name[len] || name[len]=='.') return 0;
      return 1;
    }
  }
  return 2;
}

I64 CmdpDistance(U8 *a,U8 *b)
{//How many letters are wrong, missing, too many or swapped
  I64 d[34][34],i,j,n=StrLen(a),m=StrLen(b),cost;
  if (n>32 || m>32) return 99;
  for (i=0;i<=n;i++) d[i][0]=i;
  for (j=0;j<=m;j++) d[0][j]=j;
  for (i=1;i<=n;i++)
    for (j=1;j<=m;j++) {
      cost=ToUpper(a[i-1])!=ToUpper(b[j-1]);
      d[i][j]=MinI64(MinI64(d[i-1][j]+1,d[i][j-1]+1),d[i-1][j-1]+cost);
      if (i>1 && j>1 && ToUpper(a[i-1])==ToUpper(b[j-2]) && ToUpper(a[i-2])==ToUpper(b[j-1]))
	d[i][j]=MinI64(d[i][j],d[i-2][j-2]+1);
    }
  return d[n][m];
}

U8 *CmdpMeant(U8 *word)
{//The command that was probably meant, or NULL
  U8 *other="ls\0cat\0clear\0quit\0pwd\0more\0",
       *ours="dir\0type\0cls\0exit\0cd\0type\0",*res=NULL;
  I64 i,k,best=3,dist;
  k=LstMatch(word,other,LMF_EXACT|LMF_IGNORE_CASE);
  if (k>=0) {
    for (i=0;i<k;i++) ours+=StrLen(ours)+1;
    return ours;
  }
  for (i=0;i<cmdp_cmds_n;i++) {
    if (StrLen(cmdp_cmds[i].name)<=2 && cmdp_cmds[i].name[1]==':') dist=99;
    else dist=CmdpDistance(word,cmdp_cmds[i].name);
    if (dist<best && dist<StrLen(cmdp_cmds[i].name)-1 && (dist<2 || StrLen(word)>3)) {
      best=dist;
      res=cmdp_cmds[i].name;
    }
  }
  return res;
}

U0 CmdpUnknown(CCmdp *c,U8 *word)
{
  U8 *meant=CmdpMeant(word);
  CmdpPrint(c,"There is no command or program called \"%s\".",word);
  if (meant) CmdpPrint(c," Did you mean %s?",meant);
  CmdpPut(c,"\n");
  if (StrOcc(word,'(') || StrOcc(word,';'))
    CmdpPut(c,"This is the Command Prompt: type a command and what it works on,\nwithout brackets or semicolons.\n");
  if (!meant) CmdpPut(c,"Type help for the list.\n");
}

U0 CmdpHelpOne(CCmdp *c,CCmdpCmd *m)
{
  U8 *s;
  CmdpPrint(c,"%s\n\n",m->help);
  CmdpPrint(c,"Type:     %s\n",m->usage);
  CmdpPrint(c,"Example:  %s\n",m->example);
  if (*m->others) {
    CmdpPut(c,"Also:     ");
    for (s=m->others;*s;s++)
      if (*s==CH_SPACE) CmdpPut(c,", ");
      else CmdpPrint(c,"%c",*s);
    CmdpPut(c,"\n");
  }
}

U0 CmdpHelp(CCmdp *c,CCmdpLine *a)
{//help, and help dir
  CCmdpCmd *m;
  U8 name[32],*meant;
  I64 i;
  if (a->argc>1) {
    CmdpPut(c,"Ask about one command at a time, for instance: help dir\n");
    return;
  }
  if (a->argc) {
    if (CmdpIsDrive(a->argv[0])) m=CmdpFind("C:");
    else m=CmdpFind(a->argv[0]);
    if (m) CmdpHelpOne(c,m);
    else {
      CmdpPrint(c,"There is no help for \"%s\": it isn't a command here.",a->argv[0]);
      if (meant=CmdpMeant(a->argv[0])) CmdpPrint(c," Did you mean help %s?",meant);
      CmdpPut(c,"\n");
    }
    return;
  }
  CmdpPut(c,"These are the commands. For more about one, type help and its name,\nas in: help dir\n\n");
  for (i=0;i<cmdp_cmds_n;i++) {
    StrCpy(name,cmdp_cmds[i].name);
    if (!StrCmp(name,"C:")) StrCpy(name,"C:  D:");
    CmdpPrint(c,"  %-8s %s\n",name,cmdp_cmds[i].help);
  }
}

U0 CmdpRunLine(CCmdp *c,U8 *line)
{//Carry out one line. Whatever goes wrong in it, the prompt comes back
  CCmdpLine *a;
  CCmdpCmd *m;
  U8 *why;
  I64 i,bad;
  c->stop=FALSE;
  c->paging=FALSE;
  c->page_rows=0;
  if (!(a=CmdpParse(line,&why))) {
    if (why) CmdpPrint(c,"%s\n",why);
    return;
  }
  try {
    if (CmdpIsDrive(a->word)) m=CmdpFind("C:");
    else m=CmdpFind(a->word);
    if (!m) CmdpProgram(c,a);	//A program or a file by that name, or CmdpUnknown
    else if (Bt(&a->switches,CMDPf_HELP)) CmdpHelpOne(c,m);
    else {
      bad=-1;
      for (i=0;i<26;i++)
	if (Bt(&a->switches,i) && !StrOcc(m->flags,'a'+i)) bad=i;
      if (bad>=0) CmdpPrint(c,"%s has no /%c. Type %s /? to see what it takes.\n",m->name,'a'+bad,m->name);
      else (*m->fp)(c,a);
    }
  } catch {
    Fs->catch_except=TRUE;
    if (Fs->except_ch=='Break') c->stop=TRUE;
    else {
      c->paging=FALSE;
      CmdpPut(c,"\nThat didn't work.\nIs the drive still there, and can the file be read?\n");
    }
  }
  c->paging=FALSE;
  if (c->stop) {
    c->stop=FALSE;
    if (c->col) CmdpPut(c,"\n");
    CmdpPut(c,"^C\n");
  }
  CmdpLineDel(a);
}
