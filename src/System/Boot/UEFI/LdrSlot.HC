// Only the disk behind our own volume can supply C. Never enumerate disks
// or search by serial: a clone may have the very same record.
#include "::/System/Boot/SlotRec.HC"

class CLdrSlot
{
  CEfiDiskIo *io;
  U64i base;
  U32i id,serial;
  U8 *left,*right,*out;
  U64i lone; //Only one copy could be read
};

U64i LdrSlotRead(CLdrSlot *s,U64i at,U8 *buf)
{//Keep the original media ID. A replacement disk must force an error.
  CEfiDiskIo *io=s->io;
  CEfiDiskMedia *m=io->Media;
  if (at>m->LastBlock)
    return 0;
  return !(*io->ReadBlocks)(io,s->id,at,SR_SIZE,buf);
}

U64i LdrSlotFat(U8 *b,U64i size)
{//Only the reserved area layout made by mkfs.fat or FAT32Fmt. The latter
 //has no backup. Neither FSInfo nor its backup may overlap a record.
  U64i spc=b[13],total=*(b+32)(U32i *),fat=*(b+36)(U32i *);
  U64i backup=*(b+50)(U16i *),root=*(b+44)(U32i *),clusters;
  if (*(b+510)(U16i *)!=0xAA55 || *(b+11)(U16i *)!=512 ||
        *(b+14)(U16i *)!=32 || b[16]!=2 || *(b+17)(U16i *) ||
        *(b+19)(U16i *) || *(b+22)(U16i *) || *(b+42)(U16i *) ||
        *(b+48)(U16i *)!=1 || (backup && backup!=6) || b[66]!=0x29)
    return 0;
  if (!spc || spc>128 || (spc&(spc-1)) || total>size || !fat ||
        total<=32+2*fat)
    return 0;
  clusters=(total-32-2*fat)/spc;
  if (clusters<65525 || clusters>0x0FFFFFEE || clusters+2>fat*128)
    return 0;
  return root>=2 && root<clusters+2;
}

U64i LdrSlotFind(CLdrSlot *s)
{
  CLdr *l=LDR;
  CEfiBoot *bs=l->bs;
  CEfiDiskIo *io;
  CEfiDiskMedia *m;
  EFI_HANDLE disk;
  U8 *path,*part,*p=l->slot_buf,*rest=p,*b;
  U64i n,size,base,last,align;
  if ((*bs->HandleProtocol)(l->volume,EFI_GUID_DEVICE_PATH,&path) || !path)
    return 0;
  part=PathPartition(path);
  if (!part || part==path || *(part+2)(U16i *)!=42 ||
        *(part+42)(U32i *)!=0x0004FF7F)
    return 0;
  n=part-path;
  if (n>1024)
    return 0;
  LdrCopy(p,path,n);
  LdrCopy(p+n,part+42,4);
  // LocateDevicePath may succeed on a shorter prefix. Require the end.
  if ((*bs->LocateDevicePath)(EFI_GUID_BLOCK_IO,&rest,&disk) || rest!=p+n ||
        (*bs->HandleProtocol)(disk,EFI_GUID_BLOCK_IO,&io) || !io || !io->Media)
    return 0;
  m=io->Media;
  align=m->IoAlign;
  last=m->LastBlock;
  if (!m->MediaPresent || m->LogicalPartition || m->BlockSize!=512 ||
        align>4096 || (align && (align&(align-1))) || last>>63)
    return 0;
  s->io=io;
  s->id=m->MediaId;
  b=(p(U64i)+4095)&~4095;
  s->out=b;
  s->left=b+4096;
  s->right=b+8192;
  if (!LdrSlotRead(s,0,b) || *(b+510)(U16i *)!=0xAA55)
    return 0;
  if (b[450]==0xEE) {
    // GPT: firmware's hard drive node names the loader partition itself.
    if (part[40]!=2 || part[41]!=2 || !*(part+4)(U32i *))
      return 0;
    base=*(part+8)(U64i *);
    size=*(part+16)(U64i *);
    if (base<34 || base>>63 || size>>63)
      return 0;
  } else {
    if (part[40]!=1 || (b[450]!=0x0B && b[450]!=0x0C))
      return 0;
    base=*(b+454)(U32i *);
    size=*(b+458)(U32i *);
  }
  // Subtract only after checking the start. LastBlock is inclusive.
  if (!base || base>last || size<32 || size-1>last-base ||
        !LdrSlotRead(s,base,b) || !LdrSlotFat(b,size))
    return 0;
  s->base=base;
  s->serial=*(b+67)(U32i *);
  // One copy is enough. Fill the other with what is neither valid nor empty.
  s->lone=0;
  n=2;
  if (!LdrSlotRead(s,base+SR_FIRST,s->left)) {
    s->lone=1;
    n--;
    for (size=0;size<SR_SIZE;size++) s->left[size]=0xFF;
  }
  if (!LdrSlotRead(s,base+SR_SECOND,s->right)) {
    s->lone=1;
    n--;
    for (size=0;size<SR_SIZE;size++) s->right[size]=0xFF;
  }
  return n;
}

U64i LdrSlotWrite(CLdrSlot *s,U64i action)
{//Only replace the older copy. Keep the proposed bytes separate and
 //reread both copies before trusting the choice. Never retry on error.
  CEfiDiskIo *io=s->io;
  CEfiDiskMedia *m=io->Media;
  U8 *l=s->left,*r=s->right,*out=s->out,*check=l;
  U64i serial=s->serial,which=SlotOverwrite(l,r,serial),at=s->base+SR_FIRST;
  if (m->ReadOnly || which>SR_RIGHT ||
        !SlotNext(l,r,serial,action,0,0,out))
    return 0;
  if (which==SR_RIGHT) {
    at=s->base+SR_SECOND;
    check=r;
  }
  if ((*io->WriteBlocks)(io,s->id,at,SR_SIZE,out) ||
        (*io->FlushBlocks)(io) ||
        !LdrSlotRead(s,s->base+SR_FIRST,l) ||
        !LdrSlotRead(s,s->base+SR_SECOND,r) ||
        !BytesSame(check,out,SR_SIZE))
    return 0;
  return SlotChoose(l,r,serial)==which;
}

U0 LdrKernelDrop()
{
  CLdr *l=LDR;
  if (l->kernel_pages) {
    (*l->bs->FreePages)(l->kernel_base,l->kernel_pages);
    l->kernel_pages=0;
  }
}

CHAR16 *LdrSlotKernel(CEfiFile *f)
{
  CLdr *l=LDR;
  CHAR16 *bad=LdrKernelRead(f);
  (*f->Close)(f);
  if (!bad)
    bad=LdrKernelCheck(l->kernel_at);
  if (bad)
    LdrKernelDrop;
  return bad;
}

U64i LdrSlotLoad(U64i mode)
{//Returns the old kernel-only TRYNEW flag. A slot trial must arm earlier,
 //while the log can still be saved. The kernel sees only slot trials.
  CLdr *l=LDR;
  CLdrSlot s;
  CEfiFile *f;
  CHAR16 *why=L"record unavailable",*bad;
  U8 *p;
  U64i slot=SR_A,which,plan,busy=0,trying=0,trial=0,allow_a=0,allow_b=0;
  l->inf.mode|=LDRm_LAYOUT|LDRm_HALF;
  // The kernel believes the handoff's flags only next to LDR_SIG. Without it
  // it would take A's folder for B's kernel, and that mix crashes.
  if (!l->inf.sig) {
    why=L"no picture handoff";
    // B can't run then. Nor may A, if an update has begun to overwrite it.
    if (LdrSlotFind(&s)) {
      which=SlotChoose(s.left,s.right,s.serial);
      p=s.left;
      if (which==SR_RIGHT)
        p=s.right;
      if (which==SR_LEFT || which==SR_RIGHT) {
        if (p[SR_OFF_ACTIVE]!=SR_A && (s.lone ||
              p[SR_OFF_STATE]!=SR_SETTLED || !SlotKnown(p,SR_A)))
          LdrFail(L"No picture for B, and A is not a settled system",which);
        if (s.lone || p[SR_OFF_STATE]!=SR_SETTLED)
          busy=1;
      }
    }
  } else if (LdrSlotFind(&s)) {
    l->inf.mode|=LDRm_SLOT_OK;
    which=SlotChoose(s.left,s.right,s.serial);
    plan=SlotBoot(s.left,s.right,s.serial);
    if (!plan)
      why=L"damaged record";
    else if (which==SR_LEGACY)
      why=L"legacy";
    else if (s.lone) {
      // The other copy may be the newer one. The active system of this one is
      // whole in any case. But no try, which may have failed already, no other
      // system, which may be half overwritten, and no writing.
      p=s.left;
      if (which==SR_RIGHT)
        p=s.right;
      slot=p[SR_OFF_ACTIVE];
      busy=1;
      why=L"one copy of the record can't be read";
    } else {
      p=s.left;
      if (which==SR_RIGHT)
        p=s.right;
      //Snapshot before START or FAIL can replace the record buffers.
      if (p[SR_OFF_STATE]==SR_SETTLED && SlotKnown(p,SR_A))
        allow_a=1;
      if (p[SR_OFF_STATE]==SR_SETTLED && SlotKnown(p,SR_B))
        allow_b=1;
      slot=plan;
      why=L"settled";
      if (plan&SR_MARK) {
        busy=1;
        slot=p[SR_OFF_ACTIVE];
        why=L"try pending, not a normal start";
        if (l->no_trials)
          why=L"try pending, layout error";
        else if (mode==1) { //The Command Prompt has no desktop, and SlotWatch would call the new system bad
          trial=plan&~SR_MARK;
          f=LdrKernelOpen(0,trial==SR_B,1);
          why=L"trial kernel unavailable";
          // Read and validate before consuming the try.
          if (f && !LdrSlotKernel(f)) {
            why=L"START not verified";
            if (LdrSlotWrite(&s,SR_START)) {
              slot=trial;
              l->inf.mode|=LDRm_SLOT_TRY;
              why=L"START verified";
            } else
              LdrKernelDrop;
          }
        }
      } else if (p[SR_OFF_STATE]==SR_STARTED) {
        busy=1;
        why=L"previous try failed, FAIL not verified";
        if (LdrSlotWrite(&s,SR_FAIL))
          why=L"previous try failed, FAIL verified";
      }
    }
  }
  if (!l->no_trials && !busy && slot==SR_A)
    trying=LdrTryNew;
  LdrPuts(L"\nLoading kernel...\n");
  if (!(l->inf.mode&LDRm_SLOT_TRY)) {
    if (trying)
      allow_b=0;
    f=LdrKernelOpen(trying,slot==SR_B,slot==SR_B || allow_b);
    bad=0;
    if (f)
      bad=LdrSlotKernel(f);
    if (slot==SR_B && (!f || bad)) {
      if (!allow_a)
        LdrFail(L"Kernel B unusable and A is not a settled system",slot);
      LdrPuts(L"Active KernelB.BIN.C unavailable, falling back to A\n");
      slot=SR_A;
      f=LdrKernelOpen(0,0,0);
      bad=LdrSlotKernel(f);
    } else if (allow_b && (!f || bad)) {
      // B is whole too: the record forgets it before anything of it is changed.
      LdrPuts(L"Active Kernel.BIN.C unavailable, falling back to B\n");
      slot=SR_B;
      f=LdrKernelOpen(0,1,0);
      bad=LdrSlotKernel(f);
    }
    if (bad)
      LdrFail(bad,l->bad);
  }
  if (l->boot_dir)
    LdrPuts(L"Kernel from Boot\n");
  if (slot==SR_B) {
    l->inf.mode|=LDRm_SLOT_B;
    LdrPuts(L"Slot B: ");
  } else
    LdrPuts(L"Slot A: ");
  LdrPuts(why);
  if (l->inf.mode&LDRm_SLOT_TRY) {
    if (LdrDogArm(300))
      LdrPuts(L", watchdog armed");
    else
      LdrPuts(L", no watchdog here");
  }
  LdrPuts(L"\n");
  return trying;
}
