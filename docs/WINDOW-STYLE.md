# The standard window

Steve's decision, 28 December 2026: the **CalicOS Tools** window on the desktop is the template. Every window will look like it. The old TempleOS window style goes away completely.

To be done with the shared toolkit, see [ROADMAP.md](../docs/ROADMAP-BACKGROUND.md#one-shared-toolkit-for-everything-on-screen).

![The template: the Tools window, in an earlier version](desktop/desktop.png)

## The template, measured

From `CDDraw`, `CDRound` and `CDPanel` in `src/System/Desktop/Classic.HC`. The sizes are dots on the screen.

| Part | Now |
|---|---|
| Corners | Slightly rounded, 4 |
| Shadow | Solid black, 4 to the right and below |
| Edge | White at the top left, dark gray at the bottom right, 2 wide |
| Body | Light gray |
| Title bar | Blue, rounded, 24 high, 4 in from the edge |
| Title | White, bold, on the left |
| Buttons | Raised gray, 23 by 20, at the right end of the title bar |
| Content area | White, sunk into the body |
| Chosen line | Blue with white text |
| Text | Arial-like, smooth. Bold for names, normal for the rest |
| Bottom line | Short help text |

Colours are CalicOS's `WHITE`, `LTGRAY`, `DKGRAY`, `BLACK` and `BLUE`.

## What to add

- [ ] **Three buttons at the top right, in Windows 95's order: minimise, maximise, close.** Today there is only one, and it minimises. In a maximised window, the middle one becomes "restore"
- [ ] A window that isn't active has a gray title bar, so you always see which one you are typing in
- [ ] Drag by the title bar, resize by the edges, double-click the title to maximise
- [ ] The same scroll bars, buttons, menus, tabs, text boxes and message boxes in this style
- [x] The menu row, the opened menus and the bottom line use the same smooth font as the title (30 Dec 2026). The top of a window is one text row taller for it. Questions, forms and choosers use the larger letters of the terminals when Tools > Larger Text is on for new windows
- [ ] The taskbar button has the same name as its window. Today it still says "Temple Tools"
- [ ] Sizes grow with the screen, so it isn't tiny at 1440x900

## The taskbar

Asked for by Steve on 28 December 2026. It is too tall. It should look like Windows 95 again. This is a small change in `src/System/Desktop/Classic.HC` and doesn't have to wait for the toolkit.

| Part | Now | New |
|---|---|---|
| Bar | 52 high (`CD_TB`) | About 30. Windows 95 had 28 |
| Buttons and clock box | 32 high | About 24, centred, 3 from the edges |
| Start button | Square corners | Slightly rounded, like the template window (`CDRound`) |
| Clock | CalicOS's 8x8 font, 24 hours with seconds | The smooth desktop font, as large as the Start text. 12 hours, minutes, AM or PM: `1:06 AM` |

Done on 28 December 2026: [screenshot](desktop/taskbar.png).

- [x] The clock box is as wide as its text needs, up to `12:59 PM`
- [x] No zero in front of the hour. Midnight is 12 AM and noon is 12 PM
- [x] It shows the time in the time zone chosen in Settings
- [x] The Start menu and full-screen windows end at the new top edge. Everything uses `CD_TB`, never a number of its own
- [x] Grows with the screen like the windows do
- [x] **A cat on the Start button** instead of the temple (Steve, 28 December 2026). Use the calico cats from `branding/calico-cats.svg`, redrawn for this size: about 16 by 16 dots, probably one cat's head, because two cats are unreadable that small. Replace the temple everywhere else it is used as our own icon too
- [ ] 24-hour time is a choice in the Date and time applet later. 12-hour is the normal setting

## Everything changes to it

The frame, title bar and buttons are drawn in **one place**, by the window manager. A program can't draw its own frame. That is what keeps all windows the same.

- [ ] Terminal: this frame, white or dark inside, a clearer font. No CalicOS border, no scrolling title, no flashing colours
- [ ] Files, Settings, Hardware, Display, Firewall and every other window of ours. `src/System/Settings/IconWin.HC` uses the shared drawing code and has a scroll bar since 30 Dec 2026
- [ ] Help pages and the editor
- [ ] Menus and message boxes that CalicOS opens itself
- [ ] Debugger and error windows. They must still work when the rest is broken, so keep a plain fallback there that only appears in a crash
- [ ] Old programs and games get the standard frame too. What they draw inside stays theirs
- [ ] **Then remove the old border code**, and check that nothing uses it

### The list of exceptions

Steve, 31 December 2026: most windows are standard, and the few that aren't are on a list. **A window that isn't on this list and doesn't have the standard frame and controls is a mistake.** A new exception needs Steve's yes.

*A first list, for Steve to confirm:*
- The desktop itself, the taskbar, the Start menu and opened menus: they aren't windows
- The start-up picture, the shut-down screen and screen savers
- A program while it is full screen
- The plain crash window

**Not on the list: CalicOS Tools.** It was the template, but it is a picture the desktop draws, not a real window, so it never got the controls the others have. It becomes a real standard window.

**Finished when** a test opens every window in CalicOS, takes a picture of each, and none has the old style.

If a borrowed program brings its own toolkit, its theme is made to match this page, not the other way round.
