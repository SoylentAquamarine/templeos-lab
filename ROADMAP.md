# Roadmap

What Steve has asked for, in the order we build it. Made short on 2 January 2027, 16:00. Nothing was thrown away: the full text of each item, with its history, is in [ROADMAP-ITEMS.md](docs/ROADMAP-ITEMS.md), the background in [ROADMAP-BACKGROUND.md](docs/ROADMAP-BACKGROUND.md). To read one item: `grep -n -A12 '^15a\.' docs/ROADMAP-ITEMS.md`. **If pages disagree, this one wins.**

## The goal

*Steve, 2 January 2027, 15:48:* "Pick up the CalicOS project and use as few tokens as you can. Automate what you can and get the OS built all of the way."

**The core first, with the Control Panel as its last line, then the rest of the GUI, then everything else.** The core is finished when Steve signs it off as 1.0.0 ([VERSIONS.md](docs/VERSIONS.md)). *Suggested as the measure:* every line under "The core, what is left" is ticked, no open problem in [KNOWN-PROBLEMS.md](docs/KNOWN-PROBLEMS.md) is rated High (except 15, the network review), and one build passes the full series in QEMU, in VirtualBox and on every computer we have.

## The core, what is left

**Steve's order,** 2 January 2027, 16:00. One line at a time, from the top, each worked through to the end. **Before you start a line, check in the source what is there already,** then correct the line.

First let the checks of build 17 that run now come to their end and put it on the computers: it carries finished parts of several lines. **That is a build, not a release.** 0.1.5 isn't worked towards: "It's not going to gain us anything. I want the OS finished."

| | Item | What is left | Plan |
|---|---|---|---|
| [ ] | **19 Claude with the API key** | Part 3: one types to Claude on a CalicOS machine and gets an answer, and Claude Code hands it jobs. First through the ThinkStation, over the SSH client that is there. All of it works with pretend answers before the key comes (about 4 January), then the key, one real job of each kind, and the cost | [API-WORKER](docs/API-WORKER.md#3-calicos-asks-claude-itself), notes 55 and 77 |
| [ ] | **Tests without tokens** | The queue and its service are there. Left: a summary of ten lines at most with the error lines of what failed, every kind of test through the queue, real computers and VirtualBox too, and no looking in between (note 78) | [TEST-TOOLS](docs/TEST-TOOLS.md) |
| [ ] | **9c Logging** | Move the logs to their new folder (step 5), a crash on the MacBook, and what its table calls open. The slider is GUI | [LOGGING](docs/LOGGING.md#as-built) |
| [ ] | **11a Calico C** | `&&` and `\|\|` as values, `reg R12 *p`, the small missing pieces | [CALICO-C](docs/CALICO-C.md) |
| [ ] | **13 Accounts, login** | Login screen is built, off until there is an account. Left: Steve's answers 1, 2 and 6, guest, locking after 10 minutes | [PROTECTION](docs/PROTECTION.md) |
| [ ] | **16a Walls for every program** | The usual terminal is in ring 3 already. Left: commands over SSH, the console and the prompt a program leaves, the start files in `C:/Home`, then ring 0 closed to applications: a program that needs it asks, and without a clear yes it gets an error in plain words and doesn't start (note 76) | [STILL-RING-0](docs/ring3/STILL-RING-0.md) |
| [ ] | **9a USB** | What is left after builds 7 to 17: hubs, the Mac's older ports | [items](docs/ROADMAP-ITEMS.md) |
| [ ] | **10a Video** | Higher sizes everywhere, measure the speed. No chip drivers | [VIDEO](docs/VIDEO.md) |
| [ ] | **15a IPv4 upgrade** | TCP, UDP and ARP are translated. Left: connect them to drivers and firewall, damaged-packet tests, broken-up packets, limits | [IPV4-UPGRADE](docs/IPV4-UPGRADE.md) |
| [ ] | **12 Settings files** | One format, one set of functions, a file for every setting in `C:/etc`, the old registry out | [CONTROL-PANEL](docs/CONTROL-PANEL.md#where-settings-are-stored) |
| [ ] | **High problems** | All that are still open, most dangerous for data first | [KNOWN-PROBLEMS](docs/KNOWN-PROBLEMS.md) |
| [ ] | **10b Renaming** | Calico C, init, kworker, CalicoFS, in the source and help | [REBRAND](REBRAND.md#approved-terminology-decisions) |
| [ ] | **16b Control Panel in CalML** | Steps 1 to 9 of the plan: the controls, the reader, one page for Steve to look at, then every page. No setting opens in a shell window or as a text page any more. Not the video memory disk | [CALML](docs/CALML.md#steps-in-order) |

**Why the Control Panel is here,** although it is GUI: *Steve, 2 January 2027, 16:04:* "We need all of the interfaces to not be that shell interface, but to be that control panel language that we talked about. That needs to be before we declare completion for this version." It comes after the settings files, because its controls change those. So nothing is built twice: lines above it make no new text pages, only the functions and commands, and their pages are made here.

**Moved to version 0.2 by Steve** (16:01): the update manager (9b) and the full network review (5). What the updater does today stays, and a fault in it is still repaired.

**Nothing runs beside it.** Searching logs and files (16e, [SEARCH-INDEX](docs/SEARCH-INDEX.md), note 64) waits for its turn after the core, or for Steve's word. When the key is in, the API worker's own jobs may run beside the top line: they use the credits, not the plan.

## After the core

Not started, no designs, no helpers, unless Steve says so. What is half done stays on its branch. Something broken is still repaired.

- **First of all, as soon as Steve has declared the version: the installer (23a).** One for every computer, with the live stick. Until then installing by hand with what is in the repository is enough (Steve, 2 January 2027, 16:03)
- **GUI:** the standard window (10), themes (10c), the desktop (14), the pointer (15c), the network icon (note 69), Start menu and notes 25, 34, 35, 39
- **Before the public release:** a clean code base and history, after Steve has read the plan and named the day (note 68). His video
- **Version 0.2:** the update manager (9b), the full network review (5), drive encryption (13a), WireGuard (15b), TLS (16)
- **Later:** Terry's things into Demos (note 65), browser (17), email (18), Claude from CalicOS (20), development section (22), Python (22a), sharing (23), computers that work together (16c), This Computer (16d), clean-up (24), ARM64 (25), RISC-V (26), old computers (26a), and last of all autocomplete (27)
- **Paused:** ELF and borrowed C (11), drivers for graphics chips, emulators and games

## Questions for Steve

Every open question is here, never only in a log. He writes or says the answer, and Claude Code carries it to the plan it belongs to and takes the question out. Work goes on without waiting, except for what the question is about.

### The HP's own starter

- **Q26. When can you be near the HP for about half an hour?** Its new starter needs three trial starts. If one hangs, somebody has to press F9 at the HP while it starts and choose CalicOS. *Suggestion:* name a time here, and the trials run only then. Everything else goes on without it. **Answer:**

### Not questions: only you can do these, when it suits you

- The API key, about 4 January. It is put in on the ThinkStation, never here: this page is public
- The week's usage in percent, from `/usage`, in the morning and the evening
- The new computers: tell Claude Code when one has arrived

## Rules for every part

- **Calico C first, no borrowed C.** What we want from others is translated, and named in [THIRD-PARTY.md](THIRD-PARTY.md). Look for a small proven one before inventing
- **For every computer, not for ours.** A driver is for a chip. What a computer needs is found out while it starts, never by its name. One image, one installer
- **Use the whole computer:** every core, all memory, the full screen
- **Made once and shared.** The code is commented, and a part has its help page, or it isn't finished
- **A build needs nothing from outside the repository** ([BUILD.md](docs/BUILD.md))
- **No version number before every test passed,** on the hardware too, and none without its image and change log
- **Never rewrite Git history** before Steve's day for it. Keys, addresses and private things never go in
- **Steve doesn't test.** What only a person can hear or feel is listed as not tested

## How to work

How tokens are saved is in [TOKENS.md](docs/TOKENS.md). The notes named here are read with `tools/notes.sh NUMBER`.

- **One thing at a time** (Steve, 2 January, 15:54; note 75). Take the top line, work it through to the end, tested and in main, then the next. No side jobs and no second line beside it. One helper at most, and only for a piece of that same line
- **The HP and the MacBook** are yours to use, their internal disks too, without asking. Only these two: not the ThinkStation, his laptops, or a stick or disk of his (note 60). The watchdog before new code on the HP, no USB control transfers over SSH on the Mac
- **Ask Steve first** for anything public, keys, spending money, other disks, and what a person would see or decide
- **With each version** tell him that it is time for a new session (note 72)

### Dream list

For much later, or never. Nothing here is planned, and nothing waits for it. An idea leaves this list only when Steve says so.

- [ ] **A picture on the television without a cable** (Steve, 2 January 2027: "that's on the dream list for much later"). Switch the computer on, press a key combination without seeing anything, and it connects to the TV. That means Miracast or something like it: a Wi-Fi driver with direct connections, and packing the screen as video while it is used. A rough guess of 20,000 to 40,000 lines, most of it Wi-Fi. Until then an HDMI cable
