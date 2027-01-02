# Progress: main roadmap work

## Now (2 Jan 2027, 16:20): build 17 is in main, the HP waits

**In short.** Build 17 of 0.1.4 passed its series and VirtualBox. It is in main, on the MacBook and on the HP 17 laptop, and passed the automatic tests on both. The HP still has build 15 and waits for Steve (Q26).

**Next**
1. `&&` and `||` stop early everywhere (Calico C 0.17, branch claude/and-or2, on build 17): its own tests passed, the full series runs
2. The HP's own starter: three trial starts, when Steve is near it (Q26). Then build 17 on the HP
3. Suggested to Steve: build 17 becomes 0.1.5, and the HP skips build 16
4. Accounts (13): the login screen is in build 17, off until somebody makes an account. Next: the answers to questions 1, 2 and 6, a guest, locking after 10 minutes
5. IPv4 upgrade (15a): TCP, UDP and ARP are translated, next they are connected to the drivers and the firewall
6. Sound: refilled from the timer (known problem 149)

**In build 17:** the whole Command Prompt, our own dictionary, BIOS start repairs, the compiler's old faults (0.16), sound under load, a processor's first task (problem 144), the login screen, the examples out, the installer's questions, unit tests as a fixed step

**How we work:** the core first, idle computers filled with side jobs, the cheapest model that can do it ([TOKENS.md](../TOKENS.md)). Full speed until Sunday, 7 pm. Questions are in [the roadmap](../../ROADMAP.md#questions-for-steve). What only a person can hear or feel is listed as not tested

## Log

**2 Jan, 16:20. Build 17 is in main, on the MacBook and on the laptop.**
- *VirtualBox:* 123 of 124 checks passed, one not tested. Sound plays on every machine now
- *MacBook:* installed, all automatic tests passed. Sound that is heard, mouse and keyboard need a person
- *Failed:* the sound test under load, on the ES1370 card, twice. Not new in build 17: known problem 149. HD Audio failed once on the laptop, whose processor was overloaded, and passed when it ran again on the ThinkStation
- *HP 17 laptop:* installed, all 8 tests that were asked for passed
- *`&&` and `||`:* this morning's draft, which hung and crashed, works on top of build 17. The compiler builds itself to the same bytes, 28,800 random checks passed, and the functions whose size changed all use them. Five others (ACMan, ACPutChoices, FwRep, R3Net, ThExact) differ in 1 to 4 bytes, which are parts of memory addresses

**2 Jan, 15:50. VirtualBox stopped build 17: its sound card was silent.**
- *Cause, measured:* VirtualBox moves the card's place in large steps, and the new driver took those for errors. Four machines failed, the two with the other kind of card passed, and so did every other check
- *Repair:* the driver names its buffer to the card in 32 pieces, so the steps are small. With that set by hand, the sound played. The build with it is being tested
- Build 17 isn't on any computer yet. The session hands over to a new one, the checks go on without it

**2 Jan, 15:40. Build 17: 176 of 178 passed.**
- The other two had faults of their own, and pass since they were corrected: the unit tests (334) and the login test
- The final image differs from the tested one only in the number it shows (17) and passed the start-up checks, 25 of 25
- VirtualBox has the ThinkStation now. The three other computers run random tests with the same image

**2 Jan, 14:45. Build 17's full series runs, on all four computers.**
- *Seven branches are in it.* Each passed its own tests. Three tests failed on the way through faults of their own (`login_vm` dev, `kern_vm` ownspawn, `efi_m7` oldmenu). Corrected, they pass
- *The compiler, 0.16:* every difference in the code it makes was sorted by cause, and each belongs to a repair. The SQLite series passed whole
- *Unit tests all at once* found three new tests that no series would have run. They are on the lists now
- *A wrong number:* build 16 calls itself "build 15" on the MacBook and the laptop. The number is changed by hand and was forgotten. Build 17 says 17, and its installation stops if the number is wrong
- *The series so far:* 44 of 178 passed. Two steps failed through faults of the tests (unit tests in the copy they run in, the terminal's new name in `login_vm`). Corrected, both pass
- *Note 73:* the claude.ai connectors are off. The older notes were looked through by a helper (Haiku): two are done (15, 36), the others all have something left

**2 Jan, 14:30. Build 16 passed everything except on the HP, where it isn't yet.**
- *Full series:* 170 of 171 passed. The last one, the clock test, had a fault of its own. Corrected, it passed twice with the same image
- *VirtualBox:* 123 of 124 checks passed, none failed. One can't be tested: VirtualBox's BIOS doesn't start from an NVMe disk
- *MacBook:* all 10 automatic tests passed. *HP 17 laptop:* all 8 that were asked for. Sound that is heard, mouse and keyboard need a person
- *The HP's starter:* its new loader passed its whole test (53 checks) in virtual machines. The old one fails there as it did on the HP. The three trial starts wait for Steve ([Q26](../../ROADMAP.md#questions-for-steve))
- *Accounts, a fault found by the new login test:* for a person without full rights, Ctrl-Alt-L asked for an administrator and then no key worked any more. Repaired on the branch, its tests run. Development mode passes
- *Sound under load* passed its tests and is merged into the next build's branch
- *The examples* have left the release, on a branch. What is in their folder no longer gets full rights by itself. Its tests run

**2 Jan, 13:55. First real trial of the HP's own starter: half of it works.**
- *Works:* the new loader starts CalicOS on the HP, and CalicOS says that the start was good
- *Doesn't yet:* from CalicOS into Arch (`BootOnce`). The loader found no volume that fits and started CalicOS again, as it should then. Still 0 of 3
- *Probable cause:* a firmware that starts fast opens only the volume it starts from. The loader now asks for the other one itself, with a test that imitates this. Being built. Only the HP can show whether that was it
- The HP went back to Arch by the old way, without anybody's hand, and runs tests again
- *A test repaired:* the clock test read the log from a disk that had been cut off in the middle of a write. It failed now and then, in build 15 too
- *Problem 144:* Codex's repairs are in, the branch is built and tested again
- Note 71 is answered

**2 Jan, 13:30. The hold is over.**
- The full series of build 16 goes on, 31 of 171 passed, none failed. The steps that were called "stuck" during the hold had no computer; they start again by themselves
- *Side jobs without a model:* builds and tests of accounts (the login screen's newest state), sound under load and the repaired installer, and the comparison of the compiler's repairs with the old one
- *With a model:* the examples leave the release (Sonnet), and the repairs to problem 144 (Codex)
- Answers 11 and 25 are in the network plan. New: question 26, a time for the HP's trial starts

**2 Jan, 13:17. Everything on hold, at Steve's word, for a change of session.**
- The full series of build 16 is paused at 12 of 171 passed or a little more, none failed
- All helpers have committed their work and stopped. Tests that were running end by themselves, no new ones start

**2 Jan, 13:13. Terry's examples leave the release (note 70).**
- All of `Programs/Examples` but our own `Sqlite.HC` goes to a place that no image is built from. Planned for the build after 16, whose tests are running. Nobody converts or repairs them any more
- His games and programs stay as they are until Steve has decided
- The CalicOS tools for Claude Code are connected, and helpers without a named model use Sonnet

**2 Jan, 13:12. Answers 19 to 24 are in, and this file is shorter.**
- *Decided:* the history gets cleaned before the public release, after a plan that Steve has read. Sticks in development computers may be written without asking. Helpers use the cheaper model by default. The CalicOS tools for Claude Code are switched on. The local AI model is only kept for now
- *To save tokens:* this file holds the newest two days, older days have a file each. 187 KB before, 69 KB now

**2 Jan, 13:11. Steve answered questions 1 to 18, all but 5 and 11.**
- Each answer is in its plan now, and the question is out of the roadmap. The helpers for accounts and network have them
- *Different from what was suggested:* a password has at least 8 characters, and the image of 0.1.5 is not uploaded until Steve gives the word
- *New from the answers:* one switch for development mode, off in every image for other people, with a test for it
- *My mistake:* the question about the old `C:/Logs` said that the folder was out of use. The new logs are still written into it. So nothing is deleted before they have moved to `C:/System/Logs`

**2 Jan, 13:10. The Command Prompt is complete, and so is the translation of the new network core.**
- *Command Prompt:* all seven steps, and ten repairs from a review by Codex, each with its test. Start > Command Prompt stands where Terminal stood; the old Terminal is the Calico C Shell, in Start > Development. Not yet on a real computer
- *Network:* TCP, UDP and ARP give the original's results in every comparison (2.6 million random rounds for TCP). CalicOS doesn't use them yet
- *First series of build 16:* 32 of 34. Two kernel tests were cut off by their own time limit, which counted the slow start of the system. Repaired, to be confirmed by the full series
- *My mistake:* I first took that for a hang of CalicOS, because I had looked at the picture of another test
- *Cause behind it:* the ThinkStation ran too much at once, up to 23 waiting tasks on four processors. It has four places now, before five
- *Scheduler:* a failed test is repeated on any free computer, and machines left over from broken tests are ended everywhere
- *Questions:* all of them are in the roadmap now, where Steve answers them


**2 Jan, 12:38. Build 15 is released.**
- *Result:* VirtualBox passed, and so did the HP, the MacBook and the laptop. On the laptop all its memory is in use (7880 MB, before 1700), its second disk is there and can be read, and the clock is right in both systems. Problems 126 to 128 are closed
- *In it:* safer documents, pictures and songs, locks and files of ended programs, the Command Prompt steps 1 to 5, questions without the desktop, sleeping disks, the clock beside Linux
- *Not in it yet:* the HP and the MacBook still have the old loader, so their start menu is the old one. Restarts weren't tested on the laptop, because after one it starts Linux
- *Corrected:* this page and the version table said that seven VirtualBox machines passed. There are seven, but VirtualBox can't start one of them (BIOS from NVMe), so it was six each time
- *Failure:* a virtual machine of one of our tests ran on the laptop for six and a half hours after its test was gone. It held up the laptop's start until it was ended by hand. The scheduler will look for such machines on every computer
- *For the next build:* the dictionary is replaced by ten words of our own (note 67). The old files were 27 MB. They stay in the repository's history and in older images


**2 Jan, 12:25. Build 15 passed its final series: 168 of 168.**
- *Two steps passed only on the second try.* One was the test's own observer running out of memory while the test fills it on purpose: corrected for the next build, passed once since. The other looks like a fault of the test too, but that isn't proven yet
- *Before it:* Codex had been idle for 14 hours and reviews again. Its review of build 15 led to seven repairs, each with a test
- *My mistake:* one of those repairs read a settings file at every press of the power button, and the shutdown test failed. Repaired at 11:30, and the series began again
- *Found:* an old fault of the compiler. A function that calculates with decimal numbers could crash or hang when its code had an unlucky length. The compiler from before has it too. 5383 functions of the system were searched and none has such a jump. That was on slightly older sources; the check on build 15's exact sources is still to come. The repair goes into the next build
- *Held back:* the sound repair. Codex's review found six points, mainly what happens when a real card's position counter jumps or stands still
- *Started:* accounts, the translation of the new IPv4 part (15 differences from the original found by Codex, being checked), the word list
- *Failure:* at 12:21 three computers had nothing to do while 13 tests waited for the ThinkStation. The scheduler is being changed


**2 Jan, 10:40. No model waits for a test any more (note 66).**
- *Looked at first:* six helpers were at work or waiting for their tests. Three on Opus (loader, compiler, kernel), three on Sonnet (Command Prompt, tools, scheduler). Builds and tests are programs and cost no quota
- *Changed:* four helpers were told to finish their step and hand back. With the note's new version of 10:36 (full speed until Sunday, 7 pm) the jobs on Opus start again. The check every 5 minutes is gone. A script without a model waits and wakes the main session when a step fails, a job ends, a computer stands idle or memory gets short, and there is one check an hour
- *Not done:* the share of each helper in `/usage`, which only a person at the keyboard can open; and the suggested setting for the model of helpers
- *Result:* tests work in memory now. The ThinkStation's SSD gets about 12 GB an hour instead of 98. On the ASUS nothing of a new test is written to its disk any more
- *Failure:* that change broke one repeat in the running series, because older runs were still waiting when it was merged. Repaired, with a test
- *Failure:* a virtual machine of a test I had ended at 08:41 ran on for almost two hours and slowed the ThinkStation. The script looks for such leftovers now
- *Not ready:* `&&` and `||` stopping early everywhere. The first draft compiled itself, then wider tests made it hang and crash

**2 Jan, 09:40. Build 15: the Command Prompt can start alone; the SSD was jammed.**
- *Merged, not yet on a real computer:* the start menu's numbers 2 to 4 (Command Prompt, two safe modes) and questions without a desktop
- *Result of a series on most of it:* 67 of 72. The loader wrote only the first 254 characters of the longer start menu, and one shutdown test expected what was true before. Both are being repaired
- *Failure:* from 09:10 to 09:32 the ThinkStation's SSD was so busy that even small commands took minutes. A test's disk of 128 GB, nearly empty, was copied in full. Tests and builds also wrote 1.9 TB in 20 hours, too much for this disk. Work files of tests move into memory. Failed results from those minutes are repeated

**2 Jan, 08:18. An interim build 15 passed the whole series.**
- *Result:* all 155 steps, in two runs, on two images that differ by one repair. Merged since then and not yet through the whole series: the clock repair and the last small things of ring 3. Nothing of build 15 is on a real computer yet, and its code isn't in main yet
- *In it:* locks and files of ended programs, code, pictures and songs in documents, the Command Prompt steps 1 to 4, memory and disks of the laptop, the clock beside Linux
- *My mistake:* the clock repair beside Linux was merged without the ring 3 test. For ten minutes no walled program started in that build. Found by the next series and repaired
- *Found:* started without a desktop, any question in a window restarted the computer. In Calico C, && and || stop early only in conditions, not in a return, and so a function was called that isn't there. Build 14 has it too. The repair is in its tests
- *One wrong clock reading* no longer upsets the time or a wait: 0 of 2400, before 1000 of 1000
- *Tests:* nine that stood beside the series belong to it now. The scheduler starts no random tests on a computer with too much to do, and it no longer stops all random tests while one test copies its image

**2 Jan, 04:59. The laptop uses all its memory; the HP changes systems by itself.**
- *Laptop:* 7880 MB instead of 1737, with the repaired loader. Memory, processor and device tests passed there
- *HP:* `fleet hp auto` is on. To Arch when many tests wait, back to CalicOS when a job needs it. Tried once in each direction, by command; it hasn't yet decided by itself
- *The lock repairs aren't ready:* when the disk fails at start-up, the desktop test fails on three kinds of disk controllers, and on USB the window with the warning is missing. Build 14 passed the same tests. Build 15 waits for the cause

**2 Jan, 04:44. CalicOS runs on a third real computer, the HP 17 laptop.**
- *First start:* 04:33, at the first try. Desktop after 10.7 s on build 14, 1600x900, 4 processors, network, sound, SQLite. 60 seconds of files and memory on all processors: nothing wrong. The restart afterwards went back to Linux
- *Not tested there:* keyboard, touchpad, whether sound is heard, restarts into CalicOS in a row
- *Found because it is a new computer:* most of its memory stayed unused (repaired on a branch, for build 15), the clock of Linux was wrong afterwards, 82 harmless faults in the partition that our tool had made, and its second disk isn't shown. Known problems 125 to 128
- *The MacBook was idle about 90% of the time.* Steve saw it. Its jobs took a fraction of a second each, and I had only looked at whether they passed. It now gets a job of 100 seconds that uses both processors and the disk, and compares every result

**2 Jan, 04:27. The HP no longer waits for anybody.**
- *Steve:* only the ASUS and the Windows VM are theirs. All other computers work all the time, and nothing waits for a check by hand
- *The failed clock test of 04:15:* twelve repeats passed, but five took about 43 s longer. Very likely `Busy()`: it works out an end time and waits for it, so one reading that is too high costs a full turn of the clock's lower half. The test gives such readings on purpose, and CalicOS reads the clock safely already. It is to be proven and repaired for build 15
- *Logs of all computers in one table* (docs/SEARCH-INDEX.md, step 1): about 29,000 lines. All errors in it are explained: our own crash test on the HP, the empty DVD drive of the MacBook
- *Begun:* the HP changes between CalicOS and Linux by itself, as the work needs it

**2 Jan, 04:18. Build 14 passed on the HP and the MacBook.**
- *Both:* all automatic hardware tests, three restarts each. What a person has to hear, see or touch is not tested
- *Open:* a random test at 04:15 failed in one of its cases. The machine, whose clock jumps forward while the disk works, never reached the desktop within 120 s. The full series had passed the same case. It is being repeated twelve times
- *Our mistake:* the picture and the log of that start were lost, because the next random test wrote over them. They are kept from now on
- *The API worker* (docs/API-WORKER.md, steps 2 to 4) is in main. Only the key is missing. Tried with a pretend API, never with the real one

**2 Jan, 04:09. Build 14 is in main.**
- *Full series:* all 119 runs passed. VirtualBox: 123 checks passed on seven machines, none failed, 1 not tested (BIOS from NVMe, which VirtualBox can't start)
- *HP and MacBook:* the update has begun, no result yet
- *The Command Prompt* isn't in it: steps 3 and 4 are written, their tests still run

**2 Jan, 03:26. Build 13 is on both computers, and build 14 has begun.**
- *HP and MacBook:* all automatic hardware tests passed, three restarts each. What a person has to hear, see or touch is not tested
- *Build 14, first parts:* when a program meets a bad disk, a damaged file or full memory and doesn't deal with it, only that program ends, and no longer the whole system. The window that shows the network's traffic runs behind walls and asks first. Test jobs ask nobody
- *Tools for Claude* (docs/API-WORKER.md, step 1) are in main: nine of them, all tried in QEMU, three on the MacBook. They save much text with long logs, but no time. Not switched on yet

**2 Jan, 03:19. Build 13 is in main, after two failures that were not CalicOS.**
- *Full series:* 114 of 116 runs passed. VirtualBox: 123 of 123 checks on seven machines. All database tests passed
- *First failure:* QEMU itself crashed, twice, when a USB hub with a stick was pulled out. Repeated three times with build 13 and at least twice with build 12: all passed
- *Second failure:* packing and unpacking, 2 of 6680 comparisons, every time with build 13 and never with build 12. The check used 70,462 bytes of a block that has 70,001. What lay behind it was different in build 13. Seen with a debugger from outside, because each change inside the machine made it go away. The check is repaired
- *The MacBook* showed a box that only a person could close. A random test job had asked for a permission. Test jobs will ask nobody from build 14 on; until then that line isn't in the random jobs
- *The Command Prompt,* steps 1 and 2: read and accepted, for build 14

**2 Jan, 02:27. All computers work again, and a mistake of ours that closed Steve's window on the ASUS is repaired.**
- *The ASUS:* our tests filled the 3.7 GB that Linux has there. Linux then ended programs, and the window with the connection went with them: five times since yesterday. Each check said "not connected", and I didn't look why. Everything of ours there has a limit of 2.9 GB now. Tried with a program that takes all it can: only that program ended
- *The HP* did nothing for two hours, because it waited for Steve's check by hand. It runs tests under Linux until build 13 comes
- *The scheduler:* a test that waited didn't notice a computer that came back. It looks again every few seconds now. It also says when a computer does nothing for ten minutes while tests wait
- *Build 13:* the last part is in, the check and repair of two names for one file. All 10 runs with the repair of the kernel passed at the first try

**2 Jan, 01:34. The Command Prompt is a requirement for 0.1.5, and its first two steps have begun.** Steve: "schedule the command prompt work as you see fit make that a req for 0.1.5". This replaces "not now" in note 62. The order, by the steps in docs/COMMAND-PROMPT.md:
- *Now, beside build 13:* steps 1 and 2, the language and the window with the commands that only read. They are new files, so nobody is in the way
- *Then:* step 3, what changes files, and step 4, edit, find and running programs. They build on the repairs of copying and moving in build 13
- *After build 13 is on both computers:* step 5, the start menu and both kinds of safe mode, and step 6, the new name of today's Terminal. Step 5 touches the loader, so our own starter on the HP comes before it
- *Last:* step 7, the attack and both computers

**2 Jan, 01:29. The cause of the stop in the kernel is found, and build 13 grows.**
- *The stop (known problem 120):* an ended task's memory on the other processors was only given back when a new job came there. On a computer with 1 GB about 2,900 of them piled up, until there was no memory left. All builds so far have it. The repair has passed all groups of the kernel test; some wider tests still run
- *Build 13, second part:* 27 of 27 runs passed, one on its second try (a busy computer, nothing was lost)
- *Example programs:* 41 of 152 run behind walls now. 90 don't run there, 21 would be worse. Each has its reason in docs/ring3/STILL-RING-0.md (with build 13)
- *The check for two names on one file* went back once after reading: too much memory on a large drive, and it stopped at the first pair. Corrected, in its tests
- *Our own fault:* the scheduler gave a virtual machine with 8 GB to the laptop, which has 7.6. It knows now what those tests need
- *Note 62 read:* the Command Prompt comes last in the core

**2 Jan, 00:35. Build 12 is on the HP and the MacBook, and both passed every automatic hardware test.** All 101 test runs and all seven machines in VirtualBox passed before.
- *VirtualBox first said no:* the memory check never ended on one machine. It was the check: it asked for pieces that no gap was large enough for, and didn't notice. It measures the gaps now
- *A crash on purpose on the HP:* the watchdog restarted it, and the record of the crash was there. That had only worked in virtual machines so far
- *The HP went from Linux back to CalicOS with one command,* for the first time
- *An update with a damaged file:* with five of six needed files the old system comes back. The sixth, StartOS, is shared by both (known problem 118)
- *Build 13:* all 15 runs of the short series passed, one on its second try. In the first the kernel had stopped (known problem 120)
- *Two faults in tests:* parts of the SSH test shared one folder, and deleted each other's files. And three machines of a helper stopped because I had ended a VirtualBox run without waiting for its end

**1 Jan, 23:03. Build 12: 74 of 92 runs passed so far, and it isn't released yet.** It holds build 11, the kernel repairs, our own starter, the network driver, the disk waits, the ring 3 repairs and the kept text of development tabs.
- *A fault of our own, found before it reached a computer:* since this evening a damaged packed file is refused. Four such files, the settings among them, then stopped the start, which build 11 had managed. The repair starts without the file, names it in the log, and keeps the damaged settings as a copy
- *Two failed runs were old tests:* one didn't know the starter's new list of systems, the other expected no watchdog in QEMU. Both are corrected
- *Text in a development tab could be lost* at "Shut down anyway" on a very slow disk. Build 10 has that too. Repaired
- *The scheduler:* it stood still for four minutes after a failed job, a cancelled job went on, and it used an old list of test parts. All three repaired
- *SQLite:* all tests passed, 4334 simulated power cuts among them

**1 Jan, 21:31. Corrected: build 11's failed kernel test doesn't show a lost wake-up.** The test counted every wait of more than a second as "asleep", also when the computer was only slow, and that computer was busy. It was written down here at 21:22 as a fault that was seen. It wasn't.
- *What stays:* the gap that Codex named is real in the code, by the kernel job's reading. Whether it has ever happened isn't shown. It is repaired in the kernel job's branch
- *The test* now tells a sleeping reader from a slow one, and runs in groups that fit into its time limit
- *Build 11 still isn't released:* the next build gets this repair and the others from the review, and the full series runs on that

**1 Jan, 21:22. Build 11 won't be released as it is: a task can still sleep while a message waits for it.** Seen once in 200,000 messages, in a pop-up window, on the slower test computer.
- *A mistake:* Codex had named this half an hour earlier in its review, and it was set aside here as not possible. It is: the timer's interrupt doesn't come back to a task that has already marked itself as asleep. The kernel job looked again and had it repaired before the test showed it
- *Older versions have it too.* Build 11 made it much rarer, not impossible
- *Next:* the repair is shown on the same computer, then goes in with the other findings of the review, and the full series runs again
- *The HP ran out of memory* with three tests at a time; Linux ended eight virtual machines. It has 12 GB of swap space on Arch's disk now, and no test has been ended since
- *Codex's review of our own starter:* eight findings, all real, all repaired. The worst: another partition could become C if our own couldn't be read

**1 Jan, 20:50. The HP runs virtual machines under Arch; the MacBook does the test jobs inside CalicOS.** Steve asked for it again: the HP was to wait for our own starter, and didn't have to.
- *How:* two commands on the development computer, one for each way. CalicOS to Arch has been done with them. The way back is written, and not yet run as a command; a full restart by hand brought the network back at 20:29
- *On the way:* the command stopped itself twice. Its check of the copied file was wrong, and the partition of CalicOS is locked against writing under Arch. Nothing was damaged
- *Our own starter:* read, and good. Its branch isn't merged yet: a second drive on a disk with the newer partition table would get another letter, and two branches changed the same network driver

**1 Jan, 20:40. Build 10 passes every hardware test on the HP too.** Installed over the network at 20:36 with the watchdog armed and Arch's USB stick left in; it always started from its own disk.
- *Storage failed first,* as on the MacBook: old folder entries on C and D, and one lost block of 1 KB on D. Repaired, then the storage test passed and both drives are free of errors
- *By hand:* Steve found mouse, keyboard and sound good on the MacBook. On the HP that is still to do
- *The lost network after Arch:* not the GRUB bridge. It also happened without it. After an ordinary restart out of Linux the card sent, but received nothing, twice; once it worked. After a full reset it worked, the one time it was tried. Our RTL8168 driver probably doesn't cope with what Linux leaves behind; the repair is being written
- *Corrected:* the bridge was blamed for it at 20:12

**1 Jan, 20:16. Build 10 passes every hardware test on the MacBook.** Three restarts of 30 s each, 389 MB in one program, sound, clock, SQLite.
- *Storage failed first, as expected:* eleven old folder entries and one lost block of 16 KB, all from older versions. `DirUpFix` repaired the entries, `DskChk` freed the block. The file check finds no problems now, and the repeated storage test passes
- *Still open:* mouse, keyboard and sound by hand (Steve), and the HP

**1 Jan, 20:12. Build 10 is on the MacBook.** It started at the first try, its hardware tests are running.
- *Before that:* VirtualBox seven of seven, and ten of ten for the machine with the disk fault (110). The last seven ring 3 tests on the final version, all passed
- *HP:* Arch is on its own disk beside CalicOS. It was started from CalicOS without the stick, and a normal restart led back. But CalicOS then had no network. The cause isn't known yet: a small GRUB stands in front as a bridge and may leave the network card running. Steve has to put the original loader back at the keyboard, then the HP gets build 10
- *A mistake on the way:* the HP was restarted into Arch with a one-time entry of the firmware, and the firmware ignored it. The trial in a virtual machine couldn't show that
- *Found by it:* drives that CalicOS formatted before 29 December have a 0 where the standard wants a mark in the file table. CalicOS, Windows and Linux don't mind, GRUB does. New drives are right
- *Instead of the bridge:* our own loader learns to start another system once, from a note. Written, in testing
- *Build 11:* the crash record keeps its place at a start, and messages between processors no longer get lost. Its full series runs

**1 Jan, 19:37. VirtualBox: all seven machines pass. The scheduler runs, and the HP helps with tests.**
- *VirtualBox, the version for build 10:* seven of seven. The machine with the disk fault (110) is being repeated up to ten times, the first repeat passed
- *USB:* all eleven cases of sticks put in and pulled out pass, and `usb_watch_vm inside` passed twice
- *Test worker:* its test needs more than 15 minutes, which is why it stood as failed in the series of 74. In four parts everything passes, 104 checks
- *A mistake in a test:* VirtualBox's test didn't make a file that the ring 3 test makes, so its first eleven runs ended at once
- *Scheduler:* `fleet add`, `queue`, `status`, `news` and a service. It was read in full before it went live
- *HP:* Steve put in a stick with Arch, and the HP reported in by itself. It runs tests from its memory now, the disk isn't touched. Arch gets E's place once that has worked in a virtual machine, CalicOS included. Then the stick comes out, and the ThinkStation chooses what starts. C, D and the loader are saved and compared

**1 Jan, 19:11. Into main for build 10: the last repair of ring 3 (111). And the series of 74 runs.**
- *The repair:* what the compiler says about a program is never a command. All seven tests passed on 4ae9b445, and the version before fails on exactly these file names
- *The series on f9bae5f5:* 73 of 74 runs are done. 68 passed, 5 failed, and no fault of CalicOS was behind those five
- *Three didn't know today's changes:* the walled terminal refuses a test program typed into it, an open brace goes on in the next line, and a program that didn't come with the system is asked about before it reads a folder
- *One didn't know* the system's own note on faster drawing. *One measured its own clock:* the host let the second processor stand between two halves. Now the test counts that
- *Still running:* USB sticks pulled out and put in (eleven cases), which weren't in the series, and `usb_watch_vm inside`. In that one the new window about a pulled-out stick took the test's keys

**1 Jan, 19:09. Steve: Arch and CalicOS side by side on every test computer, where possible.** The scheduler then uses each for what is needed. The HP comes first, after build 10.

**1 Jan, 18:48. Build 10's series so far: 39 of 74 runs passed, one failure, and that was the test's.**
- *calls_fuzz_vm* found a file it didn't know, `etc/ScrnWc.TXT`. CalicOS writes it itself at the first start with the faster drawing. The test now accepts it only with exactly what the system writes, and passes
- *Missing tools on the helpers:* no xorriso on the ASUS, no tmux on the laptop. Such a test is repeated on the ThinkStation by itself

**1 Jan, 18:33. Into main for build 10: ring 3 (111). Build 10 is complete.**
- *A line that stopped the system* no longer does, and a program's text is plain text everywhere in the compiler. Details are in 111
- *Tests:* ring3_lines, ring3, term, ring3_core, pick and smoke (25 of 25), all on f9bae5f5. That version holds all of main, so the full series runs on its image
- *Two of the failures before were the tests' own:* one looked for the words of another window, one counted on luck with the memory

**1 Jan, 18:31. Builds on the Linux laptop too, and a scheduler.**
- *Measured over two hours:* tests waited 501 minutes and ran 446, because every build stood in the ThinkStation's row while the laptop was nearly idle
- *Now:* a build there takes 2 minutes. The ASUS runs two tests. A scheduler that plans tests and builds and watches the computers is being written (branch claude/sched)
- *My mistake:* I took the MacBook for switched off, because it didn't answer a ping. CalicOS never answers one. It had been running all the time. Two connections after an hour of quiet did fail for some seconds; after four quiet minutes none did. Cause unknown

**1 Jan, 18:03. Into main for build 10: the disk repair (110).**
- *The wait for a disk* counts its own steps and the timer's ticks, not the clock. Right in all eight clock cases. Without an HPET, 400 of 400 files were saved, where build 9 stopped after 11
- *A disk that really fails:* in QEMU, on SATA, NVMe, IDE and USB, the desktop comes, files can still be read, nothing unsaved is called saved, and a window says that the disk can't be written any more
- *Not yet:* on the HP and the MacBook, and in VirtualBox, where it began. Both follow with build 10
- *Next branch:* 112, and waits of IDE and USB that count the same way

**1 Jan, 18:02. Into main for build 10: the repaired shutdown (108) and the test worker.**
- *Shutdown:* a disk that a program had in use is no longer left out. What couldn't be finished is named, in up to three lines. A slow disk gets its 30 seconds before the power goes. All 39 parts of its test and the start-up test passed
- *Test worker:* a computer fetches signed test programs from one other computer, runs them and sends back what came out. A crash is a result too, with the fault if its record survives the restart. Switch: Settings, Test Worker. In the image it is off, with no address and no key. All its tests passed on its own build
- *HP:* there the record of a crash doesn't survive the restart yet. That follows on a branch of its own

**1 Jan, 17:56. Into main for build 10: the repair of the eleven old folder entries (90).**
- `DirUpFix` repairs only entries that name the main folder's own cluster, and leaves every other one alone. Its test passed in QEMU: dotdot_vm.py. It runs on the HP and the MacBook once build 10 is on them
- *HP:* after a fault made on purpose, the new test worker restarted it, and it was back on the network after 30 s. The record of the crash didn't survive the restart there. Being looked into

**1 Jan, 17:42. Into main for build 10: faster drawing, the screen's own size, and a clock that doesn't step back.**
- *Drawing:* the whole picture in 4.3 ms instead of 124 on the HP, and in 1.0 ms with write combining. MacBook: 38.6, 20.2 and 6.9 ms. Measured there with test programs on the older system, not with this build yet
- *Size:* if nobody has chosen one, CalicOS starts in the screen's own size, or the nearest that is fast enough. Needs the new loader, which goes on our computers last, as a step of its own
- *If write combining stops a start,* the next one goes without it. Safe mode never uses it
- *Clock:* 0 steps back in 2,000,000 readings, 5765 before
- Tests on its own build passed. The loader tests m4 to m7, and the pictures of the Display page, come again on build 10

**1 Jan, 17:29. Disk repair (110): the waiting is right in all eight clock cases. A disk that really fails during the start still costs the desktop.**
- Start-up, network and storage tests passed on the build of 66ae2ffc. One part of the storage test, about a counter in QEMU, is being repeated
- *Left:* the desktop saves its start time and its settings without a safety net, so a closed disk ends it. A terminal and a message stay. That is repaired before the merge
- *New, 112:* two errors in a row at the start switch off the flush command of a USB disk
- *Laptop:* CalicOS now also starts where the old timer chip is switched off, shown in QEMU. Its other tests are running

**1 Jan, 17:14. The HP's restart (111) is a real fault of the system: the same test program stops build 9 in QEMU too.**
- A ring 3 program must never be able to do that. The smallest case is being looked for. This comes right after the disk repair
- *Disk repair (110):* the driver is final, its build and the whole test series come next. A first version of it waited too long in one place, found by its own test

**1 Jan, 17:05. Into main for build 10: a person's own walled program may ask to read a folder.**
- When it looks for a file outside its own folder, and the file is there, a question comes up with the program's whole path and the folder. "Don't allow" is first. A yes is only for reading, only for that one folder, until the program ends. Folders with keys and passwords are never offered
- All parts of the permissions, ring 3, command line, documents, calls and start-up tests passed on its own build

**1 Jan, 16:55. Two serious finds by the test worker, within an hour of build 9 going on: the MacBook couldn't read its disk any more (110), and the HP restarted during a ring 3 test (111).**
- *MacBook:* its disk is healthy. Very likely one wrong value of the clock, at the moment its counter overflows, ended our wait for the disk. Then build 9 closed the disk, and a fault kept even reading from working. All of it is being repaired
- *HP:* it restarted within a second or two while random lines ran in ring 3. Either the program caused a fault in the system and our own test worker restarted it, or the power was gone for a moment. Open
- *110 is shown on build 9 in a virtual machine,* with a wrong clock value as on the MacBook, and without any help on a computer that has no HPET. The repair is built and being tested
- All test jobs on both are stopped. 110 comes before everything else now
- *The laptop* has its partition for CalicOS, beside Linux. File system checked before and after, Linux is still the normal start. CalicOS hasn't been started on it yet

**1 Jan, 16:45. Into main for build 10: the network's retries. And one queue for the tests of all computers.**
- *Network:* a packet that couldn't go out was tried again every millisecond. Now with growing pauses, and a connection whose firewall rule is gone ends with a clear message. The same refusal again and again is one line in the log with a number. net_vm, both SSH tests and the start-up test passed on its own full build. Not tried on a real computer yet
- *Open from it:* the updater takes its rule away right after closing, so our side doesn't say goodbye. Harmless, the next repair of the updater should wait for the end
- *The queue* (tools/fleet.py, tools/gate.py) runs each test on whichever computer has room. 45 tests of its own passed
- *Disk error (110):* shown in QEMU with a control case: one failed flush during the start ends in the debugger. Single read and write errors are survived. The repair is built, its tests are running
- *My mistake:* I called that shown before I had looked at the pictures. The first version of the test was wrong
- *The laptop:* CalicOS beside Linux passes in a virtual machine. Its partition on the real one is being prepared, the first start waits for Steve

**1 Jan, 16:13. Build 9 runs on the HP and the MacBook.**
- *Hardware tests:* ten of eleven automatic ones passed on both, three restarts each included. Storage says "fail" on both because of the eleven old folder entries (90). Files are written, read and copied right
- *VirtualBox:* six of seven machines passed, the USB one four times in a row. The seventh (UEFI from SATA): first VirtualBox's service wasn't up yet, then a check of ours was out of date (both corrected in the test), and in the third run **the start ended in the debugger after a disk error (110)**. So VirtualBox isn't clean yet
- *My mistake:* the MacBook didn't answer for three minutes, and I took it for a hang. Somebody was using it, and the test worker pauses then. Its list says so now
- *Found by the worker on the MacBook:* a connection whose firewall rule goes too early tries its last packet about 1000 times a second. Being repaired (claude/tcp-retry)
- *Build 10:* 30 more tests passed

**1 Jan, 15:45. In main, for build 10: the walled command line, old IDE disks, RAID mode (109). Build 9 stays as it is on claude/build9.**
- *The 16 usual tests passed* on the three together (1feeb16), so did 14 attack rounds (57 to 70)
- *Found on the way:* a program with a very long path couldn't read or write any file in ring 3. Repaired
- *Build 9:* power cuts on seven kinds of disk did no damage, also during an update and with a database. The updater went forward, on and back. Left: large memory, VirtualBox, the two computers
- *The HP and the MacBook fetch their test jobs by themselves* since about 15:30, with the worker loaded by hand: more than 130 jobs by 15:38. It becomes part of CalicOS with build 10
- *Steve decided:* a person's program may ask to read a folder (being built), and a rescue mode belongs on the live stick (docs/LIVE-ISO-DEPLOYMENT.md)

**1 Jan, 15:23. Build 9 passed the usual tests; now power cuts on seven kinds of disk and the updater. Then large memory, VirtualBox, and the two computers.**
- All 14 parts of the log's test, all parts of the shutdown's except the one finding (108), all of SSH, network, ring 3, music, games and old disks
- The AMD test and some others ran on a second computer: one queue now spreads the tests (branch claude/fleet, in use, not merged)
- *Build 10 is being collected* on claude/build10: the walled command line, old IDE disks as start drive, Intel controllers in RAID mode (109)
- *New job:* CalicOS on a laptop beside its Linux, without changing anything in its BIOS. First in QEMU with the same disks

**1 Jan, 15:10. Build 9: more than 40 test runs passed so far, two failures explained, the rest is running.**
- *The shutdown left out a disk once:* a real fault, known problem 108. It cost nothing on the start-up disk. Build 9 goes out with it, because both computers have one disk in use; the repair comes with build 10
- *The Recycle Bin test* passes again; CalicOS itself had no fault there. The test copies a piece out of the SSH file, and two functions of the network's repair had moved into that piece. Two repairs of mine before that (969a138, e92a39a) missed the cause, and were pushed without a run that passed
- *Six new attack rounds (51 to 56)* and eight parts of the log's test passed, the first ones on a second laptop
- *New, Steve's wish:* a test worker in CalicOS with a switch in the Control Panel. In the published image it is off and has no address and no key

**1 Jan, 14:41. In main: the network's eight repairs (known problem 107). Main is now what is tested as build 9.**
- *What people notice:* one SSH command right after another needs 0.1 s, up to 18 s before. CalicOS notices when another computer already has its address. A line typed while much is being sent isn't lost
- *Limits that are new:* 2 minutes to log in by SSH, 5 minutes until a computer that vanished is given up. A quiet session may stay, unless somebody else calls: then after half an hour
- *Not tried:* the HP's network chip has one point that needs the real computer

**1 Jan, 14:39. In main: the second round of disk flushes (known problem 106). Build 9 is being tested.**
- *Flushes:* a disk that fails to write something down is no longer asked until it says yes. While a slow disk works, other programs wait 0.25 s at most, 3.66 s before
- *Build 9* is 5cb868e: main with these flushes and the network's eight repairs. The network's last tests are still running; if one fails, it comes out again. About thirty tests run on exactly this build, six at a time
- *The new disk* helps most there: hardly any test waits for it, so there are six places for tests now, not five

**1 Jan, 14:28. In main: USB sticks that are pulled out or swapped (known problem 104). Build 9 can start.**
- *What it does:* on all four kinds of USB port and behind hubs, a stick's letters are gone about a second after it is pulled out, and are back two seconds after it is plugged in. A file that is open on the old stick is never written to a new one, and Files checks before each change that it is still the same disk
- *Tests:* everything on the list passed at the first try, VirtualBox too (17 of 17)
- *This morning's failures* were QEMU's: it stands still for 1.3 s now and then. The same pause made on purpose gives the same picture, on the old build too
- *Left for later:* five smaller findings of the second review, and no real stick has been tried
- *Build 9* also gets the disk flushes and the network's repairs if their last tests pass in the next minutes. It doesn't wait for them

**1 Jan, 14:06. In main: safe mode starts from any disk (known problem 103).**
- *Three faults,* all in the released 0.1.4: no drive when CalicOS was copied as an image, a BIOS menu that was gone too soon, and all processors in use with UEFI
- *Tests:* 10 of 10 start-ups, BIOS and UEFI with SATA, NVMe and USB. On 0.1.4 the unmarked disks fail
- *Left:* the updater doesn't renew the BIOS menu or drive D. An old IDE disk doesn't start at all, a repair is being tested
- *USB removal:* this morning's failures didn't come back on the faster disk, 30 of 30 starts. The pointer stood still because QEMU did, shown by making the same pause on purpose. Its last tests are running
- *Disk flushes:* the tests that were missing run now, none has failed

**1 Jan, 13:40. The ThinkStation is back, with a solid-state drive (note 61 done).**
- *The start:* this session opened by itself. Every disk was found, although their names have swapped
- *The disk:* Samsung SSD 850 EVO, 250 GB. It was empty and is healthy. It holds the folders in use and the test images; the system and the archives stay on the old disk
- *Measured:* one full build, nothing else running: 148 s on the old disk, 119 s on the new one. A build is mostly computing, so the gain there is a fifth. How much faster several tests side by side get isn't measured yet
- *The network:* most computers are on the wire now. The MacBook fetches 270 KB in 0.7 s. This morning half of that took 8 s
- *Changed:* `push_update.py` looks up this computer's address, because it isn't 10.0.0.13 any more
- *Next:* USB removal for build 9, then safe mode

**1 Jan, 12:49. The ThinkStation is switched off for a new disk (Steve's note 61).**
- *Mistake:* the note said **now** and came in at 12:39. I read it only at 12:44, when Steve asked
- *Stopped:* all tests and side jobs. Everything is committed and pushed, each job on its own branch. No update of the HP or the MacBook was under way
- *USB removal* (`claude/usbgone`): the code is finished and holds all of main. Open: on an EHCI port the test program didn't start twice, and the pointer seemed to stand still for a second. That comes first, build 9 waits for it
- *Safe mode* (`claude/safe`): two causes found and repaired. It only looked for marked disks, and the BIOS menu was gone after less than a second. Passed on BIOS with SATA, the rest isn't tested
- *Disk flushes* (`claude/flush`): the code is finished, some tests are missing. *Terminal* (`claude/term`): built together with the names, not tested yet
- *Screen* (`claude/video2`): a whole picture takes 1.0 ms on the HP instead of 124, and 6.9 ms on the MacBook instead of 38.6. One start-up check failed on the newest build, so it isn't installed
- *Also on their branches, in their tests:* shutdown's second round, network, ring 3's second round, SQLite
- *After the start:* this session opens by itself. Then the new disk, a build measured before and after, and on with USB removal

**1 Jan, 12:39. In main: names of files and folders are only text (known problem 102).**
- *Why:* a stick with a cleverly chosen folder name could run a command with full rights as soon as its folder was listed. A link to an address in a document could do it when clicked. Both come from TempleOS
- *Better on the way:* folders with a `$` in their name open with a click, and F5 starts programs with `$` or `%` in the name
- *Tests:* 41 checks failed before, all pass now. Six general tests on the build with the new compiler and the kernel's repairs
- *Ring 3, second round:* a mistake on the branch stopped every program at its start. Found and repaired there, its tests start over
- *Safe mode:* a first repair works on BIOS starts. On UEFI starts the test doesn't see the start menu yet
- *USB removal:* a build with all of main is being tested. Two parts failed at the first try; partly it was the test

**1 Jan, 12:27. In main: eight repairs in the kernel (known problem 101).**
- *What they do:* Ctrl-Alt-C and Ctrl-Alt-X can no longer lock a disk, freeze the system or leave lost space. A file that is being saved is finished first. Starting a program without enough memory gives an error and no longer stops the system
- *New:* Ctrl-Alt-C during a save waits as long as the save takes, also when pressed twice. Ctrl-Alt-X still ends such a task after 5 seconds
- *Tests:* each fault shown before and gone after. Six tests on the build with the new compiler, seven before that
- *Found on the way, being repaired:* safe mode (3 in the start-up menu) stops without finding a drive in the QEMU test, on today's main too
- *New driver for the screen:* measured on the HP, a full picture takes 1.0 ms instead of 124, every dot right. Not in main yet
- *Finished on branches, in their last tests:* names from strangers can't run anything, and the walled command line as the usual one. RISC-V: the code generator does whole functions, 415 of 415 lines of the language test right in our small simulator. Paused there until build 9 is done
- *Steve's laptop* (ASUS) ran some tests today, inside WSL only. It is a personal computer and stays as it is
- *Steve's note 58:* TLS waits for 0.2, routine work goes to cheaper models, the main work keeps enough quota for itself

**1 Jan, 11:45. In main: the compiler's repairs (Calico C 0.15, known problem 100). And drawing on the HP can be 40 times faster.**
- *Compiler:* a review found 13 faults that gave wrong results without a word, all from TempleOS, and random programs found 3 more. 15 are repaired, one gives a warning now. No place in CalicOS itself was hit. What changes for programmers: [CALICO-C-CHANGELOG.md](../CALICO-C-CHANGELOG.md)
- *Tests:* all new checks fail before and pass after, run directly on the HP and the MacBook (Steve's idea: it doesn't wait for a virtual machine). Full build, start-up 25 of 25, ring 3 and command line in QEMU. The old compiler hung the HP once in a test; the watchdog restarted it
- *Drawing, measured on the HP:* the whole picture took 125 ms. With write combining, where the processor collects the dots before it sends them, it takes 3 ms. This was a measurement, all put back. It now gets built in
- *Corrected:* the estimate of 0.8 s for 1600x1200 below is wrong. The screen's memory isn't slow, the driver's way of writing each dot by itself is: a plain copy of the picture takes 3 to 7 ms
- *Kernel:* eight more faults are proven and repaired on a branch, such as a locked disk after Ctrl-Alt-C. The general tests are running, then it gets merged

**1 Jan, 11:16. The HP's drawing speed measured, and both computers are development machines now.**
- *Decided by Steve:* the HP and the MacBook may be changed freely for development, processor settings included. The watchdog still comes first on the HP. The MacBook has none, so risky things go through QEMU and the HP before it
- *Measured on the HP, build 8, 640x480:* a picture with nothing changed takes 0.07 ms, one with every dot changed 125 ms (about 3 ms in QEMU). A new picture is due every 33 ms, so big changes jerk. A full picture at 1600x1200 would take about 0.8 s (worked out, not measured)
- *What follows:* faster drawing comes before the screen's own resolution. A large size is only chosen by itself where drawing is fast enough
- *Early check of main for build 9:* finished, all 15 tests passed, the SSH client in four parts (253 checks)

**1 Jan, 10:39. Four decisions by Steve, and five reviews of the core.**
- *Decided:* programs may be offered full rights as a question, No first. The command line behind walls (ring 3) becomes the normal one now. Faster drawing may be tried on the HP. CalicOS starts in the screen's own resolution when nobody chose one. Work on all of it has begun
- *Reviews:* shutdown together with disk flushes, memory and tasks, network, and plans for ring 3 and video are done; the compiler's is running. They found real faults, most of them old. Each is shown in a test first and then repaired; details come with the repairs
- *Early check of main for build 9:* 14 of 15 tests passed. The SSH client was too long for one go: 162 checks in two parts passed, two parts are still to come
- *Repaired:* the Recycle Bin test. It copies a piece of the SSH server's source and didn't fit this morning's change. The system was right

**1 Jan, 10:06. In main: the graceful shutdown, with the power button (Steve's wish of 31 December).** How it works: [docs/SHUTDOWN.md](../SHUTDOWN.md)
- *What people see:* the screen dims and a box counts down 5 seconds, with "now" and Cancel. Windows with unsaved text are named first
- *What happens:* programs are asked to close, files being written get finished, the disks are written out, and the log ends with "Clean stop". Every step has a limit, so a program or stick that hangs can't keep the computer on
- *Who comes through it:* Start menu, Ctrl-Alt-Del, a short press of the power button, SSH, the updater. Settings are in Control Panel > Power: what the button does, how long the box waits, and when the screen goes black
- *Two reviews by Codex:* of the second one's twelve findings eleven are repaired. The last one, a lock that stays with a program ended in the middle of a USB transfer, belongs to the USB job
- *Tests:* together with today's main 15 of its 30 parts, start-up 25 of 25, storage, ring 3, random calls, picking files, SSH server. All 30 parts ran on the branch before that
- *One failure, not explained:* the part "cancel" failed 1 time in 12. The third tap of the Start key didn't open the menu, so no shutdown was asked for. The Start key's code wasn't changed
- *Not tested:* the HP, the MacBook, a real power button. Sleep and hibernate don't exist
- *USB removal:* the key lost with an old USB 1 controller can be repeated now: two fault cases one after the other. An older image of the job loses keys about as often. The cause is being looked for

**1 Jan, 09:19. In main: disk flushes (known problem 93), and a test that makes random system calls (99).**
- *Flushes:* a save needs far fewer confirmations from the disk, and typing goes on while a disk is slow. Saving 700 KB with 30 ms per flush: 0.07 s, before 1.07 s. From USB in VirtualBox: 0.2 s, before 2.2 s
- *Changed:* a disk that fails a flush can only be read until it is mounted again. Before build 9 a stick that gives no clear answer must be told apart from that; the USB job does it
- *Tests:* on the branch, power cuts on 8 kinds of disk (sata and usb on its last image, the others one image earlier): no damaged disk. VirtualBox from USB twice, 17 of 17. Together with today's main: start-up 25 of 25, storage, ring 3 with a full disk, picking files, random calls, SSH server
- *Random calls:* a ring 3 program calls the system with impossible values. 64,000 calls in 16 runs: the kernel's marked memory unchanged, no file changed outside the program's folder. It found 99. Memory in use grew by 116 KB over 14 different runs. The same run seven times over (two seeds tried) costs 1 KB at most, so it does not grow with use; what stays behind once is not known
- *Not tested:* the HP, the MacBook, CD writers, VirtualBox with the combined version

**1 Jan, 08:42. In main: a build no longer says "done" when a part of the system doesn't compile (known problem 98).**
- *Found* by the ring 3 job: with a mistake in `Ring3/Host.HC` the desktop comes up, and no ring 3 program starts. Only the later tests showed it
- *Repaired:* the last step of the build starts the finished disk anyway. It now reads the log of that start too
- *Tried:* a good disk is accepted, one with a mistake put in is refused with file and line, and so is one that was never started. A full build of today's main passed, in 3 minutes

**1 Jan, 08:35. In main: the last three programs of Start > Programs run in ring 3.** The music player, Calico Music and OldDisks. Nothing in Programs and Games runs in ring 0 any more.
- *New for this:* files that the person picks. The system shows its own window, and the program gets a number and never a path. Folders with keys and passwords are excluded, whatever is picked. Saving asks where, and before a file is replaced
- *Songs:* a song is a program, and anyone can have written it. Each one runs by itself now, without files, network or questions
- *In the kernel:* a program that gets no memory halfway goes away completely; a message was read after it was freed; a full disk is the result of a call and doesn't end the program
- *Changed for people:* Calico Music deletes songs only in its own folder, elsewhere Files does it; rating or saving there asks each time; F1 shows a short help, the full page is under Help on This Program; the song's window is at the bottom
- *Three reviews, 40 findings:* all repaired but four. Failed compiles leave up to 32 MB behind until the program ends; a table stays large after an undo; a new file that fails counts against its folder's limit. One was judged to be no fault
- *Tests:* 11 on the last image, among them 25 of 25 start-up checks, files, songs, documents, MOD songs, the games and streaming on 4 sound cards. Five more on the image before it (permissions, music player, old disks, sound, memory). The Intel sound card failed once while the disk was swamped and passed twice since
- *Not tested:* VirtualBox, the HP, the MacBook, "play all" in the JukeBox. To look at on AMD, found by reading and not certain: what happens when a non-maskable interrupt comes during a ring 3 program
- *USB removal:* with an old USB 1 controller one of 20 keys was lost once. Not merged before that is understood

**1 Jan, 08:07. In main: the SSH client's repairs (22 findings of two reviews).** CalicOS can log in to other computers since build 8.
- *The worst one:* `SshPut` could destroy the file it was to replace when the connection broke at the wrong moment. Now the new file takes the old one's place in one step
- *Also:* a connection whose other side is gone ends after about a minute (it stayed for ever); many keys at once and large pastes aren't lost; Shift-Insert pastes; the terminal says how the program there ended; a smaller window keeps the right lines; TCP gives up after 100 seconds, as it was meant to
- *Tests:* 25 of 25 start-up checks, SSH server, the client's whole test with 220 checks. Three checks of the terminal failed while the disk was swamped; the terminal part passed twice on the quiet disk. The shell test failed three times in those hours too and passed twice with its better version
- *Not tested:* on the HP, the MacBook or over a real network; copying to a computer without GNU's tools, a Mac for example. In QEMU one of the TCP tests ("the other side breaks it off") fails now and then, with the old source too
- *Graceful shutdown: built and tested, but not merged.* Codex's second review found gaps: a write on another core could slip past the gate, and the look for unsaved text could wait for ever for a broken disk. Back to its job

**1 Jan, 08:01. The ThinkStation's disk was swamped since 01:12, and nearly full.**
- *Seen:* tests failed for no reason in CalicOS: the shell test three times, three parts of the SSH client's. In the pictures the whole virtual machine stood still for more than a minute
- *Cause:* an ffmpeg of another session (Steve's films) wrote one file without an end, 1.3 TB at 40 MB/s. The disk is a mechanical one, so everybody else waited 50 to 70% of the time. That virtual machines stand still because of it is *probable*, not proven
- *Settled:* that session stopped it itself at 08:00, 1.5 TB are free again. 93 GB were left
- *Own mistake:* I had seen that ffmpeg at 06:27 in the list of processes and didn't ask what it does. Slow builds (12 minutes instead of 5) were a sign too
- *Test improved:* `shell_vm.py` waits until each question and the list of suggestions are on the screen, and no longer for a fixed time
- *Consequence:* failures between 01:12 and 08:00 that nobody could explain are worth one more run

**1 Jan, 07:45. In main: a file can be saved beside one with a longer name that begins alike (known problem 97).**
- *Found* by the ring 3 tests: a program didn't start after another one had been ended while it compiled. The cause was in our FAT code, since 29 December, on both computers
- *Repaired:* the short name of a long one always has a number. Works on disks that have the old names too
- *Tests:* new part `short` of `storage_vm.py`: the system before fails 17 checks, now all pass, and Linux reads the same files. Seven more parts of the storage test, 25 of 25 start-up checks, Recycle Bin, old disks, updating and switching systems. Codex's review found no fault in the change
- *Not tried:* a stick written by this system and read by Windows
- *Next:* the SSH client's repairs (22 findings), whose last two tests are running

**1 Jan, 06:50. In main: known problem 96, a small variable compared with a constant that doesn't fit into it.**
- *Repaired:* `if (b<256)` with a one-byte `b` in memory was false. Now the variable is extended first
- *Tests:* 2434 new ones and the 7349 from before pass. In the whole system only `DocRecalc` and `DocRecalcXY` change; the kernel is the same byte for byte but for its compile time. Full build, 11 usual test programs, 25 of 25 start-up checks
- *Not built yet:* this together with the log's repairs of 06:33. They share no source file. The next full build has both
- *Going on:* disk flushes, pulled-out USB sticks, ring 3, SSH client (final tests), graceful shutdown. SQLite and RISC-V are paused

**1 Jan, 06:33. In main: the repairs of both reviews of the logging.**
- *Repaired:* 17 of the 18 findings. The serious ones: a crash's own line could be refused although its record was then cleared, one blocked file stopped all others, and "stopped" was written although the last save had failed
- *New:* `Start.TXT` can say "incomplete": the computer was stopped, but something didn't get to the disk. The next start tells it
- *Left:* number 10 of the second review. The limit on lines per second gives a little too much back after a wait of more than a second
- *Tests:* a full build together with the new compiler. Six parts of `log_vm`, 25 of 25 start-up checks, shell, ring 3, memory, storage. Not tried: a real disk whose save fails, two processors crashing at once
- *Problem 96 (compiler):* 2434 tests pass. Only two functions of the system change, both for showing documents; the kernel is the same byte for byte. Its usual tests are running
- *Waiting for this merge:* graceful shutdown and disk flushes, which change the same file

**1 Jan, 05:50. In main: the compiler's repair for the result of an assignment (known problem 95).**
- *What was wrong:* eight faults in one corner, all from TempleOS. Wrong values in `a=b=0`, bytes overwritten behind a small variable, the wrong element in `i=k+p[i]`, a crash with a large constant
- *How it was found:* one by the program session, the others by my tests and by Codex reading the repair three times. My first version was wrong, see 04:20
- *Tests:* 7349 checks; a full build; 19 test programs, 25 of 25 start-up checks. The loader's test needs more than its 15 minutes when four machines run, so it ran in two parts
- *In the system:* the machine code of about 40 functions changed, nearly all got shorter. Each of them uses the result of an assignment
- *Not done:* on the computers. That comes with build 9
- *Next:* known problem 96, a constant that doesn't fit. Written, its tests come next

**1 Jan, 04:20. The compiler repair was not right yet. It is corrected, and a second old fault is known (96).**
- *My mistake:* the first repair handed on only what fitted into the variable. `a=(b*=3)` with `b` at 200 gave 88 and not 600, and the guide to the language says the whole value counts. My 5719 tests used only numbers that fit. Codex saw it while reading
- *Now:* the whole value, wherever the variable is. 6837 checks pass; the compiler before fails 2048 of them. Also repaired: `i=k+p[i]` read the wrong element when `i` was in a register
- *New, known problem 96:* `if (b<256)` with a one-byte `b` in memory is answered wrongly. Old too. It gets its own branch, because old programs may count on it
- *Doing:* full build, comparison of the machine code, a second look by Codex. Then the usual tests and the merge
- *From 02:45 to 04:00 nearly everything stood still:* eight side jobs together used up the allowance of five hours. Since then four run at a time: disk flushes, USB removal, logging, ring 3. Shutdown, the SSH client, SQLite and RISC-V wait, with their work saved
- *Ring 3's second review is read:* 12 findings, seven to repair before the merge

**1 Jan, 02:43. The compiler repair (known problem 95) passes its tests on branch `claude/assign`; not merged yet.**
- *Three faults, not one:* wrong width, whole numbers mixed with F64, and a result marked as unused (`a=(*p|=1)`)
- *Tests:* 5719 checks; 1854 fail with the compiler before, none after. Built with itself three times, the second and third are the same
- *In the system:* 31 differences in the machine code of 496 files. Some are addresses the comparison doesn't recognize; the others (among them DocRecalc, PartPlan, CPURep, the SSH terminal, R3May) are still to be looked at one by one
- *Still to do before the merge:* that look, a full build, smoke and the usual tests
- *Second reviews, all back to their jobs:* USB removal (9 to repair before the merge), logging (8), disk flushes (6), SSH client, shutdown. Ring 3's second review is in `~/upd/codex/r3rev2.md`, not read yet

**1 Jan, 02:15. Second reviews: nothing merges on its first "done". The compiler fault is proven and wider than reported.**
- *Compiler (known problem 95):* beside the wrong value it can overwrite the bytes behind a small variable, shown in QEMU. A repair is written and compiles; tests next
- *Graceful shutdown:* works in its tests, but Codex found 24 faults by reading. The serious ones: it can hang before the countdown, end a program in the middle of a file, lose unsaved text in a tab that isn't in front, and reset at once when Ctrl-Alt-Del is held. All back to the job; not merged
- *SSH client:* of the 13 earlier findings 8 are repaired, 5 only partly; 9 smaller faults. Back to the job
- *Disk flushes:* 13 findings. The batching of the log files often doesn't batch: two flushes for each small log are left, which is known problem 93 itself. Seven go before the merge, four into a second round
- *Sign-up sheet:* older copies in the worktrees passed jobs that had waited longer; all jobs use `~/bin/vmslot` now
- *My slips:* a test script started the wrong way, and then refused by an old limit of two machines in `tools/tests/sqlite/vm.sh`. Half an hour lost

**1 Jan, 01:44. The sign-up tool is repaired after a review; a compiler fault from the program session (known problem 95).**
- *`tools/vmslot.sh`:* Codex reviewed it because my first version had deadlocked the builds. 14 findings, all true, all repaired. The ones that mattered: a lock that couldn't be had still let the command start; ending the tool left its command running with the place given away; a ticket of a dead job with a reused process number could block every build; `places 0` stopped all runs; the whole-computer sign-up could pass waiting builds and started although a machine was still running
- *Its test:* `tools/tests/test_vmslot.py`, 12 checks on a sheet of its own, no machine started. Old copies in the jobs' worktrees and the new one were tried on one sheet: never too many runs, never two builds
- *My slip, caught before it went live:* my draft took the build script's own lock, the fault of last night again
- *Program session, note 10:* the compiler fault above. *Note 11:* when its branch `claude/commodore-disks` is merged, `ExOldDisk` in Explorer.HC should also take .D64, .D71 and .D81

**1 Jan, 01:33. The end of memory is repaired (known problem 94), with six review findings in the memory mapping.** In main, for build 9.
- *The repair:* one place at the start of the page table set-up, for BIOS and UEFI starts. Reserved ranges no longer count for the end of memory; never below 4 GB. Device windows above the end work as before (the test's NVMe window is at 512 GB)
- *Codex's six findings were all true:* a 2 MB page stayed cached when the table for its split couldn't be had (build 8 left 6 such pages, now 0); adjacent usable ranges counted as mixed; zero-length ranges; page tables cleared before checking they fit (a machine with memory at 5 TB never reached the desktop, now it starts with less); the BIOS list that stops at 47 entries now says so; the ring 3 message names its limits
- *Tests on one build of this source:* `mem_vm` nine cases (four new), `ring3_vm`, `efi_vm`, smoke 25 of 25, and the new `amd_vm` with four processor names under emulation
- *Not done:* the UEFI loader's silent stop at 256 entries. *Not on hardware:* it is start-up code; the HP first, with the watchdog
- *The job's own slip:* for part of the night two of its machines ran at once
- *Also merged:* `CalicOSStdIns` and `CalicOSStaffIns` are removed (Steve said yes): they installed the removed personal account from paths on Terry's computer. Build and smoke passed

**1 Jan, 01:23. The link checker finishes, and seven more notes from the program session.**
- *Link checker (`LinkChk`):* it never finished on the help index, because for each of 54 index links it built a whole help index in a new task and never freed it. Codex found the cause by reading and wrote the repair; I read it line by line, built it and ran it in a machine. Now: the help index in 38 ms, the whole help folder (1,634 links) in 0.6 s, 0 bad, 4 address links honestly "not checked". A test page with two good and two bad links gives 2 bad. Checking a link no longer runs the code of an address link. In main
- *Still wrong, old:* the line number it prints is one less than the editor's line
- *Notes 3 to 9 of the program session* (its copy: `docs/progress/PROGRAMS-OS-NOTES.md` in its own branch, not pushed):
  - 5, an existing fault: Files starts the music player with `...Run"` and `Exit;` on two lines; the second line can arrive in the program as typed keys. One line works. The same in the line that opens old disk images. Passed to the ring 3 job, which is rewriting both starts
  - 3, 4, 6, 8, only when its branches are merged: load the screen saver at start-up with a Start menu entry (and maybe swallow the key that ends it); the chat under Start > Programs; the Atari 2600 under Start > Games, and Files could open .A26 with it
  - 7, for information: its database window waits for the grid and controls (16b) and for SQLite in ring 3 (11b, 11c)
  - 9, for information: `PopUpPickFile` took 6 s at 640x480 and 42 s at 1920x1080 in QEMU without KVM. Not measured on a real computer. It grows with the number of pixels, so worth a look with the video work
- *Its earlier note 2* (no ring 3 program in QEMU without KVM) is known problem 94; the repair is being written

**1 Jan, 00:39. Terry Davis's contact details and nine essays are out** (Steve said yes on 31 December). In main, for the next build.
- *Removed:* his street address, phone number, e-mail links and photo link in the About page; the same data where examples and a test used it; nine essays (Strategy, Charter, WhyNotMore, StdCalicOSPC, BlkChain, Demands, Reliability, CutCorners, NewASCII). His name and the credit for TempleOS stay
- *Credits* is rewritten as a short factual page instead of being deleted: 27 pages link to it and it credits others
- *Facts moved:* how RedSea keeps files (from two of the essays) is now on the RedSea page
- *Tests:* unit tests, a full build, smoke 25 of 25, the document test. 13 links changed; the system's own link check found 0 broken links on three pages and did not finish on the help index (it doesn't finish on main either: open)
- *For Steve to decide:* "in his own words" on the About page (schooling, jobs), a demo page with his birth date and names of colleagues, the name "Terry Davis" in one example, his personal example account
- *Also tonight:* Steve asked for a graceful shutdown (log, dimmed screen and a box with a countdown, programs and disks closed in order), the power button, and power options in the Control Panel: a job is building it. Codex reviewed logging, memory mapping, the new ring 3 calls and the SQLite speed changes: its findings are with the jobs that own the code

**Earlier days:** [2026-12-31](LOG-2026-12-31.md), [2026-12-30](LOG-2026-12-30.md)
