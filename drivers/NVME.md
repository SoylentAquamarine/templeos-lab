# NVMe support: bring-up log and plan

Updated 25 December 2026.

## Goal

Support the EliteDesk 705 G4 DM's SK hynix BC501 NVMe drive, while building a reusable
standard NVMe driver. TempleOS's existing IDE path must remain available during bring-up.
The active TempleClassic VM is the test target; its original TempleOS disk remains on IDE.

## Current VM setup

- VirtualBox 7.2.8, `TempleClassic`, BIOS firmware, one CPU, 1 GiB RAM.
- A separate 128 MiB blank VDI, `vm/TempleClassic/nvme-test.vdi`, is attached as port 0
  on a new VirtualBox NVMe controller.
- The existing IDE boot disk and DVD remain attached. The NVMe controller is not bootable.
- This exercises controller discovery and later block I/O, not the HP's actual BC501 behavior.
- The VM was power-cycled to add the controller. Its current guest still runs the prior image;
  the new detector must be built and installed before TempleOS can claim the NVMe device.

## Stage 0: PCI detection only — verified in the VM

`NVMe.HC` registers for PCI class `01:08` and accepts programming interface `02` (NVMe I/O
controller). It reports the raw BAR0/BAR1 configuration values. It does not enable PCI memory
decoding or bus mastering, map MMIO, enable the controller, allocate DMA memory, or touch disk
contents. This is intentionally a read-only probe. The Hardware window labels it `probe only`.

On 25 December 2026, the rebuilt image was loaded into TempleClassic and `HwRep;` showed:

```text
00:0E.0 80EE:4E56 Disk ... NVMe (probe only)
NVMe PCI BAR0 0000D240 BAR1 00000000; probe only
```

This confirms VirtualBox's device is enumerated and class-matched. It does **not** confirm that
MMIO access or namespace reads/writes work. The existing IDE boot disk still boots normally.

## Stages toward support

1. **Confirm PCI detection** in TempleClassic with the blank NVMe disk attached. Record the PCI
   address, vendor/device IDs, class, and raw BAR values. Verify the original IDE boot still works.
2. **Review the memory/DMA contract.** Confirm physical addressability, alignment, cache behavior,
   and TempleOS allocator limits before any queue is given to hardware. Validate BAR type, size,
   and range before mapping it.
3. **Controller bring-up.** Add bounded waits and a polled admin queue; disable/reset the controller,
   negotiate supported queue entry sizes, create admin queues, then issue Identify Controller and
   Identify Namespace. Report model, namespace count, logical block size, and capacity.
4. **Read-only block I/O.** Add a polled I/O queue and read selected LBAs from the disposable VM
   disk. Compare known patterns and exercise timeout/error paths. Keep writes disabled initially.
5. **Write tests.** Only on a disposable image, test bounded writes, flush, read-back, reset, and
   repeated errors. Add guardrails against writing to the system disk by default.
6. **System integration.** Design how NVMe namespaces become TempleOS `Drv` objects and how the
   existing file system discovers partitions. Separately design boot: TempleOS currently boots via
   legacy BIOS and has no NVMe BIOS service. A driver loaded after boot does not automatically make
   NVMe a boot disk.
7. **HP validation.** First boot from a known-good legacy-compatible medium. Detect the BC501 and
   read Identify data only. Do not write to the HP disk until the backup is independently verified
   and the user explicitly chooses an install target.

## Current status / limits

- Stage 0 source compiles and is verified in TempleClassic. The driver is detection-only.
- No NVMe data path, filesystem integration, installer, or NVMe boot support exists yet.
- Real HP testing remains necessary because VirtualBox cannot reproduce all BC501 behavior.
- Network and audio hardware on the EliteDesk are separate driver projects.
