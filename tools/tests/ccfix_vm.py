#!/usr/bin/env python3
"""Check compiler repairs in CalicOS (docs/CALICO-C-CHANGELOG.md).

  python3 tools/tests/ccfix_vm.py build/calicos-REV.raw

Decimal numbers, addresses in files made by Cmp, structures passed by value, short strings in
arrays, zeros in gaps, casts after ++ and --, division by powers of two, loops
as long as a short jump reaches, F64 under ! and ~, -0.0, and addresses of two registers.
The image's own kernel and compiler are tested, so it must be a finished
two-stage build. Works on a copy in build/vm, one VM without network, time limit 150 s (it takes
about 40). The numbers are compared bit by bit with Python's float(), which is exact.
Exit 0: all passed.
"""
import os
from pathlib import Path
import random
import re
import shutil
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests.efi_vm import C_DRIVE, qemu, run  # noqa: E402

LITERALS, STRINGS = 12000, 14000
SOURCES = ("CcFix.HC", "CcFixA.HC", "CcFixB.HC", "CcStep.HC", "CcReg.HC", "CcAsm.HC", "CcDiv.HC", "CcCatch.HC", "CcAndOr.HC",
           "CcJump.HC", "CcF64.HC", "CcZero.HC", "CcJoin.HC", "CcGoAsm.HC")

GUEST = r'''
U0 CfSerial(U8 *s)
{
  while (*s) {
    while (!(InU8(0x3FD)&0x20))
      Yield;
    OutU8(0x3F8,*s++);
  }
}
U0 CfVm(I64)
{//Run CcFix.HC in a terminal and keep the terminal's text.
  CTask *t;
  I64 size;
  U8 *b;
  Sleep(3000);
  Del("C:/Temp/SelfBuild.HC");
  t=User;
  Sleep(500);
  t->title_src=TTS_LOCKED_CONST;
  StrCpy(t->task_title,"Job");
  XTalk(t,"#include \"C:/Temp/CcFix.HC\";\n");
  Sleep(1000);
  TaskWait(t,TRUE);
  Sleep(1000);
  b=DocSave(DocPut(t),&size);
  FileWrite("C:/Temp/CfLog.DD",b,size);
  Sleep(1500);
  CfSerial("CF-DONE\n");
}
Spawn(&CfVm,NULL,"Compiler checks");
'''


def bits(x):
    return struct.unpack("<Q", struct.pack("<d", x))[0]


def numbers(rnd, count, longest):
    """Decimal numbers as Calico C source writes them, none longer than LONGEST."""
    out = ["122.1", "1.0e10", "1.0e+10", "1.0e+15", "1.0E+15", "1e+5", "365.25", "0.0", "0.1", "5.",
           "9223372036854775808.0", "18446744073709551616.0", "18446744073709551615.0",
           "9007199254740993.0", "9007199254740992.99999", "9007199254740993.000000000000001",
           "1.7976931348623157e308", "1.7976931348623159e308", "1e309", "1e999999999999", "1e-999999999999",
           "2.2250738585072014e-308", "2.2250738585072011e-308", "4.9406564584124654e-324",
           "2.4703282292062327e-324", "2.4703282292062328e-324", "1e-330", "0.0e400", "8.5e22", "1e23",
           "000123.4500", "0.000000000000000000000000000001", "123456789012345678901234567890.0",
           "2.71828182845904523536028747135266249775724709369995"]
    # Half way between two F64s, and a hair beside it: every rounding case.
    while len(out) < count // 10:
        m = rnd.getrandbits(52) | 1 << 52
        e = rnd.randint(-60, 60)
        half = (2 * m + 1) * 10 ** 70 * 2 ** (e + 60) // 2 ** 61  # exact: e+60>=0, 10^70 has 2^70
        whole, part = divmod(half, 10 ** 70)
        text = f"{whole}.{part:070d}".rstrip("0")
        out += [t for t in (text + "0", text + "00001", text[:-1] + str(int(text[-1]) - 1) + "9"
                            if text[-1] in "123456789" else text + "0") if len(t) <= longest]
    while len(out) < count:
        kind = rnd.randrange(4)
        if kind == 0:  # up to 17 digits, exponent -290 to 290
            n = rnd.randint(1, 17)
            d = str(rnd.randint(10 ** (n - 1), 10 ** n - 1))
            sign = rnd.choice(["", "+"])
            e = rnd.randint(-290, 290)
            out.append(f"{d[0]}.{d[1:]}{rnd.choice('eE')}{sign if e >= 0 else ''}{e}")
        elif kind == 1:  # what people write
            out.append(f"{rnd.randint(0, 10 ** rnd.randint(1, 9))}.{rnd.randint(0, 9999)}")
        elif kind == 2:  # any F64, in the 17 digits that name it
            x = struct.unpack("<d", struct.pack("<Q", rnd.getrandbits(63)))[0]
            if x - x == 0:
                out.append(f"{x:.16e}")
        else:  # long
            n = rnd.randint(18, longest - 12)
            d = "".join(rnd.choice("0123456789") for _ in range(n))
            p = rnd.randint(1, n)
            out.append(f"{d[:p]}.{d[p:]}e{rnd.randint(-300, 200)}")
    return out[:count]


def compare(name, texts, path, report):
    data = path.read_bytes() if path.exists() else b""
    if len(data) != 8 * len(texts):
        report(name, False, f"{len(data)} bytes, wanted {8 * len(texts)}")
        return
    wrong = [(t, g) for t, g in zip(texts, struct.unpack(f"<{len(texts)}Q", data)) if g != bits(float(t))]
    report(name, not wrong, f"{len(texts)} numbers, {len(wrong)} differ from Python" + "".join(
        f"\n       {t[:60]}: got {g:016X}, want {bits(float(t)):016X}" for t, g in wrong[:5]))


def division_cases():
    # Keep the expression value and the stored result independently observable.
    for k in range(63):
        d = 1 << k
        yield f"""    case {k}:
      if (x/{d}!=q || x%{d}!=r) return 1;
      if (7+(v/={d})!=7+q) return 2;
      if ((a[1]/={d})!=q) return 3;
      if ((*p/={d})!=q) return 4;
      if ((-300)/{d}!={-(300 // d)}) return 7;
      break;
"""


def division_tests():
    for kind in ("I", "U"):
        for bits in (8, 16, 32, 64):
            t = f"{kind}{bits}"
            yield f"""#define CD_TYPE {t}
#define CD_WIDE {kind}64
#define CD_LOW {t}_MIN
#define CD_HIGH {t}_MAX
#define CD_LABEL "division {t}"
#include "C:/Temp/CcDiv.HC";
"""


def main():
    image = Path(sys.argv[1]).resolve()
    work = ROOT / "build/vm/ccfix"
    shutil.rmtree(work, ignore_errors=True)
    work.mkdir(parents=True)
    rnd = random.Random(20261230)
    lits, strs = numbers(rnd, LITERALS, 130), numbers(rnd, STRINGS, 1000)
    # A minus is no part of a literal, but Str2F64 takes one.
    strs = [("-" + s if i % 7 == 3 else s) for i, s in enumerate(strs)]
    (work / "CdPowers.HC").write_text("".join(division_cases()))
    (work / "CfNums.HC").write_text(
        f"#define CF_LITS {len(lits)}\n#define CF_STRS {len(strs)}\n"
        f"#define CF_LONG \"1.{'1' * 60}\" \"{'1' * 60}\" \"{'1' * 60}\"\n"
        "F64 cf_lit[CF_LITS]={\n" + ",\n".join(lits) + "\n};\n" + "".join(division_tests()))
    (work / "CfStrs.TXT").write_text("\n".join(strs) + "\n")
    (work / "SelfBuild.HC").write_text(GUEST)

    disk = work / "guest.raw"
    run("cp", "--sparse=always", "--reflink=auto", image, disk)
    data = bytearray(disk.read_bytes()[:616448 * 512])  # let the kernel find QEMU's SATA disk
    tagged = data.replace(b"CALICOS-DEV-USB!", b"CALICOS-DEV-SATA")
    with open(disk, "r+b") as f:
        f.write(tagged)
    drive = f"{disk}@@{C_DRIVE}"
    for path in [ROOT / "tools/tests/ccfix" / n for n in SOURCES] + [
            work / n for n in ("CfNums.HC", "CdPowers.HC", "CfStrs.TXT", "SelfBuild.HC")]:
        run("mcopy", "-o", "-i", drive, path, f"::/Temp/{path.name}")
    # cache=unsafe: with writethrough on a busy PC a write can outlast the disk driver's time limit,
    # and start-up then stops with NvIO (seen with older images too).
    text = qemu(work, "ccfix", "CF-DONE", 150, "-smp", 2, "-m", 2048, "-drive",
                f"id=d0,if=none,format=raw,file={disk},cache=unsafe",
                "-device", "ide-hd,drive=d0,bus=ide.0")
    failed = 0

    def report(name, ok, detail=""):
        nonlocal failed
        failed += not ok
        print("ok  " if ok else "FAIL", name, detail, flush=True)

    if "CF-DONE" not in text:
        report("the job", False, "did not finish")
    for name in ("CfLog.DD", "CfA.TXT", "CfLit.BIN", "CfStr.BIN", "CfPow.BIN", "CfA1.BIN", "CfA2.BIN"):
        subprocess.run(["mcopy", "-n", "-i", drive, f"::/Temp/{name}", str(work / name)],
                       stderr=subprocess.DEVNULL, env=dict(os.environ, MTOOLS_SKIP_CHECK="1"))
    disk.unlink()

    def got(name):
        path = work / name
        return path.read_bytes().decode("latin-1") if path.exists() else ""

    log = got("CfLog.DD")
    for kind in ("I", "U"):
        for width in (8, 16, 32, 64):
            label = f"division {kind}{width}"
            report(label + " ran once", log.count("CF ok " + label) == 1)
    compare("1 compiled numbers", lits, work / "CfLit.BIN", report)
    compare("1 Str2F64", strs, work / "CfStr.BIN", report)
    compare("1 powers of ten", [f"1e{i}" for i in range(-308, 309)], work / "CfPow.BIN", report)
    shown = re.search(r"CFTEXT \[(.*?)\]", log)
    report("1 printed", bool(shown) and shown[1] == "365.25 122.1 -0.125 6.0221e23", shown and shown[1])
    for part, source, least in (("", log, 350), ("2 ", got("CfA.TXT"), 31)):
        lines = re.findall(r"CF (ok|BAD) ([^\n$]*)", source)
        for state, name in lines:
            report(part + name, state == "ok")
        report(part + "checks", len(lines) >= least, f"{len(lines)} ran")
    refused = re.findall(r"CFREF ([^\n$]*)(.*?)CFEND (\d)", log, re.S)
    for name, said, ran in refused:
        want = {"too long a number": "Number is too long",
                "asm of 32768 bytes": "asm in a function has room for 32767 bytes",
                "asm of 65536 bytes": "asm in a function has room for 32767 bytes",
                "step of !*p": "Invalid lval", "step of -*p": "Invalid lval", "step of &*p": "Invalid lval",
                "imported function": "Can't take addr of extern fun"}.get(
                    name, "Structures can't be passed by value")
        report("3 refused: " + name, want in said and ran == "0", f"({want})")
    report("3 refusals", len(refused) == 15, f"{len(refused)} tried")
    one, two = ((work / n).read_bytes() if (work / n).exists() else b"" for n in ("CfA1.BIN", "CfA2.BIN"))
    differ = sum(a != b for a, b in zip(one, two))
    report("5 two compiles give the same file", bool(one) and one == two,
           f"{len(one)} and {len(two)} bytes, {differ} differ")
    # Printed last. A check that doesn't compile stops the rest, and nothing else would show it.
    report("all of CcFix.HC ran", "CF bad 0" in log)
    print(f"{failed} failed" if failed else "all passed")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
