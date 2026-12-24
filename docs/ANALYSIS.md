# TempleOS source analysis

Based on the [cia-foundation archive](https://github.com/cia-foundation/TempleOS), commit `c26482b`, version 5.03. File paths below are relative to that repository.

## Size

Counted by `tools/analyze.py`: `.HC` and `.HH` files, comments and blank lines included, embedded sprite data excluded.

| Area | Source files | Lines | What it holds |
|---|---:|---:|---|
| Adam | 132 | 38,618 | Graphics, windows, documents (DolDoc), editor, sound |
| Demo | 203 | 25,528 | Example programs and games |
| Kernel | 76 | 24,448 | Boot, memory, tasks, disks, interrupts |
| Compiler | 33 | 18,634 | HolyC compiler, assembler, disassembler |
| Apps | 71 | 11,271 | Larger programs |
| Misc, Doc, top level | 11 | 2,522 | Test suite, start-up files |
| **Total** | **526** | **121,021** | |

Kernel, Compiler and Adam together come to 81,700 lines. `Doc/Charter.DD` gives 81,494 lines for the system and sets a permanent limit of 100,000, not counting applications and demos, so the two figures agree closely.

Function and class counts in `stats.json` come from pattern matching, so treat them as approximate.

## Boot

1. `Kernel/KStart16.HC`, `KStart32.HC` and `KStart64.HC` take the processor through 16-bit, 32-bit and 64-bit modes. `KStart64.HC` sets up the first CPU structure, the first heap and the first task, then jumps to `KMain`.
2. `KMain` in `Kernel/KMain.HC` sets up memory, graphics, timers, interrupts and disks, and starts the other processor cores.
3. The first task, called Adam, runs `StartOS.HC`. This compiles the headers and everything listed in `Adam/MakeAdam.HC` **from source, at every boot**. The kernel and compiler are the precompiled parts.
4. `StartOS.HC` then starts the window manager and runs the user's own `MakeHome` file.

## Tasks

The comment at the top of `Kernel/Sched.HC` explains the design:

- Each core has a circular list of tasks and takes turns through it.
- Switching is cooperative. A task runs until it calls `Yield`, so a program that never yields holds its core.
- A switch only saves and restores registers. There is no change of address map, and the author quotes half a microsecond.

## Memory

From `Doc/MemOverview.DD`:

- Everything runs in ring 0, the processor's most privileged mode, applications included.
- All tasks share one address map in which virtual and physical addresses are the same. 64-bit mode requires paging, so the page tables are there but do almost nothing.
- Code lives in the lowest 2 GB, so every call fits in a 32-bit relative instruction.
- A task's memory is freed when the task ends. Adam never ends, so its memory acts as kernel memory.

The cost is that nothing is protected. Any program can overwrite any other, or the kernel.

## Compiler

- `Compiler/Lex.HC` splits source into tokens. The `Prs*.HC` files parse it into an intermediate code.
- `CmpJoin` in `Compiler/CMain.HC` handles both ahead-of-time and just-in-time compiling, chosen by one flag.
- Passes 0 to 9 are in the `OptPass*.HC` files. Passes 1 and 2 simplify constant expressions and work out types. Passes 3 to 9 have not been read closely yet.
- The command line is the compiler. Typing a line of HolyC compiles it and runs it, and a bare string prints itself.

Example from our VM. `Fib(30)` returned 832040, with 0.005157 seconds reported. The compiled function is 0x45 (69) bytes:

![Disassembly of Fib](img/disassembly.png)

The argument `n` is kept in register RSI, and recursive calls go through a pointer loaded in RBX.

## RedSea file system

`Doc/RedSea.DD` and `Kernel/BlkDev/FileSysRedSea.HC`. Directory entries are 64 bytes. Free space is tracked in a bitmap, with no FAT table. Files are stored in one contiguous run and cannot grow in place. The kernel also has FAT and ISO 9660 code.

## The "God" feature

Pressing F7 inserts a word. `GodWord` in `Adam/God/HolySpirit.HC` takes 17 bits, reduces them modulo the size of a word list, and prints that word. The bits come from the timing of the user's key press or mouse click, 24 bits at a time after the 4 lowest are dropped. Davis regarded the results as messages from God. In code terms it is a random word picker seeded by human timing.

## Deliberate limits

`Doc/Charter.DD` lists these as rules, not gaps: 640x480 with 16 colors, no networking, no passwords or encryption, one 8x8 font, no third-party libraries. The stated model is a modern Commodore 64, a machine small enough for one person to learn completely.

## Next to read

- Optimizer passes 3 to 9
- DolDoc, the document format behind the command line, editor and help
- Graphics and sprites in `Adam/Gr`
- Multi-core start-up in `Kernel/MultiProc.HC`
