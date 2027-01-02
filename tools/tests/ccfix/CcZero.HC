//CcZero.HC - -0.0 is zero in conditions and for ! && || ^^. #included by CcFix.HC. Up to Calico C
//0.15 it counted as true: only the bits were looked at, and its top bit is set.
F64 CzOF(F64 x) { return x; }
I64 CzOI(I64 x) { return x; }

I64 CzM220() { return CzOF(0.0)*CzOF(-1.5) || CzOI(0); }
I64 CzM221() { return !(CzOF(0.0)*CzOF(-1.5)); }
I64 CzM222() { return CzOF(0.0)*CzOF(-1.5) && CzOI(1); }
I64 CzM223() { return CzOI(1) && (CzOF(0.0)*CzOF(-1.5)); }
I64 CzM224() { return (CzOF(0.0)*CzOF(-1.5)) ^^ CzOI(0); }
I64 CzM225() { return -CzOF(0.0) || CzOI(0); }
I64 CzM226() { return !(-CzOF(0.0)); }
I64 CzM227() { return -CzOF(0.0) && CzOI(1); }
I64 CzM228() { return CzOI(1) && (-CzOF(0.0)); }
I64 CzM229() { return (-CzOF(0.0)) ^^ CzOI(0); }
I64 CzN0() { if (CzOF(0.0)*CzOF(-1.5)) return 1; return 0; }
I64 CzW0() { I64 i=0; F64 f=CzOF(0.0)*CzOF(-1.5); while (f) { i++; if (i>2) return i; } return i; }
I64 CzN1() { if (-CzOF(0.0)) return 1; return 0; }
I64 CzW1() { I64 i=0; F64 f=-CzOF(0.0); while (f) { i++; if (i>2) return i; } return i; }
I64 CzN2() { if (-0.0) return 1; return 0; }
I64 CzW2() { I64 i=0; F64 f=-0.0; while (f) { i++; if (i>2) return i; } return i; }
I64 CzZ1(F64 f) { if (0.0>f) return 1; return 0; }
I64 CzZ3(F64 f) { if (0.0<=f) return 1; return 0; }
I64 CzZ4(F64 f) { if (f>0.0) return 1; return 0; }
I64 CzZV4(F64 f) { return f>0.0; }
I64 CzZ5(F64 f) { if (0.0<f) return 1; return 0; }
I64 CzZ6(F64 f) { if (f<=0.0) return 1; return 0; }
I64 CzZV6(F64 f) { return f<=0.0; }
I64 CzZ7(F64 f) { if (0.0>=f) return 1; return 0; }
I64 CzZ8(F64 f) { if (f==0.0) return 1; return 0; }
I64 CzZ9(F64 f) { if (0.0==f) return 1; return 0; }
I64 CzZ10(F64 f) { if (f!=0.0) return 1; return 0; }
I64 CzZ11(F64 f) { if (0.0!=f) return 1; return 0; }
I64 CzC0() { return -0.0 && 1; }
I64 CzC1() { return 1.5 && -0.0; }
I64 CzC2() { return -0.0 || 0.0; }
I64 CzC3() { return -0.0 ^^ 1.5; }
I64 CzC4() { return -0.0 ^^ 0.0; }
I64 CzC5() { return 0.5 && -0.5; }
I64 CzC6(F64 f) { return f && 1.5; }
I64 CzC7(F64 f) { return 1.5 && f; }
I64 CzC8(F64 f,F64 g) { return f || g; }
I64 CzC9(F64 f,F64 g) { return f ^^ g; }

U0 CzTest()
{
  CfCheck("-0.0 && 1",CzC0,0);
  CfCheck("1.5 && -0.0",CzC1,0);
  CfCheck("-0.0 || 0.0",CzC2,0);
  CfCheck("-0.0 ^^ 1.5",CzC3,1);
  CfCheck("-0.0 ^^ 0.0",CzC4,0);
  CfCheck("0.5 && -0.5",CzC5,1);
  CfCheck("f=-0.0: f && 1.5",CzC6(-0.0),0);
  CfCheck("f=0.25: f && 1.5",CzC6(0.25),1);
  CfCheck("f=-0.0: 1.5 && f",CzC7(-0.0),0);
  CfCheck("f=-2.0: 1.5 && f",CzC7(-2.0),1);
  CfCheck("-0.0 || -0.0 (variables)",CzC8(-0.0,-0.0),0);
  CfCheck("-0.0 || -2.0 (variables)",CzC8(-0.0,-2.0),1);
  CfCheck("-2.0 || -0.0 (variables)",CzC8(-2.0,-0.0),1);
  CfCheck("-0.0 ^^ -0.0 (variables)",CzC9(-0.0,-0.0),0);
  CfCheck("-0.0 ^^ 2.0 (variables)",CzC9(-0.0,2.0),1);
  CfCheck("2.0 ^^ -0.0 (variables)",CzC9(2.0,-0.0),1);
  CfCheck("2.0 ^^ -2.0 (variables)",CzC9(2.0,-2.0),0);
  CfCheck("OF(0.0)*OF(-1.5) || OI(0)",CzM220,0x0);
  CfCheck("!(OF(0.0)*OF(-1.5))",CzM221,0x1);
  CfCheck("OF(0.0)*OF(-1.5) && OI(1)",CzM222,0x0);
  CfCheck("OI(1) && (OF(0.0)*OF(-1.5))",CzM223,0x0);
  CfCheck("(OF(0.0)*OF(-1.5)) ^^ OI(0)",CzM224,0x0);
  CfCheck("-OF(0.0) || OI(0)",CzM225,0x0);
  CfCheck("!(-OF(0.0))",CzM226,0x1);
  CfCheck("-OF(0.0) && OI(1)",CzM227,0x0);
  CfCheck("OI(1) && (-OF(0.0))",CzM228,0x0);
  CfCheck("(-OF(0.0)) ^^ OI(0)",CzM229,0x0);
  CfCheck("if (OF(0.0)*OF(-1.5))",CzN0,0);
  CfCheck("while f=OF(0.0)*OF(-1.5)",CzW0,0);
  CfCheck("if (-OF(0.0))",CzN1,0);
  CfCheck("while f=-OF(0.0)",CzW1,0);
  CfCheck("if (-0.0)",CzN2,0);
  CfCheck("while f=-0.0",CzW2,0);
  CfCheck("f=-0.0: if (0.0>f)",CzZ1(-0.0),0);
  CfCheck("f=-0.0: if (0.0<=f)",CzZ3(-0.0),1);
  CfCheck("f=-0.0: if (f>0.0)",CzZ4(-0.0),0);
  CfCheck("f=-0.0: f>0.0",CzZV4(-0.0),0);
  CfCheck("f=-0.0: if (0.0<f)",CzZ5(-0.0),0);
  CfCheck("f=-0.0: if (f<=0.0)",CzZ6(-0.0),1);
  CfCheck("f=-0.0: f<=0.0",CzZV6(-0.0),1);
  CfCheck("f=-0.0: if (0.0>=f)",CzZ7(-0.0),1);
  CfCheck("f=-0.0: if (f==0.0)",CzZ8(-0.0),1);
  CfCheck("f=-0.0: if (0.0==f)",CzZ9(-0.0),1);
  CfCheck("f=-0.0: if (f!=0.0)",CzZ10(-0.0),0);
  CfCheck("f=-0.0: if (0.0!=f)",CzZ11(-0.0),0);
}
CzTest;
