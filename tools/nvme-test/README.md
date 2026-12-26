# NVMe raw I/O test — TempleDrivers only

25 December 2026. Standalone HolyC bring-up experiment. No changes to kernel dispatch or boot. Supersedes the probe-only test status for this experiment. The packaged driver remains a PCI probe.

## Verified sequence

- Check.HC was packaged with drivers/HwBus.HC and drivers/NVMe.HC. See nv3.png. At 00:0e.0 the cached scan and two fresh reads agreed on all six BARs. BAR0 is 0xF0808000 (32 KiB MMIO), BAR2 is 0xD241 (port 0xD240), BAR3 is 0xF1000000. This resolves which address to use. The original mislabel's cause is unknown.
- cap1.png shows uncached 32-bit reads of CAP low/high, VS, CC and CSTS. VS 0x10200, controller disabled. VirtualBox PCI command 3 before testing.
- Io.HC was the only source on io02.ISO, SHA256 e1066c2b8e527526fa8b218db551771e339af9100210216ca143b1d033eb1c75 verified on both hosts. iowrite.png records the guest result. VirtualBox confirmed PCI command 3 and bus mastering off after teardown.

## Reproduction constraints

Use only a fresh, unmounted disposable 128 MiB nvme-dev.vdi on TempleDrivers with 1 GiB RAM. Verify the attached path and UUID with VBoxManage before testing. The guest cannot distinguish a different VDI with identical geometry. Never run against the system disk, a mounted namespace, physical hardware or another VM. Even the read test takes ownership of the controller. Do not interrupt while DMA is enabled.

Build a RedSea data disc using tools/redsea_iso.py build io02.ISO SOURCE_DIR with only Io.HC inside SOURCE_DIR. Attach to the IDE DVD slot. At a fresh native prompt run DskChg('T'); after replacing a disc, then #include "T:/Io" on its own line. The default call only reads storage. Check for compiler errors. The old probe's ternary display expressions failed to compile. The numeric display compiled after refreshing T.

Only after host verification, NtRun(TRUE); opts into the destructive test. Both runs created polled 16-entry queues, identified VBOX-NVME-VER12 and namespace 1 with 262144 512-byte blocks, and checked 40 zero-filled samples across the disk. Each command has a five-second timeout. Controller readiness has a six-second timeout. The write test first checked all 512 bytes at LBA 131072 were zero, wrote (73*i+19) modulo 256, flushed, read back and compared every byte, then wrote zeros, flushed and verified again. A failure may leave the pattern behind. Discard the test image if interrupted.

## Drive L on TempleStorage (NvBlk.HC), 25 December 2026

Requires the kernel_overlay.py kernel on TempleStorage's IDE clone. Load it once per boot, after checking the attachment on the host:

`DskChg(84);Adam("#include \"T:/NvBlk\";");`

It refuses to register unless exactly one VirtualBox NVMe controller is present, BAR0 is 32-bit memory, namespace 1 is exactly 262144 × 512 bytes, and L is free. The BAR is read from PCI config (0xF0408000 here). I/O is polled with one outstanding command, 8-block chunks through a bounce page inside the DMA area, and a flush after every write call. The first error stops all further I/O on L. FAT32Init is not public, so it is called through `&FAT32Init`. Adam's output is hidden until `WinToTop(adam_task);`.

Verified:
- BlkRead of 32 head and 20 tail blocks returned zeros. A request past the end threw `Drv`.
- Fmt(76,TRUE,FALSE,FSt_FAT32) succeeded and DrvRep shows L as FAT32 (st15.png).
- Create, growth to 614400 bytes, copy, rename, subdirectory, cross-directory copy and delete all passed, with MemCmp 0 (st16.png).
- DskChk on L found 0 errors (st17.png).
- After a hard power-off, a host-side parse of a raw clone found both FAT copies identical, two files of 1200 contiguous clusters each matching the pattern, and Sub/B.TXT = "hello NVMe".
- After a cold boot, L remounted automatically as FAT32 (st18.png), the files compared 0 and DskChk reported 0 errors (st19.png).

Limitations:
- TempleOS 5.03 has no defragmentation tool, so none was tested.
- Linux fsck.fat rejects both L and the stock ATA C drive: TempleOS's FAT32 formatter leaves FAT[0]=0 and writes no backup boot sector.
- L is not mounted at boot and the driver must be loaded manually.
- There is no hot-unplug path or unload path.
- Loading the driver twice leaks its old code.
- The letter L comes from the ATA range of letters and relies on the overlay exception.
- Type HolyC lines in short pieces: VirtualBox drops keystrokes from long strings.

## Remaining work

This test assumes fixed BDF, BAR, queue sizes, page size and doorbell stride. No persistent volume or driver registration yet. Next separate queue lifecycle and block operations from the test, validate bounds and failure recovery, then connect to TempleOS block dispatch. Test persistence across restart, FAT32 format and mount, file operations, disk checking and defragmentation on disposable media. Keep IDE boot unchanged.
