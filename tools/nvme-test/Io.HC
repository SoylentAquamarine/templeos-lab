// TempleDrivers only. Single outstanding command per queue.
// 16 entries, 4 KiB pages, 32-bit BAR0, DSTRD=0, one namespace.
U32 *ntreg;
U8 *ntmem;
I64 ntpos[2],ntphase[2],ntid;
Bool NtReady(I64 want)
{
  F64 until_time=tS+6;
  I64 st;
  do {
    st=ntreg[7];
    if (st&2) break;
    if ((st&1)==want) return TRUE;
    Sleep(1);
  } while (tS<until_time);
  "CSTS failure %X\n",st;
  return FALSE;
}

Bool NtCmd(I64 q,I64 op,I64 ns,U8 *buf,I64 a,I64 b=0,I64 c=0)
{
  I64 idx=ntpos[q],v;
  U32 *sq=ntmem+q*8192+idx*64,*cq=ntmem+q*8192+4096+idx*16;
  F64 deadline;
  MemSet(sq,0,64);
  ntid=(ntid+1)&65535;
  sq[0]=(ntid<<16)|op;
  sq[1]=ns;
  sq[6]=buf;
  sq[10]=a;
  sq[11]=b;
  sq[12]=c;
  idx=(idx+1)&15;
  ntreg[1024+2*q]=idx;
  deadline=tS+5;
  do {
    v=cq[3];
    if (((v>>16)&1)==ntphase[q]) {
      if ((v&65535)!=ntid || v>>17 || (cq[2]>>16)!=q) {
        "CQ error q%d op%X %X\n",q,op,v;
        return FALSE;
      }
      ntreg[1025+2*q]=idx;
      ntpos[q]=idx;
      if (!idx) ntphase[q]^=1;
      return TRUE;
    }
    Sleep(1);
  } while (tS<deadline);
  "Timeout q%d op%X CSTS %X\n",q,op,ntreg[7];
  return FALSE;
}

Bool NtReadTest(Bool write_test)
{
  U8 *p=ntmem+16384;
  I64 i,n,sz;
  if (!NtCmd(0,6,0,p,1)) return FALSE;
  "Model %.40s\n",p+24;
  if (p(U32 *)[129]!=1) return FALSE;
  MemSet(p,0,4096);
  if (!NtCmd(0,6,1,p,0)) return FALSE;
  n=*p(I64 *);
  i=128+4*(p[26]&15);
  sz=p[i+2];
  "NS1 %d blocks shift %d\n",n,sz;
  if (n!=262144 || sz!=9 || p[i] || p[i+1] || p[29]&7) return FALSE;
  if (!NtCmd(0,9,0,NULL,7,0)) return FALSE;
  if (!NtCmd(0,5,0,ntmem+12288,0xF0001,1)) return FALSE;
  if (!NtCmd(0,1,0,ntmem+8192,0xF0001,0x10001)) return FALSE;
  for (i=0;i<40;i++) {
    MemSet(p,0xAA,512);
    if (!NtCmd(1,2,1,p,i*(n-1)/39)) return FALSE;
    for (sz=0;sz<512;sz++)
      if (p[sz]) {
        "Nonzero sample %d byte %d\n",i,sz;
        return FALSE;
      }
  }
  "40 reads OK incl first and last\n";
  if (write_test) {
    // Explicit disposable VDI test only. Refuse any occupied sector.
    if (!NtCmd(1,2,1,p,131072)) return FALSE;
    for (i=0;i<512;i++) if (p[i]) return FALSE;
    for (i=0;i<512;i++) p[i]=(i*73+19)&255;
    if (!NtCmd(1,1,1,p,131072)) return FALSE;
    if (!NtCmd(1,0,1,NULL,0)) return FALSE;
    MemSet(p,0,512);
    if (!NtCmd(1,2,1,p,131072)) return FALSE;
    for (i=0;i<512;i++)
      if (p[i]!=((i*73+19)&255)) return FALSE;
    "LBA 131072 write flush read OK\n";
    MemSet(p,0,512);
    if (!NtCmd(1,1,1,p,131072)) return FALSE;
    if (!NtCmd(1,0,1,NULL,0)) return FALSE;
    MemSet(p,255,512);
    if (!NtCmd(1,2,1,p,131072)) return FALSE;
    for (i=0;i<512;i++) if (p[i]) return FALSE;
    "Restored zero sector OK\n";
  }
  return TRUE;
}

U0 NtRun(Bool write_test=FALSE)
{
  I64 cmd=PCIReadU16(0,14,0,4);
  Bool ok=FALSE;
  if (PCIReadU32(0,14,0,0)!=0x4E5680EE ||
      PCIReadU32(0,14,0,16)!=0xF0808000 || cmd!=3) {
    "Unexpected PCI\n"; return;
  }
  ntreg=dev.uncached_alias+0xF0808000;
  if (ntreg[1]!=0x20 || (ntreg[0]&65535)<15 ||
      ntreg[5]&1 || ntreg[7]&3) {
    "Unexpected CAP or busy\n"; return;
  }
  ntmem=CAllocAligned(24576,4096,adam_task);
  if (!ntmem || ntmem(I64)>0x3FFF0000 || ntmem(I64)&4095) {
    "DMA allocation rejected\n"; return;
  }
  ntpos[0]=ntpos[1]=0;
  ntphase[0]=ntphase[1]=1;
  PCIWriteU16(0,14,0,4,cmd|4);
  ntreg[3]=0xFFFFFFFF;
  ntreg[9]=0xF000F;
  ntreg[10]=ntmem;
  ntreg[11]=0;
  ntreg[12]=ntmem+4096;
  ntreg[13]=0;
  ntreg[5]=0x460001;
  if (NtReady(1)) ok=NtReadTest(write_test);
  ntreg[5]=0;
  if (NtReady(0)) {
    PCIWriteU16(0,14,0,4,cmd);
    Free(ntmem);
    "Stopped. Result %d PCI %X\n",ok,PCIReadU16(0,14,0,4);
  } else {
    PCIWriteU16(0,14,0,4,cmd);
    "STOP DMA pages retained\n";
  }
}
NtRun;

