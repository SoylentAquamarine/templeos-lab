# Background of the roadmap

Moved here word for word from [ROADMAP.md](../ROADMAP.md) on 2 January 2027, so that the roadmap itself is short. The order of work is there. If the two disagree, the roadmap wins. Don't read this from end to end: find the heading with `git grep -n '^#' docs/ROADMAP-BACKGROUND.md`.

## Done

- [x] Classic desktop
- [x] Sound: Sound Blaster 16 and AC97
- [x] Network: Intel card, automatic addresses, name lookups, ping
- [x] Connections (TCP), outgoing only, and safe display of text from outside
- [x] Settings folder with icons
- [x] Help pages for Settings, network, sound and drivers

## Today (28 Dec 2026)

- [x] HP starts from its own NVMe again, with the current system (USB stick kept as a spare start). Its settings had no name server, which stopped the network clock; fixed.
- [x] Network: when the router doesn't answer right after power-on, ask again after 30 seconds (was 5 minutes); before a lease runs out, ask any router, not only the first (RFC 2131). Tested in QEMU.
- [x] MacBook starts from its own disk; mouse and network stay up (checked with heartbeat logging to linuxbox).
- [x] Folder layout, step 1: our files out of Home into `System`, `etc` and `Logs`; the 26 MB word list gone. Tested in QEMU. See [docs/FILE-LAYOUT.md](FILE-LAYOUT.md).
- [x] Folder layout step 1 on the HP and the MacBook: both start from their own disks on it, desktop, mouse and network checked.
- [ ] HP: the USB mouse sometimes never moves after start-up (twice today). The kernel now logs why; waiting for it to happen again.
- [x] Folder layout step 2: TempleOS's own folders moved by the build (`legacy/tools/relayout.py`: 667 files, 4,966 paths rewritten). Image d70b244 starts to the desktop in VirtualBox and QEMU. See [docs/FILE-LAYOUT.md](FILE-LAYOUT.md).
- [x] Step 2 on the HP and the MacBook: new image d70b244 on both sticks, each internal disk updated from its stick (settings kept). Both start from their own disks to the desktop, mouse and clicks checked.
- [ ] Bug: a USB stick that stops answering ("USB bulk timeout", "disk I/O error") freezes the whole HP, SSH included, after a warm restart. A failing disk must give errors, not stop the system.

## Networking tools and security applications (29 December 2026)

- [ ] Command-line diagnostics: ping, traceroute, DNS lookup, interface and routing status, and active connections.
- [ ] Graphical Nmap-like network scanner: authorized host discovery, port and service identification, and results display.
- [ ] Graphical Wireshark-like packet analyzer: live capture, protocol decoding, display filters, and PCAP import/export. **Works in QEMU, 30 Dec 2026: Start > System > Packet viewer. Not tried on real hardware.**
- [ ] Snort-like network intrusion detection (IDS): passive traffic inspection, signature/rule matching, alerts, and event logs. Integrate with the existing firewall and system logs; automatic blocking is not required. (Works in QEMU: rules, port scan alert, event file. Repeated SSH failures not yet tried. See IDS.DD.)
- [ ] Share capture and network diagnostic interfaces; use Calico C for native applications, with appropriate permissions and resource limits. Review third-party licensing before borrowing code; all build inputs must remain repository-contained. (Shared frame ring, capture filters, report and PCAP export work in QEMU, 29 Dec 2026; not tried on real hardware.)
- [ ] Test on authorized lab networks and document each tool. Priority One remains the mandatory gate before new feature development.

## Hardware, alongside

- [ ] **USB**: keyboard, mouse and memory sticks work on both real machines. What is left is item 9a
- [x] **Storage**: the HP starts from its own NVMe disk and the MacBook from its SATA disk (AHCI). Disk tools are under [Disk tools](#disk-tools)
- [x] Intel HD Audio
- [ ] More network cards: virtio, AMD PCnet, VMware vmxnet3, Realtek 8139 and 8168, NVIDIA nForce and others done. See [docs/HARDWARE.md](HARDWARE.md)
- [ ] Load a driver only when its hardware is present
- [x] Try it on a real computer: runs on the HP and the MacBook Pro
- [ ] Chipset and power (ACPI): proper switch-off and power settings. It was on hold until we used real hardware, which we do now

### More drivers, marked experimental

Steve, 30 December 2026: drivers for all the hardware we have, and for what most other computers have, written without owning it. Untested ones are **experimental**, and a hardware report tells us whether they load and work. Order, sources and rules: [docs/drivers/COVERAGE.md](drivers/COVERAGE.md).

- [ ] **First the safety net:** the experimental mark, skipping a driver that hung the last start, and the hardware report
- [ ] Wired network cards: from 65% of the ones seen in the world to about 95%
- [ ] Disks in Intel's RAID mode, which many office PCs use and where CalicOS now sees no disk
- [ ] Sound from the right output, headphones, game controllers
- [ ] USB network adapters, 2.5 gigabit, USB sound, newer touchpads
- [ ] ACPI, for laptops: battery, sleep, switch-off, and finding the touchpad
- [ ] Instructions for Secure Boot, which stops our loader on most newer PCs
- [ ] Wi-Fi, a project of its own, starting with the HP's Intel card

## Any virtual machine

- [ ] **CalicOS starts and works in any common virtual machine, with its standard settings** (Steve, 30 December 2026). QEMU and VirtualBox are done. VMware's main drivers exist but were never tried in VMware itself; its sound, free mouse pointer and screen are missing. Hyper-V's newer kind needs a whole set of drivers. Also ready-made files for each program, because not all can start from a stick. Valuable for the beta: see [docs/VIRTUAL-MACHINES.md](VIRTUAL-MACHINES.md)

## VirtualBox hardware sweep

Can be done in the background. The aim is a broad set of drivers, so CalicOS runs on anything VirtualBox can offer. It also gives us one tested procedure for new hardware, to use again on real machines.

For each piece of hardware: start the CalicOS image in a VM that has it, see what works, write or fix the driver, test it, record the result, and go on to the next. Rerun the earlier ones at the end.

| Kind | What VirtualBox offers |
|---|---|
| Video | VBoxVGA, VMSVGA, VBoxSVGA. Goes with [docs/VIDEO.md](VIDEO.md) |
| Network | AMD PCnet Am79C970A and Am79C973, Intel 82540EM, 82543GC and 82545EM, virtio |
| Sound | Sound Blaster 16, AC97, Intel HD Audio |
| Storage | PIIX3, PIIX4, ICH6, AHCI (SATA), NVMe, LSI Logic, LSI Logic SAS, BusLogic, virtio, USB, floppy |
| USB | OHCI, EHCI, xHCI |
| Mouse and keyboard | PS/2, USB mouse, USB tablet, USB multi-touch |
| Start-up | Old BIOS and UEFI |

List from the [VirtualBox manual](https://www.virtualbox.org/manual/ch08.html), 27 December 2026. Check it against the installed version.

- [x] Every row tested, with the results in a table here or in `docs/`: see [docs/VBOX-SWEEP.md](VBOX-SWEEP.md). Floppy is left for the FAT12 step
- [x] A short procedure for adding a driver, taken from doing it: in the same file

A driver that passes in VirtualBox is not proven on a real card.

## File systems

**The current scope is in [Disk and filesystem support](#disk-and-filesystem-support-29-december-2026)**, which replaces parts of this section. Kept here: the notes and rules.

Asked for by Steve on 27 December 2026. Comes after video. The goal is to share disks and memory sticks with other computers.

Today CalicOS reads and writes RedSea and FAT32, with long file names. The code for each kind is chosen at many separate places in `Kernel/BlkDev/`.

**First**

- [ ] **One place to plug in a file system.** Tidy those separate places into one small interface, so each new kind is its own file. RedSea and FAT32 must work exactly as before
- [ ] **PAUSED until the core works. Run the system from memory** (Steve, 31 December 2026: "Let's explore that. You get the boot process to build the RAM disk and hand off"). At start-up the system's files are copied to a RAM disk, and CalicOS runs from there, as Puppy Linux does.
   - **It fits:** the whole source is about 39 MB, 26 of it the dictionary. The RAM disk already uses CalicoFS (RedSea), Terry's own file system, so it would get a real job again: files in one piece, simple and quick, and nothing to lose in a power cut
   - **Only the system goes there.** Settings, logs, programs, games and people's own files stay on the disk, and so does everything that is saved
   - **It is a setting** (Steve, 12:04: "It has to be a configurable thing"): off, or on with its size, in the Control Panel beside the RAM disk
   - **Size, worked out from the source, not measured on a machine:** `C:/System` is about 35 MB, or 8 MB if the dictionary stays on the disk. Compiled files come on top. So 64 MB, what drive B has today, is enough for now, and 128 MB leaves room to grow
   - **Measure first,** in QEMU, on the HP, on the MacBook and from a slow stick: how long the start takes, and opening help, programs and the compiler, with and without. Files that were read are kept in memory already, so on a fast disk the gain may be small. From a stick it is probably large, and the stick could come out
   - *To answer:* what happens to a change in `C:/System`, does it go to both? An update still goes to the disk, into the system that isn't running. A computer with little memory leaves it out by itself, and so does safe mode. The folders must look the same either way
   - **Wanted even if it isn't faster** (Steve, 12:06): "Even if it doesn't give us much benefit, it's still cool. And it gives people control, and that's kind of what this project is." So the numbers decide what is switched on by itself, not whether it is built
   - **The person chooses what goes in,** in a running system too: a list of parts (system, help, dictionary, programs, games), each kept in memory or on the disk, with how much memory it takes and how much is left
   - **From a stick:** the start menu offers "Load everything into memory". It looks at how much memory there is, suggests what fits, and lets people change it. Then CalicOS runs without a hard disk, or without touching the one that is there, and the stick can come out. What isn't saved to a stick or disk is gone after switching off, and it says so. See [the live system](LIVE-ISO-DEPLOYMENT.md)
   - **Older computers** gain the most, because their disks are slow, but they also have the least memory. So the choice by itself must be careful: never so much that programs run short
   - **Video memory as a disk too,** on a tab of its own, because it's cool (Steve, 12:08). See [CalML](CALML.md#video-memory-as-a-disk)
   - Order: the numbers and a short design first, for Steve to read. Then the setting, the stick, and choosing the parts
- [ ] **FAT12 and FAT16**: old disks, floppies and small sticks. Small job, because it is close to FAT32
  - FAT12/16 file operations and formatting work in QEMU and pass Linux fsck (29 Dec 2026); not tried on real hardware. Copying many small clusters is slow. See [image tests](../tools/tests/FAT.md).
- [ ] **exFAT** (experimental reader works in QEMU, switched off by default: `EXFAT_ENABLE` in KernelA.HH, until its licensing question is settled): large memory sticks and SD cards. Medium job. Reading first, then writing. Microsoft [publishes the specification](https://learn.microsoft.com/en-us/windows/win32/fileio/exfat-specification). NTFS uses the same partition number (`0x07`), so look inside the partition to tell them apart

**ext3 and ext4: required since 29 December 2026** (was: nice to have)

- [ ] **ext4 and ext3, reading only.** Linux disks. Medium job. A disk that wasn't shut down cleanly may have changes waiting in its [journal](https://docs.kernel.org/filesystems/ext4/journal.html), so either apply them in memory or warn that files may be out of date
  - AHCI ext2, ext3 and ext4 read-only mounting and file access work in QEMU, and writes to ext4 are refused (29 Dec 2026). NVMe and USB not supported yet. See `src/System/Help/Ext.DD`.
- [ ] **ext4 and ext3, writing.** Large job, because the journal has to be handled correctly. Until then, never write to these disks

**Rules**

- Reading comes first and is tested before any writing code exists. A new kind is mounted read-only until writing has passed its tests.
- Test on disk images made on Linux or Windows, never on a disk with real files. After writing, the other system's own disk check must find no errors. Linux `fsck.fat` rejects disks that CalicOS formats as FAT32 today, see [CHANGELOG.md](../CHANGELOG.md). Look into that along with FAT12 and FAT16.
- Treat every disk as untrusted. A damaged or hostile one must not crash the system.

**Check before exFAT is released: patents.** Microsoft's 2019 announcement was about [exFAT in Linux](https://opensource.microsoft.com/blog/2019/08/28/exfat-linux-kernel/), protected through the Open Invention Network's agreement for Linux. CalicOS isn't Linux, so don't assume it is covered. Find out what applies before publishing exFAT code, and record it in [THIRD-PARTY.md](../THIRD-PARTY.md). Linux's own exFAT and ext4 code is GPL, so work from the specifications and don't copy it.

## File system review

Asked for by Steve on 27 December 2026, because a lot has been added since the start. This is about how the files and folders on the CalicOS disk are organised, and then a check of the storage code. A review and a proposal first. Steve agreed on 28 December 2026 and the move is done.

Before the move, nearly everything we added was in `C:/Home`, which is also the user's own folder: drivers, network, settings, desktop, start-up files, saved settings and the installer. CalicOS's own folders (`Kernel`, `Adam`, `Apps`, `Demo`, `Doc` and others) are as they were.

- [x] **List what is on the disk**: every folder, what it is for, whether it is ours or came with TempleOS, and what is unused, duplicated or left over from removed features. Done 28 Dec 2026, with a proposal for where each folder goes and questions for Steve: [docs/FILE-LAYOUT.md](FILE-LAYOUT.md)
- [x] **Agree the layout** below (agreed 28 Dec 2026, see [docs/FILE-LAYOUT.md](FILE-LAYOUT.md)), then list where every existing folder goes. An update can then replace the system without touching anyone's own files
- [x] **Settle the drives**: C everything, D rescue copy, E extra room (28 Dec 2026)
- [x] **Move in one step, then test.** Done 28 Dec 2026, on the HP and the MacBook; only `C:/Users` waits for accounts. File paths such as `C:/Home/Drivers` are written into the start-up files, build script and installer, so all of them change together. Try it in a VM first, then on the HP and the MacBook
- [ ] **Review the storage code**: NVMe, SATA, USB, FAT32 and RedSea. Look for lost data after a crash or power cut, full disks, and damaged disks. Do this together with the first step of [File systems](#file-systems)
- [ ] **Write the layout down**, so every new part goes in the right place

Best done before the new video, window and file system code needs a home, because every new file makes the move bigger. Agree the new names together with the internal renames in [REBRAND.md](../REBRAND.md), so files move only once.

### The layout

Described by Steve on 28 December 2026: about as complicated as Windows 95 or 98, with separate users, and Linux's good ideas where they are simpler. No roaming profiles, no domains.

```
C:/Boot        everything the start-up needs: all kernels, and the start for an
               old-style BIOS. Was 0000Boot
C:/EFI         for a start with UEFI. The name is fixed by the standard
C:/System      everything CalicOS needs, twice
    SystemA, SystemB   they take turns: one runs, the other gets the next update. In each:
        Kernel, Compiler
        Drivers, Network
        Libraries     common code that everything else calls
        Help
    Logs          one for both systems, never touched by an update. Was C:/Logs
C:/etc         system-wide settings, text files only, as on Linux. Locked: see docs/CONTROL-PANEL.md
C:/Programs    one folder for each program
C:/Games       one folder for each game
C:/Tools       programs for other computers, such as the Linux one that unpacks CalicOS files
C:/Users
    Default    the template. A new user starts as a copy of it
    Steve
        Desktop       shortcuts and files on the desktop
        Data          documents, pictures, music
        Config        settings, one text file for each program
        ProgramData   what programs store: saved games, history
        Profile.TXT   name, picture and basic preferences
C:/Temp        emptied at every start
C:/Backups     one folder for each backup, named by its date
```

**The root of the drive stays the same** (Steve, 31 December 2026: "It's just annoying when the root level grows and shrinks through system processes"). The system makes nothing new there while it runs: no backups, no temporary files, no logs. `Backups` is beside `System` and not in it, so an update or a repair of `System` can't damage the way back.

**Hidden files and folders** (Steve, 31 December 2026). A file or folder can be marked as hidden, and then Files doesn't show it unless you ask. For what has to be in the root and is no use to look at. Hidden is only for tidiness, not for safety: it never replaces a lock or a permission, and nothing may be a secret only because it is hidden.

**Nothing from another operating system on a CalicOS disk** (Steve, 31 December 2026: "We got to have a clean environment"). No `System Volume Information`, `$RECYCLE.BIN`, `Thumbs.db` or `desktop.ini` from Windows, no `.DS_Store`, `.Trashes`, `.fseventsd` or `.Spotlight-V100` from a Mac, no `lost+found` or `.Trash-1000` from Linux. The installers copy only what belongs to CalicOS.

**`C:/System/...` in a path still means the system that is running,** so no program has to know which of the two it is (Steve's idea, 31 December 2026, to keep the root tidy; not built yet, see [the notes](progress/NOTES.md)). `EFI` and the kernel files that the start-up code loads stay where the firmware and loaders expect them.

**`C:/System/Libraries`** (Steve, 28 December 2026) is the one place for common code. It is called Libraries and not Shared, because each person has a `Shared` folder for files.

- One file for each job: `Draw`, `Settings`, `Partitions`, `Text`, `Dialogs` and so on
- Loaded once at start-up, before anything that uses it. Programs call the functions and never include the file themselves, because that would make a second copy
- **The rule:** code needed in a second place moves here first. Nobody copies it
- Each library has a help page and a test. Its functions keep working the same way, because everything depends on them. A change that breaks callers gets a new name
- The kernel can't use them, because it starts earlier. What both need stays in the kernel, which everything can call
- Libraries for borrowed C programs go in `C:/System/Libraries/C`

**Problems of Windows 95 that we avoid**

| Then | Here |
|---|---|
| One big registry. Damage to it could stop everything | A small text file for each program. A damaged one is set aside, and that program starts with its normal settings |
| Programs put their files all over the system folder | A program writes only in its own folder and in the user's `Config` and `ProgramData` |
| Removing a program left parts behind | Remove its folder and it is gone. Its settings are kept or removed, as you choose |
| Every program could change the system files | Ring 3 programs can't. Old ring 0 programs still can |

**How settings are found:** the user's own `Config` first, then `C:/etc`, then the program's built-in one. That is Linux's order.

### The drives

On the HP today: C is 27 GB, D is a 1 GB second copy of the system, and E is the rest of the disk, for data. The MacBook has only C. So nothing may depend on a second drive.

Settled on 28 December 2026: C everything, D rescue copy, E extra room. In detail:

- **C holds everything**, on every machine. It is the only drive CalicOS needs.
- **D is the rescue copy**: a small working system to start from when C is broken. Hidden in the file windows, and only changed by updates.
- **E is extra room, if there is one.** Only big things go there: a person's `Data`, and games. Each is a setting ("keep my Data on: C or E"), and it looks the same on the desktop either way. Programs, settings and the system always stay on C.
- A missing or unplugged E never stops the system from starting or anyone from logging in.
- Disks that belong to something else, such as Steve's Movies drive, are never written to unless he says so.

## The desktop we want

Described by Steve on 27 December 2026.

- [ ] A proper graphical desktop that is pleasant to use
- [ ] Files shown as folders and icons that you open by clicking
- [ ] Programs you can see: each installed program has its own folder inside a **Programs** folder, and each game inside **Games**
- [ ] Shortcuts on the desktop that open those programs. CalicOS has nothing like this, so a shortcut will be a small file saying what to open and which icon to show
- [ ] Programs written in Calico C appear there too, next to the C ones
- [ ] **The best of Windows 95 and Windows 3.1.** Steve works on this hands-on once both the HP and the MacBook have a full-screen desktop

  Suggested starting point, for Steve to pick from:

  | From Windows 95 | From Windows 3.1 |
  |---|---|
  | Start menu, taskbar and clock | Program groups: windows full of program icons |
  | Shortcuts and folders on the desktop | A simple Control Panel window of pictures |
  | Right-click menus and Properties windows | Running programs shown as icons on the desktop |
  | Close button and window list | Few settings, each easy to find |

  The ideas only. All icons, pictures, sounds and names are our own, not Microsoft's.

### Everything you can control has a picture

- [ ] **Small interactive applets**, not text pages: sliders, check boxes and buttons whose effect you see at once. The mouse applet is made first, as the example. List, Start menu and how settings are stored: [docs/CONTROL-PANEL.md](CONTROL-PANEL.md)
- [ ] **Control Panel:** the Settings folder grows into this. Every part of the system that can be controlled has an icon, a window and a short status, such as "On" or "3 programs". Nobody should need to type a command for everyday things
- [ ] **The icon comes with the part, never before it.** A new part isn't finished until it adds its own icon, settings window and help page. There are no empty icons for things that don't exist yet. Settings already works this way: each part calls `SettingAdd` (see [docs/settings/README.md](settings/README.md))
- [ ] **One way to control things.** Each part offers a small set of actions: show its state, change a setting, start, stop. The Control Panel, the command line and Claude all use the same ones, so nothing is built twice and permissions are checked in one place
- [ ] **Groups** when there are too many icons: Hardware, Network, Security, Accounts, Look, System
- [ ] Settings can be searched, undone, and set back to normal

| Part | Its control, added together with it |
|---|---|
| Video | Display: resolution, colours |
| Firewall | What may go in and out |
| Clock | Time server and time zone |
| Task manager | Programs, services, cores and memory |
| Accounts | People, passwords, screen lock |
| Toolkit | Theme, fonts, window style |
| File systems | Disks: space, format, check |
| Claude | Connection, spending limit, permissions |

### Start simple, switch things on

An idea to work out (Steve, 30 December 2026): CalicOS starts very simple, and you turn on what you want. Each thing you can turn on is one module, and always comes in the same shape:

- its own folder, and one small file that says what it is and what it needs
- its own page in the Control Panel, with an on and off switch. All of them together in one list, **Modules** (Steve)
- its own list of what it may reach: files, network, sound
- its own help page

Off means it isn't loaded at all, so it costs nothing and can't be attacked. The parts for this are mostly planned already: a page for each part, permissions from ring 3, and one folder for each program.

- [ ] Design it before the Control Panel applets (15), so they are built this way from the start
- [x] What is on in a fresh install: desktop, files, terminal, settings, help. Everything on the network is off (Steve agreed, 30 December 2026)

### One shared toolkit for everything on screen

Asked for by Steve on 27 December 2026. Windows, buttons, menus and text boxes are made **once**, and every program uses them, as Microsoft Foundation Classes did on Windows. Then everything looks and behaves the same, and a fix or a new look reaches every program at once.

- [ ] **Made in Calico C, from what we have.** The windows come before the ELF environment, so a toolkit written in C can't be used yet. The template window already exists in Calico C, and the drawing code is there in three copies. They become one shared set in `C:/System/Libraries`: window, button, menu, text box, list, slider, check box, tabs, message box, opening and saving files
- [ ] **Look at how others do it** before designing a part, for example [LVGL](https://github.com/lvgl/lvgl) and [Nuklear](https://github.com/Immediate-Mode-UI/Nuklear). Use their ideas, not their code
- [ ] **C programs use the same parts** once the ELF environment is there, through system calls. A borrowed program that brings its own toolkit still gets the standard frame, and a theme made to match
- [ ] **Shared by the whole system:** copy and paste between programs, choosing a colour, choosing a font
- [ ] **One theme for the whole system**: colours, fonts, sizes, spacing and window borders in one place, changed from Settings. This is where Steve gets control over the look without touching each program
- [ ] **The CalicOS Tools window is the template** for every window, with minimise, maximise and close at the top right. The old TempleOS window style is removed completely, the terminal first. Measurements and the list of windows to change: [docs/WINDOW-STYLE.md](WINDOW-STYLE.md)
- [ ] Old programs get the standard frame. What they draw inside stays theirs
- [ ] **A page showing every part**, with an example of each. It is both the guide for programmers and the test

Program Files is `C:/Programs`. The whole layout is in the [File system review](#file-system-review).

## Running programs written in C

**Paused** (Steve, 29 December 2026), all of this section. Kept for later.

Steve wants CalicOS to be able to use more existing software. Calico C is its own language, so C programs need a real C compiler.

- [ ] **A C compiler.** First choice: chibicc. Small, readable, C11, and its MIT licence allows this. It only writes assembly text, for Linux. So it also needs an assembler step, a memory limit (it never gives memory back) and CalicOS's way of calling functions
- [ ] **Build the compiler on Linux first.** It is written in C, which Calico C can't compile. Linux makes the first copy that runs on CalicOS. After that it can rebuild itself there
- [ ] **A program file format: ELF**, the one Linux uses, and a loader that starts such a file. Today a CalicOS program is normally Calico C source (`.HC`), compiled each time it runs. **That stays.** ELF is added next to it for finished programs. The disk has no "this is a program" mark, so CalicOS recognises an ELF file by its first four bytes. A Linux program won't run just because it is ELF: it must be built the way CalicOS needs, and use only the system calls we support
- [ ] **Start ELF programs behind a wall from the first day.** They are new, so nothing old breaks. See [Walls between programs](#walls-between-programs)
- [ ] **A C library: musl** (MIT licence), because ring 3 follows Linux's system calls and musl already speaks them. Files, text, memory and maths come with it. See [docs/PROTECTION.md](PROTECTION.md)
- [ ] Try one small program, then choose bigger ones. Large Linux programs such as GParted stay out of reach: they need far more than a compiler. For disks, extend CalicOS's own partition tool instead
- [ ] Keep [THIRD-PARTY.md](../THIRD-PARTY.md) up to date: every borrowed piece, its licence, and what it asks

## Programs to convert

**No announcements yet** (Steve, 30 December 2026): nothing is posted about a converted program until it has been tested hard and the system around it is ready.

Steve, 30 December 2026: one list of the well-loved free programs we want in Calico C, to go through one at a time. Each one brings something useful, and a finished port is worth posting on that project's own forum, which brings people to CalicOS.

Converted means translated or rewritten in Calico C. Borrowed C stays paused. We never claim these programs as ours.

**Decided**

- [ ] **SQLite**, a small database other programs can use. Item 11b, done as a side job apart from the main roadmap work, plan in [docs/SQLITE-PORT.md](SQLITE-PORT.md). About 156,000 lines. Saved data must really be on the disk when SQLite asks for that, so the storage review comes before anyone trusts it with real data

- [ ] **[lwIP](https://github.com/lwip-tcpip/lwip)**, the network core (TCP, UDP, IPv4), in place of our own. Steve, 30 December 2026. About 15,000 lines, BSD 3-clause. Item 15a, not started. Plan in [docs/IPV4-UPGRADE.md](IPV4-UPGRADE.md#translating-lwip)

**Wanted, in the order suggested**

| | Program | What it gives us | Size in C | Licence | Needs first |
|---|---|---|---|---|---|
| [ ] | **[Micromod](https://github.com/martincameron/micromod)**, chosen by Steve, 30 December 2026 | **A music player** for MOD files, the lively computer music of the Amiga days. See [Fun from the first minute](#fun-from-the-first-minute) | **669 lines.** Its bigger brother IBXM, for XM and S3M files, 1,958 | BSD 3-clause | A way for a program to hand sound to the driver. A good first conversion |
| [ ] | **[minimp3](https://github.com/lieff/minimp3)** | **MP3 files** in the music player. See [docs/MUSIC-PLAYER.md](MUSIC-PLAYER.md) | 1,957 lines, a good part of it special processor versions we leave out | CC0, public domain | Micromod and the player's window. F64 in place of `float` |
| [ ] | **[Lua](https://github.com/lua/lua)** | A small, well-liked scripting language, used inside many games | About 30,000 lines | MIT | The Calico C additions (11a) |
| [ ] | **Doom**, from [doomgeneric](https://github.com/ozkl/doomgeneric) | The classic. People notice when Doom runs on something new. Made for moving: five functions for the screen, keys and timing. Sound is separate and harder | About 73,000 lines, several versions of the screen and sound code included | GPL 2 | Video, sound |
| [ ] | **[ClassiCube](https://github.com/ClassiCube/ClassiCube)** | A block-building game that works like Minecraft from 2009. It can draw without a graphics card, and its authors wrote a guide for moving it | About 74,000 lines, code for other systems included | BSD 3-clause | Doom, as practice. Network for playing together |
| [ ] | **[BearSSL](https://bearssl.org/)** | Secure connections, for the browser and email. It is one candidate for item 16, which needs Steve's yes | Not counted yet | MIT | The decision in item 16. Also a list of trusted certificate authorities, and the right time |
| [ ] | **Python** | The language most people know. Plan in [docs/PYTHON-INTERPRETER.md](PYTHON-INTERPRETER.md) | Very large | PSF | SQLite and Lua, for what they teach us |

Sizes were counted on 30 December 2026 and are rough.

**Looked at, and not possible or not sensible**

- **Minecraft and Roblox:** their code isn't free, so nobody else may port them. ClassiCube is the free way to have the first. Lua is the language Roblox games are written in, but having Lua does not make Roblox run
- **GIMP:** millions of lines, on top of large libraries we don't have. CalicOS's own drawing tool can grow instead

**Rules for each one**

- A row in [THIRD-PARTY.md](../THIRD-PARTY.md) before any code goes in, its licence text on the disk, and its authors named where people see it, such as an About page
- **A translation keeps the licence of the original.** Doom in Calico C is still GPL 2: its full source is published under that licence, and it stays a separate program, not mixed into CalicOS's own code
- **The pictures, levels and sounds are separate from the code.** Doom uses [Freedoom](https://github.com/freedoom/freedoom), or a copy the user owns. ClassiCube gets free pictures, not Minecraft's
- Run the original on Linux and ours on CalicOS with the same input, and compare
- Tell the original project when it works, before posting about it anywhere else

### Fun from the first minute

Steve, 30 December 2026: someone puts CalicOS on an older computer and should enjoy it straight away, also when they don't write programs. Terry's games are the start. Small things to add, all chosen by Steve, in about this order:

1. [ ] **Music player** (Micromod for MOD files, minimp3 for people's own MP3s, our own window). Visualizers that are also the screen savers. Plan in [docs/MUSIC-PLAYER.md](MUSIC-PLAYER.md). Play, pause, next, a list, volume, and the notes or a level meter moving with the music. It goes on playing while other windows are used
   - A few songs come with it, **only ones whose makers allow it:** public domain, CC0 or CC BY, with the maker's name in the list. On [The Mod Archive](https://modarchive.org/) most songs don't say, and then they can't come with CalicOS. This [collection](https://computermouth.itch.io/big-mod-music-pack) has 700 that do
   - Compare our output with the original's `mod2wav`: the same song must give the same samples
2. [ ] **Screen savers** (written), which move with the music when some is playing. A handful, small and in full color: stars, the two cats wandering about, bouncing shapes, a fire. Choose one, and after how many minutes, in Control Panel > Display. Any key or mouse move ends it at once. It must not slow down anything that is running
3. [ ] **Chat, over IRC** (written). Real people from the first evening. A window with channels, names and a line to type in. **It should look like its own program, not like a part of the operating system** (Steve, 30 December 2026; he first wanted it the other way round): its own name, icon and look, opened from Start > Programs. One chat window with tabs, a tab for each channel or person, and later one for Claude (20), when there is TLS. [Libera.Chat still takes plain connections](https://libera.chat/guides/connect), so it doesn't have to wait for TLS (16)
   - Without TLS everybody on the way can read along. It says so at the first start, and **it takes no password until TLS is there**
   - Off until someone opens it, and the firewall only opens the one connection it makes
   - What comes in is shown as plain text only. CalicOS documents can hold commands and links that run something, so nothing from the chat may ever be read as one. Test it with damaged and hostile lines
   - Some internet providers' addresses need an account with a password there. Those people have to wait for TLS
4. [x] **Solitaire and Minesweeper** (written, Steve, 30 December 2026). The two everybody knows. The rules are free for anyone; the card backs, pictures and sounds of Windows are not, so we draw our own. A calico cat on the back of the cards
   - Solitaire: drag cards, double-click to put one away, undo, draw one or three, and cards that bounce when you win
   - Minesweeper: three sizes, right-click for a flag, a clock, best times, and a first click that is always safe
5. [ ] **The desktop cat** (written, Steve). A small calico, drawn in the style of the logo. It runs after the pointer, climbs onto windows, walks along the top, sits there and purrs, falls asleep, and jumps down, also when its window is closed or moved. Steve had one years ago that did this. **On by default** (Steve, 31 December 2026, after seeing it on the MacBook). Later, with the new Control Panel (16b): how many cats, and what each looks like, so that people can make their own
   - Drawn by us from nothing. The old cat programs' pictures aren't copied, and neither is the name Felix, which belongs to others
   - It never takes a click meant for something else, uses hardly any processor time, and goes away with one click. Purring can be switched off. Off or on at the first start: Steve chooses
6. [ ] **Eyes that follow the pointer** (written, Steve), like xeyes on the first Linux desktops. An evening's work, and a good first example program
7. [ ] **News reader, for RSS** (written, Steve: "a very simple thing"). A list of feeds, a list of headlines, and the text. The reading is simple. **Nearly all feeds need a secure connection, so it waits for TLS (16)**. Text and links only: nothing from a feed may run
8. [ ] **Weather** (written, Steve). Today and the next days for a place you type in. Never look up where someone is without asking. Also waits for TLS

## Programs to write

Steve, 30 December 2026: programs we write ourselves in Calico C, from the start, because that is easier or more fun than converting one. Programs that already have their own item, such as the browser, email and the editor, stay there.

- [ ] **Screen savers, chat over IRC, Solitaire, Minesweeper, the desktop cat, eyes, news and weather:** see [Fun from the first minute](#fun-from-the-first-minute). **The chat program is called Calico Chat** (Steve, 2 January 2027). The player for MP3 files is **Calico Amp**.
- [ ] **A window for databases, for our SQLite** (Steve, 31 December 2026: "Make it nice, make it robust, make it do the standard features"). After the core system and the games. Look at tables like a spreadsheet, change them, run SQL, bring in and take out CSV. Needs the controls of 16b. See [docs/DATABASE-PROGRAM.md](DATABASE-PROGRAM.md)
- [ ] **Atari 800, Commodore 64 and Commodore 128 as modules** (Steve, 30 December 2026), each with a switch in the Control Panel. First their disks: open an image like a folder, and copy its files to Documents as ordinary files, without any emulator. Then the computers themselves, in a window. Later the ZX Spectrum, TRS-80, Tandy 1000 and others people miss, files first, and kept simple. See [docs/OLD-COMPUTERS.md](OLD-COMPUTERS.md)
- [ ] **Bring in the finished programs of the second session, after 0.1.5** (Steve, 2 January 2027: "It is ready to be checked over and incorporated."). The Atari 2600 first, then Commodore disks, then the video work. Each one is looked through and tested first.
- [ ] **Atari 2600 emulator.** CalicOS is taking the place of Steve's Batocera game box, so it should be fun to use. The console is three chips: a small processor (6507), the picture and sound chip (TIA), and a chip with 128 bytes of memory, timers and the joystick ports (RIOT). The best-known emulator, [Stella](https://github.com/stella-emu/stella), is large and in C++, so writing our own is less work than converting it
  1. [ ] The processor, checked with free 6502 test programs
  2. [ ] The picture, drawn line by line at the right moment. This is the hard part: games change the picture while it is being drawn
  3. [ ] Joystick from the keyboard, and the console's switches. Real controllers wait for the USB controller driver
  4. [ ] Sound, two voices
  5. [ ] Larger cartridges, which swap parts of their memory in and out
  6. [ ] A window to pick a game from, full screen, pause, and saving where you are

  - **Finished when** a set of free homebrew games plays at full speed, with the same picture as Stella on Linux
  - **Games:** only free homebrew ones come with CalicOS, with their makers' permission. Old commercial games are still under copyright, even when nobody sells them. Steve's own stay on his disk, never in the repository
  - **Written fresh** from the hardware's documentation. If any of Stella's code is used, the emulator becomes GPL 2 as well

## Developer platform and AI

Steve's aim, 27 December 2026: CalicOS is a platform for developers. It should work as a shell for AI development, with AI available inside other programs, SSH connections to other machines, and access to what developers need.

### First: through the ThinkStation

CalicOS connects by SSH to the ThinkStation (not the Linux laptop: Steve uses that for something else, 31 December 2026). A small script there holds the API key, calls Claude and sends the answer back.

- The API key never reaches CalicOS.
- It doesn't need the C compiler or TLS. The encryption that SSH needs was already written for our SSH server.

- [ ] **SSH client.** Remember each machine's identity the first time and refuse if it changes. Each machine is on the firewall's list
- [ ] **A key that can do only one thing.** CalicOS's SSH key on the ThinkStation may only start the Claude script, nothing else. Keys for ordinary logins are separate, and you choose which machines get one
- [ ] **The script on the ThinkStation**, with a spending limit and a log of what was asked

### Then: tools on CalicOS

- [ ] **`Claude("...")` on the command line**, with the answer appearing as it arrives
- [ ] **A simple function any program can call**, so AI can be used in the editor, the help pages, the debugger and new programs. The same function works through the laptop or directly
- [ ] **AI that can act**: read files, write code, compile it, read the errors. It shows each change or command and waits for a yes. Everything runs in ring 0, so a wrong command can damage the whole system
- [ ] **Text that comes back is only text.** It is shown safely and never run by itself, like everything else from the network
- [ ] **What developers need:** copying files over SSH, Git, reaching GitHub, comparing files, searching code. Decide which run on CalicOS and which run on the laptop over SSH

### Later: directly from CalicOS

Needs TLS, the right time and the memory protection design. The API is [ordinary web requests carrying JSON](https://platform.claude.com/docs/en/api/overview).

- [ ] Check that the TLS library works with the API's server. BearSSL has no TLS 1.3
- [ ] A JSON reader and writer, tested with damaged input
- [ ] **Decide about the key.** [docs/network/SECURITY.md](network/SECURITY.md) says never to store a password or key on CalicOS, because any program can read everything. That rule holds until there is a protected place for it. After that: a key of its own just for CalicOS, with a low spending limit, easy to cancel
- [ ] The key is never in Git, in a public or a private repository, and never in a build image, a log or a screenshot. See Anthropic's [advice on keys](https://support.claude.com/en/articles/9767949-api-key-best-practices-keep-your-keys-safe-and-secure)

Claude Code itself running on CalicOS is a separate, much larger goal. See [Main OS goal](#main-os-goal).

## Later: a CalicOS keyboard computer

**Newer, Steve, 2 January 2027: something that can be bought, not built.** A Raspberry Pi 400 or 500, polished as a showcase. See [RELEASE-TARGETS.md](RELEASE-TARGETS.md#calicos-in-a-keyboard-the-showcase). Where the list below says otherwise, that wins.

Steve's idea, 27 December 2026: a small PC board inside a keyboard, the size and shape of an Atari 600XL, that starts CalicOS. For when the system is stable.

- [ ] It has to be an ordinary PC processor (x86-64). A Raspberry Pi is ARM, and CalicOS and its compiler only make x86 code
- [ ] Pick two or three practical boards. Prefer hardware we already have drivers for: network card, storage, USB, sound, and a normal UEFI start
- [ ] Try them on the home network with Claude Code, then choose one

## Clean-up

Steve, 28 December 2026: when the list above is done, look for repeated code and share it, then make it faster.

Found on that day. Few pieces are copied word for word, but several jobs are written more than once:

| Job | Where | Shared version comes with |
|---|---|---|
| Drawing boxes, panels and buttons | `Classic.HC`, `IconWin.HC`, `DispWin.HC` | The toolkit |
| Reading and writing settings files | `NetCfg.HC`, `Fw.HC`, `Settings.HC`, screen size | Settings files in `C:/etc` |
| Finding and mounting partitions | `DskNVMe.HC`, `DskAhci.HC`, `DskUsb.HC`, `Scsi.HC` | [File systems](#file-systems), the first step |
| Installing to a disk | `NvInstall.HC`, `MacInstall.HC` | One installer |

- [ ] The first three are removed as part of those steps, not left for the end. A step isn't finished while the old copies are still there
- [ ] Shared code goes in `C:/System/Libraries`. See [the layout](#the-layout)
- [ ] At the end, search again for repeated code and for code that nothing uses
- [ ] **Shared libraries:** system code in Calico C is already shared, because it is loaded once and every program calls the same copy. Borrowed C programs each carry their own C library. Look at sharing that only if memory really becomes a problem
- [ ] **Measure first, then speed up.** Use the built-in profiler. Change only what the numbers show to be slow
- [ ] The automatic tests must exist before this starts. They show whether a clean-up broke something

## Tools and help

- [ ] Reach our help pages from F1. That page is Terry's file, so an installer would have to add a link to it
- [ ] A short guide for each part, for people who use it rather than program it
- [ ] Look at which everyday tools are missing. CalicOS already has an editor, file manager, assembler, disassembler, debugger, drawing tool, file compression and CD image maker
- [ ] CD burning. CalicOS makes CD images but doesn't burn discs, as far as we know. Low priority
- [ ] A Settings icon on the classic desktop. That file belongs to the ChatGPT branch
- [ ] An installer that puts all our parts on the hard disk

## Walls between programs

Today every program can read and change everything. One bad program can stop the machine, and a break-in means losing all of it. Terry chose that on purpose: one person, no network, nothing in the way.

A network changes that. But walls everywhere would mean replacing the kernel, and no existing program would run. Choices to look at in the design:

1. **Leave the old world alone and put a wall around risky programs only.** The browser and email run in a closed box that can ask for a few things and reach nothing else. Old programs run as before.
2. **Wall in every program.** The strongest and by far the most work. It would no longer be CalicOS.
3. **Keep relying on the virtual machine** as the only wall.

This was decided on 27 December 2026: ring 3, see below.

**Steve's direction, 27 December 2026:** keep the simple, everything-in-ring-0 feel, like a Commodore 64 with more features. Add memory protection between programs using page tables, and build a task manager with it.

**Decided later the same day: ring 3.** New programs run in ring 3, following Linux's standards. Old programs keep ring 0 for compatibility and move out over time. The design is in [docs/PROTECTION.md](PROTECTION.md). It replaces the open choice above.

What page tables alone, in ring 0, can and can't do:

- **It catches accidents.** A program that writes outside its own memory is stopped, instead of quietly damaging something else.
- **It doesn't stop an attack.** Code in ring 0 can change the page tables and switch the protection off. So the browser and email, which handle files and pages from strangers, run in ring 3.
- **Old programs** share pointers with the system and each other, so they won't all run behind a wall. Protection has to be something a program can be started with or without.
- **Start small:** make the kernel's own code read-only, leave address 0 unmapped so a common bug is caught at once, and put an unused page at the end of each stack. Measure what breaks before going further. (Read-only pages only bind ring 0 when the processor's write-protect bit is on.)

Steve said on 25 December 2026 that memory protection has to be done once there is networking. So the design must be settled before the browser and email are built.

### Preemptive multitasking

Asked for by Steve on 27 December 2026. Medium to large.

**Today** programs take turns voluntarily (cooperative multitasking): each runs until it calls `Yield` or `Sleep`. One that never does holds up every other program on its core. **Preemptive** means the system takes the turn away after a short time.

**What helps us:** the timer already interrupts the running program on every tick and saves its complete state (`IRQ_TIMER` in `Kernel/KInts.HC`). It then goes back to the same program. Moving on to the next one is a small change. Ctrl-Alt-X (end program) and Ctrl-Alt-C (break) are also checked there, so on the first core they can already reach many stuck programs.

**What is hard:** TempleOS was written knowing that nothing else on the same core runs until it gives up its turn. Shared things such as the disk code, windows, documents, the compiler and the network can be caught half-way through a change. Each has to be found and protected.

- [ ] **List what is shared**, and which of it already has a lock because of multicore
- [ ] **Let programs choose, off by default.** Only programs marked for it can be interrupted. Old programs keep taking turns as before
- [ ] **Only interrupt a program in its own code.** If it is inside a system function, wait until it comes out. That avoids locking everything at once. Then make system parts safe one at a time
- [ ] **Keep the interrupt itself short**, and make sure sound, network and the mouse don't suffer
- [ ] **Priorities:** the window manager and the task manager always get a turn
- [ ] **Tests:** a program that loops forever must not stop the others, on every core. Then hours of mixed work, looking for damaged files or memory, with one core and with several

### Task manager

Builds on `TaskRep`, which already lists every task with its memory use and a link that kills it.

It has two parts, agreed with Steve on 27 December 2026. If the window crashes, the watcher keeps going.

**The watcher**, a small background task that keeps the system stable:

- [ ] Notices when a task has ended, crashed or stopped responding. Tasks that want to be watched report in regularly, because from outside a busy task and a stuck one look the same
- [ ] Restarts system services that die, such as the network, sound and SSH. Ordinary programs aren't restarted. It tells you and lets you decide
- [ ] Cleans up before a restart: memory, open files, locks and hardware the dead task was using. Otherwise the new one gets stuck too
- [ ] Gives up after a few tries in a short time and says so, instead of restarting for ever
- [ ] Writes down every failure and restart, with the time and reason
- [ ] Stays very small, and is itself checked from the timer interrupt. It needs [preemptive multitasking](#preemptive-multitasking) to catch a task that never gives up its turn

**The window**, which shows what the watcher knows:

- [ ] A window listing programs, with memory and processor use for each, and for each processor core
- [ ] End a program and get its memory back
- [ ] Opens even when a program is stuck. CalicOS tasks take turns voluntarily, so one that never gives up its turn can hold up everything on its core. See [Preemptive multitasking](#preemptive-multitasking)
- [ ] Says which program was stopped by memory protection, and why
- [ ] Protects the tasks the system can't run without

The list and the End button don't depend on memory protection, so they can come earlier.

## Memory leaks and stability

- [ ] A test that runs each part for hours and checks that memory use doesn't grow
- [ ] Our parts use fixed memory where strangers can reach them. Keep it that way
- [ ] Run Terry's own programs again after every large change
- [ ] **Crash reports.** When something fails, save what happened to a file on the disk: which task, where, and the messages just before. It must survive a restart, so Steve and Claude Code can read it afterwards. No keys or private text in it
- [ ] **Automatic tests after every change.** Build CalicOS, start it in a VM, run the checks and report. Many of the test scripts exist, but nothing runs them all together yet
- [ ] **Undo for updates.** Now part of the update manager, item 9b. The HP can already go back to an old kernel. Do the same for the rest of the system: drivers, start-up files and programs. Depends on the layout from the [File system review](#file-system-review)

## Main OS goal

The long-term goal is to install CalicOS on a laptop and use it as the owner's primary operating system. Design new graphics, sound, networking, storage, USB, and application work with that deployment target in mind. Prioritize boot reliability, usable keyboard and pointer input, supported laptop hardware, recoverability, and everyday tools. Keep the classic Calico C environment available while the desktop grows. Claude Code and Codex inside standalone CalicOS are later application goals that depend on networking, TLS, authentication, and a suitable runtime.

## Integrity checks

Work toward a file integrity checker as system update and driver changes provide an opening. Store expected hashes in a versioned manifest, identify the hash algorithm and file version, and report mismatches without silently replacing files. Start with project build artifacts and generated boot or driver files, then extend to installed system files. Keep the manifest itself reviewable and version controlled.

## Later (Steve, 29 December 2026)

- [ ] **Old DOS games** (Steve, 30 December 2026: back burner). DOS can't run directly on a 64-bit system, so it takes an emulator of an old PC, written in Calico C, with FreeDOS in it
- [ ] A printing system
- [ ] Wireless networking (Wi-Fi): see [the driver plan](drivers/COVERAGE.md#wi-fi-a-project-of-its-own). With its icon beside the clock, only once it works (Steve, 30 December 2026)
- [ ] **Bluetooth** (icon asked for by Steve, 30 December 2026). Nothing of it exists yet, and it is a large job: a driver for the adapter, which is a USB device in most computers, the protocol on top, and a page to pair things. Not needed for the beta
  - [ ] First step: find the adapter, switch it on, and list what is nearby. The MacBook's (05AC:8213) is a good first one. Many newer ones, Intel's among them, first need a firmware file from the maker, the same question as with Wi-Fi
  - [ ] Then keyboards and mice, then game controllers. Headphones last: sound over Bluetooth is a job of its own
  - [ ] **Written by us from the published standard.** BTstack, the best-known small one, is free only for non-commercial use, so it doesn't fit. Apache NimBLE is Apache-licensed, but only for Low Energy: many keyboards, mice and headphones are the older kind
  - [ ] **The icon beside the clock:** only when there is a working adapter and it is switched on, like the speaker. Click: what is connected, pair something new, switch off. See [docs/CONTROL-PANEL.md](CONTROL-PANEL.md#the-start-menu)
  - [ ] The official logo and name are trademarks for member companies with tested products. So draw our own picture, and look at the rules on the name before anything is released


## Disk and filesystem support (29 December 2026)

Steve's updated direction. This section supersedes conflicting scope and priority statements in the earlier [File systems](#file-systems) section. Priority One (self-contained offline build) remains the mandatory gate before new feature work.

### Filesystems and media

- [ ] Retain native RedSea read/write support.
- [ ] FAT12, FAT16 and FAT32: read/write, including legacy disks, floppies and removable media; verify formatting interoperability.
- [ ] exFAT: approved for experimental development, read first and then write. Clearly label it experimental and make it independently disableable/removable. Experimental status does not waive patent or licensing obligations; retain the existing licensing review before public distribution.
- [ ] ext3 and ext4: required, no longer optional/on hold. Read first, then safe write support including journal handling.
- [ ] Apple HFS and HFS+: read first, then tested write support, including appropriate journal handling for HFS+.
  - HFS+ and HFSX read-only mounting and fork access work in QEMU on SATA disks. Dirty volumes are refused. See `src/System/Help/Hfs.DD`.
- [ ] Data CD and DVD reading: ISO 9660 (including common Joliet and Rock Ridge extensions) and UDF. Verify physical optical-drive access as well as disc images. Optical writing is not required by this milestone.
  - ISO 9660 discs with Rock Ridge or Joliet names read from a SATA drive in QEMU (29 Dec 2026). IDE drives and mounting an image file not tried.
  - UDF 1.02 to 2.01 read in QEMU (30 Dec 2026), also discs made by mkudffs and the Linux kernel. Not read: UDF 2.50 and later (Blu-ray), discs written in pieces. A physical disc is still to be tried.
- **NTFS is out of scope.** Do not implement it under this roadmap.

### Disk tools

- [ ] Shared filesystem and block-device interfaces in Calico C, independent of CPU architecture and storage controller; reuse existing working drivers and tools.
- [ ] Disk manager and mounter: discover devices and partitions, identify filesystem signatures, mount/unmount, safely eject removable media, and show capacity and free space. (Command line works in QEMU for GPT and MBR disks, 29 Dec 2026. Ejecting a USB stick not tried.)
- [ ] Partition editor: inspect, create and delete partitions using MBR and GPT; protect mounted/system disks and require explicit confirmation for destructive actions. (Command line works in QEMU for MBR and GPT, checked with sfdisk. PartInit sets up a blank disk.)
- [ ] Formatter: create supported writable filesystems with validated options and clear warnings; never offer unsupported formats.
- [ ] Disk checker and repair tools: inspect consistency, report errors and offer supported repairs with explicit consent.
- [ ] Defragmenter: analyze fragmentation and optimize supported filesystems on rotating disks only where safe; do not defragment SSDs or flash media.
- [ ] Provide standard desktop windows, command-line interfaces and help pages for disk tools, sharing the same underlying operations.

### Acceptance requirements

Read-only support must pass tests before enabling writes. Test against reference images and real removable/optical media where available, verify interoperability with Linux, Windows and macOS as appropriate, and test damaged media, interrupted I/O, full disks and safe unmounting. A failing device must not freeze the OS. All project-specific source and build inputs must remain in this repository; document third-party provenance and licensing. No external build-time source pulls.

## Calico C language

Steve's direction, 29 Dec 2026. Extend Calico C so CalicOS can build its entire
[UEFI loader](CALICO-C-UEFI.md) from source inside CalicOS.

- [ ] Maintain [docs/CALICO-C-CHANGELOG.md](CALICO-C-CHANGELOG.md) with every compiler or language change.
- [ ] M1 (works in QEMU, 29 Dec 2026; not tried on real firmware). Emit a freestanding PE32+ application that prints Hello under OVMF.
- [ ] M2 (works in QEMU, 29 Dec 2026; not tried on real firmware). Support Microsoft x64 entry points and typed firmware calls.
- [ ] M3 (works in QEMU, 30 Dec 2026; not tried on real firmware). Verify UTF-16 literals, GUIDs and table layouts against firmware.
- [x] M4. Port console, menu, files, graphics and boot variables and test before exit. Done in QEMU 30 Dec 2026 ([results](CALICO-C-M4.md)).
- [x] M5. Prepare the kernel and compare memory maps and handoff bytes.
- [x] M6. Assemble and test the mode switch and boot the desktop in QEMU (30 Dec 2026, [details](CALICO-C-M6.md)). Not yet on the HP or the MacBook.
- [x] M7. Build and install the loader in the offline QEMU stages. (30 Dec 2026, [results](CALICO-C-M7.md))
- [ ] M8. Verify HP and Mac parity, retire the C loader and remove clang and lld from the build and build guide.
