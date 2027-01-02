# What still runs in ring 0

A list, made on 31 December 2026 by reading the source. Nothing here is decided. Ring 0 is the part of the system without walls: what
runs there can change everything. The goal is that only the kernel, the drivers and the compiler run there ([roadmap](../../ROADMAP.md) 16a).

## Programs

| What | Why it is still there | What has to come first |
|---|---|---|
| 109 of the 152 examples in `C:/Programs/Examples`, and `System/Tests` | They show and test the system itself: [each with its reason](#the-examples) | Nothing for most. Some need what ring 3 doesn't offer yet |

### The examples

Each of the 152 was started in ring 3 and, where that worked, compared with how it was before: its text, its pictures, a few keys and the mouse.
43 do the same there, so they run there since 2 January 2027, from Files and with F5 (`PW_EXAMPLES` in `DocPopUp.HC`).
`MsgLoop` and `RandDemo` came last: of a link in printed text, a program in ring 3 shows the words. If one is changed and
then needs more, it says so, and the question for full rights comes, as with a person's own program.

What is different for those: when one has ended, its functions aren't there at the prompt. With `#include` at the prompt with full rights
everything is as before.

109 stay:

| Why | Which |
|---|---|
| Uses assembler with addresses that are only known when it is loaded. In ring 3 only constants can be there | `Asm/AsmAndC1`, `Asm/AsmAndC2`, `Asm/AsmAndC3`, `MultiCore/MPRadix`, `Progress` |
| Shows something at the prompt or in the debugger after it has run: the machine code of a function, the registers, names for addresses | `Carry`, `DbgDemo`, `Directives`, `Lectures/NegDisp`, `Lectures/MiniCompiler`, `LastClass` |
| Shows what the compiler does: its warnings (`Option` in a source is a command of the program. In ring 3 it runs after everything is compiled, too late for a warning), its own functions, `#exe`, parts of a class with their notes | `ClassMeta`, `CompileDemo`, `Graphics/Cartesian`, `ParenWarn`, `SortFileDemo/F64FileSort`, `Templates/Lex1`, `TimeIns`, `DolDoc/DefineStr`, `DolDoc/UnusedDefine` |
| Names its own constants in its menu. The system reads the menu of a program in ring 3 and takes only names it knows. No other program does this: a number does the same, as in Calico Music (`ChgDir(MSG_CMD,1);`) | `PullDownMenu` |
| Gives variables start values that are worked out while compiling, or makes its own stack larger | `GlblVars`, `StkGrow` |
| Makes documents of its own, or changes the one of its window. A program in ring 3 has none. Text for the window lets only colors pass, no buttons or moving cursor, and of a link only the words | `DolDoc/CallBack`, `DolDoc/ClickCallBack`, `DolDoc/CursorMove`, `DolDoc/Data`, `DolDoc/FileRead`, `DolDoc/Form`, `DolDoc/MenuBttn`, `DolDoc/MenuSprite`, `DolDoc/TextDemo`, `DolDoc/TreeDemo`, `Dsk/DataBase`, `Dsk/FPrintF`, `Graphics/FontEd`, `MagicPairs`, `RevFileDemo/Rev`, `Snd/MorseCode`, `SortFileDemo/F64FileGen`, `Spy`, `Templates/Util2`, `ToHtmlToTXTDemo/HtmlGen`, `ToHtmlToTXTDemo/ToHtml`, `ToHtmlToTXTDemo/TXTGen`, `WebLogDemo/WebLogRep`, `WebLogDemo/WebLogScramble` |
| Puts a picture in its window's document (`Sprite`) | `Graphics/Blot`, `Graphics/EdSprite`, `Graphics/SpritePut`, `Graphics/SpritePutExt`, `Graphics/SpriteRaw`, `Graphics/SpriteText`, `Snd/ASCIIOrgan`, `Snd/WaterFowl` |
| Changes a letter of the font that all windows use. In ring 3 a program has its own copy, for what it draws (`CharDemo`), and it stays so | `ExtChars` |
| Asks with a window that ring 3 doesn't offer: a color, a number, a date, yes or no | `Graphics/Doodle`, `Graphics/Lattice`, `Graphics/LightTable`, `Graphics/Speedline`, `InFile/InPopUp`, `Prompt` |
| Types or moves the mouse for other programs | `InFile/InSetIP` |
| Reads or changes what belongs to the whole screen: its colors, letters, grid, wallpaper, pictures of it, the list of windows in front | `Graphics/CharAnimation`, `Graphics/Grid`, `Graphics/Palette`, `Graphics/PoleZeros`, `Graphics/ScrnCapture`, `Graphics/WallPaperCtrl`, `Graphics/WallPaperFish`, `Graphics/WinZBuf` |
| Draws on the system's own layers, or uses colors or view controls of the system | `Graphics/Hanoi`, `Graphics/PanText`, `Graphics/Shading`, `Graphics/SunMoon` |
| Writes to the screen's memory or to ports | `Asm/AsmHelloWorld`, `Graphics/Balloon`, `Lectures/GraphicsCPULoad`, `Lectures/MiniGrLib`, `Lectures/ScrnMemory` |
| Uses several processors. A program in ring 3 has one | `Graphics/Transform`, `MultiCore/LoadTest`, `MultiCore/Lock`, `MultiCore/MPAdd`, `MultiCore/MPPrint`, `MultiCore/Palindrome`, `MultiCore/Primes`, `Templates/MultiCore1` |
| Interrupts, devices and ring 3 itself | `Lectures/InterruptDemo`, `Lectures/PCIInterrupts`, `Lectures/Ring3`, `MultiCore/Interrupts` |
| Reads the disk below the files, or uses the system's list of drives | `Dsk/BlkDevRep`, `Dsk/DskRaw`, `Dsk/SerializeTree`, `Dsk/UnusedSpaceRep` |
| Shows the system's memory | `MemDemo` |
| Names the processor and measures it (`CPURep`) | `Lectures/AndNotMod`, `Lectures/FixedPoint`, `Lectures/FixedPointAdvanced`, `Lectures/Optimization` |
| Goes through the system's dictionary. Ring 3 gets one word at a time | `PhoneNumWords`, `SuggestSpelling`, `WordSearch` |
| Keeps lines in the system's own registry, to be run at the next start (`Once`), or takes a value as the result of `RegExe`. In ring 3 that is always 0, without a word. Nothing else uses it: saved variables, as in `Templates/Registry1`, work | `OnceDemo`, `RegistryDemo` |
| SQLite is in the system's own task | `Sqlite` |
| Only defines functions, to be used at the prompt afterwards. Those would be gone | `Templates/ODE1`, `Templates/Util1` |

A test keeps the list complete: `tools/tests/ring3_examples_vm.py`.

## Places where code from a person starts

| What | Why it is still there | What has to come first |
|---|---|---|
| The terminal with full rights, the console, and the prompt that is left when a program ends | What is typed is compiled and run with full rights. The usual terminal is in ring 3 since 1 January 2027 ([how](COMMAND-LINE.md)) | Accounts (13) for the first. The two others: a decision |
| F5 on a source of the system or one of the examples above, and F5 with a yes to full rights | Everything else goes to ring 3 since 1 January 2027 (`ProgSystem`) | Nothing more |
| Macros in the system's own documents, when clicked, and in others after a yes | All others run in ring 3 since 2 January 2027 ([how](../PROTECTION.md#documents-that-start-something)) | Nothing more |
| Commands over SSH | They are compiled in ring 0. Updating and testing use this | Accounts (13). Then ring 3 for people, and ring 0 only for the Owner |
| The start files in `C:/Home` (`HomeSys.HC`, `Once.HC`, `HomeKeyPlugIns.HC`) | They run in ring 0 at each start. A ring 3 program can't write them, but a person can put anything in | Settings in text files instead of code |
| `#exe` in a source | It runs while compiling, in ring 0. It is refused for ring 3 programs already | Nothing for those. It stays for building the system |

## Parts of the system that look like programs

Files, the editor, Settings, the Task manager, the reports, the Start menu, the taskbar, the cat, AutoComplete, the
install and update programs, and the SSH server. They share memory with the system and call it directly. Some read files or network
data from strangers, so a mistake in them counts most:

1. The SSH server and the network code read what comes from outside
2. The document reader and the unpacker read every file that is opened

The Packet viewer, which reads packets of others, runs in ring 3 since 2 January 2027
([how](../PROTECTION.md#the-packet-viewer-behind-walls)).

Each needs a decision: a part of the system that stays, or a program that moves. A program that moves needs calls for what it shows
(lists of tasks, settings), only to read, and only after a yes.

The Task manager (`Ring3/TaskMgr.HC`) and the reports (`Settings/Reports.HC`) stay in ring 0, looked at on 2 January 2027:

- They open no file and read nothing that comes from outside. What they show is the system's own lists, and a person can only choose a line
- The Task manager can end any task. As a program it would need calls that list every task and end one. Then there would be a way from ring 3
  to end other programs, which doesn't exist today, for a window with few lines of code
- The reports are mostly `CPURep`, `DrvRep`, `MemRep` and `UsbRep`, which go through the system's memory, folded away under Details. A
  program in ring 3 has no document of its own, so the folding would be lost

SQLite (`Sql()`) is loaded into the system's own task, so it runs in ring 0 for everyone who uses it. It has to be loaded into each program
instead, or answer requests from a task of its own.

## Stays in ring 0

The kernel, the drivers and the compiler. The compiler reads sources from strangers, so mistakes in it count too.

## The missing calls

Each check is made in the kernel, and nothing the program says is believed.

**A. More sources while a program runs.** Done: [More sources while it runs](README.md#more-sources-while-it-runs). To The Front uses it.

**B. A file or folder that the person picked, and C. Save where the person says.** Done: [Files that the person picks](README.md#files-that-the-person-picks).
The music player and OldDisks use them. Calico Music too, and its songs run as [programs without rights](README.md#songs).

**D. A stream of sound.** Done: [Sound that is made while it plays](README.md#sound-that-is-made-while-it-plays). The music player uses it.

## An order that would work

1. Call A: done. It freed To The Front, the last game
2. Calls B, C and D: done. They freed the music player, OldDisks and Calico Music, the last programs
3. Macros in documents: done, except the system's own
4. The usual command line, F5 and Files: ring 3 unless it is the system
5. Accounts, then SSH and the start files
6. The examples: done, [the list](#the-examples)
7. Then ring 0 is closed to applications
