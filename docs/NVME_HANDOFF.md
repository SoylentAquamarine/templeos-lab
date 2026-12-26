# NVMe project checkpoint for the next developer ? 25 December 2026, 20:32 Eastern

## Update 21:45: HP deployed (in-kernel NVMe), awaiting first real boot

- The kernel now mounts NVMe itself (tools/nvme-test/DskNVMe.HC through kernel_overlay.py). It is generic: it scans all PCI buses, handles 64-bit BARs, the doorbell stride and the CAP timeout, disables a controller the BIOS left enabled, and reads MBR FAT32/RedSea partitions into C if C is free, otherwise L. Verified in TempleStorage (IDE C plus NVMe L automatically) and in TempleHP (SATA boot disk, no IDE, 4 CPUs: C and D on NVMe, full boot).
- The image hp-v3.raw (sha256 388dbf3f…) also carries the current classic driver tree in C:/Home (Drivers incl. the new RTL8168, Net, Settings, Help, Desktop).
- HP: the 2 GB SanDisk Cruzer key holds the MBR, boot loader and C, verified with cmp (KEY-OK printed before the session dropped). Its PS/2 FreeMcBoot files are backed up on linuxbox at ~/Projects/templeos/backup-2GBUSB-PS2.tar. The script then wrote hp-v3 over the internal BC501 (Batocera erased, backup on the Movies drive) and powers off. That final write was not confirmed: the box dropped off the network right after the key step.
- To boot: F10 Legacy Support on, F9 → SanDisk U3, choose 1. The big Arch stick (sdb3) is the recovery and remote-access tool.

## Update 21:10: first HP boot result

On the HP with Legacy Support on: the TempleOS boot loader appeared, then after "Drive C" the screen flashed (the video mode switch worked), there was a beep, and the machine reset. Reproduced in the new disposable VM TempleHP: the same image on a SATA-only controller, 4 CPUs. The kernel reaches KMain, then DskChg(':') → Let2Drv → DrvChk throws `Drv` because no IDE boot drive C exists, and it enters the debugger ([screenshot](../tools/nvme-test/hp-vm-fault.png)). The HP resets instead of staying in the debugger; the cause of that reset is unknown. Multicore start-up is ruled out. Next: an NVMe driver inside the kernel, so C can be on NVMe at boot. Test it in TempleHP first, with SATA standing in for the USB stick (loader and kernel) and NVMe for C. TempleHP is powered off.

## Update 20:55: HP USB boot stick written (no HP disk writes)

The 231 GB USB stick (in the HP/Batocera box, `root@batocera` via linuxbox) is now an MBR disk:
- Sectors 0–4192964 are a block-for-block copy of TempleStorage's system.vdi: the TempleOS boot loader, C (sector 63) and D. The image is `hp-usb.raw`, sha256 831c188e…, also kept at `/userdata/hp-usb.raw` on the box.
- sda3 (4 GiB FAT32, label ARCH_202604) holds the Arch installer, restored and checksum-verified. It can boot in UEFI mode.

After a clean unmount, the only difference from the image is the added partition entry. Batocera auto-mounts the stick read-write, which changes the boot-sector dirty flag and FSInfo, so unmount it before removing. The Arch backup is in `/userdata/arch-usb-backup`. A 2 GB SanDisk Cruzer (sdb, label 2GBUSB) is free for scratch or a future boot key. It has not been written.

Expected on the HP: with Legacy Support on in F10 and the stick picked in F9, the loader menu, the kernel and 640x480 video should appear, and then C fails because the HP has no IDE. Next: kernel-level NVMe so C can live on the internal BC501. Then wipe it from the Arch partition, with Batocera's backup on the Movies drive. NVMe legacy boot is untested.

## Update 20:32: FAT32 on NVMe drive L verified on TempleStorage

[NvBlk.HC](../tools/nvme-test/NvBlk.HC) registers namespace 1 as drive L through the overlay's BDT_NVME dispatch. On the disposable scratch.vdi (UUID f0f6b6c7, 128 MiB, used only by TempleStorage), the following passed:
- reads, a bounds rejection, a FAT32 quick format and mount
- create, growth, copy, rename, subdirectory and delete
- DskChk with 0 errors
- a host-side check after a hard power-off
- a remount and compare after a cold boot, with DskChk again 0 errors

Details, limitations and screenshots st15–st19 are in [the test README](../tools/nvme-test/README.md). TempleOS 5.03 has no defragmentation tool. TempleStorage was left running at the prompt with L mounted. IDE boot is unchanged and NVMe boot is still deferred. Other VMs and the HP disk were not touched.

Next steps:
1. Decide whether to mount L at boot, for example from the clone's Once/startup file. Check the gate conditions first.
2. Add an unload/stop path.
3. Move the transport from tools/nvme-test into the packaged driver (drivers/NVMe.HC still holds an uncommitted BAR-report edit).
4. Review the overlay before any wider use.

## Update 20:13: clean IDE boot recovered

The patched kernel on TempleStorage now boots cleanly from IDE drive C. Cause: the earlier BootHDIns run recorded an empty CD/DVD port, so the kernel prompted for it at boot and faulted in FifoU8Ins (st13.png). Recovery steps: reset, choose boot loader option 2 (drive D has the stock kernel and still works), then confirm with ATARep that probe 1 is the ATA HD at 0x1F0 and probe 2 is the ATAPI DVD at 0x170. Then run the upstream VM-installer answer string through a User task, with no hand-typed prompts: `CTask *st=User;XTalk(st,"BootHDIns(67);\n\nB\n0x20000\nC\np1\nTp2\n\n\n\n");`. That gave Errs 0, Warns 0 and updated the partition boot record. Boot option 1 then reached the Adam prompt. DrvRep shows C and D as FAT32 on ATA 0x1F0 and T as ISO9660 on ATAPI 0x170 with the stpatch files (st14.png). Note that this build has no `Cls`: use `DocClear`. Next is step 3 below, the resident NVMe callback and L registration. Step 2 is done.

**Earlier pause (superseded): failed IDE test boot.** No ongoing build or test. The last screenshot showed TempleStorage in the TempleOS debugger with a general protection fault during CD/DVD port setup. The kernel compiled with zero errors and warnings. Successful boot and FAT32 access remain unverified.

## Resume here

1. Check the current state of TempleStorage on linuxbox and inspect its screenshot. Only this isolated VM is for kernel testing. Its system.vdi is a disposable IDE clone and scratch.vdi is a separate 128 MiB NVMe disk. Confirm both attachments by name before any writes. Leave TempleClassic, TempleDrivers, TempleNet, TempleOS and the physical HP disk alone.
2. Check the IDE configuration generated during BootHDIns on the clone. The installer listed hard disk 1 and secondary ATAPI DVD 2. The captured setup showed an empty DVD port response. Suspect mistimed keyboard input, cause unconfirmed. Recover via the alternate IDE partition if verified or use another disposable base copy. Repeat configuration one prompt at a time. Verify C and T and a clean IDE reboot before testing storage. Do not attempt NVMe boot.
3. Review tools/nvme-test/kernel_overlay.py. It generates four replacement kernel files from upstream and Stage.HC. Runtime files are under ~/Projects/templeos on linuxbox, including stpatch.iso. The experiment adds device type 6, dispatch via a callback in the unused RAM disk field and a FAT32 formatter branch. The resident callback and drive registration are still missing. Never format L until it is positively mapped to the disposable namespace. Check slot collisions, callback lifetime, bounds, DMA and failure cleanup.
4. Adapt the polled queue prototype to persistent block I/O. Read BAR0 for the actual VM. TempleStorage reported 0xF0408000 while TempleDrivers used 0xF0808000. Check multi-sector and out-of-range requests, timeout handling and flush. Register L, format and mount FAT32 on scratch only. Verify file creation, growth, copy, rename, delete, cold restart persistence, disk checking and defragmentation support. Record exact results and limitations.

## Evidence and limits

[Raw I/O test](../tools/nvme-test/README.md) on TempleDrivers passed Identify, 40 reads, one patterned write, flush, comparison and zero restoration at LBA 131072. BAR2 explains the I/O port, BAR0 is the controller register address. The packaged driver remains probe-only. The raw test is not a mounted filesystem. See [build](../tools/nvme-test/st10.png) and [failed boot](../tools/nvme-test/st13.png). No remote push. Review destination before publishing local history.

---

## Archived pre-test checkpoint ? superseded by the results above

# NVMe bring-up checkpoint

Updated 25 December 2026.

## Goal and scope

Continue toward mounting the disposable NVMe test disk in TempleOS with verified reads and writes.
Before treating it as bootable, verify the TempleOS disk tools that depend on the block layer,
including disk checking and defragmentation. USB work is out of scope. Do not write to the HP's
internal BC501 drive.

## Worktree

- Repository: `C:\ai\GitHub\templeos-lab`, local branch `main`.
- Current changes are local and uncommitted: `ROADMAP.md`, `drivers/NVME.md`, `drivers/NVMe.HC`,
  and new `boot/NVME_BOOT.md`.
- `NVMe.HC` still only registers an NVMe PCI probe. The latest local edit expands BAR/PCI-command
  reporting; it has not been successfully loaded and verified in TempleOS.
- The local `origin` points at public `templeos-lab`; `classic` points at the private
  `templeos-classic` repository. Do not push this incomplete work without reviewing the branch
  destination and test results.

## VM and host state

- Remote Arch host: SSH alias `linuxbox`; project files are under `/home/steve/Projects/templeos`.
- `TempleClassic` is the main Roku VM. It uses BIOS, boots from its original IDE disk, and has the
  disposable blank `nvme-test.vdi` attached to an NVMe controller. It is now powered off. The
  ACPI shutdown request did not complete within 24 seconds, so it was hard-powered off under the
  user's earlier authorization. Its next start will boot from IDE as before.
- `TempleDrivers` is powered off. A separate blank `nvme-dev.vdi` and the diagnostic data disc are
  attached to that test VM.
- `classic-boot.service` and `temple-view.service` are now stopped and inactive. The Roku feed is
  intentionally quiesced, and the boot watcher cannot restart TempleClassic.
- `TempleOS` and `TempleNet` were also running, but were not part of this NVMe session; leave them
  alone.

## Evidence collected

- VirtualBox 7.2.8 host PCI report for `TempleClassic` NVMe function `00:0e.0`:
  - MMIO range `f0808000-f080ffff`
  - I/O range `d240-d247`
  - MMIO range `f1000000-f17fffff`
  - PCI command `0003`; bus mastering reported off
- In the separate `TempleDrivers` VM, direct guest command
  `PCIReadU32(0,14,0,16);` returned `0xF0808000` for BAR0. A separate direct read at config offset
  `0x1C` returned `0xF1000000` for BAR3. These agree with the host-side ranges.
- Earlier `NVMe.HC` output mislabeled `0xD240` as BAR0. Reconcile that old output against raw PCI
  reads and the `HwBus` scan before any MMIO. Do not access the controller registers yet.
- No NVMe controller initialization, Identify, namespace I/O, filesystem mount, format, or disk
  writes have been completed. The test VDI contents remain untouched.
- A prior test command through the custom desktop Terminal produced an undefined-extern error.
  `TempleDrivers`' direct native prompt worked for simple PCI reads. Prefer that test VM for driver
  bring-up, then validate the packaged result on `TempleClassic`.

## Next steps

1. Quiesce `TempleClassic`: stop its boot watcher and Roku view service, request ACPI shutdown,
   verify poweroff, and hard-stop only if it does not respond.
2. Reconcile the raw guest BAR values with `HwBus.HC`; confirm controller register BAR type and
   address, memory decode, and DMA addressability before enabling MMIO or bus mastering.
3. Implement bounded controller reset and polled admin queues; Identify the controller and
   namespace without writing the test disk.
4. Implement read-only single-LBA I/O and compare data from the blank VDI.
5. Add write/flush/read-back tests on the disposable VDI only. Record exact LBAs, patterns,
   timeouts, and test results.
6. Integrate NVMe with TempleOS's block layer and drive mounting. Verify RedSea format/mount,
   file read/write, disk checking, and defragmentation before any NVMe boot work.
7. Only after the storage and filesystem path is reliable, return to the early boot chain. The
   VirtualBox BIOS cannot directly boot its NVMe controller; the initial VM path needs a BIOS
   bootstrap plus early kernel NVMe support.
