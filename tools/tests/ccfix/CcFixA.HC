//CcFixA.HC - part of CcFix.HC, compiled to a file with Cmp and then loaded. Cmp starts from
//nothing, so it needs the kernel's headers, the way Compiler.PRJ includes them.
#include "/System/Kernel/KernelA.HH"
#include "/System/Compiler/CompilerA.HH"
#exe {Option(OPTf_EXTERNS_TO_IMPORTS,ON);};
#include "/System/Kernel/KernelB.HH"
#include "/System/Kernel/KernelC.HH"
#exe {Option(OPTf_EXTERNS_TO_IMPORTS,OFF);};

asm {
CFA_LABEL::
  DU64 77;
}
_extern CFA_LABEL I64 cfa_label;

//Bodies of different lengths: each has another gap behind it.
I64 CfaOne(I64 x) {return x+1;}
I64 CfaTwo(I64 x) {return x*2;}
I64 CfaText(I64 x) {"%s",""; return x*3;}

I64 CfaAsm(I64 a)
{//Up to Calico C 0.15 asm in a function of a file left the list of its code wrong: read backwards it
//never came to its start. The #exe block reads it that way while the function is compiled.
  a=a*2+1;
  asm {
	NOP
  }
  a+=#exe {	//#exe has a list of its own, the function's waits in coc_next
    CCmpCtrl *cc=Fs->last_cc;
    CIntermediateCodeBase *ic=cc->coc.coc_next->coc_head.last;
    I64 n=0;
    while (ic!=&cc->coc.coc_head && n<1000) {
      ic=ic->last;
      n++;
    }
    StreamPrint("%d",100*(2<n<1000));
  };
  return a;
}

class CCfa
{
  U8 *name;
  I64 (*f)(I64 a);
  I64 *p;
  I32 n;
  U8 tag[12];
};

I64 cfa_arr[3]={10,20,30};
I64 cfa_grid[2][2]={{1,2},{3,4}};
CCfa cfa_one={"m",&CfaTwo,NULL,1,"tag"};
CCfa cfa_tab[4]={
  {"one",&CfaOne,cfa_arr,-1,"a"},
  {"two",&CfaTwo,&cfa_arr[1],2,"bb"},
  {"text",&CfaText,cfa_arr+2,3,"ccc"},
  {"none",NULL,&cfa_label,4,""}
};
I64 *cfa_ptrs[4]={cfa_arr,cfa_grid,&cfa_grid[1][0],NULL};
U8 *cfa_tag=cfa_one.tag;
I64 *cfa_lab=&CFA_LABEL;
U32 *cfa_import=char_bmp_alpha;
I64 cfa_fun=&CfaOne;
F64 cfa_f[3]={122.1,1.0e+15,9223372036854775808.0};
I64 cfa_bits[3]={0x405E866666666666,0x430C6BF526340000,0x43E0000000000000};

U8 *cfa_out;

U0 CfaCheck(U8 *name,I64 got,I64 want)
{
  if (got==want)
    CatPrint(cfa_out,"CF ok %s\n",name);
  else
    CatPrint(cfa_out,"CF BAD %s: got %X, want %X\n",name,got,want);
}

U0 CfaCall(U8 *name,CCfa *t,I64 want_addr,I64 want)
{//Compare first: calling a wrong address hangs.
  CfaCheck(name,t->f,want_addr);
  if (t->f==want_addr)
    CfaCheck("... called",(*t->f)(20),want);
}

U0 CfaStatic()
{
  static I64 a[2]={5,6};
  static CCfa t[2]={{"s1",&CfaTwo,a,1,"q"},{"s2",&CfaOne,cfa_arr,2,"r"}};
  static U8 st[24]="st";
  I64 i,n=0;
  CfaCall("static table 0",&t[0],&CfaTwo,40);
  CfaCall("static table 1",&t[1],&CfaOne,21);
  CfaCheck("static array in a static table",t[0].p,&a[0]);
  CfaCheck("array in a static table",t[1].p,&cfa_arr[0]);
  for (i=2;i<24;i++)
    if (st[i])
      n++;
  CfaCheck("static string in a file",n,0);
}

U0 CfaRun()
{
  I64 i,j,n=0;
  cfa_out=CAlloc(0x4000);
  CfaCall("table 0",&cfa_tab[0],&CfaOne,21);
  CfaCall("table 1",&cfa_tab[1],&CfaTwo,40);
  CfaCall("table 2",&cfa_tab[2],&CfaText,60);
  CfaCheck("table 3",cfa_tab[3].f,0);
  CfaCall("one class",&cfa_one,&CfaTwo,40);
  CfaCheck("array name in a class",cfa_tab[0].p,&cfa_arr[0]);
  CfaCheck("address of an element",cfa_tab[1].p,&cfa_arr[1]);
  CfaCheck("array name + 2",cfa_tab[2].p,&cfa_arr[2]);
  CfaCheck("address of a label",cfa_tab[3].p,&cfa_label);
  CfaCheck("array name",cfa_ptrs[0],&cfa_arr[0]);
  CfaCheck("array name, two dimensions",cfa_ptrs[1],&cfa_grid[0][0]);
  CfaCheck("row",cfa_ptrs[2],&cfa_grid[1][0]);
  CfaCheck("NULL",cfa_ptrs[3],0);
  CfaCheck("array in a class",cfa_tag,&cfa_one.tag[0]);
  CfaCheck("assembler label",*cfa_lab,77);
  CfaCheck("imported array",cfa_import,&char_bmp_alpha[0]);
  CfaCheck("function address",cfa_fun,&CfaOne);
  CfaCheck("numbers beside addresses",cfa_tab[0].n+cfa_tab[1].n+cfa_tab[2].n,4);
  CfaCheck("strings beside addresses",StrCmp(cfa_tab[2].name,"text")+
	StrCmp(cfa_tab[2].tag,"ccc"),0);
  for (i=0;i<4;i++)
    for (j=StrLen(cfa_tab[i].tag);j<12;j++)
      if (cfa_tab[i].tag[j])
	n++;
  CfaCheck("short strings in a file",n,0);
  for (i=0;i<3;i++)
    CfaCheck("decimal in a file",cfa_f[i](I64),cfa_bits[i]);
  CfaStatic;
  CfaCheck("asm in a function, its list read backwards",CfaAsm(3),107);
  FileWrite("C:/Temp/CfA.TXT",cfa_out,StrLen(cfa_out));
  Free(cfa_out);
}

CfaRun;
