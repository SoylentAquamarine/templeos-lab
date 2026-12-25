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
