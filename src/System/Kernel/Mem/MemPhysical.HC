Bool Mem32DevIns(CMemRange *tmpmr,CMemRange **_spare=NULL)
{//*_spare: a second one, for who holds the lock. It must not ask for memory then. NULL afterwards if it was taken
  CMemRange *tmpmr1=dev.mem32_head.next,*tmpmr2;
  while (tmpmr1!=&dev.mem32_head) {
    if (!tmpmr1->type && tmpmr->base>=tmpmr1->base &&
	  tmpmr->base+tmpmr->size<=tmpmr1->base+tmpmr1->size) {
      if (tmpmr->base>tmpmr1->base) {
	if (_spare && *_spare) {
	  tmpmr2=*_spare;
	  *_spare=NULL;
	} else
	  tmpmr2=AMAlloc(sizeof(CMemRange));
	tmpmr2->type=MRT_UNUSED;
	tmpmr2->flags=0;
	tmpmr2->base=tmpmr1->base;
	tmpmr2->size=tmpmr->base-tmpmr1->base;
	QueInsRev(tmpmr2,tmpmr1);
      }
      QueInsRev(tmpmr,tmpmr1);
      tmpmr1->size=tmpmr1->base+tmpmr1->size-
	    (tmpmr->base+tmpmr->size);
      tmpmr1->base=tmpmr->base+tmpmr->size;
      if (!tmpmr1->size) {
	QueRem(tmpmr1);
	Free(tmpmr1);
      }
      return TRUE;
    }
    tmpmr1=tmpmr1->next;
  }
  return FALSE;
}

U0 Mem32DevInit()
{
  CMemRange *tmpmr;
  CMemE820 *m20=MEM_E820;

  QueInit(&dev.mem32_head);
  tmpmr=AMAlloc(sizeof(CMemRange));
  tmpmr->type=MRT_UNUSED;
  tmpmr->flags=0;
//Maybe !!! Change this to 0xF0000000 !!!
  tmpmr->base=0xE0000000;
  tmpmr->size=0x10000000;
  QueIns(tmpmr,dev.mem32_head.last);

  if (m20->type) {
    while (m20->type) {
      tmpmr=AMAlloc(sizeof(CMemRange));
      tmpmr->type=m20->type;
      tmpmr->flags=0;
      tmpmr->base=m20->base;
      tmpmr->size=m20->len;
      if (!Mem32DevIns(tmpmr))
	Free(tmpmr);
      m20++;
    }
  }
}

U8 *Mem32DevAlloc(I64 size,I64 alignment)
{//Alloc 32-bit addr space for device. (Doesn't work.) Not used.
//For this to work the BIOS E820 map must be searched for gaps in
  //the 32-bit range and the pool initialized to the gaps.
  U8 *base,*limit,*res=NULL;
  CMemRange *tmpmr=AMAlloc(sizeof(CMemRange)),*spare=AMAlloc(sizeof(CMemRange)),*tmpmr1;	//Before the lock: memory can be full
  Bool done=FALSE;
  while (LBts(&sys_semas[SEMA_DEV_MEM],0))
    Yield;
  tmpmr1=dev.mem32_head.next;
  while (!done && tmpmr1!=&dev.mem32_head) {
    base=(tmpmr1->base+alignment-1)&~(alignment-1);
    limit=base+size-1;
    if (!tmpmr1->type &&
	  limit<tmpmr1->base+tmpmr1->size) {
      tmpmr->type=MRT_DEV;
      tmpmr->flags=0;
      tmpmr->base=base;
      tmpmr->size=size;
      if (Mem32DevIns(tmpmr,&spare)) res=base;
      done=TRUE;
    } else
      tmpmr1=tmpmr1->next;
  }
  LBtr(&sys_semas[SEMA_DEV_MEM],0);
  Free(spare);
  if (!res) Free(tmpmr);
  return res;
}

U0 Mem32DevFree(U8 *base)
{//Free 32-bit device address space.
  CMemRange *tmpmr;
  if (!base) return;
  while (LBts(&sys_semas[SEMA_DEV_MEM],0))
    Yield;
  tmpmr=dev.mem32_head.next;
  while (tmpmr!=&dev.mem32_head) {
    if (tmpmr->base==base) {
      tmpmr->type=MRT_UNUSED;
      break;
    }
    tmpmr=tmpmr->next;
  }
  LBtr(&sys_semas[SEMA_DEV_MEM],0);
}

U8 *Mem64DevAlloc(I64 *_pages1Gig)
{//Alloc 64-bit addr space for device. NULL if there is no room: what lies below is the RAM's own.
  U8 *a;
  I64 i=*_pages1Gig,*pte,ram_end=(mem_physical_space(I64)+0x3FFFFFFF)&~0x3FFFFFFF;
  while (LBts(&sys_semas[SEMA_DEV_MEM],0))
    Yield;
  if (i<1 || dev.mem64_ptr(I64)-i<<30<ram_end) {
    LBtr(&sys_semas[SEMA_DEV_MEM],0);
    return NULL;
  }
  while (i--) {
    a=dev.mem64_ptr-=1<<30;
    do {
      pte=MemPageTable(a);
      *pte=*pte&~0x18 |0x11; //Uncached and present
      InvlPg(a);
      a+=mem_page_size;
    } while (a-dev.mem64_ptr<1<<30);
  }
  LBtr(&sys_semas[SEMA_DEV_MEM],0);
  return dev.mem64_ptr;
}

public U8 *MmioMap(I64 phys,I64 size)
{//Uncached address for device registers anywhere in physical space.
//Below 4 GB: the uncached alias. Above (UEFI often puts 64-bit BARs there):
//map a 1 GB window of uncached 2 MB pages.
  I64 i=1,base,*pte;
  U8 *a,*v;
  if (phys+size<=1<<32) return dev.uncached_alias+phys;
  base=phys&~0x3FFFFFFF;
  if (phys+size-base>0x40000000 || mem_page_size!=0x200000) return NULL;
  if (!(v=Mem64DevAlloc(&i))) return NULL;
  for (a=v;a<v+0x40000000;a+=mem_page_size) {
    pte=MemPageTable(a);
    *pte=0x193+base+(a-v);	//Uncached, ring 0 only (no user bit: docs/PROTECTION.md)
    InvlPg(a);
  }
  return v+(phys-base);
}

U0 Mem64DevFree(U8 *base,I64 pages1Gig)
{//Free 64-bit device address space.
  if (!base) return;
  while (LBts(&sys_semas[SEMA_DEV_MEM],0))
    Yield;
  if (base==dev.mem64_ptr)
    dev.mem64_ptr+=pages1Gig*1<<30;
//else not freed
  LBtr(&sys_semas[SEMA_DEV_MEM],0);
}

U0 UncachedAliasAlloc() //Make uncached alias for 4 lowest Gig.
{
  I64 i=4,*pte;
  U8 *a;
  a=dev.uncached_alias=Mem64DevAlloc(&i);
  do {
    pte=MemPageTable(a);
    *pte=0x193+a-dev.uncached_alias; //CalicOS: no user bit (bit 2)
    InvlPg(a);
    a+=mem_page_size;
  } while (a-dev.uncached_alias<1<<32);
}

I64 BIOSTotalMem()
{
  I64 r01,r20;
  U16		*m01=MEM_E801;
  CMemE820	*m20=MEM_E820;

  r01=0x100000+m01[0]<<10+m01[1]<<16;
  r20=0;
  if (m20->type) {
    while (m20->type) {
      if (m20->type==1)
	r20+=m20->len;
      m20++;
    }
  }
  return MaxI64(r01,r20);
}

I64 Scale2Mem(I64 min,I64 max,I64 limit=2*1024*1024*1024)
{//Helps pick DiskCache and RAMDisk sizes.
//Can be used in $LK,"BootHDIns",A="MN:BootHDIns"$() config scripts.
  I64 i;
  if (sys_data_bp)
    i=sys_data_bp->alloced_u8s;
  else
    i=sys_code_bp->alloced_u8s;
  if (i>=limit)
    return max;
  else
    return min+(max-min)*i/limit;
}
