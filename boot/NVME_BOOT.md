# Booting TempleOS from NVMe

Updated 25 December 2026.

## Goal

Boot the current TempleOS build with its system disk on NVMe. The HP target uses legacy BIOS
support and an SK hynix BC501 NVMe drive. The VirtualBox test uses BIOS firmware and a blank NVMe VDI.

## Existing TempleOS path

TempleOS starts in 16-bit real mode. Its current hard-disk loader reads `Kernel.BIN.C` through BIOS
INT 13h extensions, then jumps into `Kernel/KStart16.HC`. The kernel switches to 32-bit and 64-bit
modes. `KMain` initializes built-in block devices and chooses/mounts the boot drive before it loads
the compiler and starts Adam. Our current `NVMe.HC` is loaded from Adam, after that early disk setup.
So PCI detection in a normal driver cannot make NVMe the boot disk.

## Boot target

Keep the existing TempleOS BIOS entry point. A small early boot stage must initialize the NVMe
controller itself, read the kernel image from the NVMe namespace, and pass TempleOS the expected
boot source and block metadata. The kernel must then initialize an NVMe block device before its
initial drive selection. The standard TempleOS file system and installer can be integrated after
the first kernel-from-NVMe boot works.

VirtualBox 7.2 documents that NVMe boot is available only with EFI because its BIOS has no NVMe
driver. TempleOS does not have an EFI loader. Therefore the VM cannot test direct firmware boot from
NVMe. It can test a legacy BIOS bootstrap that starts from the existing IDE boot device and then
loads the kernel from the attached NVMe VDI. This is the first boot milestone; a later hardware test
must check whether the HP firmware can start the chosen bootstrap medium in legacy mode.

## Safe milestones

1. Read PCI command, BAR type, all BAR values, and controller capabilities. Refuse MMIO if the BAR
   is not valid and memory decoding is not enabled.
2. Implement a polled admin queue with low, aligned DMA memory and strict timeouts. Identify the
   controller and namespace without writing to disk.
3. Add a bounded read path and test known LBAs on the blank 128 MiB VM disk.
4. Make a BIOS bootstrap read `Kernel.BIN.C` from a fixed test layout on the NVMe VDI. Keep the IDE
   boot disk as the launcher during this stage.
5. Integrate an NVMe block device into early kernel initialization so TempleOS can mount the NVMe
   system volume. Do not replace the IDE test image until kernel startup and recovery are repeatable.
6. Test the boot image and installer only on disposable virtual disks. On the HP, begin with device
   identification and read-only checks; preserve the internal disk until the boot path is proven.

## References

- [TempleOS BootHD.HC](https://github.com/cia-foundation/TempleOS/blob/archive/Adam/Opt/Boot/BootHD.HC)
- [TempleOS BootMHD.HC](https://github.com/cia-foundation/TempleOS/blob/archive/Adam/Opt/Boot/BootMHD.HC)
- [TempleOS Kernel/KStart16.HC](https://github.com/cia-foundation/TempleOS/blob/archive/Kernel/KStart16.HC)
- [TempleOS Kernel/KMain.HC](https://github.com/cia-foundation/TempleOS/blob/archive/Kernel/KMain.HC)
