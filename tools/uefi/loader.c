// TempleOS UEFI loader: EFI/BOOT/BOOTX64.EFI on the stick's first FAT32 partition.
// Does what the BIOS boot path (BootHD + KStart16) does, then enters the kernel
// at CORE0_32BIT_INIT in 32-bit protected mode:
//  - loads \Kernel.BIN.C to 0x7C00 (where BootHD puts it)
//  - fills the kernel's boot vars: boot source, menu digit, E820 map (from the
//    UEFI memory map), E801, physical space, PCI buses, GDT base fix-ups
//  - picks a GOP framebuffer (640x480 if offered) and leaves its address in a
//    small block after the E820 entries (see TOS_EFI_INFO) for the kernel
#include "efi.h"

#define KLOAD 0x7C00ULL         // BOOT_RAM_BASE: CBinFile header goes here
#define KBASE (KLOAD + 32)      // SYS_KERNEL: boot base
#define TRAMP 0x1000ULL
#define LOW_LO 0x1000ULL        // must be free after ExitBootServices:
#define BOOT_RAM_LIMIT 0x97000ULL // trampoline, stacks, kernel image

// CKernel offsets from the start of Kernel.BIN.C (KernelA.HH).
#define K_PATCH_OFF 16
#define K_FILE_SIZE 24
#define K_BOOT_SRC 36
#define K_BOOT_BLK 40
#define K_PATCH_BASE 44
#define K_RUN_LEVEL 48
#define K_BOOT_BASE 60
#define K_E801 64
#define K_E820 68
#define E820_SIZE 20
#define E820_MAX 45             // kernel has 48; 46-47 hold TOS_EFI_INFO
#define K_EFI_INFO (K_E820 + 46 * E820_SIZE)
#define K_PHYS 1028
#define K_GDT_PTR 1036
#define K_PCI 1046
#define K_GDT 1056

#define BOOT_SRC_HARDDRV 3
#define TOS_EFI_SIG 0x49464554  // 'TEFI'

typedef struct __attribute__((packed)) {
  UINT32 sig, mode;
  UINT64 fb;
  UINT32 width, height, pitch, format;  // pitch in pixels; format 0 RGBX, 1 BGRX
} TOS_EFI_INFO;

typedef struct __attribute__((packed)) { UINT64 base, len; UINT32 type; } E820;

static EFI_SYSTEM_TABLE *ST;
static EFI_BOOT_SERVICES *BS;
extern char tramp_start[], tramp_end[];

static EFI_GUID gLoadedImage = {0x5B1B31A1, 0x9562, 0x11d2, {0x8E, 0x3F, 0x00, 0xA0, 0xC9, 0x69, 0x72, 0x3B}};
static EFI_GUID gSimpleFs = {0x964e5b22, 0x6459, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID gFileInfo = {0x09576e92, 0x6d3f, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID gGop = {0x9042a9de, 0x23dc, 0x4a38, {0x96, 0xfb, 0x7a, 0xde, 0xd0, 0x80, 0x51, 0x6a}};

static void *memcpy_(void *d, const void *s, UINTN n) {
  UINT8 *a = d; const UINT8 *b = s;
  if (a < b) while (n--) *a++ = *b++;
  else { a += n; b += n; while (n--) *--a = *--b; }
  return d;
}
static void memset_(void *d, int v, UINTN n) { UINT8 *a = d; while (n--) *a++ = (UINT8)v; }
// The compiler may emit calls to these for struct copies.
void *memcpy(void *d, const void *s, UINTN n) { return memcpy_(d, s, n); }
void *memset(void *d, int v, UINTN n) { memset_(d, v, n); return d; }

static void puts_(const char *s) {
  CHAR16 b[256]; UINTN i = 0;
  while (*s && i < 254) { if (*s == '\n') b[i++] = '\r'; b[i++] = (CHAR16)*s++; }
  b[i] = 0;
  ST->ConOut->OutputString(ST->ConOut, b);
}
static void puthex(UINT64 v) {
  char b[19]; int i;
  b[0] = '0'; b[1] = 'x';
  for (i = 0; i < 16; i++) b[2 + i] = "0123456789ABCDEF"[(v >> (60 - 4 * i)) & 15];
  b[18] = 0;
  puts_(b);
}
static void fail(const char *msg, UINT64 v) {
  puts_("\nTempleOS UEFI loader: "); puts_(msg); puts_(" "); puthex(v);
  puts_("\nHalted.\n");
  for (;;) __asm__ volatile("hlt");
}

static EFI_FILE_PROTOCOL *open_root(EFI_HANDLE img) {
  EFI_LOADED_IMAGE_PROTOCOL *li; EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs; EFI_FILE_PROTOCOL *root;
  EFI_STATUS s;
  if ((s = BS->HandleProtocol(img, &gLoadedImage, (void **)&li))) fail("no loaded image", s);
  if ((s = BS->HandleProtocol(li->DeviceHandle, &gSimpleFs, (void **)&fs))) fail("no file system", s);
  if ((s = fs->OpenVolume(fs, &root))) fail("cannot open volume", s);
  return root;
}

// Load \Kernel.BIN.C into pages at a fixed low address.
static UINT64 load_kernel(EFI_FILE_PROTOCOL *root, UINT64 *size_out) {
  EFI_FILE_PROTOCOL *f; EFI_STATUS s; UINT64 info[64]; UINTN n = sizeof(info), sz;
  UINT64 a = LOW_LO, pages;
  if ((s = root->Open(root, &f, (CHAR16 *)L"\\Kernel.BIN.C", 1, 0))) fail("no \\Kernel.BIN.C", s);
  if ((s = f->GetInfo(f, &gFileInfo, &n, info))) fail("file info", s);
  sz = ((EFI_FILE_INFO *)info)->FileSize;
  if (KLOAD + sz > BOOT_RAM_LIMIT - 0x2000) fail("kernel too big", sz);
  // Claim 0x1000 .. end of kernel: trampoline, low stack, kernel image.
  pages = (KLOAD + sz - LOW_LO + 0xFFF) >> 12;
  if ((s = BS->AllocatePages(AllocateAddress, EfiLoaderData, pages, &a)))
    fail("low memory 0x1000.. in use", s);
  n = sz;
  if ((s = f->Read(f, &n, (void *)KLOAD)) || n != sz) fail("kernel read", s);
  f->Close(f);
  *size_out = sz;
  return a;
}

static UINT64 jmp16_end;  // offset (from SYS_KERNEL) just past KStart16's far jump

static UINT32 find_entry32(UINT8 *k, UINT64 sz) {
  // KStart16 ends with: 66 EA <DU32 CORE0_32BIT_INIT> <DU16 CGDT.boot_cs=0x20>
  UINT64 i;
  for (i = 32; i + 8 < sz && i < 0x10000; i++)
    if (k[i] == 0x66 && k[i + 1] == 0xEA && k[i + 6] == 0x20 && k[i + 7] == 0) {
      UINT32 off = *(UINT32 *)(k + i + 2);
      if (off > i && off < sz) { jmp16_end = i + 8; return off; }
    }
  return 0;
}

// KStart32 data right after KStart16: ALIGN 8, ten U64 MEM_* vars, then
// SYS_MEM_INIT_FLAG, SYS_MEM_INIT_VAL. UEFI leaves old data in RAM and
// TempleOS expects fresh memory to read as zero, so have BlkPoolAdd and the
// 16 MB code pool clear every page they take.
static void mem_init_zero(UINT8 *k) {
  UINT64 a = (jmp16_end + 7) & ~7ULL, i;
  for (i = 0; i < 80; i++)
    if (k[a + i]) fail("kernel layout (MEM vars) mismatch", a);
  k[a + 80] = 1;  // SYS_MEM_INIT_FLAG
  k[a + 81] = 0;  // SYS_MEM_INIT_VAL
}

static void gop_setup(TOS_EFI_INFO *inf) {
  EFI_GOP *g; EFI_GOP_MODE_INFO *mi; UINTN n; UINT32 m, best = 0xFFFFFFFF;
  memset_(inf, 0, sizeof(*inf));
  if (BS->LocateProtocol(&gGop, 0, (void **)&g)) { puts_("No GOP framebuffer.\n"); return; }
  for (m = 0; m < g->Mode->MaxMode; m++)
    if (!g->QueryMode(g, m, &n, &mi) && mi->PixelFormat <= 1 &&
        mi->HorizontalResolution == 640 && mi->VerticalResolution == 480) { best = m; break; }
  if (best != 0xFFFFFFFF && best != g->Mode->Mode) g->SetMode(g, best);
  mi = g->Mode->Info;
  if (mi->PixelFormat > 1 || mi->HorizontalResolution < 640 || mi->VerticalResolution < 480) {
    puts_("GOP mode not usable.\n");
    return;
  }
  inf->sig = TOS_EFI_SIG;
  inf->fb = g->Mode->FrameBufferBase;
  inf->width = mi->HorizontalResolution;
  inf->height = mi->VerticalResolution;
  inf->pitch = mi->PixelsPerScanLine;
  inf->format = mi->PixelFormat;
}

static UINT32 e820_type(UINT32 t) {
  switch (t) {
    case EfiLoaderCode: case EfiLoaderData: case EfiBootServicesCode:
    case EfiBootServicesData: case EfiConventionalMemory: return 1;
    case EfiACPIReclaimMemory: return 3;
    case EfiACPIMemoryNVS: return 4;
    case EfiUnusableMemory: return 5;
    default: return 2;
  }
}

// UEFI map -> sorted, merged E820 entries in the kernel. Returns physical space end.
static UINT64 low_top;  // end of the usable run starting at 1 MB (<= 16 MB)

static UINT64 build_e820(UINT8 *map, UINTN msz, UINTN dsz, UINT8 *k) {
  E820 e[256]; UINTN n = 0, i, j; UINT64 top = 0;
  for (i = 0; i < msz / dsz && n < 256; i++) {
    EFI_MEMORY_DESCRIPTOR *d = (EFI_MEMORY_DESCRIPTOR *)(map + i * dsz);
    if (d->Type == EfiMemoryMappedIO || d->Type == EfiMemoryMappedIOPortSpace) continue;
    e[n].base = d->PhysicalStart; e[n].len = d->NumberOfPages << 12; e[n].type = e820_type(d->Type);
    n++;
  }
  for (i = 1; i < n; i++)  // insertion sort by base
    for (j = i; j > 0 && e[j].base < e[j - 1].base; j--) { E820 t = e[j]; e[j] = e[j - 1]; e[j - 1] = t; }
  for (i = 0, j = 0; i < n; i++) {  // merge touching same-type ranges
    if (j && e[j - 1].type == e[i].type && e[j - 1].base + e[j - 1].len == e[i].base)
      e[j - 1].len += e[i].len;
    else e[j++] = e[i];
  }
  n = j;
  while (n > E820_MAX) {  // too many: fold the smallest non-usable range into its predecessor
    UINTN s = 1;
    for (i = 1; i < n; i++)
      if (e[i].type != 1 && (e[s].type == 1 || e[i].len < e[s].len)) s = i;
    if (e[s].type == 1) { n = E820_MAX; break; }
    if (e[s - 1].type == 1) e[s - 1].type = e[s].type;  // never call reserved memory usable
    e[s - 1].len = e[s].base + e[s].len - e[s - 1].base;
    for (i = s; i + 1 < n; i++) e[i] = e[i + 1];
    n--;
  }
  memset_(k + K_E820, 0, (E820_MAX + 1) * E820_SIZE);
  for (i = 0; i < n; i++) {
    UINT8 *p = k + K_E820 + i * E820_SIZE;
    *(UINT64 *)p = e[i].base; *(UINT64 *)(p + 8) = e[i].len; p[16] = (UINT8)e[i].type;
    if (e[i].base + e[i].len > top) top = e[i].base + e[i].len;
  }
  // E801: KB of usable memory from 1 MB (up to 16 MB, stopping at the first
  // firmware hole: the kernel's first code pool assumes it is all free RAM),
  // then 64 KB blocks above 16 MB (usable run holding 16 MB).
  low_top = 0x100000;
  for (i = 0; i < n; i++)
    if (e[i].type == 1 && e[i].base <= low_top && e[i].base + e[i].len > low_top)
      low_top = e[i].base + e[i].len;
  if (low_top > 0x1000000) low_top = 0x1000000;
  *(UINT16 *)(k + K_E801) = (UINT16)((low_top - 0x100000) >> 10);
  *(UINT16 *)(k + K_E801 + 2) = 0;
  for (i = 0; i < n; i++)
    if (e[i].type == 1 && e[i].base <= 0x1000000 && e[i].base + e[i].len > 0x1000000) {
      UINT64 b = (e[i].base + e[i].len - 0x1000000) >> 16;
      *(UINT16 *)(k + K_E801 + 2) = b > 0xFFFF ? 0xFFFF : (UINT16)b;
    }
  return top;
}

static UINT64 self_lo, self_hi, stack_at;
static int in_low(UINT64 a, UINT64 b) { return a < 0x1000000 && b > 0x100000; }

static UINT32 menu(void) {
  EFI_INPUT_KEY key; int t;
  puts_("\nTempleOS (UEFI)\n\n  1. Standard desktop\n  2. Command line\n  3. Safe mode\n\n"
        "Selection (Enter = 1, 1 in 5 s): ");
  for (t = 0; t < 500; t++) {
    if (!ST->ConIn->ReadKeyStroke(ST->ConIn, &key)) {
      if (key.UnicodeChar >= '1' && key.UnicodeChar <= '3') return key.UnicodeChar - '0';
      if (key.UnicodeChar == '\r') return 1;
    }
    BS->Stall(10000);
  }
  return 1;
}

EFI_STATUS EFIAPI efi_main(EFI_HANDLE img, EFI_SYSTEM_TABLE *st) {
  UINT64 ksz, mapbuf, gdt; UINTN msz, key, dsz, cap; UINT32 ver, mode, entry, i;
  UINT8 *k = (UINT8 *)KLOAD; EFI_STATUS s; TOS_EFI_INFO inf;
  ST = st; BS = st->BootServices;
  BS->SetWatchdogTimer(0, 0, 0, 0);
  ST->ConOut->ClearScreen(ST->ConOut);
  {
    EFI_LOADED_IMAGE_PROTOCOL *li;
    UINT64 sp;
    __asm__ volatile("mov %%rsp,%0" : "=r"(sp));
    if (!BS->HandleProtocol(img, &gLoadedImage, (void **)&li)) {
      self_lo = (UINT64)li->ImageBase; self_hi = self_lo + li->ImageSize;
    }
    stack_at = sp;
  }
  mode = menu();
  puts_("\nLoading kernel...\n");
  load_kernel(open_root(img), &ksz);
  if (*(UINT64 *)(k + K_GDT + 0x40) != 0x00209A0000000000ULL) fail("kernel layout (GDT) mismatch", *(UINT64 *)(k + K_GDT + 0x40));
  if (!(entry = find_entry32(k + 32, ksz - 32))) fail("no 32-bit entry", 0);
  mem_init_zero(k + 32);
  gop_setup(&inf);
  // Memory map buffer, with room for the map to grow.
  msz = 0;
  BS->GetMemoryMap(&msz, 0, &key, &dsz, &ver);
  cap = msz + 16 * 1024;
  mapbuf = 0xFFFFFFFF;  // keep it below 4 GB but out of the low 16 MB
  if ((s = BS->AllocatePages(AllocateMaxAddress, EfiLoaderData, (cap + 0xFFF) >> 12, &mapbuf))) fail("map buffer", s);
  if (in_low(mapbuf, mapbuf + cap)) fail("map buffer in low 16 MB", mapbuf);
  if (in_low(self_lo, self_hi)) fail("loader image in low 16 MB", self_lo);
  if (in_low(stack_at - 0x10000, stack_at + 0x1000)) fail("loader stack in low 16 MB", stack_at);
  for (i = 0; i < 4; i++) {
    msz = cap;
    if ((s = BS->GetMemoryMap(&msz, (EFI_MEMORY_DESCRIPTOR *)mapbuf, &key, &dsz, &ver))) fail("memory map", s);
    if (!BS->ExitBootServices(img, key)) break;
  }
  if (i == 4) fail("ExitBootServices", 0);
  // No firmware calls from here on.
  __asm__ volatile("cli");
  *(UINT32 *)(k + K_BOOT_SRC) = BOOT_SRC_HARDDRV;
  *(UINT32 *)(k + K_BOOT_BLK) = mode;
  *(UINT32 *)(k + K_RUN_LEVEL) = 1 | (inf.sig ? 2 : 0);  // RLF_16BIT, RLf_VGA = graphics
  *(UINT32 *)(k + K_BOOT_BASE) = (UINT32)KBASE;
  *(UINT32 *)(k + K_PATCH_BASE) = (UINT32)(KBASE + *(UINT64 *)(k + K_PATCH_OFF) - 32);
  *(UINT64 *)(k + K_PHYS) = build_e820((UINT8 *)mapbuf, msz, dsz, k);
  // TempleOS keeps its fixed area, page tables and first heap from 1 MB up
  // and expects that RAM to start out zero, as after a BIOS boot. UEFI leaves
  // its own page tables and pools there.
  memset_((void *)0x100000, 0, low_top - 0x100000);
  memcpy_(k + K_EFI_INFO, &inf, sizeof(inf));
  *(UINT16 *)(k + K_PCI) = 256;
  for (i = 0x10; i <= 0x20; i += 0x10) {  // GDT_BOOT_DS, GDT_BOOT_CS: base = KBASE
    UINT8 *g = k + K_GDT + i;
    g[2] = (UINT8)KBASE; g[3] = (UINT8)(KBASE >> 8); g[4] = (UINT8)(KBASE >> 16); g[7] = (UINT8)(KBASE >> 24);
  }
  gdt = KBASE + K_GDT - 32;
  *(UINT64 *)(k + K_GDT_PTR + 2) = gdt;
  memcpy_((void *)TRAMP, tramp_start, tramp_end - tramp_start);
  ((void (*)(UINT64, UINT64))TRAMP)((UINT64)(k + K_GDT_PTR), entry);
  return 0;
}
