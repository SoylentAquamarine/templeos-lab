# Live ISO and deployment strategy

## Target
Distribute CalicOS as a bootable hybrid ISO supporting live USB and optical media, with BIOS and UEFI boot on supported x86-64 hardware. The live environment is the operating system itself, not a separate installer. Preserve its usefulness for development, diagnostics, recovery and demonstrations.

## Deployment model
- Boot directly into the working live system.
- Offer a native Calico C transfer-to-disk utility from within that environment.
- Detect supported storage devices, show capacity and existing partitions, and require explicit destination selection and confirmation before destructive changes.
- Support a dedicated-disk installation first; defer dual-boot and complex partition resizing.
- Transfer the same tested OS files to the target filesystem, configure the appropriate bootloader and boot metadata, and verify copied files.
- Preserve optional modules as selectable components without requiring a separate installer distribution.
- Reboot and verify independent operation from the internal disk with the live media removed.

## Build and testing
Reuse the existing live USB build and boot paths. Produce a reproducible hybrid ISO with version metadata and checksum; verify USB and optical boot separately. Test BIOS/UEFI, NVMe and supported USB/storage hardware in VMs and on physical machines. Test interrupted transfers, insufficient capacity, incorrect destination selection and recovery. Never silently overwrite existing disks.

## Principles
One live image, one operating system, minimal deployment logic. Avoid maintaining a second installer OS or a separate package-based installation pipeline. Keep the live image independently useful and retain native Calico C deployment tooling. Study Puppy Linux's frugal deployment model as a reference, without requiring its filesystem layout or Linux dependencies.

Status: design target; implementation and hybrid ISO validation remain pending.

## Loading everything into memory

Steve, 31 December 2026. The live system can copy itself into memory at the start and run from there: no hard disk needed, and one that is there isn't touched. It looks at the memory, suggests what to load and how large the RAM disk should be, and the person can change both before the start goes on. The steps are under [File systems](../docs/ROADMAP-BACKGROUND.md#file-systems) in the roadmap.

## Rescue mode

Steve, 1 January 2027: rescue belongs on the live USB stick, not in the safe mode of an installed system. Safe mode on the disk stays as it is: one processor, plain drivers, but still with the log and the person's own start files.

A choice in the stick's start menu, for an installed CalicOS that doesn't start any more. What it needs:

- Start from the stick alone: no log, settings or start files are taken from the installed drive, and nothing is written to it without a question
- Show the installed drive's log of the last starts, and what is wrong in plain words
- Switch back to the other system version, move the person's start files out of the way, check the drive, copy files to another disk

Not started.

## Writing sticks without asking

Steve, 2 January 2027, on the questions in the roadmap. The size, the name and that it is a USB stick are still checked each time before writing. Steve's own laptop (the ASUS) is no development machine.

- **USB sticks: may Claude Code write a stick that is plugged in for CalicOS, without asking each time?** *Suggestion:* yes, if it is the stick you named, and after checking its name and size. **Answer:** "Just for the development machines, absolutely. Any thumbsticks I put into the development machines, it can go ahead and use at will." *He was told that this means thumb sticks, not external hard disks, and that what is on them gets erased.*
