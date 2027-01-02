# Old computers as modules

Steve, 30 December 2026: each old computer is a subsystem that can be switched on, in a Modules part of the Control Panel. He is making images of all his Atari 800XL disks and wants the files on them to be ordinary files in his documents. Not built yet.

## Control Panel > Modules

- [ ] One list with a switch for each: **Atari 800**, **Commodore 64**, **Commodore 128**, then the [others](#part-3-the-other-ones-people-miss). Off means not loaded at all, as in [Start simple, switch things on](../docs/ROADMAP-BACKGROUND.md#start-simple-switch-things-on). Off on a new system
- [ ] Each has its own [theme](THEMES.md#themes-of-the-old-computers), so the whole system can feel like it (Steve)
- [ ] Each has **two switches: Disks and files, and The computer itself.** The files need no emulator and no system software from the old maker, so they can be ready much sooner

## Part 1: disks and files

**State, 30 December 2026: Atari works in QEMU** (`src/Programs/OldDisks`). Open an `.atr` or `.xfd` in Files. DOS 2.0, 2.5 and MyDOS with folders. Copies one disk or every disk in the folder to `C:/Documents`, with a list, `Not copied.TXT`, of what isn't whole. Text and saved BASIC programs get a readable copy beside the exact one. The image is never written to, and nothing in Documents is overwritten. The names follow the image's name. `tools/tests/old_disks_vm.py` compares every byte and opens 400 damaged DOS 2 images and 100 damaged SpartaDOS images.

- [x] Implemented read-only SpartaDOS 2.x, 3.x and X listing and copying for Atari. The reader follows sector maps for files and folders, fills holes with zeros, skips deleted entries and reports files left open. It ignores timestamps. Limits per image are eight folder levels, 4,096 entries and 64 MiB of expanded data including directories.
- [ ] Try SpartaDOS with real images. In QEMU every byte is right on disks the test makes: ATR and XFD, 128, 256 and 512-byte sectors, broken maps and folder loops. The test and the reader share assumptions about the [disk layout](https://docs.rs/atari-disk/latest/atari_disk/formats/index.html) and [SpartaDOS X directory flags](https://www.atarimania.com/documents/SpartaDOS-X-Reference-Manual.pdf#page=138).

**Not yet:** dragging files out one at a time, the Modules page with its switch, search. **Not tried with a real disk:** the test's disks are made from the same description as the reader, so only Steve's own images can show a misunderstanding.

**This is what Steve needs first, and it is the small part.** A disk image is one file with a whole floppy in it.

- [ ] Double-click an image in Files and it opens like a folder. Copy files out by dragging, or **Copy everything to Documents**, one folder for each disk with the disk's name
- [ ] Many at once: choose a folder full of images, get a folder full of folders. With a list at the end of what couldn't be read
- [ ] **The image itself is never changed.** Reading first. Writing back comes later, and then into a copy
- [ ] Two copies of each file where it helps: the exact original, and one that can be read today:
  - Text: the Atari ends its lines with byte 9B, and Commodore has its own letters (PETSCII). Changed to normal text
  - BASIC programs are stored in a shortened form. Shown as a listing
  - Pictures and fonts in the common old formats: later
- [ ] Names that CalicOS can't use are changed in a way that shows, and two equal names never overwrite each other
- [ ] Damaged disks: copy what can be read, and say which files are not whole. Old disks do have bad spots
- [ ] Search finds the text in them, like in any other file

| Computer | Image | What is in it |
|---|---|---|
| Atari | `.atr`: 16 bytes at the front, then the disk, sector by sector. `.xfd`: the same without the front | DOS 2.0 and 2.5 first: list of sectors in use at 360, up to 64 names at 361 to 368, 125 bytes of data in each 128-byte sector and a link to the next. Then MyDOS (folders) and SpartaDOS |
| Commodore 64 | `.d64`, 174,848 bytes: a 1541 disk | Names on track 18, each file a chain of 256-byte sectors |
| Commodore 128 | `.d71` (1571), `.d81` (1581) | The same idea, larger |

Some disks have no files at all: many games start straight from the disk. Those stay images, for part 2. Copy-protected disks often don't fit in an `.atr`.

**Finished when** all of Steve's own images have been tried, and each file is either in his documents or on the list with the reason. His disks stay his: never in the repository, not even for tests. Tests use images we make ourselves.

## Part 2: the computer itself

- [ ] Each program in its own window, or full screen. An old program can have an icon on the desktop: a double-click starts the computer with the right disk in it
- [ ] The old computer's disk drive can be a CalicOS folder. Save in the old word processor, and the file is there in Documents
- [ ] Copy text out of its screen, and paste into it as if typed
- [ ] Runs in ring 3, sees only its own folder

**One processor for all.** The 6502 is in the Atari 800, the Commodore 64 and 128, and the Atari 2600. Written and tested once.

| Computer | What else it needs | System software (ROM) | How large |
|---|---|---|---|
| **Atari 800XL** | Picture (ANTIC, GTIA), sound (POKEY), disk by the serial bus | **Free one available:** AltirraOS and Altirra BASIC by Avery Lee, may be copied and changed as long as the notice stays. Some programs need Atari's own | About 10,000 lines |
| **Commodore 64** | Picture (VIC-II), sound (SID), two timer chips, and the disk drive, which is a computer of its own | Commodore's is still owned by someone. [Open ROMs](https://github.com/MEGA65/open-roms) is free but not complete. Microsoft made its 6502 BASIC free (MIT) in 2025 | About 9,000 lines in C to translate |
| **Commodore 128** | All of the C64, a second processor (Z80), an 80-column picture chip | Also owned, no free one known | The C64, and about half again. Last |

- People can use the ROM from a computer they own: put the file in a folder. We never ship one or say where to download it
- **Commodore 64: translate** [chips](https://github.com/floooh/chips) (zlib licence, may be used freely). It has the 6502 as well
- **Atari: write it ourselves** from the hardware's documentation. The well-known emulators, atari800 and Altirra, are GPL 2: good to compare with, but code from them would put this module under the GPL
- Full color first (10a)

## Part 3: the other ones people miss

Steve, 30 December 2026: "all of the different computers people might be nostalgic about", because many people have their own programs from then, and CalicOS is a hobby system. **"We can't get too complicated, but we can do a little bit."** So for each of them: **files first,** and the computer itself only when its processor is there already.

There are only three processors behind nearly all of them:

| Processor | Computers |
|---|---|
| **6502** | Atari 800, Commodore 64, VIC-20, Apple II, Atari 2600 |
| **Z80** | ZX Spectrum, TRS-80 Model I, III and 4, Commodore 128 (its second one), Amstrad CPC, CP/M machines |
| **8088** | Tandy 1000 and other early PCs. The same work as [old DOS games](../docs/ROADMAP-BACKGROUND.md#later-steve-29-december-2026) |

| Computer | Its files | The computer itself |
|---|---|---|
| **ZX Spectrum** (Steve) | Tapes: `.tap` and `.tzx` | **The easiest of all.** Simple picture and sound. Amstrad gave permission in 1999 to pass on the ROM with emulators, free of charge and with their notice. The rights have moved since, so check again before we ship it. *chips* has the Z80 and the whole Spectrum, under a free licence, about 4,500 lines |
| **TRS-80** Model I, III, 4 (Steve) | `.dsk` and `.dmk`. Three different formats use the same `.dsk` ending, so look inside. TRSDOS and LDOS first | Simple: letters and blocks in black and white. The ROM is still owned: people use the one from their own |
| **Tandy 1000** (Steve) | **Nearly free:** its disks are ordinary DOS disks (FAT12), which CalicOS reads. Only opening an image of one is missing | The largest: 8088, 16-color picture, three-voice sound, and a ROM that is still owned. With the DOS games, on the back burner |
| VIC-20 | Same as the Commodore 64 | Small, once the C64 is there. *chips* has it |
| Apple II, Amstrad CPC, others | When somebody asks | When somebody asks |

**Make it easy to add one.** A disk or tape format is one small file with three jobs: is this mine, list the names, give me this file. Then people can write one for the computer they miss, which is what a hobby system is for.

## Reading your own cartridges

Drawings for small boxes that read Atari 2600, Commodore 64 and 128, VIC-20 and Atari 400/800/XL/XE cartridges and show up as a USB stick: [hardware/cartridge-readers](../hardware/cartridge-readers/README.md). **Experimental and untested: nobody has built one yet.** (Steve, 30 December 2026)

## Order

1. Atari disks and files
2. Commodore disks and files
3. The 6502, with the Atari 2600
4. The Atari 800XL
5. The Commodore 64, then the 128
6. Files from Tandy 1000 and TRS-80 disks and Spectrum tapes: small, and can be done any time after 1
7. The Z80, with the ZX Spectrum, then the TRS-80
8. The Tandy 1000, with the old DOS games

Number 1 needs nothing else first, not even the Modules page.
