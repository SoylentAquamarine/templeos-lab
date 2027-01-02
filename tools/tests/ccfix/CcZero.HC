//CcZero.HC - -0.0 is zero in conditions, for ! && || ^^ and in comparisons. #included by CcFix.HC. Up to Calico C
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
I64 CzXEq1(F64 f) { return f==0.0; }
I64 CzXEq2(F64 f) { if (f==0.0) return 1; return 0; }
I64 CzXEq3(F64 f) { return 0.0==f; }
I64 CzXEq4(F64 f) { if (0.0==f) return 1; return 0; }
I64 CzXEq5(F64 f,F64 g) { return f==g; }
I64 CzXEq6(F64 f,F64 g) { if (f==g) return 1; return 0; }
I64 CzXEq7(F64 f) { return f==-0.0; }
I64 CzXEq8(F64 *p,I64 i) { if (p[i]==p[i+1]) return 1; return 0; }
I64 CzXEq9(F64 *p,I64 i) { return p[i]==p[i+1]; }
I64 CzXEq10(F64 f,F64 g) { return f*1.0==g+0.0; }
I64 CzXNe1(F64 f) { return f!=0.0; }
I64 CzXNe2(F64 f) { if (f!=0.0) return 1; return 0; }
I64 CzXNe3(F64 f) { return 0.0!=f; }
I64 CzXNe4(F64 f) { if (0.0!=f) return 1; return 0; }
I64 CzXNe5(F64 f,F64 g) { return f!=g; }
I64 CzXNe6(F64 f,F64 g) { if (f!=g) return 1; return 0; }
I64 CzXNe7(F64 f) { return f!=-0.0; }
I64 CzXNe8(F64 *p,I64 i) { if (p[i]!=p[i+1]) return 1; return 0; }
I64 CzXNe9(F64 *p,I64 i) { return p[i]!=p[i+1]; }
I64 CzXNe10(F64 f,F64 g) { return f*1.0!=g+0.0; }
I64 CzXLt1(F64 f) { return f<0.0; }
I64 CzXLt2(F64 f) { if (f<0.0) return 1; return 0; }
I64 CzXLt3(F64 f) { return 0.0<f; }
I64 CzXLt4(F64 f) { if (0.0<f) return 1; return 0; }
I64 CzXLt5(F64 f,F64 g) { return f<g; }
I64 CzXLt6(F64 f,F64 g) { if (f<g) return 1; return 0; }
I64 CzXLt7(F64 f) { return f<-0.0; }
I64 CzXLt8(F64 *p,I64 i) { if (p[i]<p[i+1]) return 1; return 0; }
I64 CzXLt9(F64 *p,I64 i) { return p[i]<p[i+1]; }
I64 CzXLt10(F64 f,F64 g) { return f*1.0<g+0.0; }
I64 CzXGe1(F64 f) { return f>=0.0; }
I64 CzXGe2(F64 f) { if (f>=0.0) return 1; return 0; }
I64 CzXGe3(F64 f) { return 0.0>=f; }
I64 CzXGe4(F64 f) { if (0.0>=f) return 1; return 0; }
I64 CzXGe5(F64 f,F64 g) { return f>=g; }
I64 CzXGe6(F64 f,F64 g) { if (f>=g) return 1; return 0; }
I64 CzXGe7(F64 f) { return f>=-0.0; }
I64 CzXGe8(F64 *p,I64 i) { if (p[i]>=p[i+1]) return 1; return 0; }
I64 CzXGe9(F64 *p,I64 i) { return p[i]>=p[i+1]; }
I64 CzXGe10(F64 f,F64 g) { return f*1.0>=g+0.0; }
I64 CzXGt1(F64 f) { return f>0.0; }
I64 CzXGt2(F64 f) { if (f>0.0) return 1; return 0; }
I64 CzXGt3(F64 f) { return 0.0>f; }
I64 CzXGt4(F64 f) { if (0.0>f) return 1; return 0; }
I64 CzXGt5(F64 f,F64 g) { return f>g; }
I64 CzXGt6(F64 f,F64 g) { if (f>g) return 1; return 0; }
I64 CzXGt7(F64 f) { return f>-0.0; }
I64 CzXGt8(F64 *p,I64 i) { if (p[i]>p[i+1]) return 1; return 0; }
I64 CzXGt9(F64 *p,I64 i) { return p[i]>p[i+1]; }
I64 CzXGt10(F64 f,F64 g) { return f*1.0>g+0.0; }
I64 CzXLe1(F64 f) { return f<=0.0; }
I64 CzXLe2(F64 f) { if (f<=0.0) return 1; return 0; }
I64 CzXLe3(F64 f) { return 0.0<=f; }
I64 CzXLe4(F64 f) { if (0.0<=f) return 1; return 0; }
I64 CzXLe5(F64 f,F64 g) { return f<=g; }
I64 CzXLe6(F64 f,F64 g) { if (f<=g) return 1; return 0; }
I64 CzXLe7(F64 f) { return f<=-0.0; }
I64 CzXLe8(F64 *p,I64 i) { if (p[i]<=p[i+1]) return 1; return 0; }
I64 CzXLe9(F64 *p,I64 i) { return p[i]<=p[i+1]; }
I64 CzXLe10(F64 f,F64 g) { return f*1.0<=g+0.0; }
I64 CzI1(I64 i,F64 f) { return i==f; }
I64 CzI2(I64 i,F64 f) { if (i!=f) return 1; return 0; }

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

U0 CzTest2()
{//Every comparison, as a value and in an if
  F64 f[2];
  CfCheck("-0.0==0.0, form 1",CzXEq1(-0.0),1);
  CfCheck("-0.0==0.0, form 2",CzXEq2(-0.0),1);
  CfCheck("0.0==-0.0, form 3",CzXEq3(-0.0),1);
  CfCheck("0.0==-0.0, form 4",CzXEq4(-0.0),1);
  CfCheck("-0.0==0.0, form 7",CzXEq7(-0.0),1);
  CfCheck("0.0==0.0, form 1",CzXEq1(0.0),1);
  CfCheck("0.0==0.0, form 2",CzXEq2(0.0),1);
  CfCheck("0.0==0.0, form 3",CzXEq3(0.0),1);
  CfCheck("0.0==0.0, form 4",CzXEq4(0.0),1);
  CfCheck("0.0==0.0, form 7",CzXEq7(0.0),1);
  CfCheck("-2.5==0.0, form 1",CzXEq1(-2.5),0);
  CfCheck("-2.5==0.0, form 2",CzXEq2(-2.5),0);
  CfCheck("0.0==-2.5, form 3",CzXEq3(-2.5),0);
  CfCheck("0.0==-2.5, form 4",CzXEq4(-2.5),0);
  CfCheck("-2.5==0.0, form 7",CzXEq7(-2.5),0);
  CfCheck("1.0e-310==0.0, form 1",CzXEq1(1.0e-310),0);
  CfCheck("1.0e-310==0.0, form 2",CzXEq2(1.0e-310),0);
  CfCheck("-1.0e-310==0.0, form 1",CzXEq1(-1.0e-310),0);
  CfCheck("-1.0e-310==0.0, form 2",CzXEq2(-1.0e-310),0);
  CfCheck("-0.0==0.0, form 5",CzXEq5(-0.0,0.0),1);
  CfCheck("-0.0==0.0, form 6",CzXEq6(-0.0,0.0),1);
  f[0]=-0.0; f[1]=0.0; CfCheck("-0.0==0.0, form 8",CzXEq8(f,0),1); CfCheck("-0.0==0.0, form 9",CzXEq9(f,0),1);
  CfCheck("-0.0==0.0, form 10",CzXEq10(-0.0,0.0),1);
  CfCheck("0.0==-0.0, form 5",CzXEq5(0.0,-0.0),1);
  CfCheck("0.0==-0.0, form 6",CzXEq6(0.0,-0.0),1);
  f[0]=0.0; f[1]=-0.0; CfCheck("0.0==-0.0, form 8",CzXEq8(f,0),1); CfCheck("0.0==-0.0, form 9",CzXEq9(f,0),1);
  CfCheck("0.0==-0.0, form 10",CzXEq10(0.0,-0.0),1);
  CfCheck("-0.0==-0.0, form 5",CzXEq5(-0.0,-0.0),1);
  CfCheck("-0.0==-0.0, form 6",CzXEq6(-0.0,-0.0),1);
  f[0]=-0.0; f[1]=-0.0; CfCheck("-0.0==-0.0, form 8",CzXEq8(f,0),1); CfCheck("-0.0==-0.0, form 9",CzXEq9(f,0),1);
  CfCheck("-0.0==-0.0, form 10",CzXEq10(-0.0,-0.0),1);
  CfCheck("-0.0==1.5, form 5",CzXEq5(-0.0,1.5),0);
  CfCheck("-0.0==1.5, form 6",CzXEq6(-0.0,1.5),0);
  f[0]=-0.0; f[1]=1.5; CfCheck("-0.0==1.5, form 8",CzXEq8(f,0),0); CfCheck("-0.0==1.5, form 9",CzXEq9(f,0),0);
  CfCheck("-0.0==1.5, form 10",CzXEq10(-0.0,1.5),0);
  CfCheck("-2.5==-0.0, form 5",CzXEq5(-2.5,-0.0),0);
  CfCheck("-2.5==-0.0, form 6",CzXEq6(-2.5,-0.0),0);
  f[0]=-2.5; f[1]=-0.0; CfCheck("-2.5==-0.0, form 8",CzXEq8(f,0),0); CfCheck("-2.5==-0.0, form 9",CzXEq9(f,0),0);
  CfCheck("-2.5==-0.0, form 10",CzXEq10(-2.5,-0.0),0);
  CfCheck("2.5==2.5, form 5",CzXEq5(2.5,2.5),1);
  CfCheck("2.5==2.5, form 6",CzXEq6(2.5,2.5),1);
  f[0]=2.5; f[1]=2.5; CfCheck("2.5==2.5, form 8",CzXEq8(f,0),1); CfCheck("2.5==2.5, form 9",CzXEq9(f,0),1);
  CfCheck("2.5==2.5, form 10",CzXEq10(2.5,2.5),1);
  CfCheck("2.5==-2.5, form 5",CzXEq5(2.5,-2.5),0);
  CfCheck("2.5==-2.5, form 6",CzXEq6(2.5,-2.5),0);
  f[0]=2.5; f[1]=-2.5; CfCheck("2.5==-2.5, form 8",CzXEq8(f,0),0); CfCheck("2.5==-2.5, form 9",CzXEq9(f,0),0);
  CfCheck("2.5==-2.5, form 10",CzXEq10(2.5,-2.5),0);
  CfCheck("-0.0!=0.0, form 1",CzXNe1(-0.0),0);
  CfCheck("-0.0!=0.0, form 2",CzXNe2(-0.0),0);
  CfCheck("0.0!=-0.0, form 3",CzXNe3(-0.0),0);
  CfCheck("0.0!=-0.0, form 4",CzXNe4(-0.0),0);
  CfCheck("-0.0!=0.0, form 7",CzXNe7(-0.0),0);
  CfCheck("0.0!=0.0, form 1",CzXNe1(0.0),0);
  CfCheck("0.0!=0.0, form 2",CzXNe2(0.0),0);
  CfCheck("0.0!=0.0, form 3",CzXNe3(0.0),0);
  CfCheck("0.0!=0.0, form 4",CzXNe4(0.0),0);
  CfCheck("0.0!=0.0, form 7",CzXNe7(0.0),0);
  CfCheck("-2.5!=0.0, form 1",CzXNe1(-2.5),1);
  CfCheck("-2.5!=0.0, form 2",CzXNe2(-2.5),1);
  CfCheck("0.0!=-2.5, form 3",CzXNe3(-2.5),1);
  CfCheck("0.0!=-2.5, form 4",CzXNe4(-2.5),1);
  CfCheck("-2.5!=0.0, form 7",CzXNe7(-2.5),1);
  CfCheck("1.0e-310!=0.0, form 1",CzXNe1(1.0e-310),1);
  CfCheck("1.0e-310!=0.0, form 2",CzXNe2(1.0e-310),1);
  CfCheck("-1.0e-310!=0.0, form 1",CzXNe1(-1.0e-310),1);
  CfCheck("-1.0e-310!=0.0, form 2",CzXNe2(-1.0e-310),1);
  CfCheck("-0.0!=0.0, form 5",CzXNe5(-0.0,0.0),0);
  CfCheck("-0.0!=0.0, form 6",CzXNe6(-0.0,0.0),0);
  f[0]=-0.0; f[1]=0.0; CfCheck("-0.0!=0.0, form 8",CzXNe8(f,0),0); CfCheck("-0.0!=0.0, form 9",CzXNe9(f,0),0);
  CfCheck("-0.0!=0.0, form 10",CzXNe10(-0.0,0.0),0);
  CfCheck("0.0!=-0.0, form 5",CzXNe5(0.0,-0.0),0);
  CfCheck("0.0!=-0.0, form 6",CzXNe6(0.0,-0.0),0);
  f[0]=0.0; f[1]=-0.0; CfCheck("0.0!=-0.0, form 8",CzXNe8(f,0),0); CfCheck("0.0!=-0.0, form 9",CzXNe9(f,0),0);
  CfCheck("0.0!=-0.0, form 10",CzXNe10(0.0,-0.0),0);
  CfCheck("-0.0!=-0.0, form 5",CzXNe5(-0.0,-0.0),0);
  CfCheck("-0.0!=-0.0, form 6",CzXNe6(-0.0,-0.0),0);
  f[0]=-0.0; f[1]=-0.0; CfCheck("-0.0!=-0.0, form 8",CzXNe8(f,0),0); CfCheck("-0.0!=-0.0, form 9",CzXNe9(f,0),0);
  CfCheck("-0.0!=-0.0, form 10",CzXNe10(-0.0,-0.0),0);
  CfCheck("-0.0!=1.5, form 5",CzXNe5(-0.0,1.5),1);
  CfCheck("-0.0!=1.5, form 6",CzXNe6(-0.0,1.5),1);
  f[0]=-0.0; f[1]=1.5; CfCheck("-0.0!=1.5, form 8",CzXNe8(f,0),1); CfCheck("-0.0!=1.5, form 9",CzXNe9(f,0),1);
  CfCheck("-0.0!=1.5, form 10",CzXNe10(-0.0,1.5),1);
  CfCheck("-2.5!=-0.0, form 5",CzXNe5(-2.5,-0.0),1);
  CfCheck("-2.5!=-0.0, form 6",CzXNe6(-2.5,-0.0),1);
  f[0]=-2.5; f[1]=-0.0; CfCheck("-2.5!=-0.0, form 8",CzXNe8(f,0),1); CfCheck("-2.5!=-0.0, form 9",CzXNe9(f,0),1);
  CfCheck("-2.5!=-0.0, form 10",CzXNe10(-2.5,-0.0),1);
  CfCheck("2.5!=2.5, form 5",CzXNe5(2.5,2.5),0);
  CfCheck("2.5!=2.5, form 6",CzXNe6(2.5,2.5),0);
  f[0]=2.5; f[1]=2.5; CfCheck("2.5!=2.5, form 8",CzXNe8(f,0),0); CfCheck("2.5!=2.5, form 9",CzXNe9(f,0),0);
  CfCheck("2.5!=2.5, form 10",CzXNe10(2.5,2.5),0);
  CfCheck("2.5!=-2.5, form 5",CzXNe5(2.5,-2.5),1);
  CfCheck("2.5!=-2.5, form 6",CzXNe6(2.5,-2.5),1);
  f[0]=2.5; f[1]=-2.5; CfCheck("2.5!=-2.5, form 8",CzXNe8(f,0),1); CfCheck("2.5!=-2.5, form 9",CzXNe9(f,0),1);
  CfCheck("2.5!=-2.5, form 10",CzXNe10(2.5,-2.5),1);
  CfCheck("-0.0<0.0, form 1",CzXLt1(-0.0),0);
  CfCheck("-0.0<0.0, form 2",CzXLt2(-0.0),0);
  CfCheck("0.0<-0.0, form 3",CzXLt3(-0.0),0);
  CfCheck("0.0<-0.0, form 4",CzXLt4(-0.0),0);
  CfCheck("-0.0<0.0, form 7",CzXLt7(-0.0),0);
  CfCheck("0.0<0.0, form 1",CzXLt1(0.0),0);
  CfCheck("0.0<0.0, form 2",CzXLt2(0.0),0);
  CfCheck("0.0<0.0, form 3",CzXLt3(0.0),0);
  CfCheck("0.0<0.0, form 4",CzXLt4(0.0),0);
  CfCheck("0.0<0.0, form 7",CzXLt7(0.0),0);
  CfCheck("-2.5<0.0, form 1",CzXLt1(-2.5),1);
  CfCheck("-2.5<0.0, form 2",CzXLt2(-2.5),1);
  CfCheck("0.0<-2.5, form 3",CzXLt3(-2.5),0);
  CfCheck("0.0<-2.5, form 4",CzXLt4(-2.5),0);
  CfCheck("-2.5<0.0, form 7",CzXLt7(-2.5),1);
  CfCheck("1.0e-310<0.0, form 1",CzXLt1(1.0e-310),0);
  CfCheck("1.0e-310<0.0, form 2",CzXLt2(1.0e-310),0);
  CfCheck("-1.0e-310<0.0, form 1",CzXLt1(-1.0e-310),1);
  CfCheck("-1.0e-310<0.0, form 2",CzXLt2(-1.0e-310),1);
  CfCheck("-0.0<0.0, form 5",CzXLt5(-0.0,0.0),0);
  CfCheck("-0.0<0.0, form 6",CzXLt6(-0.0,0.0),0);
  f[0]=-0.0; f[1]=0.0; CfCheck("-0.0<0.0, form 8",CzXLt8(f,0),0); CfCheck("-0.0<0.0, form 9",CzXLt9(f,0),0);
  CfCheck("-0.0<0.0, form 10",CzXLt10(-0.0,0.0),0);
  CfCheck("0.0<-0.0, form 5",CzXLt5(0.0,-0.0),0);
  CfCheck("0.0<-0.0, form 6",CzXLt6(0.0,-0.0),0);
  f[0]=0.0; f[1]=-0.0; CfCheck("0.0<-0.0, form 8",CzXLt8(f,0),0); CfCheck("0.0<-0.0, form 9",CzXLt9(f,0),0);
  CfCheck("0.0<-0.0, form 10",CzXLt10(0.0,-0.0),0);
  CfCheck("-0.0<-0.0, form 5",CzXLt5(-0.0,-0.0),0);
  CfCheck("-0.0<-0.0, form 6",CzXLt6(-0.0,-0.0),0);
  f[0]=-0.0; f[1]=-0.0; CfCheck("-0.0<-0.0, form 8",CzXLt8(f,0),0); CfCheck("-0.0<-0.0, form 9",CzXLt9(f,0),0);
  CfCheck("-0.0<-0.0, form 10",CzXLt10(-0.0,-0.0),0);
  CfCheck("-0.0<1.5, form 5",CzXLt5(-0.0,1.5),1);
  CfCheck("-0.0<1.5, form 6",CzXLt6(-0.0,1.5),1);
  f[0]=-0.0; f[1]=1.5; CfCheck("-0.0<1.5, form 8",CzXLt8(f,0),1); CfCheck("-0.0<1.5, form 9",CzXLt9(f,0),1);
  CfCheck("-0.0<1.5, form 10",CzXLt10(-0.0,1.5),1);
  CfCheck("-2.5<-0.0, form 5",CzXLt5(-2.5,-0.0),1);
  CfCheck("-2.5<-0.0, form 6",CzXLt6(-2.5,-0.0),1);
  f[0]=-2.5; f[1]=-0.0; CfCheck("-2.5<-0.0, form 8",CzXLt8(f,0),1); CfCheck("-2.5<-0.0, form 9",CzXLt9(f,0),1);
  CfCheck("-2.5<-0.0, form 10",CzXLt10(-2.5,-0.0),1);
  CfCheck("2.5<2.5, form 5",CzXLt5(2.5,2.5),0);
  CfCheck("2.5<2.5, form 6",CzXLt6(2.5,2.5),0);
  f[0]=2.5; f[1]=2.5; CfCheck("2.5<2.5, form 8",CzXLt8(f,0),0); CfCheck("2.5<2.5, form 9",CzXLt9(f,0),0);
  CfCheck("2.5<2.5, form 10",CzXLt10(2.5,2.5),0);
  CfCheck("2.5<-2.5, form 5",CzXLt5(2.5,-2.5),0);
  CfCheck("2.5<-2.5, form 6",CzXLt6(2.5,-2.5),0);
  f[0]=2.5; f[1]=-2.5; CfCheck("2.5<-2.5, form 8",CzXLt8(f,0),0); CfCheck("2.5<-2.5, form 9",CzXLt9(f,0),0);
  CfCheck("2.5<-2.5, form 10",CzXLt10(2.5,-2.5),0);
  CfCheck("-0.0>=0.0, form 1",CzXGe1(-0.0),1);
  CfCheck("-0.0>=0.0, form 2",CzXGe2(-0.0),1);
  CfCheck("0.0>=-0.0, form 3",CzXGe3(-0.0),1);
  CfCheck("0.0>=-0.0, form 4",CzXGe4(-0.0),1);
  CfCheck("-0.0>=0.0, form 7",CzXGe7(-0.0),1);
  CfCheck("0.0>=0.0, form 1",CzXGe1(0.0),1);
  CfCheck("0.0>=0.0, form 2",CzXGe2(0.0),1);
  CfCheck("0.0>=0.0, form 3",CzXGe3(0.0),1);
  CfCheck("0.0>=0.0, form 4",CzXGe4(0.0),1);
  CfCheck("0.0>=0.0, form 7",CzXGe7(0.0),1);
  CfCheck("-2.5>=0.0, form 1",CzXGe1(-2.5),0);
  CfCheck("-2.5>=0.0, form 2",CzXGe2(-2.5),0);
  CfCheck("0.0>=-2.5, form 3",CzXGe3(-2.5),1);
  CfCheck("0.0>=-2.5, form 4",CzXGe4(-2.5),1);
  CfCheck("-2.5>=0.0, form 7",CzXGe7(-2.5),0);
  CfCheck("1.0e-310>=0.0, form 1",CzXGe1(1.0e-310),1);
  CfCheck("1.0e-310>=0.0, form 2",CzXGe2(1.0e-310),1);
  CfCheck("-1.0e-310>=0.0, form 1",CzXGe1(-1.0e-310),0);
  CfCheck("-1.0e-310>=0.0, form 2",CzXGe2(-1.0e-310),0);
  CfCheck("-0.0>=0.0, form 5",CzXGe5(-0.0,0.0),1);
  CfCheck("-0.0>=0.0, form 6",CzXGe6(-0.0,0.0),1);
  f[0]=-0.0; f[1]=0.0; CfCheck("-0.0>=0.0, form 8",CzXGe8(f,0),1); CfCheck("-0.0>=0.0, form 9",CzXGe9(f,0),1);
  CfCheck("-0.0>=0.0, form 10",CzXGe10(-0.0,0.0),1);
  CfCheck("0.0>=-0.0, form 5",CzXGe5(0.0,-0.0),1);
  CfCheck("0.0>=-0.0, form 6",CzXGe6(0.0,-0.0),1);
  f[0]=0.0; f[1]=-0.0; CfCheck("0.0>=-0.0, form 8",CzXGe8(f,0),1); CfCheck("0.0>=-0.0, form 9",CzXGe9(f,0),1);
  CfCheck("0.0>=-0.0, form 10",CzXGe10(0.0,-0.0),1);
  CfCheck("-0.0>=-0.0, form 5",CzXGe5(-0.0,-0.0),1);
  CfCheck("-0.0>=-0.0, form 6",CzXGe6(-0.0,-0.0),1);
  f[0]=-0.0; f[1]=-0.0; CfCheck("-0.0>=-0.0, form 8",CzXGe8(f,0),1); CfCheck("-0.0>=-0.0, form 9",CzXGe9(f,0),1);
  CfCheck("-0.0>=-0.0, form 10",CzXGe10(-0.0,-0.0),1);
  CfCheck("-0.0>=1.5, form 5",CzXGe5(-0.0,1.5),0);
  CfCheck("-0.0>=1.5, form 6",CzXGe6(-0.0,1.5),0);
  f[0]=-0.0; f[1]=1.5; CfCheck("-0.0>=1.5, form 8",CzXGe8(f,0),0); CfCheck("-0.0>=1.5, form 9",CzXGe9(f,0),0);
  CfCheck("-0.0>=1.5, form 10",CzXGe10(-0.0,1.5),0);
  CfCheck("-2.5>=-0.0, form 5",CzXGe5(-2.5,-0.0),0);
  CfCheck("-2.5>=-0.0, form 6",CzXGe6(-2.5,-0.0),0);
  f[0]=-2.5; f[1]=-0.0; CfCheck("-2.5>=-0.0, form 8",CzXGe8(f,0),0); CfCheck("-2.5>=-0.0, form 9",CzXGe9(f,0),0);
  CfCheck("-2.5>=-0.0, form 10",CzXGe10(-2.5,-0.0),0);
  CfCheck("2.5>=2.5, form 5",CzXGe5(2.5,2.5),1);
  CfCheck("2.5>=2.5, form 6",CzXGe6(2.5,2.5),1);
  f[0]=2.5; f[1]=2.5; CfCheck("2.5>=2.5, form 8",CzXGe8(f,0),1); CfCheck("2.5>=2.5, form 9",CzXGe9(f,0),1);
  CfCheck("2.5>=2.5, form 10",CzXGe10(2.5,2.5),1);
  CfCheck("2.5>=-2.5, form 5",CzXGe5(2.5,-2.5),1);
  CfCheck("2.5>=-2.5, form 6",CzXGe6(2.5,-2.5),1);
  f[0]=2.5; f[1]=-2.5; CfCheck("2.5>=-2.5, form 8",CzXGe8(f,0),1); CfCheck("2.5>=-2.5, form 9",CzXGe9(f,0),1);
  CfCheck("2.5>=-2.5, form 10",CzXGe10(2.5,-2.5),1);
  CfCheck("-0.0>0.0, form 1",CzXGt1(-0.0),0);
  CfCheck("-0.0>0.0, form 2",CzXGt2(-0.0),0);
  CfCheck("0.0>-0.0, form 3",CzXGt3(-0.0),0);
  CfCheck("0.0>-0.0, form 4",CzXGt4(-0.0),0);
  CfCheck("-0.0>0.0, form 7",CzXGt7(-0.0),0);
  CfCheck("0.0>0.0, form 1",CzXGt1(0.0),0);
  CfCheck("0.0>0.0, form 2",CzXGt2(0.0),0);
  CfCheck("0.0>0.0, form 3",CzXGt3(0.0),0);
  CfCheck("0.0>0.0, form 4",CzXGt4(0.0),0);
  CfCheck("0.0>0.0, form 7",CzXGt7(0.0),0);
  CfCheck("-2.5>0.0, form 1",CzXGt1(-2.5),0);
  CfCheck("-2.5>0.0, form 2",CzXGt2(-2.5),0);
  CfCheck("0.0>-2.5, form 3",CzXGt3(-2.5),1);
  CfCheck("0.0>-2.5, form 4",CzXGt4(-2.5),1);
  CfCheck("-2.5>0.0, form 7",CzXGt7(-2.5),0);
  CfCheck("1.0e-310>0.0, form 1",CzXGt1(1.0e-310),1);
  CfCheck("1.0e-310>0.0, form 2",CzXGt2(1.0e-310),1);
  CfCheck("-1.0e-310>0.0, form 1",CzXGt1(-1.0e-310),0);
  CfCheck("-1.0e-310>0.0, form 2",CzXGt2(-1.0e-310),0);
  CfCheck("-0.0>0.0, form 5",CzXGt5(-0.0,0.0),0);
  CfCheck("-0.0>0.0, form 6",CzXGt6(-0.0,0.0),0);
  f[0]=-0.0; f[1]=0.0; CfCheck("-0.0>0.0, form 8",CzXGt8(f,0),0); CfCheck("-0.0>0.0, form 9",CzXGt9(f,0),0);
  CfCheck("-0.0>0.0, form 10",CzXGt10(-0.0,0.0),0);
  CfCheck("0.0>-0.0, form 5",CzXGt5(0.0,-0.0),0);
  CfCheck("0.0>-0.0, form 6",CzXGt6(0.0,-0.0),0);
  f[0]=0.0; f[1]=-0.0; CfCheck("0.0>-0.0, form 8",CzXGt8(f,0),0); CfCheck("0.0>-0.0, form 9",CzXGt9(f,0),0);
  CfCheck("0.0>-0.0, form 10",CzXGt10(0.0,-0.0),0);
  CfCheck("-0.0>-0.0, form 5",CzXGt5(-0.0,-0.0),0);
  CfCheck("-0.0>-0.0, form 6",CzXGt6(-0.0,-0.0),0);
  f[0]=-0.0; f[1]=-0.0; CfCheck("-0.0>-0.0, form 8",CzXGt8(f,0),0); CfCheck("-0.0>-0.0, form 9",CzXGt9(f,0),0);
  CfCheck("-0.0>-0.0, form 10",CzXGt10(-0.0,-0.0),0);
  CfCheck("-0.0>1.5, form 5",CzXGt5(-0.0,1.5),0);
  CfCheck("-0.0>1.5, form 6",CzXGt6(-0.0,1.5),0);
  f[0]=-0.0; f[1]=1.5; CfCheck("-0.0>1.5, form 8",CzXGt8(f,0),0); CfCheck("-0.0>1.5, form 9",CzXGt9(f,0),0);
  CfCheck("-0.0>1.5, form 10",CzXGt10(-0.0,1.5),0);
  CfCheck("-2.5>-0.0, form 5",CzXGt5(-2.5,-0.0),0);
  CfCheck("-2.5>-0.0, form 6",CzXGt6(-2.5,-0.0),0);
  f[0]=-2.5; f[1]=-0.0; CfCheck("-2.5>-0.0, form 8",CzXGt8(f,0),0); CfCheck("-2.5>-0.0, form 9",CzXGt9(f,0),0);
  CfCheck("-2.5>-0.0, form 10",CzXGt10(-2.5,-0.0),0);
  CfCheck("2.5>2.5, form 5",CzXGt5(2.5,2.5),0);
  CfCheck("2.5>2.5, form 6",CzXGt6(2.5,2.5),0);
  f[0]=2.5; f[1]=2.5; CfCheck("2.5>2.5, form 8",CzXGt8(f,0),0); CfCheck("2.5>2.5, form 9",CzXGt9(f,0),0);
  CfCheck("2.5>2.5, form 10",CzXGt10(2.5,2.5),0);
  CfCheck("2.5>-2.5, form 5",CzXGt5(2.5,-2.5),1);
  CfCheck("2.5>-2.5, form 6",CzXGt6(2.5,-2.5),1);
  f[0]=2.5; f[1]=-2.5; CfCheck("2.5>-2.5, form 8",CzXGt8(f,0),1); CfCheck("2.5>-2.5, form 9",CzXGt9(f,0),1);
  CfCheck("2.5>-2.5, form 10",CzXGt10(2.5,-2.5),1);
  CfCheck("-0.0<=0.0, form 1",CzXLe1(-0.0),1);
  CfCheck("-0.0<=0.0, form 2",CzXLe2(-0.0),1);
  CfCheck("0.0<=-0.0, form 3",CzXLe3(-0.0),1);
  CfCheck("0.0<=-0.0, form 4",CzXLe4(-0.0),1);
  CfCheck("-0.0<=0.0, form 7",CzXLe7(-0.0),1);
  CfCheck("0.0<=0.0, form 1",CzXLe1(0.0),1);
  CfCheck("0.0<=0.0, form 2",CzXLe2(0.0),1);
  CfCheck("0.0<=0.0, form 3",CzXLe3(0.0),1);
  CfCheck("0.0<=0.0, form 4",CzXLe4(0.0),1);
  CfCheck("0.0<=0.0, form 7",CzXLe7(0.0),1);
  CfCheck("-2.5<=0.0, form 1",CzXLe1(-2.5),1);
  CfCheck("-2.5<=0.0, form 2",CzXLe2(-2.5),1);
  CfCheck("0.0<=-2.5, form 3",CzXLe3(-2.5),0);
  CfCheck("0.0<=-2.5, form 4",CzXLe4(-2.5),0);
  CfCheck("-2.5<=0.0, form 7",CzXLe7(-2.5),1);
  CfCheck("1.0e-310<=0.0, form 1",CzXLe1(1.0e-310),0);
  CfCheck("1.0e-310<=0.0, form 2",CzXLe2(1.0e-310),0);
  CfCheck("-1.0e-310<=0.0, form 1",CzXLe1(-1.0e-310),1);
  CfCheck("-1.0e-310<=0.0, form 2",CzXLe2(-1.0e-310),1);
  CfCheck("-0.0<=0.0, form 5",CzXLe5(-0.0,0.0),1);
  CfCheck("-0.0<=0.0, form 6",CzXLe6(-0.0,0.0),1);
  f[0]=-0.0; f[1]=0.0; CfCheck("-0.0<=0.0, form 8",CzXLe8(f,0),1); CfCheck("-0.0<=0.0, form 9",CzXLe9(f,0),1);
  CfCheck("-0.0<=0.0, form 10",CzXLe10(-0.0,0.0),1);
  CfCheck("0.0<=-0.0, form 5",CzXLe5(0.0,-0.0),1);
  CfCheck("0.0<=-0.0, form 6",CzXLe6(0.0,-0.0),1);
  f[0]=0.0; f[1]=-0.0; CfCheck("0.0<=-0.0, form 8",CzXLe8(f,0),1); CfCheck("0.0<=-0.0, form 9",CzXLe9(f,0),1);
  CfCheck("0.0<=-0.0, form 10",CzXLe10(0.0,-0.0),1);
  CfCheck("-0.0<=-0.0, form 5",CzXLe5(-0.0,-0.0),1);
  CfCheck("-0.0<=-0.0, form 6",CzXLe6(-0.0,-0.0),1);
  f[0]=-0.0; f[1]=-0.0; CfCheck("-0.0<=-0.0, form 8",CzXLe8(f,0),1); CfCheck("-0.0<=-0.0, form 9",CzXLe9(f,0),1);
  CfCheck("-0.0<=-0.0, form 10",CzXLe10(-0.0,-0.0),1);
  CfCheck("-0.0<=1.5, form 5",CzXLe5(-0.0,1.5),1);
  CfCheck("-0.0<=1.5, form 6",CzXLe6(-0.0,1.5),1);
  f[0]=-0.0; f[1]=1.5; CfCheck("-0.0<=1.5, form 8",CzXLe8(f,0),1); CfCheck("-0.0<=1.5, form 9",CzXLe9(f,0),1);
  CfCheck("-0.0<=1.5, form 10",CzXLe10(-0.0,1.5),1);
  CfCheck("-2.5<=-0.0, form 5",CzXLe5(-2.5,-0.0),1);
  CfCheck("-2.5<=-0.0, form 6",CzXLe6(-2.5,-0.0),1);
  f[0]=-2.5; f[1]=-0.0; CfCheck("-2.5<=-0.0, form 8",CzXLe8(f,0),1); CfCheck("-2.5<=-0.0, form 9",CzXLe9(f,0),1);
  CfCheck("-2.5<=-0.0, form 10",CzXLe10(-2.5,-0.0),1);
  CfCheck("2.5<=2.5, form 5",CzXLe5(2.5,2.5),1);
  CfCheck("2.5<=2.5, form 6",CzXLe6(2.5,2.5),1);
  f[0]=2.5; f[1]=2.5; CfCheck("2.5<=2.5, form 8",CzXLe8(f,0),1); CfCheck("2.5<=2.5, form 9",CzXLe9(f,0),1);
  CfCheck("2.5<=2.5, form 10",CzXLe10(2.5,2.5),1);
  CfCheck("2.5<=-2.5, form 5",CzXLe5(2.5,-2.5),0);
  CfCheck("2.5<=-2.5, form 6",CzXLe6(2.5,-2.5),0);
  f[0]=2.5; f[1]=-2.5; CfCheck("2.5<=-2.5, form 8",CzXLe8(f,0),0); CfCheck("2.5<=-2.5, form 9",CzXLe9(f,0),0);
  CfCheck("2.5<=-2.5, form 10",CzXLe10(2.5,-2.5),0);
  CfCheck("i==f, 0 and -0.0",CzI1(0,-0.0),1);
  CfCheck("i==f, 3 and 3.0",CzI1(3,3.0),1);
  CfCheck("i!=f, 0 and -0.0",CzI2(0,-0.0),0);
  CfCheck("i!=f, 3 and 4.0",CzI2(3,4.0),1);
}
CzTest2;
