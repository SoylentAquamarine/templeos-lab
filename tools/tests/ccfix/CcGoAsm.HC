//CcGoAsm.HC - goto to a label inside an asm block, and blocks of many bytes. #included by CcFix.HC.
//Up to Calico C 0.15 such a goto was removed when nothing stood between it and the block, so the
//block ran from its start. And the size of a block went into 16 bits.
I64 CgSkip(I64 x)
{
  I64 noreg n=x;
  goto CG_SKIP;
  asm {
	ADD	U64 &n[RBP],100	//Only without the goto
  CG_SKIP:
	ADD	U64 &n[RBP],1
  }
  return n;
}

I64 CgIf(I64 x)
{
  I64 noreg n=x;
  if (x>5) goto CG_IF;
  asm {
	ADD	U64 &n[RBP],100
  CG_IF:
	ADD	U64 &n[RBP],1
  }
  return n;
}

I64 CgTwo(I64 x)
{//Three labels in one block: each keeps its own place
  I64 noreg n=0;
  if (x==1) goto CG_ONE;
  if (x==2) goto CG_TWO;
  goto CG_START;
  asm {
  CG_START:
	ADD	U64 &n[RBP],1
  CG_ONE:
	ADD	U64 &n[RBP],10
  CG_TWO:
	ADD	U64 &n[RBP],100
  }
  return n;
}

I64 CgBig(I64 x)
{
  if (x) {
    asm {
	DU8 32767 DUP(0x90);
    }
    x+=5;
  }
  return x+2;
}

CfCheck("goto into asm",CgSkip(7),8);
CfCheck("if goto into asm",CgIf(7),8);
CfCheck("if no goto into asm",CgIf(3),104);
CfCheck("goto to the start of asm",CgTwo(3),111);
CfCheck("goto to the first label in asm",CgTwo(1),110);
CfCheck("goto to the second label in asm",CgTwo(2),100);
CfCheck("asm of 32767 bytes, skipped",CgBig(0),2);
CfCheck("asm of 32767 bytes, run",CgBig(1),8);
