# The root of C: how it changes over

Plan for notes 26, 29, 30 and 32, written by Claude Code on 31 December 2026. **Not built yet.** The layout itself is in [ROADMAP.md](../docs/ROADMAP-BACKGROUND.md#the-layout), and how two systems take turns in [UPDATE-SWAP.md](UPDATE-SWAP.md).

**The aim.** The root holds `Boot`, `EFI`, `System`, `etc`, `Programs`, `Games`, `Tools`, `Backups` and `Users`. Kernel files, start-up notes and backups no longer come and go there.

**The danger.** The loader finds the kernels by name in the root. It is one file for both systems. If a new loader fails, neither system starts, and the computer needs a stick. So the loader changes first, on its own, while everything still lies in the old places.

## In three versions

**1. Everything understands both places. Nothing moves.**
- The loader looks for each file in `\Boot` first, then in the root: `Kernel.BIN.C`, `KernelB.BIN.C`, `KernelNew.BIN.C`, `TRYNEW`, `VIDEO.TXT`, `VIDEONEW.TXT`. It writes `TOSLOAD.TXT` to `\Boot` if that folder is there
- It tells the system which place it used. The system then uses the same place: `DskUsb.HC` (which disk is mine), `Update.HC`, `DispWin.HC`, the installers
- `C:/System` means the running one, whether the folders are `System` and `SystemB`, or `System/SystemA` and `System/SystemB`. `System/Library` on a Mac is never redirected
- The new loader goes on the disk beside the old one. The old one stays as `BOOTX64.OLD`

**2. New computers get the new layout.** The build and the installers make it. The installers copy from CalicOS's own list, so nothing from Windows comes along (note 30). `0000Boot` becomes `Boot`, and on a computer with a BIOS start that start is installed again.

**3. The HP and the MacBook change over.** One step a version, each checked before the next:
1. Make `Boot`. Copy the kernel of the system that is *not* running into it. Start that one, once, from there
2. It ran for two minutes: copy the other kernel too. Both start from `Boot` now
3. Move the system that isn't running to its new place. Start it, once
4. Then the other one
5. The old kernels leave the root last, when both systems have started from the new place. Spare copies made by hand stay until Steve says which may go

`C:/Backup-28Dec` and `C:/Backup-30Dec` move into `C:/Backups`: a rename, compared before and after.

## What has to pass in QEMU first

- Old layout with the new loader, new layout with the new loader, and every step between
- With UEFI and with BIOS, and a Mac's layout with `mach_kernel` and `System/Library`
- A failed first start at each step: the other system comes up
- The power cut at each step, at a point chosen at random, many times: something always starts
- A damaged or missing `Boot`: the root is still used

## What needs Steve

- The new loader on the HP and on the MacBook. If it fails there, only the stick helps, so a stick with CalicOS lies ready
- Which spare kernels may go. On the HP: `KernelOld.BIN.C`, `KernelPrev.BIN.C` and `KernelNew.BIN.old`, all from 27 and 28 December

## What is hidden in the root

Steve, 2 January 2027, on the questions in the roadmap.

- **Which things in the root of C are hidden?** *Suggestion:* `Boot`, `EFI`, the kernel files, `mach_kernel` and `RecycleBin`. Not `System`: that people can read it is the point of CalicOS. **Answer:** As suggested. "Let's make it clean and tidy and as close to the original intention as we can."
