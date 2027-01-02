//CcFix.HC - checks of six compiler repairs, run in CalicOS by tools/tests/ccfix_vm.py.
//Prints "CF ok name" or "CF BAD name ..." and leaves files in C:/Temp for the host.

I64 cf_bad=0;

U0 CfCheck(U8 *name,I64 got,I64 want)
{
  if (got==want)
    "CF ok %s\n",name;
  else {
    cf_bad++;
    "CF BAD %s: got %X, want %X\n",name,got,want;
  }
}

I64 CfFill(U8 *p,I64 from,I64 to)
{//How many of p[from..to-1] aren't 0?
  I64 i,n=0;
  for (i=from;i<to;i++)
    if (p[i])
      n++;
  return n;
}

//From here MAlloc fills what it hands out, so memory nobody has set can't be 0 by luck.
sys_heap_init_val=0x55;
sys_heap_init_flag=TRUE;

//--------------------------------------------------------------------- 1. decimal numbers
#include "C:/Temp/CfNums.HC";		//cf_lit[] and CF_LITS, made by the host
FileWrite("C:/Temp/CfLit.BIN",cf_lit,sizeof(F64)*CF_LITS);

U0 CfStrs()
{//Every line of CfStrs.TXT through Str2F64. The end pointer must be at the line's end.
  U8 *b=FileRead("C:/Temp/CfStrs.TXT"),*s=b,*e;
  F64 *d=MAlloc(CF_STRS*sizeof(F64));
  I64 n=0,bad_end=0;
  while (n<CF_STRS) {
    d[n++]=Str2F64(s,&e);
    if (*e!='\n')
      bad_end++;
    while (*s!='\n')
      s++;
    s++;
  }
  CfCheck("end pointers",bad_end,0);
  FileWrite("C:/Temp/CfStr.BIN",d,CF_STRS*sizeof(F64));
  Free(b);
  Free(d);
}
CfStrs;

U0 CfPows()
{
  I64 i;
  F64 *d=MAlloc(617*sizeof(F64));
  for (i=0;i<617;i++)
    d[i]=Pow10I64(i-308);
  FileWrite("C:/Temp/CfPow.BIN",d,617*sizeof(F64));
  Free(d);
}
CfPows;

U0 CfPrint()
{//Printing uses the same table of powers.
  U8 b[STR_LEN];
  StrPrint(b,"%0.2f %0.1f %0.3f %9.4e",365.25,122.1,-0.125,6.02214e+23);
  "CFTEXT [%s]\n",b;
}
CfPrint;

U0 CfRange()
{//Dots and letters next to numbers mean what they did.
  I64 i=5,n=0;
  F64 f=.5;
  if (1<=i<=5)
    n++;
  switch (i) {
    case 1...4: n=100; break;
    case 5...9: n++; break;
  }
  CfCheck("ranges",n,2);
  CfCheck("point first",f*4==2.0,TRUE);
  CfCheck("integers",123456789012345678+0x1E+5,123456789012345713);
}
CfRange;

//--------------------------------------------------------------------- 4. short strings
class CCfS {U8 a[12]; I64 n;};
U8 cf_s1[32]="KREV-dev";
U8 cf_s2[4]="abcdefg";
U8 cf_s3[8]="1234567";
CCfS cf_s4={"xy",7};
U8 cf_s5[2][10]={"one","three"};
U0 CfShort()
{
  static U8 st[40]="static";
  U32 *p=&cf_s2[0];	//Casting the array itself would read its contents
  CfCheck("short string",CfFill(cf_s1,8,32)+StrCmp(cf_s1,"KREV-dev"),0);
  CfCheck("long string is cut",*p,'abcd');
  CfCheck("string that fits",StrCmp(cf_s3,"1234567"),0);
  CfCheck("string in a class",CfFill(cf_s4.a,2,12)+cf_s4.n,7);
  CfCheck("strings in rows",CfFill(cf_s5,3,10)+CfFill(cf_s5,15,20)+
	StrCmp(&cf_s5[1][0],"three"),0);
  CfCheck("static string",CfFill(st,6,40)+StrCmp(st,"static"),0);
}
CfShort;

//--------------------------------------------------------------------- 3. structures by value
class CCf3 {I64 a,b,c;};
union UCf3 {I64 a; F64 b;};
CCf3 cf_3={1,2,3};
CCf3 *cf_3p=&cf_3;
I64 CfTake(I64 x) {return x;}

U0 CfRefuse(U8 *name,U8 *src)
{//The host looks for the message between CFREF and CFEND. cf_ran tells if src was compiled.
  I64 ran;
  "CFREF %s\n",name;
  ran=ExePrint("%s;7654321;",src);
  "\nCFEND %d\n",ran==7654321;
}
//++ and -- need something to step
CfRefuse("step of !*p","I64 CfS1(I64 *p) {return ++!*p;}");
CfRefuse("step of -*p","I64 CfS2(I64 *p) {return ++-*p;}");
CfRefuse("step of &*p","I64 *CfS3(I64 *p) {return --&*p;}");
CfRefuse("parameter","I64 CfV1(CCf3 s) {return s.b;}");
CfRefuse("second parameter","I64 CfV2(I64 i,CCf3 s) {return s.b+i;}");
CfRefuse("extern","extern I64 CfV3(CCf3 s);");
CfRefuse("union parameter","I64 CfV4(UCf3 u) {return u.a;}");
CfRefuse("function pointer","I64 (*cf_v5)(CCf3 s);");
CfRefuse("argument","CfTake(cf_3);");
CfRefuse("argument from pointer","CfTake(*cf_3p);");
CfRefuse("argument of ...","\"%d\\n\",cf_3;");
CfRefuse("too long a number",CF_LONG);
CfRefuse("asm of 32768 bytes","I64 CfB1() {asm {DU8 32768 DUP(0x90);} return 7;}");
CfRefuse("asm of 65536 bytes","I64 CfB2() {asm {DU8 65536 DUP(0x90);} return 7;}");

I64 CfPtr(CCf3 *p,CDate d,U64 u) {return p->c+d.date+u.u8[1];}
U0 CfAllowed()
{
  CDate d;
  CCf3 s;
  s.c=4;
  d.date=30;
  CfCheck("pointers and numbers",CfPtr(&s,d,0x500),39);
  CfCheck("members",CfTake(s.c)+CfTake(cf_3p->b)+CfTake((&s)->c),10);
}
CfAllowed;

//--------------------------------------------------------------------- 2. and 5. files of Cmp
//The same source with other rubbish in the heap must give the same file.
CfCheck("Cmp 1",Cmp("C:/Temp/CcFixA.HC",,"C:/Temp/CfA1.BIN"),0);
sys_heap_init_val=0xAA;
CfCheck("Cmp 2",Cmp("C:/Temp/CcFixA.HC",,"C:/Temp/CfA2.BIN"),0);
sys_heap_init_flag=FALSE;
//Its checks run when it is loaded, and go to C:/Temp/CfA.TXT.
Load("C:/Temp/CfA1.BIN");
"CFREF imported function\n";
Cmp("C:/Temp/CcFixB.HC",,"C:/Temp/CfB.BIN");
"\nCFEND 0\n";

//--------------------------------------------------------------------- 6. steps and casts
#include "C:/Temp/CcStep.HC";
#include "C:/Temp/CcAsm.HC";
#include "C:/Temp/CcCatch.HC";
#include "C:/Temp/CcAndOr.HC";
#include "C:/Temp/CcJump.HC";
#include "C:/Temp/CcF64.HC";
#include "C:/Temp/CcZero.HC";
#include "C:/Temp/CcJoin.HC";
#include "C:/Temp/CcGoAsm.HC";
"CF ok registers: R14\n";
#define CR_REG R14
#include "C:/Temp/CcReg.HC";
"CF ok registers: R13\n";
#define CR_REG R13
#include "C:/Temp/CcReg.HC";
"CF ok registers: R12\n";
#define CR_REG R12
#include "C:/Temp/CcReg.HC";
"CF bad %d\n",cf_bad;
