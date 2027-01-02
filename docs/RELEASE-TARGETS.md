# Which CalicOS for which computer

**Asked for by Steve, 2 January 2027, 10:58.** An idea with a direction, far after the core. Nothing here is started.

- "Quantify as many of the things as we can into one kind of release target for a specific time period in a specific age of computers that might still exist. So that somebody with an older computer would pretty clearly know what version to use and what to expect from it"
- "Separate out the booting of it from the operating of it"
- On the silver Power Mac G5: "If we could bring life and utility to something like that, that would be excellent. We have to make sure one of our release targets would include that, with support for it all the way. I'm going to have trouble finding one to incorporate into the testing, but as far as just a theoretical target for now"
- "It might pick up some energy, especially if there was utility in it"

## The targets

A target is one download, for one kind of processor and one age of computers. *The cut is a suggestion of the planning chat.*

| Target | Computers, roughly | Memory they usually have | State |
|---|---|---|---|
| **PC, 64-bit** | 2005 until today. Intel Macs with a 64-bit processor too | 1 GB and up | **This is CalicOS today.** Tried on a 2009 MacBook Pro and newer |
| **PC, 32-bit** | 1999 to 2006: Pentium III and 4, Athlon XP | 256 MB to 2 GB, 4 at most | Idea |
| **PC, before that** | 1990 to 1998: 486, Pentium, Pentium II, AMD K5 and K6 | 8 to 64 MB | Asked about by Steve, nothing decided. 32 bits and little memory: more like the 68000 family than like today's system |
| **Power Mac G5** | 2003 to 2006. iMac G5 and Xserve G5 have the same processor | 256 MB to 16 GB | Idea, wanted by Steve |
| **PowerPC, 32-bit** | 1997 to 2006: Macs with G3 and G4 | 32 MB to 2 GB | Idea. Much of the G5's work counts here |
| **68000 family** | 1984 to 1995: early Macs, Atari ST, Amiga | 512 KB to some MB | Idea. Too small for this system: a smaller one of its own |
| **ARM, 64-bit** | 2016 until today: Raspberry Pi 3 to 5 and others | 1 GB and up | Roadmap 25 |
| **RISC-V, 64-bit** | Today's boards | 1 GB and up | Roadmap 26 |

## A page for each age

Steve, 11:00: "On that page, we describe the key features of that era. And what hardware support we have for it, and what we can offer. How we best fill that gap. The file system support and everything that era had going for it, and everything we're trying to do to cover the bases."

Every target has one page with the same parts, in this order, in plain words:

1. **Is this your computer?** Years, names, a picture of our own, and how to find out in one minute. The least memory and disk
2. **What that time was like.** What people did with these computers and loved about them, and what was new then: sockets, sound, games, programs
3. **What works.** Processor, screen, sound, network, disks, USB and the older sockets, each with one of four words: **works** (tried on a real one, with its name), **emulator only, experimental**, **planned**, **no**
4. **Its disks and files.** Which disks from then CalicOS opens, and whether it can write on them: floppies, CDs, the Mac's and Linux's own. What it does with old documents, pictures and music
5. **What it can do today that it couldn't any more.** The gap that we fill: a system that still gets repairs, a safe connection, a simple browser, music, old games, a use for a good case
6. **What is missing,** said openly, and what comes next
7. **How to try it** without touching what is on the disk, and how to send a report

**Rules:** part 3 comes from [HARDWARE.md](HARDWARE.md) and part 4 from the list of file systems, by a script, so that they never promise more than was tried. History has its sources. No logos or pictures of the makers. A page is published only when Steve says so.

**First notes for each,** *from general knowledge, to be checked when the page is written:*

| Target | What that time had going for it | Disks to open | The gap we could fill |
|---|---|---|---|
| **PC, 64-bit** | USB everywhere, several cores, Wi-Fi, large disks | FAT32, exFAT, ext4, CDs and DVDs. NTFS is out of scope | Quick and quiet where a new Windows no longer installs |
| **PC, 32-bit** | The great time of PC games, CD burners, MP3, the first home networks | Floppies (FAT12), FAT16, FAT32, ext2 and ext3, CDs | No common system gets new versions for them much longer. Old games, music, writing |
| **Power Mac G5** | Film, music and design studios. FireWire, sound in and out by light, a case people still love | HFS+, CDs and DVDs, FAT32 sticks | Apple stopped long ago. A music or workshop computer that starts in seconds |
| **PowerPC, 32-bit** | The colourful iMacs, the first iBooks, FireWire for cameras, Mac OS 9 and early OS X | HFS and HFS+, CDs, FAT32 sticks | The same, smaller |
| **68000 family** | MIDI in the Atari ST, pictures and sound of the Amiga, the first Mac programs for printing | Their floppies: Atari's is close to FAT12, Amiga's and the early Mac's are their own | Reading people's old disks comes first, as in [OLD-COMPUTERS.md](OLD-COMPUTERS.md) |
| **ARM, RISC-V** | Small, cheap, silent, with pins for your own circuits | FAT32 and ext4 on cards | An instant computer inside something: a keyboard, an instrument |

So the page also shows what to build: an empty place in part 3 or 4 is the next job for that target. **HFS and HFS+ with writing, FAT12 and ext3 matter more for the old ones than for today's PC.**

**The first page is for the 64-bit PC,** because it can be written from what is there. It shows whether the pattern works. It goes with the download page for 0.1.x (note 51), not before.

## One system, several starts

- **The start** knows the computer: UEFI, BIOS, Open Firmware, a board's own. It finds memory, screen and disks and hands over one description, the same for all
- **The processor part** is small: start, memory pages, interrupts, tasks, atomic operations, and the compiler's back end
- **Everything else is the same source.** See [ARCHITECTURE-SEPARATION.md](ARCHITECTURE-SEPARATION.md)

Two things decide how much work a target is:

1. **32 bits.** `I64` and pointers of 64 bits are everywhere in Terry's system and in the language. On a 32-bit processor every one becomes two. So this is more than another back end
2. **Byte order.** PC, ARM and RISC-V store the small end of a number first, PowerPC Macs and the 68000 the large end. Every file, disk, network packet and picture that is read straight into a structure would be wrong. It has to be found and marked in the shared source once, and then all later big-end targets have it

## The Power Mac G5

**Why it is a good one:** it is 64-bit, so the first of the two problems is gone. People keep them for the case. And nobody makes new systems for it.

| | |
|---|---|
| Made | June 2003 to August 2006, [Wikipedia](https://en.wikipedia.org/wiki/Power_Mac_G5) |
| Processor | PowerPC 970, 64-bit, 1.6 to 2.7 GHz. One, two or four cores. Made for [several at once](https://lowendmac.com/2003/power-mac-g5-2003/) |
| Start | Open Firmware, not UEFI or BIOS |
| Disks | SATA, with Apple's own controller. The DVD drive on IDE |
| Slots | PCI, PCI-X, AGP. The last ones have PCI Express |
| Weight | [39 pounds](https://support.apple.com/en-eg/112316) for the first ones |
| Cooling | The 2.5 and 2.7 GHz ones are cooled with liquid, and [some leak](https://lowendmac.com/ppc/power_mac_g5.html). Whoever buys one for this takes one with air, 2.0 or 2.3 GHz |

**What is hard:**
- **The fans.** Nine of them, controlled by the system. *From general knowledge, to be checked:* a system that doesn't do it gets either full noise or, worse, heat. So this comes early, not last, and a start that can't control them stops
- The byte order, as above. *To be checked in IBM's manual:* this processor has no way to switch it
- Apple's own chips for disks, sound, USB and power. Linux and the BSD systems know them. Reading how they work is fine, copying their source is not, because of their licence (the BSD ones may be used with their notice)

**Testing without one:** QEMU has a G5 machine (`qemu-system-ppc64 -M mac99`). Its own developers say that [it runs Linux, but isn't like the real one](https://lists.endsoftwarepatents.org/archive/html/qemu-ppc/2025-01/msg00315.html), and that its firmware describes the machine wrongly. So the processor, the compiler and most of the system can be built there. Disks, fans, sound and the real start can't. **Until somebody starts it on a real one, it is experimental,** and the page says so. People who have one can help: a report from `HwReport` is worth a lot.

**The order:**
1. The compiler makes programs for PowerPC 64, checked against x86-64 in an emulator, as for ARM64 and RISC-V
2. The shared source is right for both byte orders. *This can be tried without any Mac*
3. Kernel to a prompt in QEMU, then the desktop
4. A start from a CD with Open Firmware. Fans, then disks, USB, network, sound
5. Somebody with a real one

## What would make people want it

*Ideas from the talk, nothing decided.* The Atari ST had MIDI sockets built in, and musicians took it for that. CalicOS starts in seconds, and nothing runs in the background. Steve's thought: a small board inside a keyboard, with something that makes it "weirdly useful", such as MIDI. An old Mac in a beautiful case that starts straight into a music program would be the same idea. USB MIDI and sound without delay would be the first two steps, on the PC, where they can be tried.

## CalicOS in a keyboard: the showcase

Steve, 2 January 2027, 11:00 to 11:08: one unit that plugs into a television, retro in its way, takes little room, and has USB and pins to build on. "I don't want to build. I just want to buy something. So I guess the Raspberry Pi 4 and 5 would be the way to go. It would be nice to come up with something that was an official hardware release, that we could polish up and then showcase maybe." He has none yet.

- **Which:** the Raspberry Pi 500, a Pi 5 in a keyboard, or the Pi 400, a Pi 4 in one. CalicOS goes on a card, and the computer itself isn't changed. *From the talk, to be checked before he buys:* the Pi 400 may be the easier first one, because UEFI firmware for the Pi 4 is further along, and the Pi 5 has its own chip for USB, network and pins (RP1) that needs drivers
- **It rides on ARM64** (roadmap 25) and comes after it
- **What makes it special:** on in seconds, straight into something useful, such as music with USB MIDI, as above
- The picture on the TV without a cable is on the [dream list](../ROADMAP.md#dream-list). Battery: a USB-C power bank outside, because there is hardly room inside
- Not ours to call official: it is CalicOS *for* the Raspberry Pi, and its maker's name and logo follow their rules

## When

After the core, the GUI, ARM64 and RISC-V. ARM64 first, because it teaches how to separate the processor's part. *Suggested order after that:* G5, because it is 64-bit and Steve wants it, then PowerPC 32 or PC 32. **What costs nothing now:** new code says which byte order a disk or network format has, and doesn't assume it. Every target that is added has to be tested with each version, so one is finished before the next begins.
