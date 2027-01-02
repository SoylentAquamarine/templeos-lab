# The safe swap: how an update takes the place of the old system

Step 2 of the [update manager](UPDATES.md). A design, 30 December 2026. Nothing is built yet. Steve chose the layout on 30 December: two folders on C.

## Why not renames

The first idea was to build the new system beside the old one and then rename four things. A review on 30 December threw it out. Checked in the source:

- CalicOS can't rename a folder. `Move` copies a file and deletes the old one (`Adam/ABlkDev/ADskA.HC`)
- The UEFI loader reads the kernel from its own partition, not from C (`Boot/UEFI/LdrFiles.HC`)
- The kernel loads the compiler from `/System`, and the compiler compiles everything else. With the folder missing, the code that would repair it can't run (`Kernel/KMain.HC`)
- BIOS start-up reads the kernel by block number, not by name (`Adam/Opt/Boot/BootHDIns.HC`)

So power lost between two renames leaves a computer that doesn't start.

## Two systems, side by side

There are always two places for a system, **A** and **B**. One is in use. An update fills the other, and then a small record says which one to start. Nothing is ever renamed or moved.

- A place holds everything that belongs together: kernel, compiler, `System`, and the start-up files that change with it
- The kernel shows the one it was started from as `/System`, so nothing else in CalicOS has to know
- Settings, `Home`, `Users`, `Logs` and programs stay where they are, on C
- D, the rescue copy, stays by itself

**One exception to "nothing is changed":** the old dictionary and word list, which had slurs in them (2 January
2027). The new system replaces them at start-up in the other system and on D: with its own small ones (`ACDOldGone`
in `ACInit.HC`). The version before works with the small ones too. It can go once no computer has the old files.

## The record

One disk block, kept twice, in two fixed places that no file uses. It has: a number that goes up, which system is in use, which one is being tried, how far the try is, and a checksum.

- To change it, only the **older** copy is written, then flushed and read back from the disk itself. The other copy stays good whatever happens
- To read it, take the good copy with the highest number. If neither is good: the rescue copy
- The UEFI loader, the BIOS start-up and the kernel all follow the same rules. The loader tells the kernel which system it chose

| The record says | The next start |
|---|---|
| A is in use | Starts A |
| A in use, try B | First writes "B was tried", checks that it is on the disk, then starts B |
| A in use, B was tried | B never reported in. Starts A |
| B is in use, A before it | Starts B. "Go back" chooses A |

B reports in after two minutes with a working desktop, a disk that can be written, and the network if it was there before. The watchdog runs until then. A computer without a watchdog needs its power button once if B hangs, and then starts A.

**Found on the way:** the loader says "watchdog armed" before it tries, even when there is none it can use. And `BootDesktopReady` also runs when the desktop failed, so it can't be the only sign that all is well.

## Testing

A tool records every block written during an update, then makes the disk as it would be if the power had gone after each one, and starts it. Each time it must start A or B, complete, with kernel, compiler and system of the same version. The same for power lost while going back, and for disks that lose what wasn't flushed.

## Order

1. [x] The power-cut test tool (`tools/tests/power_cut.py`, 30 December 2026)
2. [x] The record: its rules, with tests (30 December 2026)
3. [x] The kernel shows the chosen system as `/System` (30 December 2026, in QEMU, `tools/tests/SlotAliasT.HC`)
4. [x] UEFI loader: choose, mark the try, tell the kernel (30 December 2026, `tools/tests/efi_slot.py`)
5. [x] BIOS start-up: the same (30 December 2026, `tools/tests/bios_slot.py`)
6. [x] Reporting in and going back by itself (`tools/tests/slot_vm.py`), the network check, and the buttons **Update now** and **Go back** in Control Panel > Updates (30 December 2026, in QEMU, `tools/tests/update_vm.py`). UEFI only: with BIOS start-up the page says that updates don't work there yet
7. [ ] The installers make the new layout

## Where A and B go

**Decided by Steve, 30 December 2026: two folders on C.**

| | Two folders on C | Two partitions of their own |
|---|---|---|
| Power lost while filling B | A untouched in all 2,301 cuts tested (below) | Can't touch A |
| A disk or a CalicOS fault that ruins C's file table | Both are gone; D, the rescue copy, still starts | A may survive |
| HP and MacBook | No new install | A new install, which erases the disk |
| Space | About 40 MB each | About 1 GB each |

Partitions were suggested first, on 30 December, because a cut might ruin C's file table. Then it was measured, in QEMU with a SATA disk:

- *Saving, replacing and deleting files:* all 1,865 moments checked. No file damaged. Left behind: lost space, the two copies of the file table differing for a moment, twice a piece of a name
- *Copying the whole system folder:* 2,301 of 11,505 moments checked. Everything damaged was in the new copy, which an update that didn't finish throws away

After the repairs neither came back, also on a disk that loses writes it hadn't finished (2,746 moments). Not tested yet: NVMe and USB, and real hardware.

**Repaired on 30 December,** both found by this test: a new folder is listed before its contents are on the disk, and a growing folder can be linked to a cluster that isn't reserved yet. The second can hit any folder.

## The record in detail

`System/Boot/SlotRec.HC` works on two buffers. It does no I/O.
`tools/tests/slot_rec.py` implements the same rules for host tools.
Neither changes how machines boot yet.

### Where the copies live

Count 512-byte sectors from the start of C, starting at zero.
Use **16** (left, index 0) and **24** (right, index 1).
Their addresses differ by exactly 4096 bytes. Adding any partition
start leaves them one physical block apart on a 4096-byte device.

- `tools/build.sh` makes C with `mkfs.fat -F 32 -s 4 -R 32`.
  Leave the boot sector and FSInfo at 0 and 1 and their backups at 6 and 7 alone.
- The fresh NVMe and Mac paths in `Install/NvInstall.HC` and
  `Install/MacInstall.HC` call `Fmt`. For FAT32, `Kernel/BlkDev/DskFmt.HC`
  delegates to `FAT32Fmt` in `FileSysFAT.HC`. Even a quick format clears
  all 32 reserved sectors, writes 0 and 1 and starts the FAT at 32.
  The Mac's GPT is outside C. The NVMe block copy path preserves the source layout.
- `NvIBootRec` and `BootHDIns.HC` patch sector 0. The BIOS menu uses
  the MBR and a stage two file (`BootMHDIns.HC`). Neither needs 16 or 24.

Check the volume geometry and metadata locations before using these offsets.
They are specific to these layouts. Read the FAT32 serial at byte 67 of
the volume boot sector. A foreign serial invalidates a copy. Clones and
volumes with coincident serials cannot be distinguished this way.

### Format 1

All integers are unsigned little endian. Offsets are bytes from the start of each copy.

| Offset | Bytes | Meaning |
|---:|---:|---|
| 0 | 4 | ASCII `SLOT` |
| 4 | 4 | Version 1 |
| 8 | 8 | Sequence, starting at 1 |
| 16 | 4 | Volume serial |
| 20 | 1 | Active folder, A = 1 or B = 2 |
| 21 | 1 | Trial folder, 0 for none |
| 22 | 1 | Settled = 0, wanted = 1, started = 2 |
| 23 | 1 | Zero |
| 24 | 4 | Attempt number, initially zero |
| 28 | 16 | A build ID |
| 44 | 16 | B build ID |
| 60 | 448 | All zero |
| 508 | 4 | CRC-32 of bytes 0 through 507, as in zlib |

CRC uses reflected polynomial `0xEDB88320`, initial value and final XOR
`0xFFFFFFFF`. Build IDs are opaque. All zero means unavailable. The active
ID is required. Settled has no trial. Both trial states require the other
folder, its ID and a nonzero attempt number. `SlotCheck` checks these rules,
the header, serial, padding and checksum.

### Reading and changing it

Pass both sectors in order and the volume serial. Never substitute zeroes for
a read error. (The loader's exception: see "One copy can't be read".) `SlotChoose` takes the valid copy with the highest sequence.
Identical copies select left. Equal sequences with different valid contents
mean damage. With no valid copy, one or two entirely zero sectors
mean legacy A: no update was ever begun. Anything else means damage and requires rescue. `SlotOverwrite` returns
the opposite index, left for legacy, or SR_DAMAGED to prohibit a write.

Serialize changes. Call `SlotNext(l,r,serial,action,slot,build,out)` with a
separate 512-byte output buffer. Only INIT and WANT take a slot and pointer
to a 16-byte ID. Pass zero for both otherwise. On a zero return discard the
output. On success write just the indicated sector, flush and read it back
from the device. Verify the exact bytes and selection before proceeding.
Re-read both after an uncertain result.

| Action | When allowed | Result |
|---|---|---|
| INIT | Legacy, verified A | Settled A, sequence 1 |
| CANCEL | Wanted | Settle on the active folder, clear the ID of the one that waited |
| DROP | Settled with a previous build | Clear the inactive ID before changing that folder |
| WANT | Settled, inactive ID clear, new folder complete and flushed | Record its ID, increment attempt and request one try |
| START | Wanted | Consume the try, keep the active folder |
| SUCCESS | Started, trial reported healthy | Settle on the trial, retain the previous ID |
| FAIL | Started, trial failed or machine restarted without success | Settle on the active folder, clear the failed ID |
| BACK | Settled with both IDs present | Switch to the other known system, retain both IDs |

Each change after INIT increments the sequence. Neither counter wraps.
At maximum sequence all changes stop. WANT requires space for three
increments and an unused attempt number. Existing settled systems can
still boot. A caller must match a health report to the current started
attempt, folder and build before allowing SUCCESS.

`SlotBoot` returns zero for rescue, A for legacy or the active folder for
settled and started. Wanted returns the trial folder ORed with SR_MARK (4).
Only that boot may enter the trial, and only after START is durable and
verified. On failure to verify, do not launch the trial. On reboot after
START, use the old active system and record FAIL. A cut during FAIL leaves
either started or settled, both of which boot the old system.

### Limits of the power-cut model

A torn first write leaves an invalid sector beside a blank one. The second
copy is only ever written after a good first one, so this can't be anything
else: A starts, and INIT can be done again.
Once initialized, each write leaves a valid selected copy untouched.
The tests try all 513 prefix lengths of each replacement, including a
completely lost write. They assume independent sectors, reliable flushes
and no checksum collision. Later corruption of a durable START can expose
an older WANT. Two copies with newest-good selection cannot guarantee
at-most-once boot under that additional fault.

## How the loader finds everything

**To change** (Steve, 31 December 2026): both go into one folder, `C:/System/SystemA` and `C:/System/SystemB`. Note 29 in [the notes](progress/NOTES.md). Until then:

A is `C:/System` and B is `C:/SystemB`. While B runs, the name `System` in C's root folder means `SystemB`, for every path, `Cd` and `#include`. `SystemA` always means the real folder `System`. A list of C's root folder shows the names as they are on the disk.

**The kernels** are on the loader's own volume: `Kernel.BIN.C` for A, `KernelB.BIN.C` for B. The loader reads them there already.

**The record** is on C, which on most disks is another partition than the loader's. The loader must never take the C of another disk:

1. Take the device path of the volume the loader was started from
2. Without its last part, the partition, it names the whole disk. Ask the firmware for exactly that disk
3. Read its first block. A normal partition table: C is the first partition. A GPT disk (the MacBook, SATA installs): C is the loader's own volume
4. C must be FAT32 with 32 reserved sectors. If not, or if neither copy of the record can be read: no record, start A as today

**One copy can't be read.** The loader uses the other one, but that may be the older one. Its active system is whole in any case: an update never touches the active system, and a system is only given up in a later step. So the loader starts that one, and does nothing else: no try (it may have failed already), no falling back to the other system (it may be half overwritten), no writing. The updater refuses to work until both copies can be read.

**No picture from the firmware.** B can't start then. A starts only if it is the active system, or the known other one of a settled record. While A is being tried, or waits for its try, the loader stops with a message.

**A try that can't begin** (its kernel is missing, or the loader can't write the record) stays "wanted" at every start. Control Panel > Updates then offers to cancel it (CANCEL).

### Both copies damaged: an open question

Today the loader starts A. That is right for most computers, but wrong if B was in use and an update had begun to overwrite A. Then A's kernel may start with half of its files. A safer rule needs a second sign, outside the record, that tells which system is whole. Not built and not decided:

1. Tell a computer without any update from a damaged record. That works already: `SlotChoose` answers legacy only if one copy is still empty. Computers without a record must go on starting A
2. The updater deletes the kernel of the system it is about to overwrite, on the loader's volume and on C, right after DROP and before the first other change. It writes the new one last, after all files were read back. Then a kernel that is there means a whole system
3. With a damaged record the loader starts the only system that has a kernel. If both have one, both are whole, and it asks at the keyboard, with A after a waiting time. If none has one, it stops with a message
4. That start is without a try and without writing. A repair of the record (a new INIT for the system that runs) needs an action of its own, and a question to the person
5. The BIOS start needs the same rule, but it finds kernels by block number. There the block with the kernel's place (C+8, C+9) would have to be emptied in step 2

**If the record can't be written** (write protection, an error, not the same when read back), the new system isn't tried, and A starts.

**Computers with the old layout** have no record. Nothing changes for them until the first update.

## BIOS startup and kernel locations

The MBR reads the contiguous `0000Boot/BootMHD2.BIN.C` using its installed
sector count. The menu takes C from entries 1 and 2 on the original BIOS
drive. Entry 3 loads D directly and skips **all** slot I/O, including FAIL.
On a standard BIOS start the FAT32 sector is at physical 0x7c00. The menu
checks the BPB and installed volume size, then reads C+16 and C+24. Both
legacy and damage use the unmodified A boot code. Equal valid sequences
must match byte for byte. START and FAIL write only the opposite sector,
then compare both reads with the expected pair. Only verified START passes
the trial bit. BIOS EDD offers no portable cache flush. Readback cannot
guarantee survival of a power loss with volatile write caching.

The menu puts the digit plus 8 for B and 16 for a trial in byte 0x41 of
the boot sector in RAM. BootHD passes it in BL. KStart16 separates those
bits before publishing the menu choice to kernel code. DVD block numbers
are untouched. UEFI still uses its own handoff.

| Physical bytes | Use |
|---|---|
| 0x500–0x5ff | Unused by this chain |
| 0x600–0x7ff, 0x800–0x9ff | Relocated MBR and downward stack, also used by the menu |
| 0x1000–0x1bff | Relocated menu, six-sector ceiling. Only the file rounded up to sectors is read |
| 0x2000–0x21ff, 0x2200–0x23ff | BootHD and its stack after the menu exits |
| 0x3000–0x39ff | Left, right, proposed record, readback, extent. KStart16 later reuses 0x3000–0x31ff for its stack |
| 0x7c00 onward | Menu, then partition boot sector, then kernel. Mapped kernels must end by 0x95000 exclusive |

### Before enabling updates on a BIOS disk

Use a matching BootHD, menu and MBR. BootMHDIns records BootHD's count
and LBA field offsets and C's size in the menu. NvIStage2 adjusts the size
and menu addresses on a fresh layout. A fresh installation needs no maps.
The .C suffix requests contiguous allocation. Verify actual FAT chains,
including the menu, before enabling updates. Never defragment these files.
An older BIOS menu ignores the records, so upgrade it separately first.

Reserve **C+8 for A and C+9 for B** on this FAT32 layout. Each is a
separate 512-byte sector. Integers are little endian.

| Byte | Size | Meaning |
|---|---|---|
| 0 | 8 | First sector relative to C, high word of 32 bits zero |
| 8 | 2 | File length rounded up in sectors, zero means absent |
| 10 | 1 | Slot number, 1 or 2 |
| 11 | 1 | Zero |
| 12 | 4 | FAT32 serial |
| 16 | 16 | Same build ID as the slot record |
| 32 | 476 | Zero |
| 508 | 4 | Same CRC-32 as the slot record over the first 508 bytes |

The menu checks identity, CRC, count and data-area bounds and patches
only the RAM copy of BootHD. A missing trial extent leaves WANT pending.
A missing active B falls back to A only from a settled record that knows A,
else the menu stops with a message. A missing active A falls back to a
settled, known B; without one the original boot-sector extent is the last
fallback. Keep that original run allocated
and intact permanently, even after moving A. A fallback to the original
kernel after later corruption may require rescue if the A folder has changed.
BootHD reads the kernel after selection. A later I/O error can halt this
boot, leaving START for rollback on the next one.

### Updater order

1. Verify the layout, reserved sectors and independently writable sectors.
   In particular 8 and 9 may share a physical block on 512e disks. If a
   torn write can damage adjacent sectors, do not enable this protocol.
   Keep the original boot-sector kernel pinned, for example by retaining
   its allocation under a separate permanent file from provisioning.
   Write, flush and verify the initial A map before INIT.
2. Serialize with verdicts and other updates. Require a settled record.
   DROP any previous inactive ID and verify the change before reusing
   that slot. Never change an active map, file or allocation.
3. Finish the inactive folder and contiguous kernel on C and the matching
   EFI kernel wherever required. Flush and verify contents, size, chain
   and ownership of every sector. Keep the menu, MBR and VBR untouched.
4. Write only the inactive map with the new build ID. Flush, reread and
   compare the full sector. Verify the run against the file again. On
   uncertainty stop and reread the records before resuming.
5. Publish WANT last using the usual older-copy write and verification.
   A cut before publication leaves the active extent unchanged. A cut
   during publication can expose only a complete, verified trial or the
   previous decision under the record's power-cut assumptions.

Run `python3 -B tools/tests/bios_slot.py build/calicos-REV.raw` on a new
build. It extracts the installed boot code into sparse test disks, runs
SeaBIOS with overlays and compares the complete result with the expected
disk for each case. The fake kernels stop at entry, before KStart16.

### Where BIOS start-up differs from the UEFI loader

It follows the record as the UEFI loader does: with one copy unreadable the other one's active system, with no
try and no write; where the active system has no usable map, the other one only from a settled record that knows
it. Where B can't start and A isn't such a one, the menu says so and stops; 3 (safe mode) still starts. It finds
kernels by their maps, not as files, and where A is active and neither map will do it starts the boot sector's
own kernel.

Nothing writes records or maps on a computer that starts by BIOS today (the updater refuses). A computer that has
CalicOS already gets a new start-up menu only by a new installation.
