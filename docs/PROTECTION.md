# Ring 3, users and login: design

Status: first design, 27 December 2026. Ring 3 has a working prototype since 28 December 2026 (see Steps), and the terminal windows at start-up are gone. Of accounts, the files, the password check and a first login screen are written. They do nothing on a computer where nobody made an account, and there is no window yet to make one ([steps](#steps-for-accounts-and-login)).  Steve set the direction and asked for the details to be worked out for him. The choices marked **Steve** at the end are his.

## What Steve decided

- New programs run in ring 3, following Linux's standards.
- Old programs keep ring 0 for now, so they still work. They move out over time.
- CalicOS starts at a login screen, then goes straight to the desktop. No terminal windows appear on the way.
- User accounts with passwords, kept in an encrypted store that is unlocked by logging in.
- A **Guest** button, with limited access.
- One person uses the machine at a time.

## In plain words

The processor has levels, called rings. Ring 0 can do anything. Ring 3 can only use its own memory, and has to ask the system for everything else. Windows, Linux and macOS all use these two. CalicOS uses only ring 0.

**The honest limit:** any program in ring 0 can get past everything on this page. So real protection covers only what runs in ring 3, and gets better as more moves there.

## Part 1: Ring 3

### What CalicOS already has

- Ring 3 entries in its processor tables, and a small demo that enters ring 3 and comes back (`Demo/Lectures/Ring3.HC`).
- A separate stack for coming back into ring 0, for each core (`TSSNew` in `Kernel/MultiProc.HC`).

### What stands in the way

- **All memory is marked as open to ring 3** (`Kernel/Mem/PageTables.HC`). A ring 3 program today could still read and change everything. This has to be closed first.
- The task switcher always returns to ring 0 (`Kernel/Sched.HC`).
- The order of the processor table entries doesn't suit the fast system call instructions.

### The design

| Part | Choice | Why |
|---|---|---|
| Asking the system for something | The `syscall` instruction, with Linux's x86-64 numbers, registers and error codes | A known standard. Existing C libraries already speak it |
| Which requests | A small set of Linux's. Anything else gets "not supported" | Less to build and to attack |
| CalicOS extras (windows, sound) | Their own number range, well away from Linux's | No clashes |
| C library (**paused**, 29 December 2026) | [musl](https://musl.libc.org/about.html), MIT licence, unchanged if possible | Replaces writing our own. It needs only Linux's system calls |
| Program files (**paused**, 29 December 2026) | ELF, self-contained, able to load at any address (static-PIE) | No separate libraries to manage |
| Memory | Each program gets its own page tables. The kernel stays where it is. Programs are placed far above it | CalicOS uses the low addresses for itself. Ordinary Linux programs expect to load there, so they must be built as static-PIE |
| Protection | Kernel memory closed to ring 3. A program's data can't be run as code, and its code can't be changed | Standard practice |
| Pointers from programs | Checked and copied before use, every time | The commonest way a kernel is broken into |
| Files and network | Each program has a list of what it may reach. The system checks it | The browser gets the internet but not your files |

**A test done for this design:** a small C program that uses memory, writes a file and prints, built with musl as static-PIE, needed only ten different system calls. So the first set can be small. A few simple Linux programs built this way may even run unchanged. Most won't, and that isn't a goal.

**It helps multitasking.** A program in ring 3 never holds the system's locks while running its own code. So it can be interrupted safely at any moment. See [Preemptive multitasking](../docs/ROADMAP-BACKGROUND.md#preemptive-multitasking).

### Steps

Roadmap item 9 is these, in order (plan of 28 December 2026). Each is tested in QEMU, then on the
HP and the MacBook, before the next.

**29 December 2026: steps 2 to 8 are in the kernel** (`src/System/Kernel/Ring3.HC`), no longer a prototype
loaded at start-up, and pass every test in QEMU with BIOS and UEFI start-up (`R3TestEvery` in
`src/System/Ring3/R3Test.HC`, [ring 3 notes](ring3/README.md)). They stay open until the HP and the MacBook pass too;
the prototype passed there on 28 December.

1. [x] **Close kernel memory to ring 3.** Done 28 Dec 2026 (28adc8c), on the HP and the MacBook too. `tools/dev/Ring3Test.HC` in QEMU: before, ring 3 wrote kernel memory (+2); after, its first instruction is a page fault (+1), and the system carries on. CalicOS maps all memory once, the same address as the
   physical one, in 2 MB pages, every one marked as open to ring 3 (`0x87` in
   `Kernel/Mem/PageTables.HC`, `0x197` for the uncached device mappings in `MemPhysical.HC` and
   our `MmioMap`). The user bit goes from all of them. Check: everything still works, and
   CalicOS's own ring 3 demo (`Programs/Examples/Lectures/Ring3.HC`) now stops with a page fault.
2. [~] **An address space for each ring 3 program.** In the kernel. Its own top-level page table, sharing the
   kernel's entries (still closed to ring 3), plus its own pages from 512 GB up, open to it. The
   task switcher loads it when it switches to that program, and the kernel's when it leaves.
3. [~] **Into ring 3 and back.** In the kernel: `syscall` in, `sysret` out, using two empty halves of the segment table (see [ring 3 notes](ring3/README.md)). The task switcher can resume a program in ring 3. System calls
   come in through `syscall` (the processor table entries reordered for it, as noted above).
4. [~] **The first two system calls,** in the kernel: a hand-written program prints "hello from ring 3" and exits. Linux's `write` (to the program's own window) and `exit`.
   A test program written by hand, a few bytes, prints a line and ends.
5. [~] **A fault ends only that program:** in the kernel, for every processor exception. a page fault, a forbidden instruction, a divide by zero
   in ring 3 ends that program with a message, and the rest carries on.
6. [~] **Preemption for ring 3.** In the kernel. It also closes a hole: the kernel's timer handler would have resumed a ring 3 program in ring 0. When the timer interrupts a program that is in ring 3, the system
   moves on to the next task. That is always safe: a program in ring 3 holds none of the system's
   locks. Old ring 0 programs keep taking turns as now. Check: a ring 3 program that loops for
   ever doesn't hold up anything else on its core.
7. [~] **A task manager.** Working in QEMU (`src/System/Ring3/TaskMgr.HC`, samples from the kernel): processor, name, ring, processor share, memory; E ends a task. A window listing every task on every core: name, ring, how much of the
   processor and memory it uses. An End button: always works for ring 3 programs, and as well as
   today (Ctrl-Alt-X) for old ones.
8. [~] **Bad programs:** (found while building the prototype, 28 Dec 2026; both handled, [ring 3 notes](ring3/README.md):)
   - **FS and GS.** The kernel finds the running task through FS and the processor through GS.
     Ring 3 can load either (`mov fs` with the ring 3 data segment sets its base to 0), and the
     next interrupt then works on address 0. Fix: every entry from ring 3 (all 256 vectors, and
     `syscall`) first sets both back from a known place, such as the top of the program's kernel
     stack, and puts the program's own FS back on the way out (musl keeps its thread data there).
   - **Other ways into the debugger:** the trap flag (single step, vector 1) and unmasked SSE or
     x87 floating-point errors (19, 16) from ring 3 reach CalicOS's own handlers. They must end
     the program instead, like the four faults already handled.
   - **Bad pointers** (found 29 Dec 2026): a pointer to `write` that wraps around, or one into a gap in the
     program's memory, got past the check and would have faulted in the kernel. Every page is now checked.
   - **Floating point** (29 Dec 2026): a program could leave the processor's floating-point unit full or with its
     errors turned on, for the next interrupt handler to trip over. It now gets its own state, swapped on the way in and out.
   - Then: read kernel memory, use forbidden instructions, pass bad pointers, loop
   for ever. Each is stopped, and the system carries on.

Then USB (roadmap 9a) and the standard windows. After that came the ELF environment.
**Paused by Steve on 29 December 2026**, with all borrowed C (roadmap item 11). Steps 1 to 8 go ahead.
How finished Calico C programs start in ring 3 without ELF still has to be designed; the idea of a
Calico C library under [Moving old programs out of ring 0](#moving-old-programs-out-of-ring-0) is the starting point.

9. [ ] The ELF loader and musl, then files, memory and time
10. [ ] Permissions for files and network
11. [ ] Windows, mouse, keyboard and sound from ring 3
12. [ ] The first real programs. The browser and email only ever run here

### Moving old programs out of ring 0

Calico C programs call the kernel directly and share its memory, so they can't simply be switched over.

1. New C programs start in ring 3 from the first day.
2. A Calico C library offers the common functions under the same names, but through system calls. A program built against it can run in ring 3.
3. Programs are changed one at a time. In the end none runs in ring 0 (Steve, 30 December 2026).
4. The kernel, drivers and compiler stay in ring 0. That is the TempleOS part of CalicOS.

### Old programs without a legacy mode

Written on 30 December 2026, after a question from Steve: can the old games still run if nothing runs in ring 0 any more?

**Yes, most of them, by moving them instead of making an exception for them.** Every old program is source code and is compiled when it starts. So the same source can be compiled against a different set of functions, with the same names, that ask the system instead of reaching into it. The game doesn't know the difference.

Counted in `src/Games` that day, 55 source files:

| What they do | Files | What it takes in ring 3 |
|---|---|---|
| Hand the window manager a drawing function (`draw_it`) | 33 | The main job. The kernel must never call into a program, so the program draws its own picture and hands that over |
| Use their own task record (`Fs->`), for the window size and such | 37 | A copy of the harmless parts, inside the program's own memory |
| Use other processors (`Spawn`, `JobQue`) | 22 | Threads that belong to the program |
| Keep best scores in the registry | 14 | The new text settings, see [CONTROL-PANEL.md](CONTROL-PANEL.md) |
| Use system-wide variables (screen, windows, keyboard) | 12 | One at a time |
| Raw assembler, hardware ports, or the disk directly | **0** | Nothing. This is why it can work |

The other old programs (`src/Programs`, 218 files) are harder: 11 use raw assembler and 4 use hardware ports. Those few are examples of how the machine works, and may never move.

**Decided by Steve, 30 December 2026: no application runs in ring 0, with no exceptions.** We change the programs so they behave on the new system. There is no legacy mode, no second compiler and no list of trusted old programs. The changed games also show what the new platform can do.

- Most of the work is in the shared functions, so many games should need few changes of their own. The first two will show how many
- While the work goes on, a program that hasn't been changed keeps running as it does today. When the games are done, ring 0 is closed to applications. From then on an unchanged program doesn't start, and says why
- The few that show how the machine works, with assembler or hardware ports, are rewritten to ask the system, or left out. Decide for each one when we get there
- The source of every original program stays in the repository's history

**Changed by Steve, 1 January 2027: full rights may be offered as a question.** The ring 3 command line is the normal one from now on.

- Everybody who sits at the computer may run their own program or a terminal with full rights, after a question with No first. This lasts until there are accounts; then it is for the Owner
- The yes counts for that one start and is kept nowhere
- A game, and a file that a ring 3 program wrote, never get the question
- The rest of the decision above stays: no list of trusted programs, no legacy mode

Order:

1. [x] The set of functions for drawing, keyboard, mouse, sound and time, in ring 3 (31 December 2026, [how](ring3/README.md#programs-in-calico-c))
2. [x] One simple game as the test, for example `TicTacToe.HC`, then a fast one, such as `Talons.HC`
3. [x] The rest of the games. To The Front, the last one, compiles its players while it runs ([how](ring3/README.md#more-sources-while-it-runs))
4. [ ] The other programs
5. [~] The command line: what you type runs in ring 3, in every terminal that opens by itself. One with full rights opens after a question ([how](ring3/COMMAND-LINE.md)). Still ring 0: the prompt that is left when a program ends, the console, SSH
6. [ ] Close ring 0 to applications

### The packet viewer behind walls

Built on 2 January 2027 as designed here. Change what you like. The code is `Ring3/Capture.HC` (the question and the calls), `Network/PktView.HC`
(the viewer), the test `tools/tests/packetview_vm.py`.

**Why this one:** it takes apart what strangers send over the network, and does it with full rights today. Behind walls, a mistake in it would cost only its own window.

**What the person sees**

- Everything it can do now stays: the list, the details, the bytes, the filter, Open and Save
- Start asks first, with No ready under Enter:

> **Packet viewer** wants to see **everything that this computer sends and receives**. Passwords can be in it, where a connection isn't encrypted.
>
> **No** · Yes, until this window closes

- The yes is kept nowhere. The next time the window opens, it asks again
- Opening a saved file needs no such question
- *Different from today:* Open and Save use the system's own file window instead of a typed path. So a capture can be saved in Documents, in folders of Home and on other drives, but no longer in the system's folders

**What a program gets**

- It says so in its source: `#needs packets "to show what goes over the network"`
- One new system call, `R3S_CAPTURE`, with the next free number: start, stop, the number of the newest frame, and a copy of one frame
- The system copies each frame into the program's memory. It checks the frame's length and the program's address first. A program never sees the system's own list
- One capture at a time in the whole computer, as now. It stops when the program ends, however it ends, and the system clears its list

**Who may ask:** to begin with, only programs that came with CalicOS: the program and every source it includes lie in `C:/System`, where no program in ring 3 can write. And never a program that also asks for the network or takes in sources from elsewhere: it could send away what it saw.

**To decide:** may a person's own programs ask for this too, later?

**Checked before it counts as done:** a program without the line, without a yes, or with a wrong address gets nothing; the list is empty after the window was closed or its program ended; a damaged saved file ends at most the viewer; each function of today's viewer works.

### Documents that start something

Designed and built on 2 January 2027. Change what you like. The code is in `Adam/DolDoc/DocRun.HC` (the click), `DocPlain.HC` (the mark), `DocPopUp.HC` (the question) and `Ring3/Macro.HC` (behind walls), the test `tools/tests/macros_vm.py`.

A document can hold buttons, links and macros: text that runs when somebody clicks it. The help and the personal menu are made of them. But a document can also come from a stranger.

**Who wrote it decides**

| Where the document is | A click in it |
|---|---|
| `C:/System`, `C:/Programs/Examples`, and the personal menu and start files in `C:/Home` | Works as always, without a question. Programs in ring 3 can't write there |
| Anywhere else: the rest of `C:/Programs` and `C:/Games`, where people put what they got elsewhere, the rest of `C:/Home`, `C:/Documents`, a stick, another drive | Is looked at first, see below |
| Written by a program in ring 3 | It opens as plain text, as before |

One's own documents are in the second row. Nobody can tell a letter that the person wrote from one that was copied off a stick.

**What a click in a document from elsewhere does**

1. A link opens the page, as always. The page that opens counts by its own place
2. Opening a folder, a list, a report, the key map or a window of the system works at once. So does a game or program that runs in ring 3 anyway
3. Any other text is compiled as a program of its own and runs in ring 3, in its own window. It gets what every such program gets, and asks for more like one
4. What can't work there needs full rights. The person is asked, each time. The whole text is shown, as plain text and never as a document; No is ready under Enter and Esc. A long text has no Yes until all of it was shown
5. Text that a macro types into a window needs the same yes, except at the usual command line: what is typed there runs behind walls

**Opening, looking and closing start nothing.** Neither does the Esc key with the cursor on a button.

**The mark goes along.** Each button from elsewhere carries it: into the clipboard, into another document, through undo, and through plain text and back. It isn't saved in the file. Who puts such a button into the personal menu and saves that has made it part of their own menu.

**What a file can't bring along:** an address in memory, for a function, for data or for another document. Only running programs of the system can make such entries.

**In a test job** nobody is asked, and nothing starts.

### Check later

Some processors have flaws that let ring 3 read kernel memory in spite of all this (Meltdown and its relatives). Check both machines, the 2009 MacBook Pro above all, before relying on ring 3 there against hostile programs.

### Programs ask, an administrator answers

Decided by Steve, 30 December 2026: a program says what it needs, a window on the screen asks, and only someone at administrator level can say yes. Like the app permissions on a phone.

**What a program says.** A line at the top of its source for each thing it needs, with the reason in plain words. The compiler reads them ([Calico C](CALICO-C.md#for-safety)). Saying it gives nothing yet: it is only the question.

**What needs no question.** Its own window, its keyboard and mouse while it is in front, sound, and its own folder for settings and scores. So most games never ask, and people don't learn to click yes without reading.

**What is asked for, each by itself:** the network, a person's files (only the folder named), other programs' windows or the screen, the microphone, starting by itself, changing a system setting.

**The window**

> **Weather** wants to use the **network**.
> It says: "to fetch the forecast"
> Allow once · Always allow · **Don't allow**

- Don't allow is the button that is ready. Escape and closing the window mean the same
- An administrator who is logged in answers with a click. For a user, the window asks for an administrator's name and password, so someone can help without logging the user out
- An administrator's own programs get no more than anyone's. Being an administrator means being allowed to answer, not that everything is allowed
- The answer no doesn't end the program. It is told no, and can go on without

**It can't be tricked**

- The system draws the window, over everything else, with the rest of the screen dimmed. No program can draw on it, click in it, or press keys for it. The buttons wait a moment, so a click meant for something else doesn't answer
- **The yes belongs to exactly those files.** A program is source text, and it can pull in other files. So the system takes a checksum of the program and of every file it includes. When one of them changes, the yes is gone and the question comes again
- The answers are kept in `C:/etc/allowed.txt`, which only the system can change
- A program can't use another one to get what it wasn't given: a program it starts has no more rights than it has itself
- When nobody is at the screen, over SSH or at start-up, the answer is no

**Changing your mind:** Control Panel > Programs lists each program, what it may do, who said yes and when. One click takes it back.

**While writing a program** the question would come after every change. So an administrator can allow one folder to be worked in, and that shows in the program's title bar. It ends at log-out.

Order:

1. [x] The check itself, in the kernel: no yes, no access (with 11c). So far there is nothing to say yes to: a program has its window, keys, mouse, sound and its own saved settings and files, and no way to ask for more
2. [x] The lines in the source, and the checksum over all included files (31 December 2026). `#needs network "to fetch the forecast"`; and `#needs read "~/Music" "to list your songs"` for one folder and those in it, only to read
3. [x] The window, and the list of answers in `C:/etc/allowed.txt`. Not yet: the dimmed screen behind the window
4. [ ] The two levels and passwords, with accounts (13). Until then whoever sits at the machine answers
5. [x] The page in the Control Panel: Settings > Programs. Taking a yes back also counts for programs that are running. Who said yes comes with accounts
6. [ ] Attack it: a false window, a changed file, a program that asks a hundred times (after three times no, it isn't asked again until it is started anew)

## Part 2: Accounts

Two levels, decided by Steve, 30 December 2026: **administrator** and **user**. The Owner is the first administrator, and can make others. Wherever these plans say Owner, any administrator will do. An administrator can change a person's level, but the last administrator can't be removed. Guest is a user with almost nothing.

| Account | Can |
|---|---|
| **Administrator** (the Owner is the first) | Settings, updates, drivers, accounts, and the answer when a program asks for something. Can open the ring 0 command line |
| **User** | Their own files, programs and settings, and a ring 3 command line. Anything more needs an administrator's yes |
| **Guest** | A few chosen ring 3 programs and an empty temporary folder, wiped at the end. No settings, no command line, no old programs, no other people's files. Network off unless the Owner allows it |

**Guest can't be real before ring 3.** While everything runs in ring 0, a guest who can start one old program or a command line has the whole machine. So the button comes after Part 1. Until then it would only look safe.

File ownership: neither RedSea nor FAT32 records who owns a file. We don't change the disk format. The system keeps rules per folder instead: each person's folder is theirs.

### Managing the accounts

Asked for by Steve, 30 December 2026: real account management, but nothing like Active Directory. One computer, a handful of people, no server, no groups inside groups.

**Text files, not a database**, like the other settings and as Linux does it:

| File | What is in it | Who can read it |
|---|---|---|
| `C:/etc/users.txt` | One line a person: number, name, level (administrator, user, guest), folder, on or off | Everyone. The login screen needs it |
| `C:/etc/secrets.txt` | One line a person: the result of the slow password calculation and its random value, wrong tries. Never a password | Only the system: true for ring 3, a convention for [what runs in ring 0](#who-may-do-what-and-what-really-stops-them) |
| `users.bak`, `secrets.bak` | The same again, used only when the file itself is damaged | As above |
| `C:/Accounts.TXT` | The mark: a few words that say that this computer has accounts. Outside of `etc`, so that losing that folder doesn't open the computer | Everyone |

- Why not SQLite: the login must work before anything else does. A handful of lines doesn't need a database, and a text file can be read and repaired by hand when something is wrong. It also doesn't have to wait for SQLite
- Only the system writes them, and only when an administrator asks. It writes the new file beside the old one and then swaps it in, so a power cut leaves one of the two. The copy is written after that
- The number belongs to one person for ever and is never given out again. Rules and folders use the number, so a name can change
- `users.txt` isn't secret. Both files end with a checksum, so damage is noticed. A person with bad intentions who can write the file can work out the checksum too, or put an older file there with its old password: it is not a lock

### The files, exactly

Plain ASCII, one thing on a line, words with one space between them. The order of the words is fixed.

```
CalicOS users 1
next 3
auto 0
user 1 administrator on Steve Steve
user 2 user off Ann Ann
sum 5D0C...64 digits
```

| Line | Means |
|---|---|
| `CalicOS users 1` | What it is, and the form of the file. A CalicOS that finds a higher number leaves the file alone and says so |
| `next 3` | The number of the next new person. Numbers are never given out twice |
| `auto 0` | The number of the person who is logged in by itself at the start. 0: nobody |
| `user` number level on/off name folder | Level: `administrator`, `user` or `guest`. Folder: a name under `C:/Users`, which stays when the person gets another name |
| `sum` | SHA-256 of everything before this line, in capitals. Always last |

```
CalicOS secrets 1
secret 1 argon2id 19456 2 0 RANDOM RESULT
sum ...
```

`secret` number, method, memory in KiB, rounds, wrong passwords in a row, 16 random bytes, 32 bytes of result. Memory and rounds are in each line, so they can be raised later without anybody needing a new password.

- **Names:** 1 to 20 letters, digits, `-` or `_`, a letter first. Large and small letters are the same. So a name is also a safe name for a folder
- **Passwords:** 1 to 128 letters, any but control codes. They count as typed, in CalicOS's own letters: if those ever change, or the keyboard at the login screen is another one, a password with `ü` in it is another password. The login screen must show which keyboard is used
- **Limits:** 32 people, 64 KB a file. Anything longer is damaged
- **A newer system may add words at the end of a line, or whole lines with a new first word.** This one keeps them as they are. Going back to an older version after an update must not lock anybody out
- **Repair by hand:** change the file with an editor and write `sum by-hand` as the last line. It counts, goes into the log, and the next change puts a real checksum there

**Two files can't be swapped at the same moment**, so the order matters. A new person: first the secret, then the name. A removed one: first the name, then the secret. A power cut in between leaves a secret that belongs to nobody, which is cleared away at the next change. There is never a name without a password.

**What the files say when something is wrong**

| Found | Means |
|---|---|
| No `users.txt`, no `users.bak`, no mark | No accounts. CalicOS starts as it does today. One secret of number 1 may be there: the power went while the first account was made |
| One damaged or gone, its copy good | The copy is used, the log says so, and the file is written anew |
| Both damaged or gone, no secrets, no `etc` folder, or the disk gives an error | **Damaged, not "no accounts".** Nobody gets in by that, and nobody can add an administrator. See [A way back in](#a-way-back-in) |

If a copy can't be written it is deleted, so that an old password can't come back with it. If that fails too, whoever made the change is told.

Every call reads the files anew. Nothing is remembered that could be out of date, but for the wrong tries.

### Who may do what, and what really stops them

The system knows one number: who is logged in, and the level (`AcctWho`). Nobody: 0. Only the login sets it. Programs in ring 3 can't reach it.

| To do | User | Administrator | Where it is stopped | Since when is that real |
|---|---|---|---|---|
| Read or change `C:/etc`, `ssh`, `Keys.*` from a program or the walled command line | no | no | The calls for files, for everything in ring 3 (`R3ShellAbs`, `R3FolderOk`) | Today |
| Say yes when a program asks for something | asks for an administrator's name and password | a click | `R3AskPerson` (`Ring3/Allow.HC`) | Step 5 |
| Start something with full rights: a terminal, an old program, a macro | the same | a click | `FullRightsAsk` (`DocPopUp.HC`), the one question for all of them | Step 5 |
| Settings for the whole computer, updates, installing, accounts | the same | yes | The window asks | **Only a convention.** These windows are ring 0, and so is whatever could go around them |
| Another person's folder | no | only after a question that goes into the log | The calls for files in ring 3; in Files a check by the window | Ring 3: step 6. Files: a convention while it runs in ring 0 |
| Restart, switch off | yes | yes | | |

**Honestly:** whoever gets one line to run in ring 0 is past all of this. Today that is the desktop itself, Files, the old programs in [this list](ring3/STILL-RING-0.md), the prompt that is left when a program ends, the debugger and the console. So until those doors are shut or ask first, accounts keep apart people who mean well. They don't stop one who doesn't. The first version must say that in its window too. Whoever can take the disk out, or start from a stick, can read and change everything until there is [encryption](ENCRYPTION.md).

### The first start, an update, a start with nobody there

- **An update never makes accounts.** A computer without them goes on starting to the desktop, without a question. `C:/etc` isn't touched by updates
- Accounts begin when somebody makes the first one, in Settings > Users. It is an administrator. From the next start on there is a login screen
- **Logging in by itself** is the line `auto`. The start then goes to the desktop as that person, and the lock screen and everything else work as for anybody. Settings > Users shows it in red. It is in `users.txt` and not in `Settings.TXT`, because everybody may change that one
- If the person in `auto` is gone or switched off, the login screen comes. It never logs in somebody else
- **Nothing that runs without a person waits for a login:** network, SSH, logs, the updater's check that the new version is good (`SlotWatch`), the test worker, the watchdog. They start before the login screen. A version counts as started when the login screen is there, not when somebody has logged in. Otherwise an update on a computer where nobody sits would be undone
- The test worker and SSH are ring 0 and no person. What they start is logged as the system's

### A way back in

A forgotten password: an administrator gives the person a new one. That is `AcctPass`, and it doesn't open their vault.

The only administrator forgot it: **start CalicOS from a stick**, and choose "Accounts on this computer" there. It can give an administrator a new password. This is no back door that wasn't there: whoever has a stick can read and write an unencrypted disk anyway. On an encrypted one the stick needs the disk's password first.

**Both files and both copies are damaged, or gone.** Nobody may get in without a password then, and nobody may be locked out for good:

1. CalicOS starts as far as the login screen. Instead of names it says that the list is damaged, that no files are lost by that, and what to do. There is no password that works, no guest and no "go on anyway". Restarting and switching off work, and so do the network, SSH and the logs
2. **The stick repairs it.** "Accounts on this computer" looks at all four files and shows what it finds. A good file of each kind: it writes the others anew. Names but no passwords: it asks for a new password for an administrator, who then gives the others theirs. No names: it begins a new list with one administrator, and offers the folders in `C:/Users` one after the other, so each person gets their folder back. Numbers begin above any number that is still found
3. **No vault is lost by it.** A vault keeps its own locked box with its key, in the vault's file. It opens with the old password or the recovery code, whatever became of the list
4. With an SSH key the same can be done from another computer. The login screen looks at the files again every five seconds, and shows the names as soon as they are good
5. Damaging the files on purpose gains nothing: it leads to the stick, and who has a stick and the computer needs no damage first

So the stick (step 8) must be there **before** people outside get accounts. Until then only our own test computers have any, and they have SSH.

If the login screen itself can't be loaded, for instance after a bad update, no desktop comes either, and the updater goes back to the version before by itself.

### SSH, the Command Prompt and safe modes

- **SSH** has no passwords and gets none: keys only, as today (`etc/ssh/Keys.HC`), and a key has the whole computer. `Accounts.HC` uses SSH's SHA-256 and random numbers, not its own. Later a key may belong to a person, as `key` lines in `users.txt`; then that person's level counts. That needs a command line over SSH that runs in ring 3
- **Command Prompt without a desktop** (number 2): with accounts it asks for name and password as text, by the same function. So the check must not need the desktop, the network or a graphic screen. It doesn't. Built: `AcctText` in `Who.HC`. Anybody's password opens the prompt. The command line behind it is the Calico C Shell, so it asks for an administrator's as soon as the prompt ends, and also if the file that starts the prompt can't be compiled
- **Safe mode** (3 and 4): the same. Safe mode is for when something is broken, so if the login itself can't be loaded, it says so and goes on to the prompt. It can't be stronger than that: who can choose safe mode can also start a stick
- **The Calico C Shell** is ring 0: for an administrator

### Development mode

One switch for the computers CalicOS is developed on: **nobody is asked for a password at the start.** Who logs in by itself does, otherwise the first administrator. If the list is damaged, the computer starts as if it had no accounts, and the log says so.

- It is the file `C:/etc/Developer.TXT`, and only one exact line in it means on. Missing, damaged, one byte too many or unreadable: off. So every mistake ends at the login screen
- Only an administrator sets it, in Settings > Users. Programs in ring 3 can't write in `C:/etc`, whatever somebody allows them. What runs with full rights can, as it can do anything
- While it is on, Settings > Users says so in red, and the log at each start
- **It is off in every image that other people get.** `tools/release_check.py` looks for the file, its copies and its line, also in deleted files and unused space, and for anybody's accounts. `make_release.py` makes no release if it finds one, and no exception for the switch is possible. Tests: `tools/tests/test_release.py`
- It doesn't change what needs an administrator's password later on

### The lock screen

The login screen again, over everything, for the one who is logged in. Programs go on. It comes by hand (Start > Lock, and a key), and after a time without keys or mouse.

- It must hold **every** way in: the Ctrl-Alt keys (`fp_ctrl_alt_cbs` in `Keyboard.HC`, and Ctrl-Alt-Del, -C, -X, -Tab, which are handled before those), the debugger, a window or pop-up that comes to the front by itself, a question of a program, the menu of a stick that is put in
- So it is a state in the kernel, not only a window: while it is set, keys and mouse go to that one task, and nothing else gets the focus. A crash of the lock screen leaves the screen locked
- Another person: log out first. One person uses the computer at a time. Logging out ends the person's programs, asks about unsaved text like a shutdown, and then the login screen comes

### Steps for accounts and login

Each can be tested and merged alone. Until step 4 nobody sees anything of it.

1. [x] The files and passwords: `System/Accounts`, read, check, add, change, remove, mend. Not loaded at the start. Test in QEMU: `tools/tests/accounts_vm.py`, with disk errors and a power cut after each write. A check takes about 0.2 seconds on our PCs. Not measured on the MacBook
2. [x] Loaded at the start, in all modes, and only if there is a list, a mark or a secret. `AcctMend`. Who is logged in. `auto`. Without the files nothing is loaded. Test: `tools/tests/login_vm.py`, parts `none`, `auto` and `time`
3. [~] Settings > Users (`Users.HC`): add, new password (at least 8 characters, typed twice), name, level, on and off, log in by itself, remove, development mode. Shown only on a computer with accounts. On another one a developer includes the file, until step 8 is there. Test: `login_vm.py`, part `users`. **Not yet:** commands that do the same
4. [~] The login screen before the desktop, and a question as text before the Command Prompt, the safe modes and the Calico C Shell. While it is up the Ctrl-Alt keys do nothing (`sys_key_hold` in `Display.HC`), but for Ctrl-Alt-Del. The updater counts it as a good start. Test: `login_vm.py`, parts `login`, `damaged`, `lost`, `broken`, `killed`, `text`, `nostart`, `dev`. **Not yet:** a look of its own, the name of the keyboard
5. [~] An administrator's password where a yes needs one: full rights, and what a program in ring 3 asks for (`AcctMay`, `AcctYes`). The log says who it was. Not yet in `allowed.txt`
6. [ ] Folders: `C:/Users/NAME` for each person, `~` leads there, and the calls for files in ring 3 know whose folder it is. If the folder is there already, from somebody who was removed, the new one is called NAME-number: nobody gets another person's files. The largest step: `C:/Home` stands in many sources
7. [ ] The lock screen, and logging out
8. [ ] The stick's "Accounts on this computer". **From here on accounts can be given to people**
9. [ ] The vault, below
10. [ ] The Guest

**Control Panel > Users**

- [ ] A list of the accounts, with picture, name and level
- [ ] Add, rename, change level, switch off, remove. Removing asks what to do with the person's files. The last administrator can't be removed, switched off or made a user
- [ ] An administrator can give someone a new password. **That doesn't open the person's vault**: only the old password or the recovery code does
- [ ] Everyone can change their own password, name and picture
- [ ] What each person may do, and which programs have been allowed something
- [ ] A log of logins, wrong passwords and changes to accounts
- [ ] The same actions on the command line, for example `UserAdd`, through the same code, with the same checks

### Passwords and the encrypted store

- **The password itself is never stored**, not even encrypted. Only the result of a deliberately slow calculation is, with a different random value for each person. We use **Argon2id**, with at least the settings [OWASP recommends](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html) (19 MiB of memory, 2 rounds). Written in Calico C (`Accounts/Argon2.HC`), because borrowed C is paused, and checked against OpenSSL.
- **The file holds something made from that result**, by one more BLAKE2b with the words "CalicOS login 1" in front. The vault's key will be unlocked by another one, with other words. So the file doesn't hold that key, nor anything it could be worked out from directly. **But who has the file can try passwords against it on a fast computer, and a weak password is found that way. It opens the vault too.** The slow calculation makes each try expensive, no more. It is done only once at a login.
- **Each person has a vault**: their files, saved keys and account details, encrypted with a random key of its own. The password unlocks that key. Changing the password doesn't mean encrypting everything again.
- **The names on the login screen are readable without a password.** They have to be shown before anyone logs in. Everything else about a person is inside the vault.
- Logging out, locking or switching off wipes the key from memory. While you are logged in, a ring 0 program can still read the vault.
- **Wrong passwords** make you wait longer each time: three are free, then 2 seconds, 4, 8 and so on, 5 minutes at most. A wait ends by itself, but somebody who goes on typing wrong passwords keeps it going, and the right one is refused meanwhile. The count is in the file, so switching off and on doesn't help: then the wait begins again. If the disk can't be written, only the memory has it. It is for each person, so nobody else has to wait, and a new password ends it.
- **A forgotten password means the vault is lost**, unless you have the recovery code. It is shown once when the account is made, to write on paper.
- The vault is the protected place that an API key could later be kept in, once the programs that run beside it are in ring 3. See [Developer platform and AI](../docs/ROADMAP-BACKGROUND.md#developer-platform-and-ai).

**What the vault needs before it can be built**

| Needs | State |
|---|---|
| The key from the password | The calculation is there (step 1) |
| A cipher that also notices changes | ChaCha20 and Poly1305 are in the SSH server. Used as one (RFC 8439), a new random number for each block |
| Random numbers good enough for a key that lasts for years | `NetRand` says when the processor has no generator (`net_rand_weak`, the MacBook). Then typing helps, as `SshcKeyMake` does it |
| A form | One large file, `C:/Users/NAME/Vault`, with its own small file system behind a drive letter: then names and sizes are hidden too. That is the same work as [encrypting a stick](ENCRYPTION.md#order), step 2, so that comes first |
| Each person's own folder | Step 6 |
| The swap of a page that is half written when the power goes | The same test as `cut_cache_vm.py` |
| A Python tool that opens it on Linux with the password | As for drives |

What it protects against: someone who sits down at the machine, starts it from a memory stick, or takes the disk out can't read the vaults. They could still change the system files, which aren't encrypted. Checking for that comes later.

## Part 3: Start-up and login

### No more terminal windows

The cause is known. CalicOS opens **two terminal windows** at every start (`StartUpTasks` in `HomeSys.HC`). The first one runs `Once.HC`, and that starts our desktop. So the terminals are always seen first.

- [x] Start the desktop directly from the system's own start-up, and don't open the two terminals (28 Dec 2026: one window, `StartUpTasks` changed by legacy/tools/remove_features.py; boot menu 2 and 3 keep the two terminals)
- [x] Show one plain screen with the CalicOS logo from the moment the kernel starts until the desktop is ready. Start-up messages go to the boot log (28 Dec 2026: `BootLogoDraw`, a simple panel for now; the real logo comes with full colour)
- [x] **If something fails, show it.** (28 Dec 2026: SHIFT held shows the messages; a desktop that can't start leaves a terminal) A key held during start-up shows all messages, and a failed start ends in a terminal instead of a blank screen
- [x] The network, SSH and boot log must start exactly as before, without needing a terminal (checked in VirtualBox, on the HP and on the MacBook)

This is a small job and doesn't need accounts or ring 3. It can be done first.

### The splash screen

Asked for by Steve on 28 December 2026. `BootLogoDraw` already covers the start-up messages, but with a plain panel.

- [ ] The two calico cats with the word CalicOS, in the middle of the screen. The picture is `branding/calicos-logo.png`. A 16-colour version is already in `src/System/Settings/Logo.HC`; use full colour where the screen has it
- [ ] **As early as possible.** The UEFI loader draws it first, before the kernel is loaded, and its own messages no longer show. The kernel draws the same picture in the same place, so nothing jumps or flashes. On an old BIOS start it appears as soon as the kernel can draw
- [ ] It stays until the desktop is completely drawn, then changes over in one step
- [ ] Holding SHIFT still shows the messages. If start-up fails, the splash goes away and the error is shown. This includes errors in the loader

### Then the login screen

1. Power on, logo, login screen: the names, a password box, a Guest button (when it is real), restart and switch off.
2. After the password: straight to the desktop.
3. Lock screen: by hand, and after a time without use.
4. The keys CalicOS reacts to everywhere (Ctrl-Alt-T opens a terminal, Ctrl-Alt-X ends a program, Ctrl-Alt-D opens the debugger) must do nothing on the login and lock screens.
5. First start on a new machine: make the Owner account.

### Claude Code must not be locked out

SSH starts before anyone logs in and keeps using its key, so Claude Code can still update and restart the HP and the MacBook. That also means the SSH key opens the whole machine without a password. It can't open a vault that is locked. A development build can log in by itself, and says so on the screen.

## Order

The [roadmap](../ROADMAP.md) decides if this list disagrees with it.

1. No more terminal windows at start-up (done)
2. Ring 3, steps 1 to 8, with multitasking
3. The standard windows and shared toolkit
4. Calico C programs in ring 3 (roadmap 11c). ELF is paused
5. Accounts, vaults and the login screen for the Owner
6. The Guest button and other users

## For Steve

Nothing about accounts is open. The answers are below.

## What Steve answered on accounts

Steve, 2 January 2027, on the questions in the roadmap. Where this differs from the text above, this counts.

- **Does a new installation ask for a first account?** *Suggestion:* once, with an equally large "Later" button. Never after an update. **Answer:** As suggested.
- **The only administrator forgets the password. May a CalicOS stick set a new one?** *Suggestion:* yes, as long as the disk isn't encrypted. Whoever has the computer and a stick can read that disk anyway. **Answer:** Yes. "Disk encryption has to be the level where you intend to not have it unlocked. Aside from that, it has to be able to act like a C64 with user accounts. So easily resetting the administrator password through the USB stick is ideal."
- **How short may a password be?** *Suggestion:* any length, with a friendly hint below 8 characters. Never empty: automatic login is there for that. **Answer:** "I would say 8 characters." *So at least 8, and a shorter one is refused. This differs from the suggestion.*
- **Do the Command Prompt start and the safe modes ask for a password?** *Suggestion:* yes, and the Calico C Shell for an administrator's. **Answer:** "Yes, user level for the command prompt and administrator level for the C shell."
- **What becomes of `C:/Home`?** *Suggestion:* it becomes the first person's folder, and moves to `C:/Users/NAME` later. **Answer:** "There should be a default user folder similar to Windows", with the default settings of the desktop and everything a user can change. "When a user account is created, a copy of the default user folder is made. ... But they're not hard links, so any changes to the default user folder don't backwards change previously deployed stuff." *So `C:/Users/Default`, copied for real each time. What is in `C:/Home` today goes to the first person, as suggested: he was told so and didn't object.*
- **The usual settings:** the HP and the MacBook log in by themselves; a guest gets no internet; the screen locks after 10 minutes, except on test computers. *Suggestion:* yes to all three. **Answer:** Yes to all three, with this: "Right now, all of the computers automatically log in just because we're in developer mode. So being in development mode bypasses everything. So we're not going to worry about that." *From the planning chat: one switch for development mode, off in every image that other people get, and a test that checks it.*
- **May an ordinary user start old programs that have full rights?** *Suggestion:* only with an administrator's password, each time. **Answer:** **They are left out of the release instead.** When he heard that 109 of Terry's examples are all that is left: "Let's exclude all of Terry's demos and examples. Stop development on them, hold them as is, free up the cycles, and don't include them in the release." *See note 70. For what a person writes: full rights only with an administrator's password, like the Calico C Shell (Q4).*
