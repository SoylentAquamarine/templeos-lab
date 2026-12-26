# Changelog

## 2026-12-25 — NVMe storage on VirtualBox

### Verified in TempleOS

- Compared all six PCI BARs from the hardware scan with two live configuration reads. The controller registers use BAR0. The earlier port value came from BAR2. Read controller capabilities through the uncached alias.
- Added a standalone HolyC test for polled NVMe queues. Identified one 128 MiB namespace with 512-byte logical blocks. Verified 40 reads including both boundaries. Wrote a pattern to one zero sector on the disposable disk, flushed, compared every byte, restored zeros and verified the restoration.
- Replaced unsupported conditional expressions in the PCI report with numeric decode and bus-master flags. Refreshed the CD after swapping diagnostic images.

See [test procedure and screenshots](tools/nvme-test/README.md). The standalone experiment is separate from the packaged detection driver.

### In progress

- Prepared an isolated storage VM with a cloned IDE system disk and a fresh NVMe test disk. The controller BAR differs between VMs. Use the actual configuration for each run.
- Stock block dispatch has no NVMe case. Stock Fmt selects FAT32 only for ATA. Kernel integration, filesystem mounting, persistence and disk utilities require separate verification. NVMe boot remains out of scope.

### Kernel integration checkpoint

- Added an experimental block dispatch and FAT32 format path for a disposable clone. The kernel compiled without warnings or errors. IDE reboot stopped in the debugger during ATAPI setup. No FAT32 mount or file test has passed yet.
- Added the [developer checkpoint](docs/NVME_HANDOFF.md), build and fault screenshots, and a separate reusable reset guide. Model selection now comes first.
- Recovered the IDE boot on TempleStorage. The fault came from an empty CD/DVD port answer at install time. Booted stock drive D, reinstalled C with the upstream VM-installer answers through XTalk (probe 1 HD, probe 2 DVD) with 0 errors and 0 warnings. The patched kernel now boots from C, and C, D and T mount correctly ([screenshot](tools/nvme-test/st14.png)).
- Connected NVMe to the block layer as drive L ([NvBlk.HC](tools/nvme-test/NvBlk.HC)). On the disposable scratch disk, a FAT32 format and mount passed, along with create, growth, copy, rename, subdirectory and delete, and DskChk with 0 errors. The data persisted across a hard power-off (verified from the host) and a cold boot (remounted and compared in the guest). TempleOS 5.03 has no defragmentation tool. Linux fsck.fat rejects TempleOS-formatted FAT32 volumes, ATA ones included. NVMe boot is still deferred.
- Wrote a legacy-BIOS TempleOS boot stick for the HP EliteDesk: the TempleStorage image's boot loader, C and D, plus the Arch installer restored on a third partition. It was verified against the image. The HP's internal drive was not touched. This is a boot test only: TempleOS cannot read the HP's disks after start-up until the kernel can read NVMe during boot.
