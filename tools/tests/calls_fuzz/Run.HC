//System calls with random values. go.TXT has three numbers: the seed, how many calls, and an address in the
//kernel's memory that must not change. See calls_fuzz_vm.py
#needs parts "Parts" "small ones for the test"
#define SIZE	0x400000	//The part of its memory that the calls may fill
#define EDGE	(SIZE+0x100000)	//Here it ends. Nothing of the program itself lies in between
I64 *go=FileRead("go.TXT"),seed=go[0],count=go[1],canary=go[2],rnd=seed*7919+1;
Free(MAlloc(0x200000));		//Room for the library: it doesn't ask for more behind buf
U8 *buf=R3Sys(R3S_MEM,EDGE);
I64 R(I64 n)
{
  rnd=rnd*6364136223846793005+1442695040888963407;
  return (rnd>>33&0x7FFFFFFF)%n;
}
I64 Mine(I64 n)
{//Somewhere in buf, with n bytes behind it
  return buf+R(SIZE-n)&~7;
}
I64 Addr()
{
  switch (R(20)) {
    case 0: return 0;
    case 1: return R(0x1000);
    case 2: return 0x100000+R(0x100000);	//The kernel
    case 3:
    case 4: return canary+R(0x8000);
    case 5: return 0x7FFFFFFFFFFF-R(16);
    case 6: return 0x800000000000+R(0x1000);	//No such address can be
    case 7: return -1-R(0x1000);
    case 8: return 0x8000000000000000;
    case 9: return R3_BASE-R(16);
    case 10: return R3_IMG-1-R(16);	//Not R3_IMG itself: a call may fill that, and it is this program (seed 1356)
    case 11: return R3_IMG+R3_IMG_MAX-R(16);
    case 12: return R3_HEAP+R3_HEAP_MAX-R(16);
    case 13: return buf+EDGE-R(64);
    case 14: return buf+EDGE+R(0x10000);
  }
  return Mine(64);
}
I64 Size()
{
  switch (R(12)) {
    case 0: return 0;
    case 1: return -R(100);
    case 2: return 0x7FFFFFFFFFFFFFFF;
    case 3: return 0x8000000000000000;
    case 4: return 1<<R(63);
    case 5: return 0x100000000+R(100);
    case 6: return R(SIZE);
    case 7: return 0x10000;
  }
  return R(0x1000);
}
U8 *names[24]={"a","a.TXT","","/","//","..","../a","../../../etc/x","C:/etc/Settings.TXT","::/Kernel.BIN.C","~/x","b/c/d.TXT",
	"Parts/Good","*","?","a\nb","$$MA,\"x\",LM=\"x;\"$$","S_1.HC",".Z","x.HC.Z","b/","Good","C:","a:b"};
I64 Name()
{
  U8 *st;
  I64 n;
  switch (R(8)) {
    case 0: return Addr;
    case 1:	//No end before the memory ends
      n=R(300)+1;
      st=buf+EDGE-n;
      MemSet(st,'x',n);
      return st;
    case 2:	//Long
      n=R(600);
      st=Mine(601);
      MemSet(st,'n',n);
      st[n]=0;
      return st;
  }
  st=Mine(64);
  StrCpy(st,names[R(24)]);
  return st;
}
I64 Any()
{
  switch (R(4)) {
    case 0: return Addr;
    case 1: return Size;
    case 2: return Name;
  }
  return R(12);
}
I64 Rec()
{//A record: an address, a size, more
  I64 *r,i;
  if (!R(6)) return Addr;
  r=Mine(256);
  for (i=0;i<14;i++) r[i]=Any;
  if (R(4)) {
    r[0]=Mine(0x1000);
    r[1]=R(0x1000);
    if (!R(8)) r[1]=buf+EDGE-r[0]+R(3)-1;	//Just to the end, or one more
  }
  return r;
}
Bool Slow(I64 num,I64 what)
{//It waits for a person, compiles, or takes memory for good: now and then is enough
  if (num==R3S_MEM || num==R3S_PICK || num==R3S_SONG || num==R3S_SLEEP || num==R3S_FRAME) return TRUE;
  if (num==R3S_PART && what==R3P_LOAD) return TRUE;
  if (num==R3S_PICKED) return what<=R3K_ASK_NEW;
  if (num!=R3S_WIN) return FALSE;
  switch (what) {
    case R3W_OK:
    case R3W_ONCE:
    case R3W_ASK:
    case R3W_ASKPOP:
    case R3W_FNAME:
    case R3W_ASKNUM:
    case R3W_VIEW:
    case R3W_HELP: return TRUE;
  }
  return FALSE;
}
U0 Keep(U8 *name,I64 n,I64 num,I64 what)
{
  U8 *st=MStrPrint("%d %X %d\n",n,num,what);
  FileWrite(name,st,StrLen(st));
  Free(st);
}
U0 Go()
{
  I64 i,num,a,b,c,good=0;
  for (i=0;i<count;i++) {
    a=Any; b=Any; c=Any;
    switch (R(16)) {
      case 0: num=R(600)+2; break;
      case 1: num=Any; break;
      case 2: num=1; a=R(4); b=Name; c=R(200); break;
      case 3:
      case 4: num=R3S_FILE; a=R(11); b=Name; c=Rec; break;
      case 5:
      case 6: num=R3S_PICKED; a=R(21); b=R(5); c=Rec; break;
      case 7: num=R3S_PART; a=R(5); b=Name; c=Rec; break;
      case 8: num=R3S_SONG; a=R(4); b=Rec; break;
      case 9: num=R3S_NET; a=R(9); b=Rec; break;
      case 10: num=R3S_SOUND; a=R(10); b=Any; c=Size; break;
      case 11: num=R3S_WIN; a=R(34); b=Any; c=Any; break;
      case 12: num=R3S_WIN; a=R(34); b=Name; c=R(300); break;
      case 13: num=R3S_MSG; b=0; c=Rec; break;
      default: num=0x1000+R(24);
    }
    if (num==60 || num==231 || num==R3S_MISSING) num=1;	//Those end it
    if (num==R3S_FS) a=canary;		//Its own other task records would end it too
    if (num==R3S_MSG) b=0;		//It doesn't wait
    if (!Slow(num,a) || !R(40)) {
      if (!(i%50) || go[3]) Keep("at.TXT",i,num,a);
      if (R3Sys(num,a,b,c)>=0) good++;
    }
  }
  Keep("done.TXT",i,good,seed);
}
Go;
;
