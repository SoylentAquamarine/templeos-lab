//CcJoin.HC - p[i]->b, where b lies at 0x5C: the address and the member are always one instruction,
//MOV [RAX+0x5C]. #included by CcFix.HC. Up to Calico C 0.15 it was ADD RAX,0x5C and MOV [RAX] for
//some pairs of registers, because the compiler took the pair for a bit number and read memory behind
//its mask. Both are right, but the same source has to give the same code.
class CCnSt {U8 a[0x5C]; I64 b;};

#exe {
  U8 *r="RSI\0RDI\0R10\0R11\0R12\0R13\0R14\0R15\0";
  I64 i,j;
  for (i=0;i<8;i++)
    for (j=0;j<8;j++)
      if (i!=j)
	StreamPrint("I64 CnF%d_%d(CCnSt **q,I64 k) {CCnSt reg %s **p=q; I64 reg %s i=k; return p[i]->b;}\n",
	      i,j,r+i*4,r+j*4);
};

U0 CnTest()
{
  CCnSt s,*a[3];
  CHashFun *f;
  I64 i,j,k,size,adds=0,wrong=0,found=0,sharp=0;
  U8 *st,*code,*regs="\x06\x07\x0A\x0B\x0C\x0D\x0E\x0F";
  I64 (*fp)(CCnSt **q,I64 k);
  s.b=12345;
  a[0]=a[1]=NULL;
  a[2]=&s;
  for (i=0;i<8;i++)
    for (j=0;j<8;j++)
      if (i!=j) {
	//The bit that the old compiler read for [p+i*8]. Where it is set, it wrote two instructions.
	if (Bt(&cmp.non_ptr_vars_mask,regs[i]+regs[j]<<8+0xC000)) sharp++;
	st=MStrPrint("CnF%d_%d",i,j);
	if (f=HashFind(st,Fs->hash_table,HTT_FUN)) {
	  found++;
	  fp=code=f->exe_addr;
	  size=HashEntrySize(f);
	  if ((*fp)(a,2)!=12345) wrong++;
	  for (k=0;k<size-2;k++)
	    if (code[k]==0x83 && code[k+1]==0xC0 && code[k+2]==0x5C) adds++; //ADD RAX,0x5C
	}
	Free(st);
      }
  CfCheck("p[i]->b: register pairs",found,56);
  CfCheck("p[i]->b: this run would show the old fault",sharp>0,TRUE);
  CfCheck("p[i]->b: values",wrong,0);
  CfCheck("p[i]->b: one instruction for every pair",adds,0);
  if (adds && adds!=sharp)
    CfCheck("p[i]->b: the pairs are the ones of the bits",adds,sharp);
}
CnTest;
