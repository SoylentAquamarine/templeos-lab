# Video and windows: roadmap

Status, 29 December 2026: partly built, see the steps. The rest is roadmap item 10a, after the standard window.

**Decided by Steve, 30 December 2026:** get as far as possible without drivers for particular graphics chips. Step 6 and all chip drivers are on hold. One exception since then: VMware's virtual screen, which QEMU and VirtualBox have too, see [VIRTUAL-MACHINES.md](VIRTUAL-MACHINES.md). We keep the screen the firmware sets up: full resolution and full colour, but a new size takes a restart, and the processor does the drawing. The windows and desktop come after the other foundations. See the order in [ROADMAP.md](../ROADMAP.md).

**Goal:** a sharper, larger desktop with proper windows, on both the HP and the 2009 MacBook Pro. Get the most out of one simple driver that works on both before writing one for a particular graphics chip.

## Two words

- **Framebuffer:** a piece of memory where each spot is a dot on the screen. Write a colour there and it shows. The computer's firmware sets it up before CalicOS starts, so it works on almost any machine.
- **Video driver:** code that talks to one particular graphics chip. It can change the resolution while running and let the chip do the drawing.

## What we have now

| | Today | Where |
|---|---|---|
| Drawing size | Fixed at 640x480 | `GR_WIDTH`, `GR_HEIGHT` in `Kernel/KernelA.HH` (upstream) |
| Colours | 16 | `COLORS_NUM` in the same file |
| UEFI start | A size chosen in `VIDEO.TXT` wins. Nobody has chosen one: **the screen's own size**, see below. Safe mode, the command line and the boot menu's simple screen stay at 640x480 | `LdrVideo.HC`, `LdrOwn.HC` in `src/System/Boot/UEFI` |
| Old BIOS start | Plain VGA, 640x480, 16 colours | Upstream |
| Screen updates | The processor compares every dot and writes the changed ones, about 30 times a second | `GrUpdateEfiFb` in the overlay |
| Windows | Text windows on a grid of 8x8 characters. The window manager redraws them | `Adam/WinMgr.HC`, `Adam/Gr/GrScrn.HC` (upstream) |
| Classic desktop | A full-screen launcher drawn at fixed 640x480 positions. No task switching | `src/System/Desktop/Classic.HC` |

So the framebuffer already works. What holds us at 640x480 is our own code, not the hardware.

**A limit to plan around:** the firmware can only change the resolution *before* CalicOS takes over the machine. The framebuffer keeps working afterwards, but its size is fixed until the next restart ([OSDev](https://wiki.osdev.org/GOP)). Changing it live needs a driver for the chip.

## The design: three parts

```
desktop: taskbar, Start menu, icons, Settings     an ordinary program
other programs
          |
3. WINDOW MANAGER     which windows are open, which is on top, who gets mouse and keys
          |
2. GRAPHICS LAYER     draws lines, text and pictures, any size, 32-bit colour
          |
1. DISPLAY DRIVER     "here is my screen, its size, and how to update it"
     |        |        |
 framebuffer  VGA   chip drivers: VirtualBox first, HP and MacBook later
```

CalicOS has all of this mixed together in its core, with 640x480 and 16 colours assumed throughout. Separating the parts and removing that assumption is most of the work.

Linux splits the job into separate programs that send each other messages (X server, window manager, desktop). We don't need that. All three parts live inside the one system, and programs call them directly. That is simpler and suits CalicOS. The price: until there are walls between programs, a bad program can take the screen down with it.

- Programs ask the layer how big the screen is. Nobody assumes 640x480.
- Display drivers register with `HwBus`, the way sound and network cards do. If no chip driver claims the card, the framebuffer driver is used.
- A chip driver only has to do more than the framebuffer. If it fails, we fall back to the framebuffer.
- **Old programs keep working.** They get a 640x480, 16-colour picture, enlarged or shown in a window.

## VirtualBox first, then the real machines

Steve decided this on 27 December 2026. The three parts are built and tested in VirtualBox, in the background, without tying up the HP. VirtualBox is the practice run: we go through the whole procedure once, and the framework is then ready for the HP and the MacBook.

- **Carries over to the real machines:** the graphics layer, the framebuffer driver, higher resolution, full colour, the window manager and the desktop. None of it depends on a particular chip.
- **Doesn't carry over:** the driver for VirtualBox's own video card. What carries over is the way of doing it: how a driver is found, started, tested, and dropped if it fails.
- **Must still be checked on real machines:** which resolutions their firmware offers, speed, and colour order. A pass in VirtualBox doesn't count as a pass on the HP or the MacBook.

This runs alongside the VirtualBox hardware sweep in [ROADMAP.md](../docs/ROADMAP-BACKGROUND.md#virtualbox-hardware-sweep). VirtualBox's video cards are part of that sweep. Use a VM of its own, so the two don't disturb each other.

## Steps, in order

### A. In VirtualBox, in the background

1. [x] **Know the screens.** VirtualBox done, 27 Dec 2026: see [Measured in VirtualBox](#measured-in-virtualbox). Record every resolution the VM's firmware offers, the one we get, and how long a full redraw takes. The loader already prints the list. Do it with both UEFI and old BIOS start.
2. [x] **Separate the three parts.** VirtualBox done, 27 Dec 2026: the display driver is `src/System/Adam/Gr/GrDisp.HC`, see [Measured in VirtualBox](#measured-in-virtualbox). The window manager is still upstream's; it gets its own design in step 7. Put today's 640x480 output behind the graphics layer and the framebuffer driver, with nothing looking different. The rest stands on this step.
3. [ ] **Higher resolution.** Mostly done, 27 Dec 2026: the kernel draws at the size the loader passes (`draw_w`/`draw_h`, from VIDEO.TXT or the Display window), or the framebuffer's own size. The MacBook Pro runs at 1440x896, all programs and the desktop full screen. The new loader is on the MacBook since 28 Dec 2026 (the firmware starts `System/Library/CoreServices/boot.efi`, not `EFI/BOOT/BOOTX64.EFI`), with boot options 4 and 5. Left to do: try the Display window's size slider there, and a test that a size which fails goes back by itself. Aim: the loader picks the screen's own size, or one saved in Settings, instead of 640x480. A choice that doesn't work must go back to 640x480 by itself, like the try-once kernel does.
4. [ ] **Full colour.** Started 27 Dec 2026: `src/System/Adam/Gr/GrDisp.HC` has a 32-bit layer (`gr32`) and `Gr32Rect`, `Gr32Plot`, `Gr32VGrad`, `Gr32HGrad`, `Gr32Blot`, `Gr32Mix`. A screen pixel set to `TC_MARK` (0x80) shows the layer's colour, so windows drawn on top cover it as usual; on VGA the nearest of the 16 colours is drawn. It compiled and ran on the MacBook (`Gr32On` 1, update still 0.38 ms), and the demo picture (`tools/mac/TCDemo.HC`) was checked in QEMU on 30 Dec 2026: smooth shading, text on top of it, and a window in front covers it. The smooth lettering (`GrSmooth`, `GrFont.HC`) uses it since 30 Dec 2026. So do the icons of the desktop and Files (`GrIcons.HC`). Settings and Hardware shade their pictures in `IcwBox`. Next: the rest of the windows. 32-bit colour for new drawing. The 16 colours stay for old programs.
5. [ ] **Faster updates.** Started 27 Dec 2026: the framebuffer update skips 8 unchanged pixels with one compare. MacBook Pro, 1440x896, unchanged screen: 3.68 ms down to 0.38 ms a frame. Redraw only the parts that changed. Look at write-combining memory for the framebuffer. Measure before and after.
6. **On hold.** The first chip driver: one VirtualBox video card, found by its PCI number. Proves that a chip driver plugs in under the graphics layer, and that we fall back to the framebuffer when it fails. Write down the procedure.
7. [ ] **Window manager.** Move, resize, overlap, minimise, switch between programs, with mouse and keyboard working everywhere. Gets its own design first.
8. [ ] **Desktop.** Move the classic desktop onto it, with a working taskbar, and fonts and icons that suit a larger screen.
9. [ ] **Display page in Settings**, a help page, and a guide.

### Measured in VirtualBox

- **Screens offered** (VMSVGA, VBoxVGA and VBoxSVGA alike, UEFI): 640x480 up to 7680x4320. The loader takes 640x480. Old BIOS start: VGA, 640x480, 16 colours.
- **Full redraw** at 640x480, enlarged 1x: 0.9 ms. A redraw where nothing changed: 0.7 ms, because every dot is still compared. Plenty of room for larger screens.
- **Display drivers** (`src/System/Adam/Gr/GrDisp.HC`): `disp_fb` (UEFI framebuffer) and `disp_vga` (plain VGA, upstream code). `disp_drv` is the one in use; the palette and the 30-a-second screen update go through it. A chip driver fills in its own `CDispDrv` and points `disp_drv` at it. `GrScrnW` and `GrScrnH` give the drawing size, so new code asks instead of assuming 640x480. Checked: UEFI chooses the framebuffer, old BIOS chooses VGA, and both desktops look as before.

### Measured in QEMU, 30 December 2026 (UEFI start)

| Drawing size | Nothing changed | Everything redrawn |
|---|---|---|
| 640x480 | 0.2 to 0.3 ms | 4.0 to 4.2 ms |
| 1024x768 | 0.2 ms | 4.2 to 4.3 ms |
| 1920x1080 | 0.6 ms | 13.1 to 13.3 ms |

**The whole frame, 30 December 2026, desktop open and nothing changing** (milliseconds, QEMU, UEFI start):

| Step | 640x480 before | after | 1920x1080 before | after |
|---|---|---|---|---|
| Text background and letters | 0.05 | 0.05 | 0.34 | 0.34 |
| Windows and desktop | 0.51 | 0.48 | 0.74 | 0.73 |
| Graphics layer laid over it | 0.19 | 0.03 | 1.32 | 0.26 |
| To the screen, changed dots only | 0.35 | 0.06 | 1.20 | 0.33 |
| **Together** | **1.1** | **0.6** | **3.6** | **1.7** |

The last two compare 8 dots at a time. Checked against a forced full redraw after opening, hiding and typing in windows: only the blinking cursor differed.

There are 33 ms between two updates. The desktop, taskbar and terminal fill the screen at all three sizes, set with `VIDEO.TXT`. In a VM the framebuffer is ordinary memory, so this says nothing about a full redraw on a real machine. The real computers are below.

### Measured on the HP and the MacBook, 1 January 2027

With `DrawTime.HC`, `ScrnWc.HC` and `NewDraw.HC` from `tools/hp/`, build 8 running. Least of up to 20 times, in milliseconds. In both, nothing but PAT can make the screen's memory fast: the firmware's range registers leave it uncached, and our page bits (PCD=1, PWT=0, PAT=0, "UC-") leave it to them.

| | HP, 640x480 | MacBook, 1440x900 |
|---|---|---|
| Nothing changed | 0.07 | 0.27 |
| **Everything changed, as it was** | **124** | **38.6** |
| Same, with write combining | 3.0 | 37.2 |
| New drawing | 4.3 | 20.2 |
| **New drawing, with write combining** | **1.0** | **6.9** |
| The work alone, picture to ordinary memory: as it was, new | 2.4, 0.8 | 36.9, 7.6 |
| Only copying a finished picture, 4 bytes at a time | 7.0 | 42.2 |
| 8 bytes at a time | 2.5 to 3.5 | 21.3 |
| 8 bytes at a time, with write combining | 0.34 (3.7 GB/s) | 4.2 (1.7 GB/s) |

- **The two computers need different things.** On the HP write combining alone brings 40 times, the new drawing alone 29 times, both together 120 times. On the MacBook it brings nothing alone: there the work for each dot is the limit (37 ms even when the picture goes to ordinary memory, 7.6 ms with the new drawing).
- On the HP the old drawing's work alone takes 2.4 ms and a plain copy 7 ms, but the two mixed, one write to uncached memory after each dot's work, take 124 ms. Measured; what the processor does there is not.
- 8 bytes at a time are enough with write combining: 16 are no faster. They would need SSE, which the kernel leaves switched off (CR4 bit 9).
- All dots were read back after the new drawing, with and without write combining, on both: none was wrong.

The HP's firmware offers 3840x2160 (set when it starts the loader), 640x480, 800x600, 1024x768, 1280x1024, 1400x1050, 1600x1200 and 1280x960. 1920x1080 isn't among them.

**The new drawing** (`EfiFbRows`): a changed stretch of a row is put together in ordinary memory and then goes to the screen in one go, 8 bytes at a time. 8 dots of the 16 colours are looked up at once.

**Write combining** (`src/System/Adam/Gr/FbWc.HC`) is switched on when the display driver starts, after the other cores run. Entry 4 of PAT, which no page used, becomes "write combining" on every core, and the screen's own pages are mapped once more through it. Everything else stays uncached.

- It changes nothing if the processor has no PAT, entry 4 has another use, a page already uses entries 4 to 7, a core doesn't answer, or the disk can't be written.
- It is off on the command line and in safe mode (numbers 2 to 4 in the start menu), so there is a way without it that needs no picture.
- `C:/etc/ScrnWc.TXT` remembers how it went. If a start with it brings no desktop, the next one is without, the one after tries again, and after a second failure it stays off. The word `off` in that file switches it off for good. Deleting the file starts over.
- The log says "Screen: write combining on", or why not.
- It goes by what the processor says (CPUID: PAT, range registers) and what the registers say about the screen's memory, never by the kind of computer. Where the firmware gave the screen write combining already, nothing is changed.
- Other device mappings (`MmioMap`) keep their page bits. Programs in ring 3 have their own page tables, and no flag there can select entry 4. A core that started later would have the old entry 4 and write uncached, but only the first core draws.

Where it still falls short of "every computer":

- Only for a UEFI screen. A BIOS start uses plain VGA.
- PAT entry 4 must be as the processor starts with it, and the screen's memory must begin with a page and be no larger than 1 GB. Otherwise it stays as before.
- It needs a disk that can be written, because a failed try has to be remembered. A system started from a CD stays slow.
- Whether it really got faster isn't measured at the start. The times after the start are in `efi_full_s`.
- Some early 64-bit Intel processors (Pentium 4) are said to ignore the upper four PAT entries. The screen would then stay as slow as before. Not tried.
- Tried on two real computers, both with Intel processors. AMD and VirtualBox haven't been tried.

### The screen's own size

Decided by Steve, 1 January 2027: CalicOS starts in the screen's own size when nobody has chosen one. The loader does it (`src/System/Boot/UEFI/LdrOwn.HC`), only for number 1 in its menu and only if there is no `VIDEO.TXT`.

What the own size is:

1. The monitor's own data (EDID), if the firmware passes it on: the first timing is the size the monitor is made for. The data must be whole (checksum), and it must be the monitor of the screen we draw on, or the only one.
2. Else the size the firmware had set when it started the loader. That is a hint, not proof, but a picture was there.

**It must not make a computer slow.** The loader writes 65536 dots to the screen, 8 bytes at a time as the system does, and takes only a size that can be written whole in **100 ms**. A whole new picture is rare, since only what changes is written, and this is the time without write combining, which comes later in the start. The first of these that is offered and fast enough:

1. the own size, if it isn't larger than 1920x1200
2. the largest smaller mode of the same shape: 3840x2160 gets 1920x1080, and the monitor enlarges it
3. the own mode with a picture of half the size, each dot drawn 2 by 2
4. the largest smaller mode of any shape
5. 640x480. Also if the firmware refuses the mode

**On the HP that means 3840x2160 with a picture of 1920x1080, each dot 2 by 2.** Its own size is larger than CalicOS draws, and the firmware offers no smaller mode of that shape. At 8 bytes a write about 12 million dots fit in 100 ms there, and it has 8.3 million: about 70 ms for a whole picture without write combining, about 9 ms with it. This is worked out from the numbers above, not tried yet.

`TOSLOAD.TXT` says what was found: "Screen's own size 1920x1080, from the monitor; 12100 thousand dots in 100 ms".

A size someone chooses is used however slow it is. The Display page warns when a full picture would take more than 0.15 s.

**Everything twice as large:** `1920x1080/2` in `VIDEO.TXT`, or the choice on the Display page from 1920x1080 up. The picture is drawn at 960x536 and each dot becomes exactly 2 by 2, so it stays sharp. It saves no time on the screen's side. Below 1920x1080 half the size would be less than 640x480.

An old loader takes 640x480 as before and ignores the `/2`. The Display page then doesn't offer it, but it marks the size the firmware had set as the screen's own.

Tests: `tools/tests/video_vm.py IMAGE own`, `edid`, `trial`. Write combining: `start`, `wc`, `new`, `same`.

### B. On the HP and the MacBook Pro

10. [ ] **Know the real screens.** Step 1 again, on both machines. It is quick and only reads, so it can be done at any time.
11. [ ] **Run steps 2 to 5 there** as each one passes in VirtualBox, using the try-once kernel, so a failure goes back to the old one.
12. [ ] **Window manager and desktop** on both machines.
13. **On hold.** Decide about chip drivers, using the measurements. See below.

## Chip drivers for the real machines: on hold

Kept for later. If it is ever started, the MacBook's NVIDIA chip and only changing the resolution would be the first small step.

Both would bring live resolution changes and faster drawing. Neither is needed for the steps above.

| Machine | Graphics | What to expect |
|---|---|---|
| HP EliteDesk | AMD Raven Ridge, Radeon Vega, `1002:15dd` | Very large. AMD's display code alone was [about 132,000 lines](https://www.phoronix.com/news/AMDGPU-DC-Pull-Request-4.15) when it was submitted to Linux |
| 2009 MacBook Pro | NVIDIA. The board uses the MCP79 chipset. **Exact chip to be confirmed from its boot log**; some models have two | Probably the easier one to start with. The open-source nouveau driver lists screen setup and basic 2D as [done for the NV50 family](https://nouveau.freedesktop.org/FeatureMatrix.html). Check that the chip belongs to it |

Decide at step 13. If the framebuffer is fast enough, leave this alone.

## Learn from

- [TinkerOS](https://github.com/tinkeros/TinkerOS): keeps TempleOS programs working on a 32-bit framebuffer that can be larger than 640x480. The closest to what we want.
- [ZealOS](https://github.com/Zeal-Operating-System/ZealOS): 32-bit colour and variable resolution, but it changes more of the system.

Record anything we borrow in [THIRD-PARTY.md](../THIRD-PARTY.md).

## Still to decide

- What size should old programs appear at: enlarged to fill the screen, or in a window?
- Do existing text windows stay on the 8x8 grid inside the new windows? Keeping it is much less work.
- Is the old BIOS start still worth supporting beyond 640x480?

