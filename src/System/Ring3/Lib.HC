//Lib.HC - what a Calico C program in ring 3 has: the usual functions, by asking the system.
//R3Make compiles it in front of every program. Only R3Sys reaches the kernel. The text, math and
//exception sources are the kernel's own, compiled into the program. A function that is declared but
//not here ends the program when it is called, with its name.
#include "::/System/Kernel/KernelA.HH"
#include "::/System/Kernel/KMathA"
#include "::/System/Kernel/KUtils"
#include "::/System/Compiler/CompilerA.HH"
#include "::/System/Ring3/LibSys"
#include "::/System/Kernel/KernelB.HH"
asm {
_MALLOC::
	JMP	I32 &R3MAlloc
_FREE::
	JMP	I32 &R3Free
_MSIZE::
_MSIZE2::
	JMP	I32 &R3MSize
_YIELD::
	JMP	I32 &R3Yield
}
#include "::/System/Kernel/StrAsm"
#include "::/System/Kernel/KHashA"
#include "::/System/Kernel/KernelC.HH"
import U8 *DocSave(CDoc *doc,I64 *_size=NULL);	//import: not here, ends the program when called
import U0 Msg(I64 msg_code,I64 arg1,I64 arg2,I64 flags=0);
import U0 ClassRep(U8 *_d,U8 *class_name=lastclass,
	I64 max_depth=2,Bool fun=FALSE,I64 offset=0);
//The kernel's variables that the sources below and programs use
F64 *pow10_I64;
U8 *rev_bits_table,*set_bits_table;
CDate local_time_offset;
Bool clock_utc,clock_summer;	//KDate.HC compiles with them. A program gets the time from the system: Now below
I64 clock_zone;
CTask *adam_task;
CMsStateGlbls ms;
CKbdStateGlbls kbd;
CCPU r3_cpu;	//Gs in a program: it sees one processor, number 0
CCntsGlbls cnts;
CTextGlbls text;
CTask *sys_winmgr_task,*sys_task_being_scrn_updated;
#include "::/System/Kernel/FontStd"
asm {
_R3_SYS::	//Linux's registers: number RAX, then RDI RSI RDX
	PUSH	RBP
	MOV	RBP,RSP
	PUSH	RSI
	PUSH	RDI
	PUSH	R11
	MOV	RAX,U64 SF_ARG1[RBP]
	MOV	RDI,U64 SF_ARG2[RBP]
	MOV	RSI,U64 SF_ARG3[RBP]
	MOV	RDX,U64 SF_ARG4[RBP]
	DU8	0x0F,0x05;
	POP	R11
	POP	RDI
	POP	RSI
	POP	RBP
	RET1	32
}
public _extern _R3_SYS I64 R3Sys(I64 num,I64 a=0,I64 b=0,I64 c=0);

U0 R3Exit(I64 code=0)
{//End the program
  R3Sys(60,code);
}

U0 R3Yield()
{//Give the others a turn
  R3Sys(24);
}

Bool R3Link(U8 *st,U8 **_from,U8 **_to,U8 **_next)
{//Is this a link for a document: $$LK, its words between quotes, where it goes, $$? Where its words are, and what follows
  if (st[1]!='L' || st[2]!='K' || st[3]!=',' && st[3]!='+' && st[3]!='-') return FALSE;
  st+=3;
  while (*st && *st!='"' && *st!='$$') st++;
  if (*st++!='"') return FALSE;
  *_from=st;
  while (*st && *st!='"' && *st!='$$') st++;
  if (*st!='"') return FALSE;
  *_to=st;
  while (*st && *st!='$$') st++;
  if (!*st) return FALSE;
  *_next=st+1;
  return TRUE;
}
U0 R3Puts(U8 *st)
{//Text to the program's output. The window takes no links from a program: of one, only the words are sent
  U8 *end=st,*from,*to,*next;
  while (*end)
    if (*end!='$$') end++;
    else if (end[1]=='$$') end+=2;
    else if (R3Link(end,&from,&to,&next)) {
      if (end>st) R3Sys(1,1,st,end-st);
      if (to>from) R3Sys(1,1,from,to-from);
      st=end=next;
    } else {
      next=end+1;
      while (*next && *next!='$$' && *next!=' ' && *next!='\n') next++;
      if (*next=='$$') end=next+1;	//A color: its second $$ begins nothing
      else end++;
    }
  R3Sys(1,1,st,end-st);
}

//Memory. A free piece is kept in a list by its size: 16 to 2048 bytes in powers of two, larger
//ones as they are.
class CR3Mem
{
  CR3Mem *next;
  I64	size;	//Usable bytes. In front of what MAlloc gives
};
CR3Mem *r3_free[9];
U8 *r3_pool;
I64 r3_pool_left;

U8 *R3MAlloc(I64 size,CTask *mem_task)
{
  no_warn mem_task;
  I64 i=0,n=16,need;
  CR3Mem *m,**prev;
  if (!(0<=size<=R3_HEAP_MAX-64)) throw('OutMem');	//Near the largest number, rounding up made it negative
  while (i<8 && n<size) {
    n<<=1;
    i++;
  }
  if (i==8) n=(size+15)&~15;
  prev=&r3_free[i];
  while (m=*prev) {
    if (m->size>=n) {//Only the list of large ones holds different sizes
      *prev=m->next;
      return m(U8 *)+sizeof(CR3Mem);
    }
    prev=&m->next;
  }
  need=n+sizeof(CR3Mem);
  if (need>r3_pool_left) {
    if (need>=0x10000) {
      m=R3Sys(R3S_MEM,need);
      if (m(I64)<0) throw('OutMem');
      m->size=n;
      return m(U8 *)+sizeof(CR3Mem);
    }
    r3_pool=R3Sys(R3S_MEM,0x40000);
    if (r3_pool(I64)<0) {
      r3_pool_left=0;
      throw('OutMem');
    }
    r3_pool_left=0x40000;
  }
  m=r3_pool;
  r3_pool+=need;
  r3_pool_left-=need;
  m->size=n;
  return m(U8 *)+sizeof(CR3Mem);
}

U0 R3Free(U8 *a)
{
  CR3Mem *m=a-sizeof(CR3Mem);
  I64 i=0,n=16;
  if (!a) return;
  while (i<8 && n<m->size) {
    n<<=1;
    i++;
  }
  m->next=r3_free[i];
  r3_free[i]=m;
}

I64 R3MSize(U8 *a)
{
  CR3Mem *m=a-sizeof(CR3Mem);
  if (!a) return 0;
  return m->size;
}

U8 *CAlloc(I64 size,CTask *mem_task=NULL)
{
  U8 *a=MAlloc(size,mem_task);
  MemSet(a,0,size);
  return a;
}
U8 *MAllocIdent(U8 *src,CTask *mem_task=NULL)
{
  U8 *a;
  if (!src) return NULL;
  a=MAlloc(MSize(src),mem_task);
  MemCpy(a,src,MSize(src));
  return a;
}
U8 *StrNew(U8 *buf,CTask *mem_task=NULL)
{
  U8 *a;
  if (!buf) buf="";
  a=MAlloc(StrLen(buf)+1,mem_task);
  StrCpy(a,buf);
  return a;
}

#include "::/System/Kernel/StrA"
//What the sources below also call. A program has no drives to release and no names of the system's.
U0 DrvsRelease()
{
}
U0 BlkDevsRelease()
{
}
U0 TaskRstAwaitingMsg(CTask *task=NULL)
{
  no_warn task;
}
U0 GetOutOfDollar()
{
}
class CR3Define
{
  CR3Define *next;
  U8 *name,*val;
};
CR3Define *r3_defines=NULL;	//The program's own
U0 DefineLoad(U8 *dname,U8 *st)
{//A text, or a list, under a name
  CR3Define *d;
  for (d=r3_defines;d && StrCmp(d->name,dname);d=d->next);
  if (d) Free(d->val);
  else {
    d=CAlloc(sizeof(CR3Define));
    d->name=StrNew(dname);
    d->next=r3_defines;
    r3_defines=d;
  }
  d->val=StrNew(st);
}
U0 DefineLstLoad(U8 *dname,U8 *lst)
{//lst: names with a zero after each, and one more at the end
  CR3Define *d;
  U8 *st=lst;
  while (*st) st+=StrLen(st)+1;
  DefineLoad(dname,"");
  for (d=r3_defines;StrCmp(d->name,dname);d=d->next);
  Free(d->val);
  d->val=CAlloc(st-lst+2);
  MemCpy(d->val,lst,st-lst);
}
U8 *Define(U8 *dname)
{//The program's own, or one of the system's lists that programs use. NULL for another
  U8 *st;
  CR3Define *d;
  for (d=r3_defines;d;d=d->next)
    if (!StrCmp(d->name,dname)) return d->val;
  if (!StrCmp(dname,"ST_COLORS"))
    st="BLACK\0BLUE\0GREEN\0CYAN\0RED\0PURPLE\0BROWN\0LTGRAY\0DKGRAY\0LTBLUE\0LTGREEN\0"
	  "LTCYAN\0LTRED\0LTPURPLE\0YELLOW\0WHITE\0";
  else if (!StrCmp(dname,"ST_RAINBOW_10"))
    st="BLACK\0BROWN\0RED\0LTRED\0YELLOW\0GREEN\0BLUE\0PURPLE\0LTGRAY\0WHITE\0";
  else if (!StrCmp(dname,"ST_DAYS_OF_WEEK"))
    st="Sunday\0Monday\0Tuesday\0Wednesday\0Thursday\0Friday\0Saturday\0";
  else if (!StrCmp(dname,"ST_MONTHS"))
    st="January\0February\0March\0April\0May\0June\0July\0August\0September\0October\0"
	  "November\0December\0";
  else if (!StrCmp(dname,"ST_OFF_ON"))
    st="Off\0On\0";
  else
    return NULL;
  return st;
}
U8 *DefineSub(I64 sub,U8 *dname)
{//%Z in a text: a name from one of those lists
  U8 *st=Define(dname);
  if (!st) return NULL;
  return LstSub(sub,st);
}
I64 DefineMatch(U8 *needle,U8 *haystack_lst_dname,I64 flags=0)
{
  U8 *st=Define(haystack_lst_dname);
  if (!st) return -1;
  return LstMatch(needle,st,flags);
}
Bool IsRaw()
{
  return FALSE;
}
U8 *MStrUtil(U8 *src,I64 flags,F64 indent_scale_factor=0)
{//StrUtil on a copy. Free it
  U8 *dst=StrNew(src),*res;
  no_warn indent_scale_factor;
  StrUtil(dst,flags);
  res=StrNew(dst);
  Free(dst);
  return res;
}
CHashTable *HashTableNew(I64 size,CTask *mem_task=NULL)
{//New hash table, power-of-two in size.
  CHashTable *table;
  table=CAlloc(sizeof(CHashTable),mem_task);
  table->body=CAlloc(size<<3,mem_task);
  table->mask=size-1;
  return table;
}

U0 HashDel(CHashSrcSym *tmph)
{
  Free(tmph->str);
  Free(tmph);
}
U0 StrPrintFunSeg(U8 *buf,I64 addr,I64 field_len,I64 flags)
{//An address as a number: a program has no table of names
  no_warn field_len,flags;
  *StrPrintHex(buf,addr,16)=0;
}
U0 AdamLog(U8 *fmt,...)
{//The exceptions' log
  no_warn fmt,argc,argv;
}
U0 LogPut(I64 part,I64 level,U8 *fmt,...)
{//throw calls it. A program's own line in the log is Log, below
  no_warn part,level,fmt,argc,argv;
}
U8 *Caller(I64 num=1)
{//Who called, num levels up
  U8 **ptr=GetRBP;
  while (num-->=0 && ptr)
    if (num>=0) ptr=*ptr;
  if (ptr) return ptr[1];
  return NULL;
}
Bool Raw(Bool val)
{
  no_warn val;
  return FALSE;
}
U0 BootReveal()
{
}
U0 Panic(U8 *msg=NULL,I64 msg_num=0,Bool panic=TRUE)
{
  no_warn msg_num,panic;
  R3Puts("Ended: ");
  R3Puts(msg);
  R3Puts("\n");
  R3Exit(1);
}

#include "::/System/Kernel/KMathB"
#include "::/System/Kernel/KDataTypes"
#include "::/System/Kernel/KDate"
extern CDate R3Now();
CDate Now()
{//KDate's reads the clock itself, which only the system may. Before StrScan: Str2Date("*") is today
  return R3Now;
}
#include "::/System/Kernel/StrPrint"
#include "::/System/Kernel/KExcept"
#include "::/System/Kernel/QSort"
#include "::/System/Kernel/StrScan"
#include "::/System/Ring3/FileLib"
#include "::/System/Kernel/Compress"
#include "::/System/Kernel/SerialDev/KbdTables"

U0 PutS(U8 *st)
{
  R3Puts(st);
}
U0 PutChars(U64 ch)
{//Up to 8 letters
  U64 buf[2];
  buf[0]=ch;
  buf[1]=0;
  R3Puts(buf);
}
U0 Print(U8 *fmt,...)
{
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  R3Puts(st);
  Free(st);
}
U0 Log(U8 *fmt,...)
{//A line in the system's log: LogShow("program"); shows it. At most 200 letters, 20 lines at once, then 5 a second
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv);
  R3Sys(R3S_LOG,st,StrLen(st));
  Free(st);
}
U0 R3LibInit()
{
  I64 i,j;
  adam_task=sys_winmgr_task=Fs->next_task=Fs->last_task=Fs;
  QueInit(&Fs->next_ctrl);
  text.font=sys_font_std;
  text.rows=GR_HEIGHT/FONT_HEIGHT;
  text.cols=GR_WIDTH/FONT_WIDTH;
  rev_bits_table=CAlloc(256);	//As KMain does it
  set_bits_table=CAlloc(256);
  for (i=0;i<256;i++)
    for (j=0;j<8;j++) {
      if (Bt(&i,7-j)) LBts(rev_bits_table+i,j);
      if (Bt(&i,j)) set_bits_table[i]++;
    }
  pow10_I64=MAlloc(sizeof(F64)*(308+308+2));
  for (i=-308;i<309;i++)
    pow10_I64[i+309]=Dec2F64(1,i);
}
R3LibInit;
#include "::/System/Ring3/GrLib"
;
