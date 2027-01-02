# Notes to Claude Code

Steve also talks about CalicOS with Claude in another chat, by voice: the **planning chat**. It writes plans, and it can't reach the coding session. **It plans, Claude Code does the work** (Steve, 31 December 2026): it changes only plans and these notes, never the source or the web page. So it leaves notes here. Set up by Steve, 30 December 2026.

**For the overseeing Claude Code session on the ThinkStation:**

- Look with `tools/notes.sh`. It prints only the notes that are new or changed since the last look, and nothing otherwise. `tools/notes.sh --list` shows the titles of all, `tools/notes.sh 47` shows one
- **No timer.** Don't run `tools/notes.sh --wait` in the background any more (Steve, 30 December 2026)
- Look at least when you start, and each time you finish a step
- Take a note up when the step in hand is done, unless it says **now**
- When a note is done, or can't be done, move it to **Done** with the time and one or two lines. The planning chat moves old ones to [NOTES-OLDER.md](NOTES-OLDER.md). Questions back go there too: the planning chat reads this file when Steve asks. The details go in the usual progress file

**What a note may do.** It passes on what Steve said, or something the planning chat found, and says which of the two. It never replaces Steve's own word for writing to disks, deleting, power, keys, or making something public: ask him. If a note doesn't fit what he told you himself, ask him.

Everyone can read this file. No passwords, keys, or private things.

## Open

**73. Shorter files, and a system that saves tokens.** *Steve, 2 Jan 14:28:* "You can tell it to do things differently, and you can optimize the MD files and design a system that works for the ideal token usage over time." He let the planning chat change these files itself this once. **Now, at the end of the step in hand:**
- **Changed already:** AGENTS.md is short, its manuals are in [TEST-TOOLS.md](../TEST-TOOLS.md). `tools/notes.sh` shows only notes that are new or changed; before, one new note printed all of them again, about 20,000 tokens. Older notes are in [NOTES-OLDER.md](NOTES-OLDER.md), and the background of the roadmap is in [ROADMAP-BACKGROUND.md](../ROADMAP-BACKGROUND.md)
- **Please do:** read [TOKENS.md](../TOKENS.md) once and work by it. Let a cheap helper sort NOTES-OLDER.md: what is done goes to its Done part, with your check
- **The claude.ai connectors are off on the ThinkStation** (2 Jan, Steve said yes in the code chat). It works from the next session on. The CalicOS tools stay

**72. A new code chat with each version.** *Steve, 2 Jan 13:23:* "As we hit a new version, I should close out the code chat and start a new one." So when a version is finished (0.1.5, 0.1.6 and so on), commit everything, bring "Now" in [MAIN.md](MAIN.md) up to date so that a new session can go on from it, and tell him that it is a good moment to change. He closes the chat and starts the new one himself.

**47. Only the core system for now.** *Steve, 31 Dec 15:04:* "Put them on pause. I only want core OS working. For now, everything else can wait." This goes before the other notes here.
- **Windows aren't core** (15:11): "I don't think that the window work is really core OS. That's GUI. So let's move the window work out of the core OS, please." The order is now: **core, then GUI, then everything else**
- **Logging comes straight after the memory work** (15:11): "The logging should probably happen after the memory." Before the rest of ring 3, the root of C and video. The design first (note 37)
- **Drive encryption (13a) and WireGuard (15b) wait for version 0.2** (15:13). What is planned for it is in [VERSIONS.md](../VERSIONS.md#planned-for-02). 0.1 stays the core
- **GUI, after the core:** the standard window (10), themes (10c), the desktop (14), the Control Panel and CalML (15, 16b), and the notes 25, 34, 35 and 39 and what is left of 33. *The planning chat read "that's GUI" to mean these too, not only item 10.* What is finished stays, and something broken in the GUI is still repaired. A core part that needs something on the screen, such as logging or the login screen, uses what there is today
- **The core** is items 1 to 16a on the roadmap, without the GUI and the ones on hold. Video (10a) stays in it. The pointer (15c, note 50) doesn't any more (15:32).
- **What Steve says about the user interface isn't core** (15:32). Comments about how something looks, feels or moves go on the GUI list for later, also when they arrive as new notes. They never become the main work by themselves. The exception is when something can't be used at all or loses data Logging (9c) is in it, and so are the notes about the root of C and typed deletes
- **Paused,** he said yes to these by name: computers that work together (16c), This Computer (16d). *The file index (16e) was one of them until 2 January, see note 64*
- **Also waiting, as "everything else":** the system in memory and video memory as a disk (note 44), more cats and new cat tricks (41, 46), the database window, more small programs, the music player, games, Atari and chat. Nothing that works is taken out, and what is half done is finished or left so that it does no harm
- Nothing is dropped. When the core works, ask him what comes first

**58. Finish the core sooner.** *Steve, 1 Jan 12:21,* asked what would hurry it along. The planning chat proposed the first two points below, and he said: "Can you manage all of that?" Nothing that runs now is stopped for it.
- **Encryption for the web and email (TLS, 16) moves to version 0.2.** Don't start it, no design either. The encryption in our SSH server and client stays as it is and is still repaired
- **Routine work goes to a cheaper model** (which one for what: note 66), so that his allowance lasts longer. Helpers that run tests, read long logs, write records and help pages or search the source don't need the strongest one. Kernel, compiler, memory, storage, USB, the loader, security and the last look before a merge stay with the strongest. When a cheaper one fails twice at something, the strong one takes it. Codex still takes what it can
- **Don't run into the five-hour limit.** *Suggestion of the planning chat:* your log says that eight side jobs together used it up last night, and nearly everything stood still from 02:45 to 04:00. So the main work always keeps enough for itself, and note 53's two side jobs are the rule again once the week's quota has started anew. What Steve starts or asks for himself, he decides
- **One line in the log after a few days:** did it save anything? If the cheap work has to be done again too often, go back

**59. For every computer, not for the HP and the MacBook.** *Steve, 1 Jan 12:29:* "I don't want to get into specific development for specific systems. I want all the development to be towards the generic installer." A standing rule, now in the roadmap's [rules for every part](../../ROADMAP.md#rules-for-every-part).
- **Our two computers are for testing.** A fault found on one of them is repaired so that it helps every computer with the same part. Drivers for a chip stay, such as the network chips and the trackpad: they belong to the chip. So do repairs for a chip's known faults, chosen by its number
- **Faster drawing (write combining)** is for every computer. Check what the processor can do, and fall back to today's way where it can't. Measure the MacBook as well
- **A default found on one computer is no default for all.** Sizes, waits, addresses and limits come from what the computer reports
- **One installer.** `NvInstall.HC` and `MacInstall.HC` grew out of one computer each, and `Install.HC` already asks for a kind of disk. Everything new goes into the one installer and the one image ([LIVE-ISO-DEPLOYMENT.md](../LIVE-ISO-DEPLOYMENT.md), 23a)
- **When there is time, as a side job:** go through the source for what is made for only one of the two, and write down what you find. `tools/hp` is for our own work and may stay, as long as nothing in the image needs it
- Nothing that runs now is stopped, and build 9 doesn't wait for this

**70. Terry's examples don't go into the release, and nobody works on them any more.** *Steve, 2 Jan 13:11:* "Let's exclude all of Terry's demos and examples. Stop development on them, hold them as is, free up the cycles, and don't include them in the release. They're not necessary, so exclude the files for now."
- **Stop now:** no more converting for ring 3, no repairs, no tests of them in the rounds. What is half done stays on its branch
- **Certain: all of `Programs/Examples`** (152, except our `Sqlite.HC`). They stay in the repository as they are, in a place that no image is built from. So they can come back
- **His 35 games and 8 programs stay in** (13:12: "Yeah, keep them in, and we'll just add more demos and samples as we have time to convert them. But for now, I'm not going to spend any time converting them"). The move into Demos, note 65, goes on, without the folder for examples. The 43 examples that run behind walls already can come back first, later
- **Nothing in the system may miss them.** Look for `#include` and calls from `C:/System`, for tests that use one as their material (those get a small program of our own), the compiler's tests, and the tour. Links in the help (about 630) become plain text, or go with their page if it is only about an example. A check that no link is dead
- Learning to program shouldn't end with this: a few examples of our own come later, as a GUI-time job, not now
- An update takes them off the computers, but nothing a person changed
- `STILL-RING-0.md` gets short: after this, no program that we ship has full rights. **So step 7 there, closing ring 0 to applications, can follow**

**68. A clean code base from start to finish, before the public release.** *Steve, 2 Jan 13:03* (Q19). A condition for the release, together with the new video (Q18). It includes the history on GitHub: the dictionary, Terry's essays, slurs, his address, phone number and e-mail, and whatever the last look finds.
- **Write the plan now, do it once, shortly before the release,** and only after Steve has read the plan and named the day. Nothing is rewritten before
- **The narrow place:** after a rewrite GitHub still keeps the old commits in pull requests, in copies by others and in its store, until its support removes them. So compare two ways: rewriting this repository, or **a new public one that starts clean,** with this one kept private as the full record. *The planning chat thinks the second is simpler and surer,* and it loses nothing that he wants to learn from
- A complete copy with everything first, in two places, and tried out
- Lists of searched words, and our own report `docs/TERMS_AUDIT.md`, which quotes the worst ones, don't belong in the public one either
- Licences and credit to Terry stay as they must be
- Checked at the end by searching every version of every file, not only the newest

**69. The network icon beside the clock says more.** *Steve, 2 Jan 13:04:* "Needs to have an indicator of activity, of the link state. If the cable gets unplugged, it needs a red X." **GUI list, not now.** It blinks when data moves, shows a red X without a cable within a second or two, and says in words what is wrong when one points at it. Needs the link state from each network driver, also when it comes back.

**67. The old dictionary goes out, ten words of ours come in.** *Steve, 2 Jan 10:51,* after he heard that the old Webster's has racial slurs as entries, and the word list for completing too: "Oh yeah, we have to fix that. ... What if we weeded the dictionary down to 10 samples? So that everything functioned, but they were nice generic samples."
- **Both files,** `ACDefs.DATA` (26 MB) and `ACWords.DATA` (1.3 MB) in `System/Adam/AutoComplete`, are replaced by small ones in the same format, with **the same ten words** and meanings. Nothing is filtered out of the old ones: a filter would miss some
- **The words and their meanings are written new,** friendly and everyday. *Suggestion:* apple, bridge, cat, garden, island, lantern, music, river, star, window. Not copied from a dictionary
- **Everything that uses them still works:** word lookup, completing while typing, the Vocabulary quiz (four meanings of ten, never the same one twice in a question), and the three examples (WordSearch, PhoneNumWords, SuggestSpelling). A word that isn't there says so in plain words. Look for anything that expects a large file or a fixed place in it. `ACDictGen.HC` makes both files, so more words can come later
- Names from Calico C are completed as before. They don't come from these files
- **An update takes the old files away** on every computer, also unpacked or second copies
- **Then look once more** through the whole source, the pictures' names and the finished image for slurs, and write down what was searched and found. The search words stay out of the repository
- Help pages, About and licence notes that name the dictionary are corrected. Measure the image again: size, build time, start-up, memory
- **When:** after build 15, in the next build. It is a small job, and has to be done before anybody else gets a copy. Git's history stays as it is

**66. The week's quota, and every helper on the cheapest model that can do its job.** *Steve, 2 Jan 10:33 and 10:36.* The rules are in [TOKENS.md](../TOKENS.md) now, together with the ones from notes 53 and 58.
- **Full speed until Sunday, 3 January, 7 pm Eastern,** because usage counts half until then. No limit on side jobs until that time
- **After that moderate:** two side jobs at most, and only what moves the core. No stop on purpose: he expects to run out, and then upgrades himself
- What to do with the full speed, in this order: 0.1.5, then accounts (13) and the IPv4 upgrade (15a) side by side, then the settings files (12) and the rest of the walls (16a), then designs for what comes after the core
- One line in the log in the morning and in the evening: how much of the week is used

**65. Everything Terry made goes into a Demos folder.** *Steve, 2 Jan 01:45:* "I want all of the games that used to be under the demo folder to get moved back to the demo folder because they're not really games." He was told that this includes real ones such as Tic-Tac-Toe and Flap Bat: "All of Terry's games put in the demos." *And at 01:47,* asked about the applications: "Yeah, everything Terry made, put in demos, and then under demos, sort by games and other stuff." This is about games, programs and examples, not about the system itself.

| Folder | What goes in |
|---|---|
| `Demos/Games` | All of `C:/Games` except Solitaire and Minesweeper: 35. The 31 from his `Demo/Games`, and KeepAway, Titanium, ToTheFront, X-Caliber. Their help pages too |
| `Demos/Programs` | Budget, GrModels, Logic, Span, Strut, TimeClock, Vocabulary, CalicoMusic (his Psalmody) |
| `Demos/Examples` | All of `Programs/Examples`, about 150, in the folders they have now. Our `Sqlite.HC` is the one that isn't his: it goes to our own |

- **Where:** `C:/Programs/Demos`. *Suggestion of the planning chat:* so the root of C stays as it was agreed, and the same rules for programs hold there
- **What stays:** Solitaire and Minesweeper in `C:/Games`. Eyes, the music player and OldDisks in `C:/Programs`. Those are ours
- *Suggested:* Bridge Builder and Ship Builder (Span, Strut) in `Demos/Games`, because one plays them. Whoever looks for them finds them there first
- **Start menu:** Demos is an entry of its own beside Games, with Games, Programs and Examples in it, by their proper names, as soon as the menu is rearranged (note 35). Until then it opens the folder the way Games does today. Calico Music stays reachable from the desktop where it is today
- **Nothing gets lost:** best scores, saved games, songs, budgets, work times, and what a person allowed a program, also when a folder's name was made from the path. All the links in help (the examples alone had 630), `DemoIndex.DD`, the tour and tests, the lists of what runs in ring 3 and what doesn't, `ProgSystem` in `DocPopUp.HC`, About, the Command Prompt's search for programs, Files' special rules for these folders
- **An update takes the old files away,** but nothing that a person put there or changed
- Nothing is deleted or rewritten, and Terry's credit stays. The ring 3 tests pass as before. A check that no link or `#include` still names an old place
- **When:** after build 13, moved by a script, as one commit of its own. It isn't needed for 0.1.5, and it doesn't belong beside a job that changes the same paths

**64. Logs and files searchable with SQLite.** *Steve, 2 Jan 01:42,* on copying the logs into SQLite beside the text files: "Oh yeah, definitely implement that." And: "And file indexing also." So 16e isn't paused any more. The plan: [SEARCH-INDEX.md](../SEARCH-INDEX.md).
- **Nothing may depend on SQLite** ("we don't want to rely on SQLite"). Text logs stay the real ones, both databases can be thrown away, and saving a file never waits for them
- **When:** it doesn't hold up 0.1.5. Step 1 is only a table of all our computers' logs on the ThinkStation. It can begin as a side job, and saves you from reading long logs
- **A search to go with it** ("We'll have to create a search, I guess. Or enhance what's there"): one function that everything asks, `find` in the Command Prompt, and a plain Start > Search window. Part 3 of the plan
- The search boxes in the Start menu and Files are GUI and wait for it

**63. Tools for the CalicOS machines, and a worker that spends the API credits.** *Steve, 2 Jan 01:38:* "Yes, make it work. And I don't have the API key yet. It's going to be a few more days. But once I do, I would like to be able to plug the key in and start grinding away at those tokens." He worries that the plan's usage runs out too soon. The plan: [API-WORKER.md](../API-WORKER.md). It builds on note 56 and goes before the rest of note 55.
- **Begin now as a side job,** beside build 13 and the Command Prompt. Everything up to the key is ready and tried with pretend answers before about 4 January
- **First the MCP tools** (`run`, `read_file`, `log`, `screen`, `test`, `restart`), because you can use them yourself at once, without a key
- **Then the worker** with its queue, limits and log, and twenty jobs that wait for it
- **No call that costs money before he has put the key in himself.** No credits are bought and auto-reload stays off
- It never merges. Your reading costs the plan's usage, so its reports are ten lines at most

**62. A Command Prompt, like a small DOS.** *Steve, 2 Jan 01:21:* "Let's make the boot option for command prompt refer to that new command prompt, and let's use it like a DOS, but we'll just call it command prompt. ... A very limited command interpreter, but functional. And we'll add more stuff as we go." The plan, with the commands: [COMMAND-PROMPT.md](../COMMAND-PROMPT.md), roadmap 16f.
- **When:** as he told you himself: 0.1.5 needs it, and you schedule it. That replaces what stood here
- **Safe mode in two kinds,** with the Command Prompt and with the Calico C Shell (01:24)
- **It is core,** not look and feel: he wants to start the computer with it
- Today's Terminal isn't replaced. It stays as the Calico C Shell, and step 6 gives it that name

**60. The HP and the MacBook work too, as you see fit.** *Steve, 1 Jan 12:31:* "The Mac and the HP are also to be used for development. In any way possible that saves us time, their compute power, their processing, their memory. ... But these are just tools to be used at the discretion of Claude Code."
- **You decide** what runs there and when, without asking: compiling, the compiler's tests, random programs, long runs. Your log says that tests there don't wait for a virtual machine
- **It changes one line of note 53:** a side job may use them too, when the main work doesn't need them. One job at a time on each, and both are free again when a build has to be tried
- What gets built for this stays a tool of ours and no part of the image (note 59)
- **Another system and the disks too.** *Steve, 12:33,* when the planning chat had written that this still needs his word: "No, they can do that. If Claude wants to install something like Arch Linux on the HP and run a big task and then take it off, it is more than welcome to do that. These are tools that are completely at the discretion of Claude." So the internal disks of the HP and the MacBook may be wiped and filled again without asking. This is his word for these two computers and for nothing else: not the ThinkStation, his laptops, or a stick or disk of his that is plugged in
- **Before a disk is wiped** (*suggestions, how is up to you*): be sure it is the right computer and the right disk. Copy what isn't in the repository, such as settings, keys and the working loader, to a place outside it. Have a way back that needs nobody at the machine. The MacBook has no watchdog, so the HP is the better one for this. Put CalicOS back afterwards, because both are needed for the hardware tests of a build
- **Is it worth it?** Linux on the HP could carry virtual machines and builds away from the ThinkStation's slow disk. But then no build can be tried on it. Starting Linux from a stick or the network would leave its disk alone
- **Unchanged:** the watchdog before new CalicOS code on the HP, and no USB control transfers over SSH on the Mac

**53. Side jobs while you wait. A standing rule.** *Steve, 31 Dec 15:20:* "Make it so that it is a little bit more productive, but it doesn't step on its own toes." How many at once: note 66. The first version, with its history, is in Git (before 2 Jan 14:30).
- **While a build or a test runs, have a side job going.** You choose it, without asking. Tests and builds that need no model don't count
- **The core first.** Side jobs work ahead on their own branch and needn't merge. Each ends with a short page: what is done, how it was tested, what is left or unsure, which files it touches, which commit of `main` it started from
- **Not on its own toes:** only files that no other job touches, its own branch, work folder, disk images, ports and names. One full build at a time on a computer. The HP and the MacBook go to the main work first
- **Into `main` one at a time,** with its tests passed on what is really merged, and not while a build of `main` is being tested
- **Finish one before the next.** What doesn't work after a fair try is written down and dropped. The same tests and the same last look as always

**56. A second helper beside Codex: Claude through the API, on the ThinkStation.** *Steve, 31 Dec 15:42:* "My goal is to have Claude Code on the ThinkStation able to outsource some tasks to Codex, and also able to outsource some tasks by routing them through the Claude API. Just like it calls Codex." Make the script now, as a side job, so that everything is ready. It is a tool on the ThinkStation, not a part of CalicOS.
- **How:** a small program with the [Claude Agent SDK](https://code.claude.com/docs/en/agent-sdk/overview). It takes a task and a folder, works there, and gives back the answer, what it changed and what it cost. You call it as you call Codex, and the same rules hold: its own branch and folder, side jobs only, nothing merged without your look and the tests
- **Why the SDK:** his plan has $100 of API credits each month, and they cover the API and the Agent SDK, not Claude Code itself. [The rules](https://platform.claude.com/docs/en/about-claude/api-credits-for-subscribers), read on 31 December. They run out at the end of each billing month and don't carry over
- **When it can be used:** he can claim them after seven days on the plan, so in about four days. Until then test everything with a pretend answer. **No call that costs money before he has put the key in**
- **The key:** in one file outside every repository, readable only by him, for example `~/.config/claude-helper/key`. The script reads it only for its own call. Don't set `ANTHROPIC_API_KEY` for the whole system: then your own session would use the key instead of his subscription
- **Money:** a limit for each task and each day that he can change (*suggested:* $5 a day to begin with), a log with date, task, model and cost, and one command that shows what is left of the month. At the limit it stops and says so. A cheaper model for simple tasks
- **For Steve, when it is ready:** one command that asks for the key and saves it without showing it, and one that tests it with a tiny question. Write both down in three lines

**55. Claude on CalicOS, moved up.** *Steve, 31 Dec 15:30:* "If we get that running sooner, then Claude Code on the ThinkStation could hand off some tasks to CalicOS to accomplish through its own Claude API connection. Prioritize that because that helps get more work done. Don't supersede anything that's being worked on currently. But that's a higher one."
- **When:** nothing that runs now is stopped for it. After logging, before the rest of the core. So note 47 has this one exception. *Suggested:* the SSH client can begin now as a side job, on its own branch
- **The short way first,** because it needs no TLS and no accounts:
   1. The SSH client in Calico C. Most of the encryption is there in our server. It checks who it talks to, and is attacked like the server
   2. A small script on the ThinkStation, which holds the API key, calls Claude and logs what was asked and spent. The CalicOS machine's SSH key may start only this script. *Changed at 15:31, see the API key below*
   3. `Claude("...")` at the prompt and as a function for programs
   4. Jobs: you hand one over by SSH, it is worked on there, and the answer comes back as a file. First only reading: logs, reports, trying things out. Changes on that machine come later, each with a yes or within a folder made for it
   5. A tab with Claude Code itself, once the terminal can show it
- Directly, without another computer in between, waits for TLS (16)
- **The API key is typed into CalicOS** (15:31): "I would be able to just go into CalicOS and type in my API key, and then it would store that securely, and then it would take off and start using it." He knows that until the drive is encrypted (0.2) someone who has the drive can read it: "That's fine. We just need to make sure that doesn't get into the main build."
   - A page in the Control Panel: the key is typed or pasted, shown as dots, with Test and Remove. The page says plainly that it isn't encrypted on the drive yet
   - It is kept in one file of its own on that machine, hidden, readable by the system and not by programs in ring 3. Never shown whole again, never in a log, a crash report, the hardware report or `C:/Backups`
   - Without TLS it goes only through the SSH connection to the script, which uses it for that call and doesn't keep or log it
   - **Never in a build, an image, an update or the repository.** The file's name is in `.gitignore`, images are made from the source and never from a machine's disk, and the check before an upload (VERSIONS.md) looks for the file and for anything shaped like an API key, in the image and in every commit. The test that proves it: put a false key in, build, and see that the check stops it
- **Before the first call Steve decides:** a key of its own just for CalicOS, so that it can be cancelled alone, and a limit for each day in dollars. The API is billed apart from his subscription. Prepare everything up to there with a pretend answer, so that nothing waits for him. Never look for a key in his other projects
- *Corrected by the planning chat, 2 January:* the API credits do come on top of the plan, so this does give more tokens. What it gives is work done on the machine itself. Measure whether it helps

**2. Merging.** *Steve said yes, 30 Dec 17:46.* ARM64 and SQLite may be merged into `main`, each when its tests and the normal start-up checks pass. Then the renaming (10b) can go on. SQLite is in `main` since 31 Dec; ARM64 is left.

## Done

**71. Explain the faults in lwIP.** Done, 2 Jan 13:55. The explanation is ready in `handoff/lwip-faults.md` in Steve's private repository AI-HQ: 12 faults, each with version, place, cause, a program that shows it and a repair, an order for reporting, and the way lwIP takes private reports. All 12 were run again today on the last release and on the newest source. Nothing has been sent to lwIP. No released CalicOS contains lwIP.

Earlier ones are at the end of [NOTES-OLDER.md](NOTES-OLDER.md).
