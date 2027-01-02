# Shutting down and restarting

**State: built and tested in QEMU (1 January 2027), also after two reviews with 24 and 12 findings. Not tried on the HP or the MacBook.** Asked for by Steve, 31 December 2026: "a graceful shutdown process that quiesces and closes read/writes and logs the event not just the kill command out of the blue, maybe a dim screen and dialog box for 5 seconds". And: "the power button soft tap should trigger the graceful shutdown and there should be standard power options in the control panel".

**In short.** There is one way down, `ShutDown` in `System/Adam/ShutDown.HC`. Everything that switches off or restarts goes through it. It writes who asked into the log, shows a box with a countdown at the desktop, lets programs end, writes the disks out, stops the log and only then resets or switches off.

```
ShutDown(SD_OFF);                       // switch off, after the wait set in the Control Panel (5 s)
ShutDown(SD_RESTART,0,"my program");    // restart without a wait; the text is for the log
Reboot;                                 // the same as the line above: the kernel's Reboot calls ShutDown
```

## Who comes through it

| Who | How | Wait |
|---|---|---|
| Start > Shut Down: power off, restart | `SDDo` in `Desktop/Classic.HC` calls `ShutDown` | the setting, 5 s |
| The power button, a short press | the task "Power" looks at the button five times a second | the setting |
| Ctrl-Alt-Del, once | the same task | the setting |
| The updater: "Restart now", "Go back", a trial that failed | `Update/Update.HC`, `StartUp/SlotWatch.HC` | none |
| Control Panel > Display: try a screen size | `Drivers/DispWin.HC` | none |
| `Reboot`, from anywhere: SSH (`Spawn(&Reboot,NULL,"Reboot");`, which `tools/hw_test.py` and `tools/push_update.py` send), the installer, old programs | the kernel's `Reboot` calls `ShutDown` | none |

The third choice of the Start menu's question, "Close the desktop", is as it was.

**Not through it, on purpose:**

- **Ctrl-Alt-Del pressed twice.** The second press, while a shutdown waits or runs, resets at once and saves nothing. This is the way out when the system hangs. The next start says that the stop wasn't clean. It is a second press only after Delete was let go: keys that are held down, and repeat, never reset
- **The power button held for four seconds.** The hardware switches off by itself
- **A crash.** The system stops where it is, and the log keeps a crash record ([LOGGING.md](LOGGING.md))
- **The watchdog** on the HP, and the loader's own reset
- **The debugger,** or any call with interrupts off: `Reboot` there is the bare reset (`RebootNow`)
- **`BootRAM`,** which starts another kernel from memory. It is a tool from TempleOS for building kernels

## The order

1. **The log.** One line: power off or restart, who asked, how long the wait is. In `System.log`, as a note
2. **The box,** only at the desktop. The screen dims, and a box in the middle counts down. **Esc** or **Cancel** stops everything, and that is logged too. **Enter** or the button "now" goes on at once. Tab and the arrow keys change the button. An Enter that is still held down from the menu doesn't count until it was let go, and what it repeated while it was down doesn't either
   - **Cancel cancels all of it.** A program that called `Reboot` while the box was open gets its call back and goes on, and a Ctrl-Alt-Del that was pressed once in the meantime is forgotten. Nothing asks again by itself. Only a second Ctrl-Alt-Del gets past a person who wants to cancel
   - **Two restarts are not cancelled with somebody else's box,** because the system needs them: after a new system failed its trial (`SlotWatch.HC`), and after a screen size was rejected (`DispWin.HC`). They pass `SDF_MUST`. If they waited with a request that a person cancelled, they ask again for themselves, without a wait
   - **Text that isn't saved.** If an editor window has text that differs from its file, the box names the windows (four at most, then "and N more") and doesn't count down. Enter is Cancel there. Tabs that don't show count like windows. "Shut down anyway" loses the text, except in development windows: their text is kept aside and offered again at the next start. A window gets 5 seconds to begin with that and 15 in all: on a slow disk 1.5 seconds weren't enough, and the text was lost. If it can't be written there (a full disk), the log and the box say "skipped: keeping the unsaved text"
   - **The check never holds up the box.** The marks "changed since it was opened" say which windows may have unsaved text. Comparing each text with its file can only take windows off that list. It runs in a task of its own ("ShutDown text") and gets 1.5 seconds for all windows. After that, or if another program holds the text or its disk, the marks alone decide. So the box can name a window whose text is saved. That is better than a box that never comes. A check that was left behind is ended, and gives back the disk it waited for
   - With nobody at a desktop (SSH, the text-only start) there is no box and no wait. Unsaved text is named in the log
3. **Programs end.**
   - The task that asked (a program that called `Reboot`) is ended first, so that a disk it holds is free. Not the desktop, the task "Power" or the SSH server
   - Every window and tab gets the key its close button sends (Shift-Esc), and 3 seconds
   - A ring 3 program that is still there gets its stop flag, which ends it at its next system call or timer tick, and 1 second
   - What is left is ended. First nobody may begin a new file, writes that are going on finish (5 s at most), and every disk is locked. A program that holds a disk which couldn't be locked is left alone and named. Each one that is ended is named in the log
   - **SSH:** a session that is logged in reads "CalicOS is shutting down." in a line of its own and is closed (1 s). Then the server stops listening. In this order, because the firewall lets the server's answers out only while it listens
   - **SQLite:** a database closes when its window's task ends. That is how it was. One that is still open after this step is named as skipped
4. **The disks.**
   - **From here only the log and the shutdown itself begin a file,** until the end (from the moment programs were ended, if any had to be). Any other task that wants to write one waits at the door (`SdGate`). Writes that run get 5 seconds. A task that is still inside one then is named, and the log's line says that the disks are **not counted as written out**
   - For each disk in turn: lock it, write the part of its table that is held back, and tell the disk to empty its own cache. USB sticks too. 5 seconds a disk, 12 for all, and half a second at least for each. A disk looks unused when the task that held it was ended. Every disk that was in use when the shutdown was asked for is taken in all the same (the shutdown ends such tasks itself), and any other one that has something unwritten. **These limits hold for USB, IDE, SATA and NVMe disks,** whose drivers let other tasks run while they wait for the disk. The SCSI, virtio and SD drivers wait without giving way, so a disk of theirs that doesn't answer its flush holds everything, the picture too, for as long as its driver waits. Ctrl-Alt-Del twice should still work
   - Before the power goes (not before a restart) a disk that is still in its flush gets up to 30 seconds from its start, as the kernel allows it. The box says which disk it waits for, and afterwards "disk E answered late" in place of "disk E doesn't answer"
   - Then **the log stops** and writes "Clean stop", so the next start doesn't say "without a clean stop" (3 s). If not all of the log got to the disk, the box says so, the shutdown goes on, and the next start says that the log is incomplete ([LOGGING.md](LOGGING.md)). If the start-up disk itself fails its flush, nothing more is written to it, the log's last lines can't get there, and the next start says "without a clean stop"; without a desktop nobody sees the reason
   - Then every disk is locked for good, and those that were written out empty their cache once more
   - **A USB stick that never confirms a flush** ([DISK-WAITS.md](drivers/DISK-WAITS.md)) and was written to gets 10 seconds more, while it still has power, also before a restart. The box counts them down. Enter, the space bar or the power button goes on at once. The log has stopped by then: its line about the steps says "(it doesn't confirm)" after that drive
5. **The end.** A reset, or the power goes off. If the computer is still on two seconds later, the screen says "It's now safe to turn off your computer", as before. If a step was skipped it says "You can turn off your computer" and what couldn't be finished

**No whole-file write is cut, on any day.** This is in the kernel, not only in the shutdown: a task that is to be ended (`Kill`, a closed window, Ctrl-Alt-X, or because the task that started it ends) first finishes the `FileWrite` it is inside. Making, deleting, renaming or moving a file or folder counts the same. It gets 5 seconds. After that it is ended all the same, and the log has a warning with its name: "This task was ended while it changed a disk. A file may be cut". So ending a task can take up to 5 seconds longer than before. Ctrl-Alt-C waits as well, also when it is pressed twice, and has no limit: it takes effect when the file is whole. Ctrl-Alt-X is the way out of a write that hangs.

One note in the log says what the steps did, for example `Shutdown steps: 2 programs closed, SSH stopped, disks written out: C D; 81 ms; nothing skipped`.

**If the shutdown's own task is gone** (a fault, or somebody ended it), the task "Power" and whoever waits for the shutdown notice it after 5 seconds. Before programs were ended, the request is dropped: the box goes, files can be written again, and a new shutdown can be asked for. After that point the disks are written out, the log stops and the computer restarts or switches off all the same. Both are errors in the log.

**Every step has a limit,** so a program that hangs or a stick that doesn't answer can't keep the computer on. What was skipped is a warning in the log and up to three lines in the box, under "Skipped, it took too long". A disk is named once there, by what was found first. If one of these things failed and was not just late (a disk that couldn't empty its cache, a fault, a file that was cut), the box says "This couldn't be finished" instead. Steps 3 and 4 have one limit together, 40 seconds. With the log's stop, the last pass over the disks and the end, the whole way takes about 50 seconds at the worst; before the power goes, a disk that is still in its flush can add up to 30 seconds more. With nothing in the way it takes less than a second after the wait. One thing has no limit: a driver that waits for its hardware with interrupts off. The shutdown can't take the processor back from it.

## Switching off

`System/Adam/Power.HC` reads two things from the computer's ACPI tables: the ports of its power registers, and the two numbers that mean "off". It doesn't run ACPI's own program code. `PowerRep;` shows what it found.

- **In QEMU** it switches off, started by BIOS and by UEFI
- **On the HP and the MacBook it has never been tried.** If the tables can't be found or the numbers aren't there, nothing is written to any port, and the screen says that it is safe to turn the computer off
- The tables are read with care: their check sums, every length, and that the two numbers are numbers from 0 to 7 inside their own package. If the firmware still has the power hardware and doesn't hand it over when asked, nothing is written either
- Started by UEFI, the tables are looked for in the memory that the firmware marks as ACPI's. A firmware that keeps them elsewhere isn't understood

## The power button

A short press sets a bit in one of those registers. The task "Power" reads and clears it five times a second. The bit's interrupt stays switched off at the interrupt controller, as the kernel leaves it, so nothing is raised that nobody handles.

- On a computer where the firmware still looks after the power hardware (most that start by BIOS, and QEMU), CalicOS asks it at the start to hand over. Every system that uses ACPI does this. **Not tried on real hardware.** After it, the firmware no longer reacts to the button itself
- Not in safe mode, not while the setting is "do nothing", and not before the settings are loaded (the Command Prompt without a desktop loads them too, so the button works there as set, a second after they are loaded. The setting itself is read from the file at the start already, and a press in between counts): then ACPI is left alone until something is switched off. That is the way to keep CalicOS from the power hardware of a computer that doesn't take it well
- A computer whose button isn't of the simple kind (the tables say so) isn't watched, and neither is one where "off" wasn't understood. Control Panel > Power says which it is

## To check on the HP and the MacBook

Nothing of this was tried on them. In this order, with the watchdog armed on the HP first:

1. `PowerRep;` over SSH. It only reads. Expected: "ACPI: PM1 port ..., off 1, button 1". "off 0" means the tables weren't understood: then power off ends at the "safe to turn off" screen, and the button isn't watched
2. The second line of `PowerRep`: "ACPI mode" and "button watched". Both started by UEFI, the firmware has most likely handed ACPI over already (mode 1), and nothing had to be asked. If the mode is 0, CalicOS asked the firmware at the start, which is the step with the most risk on old hardware. A computer that takes it badly (fans, keys, a hang three seconds after the desktop): set the power button to "do nothing" or start in safe mode, and report it
3. Start > Shut Down > Restart: the box, then the restart, and `System.log` has "Clean stop"
4. Start > Shut Down > Shut down: the computer should go off. On the MacBook (NVIDIA MCP79) the register write is the usual one and is expected to work; on the HP too. If it stays on, the screen says so after two seconds and nothing is lost
5. A short press of the power button: the box. On the MacBook the button may go through its own controller and not set the usual bit: then nothing happens on a short press, which is as before
6. The updater and `tools/hw_test.py` restart through the same path with no wait. In QEMU SSH was back in the usual time

## The settings

Control Panel > Power, in `::/etc/Settings.TXT`:

| Name | Values | Default |
|---|---|---|
| `power_button` | 0 shut down, 1 restart, 2 ask (the Start menu's question), 3 do nothing | 0 |
| `shut_secs` | 0 to 30: how long the box waits | 5 |
| `blank_minutes` | 0 never, or 1 to 120: the screen goes black when nothing was touched for so long. Any key or the mouse brings it back | 0 |

The dark screen is only black: the display isn't switched off, because CalicOS can't do that yet. **Sleep, hibernate and closing the lid aren't there:** CalicOS can't suspend.

## What is not covered

- **A mounted image file that is written to** (the old way to make a CD image) is not closed. Its blocks go straight to the disk it lies on, which is written out, but its directory entry is only written when it is unmounted. Unmount it before you switch off
- The SATA and NVMe drivers count a task that waits for its disk as one that writes a file, so that it isn't ended in the middle of a command (`DskRest` in the kernel). The shutdown leaves its own disk tasks out of that count: a disk that doesn't answer is named as that disk, not as "a file that is still being written"
- A task that is ended in the middle of a USB transfer goes on until that transfer is through (`Kernel/KTask.HC`, 40 seconds at most). So a USB disk's lock no longer stays with a dead task
- **Files that a program has open for writing** with `FOpen` give their unfinished room back when its task ends, however it ends (`FGiveBackAll` in `Kernel/BlkDev/DskCFile.HC`). That happens in the task's own last moment, with interrupts on. Nothing is saved by it: who wants the file calls `FClose`. What is there afterwards:
  - a new file (`"w"`): no file, and no lost room. The old one of that name was deleted by `FOpen`. With `"ws"` the old file is still there
  - a new file with its size given to `FOpen` (`"w"` and a count): the file is there with its whole size and zeros where nothing was written yet. It looks whole. Use `"ws"` if that matters
  - a file that grows (`"w+"`): its old size, with what was written over in the old part. On FAT the new blocks go only if the name still leads to the same file
  - room can still stay marked if the shutdown has already shut the gate, if one write took longer than its 5 seconds, or if the disk fails. The log says so. `DskChk('C',TRUE);` makes such room free again
  - whole-file writes (`FileWrite`, which saving and the editor use) are not cut, unless one takes longer than its 5 seconds: then the log names the task
- **`Copy` and `CopyTree`** don't wait for the end of a large file. Between two pieces of 64 KB a copy looks whether its task is to be ended, Ctrl-Alt-C was pressed or the shutdown has shut the gate. Then it gives the room back, and an older file of that name is still there. If only the gate was shut and it opens again, the copy begins again. `CopyTree` can end between two files: what is there is whole, the rest is missing. If giving the room back takes longer than 5 seconds, some of it stays marked
- **"Clean stop" says that the log stopped in order** and is on the disk, not that every other disk was written out. When a step was skipped, the line `Shutdown steps: ... skipped: ...` before it is a warning and says what. The log's own states (`stopped`, `incomplete`) are about the log's files only
- **Making, deleting, renaming and moving** (`DirMk`, `Del`, `FileMove`, `FileUnname`, `DirNew`) count like whole-file writes since 1 January 2027: see `DskOpIn` in `Kernel/BlkDev/DskDirA.HC`. Before, `Kill` or Ctrl-Alt-X could end a task in the middle of one. Each call is protected by itself: `DelTree` can still be ended between two files. A single call that takes longer than 5 seconds, such as `Del` of very many files on a slow stick, is ended all the same. `tools/tests/dir_cut_vm.py` tries it after every transfer
- **A program that never looks at its keys** loses what it had in memory. It gets 3 seconds, like a window whose close button was clicked
- **Ring 3 programs without a window** have no signal they could answer: they get the stop flag at once
- **Network connections other than SSH** are not closed one by one. The other side notices that CalicOS is gone
- **The second processor** and later ones are halted at the very end, as `Reboot` always did

## For whoever changes it

- `ShutDown.HC` finds the log's task and its stop state (`log_task`, `log_stop`) by name too. They are declared in `KernelC.HH`, and such a name is a global variable in Adam's table, not an export: `SdKernel` looks for both. The log's task must pass the gate, or no stop is clean
- The kernel knows five names: `shut_fp` (what `Reboot` calls), `shut_key` (Ctrl-Alt-Del was pressed), `fs_shut`, `fs_writes` and `fs_cut` (`FileWrite` and the end of a task, in `Kernel/KTask.HC`). `FileWrite` counts itself first and asks `fs_shut` then; if the answer is "shut" it leaves the count, waits and asks again. So whoever shuts the gate and then finds `fs_writes` at 0 has nobody inside, on any processor. A write inside another write of the same task never asks. They are in no header. `ShutDown.HC` finds them by name, because the first stage of a build runs Adam on an older kernel, and there it must do nothing
- `CTask` has two fields more, at its end: `fs_wr` (the whole-file writes the task is inside) and `fs_wr_end` (until when the scheduler lets it finish). The scheduler reads them in `Kernel/Sched.HC`, at `RESTORE_RSI_TASK2`
- `Reboot` comes back to its caller when a person cancels. Code after a call of `Reboot` must be able to go on
- SSH, the settings and the desktop are loaded after Adam. They are found by name too
- The test is `tools/tests/shutdown_vm.py IMAGE [part ...]`, 40 parts. `control` with an image from before this work shows that the checks can fail. The parts `child`, `background`, `kill`, `held`, `tabs`, `slowtabs`, `hold`, `both`, `acpi`, `stuck`, `keep`, `must`, `enter`, `lost`, `finish` and `textonly` each show one finding of a review: they fail with the code from before its repair. `gate` tries the gate for new files by hand. The disks' own parts are `second`, `heldonly` and `holder` (a disk whose holder was ended), `late` (a slow flush before the power goes), `turn` (one slow disk doesn't take the others' turn), `wake` (a disk task that was left behind comes back during the last steps), `rests` (a disk task that waits as the SATA and NVMe drivers do isn't taken for a file that is being written), `bootfail` and `refuses` (a flush that fails). They give the test machine more SATA disks and change what a disk answers to "empty your cache" with a hook on its transfer function. That hook's code must lie in Adam's memory (`sx_vm`): in the test's own terminal it is freed when the shutdown closes that window, and the disks then call into nothing
- Not shown by a test, only read in the source: a fault inside the box or while the text is checked, a shutdown task that can't be started, no memory for an exception handler, a disk that can't be locked at the end, more than four windows with unsaved text, long titles
