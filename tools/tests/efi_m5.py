#!/usr/bin/env python3
"""Compare the Calico C loader's handoff (M5) with the C loader's (docs/CALICO-C-M5.md).

  python3 tools/tests/efi_m5.py build/calicos-REV.raw      everything
  python3 tools/tests/efi_m5.py --again                    don't compile again
  python3 tools/tests/efi_m5.py --host                     the C side and its checks only

IMAGE is only read. The C side: the functions and the lines of efi_main that make the
handoff are cut out of tools/uefi/loader.c and compiled for this PC in build/vm/efi-m5.
The Calico C side: HandTest.HC, the loader's own LdrKernel.HC and LdrMap.HC with made-up
firmware answers, compiled in CalicOS and run under OVMF. Both get the same file of cases
(kernels, memory maps, refused allocations) and must leave the same bytes.

Then both real loaders start under OVMF, and the kernel stops at its first instruction. The map
the Calico C loader used is read from its memory and given to the C side. Exit 0: all passed.
"""
import argparse
from pathlib import Path
import random
import re
import shutil
import struct
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools import check_kernel  # noqa: E402
from tools.check_pe import check  # noqa: E402
from tools.tests import efi_m4  # noqa: E402
from tools.tests.efi_vm import FW, compile_jobs, run  # noqa: E402

WORK = ROOT / "build/vm/efi-m5"
UEFI = ROOT / "tools/uefi"
NOT_FOUND = 0x800000000000000E
MAX_KERNEL = 0x95000 - 0x7C00
E820, INFO, PHYS = 68, 68 + 46*20, 1028
MB, GB = 1 << 20, 1 << 30

# Around the C loader's own text: firmware answers from the case, and a way back from fail().
C_HEAD = r"""
#include <setjmp.h>
#include <stdio.h>
#include <stdlib.h>
#include "efi.h"
static EFI_SYSTEM_TABLE *ST;
static EFI_BOOT_SERVICES mock_bs, *BS = &mock_bs;
static EFI_GUID gFileInfo;
static char logbuf[16384];
static UINTN logn;
static UINT64 kbuf;
static int covered = 1, selecting_video;
static jmp_buf stop;
static const char *bad;
static UINT64 bad_value;
static void fail(const char *msg, UINT64 v) { bad = msg; bad_value = v; longjmp(stop, 1); }
"""
C_TAIL = r"""
typedef struct {
  UINT64 kernel, mode, low_status, high_at, high_status, read_status, read_size;
  UINT8 inf[40];
  UINT64 stride, map_size;
} CASE;
static CASE *c;
static UINT8 *kern[64], *work, *out;
static UINT64 kern_size[64], trace[32], traces;
static void put(UINT64 v) { *(UINT64 *)out = v; out += 8; }
static void put_bytes(const void *b, UINT64 n) { put(n); memcpy_(out, b, n); out += (n + 7) & ~7ULL; }
static void note(UINT64 a, UINT64 b, UINT64 d, UINT64 e) {
  UINT64 *p = trace + 4 * traces++;
  p[0] = a; p[1] = b; p[2] = d; p[3] = e;
}
static EFI_STATUS EFIAPI t_pages(UINTN type, UINTN mem, UINTN pages, UINT64 *addr) {
  note(type, mem, pages, *addr);
  if (type == AllocateAddress) return c->low_status;
  *addr = c->high_at;
  return c->high_status;
}
static EFI_STATUS EFIAPI t_read(EFI_FILE_PROTOCOL *f, UINTN *n, void *b) {
  note(100, *n, (UINT64)b, 0);
  *n = c->read_size;
  memcpy_(work, kern[c->kernel], kern_size[c->kernel]);
  return c->read_status;
}
static EFI_FILE_PROTOCOL file;
static EFI_STATUS EFIAPI t_open(EFI_FILE_PROTOCOL *f, EFI_FILE_PROTOCOL **g, CHAR16 *n, UINT64 m, UINT64 a) {
  *g = &file;
  return 0;
}
static EFI_STATUS EFIAPI t_close(EFI_FILE_PROTOCOL *f) { return 0; }
static EFI_STATUS EFIAPI t_info(EFI_FILE_PROTOCOL *f, EFI_GUID *g, UINTN *n, void *b) {
  ((EFI_FILE_INFO *)b)->FileSize = kern_size[c->kernel];
  return 0;
}
static void one(UINT8 *map) {
  static UINT64 ksz, at, top;
  static UINT32 entry;
  traces = logn = kbuf = 0; bad = 0; bad_value = 0;
  jmp16_end = raw_n = low_top = 0;
  memset_(work, 0, 0x200000);
  if (!setjmp(stop)) {
    load_kernel(&file, 0, &ksz);
    at = kbuf ? kbuf : KLOAD;
    prepare(work, ksz, &entry);
    if (!c->stride) fail("no stride: loader.c would divide by it", 0);
    top = told(work, map, c->map_size, c->stride);
    handoff(work, c->mode, map, c->map_size, c->stride, c->inf);
  }
  put(traces); put_bytes(trace, 32 * traces);
  put_bytes(bad ? bad : "", bad ? __builtin_strlen(bad) : 0); put(bad_value);
  put_bytes(logbuf, logn);
  if (!bad) {
    put(at); put(entry); put(raw_n); put(low_top); put(top); put(0); put(0);
    put_bytes(work, ksz);
  }
}
int main(int argc, char **argv) {
  UINT8 *in = malloc(64 << 20), *p = in, *res = calloc(1, 64 << 20);
  FILE *f = fopen(argv[1], "rb");
  UINT64 i, n;
  if (!f || !fread(in, 1, 64 << 20, f)) return 1;
  fclose(f);
  work = malloc(0x200000);
  out = res;
  mock_bs.AllocatePages = t_pages;
  file.Open = t_open; file.Close = t_close; file.Read = t_read; file.GetInfo = t_info;
  n = *(UINT64 *)p; p += 8;
  for (i = 0; i < n; i++) {
    kern_size[i] = *(UINT64 *)p; kern[i] = p + 8;
    p += 8 + ((kern_size[i] + 7) & ~7ULL);
  }
  n = *(UINT64 *)p; p += 8;
  for (i = 0; i < n; i++) {
    c = (CASE *)p; p += sizeof(CASE);
    one(p);
    p += (c->map_size + 7) & ~7ULL;
  }
  f = fopen(argv[2], "wb");
  return !f || fwrite(res, 1, out - res, f) != (UINT64)(out - res) || fclose(f);
}
"""


def only(pattern, text, what):
    """The single place in loader.c that PATTERN describes."""
    found = re.findall(pattern, text, re.DOTALL | re.MULTILINE)
    if len(found) != 1:
        sys.exit(f"tools/uefi/loader.c: {len(found)} x {what}, expected 1. Has it changed?")
    return found[0]


def c_source(text):
    """The C loader's handoff as a program, from its own text."""
    parts = [C_HEAD, only(r"^#define KLOAD .*?^#define CALICOS_EFI_SIG[^\n]*\n", text, "defines")]
    parts += [only(rf"^typedef struct __attribute__\(\(packed\)\) \{{[^}}]*\}} {name};", text, name)
              for name in ("CALICOS_EFI_INFO", "E820")]
    for name in ("memcpy_", "memset_", "puts_", "putdec", "puthex", "load_kernel"):
        parts.append(only(rf"^static [^\n;]*\b{name}\([^;{{]*\) \{{(?:[^\n]*\}}\n|.*?^\}}\n)", text, name))
    parts.append(only(r"^static UINT64 jmp16_end;[^\n]*\n", text, "jmp16_end"))
    parts += [only(rf"^static [^\n;]*\b{name}\([^;{{]*\) \{{.*?^\}}\n", text, name)
              for name in ("find_entry32", "mem_init_zero", "e820_type")]
    parts.append(only(r"^static UINT64 raw_n;.*?^static UINT64 low_top;[^\n]*\n", text, "raw_n"))
    parts.append(only(r"^static UINT64 build_e820\(.*?^\}\n", text, "build_e820"))
    # Three pieces of efi_main. The names of its variables become parameters.
    body = only(r"^EFI_STATUS EFIAPI efi_main\(.*?^\}\n", text, "efi_main")
    checks = only(r"^  if \(\*\(UINT64 \*\)\(k \+ K_GDT \+ 0x40\).*?mem_init_zero\(k \+ 32\);\n",
                  body, "kernel checks")
    parts.append("static void prepare(UINT8 *k, UINT64 ksz, UINT32 *out_entry) {\n  UINT32 entry;\n"
                 + checks + "  *out_entry = entry;\n}\n")
    log = only(r'^      puts_\("Physical top "\).*?^      \}\n', body, "map log")
    parts.append("static UINT64 told(UINT8 *k, UINT8 *mapbuf, UINT64 msz, UINT64 dsz) {\n"
                 "  UINT8 *q; UINT64 top = 0;\n"
                 + log.replace("puthex(build_e820(", "puthex(top = build_e820(") + "  return top;\n}\n")
    tell = only(r"^  \*\(UINT32 \*\)\(k \+ K_BOOT_SRC\) = .*?^  \*\(UINT64 \*\)\(k \+ K_GDT_PTR \+ 2\) "
                r"= gdt;\n", body, "handoff")
    clear = "  memset_((void *)0x100000, 0, low_top - 0x100000);\n"
    if tell.count(clear) != 1:
        sys.exit("tools/uefi/loader.c: the clearing of low memory has changed")
    parts.append("static void handoff(UINT8 *k, UINT32 mode, UINT8 *mapbuf, UINT64 msz, UINT64 dsz,"
                 " void *info) {\n  UINT64 gdt; UINT32 i; CALICOS_EFI_INFO inf;\n"
                 "  memcpy_(&inf, info, sizeof(inf));\n" + tell.replace(clear, "") + "}\n")
    return "\n".join(parts) + C_TAIL


def build_c():
    source, program = WORK / "handoff.c", WORK / "handoff"
    source.write_text(c_source((UEFI / "loader.c").read_text()))
    run("clang", "-O1", "-fno-builtin", "-fno-strict-aliasing", "-fshort-wchar", "-w", "-I", UEFI,
        "-o", program, source)
    return program


# Kernels.

def fake_kernel(size=0x2000, jump=0x1100, target=0x1300, seed=1):
    """Noise with the few things the loader looks for: any stray write or missed zero shows."""
    noise = random.Random(seed)
    k = bytearray(noise.randbytes(size).replace(b"\x66\xea", b"\x66\x90"))
    struct.pack_into("<QQ", k, 16, size - 64, size)
    struct.pack_into("<Q", k, 1056 + 0x40, 0x00209A0000000000)
    # One jump that leads out of the file and one to another selector come first.
    k[0x900:0x908] = b"\x66\xea" + struct.pack("<IH", size, 0x20)
    k[0xA00:0xA08] = b"\x66\xea" + struct.pack("<IH", target, 0x28)
    at = 32 + jump
    k[at:at+8] = b"\x66\xea" + struct.pack("<IH", target, 0x20)
    mem = (jump + 8 + 7) & -8
    k[32+mem:32+mem+80] = bytes(80)
    k[size-64:size-58] = struct.pack("<BIB", 20, 14, 0)
    return k


def changed(kernel, at, data):
    k = bytearray(kernel)
    k[at:at+len(data)] = data
    return k


# Memory maps: lists of (type, start, pages[, attribute]).

def pack(ranges, stride=48, tail=0):
    """As GetMemoryMap would write it. What the entries have no meaning for is noise."""
    out, noise = b"", random.Random(7)
    for t, start, pages, *_ in ranges:
        out += struct.pack("<IIQQQQ", t, noise.getrandbits(32), start, noise.getrandbits(64),
                           pages, 15) + noise.randbytes(max(0, stride - 40))
    return stride, out + noise.randbytes(tail)


def lay(items, start=0):
    """(type or None for a hole, bytes) one behind the other."""
    out = []
    for t, size in items:
        if t is not None:
            out.append((t, start, size >> 12))
        start += size
    return out


def logged(ranges):
    """A map that gives the ranges a loader has written to TOSLOAD.TXT."""
    types = {1: 7, 2: 0, 3: 9, 4: 10, 5: 8}
    return [(types[t], start, size >> 12) for start, size, t in ranges]


# QEMU with 2 GB, from the C loader's TOSLOAD.TXT, and the numbers it wrote with them.
QEMU_2G = [(0x0, 0xA0000, 1), (0x100000, 0x700000, 1), (0x800000, 0x8000, 4), (0x808000, 0x3000, 1),
           (0x80B000, 0x1000, 4), (0x80C000, 0x6000, 1), (0x812000, 0x1000, 2), (0x813000, 0x1000, 1),
           (0x814000, 0xEC000, 4), (0x900000, 0x7E23F000, 1), (0x7EB3F000, 0xC1000, 2),
           (0x7EC00000, 0xFD2000, 1), (0x7FBD2000, 0x280000, 2), (0x7FE52000, 0x12000, 3),
           (0x7FE64000, 0x80000, 4), (0x7FEE4000, 0x8000, 1), (0x7FEEC000, 0x84000, 2),
           (0x7FF70000, 0x90000, 4), (0xE0000000, 0x10000000, 2), (0xFEFFC000, 0x4000, 2)]
QEMU_2G_LOG = ("Physical top 0x00000000FF000000 from 20 ranges, low_top 0x0000000000800000, "
               "E801 7168 KB + 32179 x 64 KB\n"
               + "".join(f"0x{s:016X} +0x{n:016X} type {t}\n" for s, n, t in QEMU_2G))


def apple(seed, pieces=40):
    """Like a 2009 MacBook Pro: RAM below 3 GB in dozens of pieces, with runtime services,
    ACPI and reserved ranges between them, some touching, then device memory, then more RAM."""
    r = random.Random(seed)
    items = [(7, 0x8F000), (0, 0x11000), (None, 0x60000), (7, 0x700000 + r.randrange(16) * MB)]
    for _ in range(pieces):
        items.append((r.choice((1, 2, 3, 4, 7, 7)), r.randrange(1, 9000) << 12))
        for _ in range(r.choice((0, 1, 1, 2, 3))):
            items.append((r.choice((0, 5, 6, 6, 9, 10, 10, 13)), r.randrange(1, 300) << 12))
        if r.random() < 0.15:
            items.append((None, r.randrange(1, 64) << 12))
    items += [(0, 0x500000), (None, 32 * MB), (11, 256 * MB)]
    ranges = lay(items) + [(11, 0xFEC00000, 1), (11, 0xFEE00000, 1), (12, 0xFFC00000, 4),
                           (7, 4 * GB, 0x140000)]
    if seed % 2:
        r.shuffle(ranges)  # the order isn't promised
    return ranges


def noise_map(seed):
    """Anything goes: overlaps, empty ranges, unknown types, addresses up to 2^64."""
    r = random.Random(seed)
    out = []
    for _ in range(r.randrange(1, 330)):
        t = r.choice((*range(16), 7, 7, 7, 0x70000000, 0x80000001, 0xFFFFFFFF))
        start = r.choice((r.randrange(0, 0x3000), r.randrange(0x100000), r.getrandbits(52))) << 12
        out.append((t, start, r.choice((0, 1, 2, 16, 256, r.randrange(1 << 20)))))
    return out


RAM = [(7, 0, 0xA0), (7, 0x100000, 0x1FF00)]  # 512 MB, the usual hole


def maps():
    """name -> (map, stride, bytes left over at the end)."""
    apart = [(7, 0x100000 + i * 0x4000000, 0x100) for i in range(300)]  # RAM, never touching
    mixed = lay([(7 if i % 2 else 6, 0x100000) for i in range(300)])
    last_reserved = [*apart[:60], (0, 0x700000000, 16)]
    res = {
        "ram": (RAM, 48, 0),
        "qemu-2g": (logged(QEMU_2G), 48, 0),
        "empty": ([], 48, 0),
        "one-page": ([(7, 0, 1)], 48, 0),
        "types": (lay([(t, 0x200000) for t in (*range(18), 0x7FFFFFFF, 0x80000000)]), 48, 0),
        "touching": (lay([(t, 0x300000) for t in (7, 1, 2, 3, 4, 0, 5, 6, 13, 9, 9, 10, 8, 7)]), 48, 0),
        "same-start": ([(7, 0, 256), (0, 0, 256), (9, 0, 1), *RAM], 48, 0),
        "empty-ranges": ([(7, 0, 0), (0, 0x100000, 0), *RAM, (6, 0x100000, 0)], 48, 0),
        "backwards": (list(reversed(lay([(7 if i % 3 else 10, 0x180000) for i in range(80)]))), 48, 0),
        "exactly-44": (mixed[:44], 48, 0), "exactly-45": (mixed[:45], 48, 0),
        "256-ranges": (mixed[:256], 48, 0), "257-ranges": (mixed[:257], 48, 0),
        "300-ranges": (mixed, 48, 0),
        # As on an HP 17 laptop, 2 January 2027: many small pieces that touch, and most memory at the end
        "299-that-join": ([(7, 0, 0x9F), (0, 0x9F000, 1), *((1 + i % 4, 0x100000 + i * 0x100000, 0x100) for i in range(296)),
                           (7, 4*GB, 0x140000)], 48, 0),
        "256-then-devices": (mixed[:256] + [(11, 0xF0000000, 16)] * 9, 48, 0),
        "devices-between": ([x for r in mixed[:200] for x in (r, (11, 0xF0000000, 1))], 48, 0),
        "usable-44": (apart[:44], 48, 0), "usable-45": (apart[:45], 48, 0),
        "usable-300": (apart, 48, 0),
        "usable-then-top": (last_reserved, 48, 0),
        "usable-and-holes": (lay([x for i in range(70) for x in ((7, 0x200000), (None, 0x1000))]), 48, 0),
        "reserved-only": (lay([x for i in range(70) for x in ((0, 0x1000 * (1 + i % 9)), (None, 0x1000))]),
                          48, 0),
        "no-ram-at-1m": ([(7, 0, 0xA0), (7, 0x200000, 0x1000)], 48, 0),
        "ends-at-1m": ([(7, 0, 0x100)], 48, 0),
        "over-1m": ([(7, 0, 0x180)], 48, 0),
        "hole-at-8m": ([(7, 0, 0xA0), (7, 0x100000, 0x700), (10, 0x800000, 8), (7, 0x808000, 0x40000)], 48, 0),
        "ends-at-16m": ([(7, 0, 0xA0), (7, 0x100000, 0xF00)], 48, 0),
        "starts-at-16m": ([(7, 0, 0xA0), (7, 0x100000, 0xE00), (7, 0x1000000, 0x1000)], 48, 0),
        "16m-and-a-bit": ([(7, 0, 0xA0), (7, 0x100000, 0xF0F)], 48, 0),
        "e801-full": ([(7, 0, 0xA0), (7, 0x100000, (4*GB >> 12) + 0xF00 - 16)], 48, 0),
        "e801-over": ([(7, 0, 0xA0), (7, 0x100000, (64*GB >> 12))], 48, 0),
        "high-bit": ([*RAM, (0, 0xFFFFFFFF00000000, 0x1000), (7, 0x8000000000000000, 16)], 48, 0),
        "part-of-an-entry": (RAM, 48, 47),
    }
    for stride in (40, 44, 56, 64, 80, 104, 256):
        res[f"stride-{stride}"] = (apple(stride), stride, stride // 2)
    for seed in range(1, 13):
        res[f"apple-{seed}"] = (apple(seed, 18 + 3 * seed), 48, 0)
    for seed in range(1, 41):
        res[f"noise-{seed}"] = (noise_map(seed), random.Random(seed).choice((40, 48, 48, 64)), 0)
    return res


class Case:
    """fail: text both must stop with. own: the Calico C loader's alone, where the C loader
    doesn't look. map: (stride, bytes)."""

    def __init__(self, kernel, map, mode=1, low=0, high_at=0x1E000000, high=0, read=0, short=0,
                 sig=True, fail=None, own=None, ranges=None):
        self.kernel, self.map, self.mode, self.low = kernel, map, mode, low
        self.high_at, self.high, self.read, self.short = high_at, high, read, short
        self.info = (struct.pack("<IIQ6I", 0x49464554, 3, 0xC0000000, 1440, 900, 1472, 1, 800, 600)
                     if sig else bytes(40))
        self.fail, self.own, self.ranges = fail, own, ranges


def cases(real=None):
    good = fake_kernel()
    ram = pack(RAM)
    res = {}
    for n, (name, (ranges, stride, tail)) in enumerate(maps().items()):
        # Every third one with the kernel read elsewhere. "ram" is 0, "qemu-2g" is 1.
        res[f"map {name}"] = Case(good, pack(ranges, stride, tail), mode=1 + n % 3, sig=n % 4 != 3,
                                  low=NOT_FOUND if n % 3 == 0 else 0, ranges=ranges)
    # Where the kernel is read.
    res["staged at 16 MB"] = Case(good, ram, low=NOT_FOUND, high_at=0x1000000)
    res["staged below 4 GB"] = Case(good, ram, low=NOT_FOUND, high_at=0x100000000 - len(good))
    res["staged too low"] = Case(good, ram, low=NOT_FOUND, high_at=0xFFF000,
                                 fail="kernel buffer in low 16 MB")
    res["staged too high"] = Case(good, ram, low=NOT_FOUND, high_at=0x100000000 - len(good) + 4096,
                                  fail="kernel buffer in low 16 MB")
    res["no buffer"] = Case(good, ram, low=NOT_FOUND, high=0x8000000000000009, fail="kernel buffer")
    res["read error"] = Case(good, ram, read=0x8000000000000007, fail="kernel read")
    res["read short"] = Case(good, ram, short=1, fail="kernel read")
    # Kernels.
    res["jump late"] = Case(fake_kernel(0x12000, 0xFFFE, 0x10100), ram)
    res["jump at last place"] = Case(fake_kernel(0x12000, 0xFFFF, 0x10100), ram)
    res["jump too late"] = Case(fake_kernel(0x12000, 0x10000, 0x10100), ram, fail="no 32-bit entry")
    for i in range(1, 8):
        res[f"jump not aligned {i}"] = Case(fake_kernel(jump=0x1100+i, seed=i+1), ram)
    res["biggest"] = Case(fake_kernel(MAX_KERNEL), ram)
    res["jump back"] = Case(fake_kernel(target=0x1100), ram, fail="no 32-bit entry")
    res["GDT moved"] = Case(changed(good, 1056 + 0x47, b"\1"), ram, fail="kernel layout (GDT) mismatch")
    for at in (0, 79):
        res[f"MEM byte {at}"] = Case(changed(good, 32 + 0x1108 + at, b"\1"), ram,
                                     fail="kernel layout (MEM vars) mismatch")
    # What the C loader doesn't look for.
    res["too short"] = Case(good[:1056 + 0x40 + 15], ram, own="kernel too short")
    res["no bytes"] = Case(b"", ram, own="kernel too short")
    res["cut short"] = Case(good[:-1], ram, own="kernel cut short")
    res["MEM past the end"] = Case(changed(fake_kernel(0x2000, 0x1F00, 0x1F20)[:0x1F20+32+0x31], 24,
                                           struct.pack("<Q", 0x1F20+32+0x31)), ram,
                                   own="kernel layout (MEM vars) mismatch")
    for name, at in (("past the end", 0x2000), ("huge", (1 << 64) - 1), ("in the header", 32)):
        res[f"patch table {name}"] = Case(changed(good, 16, struct.pack("<Q", at)), ram,
                                          own="kernel layout (patch table) mismatch")
    res["patch table too long"] = Case(changed(good, len(good) - 63, b"\x0f"), ram,
                                       own="kernel layout (patch table) mismatch")
    res["map stride 0"] = Case(good, (0, ram[1]), own="")
    res["map stride 39"] = Case(good, (39, ram[1]), own="")
    if real:
        res["real kernel"] = Case(real, pack(apple(3)), ranges=apple(3))
        res["real kernel staged"] = Case(real, pack(apple(2)), mode=3, low=NOT_FOUND, ranges=apple(2))
    return res


def padded(data):
    return struct.pack("<Q", len(data)) + bytes(data) + bytes(-len(data) % 8)


def write_cases(path, wanted):
    kernels = []
    for case in wanted.values():
        if case.kernel not in kernels:
            kernels.append(case.kernel)
    assert len(kernels) <= 64, "TEST_KERNELS in HandTest.HC"
    out = struct.pack("<Q", len(kernels)) + b"".join(padded(k) for k in kernels)
    out += struct.pack("<Q", len(wanted))
    for case in wanted.values():
        stride, data = case.map
        out += struct.pack("<7Q", kernels.index(case.kernel), case.mode, case.low, case.high_at, case.high,
                           case.read, len(case.kernel) - case.short)
        out += case.info + struct.pack("<Q", stride) + padded(data)
    path.write_bytes(out)


def results(path, wanted):
    """name -> dict, from a RESULT.BIN."""
    data, at, res = path.read_bytes(), 0, {}

    def number():
        nonlocal at
        at += 8
        return struct.unpack_from("<Q", data, at - 8)[0]

    def block():
        nonlocal at
        size = number()
        at += (size + 7) & -8
        return data[at-((size+7) & -8):][:size]

    for name in wanted:
        r = res[name] = {}
        count = number()
        raw = block()
        r["calls"] = [struct.unpack_from("<4Q", raw, 32*i) for i in range(count)]
        r["fail"], r["value"] = block().decode(), number()
        r["log"] = block().decode()
        if not r["fail"]:
            for key in ("kernel at", "entry", "ranges", "low_top", "top", "lost", "cut"):
                r[key] = number()
            r["kernel"] = block()
    if at != len(data):
        raise ValueError(f"{path.name}: {len(data) - at} bytes left over")
    return res


EXTRA = re.compile(r"(?:Memory map too long|Too many separate pieces)[^\n]*: (\d+)\r\n")


def differences(c, ours):
    """What isn't equal, except the two lines and counts only the Calico C loader has."""
    bad = []
    for key in c.keys() | ours.keys():
        x, y = c.get(key), ours.get(key)
        if key in ("lost", "cut"):
            continue
        if key == "log":
            y = EXTRA.sub("", y)
        if x != y:
            if key == "kernel" and x and y:
                at = [i for i in range(max(len(x), len(y))) if x[i:i+1] != y[i:i+1]]
                x, y = f"{len(at)} bytes from {at[0]}: {x[at[0]:][:24].hex()}", y[at[0]:][:24].hex()
            bad.append(f"{key}: C {x if isinstance(x, str) else repr(x)}, Calico C {y!r}")
    return bad


def ranges_over(source):
    return max(0, len([x for x in source if x[0] not in (11, 12)]) - 256)


def not_taken(source):
    """How many pieces the Calico C loader has no room for: 256 at a time, joined when they are full."""
    kind = {1: 1, 2: 1, 3: 1, 4: 1, 7: 1, 9: 3, 10: 4, 8: 5}
    have, lost = [], 0
    for t, s, n, *_ in source:
        if t in (11, 12):
            continue
        if len(have) == 256:
            joined = []
            for x in have:
                if joined and joined[-1][2] == x[2] and joined[-1][1] == x[0]:
                    joined[-1][1] = x[1]
                else:
                    joined.append(x)
            have = joined
        if len(have) == 256:
            lost += 1
            continue
        at = len(have)
        while at and have[at-1][0] > s:
            at -= 1
        have.insert(at, [s, s + (n << 12), kind.get(t, 2)])
    return lost


def table(kernel):
    """The kernel's E820 table as it reads it: up to the first type 0."""
    res = []
    for i in range(48):
        base, size, kind = struct.unpack_from("<QQI", kernel, E820 + 20*i)
        if not kind:
            return res
        res.append((base, size, kind))
    raise ValueError("the E820 table has no end")


def meaning(case, r):
    """Checks that don't come from either loader, so an equal mistake in both is seen too."""
    k, bad = r["kernel"], []
    source = case.ranges
    clean = [(s, n << 12, t) for t, s, n, *_ in source if n and t not in (11, 12)]
    # Only maps without overlaps: for others there is no right answer.
    order = sorted(clean)
    if any(a + n > b for (a, n, _), (b, _, _) in zip(order, order[1:])):
        return []
    got = [x for x in table(k) if x[1]]
    usable = [(s, s+n) for s, n, t in order if t in (1, 2, 3, 4, 7)]
    joined = []
    for s, e in usable:
        if joined and joined[-1][1] == s:
            joined[-1][1] = e
        else:
            joined.append([s, e])
    mine = [[s, s+n] for s, n, t in got if t == 1]
    lost, cut = r["lost"], r["cut"]
    if not lost and mine != joined[:len(mine)]:
        bad.append("usable memory is not the firmware's")
    if not lost and len(joined) != len(mine) + cut:
        bad.append(f"{len(joined)} usable pieces, {len(mine)} in the table, {cut} reported")
    if lost != not_taken(source):
        bad.append(f"{lost} entries reported as not used")
    if len(got) > 44 or any(a+n > b for (a, n, _), (b, _, _) in zip(got, got[1:])):
        bad.append("table too long or not in order")
    top, = struct.unpack_from("<Q", k, PHYS)
    if not lost and not cut and top != max((s+n for s, n, _ in clean), default=0):
        bad.append(f"physical top {top:#x}")
    e801 = struct.unpack_from("<HH", k, 64)
    low = next((e for s, e in mine if s <= MB < e), MB)
    high = next((e for s, e in mine if s <= 16*MB < e), 16*MB)
    if e801 != ((min(low, 16*MB) - MB) >> 10, min((high - 16*MB) >> 16, 0xFFFF)):
        bad.append(f"E801 is {e801}")
    return bad


def fixed(case, r):
    """The rest of the handoff against numbers written out here."""
    k = r["kernel"]
    want = {36: (3, 4), 40: (case.mode, 4), 44: (0x7C00 + int.from_bytes(case.kernel[16:24], "little"), 4),
            48: (3 if case.info[0] else 1, 4), 60: (0x7C20, 4), 1038: (0x7C00 + 1056, 8), 1046: (256, 2),
            PHYS: (r["top"], 8)}
    bad = [f"kernel byte {at} is {k[at:at+n].hex()}" for at, (v, n) in want.items()
           if int.from_bytes(k[at:at+n], "little") != v]
    if k[INFO:INFO+40] != case.info or any(k[E820+45*20:INFO]):
        bad.append("screen information or the table's end")
    for sel in (0x10, 0x20):
        g = 1056 + sel
        if k[g+2:g+5] + k[g+7:g+8] != b"\x20\x7c\0\0":
            bad.append(f"descriptor {sel:#x}")
    changes = {i for i, (a, b) in enumerate(zip(case.kernel, k)) if a != b}
    mem = 32 + ((r["jump end"] + 7) & -8) + 80
    allowed = {*range(36, 52), *range(60, 1036), *range(1038, 1048), mem, mem + 1,
               *(1056 + s + b for s in (0x10, 0x20) for b in (2, 3, 4, 7))}
    if len(k) != len(case.kernel) or changes - allowed or k[mem:mem+2] != b"\1\0":
        bad.append(f"unexpected changes at {sorted(changes - allowed)[:5]}")
    return bad


def jump_end(kernel):
    size = len(kernel) - 32
    for i in range(32, min(0x10000, size - 8)):
        if kernel[32+i:34+i] == b"\x66\xea" and kernel[38+i:40+i] == b"\x20\0":
            if i < struct.unpack_from("<I", kernel, 34 + i)[0] < size:
                return i + 8
    return 0


class Report:
    def __init__(self):
        self.failed = self.count = 0

    def __call__(self, name, bad, quiet=False):
        self.count += 1
        self.failed += bool(bad)
        if bad or not quiet:
            print("FAIL" if bad else "ok  ", name, *(f"\n     {b}" for b in bad), flush=True)


def run_c(program, wanted, name):
    source, out = WORK / f"{name}.bin", WORK / f"{name}-c.bin"
    write_cases(source, wanted)
    run(program, source, out)
    return results(out, wanted)


def judge(report, name, case, c, ours):
    """One case. OURS is None when only the C side was run."""
    bad = []
    r = c if ours is None else ours
    if case.own is not None:
        if ours is None:
            return
        if ours["fail"] != case.own:
            bad.append(f"stopped with {ours['fail']!r}, expected {case.own!r}")
        if case.own == "" and (table(ours["kernel"]) or ours["top"]):
            bad.append("made something of a map it can't read")
        report(name, bad, True)
        return
    # The C loader loses what comes after the 256th piece, also when they join
    if ours is not None and not (case.ranges is not None and not_taken(case.ranges) < ranges_over(case.ranges)):
        bad += differences(c, ours)
    if r["fail"] != (case.fail or ""):
        bad.append(f"stopped with {r['fail']!r}, expected {case.fail!r}")
    if not r["fail"]:
        r["jump end"] = jump_end(case.kernel)
        bad += fixed(case, r)
        if ours is not None and case.ranges is not None:
            bad += meaning(case, r)
        if name == "map qemu-2g" and r["log"].replace("\r", "") != QEMU_2G_LOG:
            bad.append(f"not what the C loader wrote in QEMU: {r['log'][:200]!r}")
    report(name, bad, True)


def build(image):
    """Compile the Calico C files in CalicOS and the C loader here. The kernel is the image's."""
    here = Path(__file__).parent / "uefi"
    jobs = [("calico", "::/Temp/LdrText.HC", "efi_main"), ("hand", "::/Temp/HandTest.HC", "efi_main"),
            ("mock", "::/Temp/MockFw.HC", "EFI_MAIN")]
    done = compile_jobs(image, WORK, jobs, efi_m4.text_loader() +
                        [(here / n, f"::/Temp/{n}") for n in ("HandTest.HC", "MockFw.HC")])
    for name, (code, log) in done.items():
        if code != 0:
            sys.exit(f"{name} did not compile ({code}): {log[-1500:]}")
        print("ok   compile", name, "-", check((WORK / f"{name}.EFI").read_bytes()), flush=True)
    efi_m4.c_loader(WORK / "c.EFI")
    run("mcopy", "-n", "-o", "-i", f"{image}@@{efi_m4.ESP}", "::/Kernel.BIN.C", WORK / "kernel.bin")


def run_calico(wanted):
    """HandTest.HC under OVMF on a disk with the cases."""
    write_cases(WORK / "cases.bin", wanted)
    disk, fd = WORK / "hand.raw", WORK / "hand.fd"
    disk.write_bytes(b"")
    with disk.open("r+b") as f:
        f.truncate(64 << 20)
    run("mkfs.fat", "-F", "16", "-n", "HANDTEST", disk)
    run("mmd", "-i", disk, "::/EFI", "::/EFI/BOOT")
    run("mcopy", "-i", disk, WORK / "hand.EFI", "::/EFI/BOOT/BOOTX64.EFI")
    run("mcopy", "-i", disk, WORK / "cases.bin", "::/CASES.BIN")
    shutil.copy(FW / "OVMF_VARS.4m.fd", fd)
    fd.chmod(0o644)
    case = efi_m4.Case(disk="fixed", gpu=("-vga", "none"))
    with efi_m4.Vm("handtest", disk, fd, case) as vm:
        if not vm.wait(90, lambda: re.search("HANDTEST|BootManagerMenuApp", vm.text())):
            raise RuntimeError(f"HandTest did not finish: {vm.text()[-300:]!r}")
        if "HANDTEST DONE" not in vm.text():
            raise RuntimeError(f"HandTest failed: {efi_m4.plain(vm.text())[-300:]!r}")
    run("mcopy", "-n", "-o", "-i", disk, "::/RESULT.BIN", WORK / "calico.bin")
    return results(WORK / "calico.bin", wanted)


LIVE = {  # both loaders under OVMF
    "live": efi_m4.Case("2", disk="removable"),
    "live-desktop": efi_m4.Case("1", disk="removable"),
    "live-safe-text": efi_m4.Case("3", {"VIDEO.TXT": b"1024x768"}, "removable"),
    "live-new-kernel": efi_m4.Case("2", {"TRYNEW": b"", "KernelNew.BIN.C": efi_m4.NEW}, "removable"),
    "live-no-screen": efi_m4.Case("2", disk="removable", gpu=("-vga", "none")),
    "live-staged": efi_m4.Case("2", disk="removable", mock=(efi_m4.LOW, b""),
                               want=["Low memory 0x1000.. in use 0x800000000000000E: kernel goes "
                                     "there after exit."]),
}


def live(program, report):
    loaders = {n: (WORK / f"{n}.EFI").read_bytes() for n in ("c", "calico", "mock")}
    disks = efi_m4.Disks((WORK / "kernel.bin").read_bytes(), loaders)
    for name, case in LIVE.items():
        case.dump = len(disks.kernels[b"K"])
        try:
            c, = efi_m4.play(name, case, disks, "c")
            ours, = efi_m4.play(name, case, disks, "calico")
        except RuntimeError as error:
            report(name, [str(error)])
            continue
        bad = efi_m4.compare(name, case, [c], [ours]) + efi_m4.expect(name, case, [ours])
        staged = name == "live-staged"
        if not c.get("low") or not ours.get("state"):
            report(name, bad + ["nothing to read from memory"])
            continue
        # Both kernels where they run, stopped at their first instruction. The maps differ a little.
        kernel, mine, state = disks.kernels[b"N" if ours["handoff"][1] else b"K"], ours["low"], ours["state"]
        at = [i for i in range(len(mine)) if c["low"][i] != mine[i]
              and not 64 <= i < INFO and not PHYS <= i < PHYS + 8
              and i not in (INFO + 6, INFO + 7)  # where the disk is, and mode bits 3 to 7, came after the C loader
              and (i != INFO + 4 or (c["low"][i] ^ mine[i]) & 7)]
        if at:
            bad.append(f"the kernel in memory differs outside the memory tables, at {at[:9]}")
        if state["staged"] != staged or (state["kernel_at"] != 0x7C00) != staged:
            bad.append(f"the kernel was read to {state['kernel_at']:#x}")
        # The very map our loader used, through the C loader's functions.
        again = Case(kernel, (state["map_stride"], ours["map"]), ours["handoff"][0],
                     low=NOT_FOUND if staged else 0, high_at=state["kernel_at"])
        again.info = ours["handoff"][2]
        r = run_c(program, {name: again}, "live")[name]
        want = bytearray(r.get("kernel", b""))
        # The computer set the "accessed" bit of the three segments used on the way.
        for selector in (0x20, 0x30, 0x60) if want else ():
            want[1056+selector+5] |= 1
        if r["fail"] or want != mine:
            bad.append(f"C's result for the same map differs {r['fail']}")
        elif r["entry"] != state["entry"]:
            bad.append(f"entry: C {r['entry']:#x}, Calico C {state['entry']:#x}")
        else:
            entries = len(ours["map"]) // state["map_stride"]
            name += (f" - {entries} map entries of {state['map_stride']} bytes, {r['ranges']} ranges, "
                     f"kernel read to {state['kernel_at']:#x}")
        report(name, bad)


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("image", type=Path, nargs="?")
    parser.add_argument("--again", action="store_true", help="use the files compiled last time")
    parser.add_argument("--host", action="store_true", help="only the C side, without a VM")
    args = parser.parse_args()
    if args.again + args.host + bool(args.image) != 1:
        parser.error("give an image, --again or --host")
    efi_m4.need_clang()
    efi_m4.WORK = WORK
    if args.image:
        shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True, exist_ok=True)
    begin, report = time.time(), Report()
    program = build_c()
    report("offsets in LdrKernel.HH and loader.c are the kernel's", check_kernel.source())
    if args.image:
        build(args.image.resolve())
    real = None if args.host else bytearray((WORK / "kernel.bin").read_bytes())
    if real:
        report("the image's kernel", check_kernel.binary(real))
    wanted = cases(real)
    c = run_c(program, wanted, "cases")
    ours = dict.fromkeys(wanted) if args.host else run_calico(wanted)
    before = report.failed
    for name, case in wanted.items():
        judge(report, name, case, c[name], ours[name])
    print("ok  " if report.failed == before else "FAIL", f"{len(wanted)} cases without firmware",
          "(C side only)" if args.host else "", flush=True)
    if not args.host:
        live(program, report)
    print(f"{report.failed} of {report.count} failed" if report.failed else f"all {report.count} passed",
          f"in {time.time()-begin:.0f} s")
    for path in (*WORK.glob("*.raw"), *WORK.glob("*.fd")):
        path.unlink()
    shutil.rmtree(WORK / "vm", ignore_errors=True)
    return bool(report.failed)


if __name__ == "__main__":
    sys.exit(main())
