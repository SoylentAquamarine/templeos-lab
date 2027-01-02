# Known problems

Every fault we know of, in one list. How it works is in [RECORDS.md](RECORDS.md#known-problems-how-it-works). Started on 31 December 2026 from the notes, the logs, the plans and git.

- **A number stays with its problem.** New ones get the next free number. Closed ones move to the lower table and stay there
- **How bad:** *high* means lost data, a stopped computer or a hole in the protection. *Medium* means something doesn't work, but there is a way around it. *Low* means it is ugly or slow
- **"Seen once"** means it happened and didn't come back. It isn't repaired, only quiet
- Times are Eastern, 2026. "The two computers" are the HP and the MacBook. Version names are explained in [VERSIONS.md](VERSIONS.md)

## Open

### On the computers

**1. The pointer jerks when a finger moves slowly.** Medium.
- *Seen:* 31 December, 15:09, Steve, on the MacBook's trackpad, 0.1.4
- *What happens:* slow movements jump, fast ones are good
- *What we know:* the cause isn't found. Not known either: whether the trackpad uses the new pointer curve at all, or still comes in as a plain mouse. The pointer tests in QEMU passed, so they don't notice this

**2. A USB stick can't be taken out: "In use".** Medium.
- *Seen:* 31 December, 15:09, Steve. On which computer isn't written down. It is a click on Eject beside the clock
- *What we know, from the source:* the window says "In use" for every refusal, also when the stick doesn't answer or doesn't know the command. Our own start-up log can write to the stick every 10 seconds. Which of these it was isn't known

**4. The trackpad doesn't scroll with two fingers, and tapping doesn't click.** Medium.
- *Seen:* since 27 December, on the MacBook. Pressing the pad does click
- *What we know:* the switch to touch mode has no effect on this pad (five tries, 30 December)

**5. A USB stick that stops answering froze the whole HP.** High.
- *Seen:* 28 December, on the HP, after a restart without switching off
- *What we know:* repaired in QEMU on 28 December (81ef12f) and again on 30 December with a stick that misbehaves on purpose (fdc2794). Not tried on the HP with a real bad stick, so it stays open

**6. A stick plugged in while the system runs isn't always noticed.** Low.
- *Where:* behind a USB hub, and on the MacBook. Directly on the HP it works (28 December)
- *1 January:* repaired in main for build 9, hubs too, in QEMU (c3d3f66). Not tried on the MacBook yet, so it stays open

**7. Only one USB stick is shown at a time.** Medium.
- *Seen:* 31 December, in QEMU, by the planning chat. Started from one stick, a second one doesn't appear. Two disks with the same build of CalicOS can't be told apart, and then the first is used

**108. Shutting down can leave out a disk that a program had locked.** Medium.
- *Seen:* 1 January, tests of build 9: `held` in `shutdown_vm.py` failed once in four runs with "disks written out: none"
- *Cause:* ending the program that holds a disk also marks the disk as not ready, until its next read or write. The shutdown passes over a disk with that mark, and doesn't say so
- *What it can cost:* nothing on the start-up disk: saving flushes, and the log flushes it once more at the end. On a second disk nothing comes afterwards, so its last writes may still be in the disk's own memory when the power goes
- *Repaired for build 10,* shown in QEMU. Not in build 9

**109. Disks aren't found when an Intel computer runs its disk controller in RAID mode.** High: CalicOS can't be installed there.
- *Seen:* 1 January, reading, before putting CalicOS on an HP 17-by3xxx laptop. Many laptops with Intel processors are delivered that way, often without a choice in the BIOS
- *Cause:* the driver asks for the class "AHCI" (0106). In RAID mode the same controller says 0104
- *Repaired in main (fcc845e), for build 10.* A disk that belongs to a RAID array is left alone. `raid_mode_vm.py` tests both with QEMU's controller pretending. Not tried on a real computer yet: the HP 17 laptop will be the first

**105. On old USB ports (OHCI) the keyboard can stay silent after a stick hung.** Low.
- *Seen:* 1 January, only in QEMU, with a stick that answers late on purpose: build 8 in 1 of 6 tries. The stick goes on working, the keyboard comes back with a restart. The cause isn't known
- *Since the repair of 104:* not seen in 16 tries. Single lost keys in these tests are QEMU's own, its log says so

**8. USB commands sent by a program over SSH froze the MacBook.** High, but only for developers.
- *Seen:* 29 December. Not repaired: nobody does it any more (rule in [AGENTS.md](../AGENTS.md))

**9. A connection over SSH sometimes takes several tries.** Medium.
- *Seen:* 28 and 30 December, on both computers. Not looked into yet
- *Also known:* a session that sends about 1 GB is ended by our side. Connect again
- *1 January:* several causes of this kind are repaired in main for build 9 (4bbb633, number 107): calls that nobody took kept the places busy, up to 18 s between two commands. It stays open until it has been watched on the HP and the MacBook

**10. The MacBook has no watchdog.** Medium.
- A watchdog is a timer that restarts a computer which hangs. If the MacBook stops completely, someone has to press its power button. The HP has one

### Protection

**11. What is typed at the usual command line, and some programs, can do anything.** High.
- They run in ring 0, the part of the system without walls. Everything in Start > Programs and Games runs behind walls now
- **So don't compile or run programs from people you don't trust.** The advice stays until the attack rounds have been clean for a while

**13. A program without walls that goes in circles stops the whole system.** Medium.
- *Seen:* 30 December, in the development window. Programs in ring 3 can be ended with Ctrl-Alt-C

**14. A task that ends because memory is full can leave something locked.** Medium.
- *Known since:* 31 December, 13:25, from the source. What it was using at that moment can stay blocked until the next start. Before, the whole machine stopped

**15. The network code has had no full security review.** High until it is done.
- Skipped for now (Steve, 28 December). The open points for SSH are in [SECURITY-TESTS.md](SECURITY-TESTS.md#hardening-still-to-do)

### Disks and files

**86. Deleting a folder for good can delete everything on a drive.** High.
- *Found:* 31 December, by a review. A folder from another system whose name has letters outside of ours, such as the Russian "Я", counted as "/". Two files could also get the same name
- *Until build 8:* don't delete folders with such names. The repair is written and gets a second round

**87. A power cut can lose or damage files on a USB stick, also ones that were already saved.** High.
- *Found:* 31 December, by a review. CalicOS hardly ever told the stick to finish writing: once for 841 writes
- *Measured the same evening* with a disk that loses what it wasn't told to write down: build 7 left damage on 2623 of 3237 simulated cuts on USB. With the repair for build 8: 0 of 2941
- *SATA, NVMe and IDE disks are safe in build 7:* 0 damaged in 85,179 simulated cuts. Not tested: cuts during an update, and a disk that lies about having finished
- *Until build 8:* use Eject and wait a moment before pulling a stick or switching off

**88. After some typing mistakes the next line in the ring 3 command line fails.** Low.
- *Found:* 31 December. Only that program is stopped. Repaired in 0ca99f0 for build 8, not tested yet

**110. After one failed disk flush nothing can be read any more, and a start ends in the debugger.** High. Since build 9.
- *Found:* 1 January, in VirtualBox (UEFI, SATA), once in two starts. Shown in QEMU with a control case: one failed flush during the start, and there is no desktop. Single read or write errors do no harm
- *On the MacBook too:* since 16:37 on 1 January, half an hour after its update, every read of C: failed there. Its memory shows the same chain, and a disk without any error
- *Cause:* when a disk can't confirm that data is really saved, build 9 writes nothing more to it, on purpose. But reading first wants to write out a changed block of the file table, so it fails too. And the start saves its settings without a safety net
- *Why a good disk "failed", very likely:* the lower half of the MacBook's clock counter (HPET) overflows every 171.799 seconds. The error came at the tenth time, to the millisecond. If the clock is read at just that moment, it can be wrong by 171.8 seconds, and our wait for the disk took one wrong value for the end of its 30 seconds. A wrong value hasn't been caught yet. VirtualBox's error, 12 seconds after the start, doesn't fit this and is still open
- *On build 9:* a restart makes the disk usable again. What was being written at that moment may be missing
- *Repaired for build 10,* shown in QEMU. It closes when VirtualBox, the HP and the MacBook have run it

**111. A program behind walls (ring 3) could stop the system, or have code run with full rights.** High. In build 9, older ones not checked.
- *Seen:* 1 January, 16:45, on the HP: it restarted while a random test program was compiled for ring 3. One line is enough, in QEMU too
- *Cause of the stop:* when a value's line ended exactly where its text ended, the compiler went back into a text it had already freed, and freed it a second time
- *Found while looking:* the compiler read a program's typed line and its saved settings as a document. Commands in such a text ran in the kernel, outside the walls. The same went for Ctrl-T on a file that a program had written, and a module with very many names wrote past a table
- *And the last one:* three warnings of the compiler printed a source's file name as it was. A command in the name ran in the kernel while the program was compiled. Now nothing in a warning or an error can be a command with a call, and a command that begins there stays untrusted
- *Why the HP restarted:* our test worker restarts a computer when the system faults during a job
- *Repaired for build 10.* A program's text is plain text everywhere in the compiler, and a file ends as if its last line had an Enter. `ring3_lines_vm.py` and `ring3_vm.py` pass; the version before fails on exactly these lines. It closes when the HP and the MacBook have run it. Until then: no programs from others on build 9

**112. Two errors in a row at the start switch off the flush command of a USB disk.** Medium. Older than build 9.
- *Seen:* 1 January, in QEMU, in the test for disk errors. While a USB disk is mounted, CalicOS asks it whether it can write out its cache. After one error it asks again. After a second one it never asks until the next start, and calls files saved all the same. Meant for sticks that answer nonsense
- *So:* what was saved can still be in the stick's cache when it is pulled out. Only the log says it
- *Plan:* tell "I don't know this command" from a real error. Right after the repair of 110

**90. Eleven old folders on the HP and the MacBook have a wrong entry for the folder above.** Low.
- *Found:* 31 December, by the file check. Folders in the main folder say "cluster 2" where the standard wants 0. CalicOS reads both. Folders made since 30 December (3b3b73a) are right. Another system might complain. No file is lost or damaged. 1 January: the MacBook has the same eleven. A repair for them is written (branch claude/dotdot), not tested yet. Until then the hardware test's storage part says "fail" on both
- *Repair:* `DirUpFix` is in main for build 10, and passed its test in QEMU. It runs on both computers once build 10 is on them

**91. No sound on the MacBook.** Medium.
- *Seen:* 31 December, build 7, by the hardware test: the driver is loaded, but the card plays nothing
- *Cause, found the same evening:* the sound card read its list from memory before the processor's newest writes had arrived there, stopped with a read error and stayed off. NVIDIA's cards have switches for this, and they were off. The switches for the amplifiers were missing too
- *Repaired for build 8* (5007925). Tried on the MacBook until its next restart: the card plays and the error is gone. Nobody has listened yet. Maybe only some of its speakers play

**92. Writing files is slow on both computers.** Low.
- *Measured:* 31 December, build 7, one file of 64 MB. HP: written at 17 MB/s, read at 32. MacBook: written at 5 MB/s, read at 83. Deleting a table of 20,000 rows in SQLite takes 14 s on the MacBook. The disks can do much more. *Probably:* SATA disks are told to write everything out for good after nearly every single write (seen in QEMU: 1601 times for 1620 writes). Fewer would be faster, but the order protects files in a power cut, so it needs the power cut tests. Being looked into. The HP's NVMe disk goes another way: not explained yet

**16. A power cut can still cost space, and on some disks more.** Medium.
- *Measured in QEMU:* files stay whole, but space can be lost that belongs to no file. It happened in 27 of 100 stopped machines (31 December)
- USB sticks are never told to empty their own memory, because some sticks hang when asked. So a file that was just saved may be missing after a power cut

**17. Not repaired in the storage check.** Medium.
- Files that are open while their drive changes or another task deletes them; writing into a damaged chain of blocks; long names with letters beyond the English ones

**18. Saving is slow.** Low.
- *Measured:* 4 MB took 11 seconds on a SATA disk in QEMU (30 December). Before that day it was more than 22. Making 3,000 small files takes more than a minute

**19. The "Zeroing" bar stays on the screen when formatting fails.** Low.
- *Seen:* 30 December, in QEMU

**20. At most four SATA disks and CD drives together.** Low.
- Also: a disc image that can't be opened keeps its place in the list of 26 drives until the next start

**118. If `C:/StartOS.HC.Z` is damaged, neither of the two systems starts.** High, but rare. All builds.
- *Seen:* 1 January, in QEMU, with the file damaged on purpose. The screen names it since build 12
- *Cause:* both systems use the same file in the root of C. An update never changes it: the updater refuses such a version, so an update can't cause this
- *What helps then:* starting from a stick
- *With other files the start can't do without:* five tried in a new system. Each time the old one came back after switching off and on, which is what a computer without a watchdog needs

**113. Of two NVMe disks that are copies of each other, C can be the wrong one.** High, but rare.
- *Seen:* 1 January 2027, Codex's review of the loader, and reading. Not tried
- *What happens:* CalicOS uses only the first NVMe disk it finds. Is the second one a copy of it, made block by block, and the computer starts from that one, then C is the first. What is saved goes to the wrong disk
- *Way around:* only one of the two in the computer when CalicOS starts. Copies on two SATA disks, or one SATA and one NVMe disk, are told apart when the computer's firmware says where the disk is. If it doesn't, the first copy is C

### Memory and programs

**95. The compiler: the result of an assignment to a small variable, used at once, can be wrong, and it can overwrite memory.** High: any program can meet it. Inherited from TempleOS.
- *Found:* 1 January by the program session: `I64 T() {Bool reg a=TRUE,noreg b=TRUE; a=b=FALSE; return a*10+b;}` gives 579871414681600 and not 0
- *What is wrong (each shown in QEMU with the compiler of today's main):*
  - `a=b=FALSE;` with `b` in memory and `a` in a register: `a` gets the seven bytes behind `b` too
  - `a=(s.flag+=1);` and the same with `-=`, `*=`, `<<=` and others: the result is written back as 8 bytes, so up to seven bytes behind `flag` are overwritten
  - `f=b=3;` with an F64 `f`: `b` gets the bits of 3.0
- *Cause:* `OptPass4.HC` hands the result on through the variable's own place, with the type of its address (8 bytes) and not of its value
- *Also found:* `a=(*p|=1)` and `a=(g^=1)` give any value; `i=k+p[i]` reads the wrong element when `i` is in a register
- *Repaired* in main since 1 January, 05:50, for build 9. 7349 checks pass (`tools/tests/codegen/assign.py`), about 2000 of them fail with the compiler before; the usual 19 test programs pass on a full build. Not on the computers yet, so it stays open
- *Until build 9:* two statements, `b=FALSE; a=FALSE;`

**96. The compiler: a small variable compared with a constant that doesn't fit into it is answered wrongly.** Medium, for programmers. Inherited from TempleOS.
- *Found:* 1 January, in the tests for 95. `U8 b=1;`, then `if (b<256)` is false and `if (b==257)` is true, when `b` is in memory. Also for members and through pointers, for signed and unsigned types of 8 and 16 bits. In a register it is right
- *Cause:* `ICCmpAndBranch` in `BackB.HC` compares in the variable's own size and cuts the constant off
- *Repaired* in main since 1 January for build 9: the short form only for a constant that fits, otherwise the variable is extended first. 2434 tests (`tools/tests/codegen/constants.py`). In the whole system two functions changed, `DocRecalc` and `DocRecalcXY`, whose 16-bit margins were compared with a 32-bit default; they say 0 now, which is what was stored. Not on the computers yet
- *Until build 9:* keep the value in an I64, or compare with a constant that fits (`b<=255`)

**97. FAT: a file can't be saved when a longer name beside it begins with the same eight letters.** High: a save fails, and says so. No file is overwritten or lost.
- *Found:* 1 January, by the ring 3 tests. With `35D0BA28_L.PRJ` in a folder, `35D0BA28.PRJ` couldn't be made: "Short name already in use". The same with `My File.TXT` and then `MYFILE.TXT`, with folders, when moving, and with a file called like the drive itself
- *Cause:* each long name has a short one too, and ours was simply its first eight letters. Windows always puts a number in it (`35D0BA~1.PRJ`). Since 29 December (810cc15), so both computers have it
- *Repaired* for build 9: the number is always there, and is found in one pass through the folder. On disks that have such names already, the new file is written with a long name as well. There, Windows or Linux could still open the older file under the newer one's name. Test: `storage_vm.py short`
- *Left:* a file whose name begins or ends with a space is saved, but listed under its short name, because such a name isn't accepted from a disk. Older than this repair, rare (Codex, reading)
- *Until build 9:* save under another name

**21. A large request for memory takes up to twice as much as it asks for.** Low.
- *Known since:* 30 December. It is rounded up to the next power of two, as in TempleOS. Programs in ring 3 get it in parts of 16 MB since build 5, so there it matters less

**22. SQLite's limits.** Medium.
- In QEMU, reading is 2 to 4 times slower than the original on the same PC, large changes 2 to 8 times (up to 180 times before 31 December, evening). Programs in ring 3 can't use it yet; a design is in `docs/sqlite/RING3.md`. A large delete on a full disk needs room for its journal
- The wait of up to 1 second comes from the disk driver, not from SQLite: while one disk command runs (`AhciCmdTry`), no other task gets the processor. Seen when the PC's disk was busy; with a quick disk it doesn't show
- FAT has no journal of its own, so numbers 16 and 17 count for databases too

**23. `&&` and `||` run both sides outside of conditions.** Medium, for programmers.
- `return p && p->x;` reads `p->x` even when `p` is empty. As in TempleOS. Changing it could change old programs

**141. The compiler: `x=!f` with an F64 is always 0.** High: wrong results without a word. Inherited from TempleOS.
- *Found:* 2 January, by random expressions, and then shown with the compiler of build 14 too
- *What was wrong:* `x=!f;`, `return !f;` and `x=!(f<g);` gave 0, always. `~(f<g)` gave 0x8000000000000000. In `if`, `while` and `for` it was right, so it didn't show
- *Also:* -0.0 counted as true in `if (f)`, `while (f)` and for `!`, `&&`, `||` and `^^`. `0.0*-1.5` is -0.0
- *Cause:* the result kept the type F64, so the whole number 1 was read as a tiny F64. For -0.0 only the bits were looked at
- *Repaired* with Calico C 0.16 (branch claude/ccjump). Tests: `CcF64.HC` and `CcZero.HC` in `ccfix_vm.py`

**142. The compiler: a jump to a wrong place in functions of an unlucky length.** High: the program crashes or hangs. Inherited from TempleOS.
- *Found:* 2 January, by random expressions. `for (i=0;i<2;i++) x=x*3+ToI64((0.0+(0<=c<1))*F(1));` ended with an invalid opcode
- *Cause:* a jump that reaches 127 bytes was chosen in an early pass and never checked again. Code with an F64 can grow back a little in a later pass. The jump then went backwards into other code
- *Repaired* with Calico C 0.16 (branch claude/ccjump): the passes go on until nothing moves, and the compiler stops with an error before it writes such a jump. Test: `CcJump.HC`, loops and conditions of 96 lengths each

**143. The compiler: 0.0 and -0.0 were not equal.** Low, for programmers. Inherited from TempleOS.
- *Found:* 2 January, in the tests for 141
- *What was wrong:* `f==g` and `f!=g` compared the bits. `f<0.0` was true for -0.0, and `f>=0.0` false: only the sign was looked at
- *Repaired* with Calico C 0.16 (branch claude/ccjump). Test: `CcZero.HC`, every comparison as a value and in an `if`
- *Open:* `(!p)+1` with a pointer `p` counts in steps of what `p` points to: 9 and not 2

**145. The compiler: a `goto` into an `asm` block is refused in a file made with `Cmp`.** Low, for programmers. Inherited from TempleOS, not repaired.
- *Found:* 2 January, by Codex's review of claude/ccjump, and confirmed with the compiler of build 15
- *What happens:* `goto L; asm {L: NOP}` in a function ends with "Undefined goto label". In a program that is included it works
- *Cause:* in such a file the block is compiled with a list of its own, and the label stays there

**146. The compiler: comparing with NaN gives different answers.** Low, for programmers. Inherited from TempleOS, not repaired.
- *Found:* 2 January, by Codex's review. That `nan<1.0` is true was known from SQLite, which finds NaN by its bits
- *What happens:* as a value `nan<1.0`, `1.0<nan`, `nan>1.0` are 1 and `nan<=1.0`, `nan>=1.0` are 0. In an `if`, `nan>1.0` and `nan>=1.0` are true and the others false. `nan==nan` is true. Since 0.16 `nan<0.0` is 1 as well: until then only the sign was looked at
- *Until then:* ask for NaN by its bits, never by comparing

**147. The compiler: `~f` with an F64 gives a useless number.** Low, for programmers. Inherited from TempleOS, not repaired.
- *Found:* 2 January, by Codex's review
- *What happens:* `I64 i=~f;` turns the bits of `f` around and then reads them as an F64: 0x8000000000000000 for 0.0, and 0 for 5.0. It isn't decided what it should mean
- *Until then:* write `~f(I64)` for the bits, or `~ToI64(f)` for the number

**148. The compiler: `asm` in a function, `goto` into it and its size.** Medium, for programmers. Inherited from TempleOS.
- *Found:* 2 January, by Codex's review of claude/ccjump
- *What was wrong:* a `goto` to a label inside the block was removed when nothing stood between them, and the block ran from its start. With two labels in a block a `goto` could end at the other one. The size of a block went into 16 bits: 40000 bytes ended with "out of memory", 65536 bytes were written behind the buffer and the machine stood still
- *Repaired* with Calico C 0.16 (branch claude/ccjump): the `goto` stays, and more than 32767 bytes are refused. Test: `CcGoAsm.HC`

**24. An address as a default argument crashes in compiled files.** Low, for programmers.
- *Found:* 30 December. No repair found in git

**25. Desktop panels don't behave like windows.** Low.
- CalicOS Tools and the Personal Menu can't be moved or resized, and on a small screen they can lie over a taskbar at the right

**78. Computers with about 500 GB of memory or more lose the walls around programs.** Low.
- *Found:* 31 December, by Codex, reading. Programs in ring 3 don't start there. We have no such computer. Not repaired on purpose

**79. Joining freed memory stops everything for a moment.** Low.
- *Measured:* 31 December, in QEMU: 21 to 27 milliseconds for 60,000 pieces. It happens only when a request would fail otherwise

**80. The start-up text says 0.1.0.** Low.
- One line behind the start-up picture. Its file is shared by both systems of a computer, so an update can't change it yet

**125. On some computers all memory above 4 GB stays unused.** High.
- *Seen:* 2 January, HP 17 laptop, its first start: 1.7 of 7.6 GB in use. Its firmware describes the memory in 299 small pieces, and our loader had room for 256. The large piece came last
- *Repaired for build 15:* the pieces are joined while they are read. 2 January, 04:58, on the laptop: 17 ranges, 7880 MB in use. All loader tests passed, and the new one fails with the old loader (43 pieces lost, as on the laptop)
- *Open:* computers that have CalicOS already get the new loader only by a new installation or by hand; the updater doesn't replace it

**149. Sound on an ES1370 card repeats a short piece when the computer is overloaded.** Low.
- *Found:* 2 January, `stream_vm.py --load 4` in QEMU, on two computers: 4096 frames (93 ms) came again, once or twice in 200,000. Without the load every frame is right, and other runs with the load passed too
- *Not new:* the driver is the same file as in build 16
- *Planned:* the sound is refilled from the timer (branch claude/sound-load2, half done)

**150. A clock that is read in two halves (HPET) gave one wrong time in 2.9 million reads.** Low. Cause not known.
- *Found:* 2 January, 16:03, a random run of `clock_vm.py` with build 17 in QEMU on the ThinkStation, part "halves", which makes such a clock up. All other parts passed
- *Not ruled out:* that the host held the test's processor at a moment the test doesn't count. Seen once. To do: run that part alone many times, when the clock's turn comes

**140. Without a usable picture from UEFI, number 4 of the start menu starts the Command Prompt instead of the Calico C Shell.** Low.
- *Course:* the loader can only hand over the choice together with the picture
- *Found:* 2 January, a review by Codex. Read in the source, not seen on a computer
- *State:* open

### Seen once

**26. Attack round 30 stopped answering.** 31 December, 15:01, in QEMU, on the build just before build 5 (8e05aad, read from the time of the file).
- *What happened:* after six of ten groups of broken lines the test got no more answers
- *What we know:* the test had pressed Ctrl-Alt-C three times. Its last picture shows the system alive, with a working prompt. So the key probably ended the test program itself. That is a guess from the picture
- Round 30 was repeated on build 6 and passed. The cause stays unknown

**27. Attack round 6 stopped the machine.** 31 December, 11:20, in QEMU, 0.1.1, while memory was filled on purpose. It passed when repeated.
- *Probably* a background task that got no memory. Two were repaired: the start-up log (2f19c99) and the network's note (b28e6ba). Which one it was isn't proven

**28. The HP froze in the middle of an update.** 30 December, 16:52, with the version of 28 December.
- *Probably* too little memory: a few MB were free. Not proven. The HP uses all its memory now, and updates go another way

**29. The HP couldn't reach the update server.** 31 December, before 11:45. The next tries went through. Seen again at 16:11: the script waited one second for the server, which wasn't ready on a busy computer. Repaired (a6f92b8). Probably the same cause

**30. The stick was missing from the HP's start list.** 30 December, 02:16. It took several tries. Cause unknown

**31. The MacBook started anew at about 13:16 on 31 December.** Seen in the memory log only. No note says why. Steve was using it at that time, so it may have been on purpose

**32. A start in QEMU waited for a key before our loader ran.** 30 December, 1 of 15 starts. It looks like QEMU's own firmware

**33. Builds stopped at "Uncompressing Dictionary".** 30 December, about seven times.
- *Probably* a slow disk under the test machine, or QEMU missing that a disk read had finished. The build no longer forces each write out (94cea97). Not proven

**94. On some AMD machines no ring 3 program starts.** Medium.
- *Seen:* 31 December, QEMU without KVM under AMD's name (`-cpu max`, `qemu64`, `EPYC`, `Opteron_G5`). The start log says "Ring 3: the kernel uses top-level entry 1 or 511"
- *Cause:* their memory map has a reserved range that ends at 1 TB. CalicOS takes the end of the last range as the end of memory and maps all of it, also the part ring 3 needs. With the end corrected by a debugger, all steps pass
- *Not hit:* the HP, whose map ends at 9.5 GB
- *Repaired in main (1be9054), for build 9:* reserved ranges no longer count for the end of memory, never below 4 GB. New test `tools/tests/amd_vm.py`: under emulation with the names max, qemu64, EPYC and Opteron_G5 a ring 3 program runs to its end; build 8 fails it. Not on the HP or the MacBook yet: it is start-up code, so the HP gets it first, with the watchdog

## Not tested

| No. | What | Known since |
|---|---|---|
| 35 | On both computers with today's version: mouse and keyboard by hand on the HP, sound, games, three restarts in a row, the storage test | 31 Dec |
| 36 | Whether sound plays on the HP. On the MacBook it does (Steve, 1 January) | 28 Dec |
| 37 | A program in ring 3 with more than 256 MB, on a real computer | 31 Dec |
| 38 | The start-up loader that knows the folder `Boot`, on a real computer. In QEMU its 32 cases pass | 31 Dec |
| 39 | The battery icon on the MacBook, and a card in its card reader | 30 Dec |
| 40 | Real game controllers, real Atari disks, a real DVD | 30 Dec |
| 41 | The free mouse pointer in VMware itself, and CalicOS in VMware at all | 30 Dec |
| 42 | A disk that stops answering altogether | 30 Dec |
| 43 | Cutting the power in the middle of a whole update | 30 Dec |
| 44 | The new windows with several themes, the taskbar at the top or the sides, and several USB drives | 31 Dec |
| 45 | SQLite on the MacBook, with a power cut on a real disk, on USB and on NVMe | 31 Dec |
| 46 | How CalicOS holds out over many days. The longest noted run is 17 hours (HP, older version) | 31 Dec |

## Closed

**89. A program that runs behind walls (ring 3) could freeze or restart the HP.** Closed in build 8.
- *Seen:* 31 December, build 7, twice. At 17:42 with a program of 384 MB: the HP restarted by itself. At 19:07 with one of 4 MB: it froze, and the watchdog restarted it. No files were damaged
- *What we know:* it isn't the memory. 400 MB above 2 GB were written and read in steps of 16 MB without a mistake. The second time nothing was written down after the start of the program, so it happens while it starts. After the first crash the HP's reset record showed an error from the hardware that links processor and memory
- *Why it wasn't seen before:* the first ring 3 prototype passed on the HP on 28 December. Today's ring 3 was tested in QEMU and VirtualBox only, both on an Intel processor. The HP has one from AMD
- *Cause, proven on the HP at 20:38:* after a system call, AMD processors take two protection bits of the stack's selector from a setting of ours, and ours left them out (Intel fills them in itself). The next interrupt or CLI in the program then faults in the kernel. Nine steps without that moment passed on the HP; the tenth, a CLI after a system call, restarted it, as predicted
- *Repair:* one number in `Kernel/Ring3.HC` (25f971c), in build 8
- *Closed 31 December, 22:36,* on the HP with build 8: all twelve steps passed, also the one that restarted it on build 7; ring 3 programs with 4, 64 and 384 MB ended normally; the memory part of the hardware test passed

*Repaired in* names the commit and the first version that has it. Each commit was looked up in git. *Seen on the computer* says so when more than QEMU has shown it. "No test" means nothing would notice if it came back.

| No. | What was wrong | Seen | Repaired in | What would notice it now |
|---|---|---|---|---|
| 47 | An error inside error handling called itself without end and stopped the machine | 31 Dec, attack rounds 3, 5, 6, 12 | dc03483, 0.1.1 | `ccfix_vm.py` (`CcCatch.HC`), `shell_fuzz.py` |
| 48 | A handled second error made the first one go on in the wrong place. As old as TempleOS | 31 Dec, Codex, reading | 9cae4ae, 197ca47, be4332c, e2b8153, 0.1.2 | `ccfix_vm.py` |
| 49 | A small request for memory took a whole large block, so memory ran out early | 31 Dec | cdf070e, 0.1.1 | `mem_vm.py` |
| 50 | One program that took all memory stopped the system | 31 Dec | 90410ad, 0.1.1; aef5320, 0.1.3 | `shell_fuzz.py`, its last two checks |
| 51 | The network's note stopped the machine when memory was full | 31 Dec, attack round 18 | b28e6ba, 0.1.2 | `shell_fuzz.py`, by chance only |
| 52 | Short of memory, the screen stood still for 3 seconds and a window disappeared for good | 31 Dec, attack round 25 | 8698c82, 0.1.4 | `shell_fuzz.py`, seed 25 |
| 53 | Freed memory was never joined, so large requests failed while much was free | 31 Dec | 8e05aad, 75f9f7a, build 5 | `mem_vm.py` |
| 54 | Only 512 MB of memory was used; on the HP about 150 | 30 Dec, HP | cc40ef5, 0.1.0; 2382c3e, 0.1.1; eef43c4, build 5. Seen on both computers | `mem_vm.py` |
| 55 | Addresses for devices could cover real memory | 31 Dec, Codex, reading | 054883c, build 5 | `mem_vm.py` |
| 56 | Esc in a list took the marked line instead of nothing | 31 Dec | 11ebcee, build 5 | No test |
| 57 | Esc at "Delete for good?" deleted the file | 30 Dec, a test's picture | 5aeb052, 0.1.0 | No test: `bin_vm.py` tests the bin, not this key |
| 58 | The MacBook's pointer didn't move at all | 30 Dec, Steve | c72ca5c, 0.1.0. Seen on the MacBook, 20:28 | No test: QEMU has no such trackpad |
| 59 | Start > System > Memory crashed the HP: a new kernel ran with old files from a second USB disk | 30 Dec, Steve | 0159a7c, 0.1.0. Opened on the HP, 30 Dec | `smoke.py` (`memrep`, `cdrv-size`); the two-disk case was tried by hand |
| 60 | A USB 3 stick the system started from counted as pulled out | 30 Dec | b63788f, 0.1.0 | `smoke.py` (`usb3-c-d`) |
| 61 | One failed command, and a SATA or NVMe disk was gone until the next start | 30 Dec | 090477a (SATA), 9840bc6 (NVMe), 0.1.0 | No test in the usual set; tried with a faulty disk in QEMU |
| 62 | USB sticks: wrong data reported as good, programs that ended without a word | 30 Dec, Codex | b35b41c, 684d601, 0.1.0 | `usb_fault_stick.py` |
| 63 | A copy that was cut off left an empty or broken file | 30 Dec | a66b53e, 197608e, 0.1.0 | `storage_vm.py` |
| 64 | A power cut could leave folders without a start, or links to free space | 30 Dec | 3b3b73a, 0.1.0 | `power_cut.py` |
| 65 | Every saved file had up to 511 bytes of other memory behind its end | 30 Dec, Codex | f1865c2, 0.1.0 | `last_block_vm.py` |
| 66 | Opening a document could run code from it | 31 Dec | 6b3ebe7, 32a8f5d, 0.1.0 | `doc_vm.py` |
| 67 | A source could read private files, or run code while it was compiled for ring 3 | 31 Dec | 69ab68e, 2a2bdd0, 0.1.0 | `ring3_vm.py`, `shell_vm.py` |
| 68 | An error message could run code from the source it was about | 31 Dec | 2875b34, 0.1.0 | `shell_vm.py`, `shell_fuzz.py` |
| 69 | Very deep nesting and impossible sizes made the compiler overwrite memory or hang | 31 Dec | dabd6d7, a3ecd48, 1ea4b47, 0.1.0 | `shell_fuzz.py` |
| 70 | The installer erased too little, could take the wrong disk, and said "Installed" when files had failed | 30 Dec, Codex | 75f351c, 602fb0b, 0.1.0 | `efi_m7.py` installs; two disks and bad blocks were tried by hand |
| 71 | The installer didn't compile at all | 30 Dec | fd2be2c, 0.1.0 | `efi_m7.py` |
| 72 | A line break in a window's title froze the whole screen | 30 Dec | 94cea97, 0.1.0 | `smoke.py` (`window-title`) |
| 73 | A part of the start-up that didn't compile was silently missing | 30 Dec | ed71cdf, 0.1.0 | `smoke.py` (`start-up-parts`) |
| 74 | The updater would have deleted the MacBook's start-up file, and refused the HP | 31 Dec, looking first | 5d4c50d, ae37a93, 0.1.0. Both computers updated since | No test: `update_vm.py` has neither case |
| 75 | X-Caliber sometimes didn't close | 31 Dec | 057050b, 0.1.0 | `ring3_games_vm.py` |
| 76 | The HP's window manager froze after 300 seconds; it looked like a dead mouse | 28 Dec, HP | 030a3d1, 0.1.0. Mouse seen working, 30 Dec 17:54 | No test: QEMU's timer is another kind |
| 77 | Compiler: wrong numbers in the last digits, wrong code with a pointer in R12 or R13, wrong rounding of negative divisions | 30 Dec | Calico C 0.6, 0.9 (c5d3891, d527fe7), 0.12 (ef58b20), 0.1.0 | `ccfix_vm.py` |
| 81 | One line in a ring 3 program stopped the whole system: "to the power of" in a constant called an address from the program's side | 31 Dec, attack round 43 | db1b5cb, build 7 | `shell_fuzz.py --constants`, 1,474 lines |
| 82 | "Safe to remove" also after some errors of the stick | 31 Dec, Codex, reading | e85d681, build 7 | No test for each kind of error yet |
| 83 | A stick without a flush command couldn't be ejected: "In use" | 31 Dec, Steve | ce4767a, build 7. Whether it was this at Steve's isn't known | Tried in QEMU by hand |
| 84 | Freed memory: a program ended at the wrong instant could free it twice; a request that failed halfway kept its part | 31 Dec, Codex, reading | d4b882d, build 7 | `mem_vm.py` tests the second |
| 85 | What people typed was copied from open windows into the start-up log | 31 Dec, while designing the logs | d4b882d, build 7. Two rarer ways at the very start are still open | No test yet, comes with logging |
| 3 | About and the start-up said 0.1.0 | 31 Dec, Steve | ce4767a, build 7. One line stays, see 80 | `test_version.py` |
| 98 | A full build said "done" although the system's side of ring 3 didn't compile | 1 Jan, by the ring 3 job | 318232f, for build 9. Only the build changed | `tools/build.sh`, step 5: the log of the finished disk's first start |
| 93 | A system that runs from a USB disk was sluggish and could lose typed keys | 31 Dec, VirtualBox, build 8 | 2482662, for build 9. VirtualBox passed twice, 17 of 17 checks. No real stick tried yet | `vbox_vm.py` (`uefi-usb`), `cut_cache_vm.py` |
| 99 | A text that is no menu ended a ring 3 program without a word | 1 Jan, random system calls | dae687e, for build 9 | `calls_fuzz_vm.py` |
| 100 | The compiler gave wrong results without a word: one bit set outside a small variable changed its neighbour, `x%=8` with a negative `x`, `a+(b<<0)`, F64 results used at once, and more. All from TempleOS. Nothing in CalicOS itself was hit | 1 Jan, a review, and random programs | 47ecc79, for build 9 (Calico C 0.15) | `codegen/bits.py`, `codegen/host.py` |
| 101 | Eight ways to freeze or restart the whole system, or to lose disk space: Ctrl-Alt-C or Ctrl-Alt-X at a bad moment (reading from a disk, saving, an open menu, while ended tasks are cleared away), a program that ends while its job still runs or while it filters keys, and starting a program without enough memory | 1 Jan, a review of the kernel | 9746615, for build 9. Three smaller findings are left | `kern_vm.py` |
| 102 | The name of a file or folder could run a command with full rights when it was only listed, for instance from someone else's stick. So could an address link in a document that was clicked | 1 Jan, while planning the rest of ring 3 | 4231ff6, for build 9. An address link with a sum, such as `AD:&Fun+8`, no longer works | `doc_vm.py`, part `names` |
| 103 | Safe mode (3 in the start-up menu) stopped without a drive when CalicOS was copied to the disk as an image. On BIOS starts the menu could be gone in under a second, and with UEFI safe mode used all processors | 1 Jan, tests of the new command line. All three are in 0.1.4 | bf2f81e, for build 9. A computer that starts with BIOS gets the first two repairs only with a new installation: the updater doesn't renew drive D or the menu | `safe_vm.py` |
| 104 | A stick that was pulled out kept its letter on some ports, and what was meant for it could be written to the next stick with that letter. Ending a program in the middle of a transfer stopped all USB disks | 31 Dec and 1 Jan, two reviews | c3d3f66, for build 9. All four kinds of USB port and hubs, in QEMU and VirtualBox. No real stick tried yet | `usb_watch_vm.py`, `usb_plug_vm.py`, `usb_fault_stick.py` |
| 106 | When a disk failed to write down what it had in its memory, it was asked again and the second answer was believed, so a lost write could go unnoticed. The whole system stood still while a slow disk worked | 1 Jan, a review of saving | 2a62d6b, for build 9. SCSI and virtio still wait without letting others run. Burning discs still ignores errors | `storage_vm.py`, parts `retry`, `slow`, `grow` |
| 107 | The network, eight faults: an address that another computer has was used all the same, the address was lost when its own server was gone, connections stayed for ever when a program or the other computer had ended, strangers could keep others out of SSH, and typed text was lost while much was being sent | 1 Jan, a review of the network | 4bbb633, for build 9. Who doesn't log in within 2 minutes is sent away, and a computer that vanished is given up after 5 minutes | `net_vm.py` |
| 114 | Between processors: a task could sleep beside a waiting message, the list of a task's children could break, and one message could keep a processor from taking jobs. Asking for a negative amount of memory could stop the system, and an error in a function with its own larger stack lost that memory | 1 Jan, a review of the kernel | a8efe7db, for build 12. The list for recording macros still has no lock | `kern_vm.py` |
| 115 | Eight more in the same places: a key or Ctrl-Alt-C slept through, a pop-up that stopped the system when its parent had a job waiting, a program that waited for ever for one that had ended, a child left without its parent, text and keys lost at an input filter that was ending, and a crash record not found when the firmware's list of memory had changed a little | 1 Jan, Codex, reading; shown by tests on build 11 | 18bc7b69, for build 12 | `kern_vm.py`, parts `longwait`, `longbreak`, `popjob`, `servant`, `orphans`, `lasttext`, `newfilter`, `crashplace` |
| 116 | A good IDE or USB disk was given up after one odd value of the clock. A stick that never confirms that it has stored something could not be written at all | 1 Jan, a review of the disk waits | cb5c1306, for build 12. No real stick tried yet | `storage_vm.py`, parts `flush`, `flush2`, `ide`, `usb`; `disk_error_vm.py`; `shutdown_vm.py` |
| 117 | Unsaved text in a development tab could be lost at "Shut down anyway" when the disk was very slow: all tabs together had 1.5 seconds to put it aside | 1 Jan, a test on a busy computer | 4d4f2716, for build 12. Still lost if a tab needs more than 15 seconds; the log says so then | `shutdown_vm.py`, part `slowtabs` |
| 119 | A background task without a `try` that read a damaged packed file, or met a disk error, stopped the whole computer with the debugger | 1 Jan, a task written for this test | 3eb9fd56, for build 14. Only the task ends now, and `Crashes.log` says so. The rule is in [LOGGING.md](LOGGING.md#an-exception-that-nobody-catches) | `kern_vm.py`, parts `uncaught`, `uncaughtbad`, `uncaughtdoc`, `uncaughtlock`, `diskerr` |
| 120 | The system could stop for lack of memory when many short tasks ended on the other processors, as with thousands of texts sent to one window. Their memory was only given back when a new job came there, and then the whole system stopped, where only one task should have ended. All builds before 13 | 2 Jan, `kern_vm.py`, part `texts`; then 6 of 6 longer runs | 9f66b7fc and 8de9a599, for build 13. Two runs with about 290,000 texts each passed | `kern_vm.py`, parts `dyingap`, `nospawn`, `notext`, `shortmem` |
| 121 | A program that was ended while it made, deleted, renamed or moved a file or folder could leave space that nobody can use, or two names for the same file on FAT. Shutting down with "Shut down anyway" did it too, all only on a slow disk or by bad luck | 2 Jan, a test that ends the program after each single transfer | 5f524807, for build 13. Still cut: a single operation that needs more than 5 seconds. Tried with SATA in QEMU |
| 122 | Who sent a text, a message or a job to a task that ended at that moment could wait for ever, for a lock in memory that was already given away | 2 Jan, by reading; never seen to happen | 3cd8ca0d, for build 13 | `kern_vm.py`, part `gone` |
| 123 | A program that was ended while it had a file open for writing left room on the disk that nobody could use. Still so: a file that was given its size when it was opened keeps it, with zeros where nothing was written. See [SHUTDOWN.md](SHUTDOWN.md#what-is-not-covered) | 2 Jan, a test that ends the program after each transfer | fe72d9ac | `dir_cut_vm.py`, parts `fat` and `red` (`opennew`, `openmore`, `openroom`); `kern_vm.py`, part `openfile` |
| 124 | The check of a disk found two names for the same clusters on FAT, but could not repair them. Deleting one of the two then destroyed what was behind the other | 2 Jan, a test that makes such names on purpose | 622f9f4c, for build 13. Not tried on a large drive or with little memory | `dir_cut_vm.py`, parts `two-fix`, `two-part` |
| 12 | A click on a macro or link in a document from elsewhere ran it with full rights, and a damaged or hostile document could reach into memory | 31 Dec, and 2 Jan, a review of every way in which a document starts something | For build 15. Such a click runs behind walls now, or asks first with the whole text. [How](PROTECTION.md#documents-that-start-something). Not tried on a real computer yet | `macros_vm.py`, `doc_vm.py` |
| 129 | A damaged or hostile picture or song in a document could stop the whole screen | 2 Jan, a look at every kind of picture and song | For build 15. A picture is checked whole before it is drawn or edited. One that is damaged, or would take too long, shows a small sign and stays in the document. A song always waits between its notes. Not tried on a real computer yet | `pictures_vm.py` |
| 133 | Text that a program behind walls printed went the way of typed keys. A line end or a space could press the link or button under the cursor, with full rights. An entry of such a program's menu could do that too, and could start the system's keys. From TempleOS: printed text was always typed text | 2 Jan, random calls, then a review | For build 15. Printed text presses nothing, and a program's menu entries reach only that program. Not tried on a real computer yet | `press_vm.py`, `esc_vm.py` |
| 134 | A mark at a menu entry without a name was written behind the menu, into memory of something else, and the computer could stop much later. From TempleOS | 2 Jan, random calls: 5 of 6 runs stopped | For build 15. 6 of 6 pass | `ring3_vm.py` (Window.HC), `calls_fuzz_vm.py` |
| 135 | Without the desktop (safe mode), any question in a window restarted the computer or stopped it in the debugger. Since the test worker came in | 2 Jan, tests of the Command Prompt | For build 15. Ten kinds of question in eight kinds of start | `popup_vm.py` |
| 136 | A disk that the firmware had left asleep was woken and could come before the disk of the start: on a computer started by BIOS it could become C, and with four of them the system's own disk wasn't used at all. Since the waking came in, on a branch | 2 Jan, a review by Codex | For build 15. Woken disks come last. With four of them the old kernel doesn't start, the new one does | `raid_mode_vm.py first`, with a pretended controller |
| 137 | Saved with Ctrl-S, undone with Alt-Backspace, closed with Esc: the file kept what had been undone. On a branch | 2 Jan, a review by Codex | For build 15 | `esc_vm.py` |
| 138 | The Command Prompt or the simple screen chosen while an update waited for its first try: the try was made without a desktop, and a good update was thrown away | 2 Jan, a review by Codex | For build 15. The try waits for a normal start | `efi_slot.py` and `bios_slot.py`, prompt |
| 139 | Without a desktop, the power button set to "ask" switched off without a question, and one set to "restart" could switch off when the settings loaded late. On a branch | 2 Jan, a review by Codex | For build 15. Set to ask, nothing happens there. The late settings weren't tried | `shutdown_vm.py textonly` |
| 126 | Beside Linux, one of the two systems started with the wrong time | 2 Jan, HP 17 laptop | For build 15. CalicOS can keep UTC in the clock, and the tool that installs it beside Linux sets that. On the laptop both systems were right to the second | `rtc_utc_vm.py` |
| 127 | The file check named 82 problems on a partition that install_beside_linux.py had made | 2 Jan, HP 17 laptop | For build 15. On the laptop: 0 problems | `hw_test.py`, storage |
| 128 | CalicOS showed only one of the HP 17 laptop's two disks: the other one slept | 2 Jan, HP 17 laptop | For build 15. Ports without a link are woken once. On the laptop: 4 ports without a link, and the second disk came after the reset | `raid_mode_vm.py` |
| 130 | A computer that starts by BIOS gave up the update record when one of its two copies couldn't be read | 2 Jan, writing tests for BIOS start-up | For build 16. A new installation brings it; the updater doesn't replace the menu | `bios_slot.py`, `bios_record_vm.py` |
| 131 | A computer that starts by BIOS could start a system that had just failed or was half written | 2 Jan, the same tests | For build 16: a message instead. By a new installation | `bios_slot.py` |
| 132 | A computer that starts by BIOS didn't start B when A's map was unusable | 2 Jan, the same tests | For build 16. By a new installation | `bios_slot.py` |
| 144 | The first task of a processor (Adam on the first one) hung for ever when it started a task on its own processor by number, as in `Spawn(...,0)`, or waited for a job in its own queue (`JobResGet`, `TaskExe` to itself). For a job like `CPURep(TRUE)` in Adam that stopped the desktop's helpers too. From TempleOS | 2 Jan, while testing the sound | For build 17. Only the first task starts a numbered local child directly. It runs its own executable jobs in order while waiting, grows a short stack and throws `JobWait` for a wait on an active local job. Still open: first tasks waiting on one another across processors (running arbitrary callbacks inside remote waits can re-enter locks), and loops polling the done bit (no dispatcher). If setting up the exception handler runs out of memory after dispatch, the job can be stranded: the handler itself allocates before it can catch anything. | `kern_vm.py`, parts `ownspawn`, `ownjob`, `owntext` |
| 34 | No version from 0.1.0 on had been tried in VirtualBox | 31 Dec | Tried with every build since build 7 | Builds 10 and 12 to 15 passed on all six machines that VirtualBox can start |
