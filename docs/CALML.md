# CalML and the new Control Panel

Steve's direction, 31 December 2026. **Part of the core system, at the end of it:** after ring 3 and the video work, before the browser, the development section and the games ([ROADMAP.md](../ROADMAP.md), 16b). Nothing here is built yet.

![An idea of the look: the Control Panel, and the Keyboard and RAM disk windows](img/calml-idea.png)

*A drawing to talk about, not a screenshot. The pictures are placeholders.*

## What Steve wants

- **A Control Panel like Windows 95's:** one window with large icons, one for everything
- **Real windows behind the icons.** Today the Keyboard window is "like a shell around a DOS, when actually what I want is a Windows": a proper frame, and inside it a white page with console letters
- **The look and feel to aim for:** KDE around 2002, switched to its Windows 95 look. "The basic look and functionality"
- **The controls only change text in a text file.** The settings stay readable and can be changed by hand
- **A small markup language of our own** for what is inside these windows. Its name: **CalML**, the Calico Markup Language
- **The RAM disk gets a page:** drive B, left over from TempleOS, "is a tool, and that's kind of cool"

## The look

KDE 3 came out in April 2002. Its widget style was called "MS Windows 9x" and its window frame "Redmond". Look at pictures of those two and of Windows 95's own Control Panel; copy the way they work, not the artwork.

- **Inside a window: gray, with the smooth desktop font.** No console letters, no white page, no links to click on
- Raised buttons, sunken text boxes, thin group boxes with a name, tabs along the top
- Bottom row, always the same: **Defaults** at the left; **OK**, **Cancel** and **Apply** at the right. Apply stays gray until something was changed
- Frame, shadow and title bar as in [WINDOW-STYLE.md](WINDOW-STYLE.md). Every color from the theme table ([THEMES.md](THEMES.md)), so all schemes work, Hot Dog Stand too
- Everything can be reached with Tab, the arrow keys, Space and Enter. Esc is Cancel
- **Our own icons and names.** Nothing drawn by Microsoft, KDE or GNOME

**Taken from KDE, as a suggestion:** icons in a few groups with a heading, and a Find box that also knows what is inside the pages. "Repeat" finds Keyboard. Without them it is Windows 95's plain window; Steve decides when he sees it.

## How it fits together

```
Keyboard.CML  ->  the window  ->  C:/etc/Settings.TXT  ->  the keyboard
(what it shows)   (drawn by        key_repeat=3            (told that the
                   the toolkit)                             value changed)
```

1. **A page** is a short CalML file in `C:/System/Panels`. It says which controls there are and which setting each one changes
2. **The list of settings** says for each setting its file, kind, lowest and highest value, normal value, and who may change it. One place, used by the pages, by the start-up and by everything else
3. **The settings files** stay as planned: `name=value`, one on a line ([CONTROL-PANEL.md](CONTROL-PANEL.md#where-settings-are-stored))
4. **The part that uses the setting** is told that it changed

Most pages then need no code at all. Somebody who wants a new page writes a text file.

## The language

One thing on a line: what it is, its words in quotes, then `name=value` for the rest. `#` starts a note. No brackets, no closing tags, no positions in dots: the window arranges itself, so it fits every font and screen.

```
# C:/System/Panels/Keyboard.CML
calml 1
window "Keyboard" icon=keyboard group=everyday
find "typing repeat held key layout"

tab "Typing"
group "When you hold a key down"
slider "Repeat" set=Settings/key_repeat low="Slow" high="Fast"
try "Try it here"

tab "Layout"
list "Keyboard layout" set=Settings/key_layout
```

```
# C:/System/Panels/RamDisk.CML
calml 1
window "RAM disk" icon=ramdisk group=system
find "drive B memory fast temporary"

text "Drive B lives in memory. It is very fast, and everything on it is gone when the computer restarts."
slider "Size" set=Settings/ramdisk_mb low="Off" unit="MB"
show ramdisk.memory
```

And their lines in the list of settings, `C:/System/Panels/Settings.LST`:

```
# file/name           kind    lowest highest step normal who    when
Settings/key_repeat   number  1      3       1    3      person now
Settings/ramdisk_mb   number  0      256     16   64     admin  restart
```

`key_repeat` exists today. `key_layout` and `ramdisk_mb` don't yet.

### The words

| Word | What it is |
|---|---|
| `window`, `tab`, `group` | The frame, a tab, a box with a name. A new one ends the one before |
| `row` ... `end` | Things beside each other instead of under each other |
| `text` | A line or paragraph to read |
| `slider`, `number` | A value between two ends; a value with small up and down arrows |
| `check` | On or off |
| `choice` | One of a few, with round buttons |
| `list` | One of many, folded up |
| `edit`, `password` | A line to type in; one that shows dots |
| `color`, `font`, `file`, `folder` | Opens the shared window for choosing one |
| `button` | `do=NAME`: something from a fixed list, such as `sound.test` |
| `show` | A value or small drawing that the system supplies: memory in use, a cat to try the double-click on |
| `try` | An empty box to test typing in |
| `find` | Words for the Control Panel's Find box |

Extra on any of them: `when=has.trackpad` (only there when it makes sense), `help="..."` (the bottom line when the pointer rests on it).

**Start with** `window`, `tab`, `group`, `text`, `slider`, `check`, `choice`, `list`, `button`, `show`, `try` and `find`. The others come when a page needs them.

## Rules

- **CalML is only text. It is never compiled and never run,** also not with a mistake in it. It can't hold code, and a `button` can only name things from the fixed list
- **A page can't change what it isn't meant to.** The limits come from the list of settings, never from the page. A page that belongs to a program can only reach that program's own settings
- **Settings with `admin`** ask for an administrator once there are accounts (13)
- A word or a value it doesn't know: that line is left out, with a message in Messages. The rest of the page still opens
- **You see it at once; Cancel puts it back.** OK and Apply write the file. A setting with `restart` says so beside it
- Something that could lock you out, such as the screen size, undoes itself unless you confirm it
- Files are written the safe way: the new one first, then swapped
- **Changing the text file by hand must work too.** A value outside its limits is ignored, and the page shows what is really in use
- The reader is attacked with broken pages like the ring 3 command line ([shell_fuzz.py](../tools/tests/shell_fuzz.py)), because pages may come from strangers later

## The RAM disk page

Later also: running the system from memory, and choosing which parts are kept there (Steve, 31 December 2026). See [File systems](../docs/ROADMAP-BACKGROUND.md#file-systems) in the roadmap.

Today drive B is 64 MB on every computer, fixed when CalicOS is built (`0x20000` blocks in `tools/SelfBuild.HC` and `OSInstall.HC`). It takes the memory at the start even when it is empty.

- [ ] The kernel makes it before the settings are read. So it has to be made later, or its size has to come from a place the start-up can read that early
- [ ] Never more than a quarter of the memory CalicOS can use, whatever the file says
- [ ] Check first what stops working without a drive B, before "Off" is offered
- [ ] Making it smaller loses what is on it. That is no problem at a restart, and the page says so

### Video memory as a disk

Steve, 31 December 2026: "An area in the configuration for video RAM disk. Just because it's cool and just because we can run it, I want to enable using video RAM as storage." A tab of its own on this page.

It is an old trick on Linux: a graphics card shows its memory to the processor at an address, and what the picture doesn't use can hold files ([how it's done there](https://wiki.archlinux.org/title/Swap_on_video_ram)). No driver for the chip is needed for that part.

- [ ] The tab shows each graphics card, its memory, how much the screen uses, and how much could become a disk. Off until someone switches it on
- [ ] **A drive of its own,** next to the RAM disk, with CalicoFS on it. Never part of the ordinary memory: no programs, no system
- [ ] **Not the part the picture uses,** nor what the firmware or a larger screen mode needs. The size of the memory is not always what the address window shows, so test it before use: write, read back, and look for the same memory showing up twice
- [ ] **Reading is slow.** Writing goes well, reading back can be as slow as 1 to 10 MB a second on Linux. Measure both on this computer and show them on the page. Then it's fun to have and honest
- [ ] Gone at a restart, and when the screen mode changes it must stay whole or say that it is gone
- [ ] **What to expect here** *(from the parts list, not tried)*: the MacBook's GeForce 9600M GT has memory of its own, so it is the real test, but it may be asleep while the other chip draws. The HP's Radeon sits in the processor and borrows ordinary memory, so there it gives back what the firmware had set aside. The same for the MacBook's 9400M
- [ ] First in QEMU, whose video card can be given more memory than the screen needs

## Steps, in order

Each one can be tried by itself.

1. [ ] **The controls,** in the shared toolkit (roadmap 10): button, slider, check box, round buttons, list, group box, tabs, text box, in the look above. With the page that shows every part
2. [ ] **The list of settings** and one shared set of functions to read, check and write them (roadmap 12)
3. [ ] **The CalML reader,** and the window that arranges itself. Tested with good, broken and hostile pages
4. [ ] **The first page: Keyboard.** Then stop and let Steve look at it on a real computer. The others follow its pattern
5. [ ] **Mouse** and **RAM disk**
6. [ ] **The Control Panel window** with large icons. It fills itself from the files in `C:/System/Panels`
7. [ ] **All other pages,** one by one. Those that need a drawing of their own, such as Themes and Taskbar, put it in with `show`
8. [ ] **Take out the old text pages** (`SetMenu` in `src/System/Settings/Settings.HC`) when nothing uses them
9. [ ] **A guide with examples** in Help, so anyone can write a page

**Later:** programs of our own can describe their windows in CalML too, not only settings. Don't build that now, and don't close the door on it.

**Done means:** no page in the Control Panel shows console letters, every setting in the list has a control, each page works with the mouse and with the keyboard alone, and it was looked at on the HP and the MacBook, at 640x480 and on a large screen.

## The name

CML would have been shorter, but it is the Chemical Markup Language. "CalML" was once a [working title at Berkeley](https://ptolemy.berkeley.edu/projects/embedded/caltrop/CalXML.html) for something unrelated. One web search on 31 December 2026 turned up no other use. The files end in `.CML`, because short endings are the custom here. **Open:** `.CML` is also what chemistry files use; `.CAL` would avoid that.
