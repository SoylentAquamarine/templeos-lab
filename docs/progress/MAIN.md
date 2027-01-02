# Progress: main roadmap work

## Now (2 Jan 2027, 13:11)

**In short.** Build 15 of 0.1.4 is released: in main, and on the HP, the MacBook and the HP 17 laptop. It passed the full series (168), VirtualBox (123 checks) and all automatic hardware tests.

**Next**
1. Build 16: the full series (171 steps) has just begun. In it: the whole Command Prompt, the dictionary of our own, BIOS start repairs, small repairs. Then VirtualBox and all computers. It is meant to become 0.1.5
2. The HP's own starter: trial starts on the real HP. "For good" comes after a look at the results. Then the new loader on the MacBook
3. After build 16: the compiler's old faults, unit tests as a fixed step, sound under load
4. Accounts (13): the login screen is in tests. IPv4 upgrade (15a): TCP, UDP and ARP are translated, next they are connected to the drivers and the firewall
5. What only a person can hear or feel is listed as not tested (Steve, 2 January)

**No longer part of the core** (Steve, 1 January, 23:00): the live USB and the installer. They are used as tools for the rest

**Helpers with a model (note 66, full speed until Sunday, 7 pm):** on Opus: compiler, kernel and sound, the HP's starter, accounts (13), the IPv4 upgrade (15a), ring 3, the scheduler. On Sonnet: the Command Prompt, a part of the IPv4 upgrade, the word list (note 67). Codex reviews. Paused: RISC-V

**Waiting for Steve, no hurry:** all questions are in [the roadmap](../../ROADMAP.md#questions-for-steve) since 2 January. Steve answers them there

## Log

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

**31 Dec, 22:45. Build 8 (be7c7d9) is on the HP and the MacBook, and in main.**
- *In it:* the repair for ring 3 on AMD, the MacBook's sound, SSH out (reviewed), logging, the second round of the storage review, ring 3 parts and sound, only usable memory mapped cached
- *The HP's crash is gone:* twelve steps, ring 3 programs with 4, 64 and 384 MB, and the memory part of the hardware test all passed on the HP. Known problem 89 is closed
- *Tests in QEMU:* 16 usual ones, 11 parts of the log test, rounds 47 to 49, constants, after errors, 4 slot tests, power cuts on 4 kinds of disk: all passed
- *VirtualBox: not clean.* The machine that runs from USB failed 2 of 5 runs, build 7 none of 4. Cause: confirmed saves on USB and the log's regular writing together (new known problem 93). The HP and the MacBook don't run from USB, so they got build 8 anyway
- *My mistakes on the way:* the log test ran out of my time limit as one piece (its parts pass); my script didn't find the log test's parts and later the VirtualBox test; the VirtualBox test's memory check was the old one
- *Not done:* three restarts on both (a USB stick is in each), everything a person must see or hear. So still no 0.1.5
- *New known problem 94:* no ring 3 program on AMD machines with a reserved range up to 1 TB
- *Sign-up sheet:* `tools/vmslot.sh` for every virtual machine and build, rules in AGENTS.md (Steve asked for it)

**31 Dec, 20:38. The cause of the HP's crash is proven** (known problem 89).
- *What it is:* `sysret` on AMD doesn't set the ring 3 bits of the stack selector, our setting (STAR) left them out. Every program that made a system call ran on with a wrong selector until the next interrupt
- *The proof:* twelve small steps were written for the HP. Steps 1 to 9 passed. Step 10, a CLI after a system call, restarted it with the same hardware error as in the afternoon. That was the prediction
- *Repair:* 0x6B instead of 0x68, merged into the branch for build 8, with the mapping repair (only usable memory is cached)
- *A second fault, found through a note of the program session:* on AMD machines whose memory map has a reserved range up to 1 TB (QEMU without KVM shows it), no ring 3 program starts: the end of memory is taken too high. Cause found, repair not written. The HP isn't hit
- *Tokens:* Steve asked at 20:32 to save until about 23:05. Four side jobs are paused with their work committed; checks every 30 minutes

**31 Dec, 20:29. The SSH client is reviewed and in the branch for build 8.** Codex refused the review ("can't look for ways to attack"), so a second Claude job that hadn't written the code did it.
- *Result:* no way found for a server to write outside our memory, get past the host key check or run something through the terminal
- *11 faults found and repaired,* with tests: a quiet terminal died after 30 to 40 seconds; a stopped connection kept one of the four network places for good (older code, it hit every network program); a stranger's version line went into the SSH server's log as document commands (older code); others smaller
- *Changed along the way:* `Net.HC`, `NetCmd.HC`, `NetTCP.HC`. Build 8 gets the updater's tests before it goes anywhere
- *Not checked:* real computers, sessions of hours, two windows at once, servers other than OpenSSH

**31 Dec, 20:00. Two notes from the session that writes programs** (it sent them directly; its copy is in its own `docs/progress/PROGRAMS-OS-NOTES.md`).
1. *When its branch `claude/music-mp3` is merged:* Files opens only .MOD with the music player (`ExSong` in `Adam/ABlkDev/Explorer.HC`). The player will play .MP3 too, so Files should open those as well. Waits for that merge
2. *Solitaire and Minesweeper open an empty window and end in QEMU without KVM,* on build 7. Not verified here yet. It may be the same fault as the HP's (known problem 89), and then it can be studied on this computer. Passed on to the job that looks for that fault

**31 Dec, 19:40. A real power cut test, and what it says.** The new test (`cut_cache_vm.py`, on its branch) records every write, cuts after each one and loses what the disk wasn't told to write down.
- *Build 7 on SATA, NVMe and IDE:* 0 damaged of 85,179 cuts. The safety we claimed is real there
- *Build 7 on USB:* 2623 damaged of 3237. Build 8's repair: 0 of 2941
- *The test tests itself:* a kernel that never tells the disk to finish fails on every bus
- *Next:* the same safety with far fewer of those orders, so that files are written faster

**31 Dec, 19:17. The MacBook's sound card plays.** With the repaired driver, loaded for a try until the next restart. First a script looked only: the card had stopped with an error while reading its list, which fitted the suspicion. With the new driver the error is gone and the position moves. It comes with build 8. A person still has to listen (known problem 91).

**31 Dec, 19:13. The HP's crash comes from ring 3, not from memory** (known problem 89).
- *The test:* 27 small steps over the network, each address written to the disk before it was touched. All 400 MB passed. The first ring 3 program, with only 4 MB, froze the HP. The watchdog brought it back after five minutes
- *What it means:* games and programs in ring 3 aren't safe on the HP yet. They passed everywhere else, but those computers have Intel processors
- *Mistake in our way of working:* today's ring 3 went onto the real computers without one ring 3 program being started there. The hardware test does that from now on
- *Next:* finer steps for the start of a program, and reading the code against AMD's manual
- *Slow files explained:* the disk is told to write everything down about 1500 times for one file of 64 MB. Two are enough. First comes a better power cut test: the one for normal disks never lost anything from the disk's own memory, so it proved less than we thought

**31 Dec, 19:05. A second session develops programs, with Steve's Linux laptop.** It leaves notes for this one in the OS section of [the roadmap](../../ROADMAP.md). This session still stays off the laptop.

**31 Dec, 18:51. The SSH client is written (roadmap 19, first piece).** On its own branch, not merged yet.
- *What it does:* a terminal on another computer, single commands, copying files up to 16 MB, a key of one's own. bash, vim, htop and tmux work in it. The first screen of Claude Code is drawn right; more wasn't tried
- *Tests in QEMU, one full build:* its own test with 37 kinds of broken answers, our server with OpenSSH, start-up, ring 3, command line: passed
- *Next:* a security review by Codex, then build 8 or the one after. Not tried on the HP or the MacBook
- *To know:* the key file has no password. Whoever has the disk can use the key

**31 Dec, 18:29. VirtualBox passes with build 7: 123 checks, none failed.**
- *All failures of the first run were the test's own mistakes.* It looked too late for the mouse, closed the menu itself, and took names like BS_ERROR for errors. The stopped list of ring 3 programs was only slow
- *Why slow:* CalicOS tells the disk to write everything out after nearly every write. That may be why files are written slowly on the real computers too
- *Honest limit:* on most of these machines VirtualBox skips that writing out, so they say nothing about power cuts. One machine keeps it and passes
- *Before 0.1.5:* the HP's memory fault, the MacBook's sound, three restarts on both

**31 Dec, 18:23. The Linux laptop is out of the project** (Steve). Nobody connects to it. The plan for Claude over SSH uses the ThinkStation instead. No running job used the laptop.

**31 Dec, 17:47. The hardware tests over the network work, and found a real fault on the HP.**
- *Passed on the HP with build 7:* processors (8), devices, clock, sound driver, numbers, SQLite, and all file tests
- *Failed:* memory. A program that takes 384 MB restarted the HP (known problem 89). The file check reports eleven old folders with a harmless wrong entry (90)
- *Not run:* the three restarts. The MacBook gets everything except the memory test
- *VirtualBox, first run since 27 December:* CalicOS starts from BIOS and UEFI, from SATA, NVMe and USB. Not a pass yet: a side job is finding out which failures are the test's own
- *What this means:* 0.1.5 waits for the memory fault

**31 Dec, 17:10. Build 7 is on both computers.**
- *Tests on this exact build:* all twelve usual tests, the new constants test, attack rounds 30, 41, 43, 44, 45 and 46
- *New on the computers:* pointer, version, USB eject, memory repairs, help, no window text in the start-up log, and the hole from round 43 closed. The HP itself says "0.1.4, build 7"
- *Network after starting from a USB stick:* tried in QEMU with the old and the new build. Old: no driver. New: online
- *Review of storage, updater and loader:* six faults repaired in its branch. The worst: deleting a folder with certain foreign letters could empty a drive; files on USB sticks could break in a power cut. Codex looked at the repairs and found gaps, so there is a second round before build 8
- *The new start-up loader:* the review says ready for one try on the HP with Steve there and a stick at hand, with the version from build 8
- *A fault found on the way:* after some typing mistakes the next line in the ring 3 command line failed. Repaired for build 8

**31 Dec, 16:42. Attack round 43 found a hole in the walls. Build 7 waits for the repair.**
- *Build 7's tests:* 11 of 12 usual tests and rounds 41 and 42 passed. The memory test with 16 GB ran out of time on an overloaded computer and passed when it ran again. Round 43 failed: the kernel stopped
- *Cause, seen in the registers and repeated with one line:* the compiler works out constants itself, inside the kernel. A check lets only plain sums through, and "to the power of" was among them by mistake. It isn't a sum but a call, and for a program in ring 3 the address of that call comes from the program's side
- *How bad:* one short line in a program stopped the whole system. Somebody who knows how could perhaps do more. Both computers have this fault now. **Don't run programs from people you don't trust,** as before
- *Repair:* powers are left to the program itself. Building now, not tested yet. A new test tries every operator and function in every place where the compiler works out a constant, 1,474 lines, instead of waiting for luck
- *Not the cause of round 30 this afternoon:* the same lines passed when repeated. That one stays open
- *Overload:* seven side jobs with a machine each were too many. They share three places now

**31 Dec, 16:20. Codex read build 7 before it was built: ten finds, most repaired.**
- "Safe to remove" came up after some errors too. Now only when the stick has written everything, or says that it doesn't know the command
- The new tool that clears unused space in our images could have damaged a faulty image. It checks everything first now, with a test for 12 kinds of damage
- A damaged address file for updates was half read. It is ignored now
- Two more ways for typed text into the start-up log, right at the start: given to the logging job
- Left as they are: a program stopped at one exact moment loses a little memory; at less than normal speed a slow step is under one pixel

**31 Dec, 16:14. Build 6 passed everything but can't go on the computers. Build 7 takes its place.**
- *Tests:* build 6 with the memory repairs passed 15 of 15 (rounds 38, 39 and 40). It is in main
- *Refused twice by the HP, nothing was changed there:*
   - First "connection refused". Our update script waited one second for its server, which needs longer on a busy computer. It now waits until the server answers. That may also explain the same failure this morning
   - Then the updater itself said no: build 6 changes `HomeSys.HC`, which both systems of a computer start with. That protection is right. The change was one line of text with the version number
- *Repair:* the old file is back, and a test now says so before a build. Cost: one full test run
- *Left:* one line of the start-up text, behind the picture, still says 0.1.0 until each system has its own start-up files
- *More at once (Steve: "be sure to multitask"):* three new side jobs, see Now

**31 Dec, 16:04. Three side jobs are back: help, download image, API helper.**
- *Tests:* the first build 6 passed 15 of 15. The build with the memory repairs has passed 9 of 12 so far, three still to come, then three attack rounds. Nothing goes on the computers before that
- *Help:* about 45 pages corrected or rewritten, three new ones, and a test that finds dead links, wrong names and old wording. It goes into build 7. Both welcome texts said things that are no longer true; corrected
- *Download image:* a check now searches an image for anything that must not be public. No key or password was found, but 35 other things were: logs from the build, a built-in address, the missing licence notices, contents of deleted files. Repaired in a branch, not built or checked again yet. Unused space is now cleared, which also makes the packed image about a quarter smaller (41.5 to 29.7 MB)
- *Network after starting from a stick:* in QEMU the Intel card stayed off when UEFI had started from USB. A repair is written, not tested yet
- *Before a public download:* the patent and licence question about exFAT is still open (THIRD-PARTY.md)
- *API helper (56):* works with pretend answers, 32 tests. It needs the SDK and Steve's key before it can do a real task

**31 Dec, 15:48. Steve: "yes to logging". Eight faults in the memory code found by Codex.**
- *Logging (37):* the design is approved. Being built in its own branch, step by step
- *Privacy, found while designing it:* the start-up log copied the ends of open windows into `C:/Logs/BootLog.TXT`, with what people typed there. Repaired in the build after build 6, not on the computers yet. Until then nobody should pass that file on
- *Codex's review of today's memory code:* eight faults, seven repaired, not tested yet. The worst: a program ended at the wrong instant could free memory twice; a request that failed halfway kept its memory. One of mine: a joined block of exactly the right size was passed over. The eighth concerns computers with nearly 500 GB of memory only
- *Build 6 (pointer, version, eject):* tried in QEMU, in the full tests now
- *VirtualBox:* the test is written, not run yet. It needs the computer without QEMU for about five minutes

**31 Dec, 15:38. Records caught up; attack round 30 had failed and I had missed it.**
- *My mistake:* rounds 29 to 31 ran on the first memory build. I read 29 and 31 as passed and never looked at 30. It failed: after six of ten groups of lines the machine gave no more answers. The side job for the records found it. Repeated on build 6: passed. The cause isn't known, it stays on the list as seen once
- *In main:* KNOWN-PROBLEMS.md with 77 entries, the change log, attack rounds 1 to 34, what works on the HP and the MacBook, and a test that notices when a record stops
- *VirtualBox and QEMU can't run at the same time* on the ThinkStation: they broke each other's machines from about 15:30 to 15:37. VirtualBox gets a turn of its own when the others are done
- *Pointer, measured in QEMU on build 6:* a slow mouse step is one pixel at every speed setting, it was two at the MacBook's setting. A fast one still goes 132
- *Codex* reviews the memory code since 15:38

**31 Dec, 15:30. Six side jobs started; pointer, version number and eject being built.**
- *Steve, in this chat:* side jobs are welcome, there is a lot of quota that would be lost otherwise
- *Side jobs, each in its own branch, none may merge or touch the computers:* the logging design (37), the records that stopped (52), the help from beginning to end (54), tests in VirtualBox (45), a check for the download image, without uploading (51), a second look at storage, updater and loader
- *Pointer (50):* a fault found in the source. In mouse mode the slowest step was multiplied by the speed setting. The MacBook's is 2, so the pointer moved two pixels at least. Not proven that this is all: at its start the trackpad was in touch mode, which takes another way. The kernel now keeps the last 1024 movements in memory, so that a real hand's movements can be read afterwards
- *Version (54):* it stood in eight places of the system, now in one. Until 0.1.5 it says "0.1.4, build 6"
- *Eject (49):* it said "in use" for every refusal. Now it says the real reason, a stick that doesn't know the eject command counts as safe once everything is written, and the start-up log no longer writes to a stick CalicOS didn't start from
- None of these three is tested yet

**31 Dec, 15:26. New notes 45 to 54 read, late. Order changed: core first, windows after it.**
- *My mistakes:* I read the notes only after the update, although the rule is after each step. So I called the new build 0.1.5. It is build 5 of 0.1.4 until it has passed VirtualBox and the hardware tests, its number is right everywhere and it has a change log and an image. The updater on both machines still says 0.1.5
- *Called off:* the Codex job for the CalicOS Tools window (note 34). Its prompt is kept
- *Codex instead, from 15:38:* a review of today's memory code, reading only
- *Next, in this order:* the pointer on the MacBook (50), the number in one place (54), eject (49), the logging design (37), the hardware and VirtualBox tests, and the records that stopped (52)

**31 Dec, 15:22. 0.1.4 build 5 is on both computers: they use their memory above 2 GB.**
- *HP:* 5619 MB more, beside 1481 below. *MacBook:* 1788 MB more, beside 2046. The disk cache (256 MB) lies there now, and what the system uses below went from 245 to 117 MB on the HP and from 260 to 133 on the MacBook
- *Ring 3:* up to 4 GB for each program. Proven in QEMU with 1 GB, not tried on the computers yet
- *Freed memory is joined* when a request would fail
- *Tests:* 15 of 15 on this build. The build before it failed the games test once: the test read a picture that wasn't written to its end. The test waits for it now
- *Tools folder (note 27)* is in. The old `C:/Downloads` was deleted from both computers at 15:25 with Steve's yes. CalicOS refused the normal delete over SSH, because the folder is at the top of C; Steve approved the permanent one
- *Next:* see the entry above; the window job was called off

**31 Dec, 14:59. The MacBook runs 0.1.4 too; ring 3 on high memory; freed memory is joined.**
- *MacBook:* Steve isn't using it and wants it updated together with the HP, without waiting. Updated over the network, it kept the new version after its trial
- *Ring 3 (building, not proven yet):* a program's memory comes from above 2 GB, up to 4 GB for each instead of 256 MB
- *A weakness found by the test for that:* freed memory was never joined again. After many small pieces, gigabytes could be free and one large request was still refused. That is how TempleOS did it. Now neighbours are joined when a request would fail. Being built
- *Large requests* went up to a power of two: 128 MB took 256. Ring 3 now takes them in parts of 16 MB

**31 Dec, 14:49. 0.1.4 is on the HP; memory above 2 GB works in QEMU.**
- *In main and on the HP:* hidden files, typed deletes into the Recycle Bin, Budget, GrModels and Vocabulary in ring 3, and no more standstill when memory is full. 15 of 15 tests passed, round 25 included
- *Budget takes over old files:* tried with a sample in the old format, accounts, colours and entry are right
- *The new loader* is in main, but on no computer: installing it needs Steve's yes
- *Memory above 2 GB:* a pool of its own, for data that asks for it. With 16 GB in QEMU, 14 GB more can be used, filled and checked. The disk cache is the first user: that gives programs about 100 MB back below. Devices got addresses of their own, before that they could have covered real memory. In the full tests now
- *Lists:* Enter chooses and Esc chooses nothing. Esc used to take the marked line. Comes with the memory build
- *Time lost:* about 15 minutes, three builds stopped by lines of mine that the first compiler doesn't take
- *Codex* has no quota left until 15:37. CalicOS Tools as a real window (note 34) waits for that

**31 Dec, 14:22. Hidden files and typed deletes in main; a flaw found when memory is full; three more programs in ring 3.**
- **My mistake:** I merged hidden files and typed deletes to main (a7e0816) and said both attack rounds had passed. Round 25 had failed; I read its result only afterwards. The twelve usual tests and round 26 had passed. The flaw it found is older than the merge, so main stays as it is, but no computer gets it before the repair
- *The flaw:* when memory ran out while a window was drawn, the window manager stood still for three seconds to show the error, then hid that window for good. In that time the memory of ended programs stayed taken, so the next program couldn't start. Now only that one picture is left out. Memory is back after 0.4 seconds instead of 3.2. My first two explanations were wrong; measuring found it
- *Budget, GrModels and Vocabulary in ring 3, by Codex:* work in QEMU. Two new system calls, read closely by me; I added a limit to one. Budget stopped when an entry was saved: "today" read the clock chip itself. That is repaired in the ring 3 library, for all programs. Taking over the files of the old Budget isn't tested yet
- *The loader that knows `Boot`:* passed its 28 cases, and a second Codex, only reading, still found nine problems. The worst: a new version that failed could have been started again and again. Now one marker file decides for the whole disk, and nothing is mixed. All 32 cases pass. Still on no computer
- *Next:* one build with all of it, every test, then the HP

**31 Dec, 13:49. The new pointer is in main and on the HP.**
- *Tests:* all twelve usual ones, and seven attack rounds in a row without a failure since the repair for a full memory
- *With real mouse devices in QEMU:* about 105 pointer positions a second instead of 30
- *Hidden files (note 31):* 22 checks pass. A hidden file stays hidden when it is saved, copied or renamed
- *Typed deletes (note 43), by Codex:* work at the prompt and over SSH. My probe found that after a declaration on the line before, a typed delete was still permanent. Corrected, being built
- *The root of C:* the change happens in three versions, the loader first. Codex wrote that first step. It goes to a machine only with Steve's yes, since a failing loader needs the stick
- *Time lost:* about 12 minutes. A mistake of mine stopped a build, a leftover of it blocked the next one, and a merge collided with a third. There is a script now that stops a build completely. The build itself is about a minute and a half shorter: its last step waited a fixed two minutes for a desktop that is up after 20 seconds

**31 Dec, 13:25. The HP has the new version, and the pointer needed a second look.**
- *HP:* updated over the network in half a minute and kept after its trial. It had run for 99 minutes with the same memory in use at the start and at the end: no leak. SQLite made 20,000 rows with an index there in 2.4 seconds
- *Its start-up log looked two days old.* It isn't: with a stick in the HP the log goes to the stick
- *Pointer (note 28):* drawn by itself 133 times a second in my first test. Codex then found that the test moved it with a function call, and that a real mouse would still have moved only 30 times a second. Right. Repaired with five smaller points, and the next test uses a real mouse device
- *A task without memory* now ends and the machine goes on: one that took 1,790 MB on purpose ended, and all of it was free again. A lock it held can stay locked, though. Before, the whole machine stopped

**31 Dec, 13:17. The new windows, the Start key and the cat are in main.**
- *Tests on this exact build (b28e6ba):* start-up 25 of 25, compiler, memory, SSH shell, ring 3 and the two systems all passed. UEFI, permissions, Files and documents, storage, Recycle Bin and 42 games passed on the build before it, which differs in two small places (the Start menu's first line, the network note)
- *Two faults found by the tests, both repaired.* The start-up test failed 25 of 25: the new Start menu opened with its first line already chosen, so the test's key presses landed one line off. Now nothing is chosen, as before
- *Attack rounds 16 and 17 passed, 18 stopped the machine once and passed when repeated.* Memory was full on purpose, and the network's note could not get any. Nobody caught that, and an uncaught error stops everything. An old fault, and probably what stopped round 6 of 23bc0a6 too, but that is not proven. Repaired for the network note, and shown by filling the memory and calling it. For every other task the general rule is on the pointer branch: a task without memory ends, the machine goes on
- *The pointer (note 28):* the first half works in QEMU
- *Mistakes:* one round of tests started before its disk existed, and one test of mine called a function by a name not known yet. About 5 minutes

**31 Dec, 12:42. The windows are through their own checks; everything goes into one build.**
- *Windows:* tried at 640x480 and 1024x768. Scroll bars in three widths, sizing by the edge and the corner, maximising, Files, the Start menu. Codex reviewed the changes and found nine points, all repaired: two arrangements of docked windows that would have jumped back and forth without end, a held click that scrolled past the pointer, and seven places that still expected the old narrow edge
- *The cat* rides up on the Start menu, seen in the picture. The next picture showed it asleep in mid-air with the menu closed: my mistake, repaired
- *The Windows or Command key* (note 33, written by Codex) opens and closes the Start menu. Terry's pull-down menu moved to F12. Compiled for the first time now, not tried yet
- *The repair of `catch` took four tries.* After the wrong frame came wrong registers, then two saved values that the compiler kept in registers although the file asks it not to. The compiler test caught each of them. Now all thirteen checks pass, tried by compiling the one function inside a running system: 20 seconds instead of a build
- *Tools folder:* only the new updater goes in now, the folder with the version after it
- *Time lost:* about 45 minutes with the `catch`, mostly waiting for builds

**31 Dec, 12:17. Windows with more room, and Codex at work again. Nothing of this in main yet.**
- *Windows (note 25), first pictures at 640x480 and 1280x800:* scroll bars are twice as wide, with a raised slider and an arrow button at each end. Tried in QEMU: one line for a click on an arrow, on and on while held, half a window beside the slider, both ends, dragging. Title bar, menu row, menus, status line and the buttons in Files get their height from the letters. USB icons are on the left under the Recycle Bin
- *Found in the pictures:* a window opened at full width had half its scroll bar and its close button past the screen's edge. Repaired, not built yet
- *Also written, not tried yet:* the scroll bar's size in the Mouse settings, the cat on by default (note 40), the cat riding up on the Start menu (note 42)
- *Codex,* not used since this morning until Steve asked: it reviewed the new memory and error code and found eight points. The most serious is older than CalicOS: a `catch` that handles a second error of its own then went on with the wrong stack frame. Also: the part of memory kept for the system could be used up after all, and memory listed twice by the firmware would have been given out twice. All eight are changed, and tested once the build below is right
- *Mistake:* my first repair of the `catch` gave the wrong frame to whoever took the error. The compiler test stopped at once, safe mode too. Corrected, being built
- *Codex, second job:* the Tools folder in place of Downloads (note 27), finished in its own copy. The updaters now on the machines refuse a list that names `Tools`, so they need two updates: first the new updater, then the folder

**31 Dec, 11:45. Repairs and memory on both machines, SQLite merged.**
- *Attack test:* rounds 3, 5, 6, 10 and 11 to 15 no longer crash. Round 6 stopped once: a background task that saves the start-up log needed memory in the moment the test had filled all of it. It catches that now. Programs in ring 3 can't fill it that far
- *One line went in circles* in ring 3. No crash: Ctrl-Alt-C ends it, and the test now does that
- *HP update:* three tries. First the update server wasn't reachable, cause unknown, its log is kept from now on. Then the updater refused because a small marker file for MacBooks was missing on the HP. Added, and it went through
- *Mistake:* I first blamed CalicOS's firewall, after testing the connection with a wrongly written address. The updater opens the port by itself. The extra rule was removed at once
- *Not tried on the machines:* mouse, keyboard, sound, games

**31 Dec, 11:02. The attack crash found, and the memory limit lifted. Both still being tested, not in main yet.**
- *The crash:* when the code of a `catch` threw an error itself, the same `catch` was called again, deeper each time, until the stack had run through the page tables. With memory nearly full, a plain error message was enough. Now a second error goes to the next `catch` outside. The crashing lines and all of attack round 12 get through for the first time
- *Memory manager:* a small request took a whole large block, so memory ran out while a lot was free. It now takes only its part. The last 1/256 is kept for the main task, because a program that took every byte stopped the whole system (this part is being built)
- *The limit:* CalicOS uses all memory below 2 GB, 2,034 MB in the test instead of 510. Tested in QEMU with 4 and 16 GB, with the HP's gaps in memory, and in safe mode. Not on the HP or the MacBook yet. Memory above 2 GB comes later: some older controllers can't reach it, so each driver has to be looked at first
- *SQLite:* checked again here with other numbers. 500 random statements the same as the original, several tasks at once, a deliberate mistake noticed, the shell's 189 checks. Merged with the repairs above it starts and passes the 25 start-up checks
- *Mistakes:* the memory test compared with a number that no longer fitted in a byte, and my first correction of it did nothing. The SQLite shell test failed 6 checks because other virtual machines were running: it types with fixed waits. Alone it passed

**31 Dec, 10:36. The HP and the MacBook updated over the network.** Steve asked for it at 09:55: no more switching sticks.
- *How:* the new system was written beside the running one, every file read back, then a new start-up loader, then one try. Rehearsed first in QEMU with both disk layouts, also with a broken new system: the old one came back by itself in under three minutes
- *Found by the rehearsal and by looking first:* the updater would have deleted the MacBook's start-up file at the next update; and it refused the HP, whose EFI partition is FAT16. Both repaired before anything was written
- *Tested:* on the machines only that they start, stay up, and have disk and network. Nobody has tried mouse, keyboard or sound there yet
- *Memory, Steve asked about a leak:* none visible. The system needs 180 to 195 MB right after starting. The MacBook used 189 MB after 13 hours and 195 MB fresh. A log runs every 10 minutes. (Corrected 10:41: the 5 KB for each SSH connection first noted here came from the measuring script, which defines three functions each time. A plain connection leaves 56 bytes)
- *Mistakes and time lost:* the HP's previous loader was not backed up, because an old file had the backup's name. A newer one that has started the HP before is kept there instead. A build I stopped left its virtual machine running, which held up all builds for 8 minutes
- *Attack test:* still fails. Now reduced to six lines: memory nearly full, then a definition that goes in circles

**31 Dec, 09:44. Attack test: three of six new runs still stop the system.** In QEMU only.
- *Repaired on `claude/ring3`:* with memory full, a small request crashed the whole system instead of giving an error (old kernel bug). Shown before and after
- *Runs on that version:* 7, 8 and 9 pass; 3, 5 and 6 stop. Run 3 was expected to pass with this repair and doesn't, so there is another cause
- *Usual tests on it:* command line, start-up 25 of 25, loader, compiler, ring 3 and storage passed; the games are still running
- *Decided:* not merged until the cause is known

**31 Dec, 09:24. The repairs of those holes are in main.** In QEMU only.
- *Passed:* the full build, start-up 25 of 25, all compiler and loader tests, ring 3, permissions, documents, all 42 games and programs
- *Attack test:* seeds 1, 2 and 4 passed. **Seed 3 still stops the system** at one of its broken lines; being looked for now. So the advice about programs from people you don't trust stays

**31 Dec, 08:55. Attacking the ring 3 command line found real holes; repaired on `claude/ring3`, the full tests are running.** Not in main yet. Until then: don't compile or run programs from people you don't trust.
- *The worst:* a text with a document command in a source ran in ring 0 when the compiler reported an error there. Proven with a harmless file. It concerns every program for ring 3, not only the command line
- *Memory:* a few hundred `(` in a row, too many starting values for a `union`, or sizes that wrap around overwrote the system's memory. Very deep nesting ran off the stack
- *Hangs:* `#define A A`, a class that is its own base
- *Keys:* control characters in printed text acted as key presses (Save As, File Manager)
- *Now:* ordinary error messages. About 4,850 broken lines and 4,000 damaged modules in QEMU, no crash. New test: `tools/tests/shell_fuzz.py`
- *Mistakes and time lost:* the first repair for deep nesting nested deeper itself, to print its message; an address above 2 GB counted as negative, so no line ran for two builds; the test itself didn't start at first

**31 Dec, 08:02. The command line in ring 3 works with files, in main.** In QEMU only.
- *Looking:* `Dir`, `Cd`, `Type`, and `#include` from the folder it is in. Never anything in a folder `etc` or `ssh`, or a file `Keys.…`, on any drive
- *Changing:* `Copy`, `Move` and `Del`, one file at a time. The system asks each time with the whole names, No first; only `Del` in the command line's own folder doesn't ask. System folders, `C:/Home` itself, `C:/Programs`, `C:/Games` and other programs' data are refused without asking. `FileWrite` only in its own folder
- *Tests:* 85 lines and 8 questions in `tools/tests/shell_vm.py`; start-up 25 of 25, loader, ring 3, storage and permissions on this version. Compiler, documents and all 42 games and programs on the version before the last small changes (copy messages, `Dir`)
- *Found on the way:* `#include` could have read a key file from the folder one is in (closed before the merge); "Copying …" took a `$` in a file's name for a command (old, repaired)
- *Mistakes and time lost:* a repaired warning in `Dir` used one name twice, so the command line didn't compile; its test noticed. Two more builds
- *Left:* whole folders, `Ed`, completion and help

**31 Dec, 06:58. The command line in ring 3 shows answers and goes on after a crash, in main.** In QEMU only.
- *Works:* `5*5;` prints its answer as the ordinary one does, `ans` too. A fault, endless recursion, a missing function or Ctrl-Alt-C ends only the line; variables stay. Typed with real key presses in the test
- *Tests:* the full compiler and loader tests, 25 of 25 start-up checks, ring 3, permissions, documents, all 42 games and programs, 40 lines in `tools/tests/shell_vm.py`
- *Mistakes and time lost:* the test sent its keys to another window; on a fresh system every line said "File not found", because a folder was missing. Both repaired before the merge

**31 Dec, 06:27. A first command line in ring 3, in main.** `R3Shell;` opens it, `exit` ends it. The ordinary one is as it was. In QEMU only, with prepared lines, not typed by hand yet. [Plan](../ring3/COMMAND-LINE.md)
- *How:* the compiler keeps its names from line to line, and the loader adds each line as a small module to a program that is already running
- *Works:* variables, functions, classes and defines from earlier lines; a mistake or an exception ends only its line. About 6 ms a line, 0.2 s to open
- *Not yet:* a fault or Ctrl-Alt-C ends all of it; a sum doesn't print its answer; no files, completion or help; damaged modules not tested
- *Tests:* 25 of 25 start-up checks, UEFI, compiler, ring 3, all 42 games and programs, and the new `tools/tests/shell_vm.py`. The loader, permission and document tests passed on the build before the last small change
- *Mistakes and time lost:* one change let every program take the address of an imported function, which a compiler test refuses; it is only for this command line now. One more build

**31 Dec, 05:30. FAT: a file that gets shorter can give back its clusters, in main.** `FAT32ShortenClus`. In QEMU only.
- *Why:* SQLite's step 16 found that a full disk could stay full, because a shortened database kept its space. SQLite uses the new function once main is merged into its branch
- *Tests:* four new checks and Linux's disk check afterwards, all storage tests, 25 of 25 start-up checks, UEFI, permissions, ring 3, and all 42 games and programs (X-Caliber too)

**31 Dec, 05:12. Programs can ask to read a folder, in main.** In QEMU only.
- *In the source:* `#needs read "~/Music" "to list your songs"`. Only that folder and those in it, only reading; the window shows the whole path; one no is enough until the program starts anew
- *Nobody is even asked* for the system's folders, `C:/Home` itself, `~/Ring3`, whole drives, or names that FAT could read as another one (`~`, a dot or blank at the end)
- *Tests:* the full compiler and loader tests, 25 of 25 start-up checks, permissions, ring 3, documents, 41 of 42 games and programs. The one was X-Caliber
- *X-Caliber:* it sometimes didn't close (3 of 8 times), also on the image from before this change. It read all waiting keys at once and the next one took the place of Esc. Repaired: 8 of 8. Only that game was run again after it
- *Mistakes and time lost:* the first version asked again for every file, and left the `~` out of the name it showed; one build

**31 Dec, 04:29. Settings > Programs, in main.** It lists what programs may always do and takes it back, also for programs that are running. In QEMU only.
- *Tests:* 25 of 25 start-up checks, UEFI, permissions (asked, always, taken back, asked again), ring 3, documents, all 42 games and programs
- *Next:* asking to read a folder. Only reading at first: a document a program writes could hold a button that runs in ring 0 when it is clicked

**31 Dec, 04:10. Programs ask before they use the network, in main.** In QEMU only.
- *In the source:* `#needs network "to fetch the forecast"`. The spelling was still open in the plan; this is the example from it
- *The window:* don't allow (ready under Enter), once, or always. *Always* goes to `C:/etc/allowed.txt` with a checksum of every source of the program, so a changed program is asked again. After three times no it isn't asked again until it starts anew
- *The firewall still decides where a program may go.* A yes makes no rule; the program is told why it can't connect
- *Closed on the way:* saved settings are compiled into a program, and two programs could share a file of them, so one could have put code into another that is allowed more. Each program now has its own
- *Left:* the dimmed screen behind the window, the page in the Control Panel, a person's files, administrators (with accounts)
- *Tests:* 25 of 25 start-up checks, UEFI, compiler, documents, ring 3, the whole updater test, all 42 games and programs, and the new `tools/tests/allow_vm.py`
- *Mistakes and time lost:* asking why a connection failed brought the question up a second time; X-Caliber broke because I used a letter that isn't allowed in file names; two includes without their full path cost one build. All repaired before the merge

**31 Dec, 03:34. A mistake of mine from an hour ago, repaired in main.** The new mark for documents from files used the same bit as "Esc means Cancel" in three question windows. Those use only plain numbers, so nothing was seen to go wrong. Start-up checks, UEFI, documents and ring 3 passed again.
- *Being built:* programs that ask for permission, with the network as the first thing to ask for (branch `claude/ring3`)

**31 Dec, 03:24. Opening a document can't run code any more, in main.** In QEMU only.
- *What was wrong, shown on the build before:* the values in a document's commands are Calico C, and ran in ring 0 as soon as the document was opened. TempleOS works that way
- *Now:* in anything read from a file they can only be numbers, texts and colors. All 877 documents and sources that come with CalicOS open as before, none of their commands refused. What the system prints itself may still use names
- *Still so:* a macro in a document runs in ring 0 when someone clicks it
- *Tests:* 25 of 25 start-up checks, UEFI, the new `tools/tests/doc_vm.py`, ring 3, compiler, old computers' disks, all 42 games and programs
- *Next:* a program says what it needs, and the system asks (11c)

**31 Dec, 03:09. Ring 3 is in main: 36 of 37 games, and Eyes, Logic, Span, Strut and TimeClock.** Started from the Start menu, the menu of games or the file window. All in QEMU, nothing on the HP or the MacBook.
- *New for programs there:* full color, saved scores, controls, typed answers, and a folder of their own for files (`~/Ring3/Files/NAME`). They reach no other files, except to read what lies beside their source. What they save opens as plain text
- *Not there yet:* To The Front, because it compiles its computer players while it runs, and Budget, Calico Music, GrModels, the music player, OldDisks and Vocabulary. What is typed at the prompt is still ring 0
- *Two holes found and closed:* a source could include any other source while it was compiled, even the SSH keys; and a command hidden in a source ran in ring 0 as soon as it was loaded for compiling. Both are in the test now
- *Still open:* opening a stranger's document in the editor runs its hidden commands in ring 0, as in TempleOS. Shown with a test; the repair is written and works in a first try, and goes in after a full build
- *Old mistakes found on the way:* KeepAway read through an empty pointer; a sprite in Titanium had two wrong bytes at its end (also in the original TempleOS); the compiler said nothing when a file called a function that is nowhere; a second click on the X now ends a program that doesn't listen
- *Tests on one build:* 25 of 25 start-up checks, UEFI, all compiler and loader tests, storage (files), Recycle Bin, 27 ring 3 checks, all 42 games and programs
- *Mistakes and time lost:* I had written "all 37 games" before they had all run; corrected. A full test was stopped halfway because the holes needed a compiler change. BlackDiamond seemed not to close: the test pressed Shift and Esc in the same instant and the game drops that, in ring 0 too

**31 Dec, 01:40. Storage repairs, round 3, in main.** Codex wrote most of it; its last run was stopped by its own provider's safety filter, so I finished and tested it.
- *Repaired:* a power cut while renaming can't lose the file; a gap in a file reads as zeros, not as old data; the updater keeps the old file if writing the new one fails; RedSea drives with a wrong map are refused; FAT12 entries across two sectors; partition chains that run in a circle no longer hang the start
- *Note 22, second half:* a plain USB stick without a `System` folder is no longer taken as C. The old version never came up with one plugged in; now C is the inside disk and the stick is L
- *Found while reviewing Codex's work:* it followed partition chains only forwards on the disk. Partitions made later in a gap would have vanished. Repaired, and in the test
- *Tests, all passed:* 25 start-up checks, five storage tests, old computers' disks, last block, and the whole updater test
- *Not repaired:* files that are open while their drive changes, writing into a damaged chain, long names beyond ASCII, two sticks at once
- *In QEMU only,* not on the HP or the MacBook


**31 Dec, 00:59. The first game runs in ring 3: Tic-Tac-Toe.** On the branch `claude/ring3`, in QEMU, its source unchanged. Not in main yet.
- *What works:* it draws, prints coloured text, follows the mouse and takes clicks. Ctrl-Alt-C ends it and the prompt comes back. A program that reads the kernel's memory, runs in a circle or throws an error ends alone
- *How:* the drawing functions are the system's own sources, compiled into the program. It draws in its own memory and hands the finished picture over; the system never calls into the program. Its text may hold colours but no other commands, because those could run code in the kernel. Compiling takes about 0.15 s
- *The other games:* 17 of the 30 compile unchanged with the new library (sprites, physics, music, menus, several tasks, best scores); nine more wait for a compiler change that is being built. None of these has been run yet
- *A hole found while doing this:* the compiler itself runs in the kernel, and a source can have parts that run while it is compiled. For ring 3 programs that is now refused; being built, not tested yet
- *Also found:* the close button does nothing in a game that never reads keys, in ring 0 as well. A second click will end such a program
- *Next:* run every game, then a full test before it goes into main

**31 Dec, 00:23. Storage repairs, round 2, are in main.** Written by Codex, read and tested here, in QEMU.
- *Damaged drives:* a folder or file whose chain runs in a circle is refused instead of being read for ever; a folder that contains itself no longer makes a search endless; sizes that can't be true are checked before memory is asked for; a FAT32 drive whose second table is switched off is read-only
- *After an error* the program is back in the folder it was in, and the drive is free again
- *Tests on one build with everything in main:* 25 of 25 start-up checks, UEFI, storage (files, power cuts, IDE, damaged drives), old disks, last block, Recycle Bin
- *Left on the list:* files that another task deletes while they are open, a power cut while renaming, the updater's own writing, RedSea's map of used blocks, long names with letters beyond ASCII. Also note 22: a second stick, and a stick without a System folder taken as C
- *Ring 3:* a compiled program and the kernel's own text, math and memory sources now go into one ring 3 program. Not run yet

**31 Dec, 00:14. Storage repairs, round 1, and the compiler's division are in main.** All in QEMU, nothing on the HP or the MacBook yet.
- *What was wrong, shown on the system from before:* cutting the power during a copy over an existing file often left it at 0 bytes or full of rubbish. A file could take the place of a folder with the same name. A long name crashed the program. An old IDE disk that failed to write wasn't noticed, and was never told to empty its cache
- *Now:* a copy or save keeps the old file until the new one is complete. After 33 power cuts at different moments each file was the old or the new one, whole. IDE write errors are noticed and tried again. `A*.TXT` no longer also means a file named `A`
- *Tests:* 25 of 25 start-up checks, UEFI, and storage (files, power cuts, IDE), last block, Recycle Bin. The new test is `tools/tests/storage_vm.py`
- *Left out on purpose:* USB sticks are still not told to empty their cache, since asking can hang some sticks
- *Time lost, about 20 minutes:* one storage check failed twice because of the test, not the code. A growing folder landed between the files that were meant to lie side by side
- *Calico C 0.12:* `-7/4` now gives -1 like other divisions, instead of -2. Every compiler and UEFI test passed (m4 to m7, ccfix)
- *Codex's second round:* nested drive locks, damaged FAT32 and RedSea drives, folders that contain themselves. Read through, now being built
- *Ring 3, first finding:* ordinary programs keep addresses in 32 bits in only two places, strings and `switch` tables. If a program is loaded in the top 2 GB of its own address space, only `switch` needs a change in the compiler

**30 Dec, 23:53. Steve: finish the core OS first.** The storage check has started. The music build is merged: 25 of 25 start-up checks, UEFI, and its own music, disk and sound tests, all in QEMU. Not heard on a real machine.
- *Found by reading, not repaired yet:* old IDE disks: a failed write goes unnoticed, and the disk is never told to empty its own cache. USB sticks: never told either. After a failed write our cache can show what isn't on the disk. Copying over an existing file deletes the old one first, and a copy that fails leaves a file of full size with rubbish in it
- *Found to be right:* saving a whole file on FAT32 keeps the old one until the new one is complete, also when the disk is full; SATA and NVMe empty their cache after every write
- *The notes page is no longer watched all the time* (Steve). It is read between steps

**30 Dec, 23:50. Steve: the Atari work goes to the back.** What is done stays. SpartaDOS disks (by Codex) were already finished and go in with the music player. Everything was stopped for a few minutes on Steve's word, then the rest went on.
- *Kept for later on the ThinkStation, `~/samples`, not in the repository:* over 1,300 real Atari disks from user groups, and 34 MOD songs. The comparison with the real disks was started and stopped, so there is no result yet
- *Codex's check of the music player:* about a dozen real mistakes, nearly all repaired

**30 Dec, 23:43. Merged: game controllers and the old computers' themes** (note 21).
- *Checked:* two-stage build, 25 of 25 start-up checks, UEFI. A new test, `tools/tests/pad_vm.py`, moves a pretended controller and compares what programs see: right behind xHCI, UHCI, OHCI and EHCI
- *Not tried:* a real controller, and the MacBook's keyboard and trackpad with this version. The USB code changed, so on the MacBook it goes in as a one-time try first
- *Found by Codex, repair being tested:* every file saved got up to 511 bytes of other memory after its end on the disk. Inherited from TempleOS
- *Found in the compiler, not repaired yet:* dividing a negative number by a constant power of two rounds down, by a variable toward zero (-5/2 is -3 or -2)

**30 Dec, 23:36. The music player plays; two jobs to Codex.**
- *Checked:* five songs made at random, with every effect, played by our Calico C and by a second version in Python: every sample equal. 300 damaged songs: no crash, no memory lost. The sound recorded from QEMU's sound card was equal too, with another window open meanwhile. Both versions come from the same description, so a real song still has to be heard
- *Changed on the way:* in "Choose a folder" and "Choose a file", Enter now chooses and Esc cancels. Before, Esc chose
- *Time lost:* the new controller test saw nothing for a while. My own mistake: `pi` is the number pi in Calico C, so it can't be a variable's name
- *The session restarted at 23:33.* Nothing lost. The SQLite test went on by itself; its agent has been told to go on

**30 Dec, 23:15. Merged: files from Atari disks.** 25 of 25 start-up checks, UEFI, and its own test on the finished image. In QEMU only.

**30 Dec, 23:08. Files from Atari disks work in QEMU** (note 20). Open an `.atr` in Files and it shows what is on it; one click copies everything to Documents, or every disk in the folder. Text and BASIC programs also get a copy that can be read today. The full build is running.
- *Tested with disks made by the test itself:* single, enhanced and double density, MyDOS folders, damage: every byte right. 400 disks and 1,200 BASIC programs damaged at random: no crash, no memory lost
- *Not tested with a real disk.* The test's disks come from the same description as the reader, so a misunderstanding would not show. Steve's own images decide
- *An outside check was not possible:* I had wanted to compare with two existing Atari tools. Building downloaded programs here was refused by the permission system, so they were removed unused
- *Not yet:* SpartaDOS disks (it says so), and the Modules page
- *Fault of tonight, repaired in the same build:* after a new program, the development window's file list could jump one folder up

**30 Dec, 22:50. Merged: sound in pieces, and HD Audio plays in QEMU.** 25 of 25 start-up checks, UEFI, and the sound test on four cards.

**30 Dec, 22:42. Merged: files at the left, output below the code.** 25 of 25 start-up checks, UEFI, and both games' tests. In QEMU only. Of note 17 only one thing is left: a program that loops forever still stops the system, until ring 3.

**30 Dec, 22:42. First part of the music player: a program can hand over sound in pieces while it plays.** A new test records what the sound card gets: 200,000 samples, every one there and in order, on AC97, ES1370, HD Audio and virtio. The full build is next.
- *Fault found by it:* HD Audio never played in QEMU, though our lists said "Found". The driver didn't clear a flag that QEMU's card waits for. Repaired. The HP and the MacBook have HD Audio too, but whether they had this problem isn't known
- *Choice:* our own MOD player instead of a translation of Micromod. The format is small, and borrowed C is paused
- *A slip of mine:* a branch name was taken, so an edit landed in the main checkout. Moved before anything was committed

**30 Dec, 22:35. Merged: unsaved text kept aside, Ctrl+Z is Undo** (development window). 25 of 25 start-up checks and UEFI. In QEMU only.

**30 Dec, 22:35. Files at the left and output below the code work in pictures** (note 17). They are attached to the window: they move, hide, and close with it, and give their room back when closed. A program that draws gets a tab of its own. The full build is running.
- *Fault found by trying it:* closing the window left a waiting program behind. Its tab is now ended

**30 Dec, 22:28. Merged: reports in plain words** (note 19). 25 of 25 start-up checks and UEFI. In QEMU only.
- *Processors and drives, Memory, USB devices* say what there is: the processor's name, each disk with its drives and sizes, who uses most memory, "Keyboard", "Mouse", a stick's name. The old report is folded under **Details**, and the old commands work as before in a terminal
- *No text cursor* in reports any more
- *Fault found by trying it:* folded parts couldn't be opened in these windows at all, by click or key. Repaired
- *Time lost, about 5 minutes:* a build I stopped had left its virtual machine running, which held up the next build

**30 Dec, 22:27. Development window: unsaved text survives a power cut.** Kept aside every minute, offered at the next start. Seen in QEMU by cutting the power. Ctrl+Z is Undo there now. The real build is running.
- *Fault found by trying it:* the first version wrote "Make Directory" into the middle of the user's program. Repaired before any build

**30 Dec, 22:08. Merged: the development window.** 25 of 25 start-up checks, UEFI, and both games' tests. In QEMU only.

**30 Dec, 22:02. The development window works in pictures** (note 17). Start > Development. New program with an example, F5 runs it in an Output tab, a mistake is a link to its line, and the open files come back next time.
- *A crash ends only the program* that crashed, with a line in red; the other tabs go on. That took a small change in the kernel's crash handler, and holds for programs run from this window only
- *Closing any editor window with unsaved text now asks first.* Until now the X dropped it without a word
- *Not solved:* a program that loops forever without waiting still stops the whole system. That needs ring 3
- *Not yet:* files at the left, code and output side by side, the usual keys

**30 Dec, 21:57. Merged: tabs in the standard window.** 25 of 25 start-up checks and UEFI. The Terminal has them: + opens another, x closes one, Ctrl+Tab goes to the next.
- *Corrected:* the entry of 21:45 said a crash in one tab leaves the others alone. Tried, and wrong: a real crash (a forbidden memory access) stops everything in the debugger. Only ordinary errors stay in their tab

**30 Dec, 21:51. Merged: start-up menu, desktop cat, eyes, USB eject, battery.** 25 of 25 start-up checks and UEFI for all of it together, and both games' tests. In QEMU only.
- *Loader:* M4 51 of 51, M5 134 of 134, M6 141 of 141, starts from SATA, NVMe and USB, and the choice between two systems
- *Installer:* installs to an empty NVMe and an empty SATA disk, and both start alone. First try of it since "press a key" went away
- *USB stick:* its icon writes what is left and lets go of the drives, then says it can come out. Tried with a virtual stick. The stick CalicOS runs from has no icon
- *Battery:* asks Apple's own controller chip, so only on Macs. The way of asking works with QEMU's copy of that chip; the battery's numbers were made up. **Not tried on the MacBook.** Other laptops need ACPI, a large job
- *Desktop cat:* off until chosen in Control Panel. No purring sound yet
- *Time lost, about 10 minutes:* the installer test waited for a terminal that Enter no longer opens on the new desktop

**30 Dec, 21:45. Tabs work** (note 17). Each tab is a task of its own in a shared window: one that ends or crashes leaves the others alone. Open with +, close with x, Ctrl+Tab. Seen in pictures; the real build is running.

**30 Dec, 21:31. Merged: Solitaire.** 25 of 25 start-up checks and UEFI. CalicOS checks 1.89 million things about its rules by itself, 0 wrong. Dragging, undo, a new game and the winning animation were seen in pictures.

**30 Dec, 21:31. The start-up menu waits for its last loader tests.** The build and all checks pass. Four older loader tests still waited for the menu as text and reported "no menu"; they now recognize the drawn one too. Starts from SATA, USB and NVMe pass since then.
- *A mistake of mine:* I had not run these older tests until after calling the menu finished

**30 Dec, 21:29. Written: the cat, the eyes, the USB stick icon.** The cat sits, sleeps, runs, climbs windows and falls off when one closes; it is off until chosen. The eyes are also a short example program. The stick's icon writes what is left, then says when it can come out. Pictures from QEMU only so far.

**30 Dec, 21:18. Merged: Minesweeper, and report windows without PRESS A KEY.** 25 of 25 start-up checks and UEFI. Minesweeper is in Start > Programs: three sizes, a flag with the right button, best times, and a cat that reacts.
- *Tested by playing:* CalicOS plays 900 games by itself and checks about 480,000 things, `tools/tests/games_vm.py`
- *Time lost, about 10 minutes:* the test was started before the settings were loaded. The compiler calls an unknown name "Invalid lval", which hides the reason. The test now shows the system messages when it fails

**30 Dec, 21:06. Merged: VMware's free mouse pointer.** The pointer goes in and out of the virtual machine's window without being caught. QEMU has the same device: the pointer lands exactly where it should, and click, right click and double click work. 25 of 25 and UEFI. Not tried in VMware itself. A real computer is never asked for it.

**30 Dec, 21:17. The start-up menu's loader passes all 51 cases** of the comparison with the old C loader. Large letters on the cats' background, arrow keys, a visible countdown, and an orange bar that fills in the time the last start took. The last full build is running.
- *Found on the way:* the black strip above the cats was the kernel clearing the memory of an old VGA screen. Gone
- *Learned:* a `switch` can't be used in UEFI programs. The compiler refused without a reason; it now says why
- *Time lost, about 8 minutes:* that comparison waited for the old menu and ran into its time limit. It now compares the text menu, and runs three cases at once

**30 Dec, 20:49. Merged: the taskbar on any side.** 25 of 25 start-up checks and UEFI; with pictures of all four sides, full-size windows, menus, the lock and a restart. In QEMU at 640x480 only.
- *One place says what is free* (`WinAreaTop`, `Bot`, `Left`, `Right`), so nothing works it out for itself
- *Not done:* on a small screen the panels of CalicOS Tools and the Personal Menu can lie over a bar at the right. Not tried on a large screen
- *Time lost:* two builds failed because a name was used before its definition. New `~/quickimg.sh` puts changed start-up sources into a finished image in seconds, so such mistakes show before the five-minute build

**30 Dec, 20:35. Merged: small icons beside the clock.** Speaker with a volume slider and mute, and the wired network. 25 of 25 start-up checks and UEFI, with pictures: with sound, network, a pulled cable, both and neither. In QEMU only.
- *Room for eight.* A part of the system adds its own icon (`Settings/Tray.HC`), and it shows only while that part works
- *Repaired on the way:* the network report no longer knew whether the cable was in
- *Not tried:* the wheel over the speaker, and whether sound really stops when muted (QEMU has no loudspeaker here)
- *Loader for the MacBook:* the new one also starts a system as old as the one on the MacBook's stick (QEMU)

**30 Dec, 20:30. MacBook: clicks work; no cats at start-up** (Steve). The loader draws the cats, and the MacBook's is from 28 Dec 05:14, before the picture was added on 29 Dec. **Update now** needs the new loader as well. If a new loader fails, the MacBook doesn't start, so it gets tried from a stick first.
- *A mistake caught before it ran:* the next trackpad version would have cut the keyboard's messages short and killed the keyboard

**30 Dec, 20:28. The MacBook's pointer moves again.** New kernel installed with Steve's second yes, restarted 20:27. The pointer moved across the screen while Steve tried it. 25 of 25 start-up checks and UEFI in QEMU, which has no such trackpad. In main.
- *The cause was right:* a message was waiting on the mouse channel. Read now, and the movements come from there
- *Not solved:* the switch to touch mode still has no effect, even with nothing waiting. After five tries the pad stays a plain mouse: moving and pressing, no two-finger scrolling
- *Going back:* `C:/KernelMain.BIN.C` is the kernel from before this repair

**30 Dec, 20:21. The MacBook is updated; its trackpad is not repaired.** Steve said yes at 20:03.
- *Update:* old system copied to `C:/Backup-30Dec` and compared (1,049 files), 868 new files written and read back right, one restart into the new kernel as a try, up again in 20 seconds. Rehearsed in QEMU first: today's version starts with the older loader too
- *Steve:* "desktop updated but the mouse is still locked, kb works"
- *The repair of 19:10 was not enough.* The log shows five switches to touch mode, all accepted, all without effect: the pad goes on sending 8-byte mouse messages. One was read from memory: `02 01 00 00`, a click without movement
- *Probable cause:* the pad has a second channel for mouse messages. After our switch nobody reads that one, so a message is left waiting there, and a pad with a waiting message ignores the switch. *New repair,* branch `claude/trackpad2`: read both channels, so the pointer moves in either mode. Not proven until it runs on the MacBook
- *Time lost:* the package tool didn't know the disk mark of a stick image; and I put unpacked files on the rehearsal disk under packed names, so its first start failed

**30 Dec, 20:00. Merged: themes, and the updater.** With both in one build: 25 of 25 start-up checks, UEFI start-up, and the updater's whole test (a false key refused, A to B, B to A, Go back, every file compared). All in QEMU.
- *Updater, not done:* BIOS start-up, power cuts during a whole update, new files in the root of C. The HP and the MacBook need the new loader once first
- *SQLite step 12 repeated here* with other random numbers: 0 differences in about 80,000 result lines, and a deliberate mistake was noticed

**30 Dec, 19:39. Merged: compile errors are noticed.** A start-up part that doesn't compile was silently missing. The compiler now writes file and line to the system log (Start > System > Messages), and a new start-up check fails on it. 25 of 25 pass.
- *Themes, seen in pictures:* Hot Dog Stand, Fluorescent, LCD Reversed. Use and Go back work at once. The first build had red file names on red, a page too wide for 640 dots, and a name question that only took Esc; all three repaired. 30 frames a second at 1920x1080, as before
- *Themes, limits:* the inside of Hardware, Sound, Network and Firewall keeps its own colors where it draws them itself. No picture as background yet
- *Date under the clock (note 8):* looked at on 1920x1080, fine
- *Updater:* about 3 minutes for an update in QEMU, which fetches a few files and copies the rest

**30 Dec, 19:17. Themes written, first build running.** Nothing tried yet.
- *How:* one table with the 21 colors. Windows, menus, desktop, Start menu, Files, the Control Panel and Display ask it, in full color. Text windows have only 16 colors, so they take the nearest two
- *Settings > Themes:* list, sample desktop, Use, Go back, click a part and pick a color, save under your own name. Still to do: patterns, pictures
- *Updater:* its last test stopped after 23 seconds. My test had started two updates at once and took the second one's refusal for a failure. Repaired, running again

**30 Dec, 19:10. Merged: My Computer, Recycle Bin, Esc, trackpad.** 24 of 24 start-up checks and UEFI start-up pass, in QEMU.
- *Recycle Bin:* 21 checks of its functions pass (`tools/tests/bin_vm.py`). Every disk write of a deletion was replayed: the file was always complete in its old place or in the bin. In between it has both names; the next start then removes the one in the bin. Drives that aren't FAT have no bin: Files says so and asks
- *Esc deleted:* at OKAY/CANCEL and YES/NO, Esc chose the first button, so Esc at "Delete for good?" deleted the file. Found in a picture of a test. Esc now means Cancel there and at Move/Copy after dragging. Enter still chooses the marked button
- *Trackpad:* Apple's pads ignore the switch to touch mode while they still have a mouse message to deliver. The MacBook's one 8-byte message fits. Linux repaired the same fault in 2026 (https://lkml.org/lkml/2026/2/13/374). Ours now goes by way of mouse mode, and again when mouse messages come. Not proven on the MacBook
- *Updater:* two more faults found by its test: it stood on a drive letter it had just given back, and its last check read memory instead of the disk. Then my repair didn't compile, and the start-up checks didn't notice. A check for that is still to be written. Being tested again
- *Mistakes and time lost:* the bin's first build refused every file (a kernel function looked up the wrong way), one build. The start-up checks failed once because they opened the Terminal icon, which is gone on purpose. Two updater tests, about 15 minutes, to the compile error

**30 Dec, 18:44. Merged: memory, taskbar, cats.** 24 of 24 start-up checks, UEFI start-up and the new memory test pass with all three together, in QEMU. Not yet on the HP or the MacBook.
- *Memory:* 503 MB instead of 153 MB with the HP's two holes, with 4 GB and 16 GB. The holes stay untouched. Safe mode keeps its 128 MB limit
- *Taskbar:* CalicOS Tools has a button only while it is open. The date is under the time, the bar is 40 pixels high instead of 30, and a click on the clock opens Date and time. Seen at 640x480. Not looked at on a large screen
- *Cats:* the planning chat's two-line repair (`fix/cats-stay`). A start-up that fails wasn't tried
- *Recycle Bin:* a "move" in CalicOS has always been a copy and a delete. The bin needs a real rename, so the kernel gets one, made so that a power cut can't lose the file. Being tested with cut power next

**30 Dec, 18:24. The updater, the HP's memory, and two mice.** Nothing of this is merged yet.
- *Updater:* a wrongly signed update is refused and nothing changes. A real one fills the second system, about 6 minutes in QEMU. It then stopped at the kernel, and the old system stayed in use: installers change the disk's mark wherever they see it, so they had changed it inside the updater's own source too. Repaired, not tested again yet
- *Time lost on it:* four runs, about 25 minutes, to mistakes in my test: a key kept in the repository, the network asked for before it was loaded, a file spoiled that the running desktop needs, and too short a limit
- *HP memory:* the planning chat's cause is right. A new test (`tools/tests/mem_vm.py`) puts the HP's two holes in the memory map. The old kernel gets 153 MB of 4 GB there, and of 16 GB. The repair is written and being built. The 512 MB limit stays for now
- *Found on the way:* a request for memory over about 1 MB is rounded up to the next power of two (from TempleOS). The 37 MB package that failed on the HP this afternoon needed 64 MB in one piece. Not changed yet
- *HP mouse:* works. Recorded while Steve moved it at 17:54: every movement arrived. Before that none had come since the start at about 17:00, so probably nobody had touched it. I first called it the same fault as the Mac's, and once read the wrong USB controller; both were wrong
- *MacBook trackpad:* found at start-up, one short message, then nothing. Whether anyone moved a finger while it was recorded isn't known. Not repaired

**30 Dec, about 17:50. Why the HP has so little memory free. Traced in the source by the planning chat, not tested.** It isn't the disk.
- *The cause:* `BlkPoolsInit` (`Kernel/Mem/BlkPool.HC`) uses only the one usable piece of memory that holds the 16 MB mark, and never more than 512 MB. On the HP that piece ends at 0x0A200000 (162 MB), where the firmware keeps a small ACPI area (Linux's list in `docs/hp-hardware/nic-dmesg-iomem.txt`). So CalicOS gets 16 MB to 162 MB, about 146 MB, and none of the rest
- *The next usable piece is right behind it:* 0x0B020000 to 0x4968BFFF, about 998 MB
- *What to do:* let `total` run to the limit and leave the holes to the loop below it, which already takes only usable pieces. Then raise the 512 MB limit in steps. Find out first why the limit was made: something may still assume one unbroken piece, such as the page tables, the swap of low memory, or code that must stay below 2 GB
- *Test:* QEMU with a memory hole at 162 MB, 4 GB and 16 GB, safe mode, and the same for BIOS. Then the HP, as a try. The MacBook has another map: look at what it gets as well
- *Also:* show used, usable and installed memory in Start > System, so this is seen the next time

**30 Dec, 17:43. A new version can now be tried and goes back by itself.** Merged, for UEFI and BIOS start-up. Nothing uses it until the updater exists.
- *Four whole tries in QEMU, all right:* a good new system reports in after two minutes, stays and starts again; with the power cut during the try, the old one comes back; one with a broken desktop restarts into the old one by itself, after about two and a half minutes. With UEFI and with BIOS
- *Also passed:* 16 loader cases, 27 BIOS cases, 24 start-up checks, and all older loader tests (134, 141, 51 and 11). 13 of the 141 had failed first, because the loader now checks that the watchdog really runs. The test expects that now
- *The random hangs explained:* QEMU 11.2 on this PC sometimes misses that a disk read has finished. My two earlier explanations, the firmware and the PC's slow disk, were wrong. The test nudges QEMU now; without that 7 of 16 starts stood still, with it none
- *Not tested:* real hardware, the watchdog during a try (QEMU has none of AMD's), and two maps for BIOS that can share a sector on some disks
- *The BIOS part:* Codex wrote it, I reviewed and tested it

**30 Dec, 17:15. Background tasks no longer print over the desktop.** Steve saw "Make Directory" lines on the MacBook during its update.
- *The cause:* the kernel took every task without a window for the text screen of the start-up, so one line from it covered the whole desktop
- *Now* such lines go to the system log (Start > System > Messages), whole lines, even when two tasks print at once. The debugger still uses the screen
- *Checked:* reproduced before, gone after; 24 of 24 start-up checks and UEFI; its own test, `tools/tests/BgLogT.HC`

**30 Dec, 17:05. The HP and the MacBook run today's version** from their own disks, and both came back after a normal restart, in about 20 seconds.
- *Memory on the HP opens* on the repaired version, started from the SanDisk (Steve). That crash is closed, this time on the right version
- *The HP was finished from the stick:* 857 files written to its own disk and read back. *The MacBook:* 859 files. No wrong ones
- *Why the HP crashed is not proven.* It had deleted 54 old files and stopped before fetching the first part. The likely reason is memory: only a few MB were free after the backup. The text on its screen wasn't written down
- *Changed for the MacBook:* write first, delete old files last
- *Not updated:* the start-up loaders, on both; the dictionary for word completion, on the HP
- *Seen again:* a connection to either machine sometimes takes several tries. Not looked into yet
- *Lesson for the Update button:* it must need little memory, delete last, and the HP has only about 37 MB free

**30 Dec, 16:52. Updating the HP and the MacBook over the network, asked for by Steve: the HP froze halfway.**
- *The way:* one checked package over the network, a compared copy of the old system, write every file and read it back, then the new kernel as a try. Settings in `C:/etc` aren't touched
- *The rehearsal worked,* on two QEMU machines with the same old version: 857 and 859 files right, restarted into the new version, desktop and SSH up, no errors in the log
- *HP:* 961 old files backed up and compared. Then it stopped answering just after the write step began, before the first new part was fetched. That step starts by deleting files the new version doesn't have, so its old system may be incomplete
- *My decision, and its price:* I had stopped the watchdog for the writing, so that it couldn't restart the machine halfway. So now nothing restarts it
- *Found on the way:* the HP has about 37 MB of memory free, in pieces. The package is sent in parts there, and the 26 MB dictionary for word completion stays the old one for now

**30 Dec, 16:30. The Memory crash on the HP is still open.** I closed it at 16:19 on Steve's report without checking the version: the HP had been running the one of 28 Dec from its own disk since about 02:20.

**30 Dec, 16:12. The start-up loader for safe updates passes its 16 cases** in QEMU: old computers without a record, a damaged or half-written record, a missing kernel, a read-only stick, a second disk with a record of its own. Codex wrote it, up to its usage limit; I reviewed, repaired and ran it. Not merged yet.
- *Added by me:* on a computer whose firmware gives no picture data, the kernel can't be told which system was chosen, so the loader always takes the old one there
- *The whole try, loader and kernel together, failed twice, through my mistakes:* the test disk was marked as a USB stick, the watcher program didn't compile, and the test's marker line came after the desktop, where it never ran. Repaired, running again
- *QEMU's own UEFI firmware hangs in about one start of five* (7 of 36), before our loader is even loaded. The test now resets those starts and says so. Some earlier unexplained test failures may have been this
- *Time lost:* about 45 minutes

**30 Dec, 15:27. The power-cut run is complete:** every moment of a full system copy, 10,983 in all, with the repaired write order. No folder without a start, no link to free space, no damaged file table. What can stay behind: lost space, the two copies of the file table differing for a moment, a piece of a file name. In QEMU, SATA.

**30 Dec, 15:20. Folder repairs and the record for safe updates merged.** 24 of 24 start-up checks and UEFI.
- *Power cuts during a full system copy, repeated:* up to write 8,032 every moment, and 2,746 moments on a disk that loses unfinished writes. Neither fault came back. The rest of the full run is still to do: it hit my time limit
- *Codex's repair was too large:* it wrote every growing file along a new way. Three small changes were enough
- *The record* says which of two systems starts. The Calico C code and a Python version gave the same answers in 3,000 cases, damaged and half-written records included. No computer uses it yet
- *Changed from Codex's version:* power lost during the very first write sent the computer to the rescue copy; now it starts as usual

**30 Dec, 14:40. The SanDisk is written with today's version** (2bdb34d) and reads back the same. Before that, its image passed 24 of 24 start-up checks and UEFI in QEMU. It has the older loader written in C, because the new one hasn't run on real hardware yet.

**30 Dec, 14:32. Steve's decisions:** safe updates use [two folders on C](../UPDATE-SWAP.md); the SanDisk may be erased and written with today's version.

**30 Dec, 14:32. Saving and reading files is faster.** Whole files went to the disk one cluster at a time; now up to 64 KB at once. 4 MB on a SATA disk in QEMU: 11 seconds instead of more than 22 (I stopped waiting). Checked from outside CalicOS: every byte right, file system in order. 24 of 24 start-up checks and UEFI. 11 seconds is still slow: to be looked at.

**30 Dec, 14:29. What a power cut does to C, measured: 4,166 cuts.** Codex wrote the tool (`tools/tests/power_cut.py`). It records every write CalicOS makes in QEMU and rebuilds the disk as it was at any moment; a checker then looks at C.
- *Saving, replacing and deleting files (1,865 cuts):* no file damaged
- *Copying the whole system folder (2,301 cuts):* everything damaged was in the unfinished copy
- *So the advice for safe updates changes:* two folders on C instead of two partitions, and nobody has to install again
- *Two real faults found:* a new folder is listed before its contents are written, and a growing folder can be linked to space that isn't reserved yet
- *Also found:* whole files are read and written one cluster at a time. Being changed to up to 64 KB
- *Also found:* a fresh image has 8 lost clusters (16 KB) from the build. Harmless
- *Time lost:* my checker called the start code in the boot sector a fault, so two full runs were useless. I should have stopped when the untouched image failed

**30 Dec, 14:10. Safe updates: the first design is dropped, before any code.** Codex reviewed it and I checked its main points in the source. The idea was to rename the new system into place. But CalicOS can't rename a folder, the UEFI loader reads its kernel from another partition, and without the system folder the repair code can't run. The [new design](../UPDATE-SWAP.md) keeps two systems side by side, and a small record says which one starts.

**30 Dec, 14:05. Installer repairs merged.** Tested in QEMU on a 40 GB disk with a Windows-style layout:

| | Installer until today | Repaired |
|---|---|---|
| Old Windows partition table | both copies left on the disk | both gone |
| Shown before YES | "Everything on that disk will be erased" | model, serial number, what is on it |
| NVMe disk starts on its own | not tested | UEFI and BIOS |
| SATA disk starts on its own | not tested | UEFI |
| Two NVMe disks | not tested | refuses |
| A block that can't be written, in a file or in the file table | not tested | stops and says so |

- *The files on the new disk* are the same as on the stick: 875 on C, 865 on D. The old installer said 1885, because it counted folders too
- *The version merged:* 24 of 24 start-up checks and all 51 loader cases. The compiler, UEFI, M5, M6 and M7 tests ran on the build before it, which differs only in the spaces after a disk's name and in a test
- *Not tested:* real hardware; a stick swapped while "Format?" is on the screen; the older disk tools' repairs (old ATA partitioner, letters after deleting a partition, a second disk's boot menu) beyond compiling and the normal tests
- *Left over:* the "Zeroing" bar stays on the screen when formatting fails
- *A wrong alarm of mine:* the first bad-block test hit a block that nothing used, so "Installed" was right

**30 Dec, 13:43. Codex's repairs to the older disk tools are in the installer branch; the full test ran on both together.** Start-up checks 24 of 24, compiler, UEFI, M5 134, M6 141, M7 11: all passed. M4: 48 of 51.
- *The three that failed* were the ones about the start entry in the PC's firmware, two of them new. The test demands that our loader does exactly what the old C loader did, and here it is meant to do better. The test now allows that and checks that another system's entry isn't written to. Those three pass
- *The fault itself:* the loader always took number 0080 in the firmware's list, even if it was another system's. Now it uses its own entry again or takes a free number
- *Codex's version of that repair was not used:* it also changed how the MacBook starts, which can't be tested now. A smaller one leaves the MacBook's way as it was
- *Installer, seen in QEMU:* with two NVMe disks it refuses; with one it shows model, serial number and the Windows partitions before asking for YES
- *Time lost:* the first comparison used an image too old to start properly, and my test script took a pause in the copying for the end and switched the computer off halfway

**30 Dec, 13:21. Codex reviewed the installer and the disk tools: 21 findings it calls certain, 6 of them critical.** I checked five of the critical ones in the source: they are real. Repairs written, not yet tested:
- *An old Windows partition table stayed on the disk,* main copy and backup: the NVMe installer erased the first block only
- *With two NVMe disks* nobody could tell which one would be erased. Now: refused. The disk's model, serial number and present contents are shown before the question
- *A stick swapped while "Format?" was on the screen:* the new stick was formatted
- *The older raw copy command* (`NvInstall`) could overwrite the disk CalicOS was running from, without asking
- *A damaged file system could claim to be larger than its partition,* and a format would then run into the next one
- *"Installed" was reported* although files had failed to copy
- *Not seen by our tests,* because those always installed onto empty disks

**30 Dec, 13:13. USB repairs merged, tested with a stick that misbehaves on purpose.** Codex wrote the stick (`tools/tests/usb_fault_stick.py`): 12 faults, such as half the data, a wrong status, no answer for 5 seconds, or pulled out halfway. On the HP's controller type:

| | Before | Now |
|---|---|---|
| Every byte right | 2 | 11 |
| The program gets an error | 6 | 1 (pulled out: as it should) |
| Wrong data, reported as success | 3 | 0 |
| The program dies without a message | 1 | 0 |

- *The same 12 on the MacBook's two controller types:* all right. Large transfers on all four types: all right
- *Also:* 24 of 24 start-up checks, UEFI, ring 3 tests, 21 times in and out
- *Two more faults found on the way:* the start log is written every 10 seconds, and a stick pulled out at that moment stopped the whole system in the debugger. And an error while a drive was being removed repeated itself without end
- *A test that was too kind:* it read the file back from CalicOS's own cache, so a damaged block on the stick went unnoticed. It now checks the stick itself
- *Not tested:* real hardware; the ring 3 repair (a program ended at the very moment it finishes) has no test of its own
- *Noticed:* a stick with small clusters is read one block at a time, which is slow on the older controllers (9 seconds for 1.5 MB in QEMU, against 0.2 with large clusters)

**30 Dec, 12:38. The About page shows the build** ("CalicOS V0.1.0, build ..."), and a check makes sure every file with the version number says the same. Merged after 24 of 24 checks and UEFI, in QEMU.

**30 Dec, 12:38. Codex reviewed ring 3 and the USB disk driver: 19 findings, 10 of them certain.** I checked the serious ones in the source. The repairs are written, not yet tested:
- *Wrong data taken for good:* if a stick sent less than asked and still reported success, the rest came from an earlier read
- *After a timeout,* the late answer could be taken for the answer to the next command. The disk and the driver could also stay out of step; now the driver resets the connection
- *Unplugging:* the controller's places (16 at most) and about 130 KB of memory were not always given back
- *Older controllers (MacBook):* after a short packet, the disk's status could land in the data. Codex had this one the wrong way round, but the fault is there
- *Ring 3:* a program ended from outside at the very moment it finished could leave its caller waiting for ever
- *Left alone:* the page tables stay those of the last ring 3 program until the next one runs. That works, because the kernel's part is the same in all of them, but docs/PROTECTION.md says otherwise

**30 Dec, 12:31. Calico C 0.9 and the repairs after Codex's reviews merged.** Compiler: 22 of 22 checks, UEFI, M4 49, M5 134, M6 141, M7, and the compiler built by itself is the same file. The repairs: their own full build, 22 of 22 and UEFI.
- *Two new start-up checks,* now 24: a failed read of the FAT, and `%` in file names. Both fail on the system without the repairs
- *A test that proved nothing, caught in time:* my first version of the FAT check passed on the faulty system too, because it compared two empty places
- *Tried by hand in QEMU:* keys typed right after Ctrl-X. *Not tried:* F1 in a second program, renaming on a RedSea disk, a question taller than the screen
- *For SQLite:* its branch calls its own language changes 0.7 and 0.8; they become 0.10 and 0.11 when main goes in

**30 Dec, 12:24. A line for each of the 854 files that says what it is, merged** (9b, written by Codex). For the update window. They are in one file, `tools/update_notes.json`, not at the top of each source file as first planned.
- *Checked by Claude:* about 90 lines read, the doubtful ones compared with the file; two corrected. The rest is unread

**30 Dec, 12:17. Codex reviewed today's window code and the file system: repaired, in the full test.**
- *Kernel:* after a failed read of the FAT, the old block passed for the new one, so clusters in use could be given out again
- *Kernel:* a `%` in a file name was taken as a formatting command: `a%%b` became `a%b`
- *Files:* keys typed right after Ctrl-X were lost (my change of this morning). Changing only the capitals of a name was refused on RedSea disks
- *Also:* F1 in a second program within a second did nothing; Ctrl-Alt-L read memory of a task that didn't exist; a question taller than the screen could not be moved
- *Left alone:* two possible races, which need several processors drawing at once

**30 Dec, 12:14. Calico C 0.9 grew after a review by Codex, and is in the full test again.** The first version had passed every test, with these holes left:
- *Wrong code:* `x=*p==7` with the pointer in R12 or R13. I had written that R13 was right; it wasn't. The new test hangs the old compiler for both registers
- *Wrong code in the assembler:* `[R12+RCX]` lost its first register
- *Also repaired:* `++*p` and `--*p`; and `++!*p`, which means nothing, is refused now
- *Lesson:* passing tests said nothing about the compares, because no test had one used as a value

**30 Dec, 12:14. The tool that packs updates merged** (`tools/make_update.py`, first step of 9b, written by Codex). It turns a finished build into a signed update with only the changed files.
- *Checked by Claude:* its 8 tests; two real builds, where 5 of 854 files travel (680 KB instead of 33 MB); the same input gives the same bytes; a damaged file and an image with keys are refused
- *Left in this step:* the version in the system and on the About page, and the "what it is" line, which all 854 files lack

**30 Dec, 11:55. Calico C: a pointer in register R12 repaired, in the full test.** Every use of one went to a wrong address; the new test hung the system with the old compiler. R13, which I had suspected too, was right.
- *Found by the new test:* `++*p` and `--*p` move the pointer instead of changing the value, as in the original TempleOS compiler. Not repaired yet. SQLite's converter already avoids it
- *A hole in our tests:* the compiler test said "all passed" when it had stopped halfway. It now has to reach its last line

**30 Dec, 11:55. The second font merged.** 22 of 22 checks, UEFI tests.
- *Not tried:* the HP and the MacBook

**30 Dec, 11:49. A second font for the larger text: written, in the full test.** Calico Light, drawn for CalicOS, with thin strokes. Tools > Light Letters Everywhere switches every window at once and is kept after a restart (tried in QEMU). One choice for the whole screen: a cell of the text layer has no bit left for a font per window.
- *Time lost, about 3 minutes, my mistake:* the test disk was a plain build image, which can't start in the virtual machine without a small change
- *Test script repaired:* it clicked before the pointer had arrived, so some clicks landed elsewhere

**30 Dec, 11:49. Windows that suit a large screen merged.** 22 of 22 checks, UEFI tests.
- *Not tried:* sizes between 640x480 and 1920x1080, the HP and the MacBook

**30 Dec, 11:42. Windows that suit a large screen: written, not yet in the full test.** At 1920x1080 every new window opened at its 640x480 size in the top left corner. Windows now grow with the screen, up to 113 letters wide; at 640x480 most stay as they were.
- *Also:* a question opens over the middle of the window that asks. Files stays visible behind its own questions (it went blank before). The help guide has larger letters, and no longer says that Terry's files are unchanged, which stopped being true
- *Looked at in QEMU so far:* Files, terminal, questions, one file deleted, and the guide, at 640x480; Files, terminal and a message at 1920x1080

**30 Dec, 11:42. Help pages for the games merged.** 22 of 22 checks, UEFI tests.
- *Not tried:* the HP and the MacBook

**30 Dec, 11:34. Readable letters merged.** 22 of 22 checks, UEFI tests; the Packet Viewer's own test 36 of 36.
- *Not tried:* the HP and the MacBook, and the BIOS start-up only through the automatic checks

**30 Dec, 11:34. A help page for each of the 35 games: written.** F1 opens the page of the program in front. Games fill the screen and have no menus, so there was no other way to it. All 35 started once in QEMU with their page.
- *Corrected before it went in:* five pages described the game wrongly at first (written from the menus alone); checked against the source
- *Time lost:* about 3 minutes, my first round of starting all games closed its own terminal

**30 Dec, 11:26. Readable letters nearly everywhere: written, in the full test.** Smooth letters in the menu row, opened menus, bottom line, Files, Control Panel, About and the desktop's windows. Larger letters in questions, forms, choosers, reports and the Packet Viewer. The Network page shows its menu in its own window.
- *Found on the way:* a tall chooser and the window frame moved the window back and forth 30 times a second, so the frame was never drawn; the document now stays inside the frame's limits
- *My mistake, caught before merging:* the first half passed all its tests with a bug in it. In the Display question a click on Yes or No would have missed, because it still counted 8-dot rows. No automatic check clicks there. Repaired, both answers clicked in QEMU
- *Time lost:* about 5 minutes, a build stopped because I had changed files under it

**30 Dec, 11:05. Display page merged.** Smooth lettering, today's facts instead of "comes later", a Help button and a help page. 22 of 22 checks, UEFI tests.
- *Tried in QEMU:* 800x600 chosen, restarted and kept; a 960x640 trial nobody answered went back to 800x600 by itself, about 40 seconds with the restart
- *Not tried:* the HP and the MacBook

**30 Dec, 10:52. Faster screen updates merged.** A frame with nothing changing: 1.1 to 0.6 ms at 640x480, 3.6 to 1.7 ms at 1920x1080 (QEMU; not yet measured on the HP or MacBook). 22 of 22 checks, UEFI tests. Table in docs/VIDEO.md.
- *How it was checked:* after each action the screen was compared with a forced full redraw; only the blinking cursor differed
- *Ctrl-Alt-T* opens the same terminal as the Start menu, no longer an "Unnamed Task" with small letters
- *Found:* the compiler accepts a pointer in register R12 (`reg R12 *p`) but then makes wrong code, without a word. On the list for Calico C
- *Little gain:* throwaway test disks no longer wait for this PC's disk: 386 to 369 s for the longest test

**30 Dec, 10:36. File names that differ only in capitals are one file on FAT; merged.** `A.DB` and `a.db` could stand side by side in one folder, which other systems can't handle. Opening, saving, moving and renaming now treat them as one. 22 of 22 checks (new: `fat-names`), UEFI tests; Linux found the disk undamaged after renaming a file and a full folder.
- *The trap:* a rename copies and then deletes, so `a.txt` to `A.txt` would have deleted the only copy. It goes by way of a temporary name now, and the copy is checked first
- *Unchanged:* `Del` still wants the exact capitals. Two such files already on a disk stay two until one is renamed to something else
- *Reported by the SQLite job but no fault:* `Del("!a")` deletes nothing; the wrong `..` entries came from the older seed kernel and are gone from today's images
- *Time lost, about 20 minutes, my mistake:* `Move` called a kernel function that the seed kernel doesn't have, so the build hung; then my stopped build still held the build lock

**30 Dec, 10:03. Hidden console merged.** Start > System > Messages, or Ctrl-Alt-L (again to hide). System messages appear above the line being typed as they arrive, and it is a full terminal. New start-up check `console`: 21 of 21 passed, UEFI tests too. In QEMU only.
- *Not covered:* text that programs print straight to the start-up task's own window still goes there, not to the console
- *Slip:* the new check had a mistake that stopped its whole group once; repaired

**30 Dec, 09:35. Readable window titles merged.** Help pages, network messages, the firewall report and the display question showed their raw command as title. New function `WinTitle()`. 20 of 20 checks, UEFI tests passed; looked at the help and firewall windows only.

**30 Dec, 09:26. Calico C 0.8 merged.** Full build; 20 of 20 checks, compiler repairs, UEFI, M4 49, M5 134, M6 141, M7 11: all passed.
- *Same code as before:* the compiler built by the old compiler and by the new one is the same file, and so is the loader
- *For SQLite:* its branch calls its own changes 0.7 and 0.8; they become 0.9 and 0.10 when main goes in. Its converter keeps avoiding the old fault, which does no harm
- *Slip:* one of the 191 checks expected the wrong answer; corrected

**30 Dec, 09:15. SanDisk written** with `calicos-8a687a2-loaderc` and read back: the same. The logs of its last start on the HP are kept; the start-up log says nothing about Memory.

**30 Dec, 09:15. Calico C 0.8 written, full tests running.** The step after `++` and `--` with a cast or `->`, and a second fault found by its test: `v[i]+=1` crashed the compiler when `v` is an array of pointers.

**30 Dec, 08:56. New stick image ready:** `calicos-8a687a2-loaderc`, old C loader. 20 of 20 checks, UEFI tests passed, and it installs to an empty NVMe disk in QEMU. Holds this computer's SSH keys: not to be shared.

**30 Dec, 08:49. M7 and the Settings window merged.** Tested together: 20 of 20 checks, UEFI tests, M4 49, M5 134, M6 141, M7 11, all passed.
- *M7:* a normal build makes our UEFI loader inside CalicOS, without clang and lld. Both stages gave the same 103,936 bytes. `LOADER=c` still makes an image with the old C loader
- *Installer:* repaired; installs to an empty NVMe and an empty SATA disk in QEMU, and both disks start alone
- *Not tested:* the new loader on real hardware (M8). It needs the HP and the MacBook, with a good stick at hand
- *Tidied, with Steve's yes:* 14 old disk images from `~/images`, 29 GB

**30 Dec, 08:29. M7 handed in; its tests are being repeated here.**
- *Found on the way:* **the installer in main does not compile** (its variable `ans` is also a system macro), so installing from any stick image so far may fail. Repaired in M7's branch, where an install to an empty NVMe and an empty SATA disk works in QEMU
- *So:* I stopped the stick image being built from main. The next one gets the repair

**30 Dec, 08:29. Settings and Hardware, in QEMU:** shaded pictures, smooth names, the shared drawing code and a scroll bar. "About" was cut off at the bottom with no way to reach it.

**30 Dec, 08:26. Icons in full colour merged,** with the Start menu repair in the same build. 20 of 20 checks, UEFI tests passed.
- *What:* desktop, Start menu, USB stick, and folders and files in Files. Same shapes, shaded. An old BIOS start keeps the 16-colour ones. Code: `src/System/Adam/Gr/GrIcons.HC` and `CDIcon32` in Classic.HC
- *Cost in QEMU:* a screen update with nothing changed went from about 0.16 to 0.42 ms, of 33 ms. No dots are redrawn on a still desktop
- *Left:* the icons in Settings and Hardware; the USB stick icon was not looked at

**30 Dec, 08:17. My mistake, repaired: the Start menu had no text.** In main from 77c5178 to 9f55981, a few minutes; in no stick image.
- *Cause:* the new smooth lettering skipped every place with a window over it, also for menus that are drawn in front of the windows
- *Why it got through:* I never opened the Start menu in my own look, and the 19 checks don't look at it. Found while trying the new icons
- *Repair:* seen working in QEMU (Start menu, submenu, Shut Down box). Its full build is running with the icons
- *New check:* `text-in-front`, the 20th. It fails with the fault put back and passes with the repair
- *Time lost:* the stick image being built had the fault and was stopped. A VM left over from it kept the UEFI job waiting for about two minutes

**30 Dec, 08:11. Smooth lettering merged,** the first use of full colour on the desktop. 19 of 19 checks, UEFI tests passed.
- *What:* icon names, taskbar, Start menu and window titles mix their edges with what is behind them. On an old BIOS start the edges stay as they were. The font is now shared code: `src/System/Adam/Gr/GrFont.HC`
- *Cost:* on a still desktop, 60 updates in a row had no changed full-colour rows
- *Fault found and fixed:* on UEFI every screen capture was completely black (307,200 of 307,200 dots), because it read a picture that only VGA fills in
- *Slip:* my first count of changed rows could not have seen any; counted again inside the update
- *Left:* menus, the bottom line and text inside windows still use the 8x8 font; the bottom line is too low for the smooth one

**30 Dec, 08:05. Dragging between two Files windows merged.** 19 of 19 checks, UEFI tests passed.
- *By hand in QEMU:* onto the other window, a folder in it, a drive letter in the same window, the desktop (nothing happens), Cancel. A copied file was the same byte for byte. Not tried by hand: Move, and the other window's Up button and drive letters
- *Slip:* one of my test clicks hit Move here and moved the test VM's System folder. Only a throwaway disk

**30 Dec, 07:05. Tools menu: text size, and choices kept for new windows** (item 10). Colours and size of new terminals and help pages are saved; tried in QEMU with a restart. 19 of 19 checks and the UEFI tests pass. Not in the stick image c7e838d

**30 Dec, 06:47. M6 merged; Calico C is 0.7.** Our own loader starts CalicOS to the desktop in QEMU. On the version combined with main: 19 of 19 checks, compiler repairs, loader tests 134, 141 and 49, all passed. Images still start with the C loader until M7

**30 Dec, 06:35. M6 finished by its agent** (75 minutes): the Calico C loader starts CalicOS to the desktop in QEMU. Reviewed; not merged until the tests on the combined version pass. Not tried on the HP or the MacBook

**30 Dec, 06:24. 10a started: full colour checked** in QEMU, with a window in front of it. The desktop also runs at 1024x768 and 1920x1080; times are in docs/VIDEO.md. No code changed

**30 Dec, 06:22. Text can be selected with the mouse** (item 10), in every document window. 19 of 19 checks and the UEFI tests pass; not on real hardware yet.
- *Tried in QEMU:* both letter sizes, backwards, past the bottom edge (it scrolls), copy, cut, paste, right-click menu
- *Mistake on the way:* the first version swallowed plain clicks, so links no longer opened. Found by comparing with the older image, repaired before merging

**30 Dec, 06:04. The terminal has larger text** (item 10): 8x16 letters from our own start-up font, two rows of the old 8x8 grid for each line.
- *Tried in QEMU:* listings, editor, clicking, pictures, pop-up, the game Varoom. 19 of 19 checks and the UEFI tests pass. Not on real hardware yet
- *Programs that draw over their window* keep the small letters, so their layout doesn't shift
- *Found:* dragging the mouse doesn't select text, in either size

**30 Dec, 05:47. New image for the stick ready,** with everything merged tonight: 19 of 19 checks
**30 Dec, 05:47. Psalmody is Calico Music everywhere** (first part of 10b): 5 files, the functions, menus and help. Songs in the old folder are copied by the install script. Tried in QEMU: editor, jukebox, copying

**30 Dec, 05:34. Merged into main: UEFI step M5, the Calico C repairs, drag and drop in Files, and disks that recover from errors.** One build with all of it: 19 of 19 checks, 66 compiler repair checks, 134 loader comparisons for M5 and all UEFI compiler tests pass. The 50 of M4 passed on a build without the disk and compiler repairs. A new image for the stick is being built
- *NVMe had the same fault as SATA* (one error or 5 slow seconds and the drive is gone). Both repaired
- *Tried in QEMU with a faulty disk, old and new:* a passing fault, a sector that is always bad, and a disk that needs 57 s for 400 KB. Old: nothing readable after the first fault. New: only the file on the bad sector is refused. Not tried: a disk that stops answering altogether, and real hardware

**30 Dec, 05:18. Calico C repairs finished** (Opus, 66 minutes), read in full by the main session; being built together with M5 and tested before the merge
- *Decimal numbers are now exact,* also `1.0e+15`: 26,000 numbers compared with Python bit by bit, 0 differences. The only change in existing programs is in their numbers (109 functions)
- *Tables of functions in compiled files work.* A structure passed by value gives a clear message. Short strings in arrays and unused gaps are filled with zeros
- *Two builds can now be compared:* every byte that differs between stage 1 and stage 2 is explained
- *Found, not repaired:* an address as a default argument crashes in compiled files; whole numbers above 64 bits wrap without a message

**30 Dec, 05:18. Fault in the SATA driver found, old and serious:** one failed command, or one that takes over 5 seconds, and the whole disk is gone until the next start. Shown in QEMU with a disk that has one passing fault: after it no file could be read, the undamaged ones included. Probably also the cause of the start-ups that hung at night. Repair written (30 seconds, restart the port, try again), waiting for its build

**30 Dec, 05:15. UEFI step M5 finished** (Opus, 38 minutes); a build with today's main and all tests is running before it is merged. The Calico C loader now reads and checks the kernel and prepares all it is told, compared with the present loader in 126 cases of made-up memory maps and kernels
- *Found on the way:* our EFI files were always loaded at one fixed address, so moving them had never been tested. Now it is
- *New safety:* the build stops if the loaders and the kernel disagree about where things are in the kernel
- *Not known:* how it does with a real MacBook memory map. `TOSLOAD.TXT` from the Mac's disk would help, next time it is on
- *Mistake:* the main session started the build on a merge with conflicts; stopped and repeated
- *Step M6 started* (Opus): leaving the firmware and starting the kernel, only in QEMU. Images keep the present loader until M7

**30 Dec, 05:08. Files window: drag and drop, and two faults repaired** (main session, tried by mouse in QEMU; no full build yet)
- *Drag and drop didn't exist* in the new window, only in the old file manager; the roadmap called it "not yet tried". Now: drag onto a folder, a drive or Up, then choose Move, Copy or Cancel
- *A double-click closed the window* instead of opening the folder. The window manager turns every double-click into Esc, a TempleOS habit. Repaired in Files and in the Packet Viewer. The first attempt was wrong (the Esc comes when the button goes up, not down)
- *Nothing could be copied from a CD* or another read-only disc, because the copy also asked for permission to write there
- *A folder of 3,000 files* opens and scrolls well. Making 3,000 files one by one is very slow, stopped after more than a minute: a point for later

**30 Dec, 04:53. UDF discs and UEFI step M4 merged into main.** One build with both: 19 of 19 checks and all UEFI compiler tests pass. Images still start with the old loader; nothing changes for the HP or the Mac. With this, the five jobs left by Codex are all in main

**30 Dec, 04:49. UDF discs finished** (103 minutes) **and M4 repeated; both are being built with today's main before they are merged**
- *UDF tested with discs we didn't make ourselves,* the gap the agent named: formatted by the standard Linux tool, filled by the Linux kernel, UDF 1.02, 1.50 and 2.01. 4 discs of 160 files, every checksum right. No real DVD tried
- *M4 repeated:* 48 of 49 passed. The failure was in the test: it gave the loader 1 second to save its log, too short on a busy PC. Shown by causing the same failure with no wait; now 4 seconds, passes
- *Limits noticed, not fixed:* at most four SATA disks and CD drives together; a disc image that can't be mounted keeps its place in the list of 26 until restart
- *Small fix:* the ISO 9660 test script had lost its permission to run

**30 Dec, 04:36. UEFI step M4 finished** (Opus, 52 minutes), being checked before it is merged. The Calico C loader does everything up to handing over to the kernel: menu, start-up picture, screen size, files, boot list. It is compared side by side with the present loader, 49 cases with the same result according to the agent; the main session is repeating them all. Images still start with the present loader
- *Mistake:* the main session's first repeat was cut off by its own two-minute limit; runs again without one
- *Fault found in the present loader:* when a screen size to try once can't be deleted, the saved size is ignored for that start. Being fixed in both loaders
- *Step M5 started* (Opus): memory map and everything the kernel is told, still without starting it

**30 Dec, 04:19. Packet viewer merged into main.** Build with today's main passes 19 of 19 checks. Tried with the mouse by the main session, which the agent hadn't: opened from the Start menu, Start, Stop, Clear, Open, Save, File menu, choosing a packet, filter, taskbar, close. All work. Not on real hardware
- *Seen while testing:* a long window title ran over the edge of its taskbar button. Fixed: only what fits is shown. Tried in QEMU with wide and narrow letters

**30 Dec, 04:10. Repair job for Calico C started** (Opus, branch `claude/ccfix`). The SQLite language probe showed faults that touch every program: wrong last digits in decimal numbers such as 122.1, `1.0e+15` read as 16, function addresses in tables of compiled files wrong (calling one hangs), a structure passed by value arrives wrong without a message. All old, from TempleOS. Seen in the code by the main session for the first two
- *Also in this job:* zeros in the compiler's unused gaps, so that two builds of the same source can be compared byte for byte

**30 Dec, 03:58. New image for Steve's stick ready** (main 301eb4d), 19 of 19 automatic checks. The stick isn't in the ThinkStation, so it isn't written yet
- *The HP's own situation tested in QEMU:* started from a USB 2 stick with the old system on a USB 3 disk beside it, both controller orders. The right disk is used and the memory report works. This closes a gap from 02:08; the HP itself still has to confirm it
- *Packet viewer finished* (Sonnet, 49 minutes): code read, nothing to fix; being built with today's main. Its buttons and menus still have to be tried with the mouse
- *Time lost:* the temporary folder filled up twice, some test output of the agents was lost. Large files are no longer allowed there

**30 Dec, 03:42. Merged into main: UEFI step M3, the FAT disk checker, the desktop freeze fix.** Full two-stage build passes, 19 of 19 automatic checks, all UEFI tests, all repeated by the main session. This build, without the forced disk writes, didn't hang; one build is no proof
- *Next:* step M4 (Opus agent), and a new image for Steve's stick with the freeze fix, the kept boot list and the disk checker

**30 Dec, 03:34. Desktop freeze found and fixed, not built yet.** Typing `1+1;` and Enter in a new terminal could freeze the whole screen: the taskbar has no picture for a line break in a window's title and looped forever. There since the first import. Found by the SQLite job. An automatic check for it fails on the old image, as it should
- *Builds that hang in stage 1:* seven or so tonight, always at "Uncompressing Dictionary", only with the disk file on the hard disk, never in memory. Likely cause: every write was forced out to the slow, busy disk. The build no longer does that. Not proven yet
- *One build now tests together:* M3, the disk checker and these two fixes

**30 Dec, 03:29. Two more agent jobs finished, being tested together before they are merged:** UEFI loader step M3 (Opus, 49 minutes) and the FAT disk checker (Sonnet, 68 minutes). Code of both read by the main session; M3's own 23 tests repeated, all pass
- *M3:* UTF-16 text and firmware tables in Calico C, for UEFI programs only. Works in QEMU's firmware, never tried on a real PC
- *Old compiler bug found by M3:* array sizes were also multiplied into a saved register of the calling function. No known harm so far; fixed. ARM64 and SQLite need the fix too
- *`DiskCheck('C')`:* reads only, 71 test volumes give the expected result, agrees with `fsck.fat`
- *Found by the checker:* on a freshly built disk, `/etc`, `/Logs` and `/0000Boot` have a wrong '..' entry. Harmless. Most likely from the older starter kernel in `bootstrap/`: today's code does it right. Goes away when that kernel is renewed
- *Unexplained:* one build stopped in stage 1 at "Uncompressing Dictionary"; the same step passed when repeated

**30 Dec, 03:04. Automatic tests finished and merged:** `python3 tools/qemu/smoke.py IMAGE.raw`, 18 checks in 74 s with two virtual PCs. Files, FAT12/16, ext2/3/4, ISO 9660, disk and memory reports, EFI programs, start from USB 2 and USB 3 sticks. By a Sonnet agent in 40 minutes; code read and run again by the main session
- *Proof that it finds faults:* the image from before the USB 3 fix fails on USB 3 and passes on USB 2; the fixed image passes both
- *Not covered:* real hardware, networks, windows and mouse, what the reports print
- *Started in its place:* UDF discs and the packet viewer

**30 Dec, 02:22. Codex's five waiting jobs given to Claude agents** (Steve asked). Running: UEFI step M3 (Opus), automatic tests and FAT check (Sonnet). UDF discs and the packet viewer follow when one of these is finished: this PC has 4 cores. Each has its own worktree and branch (`claude/...`); the main session checks, builds and merges. Twenty finished Codex worktrees removed

**30 Dec, 02:22. Loader no longer wipes a PC's boot list.** It made CalicOS the only entry at every start, meant for the MacBook. Now only on Apple computers; elsewhere CalicOS goes first and the rest stays, and a removable stick changes nothing. Tested in QEMU, not on the HP or the Mac
- *Mistake:* the first test ran the old loader, because the disk holds a second copy on C:. Noticed from the printed text, repeated
- *The late start again:* QEMU's firmware sometimes waits long before it starts anything, seen only with several virtual PCs starting together. Tests that start several at once need a longer limit

**30 Dec, 02:16. HP started from the new stick:** right kernel, right system files, C and D on the stick, the internal disk as L, M, N, network up at 10.0.0.80. It took several tries: the stick was missing from the F9 list at first. Not heard yet whether Memory opened. The case with both USB disks isn't confirmed on the HP. Now both sticks are out and it runs the old system from its internal disk

**30 Dec, 02:08. Fixed: CalicOS now uses the USB disk it was started from** (0159a7c). New stick written and read back.
- *Test in QEMU:* an image of 28 December and the new one plugged in together, both port orders, USB 2 and USB 3. The new system files are used each time; the memory report, which crashed before, was seen working in three. The fourth (old disk first, USB 2) started late in that test; ten more starts of it all reached the desktop, in 24 to 28 s
- *The late start:* 1 of 15. The virtual PC's firmware waited until a key was pressed, before our loader ran. Not a fault of CalicOS as far as we can see; cause unknown
- *Limit:* two disks with the same build look the same to the kernel; then the first is used. Only one USB disk gets drive letters, so the other isn't shown
- *Not tested yet:* on the HP itself, and with one USB 2 and one USB 3 disk together
- *Roadmap merged:* 16a decided by Steve: no application runs in ring 0, no legacy mode, no exceptions

**30 Dec, 01:55. Both USB bugs: one fixed, one being built.**
- *USB 3 start:* fixed and tested in QEMU with a USB 3 and a USB 2 stick. Not tried on a real USB 3 stick
- *The HP's crash is now reproduced in QEMU,* with an image of 28 December on the first USB port and the new one started from the second: same address (DB48), same registers, same warnings
- *Fix written:* with more than one USB disk, the kernel takes the one whose `Kernel.BIN.C` has its own compile time. That is how the original TempleOS recognised its DVD. Being built, not tested yet

**30 Dec, 01:48. The HP's Memory crash: cause found.** Mixed versions, not a fault in the report or the drive table.
- *What happened:* the HP has two USB disks: Steve's stick, and a 248 GB USB 3 disk with a CalicOS from 28 December. The loader took the kernel from the stick. The kernel then used the first USB disk it found as C, and that was the other one. So a new kernel ran with old system files, the old Memory report among them
- *Why it crashed:* the kernel's drive record (`CDrv`) grew from A0 to F0 bytes on 29 December. The old report still stepped through the table by A0. Calculated: it counts two blocks, then takes drive D's partition number, 1, as an address. That is the photo, number for number
- *How it was found:* the stick came back with no start-up log, only the loader's lines. The HP, back on its own disk, lists the second USB disk, and its `KernelA.HH` has the short record
- *Correction to the entry below:* the drive table was not damaged
- *Consequence:* nothing seen on the HP in that start says anything about the new version, except that its kernel starts
- *Plan:* the kernel looks for the disk whose `Kernel.BIN.C` is the one now running, and uses that one. In Calico C. Test in QEMU with two USB disks, new and old, in both orders. Started, see above


**30 Dec, 01:45. The HP's Memory crash: place found, cause not yet.** By the main session, from the registers in Steve's photo.
- *Where:* `DrvsSize` in `MemRep.HC`, on drive **E**. Checked against its machine code: RSI is the drive counter (4 = E) and RDI the sum so far. 19E8 for the drive table plus two blocks of 210 is 1E08, exactly the photo's value. So `cur_fat_blk` or `fis` of drive E holds 1. The guesses from the source (jobs, symbol tables, TRUE in a pointer) are ruled out or not needed
- *What it means:* the report isn't at fault. Something damaged the table of drives, or filled it in wrongly. It may matter elsewhere, so the check in `MemRep` stays as it is
- *Not reproduced yet:* the same stick image, started from USB 2 by UEFI next to a copy of the HP's NVMe disk, has right tables and a working report. The copy is from 26 December
- *A different bug found on the way:* started from a **USB 3** stick, CalicOS thinks half a second later that the stick was pulled out and put back. C and D disappear, come back as N and O, and start-up ends in the debugger. The port's "changed" flag wasn't cleared at start-up. Fixed in `DskUsb.HC`, being built; not tested yet. The HP's stick is USB 2, so this is **not** shown to be the HP's crash
- *Learnt:* QEMU can start the real stick image from USB under UEFI. Earlier notes said it couldn't, so USB starts had only been tested as SATA disks, and this bug was missed
- *Needed from the HP:* the drive table, and the start-up log that CalicOS writes on the stick

**30 Dec, about 01:33. Found on the HP: Start > System > Memory ends in the debugger.** Reported by Steve with a photo; written down and traced in the source by the planning chat. Not fixed. The stick was started without installing.

```
Fault:0x0E Page Fault        Err Code:00000000
RIP:0000DB48:&MSize2+0x000F  RSP:0307B790
Fault Addr:FFFFFFFFFFFFFFF9
MOV  U64 RAX,U64 F8[RBX]

RAX 0000000000000000   RCX 000000000000000B   RDX 000000000324B028
RBX 0000000000000001   RSP 000000000307B790   RBP 000000000307B790
RSI 0000000000000004   RDI 0000000000001E08   R8  0000000000000000
R9  0000000000000000   R10 00000000000081F0   R11 00000000001006B8
R12 00000000000081F0   R13 0000000000000008   R14 0000000000100700
R15 00000000090A2328
```

- *What it means:* `MSize2` was asked for the size of a heap object at address **1**. It lets 0 through, but reads 8 bytes before anything else: 1 - 8 = the fault address. So some pointer that the report walks over holds 1, not an address
- *Where from:* the menu runs `MemRep;PressAKey;` (`System/Desktop/Classic.HC`). `MemRep` (`System/Adam/Opt/Utils/MemRep.HC`) calls `MSize2` on many things: tasks, symbol tables, documents, drives, screen buffers. Which one isn't known yet: the photo doesn't show the caller
- *To find it:* at the debugger's prompt, `CallerRep(0x307B790);` lists the callers (the number is RBP above). Or run `MemRep;` in QEMU, and with an NVMe disk if it doesn't happen without one
- *A guess, not checked:* a 1 is what `&&`, `||` or `TRUE` gives when it lands in a pointer
- *Also on the screen, before the crash:* unneeded-bracket warnings (`ParenWarning`) for `Gr32Mix`, `GrDisp.HC` line 201, many times over, and an unused variable `mem_task` in `DocLinkFile`. Harmless, but they fill the log
- *Afterwards:* `MemRep` should get a test of its own in the automatic tests. It is already in `Tests/OSTestSuite.HC`

**30 Dec, 01:32. Roadmap merged again** (7a3d460). New from Steve: 10b finish the renaming, 16a every program in ring 3 without a legacy mode, and a simple fresh install with everything on the network off.

**30 Dec, 01:27. Progress files started.** Steve asked for them. The log begins here; earlier work is in the commit messages.

**30 Dec, 01:12. Roadmap pulled** (b586a5a). New from Steve: item 10a, one list of programs to convert, a list of programs to write (Atari 2600 first). Drivers for particular graphics chips are on hold.

**30 Dec, about 01:10. USB stick for the HP made.** From main 1b345a0, a one-stage build. In QEMU it reached the desktop in 10 s with BIOS and 16 s with UEFI, and every ring 3 test passed with both. Written in 56 s, read back, checksum the same. Not yet started on the HP.
