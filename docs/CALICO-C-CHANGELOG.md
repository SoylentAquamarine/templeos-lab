# Calico C language and compiler changelog

## The rule for && and || (written down 2 Jan 2027, no change)

The right side of `&&` and `||` waits for the left side **only when the operators are the test itself** of `if`, `while`,
`do ... while` or `for`. Everywhere else they make a value, and then **both sides always run**.

| Where | What runs |
|---|---|
| `if (a() && b())`, `while`, `do ... while`, the middle part of `for` | `b` only when `a` doesn't decide |
| The same inside brackets or behind `!`: `if (!(a() && b()) || c())` | `b` and `c` only when needed |
| `return a() && b();`, `x=a() && b();`, `I64 x=a() && b();` | both |
| `F(a() && b())`, `t[a() && b()]`, `switch (a() && b())` | both |
| Inside a test, but used as a value there: `if (F(a() && b()))`, `if ((a() && b())==0)`, `if (x=a() && b())` | both |

So `return p && (*p)();` calls address 0 when `p` is NULL. That restarted the computer at every question when it was started
without the desktop. Write `if (!p) return FALSE; return (*p)();`. `OPTf_WARN_AND_OR_VALUE` shows such places.
[Test](../tools/tests/ccfix/CcAndOr.HC), part of `tools/tests/ccfix_vm.py`.

## Calico C 0.16 (2 Jan 2027): short jumps, and F64 as yes or no

Older faults, all from TempleOS. They were found while `&&` and `||` were worked on.

- **A short jump that no longer reached** its target went backwards into other code, in functions of an unlucky length with F64 in
  them. The passes now repeat until no address moves, which is checked for each label and after the last pass too. If they find no
  end, the compiler stops with an error.
  Test: [CcJump.HC](../tools/tests/ccfix/CcJump.HC).
- **`x=!f`, `return !f`, `x=!(f<g)`** with F64 gave 0, always. `~(f<g)` gave 0x8000000000000000. The result of `!` is a whole number
  now. In conditions it was right. Test: [CcF64.HC](../tools/tests/ccfix/CcF64.HC).
- **-0.0 is zero** in `if (f)`, `while (f)`, and for `!`, `&&`, `||` and `^^`. It counted as true, and `0.0*-1.5` is enough to get one.
  Test: [CcZero.HC](../tools/tests/ccfix/CcZero.HC).
- **0.0 and -0.0 are equal** for `==` and `!=`, as a value and in an `if`, and -0.0 is not below 0.0. `==` compared the bits, and
  `f<0.0` and `f>=0.0` looked at the sign only. Test: every comparison in CcZero.HC.
- **`goto` to a label inside an `asm` block** was removed when nothing stood between the two, so the block ran from its start.
  **`asm` in a function may have 32767 bytes**; more is refused. It was accepted before, and its size was counted wrongly: 65536 bytes
  as 0, written behind the buffer. Test: [CcGoAsm.HC](../tools/tests/ccfix/CcGoAsm.HC).
- **`asm` inside a function of a compiled file** left the list of its code wrong when read backwards. Nothing reads it that way yet.
  Test: in [CcFixA.HC](../tools/tests/ccfix/CcFixA.HC).
- **The same source gives the same code:** whether `ADD RAX,n` and `MOV RAX,[RAX]` became one instruction depended on memory behind
  a mask, when the address had two registers. Both forms were right. Test: [CcJoin.HC](../tools/tests/ccfix/CcJoin.HC).
- **Still open:** a `goto` into `asm` in a file made with `Cmp`, NaN in comparisons, and `~f`
  ([known problems 145 to 147](KNOWN-PROBLEMS.md)).

## Calico C 0.15 (1 Jan 2027): bits, shifts, remainders and F64 results

Faults that gave wrong results without a word, all from TempleOS. Tests: `tools/tests/codegen/bits.py`.

- **`c.a|=0x100`, `c.a&=~0x100` and `c.a^=0x100`** with a small variable in memory changed the bytes behind it. Bits that do
  fit no longer read and write 4 bytes either, for variables of 8 and 16 bits. That matters for device registers.
- **`v&=~1`, `v^=1`, `v|=0x80000000`** with a 64-bit variable in a register cleared its upper 32 bits: -1 became 0xFFFFFFFE, an
  address above 4 GB lost its upper half.
- **`if (c.a&0x100)`** with a small variable tested the byte behind it, and `if (x&0x100000000)` with a U32 tested bit 0. Now the
  variable counts as extended to 64 bits, as everywhere: such a bit is 0, or the sign of a signed variable.
- **`a+(b<<0)`**, which a `#define SHIFT 0` can make, gave `a+b*8` when both were in registers.
- **`x%=8`** and every other power of two gave a mask for a negative signed `x`: 3 for -5. Now it is -5, as `x%8` and `x%=7` always
  were. **Check your programs:** who counts on a position that wraps below 0 writes `x&=7`. For unsigned variables and values of 0
  and up nothing changes. A signed `x` that can't be negative is faster with `x&=7`.
- **`a=i*1.0`, `i+0.0`, `i-0.0`** with integers gave 0, or the bits of the F64 (`return i*1.0;` from an I64 function, and as an integer
  argument). `#define SCALE 1.0` is enough.
- **`x<<32<<32`**, `x>>40>>40`, `x*0x100000000*0x100000000` and the like: a sum of 64 or more was taken modulo 64, so the first gave
  `x` and not 0.
- **`if (b&~0xFF)`**, `if (b&m)` with a small signed `b` below 0 and a wider mask was false. The sign counts, as in `v=b&m`.
- **`a=(*p|=0x10000)`** and `^=` with a negative small `*p` and a constant of 17 to 32 bits gave `a` without the sign: 4294967291 for -5.
- **`h=(*p+=x)`**, `return *p+=x`, `if ((*p+=x)>3)`, `a[i]-=`, `*=` and `/=` with F64: the result was whatever a register held, often 0.
- **`f++` and `f--`** on an F64 inside an expression gave the new value: `f++*10`, `i=f++`, `s+=f++`, `if (f++>2.5)`, `a[f++]`. As an integer
  argument, `Fun(f++)` and `Fun(++f)` also left 8 bytes on the stack each time, which could crash the program. `h=f++` was right.
- **`switch (f)` with an F64** went to `default` whatever `f` was. Now it is an error: write `switch (ToI64(f))`.
- **`lock *p+=1`, `lock *p|=i`, `lock c.b+=1`** stopped the program with an invalid opcode, except for an I64 variable by name. They
  work for every type now. With the result used (`lock a=(*p+=1);`) they still don't.
- **`x/4(U64)`** with a signed `x` is unsigned, as `x/u` with a U64 `u` always was. It gave a rounded-down signed result: -2 for -5.
- **`I64 reg R15 i`** in a function with `try` now gives a warning: a `throw` brings back the value from before the `try`.
- **`h=(f+=i)`**, `-=`, `*=`, `/=`, `%=` with an F64 `f` and an integer on the right: with the result used, the integer operation ran on the
  bits of the F64s, and `f` was wrong too. `f+=i;` alone was right.
- **`if (8<=(u-0))`**, `if ((u+(A==B))>9)` and the like with an unsigned small `u` in memory and a part that turns out to be 0 took values
  from half the range up for negative.
- **`h=(5-f)+(3-3)`**, `(5-f)-(3+3)` and the like, where an F64 sum with an integer constant in front meets a part worked out at compile
  time: the result was converted a second time from its bits, which gave a huge negative number.
- **`x%4096`, `x%=4096`** with a signed `x` and any power of two up to `1<<31`: as fast as the division by it, no IDIV.
- **The end of a file** counts as an Enter now, in an included file too. A last line such as `F64 x=Sqrt(2);` without an Enter behind it was an error, or the
  compiler went on reading in the file above. Test: `tools/tests/ring3_vm.py`, the cases End and EndInc.

## Calico C 0.14 (1 Jan 2027): the result of an assignment, and constants that don't fit

- **`a=b=0`, `a=(s.flag+=1)`, `f=b=3`:** when the inner variable is smaller than 64 bits and in memory, the outer one could
  get bytes that lie behind it, and with `+=` and the like up to seven bytes behind it were overwritten. With an F64 `f`,
  `b` got the bits of 3.0. `a=(*p|=1)` and `a=(g^=1)` could give any value. All of this came from TempleOS.
- **The result is the whole value**, also what doesn't fit into the inner variable, as `HolyC.DD` always said: after
  `j1=i1=0x12345678;` with an I16 `i1`, `i1` is 0x5678 and `j1` is 0x12345678. It depended on where `i1` was.
- **`i=k^p[i]`** and the same with `+`, `&` and `|` read the wrong element when `i` was in a register: it was overwritten first.
- **`x.u8[1]=g=3`** with a global `g` of another size wrote with the size of `g` and not of its target.
- **`i=p[i]++`**, `i=*q[i]++` and `i=(*q[i]++=3)` counted on the wrong element for the same reason.
- **`a=(*p=x)`** with `p` pointing into `x` read `x` again after it had changed.
- **`a=(b|=0x100000000)`** with a 16-bit `b` in a register made an instruction that was too short, and the program crashed.
- **`++b` and `--b`** on a small variable still give what is in the variable afterwards.
- **A small variable compared with a constant that doesn't fit into it:** with `U8 b=1;` in memory, `if (b<256)` was false
  and `if (b==257)` was true. The constant was cut off to the size of `b`. Now `b` is extended to 64 bits first, as in a
  register. So `b==-1` is never true for an unsigned `b`: write `b==0xFF`. Tests: `tools/tests/codegen/constants.py`.
- **Compatibility:** `a=g=x` with a small global `g` gave `a` only what fitted into `g`. For that, write `g=x; a=g;`.
  Tests: `tools/tests/codegen/assign.py`, 7349 checks; the compiler before fails about 2000 of them.

## Calico C 0.13 (31 Dec 2026): programs for ring 3

- **`OPTf_HIGH_ADDR`** (0x26): code for the top 2 GB of addresses, where a ring 3 program is loaded. An
  address of 32 bits is extended with its sign there, so tables of `switch` are read that way. The file
  lists places that hold a whole 64-bit address on their own (`IET_ABS_ADDR64`, 26), after
  `IET_ABS_ADDR` (20). Files compiled without the option are as before.
- **`OPTf_NO_EXE`** (0x27): a source can't have `#exe`. The compiler runs in ring 0, so `#exe` would too.
  It can include only sources (`.HC`, `.HH`) in its own folder and below, no `BINFILE`, and its document commands
  may hold only numbers and texts.
- **`#needs network "why"`** and **`#needs read "~/Music" "why"`**: what a program asks to be allowed, and the reason the person gets to read. `#needs parts "Players" "why"` names a folder of
  sources that the program takes in while it runs (added on 31 December, build 9). A word that isn't on the
  list is an error. In a program for ring 0 it does nothing. The compiler hands the system every source it took in, for a checksum.
- **Only constants where the compiler works something out**, with `OPTf_HIGH_ADDR`: sizes of arrays, `case`,
  `#if`, default arguments. A call, a memory access or a division by zero there is an error instead of
  code that runs in the compiler. The divisor must be a sum of constants that isn't 0 or -1. A starting value of a global that isn't constant is still allowed: the
  program works it out when it starts.
- **Sprites in tables**, `U8 *imgs[2]={<1>,<2>};`, work in a program compiled to a file. That was "Missing
  expression". In memory it always worked.
- **A call to a function that is declared but nowhere defined** was compiled to a jump to a wrong address, without a word,
  in every file made by `Cmp`. A program for ring 3 now ends there, with the function's name; for other files there is a
  warning.
- **`import` after `extern`** of the same function read its name after it was freed, so the file could list another name.
- **Large tables compile fast.** Compiling to a file looked for its place in the output from the start for
  every byte. `Talons`, with 35 MB of tables, took minutes.
- **Compatibility:** ordinary sources and binaries don't change. Tests: `tools/tests/ring3_vm.py`.

## Calico C 0.12

Signed integer `/` and `/=` now round toward zero for constant powers of two, just as
they do for variable divisors and folded constants. With `I64 a=-5;`, `a/2` is now
`-2` and `a%2` remains `-1`, so `(a/2)*2+a%2` gives back `a`. Unsigned division
still uses a logical shift. Floating-point division is unchanged.

**Compatibility.** For rounding down, use an explicit signed right shift.
For example, `a>>1` still gives `-3`. [Regression tests](../tools/tests/ccfix/CcDiv.HC)
run with `tools/tests/ccfix_vm.py`.

## Calico C 0.11 (30 Dec 2026): a warning for && and || used as values

- **What changed.** A new compiler option, `OPTf_WARN_AND_OR_VALUE` (0x14, off by default),
  warns where `&&` or `||` is used as a value: `return p && p->x;` runs both sides. In `if`,
  `while` and `for` conditions they stop early as before, and there is no warning.
- **Why.** Code translated from C expects stopping early everywhere
  ([plan](SQLITE-CALICO-C.md) 1.3). Changing what the operators do stays a separate item.
- **Compatibility.** With the option off nothing changes, and it never changes the code made
  ([safety test](../tools/tests/codegen/run.sh)). No structure or binary format changes. A
  source that names the option needs the new `KernelA.HH`.
- **Test** [AndOrWarn.HC](../tools/tests/codegen/AndOrWarn.HC), run with
  [lang.sh](../tools/tests/codegen/lang.sh); help in
  [Options.DD](../src/System/Help/Options.DD).

## Calico C 0.10 (30 Dec 2026): continue

- **What changed.** `continue` is a statement: it goes to the next round of the nearest `for`
  (its step runs first), `while` or `do`. Allowed inside `if`, braces and `switch`; refused
  where `break` is (`try`, `catch`, `lock`, the shared code after `start:`) and outside loops.
- **Why.** Reading loops in the SQLite translation need it ([plan](SQLITE-CALICO-C.md) 1.2).
- **Compatibility.** `continue` is now a keyword. No source in `src/` used the word as a name.
  Code without it compiles to the same instructions
  ([safety test](../tools/tests/codegen/run.sh)). Binaries are unchanged. The compiler and
  kernel sources do not use it, so the bootstrap compiler still builds them; anything that
  does use it needs a system built from this source.
- **Test** [Continue.HC](../tools/tests/codegen/Continue.HC), run with
  [lang.sh](../tools/tests/codegen/lang.sh); help in
  [HolyC.DD](../src/System/Help/HolyC.DD).

## Calico C 0.9 (30 Dec 2026): pointers in R12 and R13, and ++*p

[Tests](../tools/tests/ccfix/CcReg.HC): the same checks with a pointer in R14, R13 and R12, and
[the assembler's addresses](../tools/tests/ccfix/CcAsm.HC) byte by byte.

- **A pointer kept in R12** (`I64 reg R12 *p`) now works. Every read and write through it used
  another address, without a warning; the system usually hung. `[R12]`, like `[RSP]`, needs one
  more byte (SIB) than the other registers, and `ICModr1` left it out.
- **`x=*p==7` with p in R12 or R13**: a compare used as a value had an address encoder of its
  own (`ICCmp`), wrong for both registers. It uses the common one now. Found in a review by Codex.
- **`++*p` and `--*p`** change the value p points to, as in C. They were compiled as `*++p` and
  `*--p`: the pointer moved and the value stayed, without a warning. The original TempleOS
  compiler does that. `*++p` is what it was. **Compatibility:** a program that counted on the
  old meaning needs `*++p`; none was found in `src/`. `++*f()` steps what the result points to.
- **`++!*p`, `++-*p`, `++~*p` and `++&*p`** are refused ("Invalid lval"): there is nothing to step.
- **Assembler:** with R12 or RSP as the first of two registers the base was lost: `[R12+RCX]`
  became `[RCX]`, `[R12+RCX*8]` became `[RSP+RCX*8]`. `[R12*8]` was wrong too. RSP with a scale
  is refused; no processor has it.

## Calico C 0.8 (30 Dec 2026): steps and casts

Found by the SQLite work. [Test](../tools/tests/ccfix/CcStep.HC), part of `tools/tests/ccfix_vm.py`.

- **A cast or `->` right after `++`, `--`, `+=` or `-=`** no longer changes how far the pointer
  moves. With `I64 *p`, `*(p++)(I32 *)` moved 4 bytes and `(p++)(I64)` moved 1; both now move 8.
  `(++q)->b` moved 1 byte and `(q++)->a` the size of the member; both now move by the size of
  the class. There was no warning. The cast wrote its type on the step itself, and "step, then
  load" was joined into one instruction that steps by the size of what it loads. The joined
  instruction is now used only when the two sizes agree.
- **`v[i]+=1` with an array of pointers** crashed the compiler, also as a statement of its own,
  and so did `-=`, `pp[i]+=1` and the like. The step's size was looked up in the address, which
  had lost its class. The original TempleOS source has the same line.
- **Compatibility.** Programs that were right stay right. A program that counted on the wrong
  step needs a change; none was found in `src/`.

## Calico C 0.7 (30 Dec 2026, M6 loader)

- In EfiCompile projects the assembler accepts `USE32`, up to the end of the asm block or
  `USE64`, and segment registers as operands (`MOV DS,AX`). Both were refused. Memory through a
  segment register (`FS:[0]`), `USE16` and a label's address in 32 bits are still errors.
  Nothing changes outside EfiCompile (`Asm.HC`).
- [Loader.HC](../src/System/Boot/UEFI/Loader.HC) leaves the firmware and starts CalicOS. It no
  longer returns. Images still use `tools/uefi/loader.c`. [Tests and results](CALICO-C-M6.md).

## Calico C 0.6 (30 Dec 2026): five repairs

Found by the language probe of the SQLite work. [Test](../tools/tests/ccfix_vm.py):
`python3 tools/tests/ccfix_vm.py IMAGE`, about 30 seconds.

- **Decimal numbers.** A number in source, and `Str2F64`, now give the F64 nearest to the text,
  ties to even, whatever the length. Before, most were off in the last bits (`122.1`, `1.0e10`),
  `1.0e+15` was read as 1.0e0 followed by +15, and numbers with 19 or more digits were nonsense
  (`9223372036854775808.0` gave 0). Exact integer arithmetic in the kernel (`DecU32s2F64`,
  `KMathB.HC`) does it; the compiler hands the text to `Str2F64`. `Pow10I64` is exact to the last
  bit too, so printing improves slightly. Too large gives infinity, too small 0. A literal of
  more than 142 characters is refused.
- **Tables in files made by Cmp.** Starting values of globals and statics may hold function
  addresses, bare array names (`tbl[1]={arr}`, `arr+2`, `s.arr`), assembler labels and imported
  arrays. They are now stored by code that runs when the file is loaded, as `&x` already was.
  Before, the offset in the file or an address inside the compiler was stored, silently.
  Imported or not yet compiled functions stay refused ("Can't take addr of extern fun").
- **Structures by value** are refused, as a parameter and as an argument: "Structures can't be
  passed by value, use a pointer". Before, 8 bytes arrived. Classes that stand for a number
  (`CDate`, `U64`) are passed as before. Nothing in `src/` passed one.
- **Short strings in arrays.** `U8 a[32]="abc"` fills the rest with zeros. Before, it copied
  whatever lay behind the string. A string longer than the array is cut off, as before.
- **Gaps** behind functions and static variables in Cmp files are zeros, not heap contents, so
  the same source gives the same file.
- **Compatibility.** The machine code of programs is the same except for the numbers. The seed
  compiler builds the new sources; literals in stage 1 are still the old, inexact ones, since
  the old compiler reads them. A new compiler on an old kernel works, with the old precision.

## Calico C 0.5 (30 Dec 2026, M5 loader)

- The language is unchanged. Two changes in the EFI writer (`Efi.HC`), nothing outside
  EfiCompile:
  - A pointer may cross a 4 KB page. Such a project was refused with "EFI compile or write
    failed", and any edit could cause it. The relocation is in the block of the pointer's
    first byte. [Crossing.HC](../src/System/Boot/UEFI/Crossing.HC) has all seven cases.
  - The preferred image address is 0x140000000 instead of 0x400000. OVMF had 4 MB free, so it
    never relocated anything, and the loader would have been in memory it has to clear.
- [Loader.HC](../src/System/Boot/UEFI/Loader.HC) also reads and checks the kernel and prepares
  what the kernel is told. It still returns to the firmware. Images still use
  `tools/uefi/loader.c`. [Tests and results](CALICO-C-M5.md).
- `tools/build.sh` stops if the loaders and the kernel disagree on the kernel's layout
  ([check_kernel.py](../tools/check_kernel.py)).

## Calico C 0.4, continued (30 Dec 2026, M4 loader): no change to the language or compiler

- The language and the compiler are unchanged. These are additions to the EFI project files.
- [Loader.HC](../src/System/Boot/UEFI/Loader.HC) and its `Ldr*.HC` modules are the UEFI
  loader up to the point where it would leave boot services. It returns to the firmware.
  Images still use `tools/uefi/loader.c`. [Tests and results](CALICO-C-M4.md).
- The M3 smoke test that had the name Loader.HC is now
  [HelloWide.HC](../src/System/Boot/UEFI/HelloWide.HC).
- [Sections.HC](../src/System/Boot/UEFI/Sections.HC) takes the size of the zero-filled
  part from `EFI_BSS_SIZE`, 1024 if not defined. Existing projects need no change.
- [EFI.HH](../src/System/Boot/UEFI/EFI.HH) has EFI_NOT_FOUND and the block I/O protocol
  (`CEfiBlockIo`, `CEfiBlockMedia`, `EFI_GUID_BLOCK_IO`).

## Calico C 0.4 (30 Dec 2026, M3 EFI preview)

- In [EfiCompile](../src/System/Help/EfiApi.DD) projects `L"..."` is a UTF-16
  string: ASCII and escapes (`\xHH`, `\uHHHH`, `\UHHHHHHHH`), surrogate pairs
  above FFFF, a final zero, two-byte alignment. As a pointer it goes in the
  read-only section, without a relocation. `U16i a[]=L"..."` and `U16i a[N]=L"..."`
  make writable local copies. `sizeof(L"...")` counts bytes with the final zero.
  Lone surrogates, values above 10FFFF, unknown escapes, other source characters
  and arrays without room for the final zero are errors.
- A failed `#assert` is an error in these projects. Elsewhere it stays a warning.
- [EFI.HH](../src/System/Boot/UEFI/EFI.HH) has the firmware tables, protocols and
  GUIDs the loader uses. [LayoutCheck.HC](../src/System/Boot/UEFI/LayoutCheck.HC)
  asserts each size and offset against `tools/uefi/efi.h` and `loader.c`. It aliases
  CHAR16, UINTN and EFI_STATUS. The design's example also used U64 and U16, but
  a #define of those would break the assembler's own U64 and U16.
- [Loader](../src/System/Boot/UEFI/Loader.HC) and
  [WideTest](../src/System/Boot/UEFI/WideTest.HC) must run,
  [BadWide](../src/System/Boot/UEFI/BadWide.HC) and
  [BadArray](../src/System/Boot/UEFI/BadArray.HC) must be refused.
  [Tests and results](CALICO-C-M3.md).
- Any other initializer for a local array is now an error in these projects. It
  used to store a pointer in the first element.
- Compiler bug fixed, old and in all code: PrsArrayDims (`PrsVar.HC`) multiplied
  a word of its caller's stack by each array size, there a saved register. It did no
  harm until M3 moved PrsVarLst's `union_base` to that register, which gave wrong
  offsets in unions with arrays.
- Outside EfiCompile nothing changes: `L"..."` stays an identifier and a string,
  and the output is the same. No seed replacement or source change is needed.

## Calico C 0.3 (29 Dec 2026, M2 EFI preview)

- [EfiCompile](../src/System/Help/EfiApi.DD) accepts classes, functions and
  the contextual `efiapi` qualifier for fixed integer and pointer calls.
  Generated Microsoft x64 adapters let native bodies call firmware and
  receive callbacks. Typed assignment mismatches are errors.
- [Hello](../src/System/Boot/UEFI/Hello.HC) queries GetMemoryMap before
  OutputString. [BadAbi](../src/System/Boot/UEFI/BadAbi.HC) must fail.
  The M1 assembly example remains available as HelloAsm.HC.
  [Test instructions](CALICO-C-M2.md) cover both examples and the
  [zero through six argument probes](../src/System/Boot/UEFI/Probe.HC).
  All five were tried on 29 Dec 2026: compiled in QEMU by the stage 2 system, the
  three good ones ran under OVMF, the two bad ones were refused. Not tried on real
  firmware.
- Native source, binaries, kernel records and seed inputs are unchanged.
  Rebuild and reboot into the new compiler before compiling M2 source.
  Existing assembly projects require no migration.

## Calico C 0.2 (29 Dec 2026, M1 EFI preview)

- Added [EfiCompile](CALICO-C-M1.md) for a freestanding x64 assembly
  translation unit. It writes PE32+ sections and DIR64 relocations so
  firmware can run [Hello](../src/System/Boot/UEFI/HelloAsm.HC) without
  the native module loader.
- Existing syntax, native output format and calling conventions are
  unchanged. Build with the existing seed and boot the rebuilt compiler
  and kernel before using the new command. No seed replacement is needed.
- [Guest and OVMF test](CALICO-C-M1.md#build-and-run) includes the
  [kernel-call rejection fixture](../src/System/Boot/UEFI/Reject.HC)
  and [host checker](../tools/check_pe.py). On 29 Dec 2026 the compiler running
  in QEMU produced Hello.EFI, OVMF ran it, and Reject.HC was refused. Not tried
  on real firmware.

## Calico C 0.1 (29 Dec 2026): forked from TempleOS 5.03 HolyC

- **What changed.** The language is named Calico C. The compiler lives in
  `src/System/Compiler/` with project includes under `/System`. The postfix
  cast diagnostic in `PrsExp.HC` and the opcode note in `OpCodes.DD` now say
  CalicOS. These changes follow the system directory layout and rename.
- **Compatibility.** Update hard-coded compiler paths and checks for the old
  diagnostic text. No change to syntax, semantics, calling convention or binary
  format was found in the recorded fork history. The kernel still checks
  `'TOSB'`.
- **Evidence.** The source import (`43cc18c`) already had the new layout.
  [The archived scripts](../legacy/README.md), particularly
  `legacy/tools/relayout.py`, explain the move. The only subsequent compiler
  commit through this entry (`dbc5185`) changed the two strings above.
  This history does not establish byte identity with an upstream distribution.

0.1 records the fork baseline. The planned additions in [Growing Calico C](CALICO-C.md)
and the [EFI target](CALICO-C-UEFI.md) are tracked separately from shipped changes.

## How to record a change

For every compiler or language change, add a dated entry above the previous
one in the same commit. Give the version, what changed, why, and compatibility
for existing source, binaries and the bootstrap compiler. Include any migration
step and link the regression test, example and help page where applicable.
