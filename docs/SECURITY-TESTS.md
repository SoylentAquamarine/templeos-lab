# Security tests

What was attacked on purpose, what held and what didn't. Newest first. This file is public: it says what kind of fault was found and that it is repaired, never how to use one that is still open.

**In short, 31 December 2026:** the last three attack rounds passed on today's build. Three rounds aren't many. **Until they stay clean for a while, don't compile or run programs from people you don't trust.** All of this ran in QEMU, except the network tests of 29 December.

For tests over the network the ThinkStation has nmap, tcpdump, tshark, scapy, netcat, hping3 and ssh-audit.
Keep tests confined to the designated CalicOS target. Leave other machines and their firewalls alone.

## 31 December 2026: attack rounds on the command line in ring 3

The compiler and the loader run in ring 0, the part without walls. So a broken line or a damaged program must never do more than give an error. One round of `tools/tests/shell_fuzz.py` is:
- about 2,440 lines, made from good ones by breaking them at random
- 2,000 compiled programs with some bytes changed
- all memory filled on purpose
- and then the command line must still work as before

The round's number is the start of its random numbers, so the same number gives the same lines again.

| Time | Build | Passed | Failed | What was behind it |
|---|---|---|---|---|
| until 08:55 | branch `claude/ring3` | 1, 2 after the repairs | The first tries | Several real holes, see below |
| 09:24 | that branch, merged into main | 1, 2, 4 | 3 | Not known yet at that time |
| 09:44 | with c9c578c | 7, 8, 9 | 3, 5, 6 | The same |
| 10:14 to 10:57 | builds on the way to 0.1.1 | None | 12, several times | An error inside error handling ran on without end until it had destroyed the memory tables. Repaired: dc03483. Then a program that took all memory: 90410ad |
| 11:16 to 11:20 | 0.1.1 (23bc0a6) | 3, 5, 10 to 15 | 6, in its last part, with memory full. Passed when repeated | Probably a background task that found no memory. Two were repaired later: 2f19c99, b28e6ba. Not proven |
| 13:07 | a build shortly before 0.1.2 | 16, 17 | None | |
| before 13:17 | 0.1.2 (b28e6ba) or just before it | 18, when repeated | 18, once | The network's note found no memory. Repaired: b28e6ba. For all other tasks: aef5320 |
| 13:31, 13:44 | 0.1.3 (99044fe) and the build before it | 18 to 24 | None | |
| about 14:05 | hidden files and typed deletes | 26 | 25 | Short of memory, the window manager stood still for 3 seconds. Repaired: 8698c82 |
| 14:45 | 0.1.4 (5520e5d) | 25, 27, 28 | None | |
| 15:00 | the build before build 5 (8e05aad) | 29, 31 | 30 | Not looked into, not repeated. The last picture shows the system alive; probably the test ended itself. [Known problem 26](KNOWN-PROBLEMS.md#seen-once) |
| 15:16 | build 5 of 0.1.4 (8d4e8ff) | 32, 33, 34 | None | |

In several passed rounds a line went in circles, and Ctrl-Alt-C ended it. That counts as passed: only the line is lost. In a few, one group of lines ended early while the system and all later groups went on.

**The raw results** are on the ThinkStation. A repeated round overwrote its first result, so the failures of 18 and 25 are known only from the log.

### What the first attacks found

All repaired on 31 December, before 0.1.0 went to the computers, and each is in a test now.

| Found | Repaired in | Test |
|---|---|---|
| A source could run code in ring 0 through the text of an error message | 2875b34 | `shell_vm.py`, `shell_fuzz.py` |
| Deep nesting, too many starting values and impossible sizes overwrote the system's memory | dabd6d7, a3ecd48, 1ea4b47 | `shell_fuzz.py` |
| Definitions and classes that go in circles hung the compiler | dabd6d7 | `shell_fuzz.py` |
| Control characters in printed text acted as key presses | 2875b34 | `shell_vm.py` |

## 30 and 31 December 2026: other attacks

| What | Result | Test |
|---|---|---|
| Programs in ring 3 that read the system's memory, run in circles, throw errors or use forbidden instructions | Each ends alone | `ring3_vm.py` |
| A source for ring 3 that wants private files or wants to run while it is compiled | Two holes found, repaired (69ab68e), refused now. A third in the command line, closed before it was merged (2a2bdd0) | `ring3_vm.py`, `shell_vm.py` |
| Documents with hidden code | Ran when opened, as in TempleOS. Repaired (6b3ebe7). All 877 documents and sources of the system still open as before. A click on a macro ran with full rights until 2 January 2027; now it runs behind walls or asks | `doc_vm.py`, `macros_vm.py` |
| Pictures and songs in documents | Some could stop the screen until 2 January 2027. 46 prepared documents open now and the screen goes on; of thousands of random pictures, none that was drawn wrote outside its area | `pictures_vm.py` |
| Programs that ask for the network or a folder, and try to get more than they were given | One way found, through saved settings: two programs could share a file of them. Repaired in the same work (237ea29). The rest refused | `allow_vm.py` |
| Updates with a false signature | Refused, nothing changed | `update_vm.py` |
| Damaged disks: FAT32 and RedSea with circles and impossible sizes, partition lists that go in circles | Found hangs, repaired (f0b8451, bd95abd) | `storage_vm.py` |
| A USB stick that lies or stops answering, 12 ways | 3 gave wrong data as good and 1 ended the program without a word. Repaired (b35b41c, 684d601) | `usb_fault_stick.py` |
| 400 damaged Atari disks, 1,200 damaged BASIC programs, 300 damaged songs | No crash | `old_disks_vm.py`, `mod_vm.py` |
| About 2,450 damaged database files | No crash, no hang | SQLite's own tests |
| Reviews by Codex, reading only: ring 3, USB, files, installer, memory, errors, the loader | Many faults found, the serious ones checked in the source and repaired. See [KNOWN-PROBLEMS.md](KNOWN-PROBLEMS.md#closed) | |

**Not attacked since 29 December:** the network and SSH.

## 29 December 2026, MacBook Pro, CalicOS 0.1.0

| Test | Result |
|---|---|
| All 65535 TCP ports (`nmap -sS -p- --max-rate 200`) | Only 22 (SSH) open; every other port dropped, no answer |
| Top 100 UDP ports (`nmap -sU`) | No answer on any |
| Ping from the network | Dropped (by design: no rule lets strangers in) |
| `ssh-audit` | Key exchange curve25519-sha256, host key ssh-ed25519, cipher chacha20-poly1305, strict key exchange (Terrapin fix). Warnings only: no post-quantum key exchange; hmac-sha2-256 is listed but never used with chacha20-poly1305 |
| SSH with a password | Refused: only public keys are offered |
| SSH with an unknown key | Refused |
| Machine during and after the scans | Kept running; SSH answered at once afterwards |

The firewall (FwRep) counted 131231 packets stopped and 0 outgoing packets stopped.

## Hardening still to do

- [ ] Post-quantum key exchange for SSH (mlkem768x25519-sha256), so recorded traffic stays safe later.
- [ ] Limit SSH login attempts per address (slow down guessing; keys make guessing hopeless, but it saves work).
- [ ] Malformed-packet tests with scapy (bad lengths, fragments, TCP flag mixes) against the network stack, in QEMU first, then the HP with the watchdog armed.
- [ ] SSH protocol fuzzing (bad packet lengths, wrong message order), in QEMU first.
- [ ] Repeat on the HP when it is back up. It is up since 30 December; not repeated yet, and the MacBook has a newer version since then too.
- [ ] Attack round 30 once more, and more rounds after it.
- [ ] Keep each raw result under the name of its build, also when a round is repeated.
