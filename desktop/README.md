# Classic desktop prototype

![Launcher](desktop.png)

Build a data CD from the repository root with `python3 tools/redsea_iso.py build classic.iso desktop`. Attach it to a separate TempleOS 5.03 test VM. In a fresh terminal, run `Dir("T:/");` and then `#include "T:/Classic.HC";`. The launcher clears this terminal and runs until Escape. Boot files stay unchanged.

Space toggles Start. Up and Down select tools, Enter opens one, Escape dismisses the menu or exits. The Tools button hides or restores the launcher panel. Its clock uses guest time. The bar does not yet enumerate tasks.

Verified in VirtualBox with keyboard input: Start, navigation, Files, Manual and Escape. The manual opens at the top. Mouse controls and remaining launchers need testing. The rounded frame surrounds selected tools only. Original document rendering and the system font remain in place.

![Start](start.png)
![Files](files.png)
![Manual](manual.png)
