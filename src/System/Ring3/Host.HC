//Host.HC - a program in ring 3 that has a window: the system's side (docs/ring3/README.md)
//
//The program runs in the task of the window it was started in. It draws in its own memory and hands
//over the finished picture (R3S_FRAME); the window manager shows our copy of it. Nothing of the
//program is ever called from here, and every address it gives is checked. After anything that may
//give up the turn, R3Arm comes before its memory is touched: another program's may be in place.


#define R3_MESHES_MAX	256
class CR3Win
{
  CDC	*dc;		//The last picture
  U32	*full;		//The full color of its dots that are TC_MARK, or NULL
  U8	*regs;		//The settings it may keep, as a list
  U8	*nums;		//The file with its saved numbers, or NULL
  U8	*files;		//The folder for its files, or NULL
  U8	*prog;		//Its name
  CCmpNote *notes;	//What it asks for, and why
  U8	hash[72];	//Of all its sources
  I64	gen;
  I64	noes;	//How often the person said no
  U8	*parts;		//Its source's folder, to read from, if the program has it for itself; or NULL
  I64	menus,pushed;
  Bool	sound;		//It left a note on
  U8	*lines;		//A command line: what is still to run when it isn't typed, or NULL
  U8	*cwd;		//A command line: the folder it is in
  Bool	shell,ran;	//ran: it got a line since it started
  I64	meshes;		//How many models it put into its window
  Bool	held,		//It was allowed something in this run, even if that was taken back
	strange,	//It took a source from outside its own folder: nothing more is allowed. See Parts.HC
	reading;	//The person reads the text: its picture is out of the way
  I64	loaded,part,part_end;	//Sources that came later; where the last one lies
  I64	lost;		//Memory that sources with mistakes cost: the compiler keeps what it knew of them
  CHashTable *part_names;	//Its names, as the compiler knows them
  U8	*io_buf;	//What is being written to a file: R3IoBuf
  U8	*picks,*ask;	//Files that the person picked, and the open window for it: Picked.HC
  I64	pick_num,kept_gen;
  CTask	*song_task;	//The song it plays: Song.HC
  I64	song_num;
  Bool	is_song;	//It is one itself: see R3SongMay
  Bool	kept_read,kept_new;	//What it remembers was loaded; and changed since it was written down
  U8	*own;		//A person's own program: where its source is. NULL: a game, a program of the system, the command line
  U8	*missed;	//The first file it looked for and didn't find, as it wrote it: R3MissedSay
  I64	missed_num;
  Bool	wrote;
  U8	*dirs;		//Folders that the person was asked for, and the answers: AskRead.HC
  I64	dirs_num;
};

U0 R3DirMk(U8 *name)
{//Without a word about it in the program's window
  Bool old=Silent;
  DirMk(name);
  Silent(old);
}

U0 R3DrawIt(CTask *task,CDC *dc)
{//The window manager wants the window's contents
  CR3Proc *p=task->r3_proc;
  CR3Win *w;
  U8 *src;
  I64 x,y,x1;
  if (p && (w=p->win) && w->dc && !w->reading) {
    GrBlot(dc,-task->scroll_x,-task->scroll_y,w->dc);
    if (w->full)
      for (y=0;y<w->dc->height;y++) {
	src=w->dc->body+y*w->dc->width_internal;
	for (x=0;x<w->dc->width;x=x1) {
	  while (x<w->dc->width && src[x]!=TC_MARK) x++;
	  for (x1=x;x1<w->dc->width && src[x1]==TC_MARK;x1++);
	  if (x1>x)
	    Gr32Span(dc,x-task->scroll_x,y-task->scroll_y,x1-x,w->full+y*w->dc->width+x,0);
	}
      }
  }
}

#define R3_COLORS "BLACK\0BLUE\0GREEN\0CYAN\0RED\0PURPLE\0BROWN\0LTGRAY\0DKGRAY\0LTBLUE\0LTGREEN\0" \
	"LTCYAN\0LTRED\0LTPURPLE\0YELLOW\0WHITE\0"
Bool R3Cmd(U8 *st,I64 len)
{//May a program's text hold this document command? Only colors and the like. The document works out
//what follows a comma as Calico C, in ring 0: only numbers and names of colors may be there
  U8 buf[32],*w,*next;
  I64 i,num;
  Bool indent=FALSE;
  if (8<len<64 && !StrNCmp(st,"TX+CX,\"",7) && st[len-1]=='"') {//A line in the middle: only plain letters
    for (i=7;i<len-1;i++)
      if (!('A'<=st[i]<='Z') && !('a'<=st[i]<='z') && !('0'<=st[i]<='9') && st[i]!=' ') return FALSE;
    return TRUE;
  }
  if (!(0<len<32)) return FALSE;
  MemCpy(buf,st,len);
  buf[len]=0;
  for (w=buf,num=0;w;w=next,num++) {
    for (next=w;*next && *next!=',';next++);
    if (*next) *next++=0;
    else next=NULL;
    if (!num) {
      if (LstMatch(w,R3_COLORS "FG\0BG\0FD\0BD\0UL\0IV\0BK\0ID\0WW\0",LMF_EXACT)<0) return FALSE;
      indent=!StrCmp(w,"ID");
    } else if (LstMatch(w,R3_COLORS,LMF_EXACT)<0) {//A color's number, 0 or 1. Only an indent can be more, or go back
      i=0;
      if (indent && w[i]=='-') i++;
      if (!w[i] || StrLen(w+i)>2) return FALSE;
      for (;w[i];i++)
	if (!('0'<=w[i]<='9')) return FALSE;
      if (!indent && Str2I64(w,10)>=COLORS_NUM) return FALSE;
    }
  }
  return TRUE;
}

U8 *R3Clean(CR3Proc *p,I64 buf,I64 len)
{//A copy of its text that a document can take: only colors as commands. NULL if it isn't its own
  U8 *st,*dst,*d;
  I64 i=0,j;
  if (!(0<=len<=0x10000)) return NULL;
  st=MAlloc(len+1);
  dst=d=MAlloc(len*2+1);
  R3Arm(p);
  if (!R3UserOk(p,buf,len)) {
    Free(st);
    Free(dst);
    return NULL;
  }
  MemCpy(st,buf,len);
  st[len]=0;
  while (i<len) {
    if (st[i]=='$$') {
      if (st[i+1]=='$$') {//Two stand for one
	*d++='$$';
	*d++='$$';
	i+=2;
      } else {
	for (j=i+1;j<len && st[j]!='$$';j++);
	if (j<len && R3Cmd(st+i+1,j-i-1)) {
	  MemCpy(d,st+i,j-i+1);
	  d+=j-i+1;
	  i=j+1;
	} else {
	  *d++='$$';
	  *d++='$$';
	  i++;
	}
      }
    } else {
      if (st[i]>=CH_SHIFT_SPACE && st[i]!=127 || st[i]=='\t' || st[i]=='\n' || st[i]=='\r' || st[i]==CH_BACKSPACE)
	*d++=st[i];
      else if (st[i])
	*d++='.';	//As keys, those are Save As, File Manager and so on
      i++;
    }
  }
  *d=0;
  Free(st);
  return dst;
}

I64 R3Text(CR3Proc *p,I64 buf,I64 len)
{//Its text, into the window
  U8 *st=R3Clean(p,buf,len);
  if (!st) return R3_EFAULT;
  "%s",st;
  Free(st);
  return len;
}

U8 *R3Copy(CR3Proc *p,I64 user,I64 max)
{//Text of its own that ends with a zero, max letters or fewer. NULL if it isn't
  U8 *st=MAlloc(max+1);
  I64 i=0;
  R3Arm(p);
  while (i<=max && R3UserOk(p,user+i,1)) {
    if (!(st[i]=*(user+i)(U8 *))) return st;
    i++;
  }
  Free(st);
  return NULL;
}

#define R3M_DEEP	4	//Menus in menus

extern Bool R3MenuVal(U8 **_st,I64 *_val,I64 deep);

U0 R3MenuSkip(U8 **_st)
{
  U8 *st=*_st;
  while (*st==CH_SPACE || *st=='\n' || *st=='\t' || *st=='\r') st++;
  *_st=st;
}

Bool R3MenuWord(U8 **_st,U8 *word)
{//A name, at most 31 letters, to word
  U8 *st;
  I64 n=0;
  R3MenuSkip(_st);
  st=*_st;
  while ('A'<=*st<='Z' || 'a'<=*st<='z' || *st=='_' || n && '0'<=*st<='9') {
    if (n==31) return FALSE;
    word[n++]=*st++;
  }
  word[n]=0;
  *_st=st;
  return n!=0;
}

Bool R3MenuOne(U8 **_st,I64 *_val,I64 deep)
{//One number of a menu: 12, 0x1C, 'a', or the name of a key or message
  U8 *st,word[32];
  I64 i=0,n=0,d;
  CHashDefineStr *def;
  R3MenuSkip(_st);
  st=*_st;
  if (*st=='(') {
    st++;
    if (!R3MenuVal(&st,_val,deep+1)) return FALSE;
    R3MenuSkip(&st);
    if (*st++!=')') return FALSE;
  } else if (*st=='-') {
    st++;
    if (deep>7 || !R3MenuOne(&st,_val,deep+1)) return FALSE;
    *_val=-*_val;
  } else if (*st=='0' && ToUpper(st[1])=='X') {
    for (st+=2;i<16;i++) {
      if ('0'<=*st<='9') d=*st-'0';
      else if ('A'<=ToUpper(*st)<='F') d=ToUpper(*st)-'A'+10;
      else break;
      n=n<<4|d;
      st++;
    }
    if (!i) return FALSE;
    *_val=n;
  } else if ('0'<=*st<='9') {
    for (;'0'<=*st<='9' && i<18;i++) n=n*10+*st++-'0';
    *_val=n;
  } else if (*st=='\'') {
    if (*++st=='\\') {
      switch (*++st) {
	case 'n': n='\n'; break;
	case 't': n='\t'; break;
	case 'r': n='\r'; break;
	case '\\':
	case '\'':
	case '"':
	  n=*st;
	  break;
	default:
	  return FALSE;
      }
    } else if (!(n=*st) || n=='\'') return FALSE;
    if (*++st!='\'') return FALSE;
    st++;
    *_val=n;
  } else {
    if (!R3MenuWord(&st,word) || StrNCmp(word,"MSG_",4) && StrNCmp(word,"SC_",3) && StrNCmp(word,"SCF_",4) &&
	  StrNCmp(word,"CH_",3) && (!deep || StrNCmp(word,"SCf_",4))) return FALSE;
    //What the system means by it, not what somebody made of that name in this window
    if (!(def=HashFind(word,adam_task->hash_table,HTT_DEFINE_STR))) return FALSE;
    *_st=st;
    st=def->data;
    if (!R3MenuVal(&st,_val,deep+1)) return FALSE;
    R3MenuSkip(&st);
    return !*st;
  }
  if ('A'<=*st<='Z' || 'a'<=*st<='z' || '0'<=*st<='9' || *st=='_') return FALSE;
  *_st=st;
  return TRUE;
}

Bool R3MenuShl(U8 **_st,I64 *_val,I64 deep)
{
  I64 n;
  if (!R3MenuOne(_st,_val,deep)) return FALSE;
  while (TRUE) {
    R3MenuSkip(_st);
    if ((*_st)[0]!='<' || (*_st)[1]!='<') return TRUE;
    *_st+=2;
    if (!R3MenuOne(_st,&n,deep)) return FALSE;
    *_val=*_val<<(n&63);
  }
}

Bool R3MenuOr(U8 **_st,I64 *_val,I64 deep)
{
  I64 n;
  if (!R3MenuShl(_st,_val,deep)) return FALSE;
  while (TRUE) {
    R3MenuSkip(_st);
    if (**_st!='|') return TRUE;
    *_st+=1;
    if (!R3MenuShl(_st,&n,deep)) return FALSE;
    *_val|=n;
  }
}

Bool R3MenuVal(U8 **_st,I64 *_val,I64 deep)
{//Worked out here: nothing of it gets to the compiler
  I64 n,ch;
  if (deep>7 || !R3MenuOr(_st,_val,deep)) return FALSE;
  while (TRUE) {
    R3MenuSkip(_st);
    ch=**_st;
    if (ch!='+' && ch!='-') return TRUE;
    *_st+=1;
    if (!R3MenuOr(_st,&n,deep)) return FALSE;
    if (ch=='+') *_val+=n;
    else *_val-=n;
  }
}

Bool R3MenuList(U8 **_st,CMenuEntry **_list,I64 deep)
{//The entries of a menu, to its } or the text's end: NAME(message,number,number); or NAME {entries}
  CMenuEntry *e;
  I64 i,val[3];
  U8 word[32];
  while (TRUE) {
    R3MenuSkip(_st);
    if (!**_st) return !deep;
    if (**_st=='}') return deep!=0;
    if (!R3MenuWord(_st,word)) return FALSE;
    e=CAlloc(sizeof(CMenuEntry));
    StrCpy(e->name,word);
    *_list=e;
    _list=&e->next;
    R3MenuSkip(_st);
    if (**_st=='{') {
      *_st+=1;
      e->dir=TRUE;
      if (deep>=R3M_DEEP || !R3MenuList(_st,&e->sub,deep+1)) return FALSE;
      *_st+=1;	//Its }
    } else {
      if (**_st!='(') return FALSE;
      *_st+=1;
      val[0]=MSG_KEY_DOWN_UP;
      val[1]=val[2]=0;
      for (i=0;i<3;i++) {
	R3MenuSkip(_st);
	if (**_st!=',' && **_st!=')' && !R3MenuVal(_st,&val[i],0)) return FALSE;
	R3MenuSkip(_st);
	if (**_st!=',' || i==2) break;
	*_st+=1;
      }
      if (**_st!=')') return FALSE;
      *_st+=1;
      R3MenuSkip(_st);
      if (**_st!=';') return FALSE;
      *_st+=1;
      e->msg_code=val[0];
      e->arg1=val[1];
      e->arg2=val[2];
      e->walled=TRUE;
      if (e->msg_code!=MSG_CMD && e->msg_code!=MSG_KEY_DOWN && e->msg_code!=MSG_KEY_DOWN_UP && e->msg_code!=MSG_KEY_UP)
	return FALSE;	//It can only do what a command or a key does
      if (e->msg_code==MSG_KEY_DOWN || e->msg_code==MSG_KEY_DOWN_UP || e->msg_code==MSG_KEY_UP)
	e->arg2&=~(SCF_PRINTED|SCF_FROM_PROG);	//The system says that itself
    }
  }
}

I64 R3Menu(CR3Proc *p,I64 user)
{//MenuPush gives the text to the compiler, in ring 0, and that says in the window what it doesn't like. Here the
//menu is made from the text without it. A text that isn't a menu, whole, is none: nothing happens
  CR3Win *w=p->win;
  CMenu *m;
  U8 *st,*s;
  I64 res=R3_EFAULT;
  if (w->menus<8 && (st=R3Copy(p,user,4096))) {
    m=CAlloc(sizeof(CMenu));
    m->task=Fs;
    m->attr=BLUE<<4+YELLOW;
    s=st;
    if (R3MenuList(&s,&m->sub,0)) {
      m->next=Fs->cur_menu;
      Fs->cur_menu=m;
      w->menus++;
      res=0;
    } else
      MenuDel(m);
    Free(st);
  }
  return res;
}

I64 R3Reg(CR3Proc *p,I64 path,I64 val)
{//Keep a setting, such as a best score. R3Make puts it in front of the program the next time
  CR3Win *w=p->win;
  U8 *st,*txt,*name,*s,*d,*two;
  I64 res=R3_EFAULT;
  if (w->strange) return R3_EACCES;	//It is compiled into the program next time: a source from elsewhere could stay in it
  if (st=R3Copy(p,path,64)) {
    if (w->regs && LstMatch(st,w->regs,LMF_EXACT)>=0 && (txt=R3Copy(p,val,1000))) {
      name=R3RegFile(w->prog,st);
      R3DirMk("~/Ring3");
      R3DirMk("~/Ring3/Reg");
      *StrLastOcc(name,"/")=0;
      R3DirMk(name);
      name[StrLen(name)]='/';
      d=two=MAlloc(2*StrLen(txt)+1);	//A dollar sign is two in a source: one begins a command, and then it can't be compiled
      for (s=txt;*s;s++) {
	if (*s=='$$') *d++='$$';
	*d++=*s;
      }
      *d=0;
      if (FileWrite(name,two,StrLen(two))) res=0;
      Free(two);
      Free(name);
      Free(txt);
    }
    Free(st);
  }
  return res;
}

U8 *R3NumsFile(U8 *src)
{//The file for the numbers that this program saves with SetNumPut. It can reach no other
  U8 *prog=R3ProgName(src),*name=R3ProgFile(prog,CDIR_FILENAME_LEN-5),*res=MStrPrint("~/Ring3/Num/%s.TXT",name);
  Free(name);
  Free(prog);
  return res;
}

U8 *R3NumsOld(U8 *file)
{//What these saved among the system's settings, when they still ran in ring 0
  U8 *pre=NULL,*buf,*st,*end,*res=StrNew(""),*tmp;
  if (StrFind("Games-Solitaire.",file)) pre="sol_";
  else if (StrFind("Games-Minesweeper.",file)) pre="mines_";
  if (StrFind("/MusicPlayer.",file)) pre="music_";
  if (pre && FileFind("::/etc/Settings.TXT") && (buf=FileRead("::/etc/Settings.TXT"))) {
    for (st=buf;*st;st=end) {
      for (end=st;*end && *end!='\n';end++);
      if (*end) *end++=0;
      if (!StrNCmp(st,pre,StrLen(pre))) {
	tmp=MStrPrint("%s%s\n",res,st);
	Free(res);
	res=tmp;
      }
    }
    Free(buf);
  }
  return res;
}

I64 R3Nums(CR3Proc *p,I64 user,Bool put)
{//The numbers it saves: "name=number", one a line. It works with them itself
  CR3Win *w=p->win;
  U8 *st,*s;
  I64 res=R3_EFAULT;
  if (!w->nums) return R3_EFAULT;
  if (put) {
    if (!(st=R3Copy(p,user,R3_NUMS_MAX-1))) return R3_EFAULT;
    for (s=st;*s;s++)
      if (!('A'<=*s<='Z') && !('a'<=*s<='z') && !('0'<=*s<='9') && *s!='_' && *s!='-' && *s!='=' && *s!='\n') break;
    if (!*s) {
      R3DirMk("~/Ring3");
      R3DirMk("~/Ring3/Num");
      if (FileWrite(w->nums,st,StrLen(st))) res=0;
    }
  } else {
    if (!FileFind(w->nums) || !(st=FileRead(w->nums))) st=R3NumsOld(w->nums);
    if (StrLen(st)>=R3_NUMS_MAX) st[R3_NUMS_MAX-1]=0;
    R3Arm(p);
    if (R3UserOk(p,user,R3_NUMS_MAX,TRUE)) {
      StrCpy(user,st);
      res=0;
    }
  }
  Free(st);
  return res;
}

U8 *R3FilesDir(U8 *src)
{//A program has one folder for its files, by its own name: Programs/Span/Run has ~/Ring3/Files/Span
  U8 *prog=R3ProgName(src),*name=R3ProgFile(prog,CDIR_FILENAME_LEN-1),*res=MStrPrint("~/Ring3/Files/%s",name);
  Free(name);
  Free(prog);
  return res;
}

U8 *R3PartsDir(U8 *src)
{//A program in a folder of its own may read what lies beside its source: Games/Stadium has a picture
  U8 *abs=FileNameAbs(src),*st=StrLastOcc(abs,"/"),*s;
  *st=0;
  if (!StrNICmp(abs+1,":/Games/",8)) s=abs+9;
  else if (!StrNICmp(abs+1,":/Programs/",11)) s=abs+12;
  else s=NULL;
  if (s && *s) {
    s=StrNew(abs);
    Free(abs);
    return s;
  }
  Free(abs);
  return NULL;
}

Bool R3NameOk(U8 *s)
{//Letters, digits and _ - . space, folders between /. No . or .. or hidden names, nothing empty
  U8 *s1;
  for (s1=s;*s1;s1++) {
    if (!('A'<=*s1<='Z') && !('a'<=*s1<='z') && !('0'<=*s1<='9') && *s1!='_' && *s1!='-' && *s1!=' ' &&
	  *s1!='.' && *s1!='/') return FALSE;
    if (*s1=='.' && (s1==s || s1[-1]=='/')) return FALSE;
    if (*s1=='/' && (s1==s || s1[1]=='/')) return FALSE;
  }
  return TRUE;
}

U8 *R3PartName(CR3Proc *p,I64 user)
{//The same name beside its source, or NULL. Only to read
  CR3Win *w=p->win;
  U8 *st,*s,*res=NULL;
  I64 n;
  if (!w->parts || !(st=R3Copy(p,user,R3F_NAME_MAX))) return NULL;
  s=st;
  n=StrLen(w->parts);
  if (!StrNICmp(s,w->parts,n) && s[n]=='/') s+=n+1;
  if (*s && R3NameOk(s)) res=MStrPrint("%s/%s",w->parts,s);
  Free(st);
  return res;
}

U8 *R3FileName(CR3Proc *p,I64 user)
{//Where a file of the program's really is. It may write ~/Span/Game.DATA or C:/Home/Span/Game.DATA:
//everything in front of the first folder goes, and so does its own name. NULL if it isn't fit
  CR3Win *w=p->win;
  U8 *st=R3Copy(p,user,R3F_NAME_MAX),*s,*s1,*own,*res=NULL;
  I64 n;
  if (!st) return NULL;
  s=st;
  if (*s=='~') s++;
  else if (*s && s[1]==':') s+=2;
  while (*s=='/') s++;
  if (!StrNICmp(s,"Home/",5)) s+=5;
  own=StrLastOcc(w->files,"/")+1;
  n=StrLen(own);
  if (!StrNICmp(s,own,n) && (!s[n] || s[n]=='/')) s+=n;
  while (*s=='/') s++;
  if (R3NameOk(s)) {
    s1=s+StrLen(s);
    if (s1>s && s1[-1]=='/') s1[-1]=0;
    if (*s) res=MStrPrint("%s/%s",w->files,s);
    else res=StrNew(w->files);
  }
  Free(st);
  return res;
}

I64 R3FileLen(U8 *name,I64 size)
{//How long it is when it is read. One in .Z is longer than on the disk (size), and says so at its beginning. Below 0: it can't be read
  CFile *f;
  CArcCompress *arc;
  I64 res=-1;
  if (!(FileAttr(name)&RS_ATTR_COMPRESSED) || !size) return size;
  if (!(f=FOpen(name,"r"))) return -1;
  arc=CAlloc(BLK_SIZE);
  try
    if (FBlkRead(f,arc,0)) res=arc->expanded_size;
  catch {
    Free(arc);
    FClose(f);
  }
  //A stranger can have made it: what it says about itself has to fit, or the unpacker reads and writes elsewhere
  if (res<0 || !(sizeof(CArcCompress)<=arc->compressed_size<=size) ||
	arc->compression_type==CT_NONE && res>size-sizeof(CArcCompress)) res=-1;
  Free(arc);
  FClose(f);
  return res;
}

U0 R3IoFree(CR3Win *w)
{
  U8 *buf=w->io_buf;
  w->io_buf=NULL;
  Free(buf);
}

U8 *R3IoBuf(CR3Win *w,I64 size)
{//For a copy of what a program writes. If the disk throws, R3HostSafe can free it
  R3IoFree(w);
  return w->io_buf=MAlloc(size);
}

#include "::/System/Ring3/Allow"
#include "::/System/Ring3/Parts"
#include "::/System/Ring3/Picked"
extern I64 R3App(U8 *src,Bool shell=FALSE,U8 *lines=NULL,U8 *open=NULL,Bool song=FALSE,Bool *_ran=NULL);
#include "::/System/Ring3/Song"
#include "::/System/Ring3/Capture"

I64 R3TreeSize(CDirEntry *de)
{
  I64 res=0;
  for (;de;de=de->next)
    if (de->attr&RS_ATTR_DIR) res+=R3TreeSize(de->sub);
    else res+=de->size;
  return res;
}

I64 r3_put_lock=0,r3_put_num;
CTask *r3_put_task=NULL;	//It counts what its folder has and writes to it. Nobody else may in between

Bool R3PutTake()
{//FALSE if another task has it. One that was ended in the middle hasn't
  Bool res=FALSE;
  PUSHFD
  CLI
  while (LBts(&r3_put_lock,0)) PAUSE
  if (!r3_put_task || r3_put_task==Fs || !TaskValidate(r3_put_task) || r3_put_task->task_num!=r3_put_num) {
    r3_put_task=Fs;
    r3_put_num=Fs->task_num;
    res=TRUE;
  }
  LBtr(&r3_put_lock,0);
  POPFD
  return res;
}

U0 R3PutDone()
{
  if (r3_put_task==Fs) r3_put_task=NULL;
}

I64 R3FilesSize(CR3Win *w)
{//How much it keeps already
  CDirEntry *de;
  U8 *mask;
  I64 res;
  if (!FileFind(w->files,,FUF_JUST_DIRS)) return 0;
  mask=MStrPrint("%s/*",w->files);
  de=FilesFind(mask,FUF_RECURSE);
  res=R3TreeSize(de);
  DirTreeDel(de);
  Free(mask);
  return res;
}

U0 R3FilesNew(CR3Win *w)
{//Its folder. The first time it takes over what the program kept in ring 0, in ~/NAME
  U8 *old;
  CDirEntry *list=NULL;
  if (FileFind(w->files,,FUF_JUST_DIRS)) return;
  R3DirMk("~/Ring3");
  R3DirMk("~/Ring3/Files");
  R3DirMk(w->files);
  old=StrLastOcc(w->files,"/")+1;
  if (!StrICmp(old,"Span") || !StrICmp(old,"TimeClock")) {
    old=MStrPrint("~/%s",old);
    if (FileFind(old,,FUF_JUST_DIRS)) CopyTree(old,w->files);
    Free(old);
  } else if (!StrICmp(old,"CalicoMusic")) {
    old=NULL;
    if (list=FilesFind("~/CalicoMusic/*.HC*")) old="~/CalicoMusic";
    else if (FileFind("~/Psalmody",,FUF_JUST_DIRS)) old="~/Psalmody";	//Its name before
    DirTreeDel(list);
    if (old) CopyTree(old,w->files);
  }
}

U0 R3DirsMk(CR3Win *w,U8 *name)
{//The folders on the way to a file of its own
  U8 *st=StrNew(name),*s;
  for (s=st+StrLen(w->files)+1;*s;s++)
    if (*s=='/') {
      *s=0;
      if (!FileFind(st,,FUF_JUST_DIRS)) R3DirMk(st);
      *s='/';
    }
  Free(st);
}

U8 *R3ShellAbs(CR3Win *w,U8 *st,U8 *cwd=NULL)
{//The file that a command line means, as C:/Home/Music/a.TXT. The person types there, so it may look at
//their files, but not where keys and passwords are. Works on the text alone. NULL: no. st is freed here.
//cwd: seen from this folder, not from the one the command line is in
  U8 *in,*res,*s,*e,*last,*base;
  I64 n;
  Bool ok=TRUE;
  if (!st) return NULL;
  if (!cwd) cwd=w->cwd;
  if (*st=='~' && (!st[1] || st[1]=='/')) {
    base=FileNameAbs("~/x");
    base[StrLen(base)-2]=0;
    in=MStrPrint("%s/%s",base,st+1);
    Free(base);
  } else if (!StrNCmp(st,"::",2)) {
    base=FileNameAbs("::/x");
    in=MStrPrint("%c:/%s",*base,st+2);
    Free(base);
  } else if (*st && st[1]==':') in=MStrPrint("%c:/%s",*st,st+2);
  else if (*st=='/') in=MStrPrint("%c:%s",*cwd,st);
  else in=MStrPrint("%s/%s",cwd,st);
  Free(st);
  if ('a'<=*in<='z') *in-=0x20;
  res=CAlloc(StrLen(in)+4);
  StrPrint(res,"%c:/",*in);
  if (!('A'<=*in<='Z') || !Let2Drv(*in,FALSE)) ok=FALSE;
  for (s=in+3;*s && ok;s=e) {
    for (e=s;*e && *e!='/';e++);
    if (*e) *e++=0;
    n=StrLen(res);
    if (!StrCmp(s,"..")) {
      last=StrLastOcc(res,"/");
      if (last==res+2) last++;
      *last=0;
    } else if (*s && StrCmp(s,".")) {
      if (!R3PathOk(s) || !StrICmp(s,"etc") || !StrICmp(s,"ssh") || !StrNICmp(s,"Keys.",5)) ok=FALSE;
      if (n>3) res[n++]='/';
      StrCpy(res+n,s);
    }
  }
  Free(in);
  //The log isn't for programs: LogShow; is the way to read it
  s=res+3;
  if (!StrNICmp(s,"System",6) && (e=StrFirstOcc(s,"/"))) s=e+1;
  if (!StrNICmp(s,"Logs",4) && (!s[4] || s[4]=='/')) ok=FALSE;
  if (ok) return res;
  Free(res);
  return NULL;
}

U8 *R3ShellPath(CR3Proc *p,I64 user)
{
  return R3ShellAbs(p->win,R3Copy(p,user,R3F_NAME_MAX));
}

Bool R3ShellAsk(U8 *what,U8 *st,U8 *to,Bool over=FALSE)
{//The person says yes to each change by hand: a line that was pasted can't answer here
  CDoc *doc;
  I64 res,t0;
  Bool again;
  if (Unattended("a change to files") || Fs!=sys_focus_task) return FALSE;	//Nobody there to ask
  do {
    doc=DocNew;
    doc->flags|=DOCF_ESC_CANCELS;
    StrCpy(doc->filename.name,"Permission");
    DocPrint(doc,"\n The command line wants to $$RED$$%Q$$FG$$\n\n $$RED$$%Q$$FG$$\n",what,st);
    if (over && FileFind(st,,FUF_Z_OR_NOT_Z)) DocPrint(doc,"\n $$RED$$There is such a file already. It would be replaced.$$FG$$\n");
    if (to) {
      DocPrint(doc,"\n to\n\n $$RED$$%Q$$FG$$\n",to);
      if (FileFind(to,,FUF_Z_OR_NOT_Z)) DocPrint(doc,"\n $$RED$$There is such a file already. It would be replaced.$$FG$$\n");
    }
    DocPrint(doc,"\n$$CM,2,0$$$$BT,\"No\",LE=0,RE=0$$");	//First, so Enter and Space mean no
    DocPrint(doc,"$$CM,6,0$$$$BT,\"Yes\",LE=1,RE=1$$\n\n");
    t0=cnts.jiffies;
    res=PopUpMenu(doc);
    DocDel(doc);
    again=res>0 && cnts.jiffies-t0<JIFFY_FREQ*7/10;	//That key was meant for something else
  } while (again);
  return res==1;
}

Bool R3HomeLeafOk(U8 *leaf)
{//A file right in C:/Home: not one that the system runs, or reads commands from
  if (StrFind(".HC",leaf,SFF_IGNORE_CASE) || StrFind(".BIN",leaf,SFF_IGNORE_CASE) || StrFind(".IN",leaf,SFF_IGNORE_CASE))
    return FALSE;
  return StrNICmp(leaf,"Home",4) && StrNICmp(leaf,"Once",4) && StrNICmp(leaf,"RunOnce",7) && StrNICmp(leaf,"MakeHome",8) &&
	StrNICmp(leaf,"PersonalMenu",12) && StrNICmp(leaf,"Registry",8) && StrICmp(leaf,"Ring3");
}

Bool R3RootOk(U8 *dir,U8 *leaf)
{//A file right on a stick or a second disk, D:/a.TXT. Not where a system starts from
  U8 st[16];
  if (StrLen(dir)!=2 || *dir=='C' || !R3PathOk(leaf)) return FALSE;
  StrPrint(st,"%s/System",dir);
  if (FileFind(st,,FUF_JUST_DIRS)) return FALSE;
  StrPrint(st,"%s/EFI",dir);
  if (FileFind(st,,FUF_JUST_DIRS)) return FALSE;
  return StrNICmp(leaf,"System",6) && StrNICmp(leaf,"EFI",3) && StrNICmp(leaf,"Boot",4) && StrNICmp(leaf,"RecycleBin",10);
}

Bool R3ShellMay(CR3Win *w,U8 *st)
{//May the command line change this file at all? Its own always; others in a folder that R3FolderOk
//allows, so nothing that runs in ring 0 by itself
  U8 *dir=StrNew(st),*leaf=StrLastOcc(st,"/")+1;
  I64 n=StrLen(w->files);
  Bool res;
  *StrLastOcc(dir,"/")=0;
  res=!StrNICmp(st,w->files,n) && st[n]=='/' || R3FolderOk(dir);
  if (!res) {
    if (!StrICmp(dir,"C:/Home")) res=R3HomeLeafOk(leaf);
    else res=R3RootOk(dir,leaf);
  }
  Free(dir);
  return res;
}

I64 R3ShellChange(CR3Proc *p,I64 what,U8 *st,CR3File *io)
{//Copy, move or delete one file. 1: done, 0: not
  CR3Win *w=p->win;
  CDirEntry de;
  U8 *to=NULL,*src=NULL,*tmp,*leaf;
  I64 res=0,n=StrLen(w->files);
  Bool own=!StrNICmp(st,w->files,n) && st[n]=='/';
  if (!FileFind(st,&de,FUF_Z_OR_NOT_Z)) {
    "$$RED$$There is no such file.$$FG$$\n";
    return 0;
  }
  src=de.full_name;	//With its .Z, if it has one
  if (de.attr&RS_ATTR_DIR) {
    "$$RED$$That is a folder. DelTree, CopyTree and Move do that, each alone on a line.$$FG$$\n";
    Free(src);
    return 0;
  }
  if (what!=R3F_DEL) {
    R3Arm(p);	//The search above let others run
    if (to=R3ShellPath(p,io->buf)) {
      if (StrLen(to)==3 || FileFind(to,,FUF_JUST_DIRS)) {//Into a folder, with its name
	leaf=StrLastOcc(src,"/")+1;
	if (StrLen(to)==3) tmp=MStrPrint("%s%s",to,leaf);
	else tmp=MStrPrint("%s/%s",to,leaf);
	Free(to);
	to=tmp;
      }
    }
    if (!to || !StrICmp(to,src)) {
      "$$RED$$It can't go there.$$FG$$\n";
      Free(to);
      Free(src);
      return 0;
    }
  }
  if (what!=R3F_COPY && !R3ShellMay(w,src) || to && !R3ShellMay(w,to))
    "$$RED$$Nothing can be changed there from here: it belongs to the system, or things in it run by themselves.$$FG$$\n";
  else {
    if (what==R3F_COPY) tmp="copy";
    else if (what==R3F_MOVE) tmp="move";
    else if (BinDrive(*src)) tmp="move to the Recycle Bin";
    else tmp="delete for good (this drive has no Recycle Bin)";
    if (what==R3F_DEL && own || R3ShellAsk(tmp,src,to)) {
      if (what==R3F_DEL) {
	if (own || !BinDrive(*src)) res=Del(src,FALSE,FALSE,FALSE)>0;
	else if (!(res=BinThrow(src)==BIN_OK))
	  "$$RED$$The Recycle Bin can't take it. DelGood deletes for good.$$FG$$\n";
      } else {
	tmp=StrNew(to);
	*StrLastOcc(tmp,"/")=0;
	if (StrLen(tmp)>2 && !FileFind(tmp,,FUF_JUST_DIRS))
	  "$$RED$$There is no folder to put it in.$$FG$$\n";
	else {
	  if (!DocWalled(src) || DocWallAdd(to)) res=Copy(src,to);	//What a program wrote stays marked as that
	  if (res && what==R3F_MOVE) res=Del(src,FALSE,FALSE,FALSE)>0;	//Only when the copy is there
	}
	Free(tmp);
      }
    } else
      "Not done.\n";
  }
  Free(to);
  Free(src);
  return res;
}

I64 R3ShellWrite(CR3Proc *p,U8 *st,CR3File *io)
{//A file outside the command line's own folder: the person says yes to each. st: where
  CR3Win *w=p->win;
  U8 *dir,*data;
  I64 res=R3_EACCES;
  if (!R3ShellMay(w,st)) {
    "$$RED$$Nothing can be changed there from here: it belongs to the system, or things in it run by themselves.$$FG$$\n";
    return res;
  }
  dir=R3DirOf(st);
  if (!R3There(dir,TRUE) || R3There(st,TRUE)) "$$RED$$There is no folder to put it in, or there is a folder with that name.$$FG$$\n";
  else {
    data=R3IoBuf(w,io->size+1);	//Before the question, so it can't be changed behind it
    R3Arm(p);
    MemCpy(data,io->buf,io->size);
    if (!R3ShellAsk("write this file",st,NULL,TRUE)) "Not done.\n";
    else if (DocWallAdd(st)) res=FileWrite(st,data,io->size)!=0;	//A program wrote it: a document in it stays plain text
    else res=0;
    R3IoFree(w);
  }
  Free(dir);
  return res;
}

#include "::/System/Ring3/Term"
#include "::/System/Ring3/AskRead"

U0 R3Missed(CR3Proc *p,I64 name)
{//A person's own program didn't find this. It is told at the end, so it doesn't spoil a picture
  CR3Win *w=p->win;
  if (w->own) {
    if (!w->missed) w->missed=R3Copy(p,name,R3F_NAME_MAX);
    w->missed_num++;
  }
}

U8 *R3MissedAt(CR3Win *w)
{//Is there such a file where a program with full rights would look: from this folder, and beside its source?
//Only to tell the person. NULL: no
  U8 *res=NULL,*dir,*st;
  I64 i;
  for (i=0;i<2 && !res;i++) {
    st=NULL;
    try {
      if (!i) st=FileNameAbs(w->missed);
      else if (!StrFirstOcc(w->missed,":~") && *w->missed!='/') {
	dir=R3DirOf(w->own);
	st=R3Join(dir,w->missed);
	Free(dir);
      }
      if (st && FileFind(st,,FUF_Z_OR_NOT_Z)) {
	res=st;
	st=NULL;
      }
    } catch
      R3Caught(TRUE);	//There is no such drive
    Free(st);
  }
  return res;
}

U0 R3MissedSay(CR3Win *w)
{//Where it looked, and how to go on
  U8 *dir,*at;
  CR3Dir *d;
  if (!w->own || !w->files) return;
  dir=FileNameAbs(w->files);
  if (w->missed) {
    "$$RED$$It looked for %Q and didn't find it.$$FG$$\n",w->missed;
    if (w->missed_num>1) "(The first of %d times that it looked for something that wasn't there.)\n",w->missed_num;
    for (d=w->dirs;d && !d->okay;d=d->next);
    if (d) "It looked in its own folder, %Q, and in the folders you allowed.\n",dir;
    else "A program sees only its own folder: %Q\n",dir;
    if (at=R3MissedAt(w)) {
      "There is one here: %Q\n",at;
      "To go on, copy it into that folder with Files. Or start the program with full rights:\n"
	    "type TermFull; and there #include \"%Q\"\n",w->own;
      Free(at);
    }
  }
  if (w->wrote) "What it wrote is in %Q\n",dir;
  Free(dir);
}

I64 R3File(CR3Proc *p,I64 what,I64 name,I64 user)
{//The files of a program: only those in its own folder
  CR3Win *w=p->win;
  CR3File io;
  CDirEntry de,de2,*list=NULL,*d;
  U8 *st,*buf=NULL,*data,*mask=NULL;
  I64 res=R3_EFAULT,i,size;
  Bool found,said;
  if (!w->files || !R3UserOk(p,user,sizeof(CR3File),TRUE)) return R3_EFAULT;
  MemCpy(&io,user,sizeof(CR3File));
  if (what==R3F_WRITE && !(0<=io.size<=R3F_SIZE_MAX)) return R3_EFAULT;
  if (io.size && (what==R3F_READ || what==R3F_LIST || what==R3F_WRITE) &&
	(!(0<io.size<=R3F_SIZE_MAX) || !R3UserOk(p,io.buf,io.size,what!=R3F_WRITE))) return R3_EFAULT;
  if ((what==R3F_CD || what==R3F_COPY || what==R3F_MOVE) && !w->shell) return R3_EFAULT;
  if (w->shell) {
    if (!(st=R3ShellPath(p,name))) {
      if (what==R3F_FIND) return 0;	//As if it weren't there
      "$$RED$$That isn't a file or folder you can use here.$$FG$$\n";
      if (what==R3F_CD) return 0;
      return R3_EACCES;
    }
    if (what==R3F_DEL || what==R3F_COPY || what==R3F_MOVE) {
      res=R3ShellChange(p,what,st,&io);
      Free(st);
      return res;
    }
    i=StrLen(w->files);
    if (what==R3F_WRITE && (StrNICmp(st,w->files,i) || st[i]!='/')) {
      res=R3ShellWrite(p,st,&io);
      Free(st);
      return res;
    }
    said=FALSE;
  } else
    st=R3FolderName(p,name,&said);
  if (said) {//In a folder of the person's: only to read
    if (!st) return R3_EACCES;
    if (what==R3F_WRITE || what==R3F_DEL) {
      Free(st);
      return R3_EACCES;
    }
  } else if (!w->shell) {
    st=R3FileName(p,name);
    if (w->own && (buf=R3Outside(p,what,name,st))) {//The person allowed it just now, or before: only to read
      Free(st);
      st=buf;
      buf=NULL;
      said=TRUE;
    } else if (!st) {
      if (what!=R3F_CWD) R3Missed(p,name);
      return R3_EFAULT;
    }
  }
  try {
  R3FilesNew(w);
  MemSet(&de,0,sizeof(CDirEntry));
  if (st[StrLen(st)-1]=='/') found=FALSE;	//A whole drive
  else if (found=FileFind(st,&de,FUF_Z_OR_NOT_Z)) Free(de.full_name);
  else if (!said && !w->shell && (what==R3F_FIND || what==R3F_READ) && (buf=R3PartName(p,name))) {
    if (found=FileFind(buf,&de,FUF_Z_OR_NOT_Z)) {
      Free(de.full_name);
      Free(st);
      st=buf;
    } else
      Free(buf);
    buf=NULL;
  }
  if (!found && !said && (what==R3F_FIND || what==R3F_READ || what==R3F_LIST && StrCmp(st,w->files))) R3Missed(p,name);
  switch (what) {
    case R3F_CD:
      res=0;
      if (StrLen(st)==3 || found && de.attr&RS_ATTR_DIR) {
	Free(w->cwd);
	w->cwd=StrNew(st);
	R3CdSafe(st);	//The window's task too: a new tab, and what the window's keys open, start there
	res=1;
      }
      break;
    case R3F_CWD:
      if (w->shell && io.size>StrLen(w->cwd) && R3UserOk(p,io.buf,io.size,TRUE)) {
	R3Arm(p);
	StrCpy(io.buf,w->cwd);
	res=TRUE;
      }
      break;
    case R3F_FIND:
      io.size=de.size;
      io.attr=de.attr;
      io.date=de.datetime;
      R3Arm(p);
      MemCpy(user,&io,sizeof(CR3File));
      res=found;
      break;
    case R3F_READ:	//FileRead alone would go on looking in the folders above
      res=-1;
      if (found && !(de.attr&RS_ATTR_DIR)) {
	*(StrLastOcc(st,"/")+1)=0;
	mask=MStrPrint("%s%s",st,de.name);	//As it is called on the disk
	size=R3FileLen(mask,de.size);
	if (size>R3F_SIZE_MAX) res=R3_ENOMEM;
	else if (size<0) res=-1;
	else if (!io.size) res=size;	//Only how long it is
	else if (buf=FileRead(mask,&size)) {
	  res=size;
	  R3Arm(p);
	  MemCpy(io.buf,buf,MinI64(size,io.size));
	}
      }
      break;
    case R3F_WRITE:
      res=0;
      while (!R3PutTake) Sleep(5);
      size=0;	//The one it replaces doesn't count
      if (FileFind(st,&de2,FUF_JUST_FILES)) {
	size=de2.size;
	Free(de2.full_name);
      }
      if (st[StrLen(w->files)] && !(found && de.attr&RS_ATTR_DIR) && R3FilesSize(w)-size+io.size<=R3F_ALL_MAX) {
	R3DirsMk(w,st);
	data=R3IoBuf(w,io.size+1);
	R3Arm(p);
	MemCpy(data,io.buf,io.size);
	res=FileWrite(st,data,io.size)!=0;
	if (res) w->wrote=TRUE;
	R3IoFree(w);
      }
      R3PutDone;
      break;
    case R3F_DEL:
      res=0;
      if (found && !(de.attr&RS_ATTR_DIR)) res=Del(st,FALSE,FALSE,FALSE);
      break;
    case R3F_LIST:
      res=0;
      if (io.size && (st[StrLen(st)-1]=='/' || FileFind(st,,FUF_JUST_DIRS))) {
	if (st[StrLen(st)-1]=='/') mask=MStrPrint("%s*",st);	//A whole drive
	else mask=MStrPrint("%s/*",st);
	list=FilesFind(mask);
	buf=CAlloc(io.size);
	for (d=list;d;d=d->next)
	  if (*d->name!='.') {
	    i=StrLen(d->name);
	    if (res+i+3>io.size) break;
	    StrCpy(buf+res,d->name);
	    res+=i;
	    if (d->attr&RS_ATTR_DIR) buf[res++]='/';
	    buf[res++]='\n';
	  }
	R3Arm(p);
	MemCpy(io.buf,buf,res+1);
      }
      break;
  }
  } catch {	//It goes on to R3HostSafe
    Free(mask);
    DirTreeDel(list);
    Free(buf);
    Free(st);
  }
  Free(mask);
  DirTreeDel(list);
  Free(buf);
  Free(st);
  return res;
}

I64 R3Frame(CR3Proc *p,I64 user)
{//Show its picture at the next refresh, and tell it about the window and the mouse
  CR3Win *w=p->win;
  CR3Io io;
  CDC *dc,*old;
  U8 *row;
  U32 *full;
  I64 x,y;
  if (!R3UserOk(p,user,sizeof(CR3Io),TRUE)) return R3_EFAULT;
  MemCpy(&io,user,sizeof(CR3Io));
  p->draws=io.draws!=0;
  if (0<io.attr<=0xFF) Fs->text_attr=io.attr;
  if (io.buf) {
    if (!(0<io.w<=GR_WIDTH) || !(0<io.h<=GR_HEIGHT) || !(io.w<=io.stride<=0x4000) ||
	  !R3UserOk(p,io.buf,io.stride*io.h) ||
	  io.full && !R3UserOk(p,io.full,GR_WIDTH*sizeof(U32)*io.h))
      return R3_EFAULT;
    if (!w->dc || w->dc->width!=io.w || w->dc->height!=io.h) {
      dc=DCNew(io.w,io.h);
      full=w->full;
      w->full=NULL;
      Free(full);
      old=w->dc;
      w->dc=dc;	//First: the window manager looks at it
      DCDel(old);
      R3Arm(p);
    }
    if (io.full && !w->full) {
      w->full=CAlloc(io.w*io.h*sizeof(U32));
      R3Arm(p);
    }
    for (y=0;y<io.h;y++) {
      row=w->dc->body+y*w->dc->width_internal;
      MemCpy(row,io.buf+y*io.stride,io.w);
      if (io.full)
	MemCpy(w->full+y*io.w,io.full+y*GR_WIDTH,io.w*sizeof(U32));
      else if (!w->full)
	for (x=0;x<io.w;x++)	//It would show what was on the screen there before
	  if (row[x]==TC_MARK) row[x]=BLACK;
    }
    if (!io.nowait) Refresh;
  }
  io.win_w=Fs->pix_right-Fs->pix_left+1;
  io.win_h=Fs->pix_bottom-Fs->pix_top+1;
  io.ms_x=ms.pos.x-Fs->pix_left;
  io.ms_y=ms.pos.y-Fs->pix_top;
  io.ms_z=ms.pos.z;
  io.focus=Fs==sys_focus_task && !WinTopKeys;
  io.lb=io.focus && ms.lb;	//Clicks and keys meant for others are none of its business
  io.rb=io.focus && ms.rb;
  if (io.focus)
    MemCpy(io.keys,kbd.down_bitmap,sizeof(io.keys));
  else
    MemSet(io.keys,0,sizeof(io.keys));
  io.time=tS;
  io.jiffies=cnts.jiffies;
  io.attr=Fs->text_attr;
  io.now=Now;
  io.color=Gr32On;
  for (x=y=0;x<TH_NUM;x++) y=y*31+th_rgb[x];
  io.theme=y;
  R3Arm(p);
  MemCpy(user,&io,sizeof(CR3Io));
  return 0;
}

I64 R3GetMsg(CR3Proc *p,I64 mask,I64 wait,I64 user)
{//Its next key, click and so on
  I64 res,args[2];
  if (!R3UserOk(p,user,16,TRUE)) return R3_EFAULT;
  args[0]=args[1]=0;
  if (wait)
    res=GetMsg(&args[0],&args[1],mask);
  else
    res=ScanMsg(&args[0],&args[1],mask);
  if (res==MSG_KEY_DOWN || res==MSG_KEY_UP) args[1]&=~SCF_FROM_PROG;	//From its own menu: to it a key like any other
  R3Arm(p);
  MemCpy(user,args,16);
  return res;
}

U0 R3Str(CR3Proc *p,I64 user,U8 *st,I64 size)
{//A line of its text, for a title or a file's name
  I64 i=0;
  while (i<size-1 && R3UserOk(p,user+i,1) && *(user+i)(U8 *)) {
    st[i]=*(user+i)(U8 *);
    if (st[i]<CH_SPACE || st[i]=='$$') st[i]=CH_SPACE;
    i++;
  }
  st[i]=0;
}

Bool R3Help(CR3Proc *p,I64 user)
{//Help on This Program, in its window's menu. Only pages that came with the system: pages can run code
  U8 st[STR_LEN];
  if (Unattended("a page to read")) return FALSE;
  if (!user) {
    ProgHelp;
    return TRUE;
  }
  R3Str(p,user,st,STR_LEN);
  if (StrFind("..",st) || StrLen(st)<4 || !R3PathOk(st+3) ||	//Its name gets into a line that runs in ring 0: no quotes
	 StrCmp(st+StrLen(st)-3,".DD") ||
	StrNICmp(st+1,":/Games/",8) && StrNICmp(st+1,":/Programs/",11) && StrNICmp(st+1,":/System/Help/",14))
    return FALSE;
  ProgHelp(st);
  return TRUE;
}

U8 *R3AskNum2(U8 *header,CTask *mem_task)
{//In the small window
  U8 *st,*res;
  "%s",header;
  st=GetStr;
  res=StrNew(st,mem_task);
  Free(st);
  return res;
}

U8 *R3AskNum(U8 *header)
{//As PopUpGetStr, but Enter ends it, as it does where the system asks for a number
  U8 *st,*res;
  if (Unattended("a number to type")) return NULL;
  st=MStrPrint("WinTallNew;WinTitle(\"Question\");R3AskNum2(0x%X,0x%X);",header,Fs);
  res=PopUp(st,Fs);
  Free(st);
  return res;
}

Bool R3PickKey(CDoc *doc,U8 *,I64 ch,I64 sc)
{//Up and Down in a list, over lines that can't be chosen. The document's own keys stop at an empty line
  CDocEntry *e=doc->cur_entry;
  if (ch || sc&(SCF_SHIFT|SCF_CTRL|SCF_ALT) || sc.u8[0]!=SC_CURSOR_DOWN && sc.u8[0]!=SC_CURSOR_UP) return FALSE;
  do {
    if (sc.u8[0]==SC_CURSOR_DOWN) e=e->next;
    else e=e->last;
  } while (e!=doc && e->type_u8!=DOCT_MENU_VAL);
  if (e!=doc) {
    doc->cur_entry=e;
    doc->cur_col=e->min_col;
  }
  return TRUE;
}

I64 R3Pick(CR3Proc *p,I64 header,I64 lines,I64 len)
{//Choose one of its lines. Behind a tab: text beside it, behind a second one: in red. A line that begins
//with a tab can't be chosen
  U8 *head=R3Copy(p,header,4096),*st,*line,*end,*tab;
  CDoc *doc;
  I64 i=0,res=R3_EFAULT;
  if (head) {
    i=StrLen(head);
    Free(head);
    head=R3Clean(p,header,i);
    i=0;
  }
  if (head && 0<len<=R3_PICK_SIZE) {
    st=CAlloc(len+1);
    R3Arm(p);
    if (R3UserOk(p,lines,len)) {
      MemCpy(st,lines,len);
      doc=DocNew;
      DocPrint(doc,"%s",head);
      DocPrint(doc,"$$LTBLUE$$");
      for (line=st;*line && i<R3_PICK_MAX;line=end) {
	for (end=line;*end && *end!='\n';end++)
	  if (*end!='\t' && *end<CH_SPACE || *end=='"' || *end=='$$' || *end==127) *end=CH_SPACE;
	  else if (*end=='\\') *end='/';	//At the end of a line it would swallow the quote behind it
	if (*end) *end++=0;
	if (tab=StrFirstOcc(line,"\t")) *tab++=0;
	if (*line) DocPrint(doc,"$$MU,\"%s\",LE=%d$$",line,i);
	if (line=tab) {
	  if (tab=StrFirstOcc(line,"\t")) *tab++=0;
	  DocPrint(doc,"$$FG$$%s",line);
	  if (tab) DocPrint(doc,"$$RED$$%s",tab);
	  DocPrint(doc,"$$LTBLUE$$");
	}
	DocPrint(doc,"\n");
	i++;
      }
      doc->user_put_key=&R3PickKey;
      res=PopUpMenu(doc);
      DocDel(doc);
      if (!(0<=res<i)) res=-1;
    }
    Free(st);
  }
  Free(head);
  return res;
}

Bool R3HelpLine(U8 *line)
{//Help; and Man("Dir"); typed in a command line: the system opens the page, as it does for F1. Only these
//words, so a line can't make it open anything else. FALSE: an ordinary line
  U8 name[64],*st=line,*s;
  I64 i=0;
  Bool own,man=FALSE;
  while (*st==CH_SPACE) st++;
  if (!StrNCmp(st,"Man(\"",5)) {
    man=TRUE;
    for (st+=5;('A'<=*st<='Z' || 'a'<=*st<='z' || '0'<=*st<='9' || *st=='_') && i<63;st++) name[i++]=*st;
    if (!i || StrNCmp(st,"\")",2)) return FALSE;
    st+=2;
  } else if (!StrNCmp(st,"Help",4)) st+=4;
  else
    return FALSE;
  name[i]=0;
  while (*st==CH_SPACE) st++;
  if (*st++!=';') return FALSE;
  while (*st==CH_SPACE) st++;
  if (*st) return FALSE;
  if (man) s="Man";
  else s="Help";
  if (ShellName(Fs,s)) return FALSE;	//The person made one
  if (Unattended("a page to read")) return TRUE;
  if (!man) Help;
  else if (ShellName(Fs,name,&own) && own) "%s was made in this window.\n",name;
  else if (!HashFind(name,Fs->hash_table,HTT_DEFINE_STR|HTT_GLBL_VAR|HTT_FUN|HTT_CLASS) || !Man(name))
    "There is nothing about %s.\n",name;
  else if (!ShellName(Fs,name)) "%s isn't there for lines in ring 3.\n",name;
  return TRUE;
}

I64 R3Line(CR3Proc *p)
{//The next line of a command line that compiles. Where it starts, 0 at the end
  CR3Win *w=p->win;
  U8 *line,*st,*more,*out=MStrPrint(R3_TMP_NAME "_L",Fs),*bin=MStrPrint("%s.BIN.Z",out),*dir,*pmt;
  CHashTable *names;
  I64 res=0,i,open;
  Bool end=FALSE;
  do {
    if (w->lines) {
      line=StrNew(w->lines);
      if (st=StrFirstOcc(line,"\n")) {
	*st=0;
	StrCpy(w->lines,w->lines+StrLen(line)+1);
      } else
	*w->lines=0;
      end=!*line;
      while (*w->lines && R3TermOpen(line)) {//It goes on in the next one
	more=StrNew(w->lines);
	if (st=StrFirstOcc(more,"\n")) *st=0;
	StrCpy(w->lines,w->lines+StrLen(more)+(st!=NULL));
	st=MStrPrint("%s\n%s",line,more);
	Free(more);
	Free(line);
	line=st;
      }
    } else {
      line=R3TermLine(w,FALSE);
      while (R3TermOpen(line)) {
	more=R3TermLine(w,TRUE);
	st=MStrPrint("%s\n%s",line,more);
	Free(more);
	Free(line);
	line=st;
      }
      end=!StrCmp(line,"exit");
    }
    Fs->cmp_type=RT_I0;
    dir=StrNew(w->cwd);
    names=Fs->cmp_names;
    open=R3NamesOpen(names);
    Fs->cmp_keep=p->kstk;	//See CmpDeep
    i=FALSE;
    try {
      if (!end && *line && !R3HelpLine(line) && !R3TermDo(w,line)) {
	if (!R3MakeLine(line,dir,out)) i=TRUE;
	else R3TermHint(line);
      }
      Fs->cmp_keep=TRUE;
      if (i) {
	res=R3LoadMore(p,bin);
	if (res && res!=-1) w->ran=TRUE;	//An address up there is below 0
	else if (!res) {
	  "$$RED$$There is no room for it.$$FG$$\n";
	  R3NamesBack(names,open);	//Later lines may not use what isn't there
	} else res=0;		//Nothing to run in it, only a #define
      }
    } catch {
      Fs->cmp_keep=TRUE;
      R3NamesBack(names,open);
      res=0;
      R3Caught;
      if (Fs->except_ch=='Break') {
	Free(line);
	Free(dir);
      } else
	"$$RED$$It didn't work: %c$$FG$$\n",Fs->except_ch;
    }
    if (i) R3DelSafe(bin);
    Free(line);
    Free(dir);
  } while (!res && !end);
  Free(out);
  Free(bin);
  return res;
}

Bool R3Again(CR3Proc *p,I64 res)
{//A line of a command line crashed or was stopped: its program begins its loop again, with its memory
//as it is. FALSE if it can't: not even the loop runs any more, or it isn't that
  CR3Win *w=p->win;
  CHashExport *ex;
  CDC *dc;
  U8 *st;
  if (!w->shell || !(ex=HashFind("R3ShellLoop",p->syms,HTT_EXPORT_SYS_SYM))) return FALSE;
  if (p->fvec>=0) {
    if (!w->ran) return FALSE;
    "$$RED$$Stopped: fault %d at %X, address %X.$$FG$$\n",p->fvec,p->frip,p->cr2;
  } else if (res==R3_NOT_THERE) {
    if (p->out_len) {
      StrUtil(p->out,SUF_REM_TRAILING);
      "$$RED$$%Q$$FG$$\n",p->out;
      if (st=StrLastOcc(p->out,":")) R3TermHint(st);
    }
  } else if (res==R3_STOPPED)
    "$$RED$$Stopped.$$FG$$\n";
  else
    return FALSE;
  dc=w->dc;
  w->dc=NULL;	//First: the window manager looks at it
  DCDel(dc);
  Free(w->full);
  w->full=NULL;
  p->draws=FALSE;
  while (w->menus>0) {
    MenuPop;
    w->menus--;
  }
  while (w->pushed>0) {
    SettingsPop;
    w->pushed--;
  }
  w->reading=FALSE;
  if (w->sound) Snd;
  w->sound=w->ran=FALSE;
  p->fvec=-1;
  p->code=p->cr2=p->frip=p->stop=p->done=p->out_len=0;
  p->out[0]=0;
  p->kstk_top(I64 *)[2]=R3_TASK;
  MemCpy(p->kstk_top(I64 *)[4],p->kstk_top(I64 *)[5],sizeof(CFPU));
  p->entry=ex->val;
  return TRUE;
}

I64 R3Dict(CR3Proc *p,I64 user,I64 index)
{//The unpacked system dictionary. No file name or text from the caller.
  U8 *s,*end,*record,*word;
  I64 size=0;
  if (!R3UserOk(p,user,2*ACD_BLK_SIZE+1,TRUE)) return R3_EFAULT;
  if (!FileFind(ACD_DEF_FILENAME) || !acd.num_words) return 0;
  index=index(U32)%acd.num_words;
  s=acd.word_lst;
  end=s+acd.word_lst_size;
  do {
    if (s>=end || *s!=ACD_WORD_CHAR) return 0;
    word=++s;
    while (s<end && *s) s++;
    if (s+3>end) return 0;
    s+=3;	//Terminator and two-byte block number
  } while (index--);
  if (!(record=ACDDefsGet(word,&size))) return 0;
  R3Arm(p);
  if (0<size<=2*ACD_BLK_SIZE+1 && R3UserOk(p,user,size,TRUE))
    MemCpy(user,record,size);
  else
    size=R3_EFAULT;
  Free(record);
  return size;
}

Bool R3MeshOk(U8 *buf,I64 size)
{//Only a single mesh followed immediately by END. Check the private copy.
  CSpriteMeshU8s *mesh=buf;
  I64 i,j,n=mesh->vertex_cnt,t=mesh->tri_cnt;
  CD3I32 *v=mesh->u;
  CMeshTri *tri;
  if (*buf!=SPT_MESH || !(0<n<=1024) || !(0<t<=1024) ||
      size!=sizeof(CSpriteMeshU8s)+n*sizeof(CD3I32)+t*sizeof(CMeshTri)+1 ||
      buf[size-1]!=SPT_END) return FALSE;
  for (i=0;i<n;i++)
    if (!(-4096<=v[i].x<=4096) || !(-4096<=v[i].y<=4096) || !(-4096<=v[i].z<=4096)) return FALSE;
  tri=&v[n];
  for (i=0;i<t;i++) {
    if (tri[i].color&~(ROPF_TWO_SIDED|ROPF_HALF_RANGE_COLOR|15)) return FALSE;
    for (j=0;j<3;j++)
      if (!(0<=tri[i].nums[j]<n)) return FALSE;
  }
  return TRUE;
}

I64 R3Mesh(CR3Proc *p,I64 user,I64 size)
{
  U8 *buf;
  I64 res=R3_EFAULT;
  CR3Win *w=p->win;
  if (!(sizeof(CSpriteMeshU8s)<size<=0x8000)) return res;
  if (w->meshes>=R3_MESHES_MAX) return FALSE;	//They stay in the system's memory until it ends
  buf=MAlloc(size);
  R3Arm(p);
  if (R3UserOk(p,user,size)) {
    MemCpy(buf,user,size);
    if (R3MeshOk(buf,size) && Sprite(buf,"\t\t$$SP,\"<1>\",BI=%d$$")) {
      w->meshes++;
      res=TRUE;
    }
  }
  Free(buf);
  return res;
}

I64 R3HostSys(CR3Proc *p,I64 *f)
{//The system calls of a program with a window. f[0]: number, f[3] f[2] f[1]: what it gave
  CR3Win *w=p->win;
  U8 st[64],*title,*name;
  I64 res,once,x,y;
  CMenuEntry *mark;
  I64 (*fs)(CR3Proc *p,I64 what,I64 a,I64 b);
  if (w->is_song && !R3SongMay(f[0],f[3])) return R3_EACCES;
  switch (f[0]) {
    case 1:
      if (f[3]!=1 && f[3]!=2) return R3_EBADF;
      return R3Text(p,f[2],f[1]);
    case R3S_LINE:
      if (!w->shell) return 0;
      if (f[3]) return Fs->cmp_type;
      return R3Line(p);
    case R3S_FRAME:
      return R3Frame(p,f[3]);
    case R3S_MSG:
      return R3GetMsg(p,f[3],f[2],f[1]);
    case R3S_TIME:
      return cnts.jiffies;
    case R3S_PICK:
      return R3Pick(p,f[3],f[2],f[1]);
    case R3S_NET:
      return R3Net(p,f[3],f[2]);
    case R3S_SOUND:	//In Stream.HC, which needs the drivers
      if (!(fs=R3Fun("R3Sound"))) return R3_ENOSYS;
      return (*fs)(p,f[3],f[2],f[1]);
    case R3S_PART:
      return R3Part(p,f[3],f[2],f[1]);
    case R3S_PICKED:
      return R3Picked(p,f[3],f[2],f[1]);
    case R3S_SONG:
      return R3Song(p,f[3],f[2]);
    case R3S_CAPTURE:
      return R3Capture(p,f[3],f[2],f[1]);
    case R3S_FILE:
      return R3File(p,f[3],f[2],f[1]);
    case R3S_REG:
      return R3Reg(p,f[3],f[2]);
    case R3S_SND:
      w->sound=f[3]!=0;
      if (w->sound) Fs->task_end_cb=&SndTaskEndCB;	//Silent too when it is ended
      Snd(f[3]);
      return 0;
    case R3S_SLEEP:
      if (f[3]>0) Sleep(MinI64(f[3],1000));
      return 0;
    case R3S_WIN:
      switch (f[3]) {
	case R3W_DICT: return R3Dict(p,f[2],f[1]);
	case R3W_MESH: return R3Mesh(p,f[2],f[1]);
	case R3W_MAX:	 WinMax; return 0;
	case R3W_TITLE:	 R3Str(p,f[2],st,64); WinTitle(st); return 0;
	case R3W_HELP:	 return R3Help(p,f[2]);
	case R3W_CLEAR:	 DocClear; return 0;
	case R3W_CURSOR: return DocCursor(f[2]!=0);
	case R3W_WORDS:	 return AutoComplete(f[2]!=0);
	case R3W_PUSH:
	  if (w->pushed>=8) return R3_EFAULT;
	  SettingsPush;
	  w->pushed++;
	  return 0;
	case R3W_POP:
	  if (!w->pushed) return R3_EFAULT;
	  SettingsPop;
	  w->pushed--;
	  return 0;
	case R3W_MENU:	 return R3Menu(p,f[2]);
	case R3W_MENU_POP:
	  if (!w->menus) return R3_EFAULT;
	  MenuPop;
	  w->menus--;
	  return 0;
	case R3W_OK:
	  if (!(title=R3Clean(p,f[2],f[1]))) return R3_EFAULT;
	  res=PopUpOk(title);
	  Free(title);
	  return res;
	case R3W_TALL:	 WinTallNew; return 0;
	case R3W_VIEW:
	  w->reading=TRUE;
	  if (f[2]) DocTop;
	  else Msg(MSG_KEY_DOWN,0,SC_END);	//The end first: it is the newest
	  res=ViewOnly;
	  w->reading=FALSE;
	  return res;
	case R3W_SIZE:
	  x=ClampI64(f[2].u16[0],0,79);
	  y=ClampI64(f[2].u16[2],0,59);
	  WinSize(x,ClampI64(f[2].u16[1],x,79),y,ClampI64(f[2].u16[3],y,59));
	  return 0;
	case R3W_ASKPOP:
	case R3W_ASKNUM:
	  if (!R3UserOk(p,f[1],R3_ASK_MAX,TRUE) || !(name=R3Copy(p,f[2],1000))) return R3_EFAULT;
	  title=R3Clean(p,f[2],StrLen(name));
	  Free(name);
	  if (!title) return R3_EFAULT;
	  if (f[3]==R3W_ASKNUM) name=R3AskNum(title);
	  else name=PopUpGetStr(title);
	  Free(title);
	  if (!name) return FALSE;
	  StrUtil(name,SUF_REM_TRAILING);
	  if (StrLen(name)>=R3_ASK_MAX) name[R3_ASK_MAX-1]=0;
	  R3Arm(p);
	  StrCpy(f[1],name);
	  Free(name);
	  return TRUE;
	case R3W_FNAME:
	  if (!R3UserOk(p,f[1],R3_ASK_MAX,TRUE) || !(title=R3Copy(p,f[2],R3F_NAME_MAX))) return R3_EFAULT;
	  for (x=0;title[x];x++)
	    if (!('A'<=title[x]<='Z') && !('a'<=title[x]<='z') && !('0'<=title[x]<='9') &&
		  !StrOcc("~/:._- ",title[x])) title[x]='-';
	  name=PopUpFileName(title);
	  Free(title);
	  res=FALSE;
	  R3Arm(p);
	  if (name && StrLen(name)<R3_ASK_MAX) {
	    StrCpy(f[1],name);
	    res=TRUE;
	  }
	  Free(name);
	  return res;
	case R3W_ASK:
	  if (!R3UserOk(p,f[2],R3_ASK_MAX,TRUE)) return R3_EFAULT;
	  title=NULL;
	  if (!Unattended("text to type")) title=GetStr(,,f[1]&(GSF_WITH_NEW_LINE|GSF_SHIFT_ESC_EXIT));
	  if (!title) title=StrNew("");
	  if (StrLen(title)>=R3_ASK_MAX) title[R3_ASK_MAX-1]=0;
	  R3Arm(p);
	  StrCpy(f[2],title);
	  Free(title);
	  return 0;
	case R3W_NUMS:	 return R3Nums(p,f[2],FALSE);
	case R3W_NUMS_PUT: return R3Nums(p,f[2],TRUE);
	case R3W_THEME:
	  if (!R3UserOk(p,f[2],TH_NUM*sizeof(U32),TRUE)) return R3_EFAULT;
	  MemCpy(f[2],th_rgb,TH_NUM*sizeof(U32));
	  return 0;
	case R3W_FONT:
	  if (!R3UserOk(p,f[2],R3_FONT_SIZE,TRUE)) return R3_EFAULT;
	  MemCpy(f[2],gr.tall_font,R3_FONT_SIZE);
	  return 0;
	case R3W_ONCE:
	  if (!(title=R3Clean(p,f[2],f[1]))) return R3_EFAULT;
	  once=0;
	  res=OneTimePopUp(&once,0,title);
	  Free(title);
	  return res;
	case R3W_MOUSE:
	  if (Fs==sys_focus_task && !WinTopKeys)
	    MsSet(Fs->pix_left+ClampI64(f[2].i16[0],0,Fs->pix_right-Fs->pix_left),
		  Fs->pix_top+ClampI64(f[2].i16[1],0,Fs->pix_bottom-Fs->pix_top),
		  ClampI64(f[1],-10000,10000));
	  return 0;
	case R3W_HORZ:	 return WinHorz(ClampI64(f[2],0,TEXT_COLS-1),ClampI64(f[1],0,TEXT_COLS-1));
	case R3W_VERT:	 return WinVert(ClampI64(f[2],0,TEXT_ROWS-1),ClampI64(f[1],0,TEXT_ROWS-1));
	case R3W_BORDER: return WinBorder(f[2]!=0);
	case R3W_MARK:
	  if (!w->menus || !(name=R3Copy(p,f[2],100))) return R3_EFAULT;
	  res=FALSE;
	  if (mark=MenuEntryFind(Fs->cur_menu,name)) {
	    mark->checked=f[1]!=0;
	    res=TRUE;
	  }
	  Free(name);
	  return res;
	case R3W_CLICKS:
	  Fs->win_inhibit&=~(WIF_SELF_MS_L|WIF_SELF_MS_R);
	  if (f[2]) Fs->win_inhibit|=WIF_SELF_MS_L|WIF_SELF_MS_R;
	  return 0;
      }
  }
  return R3_ENOSYS;
}

I64 R3HostSafe(CR3Proc *p,I64 *f)
{//Files: an error of the disk is the result of the call, not the end of the program. It may still have
//something to save elsewhere. Ctrl-Alt-C goes on to R3Here
  CR3Win *w=p->win;
  I64 res=R3_EIO;
  switch (f[0]) {
    case R3S_FILE:
    case R3S_PICKED:
    case R3S_REG:
    case R3S_PART:
    case R3S_SONG:
      break;
    default:
      if (f[0]!=R3S_WIN || f[3]!=R3W_NUMS && f[3]!=R3W_NUMS_PUT) return R3HostSys(p,f);
  }
  try
    res=R3HostSys(p,f);
  catch {
    R3IoFree(w);
    R3PutDone;
    if (Fs->except_ch!='Break') {
      R3Caught;
      if (w->shell) "$$RED$$It didn't work: the disk is full, or it gives errors.$$FG$$\n";
    }
    res=R3_EIO;
  }
  return res;
}
fp_r3_sys=&R3HostSafe;

public I64 R3App(U8 *src,Bool shell=FALSE,U8 *lines=NULL,U8 *open=NULL,Bool song=FALSE,Bool *_ran=NULL)
{//Compile a Calico C program and run it in ring 3, in this window. Its result, or R3_FAULTED. shell: see R3Shell
//open: a file or folder for it to open, see R3Open. song: it gets nothing but its window, see Song.HC. *_ran: TRUE if it got as far as starting
  U8 *out=MStrPrint(R3_TMP_NAME,Fs),*bin=MStrPrint("%s.BIN.Z",out);
  CR3Proc *p=NULL;
  CR3Win *w=NULL;
  U0 (*old_draw)(CTask *task,CDC *dc);
  U0 (*fe)(CTask *task);
  U8 *regs=NULL;
  CCmpNote *notes=NULL;
  I64 i,res=R3_FAULTED,inhibit=Fs->win_inhibit;
  Bool more=FALSE,set=FALSE,locked;
  try {//Whatever goes wrong in here, below everything is given back
    R3TmpClean;
    more=shell || !song && R3PartsWanted(src);	//Can sources come behind it?
    Fs->cmp_keep=more;
    i=R3Make(src,out,&regs,&notes);
    if (!i && !more && !song && R3PartsNoted(notes)) {//Once more, and this time the names stay
      R3NotesDel(notes);
      Free(regs);
      notes=regs=NULL;
      Fs->cmp_keep=more=TRUE;
      i=R3Make(src,out,&regs,&notes);
    }
    if (!i) {
      p=R3Load(bin,more);
      if (!p) "It can't start in ring 3: %Q\n",src;
      else {
	p->detached=TRUE;
	Fs->r3_proc=p;	//If this task is ended from now on, TaskDel frees it
      }
    }
    R3DelSafe(bin);
    if (p) {
      if (_ran) *_ran=TRUE;
      w=CAlloc(sizeof(CR3Win));
      p->win=w;
      w->regs=regs;
      w->shell=shell;
      w->is_song=song;
      if (lines) w->lines=StrNew(lines);
      w->prog=R3ProgName(src);
      w->notes=notes;
      w->gen=r3_allow_gen;
      w->nums=R3NumsFile(src);
      if (shell) {
	w->cwd=DirCur;
	w->files=FileNameAbs("~/Ring3/Files/CommandLine");
      } else
	w->files=R3FilesDir(src);
      w->parts=R3PartsDir(src);
      if (!shell && !song && !ProgWalled(src)) w->own=FileNameAbs(src);
      R3PartsTake(w);
      R3Hash(w,src);
      if (song) R3DelSafe(src);	//Nobody needs it any more
      if (open) {
	open=FileNameAbs(open);
	R3Give(Fs,open);
	Free(open);
      }
      if (DocPut) DocPut->flags|=DOCF_STRANGE;	//Its text stays there when it has ended
      old_draw=Fs->draw_it;
      SettingsPush;	//However it ends, the window is as it was
      set=TRUE;
      Fs->draw_it=&R3DrawIt;
      do {
	res=R3Here(p);
	Fs->r3_proc=p;
      } while (R3Again(p,res));
    }
  } catch {
    R3Caught(TRUE);
    res=R3_STOPPED;
    if (Fs->except_ch!='Break') "$$RED$$It was ended: %c$$FG$$\n",Fs->except_ch;
  }
  locked=BreakLock;	//It ends already. Nothing may keep the rest from being done
  if (w) {
    try {
      if (set) {
	while (w->menus-->0) MenuPop;
	while (w->pushed-->0) SettingsPop;
	Fs->draw_it=old_draw;
	Fs->win_inhibit=inhibit;
	SettingsPop;
      }
      if (w->sound) Snd;
      R3NetEnd(Fs);
      R3CaptureEnd;
    } catch
      R3Caught(TRUE);
    Fs->draw_it=old_draw;
    try
      R3PicksEnd(w);
    catch
      R3Caught(TRUE);
    try
      R3SongStop(w);
    catch
      R3Caught(TRUE);
    try {
      if (fe=R3Fun("R3SoundEnd")) (*fe)(Fs);
      ProgHelp;
      if (p->out_len) {
	StrUtil(p->out,SUF_REM_TRAILING);
	"$$RED$$%Q$$FG$$\n",p->out;
      }
      if (p->fvec>=0) {
	LogPut(LP_CRASH,LL_WARNING,"A program in ring 3 was stopped: fault %d at %X, address %X",p->fvec,p->frip,p->cr2);
	"$$RED$$The program was stopped: fault %d at %X, address %X.$$FG$$\n",p->fvec,p->frip,p->cr2;
      }
      R3MissedSay(w);
    } catch
      R3Caught(TRUE);
    DCDel(w->dc);
    Free(w->full);
    Free(w->lines);
    Free(w->cwd);
    Free(w->nums);
    Free(w->files);
    Free(w->parts);
    Free(w->prog);
    Free(w->io_buf);
    Free(w->own);
    Free(w->missed);
    R3DirsDel(w);
  }
  if (p) {
    PUSHFD
    CLI
    Fs->r3_proc=NULL;
    R3ProcFree(p);
    POPFD
  }
  Free(w);
  if (more) CmpNamesDel;
  Fs->cmp_keep=FALSE;
  Free(regs);
  R3NotesDel(notes);
  Free(out);
  Free(bin);
  LBtr(&Fs->task_flags,TASKf_PENDING_BREAK);	//It was for the program
  if (locked) BreakUnlock;
  return res;
}
public I64 R3Shell(U8 *lines=NULL)
{//A command line in ring 3, until "exit". With lines: runs those, one after another
  R3DirMk("~/Ring3");
  R3DirMk("~/Ring3/Files");
  R3DirMk("~/Ring3/Files/CommandLine");	//Where it may write
  return R3App("::/System/Ring3/ShellLoop.HC",TRUE,lines);
}

public Bool R3RunFile(U8 *name)
{//A person's own program, from F5 or Files: in ring 3, in this window. TRUE: it can't work there, and the person
//wants it to run with full rights. Then whoever called starts it that way
  I64 *on=FMKernelFun("r3_cpus"),res;
  Bool ran=FALSE,bad=FALSE;
  U8 *what;
  try
    Free(FileRead(name));
  catch
    if (Fs->except_ch=='Compress') {//It has said which. With full rights it is damaged too
      Fs->catch_except=TRUE;
      bad=TRUE;
    }
  if (bad) return FALSE;
  if (!on || !*on) "$$RED$$Programs can't run behind walls since this start of the computer.$$FG$$\n";
  else {
    res=R3App(name,,,,,&ran);
    if (ran && res!=R3_NOT_THERE) return FALSE;
    if (ran) "It needs something that programs behind walls don't have.\n";
    else "It can't run behind walls as it is: see above. If that is a mistake in the program, correct it there.\n";
  }
  if (ProgWalled(name)) return FALSE;	//A game, or written by a program: never
  what=MStrPrint("Run %s",name);
  ran=FullRightsAsk(what);
  Free(what);
  return ran;
}

public Bool R3Terminal()
{//The usual command line: in ring 3, until its window closes. TermStart (Adam/DolDoc/DocTerm.HC) calls it in a
//new window. FALSE: ring 3 isn't running. TRUE: it can't start now, and the person chose full rights
  I64 *on=FMKernelFun("r3_cpus");
  F64 t0;
  if (!on || !*on) return FALSE;
  while (TRUE) {
    t0=tS;
    if (!R3Shell) Exit;	//"exit"
    if (tS-t0<2) {
      if (FullRightsAsk("The usual command line can't start here. One with full rights")) return TRUE;
      Exit;
    }
    "$$RED$$The command line ended. Here is a new one: what you made in the old one is gone.$$FG$$\n";
  }
}
;

#include "::/System/Ring3/Macro"
