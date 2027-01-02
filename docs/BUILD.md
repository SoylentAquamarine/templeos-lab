# Building CalicOS

CalicOS builds from this repository alone, with no network and no other project's files.

```
tools/build.sh
```

The result is `build/calicos-<revision>.raw`, a whole-disk image: write it to a USB stick with
`tools/write-stick.ps1` (Windows) or `dd` (Linux), or start it in QEMU.

## Host tools

A Linux computer with these packages (Arch names; other distributions have the same tools):

| Tool | Package | Used for |
|---|---|---|
| bash, coreutils, git | base | the script |
| python3, python-pillow | python, python-pillow | packing files, the disk layout, checking the screen |
| mcopy, mmd | mtools | copying files onto the FAT partitions |
| mkfs.fat | dosfstools | making the partitions |
| qemu-system-x86_64 with KVM | qemu-full (or qemu-base) | running the system while it compiles itself |
| OVMF | edk2-ovmf | UEFI firmware for QEMU (`/usr/share/edk2/x64`; set `FW=` if elsewhere) |

Nothing else is downloaded or read from outside the repository. No C compiler is needed: the
[UEFI loader](CALICO-C-M7.md) is compiled by CalicOS too. Only `LOADER=c` and three comparison tests
(`tools/tests/efi_m4.py`, `efi_m5.py`, `efi_m6.py`) need clang and lld. They say so if those are missing.

## What the build does

1. Checks the files in `bootstrap/` against their hashes.
2. Makes the disk on the host: MBR, C and D (FAT32) and an EFI partition, the layout the HP and
   the MacBook use. Copies `src/` to C and D, packing the files `src/PACKED.TXT` names
   (`tools/calicos_compress.py`, byte-identical to TempleOS's packing). Adds the bootstrap loader,
   compiler and kernel from `bootstrap/`.
3. **Stage 1:** starts the disk in QEMU (no network card). At start-up the system runs
   `C:/Temp/SelfBuild.HC` (`tools/SelfBuild.HC`): it recompiles the compiler and both kernels
   (C standard, D safe mode) from the source on the disk with its own installer, installs the
   boot menu, compiles the UEFI loader, and reports on the serial port. The build takes the loader
   out, checks it and puts it on the EFI partition with the new kernel.
4. **Stage 2:** starts the loader, kernel and compiler built in stage 1, which build everything again.
   So the finished system comes from `src/`, not from the bootstrap binaries.
5. Starts the finished disk and checks that the desktop appears (`tools/qemu/desktop.py`) and that the
   log of this start names no compile error. Then puts
   the loader on C: too, where the installers take it, and reads every copy back from the image.

`STAGE2=0` leaves step 4 out: quicker, and good enough to try a change. `OUT=` is the folder for the
result, `REV=` names a build without git.

Work files and screenshots are in `build/work-<revision>/`; each stage's compile output is in
the image's `C:/Logs/SelfBuildC.DD`, `SelfBuildD.DD` and `SelfBuildLoader.DD`. A build that fails
leaves no image in `build/`, not even an older one with the same name.

## Why there is a bootstrap

Calico C is compiled by the Calico C compiler, which runs only inside CalicOS. So a build has
to start from a compiler that already works, and a kernel and UEFI loader to start it with:
`bootstrap/Compiler.BIN`, `Kernel.BIN.C` and `BOOTX64.EFI`, made by CalicOS's own build (see
[bootstrap/README.md](../bootstrap/README.md)). The build replaces all three with ones compiled from
`src/`, and stops if one of them isn't the file `bootstrap/SHA256SUMS` names.

## Which stage compiles what with what

| | Started by | Compiler that runs | It compiles |
|---|---|---|---|
| Stage 1 | loader and kernel from `bootstrap/` | the one from `bootstrap/` | compiler 1, kernels 1, loader 1 |
| Stage 2 | loader 1, kernel 1 | compiler 1 | compiler 2, kernels 2, loader 2 |
| Image | loader 2, kernel 2 | compiler 2 | |
| Image with `STAGE2=0` | loader 1, kernel 1 | compiler 1 | |

**You change the loader** (`src/System/Boot/UEFI`): nothing else to do. Stage 1 compiles it with the
bootstrap compiler and stage 2 already starts with it. A mistake that doesn't compile stops the build in
stage 1. One that compiles but doesn't start stops it in stage 2, or with `STAGE2=0` in step 5.

**You change the compiler:** compiler 1 has your change but was made by the bootstrap compiler. It
compiles for the first time in stage 2. So test compiler changes with a full build: with `STAGE2=0` the
image's kernel and loader still come from the bootstrap compiler.

**The loader needs something the bootstrap compiler doesn't have:** stage 1 stops with "CalicOS could not
compile the UEFI loader". The same goes for the kernel and the compiler. Do it in two steps: first change
only the compiler, build, test, and renew `bootstrap/` from that image. Then change the loader.

**Never another loader.** If the loader doesn't compile, is cut off or old, or an image has a different one
in either place, the build stops. It doesn't take the seed or the C loader instead.

## The old C loader

`LOADER=c tools/build.sh` makes `build/calicos-REV-loaderc.raw`, an image with `tools/uefi/loader.c`. Its
stages start with that loader too, so it also works without a usable `bootstrap/BOOTX64.EFI`. The Calico C loader
is still compiled and checked, and left in the work folder as `BOOTX64-stage2.EFI`. This stays until the
new loader has run on the HP and the MacBook ([M8](CALICO-C-UEFI.md#m8-hardware-parity-and-retirement)).

## Automatic tests

`tools/qemu/smoke.py` starts a built image in QEMU, runs checks inside CalicOS and reports
`PASS`, `FAIL`, `TIMEOUT` or `NOT RUN` for each. It exits 0 only if everything passed, 1 if not,
2 if it could not start (missing tools).

```sh
python3 tools/qemu/smoke.py build/calicos-REV.raw                 # everything
python3 tools/qemu/smoke.py IMAGE.raw --group ext --jobs 1        # some groups
python3 tools/qemu/smoke.py IMAGE.raw --group selftest            # must fail and time out
python3 -B -m unittest tools.tests.test_smoke                     # the runner's own tests
```

A full run takes about 80 seconds on the ThinkStation (two VMs of 2 GB at a time).

| Group | Started by | Checks |
|---|---|---|
| `disks` | BIOS, SATA | files on C:, FAT12 and FAT16 (then `fsck.fat` on the host), ISO 9660, DiskRep |
| `ext` | BIOS, SATA | ext2, ext3, ext4 (reading; changes must be refused), MemRep, DrvRep, `sizeof(CDrv)` as the kernel has it, EfiCompile of Hello and Reject |
| `usb3` | UEFI, USB stick on xHCI | C: and D: mounted and writable 5 s after the desktop, SuperSpeed |
| `usb2` | UEFI, USB stick on xHCI without SuperSpeed ports | the same at high speed |
| `selftest` | BIOS, SATA | not run by default: one pass, one failure, one hang |

Besides the build tools it needs `qemu-img` and `qemu-io`, `mtype`, `fsck.fat`, `mke2fs`,
`e2fsck`, `sfdisk` and `xorriso`. The image is only read: each VM writes to a qcow2 overlay,
which is deleted afterwards. The VMs have no network card. Serial output, the generated script
and a screenshot of a failed group stay in `build/smoke/GROUP/`.

The script goes to the VM on a second FAT disk and only its `#include` line is typed. To add a
check, write its body in `tools/qemu/smoke_checks.py` and list it in a group in `smoke.py`.
A check that faults into the debugger shows as `TIMEOUT`; the rest of its group is `NOT RUN`.

`python3 tools/tests/efi_m7.py build/calicos-REV.raw` starts the image with UEFI from SATA, NVMe and USB,
installs it to an empty NVMe and an empty SATA disk, starts those, and checks in memory each time which
loader ran. [More](CALICO-C-M7.md).

## The test worker

The HP and the MacBook fetch test jobs from the ThinkStation by themselves, run them and report. On CalicOS that is
`src/System/Worker/Worker.HC` (Control Panel > Test Worker, help page `TestWorker.DD`), here `tools/worker.py`.

```sh
tools/worker.py setup hp templeos 192.0.2.20      # once for each computer: prints its ::/etc/Worker.TXT
tools/worker.py serve                             # answers the computers, until ended
tools/worker.py add Test.HC --limit 60 --harmless # a job: also --for hp, --kind ring3, more files for #include
tools/worker.py list; tools/worker.py show 12     # results; 12 with its source and output in ~/.calicos-worker/jobs/12
tools/worker.py hold hp; tools/worker.py release hp
python3 -B tools/tests/worker_jobs.py codegen     # the compiler tests, a job for each file
python3 -B tools/tests/worker_jobs.py random      # random programs without end
```

- A job fails if it throws, crashes, overruns its limit, or prints "FAIL" or a compiler error. `Note.TXT`, if the job writes
  one into its folder, comes back with the result.
- The server takes the lock of `onbox` while a job runs, and hands out nothing while somebody else has it. So `onbox`
  waits for one job at most. `hold` keeps a computer free for longer.
- A job's own loops let other tasks run. While something in the system works for it, a compile for example, they wait, as
  with every program that has full rights.
- A job asks nobody. Every question, for permission, a file, text or a number, gets No or nothing as its answer at once, so nobody has
  to click it away and nobody can give a job a right. It can't open windows for a person either. Its output then ends with "A test job
  asks nobody. Times it wanted to: ...". The window of a ring 3 job never takes the keyboard from what a person is doing. New code that
  asks a person something calls `Unattended` (`Adam/DolDoc/DocForm.HC`) first, if it doesn't use `PopUpMenu`.
- `--harmless` says that the job can't be expected to hang the computer. Without it only a computer with a watchdog gets it.
- A job's number is on the disk before it starts, so a crash is reported as its result and it never runs twice. What was
  printed until the crash is lost. If the kernel's crash record survived, the result is "crashed the system: ...", with
  the record as output: what happened, where, the callers and the last lines of the log. Otherwise it is "the computer
  hung or restarted". A ring 3 job with either result is always a fault of the system. After three in a row the worker
  stops.
- While a job runs, and only then, the second processor looks ten times a second whether the first one's tick counter
  still moves. If it stands still for 10 s, the system hangs with interrupts off, and the computer starts again. Computers
  with one processor, or in safe mode (which uses one), don't have this. Without a watchdog that CalicOS knows they stay
  as they are until somebody restarts them. So do all others when both processors hang.
- The key pair is made by the first `setup` and used for nothing else. An image has neither address nor key.
- The address is where the ThinkStation was at `setup`. If the router gives it another one, change `Worker.TXT`.

A computer that is in use, switched off or stopped after three crashes says so once: `list` then shows the reason and "paused since HH:MM". That is no hang.

`python3 -B tools/tests/worker_vm.py IMAGE [--inject]` tests all of it in QEMU, in about ten minutes.

## SSH keys

Images have no SSH keys unless you ask: `KEYS=1 tools/build.sh` puts `ssh/Keys.HC` (made by
`tools/ssh-keys.py`, git-ignored, secret) into the image as `etc/ssh/Keys.HC`. Never share an
image built with KEYS=1.

## Without git

`tools/build.sh` also runs from a plain copy of the files (no `.git`): the build is then named
`src`, or `REV=name tools/build.sh`.

## Write a USB stick on the ThinkStation

Identify the removable device with `lsblk -o PATH,SIZE,MODEL,TRAN,MOUNTPOINTS` and unmount its partitions. Replace both placeholders below. The command erases the entire target disk. Verify its model and size before running it.

```sh
sudo dd if=build/calicos-REV.raw of=/dev/sdX bs=4M conv=fsync status=progress
```

## Verified builds

| Date | Commit | How | Result |
|---|---|---|---|
| 29 Dec 2026 | 0bf9897 | Fresh `git clone` from GitHub, `unshare -rn tools/build.sh` (no network device at all) on the ThinkStation (Arch) | Stage 1 and 2 passed; desktop in QEMU. Image SHA-256 843f6394780cb1fa56badc0cb5b1e2a700ff8f1fb3d7713b0f236a8d5ace104c |
| 29 Dec 2026 | bd9a1c6 | `tools/build.sh` on the ThinkStation: FAT12/16, ISO 9660, ext, disk manager, packet capture, EfiCompile | Stage 1 and 2 passed; desktop and each feature tried in QEMU. Image SHA-256 1099856adca2a78fa069b7eac8598d7ac998055267f0a21cc17e40f501e3f6af |

Stage 2's compiler and kernel differ from stage 1's (stage 1 is compiled by the bootstrap
compiler); whether a third stage reproduces stage 2 byte for byte is not checked yet.
