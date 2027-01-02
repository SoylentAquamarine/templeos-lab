//A long job for the test worker (worker_jobs.py, "soak"): all processors and the disk, for SK_SECS seconds.
//Processor 0 writes, reads, compares and deletes files. Each processor fills, packs and unpacks memory.
//Everything is worked out again from its seed before it is compared. It stays in C:/Temp/Soak.
#define SK_FILES	40
#define SK_BIG	300000
I64 sk_stop=0,sk_bad=0,sk_files=0,sk_kb=0,sk_packs=0,sk_left=0,sk_size[SK_FILES],sk_seed[SK_FILES];

I64 SkNext(I64 *s)
{
  *s=*s*6364136223846793005+1442695040888963407;
  return *s>>33&0x7FFFFFFF;
}

U0 SkFill(U8 *b,I64 n,I64 seed)
{//Half of them noise, half of them text that packs well
  I64 i,s=seed,k=0,same=seed&1;
  for (i=0;i<n;i++) {
    if (same) {
      if (!(i&63)) k=SkNext(&s);
      b[i]='a'+(k+(i&7))%26;
    } else b[i]=SkNext(&s);
  }
}

Bool SkSame(U8 *b,I64 n,I64 seed)
{
  U8 *c=MAlloc(n+1);
  I64 i;
  SkFill(c,n,seed);
  for (i=0;i<n && b[i]==c[i];i++);
  Free(c);
  return i==n;
}

U0 SkWrong(U8 *what,I64 a,I64 b)
{
  lock sk_bad++;
  if (sk_bad<=10) "FAIL %s: %d %d\n",what,a,b;
}

U0 SkPackOnce(I64 *s)
{
  I64 n=SkNext(s)%SK_BIG+1,seed=SkNext(s);
  U8 *b=MAlloc(n+1),*d;
  CArcCompress *a;
  SkFill(b,n,seed);
  a=CompressBuf(b,n);
  Free(b);
  if (a->expanded_size!=n) SkWrong("packed size",a->expanded_size,n);
  else {
    d=ExpandBuf(a);
    if (!SkSame(d,n,seed)) SkWrong("packed and unpacked, size and seed",n,seed);
    Free(d);
  }
  Free(a);
  lock sk_packs++;
}

U0 SkPacker(I64 seed)
{//A task on each other processor
  I64 s=seed;
  while (!sk_stop) {
    SkPackOnce(&s);
    Yield;
  }
  lock sk_left--;
}

U0 SkFile(I64 *s)
{
  I64 i=SkNext(s)%SK_FILES,n,got;
  U8 *b,*name=MStrPrint("C:/Temp/Soak/F%d.DAT",i);
  if (sk_size[i]<0) {	//Not there: make it
    n=SkNext(s)%SK_BIG+1;
    sk_seed[i]=SkNext(s);
    b=MAlloc(n+1);
    SkFill(b,n,sk_seed[i]);
    if (FileWrite(name,b,n)) sk_size[i]=n;
    else SkWrong("not written, file and size",i,n);
    Free(b);
    sk_kb+=n>>10;
  } else {
    got=0;
    b=FileRead(name,&got);
    if (!b || got!=sk_size[i]) SkWrong("read size, and wanted",got,sk_size[i]);
    else if (!SkSame(b,got,sk_seed[i])) SkWrong("file is different, number and size",i,got);
    Free(b);
    sk_kb+=got>>10;
    if (SkNext(s)&1) {
      if (Del(name,FALSE,FALSE,FALSE)!=1) SkWrong("not deleted, file",i,0);
      else if (FileFind(name)) SkWrong("still there, file",i,0);
      sk_size[i]=-1;
    }
  }
  Free(name);
  sk_files++;
}

U0 Soak(I64 seed,I64 secs)
{
  I64 i,s=seed,end=cnts.jiffies+secs*JIFFY_FREQ;
  U8 *name;
  DirMk("C:/Temp");
  DirMk("C:/Temp/Soak");
  Del("C:/Temp/Soak/*",FALSE,FALSE,FALSE);
  for (i=0;i<SK_FILES;i++) sk_size[i]=-1;
  for (i=1;i<mp_cnt;i++) {
    lock sk_left++;
    Spawn(&SkPacker,(seed+i)(U8 *),"SoakPacker",i,Fs);
  }
  while (cnts.jiffies<end && sk_bad<10) {
    SkFile(&s);
    if (!(sk_files&3)) SkPackOnce(&s);
    Yield;
  }
  sk_stop=TRUE;
  end=cnts.jiffies+20*JIFFY_FREQ;
  while (sk_left && cnts.jiffies<end) Sleep(10);
  if (sk_left) SkWrong("processors that didn't come back",sk_left,0);
  for (i=0;i<SK_FILES;i++)
    if (sk_size[i]>=0) {
      name=MStrPrint("C:/Temp/Soak/F%d.DAT",i);
      if (Del(name,FALSE,FALSE,FALSE)!=1) SkWrong("not deleted at the end, file",i,0);
      Free(name);
    }
  Del("C:/Temp/Soak",FALSE,TRUE,FALSE);
  "%d file steps, %d MB, %d packed and unpacked, %d processors, %d wrong\n",sk_files,sk_kb>>10,sk_packs,mp_cnt,sk_bad;
  if (!sk_bad) "end of soak\n";
}
