# Roadmap

What Steve has asked for, in the order we build it. Made short on 2 January 2027, 16:00. Nothing was thrown away: the full text of each item, with its history, is in [ROADMAP-ITEMS.md](docs/ROADMAP-ITEMS.md), the background in [ROADMAP-BACKGROUND.md](docs/ROADMAP-BACKGROUND.md). To read one item: `grep -n -A12 '^15a\.' docs/ROADMAP-ITEMS.md`. **If pages disagree, this one wins.**

## The goal

*Steve, 2 January 2027, 15:48:* "Pick up the CalicOS project and use as few tokens as you can. Automate what you can and get the OS built all of the way."

**The core first, then the GUI, then everything else.** The core is finished when Steve signs it off as 1.0.0 ([VERSIONS.md](docs/VERSIONS.md)). *Suggested as the measure:* every line under "The core, what is left" is ticked, no open problem in [KNOWN-PROBLEMS.md](docs/KNOWN-PROBLEMS.md) is rated High, and one build passes the full series in QEMU, in VirtualBox and on every computer we have.

## The core, what is left

Top to bottom. The state is what the log said on 2 January, 15:50. **Before you start a line, check in the source what is there already,** then correct the line.

| | Item | What is left | Plan |
|---|---|---|---|
| [ ] | **0.1.5** | Build 17: sound in VirtualBox, then the computers, records, main. Steve says when the image goes up | [VERSIONS](docs/VERSIONS.md) |
| [ ] | **13 Accounts, login** | Login screen is built, off until there is an account. Left: Steve's answers 1, 2 and 6, guest, locking after 10 minutes | [PROTECTION](docs/PROTECTION.md) |
| [ ] | **15a IPv4 upgrade** | TCP, UDP and ARP are translated. Left: connect them to drivers and firewall, damaged-packet tests, broken-up packets, limits | [IPV4-UPGRADE](docs/IPV4-UPGRADE.md) |
| [ ] | **12 Settings files** | One format, one set of functions, a file for every setting in `C:/etc`, the old registry out | [CONTROL-PANEL](docs/CONTROL-PANEL.md#where-settings-are-stored) |
| [ ] | **16a Walls for every program** | The command line in ring 3 as the usual one, the last programs, then ring 0 closed to applications | [STILL-RING-0](docs/ring3/STILL-RING-0.md) |
| [ ] | **High problems** | All that are still open, most dangerous for data first | [KNOWN-PROBLEMS](docs/KNOWN-PROBLEMS.md) |
| [ ] | **9a USB** | What is left after builds 7 to 17: hubs, the Mac's older ports | [items](docs/ROADMAP-ITEMS.md) |
| [ ] | **9b Updates** | The steps that need accounts. GitHub waits for TLS (0.2) | [UPDATES](docs/UPDATES.md) |
| [ ] | **9c Logging** | Step 5 and what its table calls open, then the computers | [LOGGING](docs/LOGGING.md) |
| [ ] | **10a Video** | Higher sizes everywhere, measure the speed. No chip drivers | [VIDEO](docs/VIDEO.md) |
| [ ] | **11a Calico C** | `&&` and `\|\|` as values, `reg R12 *p`, the small missing pieces | [CALICO-C](docs/CALICO-C.md) |
| [ ] | **10b Renaming** | Calico C, init, kworker, CalicoFS, in the source and help | [REBRAND](REBRAND.md#approved-terminology-decisions) |
| [ ] | **5 Network review** | The full security look, once 15a is connected | [SECURITY](docs/network/SECURITY.md) |

**Beside it, when it costs the core nothing:** the API worker and the tools (19, [API-WORKER](docs/API-WORKER.md), notes 55, 56 and 63), ready before the key comes about 4 January. Searching logs and files (16e, [SEARCH-INDEX](docs/SEARCH-INDEX.md), note 64), after 0.1.5.

## After the core

Not started, no designs, no helpers, unless Steve says so. What is half done stays on its branch. Something broken is still repaired.

- **GUI:** the standard window (10), themes (10c), the desktop (14), Control Panel and CalML (15, 16b), the pointer (15c), the network icon (note 69), Start menu and notes 25, 34, 35, 39
- **Before the public release:** a clean code base and history, after Steve has read the plan and named the day (note 68). His video
- **One installer and the live stick (23a):** used as tools until then
- **Version 0.2:** drive encryption (13a), WireGuard (15b), TLS (16)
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

- **One main job at a time, from the top of the list.** While a build or a test runs, go on with the next core line. A side job only when it is on this page's core list, on its own branch, in files nobody else touches (note 53)
- **The HP and the MacBook** are yours to use, their internal disks too, without asking. Only these two: not the ThinkStation, his laptops, or a stick or disk of his (note 60). The watchdog before new code on the HP, no USB control transfers over SSH on the Mac
- **Ask Steve first** for anything public, keys, spending money, other disks, and what a person would see or decide
- **With each version** tell him that it is time for a new session (note 72)

### Dream list

For much later, or never. Nothing here is planned, and nothing waits for it. An idea leaves this list only when Steve says so.

- [ ] **A picture on the television without a cable** (Steve, 2 January 2027: "that's on the dream list for much later"). Switch the computer on, press a key combination without seeing anything, and it connects to the TV. That means Miracast or something like it: a Wi-Fi driver with direct connections, and packing the screen as video while it is used. A rough guess of 20,000 to 40,000 lines, most of it Wi-Fi. Until then an HDMI cable
