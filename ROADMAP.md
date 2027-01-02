# Roadmap

What Steve has asked for, in the order we plan to build it. Updated 29 December 2026.

An item is ticked only when it works and is tested. Each one gets a design first, and a review after.

## Questions for Steve

Steve, 2 January 2027: "put all questions in the roadmap and I will answer them." Every open question is here. Write the answer behind "Answer:". "As suggested" is enough, also for a whole group. Claude Code reads the answers when it pulls, moves them to the plan they belong to, and takes the question out. No work stands still because of these, but the first two groups come first.

### Accounts and login (13). These help most

- **Q1. Does a new installation ask for a first account?** *Suggestion:* once, with an equally large "Later" button. Never after an update. **Answer:** As suggested.
- **Q2. The only administrator forgets the password. May a CalicOS stick set a new one?** *Suggestion:* yes, as long as the disk isn't encrypted. Whoever has the computer and a stick can read that disk anyway. **Answer:** Yes. "Disk encryption has to be the level where you intend to not have it unlocked. Aside from that, it has to be able to act like a C64 with user accounts. So easily resetting the administrator password through the USB stick is ideal."
- **Q3. How short may a password be?** *Suggestion:* any length, with a friendly hint below 8 characters. Never empty: automatic login is there for that. **Answer:** "I would say 8 characters." *So at least 8, and a shorter one is refused. This differs from the suggestion.*
- **Q4. Do the Command Prompt start and the safe modes ask for a password?** *Suggestion:* yes, and the Calico C Shell for an administrator's. **Answer:** "Yes, user level for the command prompt and administrator level for the C shell."
- **Q5. May an ordinary user start old programs that have full rights?** *Suggestion:* only with an administrator's password, each time. **Answer:** **They are left out of the release instead.** When he heard that 109 of Terry's examples are all that is left: "Let's exclude all of Terry's demos and examples. Stop development on them, hold them as is, free up the cycles, and don't include them in the release." *See note 70. For what a person writes: full rights only with an administrator's password, like the Calico C Shell (Q4).*
- **Q6. What becomes of `C:/Home`?** *Suggestion:* it becomes the first person's folder, and moves to `C:/Users/NAME` later. **Answer:** "There should be a default user folder similar to Windows", with the default settings of the desktop and everything a user can change. "When a user account is created, a copy of the default user folder is made. ... But they're not hard links, so any changes to the default user folder don't backwards change previously deployed stuff." *So `C:/Users/Default`, copied for real each time. What is in `C:/Home` today goes to the first person, as suggested: he was told so and didn't object.*
- **Q7. The usual settings:** the HP and the MacBook log in by themselves; a guest gets no internet; the screen locks after 10 minutes, except on test computers. *Suggestion:* yes to all three. **Answer:** Yes to all three, with this: "Right now, all of the computers automatically log in just because we're in developer mode. So being in development mode bypasses everything. So we're not going to worry about that." *From the planning chat: one switch for development mode, off in every image that other people get, and a test that checks it.*

### Network (15a)

- **Q8. How many connections (TCP) at a time?** *Suggestion:* 4 as usual, and up to 16 by a setting. Each one takes memory. **Answer:** "Yes, and that has to be customizable in the control panel, default at 4."
- **Q9. Does CalicOS go on ignoring pings?** *Suggestion:* yes, with a setting to answer them. **Answer:** As suggested. "I like that." For later: a discovery protocol of our own, see [PARTNERS.md](docs/PARTNERS.md).
- **Q10. SSH to CalicOS: how long does it wait?** *Suggestion:* 120 seconds for the login, and 300 seconds for a computer that has vanished. **Answer:** As suggested. "Standard defaults are good."
- **Q11. May a person's own programs ask to see the network's traffic later,** as the Packet viewer does? *Suggestion:* yes, with a question that says plainly what they would see, and No as the usual answer. **Answer:** **Not answered yet.** He asked for a further explanation. The planning chat gives it and comes back.

- **Q25. May we tell the makers of lwIP about the faults we found in it?** Our new network core is translated from it. *Suggestion:* yes, privately first, as they ask for it. Nothing has been sent. **Answer:**

### Files and programs

- **Q12. Which things in the root of C are hidden?** *Suggestion:* `Boot`, `EFI`, the kernel files, `mach_kernel` and `RecycleBin`. Not `System`: that people can read it is the point of CalicOS. **Answer:** As suggested. "Let's make it clean and tidy and as close to the original intention as we can."
- **Q13. May the old `C:/Logs` go** on the HP and the MacBook? The new logs are in use. The old ones can hold text that somebody typed. You wanted to be asked once more on the day. *Suggestion:* yes. **Answer:** **Yes, they may be deleted** on the HP and the MacBook. "I don't care about those. Those are two developer systems that are up to the whims of the gods."
- **Q14. May a program behind walls keep a database (SQLite)?** *Suggestion:* yes, only in its own folder, and with a limit on its size. **Answer:** As suggested. "Exactly, yes."
- **Q15. What is the chat program called?** "Yarn" is only its working name. **Answer:** **Calico Chat.**
- **Q16. What is the new music player called?** **Answer:** **Calico Amp.** It is the player for MP3 files.
- **Q17. May the finished programs from the second session come into CalicOS** (the Atari 2600 first, then Commodore disks, then the video work)? *Suggestion:* yes, after 0.1.5. **Answer:** Yes, after 0.1.5. "It is ready to be checked over and incorporated." *So each one is looked through and tested first.*

### Releases and GitHub

- **Q18. May the image of 0.1.5 be uploaded to GitHub's Releases page** when all its tests have passed? Nobody is told about it until you say so. *Suggestion:* yes, after the check for keys and private things. **Answer:** **No, not yet.** "I want to make it more of an official presence rather than limp into existence. I want to unveil a little bit, so let's stay private, prepare for that, but we have to prepare for a couple of things to be in place before we hit the go button." *So nothing is uploaded, not even quietly. Everything is made ready: the image and its check for private things, the download page, the change log. Before it: a new video with pictures from the screen and descriptions, which he makes with another session. He gives the word himself.*
- **Q19. The old dictionary with the slurs is gone from the next build, but GitHub still has it in the history.** Taking it out means rewriting the whole history: every commit gets a new number, and every copy has to be fetched again. *Suggestion:* leave it. **Answer:** **Take it out, as the one exception to "never rewrite history".** "We have to have a sanitized code base, and that's one of the reasons I don't want to release until we're ready. That's one of the requirements for public release is to make sure that we have a start to finish sanitized code base." *How: note 68. Not before he has seen the plan and given the day.*

### Hardware

- **Q20. The MacBook, sound and trackpad pointer:** this was "to be decided" on 31 December. Is anything still wrong with them? Just describe it. **Answer:** "No, the MacBook looks good." He wants more from the network icon beside the clock: note 69, on the GUI list.
- **Q21. USB sticks: may Claude Code write a stick that is plugged in for CalicOS, without asking each time?** *Suggestion:* yes, if it is the stick you named, and after checking its name and size. **Answer:** "Just for the development machines, absolutely. Any thumbsticks I put into the development machines, it can go ahead and use at will." *He was told that this means thumb sticks, not external hard disks, and that what is on them gets erased.*
- **Q22. The local AI model (Ajax): install the program Odysseus for it now?** *Suggestion:* wait for the computer with the Tesla card. **Answer:** Wait. "Let's just be in archival mode for now until we are able to run them for real." He keeps the model so that it can't be taken back, and wants to gather a few more. *So: keep the files safe with their licence and a checksum, install nothing for them until the computer with the Tesla card runs.*

### Claude Code itself

- **Q23. May Claude Code use the CalicOS computers as tools of its own (MCP)?** It is ready and has to be switched on once. *Suggestion:* yes. **Answer:** **Yes, switch it on.** "For developer mode, absolutely it needs to be on by default and use all the tools you can." And: "We need to have a control panel section to enable and disable that type of stuff." *So a part of the Control Panel for remote control, each kind with its own switch. Suggested: off for everybody who isn't in developer mode.*
- **Q24. May helpers use the cheaper model Sonnet by default?** It is one setting. Until then the model is named for each helper. *Suggestion:* yes. **Answer:** **Yes.** "Save allowance, please. We're going to switch into a mode where we're going to run out of tokens, so we need multiple angles on how to save tokens." *The angles are in note 66.*

### Not questions: only you can do these, when it suits you

- The API key, about 4 January. It is put in on the ThinkStation, never here: this page is public
- The week's usage in percent, from `/usage`, in the morning and the evening
- The new computers: tell Claude Code when one has arrived

## The detailed plans

This page has the order. The details are in these documents. Before starting an item, read its plan. If a plan and this page disagree about the order or what is paused, this page wins.

| Plan | Roadmap item | State, 29 December 2026 |
|---|---|---|
| [Building CalicOS](docs/BUILD.md), [source tree](docs/SOURCE-TREE.md) | Priority One | Works. Check on the real machines left |
| [Video](docs/VIDEO.md) | 2, 10a, 14 | Partly built. Chip drivers on hold |
| [Network guide](docs/network/README.md), [design](docs/network/DESIGN.md), [security](docs/network/SECURITY.md), [firewall](docs/network/FIREWALL.md) | 3, 5 | Built. Some tests and the review left |
| [Security tests](docs/SECURITY-TESTS.md) | 3, 5 | First round done on the MacBook. List of hardening left |
| [Protection: ring 3, accounts, login](docs/PROTECTION.md), [ring 3 notes](docs/ring3/README.md) | 9, 11c, 13 | Ring 3 in the kernel, tested in QEMU. Accounts not started |
| [Searching files and logs with SQLite](docs/SEARCH-INDEX.md) | 16e | Plan, 2 January 2027. After 0.1.5 |
| [CalicOS tools for Claude, and the API worker](docs/API-WORKER.md) | 19 | Plan, 2 January 2027. To be ready before the API key comes |
| [The Command Prompt](docs/COMMAND-PROMPT.md) | 16f | Plan, 2 January 2027. Not started |
| [Which CalicOS for which computer](docs/RELEASE-TARGETS.md) | 26a | Idea, 2 January 2027 |
| [Update manager](docs/UPDATES.md) | 9b | Design. The kernel's try-once and the HP's watchdog work already |
| [Drive encryption, TPM, key backup](docs/ENCRYPTION.md) | 13a | First design. Not started |
| [More drivers, experimental drivers, hardware report](docs/drivers/COVERAGE.md) | Alongside | Plan. Not started |
| [Logging](docs/LOGGING.md) | 9c | Approved, to be built |
| [The standard window](docs/WINDOW-STYLE.md) | 10 | Being built |
| [Growing Calico C](docs/CALICO-C.md) | 11a | Not started |
| [UEFI loader in Calico C](docs/CALICO-C-UEFI.md), its tests [M1](docs/CALICO-C-M1.md), [M2](docs/CALICO-C-M2.md) and [M3](docs/CALICO-C-M3.md), [compiler changelog](docs/CALICO-C-CHANGELOG.md) | 11a | M1 to M3 work in QEMU |
| [SQLite in Calico C](docs/SQLITE-PORT.md) | 11b | Last of 18 steps running, on its own branch ([progress](docs/progress/SQLITE.md)) |
| [Control Panel and settings files](docs/CONTROL-PANEL.md) | 12, 15 | Settings files moved, the rest not started |
| [CalML and the new Control Panel](docs/CALML.md) | 16b | Planned |
| [Computers that work together](docs/PARTNERS.md) | 16c | Paused until the core works |
| [This Computer](docs/THIS-COMPUTER.md) | 16d | Paused until the core works |
| [IPv4 upgrade](docs/IPV4-UPGRADE.md) | 15a | Approved 29 December 2026. Not started |
| [A window for databases](docs/DATABASE-PROGRAM.md) | Programs to write | Plan. After the core and the games |
| [Development section](docs/DEVELOPMENT.md) | 22 | Plan. The parts made in C wait |
| [Python in Calico C](docs/PYTHON-INTERPRETER.md) | 22a | Plan |
| [Sharing between computers](docs/SHARING.md) | 23 | Plan |
| [Live ISO and installing](docs/LIVE-ISO-DEPLOYMENT.md) | 23a | Plan |
| [Separating the processor-specific parts, ARM64](docs/ARCHITECTURE-SEPARATION.md), [editions](MULTI_ARCHITECTURE.md) | After 24 | Proposed |
| [Drivers](docs/drivers/PLAN.md), [what works on which machine](docs/HARDWARE.md), [VirtualBox](docs/VBOX-SWEEP.md) and [QEMU](docs/QEMU-SWEEP.md) results | Alongside | Kept up to date |
| [What we keep track of](docs/RECORDS.md) | All | Rule for everything |
| [Goals](GOALS.md), [names](REBRAND.md), [other people's work](THIRD-PARTY.md) | All | Rules for everything |

## Priority One: Self-Contained Offline Build (29 December 2026)

**Mandatory release and development gate — overrides all other roadmap priorities.** CalicOS must be an independently buildable, self-contained source repository, not a build-time overlay on TempleOS.

- [x] Commit the complete effective CalicOS source tree, including kernel, compiler, libraries, drivers, applications, bootloaders, assets, build scripts and all project-specific build inputs. Preserve provenance and existing development work.
- [x] Eliminate external repository pulls, submodules, source downloads, upstream overlays, and reliance on the original TempleOS ISO, external upstream tree or preexisting baseline disk image. The current `legacy/tools/build-image.sh` depends on these three external inputs; replace those dependencies with repository-contained inputs and a clean build procedure.
- [x] Document the standard host toolchain and any bootstrap requirements; all project-specific bootstrap inputs must be contained in the repository. No hidden build-machine state or external project source is permitted.
- [x] A fresh checkout or DVD copy of the complete repository, with the documented host toolchain installed, must build a functional bootable CalicOS image with networking disabled, without access to other repositories or preexisting TempleOS installations.
- [ ] Verify the resulting image boots and retains existing functionality. Record the offline build and regression test results before marking this priority complete.
  - 29 Dec 2026: fresh clone of 0bf9897, built with `unshare -rn tools/build.sh` (no network device): stage 1 and stage 2 self-builds passed, the image starts to the desktop in QEMU (q35, AHCI, OVMF). Image SHA-256 843f6394…104c. Still to do: regression test on the HP and the MacBook (installer, start-up text, existing features). See docs/BUILD.md.

Suspend unrelated feature development until this acceptance gate passes. TempleOS may remain a historical reference only, never a required external build input.

## Rules for every part

- The code is heavily commented: what it does, why, and what can go wrong.
- It comes with a help page inside CalicOS (`Guide;` or the Help icon in Settings) and a guide in this project. A part without them isn't finished.
- **Calico C first.** Steve, 28 December 2026: nothing borrowed may take over. The system itself is written in Calico C: kernel, drivers, windows, desktop, Control Panel, settings, and the small programs that come with it. Borrowed C programs are guests. They run as separate ELF programs in ring 3, and CalicOS must start and be fully usable without any of them. Borrow only what is too big or too risky to write ourselves, such as web encryption, a database or an emulator. This rule goes before the next one.
- **No borrowed C for now.** Steve, 29 December 2026: this pauses the part of the rule above about borrowed C programs. Nothing new comes in as C. A program we want is translated into Calico C, or it waits.
- **Use the whole computer.** Steve, 31 December 2026: using all of a computer's resources, memory included, is one of the main goals. Every processor core, all of the memory, the full screen. A limit that was set to get something to start is a fault to repair, and it is written down here until it is gone. Now: only 512 MB of memory is used, 160 MB on the HP's older version, which has about 7 GB
- **For every computer, not for ours.** Steve, 1 January 2027: "I don't want to get into specific development for specific systems. I want all the development to be towards the generic installer." The HP and the MacBook are where CalicOS is tested, not what it is made for. One image and one installer for all. A driver is for a chip, and every computer with that chip gets it. What a computer needs is found out while it starts, never by its name
- **Don't reinvent the wheel.** Before building something, look for a small, proven open-source one, or a part of ours that already does it. If we still write our own, the design says why. Things used in more than one place are made once and shared. Every borrowed piece goes in [THIRD-PARTY.md](THIRD-PARTY.md).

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
- [x] Folder layout, step 1: our files out of Home into `System`, `etc` and `Logs`; the 26 MB word list gone. Tested in QEMU. See [docs/FILE-LAYOUT.md](docs/FILE-LAYOUT.md).
- [x] Folder layout step 1 on the HP and the MacBook: both start from their own disks on it, desktop, mouse and network checked.
- [ ] HP: the USB mouse sometimes never moves after start-up (twice today). The kernel now logs why; waiting for it to happen again.
- [x] Folder layout step 2: TempleOS's own folders moved by the build (`legacy/tools/relayout.py`: 667 files, 4,966 paths rewritten). Image d70b244 starts to the desktop in VirtualBox and QEMU. See [docs/FILE-LAYOUT.md](docs/FILE-LAYOUT.md).
- [x] Step 2 on the HP and the MacBook: new image d70b244 on both sticks, each internal disk updated from its stick (settings kept). Both start from their own disks to the desktop, mouse and clicks checked.
- [ ] Bug: a USB stick that stops answering ("USB bulk timeout", "disk I/O error") freezes the whole HP, SSH included, after a warm restart. A failing disk must give errors, not stop the system.

## Next, in this order

1. [x] **Drivers for VirtualBox's hardware.** See [VirtualBox hardware sweep](#virtualbox-hardware-sweep).
2. [ ] **Video.** The graphics layer is built, and every machine draws on the screen its firmware sets up. The rest is item 10a. **Drivers for particular graphics chips are on hold** (Steve, 30 December 2026). See [docs/VIDEO.md](docs/VIDEO.md).
   - [x] MacBook Pro draws at its full 1440x900 (27 December 2026)
   - [ ] MacBook trackpad: tap to click and two-finger scrolling. Today only a firm press clicks, because it runs in the plain USB mouse mode; needs a driver for Apple's own touch reports. Found 29 Dec: USB control requests sent from a program over SSH while the mouse reports run froze the MacBook, so the driver goes into the kernel's USB code (DskUsb.HC), tried with the try-once kernel. Plan: switch the trackpad to its raw mode (SET_REPORT 0x300 on interface 0, byte 0 = 1, as Linux's bcm5974 does), read finger reports from the trackpad interface, move the pointer from one finger, scroll from two, click from the button bit; back to mouse mode if anything fails. Each try needs Steve at the MacBook to touch the trackpad
3. [ ] **Firewall** (built 27 Dec 2026: `src/System/Network/Fw.HC`, Settings > Firewall, rules in `C:/etc/Firewall.TXT`. Running in VirtualBox, on the HP and on the MacBook Pro since 28 Dec. No outer firewall on the Arch laptop: Steve said no on 28 Dec 2026, so leave the laptop alone), with its own icon in Settings. A whitelist in both directions: nothing gets in except SSH from the home network, and programs can only reach places on the list, such as the time and update servers. It replaced the temporary fence. Left to do: the million-packet tests, and expiry times for remembered conversations. See [docs/network/FIREWALL.md](docs/network/FIREWALL.md).
4. [x] **A clean start-up.** Done 28 Dec 2026, running in VirtualBox, on the HP and on the MacBook. No terminal windows on the way to the desktop. Small, and needs nothing else first. See [docs/PROTECTION.md](docs/PROTECTION.md#no-more-terminal-windows).
5. [ ] **Senior Claude review** of all network code. Skipped for now: Steve, 28 Dec 2026. Suggested: do it before the web browser (17), which opens pages from strangers.
6. [x] **Clock from the network (NTP).** Running in VirtualBox and on the MacBook since 28 Dec 2026 (the HP to check when it is back on the network): `src/System/Network/NetTime.HC` (SNTP to time.cloudflare.com and time.google.com by number address, two firewall rules), time zone and summer time in Settings > Date and time, set once at start-up. Small, and a good first use of the network. Encryption also needs the right time.
7. [x] **Fix the taskbar.** Done 28 December 2026. Small, and needs nothing else first: Windows 95 height, rounded Start button, a readable 12-hour clock. See [docs/WINDOW-STYLE.md](docs/WINDOW-STYLE.md#the-taskbar).
8. [x] **The folder layout.** Done 28 Dec 2026, both steps, on the HP and the MacBook; `C:/Users` waits for accounts (item 13). Before ring 3 and the toolkit, so their new files go straight to the right place and there is less to move. `C:/Users` gets `Default` and one person for now; real accounts come later. Settle the internal renames that change file names first ([REBRAND.md](REBRAND.md)), so files move only once. See [File system review](#file-system-review).
9. [ ] **Ring 3 with memory protection, preemptive multitasking and a task manager.** Designed together. One bad program can't damage the others, and one stuck program can't hold up the rest. See [docs/PROTECTION.md](docs/PROTECTION.md), [Walls between programs](#walls-between-programs) and [Preemptive multitasking](#preemptive-multitasking). Decide the design before the browser, because the browser needs it most. **Prototype in the system since 28 Dec 2026** (image e30b31f, on the HP and the MacBook): ring 3 loads at start-up, Start → System → Task manager shows every task's CPU share and can end one. Still to do: move the prototype into the kernel proper (steps in PROTECTION.md).
   - [ ] **Finish this: move ring 3 into the kernel proper** (Steve, 29 December 2026). **In the kernel since 29 December** (`src/System/Kernel/Ring3.HC`), any number of programs at once; every test passes in QEMU. Left: the HP and the MacBook. Steps 2 to 8 in [docs/PROTECTION.md](docs/PROTECTION.md#steps). Test and troubleshoot each in QEMU, then on the HP and the MacBook. It goes ahead even though ELF is paused
9a. [ ] **USB, straight after ring 3** (Steve, 28 December 2026). Three faults seen on the HP the same day, all USB: a stick plugged in while running is never seen (no plug-in detection); a stick that stops answering ("USB bulk timeout") freezes the whole machine, SSH included, where it should only give errors; and the USB mouse sometimes never moves after start-up (the kernel logs why since commit 1aa7e73). **Freeze fixed in QEMU, 28 Dec 2026 (81ef12f):** with the stick pulled mid-read, the read fails in about 7 s while everything keeps running, the driver switches the stick off until restart, and later reads fail in 1 ms. Still to do: try it on the HP with a real stick, plug-in detection, the mouse. **Update, same evening (3031273, on the HP and the MacBook):** plug-in detection works on the HP's xHCI root ports (pulled and re-plugged: unmounted, mounted again); the mouse fault was not USB but the HP's 32-bit HPET, which wrapped every 300 s and froze the window manager, fixed by not using such an HPET; USB messages now go to a system log (Start > System > Messages) instead of over the desktop. Still to do: hot-plug behind hubs and on the Mac's EHCI/OHCI, and a hidden console (Steve: a target for messages that is not the desktop). Found on the way: the SSH server sometimes takes 5–15 s to accept when connections come one after another every second, with or without USB.
9b. [ ] **The update manager** (Steve, 30 December 2026). An update is a numbered version of the whole system, sent as only the files that changed. A bad one is undone by itself, with a watchdog timer. First an Update button on the HP and the MacBook, from the ThinkStation; GitHub later, after TLS (16). The first three steps are useful soon, the rest comes with accounts (13) and the Control Panel (15). See [docs/UPDATES.md](docs/UPDATES.md).
9c. [ ] **Logging** (Steve, 31 December 2026). **Next, straight after the memory work** (15:11). Separate log files in `C:/System/Logs`, a live Console window from the first message on, `dmesg` as text, one setting for quiet, verbose and debug, and limits so that logs never fill the disk. **The design is approved** (Steve, 31 December 2026, 15:45). See [docs/LOGGING.md](docs/LOGGING.md).
10. [ ] **The standard window, everywhere.** **GUI: after the core** (Steve, 31 December 2026, 15:11). Steve, 28 December 2026: straight after ring 3. The CalicOS Tools window becomes the template for every window, made once in Calico C as shared parts, with one theme. The old style goes. See [docs/WINDOW-STYLE.md](docs/WINDOW-STYLE.md) and [the toolkit](#one-shared-toolkit-for-everything-on-screen). Three small things belong to it and can be done at any time ([splash screen](docs/PROTECTION.md#the-splash-screen), [taskbar](docs/WINDOW-STYLE.md#the-taskbar)):
   - [x] Every window gets minimise, maximise and close buttons in its title bar (Steve, 28 Dec 2026)
   - [x] Settings windows (Control Panel > Mouse and the others) open as one normal window, with no terminal window behind them
   - [x] Text that changes goes in the window's status bar (30 Dec: line, column, undo count and the like; the title no longer scrolls there, and an open file's name is in the title bar)
   - **Rule (Steve, 29 Dec): nothing is lost when a program moves from the old TempleOS window to the new one.** The terminal keeps everything: links in the text, sprites, menus, autocomplete, Ctrl and function keys, scrolling, editing. Moving a program means wrapping the old window, not rewriting it
   - [x] One window template for everything: title bar with the three buttons, File / Tools / Help menus, status bar
   - [x] The terminal (Start > Programs > Terminal) opens in that standard window, with larger, more normal text (30 Dec, in QEMU: letters twice as tall; View > Larger Text or Ctrl-E switches)
   - [x] Selecting text by dragging the mouse, in the terminal, the editor and other documents (30 Dec, in QEMU)
   - [~] Tools > Options in every window: background colour, font, font size and so on. Colours, text size and "Use for New Windows" (kept after a restart) work in QEMU since 30 Dec. Fonts: bold or light letters, one choice for all windows (30 Dec, in QEMU)
   - [x] Start to an empty desktop: the CalicOS Tools window opens only when someone opens it
   - [ ] Splash screen: the two cats and the CalicOS logo, shown as early as possible and covering everything until the desktop is up, with "press a key to watch the start-up" at the bottom (on the MacBook it goes away after a second and a half; cause found and repaired on a branch). With it a clearer start menu and a small progress bar: [docs/START-UP.md](docs/START-UP.md)
   - [ ] Deleting with a typed command goes to the Recycle Bin too, as in Files. What programs delete by themselves stays a real delete (Steve, 31 December 2026)
   - [ ] The Windows key (Command on a Mac) opens the Start menu. Terry's pull-down menu, which has that key now, is kept and documented in the help. **Where it goes is still open,** and nothing changes before that is decided (Steve, 31 December 2026)
   - [ ] Right-click context menus (Steve, 29 Dec): desktop, icons, title bars and taskbar open in QEMU; window commands and the terminal's own menu work too
   - [x] Scroll bars in the standard window, for every window whose content can scroll (Steve, 29 Dec)
   - [x] Rename Psalmody to "Calico Music" (Steve, 29 Dec): the folder is Programs/CalicoMusic and the desktop says Calico Music; since 30 Dec its files, functions, menus and help page too
   - [x] Control Panel > Display: its page isn't inside its window (same fault as Mouse). Fixed 29 Dec: Control Panel pages open inside their window (in QEMU)
   - [x] **Found 29 Dec: 39 TempleOS files have broken pictures** (sprites) in the cia-foundation/TempleOS copy we build from: bytes are missing in the data after the text. The Music shortcut (Psalmody), most games, the graphics demos, AMouse and the help index are hit. Repair them from the original TempleOS 5.03 ISO (RedSea inside, so read it with TempleOS in a VM). Missing pictures now go to the system log instead of freezing the machine for 3 s each
   - [~] Standard frame on every window (src/System/Adam/WinMgr.HC): title bar with menu, minimise, maximise and close; File / Tools / Help row; status bar with what CalicOS wrote in its border; scroll bar on every window showing a document; windows kept on screen. Desktop windows open as their own tasks, so the desktop stays usable, and each gets a taskbar button (which also brings back a minimised window). Works in QEMU. The Tools menu sets background and text colour (works in QEMU). Terminal opens in a titled standard window beside the icons. Real drop-down menus: File, the program's own menus (from `MenuPush`), Tools and Help, with More when the window is narrow (works in QEMU, 30 December 2026). The Start menu, Shut Down and the desktop's own panels open in front of windows. Still to do: larger text
   - [x] Esc on the desktop must not close the desktop (it drops to the bare terminal); leaving the desktop only from Start
   - [x] Found 28 Dec: Control Panel > Mouse draws the standard frame, but the settings themselves open as a separate old-style window at the top left, outside it. The program's window must be the standard window itself
   - [x] Each program in its own folder under ::/Programs, with its own help file there, opened from the program window's Help menu (30 December 2026, in QEMU): Budget, Time clock, Vocabulary quiz, Logic designer, Bridge builder, Ship builder, 3D model maker and Calico Music, all in Start > Programs. A program names its page with `ProgHelp`. The games stay in ::/Games; each of the 35 has a help page too, opened with F1 (in QEMU)
   - [x] Found 30 December 2026: the dictionary in the copy of TempleOS we started from was damaged like the pictures (every byte 5 missing), so most definitions were looked up in the wrong place. Restored from the original 5.03 disc, with the Stadium game's background and the tour scripts
   - [ ] A simple file explorer, like the Windows one (in QEMU: browse, copy, overwrite question, move, delete, rename, folders with subfolders, drag and drop onto folders, drives and Up, copying from a CD, a folder of 3,000 files, dragging between two Files windows)
   - [x] A USB drive icon on the desktop for each drive letter while a stick is in (29 Dec, in QEMU): at the right edge, gone when the stick is pulled; double-click or right-click opens it
   - [x] A hidden console: a place for messages and a prompt that isn't the desktop (30 Dec, in QEMU): Start > System > Messages or Ctrl-Alt-L, new messages appear as they come. **Its name becomes Console,** and it shows everything since the start: item 9c (Steve, 31 December 2026)
   - [x] A cat on the Start button instead of the temple
10a. [ ] **Video, as far as it goes without chip drivers** (Steve, 30 December 2026). Straight after the standard window, because both change the same drawing code. Doom and the Atari emulator need the colours. Steps in [docs/VIDEO.md](docs/VIDEO.md#steps-in-order).
   - [~] Full colour: the test picture is checked, and the lettering of the desktop, taskbar and window titles uses it (30 Dec, in QEMU). So do the icons of the desktop, the Start menu and Files. Settings and Hardware too. Left: the rest of the windows. Old programs keep their 16 colours
   - [ ] Higher resolution everywhere, the HP included. A size that doesn't work goes back by itself
   - [~] Faster screen updates: redraw only what changed, and measure it. 30 Dec, in QEMU: a quiet frame takes about half the time (1.7 ms at 1920x1080). Left: measure on the HP and the MacBook
   - [x] The Display page in the Control Panel, with its help page (30 Dec, in QEMU). A new size takes a restart, and the page says so. A size nobody confirms goes back by itself
10c. [ ] **Themes.** **GUI: after the core** (Steve, 31 December 2026, 15:11). (Steve, 30 December 2026, important to him). A page in the Control Panel with all 22 Windows 3.1 color schemes, Hot Dog Stand included, and a way to make your own. The colors are ready in the repository. The work is replacing the fixed colors everywhere by one table. Can go before 10b. See [docs/THEMES.md](docs/THEMES.md).
10b. [ ] **Finish the renaming** (Steve, 30 December 2026). The names are decided in [REBRAND.md](REBRAND.md#approved-terminology-decisions); the work inside the source is mostly still to do. Here, before Calico C grows (11a), because later every new file makes it bigger. Do it while no other branch is changing the same files, or merge those first.
   - [ ] **HolyC → Calico C, and its compiler is the Calico C compiler.** 122 places left in 41 source files on 30 December, mostly help pages and comments. The help page `HolyC.DD` becomes `CalicoC.DD`, with every link to it. This is the easy one: do it first
   - [ ] The compiler says its name and version, the same number as the changelog
   - [ ] Then, one name at a time: Adam → init (360 places in 119 files), Seth → kworker (27 in 7), RedSea → CalicoFS (190 in 58). Psalmody → Calico Music is done (30 Dec). The numbers and labels written on disks don't change
   - [ ] What is left of the God features comes out, as decided (185 places in 24 files, not all of them in the features themselves)
   - The credit stays: the About page and the language guide say Calico C is based on HolyC, made by Terry A. Davis for TempleOS. Files ending in `.HC` keep that ending
   - After each name: the system builds itself, starts, and the old programs still compile
11. [ ] **PAUSED: the ELF environment, and all borrowed C** (Steve, 29 December 2026). Don't start it. As much as possible is written in Calico C, because that is part of the charm of this project. The plan is kept for later: the loader, the C library and the system calls. See [docs/PROTECTION.md](docs/PROTECTION.md#steps) and [Running programs written in C](#running-programs-written-in-c).
11a. [ ] **Grow Calico C** (was item 21; moved up on 29 December 2026, because SQLite and most of what follows need it). Old programs keep working exactly as before. One compiler change at a time, each tested by building the compiler with itself. See [docs/CALICO-C.md](docs/CALICO-C.md).
   - [ ] First the safety test: save the machine code of every original program, to compare after each change
   - [ ] `&&` and `||` that stop early everywhere. Today they do so only in conditions: `return p && p->x;` and `ok=a() && b();` always run both sides (measured 30 December 2026; it crashed the new desktop code). The places where it could do harm were rewritten as ifs. It changes what old programs do, so it needs the safety test first
   - [x] Repaired 30 Dec (0.8): a cast or `->` right after `++` or `--` stepped the pointer by the wrong size, and `v[i]+=1` with an array of pointers crashed the compiler
   - [ ] The small missing pieces (step 1 there), then the larger ones (step 2). C mode (step 3) is paused with item 11
   - [ ] Found 30 Dec: `reg R12` or `reg R13` on a pointer is accepted, but `reg R12 *p` makes wrong code without a warning. It should be an error
   - [ ] [For safety](docs/CALICO-C.md#for-safety): programs say what they need, and arrays that know their length
   - [ ] The UEFI loader, M8 (M4 to M7 done 30 Dec 2026): see [Calico C language](#calico-c-language). It changes the same compiler, so the two take turns
11b. [ ] **SQLite in Calico C** (Steve, 29 December 2026). **Started on 30 December 2026 when Steve asked for it; the last of 18 steps is running on the branch `sqlite/calico-c` ([progress](docs/progress/SQLITE.md)).** Before anyone trusts it with real data: the storage code review in [File system review](#file-system-review). SQLite translated or rewritten in Calico C, not run as a C program. It must read and write normal SQLite files and give the same answers as the original. Very large, so it goes in small working steps. First one: create a table, insert, select, close and reopen. See [docs/SQLITE-PORT.md](docs/SQLITE-PORT.md).
   - First use in the system itself: the file index, item 16e
11c. [ ] **Calico C programs in ring 3.** **Works since 31 December 2026: windows, full color, mouse, keys, sound, saved scores and a folder of its own for files. It can ask for the network, and the person answers. Settings > Programs shows what is allowed and takes it back. It can also ask to read one of a person's folders. Left: asking to write there.** Needed because ELF is paused. Design how a Calico C program is started there, what it may ask the system for, and its rights to files, network, windows and sound. Includes **permissions**: a program says what it needs, a window asks, an administrator answers (Steve, 30 December 2026; [design](docs/PROTECTION.md#programs-ask-an-administrator-answers)). Guest accounts, the browser and email depend on it. See [docs/PROTECTION.md](docs/PROTECTION.md#moving-old-programs-out-of-ring-0).
12. [ ] **Settings files in `C:/etc`.** The main files are there since 28 December 2026. Left: one format, one shared set of functions, and a file for every setting. The old registry goes. See [docs/CONTROL-PANEL.md](docs/CONTROL-PANEL.md#where-settings-are-stored). After ring 3, so the locks on these files work from the start.
13. [ ] **Accounts and a login screen.** Two levels, administrator and user (Steve, 30 December 2026). Accounts are kept in text files in `C:/etc` and managed in [Control Panel > Users](docs/PROTECTION.md#managing-the-accounts). Start at a login screen, with an encrypted store for each person. A limited Guest comes last, because it needs ring 3 to be real (11c). The encryption for the store must be in Calico C too: Monocypher, named in the plan, is C. See [docs/PROTECTION.md](docs/PROTECTION.md).
13a. [ ] **Drive encryption, TPM and key backup** (Steve, 30 December 2026). **For version 0.2, not now** (Steve, 31 December 2026, 15:13). USB sticks first, the start-up drive last. A TPM driver, tested in QEMU with a software TPM. A Control Panel page. The keys can be backed up on an encrypted USB stick. Shares its password code with accounts (13); sticks can start before the login screen is done. Simple at first. See [docs/ENCRYPTION.md](docs/ENCRYPTION.md).
14. [ ] **The desktop.** **GUI: after the core** (Steve, 31 December 2026, 15:11). The biggest part, and where Steve wants to work hands-on, so the foundations above come first. See [The desktop we want](#the-desktop-we-want) and [docs/VIDEO.md](docs/VIDEO.md).
15. [ ] **Control Panel applets. How they are made, and when: see 16b.** **GUI: after the core** (Steve, 31 December 2026, 15:11). A window with real controls for every setting that is in `C:/etc`, all listed in the Control Panel. The mouse first. See [docs/CONTROL-PANEL.md](docs/CONTROL-PANEL.md).
15c. [ ] **GUI: after the core** (Steve, 31 December 2026, 15:32). **A pointer that goes where the finger goes** (Steve, 31 December 2026: "I go back and forth over and over"). Drawn by itself and at least 60 times a second, exact when slow, quick when fast, for trackpads and mice. Details in [the notes](docs/progress/NOTES.md).
15a. [ ] **IPv4 upgrade.** Approved by Steve, 29 December 2026. Phase 1 (broken-up packets, limits on memory) is done before the browser (17). Phases 2 and 3 follow. Phase 4 stays optional and for later, except WireGuard, which is its own item (15b). **Changed by Steve, 30 December 2026: it starts with translating [lwIP](docs/IPV4-UPGRADE.md#translating-lwip) into Calico C, in place of our own TCP**, and every packet reader is tested with millions of damaged packets. See [docs/IPV4-UPGRADE.md](docs/IPV4-UPGRADE.md).
15b. [ ] **For version 0.2, not now** (Steve, 31 December 2026, 15:13). **WireGuard, a VPN** (Steve, 30 December 2026), in Calico C, off until someone turns it on. After phase 1 of the IPv4 upgrade; phases 2 and 3 aren't needed for it, because it runs over UDP. A modern, small VPN protocol, and most of its encryption is already in our SSH server. It needs no TLS. Steps in [docs/IPV4-UPGRADE.md](docs/IPV4-UPGRADE.md#wireguard).
16. [ ] **For version 0.2, not now** (Steve, 1 January 2027, 12:21). **Encryption (TLS)**, in Calico C, because borrowed C is paused. The browser, email and Claude directly from CalicOS (17, 18, 20) need it. **Its design needs Steve's yes.** Suggested: translate a small, proven library instead of inventing one, reuse the encryption already written for our SSH server, and have it reviewed and attacked before it carries a password. Candidates to translate are in [THIRD-PARTY.md](THIRD-PARTY.md).
16a. [ ] **Every program in ring 3, the old games too** (Steve, 30 December 2026). Today every old program, and everything typed at the prompt, runs in ring 0 and can change the whole system. After this **no application runs in ring 0**, ours included: only the kernel, the drivers and the compiler. It needs 11c, windows and sound from ring 3, and accounts (13) first. It belongs before the browser, which brings in things from strangers.
   - **Decided by Steve, 30 December 2026: we change the programs so they behave. No legacy mode, no list of exceptions.** See [Old programs without a legacy mode](docs/PROTECTION.md#old-programs-without-a-legacy-mode)
   - [ ] The command line runs what you type in ring 3. The Owner can open a ring 0 one, and it looks different. **A first one works in QEMU since 31 December 2026 (`R3Shell;`), with files; the ring 0 one is still the usual one** ([plan](docs/ring3/COMMAND-LINE.md))
   - [ ] The old games are changed one at a time, and play as before. They are the showcase for the new platform. **36 of the 37 games run in ring 3 in QEMU, 31 December 2026; To The Front compiles its computer players while it runs, so it waits for the compiler in ring 3** ([how](docs/ring3/README.md#programs-in-calico-c)). Not tried on the HP and the MacBook yet
   - [ ] The programs in `C:/Programs`. Budget, Eyes, GrModels, Logic, Span, Strut, TimeClock and Vocabulary run in ring 3 since 31 December 2026, with a folder of their own for files. Left: Calico Music, the music player and OldDisks
   - [ ] Then ring 0 is closed to applications. One that hasn't been changed by then doesn't start, and says why
16f. [ ] **The Command Prompt** (Steve, 2 January 2027). A plain window for files and programs, like a small DOS: `dir`, `copy`, `cd`, in Calico C. Number 2 in the start menu starts it alone, without the desktop. Today's Terminal stays for people who program and becomes the Calico C Shell. **Needed for 0.1.5** (Steve to Claude Code, 2 January 2027). Safe mode comes in two kinds, with the Command Prompt or with the Calico C Shell. See [docs/COMMAND-PROMPT.md](docs/COMMAND-PROMPT.md)
16b. [ ] **The Control Panel in real windows, and CalML** (Steve, 31 December 2026). **GUI: after the core** (Steve, 31 December 2026, 15:11). The last part of the GUI, before the browser, the development section and the games. A window with large icons like Windows 95, and behind each icon a proper gray window with sliders, check boxes and tabs instead of a text page. The look to aim for is KDE around 2002 in its Windows 95 style. What is in a window is written in a small text language of our own, **CalML**, and the controls only change the text files in `C:/etc`. The RAM disk gets a page too. It brings 10, 12 and 15 together. Plan, language and steps: [docs/CALML.md](docs/CALML.md).
   - [ ] The word CalicOS in the Start menu's gray bar is turned to read from bottom to top, as in Windows 95 (Steve, 31 December 2026)
16c. [ ] **Computers that work together** (Steve, 31 December 2026). **PAUSED until the core works** (Steve, 31 December 2026, 15:04). A secure connection first, an app to add another computer by hand, and then a small, fixed set of requests they can send each other, with an API for programs. **A design first, in a thinking session of its own, and Steve's yes before anything is built.** Sharing folders (23) uses it later. See [docs/PARTNERS.md](docs/PARTNERS.md).
16d. [ ] **This Computer** (Steve, 31 December 2026). **PAUSED until the core works** (Steve, 31 December 2026, 15:04). One window with a drawing of the machine: click a part, and it tells about itself. Temperatures, fans, wear of the drives, who made the memory, the MacBook's sensors. Asks only while it is open. See [docs/THIS-COMPUTER.md](docs/THIS-COMPUTER.md).
16e. [ ] **An index of all files, with SQLite, and quick search** (Steve, 31 December 2026: "That is certainly one of the operating system level things to add"). **Not paused any more** (Steve, 2 January 2027), and the logs get searchable with SQLite the same way. After what 0.1.5 needs. See [docs/SEARCH-INDEX.md](docs/SEARCH-INDEX.md). Type a few letters in the Start menu or in Files, and matching files and programs appear at once.
   - One index for each drive: name, folder, size, date. The names first, what is inside the files later if it's wanted
   - The system's own file functions tell it about each change, so it stays right without searching the disk again and again. A drive changed on another computer is looked through once, in the background, and slowly
   - **Only a helper.** Files never depend on it. Damaged or deleted, it is made again by itself. It may never slow down saving a file, or lose one
   - Settings and logs stay text files. The database of the logs is only a copy for searching. What a user may not see doesn't show up in their results
   - First the review of the storage code that SQLite waits for (11b). It's the first real test of our SQLite, with data that can be made again
17. [ ] **Web browser**, simple: text, links, pictures. Runs in ring 3 only (11c). It asks websites for their mobile version, because that is the simpler one (Steve, 2 January 2027).
18. [ ] **Email**, kept simple (Steve, 2 January 2027). Needs encryption, because it uses passwords.
19. [ ] **SSH out, and Claude through the ThinkStation.** **First: tools that let Claude use the CalicOS machines, and a worker that does routine jobs with the API credits** (Steve, 2 January 2027; [plan](docs/API-WORKER.md)). **Moved up: after logging (9c), before the rest of the core** (Steve, 31 December 2026, 15:30), so that jobs can be handed to a CalicOS machine. Claude Code in a tab of the development window too ([DEVELOPMENT.md](docs/DEVELOPMENT.md)). The first AI step. Steve moved it down on 27 December 2026: finishing touches. It needs no TLS and no C compiler. See [Developer platform and AI](#developer-platform-and-ai).
20. [ ] **Claude directly from CalicOS.** The same tools, without another computer in between. See [Developer platform and AI](#developer-platform-and-ai).
21. **Grow Calico C:** moved up, now item 11a.
22. [ ] **The Development section.** An editor for Calico C and contemporary languages with Claude beside it, game making, and emulators. Free software wherever possible. For now only the parts made in Calico C: **first one window with tabs, the terminal one of them, basic but usable** (Steve, 30 December 2026). It can start when the standard window has tabs (10). The languages, emulators and tools made in C wait. See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
22a. [ ] **Python in Calico C.** Very large. Best after SQLite, which teaches us how to translate something big. See [docs/PYTHON-INTERPRETER.md](docs/PYTHON-INTERPRETER.md).
23. [ ] **Networking: sharing between computers.** Add another CalicOS computer by its address, see its people, and share chosen folders with chosen people. Passwords stay where they are. Needs accounts (13) and the SSH client (19). See [docs/SHARING.md](docs/SHARING.md).
23a. [ ] **Live ISO and one installer.** Start CalicOS from a disc or stick, and install from there. Replaces the separate HP and MacBook installers. See [docs/LIVE-ISO-DEPLOYMENT.md](docs/LIVE-ISO-DEPLOYMENT.md).
24. [ ] **Clean up and speed up.** One shared copy of everything that was written more than once. See [Clean-up](#clean-up).

25. [ ] **ARM64, all the way.** Started and parked, see [its progress](docs/progress/ARM64.md) and [separating the processor-specific parts](docs/ARCHITECTURE-SEPARATION.md). Finished means: the desktop, disk, network and sound, on a real ARM computer. New shared code should avoid x86 assumptions from now on.
26. [ ] **RISC-V, the third processor** (Steve, 30 December 2026). **Only after ARM64 is finished:** one from start to finish, then the other, so that what ARM64 teaches makes this one faster. An open design that anyone may build. The same order as ARM64: the compiler first, compared with x86-64, then the start-up in QEMU, then a real board.
26a. [ ] **A CalicOS for each age of computer** (Steve, 2 January 2027). One download for each kind and time, so that a person with an old computer knows which to take and what to expect. **The Power Mac G5 is one of them, with support all the way.** Only an idea with a direction until ARM64 and RISC-V are done. See [docs/RELEASE-TARGETS.md](docs/RELEASE-TARGETS.md)
27. [ ] **Autocomplete of our own** (Steve, 2 January 2027: "put that on the list, but way at the bottom, all the way at the bottom"). **The last item. Don't start it before the rest.** As you type, a few words are offered, and one key takes the one you want. Off when it's in the way
   - Words from a small list, the names in Calico C and in the open document, and what a person often types. That stays on the computer, can be cleared, and never comes from passwords
   - It needs a word list of its own, free to use and looked through for slurs. Terry's old dictionary and its list go out before that, and ten words of ours take their place (Steve, 2 January 2027, note 67)

### Dream list

For much later, or never. Nothing here is planned, and nothing waits for it. An idea leaves this list only when Steve says so.

- [ ] **A picture on the television without a cable** (Steve, 2 January 2027: "that's on the dream list for much later"). Switch the computer on, press a key combination without seeing anything, and it connects to the TV. That means Miracast or something like it: a Wi-Fi driver with direct connections, and packing the screen as video while it is used. A rough guess of 20,000 to 40,000 lines, most of it Wi-Fi. Until then an HDMI cable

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
- [ ] More network cards: virtio, AMD PCnet, VMware vmxnet3, Realtek 8139 and 8168, NVIDIA nForce and others done. See [docs/HARDWARE.md](docs/HARDWARE.md)
- [ ] Load a driver only when its hardware is present
- [x] Try it on a real computer: runs on the HP and the MacBook Pro
- [ ] Chipset and power (ACPI): proper switch-off and power settings. It was on hold until we used real hardware, which we do now

### More drivers, marked experimental

Steve, 30 December 2026: drivers for all the hardware we have, and for what most other computers have, written without owning it. Untested ones are **experimental**, and a hardware report tells us whether they load and work. Order, sources and rules: [docs/drivers/COVERAGE.md](docs/drivers/COVERAGE.md).

- [ ] **First the safety net:** the experimental mark, skipping a driver that hung the last start, and the hardware report
- [ ] Wired network cards: from 65% of the ones seen in the world to about 95%
- [ ] Disks in Intel's RAID mode, which many office PCs use and where CalicOS now sees no disk
- [ ] Sound from the right output, headphones, game controllers
- [ ] USB network adapters, 2.5 gigabit, USB sound, newer touchpads
- [ ] ACPI, for laptops: battery, sleep, switch-off, and finding the touchpad
- [ ] Instructions for Secure Boot, which stops our loader on most newer PCs
- [ ] Wi-Fi, a project of its own, starting with the HP's Intel card

## Any virtual machine

- [ ] **CalicOS starts and works in any common virtual machine, with its standard settings** (Steve, 30 December 2026). QEMU and VirtualBox are done. VMware's main drivers exist but were never tried in VMware itself; its sound, free mouse pointer and screen are missing. Hyper-V's newer kind needs a whole set of drivers. Also ready-made files for each program, because not all can start from a stick. Valuable for the beta: see [docs/VIRTUAL-MACHINES.md](docs/VIRTUAL-MACHINES.md)

## VirtualBox hardware sweep

Can be done in the background. The aim is a broad set of drivers, so CalicOS runs on anything VirtualBox can offer. It also gives us one tested procedure for new hardware, to use again on real machines.

For each piece of hardware: start the CalicOS image in a VM that has it, see what works, write or fix the driver, test it, record the result, and go on to the next. Rerun the earlier ones at the end.

| Kind | What VirtualBox offers |
|---|---|
| Video | VBoxVGA, VMSVGA, VBoxSVGA. Goes with [docs/VIDEO.md](docs/VIDEO.md) |
| Network | AMD PCnet Am79C970A and Am79C973, Intel 82540EM, 82543GC and 82545EM, virtio |
| Sound | Sound Blaster 16, AC97, Intel HD Audio |
| Storage | PIIX3, PIIX4, ICH6, AHCI (SATA), NVMe, LSI Logic, LSI Logic SAS, BusLogic, virtio, USB, floppy |
| USB | OHCI, EHCI, xHCI |
| Mouse and keyboard | PS/2, USB mouse, USB tablet, USB multi-touch |
| Start-up | Old BIOS and UEFI |

List from the [VirtualBox manual](https://www.virtualbox.org/manual/ch08.html), 27 December 2026. Check it against the installed version.

- [x] Every row tested, with the results in a table here or in `docs/`: see [docs/VBOX-SWEEP.md](docs/VBOX-SWEEP.md). Floppy is left for the FAT12 step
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
   - **From a stick:** the start menu offers "Load everything into memory". It looks at how much memory there is, suggests what fits, and lets people change it. Then CalicOS runs without a hard disk, or without touching the one that is there, and the stick can come out. What isn't saved to a stick or disk is gone after switching off, and it says so. See [the live system](docs/LIVE-ISO-DEPLOYMENT.md)
   - **Older computers** gain the most, because their disks are slow, but they also have the least memory. So the choice by itself must be careful: never so much that programs run short
   - **Video memory as a disk too,** on a tab of its own, because it's cool (Steve, 12:08). See [CalML](docs/CALML.md#video-memory-as-a-disk)
   - Order: the numbers and a short design first, for Steve to read. Then the setting, the stick, and choosing the parts
- [ ] **FAT12 and FAT16**: old disks, floppies and small sticks. Small job, because it is close to FAT32
  - FAT12/16 file operations and formatting work in QEMU and pass Linux fsck (29 Dec 2026); not tried on real hardware. Copying many small clusters is slow. See [image tests](tools/tests/FAT.md).
- [ ] **exFAT** (experimental reader works in QEMU, switched off by default: `EXFAT_ENABLE` in KernelA.HH, until its licensing question is settled): large memory sticks and SD cards. Medium job. Reading first, then writing. Microsoft [publishes the specification](https://learn.microsoft.com/en-us/windows/win32/fileio/exfat-specification). NTFS uses the same partition number (`0x07`), so look inside the partition to tell them apart

**ext3 and ext4: required since 29 December 2026** (was: nice to have)

- [ ] **ext4 and ext3, reading only.** Linux disks. Medium job. A disk that wasn't shut down cleanly may have changes waiting in its [journal](https://docs.kernel.org/filesystems/ext4/journal.html), so either apply them in memory or warn that files may be out of date
  - AHCI ext2, ext3 and ext4 read-only mounting and file access work in QEMU, and writes to ext4 are refused (29 Dec 2026). NVMe and USB not supported yet. See `src/System/Help/Ext.DD`.
- [ ] **ext4 and ext3, writing.** Large job, because the journal has to be handled correctly. Until then, never write to these disks

**Rules**

- Reading comes first and is tested before any writing code exists. A new kind is mounted read-only until writing has passed its tests.
- Test on disk images made on Linux or Windows, never on a disk with real files. After writing, the other system's own disk check must find no errors. Linux `fsck.fat` rejects disks that CalicOS formats as FAT32 today, see [CHANGELOG.md](CHANGELOG.md). Look into that along with FAT12 and FAT16.
- Treat every disk as untrusted. A damaged or hostile one must not crash the system.

**Check before exFAT is released: patents.** Microsoft's 2019 announcement was about [exFAT in Linux](https://opensource.microsoft.com/blog/2019/08/28/exfat-linux-kernel/), protected through the Open Invention Network's agreement for Linux. CalicOS isn't Linux, so don't assume it is covered. Find out what applies before publishing exFAT code, and record it in [THIRD-PARTY.md](THIRD-PARTY.md). Linux's own exFAT and ext4 code is GPL, so work from the specifications and don't copy it.

## File system review

Asked for by Steve on 27 December 2026, because a lot has been added since the start. This is about how the files and folders on the CalicOS disk are organised, and then a check of the storage code. A review and a proposal first. Steve agreed on 28 December 2026 and the move is done.

Before the move, nearly everything we added was in `C:/Home`, which is also the user's own folder: drivers, network, settings, desktop, start-up files, saved settings and the installer. CalicOS's own folders (`Kernel`, `Adam`, `Apps`, `Demo`, `Doc` and others) are as they were.

- [x] **List what is on the disk**: every folder, what it is for, whether it is ours or came with TempleOS, and what is unused, duplicated or left over from removed features. Done 28 Dec 2026, with a proposal for where each folder goes and questions for Steve: [docs/FILE-LAYOUT.md](docs/FILE-LAYOUT.md)
- [x] **Agree the layout** below (agreed 28 Dec 2026, see [docs/FILE-LAYOUT.md](docs/FILE-LAYOUT.md)), then list where every existing folder goes. An update can then replace the system without touching anyone's own files
- [x] **Settle the drives**: C everything, D rescue copy, E extra room (28 Dec 2026)
- [x] **Move in one step, then test.** Done 28 Dec 2026, on the HP and the MacBook; only `C:/Users` waits for accounts. File paths such as `C:/Home/Drivers` are written into the start-up files, build script and installer, so all of them change together. Try it in a VM first, then on the HP and the MacBook
- [ ] **Review the storage code**: NVMe, SATA, USB, FAT32 and RedSea. Look for lost data after a crash or power cut, full disks, and damaged disks. Do this together with the first step of [File systems](#file-systems)
- [ ] **Write the layout down**, so every new part goes in the right place

Best done before the new video, window and file system code needs a home, because every new file makes the move bigger. Agree the new names together with the internal renames in [REBRAND.md](REBRAND.md), so files move only once.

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

**`C:/System/...` in a path still means the system that is running,** so no program has to know which of the two it is (Steve's idea, 31 December 2026, to keep the root tidy; not built yet, see [the notes](docs/progress/NOTES.md)). `EFI` and the kernel files that the start-up code loads stay where the firmware and loaders expect them.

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

- [ ] **Small interactive applets**, not text pages: sliders, check boxes and buttons whose effect you see at once. The mouse applet is made first, as the example. List, Start menu and how settings are stored: [docs/CONTROL-PANEL.md](docs/CONTROL-PANEL.md)
- [ ] **Control Panel:** the Settings folder grows into this. Every part of the system that can be controlled has an icon, a window and a short status, such as "On" or "3 programs". Nobody should need to type a command for everyday things
- [ ] **The icon comes with the part, never before it.** A new part isn't finished until it adds its own icon, settings window and help page. There are no empty icons for things that don't exist yet. Settings already works this way: each part calls `SettingAdd` (see [docs/settings/README.md](docs/settings/README.md))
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
- [ ] **The CalicOS Tools window is the template** for every window, with minimise, maximise and close at the top right. The old TempleOS window style is removed completely, the terminal first. Measurements and the list of windows to change: [docs/WINDOW-STYLE.md](docs/WINDOW-STYLE.md)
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
- [ ] **A C library: musl** (MIT licence), because ring 3 follows Linux's system calls and musl already speaks them. Files, text, memory and maths come with it. See [docs/PROTECTION.md](docs/PROTECTION.md)
- [ ] Try one small program, then choose bigger ones. Large Linux programs such as GParted stay out of reach: they need far more than a compiler. For disks, extend CalicOS's own partition tool instead
- [ ] Keep [THIRD-PARTY.md](THIRD-PARTY.md) up to date: every borrowed piece, its licence, and what it asks

## Programs to convert

**No announcements yet** (Steve, 30 December 2026): nothing is posted about a converted program until it has been tested hard and the system around it is ready.

Steve, 30 December 2026: one list of the well-loved free programs we want in Calico C, to go through one at a time. Each one brings something useful, and a finished port is worth posting on that project's own forum, which brings people to CalicOS.

Converted means translated or rewritten in Calico C. Borrowed C stays paused. We never claim these programs as ours.

**Decided**

- [ ] **SQLite**, a small database other programs can use. Item 11b, done as a side job apart from the main roadmap work, plan in [docs/SQLITE-PORT.md](docs/SQLITE-PORT.md). About 156,000 lines. Saved data must really be on the disk when SQLite asks for that, so the storage review comes before anyone trusts it with real data

- [ ] **[lwIP](https://github.com/lwip-tcpip/lwip)**, the network core (TCP, UDP, IPv4), in place of our own. Steve, 30 December 2026. About 15,000 lines, BSD 3-clause. Item 15a, not started. Plan in [docs/IPV4-UPGRADE.md](docs/IPV4-UPGRADE.md#translating-lwip)

**Wanted, in the order suggested**

| | Program | What it gives us | Size in C | Licence | Needs first |
|---|---|---|---|---|---|
| [ ] | **[Micromod](https://github.com/martincameron/micromod)**, chosen by Steve, 30 December 2026 | **A music player** for MOD files, the lively computer music of the Amiga days. See [Fun from the first minute](#fun-from-the-first-minute) | **669 lines.** Its bigger brother IBXM, for XM and S3M files, 1,958 | BSD 3-clause | A way for a program to hand sound to the driver. A good first conversion |
| [ ] | **[minimp3](https://github.com/lieff/minimp3)** | **MP3 files** in the music player. See [docs/MUSIC-PLAYER.md](docs/MUSIC-PLAYER.md) | 1,957 lines, a good part of it special processor versions we leave out | CC0, public domain | Micromod and the player's window. F64 in place of `float` |
| [ ] | **[Lua](https://github.com/lua/lua)** | A small, well-liked scripting language, used inside many games | About 30,000 lines | MIT | The Calico C additions (11a) |
| [ ] | **Doom**, from [doomgeneric](https://github.com/ozkl/doomgeneric) | The classic. People notice when Doom runs on something new. Made for moving: five functions for the screen, keys and timing. Sound is separate and harder | About 73,000 lines, several versions of the screen and sound code included | GPL 2 | Video, sound |
| [ ] | **[ClassiCube](https://github.com/ClassiCube/ClassiCube)** | A block-building game that works like Minecraft from 2009. It can draw without a graphics card, and its authors wrote a guide for moving it | About 74,000 lines, code for other systems included | BSD 3-clause | Doom, as practice. Network for playing together |
| [ ] | **[BearSSL](https://bearssl.org/)** | Secure connections, for the browser and email. It is one candidate for item 16, which needs Steve's yes | Not counted yet | MIT | The decision in item 16. Also a list of trusted certificate authorities, and the right time |
| [ ] | **Python** | The language most people know. Plan in [docs/PYTHON-INTERPRETER.md](docs/PYTHON-INTERPRETER.md) | Very large | PSF | SQLite and Lua, for what they teach us |

Sizes were counted on 30 December 2026 and are rough.

**Looked at, and not possible or not sensible**

- **Minecraft and Roblox:** their code isn't free, so nobody else may port them. ClassiCube is the free way to have the first. Lua is the language Roblox games are written in, but having Lua does not make Roblox run
- **GIMP:** millions of lines, on top of large libraries we don't have. CalicOS's own drawing tool can grow instead

**Rules for each one**

- A row in [THIRD-PARTY.md](THIRD-PARTY.md) before any code goes in, its licence text on the disk, and its authors named where people see it, such as an About page
- **A translation keeps the licence of the original.** Doom in Calico C is still GPL 2: its full source is published under that licence, and it stays a separate program, not mixed into CalicOS's own code
- **The pictures, levels and sounds are separate from the code.** Doom uses [Freedoom](https://github.com/freedoom/freedoom), or a copy the user owns. ClassiCube gets free pictures, not Minecraft's
- Run the original on Linux and ours on CalicOS with the same input, and compare
- Tell the original project when it works, before posting about it anywhere else

### Fun from the first minute

Steve, 30 December 2026: someone puts CalicOS on an older computer and should enjoy it straight away, also when they don't write programs. Terry's games are the start. Small things to add, all chosen by Steve, in about this order:

1. [ ] **Music player** (Micromod for MOD files, minimp3 for people's own MP3s, our own window). Visualizers that are also the screen savers. Plan in [docs/MUSIC-PLAYER.md](docs/MUSIC-PLAYER.md). Play, pause, next, a list, volume, and the notes or a level meter moving with the music. It goes on playing while other windows are used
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

- [ ] **Screen savers, chat over IRC, Solitaire, Minesweeper, the desktop cat, eyes, news and weather:** see [Fun from the first minute](#fun-from-the-first-minute).
- [ ] **A window for databases, for our SQLite** (Steve, 31 December 2026: "Make it nice, make it robust, make it do the standard features"). After the core system and the games. Look at tables like a spreadsheet, change them, run SQL, bring in and take out CSV. Needs the controls of 16b. See [docs/DATABASE-PROGRAM.md](docs/DATABASE-PROGRAM.md)
- [ ] **Atari 800, Commodore 64 and Commodore 128 as modules** (Steve, 30 December 2026), each with a switch in the Control Panel. First their disks: open an image like a folder, and copy its files to Documents as ordinary files, without any emulator. Then the computers themselves, in a window. Later the ZX Spectrum, TRS-80, Tandy 1000 and others people miss, files first, and kept simple. See [docs/OLD-COMPUTERS.md](docs/OLD-COMPUTERS.md)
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
- [ ] **Decide about the key.** [docs/network/SECURITY.md](docs/network/SECURITY.md) says never to store a password or key on CalicOS, because any program can read everything. That rule holds until there is a protected place for it. After that: a key of its own just for CalicOS, with a low spending limit, easy to cancel
- [ ] The key is never in Git, in a public or a private repository, and never in a build image, a log or a screenshot. See Anthropic's [advice on keys](https://support.claude.com/en/articles/9767949-api-key-best-practices-keep-your-keys-safe-and-secure)

Claude Code itself running on CalicOS is a separate, much larger goal. See [Main OS goal](#main-os-goal).

## Later: a CalicOS keyboard computer

**Newer, Steve, 2 January 2027: something that can be bought, not built.** A Raspberry Pi 400 or 500, polished as a showcase. See [RELEASE-TARGETS.md](docs/RELEASE-TARGETS.md#calicos-in-a-keyboard-the-showcase). Where the list below says otherwise, that wins.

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

**Decided later the same day: ring 3.** New programs run in ring 3, following Linux's standards. Old programs keep ring 0 for compatibility and move out over time. The design is in [docs/PROTECTION.md](docs/PROTECTION.md). It replaces the open choice above.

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
- [ ] Wireless networking (Wi-Fi): see [the driver plan](docs/drivers/COVERAGE.md#wi-fi-a-project-of-its-own). With its icon beside the clock, only once it works (Steve, 30 December 2026)
- [ ] **Bluetooth** (icon asked for by Steve, 30 December 2026). Nothing of it exists yet, and it is a large job: a driver for the adapter, which is a USB device in most computers, the protocol on top, and a page to pair things. Not needed for the beta
  - [ ] First step: find the adapter, switch it on, and list what is nearby. The MacBook's (05AC:8213) is a good first one. Many newer ones, Intel's among them, first need a firmware file from the maker, the same question as with Wi-Fi
  - [ ] Then keyboards and mice, then game controllers. Headphones last: sound over Bluetooth is a job of its own
  - [ ] **Written by us from the published standard.** BTstack, the best-known small one, is free only for non-commercial use, so it doesn't fit. Apache NimBLE is Apache-licensed, but only for Low Energy: many keyboards, mice and headphones are the older kind
  - [ ] **The icon beside the clock:** only when there is a working adapter and it is switched on, like the speaker. Click: what is connected, pair something new, switch off. See [docs/CONTROL-PANEL.md](docs/CONTROL-PANEL.md#the-start-menu)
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
[UEFI loader](docs/CALICO-C-UEFI.md) from source inside CalicOS.

- [ ] Maintain [docs/CALICO-C-CHANGELOG.md](docs/CALICO-C-CHANGELOG.md) with every compiler or language change.
- [ ] M1 (works in QEMU, 29 Dec 2026; not tried on real firmware). Emit a freestanding PE32+ application that prints Hello under OVMF.
- [ ] M2 (works in QEMU, 29 Dec 2026; not tried on real firmware). Support Microsoft x64 entry points and typed firmware calls.
- [ ] M3 (works in QEMU, 30 Dec 2026; not tried on real firmware). Verify UTF-16 literals, GUIDs and table layouts against firmware.
- [x] M4. Port console, menu, files, graphics and boot variables and test before exit. Done in QEMU 30 Dec 2026 ([results](docs/CALICO-C-M4.md)).
- [x] M5. Prepare the kernel and compare memory maps and handoff bytes.
- [x] M6. Assemble and test the mode switch and boot the desktop in QEMU (30 Dec 2026, [details](docs/CALICO-C-M6.md)). Not yet on the HP or the MacBook.
- [x] M7. Build and install the loader in the offline QEMU stages. (30 Dec 2026, [results](docs/CALICO-C-M7.md))
- [ ] M8. Verify HP and Mac parity, retire the C loader and remove clang and lld from the build and build guide.
