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

## Remaining work

This test assumes fixed BDF, BAR, queue sizes, page size and doorbell stride. No persistent volume or driver registration yet. Next separate queue lifecycle and block operations from the test, validate bounds and failure recovery, then connect to TempleOS block dispatch. Test persistence across restart, FAT32 format and mount, file operations, disk checking and defragmentation on disposable media. Keep IDE boot unchanged.
