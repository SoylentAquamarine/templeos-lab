# VirtualBox hardware sweep: results

Tested 27 December 2026 with VirtualBox 7.2.8, in a VM of its own (`CalicVideo`, 2 CPUs, 2 GB, UEFI unless noted). The image was the CalicOS build with the SATA-marked kernel. See the plan in [ROADMAP.md](../docs/ROADMAP-BACKGROUND.md#virtualbox-hardware-sweep).

**Passing in VirtualBox doesn't prove a driver on a real card.**

## Results

| Kind | VirtualBox device | PCI ID | Driver | Result | How it was checked |
|---|---|---|---|---|---|
| Video | VBoxVGA | 80EE:BEEF | firmware framebuffer / VGA | Works, UEFI and BIOS | Desktop on screen. No chip driver yet (VIDEO.md step 6) |
| Video | VMSVGA | 15AD:0405 | firmware framebuffer / VGA | Works, UEFI and BIOS | Same |
| Video | VBoxSVGA | 80EE:BEEF | firmware framebuffer / VGA | Works, UEFI and BIOS | Same |
| Network | PCnet-PCI II Am79C970A | 1022:2000 | `PCnet.HC` (new) | Works | DHCP, then SSH in and run a command |
| Network | PCnet-FAST III Am79C973 | 1022:2000 | `PCnet.HC` (new) | Works | Same |
| Network | Intel 82540EM | 8086:100E | `E1000.HC` | Works | Same |
| Network | Intel 82543GC | 8086:1004 | `E1000.HC` (ID added) | Works | Same |
| Network | Intel 82545EM | 8086:100F | `E1000.HC` | Works | Same |
| Network | virtio-net | 1AF4:1000 | `VirtioNet.HC` (new) | Works | Same |
| Sound | Intel HD Audio | 8086:2668 | `HDA.HC` (new) | Works | Plays in real time: 21 blocks of 2048 frames a second at 44.1 kHz |
| Sound | AC97 | 8086:2415 | `AC97.HC` | Works | Same |
| Sound | Sound Blaster 16 | ISA | `SB16.HC` | Works | Blocks played |
| Storage | AHCI (SATA) | 8086:2829 | kernel `DskAhci.HC` | Works | Boot disk, and a second disk as E: |
| Storage | NVMe | 80EE:4E56 | kernel `DskNVMe.HC` | Works | Second disk as L: |
| Storage | PIIX4 IDE | 8086:7111 | CalicOS ATA | Works after a kernel fix | Disk as I:, file read. It used to take C: and break the boot |
| Storage | PIIX3, ICH6 IDE | | CalicOS ATA | Works | Disk as I:, file read |
| Storage | virtio-scsi | 1AF4:1048 | `VirtioScsi.HC` + `Scsi.HC` (new) | Works | Disk as L: |
| Storage | LSI Logic (53C1030) | 1000:0030 | `LsiMpt.HC` + `Scsi.HC` (new) | Works | Disk as L: |
| Storage | LSI Logic SAS (SAS1068) | 1000:0054 | `LsiMpt.HC` + `Scsi.HC` (new) | Works | Disk as L: |
| Storage | BusLogic BT-958 | 104B:1040 | `BusLogic.HC` + `Scsi.HC` (new) | Works | Disk as L:, 300 KB written and read back |
| Storage | Floppy | | none | Left for later | CalicOS has no floppy driver, and floppies use FAT12, which is its own roadmap item. Do the two together |
| Start-up | UEFI and old BIOS | | loader / BootMHD | Both work | All three video cards, both ways |


### USB

Each controller was tested with a USB keyboard, a pointer and a USB disk (the disk holds a FAT32 partition with a test file).

| Controller | Keyboard | Mouse | Tablet | Multi-touch | Disk |
|---|---|---|---|---|---|
| OHCI (USB 1.1) | Works | Works | Found (new) | | Works, L: |
| EHCI (USB 2), with OHCI for slow devices | Works | Works | Found (new) | | Works after a fix |
| xHCI (USB 3) | Works | Works | Found (new) | Found as a tablet (new) | Works, L: |
| PS/2 keyboard and mouse | Works | Works | | | |

- **Tablets** are VirtualBox's usual pointer, and what touch screens look like. They aren't simple "boot" mice, so the new code reads each one's HID report descriptor to find the buttons and the X and Y position (`UsbTabParse` in `src/System/Kernel/BlkDev/DskUsb.HC`). They are found and set up. **Moving the pointer couldn't be tested**: a VM running without a window gets no mouse movement. Check it once, in a VM with a window.
- **EHCI disks were lost.** VirtualBox marks the port enabled the moment the reset starts. Our code ended the reset by writing that bit back as 0, which turned the port off. It now ends the reset from a fresh read (`EPortReset` in `src/System/Kernel/BlkDev/DskUsbL.HC`).

## What the sweep found besides drivers

- **The network fence blocks VirtualBox NAT.** NAT hands out 10.0.2.x, which the temporary fence refuses, so DHCP never finished. The fence stays as it is. The VM's NAT network is set to 10.77.0.0/24, which is inside it: `VBoxManage modifyvm VM --natnet1 10.77.0.0/24`.
- **An IDE disk took C:.** The build's kernel configuration mounts the IDE disk at port 1F0 as C:. A kernel loaded from SATA or NVMe now moves such disks to I: (`AtaMoveOff` in `src/System/Kernel/BlkDev/DskAddDev.HC`). IDE-booted VMs keep their C:.
- **The boot log needed a USB stick.** With none, it now goes to C:.
- **Calico C globals aren't zeroed.** A global struct used as "already set up" held garbage, and the first virtio driver crashed in `MemSet`. Set every global that is tested before use.
- **Some devices refuse 64-bit register writes.** virtio-scsi ignored its queue addresses until each was written as two 32-bit halves.
- **The boot log on disk can lag.** In the sweep script the VM is switched off hard, and a later rewrite of BootLog.TXT sometimes never reached the disk. Check over SSH in the running VM instead.
