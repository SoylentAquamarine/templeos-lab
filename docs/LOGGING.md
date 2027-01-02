# Logging

**State: approved by Steve, 31 December 2026, 15:45, with all five suggestions. Steps 0 to 4 and 6 are built and tested in QEMU. So are 7, 8 and 9, each with something left open. Step 5 waits. See [As built](#as-built). Not on the HP or the MacBook yet.** Roadmap item 9c.

**In short.** Every part of CalicOS writes its messages with one function into memory. One background task writes them to eight text files in `C:/System/Logs`. Errors are on the disk within about a second, the rest within half a minute. The files have fixed limits. What a person types never goes in.

**[The five questions](#questions-for-steve) are answered.** The rest is how it works, and the long table at the end is for whoever builds it.

## What Steve decided

*His words, 31 December 2026.*

- **Logs are files in `C:/System/Logs`,** "not all merged into one log". Plain text. "Logical and make sense for the structure of the operating system so that we capture everything"
- **One setting for all logs:** quiet, verbose, debug. A slider in the Control Panel
- **Debug is for building CalicOS, now:** "The highest level, debug mode, that should be something that's useful for Claude now while it's doing the development" (11:31). The HP and the MacBook run in debug while CalicOS is being built. Someone who installs it gets a quieter setting
- **`dmesg`** is text to read. **Console** is the window: a terminal with everything "from the very beginning. From the handoff after POST to current", live, and people can type in it
- "Don't let logs fill up. Don't let crashes happen. Keep track of everything." Older logs can be read, and an AI can find what it needs
- **The design first,** then his yes, then code
- **Windows come after the core** (15:11). Until then logging uses the window there is
- **Nothing of ours writes to a stick** unless CalicOS runs from it (note 49)

## What is wrong today

The [full list with files and lines](#where-messages-go-today) is at the end. The faults that matter:

1. **What a person types ends up in a file. Seen in QEMU on 31 December, build 8d4e8ff.** The start-up log copies the last 1,500 characters of up to 20 windows into `C:/Logs/BootLog.TXT`, every 10 seconds when something changed. A line typed in a terminal was in the file, twice. This should be repaired now, without waiting for the rest
2. **`SysLog` is only in memory.** After a crash or a restart it is gone
3. **`SysLog` asks for memory for each line,** also inside interrupts. With memory full, the log itself causes an error
4. **Errors from SSH commands appear on the desktop.** Every exception and compile error is printed in the main terminal (`AdamLog`, `AdamErr`), whoever caused it. The SSH task even waits for that terminal. This is probably what Steve saw on the MacBook's desktop. *Read in the source, not tried*
5. **Disk errors go to the wrong place.** The NVMe and SATA drivers print into the window of whoever used the disk
6. **A program that crashes in ring 3** is mentioned only in its own window

## A line

```
2026-12-31 15:26:07 41 12.345 318 warning usb UsbWatch Port 3: the stick doesn't answer
```

| Field | Example | Why |
|---|---|---|
| Date and time | `2026-12-31 15:26:07` | The computer's local time |
| Start | `41` | Goes up by one at each start |
| Seconds since that start | `12.345` | Right even when the clock is wrong |
| Line number in this start | `318` | Puts lines from different files in order, and shows when some are missing |
| Level | `warning` | See below |
| Part | `usb` | From a fixed list |
| Task | `UsbWatch` | Who wrote it. Spaces become `_` |
| Text | the rest | One line, at most 400 characters |

The first eight words (date and time are two of them) never contain a space, so a person, a program and an AI can all split a line the same way. Line breaks and control characters in the text become `?`. So nobody can fake a second line.

**The clock.** The line is stored with the seconds since the start. The writer task adds the date later, because reading the clock chip is slow. If the clock isn't believable, the date is written as dashes. When the network sets the clock, one line says by how much. The start and the line number always give the true order, also when summer time ends.

## Levels

| Level | For | quiet | verbose | debug |
|---|---|---|---|---|
| `error` | Something failed | yes | yes | yes |
| `warning` | It went on, but something is wrong | yes | yes | yes |
| `note` | Rare and important: start, clean stop, update, login, drive in or out, setting changed | yes | yes | yes |
| `detail` | What was found and chosen: devices, addresses, sizes, start-up text | | yes | yes |
| `debug` | For building CalicOS | | | yes |

- It changes at once, without a restart. It is kept in `C:/etc/Log.TXT`: one line for all, and lines for exceptions, such as `usb debug`. So one part can be in debug while the rest is quiet
- Safe mode and the command-line start always use debug. So the start-up menu needs nothing new
- `detail` lines always stay in memory, also in quiet. So `dmesg` is complete. Only `debug` lines are skipped before they cost any work

**What debug would have needed this week:**
- *Attack runs:* who threw an exception and who caught it, an exception inside a `catch`, free memory when a request failed, a lock held longer than a second and by whom
- *Trackpad:* which of its two modes it is in and each change. Never the movements
- *USB sticks:* why an eject was refused: a file is open, no answer, or the stick said no (note 49)
- *Builds that hang:* the file being compiled, and a disk request that takes longer than two seconds
- *In test machines:* each line also goes to the serial port, so it is outside before a hang. Only there

## The files

| File | Parts that write in it |
|---|---|
| `System.log` | loader, start, kernel, memory, clock, settings, the log itself |
| `Devices.log` | usb, mouse, keyboard, screen, sound, battery |
| `Storage.log` | nvme, sata, ide, file systems, partitions, eject |
| `Network.log` | network cards, addresses, names, connections |
| `Security.log` | ssh logins, firewall, intrusion alerts, a yes or no to a program's request |
| `Updates.log` | updater, the trial of a new system, installer |
| `Programs.log` | desktop, compiler, programs |
| `Crashes.log` | Every crash, with the 40 lines before it. Also a program that was stopped |

A part belongs to one file, in one table in the source. `ReadMe.TXT` beside them says the same in a page, for people and for an AI.

**What is worth a line:** something changed, something failed, or something was chosen that may be wrong. Not: "still working".

**Jobs of the test worker.** What the compiler, a program or an exception of a job writes waits in memory (`fp_log_aside`) until the job has ended. Jobs that went well get one line together every ten minutes ("41 test jobs, all ok. The last one was 667"). Any other job gets all its lines, each with its own time. Lines of everybody else, and every error and crash, go into the log at once. A job that takes the computer down is named in `Updates.log` after the restart.

**Two systems, A and B, one set of logs.** Each start begins with a `note`: start number, version, A or B, and how it was started. So the log of a failed update is still there when the old system comes back.

**Two dangers with this folder, found in the source:**
- While B runs, `C:/System` means `C:/SystemB`. So `C:/System/Logs` must be excepted from that rule
- While B runs, the updater cleans A's folder, and that is the real `C:/System`. It deletes every file that isn't in the new version, **so it would delete the logs** (`UpdPruneList` in `Update.HC`). It has an exception for `System/Library` on a Mac. It needs one for `System/Logs`

Both repairs have to be **in both systems of a computer** before the logs move. Until then they stay in `C:/Logs`. When A and B later move into `System/SystemA` and `System/SystemB` ([ROOT-LAYOUT.md](ROOT-LAYOUT.md)), `System/Logs` stays where it is.

**When CalicOS runs from a stick,** the logs go on that stick, more rarely. From a CD or another read-only disk they stay in memory.

## Writing a line in the kernel

```
LogPut(LP_USB,LL_WARNING,"Port %d: the stick doesn't answer\n",port);
```

It works everywhere in ring 0: kernel, drivers, interrupts, any processor. It never waits for a disk or a window, never asks for memory and never throws an error.

- The text is put together in a small space on the stack. That needs a new way to format text that stops at the end of its space. Today's either asks for memory or writes on without a limit
- It is copied into a ring in memory: a fixed space where the newest line replaces the oldest. The lock is held only for the copy, with interrupts off
- **Three separate spaces,** all taken once at the start: the first 256 KB of this start, which are never replaced; the newest 768 KB; and 64 KB for ring 3 programs, so that they can't push out the system's lines
- Before memory is set up, lines go into 8 KB inside the kernel. The loader's own text, `TOSLOAD.TXT`, is added in front when the disk works

**A fault that repeats.** The same text from the same part becomes one line with a count: `repeated 1000 times in 4.2 s`. A part may write 200 lines at once and then 50 a second, in debug ten times as many. What is over that is counted, and one line says how many were left out.

## Programs in ring 3

A program calls `Log("text");`. It is a system call. The kernel adds everything else.

- The part is always `program`, and the name comes from the kernel's own record. A program can't choose either
- It can't choose `error` or another file. Its lines go only into `Programs.log`
- At most 200 characters a line, 20 lines at once, then 5 a second, and 64 KB for each run. After that one line says that the rest is left out. All programs share one limit too, so starting many doesn't help
- It can't read any log. A program can't ask for that folder today. The ring 3 command line could, because it may read most of C. So `Logs` joins the folders it refuses, and the read command is the way in

What a program prints stays in its window. It is not logged: it is the person's.

## Writing to the disk

**One task writes, and nobody else.** It wakes up, takes the new lines, adds them to the files and sleeps again.

| What | When it is written |
|---|---|
| `error`, `warning`, a crash | Within about 1 second. After ten such writes in a minute, with the rest |
| Everything else | Every 30 seconds, in debug every 5, from a stick every 60 |
| Restart or switching off | At once, then a line that says it was a clean stop |
| Nothing new | Nothing is written |

- **It adds to the end of a file** and doesn't write the whole file again. *Tried in QEMU:* 200 lines added one at a time with the file functions there are, size exact, no lost line, 0.13 seconds together. A power cut after each single write was tried too, also with a disk that has a memory of its own (`cut_cache_vm.py`)
- **All files of one round are finished together:** first the new lines of all, then the disk puts down what it has in its own memory, then the new sizes of all, and that once more. That is two such waits for eight files instead of sixteen. On a USB stick each can take seconds. Only after that the lines leave the memory. A file that fails is tried again, the others count
- **Wear, an estimate:** if all eight files had news every 30 seconds all day, about 180 MB a day. A normal day in quiet is a small part of that
- When a round is through, its lines are safe from a power cut, as long as the disk does what it says

**Limits.** Each file grows to 512 KB, or for 30 days. Then it becomes `Storage.1.log`, the older ones move up by one, and the oldest is deleted. Three older ones are kept: **16 MB for everything**. In debug 1 MB and seven older ones: 64 MB. Files older than 90 days are deleted.

**When something is wrong:**

| Problem | What happens |
|---|---|
| Disk nearly full (under 5 percent or 64 MB free, whichever is less) | Older files go first. Then only errors, warnings and crashes are written |
| Disk full, gone or read-only | Lines stay in memory. A new try once a minute. One line says so, not one for each try |
| A slow disk | Only the writer waits |
| Memory full | Nothing changes: the space was taken at the start |
| Writing a log fails | That is noted in memory only. The writer's own disk messages never cause another write, so there is no endless loop |

## After a crash

**On the disk already:** errors and warnings up to about a second before, the rest up to 30 seconds before.

**The last lines.** When the system crashes, disks can't be trusted, and often interrupts are off. So the crash code writes nothing to a disk. It puts a crash record into memory that is kept for this, 64 KB in each of up to three places: what happened, where, in which task, who called it, and the last lines. The next start finds it, checks it with a checksum, and writes it to `Crashes.log`.

**It works in QEMU with both kinds of firmware. On a real computer it isn't tested, and it can fail.** Memory survives some restarts and not others, and firmware may use or clear a place. On the HP no record was found after a warm restart on 1 January 2027, with the places as they were then. That says nothing about its firmware: the only place there was ordinary memory, and our own start clears that before it looks. With the places as they are now it has to be tried on the HP and the MacBook. Holding down the power button or a power cut loses it. Then only what is on the disk is left.

If the last stop wasn't clean, the next start says so with a `warning`, also when there is no record.

If the crash happened while a line was being written, the crash code doesn't wait for the lock. It uses its own space.

## An exception that nobody catches

Code that can't go on calls `throw` with a name. A `try` and `catch` around it deals with that. When there is none, the name decides:

| Names | What happens |
|---|---|
| `OutMem`, `Compress`, `BlkDev`, `Drv`, `File`, `NvIO`, `NvRange`, `SqIO`, `FUF`, `Scan`, `ScanFlag`, `Compiler`, `UndefExt`, `BinModul` | Only the task ends. There was no memory, or a file, a disk or a text was bad. Somebody looked and gave up: the system itself is sound |
| All others, such as `Fault`, `DivZero`, `Break`, `MultCore`, `StrPrint`, and every new name | The debugger comes up and the computer stops, with a crash record. Memory or code may be damaged |

A new name belongs on the first list (`except_ends` in `Kernel/KExcept.HC`) only if it is thrown after a check, before anything was changed halfway.

**The computer stops for the first list too** when the task

- is one the system can't do without: Adam, the window manager, Seth or the idle task of a processor
- has interrupts off, or the system is still starting
- holds something that nobody would give back: the USB lock, another task's text, or anything else for which it holds Ctrl-Alt-C back (`BreakLock`). Others would wait for it for ever, without a word. Drives and disks are given back, and its own text goes with it

**Nothing ends in silence.** `Crashes.log` gets an error with the task's name, the exception and the three callers. If the task is a part of the system (`except_parts` in `KExcept.HC`), the line begins "A part of the system has ended" and says which. The desktop then shows a window about it too. A new background task of the system belongs on that list.

**In a terminal nothing changes.** It catches everything a command throws and shows the error there.

The task `Log` also puts down what the drives hold back, so it catches everything itself and goes on.

**These go on too:** SSH's task, DiskWatch, the sound cards' tasks and the one that switches the start's watchdog off. They call `GoesOn` (`Adam/AExts.HC`) in their `catch`. It writes a warning to `System.log` with the part's name and the exception, for the 1st, 2nd, 4th, 8th and so on. So a fault that stays doesn't fill the log. Then they wait a second or two and try again. A new screen size on trial goes back to the old one if its question ends in any way but "yes".

## Reading

One command, the same at the prompt and over SSH:

```
dmesg;                          this start, from memory
LogShow;                        this start, all files, in the right order
LogShow("usb");                 only one part
LogShow("error");               only this level and worse
LogShow("usb warning 1h");      together, the last hour
LogShow("start=-1");            the start before this one
LogReport;                      puts together what someone needs to help
```

- Words can stand in any order. `today`, `2026-12-31` and `all` work too
- It reads files and memory together, sorts by start and line number, and shows no line twice
- `LogReport` makes one text: version, computer, the last crash, errors and warnings of the last three starts, and the devices. **It shows the text first and sends nothing.** Network addresses and names of drives are replaced by `address 1`, `drive 1`

**Searching with SQLite** (Steve, 2 January 2027): a copy of the lines in a database, made in the background. The text files stay the real logs. See [SEARCH-INDEX.md](SEARCH-INDEX.md).

**For a window later** there is one function, `LogRead`: "give me the lines after number N that fit this filter". Today's Messages window can use it at once and gets its name, Console. It then starts with the first start-up line, with no gap and nothing twice. If lines were replaced in memory before it asked, it says how many. The better window and the slider come with the GUI.

## What must never be in a log

- Passwords, keys, and parts of them
- What a person types: at a prompt, over SSH, in a document. For an SSH command only its length, as now
- What is in files, network packets, the clipboard, or windows
- Names of a person's own files. It says `a file in Home`. Only debug shows the name
- Memory or stack contents in a crash record. The processor's registers only in debug, because a key could be in them

There is no filter that searches for secrets: it would miss some and people would trust it. The rule is for whoever writes the line, and **a test checks it:** it types a made-up word at every place where a person can type, then looks for it in all logs and in the log's memory.

**When there are users** (roadmap 13): an administrator can read everything, a user only the lines of their own programs. That needs a user's name in the line, added then.

## Building it, in this order

Each step is a build of its own, tested alone in QEMU.

| | Step | The test |
|---|---|---|
| 0 | **Stop copying windows into `BootLog.TXT`.** Keep only the start-up text | Type a made-up word in a terminal and wait 30 seconds: it isn't in the file. Today it is |
| 1 | **`LogPut`, the line and the memory.** `SysLog` and `UsbLog` stay and call it | Four processors and an interrupt write 100,000 numbered lines: each is there or counted as left out, none is mixed. Again with memory full. A text of 10,000 letters is cut and harms nothing |
| 2 | **`dmesg`, `LogShow` and `LogRead`, from memory** | Known lines in, each filter gives exactly the right ones. The Messages window starts with the first line |
| 3 | **The writer, in `C:/Logs`,** with limits and old files | Full disk, read-only disk, a stick pulled out while it writes, a part that writes without end: the system runs on and the limits hold. `power_cut.py` at each moment of a write: the disk check finds no fault and older lines are whole |
| 4 | **Protect `System/Logs`** in the updater and in the rule for A and B. Nothing moves yet | From A to B and back to A, with a file in the folder each time: it is still there and the same |
| 5 | **Move to `C:/System/Logs`,** when both systems have step 4 | Both systems and a failed update write in the same files. Nothing new in the root of C |
| 6 | **Crash records** | Crash in a task, in an interrupt, on the second processor, and while a line is written. After the restart `Crashes.log` has the last line before it. After a cold start it says "not a clean stop". Then on the HP and the MacBook |
| 7 | **Ring 3** | A program that tries to fake a line, another name and a level, and one that writes without end: only its own lines, within its limit |
| 8 | **The old places move over,** one at a time | For each: cause the message, find it in the right file, and nowhere else. The test with the made-up word, everywhere |
| 9 | **Settings and `LogReport`** | Change the level while it runs. Known addresses don't appear in the report |

A week of running, on the HP in debug, comes before it counts as finished.

**Order inside step 8,** the ones that hide most first: exceptions and compile errors (`AdamLog`, `AdamErr`), NVMe and SATA, ring 3 crashes, SSH, firewall and intrusion alerts, updates, network, the start-up log with its list of devices, then what is left. Each old message gets a part and a level when it moves. Until then `SysLog` counts as part `kernel`, level `detail`, `UsbLog` as `usb`.

**`BootLog.TXT` goes last,** because the menu, the help and our own tests read it. `UpdateNet.TXT` and `UpdateTry.TXT` aren't logs but notes that the updater needs. They move to `C:/Boot` with the root of C, and both places are understood for one version.

## As built

*31 December 2026. The kernel's part is `Kernel/Log.HC`, the files `StartUp/LogFiles.HC`, reading `StartUp/LogShow.HC`, the test `tools/tests/log_vm.py`.*

| Step | State | What was seen in QEMU |
|---|---|---|
| 0 | Done | `log_vm typed`: a word typed in a terminal is in no file of `C:/Logs` and not in the log's memory. `log_vm early`: the same for an answer typed while the system still starts |
| 1 | Done | `log_vm memory` |
| 2 | Done | `log_vm show` |
| 3 | Done | `log_vm files` and `log_vm cut` |
| 4 | Done | `log_vm slots` |
| 5 | **Waits.** Both systems of a computer need step 4 first. Then only `LOG_DIR` in `LogFiles.HC` changes. The old `C:/Logs` is not deleted by any code | |
| 6 | Done in QEMU | `log_vm crash` and `log_vm crash_uefi`. On the HP, 2 January: a crash on purpose, restarted by the watchdog, was in `Crashes.log` afterwards. **Not tried on the MacBook** |
| 7 | Done, except for a crash of a program without a window | `log_vm programs`, and `Log` in `ring3_vm` |
| 8 | Done, except for what is listed under "Not moved yet". Made-up firewall and SSH lines and a faulty SSH command were tried. A real SSH login, a real disk error and a real intrusion alert were not | `log_vm moved` |
| 9 | `LogReport` and the command `LogSet` are done. The slider isn't there | `log_vm moved` |

**Where it is simpler than the design, or different:**

- **The start-up text ends with the first key.** It is recorded only until a person presses a key that a program could get. Before, an answer to a question during the start could have been recorded together with the text around it. Pressing a key to watch the start doesn't count, that key goes to no program
- **`LogText` instead of `LogRead`.** `LogText("usb 1h")` gives the lines as one text. The Console window uses `SysLogSince`, which existed already: the lines after number N
- **The hourly limit.** A file takes at most four times its size limit in an hour, then the rest is only counted. Errors and warnings may use one limit more, so a part that never stops can't hide them. The design had no such limit. Without it a fault that never stops would write all day
- **One write can be 32 KB,** for `Crashes.log` 96 KB, so that the lines before a crash and the crash itself always fit. The size is looked at before each write, so a file never gets larger than its limit
- **A power cut while a file moves up** leaves it with two names for the same data. The next start removes the older name. Without that, this log could never change over to a new file again
- **One file that can't be written or can't change over** to a new one doesn't stop the others. It is tried again each minute, and lines that have no space meanwhile are counted. A change-over that stopped half-way goes on where it stopped, and deletes no second old file
- **A disk that can't be written at the start** is looked at again each minute. The lines wait in memory. The start's own line comes when its number is known, until then it is only in memory ("Start without a number")
- **What the log's own writing causes stays in memory.** A disk that reports an error while the log is written would else cause the next write. That holds for repeated lines and for left out ones too. Only what the task `Log` says on purpose goes to the files
- **How a start ended** is in `Logs/Start.TXT`. `stopped` is written last, after all lines and a flush of the disk. `incomplete`: the computer was stopped, but something didn't get to the disk, and the next start says so. `running`: it never came to a stop
- **A crash record is cleared only when that crash's own line is in `Crashes.log`.** If the line couldn't be taken, or the stop took longer than its three seconds, the record stays and the next start tells of it. It may then be in `Crashes.log` twice
- **The crash code needs no lock and isn't misled by other processors.** A line counts only when it is complete. What was replaced while it was copied is left out. The next start checks each line of the record, not only its sum
- **Free space** is counted, but the count stops early: at 64 MB or 5 percent. Counting everything would take too long on a large disk
- **`C:/etc/Log.TXT` is made only when somebody changes the setting.** Without it a computer is quiet. The HP and the MacBook need one with the line `all debug`
- **One Logs folder for A and B.** While B runs, a look for `Logs` inside `SystemB` goes to the one in the real `System`. The updater leaves `System/Logs` alone
- **A crash record** is 26 KB at most: the last 60 lines, what happened, and the callers' names. It is kept in up to three places with the same content. One lies below 2 GB and one above 4 GB, each in the largest usable range of the firmware's memory list, if that has 64 MB or more. They are chosen before the memory pools are made and belong to none (`MemCrashLook`), because **the system clears all memory of its pools at each start** (`MemInit`), before anybody could look for a record. They follow from the list alone, so the systems A and B use the same ones. The third is address 0x84000, which an old BIOS may clear. It is used only if the kernel doesn't reach up to it and the list calls it normal memory; on the HP a reserved page lies in it. Without a large range the first place is ordinary memory, as it was before, and then a record there is lost
- **What is proven about that:** in QEMU the record survives a reset with BIOS and with UEFI. QEMU's BIOS does clear 0x84000 at a reset (seen from outside), so with BIOS and no memory above 4 GB only the place below 2 GB counts. By the code, memory from the pools can't keep one while `MemInit` is on. Not proven: that UEFI firmware ever wiped the earlier place, as this file said, and what the firmware of the HP and the MacBook does with the new ones
- **The start believes a record** only if its mark, size, checksum and each line are right. The newest good one counts, then all places are emptied. If writing to a place crashes, that place is left out and the others still get the record; then the callers' names are missing. When somebody goes on from the debugger and restarts normally, the record is cleared, if the line is in `Crashes.log`. If nothing survives there is no record, and nothing breaks
- **Ring 3:** `Log("text %d",n);`. A program without a window that crashes is not in the log yet: its end is handled in `Kernel/Ring3.HC`
- **Exceptions are a `detail`.** Most are caught and mean nothing. One that nobody catches is a crash. Neither they nor compile errors appear on the main terminal any more
- **Disk errors of NVMe and SATA** are no longer printed in the window of whoever used the disk
- **Not moved yet:** the desktop's and the stick tray's messages (`Classic.HC`, `UsbTray.HC`), which still count as part `kernel`; the network's address and time; and `BootLog.TXT`, which goes last
- **`LogReport;`** shows the report and sends nothing. Network addresses and card addresses become `address 1`. **Not hidden:** task names, and names of files in compile errors
- **The slider** in the Control Panel isn't there. The setting is `LogSet("debug");`, `LogSet("usb debug");`
- **Switching off with the Start menu** and a restart both write everything first and count as a clean stop. Every way down stops the log last, see [SHUTDOWN.md](SHUTDOWN.md)

## Questions for Steve

**Answered, 31 December 2026, 15:45: yes to all five suggestions.** Before that he said: "You have to make it robust. As functional as Linux, but it can be your own design. And it has to be out of the way, a back function that we don't have to think about a lot. Just maintain all of the logs." For question 5 the yes holds as it is written: he is asked once more on the day, before the old folder is deleted.

1. **How much does a new computer write by default?** *Suggestion: quiet. The HP and the MacBook: debug, until 1.0*
2. **Should the log say which programs a person starts?** It helps to find faults, but it is also a diary. *Suggestion: no. Only when a program crashes, is stopped, or asks for something. In debug yes*
3. **Network addresses of other computers,** for example who logged in over SSH: may they be in the log? *Suggestion: yes, a break-in can't be understood without them. `LogReport` hides them*
4. **How much is kept?** *Suggestion: 16 MB and 90 days, in debug 64 MB*
5. **May the old `C:/Logs` be deleted** on both computers when the new logs work? The old file can hold text you typed. *Suggestion: yes, after you have looked whether you want anything from it*
   **Steve, 2 January 2027: yes, they may be deleted** on the HP and the MacBook. "I don't care about those. Those are two developer systems that are up to the whims of the gods." *Not done yet: step 5 is still to come, so the new logs are written into this same folder. The question in the roadmap said wrongly that the old folder was out of use. It is deleted when `LOG_DIR` has moved to `C:/System/Logs` on that computer.*

## Left out on purpose

- **Writing to a disk during a crash.** A broken system could damage files
- **Crash records in the firmware's memory.** It is small, wears out, and the MacBook has had trouble there before
- **Sending logs to another computer.** It would need encryption and a yes. SSH fetches them
- **A binary log or a database.** On Linux people complain that `journalctl` is needed to read one. Text can be read with anything, also from a broken disk
- **Protection against someone who controls ring 0.** They can change any log
- **Compressing old files, a log for each program, live search, charts.** Not needed at 16 MB

## Where messages go today

*Read in the source of e287318. Paths are in `src/System`.*

| What | Where | What happens |
|---|---|---|
| `SysLog` | `Kernel/BlkDev/SysLog.HC:18` | 64 KB in memory. Line 20 asks for memory. Line 37 moves the whole 64 KB for each new line once it is full, with interrupts off |
| Who calls it | `Network/NetIDS.HC:175`, `Compiler/CExcept.HC:128`, `Drivers/Battery.HC:163`, `Update/Update.HC:779` to `795`, `Desktop/UsbTray.HC:122`, `StartUp/SlotWatch.HC:65` to `80`, `Desktop/Classic.HC:531`, `Adam/DolDoc/DocBin.HC:61`, `Kernel/BlkDev/DskUsb.HC:111`, `Kernel/KeyDev.HC:137` | Part of the text, in no fixed form |
| Output of tasks without a window | `KDBackground`, `Kernel/KeyDev.HC:113` | Goes to `SysLog` once the desktop is there |
| `UsbLog` | `Kernel/BlkDev/DskUsb.HC:99`, also used by `DskUsbL.HC` | Its own 32 KB, the first lines only, and `SysLog` |
| Start-up text | `BootRecord`, `Kernel/KeyDev.HC:3`; `Kernel/Display.HC:205` | Up to 1 MB in memory until the desktop is there |
| Start-up log | `StartUp/BootLog.HC:88`, repeated at `162` | Writes the whole file again when anything changed. Line 126 has the pointer's position and `StartUp/NetBoot.HC:58` the packet counters, so with a network or a moving mouse that is probably every 10 seconds. It prefers a stick that has a `Logs` folder |
| Copy of windows | `BootDocTail`, `BootAdamTail`, `StartUp/BootLog.HC:56`, `78` | Typed text in the file |
| Loader | `Boot/UEFI/LdrFiles.HC:16` | `TOSLOAD.TXT`, for one start |
| SSH | `Network/Ssh/Ssh.HC:94` | 4 KB in memory. Commands only as a length (line 822) |
| Updater | `Update/Update.HC:16`, `739`, `779`; `StartUp/SlotWatch.HC:18`, `32` | `SysLog`, and two notes in `C:/Logs` |
| Exceptions | `Kernel/KExcept.HC:119`, by `AdamLog`, `Kernel/Job.HC:423` | In the main terminal on the desktop |
| Compile errors | `Compiler/CExcept.HC:87`, `103`, `131`, by `AdamErr`, `Kernel/Job.HC:433` | The same |
| Crash, debugger | `Kernel/KDbg.HC:642`, `686` | On the screen only |
| Crash in the development window | `Adam/Develop.HC:313` | In that window only |
| Ring 3 crash | `Ring3/Host.HC:1183`, `Kernel/Ring3.HC:955` | In its window only |
| NVMe, SATA | `Kernel/BlkDev/DskNVMe.HC:108`, `DskAhci.HC:68`, `116`, `125`, `139` | In the window of whoever used the disk |
| Firewall | `Network/Fw.HC:60` | The last dropped packets, in memory |
| Intrusion alerts | `Network/NetIDS.HC:165`, `183` | `C:/etc/IDSEvents.TXT`, 32 KB, starts again from nothing when full |
| Messages window | `Console`, `Adam/DolDoc/DocTerm.HC:213` | Shows `SysLog`, not the start-up text |
| Restart | `Reboot`, `Kernel/KMain.HC:127`; the menu, `Desktop/Classic.HC:1296` | Saves no log first |
