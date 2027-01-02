//Where && and || stop early, and where both sides run. As the whole test of if, while, do and for, and in
//brackets and behind ! there, the right side runs only when the left one doesn't decide. Everywhere else, where the
//result is a value, both sides always run: also in brackets inside an if, when something is then done with the value.
I64 ao_n,ao_a[2];

I64 AoHit(I64 v)
{
  ao_n++;
  return v;
}

I64 AoId(I64 v)
{
  return v;
}

I64 AoRetAnd() { return AoHit(0) && AoHit(1); }
I64 AoRetOr()  { return AoHit(1) || AoHit(0); }
I64 AoRetNot() { return !(AoHit(0) && AoHit(1)); }

U0 AoRan(U8 *name,I64 want)
{
  CfCheck(name,ao_n,want);
  ao_n=0;
}

U0 AoValues()
{
  I64 x,y=AoHit(0) && AoHit(1);
  AoRan("and as first value",2);
  CfCheck("and as first value: result",y,0);
  CfCheck("and returned: result",AoRetAnd,0);
  AoRan("and returned",2);
  CfCheck("or returned: result",AoRetOr,1);
  AoRan("or returned",2);
  CfCheck("not and returned: result",AoRetNot,1);
  AoRan("not and returned",2);
  x=AoHit(0) && AoHit(1);
  AoRan("and assigned",2);
  CfCheck("and assigned: result",x,0);
  x=AoHit(1) || AoHit(0);
  AoRan("or assigned",2);
  CfCheck("or assigned: result",x,1);
  x=AoHit(0) && AoHit(1) && AoHit(1);
  AoRan("three ands assigned",3);
  x=AoHit(1) || AoHit(0) && AoHit(1);
  AoRan("or with and assigned",3);
  x=(AoHit(0) && AoHit(1)) || AoHit(0);
  AoRan("brackets assigned",3);
  AoId(AoHit(0) && AoHit(1));
  AoRan("and as argument",2);
  ao_a[AoHit(0) && AoHit(1)]=7;
  AoRan("and as index",2);
  CfCheck("and as index: result",ao_a[0],7);
  switch (AoHit(0) && AoHit(1)) {
    case 0: x=3; break;
    case 1: x=4; break;
  }
  AoRan("and in switch",2);
  CfCheck("and in switch: result",x,3);
}

U0 AoConditions()
{
  I64 x=0;
  if (AoHit(0) && AoHit(1)) x=1;
  AoRan("if and",1);
  if (AoHit(1) || AoHit(0)) x=2;
  AoRan("if or",1);
  CfCheck("if: result",x,2);
  if (AoHit(1) && AoHit(1)) x=3;
  AoRan("if and, left is true",2);
  while (AoHit(0) && AoHit(1)) x=9;
  AoRan("while and",1);
  do x=4; while (AoHit(0) && AoHit(1));
  AoRan("do while and",1);
  for (;AoHit(0) && AoHit(1);) x=9;
  AoRan("for and",1);
  if (!(AoHit(0) && AoHit(1))) x=5;
  AoRan("if not and",1);
  CfCheck("if not and: result",x,5);
  if ((AoHit(0) && AoHit(1)) || AoHit(0)) x=9;
  AoRan("if brackets",2);
  if (AoHit(1) && (AoHit(1) || AoHit(0))) x=6;
  AoRan("if nested",2);
  if (AoHit(1) && !(AoHit(0) && AoHit(1))) x=7;
  AoRan("if nested not",2);
  CfCheck("conditions: result",x,7);
}

U0 AoMixed()
{//Inside a condition, but used as a value there
  I64 x=0;
  if (AoId(AoHit(0) && AoHit(1))) x=9;
  AoRan("argument in if",2);
  if ((AoHit(0) && AoHit(1))==0) x++;
  AoRan("compared in if",2);
  if ((AoHit(0) && AoHit(1))+1) x++;
  AoRan("added in if",2);
  if (x=AoHit(0) && AoHit(1)) x=9;
  AoRan("assigned in if",2);
  CfCheck("assigned in if: result",x,0);
  ao_a[0]=5;
  ao_a[1]=0;	//A global of a program isn't cleared
  if (ao_a[AoHit(1) || AoHit(0)]) x=9;
  AoRan("index in if",2);
  CfCheck("index in if: result",x,0);
  if (AoHit(0) && AoId(AoHit(0) && AoHit(1))) x=9;
  AoRan("argument behind and",1);
  CfCheck("mixed: result",x,0);
}

ao_n=0;
AoValues;
AoConditions;
AoMixed;
