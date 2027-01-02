//Argon2.HC - turns a password into 32 bytes, slowly on purpose: whoever steals the file with the results
//must spend as much time and memory on every guess (docs/PROTECTION.md, "Passwords").
//BLAKE2b follows RFC 7693, Argon2id RFC 9106 with one lane. Tested against OpenSSL: tools/tests/accounts_vm.py.
U64 b2_iv[8]={
  0x6A09E667F3BCC908,0xBB67AE8584CAA73B,0x3C6EF372FE94F82B,0xA54FF53A5F1D36F1,
  0x510E527FADE682D1,0x9B05688C2B3E6C1F,0x1F83D9ABFB41BD6B,0x5BE0CD19137E2179};
U8 b2_sigma[160]={	//Rounds 10 and 11 are 0 and 1 again
  0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,
  14,10,4,8,9,15,13,6,1,12,0,2,11,7,5,3,
  11,8,12,0,5,2,15,13,10,14,3,6,7,1,9,4,
  7,9,3,1,13,12,11,14,2,6,5,10,4,0,15,8,
  9,0,5,7,2,4,10,15,14,1,11,12,6,8,3,13,
  2,12,6,10,0,11,8,3,4,13,7,5,15,14,1,9,
  12,5,1,15,14,13,4,10,0,7,6,3,9,2,8,11,
  13,11,7,14,12,1,3,9,5,0,15,4,8,6,2,10,
  6,15,14,9,11,3,0,8,12,2,13,7,1,4,10,5,
  10,2,8,4,7,6,1,5,15,11,9,14,3,12,13,0};
U8 b2_mix[32]={	//Which four words are mixed: the columns, then the diagonals
  0,4,8,12, 1,5,9,13, 2,6,10,14, 3,7,11,15,
  0,5,10,15, 1,6,11,12, 2,7,8,13, 3,4,9,14};

class CBlake2
{
  U64 h[8],v[16],m[16];
  I64 n,total,size;
};

U0 B2Blk(CBlake2 *c,Bool last)
{
  U64 *v=c->v,*m=c->m,a,b,x,d;
  I64 i,j;
  U8 *s,*g;
  for (i=0;i<8;i++) {
    v[i]=c->h[i];
    v[i+8]=b2_iv[i];
  }
  v[12]^=c->total;
  if (last) v[14]=~v[14];
  for (i=0;i<12;i++) {
    s=b2_sigma+16*(i%10);
    g=b2_mix;
    for (j=0;j<8;j++) {
      a=v[g[0]];
      b=v[g[1]];
      x=v[g[2]];
      d=v[g[3]];
      a+=b+m[*s++];
      d^=a;
      d=(d>>32)|(d<<32);
      x+=d;
      b^=x;
      b=(b>>24)|(b<<40);
      a+=b+m[*s++];
      d^=a;
      d=(d>>16)|(d<<48);
      x+=d;
      b^=x;
      b=(b>>63)|(b<<1);
      v[g[0]]=a;
      v[g[1]]=b;
      v[g[2]]=x;
      v[g[3]]=d;
      g+=4;
    }
  }
  for (i=0;i<8;i++) c->h[i]^=v[i]^v[i+8];
}

U0 B2Init(CBlake2 *c,I64 size)
{//size: 1 to 64 bytes will come out
  MemSet(c,0,sizeof(CBlake2));
  MemCpy(c->h,b2_iv,64);
  c->h[0]^=0x01010000|size;
  c->size=size;
}

U0 B2Upd(CBlake2 *c,U8 *d,I64 len)
{
  I64 k;
  U8 *to;
  while (len>0) {
    if (c->n==128) {	//Only when more follows: the last block is done differently
      B2Blk(c,FALSE);
      c->n=0;
    }
    k=MinI64(len,128-c->n);
    to=c->m;
    MemCpy(to+c->n,d,k);
    c->n+=k;
    c->total+=k;
    d+=k;
    len-=k;
  }
}

U0 B2U32(CBlake2 *c,I64 x)
{
  B2Upd(c,&x,4);
}

U0 B2Fin(CBlake2 *c,U8 *out)
{
  U8 *to=c->m;
  MemSet(to+c->n,0,128-c->n);
  B2Blk(c,TRUE);
  MemCpy(out,c->h,c->size);
  MemSet(c,0,sizeof(CBlake2));	//Nothing of a password stays behind
}

U0 A2Long(CBlake2 *c,U8 *d,I64 len,U8 *out,I64 size)
{//RFC 9106 3.3: any size from a hash of at most 64 bytes
  U8 h[64];
  I64 n=size;
  if (n>64) n=64;
  B2Init(c,n);
  B2U32(c,size);
  B2Upd(c,d,len);
  B2Fin(c,h);
  while (size>64) {
    MemCpy(out,h,32);
    out+=32;
    size-=32;
    n=size;
    if (n>64) n=64;
    B2Init(c,n);
    B2Upd(c,h,64);
    B2Fin(c,h);
  }
  MemCpy(out,h,size);
  MemSet(h,0,64);
}

U0 A2Mix(U64 *v,I64 one,I64 two)
{//16 words, mixed as in BLAKE2b but with multiplications. Word i is at v[(i/2)*two+(i&1)*one]
  U64 *pa,*pb,*pc,*pd,a,b,c,d;
  I64 i;
  U8 *g=b2_mix;
  for (i=0;i<8;i++) {
    pa=v+(g[0]>>1)*two+(g[0]&1)*one;
    pb=v+(g[1]>>1)*two+(g[1]&1)*one;
    pc=v+(g[2]>>1)*two+(g[2]&1)*one;
    pd=v+(g[3]>>1)*two+(g[3]&1)*one;
    a=*pa;
    b=*pb;
    c=*pc;
    d=*pd;
    a+=b+2*(a&0xFFFFFFFF)*(b&0xFFFFFFFF);
    d^=a;
    d=(d>>32)|(d<<32);
    c+=d+2*(c&0xFFFFFFFF)*(d&0xFFFFFFFF);
    b^=c;
    b=(b>>24)|(b<<40);
    a+=b+2*(a&0xFFFFFFFF)*(b&0xFFFFFFFF);
    d^=a;
    d=(d>>16)|(d<<48);
    c+=d+2*(c&0xFFFFFFFF)*(d&0xFFFFFFFF);
    b^=c;
    b=(b>>63)|(b<<1);
    *pa=a;
    *pb=b;
    *pc=c;
    *pd=d;
    g+=4;
  }
}

U0 A2Blk(U64 *out,U64 *x,U64 *y,U64 *r,Bool add)
{//One block of 1024 bytes from two others. r: room for one. add: mix it into what is in out
  I64 i;
  for (i=0;i<128;i++) r[i]=x[i]^y[i];
  if (add)
    for (i=0;i<128;i++) out[i]^=r[i];
  else
    MemCpy(out,r,1024);
  for (i=0;i<8;i++) A2Mix(r+16*i,1,2);
  for (i=0;i<8;i++) A2Mix(r+2*i,1,16);
  for (i=0;i<128;i++) out[i]^=r[i];
}

#define A2_MEM_MIN	8
#define A2_MEM_MAX	0x10000
#define A2_ROUNDS_MAX	16
Bool Argon2id(U8 *pass,I64 pass_len,U8 *salt,I64 salt_len,I64 mem,I64 rounds,U8 *out,I64 size)
{//mem: in KiB. FALSE: no memory for it, or numbers out of range. It lets others work in between
  CBlake2 c;
  U8 h[72];
  U64 *b,*r,*zero,*in,*addr,*prev,j;
  I64 q,sl,round,s,i,cur,area,ref,start,n=0;
  if (!(A2_MEM_MIN<=mem<=A2_MEM_MAX) || !(1<=rounds<=A2_ROUNDS_MAX) || !(4<=size<=1024) ||
	!(0<=pass_len<=0xFFFFFFFF) || !(0<=salt_len<=0xFFFFFFFF)) return FALSE;	//The lengths are hashed as 32 bits
  q=mem&~3;
  sl=q>>2;
  b=NULL;
  try
    b=MAlloc((q+4)*1024);
  catch
    Fs->catch_except=TRUE;
  if (!b) return FALSE;
  r=b+q*128;
  zero=r+128;
  in=zero+128;
  addr=in+128;
  MemSet(r,0,4096);
  B2Init(&c,64);
  B2U32(&c,1);
  B2U32(&c,size);
  B2U32(&c,mem);
  B2U32(&c,rounds);
  B2U32(&c,0x13);
  B2U32(&c,2);	//The "id"
  B2U32(&c,pass_len);
  B2Upd(&c,pass,pass_len);
  B2U32(&c,salt_len);
  B2Upd(&c,salt,salt_len);
  B2U32(&c,0);
  B2U32(&c,0);
  B2Fin(&c,h);
  MemSet(h+64,0,8);
  A2Long(&c,h,72,b,1024);
  h[64]=1;
  A2Long(&c,h,72,b+128,1024);
  for (round=0;round<rounds;round++)
    for (s=0;s<4;s++) {
      MemSet(in,0,1024);
      in[0]=round;
      in[2]=s;
      in[3]=q;
      in[4]=rounds;
      in[5]=2;
      for (i=0;i<sl;i++) {
	if (!round && s<2 && (!(i&127))) {	//Here nobody can tell from the memory used what the password is
	  in[6]++;
	  A2Blk(addr,zero,in,r,FALSE);
	  A2Blk(addr,zero,addr,r,FALSE);
	}
	cur=s*sl+i;
	if (round || cur>=2) {
	  if (cur) prev=b+(cur-1)*128;
	  else prev=b+(q-1)*128;
	  if (!round && s<2) j=addr[i&127];
	  else j=*prev;
	  j&=0xFFFFFFFF;
	  start=0;
	  if (!round) area=cur-1;
	  else {
	    area=q-sl+i-1;
	    if (s<3) start=(s+1)*sl;
	  }
	  j=((j*j)>>32)&0xFFFFFFFF;	//Shifts bind tighter than * here
	  ref=(start+area-1-((area*j)>>32))%q;
	  A2Blk(b+cur*128,prev,b+ref*128,r,round!=0);
	  if (!(++n&63)) Yield;
	}
      }
    }
  A2Long(&c,b+(q-1)*128,1024,out,size);
  MemSet(b,0,(q+4)*1024);
  MemSet(h,0,72);
  Free(b);
  return TRUE;
}
;
