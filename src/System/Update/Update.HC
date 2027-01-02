#help_index "Settings;Install"
//Update.HC - fetch a new version, build it beside the one that runs, and try it.
//
//  UpdInstall;		//Fetch, check, fill the other system, ask for one try
//  UpdGoBack;		//The next start takes the version before this one
//
//HOW IT STAYS SAFE (docs/UPDATE-SWAP.md): C has room for two systems. The one that runs is never
//changed. Every file is checked against a list, and the list is signed with a key that isn't in
//CalicOS. Only when everything is on the disk and was read back does the record ask for a try.
//
//LITTLE MEMORY: files go to the disk in pieces of 64 KB. The HP has 37 MB free.

#define UPD_CHUNK	0x10000
#define UPD_LIST_MAX	0x200000
#define UPD_ADDR_FILE	"::/etc/Update.TXT"	//"192.0.2.10 8770": where to look. None is built in
#define UPD_NET_FILE	"::/Logs/UpdateNet.TXT"	//The network worked before: SlotWatch looks again

//The public half of the development key. The other half is secret.
U8 upd_key[32]={
  0x4D,0x3E,0x45,0xBE,0x8D,0xD6,0x0E,0x40,0x49,0x60,0xC1,0x19,0xF6,0x14,0x64,0x6B,
  0x6C,0x85,0xC6,0xFD,0x84,0xA1,0xDB,0xAE,0xA9,0x07,0xF8,0xF3,0x78,0x59,0xE0,0xC1};

class CUpdRow
{
  CUpdRow *next;
  U8	path[160],sha[32];
  I64	size;
};

class CUpdIn
{//An answer from the server
  I64	c,at,len,left;
  U8	*buf;
};

class CUpd
{
  CUpdRow *rows;
  I64	num,bytes,done,pct,fetched,copied,kept;
  U8	host[32],version[16],date[16],id[32],err[128],dir[16];
  I64	port,target;		//1 A, 2 B
  U8	*chunk;
  Bool	busy;
};
CUpd upd;
MemSet(&upd,0,sizeof(CUpd));

I64 UpdFun(U8 *name)
{//The build's first stage runs on an older kernel without these functions.
  CHashExport *e=HashFind(name,Fs->hash_table,HTT_EXPORT_SYS_SYM);
  if (e) return e->val;
  return 0;
}

U0 UpdForget(U8 l)
{//What is read from this drive next comes from the disk, not from memory. DskChg only does that
//for removable disks, and changes the current drive.
  DskCacheInvalidate(Let2Drv(l));
}

Bool UpdFail(U8 *fmt,...)
{
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  if (!*upd.err) {
    st[MinI64(StrLen(st),127)]=0;
    StrCpy(upd.err,st);
  }
  Free(st);
  return FALSE;
}

//================================ The server

U0 UpdAddr()
{
  U8 *b,*s,st[32];
  I64 n=0,port=8770;
  *upd.host=0;
  upd.port=port;
  if (!FileFind(UPD_ADDR_FILE) || !(b=FileRead(UPD_ADDR_FILE))) return;
  s=b;
  while (n<31 && ('0'<=*s<='9' || *s=='.')) st[n++]=*s++;
  st[n]=0;
  if (*s==' ') {
    while (*s==' ') s++;
    port=0;
    while ('0'<=*s<='9' && port<=0xFFFF) port=port*10+*s++-'0';
  }
  while (*s==' ' || *s=='\r' || *s=='\n') s++;
  if (n && !*s && 1<=port<=0xFFFF) {	//All of it must make sense, or none counts
    StrCpy(upd.host,st);
    upd.port=port;
  }
  Free(b);
}

U0 UpdClose(CUpdIn *in)
{
  if (in->c>=0) TCPClose(in->c);
  in->c=-1;
  Free(in->buf);
  in->buf=NULL;
}

Bool UpdOpen(CUpdIn *in,U8 *path)
{//Ask for a file. The answer's length must be known.
  U8 *ask,*s,*e;
  I64 n;
  MemSet(in,0,sizeof(CUpdIn));
  in->left=-1;
  in->c=-1;
  if (!*upd.host)
    return UpdFail("No update server is set. Its address belongs in %s.",UPD_ADDR_FILE);
  if ((in->c=TCPConnect(upd.host,upd.port))<0)
    return UpdFail("%s:%d: %s",upd.host,upd.port,TCPError);
  in->buf=CAlloc(4097);
  ask=MStrPrint("GET /%s HTTP/1.0\r\nHost: %s\r\nConnection: close\r\n\r\n",path,upd.host);
  e=NULL;
  try {
    TCPSend(in->c,ask,StrLen(ask));
    while (!e && in->len<4096 && (n=TCPRecv(in->c,in->buf+in->len,4096-in->len))>0) {
      in->len+=n;
      in->buf[in->len]=0;
      e=StrMatch("\r\n\r\n",in->buf);
    }
  } catch			//Ctrl-Alt-C. It goes on to whoever called us
    UpdClose(in);
  Free(ask);
  if (e && in->len>12 && !StrNCmp(in->buf+8," 200 ",5)) {
    *e=0;
    if (s=StrIMatch("\nContent-Length:",in->buf)) {
      s+=16;
      while (*s==' ') s++;
      if ('0'<=*s<='9') in->left=Str2I64(s);
    }
    in->at=e+4-in->buf;
  }
  if (in->left>=0) return TRUE;
  UpdClose(in);
  return UpdFail("The server doesn't have %s.",path);
}

Bool UpdTake(CUpdIn *in,U8 *dst,I64 n)
{//Exactly n bytes.
  I64 k;
  if (n>in->left) return FALSE;
  in->left-=n;
  while (n>0) {
    if (in->at<in->len) {
      k=MinI64(n,in->len-in->at);
      MemCpy(dst,in->buf+in->at,k);
      in->at+=k;
    } else {
      k=TCPRecv(in->c,dst,n);
      if (k<=0) return UpdFail("The connection broke off.");
    }
    dst+=k;
    n-=k;
  }
  return TRUE;
}

U8 *UpdFetch(U8 *path,I64 most,I64 *_size)
{//A small file in memory, with a 0 after it.
  CUpdIn in;
  U8 *b;
  if (!UpdOpen(&in,path)) return NULL;
  *_size=in.left;
  if (in.left>most) {
    UpdClose(&in);
    UpdFail("%s is too big.",path);
    return NULL;
  }
  b=CAlloc(in.left+1);
  try {
    if (!UpdTake(&in,b,in.left)) {
      Free(b);
      b=NULL;
    }
  } catch			//As in UpdOpen()
    UpdClose(&in);
  UpdClose(&in);
  return b;
}

//================================ The list

Bool UpdLit(U8 **_s,U8 *lit)
{//The list is always written in exactly one way, so anything else is an error.
  I64 n=StrLen(lit);
  if (StrNCmp(*_s,lit,n)) return FALSE;
  *_s=*_s+n;
  return TRUE;
}

Bool UpdStr(U8 **_s,U8 *dst,I64 size)
{//A string in quotes. Longer ones are cut if they are only text: dst NULL.
  U8 *s=*_s;
  I64 n=0;
  if (*s++!='"') return FALSE;
  while (*s && *s!='"') {
    if (*s=='\\') {
      if (dst) return FALSE;	//Not in a path, version or hash
      s++;
      if (!*s) return FALSE;
    }
    if (dst) {
      if (n>=size-1) return FALSE;
      dst[n++]=*s;
    }
    s++;
  }
  if (*s!='"') return FALSE;
  if (dst) dst[n]=0;
  *_s=s+1;
  return TRUE;
}

Bool UpdHex(U8 *st,U8 *dst)
{
  I64 i,k,v;
  if (StrLen(st)!=64) return FALSE;
  for (i=0;i<64;i++) {
    k=st[i];
    if ('0'<=k<='9') v=k-'0';
    else if ('a'<=k<='f') v=k-'a'+10;
    else return FALSE;
    if (i&1) dst[i>>1]=dst[i>>1]<<4|v;
    else dst[i>>1]=v;
  }
  return TRUE;
}

Bool UpdRootFile(U8 *path)
{//Start-up files in C's root folder. Both systems share them.
  U8 st[160];
  I64 n=StrLen(path);
  if (n>150) return FALSE;
  StrCpy(st,path);
  if (n>2 && !StrCmp(st+n-2,".Z")) st[n-2]=0;
  return !StrCmp(st,"HomeKeyPlugIns.HC") || !StrCmp(st,"HomeLocalize.HC") ||
	!StrCmp(st,"HomeSys.HC") || !StrCmp(st,"HomeWrappers.HC") || !StrCmp(st,"MakeHome.HC") ||
	!StrCmp(st,"Once.HC") || !StrCmp(st,"StartOS.HC") || !StrCmp(st,"mach_kernel");
}

Bool UpdSharedPath(U8 *path)
{
  return !StrNCmp(path,"Programs/",9) || !StrNCmp(path,"Games/",6) || !StrNCmp(path,"Tools/",6);
}

Bool UpdPathOk(U8 *path)
{//Only places that belong to the system, and no way out of them.
  U8 *s=path,prev='/';
  while (*s) {
    if (!('a'<=*s<='z' || 'A'<=*s<='Z' || '0'<=*s<='9' || *s=='_' || *s=='.' || *s==' ' ||
	  *s=='-' || *s=='/')) return FALSE;
    if (prev=='/' && (*s=='.' || *s==' ' || *s=='-' || *s=='/')) return FALSE;
    if (*s=='/' && (prev=='.' || prev==' ')) return FALSE;
    prev=*s++;
  }
  if (prev=='/' || prev=='.' || prev==' ') return FALSE;
  return !StrNCmp(path,"System/",7) || UpdSharedPath(path) ||
	!StrCmp(path,"Kernel.BIN.C") || UpdRootFile(path);
}

U0 UpdRowsFree()
{
  CUpdRow *r=upd.rows,*r1;
  while (r) {
    r1=r->next;
    Free(r);
    r=r1;
  }
  upd.rows=NULL;
  upd.num=upd.bytes=0;
}

Bool UpdRead(U8 *s)
{//The list, after its signature was found good.
  CUpdRow *r,*last=NULL;
  U8 st[80];
  Bool more=TRUE,kernel=FALSE,cmp=FALSE;
  if (!UpdLit(&s,"{\"base\":null,\"date\":") || !UpdStr(&s,upd.date,16) ||
	!UpdLit(&s,",\"files\":{")) return FALSE;
  while (more) {
    r=CAlloc(sizeof(CUpdRow));
    if (last) last->next=r;
    else upd.rows=r;
    last=r;
    if (!UpdStr(&s,r->path,160) || !UpdPathOk(r->path) || !UpdLit(&s,":{\"change\":") ||
	  !UpdStr(&s,NULL,0) || !UpdLit(&s,",\"part\":") || !UpdStr(&s,NULL,0) ||
	  !UpdLit(&s,",\"send\":true,\"sha256\":") || !UpdStr(&s,st,80) ||
	  !UpdHex(st,r->sha) || !UpdLit(&s,",\"size\":") || !('0'<=*s<='9')) return FALSE;
    while ('0'<=*s<='9') {
      r->size=r->size*10+*s++-'0';
      if (r->size>0x4000000) return FALSE;
    }
    if (!UpdLit(&s,",\"what\":") || !UpdStr(&s,NULL,0) || !UpdLit(&s,"}")) return FALSE;
    if (!StrCmp(r->path,"Kernel.BIN.C")) kernel=TRUE;
    if (!StrCmp(r->path,"System/Compiler/Compiler.BIN.Z")) cmp=TRUE;
    upd.num++;
    upd.bytes+=r->size;
    more=UpdLit(&s,",");
  }
  return UpdLit(&s,"},\"format\":\"CalicOS-1\",\"removed\":{},\"scope\":\"system\","
	"\"track\":\"development\",\"version\":") && UpdStr(&s,upd.version,16) &&
	UpdLit(&s,"}\n") && !*s && kernel && cmp;
}

I64 UpdVer(U8 *st)
{//"1.2.3" as one number that can be compared
  I64 res=0,n=0,k=0;
  while (*st) {
    if (*st=='.') {
      res=res*1000000+n;
      n=0;
      k++;
    } else if ('0'<=*st<='9' && n<100000) n=n*10+*st-'0';
    else return -1;
    st++;
  }
  if (k!=2) return -1;
  return res*1000000+n;
}

I64 UpdBuildId(U8 *rec,I64 slot)
{
  if (slot==2) return rec+44;
  return rec+28;
}

Bool UpdHas(U8 *id)
{//Is there a complete system with this ID? All zero means no.
  I64 i;
  for (i=0;i<16;i++)
    if (id[i]) return TRUE;
  return FALSE;
}

Bool UpdLook()
{//Fetch the list and check its signature.
  U8 *b,*sig,sha[32];
  I64 n,k;
  Bool ok;
  UpdRowsFree;
  UpdAddr;
  if (!(b=UpdFetch("manifest.json",UPD_LIST_MAX,&n))) return FALSE;
  if (!(sig=UpdFetch("manifest.sig",64,&k))) {
    Free(b);
    return FALSE;
  }
  ok=k==64 && Ed25519Verify(sig,b,n,upd_key);
  Free(sig);
  if (!ok) UpdFail("The list isn't signed with our key. Nothing was changed.");
  else if (StrLen(b)!=n || !UpdRead(b)) ok=UpdFail("The list makes no sense. Nothing was changed.");
  if (ok) {
    Sha256(b,n,sha);
    MemCpy(upd.id,sha,16);
    if (UpdVer(upd.version)<0) ok=UpdFail("The version makes no sense.");
    else if (UpdVer(upd.version)<UpdVer(SetAboutVer))
      ok=UpdFail("The server has version %s, older than this one.",upd.version);
  }
  Free(b);
  if (!ok) UpdRowsFree;
  return ok;
}

//================================ Files

Bool UpdSame(U8 *name,CUpdRow *r)
{//Is this file on the disk, byte for byte?
  CFile *f;
  CSha256 c;
  U8 sha[32];
  I64 left=r->size,k;
  Bool ok=TRUE;
  CDirEntry de;
  if (!FileFind(name,&de,FUF_JUST_FILES)) return FALSE;
  Free(de.full_name);
  if (de.size!=r->size || !(f=FOpen(name,"r"))) return FALSE;
  Sha256Init(&c);
  while (ok && left>0) {
    k=MinI64(left,UPD_CHUNK);
    ok=FBlkRead(f,upd.chunk,,(k+BLK_SIZE-1)>>BLK_SIZE_BITS);
    Sha256Upd(&c,upd.chunk,k);
    left-=k;
    Yield;
  }
  FClose(f);
  Sha256Fin(&c,sha);
  return ok && !MemCmp(sha,r->sha,32);
}

U0 UpdDirs(U8 *name)
{//Make the folders a file needs.
  U8 *st=StrNew(name),*s=st+3;
  while (*s) {
    if (*s=='/') {
      *s=0;
      if (!FileFind(st,,FUF_JUST_DIRS)) DirMk(st);
      *s='/';
    }
    s++;
  }
  Free(st);
}

U8 *UpdUrl(U8 *path)
{//A space can't be in a web address.
  U8 *res=CAlloc(7+3*StrLen(path)),*d=res+6;
  StrCpy(res,"files/");
  while (*path) {
    if (*path==' ') {
      *d++='%';
      *d++='2';
      *d++='0';
    } else
      *d++=*path;
    path++;
  }
  return res;
}

Bool UpdPut(U8 *from,U8 *to,CUpdRow *r)
{//Write "to", from another file here or, with from NULL, from the server. Checked on the way.
  CUpdIn in;
  CFile *f=NULL,*g=NULL;
  U0 (*discard)(CFile *file);
  CSha256 c;
  U8 sha[32],*path;
  I64 left=r->size,k,blks;
  Bool ok=TRUE;
  discard=UpdFun("FDiscard");
  if (!discard) return UpdFail("This kernel cannot safely replace files.");
  if (from) {
    if (!(g=FOpen(from,"r"))) return FALSE;
  } else {
    path=UpdUrl(r->path);
    ok=UpdOpen(&in,path);
    Free(path);
    if (!ok) return FALSE;
    if (in.left!=r->size) {
      UpdClose(&in);
      return UpdFail("%s has another size than in the list.",r->path);
    }
  }
  UpdDirs(to);
  //Only publish a complete, verified transfer. A zero count disables safe preallocation.
  try {
    if (left && !(f=FOpen(to,"ws",(left+BLK_SIZE-1)>>BLK_SIZE_BITS))) ok=UpdFail("%s can't be written.",to);
    Sha256Init(&c);
    while (ok && left>0) {
      k=MinI64(left,UPD_CHUNK);
      blks=(k+BLK_SIZE-1)>>BLK_SIZE_BITS;
      MemSet(upd.chunk+(blks-1)*BLK_SIZE,0,BLK_SIZE);
      if (from) ok=FBlkRead(g,upd.chunk,,blks);
      else ok=UpdTake(&in,upd.chunk,k);
      Sha256Upd(&c,upd.chunk,k);
      if (ok && !FBlkWrite(f,upd.chunk,,blks)) ok=UpdFail("%s can't be written.",to);
      left-=k;
    }
    Sha256Fin(&c,sha);
    if (ok && MemCmp(sha,r->sha,32)) ok=UpdFail("%s isn't what the list says.",r->path);
    if (ok && !r->size) ok=ToBool(FileWrite(to,upd.chunk,0));
  } catch {
    Fs->catch_except=TRUE;
    ok=FALSE;
  }
  if (from) FClose(g);
  else UpdClose(&in);
  if (f) {
    if (ok) {
      f->de.size=r->size;
      FClose(f);
    } else
      (*discard)(f);
  }
  return ok;
}

U8 *UpdName(CUpdRow *r)
{//Where it goes in the new system. NULL: not one of the system folder's files.
  if (StrNCmp(r->path,"System/",7)) return NULL;
  return MStrPrint("%s/%s",upd.dir,r->path+7);
}

U0 UpdStep(I64 n)
{//How far, every 5 percent
  I64 pct;
  upd.done+=n;
  pct=upd.done*20/MaxI64(upd.bytes,1)*5;
  if (pct>upd.pct && pct<=100) {
    upd.pct=pct;
    "%d%% ",pct;
  }
}

Bool UpdFill()
{//Every file of the new system folder. What is already right stays, so a second try is quick.
  CUpdRow *r=upd.rows;
  U8 *to,*from;
  Bool ok=TRUE;
  while (r && ok) {
    if (to=UpdName(r)) {
      from=MStrPrint("C:/%s",r->path);	//The same file in the system that runs
      if (UpdSame(to,r)) upd.kept++;
      else if (UpdSame(from,r) && UpdPut(from,to,r)) upd.copied++;
      else if (ok=UpdPut(NULL,to,r)) upd.fetched++;
      Free(from);
      Free(to);
    }
    UpdStep(r->size);
    r=r->next;
  }
  return ok;
}

I64 UpdPruneList(CDirEntry *e)
{//Delete what the new version doesn't have. Only ever inside the folder that isn't running.
  CUpdRow *r;
  I64 res=0,n=StrLen(upd.dir)+1;
  U8 *st;
  Bool found;
  while (e) {
    if (e->attr&RS_ATTR_DIR) {
      if (e->sub) res+=UpdPruneList(e->sub);
    } else if (!StrNICmp(e->full_name,upd.dir,n-1) && e->full_name[n-1]=='/') {
      found=FALSE;
      st=MStrPrint("System/%s",e->full_name+n);
      //A Mac starts from System/Library/CoreServices/boot.efi. It is in no list
      if (!StrNICmp(st,"System/Library/",15)) found=TRUE;
      if (!StrNICmp(st,"System/Logs/",12)) found=TRUE;	//Logs stay
      r=upd.rows;
      while (r && !found) {
	found=!StrICmp(r->path,st);
	r=r->next;
      }
      Free(st);
      if (!found) res+=Del(e->full_name);
    }
    e=e->next;
  }
  return res;
}

U0 UpdPrune()
{
  U8 *st=MStrPrint("%s/*",upd.dir);
  CDirEntry *e=FilesFind(st,FUF_RECURSE);
  UpdPruneList(e);
  DirTreeDel(e);
  Free(st);
}

Bool UpdVerify()
{//Read it all back from the disk, not from memory.
  CUpdRow *r=upd.rows;
  U8 *to;
  Bool ok=TRUE;
  UpdForget('C');
  while (r && ok) {
    if (to=UpdName(r)) {
      if (!UpdSame(to,r)) ok=UpdFail("%s is wrong on the disk.",to);
      Free(to);
    }
    r=r->next;
  }
  return ok;
}

CUpdRow *UpdRow(U8 *path)
{
  CUpdRow *r=upd.rows;
  while (r && StrCmp(r->path,path)) r=r->next;
  return r;
}

#include "::/System/Boot/BootPath"

Bool UpdKernelPut(U8 l,U8 *b,I64 size)
{
  U8 name[32],*c,*leaf="Kernel.BIN.C";
  I64 size2=0;
  Bool ok;
  if (upd.target==2) leaf="KernelB.BIN.C";
  BootFilePath(name,l,leaf);
  ok=FileWrite(name,b,size)!=0;
  UpdForget(l);
  c=BootRead(name,&size2);
  if (!c || size2!=size || MemCmp(b,c,size)) ok=FALSE;
  Free(c);
  return ok;
}

Bool UpdKernel()
{//The kernel goes to C and to the loader's volume, marked for the kind of disk we run from.
  CUpdRow *r=UpdRow("Kernel.BIN.C");
  U8 *b,sha[32],l,(*mount)(),*tag=UpdFun("boot_dev_tag");
  U0 (*done)(U8 l);
  I64 size,i,n=0;
  Bool ok;
  mount=UpdFun("SlotEfiMount");
  done=UpdFun("SlotEfiDone");
  if (!tag || !(b=UpdFetch("files/Kernel.BIN.C",0x400000,&size))) return FALSE;
  Sha256(b,size,sha);
  ok=size==r->size && !MemCmp(sha,r->sha,32);
  if (!ok) UpdFail("The kernel isn't what the list says.");
  for (i=0;i<=size-16;i++)
    //In two pieces: installers change the whole mark wherever they see it, also in this file
    if (b[i]=='C' && !MemCmp(b+i,"CALICOS-DEV-",12) && !MemCmp(b+i+12,"USB!",4)) {
      MemCpy(b+i,tag,16);
      n++;
    }
  if (ok && !n) ok=UpdFail("The kernel has no place for the disk's mark.");
  if (ok && !UpdKernelPut('C',b,size)) ok=UpdFail("The kernel can't be written on C.");
  if (ok) {
    if (!(l=(*mount)())) ok=UpdFail("The loader's partition wasn't found.");
    else {
      try {
	if (l!='C' && !UpdKernelPut(l,b,size))
	  ok=UpdFail("The kernel can't be written on the loader's partition.");
      } catch {
	Fs->catch_except=TRUE;
	ok=UpdFail("The loader's partition gave an error.");
      }
      (*done)(l);
    }
  }
  Free(b);
  return ok;
}

Bool UpdShared()
{//Programs, games and tools are the same for both systems. Each new one is complete in Temp first.
  CUpdRow *r=upd.rows;
  U8 *to;
  Bool ok=TRUE;
  while (r && ok) {
    if (UpdSharedPath(r->path)) {
      to=MStrPrint("C:/%s",r->path);
      if (UpdSame(to,r)) upd.kept++;
      else {
	ok=UpdPut(NULL,"C:/Temp/Update.NEW",r);
	if (ok) ok=UpdPut("C:/Temp/Update.NEW",to,r);	//Not with &&: as a value, both sides run
	upd.fetched++;
      }
      Free(to);
    }
    r=r->next;
  }
  if (FileFind("C:/Temp/Update.NEW")) Del("C:/Temp/Update.NEW");
  return ok;
}

Bool UpdRootsSame()
{//Files both systems start with. A new one could stop the old system, so that isn't done yet.
  CUpdRow *r=upd.rows;
  U8 *st;
  Bool ok=TRUE;
  while (r && ok) {
    if (UpdRootFile(r->path)) {
      st=MStrPrint("C:/%s",r->path);
      if (!UpdSame(st,r)) ok=UpdFail("%s is new, and both systems use it. Install from a stick.",st);
      Free(st);
    }
    r=r->next;
  }
  return ok;
}

//================================ Update and Go back

Bool UpdLayoutOk()
{//Before even initializing or retiring a slot, check both destinations.
  U8 path[32],l,(*mount)();
  U0 (*done)(U8 l);
  Bool marked;
  mount=UpdFun("SlotEfiMount");
  done=UpdFun("SlotEfiDone");
  if (!mount || !done || !(l=(*mount)()))
    return UpdFail("The loader's partition wasn't found.");
  try {
    marked=BootFilePath(path,'C',"Kernel.BIN.C");
    if (!marked && l!='C') marked=BootFilePath(path,l,"Kernel.BIN.C");
  } catch {
    (*done)(l);
    throw;
  }
  (*done)(l);
  if (marked) return UpdFail("Install a loader that understands Boot layout 1 first.");
  return TRUE;
}

I64 UpdRecord(U8 *rec,I64 *_active)
{//What the disk says. Returns SlotInfo's answer. _active 0: updates aren't possible here.
  I64 (*info)(U8 *rec),(*flags)(),which;
  Bool (*loader)();
  *_active=0;
  info=UpdFun("SlotInfo");
  loader=UpdFun("SlotLoaderOk");
  flags=UpdFun("SlotFlags");
  if (!info || !loader || !flags) {
    UpdFail("This kernel is too old for updates.");
    return -1;
  }
  which=(*info)(rec);
  if (!(*loader)()) UpdFail("This computer's loader is too old for updates, or it started with BIOS.");
  else if (!((*flags)()&BOOTm_LAYOUT) && !UpdLayoutOk) return -1;
  else if (which<0) UpdFail("The record of the two systems can't be read, or this disk has no room for one.");
  else if (which==3) UpdFail("The record of the two systems is damaged.");
  else {
    *_active=1;
    if ((*flags)()&8) *_active=2;
  }
  return which;
}

Bool UpdGo()
{
  Bool (*act)(I64 action,I64 slot,U8 *id),(*flush)();
  U8 rec[512],id[16],*other;
  I64 which,active;
  act=UpdFun("SlotDo");
  flush=UpdFun("SlotFlush");
  which=UpdRecord(rec,&active);
  if (!active) return FALSE;
  if (which!=2 && rec[22]==1)
    return UpdFail("A new version waits for its try at the next start. If you restarted already, cancel it in Control Panel > Updates.");
  if (which!=2 && (rec[22] || rec[20]!=active))
    return UpdFail("Another try isn't finished. Restart, wait three minutes, then try again.");
  if (*upd.host) "Looking for a new version on %s...\n",upd.host;
  if (!UpdLook) return FALSE;
  if (which!=2 && !MemCmp(UpdBuildId(rec,active),upd.id,16)) {
    "You have the newest version, %s of %s.\n",upd.version,upd.date;
    return FALSE;
  }
  "Version %s of %s: %d files, %d MB.\n",upd.version,upd.date,upd.num,upd.bytes>>20;
  if (!UpdRootsSame) return FALSE;
  upd.target=3-active;
  if (upd.target==2) StrCpy(upd.dir,"C:/SystemB");
  else StrCpy(upd.dir,"C:/SystemA");	//Always the real folder System
  //From here on the other system isn't whole, so the record must not offer it any more.
  if (which==2) {
    MemSet(id,0,16);
    other=SetAboutRev;
    MemCpy(id,other,MinI64(StrLen(other),16));
    if (!(*act)(1,1,id)) return UpdFail("The record can't be written.");
  } else {
    other=UpdBuildId(rec,upd.target);
    if (UpdHas(other))
      if (!(*act)(7,0,NULL)) return UpdFail("The record can't be written.");
  }
  "Building it beside the one that runs: ";
  if (!UpdFill) return FALSE;
  UpdPrune;
  if (!UpdKernel || !UpdShared) return FALSE;
  "\nReading it back...\n";
  if (!(*flush)() || !UpdVerify)
    return UpdFail("The disk can't save it.");
  FileWrite(UPD_NET_FILE,"The network worked before the update\n",37);
  if (!(*flush)() || !(*act)(2,upd.target,upd.id))
    return UpdFail("The record can't be written.");
  "%d files fetched, %d copied, %d already there.\n",upd.fetched,upd.copied,upd.kept;
  return TRUE;
}

public Bool UpdInstall()
{//TRUE: the new version is ready and will be tried at the next start.
  I64 rule=-1;
  U8 *st;
  Bool ok=FALSE;
  if (upd.busy) {
    "An update is already running.\n";
    return FALSE;
  }
  upd.busy=TRUE;
  *upd.err=0;
  upd.done=upd.pct=upd.fetched=upd.copied=upd.kept=0;
  upd.chunk=MAlloc(UPD_CHUNK);
  UpdAddr;
  if (fw.rule_num<FW_RULE_NUM) {//Only this address and port, and only while we fetch
    st=MStrPrint("allow tcp %s %d Update",upd.host,upd.port);
    if (FwParseLine(st,&fw_rules[fw.rule_num])) rule=fw.rule_num++;
    Free(st);
  }
  try
    ok=UpdGo;
  catch {
    UpdFail("Error %c while updating, at %P %P %P.",Fs->except_ch,Fs->except_callers[1],
	  Fs->except_callers[2],Fs->except_callers[3]);
    Fs->catch_except=TRUE;
    ok=FALSE;
  }
  if (rule>=0 && rule==fw.rule_num-1) fw.rule_num--;
  UpdRowsFree;
  Free(upd.chunk);
  upd.busy=FALSE;
  if (*upd.err) {
    "\n%s\n",upd.err;
    LogPut(LP_UPDATE,LL_WARNING,"%s",upd.err);
  } else if (ok)
    LogPut(LP_UPDATE,LL_NOTE,"Version %s is ready to be tried",upd.version);
  return ok;
}

public Bool UpdGoBack()
{//The next start takes the version from before. The one that runs stays, to return to.
  Bool (*act)(I64 action,I64 slot,U8 *id);
  U8 rec[512];
  I64 active;
  if (upd.busy) return FALSE;
  *upd.err=0;
  UpdRecord(rec,&active);
  act=UpdFun("SlotDo");
  if (active && act && (*act)(6,0,NULL)) {
    LogPut(LP_UPDATE,LL_NOTE,"The next start takes the version before");
    return TRUE;
  }
  return FALSE;
}

public Bool UpdCancel()
{//Take back a try that waits for the next start, also when the loader can't begin it. The system
//that runs stays, and an update is possible again.
  Bool (*act)(I64 action,I64 slot,U8 *id);
  U8 rec[512];
  I64 active,which;
  if (upd.busy) return FALSE;
  *upd.err=0;
  which=UpdRecord(rec,&active);
  act=UpdFun("SlotDo");
  if (active && which!=2 && rec[22]==1 && act && (*act)(8,0,NULL)) {
    if (FileFind(UPD_NET_FILE)) Del(UPD_NET_FILE);
    SysLog("Update: the try of the new version was cancelled\n");
    return TRUE;
  }
  return FALSE;
}

//================================ Settings > Updates

U0 UpdPic(CDC *dc,I64 x,I64 y,I64)
{//An arrow down into a tray
  dc->color=LTGREEN;
  GrRect(dc,x+27,y+6,10,20);
  GrLine(dc,x+18,y+26,x+46,y+26);
  GrLine(dc,x+18,y+26,x+32,y+40);
  GrLine(dc,x+46,y+26,x+32,y+40);
  GrFloodFill(dc,x+32,y+30);
  dc->color=WHITE;
  GrRect(dc,x+10,y+44,44,4);
  GrRect(dc,x+10,y+34,4,10);
  GrRect(dc,x+50,y+34,4,10);
}

U0 UpdRunWin()
{//In a window of its own
  if (UpdInstall) {
    "\nThe new version is tried at the next start. If it doesn't work, this one comes back.\n"
	  "Restart now";
    if (YorN) ShutDown(SD_RESTART|SDF_PERSON,0,"the updater");
  } else
    View;
}

U0 UpdOpenWin(I64)
{
  CDoc *doc;
  I64 choice,which,active;
  U8 rec[512],*other;
  do {
    *upd.err=0;
    UpdAddr;
    which=UpdRecord(rec,&active);
    doc=SetMenu("Updates","CalicOS V%s, build %s\n\n%s\n",SetAboutVer,SetAboutRev,upd.err);
    other=0;
    if (active) {
      DocPrint(doc,"$$MU,\"Update now\",LE=1$$\n");
      if (which!=2 && !rec[22]) other=UpdBuildId(rec,3-active);
      if (other && UpdHas(other))
	DocPrint(doc,"$$MU,\"Go back to the version before\",LE=2$$\n");
      if (which!=2 && rec[22]==1)
	DocPrint(doc,"$$MU,\"Cancel the try of the new version\",LE=3$$\n\n"
	      "A new version waits for its try at the next start. If you have restarted\n"
	      "since then and still see this, the try can't begin. Then cancel it.\n");
      if (which!=2 && rec[22]==2)
	DocPrint(doc,"This version is being tried. It reports in after two minutes.\n");
    }
    choice=SetMenuRun(doc);
    switch (choice) {
      case 1:
	PopUpPrint("WinTallNew;WinTitle(\"Update\");UpdRunWin;");
	break;
      case 2:
	if (PopUpCancelOk("Restart with the version before this one?")) {
	  if (UpdGoBack) {
	    ShutDown(SD_RESTART|SDF_PERSON,0,"the updater (back to the version before)");
	    //Back here: the restart was cancelled. The choice of the version stays
	    PopUpOk("Not restarted. The version before this one starts at the next restart.");
	  } else
	    PopUpOk("That didn't work. Nothing was changed.");
	}
	break;
      case 3:
	if (PopUpCancelOk("Cancel the try of the new version? This version stays."))
	  if (UpdCancel) PopUpOk("Cancelled. This version stays, and you can update again.");
	  else PopUpOk("That didn't work. Nothing was changed.");
	break;
    }
  } while (choice);
}

SettingAdd("Updates","New versions, and going back",&UpdPic,&UpdOpenWin);
