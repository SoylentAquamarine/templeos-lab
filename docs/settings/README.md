# Settings

![The Settings folder](settings.png)

Type `Settings;`. Double-click an icon, or use the arrows and ENTER. ESC closes.

| Icon | What you can change |
|---|---|
| Mouse | Pointer speed, time for a double-click |
| Keyboard | How fast a held key repeats |
| Date and time | The computer's own clock |
| Hardware | Opens a second window with a picture of each device |
| Sound | Volume, beeps from old programs, test tone |
| Network | On and off, address, name servers, test. See [../network/README.md](../network/README.md) |
| Help | Opens the help pages. See [../help/README.md](../help/README.md) |
| About | Version, memory, processors |

An icon is there only if the thing behind it exists. Firewall and encryption get theirs when they are built.

## The files

| File | Job |
|---|---|
| `IconWin.HC` | The window with icons. Settings and Hardware both use it |
| `Settings.HC` | The folder itself, saved values, small menus |
| `Basics.HC` | Mouse, keyboard, clock, About |
| `../../src/System/Drivers/HwWin.HC`, `SoundWin.HC` | Hardware and Sound |
| `../../src/System/Network/NetWin.HC` | Network |

`src/System/Drivers/MakeDrivers.HC` loads these first. On the disk, the folders `Settings`, `Drivers`, `Help` and `Net` must be next to each other.

## Adding an icon

```c
SettingAdd("Firewall","What may go in and out",&FwPic,&FwOpen,&FwStatus);
```

- `FwPic(dc,x,y,data)` draws a picture, 64 by 40.
- `FwOpen(data)` runs on a double-click.
- `FwStatus(st,data)` writes at most 14 characters below the name. Leave it out if there is nothing to say.

The picture and status functions run many times a second in the window manager. Keep them short.

## Decisions, and why

| # | Decision | Why |
|---|---|---|
| 1 | Each part adds its own icon | Nobody has to change a central list, and there are no icons for things that don't exist |
| 2 | Saved values are numbers in `C:/etc/Settings.TXT`, read as text and never run | A damaged file can't run code. A value out of range is ignored |
| 3 | "Close" is the first line in every menu, and marked | In CalicOS, ESC chooses the marked line. Otherwise ESC could switch the network off |
| 4 | Date and time sets the clock chip | CalicOS always shows that clock. Its time zone setting changes the time you see only when the clock keeps UTC (`clock_utc=1`), for a Linux on the same computer |

## Tested on 25 December 2026, in VirtualBox

- Every icon opens and closes, by keyboard. A real mouse double-click opened Sound.
- Hardware opens inside Settings and comes back.
- Mouse, keyboard and volume settings are still there after a restart.
- The clock moves by hours and days, also into another month and back.
- Not tested: a real computer's clock chip, how the pointer speed feels, a full-width window.
