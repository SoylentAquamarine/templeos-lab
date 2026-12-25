# Third-party program tests

Baseline results, so that any changed version of TempleOS can be compared with the original.

Tested 24 December 2026 on two unmodified systems: the TempleOS 5.03 install (`clean-install` snapshot) and the same source rebuilt by itself (`rebuilt-stock` snapshot). **Both gave the same result for every program.**

12 of 18 work, 1 loads but was not confirmed, 5 fail.

| Program | Source and commit | Result | What we saw |
|---|---|---|---|
| Hello World set | barrettotte/TempleOS-and-HolyC `727ac72` | Works | All three programs print correctly, including the assembly one |
| Tic-tac-toe (AI) | und3f/templeos-apps `33ebd47` | Works | Board drawn, move placed |
| HexView | und3f/templeos-apps `33ebd47` | Works | File picker opens. No file was opened in it |
| Holy Shoot | c6dy/holy-shoot `783e3a4` | Works | Playing, enemies firing |
| TempleCraft | Wircea/TempleCraft `9fd2c30` | Works | Main menu. No world was created |
| Temple Run | dzumq/TempleRun-in-TempleOS `6ea37eb` | Works | Played to Game Over |
| Cherub (Game Boy) | adolfoeliazat/cherub `277320c` | Works | Runs a public domain ROM |
| TOOM (DOOM) | Church-of-Templeos/TOOM `9d24014` | Works | Menu and episode list. No level was started |
| 3D viewer | JeffIrwin/temple-viewer `c25f28c` | Works | Bunny model drawn |
| Mal (Lisp) | bagnalla/holyc_mal `0a5bf35` | Works | `(+ 2 (* 5 8))` gives 42 |
| TempleShell | shawnanastasio/TempleShell `7468018` | Works | `help` and `ls` |
| Screenfetch | cia-foundation/TempleOS-Screenfetch `2d95f9e` | Works | Logo and system details |
| TempleTiler | bbielsa/TempleTiler `17c6cb9` | Not confirmed | Loads with no visible error. Its hotkeys were not tried |
| Minesweeper | Rion96/Minesweeper `036c4fd` | Fails | Compile error at the `sprites[]` list |
| Tic-tac-toe (Rion96) | Rion96/TicTacToe `aa21f58` | Fails | Compile error at the `sprites[]` list |
| Mega Man | MindIsTheArchitect/megaman `0f697f0` | Fails | Starts, but the graphics are vertical stripes |
| Julia | pcorey/julia-templeos `1726ad0` | Fails | `GrPalletteColorSet` is not defined in 5.03 |
| Mandelbrot | ProfJski/TempleOS `bc4a3c3` | Fails | Undefined identifier at line 248 |

The five failures happen on the untouched original, so they are not caused by anything done here. We have not worked out the cause of each one. Some may have been written for other versions of TempleOS.

"Works" means it started and did what the last column says. It does not mean every feature was tried.

## How the tests work

1. The programs come from their authors' GitHub repositories. Their code is not copied into this repository, because each has its own license or none.
2. Each program goes in its own folder. `python3 tools/redsea_iso.py build programs.iso FOLDER` makes a disc TempleOS can read. The folder names are in `tools/programs.json`.
3. `python3 tools/run_programs.py SNAPSHOT programs.iso OUTPUT` runs them. Each program starts from the same saved state, gets the same key presses, and is photographed. The VM has no network.
4. A person or Claude looks at the screenshots. The script's own `running` result only means the virtual machine did not stop. It is not a pass.

The game programs are nearly all distributed as source code, which TempleOS compiles when they are run.

## Notes for next time

- `#include "Game";` needs the semicolon. Without it, the program's last line, usually the one that starts it, does not run.
- TempleOS 5.03 will not read a disc that has no boot record block, even a data disc.
- Discs made by some older versions store the root address 4 bytes later in the header, and 5.03 cannot read them. Rion96's Minesweeper disc is one.
