# Broader verification

Environment: TempleClassic VM on TempleOS 5.03, viewed through the Roku hub. Results below were observed during this pass.

| Area | Result | Notes |
|---|---|---|
| Cold boot | Pass | Test VM reached the desktop with the virtual CD empty. The host watcher selected drive C at the BIOS prompt. |
| Desktop rendering | Pass | Teal desktop, seven icons, main Tools panel and centered taskbar rendered. |
| Start menu | Pass | Space and the taskbar Start button opened the menu. Up/down navigation, Escape and entry launch responded. |
| Personal Menu | Pass | Ctrl+M opened the redesigned four-tab launcher. Tab navigation and selection rendered correctly. |
| Manual | Pass | The proportional reading view opened, scrolled, and stayed framed. |
| Terminal | Pass | Terminal opened the native TempleOS prompt. Returning from it restored the desktop. |
| Files and Applications | Partial | Both opened in the themed frame. Their contents retain the original TempleOS DolDoc appearance. |
| Games, Music, System actions | Not fully verified | Several actions can run indefinitely or alter VM state. Individual launches need a controlled per-app check. |
| Mouse | Not verified | This pass used VM keyboard input. Roku's live view itself remains view-only. |

## Follow-up before calling the GUI milestone polished

1. Add actual running-task buttons and task switching to the taskbar.
2. Wrap and theme the remaining app launchers consistently. The current Games shortcut opens a source directory, and Music/System need complete return behavior checks.
3. Test mouse interaction using a local VirtualBox GUI session. The headless VM has no host pointer path configured here.
4. Improve the boot watcher lifecycle. It follows VirtualBox's rotating log and currently waits until the exact known menu screenshot appears. Retest after log rotation and VM recreation.
5. Decide whether testing requires wrapping more native apps or styling the traditional PersonalMenu.DD content dynamically.

This is a broader smoke pass, not compatibility testing of every app. No changes were made to upstream TempleOS source during these checks.

## Additional verification

Follow-up checks verified that the System panel opens and Escape returns to the desktop, and that Files opens and Escape returns. Terminal opens the command line. Starting a second desktop instance from that prompt fails with an undefined identifier because ClassicDesk is scoped to the running startup script. Reloading it this way is not supported.

Music selection highlights the entry, but the automated Enter key did not open Psalmody, so that shortcut remains unresolved. Pointer-based launch and close actions remain unverified. No upstream files were modified.

The Music check above was inconclusive because the running VM still had the previously installed C:/Home/Classic.HC. I rebuilt, copied the current file from T: to C:/Home, and rebooted. Music remained selected after the automated Enter sequence, but Psalmody still did not become visible. This needs a direct command-line launch check before changing the launcher again.

## Games and boot follow-up

The desktop Games entry opens the Games folder in the themed frame. Escape returns to the desktop. It currently serves as a source browser, not a catalog of runnable games.

A second VM reset also reached the desktop through the boot watcher with the data drive detached. The host session has no DISPLAY or Wayland session, so VirtualBox cannot be moved to an interactive window for real pointer testing from this session. Pointer behavior remains unverified.

## Personal Menu return path

From Start > Menu > Essentials > Original menu, Enter opened TempleOS's native PersonalMenu.DD content. This confirms the shortcut can reach the original document renderer. Escape dismissed a nested document view but left the native Personal Menu open; closing/back behavior from this nested native flow is not yet confirmed.

Explore, Games and Code tabs can be selected with Tab. The test pass verified the Games tab renders its six entries. I did not launch individual game executables because the available items include long-running games and some apps may alter persistent VM state.

The original Personal Menu behaved as a persistent native document; repeated Escape and Ctrl+M did not dismiss it in this scripted headless check. Resetting the test VM restored the classic desktop. Treat the redesigned Original menu entry as a viewer for the native menu rather than a fully modal replacement until its close behavior is reviewed interactively.

## Relaunch decision

Manual relaunch of ClassicDesk from the Terminal is out of scope for this milestone. The command is not defined in a newly spawned TempleOS terminal session. Use a VM reboot to return to the desktop. This behavior is documented and intentionally unchanged.

## Boot watcher logging and rotation

The host watcher uses timestamped INFO, DEBUG, WARN and ERROR messages in the systemd user journal. DEBUG logs record each boot-menu screenshot attempt and its SHA-256 when it does not match. The service disables journal rate limiting for these diagnostics. Read logs with `journalctl --user -u classic-boot -f -o cat`.

The watcher follows the current VirtualBox log by name with GNU tail `-F --retry`, so it reopens the file after rotation or recreation. A cold VM shutdown and start rotated VBox.log to VBox.log.1. The watcher followed the new VBox.log, matched the boot image after transient pre-menu screenshots, selected drive C, and brought the desktop back. This rotation case passed.

These are Arch host service logs. TempleOS does not provide a system-wide logging verbosity switch for this watcher. TempleOS `SysDbg()` toggles a kernel debugging flag; it is not a DEBUG log level and must not be enabled as a substitute.
