# Running TempleOS in VirtualBox

Tested on 24 December 2026 with VirtualBox 7.2.8 on Arch Linux, on an Intel i3-1005G1 laptop with 8 GB of RAM.

## Disc image

`https://templeos.org/Downloads/TempleOS.ISO`, 17,350,656 bytes.

SHA-256 of the copy we used:

```
5d0fc944e5d89c155c0fc17c148646715bc1db6fa5750c0b913772cfec19ba26
```

The site does not appear to publish a checksum that we compared against. This value tells you that you have the same file we tested, not that anyone has vouched for it.

## VM settings

| Setting | Value |
|---|---|
| Type | Other/Unknown (64-bit) |
| Memory | 1024 MB (512 MB is the documented minimum) |
| Processors | 1 |
| Disk | 2 GB, IDE controller (PIIX4), primary master |
| CD drive | IDE, secondary master |
| I/O APIC | On |
| Network, audio | Off |

TempleOS has no networking. We left audio off and did not test sound.

## Install

1. `bash tools/templeos-vm.sh create`, then `bash tools/templeos-vm.sh start`.
2. "Install onto hard drive?" Press `y`.
3. "Are you installing inside VMware, QEMU, VirtualBox...?" Press `y`.
4. At "PRESS A KEY", press space. Files copy in under a minute.
5. At "Reboot Now?", turn the VM off instead: `bash tools/templeos-vm.sh stop`.
6. Remove the disc: `bash tools/templeos-vm.sh eject`.
7. Start it again. At the boot menu press `1` for drive C.
8. "Take Tour?" Press `y` or `n`.

## First program

Type these at the `C:/Home>` prompt:

```c
I64 Fib(I64 n){if(n<2)return n;return Fib(n-1)+Fib(n-2);}
"Fib(30)=%d\n",Fib(30);
Uf("Fib");
```

The last line shows the machine code the compiler produced.

![Fib running](img/fib.png)

## Problems we hit

- `VBoxManage controlvm TempleOS keyboardputstring " "` failed when sent through PowerShell and SSH, because the quoted space was lost. Sending the key code works: `keyboardputscancode 39 b9`.
- If VirtualBox warns that `vboxdrv` is not loaded, run `sudo modprobe vboxdrv`. The script does this for you.
