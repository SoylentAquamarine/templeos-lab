# Hardware drivers: plan

Goal: let TempleOS use sound cards, and later other devices, in the way TempleOS already does things. Small HolyC files, compiled from source, no separate driver format.

Branch: `drivers/foundation`. Tested on 25 December 2026 in VirtualBox 7.2.8 on TempleOS 5.03.

## What TempleOS has now

- The kernel can read and write PCI settings (`PCIReadU16` and others in `Kernel/PCIBIOS.HC`).
- `PCIRep` in `Adam/DevInfo.HC` lists PCI devices by name. Nothing connects a device to a driver.
- Built in: PS/2 keyboard and mouse, IDE disks and CDs, plain VGA, PC speaker, serial ports.
- All sound goes through one kernel function, `Snd`, in `Kernel/KMisc.HC`. It plays one square wave at a time.

## The design

```
your program  ->  sound functions  ->  driver (SB16, AC97 ...)  ->  hardware
                                          ^
                HwBus: finds devices and gives each one to a driver
```

- `HwBus.HC` keeps two lists, devices and drivers. A driver registers itself with `HwDriverAdd`, saying which devices it wants. `HwScan` finds devices and asks the matching drivers in turn. The first to say yes gets it.
- **PCI cards are found by scanning.** Each has a maker and model number.
- **Old ISA cards can't be listed.** A driver has to look for its own card. **The Sound Blaster 16 is one of these**, so it doesn't appear in a PCI scan.
- What programs use is called `Sound` (`Sound.HC`). The layer under it starts with `Hw`, because `Drv` already means a disk drive in TempleOS.
- It is an add-on, loaded by the Adam task. The kernel is unchanged, so going back is easy.

## Working now

Tested on 25 December 2026 with `tools/sound-test.sh`. It plays tones in TempleOS, records what the emulated card puts out, and measures the recording.

| Test | Sound Blaster 16 | AC97 |
|---|---|---|
| Found and matched to its driver | Yes: port 220, IRQ 5, DMA 5 | Yes: 8086:2415, IRQ 11 |
| 440 Hz tone | 440.0 Hz | 440.0 Hz |
| Two tones at once, 440 and 660 Hz | Both | Both |
| 1000 Hz square wave | 999.9 Hz | 999.9 Hz |
| Tone while the processor is busy, 7 seconds | No gaps | No gaps |
| Silent before and after | Yes | Yes |

![Report with the Sound Blaster 16 on the left and AC97 on the right, before AC97 had a driver](report.png)

Only VirtualBox's emulated cards have been tested, no real ones. The old PC speaker beeps don't use the cards yet.

```c
Adam("#include \"T:/Drivers/MakeDrivers\";");   //Load the drivers once
HwRep;                                         //List devices
I64 v=SoundTone(440.0);                           //Start a tone
SoundOff(v);                                  //Stop it. SoundOff; stops all
SoundPlay(samples,frames);                        //Play recorded sound
```

## Steps

1. ~~Bus scan, driver list, report~~
2. ~~Find the Sound Blaster 16~~
3. ~~Play a tone on the Sound Blaster 16~~
4. ~~Steady playback, and a mixer for 8 sounds at once~~
5. ~~AC97~~
6. Send the old `Snd` beeps through the card as square waves, so existing games and hymns work unchanged. **Steve decides first**: it probably needs a small kernel change, because the kernel calls `Snd` directly.
7. Intel HD Audio, which most real PCs have used since about 2005. A setting to choose the card when there are two.
8. Video cards: a separate plan. Any change there meets the desktop branch.

Before each merge: rerun the 18 programs in `docs/COMPATIBILITY.md`.

## Who changes what

| Branch | Files |
|---|---|
| `experiment/classic-desktop` (ChatGPT) | `desktop/`, `tools/build_reader.py`, `tools/classic-boot.*` |
| `drivers/foundation` (Claude) | `drivers/`, `settings/`, `network/`, `ROADMAP.md`, `tools/net*`, `tools/drivers-test.sh`, `tools/sound-test.sh`, `tools/drivers-view.py`, `tools/drivers-vnc/` |

Shared, so agree first: `README.md`, `tools/redsea_iso.py`, and the VM's start-up file `C:/Home/Once.HC`. That file is where the two will meet: the desktop starts from it, and the drivers will need one line in it. Add that line when merging, not before.

## Learned the hard way

- **HolyC does `>>` and `<<` before `*`.** `a*b>>8` means `a*(b>>8)`. Use brackets.
- The Sound Blaster can only read memory below 16 MB, and TempleOS hands out memory from higher up. Its buffer is at 0x80000, which was unused after start-up when we looked.
- Interrupt code must use integer math only.

## Testing

`tools/drivers-test.sh` runs on the Arch laptop. It uses its own VM, `TempleDrivers`, cloned from the unmodified `rebuilt-stock` snapshot, and never touches TempleOS or TempleClassic. Copy `drivers/` to `~/drivers-src` first. It tests each sound card and saves screenshots.

`tools/drivers-view.py` shows that VM's screen to the Roku hub on the same laptop, on port 18096. It is view only, and only that laptop can reach it.

To use that VM from a browser at home, open port 6081 on the Arch laptop (`/vnc.html`). The systemd user units are in `tools/drivers-vnc/`. There is no password, so anyone on the home network can use it. The VM has no network of its own.
