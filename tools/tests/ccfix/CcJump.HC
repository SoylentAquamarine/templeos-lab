//CcJump.HC - loops of every length around the reach of the short jump, 127 bytes. #included by
//CcFix.HC. Up to Calico C 0.15 a loop with F64 and 0<=c<1 in it could jump to a wrong place.
F64 CjTwo(I64 i) {return ToF64(i*2);}

#exe {
  I64 n,m,k;
  for (n=0;n<32;n++)
    for (m=0;m<3;m++) {
      StreamPrint("I64 CjA%d_%d(I64 c) {I64 i,x=0;for (i=0;i<2;i++) {x=x*3+ToI64((0.0+(0<=c<1))*CjTwo(1));",n,m);
      for (k=0;k<n;k++) StreamPrint("x++;");
      for (k=0;k<m;k++) StreamPrint("x+=4;");
      StreamPrint("} return x;}\n");
      StreamPrint("I64 CjB%d_%d(I64 c,F64 f) {I64 x=1;if (f>0.5) {x=x*3+ToI64(f+(0<=c<1)*f);",n,m);
      for (k=0;k<n;k++) StreamPrint("x++;");
      for (k=0;k<m;k++) StreamPrint("x+=4;");
      StreamPrint("} return x;}\n");
    }
};

U0 CjTest()
{
  I64 bad_a=0,bad_b=0,k;
#exe {
  I64 n,m;
  for (n=0;n<32;n++)
    for (m=0;m<3;m++) {
      StreamPrint("k=%d;",n+4*m);
      StreamPrint("if (CjA%d_%d(0)!=4*(k+2) || CjA%d_%d(1)!=4*k) bad_a++;",n,m,n,m);
      StreamPrint("if (CjB%d_%d(0,2.0)!=k+7 || CjB%d_%d(1,2.0)!=k+5 || CjB%d_%d(0,0.5)!=1) bad_b++;\n",n,m,n,m,n,m);
    }
};
  CfCheck("loops of 96 lengths",bad_a,0);
  CfCheck("conditions of 96 lengths",bad_b,0);
}
CjTest;
