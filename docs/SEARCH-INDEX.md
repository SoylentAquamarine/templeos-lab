# Searching files and logs with SQLite

**Asked for by Steve, 2 January 2027, 01:42.** Plan. The file index was paused and isn't any more.

- On copying the logs into SQLite beside the text files: "Oh yeah, definitely implement that." Then: "And file indexing also"
- "I guess we don't want to rely on SQLite. That would just make it more complicated"
- On the file index, 31 December: "That is certainly one of the operating system level things to add"

## The rule for both

**They are helpers. Nothing depends on them.**

- The text logs and the files are the truth. Each database can be deleted at any time and is made again by itself
- Damaged, full, missing, SQLite doesn't load: CalicOS starts, saves and logs as if they weren't there. One line in the log says so
- They never make anyone wait. Saving a file or writing a log line never calls SQLite. One background task with low priority does all the work, in batches, and pauses when the computer is busy
- They are made on the computer's own disk. Nothing is written to a stick that is only plugged in (note 49)
- SQLite is loaded after the desktop is there, and only if one of the two is on. A switch for each in the Control Panel. Not in safe mode, nor with the Command Prompt alone
- What costs memory and disk is measured before they are on by default

Both use the same background task, and the same code for making a database again. So that is written once.

## 1. The logs

`C:/System/Logs` stays as it is: eight text files, one line for each message. The background task reads what came since its last look and puts each line into one table. The fields are there already ([a line](LOGGING.md#a-line)): time, start, seconds, number, level, part, task, text.

- **The start and the line number together are the key.** So a line that is read twice is there once, also after a power cut
- **No new commands to learn:** `LogShow("usb warning 7d")` takes the database when it is there and up to date, and the text files otherwise. The answer is the same, which is a good test
- For harder questions: `LogAsk("SELECT part,count(*) FROM log WHERE level='error' GROUP BY part");`. It can only read. Ready-made ones: errors for each part, what is new since the last start, how often a message came on each day
- **It keeps lines longer than the text files,** because they are thrown away at their limits. *Suggestion:* a year or 200 MB, whichever comes first
- **The same rules about what may be in it** as for the text. Clearing the logs clears this too
- Its own messages must not feed it: a line about the database isn't a reason to write to the database at once
- **For all our computers together:** the ThinkStation fetches the logs of the HP, the MacBook and the test machines anyway. There, the same table with one more field, the computer's name, answers "every USB error on the MacBook this week". That is a tool of ours with ordinary SQLite, not a part of CalicOS. It saves Claude Code from reading long logs, so it may come first. The tools of [API-WORKER.md](API-WORKER.md) can use it

## 2. The files

One database for each of the computer's own drives: name, folder, size, date. Only names for now, not what is inside the files.

- **It hears of changes from the file functions.** They put a short note into a list in memory (made, renamed, deleted, changed) and go on. The background task takes it from there. Is the list full, or was the computer switched off in between, then that drive is looked through again, slowly
- **A drive that was changed elsewhere,** by Linux or another computer, is noticed at the start and looked through once
- `find name` in the Command Prompt and search in Files use it. In the Start menu, matching files and programs appear as you type. *The Start menu and Files are GUI and come later; the index and `find` come first*
- **A result is checked before it is shown:** is the file still there? So an index that is behind is never wrong, only incomplete, and then it says that it is still looking
- Left out: the Recycle Bin, temporary files, the databases themselves, and keys and passwords. Programs behind walls don't reach it
- With accounts later, nobody finds what they may not see

## 3. The search itself

Steve, 01:42: "So you'll have to tie it into the search. We'll have to create a search, I guess. Or enhance what's there."

**What there is,** by reading the source: `Find("text","*.HC")` looks inside files and can also replace, `FF("name*")` finds names, and Ctrl-F looks in the open document. The first two are for people who program, and go through the whole disk each time. Files and the Start menu have no search.

**So both:** one search underneath, made new, and everything asks it.

- **One function** takes the words, where to look and what kind: files, programs, logs. It gives back a list, a few results at once and more as they come, and it can be stopped. With the index it takes the index. Without it, it walks through the folders and says that this takes longer
- **Forgiving:** capital letters don't matter, the words can stand in any order, a part of a name is enough. Best ones first: the whole name, then the beginning, then somewhere inside, newer before older
- **Start > Search,** one plain window: a box to type in, and the list below it with name, folder, date and size. Click opens, as in Files. One more click shows the folder. Logs are a choice beside Files and Programs. *It uses the window parts that are there today; the better look comes with the GUI*
- **Words inside files** are a tick box, off at first. That still reads the files, only those whose kind and folder fit. An index of their contents isn't planned: our SQLite has no full-text search, and it would be large
- `find` in the Command Prompt: `find letter` for names, `find /t "some words"` for what is inside
- **The old ones stay** for programmers. `FF` may use the index, with the same results as before. `Find` with replace stays as it is: it changes files, so it must look at the real ones
- It never replaces or deletes anything

## When

The stop in the kernel, build 13 and the Command Prompt go first: 0.1.5 doesn't wait for this. Claude Code may begin with step 1 and with new files as a side job.

## Steps

1. [x] The table of all our computers' logs on the ThinkStation, with a few ready-made questions ([as built](#step-1-as-built))
2. [ ] The storage code review that SQLite waits for (11b). It is also the first long run of our SQLite, with data that can be made again
3. [ ] The background task: reads, writes in batches, makes a damaged database again. Tested with power cuts, a full disk, a wrong file in its place, and a stick pulled out
4. [ ] The logs in it. `LogShow` gives the same answers with and without, compared on many filters
5. [ ] The file index. Random changes for hours, then compared with the real folders: no difference
6. [ ] Measured: saving 1,000 files with and without, memory, the start, the size for 100,000 files
7. [ ] The one search function and `find` in the Command Prompt, with the same results with and without the index. Then Start > Search, the switches, help pages, the HP and the MacBook
8. [ ] With the GUI: a search box in Files and in the Start menu, and the Search window's final look

## Step 1 as built

`tools/logtable.py`: Python's own `sqlite3`, nothing of it runs in CalicOS.

```
python3 tools/logtable.py fetch                  # hp, macbook and the test machines; or name some
python3 tools/logtable.py errors --since 7d      # errors for each computer and part
python3 tools/logtable.py new macbook            # errors, warnings and notes of the newest start
python3 tools/logtable.py often "stick"          # how often on each day
python3 tools/logtable.py word hp usb            # every line of one computer with a word
python3 tools/logtable.py ask "SELECT ..."       # table log; read only
python3 tools/logtable.py status                 # when each was read, and lines not understood
```

Answers have 30 rows (`--most`) and say how many more there are. The MCP server has the same as `ask_logs`, which only asks and never fetches. The API worker's box doesn't get it.

- **The database** is `~/.local/share/calicos-logs/logs.db`, readable by its owner only. Deleted or damaged, it is made again from what is still there. It keeps lines that the computers have since thrown away
- **The key** is computer, start, line number and a fourth one, `life`: a fresh install counts the starts from 1 again, and so does an older copy of a disk from its own number. Lines belong to a start's earlier life when they are the same lines as there, or, with nothing to compare, when that start began within 12 hours of it. Else they get a new one. So two starts with one number less than 12 hours apart, with no line number in common, would be taken for one
- **Reading the real computers** goes through `onbox` and waits 3 s for it. Before anything is sent, the greeting of the SSH port has to say CalicOS: one under Linux is left alone. Only the list of `::/Logs` and pieces of the logs are read. At most 120 s for each computer; the rest comes the next time, and only what is new is fetched, also after a file moved up a number
- **Test machines:** every folder with log files in the `build` folder of a checkout is a computer of its own, `test:checkout/folder`. Logs that stayed inside a disk image aren't read, and the serial port's lines aren't either: they have no start and no line number
- **Lines that aren't understood** (damaged, or of an older form) are counted and left out
- Tests without any machine: `python3 -B -m unittest tools.tests.test_logtable`
