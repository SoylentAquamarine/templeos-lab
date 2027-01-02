// CalicOS loader: the firmware's memory map in the form the kernel reads, and
// everything else the kernel is told.
//
// Nothing here calls the firmware except LdrMapAlloc, LdrMapGet and LdrMapLog,
// so LdrMapBuild and LdrHandoff can also run after ExitBootServices.

U64i LdrRangeType(U64i t)
{//UEFI memory type to E820's: 1 usable, 2 reserved, 3 and 4 ACPI, 5 broken.
  // Loader and boot services memory is free once CalicOS runs.
  if (1<=t<=4 || t==EFI_CONVENTIONAL_MEMORY)
    return 1;
  if (t==EFI_ACPI_RECLAIM_MEMORY)
    return 3;
  if (t==EFI_ACPI_NVS_MEMORY)
    return 4;
  if (t==EFI_UNUSABLE_MEMORY)
    return 5;
  return 2; //Runtime services, and any type we don't know
}

U64i LdrMapJoin(CLdrE820 *r,U64i n)
{//Join neighbours of the same type in a sorted list. Returns how many are left.
  CLdrE820 *a;
  U64i i,j=0;
  for (i=0;i<n;i++) {
    a=&r[i];
    if (j && r[j-1].type==a->type && r[j-1].base+r[j-1].len==a->base)
      r[j-1].len+=a->len;
    else {
      if (i!=j)
        LdrCopy(&r[j],a,sizeof(CLdrE820));
      j++;
    }
  }
  return j;
}

U64i LdrMapBuild(U8 *map,U64i size,U64i stride,U8 *k)
{//Fill in the kernel's E820 and E801 tables. Returns the end of physical
 //memory. Also sets l->ranges, low_top, map_lost and map_cut.
 //Step by STRIDE: firmware may make its entries longer than the class.
  CLdr *l=LDR;
  CLdrE820 *r=&l->range[0],*a;
  CEfiMemory *m;
  U64i n=0,i,j,small,top=0,end;
  l->map_lost=0;
  l->map_cut=0;
  if (stride<sizeof(CEfiMemory)) { //Not a map. No entries, and no endless loop
    stride=sizeof(CEfiMemory);
    size=0;
  }

  // Take the ranges in, sorted by address. Device registers aren't memory.
  // No room: join what is there, and go on. A laptop's firmware gave 299 pieces
  // that are a few ranges; the last 43, with all memory above 4 GB, were lost.
  for (i=0;i+stride<=size;i+=stride) {
    m=map+i;
    if (m->Type!=EFI_MMIO && m->Type!=EFI_MMIO_PORTS) {
      if (n==LDR_RANGES)
        n=LdrMapJoin(r,n);
      if (n<LDR_RANGES) {
        for (j=n;j && r[j-1].base>m->PhysicalStart;j--)
          LdrCopy(&r[j],&r[j-1],sizeof(CLdrE820));
        a=&r[j];
        a->base=m->PhysicalStart;
        a->len=m->NumberOfPages<<12;
        a->type=LdrRangeType(m->Type);
        n++;
      } else
        l->map_lost++;
    }
  }

  n=LdrMapJoin(r,n);
  l->ranges=n;

  // Too many for the kernel's table (Apple has dozens): first join touching
  // ranges that aren't usable, as reserved. Then leave out the smallest of
  // those, since what isn't in the table isn't used either. Never let a usable
  // range grow or shrink: that once hid all RAM below 2.7 GB on a MacBook Pro.
  while (n>LDR_E820_MAX) {
    small=0;
    for (i=1;i<n && !small;i++)
      if (r[i].type!=1 && r[i-1].type!=1 && r[i-1].base+r[i-1].len==r[i].base)
        small=i;
    if (small) {
      r[small-1].len+=r[small].len;
      if (r[small-1].type!=r[small].type)
        r[small-1].type=2;
    } else {
      small=n;
      for (i=0;i+1<n;i++) //Not the last one: it is the end of memory
        if (r[i].type!=1 && (small==n || r[i].len<r[small].len))
          small=i;
      if (small==n) { //All usable: the kernel can't have the rest
        for (i=LDR_E820_MAX;i<n;i++)
          if (r[i].type==1) //The last one may be another type
            l->map_cut++;
        n=LDR_E820_MAX;
      }
    }
    if (small<n) {
      for (i=small;i+1<n;i++)
        LdrCopy(&r[i],&r[i+1],sizeof(CLdrE820));
      n--;
    }
  }

  // Also the zero that ends the table, and the place for the partition.
  LdrFill(k+LDRK_E820,0,LDR_E820_INFO*sizeof(CLdrE820));
  LdrCopy(k+LDRK_E820,r,n*sizeof(CLdrE820));

  // E801 has the KB from 1 MB up to 16 MB, only as far as it is all free (the
  // kernel's first code pool is there), and the blocks of 64 KB from 16 MB up.
  l->low_top=LDR_LOW_CLEAR;
  j=0;
  for (i=0;i<n;i++) {
    end=r[i].base+r[i].len;
    if (end>top)
      top=end;
    if (r[i].type==1) {
      if (r[i].base<=l->low_top && end>l->low_top)
        l->low_top=end;
      if (r[i].base<=LDR_LOW_CLEAR_END && end>LDR_LOW_CLEAR_END)
        j=(end-LDR_LOW_CLEAR_END)>>16;
    }
  }
  if (l->low_top>LDR_LOW_CLEAR_END)
    l->low_top=LDR_LOW_CLEAR_END;
  if (j>0xFFFF)
    j=0xFFFF;
  *(k+LDRK_E801)(U16i *)=(l->low_top-LDR_LOW_CLEAR)>>10;
  *(k+LDRK_E801+2)(U16i *)=j;
  return top;
}

U0 LdrHandoff(U8 *k,U64i mode,U8 *map,U64i size,U64i stride)
{//Everything the kernel's 16-bit start would have found out through the BIOS.
 //K is the kernel in memory. The addresses written are those at 0x7C00, where
 //it runs, so K may also be a copy elsewhere.
  CLdr *l=LDR;
  U64i base=LDR_KERNEL_AT+LDRK_FILE_HDR,i; //SYS_KERNEL
  U8 *g;
  *(k+LDRK_BOOT_SRC)(U32i *)=LDR_SRC_HARDDRV;
  *(k+LDRK_BOOT_BLK)(U32i *)=mode;
  i=LDR_RUN_16BIT;
  if (l->inf.sig)
    i|=LDR_RUN_VGA;
  *(k+LDRK_RUN_LEVEL)(U32i *)=i;
  *(k+LDRK_BOOT_BASE)(U32i *)=base;
  *(k+LDRK_PATCH_BASE)(U32i *)=LDR_KERNEL_AT+*(k+LDRK_PATCH_OFF)(U64i *);
  *(k+LDRK_PHYS)(U64i *)=LdrMapBuild(map,size,stride,k);
  LdrCopy(k+LDRK_E820+LDR_E820_INFO*sizeof(CLdrE820),&l->inf,
        sizeof(CLdrEfiInfo));
  if (l->part_ok) {
    g=k+LDRK_E820+LDR_E820_PART*sizeof(CLdrE820);
    *g(U32i *)=LDR_PART_SIG;
    LdrCopy(g+4,l->part,16);
    if (l->inf.sig) { //Bits 16 to 30 of the mode word, behind the flags
      g=k+LDRK_E820+LDR_E820_INFO*sizeof(CLdrE820)+4;
      *g(U32i *)=*g(U32i *)|(l->part_at<<16);
    }
  }
  *(k+LDRK_PCI)(U16i *)=256;
  // The boot segments start at the kernel. A descriptor has bits 0-23 of its
  // base in bytes 2-4 and the rest in byte 7.
  for (i=LDRK_BOOT_DS;i<=LDRK_BOOT_CS;i+=0x10) {
    g=k+LDRK_GDT+i;
    g[2]=base;
    g[3]=base>>8;
    g[4]=base>>16;
    g[7]=base>>24;
  }
  *(k+LDRK_GDT_PTR+2)(U64i *)=LDR_KERNEL_AT+LDRK_GDT;
}

CHAR16 *LdrMapAlloc()
{//A buffer with room for the map to grow. Below 4 GB, but not where the
 //kernel wants zeros. Returns like LdrKernelRead.
  CLdr *l=LDR;
  U64i key,s,at=0xFFFFFFFF;
  U32i version;
  l->map_cap=0;
  (*l->bs->GetMemoryMap)(&l->map_cap,0,&key,&l->map_stride,&version);
  l->map_cap+=16*1024;
  if (s=(*l->bs->AllocatePages)(EFI_ALLOCATE_MAX,EFI_LOADER_DATA,
        (l->map_cap+0xFFF)>>12,&at)) {
    l->bad=s;
    return L"map buffer";
  }
  l->map=at;
  if (at<LDR_LOW_CLEAR_END && at+l->map_cap>LDR_LOW_CLEAR) {
    l->bad=at;
    return L"map buffer in low 16 MB";
  }
  return 0;
}

U64i LdrMapGet()
{//The map as it is now, in l->map. Returns the firmware's status.
  CLdr *l=LDR;
  U32i version;
  l->map_size=l->map_cap;
  return (*l->bs->GetMemoryMap)(&l->map_size,l->map,&l->map_key,
        &l->map_stride,&version);
}

U0 LdrMapLog(U8 *k,U64i top)
{//What the kernel gets, for computers that fail later.
  CLdr *l=LDR;
  CLdrE820 *r=k+LDRK_E820;
  LdrPuts(L"Physical top ");
  LdrPutHex(top);
  LdrPuts(L" from ");
  LdrPutDec(l->ranges);
  LdrPuts(L" ranges, low_top ");
  LdrPutHex(l->low_top);
  LdrPuts(L", E801 ");
  LdrPutDec(*(k+LDRK_E801)(U16i *));
  LdrPuts(L" KB + ");
  LdrPutDec(*(k+LDRK_E801+2)(U16i *));
  LdrPuts(L" x 64 KB\n");
  while (r->len) {
    LdrPutHex(r->base);
    LdrPuts(L" +");
    LdrPutHex(r->len);
    LdrPuts(L" type ");
    LdrPutDec(r->type);
    LdrPuts(L"\n");
    r++;
  }
  // The C loader says nothing about these.
  if (l->map_lost) {
    LdrPuts(L"Memory map too long, entries not used: ");
    LdrPutDec(l->map_lost);
    LdrPuts(L"\n");
  }
  if (l->map_cut) {
    LdrPuts(L"Too many separate pieces of memory, not used: ");
    LdrPutDec(l->map_cut);
    LdrPuts(L"\n");
  }
}
