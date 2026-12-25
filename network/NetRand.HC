#help_index "Network"
//NetRand.HC - numbers a stranger can't guess.
//
//WHY: a DNS question or TCP connection is protected only by numbers that an attacker doesn't
//know. TempleOS's own RandU64() is a simple formula mixed with a clock. Someone who sees a few of
//its numbers may work out the next ones. It is fine for games, not for this.
//
//HOW: most processors since about 2012 have a hardware random generator, the RDRAND instruction.
//We use that, and mix in the clock so that we don't rely on one source alone. Without RDRAND
//there is only the clock and TempleOS's generator. Then net_rand_weak is TRUE, and NetRep says so.

U8 *net_rdrand=NULL;	//Machine code, because TempleOS's assembler doesn't know RDRAND
Bool net_rand_weak=TRUE;
U64 net_rand_state=0;

U0 NetRandInit()
{
  CRAXRBCRCXRDX ee;
  U8 *c;
  CPUId(1,&ee);
  net_rand_weak=!Bt(&ee.rcx,30);	//The processor says if it has RDRAND
  if (!net_rand_weak && !net_rdrand) {
    c=MAlloc(19,adam_task->code_heap);
    c[0]=0xB9;	c[1]=10;	c[2]=0;	c[3]=0;	c[4]=0;	//    MOV ECX,10  (ten tries)
    c[5]=0x48;	c[6]=0x0F;	c[7]=0xC7;	c[8]=0xF0;	//@1: RDRAND RAX
    c[9]=0x72;	c[10]=7;				//    JC @2       (it worked)
    c[11]=0xFF;	c[12]=0xC9;				//    DEC ECX
    c[13]=0x75;	c[14]=0xF6;				//    JNZ @1
    c[15]=0x48;	c[16]=0x31;	c[17]=0xC0;		//    XOR RAX,RAX (it never worked)
    c[18]=0xC3;						//@2: RET
    net_rdrand=c;
  }
}
NetRandInit;

public U64 NetRand()
{//64 random bits.
  U64 x,hard=0;
  if (!net_rand_weak) {
    hard=Call(net_rdrand);
    if (!hard)
      net_rand_weak=TRUE;		//The generator failed. Say so from now on.
  }
  net_rand_state+=GetTSC^RandU64^(tS*1000000.0)(I64);
  x=net_rand_state;			//Stir well (the "splitmix64" recipe)
  x=(x^(x>>30))*0xBF58476D1CE4E5B9;
  x=(x^(x>>27))*0x94D049BB133111EB;
  x^=x>>31;
  net_rand_state=x;
  return x^hard;			//As unpredictable as the better of the two
}

public I64 NetRandN(I64 n)
{//0 to n-1
  return (NetRand>>1)%n;
}
