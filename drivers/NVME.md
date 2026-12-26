**Historical bring-up log.** See [current storage results and next task](../docs/NVME_HANDOFF.md). Raw I/O passed on a disposable VM. FAT32 integration is incomplete. Boot work is deferred.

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
- The VM was power-cycled to add the controller. Its current display is back at the desktop.
  The first in-guest probe previously claimed the emulated controller; a newer expanded BAR
  report has not yet completed a valid in-guest run.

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

Before any MMIO access, the PCI report must be reconciled. VirtualBox's host-side `debugvm info pci`
currently lists the NVMe function at `00:0e.0`, with MMIO ranges `f0808000-f080ffff` and
`f1000000-f17fffff`, plus an I/O range `d240-d247`. The earlier guest note called `d240` BAR0.
The expanded guest report now prints all six raw BARs and the PCI command word, but a live run
failed in the desktop Terminal before producing valid readings. Treat the guest BAR mapping as
unverified; do not enable memory decoding, bus mastering, or touch controller registers yet.

## Work order toward booting from NVMe

1. **Validate the controller register window.** Run the expanded guest report, reconcile all six
   raw BARs with VirtualBox's host view, and check BAR type, size, address, and decode state before
   the first MMIO access.
2. **Map the early boot chain.** See [NVME_BOOT.md](../boot/NVME_BOOT.md). The existing HolyC driver
   is loaded too late to supply TempleOS's boot disk.
3. **Initialize the controller safely.** Use bounded waits and polled admin queues; reset it,
   negotiate queue entry sizes, and issue Identify Controller/Namespace. Report model, capacity,
   logical block size, and supported transfer limits.
4. **Read-only block I/O.** Read selected LBAs from the disposable VM disk and compare known
   patterns. Exercise timeout/error paths; keep writes disabled.
5. **Early boot and kernel integration.** Load the kernel from NVMe through a small legacy boot
   stage, and make the kernel's block layer discover NVMe before it selects the system drive.
6. **Write tests.** Only on the disposable VDI, test bounded writes, flush, read-back, reset, and
   repeated errors. Add guardrails against writing to the system disk by default.
7. **HP validation.** Read Identify data from the BC501 first. Do not write to the HP disk until
   the backup is independently verified and the user explicitly chooses an install target.

## Current status / limits

- Stage 0 source compiles and is verified in TempleClassic. The driver is detection-only.
- No NVMe data path, filesystem integration, installer, or NVMe boot support exists yet.
- Real HP testing remains necessary because VirtualBox cannot reproduce all BC501 behavior.
- Network and audio hardware on the EliteDesk are separate driver projects.
