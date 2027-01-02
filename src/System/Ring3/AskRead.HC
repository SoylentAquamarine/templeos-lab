//AskRead.HC - a person's own program looks for a file outside its folder, and there is one. Its source doesn't
//say that it needs the folder (that is #needs read, in Allow.HC), so the system asks when it happens. A yes is
//for reading the files right in that one folder, not those in the folders inside it, until the program ends.
//Only for a person's own programs (w->own). One in C:/Programs that didn't come with the system is one too.
#define R3_DIRS_MAX	16	//So many folders in one run

class CR3Dir
{
  CR3Dir *next;
  U8	*path;		//C:/Home, without a / at its end. A whole drive: C:/
  Bool	okay;
};

Bool R3NeverName(U8 *s)
{//Keys and passwords, and the Recycle Bin, where deleted ones may be
  return !StrICmp(s,"etc") || !StrICmp(s,"ssh") || !StrNICmp(s,"Keys.",5) || !StrICmp(s,"RecycleBin");
}

Bool R3NeverThere(U8 *abs)
{//R3ShellAbs has refused etc, ssh and Keys in every part of it. What is left: not for programs either
  U8 *s=abs+3;
  if (!StrNICmp(s,"RecycleBin",10) && (!s[10] || s[10]=='/')) return TRUE;
  return !StrNICmp(s,"Home/Ring3",10) && (!s[10] || s[10]=='/');	//Other programs' files
}

U0 R3DirsDel(CR3Win *w)
{
  CR3Dir *d;
  while (d=w->dirs) {
    w->dirs=d->next;
    Free(d->path);
    Free(d);
  }
}

CR3Dir *R3DirFind(CR3Win *w,U8 *dir)
{//Was this one asked for?
  CR3Dir *d;
  for (d=w->dirs;d && StrICmp(d->path,dir);d=d->next);
  return d;
}

Bool R3AskTurn()
{//Wait until the person is in front of this window. FALSE: it has none, as over SSH. A question of another
//program is in front until it is answered, so this one comes after it
  if (Unattended("a folder to read")) return FALSE;
  while (TRUE) {
    if (!DocPut || !Bt(&Fs->display_flags,DISPLAYf_SHOW) && !WinFrameMinimised(Fs) && WTFind(Fs)<0) return FALSE;
    if (Fs==sys_focus_task && !WinTopKeys) return TRUE;
    Sleep(50);
  }
}

U0 R3PathShow(CDoc *doc,U8 *path)
{//A long one on several lines: its end must not be outside the window
  U8 *st=R3Exact(path),*s,part[61];
  for (s=st;*s;s+=StrLen(part)) {
    MemSet(part,0,61);
    MemCpy(part,s,MinI64(StrLen(s),60));
    DocPrint(doc," $$RED$$%Q$$FG$$\n",part);
  }
  Free(st);
}

Bool R3DirAsk(CR3Win *w,U8 *dir)
{
  CDoc *doc=DocNew;
  CCmpNote *n;
  DocPrint(doc,"\n");
  R3PathShow(doc,w->own);	//The whole path: many are called Run.HC
  DocPrint(doc," wants to read files in this folder:\n\n");
  R3PathShow(doc,dir);
  DocPrint(doc,"\n If you allow it, it can read every file right in this folder until\n it ends. It can't read the folders inside it, and it can't change\n anything there.\n");
  for (n=w->notes;n && !(n->type==1 && !StrCmp(n->name,"network"));n=n->next);
  if (n) DocPrint(doc,"\n It can also ask for the network, and could send away what it reads.\n");
  DocPrint(doc,"\n If you don't know why it needs them, don't allow it.\n\n");
  DocPrint(doc,"$$CM,2,1$$$$BT,\"Don't allow\",LE=0,RE=0$$$$CM,4,0$$$$BT,\"Allow\",LE=1,RE=1$$\n\n");
  return R3AskMenu(doc)==1;
}

Bool R3DirMay(CR3Win *w,U8 *dir)
{//May it read in here? Asks once for each folder in a run
  CR3Dir *d=R3DirFind(w,dir);
  Bool okay;
  if (d) return d->okay;
  if (w->noes>=R3_NOES_MAX || w->dirs_num>=R3_DIRS_MAX || !R3AskTurn) return FALSE;
  okay=R3DirAsk(w,dir);
  if (okay) w->held=TRUE;	//From now on it can't take in a source from elsewhere: Parts.HC
  else w->noes++;
  d=CAlloc(sizeof(CR3Dir));
  d->path=StrNew(dir);
  d->okay=okay;
  d->next=w->dirs;
  w->dirs=d;
  w->dirs_num++;
  return okay;
}

Bool R3OwnHas(CR3Win *w,I64 what,U8 *in,U8 *own,Bool whole)
{//Does its own folder have it? own: where R3FileName says it is. whole: in names a place on a disk
  U8 *leaf,*mine;
  if (StrCmp(own,w->files)) return FileFind(own,,FUF_Z_OR_NOT_Z);
  //Its own folder itself. But C:/Home and D:/ became that only because the front of a path is left out
  if (!whole || what!=R3F_LIST) return TRUE;
  if (leaf=StrLastOcc(in,"/")) leaf++;
  else leaf=in;
  mine=StrLastOcc(w->files,"/")+1;
  return !StrICmp(leaf,mine);
}

U8 *R3OutsideAt(CR3Win *w,I64 what,U8 *in,U8 *base)
{//in, seen from the folder base, if it is there and the person allows it. NULL if not. Free it
  CDirEntry de;
  U8 *abs=R3ShellAbs(w,StrNew(in),base),*dir=NULL,*up;
  CR3Dir *d;
  Bool there=FALSE,is_dir=FALSE;
  if (!abs) return NULL;
  try {
    if (!R3NeverThere(abs)) {
      if (StrLen(abs)==3) there=is_dir=what==R3F_LIST;	//A whole drive
      else {
	MemSet(&de,0,sizeof(CDirEntry));
	if (FileFind(abs,&de,FUF_Z_OR_NOT_Z)) {
	  Free(de.full_name);
	  is_dir=de.attr&RS_ATTR_DIR!=0;
	  there=!R3NeverName(de.name);	//As it is called on the disk
	}
      }
      if (what==R3F_READ && is_dir || what==R3F_LIST && !is_dir) there=FALSE;
    }
    if (there) {
      up=R3DirOf(abs);
      if (is_dir) {
	dir=StrNew(abs);
	if (what==R3F_FIND && (d=R3DirFind(w,up)) && d->okay) {//The list of the folder above shows it already
	  Free(dir);
	  dir=StrNew(up);
	}
      } else
	dir=StrNew(up);
      Free(up);
      there=R3DirMay(w,dir);
    }
  } catch {	//It goes on to R3HostSafe
    Free(dir);
    Free(abs);
  }
  Free(dir);
  if (there) return abs;
  Free(abs);
  return NULL;
}

U8 *R3Outside(CR3Proc *p,I64 what,I64 name,U8 *own)
{//Where a file is that isn't in the program's own folder, but where a program with full rights would find it:
//beside its source, or in the folder it was started in. NULL: nowhere, or the person doesn't want it. Then
//the program is told the same as if there were none. Free it
  CR3Win *w=p->win;
  U8 *in,*res=NULL,*base=NULL,*cur=NULL;
  Bool whole;
  if (!w->own || w->strange || what!=R3F_FIND && what!=R3F_READ && what!=R3F_LIST) return NULL;
  if (w->noes>=R3_NOES_MAX && !w->dirs_num || !(in=R3Copy(p,name,R3F_NAME_MAX))) return NULL;
  try {
    whole=*in=='~' || *in=='/' || *in && in[1]==':';
    if (!own || !R3OwnHas(w,what,in,own,whole)) {
      base=R3DirOf(w->own);
      if (!(res=R3OutsideAt(w,what,in,base)) && !whole && (cur=DirCur) && StrICmp(cur,base))
	res=R3OutsideAt(w,what,in,cur);
    }
  } catch {
    Free(base);
    Free(cur);
    Free(in);
  }
  Free(base);
  Free(cur);
  Free(in);
  return res;
}
;
