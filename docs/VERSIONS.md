# Version numbers

Steve's rule, 31 December 2026. The version is **0.1.4** now, and the machines run build 15 of it.

| Number | Goes up when |
|---|---|
| First: **1**.0.0 | Steve signs off on the first finished version. Until then it stays 0 |
| Middle: 0.**2**.0 | A milestone is reached: ring 3 finished, or another large step for the system |
| Last: 0.1.**1** | A smaller version between milestones has passed its tests, on the hardware too |

**No new middle number until it passes in every emulator and on all the hardware we have** (Steve, 31 December 2026): QEMU, VirtualBox, the HP and the MacBook today. A new computer or emulator joins this list when we get it. A failed or skipped test means the number doesn't change. Every version below says what it was tested on. 

**From now on the same goes for the last number** (Steve, 31 December 2026, 14:55): no number goes up before the hardware tests are done. "I don't want to unwind anything, but I do want it to be more of a rule going forward." So 0.1.1 to 0.1.4 keep their names, and 0.1.5 has to earn its own.

*Suggested, so that the updater can still tell them apart:* what goes to the computers for testing is a build, not a version: "0.1.4, build 5". When it has passed everything on the list above, it becomes 0.1.5. The screen, the updater and this page say the same.

**0.1.5 also needs the Command Prompt** (Steve, 2 January 2027): all steps of [COMMAND-PROMPT.md](COMMAND-PROMPT.md), tested on the HP and the MacBook too.

**Claude Code does the testing, on the hardware too, over the network. Steve isn't part of it** (15:02).

## An image to download for each version

Steve said yes on 31 December 2026, 15:16: "Let's not advertise that page yet." Part of 0.1, from the first version that passes its tests under the rule above (0.1.5).

- **Where:** the Releases page of this repository on GitHub, one release for each version, marked as a pre-release while we are at 0. The older ones stay there, so there are versions to go back to. No page of our own is needed
- **Not advertised:** no link from the web page, the README or anywhere else, and no posts, until Steve says so. Anyone who looks at the repository on GitHub can still find it
- **What:** the stick image, compressed, its SHA-256 checksum, the exact commit, what it was tested on, what is known not to work, and how to write it to a stick (Rufus, Etcher, `dd`). In plain words: it is young, it erases the stick, and it doesn't touch the computer's own disk unless someone installs it
- **Clean, checked before every upload:** built from a fresh copy without `KEYS=1`. Then the finished image is searched: no SSH keys, no `Keys.HC`, no passwords, no Wi-Fi or network names and addresses of ours, no logs, no files of Steve's, no Atari disks. SSH is off, or each copy makes its own keys at its first start. The same key in every copy would be a hole
- **Started once from the uploaded file,** downloaded again, in QEMU with UEFI and BIOS
- Everything in it may be passed on, and [THIRD-PARTY.md](../THIRD-PARTY.md) is in the image

**No version without its image and its change log** (Steve, 15:17): "Anything that's declared a version, then it has to be released as a downloadable image. I want you to have the change log. List what's in it, any changes, what's fixed in this new version." Starts with 0.1.5. The order: tests passed, change log written, numbers, help and documents line up, image made and checked, number goes up, release uploaded. If one of them is missing, it stays a build.

### Everything says the same

Steve, 31 December 2026, 15:21, after Control Panel > About on the MacBook said 0.1.0 while it runs 0.1.4: "When you declare a version, then it has to be up to speed, and all of the numbers and all of the documents and all the help files have to line up right. Make sure that that's one of the things that is verified before it declares a version number."

**So a version isn't declared until this is checked,** on the finished image, by a test that stops the release when something is off:

- **The number, everywhere:** About, the start-up picture and text, the welcome and start pages, the help, the updater, `ssh`, the README and the web page, and the change log. **It is written in one place, and all the others take it from there.** Today it stands by itself in about ten places in the system (`KMain.HC`, `KEnd.HC`, `HomeSys.HC`, `ADefine.HC`, `DskNVMe.HC`, `Start.DD`, `Welcome.DD` and others). While it is a build and not a version, they say that: "0.1.4, build 5"
- **The help files:** every change that a person can notice changes its help page in the same merge. Before a version, go through the change log line by line: is it in the help, and is it right? The other way round too: does the help describe something that is gone or has another name or key?
- **Every link in the help opens something,** each menu entry and key named there exists, and nothing calls a thing by its old name
- **The documents:** README, web page, [HARDWARE.md](HARDWARE.md), [RECORDS.md](RECORDS.md) and what the roadmap calls done
- **Looked at on both machines after the update,** over the network: a picture of About, and the number read from the running system

TempleOS 5.03 stays where it says what CalicOS is based on.

### The change log

[CHANGELOG.md](../CHANGELOG.md) stopped on 26 December and is taken up again. It is for people who use CalicOS, so in plain words, what they notice and not how it was made:

- The newest on top. Each version with its date and these parts, only the ones that have something in them: **New, Changed, Fixed, Removed, Security, Known problems**
- At the very top a part **Coming next**. Every merge into `main` that a person can notice adds its line there, in the same merge. So nothing has to be remembered on the day of the release
- A fix says what went wrong for the person: "The pointer no longer jumps when you move it slowly", not "TpPoint rounding"
- **Known problems** is honest and stays until they are fixed
- What an update needs from the person, if anything, stands first
- The release page shows the same text, with one or two pictures of what is new. The full list of changes since the version before is linked

**For 0.1.5, once:** the text covers everything since 0.1.0, because it is the first one people can download: first what CalicOS is and what is in it, then the changes, with a short entry for each of 0.1.1 to 0.1.4. The old entries stay below, as they are.

## Planned for 0.2

Steve, 31 December 2026, 15:13: "For version 0.2. Let's plan 0.2 things. And let's move WireGuard and drive encryption into that." 0.1 is the core that works. This list is only a plan, and starts after that.

- [ ] The update manager ([UPDATES.md](UPDATES.md), roadmap 9b) and the full review of the network code (roadmap 5). Moved here by Steve on 2 January 2027, 16:01
- [ ] Drive encryption, TPM and key backup ([ENCRYPTION.md](ENCRYPTION.md), roadmap 13a)
- [ ] WireGuard ([IPV4-UPGRADE.md](IPV4-UPGRADE.md#wireguard), roadmap 15b)
- [ ] Encryption for the web and email, TLS (roadmap 16). Moved here on 1 January 2027, so that the core is finished sooner. The browser, email, news, weather and Claude without another computer in between wait for it

*Steve hasn't said yet whether the GUI, and what was paused on the same day, belong to 0.2 or later.*

*This changes the table above:* there, "ring 3 finished" was an example of what makes 0.2.0. It isn't one any more, because ring 3 is part of the core, and so of 0.1.

## Milestones

| Version | Date | What |
|---|---|---|
| 0.1.0 | December 2026 | The first CalicOS of its own: built offline from its own source, desktop, network, SSH, UEFI loader |
| next | | Candidates: ring 3 for every program, SQLite, all of the memory in use |

## What each version was tested on

*Passed*, *part* (says what is missing), *failed* or *not tested*. Never empty.

| Version, build | Date | QEMU | VirtualBox | HP EliteDesk 705 G4 | MacBook Pro 2009 |
|---|---|---|---|---|---|
| 0.1.0, ae37a93 | 31 Dec 2026 | Part. Start-up 25 of 25 and the UEFI compiler tests, on this build. Ring 3, storage, updater and 42 games on 83c3c20, two small repairs earlier. **The ring 3 attack test fails** | Not tested | Part. Updated over the network, kept after its two-minute trial: desktop, disk and network. By hand: not yet | Part. Updated over the network, starts with the new loader. By hand: not yet |
| 0.1.1, 23bc0a6 (still says 0.1.0 on the screen) | 31 Dec 2026 | Start-up 25 of 25, compiler, UEFI, two systems, memory with 4 and 16 GB, storage, ring 3, permissions and 42 games: passed. Attack test: 10 of 11 rounds passed. Round 6 stopped once while memory was filled on purpose, and passed when repeated | Not tested | Part. Updated over the network and kept. 1,481 MB of memory instead of 510. By hand: not yet | Part. Updated over the network and kept. 2,046 MB instead of 510. By hand: not yet |
| 0.1.2, b28e6ba (still says 0.1.0 on the screen) | 31 Dec 2026 | On this build: start-up 25 of 25, compiler, memory with 4 and 16 GB, SSH shell, ring 3, two systems: passed. On the build before it, two small changes earlier: UEFI, permissions, documents, storage, Recycle Bin and 42 games: passed. Attack test: rounds 16 and 17 passed, 18 stopped once with memory filled on purpose, then passed. The cause is repaired | Not tested | Part. Updated over the network at 13:19 and kept after its trial: desktop, disk, network, SSH. SQLite: 20,000 rows, index and integrity check right, 2.4 s. Not yet: three restarts, storage test, mouse, keyboard, sound, games | Not tested: waits until Steve is done with it |
| 0.1.3, 99044fe (still says 0.1.0 on the screen) | 31 Dec 2026 | All twelve usual tests on this exact build: start-up 25 of 25, compiler, memory, SSH shell, UEFI, ring 3, permissions, documents, storage, two systems, 42 games, Recycle Bin: passed. Attack test: rounds 22 to 24 passed, 18 to 21 on the build before. Pointer: played-in finger movements, PS/2 and USB mouse devices | Not tested | Part. Updated over the network at 13:46 and kept after its trial: desktop, disk, network, SSH. Not yet: three restarts, storage test, mouse, keyboard, sound, games | Not tested: waits until Steve is done with it |
| 0.1.4, 5520e5d (still says 0.1.0 on the screen) | 31 Dec 2026 | All twelve usual tests on this exact build passed: start-up 25 of 25, compiler, memory, SSH shell, UEFI, ring 3, permissions, documents, storage, the loader's 32 cases, games and programs, Recycle Bin. Attack rounds 25, 27 and 28 passed | Not tested | Part. Updated over the network at 14:49 and kept after its trial: desktop, disk, network, SSH. The loader on it is still the old one. Not yet: three restarts, storage test, mouse, keyboard, sound, games | Part. Updated over the network at 14:58 and kept after its trial: desktop, disk, network, SSH. The loader on it is still the old one. Not yet: three restarts, storage test, trackpad, keyboard, sound, games |
| 0.1.4, build 5 (8d4e8ff; not 0.1.5 yet: the updater on the machines says 0.1.5, the screen 0.1.0) | 31 Dec 2026 | All twelve usual tests on this exact build passed, memory with 4 and 16 GB included. Attack rounds 32, 33 and 34 passed | Not tested | Part. Updated over the network and kept after its trial: desktop, disk, network, SSH. 5619 MB above 2 GB in use as a pool, the disk cache lies there. Not yet: a ring 3 program with more than 256 MB, three restarts, storage test, mouse, keyboard, sound, games | Part. The same as the HP, with 1788 MB above 2 GB. Not yet: the same list, with the trackpad |
| 0.1.4, build 7 (db1b5cb) | 31 Dec 2026 | All twelve usual tests on this exact build passed, memory with 4 and 16 GB included, and every operator in constants for ring 3. Attack rounds 30, 41, 43, 44, 45 and 46 passed. Build 6 was never installed: it changed a file that both systems of a computer share | **Passed,** 7.2.24: BIOS and UEFI; SATA, NVMe and USB; 1, 2 and 4 processors; 2 and 4 GB; three network cards; PS/2 and USB mouse and keyboard; all ring 3 programs and the memory filled on one of them. Not tested: BIOS from NVMe, which VirtualBox can't start. Nobody listened to the sound | Part. Updated over the network and kept after its trial. Hardware tests: processors, devices, clock, sound driver, files and SQLite passed. **Failed: a ring 3 program freezes or restarts it.** Not yet: three restarts, mouse, keyboard and sound by a person | Part. Updated and kept after its trial. Hardware tests: processors, devices, clock, files and SQLite passed. **Failed: no sound.** Not yet: memory, three restarts, the pointer with a real finger |
| 0.1.4, build 8 (be7c7d9) | 31 Dec 2026 | 16 usual tests passed, with the new ones for logging (11 parts), SSH out and in, ring 3 parts and sound. Attack rounds 47, 48 and 49, constants and the test after errors passed. Four update slot tests passed. Power cut test: 0 damaged disks on SATA, NVMe, IDE and USB. In it: ring 3 on AMD, the MacBook's sound, SSH out, logging, the storage review, ring 3 parts and sound | **Part,** 7.2.24. Six of seven machines passed everything. **The machine that runs from USB failed 2 of 5 runs** (known problem 93). Not tested: BIOS from NVMe | Part. Updated over the network. **Ring 3 works:** twelve steps, programs with 4 to 384 MB and the memory test passed. Hardware tests: all passed but the file check's 11 old entries (known problem 90). Three restarts passed (SSH back after 30 s each time, start-up 4.8 s). Not yet: mouse, keyboard and sound by a person | Part. Updated over the network. Hardware tests passed, sound driver and memory included, but for the same 11 old entries. Three restarts passed (SSH back after 30 to 32 s, start-up 11.2 s). It kept showing a pulled-out stick's drives until a restart (the older USB controllers don't notice). Not yet: whether sound is heard, the pointer with a real finger |
| 0.1.4, build 9 (5cb868e) | 1 Jan 2027 | All usual tests passed, with all parts of the kernel, log, shutdown, SSH and sound tests, memory from odd to very large, AMD, and attack rounds 51 to 56. Power cuts on seven kinds of disk, also during an update and with a database: no damage. The updater went forward, on and back | **Five of the six machines that VirtualBox can start passed,** 7.2.24, the one that runs from USB four times in a row (93). The sixth (UEFI from SATA) passed all but an out-of-date check of our own in one run, **and didn't reach the desktop in the next** (known problem 110). Not tested: BIOS from NVMe | **All but storage.** Updated over the network at 15:59. Three restarts, both systems, 8 processors, clock, sound card, a program with 389 MB, database: passed. Storage: files are right, but the file check finds the eleven old folder entries (90). By hand, not yet: mouse, keyboard, sound, games | **All but storage,** the same way, at 16:07. Three restarts, 2 processors, clock, sound card, a program with 389 MB, database: passed. Storage: the same eleven entries (90). By hand, not yet: mouse, keyboard, sound, trackpad |
| 0.1.4, build 10 (4ae9b445) | 1 Jan 2027 | All usual tests passed in virtual machines, with the ring 3, kernel, log, shutdown, worker and USB plug tests | **All six machines that VirtualBox can start passed,** and the one with UEFI from SATA ten times in a row (110) | **All passed.** Updated over the network at 20:36, with a USB stick in. Three restarts of 30 s, 8 processors, clock, sound card, a program with 389 MB, database. Storage passed after the old folder entries on C and D (90) and one lost block on D were repaired. The power button shut it down cleanly (that was still build 9). By hand, not yet: mouse, keyboard, sound, games | **All passed.** Updated at 20:11. Three restarts of 30 s, 2 processors, clock, sound card, a program with 389 MB, database. Storage passed after eleven folder entries (90) and one lost block were repaired. By hand, Steve: mouse, keyboard and sound are good |
| 0.1.4, build 12 (7701a9d0) | 2 Jan 2027 | All 101 runs of the full series passed; one of them (copying over SSH) on its second try, a fault of the test. Six files that the start needs, damaged on purpose in the new system: with five of them the old system came back (the sixth: 118). Build 11 was never installed | **All six machines that VirtualBox can start passed,** and the one with UEFI from SATA nine more times. Three runs before that failed only in the memory check, a fault of the check. Not tested: BIOS from NVMe | **All passed.** Updated over the network at 00:25. Three restarts of 25 to 33 s, 8 processors, clock, sound card, a program with 389 MB, storage, database. A crash on purpose: after the restart its record was in `Crashes.log`, for the first time on a real computer. By hand, not yet: mouse, keyboard, sound, games | **All passed.** Updated at 00:31. Three restarts of 30 s, 2 processors, clock, sound card, a program with 389 MB, storage, database. By hand: not repeated since build 10 |
| 0.1.4, build 13 (64b456e2) | 2 Jan 2027 | 114 of 116 runs of the full series passed. The two others were not CalicOS: QEMU itself crashed twice when a USB hub was pulled out (three of three passed when repeated), and one check compared memory behind its own block (repaired, three of three). All database tests passed as well | **All six machines that VirtualBox can start passed.** Not tested: BIOS from NVMe, which VirtualBox can't start | **All passed.** Updated over the network at 03:20. Three restarts of 30 to 33 s, start-up 4.9 s, 8 processors, clock, sound card, a program with 389 MB, storage, database. By hand, not yet: mouse, keyboard, sound, games | **All passed.** Updated at 03:18. Three restarts of 30 s, start-up 12.5 s, 2 processors, clock, sound card, a program with 389 MB, storage, database. By hand: not repeated since build 10 |
| 0.1.4, build 14 (0aa438d8) | 2 Jan 2027 | All 119 runs of the full series passed | **All six machines that VirtualBox can start passed.** Not tested: BIOS from NVMe, which VirtualBox can't start | **All passed.** Updated over the network at 04:15. Three restarts of 30 to 33 s, start-up 4.9 s, 8 processors, clock, sound card, a program with 389 MB, storage, database. By hand, not yet: mouse, keyboard, sound, games | **All passed.** Updated at 04:10. Three restarts of 30 s, start-up 12.5 s, 2 processors, clock, sound card, a program with 389 MB, storage, database. By hand: not repeated since build 10 |
| 0.1.4, build 15 (c9a093cc) | 2 Jan 2027 | All 168 runs of the full series passed. Two of them on the second try: one was the test's own observer out of memory, the other probably the test too, not proven | **All six machines that VirtualBox can start passed,** 7.2.24: 123 checks. Not tested: BIOS from NVMe, which VirtualBox can't start | **All passed.** Updated over the network at 12:28. Three restarts of 30 to 37 s, start-up 4.9 s, 8 processors, clock, sound card, a program with 389 MB, storage, database. **The loader on it is still the old one.** Not tested: mouse, keyboard, sound, games by a person | **All passed.** Updated at 12:27. Three restarts of 30 s, start-up 12.5 s, 2 processors, clock, sound card, a program with 389 MB, storage, database. **The loader on it is still the old one.** Not tested: what needs a person. **The HP 17 laptop, a third computer, passed too,** with the new loader: one start of 10.7 s, all its memory (7880 MB), both disks, clock, 4 processors, sound card, storage, database. Restarts weren't tested: after one it starts Linux |

### What a computer has to pass

1. The update arrives over the network and is kept after its trial
2. Start-up to the desktop, three times, without a stick
3. Disk: the storage test's files are written, read back and still right after a restart
4. Network, SSH and the clock
5. Mouse, keyboard and sound, tried by a person
6. Ring 3: its test, and three games
7. Memory: noted at the start and after a day

## Before the first change

- [ ] The number is typed in about ten places. Keep it in one: `calicos_ver` in the kernel, and let the others read it
- [ ] `HomeSys.HC` has it too. The updater refuses a version that changes this file, because both systems on the disk start with it. So it has to read the number from the kernel first

## No upload until Steve says so

Steve, 2 January 2027, on the questions in the roadmap.

- **May the image of 0.1.5 be uploaded to GitHub's Releases page** when all its tests have passed? Nobody is told about it until you say so. *Suggestion:* yes, after the check for keys and private things. **Answer:** **No, not yet.** "I want to make it more of an official presence rather than limp into existence. I want to unveil a little bit, so let's stay private, prepare for that, but we have to prepare for a couple of things to be in place before we hit the go button." *So nothing is uploaded, not even quietly. Everything is made ready: the image and its check for private things, the download page, the change log. Before it: a new video with pictures from the screen and descriptions, which he makes with another session. He gives the word himself.*

## A clean history before the public release

Steve, 2 January 2027, on the questions in the roadmap. A condition for the release. The plan is written first, and nothing is rewritten before he has read it and named the day (note 68).

- **The old dictionary with the slurs is gone from the next build, but GitHub still has it in the history.** Taking it out means rewriting the whole history: every commit gets a new number, and every copy has to be fetched again. *Suggestion:* leave it. **Answer:** **Take it out, as the one exception to "never rewrite history".** "We have to have a sanitized code base, and that's one of the reasons I don't want to release until we're ready. That's one of the requirements for public release is to make sure that we have a start to finish sanitized code base." *How: note 68. Not before he has seen the plan and given the day.*
