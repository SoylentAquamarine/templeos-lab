# Changelog

What people who use CalicOS notice, newest on top. How it is written: [docs/VERSIONS.md](docs/VERSIONS.md#the-change-log). Every known fault: [docs/KNOWN-PROBLEMS.md](docs/KNOWN-PROBLEMS.md). Changes to the language: [docs/CALICO-C-CHANGELOG.md](docs/CALICO-C-CHANGELOG.md).

## Coming next

Not a version yet. The MacBook and the laptop run **build 17 of 0.1.4** since 2 January 2027, the HP build 15. It becomes 0.1.5 when it has passed every test, on the hardware and in VirtualBox too. "In QEMU" below means: tried only in a virtual machine so far.

**New since 0.1.4**
- The dictionary is now ten everyday words with meanings written for CalicOS, in place of the old one, which had slurs in it. Word lookup, suggestions while typing and the Vocabulary quiz work with these ten. An update removes the old files from your disk, the rescue copy's too. More words can be added in one text file. In QEMU
- When the settings file is damaged, CalicOS says so in a window, starts with the usual settings and keeps up to three old files. In QEMU
- CalicOS uses the memory above 2 GB. On our HP that is 5.6 GB more, on our MacBook 1.8 GB. The disk's cache lies there now, so programs get more room below
- A program that runs behind walls (ring 3) can use up to 4 GB instead of 256 MB. In QEMU, with 1 GB
- The music player, Calico Music and OldDisks run behind walls (ring 3) too. They see only files that you pick, in a window of the system. Each song runs by itself, without access to files or the network. In QEMU
- CalicOS logs in to other computers with SSH, in a terminal window, and copies files both ways. In QEMU
- Shutting down and restarting give you 5 seconds to cancel, name windows with unsaved text, and finish what is being written. A short press of the power button does it too. The choices are in Control Panel > Power. In QEMU
- `C:/Tools`, a folder for tools that belong to CalicOS but run on other systems. The first one unpacks CalicOS files on Linux
- A test worker, for computers that CalicOS is tested on: it fetches signed test programs from one other computer, runs them and sends back the results. It is off until you give it an address and a key. See Settings, Test Worker
- Large changes on the screen are drawn much faster: 124 ms before and 1 ms now on our HP, 39 and 7 ms on our MacBook, measured with test programs
- CalicOS starts in the screen's own size if you haven't chosen one. "Everything twice as large" is on the Display page for large screens. In QEMU
- Your own programs run behind walls too, and may ask to read a folder outside their own. The answer counts for that one folder, until the program ends. In QEMU
- What you type in the terminal runs behind walls (ring 3): a mistake ends only its line. Before something is changed or deleted, a window asks. Work on the system itself goes in Start > System > Terminal with full rights, which is yellow and asks first. In QEMU, comes with build 10
- CalicOS starts from a disk on an old IDE controller, and finds disks when an Intel computer runs its controller in RAID mode. In QEMU, comes with build 10
- A background task that meets a disk error or a damaged file and doesn't deal with it no longer stops the computer. Only that task ends, the log says so, and a window tells you if it was a part of the system. In QEMU, comes with build 14
- The window that shows the network's traffic runs behind walls (ring 3) and asks before it shows anything. In QEMU, comes with build 14
- A test job never opens a question on the screen: every question gets No, and the job's output says how many there were. In QEMU, comes with build 14
- The Command Prompt, for files and programs without programming: `dir`, `copy`, `move`, `del`, `help` and more, in a window or without the desktop. In QEMU, comes with build 15
- The start menu has the Command Prompt (2), and safe mode with it (3) or with the Calico C terminal (4). In QEMU, comes with build 15
- The computer's clock can keep UTC, as Linux does. See Date and Time. Comes with build 15

- The help was checked from beginning to end: about 45 pages corrected, and new ones about the desktop, programs and developing
- The licence notices come with the system, in `C:/System`
- CalicOS can start another system once, such as Linux on the same computer, and comes back at the next start. Installed beside Linux, it starts from the partition it came from, and no other one takes its place. In QEMU

**Changed since 0.1.4**
- 41 of the 152 examples run behind walls (ring 3) when they are started from Files or with F5. In QEMU
- Calico Music deletes songs only in its own folder. Use Files for others
- The slowest movement of mouse or finger is one pixel, however fast the pointer is set
- No update server is built in. Its address is in `C:/etc/Update.TXT`
- In lists, Enter chooses and Esc chooses nothing. Esc used to take the marked line

**Fixed since 0.1.4**
- On some computers only about 2 GB of the memory was used. From build 15 on all of it is, after the new loader is installed
- Disks that sleep when CalicOS starts are woken and found. Comes with build 15
- A link, macro, picture or song in a document from elsewhere can no longer do harm by itself: what it starts runs behind walls, or you are asked first. In QEMU, comes with build 15
- Text that a program prints can no longer press a link or button. In QEMU, comes with build 15
- A help page or text that you only read is not written again when you close it with Esc. In QEMU, comes with build 15
- A question in safe mode, without the desktop, no longer restarts the computer. In QEMU, comes with build 15
- A program that is ended while it writes a file no longer leaves lost space on the disk. In QEMU, comes with build 15
- SSH, disk warnings, sound and the display trial go on after an error. In QEMU, comes with build 15
- One wrong reading of the clock no longer holds the computer up for 43 seconds, and no longer upsets the time, the log or a wait. In QEMU, comes with build 15
- Plugging in a gamepad no longer disturbs a USB tablet. Comes with build 15
- A copy that is stopped in the middle gives its room on the disk back. In QEMU
- `DskChk('C',TRUE);` separates two files or folders that share the same room on a FAT disk. In QEMU
- Programs that start many tasks on a second processor no longer use up the memory. In QEMU
- When there is no memory for a new task, only the program that asked ends, not the whole system. In QEMU
- Databases (SQLite): a full disk, a disk error, or a program ended while it writes no longer leaves a database that can't be used. Small writes go to the disk together. In QEMU
- Ending a program while it makes, deletes, renames or moves a file no longer harms the disk. In QEMU
- A picture that is damaged is named, and no longer shown as a wrong picture. In QEMU
- "Shut down anyway" keeps the unsaved text of development tabs on a slow disk too. In QEMU
- A window or menu no longer misses a key or Ctrl-Alt-C that comes just as it begins to wait. In QEMU
- When a program ends before it has done what another one waits for, the other one goes on. In QEMU
- Programs that use several processors no longer lose messages or text between them, or stop a processor. In QEMU
- A USB stick that never confirms what it has stored can be written all the same. CalicOS tells you once, and waits 10 seconds for it before it switches off. In QEMU
- One odd value of the clock no longer makes CalicOS give up a good IDE or USB disk. In QEMU
- A damaged file no longer stops the start if CalicOS can do without it, and its name is in the log. Damaged settings are kept as a copy, and CalicOS starts with the usual ones. In QEMU
- The network card of our HP is started afresh after another system has used it. Not tried on the HP yet
- One line in a program behind walls could stop the whole system, and what such a program wrote or saved as a setting could run with full rights. In QEMU
- A program whose last line ends right after its `;`, without an Enter, no longer gives an error
- If a disk fails while CalicOS starts, the desktop comes all the same, files can be read, and a window tells you that nothing more is written there. A single wrong value of the clock no longer counts as a failed disk. In QEMU
- The name of a file or folder can no longer run a command when it is listed, for instance from someone else's stick. From TempleOS too
- Ctrl-Alt-C and Ctrl-Alt-X at a bad moment no longer freeze the system or lose disk space
- Safe mode (3 in the start-up menu) starts from any SATA, NVMe or USB disk, and uses one processor as it says. In QEMU
- A disk that could not write something down is no longer believed when it says yes the second time: you hear of it. The desktop goes on while a slow disk works. In QEMU
- The network: CalicOS notices when another computer has its address, connections end with their program, and one SSH command right after another no longer has to wait. In QEMU
- When the firewall's rule for a connection goes before the connection has ended, the connection ends at once and says why. It used to try 1000 times a second for up to 20 seconds. What the firewall stops again and again is one line in the log, with a number. In QEMU, comes with build 10
- A USB stick that is pulled out is gone at once, behind hubs too, and nothing meant for it goes to the next stick. In QEMU and VirtualBox
- The compiler: a line such as `a=b=0` could give `a` a wrong value, and `a=(b+=1)` could change the memory behind `b`. Both came from TempleOS. 7349 small tests watch over it now
- The compiler: `if (b<256)` with a one-byte `b` was answered wrongly. From TempleOS too
- FAT: a file can be saved beside one whose longer name begins with the same eight letters
- Saving is faster, and typing goes on while a disk is slow. A system on a USB stick gains most. In QEMU and VirtualBox
- A program behind walls no longer ends without a word when it asks for a menu that makes no sense. In QEMU
- A stick that can't be ejected says why, and one that doesn't know the eject command can come out
- The start-up log no longer copies what stands in open windows
- The log: one file that can't be written no longer holds up the others, a crash's own line always gets its place, and a stop counts as clean only when everything is on the disk
- SSH to other computers: a file that is replaced there is never lost when the connection breaks, and a dead connection ends after about a minute. In QEMU
- About, the welcome page and the start-up say the right version
- Intel network cards work after a start from a USB stick too. In QEMU
- A program could be refused a large piece of memory although much more was free. Freed pieces are joined again now

**Removed since 0.1.4**
- `C:/Downloads`, a leftover from TempleOS. Its Linux tool is in `C:/Tools`

### Draft of the text for 0.1.5

*0.1.5 will be the first version to download, so this text covers everything since 0.1.0. Check it line by line on the day: what was still "in QEMU", and what has come in since.*

**What CalicOS is.** A small operating system for ordinary PCs, with a desktop, that one person can understand. It is built on TempleOS 5.03 by Terry A. Davis. Everything is written in one language, Calico C. The source comes with it, and CalicOS builds itself from it. **It is young. Don't put it on a computer that holds anything you need.**

**What is in it**
- A desktop with a Start menu, a taskbar, My Computer, a Recycle Bin, a Control Panel with more than 20 color themes, and help pages
- Files, a terminal, an editor, a development window with tabs, a database (SQLite), a music editor, a player for MOD songs
- About 40 games and small programs, Solitaire and Minesweeper among them, and a desktop cat
- Wired network, a firewall that lets nothing in except SSH from your own network, and the time from the internet
- It starts with UEFI and with the older BIOS, from SATA and NVMe disks and USB sticks, and has an installer
- It reads disks of other systems: ext2 to ext4, HFS+, ISO 9660 and UDF. In QEMU

**What an update needs from you**
- Nothing. The new version is tried for two minutes. If the desktop, the disk or the network doesn't work, the old one comes back. A computer without a watchdog may need its power button once, if it stops completely

**New**
- All of the computer's memory is used, not only 512 MB
- A database: type `Sql("C:/Home/my.db");`. It has a help page, an example and a guide
- The Windows key, or Command on a Mac, opens and closes the Start menu. Terry's own menu is on F12
- Files and folders can be hidden. Files and `Dir` leave them out, and `Dir` says how many there are
- The desktop cat is there from the start, and rides up on the Start menu. Whoever switched it off keeps it off
- `C:/Tools`

**Changed**
- Windows have more room around the words. Scroll bars are twice as wide, with an arrow button at each end, and their size can be set in the Mouse settings
- The pointer goes one step at a time when you move slowly and crosses the screen when you move fast. It is drawn more often, about 105 times a second in QEMU instead of 30
- `Del` and `DelTree`, typed by a person, put things in the Recycle Bin. `DelGood` and `DelTreeGood` delete for good. Programs delete as before
- Budget, GrModels and Vocabulary run behind walls, like nearly all games
- USB sticks show on the left, under the Recycle Bin
- In lists, Enter chooses and Esc chooses nothing

**Fixed**
- The computer no longer stops when an error happens while another one is being handled
- A program that uses up all memory ends, and the rest goes on
- When memory was short, the screen stood still for three seconds and a window could disappear for good
- Large pieces of memory were refused although enough was free

**Removed**
- `C:/Downloads`

**Security**
- Broken lines and damaged programs are thrown at the system on purpose, in rounds. What they found is repaired: see [docs/SECURITY-TESTS.md](docs/SECURITY-TESTS.md)
- **Still: don't run programs from people you don't trust**

**Known problems**
- The pointer jerks on the MacBook's trackpad when a finger moves slowly. Two fingers don't scroll, and tapping doesn't click
- Eject can say "In use" when a USB stick isn't in use
- About shows the wrong version number
- Only one USB stick is shown at a time
- What you type at the command line can change the whole system, and so can a click on a button inside a document
- No Wi-Fi. Sound hasn't been checked on a real computer
- Not tested in VirtualBox since 27 December
- The full list: [docs/KNOWN-PROBLEMS.md](docs/KNOWN-PROBLEMS.md)

## 0.1.4 (31 December 2026)

The screen still says 0.1.0.

- **New:** files and folders can be hidden. Budget, GrModels and Vocabulary run behind walls
- **Changed:** what you delete with a typed command goes to the Recycle Bin
- **Fixed:** when memory was short, the screen stood still for three seconds and a window could disappear for good.
- **Known problems:** the pointer jerks at slow speed on the MacBook. Eject can say "In use" for no good reason

## 0.1.3 (31 December 2026)

The screen still says 0.1.0. On the HP only.

- **New:** the trackpad has a speed of its own in the Mouse settings
- **Changed:** the pointer goes slowly when you do, fast when you do, and is drawn more often
- **Fixed:** a program that finds no memory ends, instead of stopping the whole computer

## 0.1.2 (31 December 2026)

The screen still says 0.1.0. On the HP only.

- **New:** a database, SQLite. The Windows or Command key opens the Start menu. The cat is there from the start
- **Changed:** more room in windows and menus, wider scroll bars, USB sticks on the left. Terry's menu moved to F12
- **Fixed:** the computer could stop when memory was full and the network wanted to say something. An error inside the handling of another error is dealt with properly

## 0.1.1 (31 December 2026)

The screen still says 0.1.0.

- **New:** CalicOS uses all memory below 2 GB: 1,481 MB on the HP and 2,046 MB on the MacBook, instead of 510
- **Fixed:** an error during another error ran on without end and stopped the computer. A small program could take a large piece of memory it didn't need

## 0.1.0 (December 2026)

The first CalicOS of its own. The number has been in the system since 27 December; the build that was tested under it is from 31 December (ae37a93). There was no change log for these days, so this is only the short of it.

- **New:** the desktop with its Start menu, taskbar, themes and Recycle Bin. The Control Panel, My Computer, tabs, the development window, Solitaire, Minesweeper, the cat. A firewall. An installer. Disks of other systems can be read. Updates over the network that go back by themselves
- **New:** nearly all games run behind walls (ring 3) and ask before they use the network or read your folders
- **Changed:** CalicOS builds itself offline from its own source, with its own UEFI loader. The letters are smooth and larger
- **Fixed:** many faults with disks, USB sticks and power cuts. The larger ones are in [docs/KNOWN-PROBLEMS.md](docs/KNOWN-PROBLEMS.md#closed)
- **Security:** opening a document can't run code any more

## 2026-12-26 (evening) � RTL8168 receive fixed, SSH to the HP, TempleOS installed on the NVMe

- RTL8168ep (HP): receive works and SSH reaches the HP in legacy and UEFI mode. The MAC is taken over from the DASH controller in Linux order, with a reset after it. The interrupt status is acknowledged, and receive restarts after "no free entries". PCIe no-snoop is off, and shared rings are flushed from the cache. The boot log has short card diagnostics and is saved every 10 s.
- NVMe install: `tools/nvme-install/NvInstall.HC` copies the stick to the NVMe over SSH. It marks the NVMe's kernels, and a marked kernel mounts the NVMe first as C, even with the stick in (`BootOnNVMe`, DskNVMe.HC). `tools/uefi/add-esp.sh` adds an EFI System Partition to every image. A retired script rehearsed the whole thing in QEMU.
- Done on the HP: install took 149 s, all blocks were verified, and it boots from the NVMe under UEFI with C on the NVMe. Fixed address 10.0.0.240 (`Home/NetCfg.TXT`).
- `ssh-keys.py` keeps the HP's address. Notification beep for permission prompts (user settings).

## 2026-12-26 — UEFI boot, network at boot, SSH server

### UEFI

- New UEFI loader (`tools/uefi`): boots the same stick on UEFI machines. The desktop is drawn on the firmware's framebuffer. PCI is reached through I/O ports, and device registers above 4 GB are mapped. Low memory is cleared, and kept clear of firmware areas. Tested in QEMU with OVMF, then on the HP: desktop, mouse and keyboard work.

### Network

- The network starts by itself at boot (`src/System/StartUp/NetBoot.HC`), and the result goes into `BootLog.TXT`.
- The fence now also allows the home network 10.0.0.x. Nothing past the router.
- RTL8168 (the HP's chip): switches its I/O ports on and wakes the PHY if UEFI left them off. Records chip and link state for the boot log. Still untested on the HP.
- TCP can accept calls now, off until `TCPListen(port)`: one port, only from our own network, at most 2 half-open.

### SSH server

- New `src/System/Network/Ssh/`: SHA-256/512, X25519, Ed25519, ChaCha20-Poly1305 in HolyC, all checked against Python's `cryptography`. An SSH server with key-only login. OpenSSH logs in and runs HolyC. See [ssh/README.md](docs/ssh/README.md).
- `tools/ssh-keys.py` makes the keys outside the repository and sets up `ssh templeos`.

## 2026-12-25 — NVMe storage on VirtualBox

### Verified in TempleOS

- Compared all six PCI BARs from the hardware scan with two live configuration reads. The controller registers use BAR0. The earlier port value came from BAR2. Read controller capabilities through the uncached alias.
- Added a standalone HolyC test for polled NVMe queues. Identified one 128 MiB namespace with 512-byte logical blocks. Verified 40 reads including both boundaries. Wrote a pattern to one zero sector on the disposable disk, flushed, compared every byte, restored zeros and verified the restoration.
- Replaced unsupported conditional expressions in the PCI report with numeric decode and bus-master flags. Refreshed the CD after swapping diagnostic images.

See [test procedure and screenshots](legacy/tools/nvme-test/README.md). The standalone experiment is separate from the packaged detection driver.

### In progress

- Prepared an isolated storage VM with a cloned IDE system disk and a fresh NVMe test disk. The controller BAR differs between VMs. Use the actual configuration for each run.
- Stock block dispatch has no NVMe case. Stock Fmt selects FAT32 only for ATA. Kernel integration, filesystem mounting, persistence and disk utilities require separate verification. NVMe boot remains out of scope.

### Kernel integration checkpoint

- Added an experimental block dispatch and FAT32 format path for a disposable clone. The kernel compiled without warnings or errors. IDE reboot stopped in the debugger during ATAPI setup. No FAT32 mount or file test has passed yet.
- Recovered the IDE boot on TempleStorage. The fault came from an empty CD/DVD port answer at install time. Booted stock drive D, reinstalled C with the upstream VM-installer answers through XTalk (probe 1 HD, probe 2 DVD) with 0 errors and 0 warnings. The patched kernel now boots from C, and C, D and T mount correctly ([screenshot](legacy/tools/nvme-test/st14.png)).
- Connected NVMe to the block layer as drive L ([NvBlk.HC](legacy/tools/nvme-test/NvBlk.HC)). On the disposable scratch disk, a FAT32 format and mount passed, along with create, growth, copy, rename, subdirectory and delete, and DskChk with 0 errors. The data persisted across a hard power-off (verified from the host) and a cold boot (remounted and compared in the guest). TempleOS 5.03 has no defragmentation tool. Linux fsck.fat rejects TempleOS-formatted FAT32 volumes, ATA ones included. NVMe boot is still deferred.
- Wrote a legacy-BIOS TempleOS boot stick for the HP EliteDesk: the TempleStorage image's boot loader, C and D, plus the Arch installer restored on a third partition. It was verified against the image. The HP's internal drive was not touched. This is a boot test only: TempleOS cannot read the HP's disks after start-up until the kernel can read NVMe during boot.
