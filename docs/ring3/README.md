# Ring 3

The plan for the command line: [COMMAND-LINE.md](COMMAND-LINE.md).

`src/System/Kernel/Ring3.HC` runs programs in ring 3 (see [docs/PROTECTION.md](../PROTECTION.md)). It began as a
prototype loaded at start-up and has been part of the kernel since 29 December 2026. It is set up in `KMain`, before the
other processors start; safe mode leaves it off. `src/System/Ring3/R3Test.HC` holds test programs written by hand in
machine code:

```
#include "::/System/Ring3/R3Test"
R3TestEvery;
```

Each program runs in a task of its own (`R3Spawn`, `R3Wait`, `R3Stop`; `R3Run` does both).
Several can run at once. What it does:

- **Its own address space.** A top-level page table of its own. Entry 0, the kernel and all of
  memory, is shared but closed to ring 3. Entry 1 (512 GB up) is the program's: its code,
  read-only, at 512 GB, and 16 KB of stack at the top of the first 2 MB.
- **System calls** through `syscall`, Linux's x86-64 numbers and registers: `write` to fd 1 or 2
  (the buffer is checked and copied first) and `exit`. Anything else returns `-ENOSYS`.
- **Faults end the program, not the system:** divide by zero, a bad instruction, a protection
  fault or a page fault in ring 3 returns -1 from `R3Run`, with a message.
- **Preemption:** a timer tick that lands in ring 3 makes the program give up its turn, so a
  program that loops for ever doesn't hold up its processor. Old ring 0 programs still take turns
  as before.
- **A hole closed on the way:** the kernel's timer handler always resumes the interrupted code
  through the task switcher, which uses the ring 0 code segment. A tick landing in ring 3 would
  have carried on running the program in ring 0. So a tick from ring 3 runs the
  kernel's handler on a ring 0 frame, then gives up the turn and goes back to ring 3 itself.
- **FS and GS can't be trusted from ring 3:** the program can load either, and the kernel finds
  the running task through FS and the processor through GS. So every entry from ring 3 sets both
  back first, from slots kept just above the program's kernel stack (task, processor, the
  program's own FS base, the processor's scratch block), and puts the program's FS back on the
  way out. A generated stub sits in front of every vector but the NMI and the timer: from ring 0
  it jumps straight to the vector's own handler, from ring 3 it goes through that repair. Any
  processor exception from ring 3 ends the program. `syscall` uses SWAPGS with a per-processor
  scratch block to find its stack. `IntEntrySet` keeps the stub in place when a driver sets a
  handler later.
- **Floating point can't be trusted either:** the same entries swap in a clean state and put the
  program's own back on the way out. The kernel doesn't turn SSE on, so SSE instructions end the
  program; Calico C uses the older x87 unit.
- **Pointers are checked page by page** before the kernel touches them (`R3UserOk`).
- **Ending a program from outside** (`Kill`, the task manager) works at any time. `TaskEnd` loads
  the kernel's page tables; the program's memory is freed 0.2 s later, when nothing can be using
  it. `R3Wait` then returns -4 (`R3_KILLED`).
- `syscall` and `sysret` load fixed segment numbers 8 bytes apart. The kernel's segment table
  spaces its entries 16 bytes apart, with the second half of each empty, so two of those halves
  are filled: 0x48 (ring 0 data) and 0x78 (ring 3 code).

The first 15 tests passed as a prototype in QEMU, on the HP and on the MacBook on 28 December 2026. In the
kernel, all of them pass in QEMU with BIOS and UEFI start-up (29 December). The HP and the MacBook are next.

| Test | Program | Result |
|---|---|---|
| hello | writes a line, exits with 42 | printed, 42 |
| kread | reads kernel memory | page fault, ended |
| cli | turns interrupts off and on (`CLI`, `STI`): both do nothing there | 1, interrupts still on |
| hlt | stops the processor | protection fault, ended |
| ud2 | an invalid instruction | ended |
| div0 | divides by zero | ended |
| badptr | asks write to print kernel memory | -14 (EFAULT), nothing printed |
| codewr | writes to its own code | page fault, ended |
| nosys | an unknown system call | -38 (ENOSYS) |
| spin | loops for ever, on the same processor as the test | 291 ticks taken from it in 0.3 s, the test kept running, stopped on request |
| three | three hello programs at once | all three print and exit with 42 |
| fsbad | breaks FS and GS, counts down through timer ticks, then hello | printed, 42, system fine |
| fsud2 | breaks FS and GS, then an invalid instruction | ended |
| tf | turns on single-step | debug trap, ended |
| int3 | a breakpoint (ring 0 only gate) | protection fault, ended |
| stkexec | puts an instruction on its stack and runs it | page fault (the stack is no-execute), ended |
| gap, edge, past, wrap | bad pointers to write: a hole in its memory, across the end of a page, past the end, wrapping around | -14 (EFAULT) each |
| fpbad | floating-point unit full, all its errors on, through timer ticks | printed, 42, system fine |
| fpkeep | keeps pi in the floating-point unit across a system call | 3 |
| kill | 128 endless programs ended from outside on every processor, then new programs in their memory | -4 each, no memory lost |
| detach | programs nobody waits for, some finishing and some ended | all gone |

Found on the way: a `$` in a comment hides the rest of a source file (CalicOS files are DolDoc
documents, where `$` starts a command). Freeing pages from `MAllocAligned` faulted in the kernel after a program had
run, so all of a program's pages now come from one block, freed once.

## Programs in Calico C

```
#include "::/System/Ring3/Make"     (at start-up already)
#include "::/System/Ring3/Host"
R3App("C:/Games/TicTacToe.HC");     compile it, run it in ring 3 in this window
R3Make("Prog.HC","Prog");           compile only: Prog.BIN.Z
R3SpawnFile("Prog.BIN.Z");          run it without a window; R3Wait as above
```

An ordinary source, unchanged. `R3Make` puts a library in front of it (`src/System/Ring3/`) and compiles
both to one file, in about 0.15 s.

| File | What |
|---|---|
| `Lib.HC`, `LibSys.HC` | text, math, memory, exceptions: the kernel's own sources, compiled into the program |
| `GrLib.HC` | drawing (the system's sources again), mouse, keys, the window |
| `TaskLib.HC` | several tasks inside one program. They take turns when one waits |
| `AppLib.HC` | sprites, physics, music, menus, choices, saved settings |
| `Make.HC` | compiles |
| `Host.HC` | the system's side of a program with a window |

**The system never calls into a program.** It draws in its own memory. `Refresh` runs its `draw_it` there and hands
over the finished picture; the window manager shows a copy. `Refresh(5)` does that five times. A program that waits for a key does the same 30 times
a second, because in ring 0 the window manager redraws it whatever it does.

**All 37 games run here** when started from the Start menu, the menu of games or the file window (`ProgStart` in
`DocPopUp.HC` decides). What is typed at the prompt with full rights runs in ring 0. Their sources are unchanged but for a few lines:
`TreeCheckers` and `ToTheFront` (sizes worked out by `#exe` or a function), `Maze` (counted on starting at the screen's second
row), `FlapBat` (below), and two old mistakes that ring 0 let pass: `KeepAway` read through an empty pointer, and the last two
bytes of a sprite in `Titanium` were wrong, so drawing it read on into whatever came next.

`ToTheFront` compiles its players, your own too, while it runs: [below](#more-sources-while-it-runs).

`PW_PROGS` in `DocPopUp.HC` starts all programs of `C:/Programs` in ring 3, and `PW_EXAMPLES` the examples that do the same there.
What is left in ring 0: [the list, and why](STILL-RING-0.md).
When Budget, GrModels or Vocabulary is started with `#include`, its `Run.HC` calls `R3App` itself, so it ends up in ring 3 too.

Two operations of `R3S_WIN` support these programs. `DictRecord` (R3W_DICT) gets one word and its tagged strings
from the unpacked system dictionary. `DocMesh` (R3W_MESH) puts one mesh in the document for cutting and pasting.
The host checks a private copy for exact size, vertex and triangle counts, coordinates, indices, lighting flags and
the final END byte. The program supplies no document command.

**A program that doesn't listen** when its X is clicked is ended by a second click, two seconds later or more.

**Full color:** the program has a layer of its own for it and draws there with the system's own sources (`Gr32.HC`, smooth
letters, the theme's colors). The layer goes over with the picture, and the system copies it where nothing covers the window.

**Its own numbers:** `SetNum` and `SetNumPut` keep them in one file for each program, `~/Ring3/Num/`. It can reach neither the
system's settings nor another program's.

**Its own files:** `FileRead`, `FileWrite`, `FileFind`, `Del` and `FileNames` (the names in a folder) work in one folder for each
program, `~/Ring3/Files/NAME/`. What comes before its own name in a path is left out, so `~/Span/Game.DATA` in an old source is a
file in Span's folder. At most 16 MB a file and 256 MB in all (the file
a write replaces doesn't count). A program in a folder under `C:/Games` or `C:/Programs` can also read
what lies beside its source, but not change it. `Span` and `TimeClock` take over their old files the first time.
Budget asks for permission to read `~/Budget` until its first save. It alternates between A and B under
`~/Ring3/Files/Budget`, writing Current after the accounts, strings and binary ledger.

**A full disk, or one that gives errors,** is the result of the call (`FileWrite` gives FALSE, `R3_EIO` underneath) and doesn't end
the program. What a program remembers stays marked as not written and is written by the next `PickKeepSave` or at its end. If that
fails too, its window says so. However a program ends, its memory goes back. The folders `~/Ring3/Tmp` and `~/Ring3/Songs` belong to
the system: it deletes the files there that have its own names and that no task uses any more. The tests are `tools/tests/ring3_core_vm.py` and
`ring3_disk_vm.py`.

A document can hold commands that run in ring 0, and a program could write one. So everything under `~/Ring3/` **opens as plain
text**, whoever opens it (`DocWalled` in `DocFile.HC`), and a source from there starts in ring 3.

**The network:** a line in the source, `#needs network "to fetch the forecast"`, then `TCPConnect`, `TCPSend`, `TCPRecv`, `TCPClose`,
`NetLookup` and `TCPError` as in the system. The first time, a window asks: don't allow (ready under Enter), once, or always. `NetAllowed`
asks at a moment the program chooses. *Always* is written to `C:/etc/allowed.txt` with a checksum of every source the compiler took in, so a
changed program is asked again. After three times no it isn't asked again until it is started anew, and a program whose window isn't in
front gets a no. **The firewall still decides where it may go:** a yes doesn't make a rule. The code is `Allow.HC`, the test
`tools/tests/allow_vm.py`.

**A folder of the person's:** `#needs read "~/Music" "to list your songs"`, then `FileFind`, `FileRead` and `FileNames` with the whole
path (`~/Music/…`). Only reading, and only that folder and those in it. One no is enough until the program is started anew. Nobody is even
asked for a whole drive, anything on C outside `C:/Home`, `C:/Home` itself, `~/Ring3`, system folders and backups on other drives, or a
name with `~`, `..` or a dot or blank at its end (FAT has second names for those). Writing isn't there yet: a document that a program
writes could hold a button that runs in ring 0 when it is clicked.

**A person's own program that doesn't say it** (also one that they put into `C:/Programs`; not games, not programs that come with the system): it looks in its
own folder first. If the file isn't there, but beside its source, in the folder it was started in, or where a whole path leads, the system
asks: "C:/Home/Look.HC wants to read files in this folder". Decided by Steve, 1 January 2027: "program should be able to ask". The code is `AskRead.HC`.
- A yes is for reading the files right in that folder, not those in the folders inside it, until the program ends. There is no "always"
- Each folder is asked for once in a run, 16 at most. After three times no (the network counts too) nothing is asked any more
- After a no the program is told the same as if there were no such file. What it writes goes into its own folder, as ever
- Never, whatever was allowed: `etc`, `ssh`, `Keys.*`, the Recycle Bin, the logs, `~/Ring3`, names with `~` in them
- The program waits for the answer. If its window isn't in front, it waits until it is: so two programs ask one after the other. Without a window, as over SSH, it is a no at once
- Once it took in a source from elsewhere it isn't asked, and once it was allowed something it can't take one in

### More sources while it runs

A program can take in levels, computer players or songs that are Calico C sources. It names their folders in its source:

```
#needs parts "Players" "the players that come with it"
#needs parts "~/MyGame" "players you wrote yourself"
U8 *names=PartNames("Players");         the sources there, one a line, without .HC
if (PartLoad("Players/Easy"))           compile it and run its statements
  move=PartFun("PlayerMove");           where a function of it is
```

A part knows the program's names, and may do what the program may, nothing more. Two parts can have functions with the same name: `PartFun`
looks only in the last one.

**Which folders:** one beside the program's source, or `~/` with the name of the program's own folder. No other.

**The rule for permissions.** A yes belongs to exactly the sources the person said yes to. So:
1. Every source in the folder beside the program counts in the checksum, whether it is used or not. A new or changed one means: asked again
2. From that folder only what was there when the program started is taken, letter by letter the same. The system compares what the compiler
   really took in, also what a part includes, before anything of it is loaded
3. A source from `~/MyGame` is a stranger. A program that was allowed something (network, a folder) in this run can't list or take one
4. Once a program has listed or taken a stranger, every permission is refused until it is started again. *Always allow* doesn't count in such a run
5. In such a run `RegWrite` keeps nothing: those settings are compiled into the program the next time, so a stranger could stay in it.
   `SetNumPut` and files work. **What a program reads from its own files may come from a stranger:** check it like anything else from outside

**Limits:** 64 in one run (and no more once sources with mistakes cost 32 MB: the compiler keeps what it knew of them until the program ends), 1 MB for a source (unpacked; also one that a part includes), 500 sources and 8 MB for all those beside the program. A part stays until the program ends, and then
everything of it goes. The code is `Parts.HC`, the test `tools/tests/parts_vm.py`.

### Sound that is made while it plays

Music and film hand over their sound in pieces, with the functions the system has too:

```
CSoundStream *t=SoundStreamNew;         NULL: no sound card (SoundCard is FALSE), or too many programs are playing
SoundPut(t,samples,frames);             how many fitted. 16-bit, left and right, 44100 a second
t->here                                 FALSE: all sounds were stopped (another program, another card)
SoundRoom(t)  SoundGet(t)               how much fits now; t->in and t->out brought up to date
SoundFlush(t)  SoundPause(t,TRUE)  SoundVol(t,0-256)  SoundLast(t)
SoundStreamDel(t);
```

- Nobody is asked, as for beeps. One stream for a program, so there is no number that could be another program's. A new one ends the old one
- Four at a time for all programs. The mixer has eight places, and the other four stay for the system
- The samples are copied into the system's memory, up to 1.5 seconds. Only that is played
- **Waiting for room:** look at `t->here` in the loop. Once it is `FALSE`, `SoundRoom` and `SoundPut` stay 0. Then take a new stream, or stop
- When the program ends, the stream goes. When its task is ended from outside, the mixer notices it with the next block and is silent. The memory
  (at most 1 MB for all four) is given back when the next program opens a stream or ends

The code is `Stream.HC` and `SoundLib.HC`, the test `tools/tests/ring3_sound_vm.py`.

### What goes over the network

`#needs packets "to show what goes over the network"`, then `R3Sys(R3S_CAPTURE,...)` with `R3C_START`, `R3C_STOP`, `R3C_LAST` (the newest frame's
number) and `R3C_READ` (a copy of one). Only for programs in `C:/System`, so far the Packet viewer, and not together with `network` or `parts`. The
system asks at `R3C_START`. A yes ends with the program and is written down nowhere: [why](../PROTECTION.md#the-packet-viewer-behind-walls).

### Files that the person picks

A program sees its own folder. For anything else the system asks the person, in a window of its own that says which program asks.
The program gets a number, never a path, and never a way to name another file.

```
I64 f=PickFile;            //a file to read: 0 if none was picked
U8 *buf=PickRead(f,&size); //PickInfo(f,name,&size) gives its name without the folder
I64 d=PickFolder;          //a folder: PickNames(d) lists it, PickIn(d,name) gives a number for a file in it
I64 s=PickSave("Letter.TXT"); PickWrite(s,buf,size);   //the system asks before a file is replaced
I64 n=PickNew("My disks"); PickPut(n,"a/b.TXT",buf,size); //a new folder in C:/Documents, for new files only
while (f=PickGiven) ...    //files that were opened with this program in Files
```

- The program goes on while the window is open. The window takes no answer in its first 0.7 seconds, so a key meant for the program isn't one
- The window comes only when the program is in front, one at a time
- At most 1,200 numbers, files up to 64 MB to read. A new folder takes 20,000 files and 256 MB, and nothing in it can be changed or read by the program
- Never `etc`, `ssh` or the keys. Saving goes to `C:/Documents`, to folders in `C:/Home`, and to other drives, never to programs, games or the system
- What is saved this way opens as plain text, as everything a ring 3 program writes: a document could hold a macro. The list is `C:/etc/Walled.TXT`.
  A copy made elsewhere isn't on the list
- The numbers end with the program. One that came with CalicOS can have files remembered for its next start (`PickKeep`): the music player's list.
  Settings > Programs shows them and takes them back
- A program that took in a source from elsewhere gets none of this

The code is `Picked.HC` and `PickLib.HC`, the test `tools/tests/pick_vm.py`. The music player and OldDisks use it (`music_player_vm.py`, `old_disks_vm.py`).

### Songs

A song of Calico Music is a source: playing it runs it. Anyone can have written it. So the editor never takes one in. It reads the notes and words
as text, and gives the text to the system: `SongPlay(name,buf,size)`, `SongStop`, `SongRuns`. The song then runs as a program of its own.

- It can draw, print, make notes, and see keys and the mouse in its own small window. Every other system call is refused: files, saved numbers, settings,
  the network, questions, more sources, the sound stream, other songs (`R3SongMay`)
- It has its own memory and never learns anything about the program that started it. That one learns only whether it still runs
- While it is compiled it can only take in what lies in `~/Ring3/Songs`, where songs wait to be compiled
- One song for each program. It ends with `SongStop`, with the next song, when its window is closed, and with its program

The code is `Song.HC`, the test `tools/tests/song_vm.py`.

Each program has its own name for what it keeps (`R3ProgName`), also for saved settings: those are compiled into it, so a shared file
would let one program put code into another that is allowed more. A folder's name has at most 37 letters here, so a longer name becomes its first
six letters, `##` and a checksum (`R3ProgFile`).

**What a program sees differently:**
- One processor, number 0 (`mp_cnt` is 1, `Gs` is a copy of its own)
- `GrPeek` of a dot nobody drew gives the window's color, never `TRANSPARENT`. To ask for that, read the `CDC`'s body
- `__DIR__`, `__FILE__`, `__DATE__` and `__TIME__` are plain text from when it was compiled; `__LINE__` is 0
- *Menus:* a number instead of a name from your own `#define`: `Opt1(MSG_CMD,1);`. With such a name there is no menu
- `RegExe` gives 0. Keep variables with `RegDft` and `RegWrite`, not a value without a name
- A link in printed text (`$LK`) shows only its words, and can't be clicked
- `Option` does nothing: the whole program is compiled before it runs
- `%Z` knows the lists of colors, days, months and Off/On
- At most 64 MB of program (`Talons` has 35, nearly all empty tables) and 4 GB of memory it asks for, from the memory above 2 GB. On a computer without that, 256 MB

**What the system checks:**
- Every address, page by page. After anything that gives up the turn, the program's page tables are put back first
- *Text for the window:* documents can hold commands that run code. Only colors and the like pass, every other `$` is shown as a letter
- *Menus:* the menu maker works out what is between the parentheses as Calico C. Only names of keys and messages, numbers and letters may be there
- *Mouse and keys:* only while its window is in front, and only as seen from its window
- *Saved settings* (`RegDft`, `RegWrite`): kept in `~/Ring3/`, only under names that the source itself gives to `RegDft`. Their text is compiled into the program, for ring 3, and never runs in the system
- *Help on This Program:* only pages that came with the system

**The compiler runs in ring 0.** So for these programs `#exe` is refused, and where the compiler works something out itself
(sizes, `case`, `#if`, default arguments) only constants are allowed. A program is made of the sources in its own folder and below: any other `#include`, and `BINFILE`, is
refused, or a source could read while it is compiled what the program can't when it runs. A source is also a document, whose
commands can hold code that runs when it is loaded: here they may only hold numbers and texts (`DocCmdOk` in `DocPlain.HC`).
The same rule holds for **every document read from a file**, in the editor too, so looking at one runs nothing
(`tools/tests/doc_vm.py`). What the system prints itself may still use names. A macro in a document (`LM`) from elsewhere runs in
ring 3 when someone clicks it, or asks first ([how](../PROTECTION.md#documents-that-start-something)); the system's own run in ring 0. See [Calico C 0.13](../CALICO-C-CHANGELOG.md).

A function that isn't there ends the program with "Not there for programs in ring 3 yet: NAME". `R3App` gives the program's
result, -1 after a fault, -2 when it was stopped (Ctrl-Alt-C), -5 for a missing function.

**Not yet:** documents of its own. The
code pages can be written, because a program's variables lie between its functions. Tests: `tools/tests/ring3_vm.py`, and
`tools/tests/ring3_games_vm.py`, which plays every game and names the function and line of a fault.

## Task manager

`TaskMgr.HC`, run with `TaskMgr;` in a terminal or from the System menu.
Every task on every processor, refreshed each second: processor, name, ring, share of its
processor over the last 1024 timer ticks (the timer notes who was running at each tick),
and memory, for a ring 3 program with what it asked the kernel for. Up/Down chooses, E ends the chosen task, Esc closes. A ring 3 program always stops; an
old ring 0 task is asked to end, as Ctrl-Alt-X does. The system's own tasks can't be ended there.

Tested in QEMU: a looping ring 3 program shows as ring 3, 100% of processor 1, and E ends it.
The prototype once showed an unnamed task using 97% of processor 0 while idle; since
then the idle task has its own name in the list, and an idle desktop shows it at 99.9%.

- **No-execute:** the program's stack is marked as not code, when the processor supports it
  (checked with CPUID first: setting the bit on one that doesn't would itself fault).

**On the real machines, 28 December 2026:** all 15 tests pass on the HP (AMD) and the MacBook
(Intel Core 2), each on the ring 3 step 1 kernel, which both now start on permanently. The task
manager shows a looping ring 3 program and ends it.

