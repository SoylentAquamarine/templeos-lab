# Control Panel and Start menu: small applets

Steve's direction, 28 December 2026: everyday basics like Windows 95 or KDE. A Start menu, a Control Panel, and a small interactive window for each thing you can change.

Built with the shared toolkit, in the [standard window](WINDOW-STYLE.md).

**Since 31 December 2026: how the pages look and how they are made is in [CALML.md](CALML.md).** Where the two differ, that one counts.

## Order

Steve's order, 28 December 2026. Each step needs the one before it:

1. The folder layout is in place
2. Every setting is moved out of the code and the Home folder into a file in `C:/etc`, or in the person's own `Config`
3. Each setting gets a control in an applet
4. Each applet is listed in the Control Panel

- [ ] For step 2, make a list of **every** setting: name, file, allowed values, normal value, and which applet will show it. Finished when no setting is without a file, and later when none is without an applet

## What is wrong today

Double-clicking Mouse opens a text page with lines to choose from (`SetMenu` in `src/System/Settings/Settings.HC`). It works, but it looks and feels like a text browser. All of these pages are replaced by real windows with controls.

## What every applet does

- One small window, one subject, one file of code
- Real controls: sliders, check boxes, lists, buttons. No typing where a click will do
- **You see the effect at once**, and **OK** keeps it, **Cancel** puts it back, **Defaults** returns to normal
- A change that could lock you out, such as screen size, undoes itself unless you confirm it. Display already works this way: it tries a size for one start, then asks whether to keep it
- Works with the keyboard alone too
- Shows the real state, not only what was asked for
- Opens from the Control Panel, from the Start menu, and by right-clicking the thing itself

## The mouse applet, as the example for the rest

- [ ] Pointer speed: a slider, felt while you drag it
- [ ] Double-click time: a slider, with a picture to test it on
- [ ] Left-handed: swap the buttons
- [ ] Pointer size, and black or white
- [ ] Wheel: how many lines a turn scrolls
- [ ] Trackpad, only when there is one: tap to click, two-finger scrolling

When Steve is happy with this one, the others follow its pattern.

## The applets

| Applet | Controls |
|---|---|
| Mouse, Keyboard | As above. Repeat speed and layout |
| Display | Size, colours, wallpaper, screen saver |
| Themes | Color schemes, your own colors, background ([THEMES.md](THEMES.md)) |
| Look | Fonts |
| Taskbar | Which side of the screen, hide when not used, lock in place |
| Sound | Volume, test, which card |
| Date and time | Clock, time zone, time server |
| Network adapter | Address, name servers, status |
| Networking | Other computers, their people, shared folders. See [SHARING.md](SHARING.md) |
| Firewall | What may go in and out |
| Users | People, passwords, pictures |
| Programs | What is installed, remove |
| Disks | Space, check, format |
| Task manager | Programs, services, cores, memory |
| RAM disk | How large drive B is, or off ([CALML.md](CALML.md#the-ram-disk-page)) |
| Hardware | Every device and its driver |
| Power | Restart, switch off, sleep later |
| About | Version, memory, processor |

An applet appears only when the part behind it works.

## The Start menu

A first version exists. To add: Programs and Games filled from their folders, Documents, Control Panel, Find, Help, Run, the user's name, Lock, Log out, Shut down. Right-click the taskbar for its own settings.

**Programs is to be rearranged** (Steve, 31 December 2026). Today it is one long list of 17, Solitaire and Minesweeper stand beside the tools, and Games opens a list of files instead of a menu. It becomes groups that open to the side, and every game is inside Games, started with one click.

*A suggestion for the groups, for Steve to change:*

| Group | In it |
|---|---|
| Accessories | Command Prompt, Files, Search, Eyes |
| Games, an entry of its own below Programs | Solitaire and Minesweeper, and every new game of ours |
| Demos, an entry of its own below Games | Everything Terry made, by its proper name, in Games, Programs and Examples (Steve, 2 January 2027). In smaller groups if a list doesn't fit the screen |
| Music player, Welcome guide | No groups: there is only one of each now |

The menu is made of links in folders, one folder for each group, as in Windows 95: a program that is installed adds its link, one that is removed takes it away, and a person can rearrange their own. What a link is comes with the desktop design; Steve wants to talk about that first.

**The small icons beside the clock** (Steve, 30 December 2026: "basic stuff"). One rule for all: **an icon is there only when the thing itself works on this computer and is switched on.** Built as a list that a driver or program adds itself to: is it there, its picture, what a click does, and the line shown when the pointer rests on it. No more than these, so it stays tidy. All six chosen by Steve, who wants it to "look cool out of the box": so one hand draws them all, as one set in the style of the desktop icons, sharp at 640x480 and on a large screen:

| Icon | Shown when | Click | When |
|---|---|---|---|
| Speaker | A sound card works | Volume, mute | Now |
| Network, by cable | A network card works. Crossed out when the cable is out | Address, connected or not, network settings | Now |
| USB stick | A stick or disk is plugged in | Remove it safely, open it | With safe ejecting |
| Wi-Fi | A Wi-Fi card works. Bars for the strength | Networks nearby, connect, switch off | With the Wi-Fi driver. Takes the place of the cable icon when it is the one in use |
| Bluetooth | An adapter works | What is connected, pair, switch off | With Bluetooth |
| Battery | The computer has one | How full, how long | Macs: written, not tried on one. Others: with ACPI |

**The speaker beside the clock** (Steve, 30 December 2026: "Only if the sound is enabled"). Not built yet.

- A small speaker to the left of the clock, with more waves when it is louder. `SoundPic` in `SoundWin.HC` already draws one, too large for here
- **It is there only when CalicOS has a working sound card** (`sound_dev`) and sound is switched on. Otherwise no icon and no gap: the clock's neighbours close up
- Click: a small upright slider above it, with Mute below. Letting go gives a short tone, so people hear how loud it is. A click elsewhere or Esc closes it. The mouse wheel over the icon works too
- Double-click opens the Sound page. It is the same volume as there, saved the same way
- **Muted is not the same as switched off:** muted shows the speaker crossed out, so that it can be clicked again. Mute needs to be new: today's `Mute` stops only the beeps of old programs. It must silence everything and keep the volume for later
- Its pictures use the theme's colors, and stay clear on all 22

**Bluetooth beside the clock** (Steve, 30 December 2026): the same way, only when it works and is switched on. It comes together with Bluetooth itself, which doesn't exist yet: an icon that does nothing would be worse than none. So build the place beside the clock for **several** icons from the start: each one says whether it is there and what a click does.

**The taskbar on any side** (asked by Steve, 30 December 2026; in main since that evening). Drag an empty part of it to the top, left or right, and it stays there after a restart. Off to the side it is wider than high: buttons under each other, Start on top, clock at the bottom. The Start menu opens away from the edge. Full-size windows, icons and pop-ups use the space that is left, so **one function should give that space** and nothing may work it out for itself. It can be locked, so nobody moves it by accident.

## Where settings are stored

In text files. Today:

| File | Holds |
|---|---|
| `C:/etc/Settings.TXT` | Mouse, keyboard, sound and other simple values |
| `C:/etc/Network.TXT` | Network |
| `C:/etc/Firewall.TXT` | Firewall |
| `C:/VIDEO.TXT` | Screen size. The start-up loader reads it, so it stays there |

They are read as text and never run, and a value out of range is ignored. That stays.

- [ ] One format for all of them: `name=value`, one on a line, with `#` for notes
- [ ] One shared set of functions to read, check and write them. Applets never touch the files themselves
- [ ] Write to a new file first, then swap, so a power cut can't leave half a file. Keep the last good one
- [ ] A program is told when its setting changes, so nothing needs a restart
- [ ] System-wide settings in `C:/etc`, personal ones in the user's `Config` folder. See [the layout](../docs/ROADMAP-BACKGROUND.md#the-layout)
- [ ] Split `Settings.TXT` where a value is personal, once there are accounts. (The three files moved to `C:/etc` on 28 December 2026.) `VIDEO.TXT` stays where the loader looks for it

### Locking `C:/etc`

Decided by Steve on 28 December 2026: settings go in one place, as on Linux, so that files and folders can be locked one by one.

| What | Who can read | Who can change |
|---|---|---|
| `C:/etc`, most files | Everyone | Owner, through the Control Panel |
| `C:/etc`, secret files such as the user list and keys | Only the system | Only the system |
| `C:/System` | Everyone | Only updates |
| A person's own folder | That person | That person |
| `C:/Programs`, `C:/Games` | Everyone | Owner, when installing |

- [ ] The disk formats can't record owners or rights. So the rules are a list in `C:/etc/access.txt`, one line for each file or folder. The system checks it at every open, change, rename and delete. A rule for a folder covers what is in it, unless a file has its own
- [ ] Without a rule, the answer is no
- [ ] The list protects itself: only the Owner can change it
- [ ] The most important files get a checksum, so a change made from outside CalicOS is noticed
- [ ] **This only holds for programs in ring 3.** An old ring 0 program can go around it. So put the folder in place now, and the locks come alive with [ring 3](PROTECTION.md)

### Removing CalicOS's own registry

`~/Registry.HC.Z` is a file of Calico C code. Every read **runs** it (`RegExe` in `Adam/ARegistry.HC`), and part of it runs at each start. Anything that can write to it can take over the system.

1. [ ] Keep the function names (`RegDft`, `RegExe`, `RegWrite`), because many of the old games keep their best scores with them. Inside, they use the new text settings
2. [ ] The new reader accepts only simple values such as `F64 best_score=9999;`: numbers and plain text. Anything else is refused and logged. It never calls the compiler
3. [ ] Copy the values over once, then rename the old file so nothing reads it
4. [ ] **Remove "run once at the next start"** from the registry (`Once`, `AOnce`, `OnceExe`). `src/System/StartUp/Once.HC` still calls it at every start
5. [ ] `C:/Home/RunOnce.HC`, which our own updates use, has the same weakness. Move it to `C:/System`, and accept it only from an update by the Owner or over SSH
6. [ ] Test: put hostile code in every settings file. None of it may run

## Wanted: a part for remote control

Steve, 2 January 2027, on the questions in the roadmap. "We need to have a control panel section to enable and disable that type of stuff." Each kind (SSH, test worker, tools for Claude Code) with its own switch. Suggested: off for everybody who isn't in developer mode. Not started.
