# CalicOS beside a Linux

Steve, 1 January 2027: CalicOS should start on a laptop as it is, and the Linux on it stays. `tools/install_beside_linux.py` does that on any UEFI computer with a SATA or NVMe disk. It runs on the Linux.

## The idea

**One new partition holds everything of CalicOS, its loader too.** The loader reads the kernel from the partition it was started from, so nothing of CalicOS has to be on Linux's EFI partition. Nothing there changes, and GRUB never hears of CalicOS.

| | |
|---|---|
| Partition | 20 GB, name `CalicOS`, type "EFI system partition", FAT32 with 32 reserved sectors (the [record of the two systems](UPDATE-SWAP.md) is in there) |
| On it | The files of an image's drive C. The kernel is marked for SATA or NVMe |
| `STARTUP.TXT` | See below |
| Firmware | One new boot entry, **not** in the boot order |

It has the EFI type because every firmware reads those. CalicOS finds it by its own number (GUID), not by its type.

## Use

```sh
sudo python3 tools/install_beside_linux.py install calicos-REV.raw --disk /dev/sda --shrink 1         # says what it would do
sudo python3 tools/install_beside_linux.py install calicos-REV.raw --disk /dev/sda --shrink 1 --yes   # does it
sudo python3 tools/install_beside_linux.py start --disk /dev/sda --yes    # the next start is CalicOS, once
sudo python3 tools/install_beside_linux.py logs --disk /dev/sda FOLDER    # what it wrote about its start
sudo python3 tools/install_beside_linux.py renew calicos-REV.raw --disk /dev/sda --yes    # another build on the same partition
sudo python3 tools/install_beside_linux.py remove --disk /dev/sda --grow --yes
```

**The computer's clock.** Linux usually keeps UTC in it, CalicOS local time. The tool looks at what this Linux does (`/etc/adjtime`), and writes `clock_utc=1` into CalicOS's settings if it is UTC. `--clock utc` or `--clock local` says it by hand. `renew` keeps what the settings say. In CalicOS: Control Panel, Date and time. The time zone is CalicOS's own setting: the tool doesn't change it.

`renew` keeps `etc` (settings, the SSH key) and `Home`, and doesn't touch the partition table or the boot entry. What was there before is first copied to `/var/backups/calicos`.

Needed on the Linux: python3, sfdisk, partx, mkfs.fat, mtools, e2fsprogs, efibootmgr. With free room on the disk, leave `--shrink` out. An ext4 can only be made smaller while it isn't mounted, so a Linux can't shrink the partition it runs from: start another Linux from a stick for that.

**Check the disk's name and size in what it says.** `sda` and `sdb` can change places from one start of Linux to the next.

It refuses when Secure Boot is on, the disk has no GPT, the partition is in use or wasn't unmounted cleanly, there is too little room, or CalicOS has no driver for the disk.

**If something goes wrong on the way:** the old partition table is saved first, in `/var/backups/calicos`. Put it back with `sfdisk --no-reread /dev/sda < FILE.sfdisk`. That is safe also after the ext4 was made smaller: it is then only smaller than its partition, and `resize2fs /dev/sda1` fills that again.

## STARTUP.TXT

Beside the kernel, a word on each line. The loader reads it at each start:

| Word | What it does |
|---|---|
| `keep-boot-list` | The loader leaves the firmware's boot order alone. Without it, it puts CalicOS first, as it does on a computer of its own |
| `watchdog` | The chipset restarts the computer after 5 minutes, unless the desktop comes up: AMD (FCH) and Intel (TCO) |
| `show-text` | The start-up text instead of the picture, for a photo |

With `watchdog`, `Logs/Start.TXT` also gets the start-up text at five places on the way, so that Linux can read how far a start came.

**When CalicOS has proven itself** take `keep-boot-list` out: then it is first from its next start on. Or set the order with `efibootmgr --bootorder`. Until then every restart goes to Linux, **also the restart of an update**: run `start` again before it, or the new version waits for the next time. It isn't lost.

## Which drive is C

The loader tells the kernel the GUID of its partition. That one is C, on whichever disk and in whichever place. Other partitions get letters from L up. Another system's EFI partition gets no letter at all, so nothing in CalicOS can write to it. ext4 is read-only.

## Folders that name the wrong place

`mcopy -b` (mtools 4.0.49 and 4.0.50) writes 0 into the `.` and `..` of each folder it makes. CalicOS and Linux don't mind, but every file check complains. The tool puts them right after copying, and checks. On a partition from before 2 January 2027, `renew` does it, or in CalicOS `DiskCheck('C',TRUE);`.

## Moving to another disk

`install /dev/sda --disk /dev/sdb` takes the CalicOS that is on `sda` as the source, with its settings and files, and puts it on a partition of `sdb`. Both can stay; each has its own boot entry. To give CalicOS a disk that Linux has now: start from a Linux stick, delete Linux's partition there, and install into the free room. Keep the EFI partition until nothing starts from it.

## Tests

`tools/tests/beside_vm.py IMAGE` does all of it in QEMU, with two disks as in Steve's laptop, and compares every byte of Linux's partitions before and after.
