# The Command Prompt

**Asked for by Steve, 2 January 2027, 01:21.** A requirement for 0.1.5 since 2 January. Steps 1 to 5 are made. It is part of the core (roadmap 16f).

A plain window for files and programs, like DOS but much smaller. You type `dir` or `copy a.txt b.txt`, not a program. It is a new thing beside the terminal we have, which stays as it is and gets another name.

## What Steve said

- "I want a way to make it look more like it has just regular DOS. I don't want to really change a lot about it. But functionally, I don't want it to be as confusing as" the compiler
- "What if we actually had a different thing as the command window and used this thing as the under programming, just left it as the terminal shell and renamed it. But we created just a basic command prompt where you could issue commands for file copying and stuff"
- "You open it up and it's in the file system. It can read and write files, execute things"
- "Let's make the boot option for command prompt refer to that new command prompt, and let's use it like a DOS, but we'll just call it command prompt." "We have to write it in Calico C, of course"
- "A very limited command interpreter, but functional. And we'll add more stuff as we go"

Everything below is the planning chat's design, because he asked it to come up with the language. He can change any of it.

## The two windows

| Name | For | You type |
|---|---|---|
| **Command Prompt** (new) | Everybody: files and programs | `copy notes.txt D:\` |
| **Calico C Shell** (today's Terminal) | People who program | `Copy("notes.txt","D:/");` |

- "Terminal" goes from the menus. *The name Calico C Shell is a suggestion*
- Start > Command Prompt stands where Terminal stands today. The Calico C Shell moves to the Development group, Ctrl-Alt-T stays with it. *Suggestion*
- The one with full rights stays where it is, and is called Calico C Shell with full rights

## What it looks like

```
CalicOS Command Prompt, version 0.1.5
Type help for a list of commands.

C:\Home>dir

 Folder C:\Home

01/02/2027  01:20 AM    <DIR>          Notes
01/02/2027  12:58 AM             1,204 letter.txt
               1 file           1,204 bytes
               1 folder    12,400,111 bytes free

C:\Home>_
```

One colour on black, a plain font, a blinking underline. No links, no menus in the text, no flashing colours, no answer like `0.000003s ans=0x1`. The window around it is the standard one.

## The language

**One line is one command: a word, then what it works on, with spaces between.** No brackets, no semicolon, no quotes unless a name has a space in it.

- Capital letters don't matter, in commands or names
- `\` and `/` both work in a path. It shows `\`
- A name with a space goes in double quotes: `copy "my letter.txt" D:\`
- `*` and `?` work in names
- A choice is a `/` and one letter that stands alone, as in `dir /w`. So `/Home` is still a folder
- `.` is this folder, `..` the one above
- `command /?` and `help command` explain it, with an example

### The first commands

| Command | What it does |
|---|---|
| `dir` | Lists a folder. `/w` in columns, `/p` a page at a time |
| `cd` | Goes to a folder; alone, says where you are. `cd..` works without a space too |
| `C:` `D:` | Goes to another drive |
| `md` or `mkdir`, `rd` or `rmdir` | Makes a folder, removes an empty one |
| `copy` | Copies files. `/s` with the folders in it |
| `move`, `ren` | Moves, renames |
| `del` | To the Recycle Bin. `del` of several files asks once, with the number |
| `type` | Shows a text file. `/p` a page at a time |
| `edit` | Opens a file in the editor, or starts a new one |
| `find` | Finds files by name. `/t` looks for words inside them. The same search as Start > Search later ([plan](SEARCH-INDEX.md)) |
| `drives` | The drives, with name and free space |
| `cls`, `date`, `time`, `ver`, `mem` | As in DOS. `date` and `time` only show |
| `help` | The list, each in one line |
| `exit` | Closes the window |
| `shutdown`, `restart` | Through the graceful shutdown |
| `shell` | Opens the Calico C Shell |
| `desktop` | Only when there is no desktop: starts it |

Left for later, when somebody asks: files full of commands (like `.BAT`), `>` and `|`, settings and variables, `xcopy`, `attrib`, `format`, network commands.

### Running things

A word that isn't a command is looked for as a program: first in this folder, then in `C:\Programs`, `C:\Games` and `C:\Programs\Demos`. `.HC` needn't be typed. `solitaire` starts Solitaire. A path works as well.

It starts by the same way as a click in Files, so it runs behind the walls (ring 3) and asks the same questions. A file that isn't a program opens in what Files would open it with.

### When something is wrong

In plain words, with the name: `There is no command or program called "dri". Did you mean dir?` Never a compiler message, never an error number alone. The prompt always comes back.

## How it is built

- **In Calico C,** a small program of its own in `C:/System`. A table holds the commands: name, other names, the function, the help line. A new command is one line in the table and one function, and `help` and `/?` know it at once
- **What is typed is never compiled and never run as Calico C.** It is taken apart as text, and the parts go to the functions as plain strings. A name of a file can't do anything either (known problem 102)
- **The work is done by what we have:** `Copy`, `Move`, `Del`, the Recycle Bin, Files' way of starting things. `Ring3/Term.HC` already reads plain commands for the walled terminal; its checks are shared, not written again. Where one of them prints with links and colours, the prompt makes its own plain text from the data
- **The same rules about files as there:** keys and passwords stay closed, and so do the system's own folders. An existing file isn't replaced without asking. Since a person types here and no program can, `md` and a `del` of one file go without a question
- **No program can type into it.** Text that is pasted stops after each line that changes something, as it does in the walled terminal. Look at what is decided there first
- Arrow up for earlier lines, Tab for names of files, Ctrl-C stops a command
- It closes cleanly in the middle of a long copy, and says how far it got

## Starting the computer with it

Number 2 in the start menu, today "Command line, for experts", becomes **Command Prompt**: "No desktop". The whole screen is the prompt, and no desktop, taskbar or windows are loaded.

- It needs only the kernel, the disks, the keyboard and the editor. USB sticks that are put in get their letter
- Games and programs that need windows say so, and offer `desktop`
- `desktop` loads the desktop if that works cleanly afterwards, else it restarts into it and says so first
- **Two kinds of safe mode** (Steve, 01:24: "we could have safe mode with command prompt and safe mode with C shell"). One for everybody, one for repairs by experts. *Suggested menu:*

  | | |
  |---|---|
  | 1 | Start CalicOS |
  | 2 | Command Prompt, no desktop |
  | 3 | Safe mode with Command Prompt |
  | 4 | Safe mode with Calico C Shell |
  | 5 | Simple screen, if the picture is wrong |

  Today's 4, safe mode with a simple screen, needs a place too: safe mode could take the simple screen by itself when the usual one gives no picture, or it becomes number 6. The BIOS menu shows only three today and needs room for the new ones. The system reads these numbers in many places (`sys_boot_blk`), so the meaning and the number are better kept apart
- The words stand in several places: the drawn menu, the menu as text and the BIOS one, About, the help pages, the log
- **The prompt doesn't come up?** Then the Calico C Shell of today opens, and says why. Nobody may be left without any way in

## Steps

1. [x] The language: taking a line apart, the table, `help`, messages. Tested on the host (`tools/tests/test_prompt_lang.py`) and in QEMU with many lines, wrong ones and random ones too (`tools/tests/prompt_vm.py`, parts `lang` and `fuzz`)
2. [x] The window with `dir`, `cd`, `type`, `cls`, `drives`, `ver`, `exit`: only reading. Also `C:`, `date`, `time`, `mem`. Tested in QEMU (`prompt_vm.py`, part `window`); not on the HP or the MacBook
3. [x] What changes files: `copy`, `move`, `ren`, `del`, `md`, `rd`. Full disk, disk without writing, names beyond ASCII, stick pulled out in the middle. Tested in QEMU (`prompt_vm.py`, parts `change`, `stick`, `window`); not on the HP or the MacBook
4. [x] `edit`, `find`, and running programs. Tested in QEMU (parts `change` and `window`). That the editor's and a program's windows open was only looked at in a picture; not every kind of file was opened
5. [ ] The start menu's number 2 and both kinds of safe mode, from UEFI and BIOS, on SATA, NVMe and USB
6. [x] Today's Terminal gets its new name everywhere, with menus and help. Tested in QEMU (`term_vm.py` and the help check); not on the HP or the MacBook, and not in VirtualBox
7. [ ] A help page, an attack (names with quotes, `$`, very long lines), then the HP and the MacBook. The page and the attack are done and tested in QEMU (`prompt_vm.py`, part `attack`); the HP and the MacBook are not done

## As built: steps 1 and 2

The code is in `System/Prompt`: `Screen.HC` (the text, as plain letters in memory), `Language.HC` (a line taken apart, the table, `help`), `Commands.HC` (what the commands do) and `Window.HC` (drawing and typing). `StartUp/Once.HC` loads it after ring 3's `Host.HC`. For now it starts with `CmdPrompt;`, typed in the terminal. A new command is a function and a `CmdpAdd` line.

Decided while building. Any of it can change:

- The prompt runs in ring 0 and draws its own letters, so nothing on the screen is a document command. Which paths may be used is asked of the walled terminal's checks (`R3ShellAbs`, `R3TermFiles`), not written again
- Names that CalicOS itself can't use (with `;`, `+`, `=`, `~` and a few more) are not listed and can't be typed, as in the walled terminal, even if another system made them
- A path can be 120 letters long at most, the walled terminal's limit
- `cd D:\Music` goes there, drive and all. `C:` goes back to the folder last used on that drive, and `D:letter.txt` is seen from there
- `dir` shows folders first, then files, by name. Hidden files are left out unless named. `*.*` means everything
- `cd..`, `cd\`, `dir/w` and `type/p` work without a space. Only `cd` and `dir` take a path on like that; any command takes a choice such as `/w`. `del\x` is a path
- `ls`, `cat`, `clear`, `quit`, `pwd` and `more` get a "Did you mean"
- `type` shows at most 16 MB. A `.DD`, `.HC` or `.HH` file is shown up to its first zero byte (pictures follow there); any other file with a zero byte "isn't a text file". `type` shows the commands of a document as the letters they are
- PageUp, PageDown and the mouse wheel look back over the last 1000 lines. The window has no scroll bar
- Tab completes names of files and folders, after `cd` only folders, with quotes where a name has a space

For step 5: `Host.HC` and `Term.HC` are not loaded in the command-line and safe modes of today. Their checks of paths have to be loaded there too, or be moved to a file of their own.

## As built: steps 3 and 4

`Changes.HC` has `copy`, `move`, `ren`, `del`, `md` and `rd`; `Open.HC` has `edit`, `find` and running things.

Changing files:

- Every path that is changed goes through the walled terminal's checks. A name beginning with `!` is never changed: to `Del` it means every file but that one. The Recycle Bin is left to its own window
- Replacing asks. `del` of one file and `rd` of an empty folder go to the Recycle Bin without a question. `del` of several files asks once, and a drive without a Recycle Bin, where it would be for good, always asks. The question is a small window where No comes first; Enter and Space mean No, and nothing typed or pasted ahead answers it
- `copy` and `move` of several files ask once, with the number that would be replaced. `ren` never replaces
- `copy folder there` copies the files in it; with `/s` the folder with all in it. It never merges into a folder of the same name. A folder with keys or passwords in it is not copied or moved
- The copying is the kernel's. On one drive `move` only moves the name; across drives it copies, compares and then removes
- What may not be changed is what the walled terminal may not: that includes files ending in `.HC`, `.BIN` or `.IN` right in `C:\Home`, and names there that begin like a start file (`Home...`, `Once...`, `Registry...`), folders too
- Ctrl-C stops between two files, and in the middle of a big one: the room of the unfinished file is given back, and it says how many were done

Pasting (Ctrl-V or Shift-Insert): the first line goes into the line being typed and waits for Enter. Of several lines only the first is taken, and a message says how many were left out.

`find`:

- `find words [folder]` looks for names from the folder we are in, or from the one given, and in the folders in it. The folder must have a `\` or `/` in it (`find letter D:\`), or it counts as a word
- Every word must be in the name, in any order; `*` and `?` make a word the whole name. The whole name comes first, then names that begin with it, newer before older. 500 are shown
- `find /t` shows the files that have every word, with the first three lines that have one. Files over 4 MB and files that aren't text are not looked into
- There is no index yet, so it walks through the folders. The search is one function (`CmdpSearch`) that Start > Search can use

`edit` and running things:

- Both open a window of their own; the prompt doesn't wait. A program runs as from Files (behind walls; with full rights only after the system's question), and its window stays until a key if it wrote something
- Files of the system, and its start files, are not started from the prompt, and `edit` opens only what may be changed
- A file that isn't a program opens in what Files uses: the editor (plain under `C:\Documents`), the music player, the old disk reader. A name with a comma is not given to the editor

`dir` says how many names it can't show. Free room that would take reading the whole table of a drive over 16 GB is not counted. The window keeps its menu row: the standard window has no way to leave it out for one window only.

## As built: step 5

The start menu is: 1 Start CalicOS, 2 Command Prompt, 3 Safe mode (with the Command Prompt), 4 Safe mode with Calico C Shell, 5 Simple screen, 6 Safe mode with a simple screen. The BIOS menu shows 1 to 4 (3 and 4 only where there is a safe partition).

- The kernel still gets 1, 2 or 3, so an older kernel is as safe with a newer loader. That the shell was chosen is said beside the number: a bit of the UEFI handoff (`LDRm_SHELL`), or the letters `CSHL` at physical 4F0 from BIOS. The kernel was not changed
- `StartUp/Once.HC` runs `StartUp/CmdStart.HC` under `try`. The command line of today stays behind the prompt. If the prompt doesn't compile, fails as it starts or doesn't draw itself within 15 seconds, its window goes and the Calico C Shell says why
- Without a desktop it loads the definitions of settings, the hardware bus and sound, and ring 3's host, which the checks of paths need. No device is looked for and nothing is started
- `exit` leaves for the command line behind. `desktop` restarts the computer, after asking. `shell`, `restart` and `shutdown` are commands too
- Without a desktop a pop-up window restarts the computer (an older fault, see the known problems). So the prompt asks in its own window there: only `yes` and Enter do it, and what was typed ahead is thrown away
- On a text screen (safe mode from BIOS) the prompt draws itself in letters, and it starts in `C:\Home` also when the system came from D
- Tested in QEMU (`tools/tests/boot_vm.py`): from UEFI and BIOS on SATA, on NVMe and USB from UEFI, and with the prompt and its start file broken on purpose. Not on real hardware, and not BIOS from NVMe or USB (`safe_vm.py` covers the shell there)

## As built: steps 6 and 7

- The Terminal is the Calico C Shell, and with every right "Calico C Shell with full rights" (in the System menu "C Shell with full rights": the help check reads a comma as the end of a name, and the longer title doesn't fit). All its functions, keys and links stay
- Command Prompt stands where Terminal stood: on the desktop's button and in the Start menu. The shell is under Start > Development, second. The desktop's right-click menu has both, and CalicOS Tools has a row for the shell
- If the prompt isn't there, what opens the prompt opens the shell
- The help page is `System/Help/CommandPrompt.DD`. The shell's page keeps the file name `Terminal.DD`, so that links to it hold

After a review of the code:

- `copy` and `move` of several files do nothing when two of them differ only by `.Z`: they would be one file
- `move` and `ren` don't give a file that isn't packed a name ending in `.Z`; `copy` packs it
- A file that appears while the question about replacing waits is not replaced
- A paste, or a name completed with Tab, that doesn't fit whole on the line is not put in
- `ren` that changes only capitals and fails half way puts the old name back, or says where the file is
- With `/p` a wrapped line is ended where the page is full
