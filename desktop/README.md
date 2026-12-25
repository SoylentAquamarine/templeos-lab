# Classic desktop and reading view

![Desktop](desktop.png)

Use Python 3.10+ with Pillow. Supply local regular and bold font files and the stock TempleOS 5.03 Doc/Welcome.DD. The preview uses Nimbus Sans at 16 pixels. Fonts and generated disc images stay local.

    python tools/build_reader.py regular.otf path/to/Welcome.DD classic.iso --bold bold.otf

The builder prepends glyph tables and a reflowed text copy to Classic.HC. Mount the generated RedSea disc on a test VM and enter these commands in a fresh terminal.

    Dir("T:/");
    #include "T:/Classic.HC";

Space toggles Start. Use arrows and Enter to open tools. Escape dismisses the menu or exits the launcher. Tools hides or restores the launcher panel. The clock uses guest time. Task switching is not implemented.

![Manual](manual.png)

Manual opens a reading copy. Up and Down scroll by line. Enter opens the interactive original with its stock font, links and macros. Escape returns. The builder handles the English Welcome document only. Font metrics and appearance should be checked when changing faces.

Verified desktop and manual rendering in VirtualBox. Earlier tests covered keyboard navigation, Start, Files and Escape. Mouse input, other tools and full compatibility testing remain outstanding.

## Personal Menu

![Tabbed launcher](personal.png)

The Menu desktop icon, Start > Menu and desktop Ctrl+M open a curated launcher. The four tabs use static entries in Classic.HC. Tab cycles through categories, arrows select a tile and Enter opens it. Esc goes back.

Essentials > Original menu sends Ctrl+M to a native terminal. TempleOS 5.03 handles this in Adam/DolDoc/DocPutKey.HC lines 516-518, calling DocRead("~/PersonalMenu.DD.Z") followed by DocMenu in Adam/DolDoc/DocForm.HC. Changes to that document are visible in the original view only.

Verified Ctrl+M, category cycling, selection, Applications and the original menu launch on the test VM. Individual game launches and mouse input remain untested.

## Default desktop on TempleClassic

The test VM has the generated Classic.HC copied from the data disc into C:/Home, alongside the startup override Once.HC shown here. The hook retains OnceExe and bypasses the default tour. Terminal opens a native prompt. Escape exits the launcher. Keep custom startup files backed up before installing an override.

The optional host user service in tools watches the VirtualBox log and selects drive C only on an exact match with the locally captured boot-choice.png in the project directory. It does not edit boot sectors. The reference image belongs to this VM and is not bundled. Disable the service to select drives manually. The classic-default-desktop snapshot preserves the installed desktop. Both reset and cold start were tested with no CD attached.
