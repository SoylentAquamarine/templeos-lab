// CalicOS UEFI loader: EFI/BOOT/BOOTX64.EFI on the stick's first FAT32 partition.
// Does what the BIOS boot path (BootHD + KStart16) does, then enters the kernel
// at CORE0_32BIT_INIT in 32-bit protected mode:
//  - loads \Kernel.BIN.C to 0x7C00 (where BootHD puts it)
//  - fills the kernel's boot vars: boot source, menu digit, E820 map (from the
//    UEFI memory map), E801, physical space, PCI buses, GDT base fix-ups
//  - picks a GOP framebuffer (640x480 if offered) and leaves its address in a
//    small block after the E820 entries (see CALICOS_EFI_INFO) for the kernel
//  - writes what it saw to \TOSLOAD.TXT on the stick (and on a failure), and
//    switches Apple firmware's console to text so its messages show
//  - stops DMA from USB 1.1/2.0 controllers firmware may have left running
//  - try once: if \TRYNEW exists, deletes it and boots \KernelNew.BIN.C with the
//    AMD chipset watchdog armed (5 min); a hang resets into \Kernel.BIN.C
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
#define E820_MAX 44             // kernel has 48; 45 is the Calico C loader's, 46-47 hold CALICOS_EFI_INFO
#define K_EFI_INFO (K_E820 + 46 * E820_SIZE)
#define K_PHYS 1028
#define K_GDT_PTR 1036
#define K_PCI 1046
#define K_GDT 1056

#define BOOT_SRC_HARDDRV 3
#define CALICOS_EFI_SIG 0x49464554  // 'TEFI'

typedef struct __attribute__((packed)) {
  UINT32 sig, mode;
  UINT64 fb;
  UINT32 width, height, pitch, format;  // pitch in pixels; format 0 RGBX, 1 BGRX
  UINT32 draw_w, draw_h;  // drawing size asked for in \VIDEO.TXT, 0 if none (kernel GrSizeInit)
} CALICOS_EFI_INFO;  // 40 bytes: the last two E820 entries of the kernel's table

typedef struct __attribute__((packed)) { UINT64 base, len; UINT32 type; } E820;

static EFI_SYSTEM_TABLE *ST;
static EFI_BOOT_SERVICES *BS;
extern char tramp_start[], tramp_end[];

static EFI_GUID gLoadedImage = {0x5B1B31A1, 0x9562, 0x11d2, {0x8E, 0x3F, 0x00, 0xA0, 0xC9, 0x69, 0x72, 0x3B}};
static EFI_GUID gSimpleFs = {0x964e5b22, 0x6459, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID gFileInfo = {0x09576e92, 0x6d3f, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID gGop = {0x9042a9de, 0x23dc, 0x4a38, {0x96, 0xfb, 0x7a, 0xde, 0xd0, 0x80, 0x51, 0x6a}};
// Apple (EFI 1.10) firmware: text written to ConOut stays invisible until the
// console is switched to text mode. Other firmware has no such protocol.
static EFI_GUID gConCtl = {0xf42f7782, 0x012e, 0x4c12, {0x99, 0x56, 0x49, 0xf9, 0x43, 0x04, 0xf7, 0x21}};
typedef struct { void *GetMode; EFI_STATUS(EFIAPI *SetMode)(void *, UINTN); void *LockStdIn; } CONSOLE_CONTROL;

static EFI_HANDLE img_h;
static EFI_FILE_PROTOCOL *root_dir;
static char logbuf[16384];
static UINTN logn;
static UINT64 kbuf;  // kernel read here when 0x1000.. is taken; moved after ExitBootServices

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

#include "splash.h"
#define SPLASH_VISIBLE 4
#define SHELL_MODE 512  // Safe mode with the Calico C Shell (LDRm_SHELL)
static volatile int covered;
static int selecting_video;
static EFI_EVENT splash_timer;
static UINT32 ticks;

// Simple Text Input Ex also reports held modifiers on supporting firmware.
typedef struct { EFI_INPUT_KEY key; UINT32 shift; UINT8 toggle; } KEY_DATA;
typedef struct {
  void *reset;
  EFI_STATUS(EFIAPI *read)(void *, KEY_DATA *);
} INPUT_EX;
static INPUT_EX *input_ex;
static EFI_GUID input_guid = {0xdd9e7534, 0x7762, 0x4698, {0x8c,0x14,0xf5,0x85,0x17,0xa6,0x25,0xaa}};

static int watch_requested(void) {
  EFI_INPUT_KEY key;
  if (input_ex) {
    KEY_DATA data = {0};
    if (!input_ex->read(input_ex, &data)) return 1;
    if ((data.shift & 0x80000000) && (data.shift & 3)) return 1;
  }
  return !ST->ConIn->ReadKeyStroke(ST->ConIn, &key);
}

static void reveal(void) {
  if (!covered) return;
  covered = 0;
  ST->ConOut->ClearScreen(ST->ConOut);
  CHAR16 line[256];
  for (UINTN i = 0; i < logn;) {
    UINTN n = 0;
    while (i < logn && n < 255) line[n++] = logbuf[i++];
    line[n] = 0;
    ST->ConOut->OutputString(ST->ConOut, line);
  }
}

static void EFIAPI splash_poll(EFI_EVENT event, void *context) {
  if (covered && (++ticks >= 300 || watch_requested()))
    reveal();
}

static UINT32 pixel(UINT32 rgb, UINT32 format) {
  if (format) return rgb;
  return (rgb & 0xff00) | (rgb & 255) << 16 | (rgb >> 16);
}

static void splash(CALICOS_EFI_INFO *f) {
  UINT32 *fb = (UINT32 *)f->fb, w = f->width, h = f->height, p = f->pitch;
  if (!f->sig || !fb || p < w || f->fb >= 0x100000000ULL ||
      (UINT64)p*h > (0x100000000ULL - f->fb)/4) return;
  if (BS->HandleProtocol(ST->ConsoleInHandle, &input_guid, (void **)&input_ex)) input_ex = 0;
  if (watch_requested()) return;
  // EVT_TIMER | EVT_NOTIFY_SIGNAL, TPL_CALLBACK. Leave text visible without a timer.
  if (BS->CreateEvent(0x80000200, 8, splash_poll, 0, &splash_timer)) {
    splash_timer = 0;
    return;
  }
  if (BS->SetTimer(splash_timer, 1, 1000000)) return;
  UINT32 scale = h >= 800 && w >= 800 ? 2 : 1;
  UINT32 bg = pixel(0xfff6e7, f->format);
  for (UINT64 i = 0; i < (UINT64)p*h; i++) fb[i] = bg;
  UINT32 pos = 0;
  for (UINTN i = 0; i < sizeof(logo_runs)/sizeof(*logo_runs); i++) {
    UINT32 color = pixel(logo_runs[i] & 0xffffff, f->format);
    for (UINT32 n = logo_runs[i] >> 24; n; n--, pos++) {
      UINT32 x = (w-240*scale)/2 + pos%240*scale, y = (h-207*scale)/2 + pos/240*scale;
      for (UINT32 j = 0; j < scale; j++)
        for (UINT32 k = 0; k < scale; k++) fb[(y+j)*p+x+k] = color;
    }
  }
  for (UINT32 i = 0; i < sizeof(prompt)/16; i++)
    for (UINT32 y = 0; y < 16*scale; y++)
      for (UINT32 x = 0; x < 8*scale; x++)
        if (prompt[i][y/scale] & (128 >> (x/scale)))
          fb[(h-36*scale+y)*p+(w-sizeof(prompt)/2*scale)/2+i*8*scale+x] = pixel(0x2b2b2e, f->format);
  covered = 1;
}

static void puts_(const char *s) {
  CHAR16 b[256]; UINTN i;
  while (*s) {  // in pieces: the start menu is longer than one
    for (i = 0; *s && i < 254;) { if (*s == '\n') b[i++] = '\r'; b[i++] = (CHAR16)*s++; }
    b[i] = 0;
    for (i = 0; b[i] && logn < sizeof(logbuf); i++) logbuf[logn++] = (char)b[i];
    if (!covered && !selecting_video) ST->ConOut->OutputString(ST->ConOut, b);
  }
}
static void putdec(UINT64 v) {
  char b[21]; int i = 20;
  b[20] = 0;
  do b[--i] = '0' + v % 10; while (v /= 10);
  puts_(b + i);
}
static EFI_FILE_PROTOCOL *open_root(EFI_HANDLE img);
// Save the log to \TOSLOAD.TXT. Errors are ignored: the log is only a help.
static void log_save(void) {
  EFI_FILE_PROTOCOL *f; UINTN n = logn;
  if (!root_dir) return;
  if (!root_dir->Open(root_dir, &f, (CHAR16 *)L"\\TOSLOAD.TXT", 3, 0)) f->Delete(f);
  if (root_dir->Open(root_dir, &f, (CHAR16 *)L"\\TOSLOAD.TXT", 0x8000000000000003ULL, 0)) return;
  f->Write(f, &n, logbuf);
  f->Close(f);
}
static void puthex(UINT64 v) {
  char b[19]; int i;
  b[0] = '0'; b[1] = 'x';
  for (i = 0; i < 16; i++) b[2 + i] = "0123456789ABCDEF"[(v >> (60 - 4 * i)) & 15];
  b[18] = 0;
  puts_(b);
}
static void fail(const char *msg, UINT64 v) {
  reveal();
  puts_("\nCalicOS UEFI loader: "); puts_(msg); puts_(" "); puthex(v);
  puts_("\nHalted.\n");
  log_save();
  for (;;) __asm__ volatile("hlt");
}

static EFI_FILE_PROTOCOL *open_root(EFI_HANDLE img) {
  EFI_LOADED_IMAGE_PROTOCOL *li; EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *fs; EFI_FILE_PROTOCOL *root;
  EFI_STATUS s;
  if ((s = BS->HandleProtocol(img, &gLoadedImage, (void **)&li))) fail("no loaded image", s);
  if ((s = BS->HandleProtocol(li->DeviceHandle, &gSimpleFs, (void **)&fs))) fail("no file system", s);
  if ((s = fs->OpenVolume(fs, &root))) fail("cannot open volume", s);
  return root_dir = root;
}

// Load \Kernel.BIN.C into pages at a fixed low address.
static UINT64 load_kernel(EFI_FILE_PROTOCOL *root, CHAR16 *name, UINT64 *size_out) {
  EFI_FILE_PROTOCOL *f; EFI_STATUS s; UINT64 info[64]; UINTN n = sizeof(info), sz;
  UINT64 a = LOW_LO, pages;  // pages unused when the fallback is forced for testing
  if ((s = root->Open(root, &f, name, 1, 0))) fail("no kernel file", s);
  if ((s = f->GetInfo(f, &gFileInfo, &n, info))) fail("file info", s);
  sz = ((EFI_FILE_INFO *)info)->FileSize;
  if (KLOAD + sz > BOOT_RAM_LIMIT - 0x2000) fail("kernel too big", sz);
  // Claim 0x1000 .. end of kernel: trampoline, low stack, kernel image.
  pages = (KLOAD + sz - LOW_LO + 0xFFF) >> 12;
  if ((s = BS->AllocatePages(AllocateAddress, EfiLoaderData, pages, &a))) {
    // Some firmware (Apple) keeps boot-time data there. It is dead after
    // ExitBootServices, so read the kernel elsewhere and move it then.
    puts_("Low memory 0x1000.. in use "); puthex(s); puts_(": kernel goes there after exit.\n");
    kbuf = 0xFFFFFFFF;
    if ((s = BS->AllocatePages(AllocateMaxAddress, EfiLoaderData, (sz + 0xFFF) >> 12, &kbuf)))
      fail("kernel buffer", s);
    if (kbuf < 0x1000000 || kbuf + sz > 0x100000000ULL) fail("kernel buffer in low 16 MB", kbuf);
    a = kbuf;
  }
  n = sz;
  if ((s = f->Read(f, &n, (void *)(kbuf ? kbuf : KLOAD))) || n != sz) fail("kernel read", s);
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
// CalicOS expects fresh memory to read as zero, so have BlkPoolAdd and the
// 16 MB code pool clear every page they take.
static void mem_init_zero(UINT8 *k) {
  UINT64 a = (jmp16_end + 7) & ~7ULL, i;
  for (i = 0; i < 80; i++)
    if (k[a + i]) fail("kernel layout (MEM vars) mismatch", a);
  k[a + 80] = 1;  // SYS_MEM_INIT_FLAG
  k[a + 81] = 0;  // SYS_MEM_INIT_VAL
}

// \VIDEO.TXT (optional, read by read_video): "1440x900" asks for that GOP mode, so the
// kernel draws at that size; "scaled" keeps 640x480 drawing, enlarged to fill the screen.
// Without it: 640x480 when the firmware offers it, else the firmware's current mode.
// \VIDEONEW.TXT (written by Settings, Display) is a size to try once: it is read and deleted,
// and mode bit 1 tells the system, which asks whether to keep it and then writes \VIDEO.TXT.
// If the screen never comes up, the next start uses \VIDEO.TXT again.
static UINT32 want_w, want_h, want_scaled, want_trial, video_forced;  // forced: boot menu 4 or 5

static void read_video(EFI_FILE_PROTOCOL *root) {
  EFI_FILE_PROTOCOL *f; char b[32]; UINTN n = sizeof(b) - 1, i = 0; UINT32 w = 0, h = 0;
  if (video_forced) return;
  if (!root->Open(root, &f, (CHAR16 *)L"\\VIDEONEW.TXT", 3, 0)) {
    if (f->Read(f, &n, b)) n = 0;
    if (!f->Delete(f)) want_trial = 1;
  }
  if (!want_trial) {  // also when it can't be deleted: a bad size would be tried forever
    n = sizeof(b) - 1;
    if (root->Open(root, &f, (CHAR16 *)L"\\VIDEO.TXT", 1, 0)) return;
    if (f->Read(f, &n, b)) n = 0;
    f->Close(f);
  }
  b[n] = 0;
  if (b[0] == 's') { want_scaled = 1; return; }
  while (b[i] >= '0' && b[i] <= '9') w = w * 10 + (b[i++] - '0');
  if (b[i] != 'x') return;
  i++;
  while (b[i] >= '0' && b[i] <= '9') h = h * 10 + (b[i++] - '0');
  if (w >= 640 && h >= 480) { want_w = w; want_h = h; }
}

static void gop_setup(CALICOS_EFI_INFO *inf) {
  EFI_GOP *g; EFI_GOP_MODE_INFO *mi; UINTN n; UINT32 m, best = 0xFFFFFFFF;
  memset_(inf, 0, sizeof(*inf));
  if (BS->LocateProtocol(&gGop, 0, (void **)&g)) { puts_("No GOP framebuffer.\n"); return; }
  puts_("GOP modes (current "); putdec(g->Mode->Mode); puts_("):");
  for (m = 0; m < g->Mode->MaxMode && m < 40; m++)
    if (!g->QueryMode(g, m, &n, &mi)) {
      puts_(" "); putdec(mi->HorizontalResolution); puts_("x"); putdec(mi->VerticalResolution);
      puts_("/"); putdec(mi->PixelFormat);
    }
  puts_("\n");
  if (want_w) {  // \VIDEO.TXT size: that mode, else the smallest that holds it, else the current one.
    UINT64 area = ~0ULL;  // The kernel draws at the size asked for, and the picture is enlarged.
    for (m = 0; m < g->Mode->MaxMode; m++)
      if (!g->QueryMode(g, m, &n, &mi) && mi->PixelFormat <= 1 &&
          mi->HorizontalResolution >= want_w && mi->VerticalResolution >= want_h &&
          (UINT64)mi->HorizontalResolution * mi->VerticalResolution < area) {
        best = m;
        area = (UINT64)mi->HorizontalResolution * mi->VerticalResolution;
      }
    if (best == 0xFFFFFFFF) best = g->Mode->Mode;
  }
  if (best == 0xFFFFFFFF)
    for (m = 0; m < g->Mode->MaxMode; m++)
      if (!g->QueryMode(g, m, &n, &mi) && mi->PixelFormat <= 1 &&
          mi->HorizontalResolution == 640 && mi->VerticalResolution == 480) { best = m; break; }
  if (best != 0xFFFFFFFF && best != g->Mode->Mode) g->SetMode(g, best);
  mi = g->Mode->Info;
  if (mi->PixelFormat > 1 || mi->HorizontalResolution < 640 || mi->VerticalResolution < 480) {
    puts_("GOP mode not usable.\n");
    return;
  }
  inf->sig = CALICOS_EFI_SIG;
  inf->draw_w = want_w;
  inf->draw_h = want_h;
  inf->mode = want_scaled | want_trial << 1;  // bit 0: keep 640x480 drawing (GrSizeInit); bit 1: size on trial
  inf->fb = g->Mode->FrameBufferBase;
  inf->width = mi->HorizontalResolution;
  inf->height = mi->VerticalResolution;
  inf->pitch = mi->PixelsPerScanLine;
  inf->format = mi->PixelFormat;
  puts_("Using "); putdec(inf->width); puts_("x"); putdec(inf->height); puts_(" pitch ");
  putdec(inf->pitch); puts_(" format "); putdec(inf->format); puts_(" at "); puthex(inf->fb); puts_("\n");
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
static UINT64 raw_n;  // ranges after merging, before fitting the kernel's table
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
  // Too many ranges for the kernel's table (Apple firmware has dozens): first join
  // touching non-usable ranges (as reserved), then drop the smallest non-usable ones,
  // since a gap in the table is not usable either. Never turn usable RAM into reserved:
  // folding reserved ranges into usable ones hid all RAM below 2.7 GB on a MacBook Pro.
  raw_n = n;
  while (n > E820_MAX) {
    UINTN s = 0;
    for (i = 1; i < n && !s; i++)
      if (e[i].type != 1 && e[i - 1].type != 1 && e[i - 1].base + e[i - 1].len == e[i].base) s = i;
    if (s) {
      e[s - 1].len += e[s].len;
      if (e[s - 1].type != e[s].type) e[s - 1].type = 2;
    } else {
      s = n;
      for (i = 0; i + 1 < n; i++)  // keep the last range: it sets the physical top
        if (e[i].type != 1 && (s == n || e[i].len < e[s].len)) s = i;
      if (s == n) { n = E820_MAX; break; }  // all usable: the kernel's table is full
    }
    for (i = s; i + 1 < n; i++) e[i] = e[i + 1];
    n--;
  }
  memset_(k + K_E820, 0, (E820_MAX + 2) * E820_SIZE);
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

// PCI configuration mechanism 1.
static UINT32 pci_rd(UINT32 b, UINT32 d, UINT32 f, UINT32 o) {
  UINT32 v, a = 0x80000000 | b << 16 | d << 11 | f << 8 | (o & 0xFC);
  __asm__ volatile("outl %0,%1" : : "a"(a), "Nd"((UINT16)0xCF8));
  __asm__ volatile("inl %1,%0" : "=a"(v) : "Nd"((UINT16)0xCFC));
  return v;
}
static void pci_wr(UINT32 b, UINT32 d, UINT32 f, UINT32 o, UINT32 v) {
  UINT32 a = 0x80000000 | b << 16 | d << 11 | f << 8 | (o & 0xFC);
  __asm__ volatile("outl %0,%1" : : "a"(a), "Nd"((UINT16)0xCF8));
  __asm__ volatile("outl %0,%1" : : "a"(v), "Nd"((UINT16)0xCFC));
}
// Firmware that does not stop its UHCI, OHCI or EHCI controllers at
// ExitBootServices (older Apple firmware) leaves them reading schedules in,
// and writing to, memory the kernel is about to reuse. Turn off their bus
// mastering; the kernel's USB driver turns it back on when it takes them.
// The same for NVIDIA nForce network chips (the Mac's): Apple's firmware
// leaves their receive ring live. src/System/Drivers/NForce.HC turns it back on.
// xHCI (the HP's) and Realtek's management function are left alone.
static void usb_dma_off(void) {
  UINT32 b, d, f, id, c;
  for (b = 0; b < 256; b++)
    for (d = 0; d < 32; d++)
      for (f = 0; f < 8; f++) {
        id = pci_rd(b, d, f, 0);
        if ((id & 0xFFFF) == 0xFFFF || (id & 0xFFFF) == 0x10EC) continue;
        c = pci_rd(b, d, f, 8) >> 8;
        if (c == 0x0C0300 || c == 0x0C0310 || c == 0x0C0320 ||
            ((id & 0xFFFF) == 0x10DE && (c >> 8) == 0x0200))
          pci_wr(b, d, f, 4, pci_rd(b, d, f, 4) & 0xFFFF & ~4u);
      }
}

// Apple firmware: make this loader the startup disk, as Startup Disk / bless does, so the
// Mac boots it without Option held. Apple keeps the startup disk as a raw device path in
// the NVRAM variable efi-boot-device-data: here the partition's path, then this file's.
// Written only when it differs (flash wear). A PRAM reset (Cmd-Opt-P-R) clears it.
static EFI_GUID gDevPath = {0x09576E91, 0x6D3F, 0x11d2, {0x8E, 0x39, 0x00, 0xA0, 0xC9, 0x69, 0x72, 0x3B}};
static EFI_GUID gAppleBoot = {0x7C436110, 0xAB2A, 0x4BBB, {0xA8, 0x80, 0xFE, 0x41, 0x99, 0x5C, 0x9F, 0x82}};
typedef EFI_STATUS (EFIAPI *GETVAR)(CHAR16 *, EFI_GUID *, UINT32 *, UINTN *, void *);
typedef EFI_STATUS (EFIAPI *SETVAR)(CHAR16 *, EFI_GUID *, UINT32, UINTN, void *);
static UINTN dp_len(UINT8 *p, int with_end) {  // bytes up to (and maybe with) the end node
  UINTN n = 0, l;
  while (n < 1024) {
    l = p[n + 2] | p[n + 3] << 8;
    if (p[n] == 0x7F && p[n + 1] == 0xFF) return with_end ? n + 4 : n;
    if (l < 4) return 0;
    n += l;
  }
  return 0;
}
// The firmware's default boot uses the standard UEFI BootOrder / Boot#### entries. After macOS
// is erased, Boot0080 still names the old macOS partition: the firmware searches ~30 s for it
// (white screen), then falls back to BIOS mode: "No bootable device". Log what is there, then
// point Boot0080 at this loader (short form: partition + file) and make BootOrder = {0080}.
// That is for Apple computers only. On any other PC the owner's list is kept: started from a
// removable disk nothing is changed, else 0080 goes first and all other entries stay behind it.
// A Mac whose NVRAM still holds stale startup settings needs one NVRAM reset
// (Cmd+Option+P+R at power-on); after that this keeps it booting CalicOS by itself.
static EFI_GUID gGlobalVar = {0x8BE4DF61, 0x93CA, 0x11D2, {0xAA, 0x0D, 0x00, 0xE0, 0x98, 0x03, 0x2B, 0x8C}};
static EFI_GUID gBlockIo = {0x964E5B21, 0x6459, 0x11D2, {0x8E, 0x39, 0x00, 0xA0, 0xC9, 0x69, 0x72, 0x3B}};
static int is_apple(void) {
  static const char a[] = "Apple"; const CHAR16 *v = (const CHAR16 *)ST->FirmwareVendor; int i;
  for (i = 0; i < 5; i++) if (!v || v[i] != (CHAR16)a[i]) return 0;
  return 1;
}
static int is_removable(EFI_HANDLE dev) {  // EFI_BLOCK_IO_PROTOCOL: Revision, *Media; Media: U32 MediaId, U8 RemovableMedia
  UINT64 *io;
  return !BS->HandleProtocol(dev, &gBlockIo, (void **)&io) && io && io[1] && ((UINT8 *)io[1])[4];
}
static void boot_name(CHAR16 *nm, UINTN num) {
  static const char hx[] = "0123456789ABCDEF";
  nm[0] = 'B'; nm[1] = 'o'; nm[2] = 'o'; nm[3] = 't';
  nm[4] = hx[num >> 12 & 15]; nm[5] = hx[num >> 8 & 15]; nm[6] = hx[num >> 4 & 15]; nm[7] = hx[num & 15];
  nm[8] = 0;
}
static void put_desc(UINT8 *opt, UINTN n) {  // a load option's description, as ASCII
  char t[64]; UINTN i, j = 0;
  for (i = 6; i + 1 < n && j < 63 && (opt[i] | opt[i + 1]); i += 2) t[j++] = opt[i] >= 32 && opt[i] < 127 ? opt[i] : '?';
  t[j] = 0; puts_(t);
}
static void uefi_bootorder(EFI_HANDLE img) {
  static CHAR16 bo[] = L"BootOrder", bc[] = L"BootCurrent";
  static CHAR16 desc[] = L"CalicOS";
  void **rt = (void **)ST->RuntimeServices;
  EFI_LOADED_IMAGE_PROTOCOL *li; UINT8 *dev, *file, *h = 0, opt[600], old[600];
  UINT16 ord[65]; CHAR16 nm[9];
  UINTN n, i, l, p = 0, b, k, dl, cnt = 0; UINT64 got;
  UINT32 attr;
  if (!rt) return;
  n = 2; ord[0] = 0xFFFF;
  if (!((GETVAR)rt[3 + 6])(bc, &gGlobalVar, &attr, &n, ord)) { puts_("\nBootCurrent "); puthex(ord[0]); }
  n = 64 * sizeof(ord[0]);
  got = ((GETVAR)rt[3 + 6])(bo, &gGlobalVar, &attr, &n, ord);
  if (!got) {
    cnt = n / 2;
    puts_("\nBootOrder:");
    for (k = 0; k < n / 2 && k < 8; k++) {
      boot_name(nm, ord[k]); puts_("\n  "); puthex(ord[k]); puts_(" ");
      l = sizeof(old);
      if (!((GETVAR)rt[3 + 6])(nm, &gGlobalVar, &attr, &l, old)) put_desc(old, l); else puts_("(missing)");
    }
  } else puts_("\nBootOrder: none");
  if (BS->HandleProtocol(img, &gLoadedImage, (void **)&li) || !li->FilePath) return;
  if (!is_apple()) {
    if (is_removable(li->DeviceHandle)) { puts_("\nRemovable disk: boot list left alone"); return; }
    if (got && got != 0x800000000000000EULL) {  // Anything but "not found": there is a list we can't read
      puts_("\nBootOrder not readable: left alone"); return;
    }
  }
  if (BS->HandleProtocol(li->DeviceHandle, &gDevPath, (void **)&dev)) return;
  file = (UINT8 *)li->FilePath;
  dl = dp_len(dev, 0);
  while (p < dl) {  // the hard drive (partition) node
    l = dev[p + 2] | dev[p + 3] << 8;
    if (dev[p] == 4 && dev[p + 1] == 1 && l >= 42) h = dev + p;
    if (l < 4) break;
    p += l;
  }
  b = dp_len(file, 1);
  if (!h || !b) { puts_("\nBoot0080: no partition path"); return; }
  l = h[2] | h[3] << 8;
  n = 0;
  opt[n++] = 1; opt[n++] = 0; opt[n++] = 0; opt[n++] = 0;  // LOAD_OPTION_ACTIVE
  opt[n++] = (UINT8)(l + b); opt[n++] = (UINT8)((l + b) >> 8);
  for (i = 0; i < sizeof(desc); i++) opt[n++] = ((UINT8 *)desc)[i];
  if (n + l + b > sizeof(opt)) return;
  for (i = 0; i < l; i++) opt[n++] = h[i];
  for (i = 0; i < b; i++) opt[n++] = file[i];
  boot_name(nm, 0x80);
  l = sizeof(old);
  if (!((GETVAR)rt[3 + 6])(nm, &gGlobalVar, &attr, &l, old) && l == n) {
    for (i = 0; i < n && old[i] == opt[i]; i++);
    if (i == n) l = 0;
  }
  if (l) puts_(((SETVAR)rt[3 + 8])(nm, &gGlobalVar, 7, n, opt) ? "\nBoot0080: not saved" : "\nBoot0080: saved CalicOS");
  else puts_("\nBoot0080: already CalicOS");
  if (is_apple()) cnt = 0;
  else if (cnt && ord[0] == 0x80) { puts_("\nBootOrder: 0080 is first already"); return; }
  for (i = k = 0; i < cnt; i++) if (ord[i] != 0x80) ord[k++] = ord[i];  // take 0080 out, then put it first
  for (i = k; i > 0; i--) ord[i] = ord[i - 1];
  ord[0] = 0x80;
  puts_(((SETVAR)rt[3 + 8])(bo, &gGlobalVar, 7, 2 * (k + 1), ord) ? "\nBootOrder: not saved" :
        k ? "\nBootOrder: 0080 first, the others kept" : "\nBootOrder: 0080");
}

static void apple_clear(void) {
  static CHAR16 n1[] = L"efi-boot-device", n2[] = L"efi-boot-device-data", n3[] = L"BootCampHD",
                n4[] = L"efi-boot-next";
  CHAR16 *nm[4] = {n1, n2, n3, n4};
  static const char *pn[4] = {"efi-boot-device", "efi-boot-device-data", "BootCampHD", "efi-boot-next"};
  void **rt = (void **)ST->RuntimeServices;
  CHAR16 *v = ST->FirmwareVendor;
  UINT8 old[1024]; UINTN n; UINT32 attr; int k;
  if (!v || v[0] != 'A' || v[1] != 'p' || v[2] != 'p' || v[3] != 'l' || v[4] != 'e' || !rt) return;
  for (k = 0; k < 4; k++) {
    n = sizeof(old);
    EFI_STATUS st = ((GETVAR)rt[3 + 6])(nm[k], &gAppleBoot, &attr, &n, old);
    if (st == EFI_SUCCESS || st == EFI_BUFFER_TOO_SMALL) {
      puts_("\nNVRAM: deleting "); puts_(pn[k]);
      puts_(((SETVAR)rt[3 + 8])(nm[k], &gAppleBoot, 0, 0, 0) ? " failed" : " ok");
    }
  }
}

// Try once: \TRYNEW present -> delete it, boot \KernelNew.BIN.C. If the delete
// fails, do not try (a hang would then repeat forever).
static int try_new(EFI_FILE_PROTOCOL *root) {
  EFI_FILE_PROTOCOL *f;
  if (root->Open(root, &f, (CHAR16 *)L"\\TRYNEW", 3, 0)) return 0;
  return f->Delete(f) == 0;
}

// AMD FCH watchdog (MMIO 0xFEB00000, as tools/hp/Wdt.HC): only when the SMBus
// controller at 00:14.0 is AMD's 790B and the watchdog is not disabled.
static void wdt_arm(UINT32 sec) {
  volatile UINT32 *w = (volatile UINT32 *)0xFEB00000ULL;
  UINT32 v;
  // Runs after ExitBootServices: no puts_ (a firmware call) here.
  if (pci_rd(0, 0x14, 0, 0) != 0x790B1022) return;
  v = w[0];
  if (v == 0xFFFFFFFF || (v & 8)) return;
  w[0] = v;               // clear "fired" (write 1)
  v = w[0] & ~6u;         // reset, not power off
  w[0] = v & ~1u;
  w[1] = sec;
  w[0] = v | 1;
  w[0] = v | 1 | 0x80;    // start counting
}

static UINT64 self_lo, self_hi, stack_at;
static int in_low(UINT64 a, UINT64 b) { return a < 0x1000000 && b > 0x100000; }

// Our own identity page tables (2 MB pages, so also on CPUs without 1 GB pages),
// loaded right after ExitBootServices. The firmware's may sit between 1 MB and
// 16 MB, which the loader zeroes for the kernel: still using them there would
// fault (seen as a reset on a 2009 MacBook Pro).
static UINT64 pt_base;
static void pt_build(UINT64 need_top) {
  UINT64 gb = (need_top + 0x3FFFFFFFULL) >> 30, i, j, a = 0xFFFFFFFF, *pml4, *pdpt, *pd; EFI_STATUS s;
  if (gb < 4) gb = 4;
  if (gb > 512) gb = 512;
  if ((s = BS->AllocatePages(AllocateMaxAddress, EfiLoaderData, 2 + gb, &a))) fail("page tables", s);
  if (in_low(a, a + (2 + gb) * 4096)) fail("page tables in low 16 MB", a);
  pml4 = (UINT64 *)a; pdpt = pml4 + 512; pd = pdpt + 512;
  memset_(pml4, 0, (2 + gb) * 4096);
  pml4[0] = (UINT64)pdpt | 3;
  for (i = 0; i < gb; i++) {
    pdpt[i] = (UINT64)(pd + i * 512) | 3;
    for (j = 0; j < 512; j++) pd[i * 512 + j] = (i << 30 | j << 21) | 0x83;  // present, writable, 2 MB
  }
  pt_base = a;
}

// A 24x24 square at the top right of the screen, counted from the right: works
// after ExitBootServices (no firmware calls), for machines that show nothing else.
static void mark(CALICOS_EFI_INFO *f, UINT32 slot, UINT32 rgb) {
  UINT32 *fb = (UINT32 *)f->fb, x, y, x0;
  if (covered || !f->sig || f->width < 64 + slot * 32) return;
  x0 = f->width - 40 - slot * 32;
  for (y = 16; y < 40; y++)
    for (x = 0; x < 24; x++) fb[(UINT64)y * f->pitch + x0 + x] = rgb;
}

static UINT32 menu(void) {
  EFI_INPUT_KEY key; int t;
  puts_("\nCalicOS (UEFI)\n\n  1. Start CalicOS\n  2. Command Prompt, no desktop\n  3. Safe mode with Command Prompt, if CalicOS doesn't start\n"
        "  4. Safe mode with Calico C Shell\n  5. Simple screen, if the picture is wrong\n  6. Safe mode, simple screen\n\n"
        "Selection (Enter = 1, 1 in 5 s): ");
  for (t = 0; t < 500; t++) {
    if (!ST->ConIn->ReadKeyStroke(ST->ConIn, &key)) {
      if (key.UnicodeChar >= '1' && key.UnicodeChar <= '6') return key.UnicodeChar - '0';
      if (key.UnicodeChar == '\r') return 1;
    }
    BS->Stall(10000);
  }
  return 1;
}

EFI_STATUS EFIAPI efi_main(EFI_HANDLE img, EFI_SYSTEM_TABLE *st) {
  UINT64 ksz, mapbuf, gdt; UINTN msz, key, dsz, cap; UINT32 ver, mode, entry, i;
  UINT8 *k = (UINT8 *)KLOAD; EFI_STATUS s; CALICOS_EFI_INFO inf; int trying, shell;
  ST = st; BS = st->BootServices; img_h = img;
  BS->SetWatchdogTimer(0, 0, 0, 0);
  {
    CONSOLE_CONTROL *cc;
    if (!BS->LocateProtocol(&gConCtl, 0, (void **)&cc)) cc->SetMode(cc, 0);  // text
  }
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
  apple_clear();
  uefi_bootorder(img);
  mode = menu();
  // The kernel only knows 1, 2 and 3: what else was chosen goes in the mode word
  shell = mode == 4;
  if (shell) mode = 3;
  if (mode >= 5) {  // 640x480 drawing, whatever \VIDEO.TXT says; 6 is safe mode, 5 standard
    want_scaled = 1;
    video_forced = 1;
    mode = mode == 6 ? 3 : 1;
  }
  {
    EFI_FILE_PROTOCOL *r = open_root(img);
    read_video(r);
    selecting_video = mode == 1;
    gop_setup(&inf);
    selecting_video = 0;
    if (mode == 1) {
      splash(&inf);
      if (!covered) {  // Requested text, or no safe way to cover the display.
        covered = 1;
        reveal();
      }
    }
    puts_("\nFirmware: ");
    {
      char v[64]; int j;
      for (j = 0; j < 63 && ST->FirmwareVendor && ST->FirmwareVendor[j]; j++) v[j] = (char)ST->FirmwareVendor[j];
      v[j] = 0; puts_(v);
    }
    puts_(" rev "); puthex(ST->FirmwareRevision); puts_(", UEFI "); puthex(ST->Hdr.Revision);
    puts_("\nLoader at "); puthex(self_lo); puts_(", stack "); puthex(stack_at);
    trying = try_new(r);
    if (trying) {  // no \KernelNew.BIN.C (or the firmware cannot open it): boot as usual
      EFI_FILE_PROTOCOL *t;
      if (r->Open(r, &t, (CHAR16 *)L"\\KernelNew.BIN.C", 1, 0)) { puts_("\nTRYNEW but no \\KernelNew.BIN.C\n"); trying = 0; }
      else t->Close(t);
    }
    if (trying) puts_("\nTRYNEW: booting \\KernelNew.BIN.C once, watchdog armed\n");
    puts_("\nLoading kernel...\n");
    load_kernel(r, trying ? (CHAR16 *)L"\\KernelNew.BIN.C" : (CHAR16 *)L"\\Kernel.BIN.C", &ksz);
  }
  if (kbuf) k = (UINT8 *)kbuf;
  if (*(UINT64 *)(k + K_GDT + 0x40) != 0x00209A0000000000ULL) fail("kernel layout (GDT) mismatch", *(UINT64 *)(k + K_GDT + 0x40));
  if (!(entry = find_entry32(k + 32, ksz - 32))) fail("no 32-bit entry", 0);
  mem_init_zero(k + 32);

  // Memory map buffer, with room for the map to grow.
  msz = 0;
  BS->GetMemoryMap(&msz, 0, &key, &dsz, &ver);
  cap = msz + 16 * 1024;
  mapbuf = 0xFFFFFFFF;  // keep it below 4 GB but out of the low 16 MB
  if ((s = BS->AllocatePages(AllocateMaxAddress, EfiLoaderData, (cap + 0xFFF) >> 12, &mapbuf))) fail("map buffer", s);
  if (in_low(mapbuf, mapbuf + cap)) fail("map buffer in low 16 MB", mapbuf);
  if (in_low(self_lo, self_hi)) fail("loader image in low 16 MB", self_lo);
  if (in_low(stack_at - 0x10000, stack_at + 0x1000)) fail("loader stack in low 16 MB", stack_at);
  if (kbuf && (self_lo < BOOT_RAM_LIMIT || stack_at < BOOT_RAM_LIMIT + 0x10000 || mapbuf < BOOT_RAM_LIMIT))
    fail("loader below 0x97000", self_lo);
  {  // What the kernel will get: the memory map as build_e820 makes it now, and where
     // the firmware keeps its CPU tables. Written to the log, for machines that fail later.
    UINT64 cr3, top = 0x100000000ULL, e;
    struct __attribute__((packed)) { UINT16 lim; UINT64 base; } gd, id;
    __asm__ volatile("mov %%cr3,%0; sgdt %1; sidt %2" : "=r"(cr3), "=m"(gd), "=m"(id));
    puts_("CR3 "); puthex(cr3); puts_(" GDT "); puthex(gd.base); puts_(" IDT "); puthex(id.base); puts_("\n");
    msz = cap;
    if (!BS->GetMemoryMap(&msz, (EFI_MEMORY_DESCRIPTOR *)mapbuf, &key, &dsz, &ver)) {
      UINT8 *q;
      puts_("Physical top "); puthex(build_e820((UINT8 *)mapbuf, msz, dsz, k)); puts_(" from "); putdec(raw_n); puts_(" ranges");
      puts_(", low_top "); puthex(low_top); puts_(", E801 "); putdec(*(UINT16 *)(k + K_E801));
      puts_(" KB + "); putdec(*(UINT16 *)(k + K_E801 + 2)); puts_(" x 64 KB\n");
      for (q = k + K_E820; *(UINT64 *)(q + 8); q += E820_SIZE) {
        puthex(*(UINT64 *)q); puts_(" +"); puthex(*(UINT64 *)(q + 8)); puts_(" type "); putdec(q[16]); puts_("\n");
      }
    }
    e = self_hi; if (e > top) top = e;
    e = stack_at + 0x1000; if (e > top) top = e;
    e = mapbuf + cap; if (e > top) top = e;
    if (kbuf) { e = kbuf + ksz; if (e > top) top = e; }
    if (inf.sig) { e = inf.fb + (UINT64)inf.pitch * inf.height * 4; if (e > top) top = e; }
    pt_build(top);
    puts_("Own page tables at "); puthex(pt_base); puts_("\n");
  }
  puts_("Map buffer "); puthex(mapbuf); puts_(", exiting boot services.\n");
  log_save();
  if (splash_timer) BS->CloseEvent(splash_timer);
  splash_poll(0, 0);
  if (covered) inf.mode |= SPLASH_VISIBLE;
  if (shell) inf.mode |= SHELL_MODE;
  for (i = 0; i < 4; i++) {
    msz = cap;
    if ((s = BS->GetMemoryMap(&msz, (EFI_MEMORY_DESCRIPTOR *)mapbuf, &key, &dsz, &ver))) fail("memory map", s);
    if (!BS->ExitBootServices(img, key)) break;
  }
  if (i == 4) fail("ExitBootServices", 0);
  // No firmware calls from here on.
  __asm__ volatile("cli");
  __asm__ volatile("mov %0,%%cr3" : : "r"(pt_base) : "memory");
  mark(&inf, 1, 0xFFFFFF);  // white: boot services exited, own page tables in use
  if (kbuf) { memcpy_((void *)KLOAD, (void *)kbuf, ksz); k = (UINT8 *)KLOAD; }
  usb_dma_off();
  if (trying) wdt_arm(300);
  *(UINT32 *)(k + K_BOOT_SRC) = BOOT_SRC_HARDDRV;
  *(UINT32 *)(k + K_BOOT_BLK) = mode;
  *(UINT32 *)(k + K_RUN_LEVEL) = 1 | (inf.sig ? 2 : 0);  // RLF_16BIT, RLf_VGA = graphics
  *(UINT32 *)(k + K_BOOT_BASE) = (UINT32)KBASE;
  *(UINT32 *)(k + K_PATCH_BASE) = (UINT32)(KBASE + *(UINT64 *)(k + K_PATCH_OFF) - 32);
  *(UINT64 *)(k + K_PHYS) = build_e820((UINT8 *)mapbuf, msz, dsz, k);
  // CalicOS keeps its fixed area, page tables and first heap from 1 MB up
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
  mark(&inf, 0, 0x00FF00);  // green: entering the kernel
  memcpy_((void *)TRAMP, tramp_start, tramp_end - tramp_start);
  ((void (*)(UINT64, UINT64))TRAMP)((UINT64)(k + K_GDT_PTR), entry);
  return 0;
}
