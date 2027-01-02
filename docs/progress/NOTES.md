# Notes to Claude Code

Steve also talks about CalicOS with Claude in another chat, by voice: the **planning chat**. It writes plans, and it can't reach the coding session. **It plans, Claude Code does the work** (Steve, 31 December 2026): it changes only plans and these notes, never the source or the web page. So it leaves notes here. Set up by Steve, 30 December 2026.

**For the overseeing Claude Code session on the ThinkStation:**

- Look with `tools/notes.sh`. It prints the open notes when there is something new, and nothing otherwise, so it costs next to nothing
- **No timer.** Don't run `tools/notes.sh --wait` in the background any more (Steve, 30 December 2026)
- Look at least when you start, and each time you finish a step
- Take a note up when the step in hand is done, unless it says **now**
- When a note is done, or can't be done, move it to **Done** with the time and one line. Questions back go there too: the planning chat reads this file when Steve asks. The details go in the usual progress file

**What a note may do.** It passes on what Steve said, or something the planning chat found, and says which of the two. It never replaces Steve's own word for writing to disks, deleting, power, keys, or making something public: ask him. If a note doesn't fit what he told you himself, ask him.

Everyone can read this file. No passwords, keys, or private things.

## Open

**71. Explain the faults in lwIP to the planning chat, before anything is reported (Q25).** *Steve, 2 Jan 13:24:* "Leave a note asking for explanation, and we're going to pick up the reporting. We need the details, though." And at 13:25: the explanation is for the planning chat, not for him, and the answer comes in this file. The planning chat looked in this repository and found only the question itself.
- **Answer here, under Done,** that the explanation is ready, with how many faults there are and where the text is. **The details themselves go in `handoff/lwip-faults.md` in Steve's private repository AI-HQ,** which the planning chat can read. *That split is the planning chat's, because this file is public and Steve wants the standard way of reporting, privately first.* So no details in here, in logs, commits, comments in the source or pushed branches until lwIP has dealt with them. If you can't push to AI-HQ, say so here
- **Begin with a few plain sentences:** what goes wrong, how bad it is, whether somebody could use it from outside, and whether CalicOS is affected
- **Then for each fault:** the exact lwIP version, the file and function, what sets it off, the smallest way to show it, and a repair if you have one. Say what was measured and what was only read in the source. Check whether lwIP's newest version still has it, and whether it is known already
- **Don't send anything to lwIP.** Steve and the planning chat take up the reporting when they have the details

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

**66. The week's quota: full speed until Sunday 7 pm, and every helper on the cheapest model that can do its job.** *Steve, 2 Jan 10:33:* 33% of the week was used after about 24 hours, and he sees ten background tasks. "Make sure that it understands. ... So it fires off those background tasks, and it's doing that at a higher level than it needs to." He doesn't want to lose quality. This makes note 58 exact and is a standing rule.

**First look, then change.** `/usage` and then `d` shows how much went to helpers in the last day. Write in the log which of the ten tasks are only programs (a build or a test costs no quota while it runs) and which are helpers with a model, and which one.

**Say the model each time.** A helper without one [runs on the model of your own session](https://code.claude.com/docs/en/sub-agents), the expensive one. So give `model` with every start, or make helpers of your own with it in `.claude/agents`. A fork always takes your model: not for routine work. *Suggested as a safety net:* `CLAUDE_CODE_SUBAGENT_MODEL=sonnet` in your settings, without the FORCE switch, so that Opus is possible where you name it.

| Model | Jobs |
|---|---|
| **No model at all** | Starting tests, waiting for them, trying again, collecting results, counting. A script or `fleet` does it. It wakes you when something failed or all is done |
| **Haiku, low effort** | Long logs, sorting failed tests, finding places in the source, records, lists, links in help |
| **Sonnet** | Writing tests, help pages, tools, programs that aren't part of the system, clear repairs with a test that shows the fault |
| **Opus** | Kernel, compiler, memory, storage, USB, loader, updater, walls, security, designs, a fault nobody understands, and the last look before a merge |
| **Codex** | What it can do, as before. It has its own quota |

- **Quality stays:** the same tests and the same last look. What a cheaper one gets wrong twice goes one step up, with what was found
- **Computers never idle, helpers only when needed.** Steve's word that no computer stands still is about processors and memory. Tests, random programs and builds can run day and night there without a model. It isn't a reason to start one more helper
- **Your own session costs too:** each message sends the whole conversation again. So no looking every few minutes whether something is done, long output into a file with the end of it shown, and a fresh start or `/compact` between two big jobs, with the state in MAIN.md first

**Full speed until Sunday, 3 January, 7 pm.** *Steve, 2 Jan 10:36:* "My plan is to use tokens as hard as I can until the end of the promo, and then I will moderate token usage until I run out, and then I will upgrade to the 200 a month plan." This replaces the budget that stood here (at most 70% by Sunday). Usage counts half until then (4 pm Pacific). After that the same work costs twice as much.
- **Until then no limit on side jobs,** in place of note 53's two. As many as the five-hour limit and your own overview can carry. That limit is the narrow place now: spread the work so that the main work never stands still
- **The table above still holds.** A cheap model for routine work leaves more of the five hours for the work that needs Opus
- **What to do with it, in this order:** build 15 and 0.1.5. Then accounts (13) and the IPv4 upgrade (15a) **side by side,** on separate branches and machines: designs and code as far as they go. Then the settings files (12) and the rest of the walls (16a). Then the designs for what comes after the core. What changes what a person sees or decides is asked of Steve before it is built
- Side jobs work ahead on their branches and needn't merge (note 53). The same tests and the same last look
- **From Sunday, 7 pm: moderate.** Two side jobs at most again, and only what moves the core. No stop on purpose: he expects to run out, and then upgrades himself
- **Be ready to stop at any moment:** everything committed and pushed after each step, and MAIN.md says where each job stands. When the quota is gone, tests and builds that need no model go on
- One line in the log in the morning and in the evening: how much of the week is used
- About 4 January the API key comes. Then the jobs for Haiku and Sonnet go to the API worker first ([API-WORKER.md](../API-WORKER.md))

**More ways to save, from several sides.** *Steve, 2 Jan 13:08.* The first four cost nothing and can be done now, the others from Sunday, 7 pm.
1. **The setting for Sonnet** as the usual model of helpers (Q24: yes)
2. **Short files to start from.** MAIN.md has 187 KB, the roadmap 108 and these notes 76. A session or helper that reads all three has used something like 90,000 tokens before it begins. So: MAIN.md holds only what is now and the last two days, older days go into one file for each day. Notes that are done move to a file of their own. A helper gets its job and the few lines it needs, not "read the roadmap"
3. **A new conversation for each big job,** with the state written down before. A conversation of several days is sent along again with each step
4. **Codex gets more:** second looks, tests, tools, help pages. It has a quota of its own, and Steve wants it used first where it can do the job
5. **The API credits** from about 4 January, on top of the plan: Haiku and Sonnet jobs
6. **Lower effort** for Opus where the way is clear, high effort only for designs and faults nobody understands
7. **Fewer, larger builds.** One a day with everything that is ready. Each round of a build costs reading, whether it has one change or twenty
8. **One thorough look before a merge,** not several by different helpers. Two only for storage, memory, loader and security
9. **Nothing new.** No side job outside the core until the week starts again
10. The planning chat uses the same quota. It collects small changes and writes them together

Write down after three days which of these saved something.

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

**53. Side jobs while you wait. A standing rule.** *Steve, 31 Dec 15:20:* "Make it so that it is a little bit more productive, but it doesn't step on its own toes." Your log says that much of the lost time is waiting for builds.
- **While a build or a test runs, have a side job going.** You choose it, without asking Steve
- **Two at most** beside the main work (helpers with a model; tests and builds that only need a computer don't count, note 66). Fewer when the ThinkStation gets slow or the quota runs low: the main work goes first, always. A side job can go to Codex
- **Until the weekly quota starts again on Friday, 1 January: work hard.** *Steve, 31 Dec 15:22:* 27% of the week is used and it starts again tomorrow. "It needs to work really, really hard." What isn't used by then is lost. So until the reset, the exact time is in your usage display:
   - *And at 15:22:* "Tell it to push as hard as it can. Multitask. Don't step on its own toes, but get some processing done. Burn tokens." So until the reset there is **no fixed limit on side jobs.** As many as the ThinkStation, the short limit and your own overview can carry, with helpers of your own where that is faster. The rules under *Not on its own toes* stay as they are. Most of them should be thinking, reading and writing, because the builds are the narrow place
   - now is the time for what needs much thought: the logging design, going through the help from beginning to end, a second look at the riskiest code (memory, loader, storage), KNOWN-PROBLEMS.md, tests for what has none
   - watch the short limit of a few hours too, so that the main work never stands still because of side jobs
   - **Side jobs work ahead, they needn't merge** (15:29, about the six you started): "Just get it doing the bulk of the work. It doesn't have to merge them or anything. Just get it ready so when the main task gets to it, it can pick up and have a lot of progress already done." So each stays on its own branch, pushed, and ends with a short page for whoever picks it up: what is done, what was tested and how, what is left, what is unsure, which files it touches and which commit of `main` it started from. A table in MAIN.md lists them. *Suggested:* bring in the newest `main` before stopping, so that it doesn't grow old
   - **The core first, but don't let quota go to waste** (15:26): "We want to focus on operating system, but if we're at a standstill on OS and we can burn some tokens doing other stuff, let's do that. We really need to maximize, but prioritize also." So until the reset, and only when no core job is left that can run beside the others: first the GUI (10, 14, 16b), beginning with designs, the shared controls and their tests; then what was paused, designs before code. As soon as a core job can go on, it goes first. Version 0.2 isn't started. It stays on branches and doesn't go into a build that is tested for a version
   - don't lower the bar: the same tests, the same rules for merging. Better one thing finished than three begun
   - after the reset, back to two
- **Not on its own toes:**
   - only the core (note 47), and only files that the main work and the other side job don't touch. When in doubt, it waits
   - its own branch and its own work folder. Its own disk images, ports and names for test machines
   - one full build at a time, and never two that write to the same folder
   - the HP and the MacBook go to the main work first. A side job may use them when they are free (note 60)
   - it goes into `main` one at a time, with its own tests passed on what is really merged, and not while a build of `main` is being tested
- **First what finds faults early or was left behind.** *Suggestions:* the records of note 52 (change log, known problems, security tests, hardware), the clean stick image and its checks (note 51), VirtualBox tests, tests for what has none, the logging design, help pages that no longer fit, the eject fault (note 49)
- **Finish one before the next.** No heap of half-done branches. What doesn't work after a fair try is written down and dropped
- Write in the log what you chose, why, and whether it saved time or cost some. If it costs more than it brings, do less of it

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

**48. The changed start-up loader: Steve says yes.** *Steve, 31 Dec 15:07.* He was asked: is it okay to install the changed loader, for the new places in the root of C, once it passes its tests, on one machine first? He knows that a machine whose loader fails has to be started from the thumb drive. "Yes, please."
- **What the yes covers:** the loader that knows `Boot` (d93d313 and what follows from it), when all its tests have passed on the exact build that goes out. First one machine, *suggested the HP, because it has the watchdog.* The other one only after the first has started with it several times, from off too, and with both systems
- **Before it:** keep a copy of the loader that works now, on the disk and on the ThinkStation, and make sure that a stick is ready that starts that machine
- **Not covered:** other direct writing to a disk, partitions, or deleting. Where the plan needs that, ask
- If it fails, stop there and tell him in one or two sentences what to do, one step at a time

**49. A USB stick won't eject: "in use".** **In build 7 on both computers, 31 Dec 17:10.** The window says the real reason, and a stick that doesn't know the eject command can come out. Not tried with Steve's stick; which computer it was isn't known. See also 57. *Before:* *Steve, 31 Dec 15:09.* He clicked Eject beside the clock and it said the stick was in use. He didn't say on which computer. Core (roadmap 9a). Look in that computer's log, don't try it on his stick without telling him.
- *Read in the source, the cause isn't known:* `UsbTraySave` shows "In use. Close its files first" for **every** refusal of `DiskOffline`, so also when the stick didn't answer, or when it said no to `START STOP UNIT`, which some sticks don't know. `DiskOffline` should say which it was, and the window and the log should tell it
- **Our own start-up log writes to the stick,** every 10 seconds when something is new (`BootLogLater` in `BootLog.HC`). Whoever ejects the stick should stop that first, and the log goes to C: from then on. With logging (9c) nothing of ours should write to a stick unless CalicOS runs from it
- After the cache is written, a stick that refuses `START STOP UNIT` can still come out safely. That shouldn't count as a failure
- If something really has a file open there, say which program, and offer to try again

**57. The MacBook doesn't notice when a stick is pulled out.** *Steve, 31 Dec 16:16:* "I pulled the USB drive out of the Macintosh and the USB icons didn't disappear from the desktop." Core (9a), not the look of it: the system believes that a disk is there which is gone. After the work that runs now.
- *Read in the source, fits what he saw:* `UsbHotPlug` in `DskUsb.HC` looks only at xHCI ports. Its own comment says "Not yet: devices plugged into a hub's ports, and EHCI/OHCI/UHCI controllers". The 2009 MacBook has only the older kind, and the notice that a stick doesn't answer (`dead`) doesn't take its letters away
- **Wanted, on the older controllers and on hubs too:** pulled out, its letters, icons and tray icon are gone within a second or two. Plugged in, it appears, with the first stick or another one. Its cache is thrown away, so that nothing meant for the old stick is ever written to a new one
- **Pulled out without Eject:** nothing hangs, a program that was using it gets an error, and one line says that it wasn't ejected
- His keyboard and trackpad hang on the same kind of controller: looking at the ports must not disturb them. No USB control transfers over SSH on the Mac. Test in QEMU with EHCI, OHCI and UHCI and with a hub, pulling in the middle of a write
- Goes with note 49. Look first whether the stick that wouldn't eject was this one

*Also:* your list of what waits for Steve says that the new start-up loader needs his yes. **He gave it at 15:07, see note 48.** It holds with the conditions there.

**50. The pointer jerks when it moves slowly. NOT NOW: GUI, after the core.** **The slow part is repaired in build 7, on both computers, 31 Dec 17:10.** The slowest step is one pixel at any speed. It was finished before the note said to wait. Still to prove with real finger movements: they are recorded in memory and can be read with `tools/pointer_log.py templemac` after Steve used the trackpad. *Before:* *Steve, 31 Dec 15:32:* "Take away the jerky pointer on the MacBook. It says that that's its main work, and I don't want that to take over." **If you are on it, stop,** push what is there to its branch with a few lines about where it stands, and go back to the core. *Steve, 31 Dec 15:09, on a machine with 0.1.4:* "The mouse is very jerky at slow speeds. I think it got worse actually. It moves very fast now, and I like that because it was super slow always." So note 28 isn't finished. **It is the trackpad on the MacBook** (15:11).
- **Keep the fast part as it is.** Only the slow part changes
- *To check first, not proven:*
   - **Which way do the movements come in?** The MacBook's trackpad was still in its mouse mode the last time it was looked at. Then the new trackpad curve (`TpPoint`) isn't used at all, and its reports go through `MsHardHndlr` as an ordinary mouse, in whole steps. Log on the MacBook which of the two it is
   - **The speed setting he already had.** The curve multiplies with it (`ms_grid.x_speed`, `ms_hard.scale`). If he turned it up because the pointer was slow before, one slow step is now several pixels. That is jerky when slow and very fast when fast, just as he says
   - The smoothing for slow fingers takes 0.4 of the new and 0.6 of the old, and `TP_START` holds back the first 28 units. Both can feel like sticking and then jumping
   - How evenly the reports come and the pictures are drawn on the real machine, not only how many a second
- **The aim:** a slow movement goes one pixel at a time, whatever the speed setting. So the setting changes the fast end, not the slowest step. A mouse with fine steps can go below 1 for slow movements
- **Measure it with real movements:** record his slow movements on that machine as numbers, not on the screen, and play them back in QEMU before and after

**51. A stick image to download for each version.** *Steve, 31 Dec 15:16:* yes, on GitHub's Releases page, and "let's not advertise that page yet." From the first version that passes under the new rule. What goes in, and what is checked before an upload, is in [VERSIONS.md](../VERSIONS.md#an-image-to-download-for-each-version). *15:17:* every version from 0.1.5 on comes with its image and a change log, or it isn't a version. **You keep the change log:** start its "Coming next" part now, and add to it with every merge that people can notice. How it should read is in the same place. **No keys and nothing of Steve's in it, ever.** An upload can't be taken back once someone has it.

**54. About says 0.1.0 on a machine with 0.1.4.** **Done in build 7, 31 Dec 17:10:** the number stands in one place, a test guards it, and the help was checked from beginning to end. One line of the start-up text still says 0.1.0 until each system has its own start-up files. *Before:* *Steve, 31 Dec 15:21, on the MacBook, Control Panel > About:* "I need all of the about pages and the help files and stuff to stay current. That's part of a version." It has to be checked before a version is declared. The list and the rule are in [VERSIONS.md](../VERSIONS.md#everything-says-the-same). Needed for 0.1.5.
- First the number in one place, with the rest taking it from there. The next build that goes to the machines should already say honestly what it is
- Then the test, and going through the help once from beginning to end: a good side job (note 53)

**52. Nothing gets lost: one list of all our records.** *Steve, 31 Dec 15:18:* "I don't want to miss anything as we move forward. If we log everything, we can go back and fix it. But if we don't know, then we miss it." The list is [RECORDS.md](../RECORDS.md). It takes a little time now and saves more later, so between two builds is a good moment.
- **Start KNOWN-PROBLEMS.md** with what is known today: go through these notes, the log and the plans. The jerky trackpad, the stick that won't eject and the attack rounds that failed belong in it
- **Catch up the ones that stopped:** the change log, SECURITY-TESTS.md with the rounds since 29 December, and HARDWARE.md with what works on the HP and the MacBook now
- **A line of numbers for each version:** start-up time, memory in use after the start, size of the image, and a few speeds, on both machines and in QEMU
- Keep the raw results of every full test run

**46. The cat grabs the edge of a window and pulls itself up.** *Steve, 31 Dec 14:57:* from the taskbar to the bottom of a window, "it doesn't do leaping as well. It should jump and grab with its front legs and sometimes swing and scramble and sometimes get purchase quickly. That is an opportunity to have a little bit of extra animation, to have the cat seeking purchase sometimes and establishing a good foothold other times." For fun, after the bigger work. The rest of the cat stays as it is.
- **The leap:** a crouch, then a real jump in an arc, front legs stretched out to the window's bottom edge
- **It holds on with its front paws,** the body hanging below. Then one of these, by chance:
   - a good foothold: up at once
   - a short scramble: the back legs kick two or three times, then up
   - a swing: it hangs, swings from side to side, scrambles, then up
- *Suggested:* now and then it doesn't make it, drops back to the taskbar, looks as if nothing happened, and tries again. Seldom, or it gets annoying
- **After every fall it licks its back leg** (14:58): "Anytime the cat falls off of anything, it has to stop and lick its back leg for a few seconds. That's what cats do." Sitting, one back leg stretched up, the head going up and down. Only then does it run after the pointer again. Every fall counts: a missed jump, a window that closes or moves away, the edge of a window. The drop from the sky at the start isn't a fall, and coming down with the Start menu isn't either (*suggested*)
- **It follows into the submenus** (14:59): with Start open the cat stands on the menu, "but as the menu cascades and I go deeper in, the cat doesn't follow me. It would be nice if the cat climbs the start menu to follow the deeper." So each open submenu is a place to stand on too (`CatLift` knows only one today). It walks along the top, climbs or jumps to the next one, up or down, and sits on the edge of the deepest. Going back, it comes back. When a submenu closes under it, it drops to the one below. It never covers the words and never slows the menu down: when someone is quick, it catches up later
- *Needs new pictures:* licking its leg (two), crouch, stretched jump, hanging, hanging and swung to each side, back legs kicking (two), pulling up. In the same grids of letters as the others
- When the window moves or closes while it hangs there, it goes along or falls, as it does today
- He also likes how it drops in after a restart: "I think that's charming." Keep that

**45. Version numbers, and updates while Steve uses a machine.** *Steve, 31 Dec 14:55.*
- **No version number goes up before the hardware tests are done,** the last number included. 0.1.1 to 0.1.4 stay as they are. The rule, and how builds in between can be named, is in [VERSIONS.md](../VERSIONS.md)
- For "the hardware tests are done", the HP's and the MacBook's own two-minute trial isn't enough. VirtualBox has not been tested for any version yet. **Steve isn't part of it** (15:02): "I didn't say hands-on testing. Don't make me part of it." The planning chat had written that he goes through a list by hand; that was its mistake. You run the hardware tests yourself, over the network: the usual tests that make sense on a real machine, on the HP and the MacBook, and VirtualBox. What only a person could notice is written down as not tested, and doesn't hold a number back
- *15:02:* he sees that 0.1.5 is being built. Until its hardware tests have passed it is a build of 0.1.4, not 0.1.5
- **Don't wait because he is using the HP or the MacBook:** "Don't hold back just because I'm touching the HP or the MacBook. It's all for development." Update both together. This is about updates over the network. The new loader and anything that writes a disk directly still need his yes

**44. The system in memory, not now.** *Steve, 31 Dec 12:03:* the start-up builds a RAM disk, copies the system into it and hands over, with CalicoFS on it. The questions are in the [roadmap](../../ROADMAP.md#file-systems). Measure first and bring him the numbers and a short design. *12:06:* he wants it even if it isn't faster, because it gives people control: on, off, size, which parts, and "load everything" from the stick without touching the disk. Needs a RAM disk whose size can be chosen (16b).

**43. A typed delete goes to the Recycle Bin too.** *Steve, 31 Dec 11:55:* today only the Files window uses the bin (`BinThrow` in `RecycleBin.HC`). He was asked whether deleting with a typed command should as well: "Yes, I do. Please add that to the plan in the operating system phase." With the rest of the window and file work (roadmap 10), no hurry.

*In main, 31 Dec 14:22, on the HP since 14:49 and the MacBook since 14:58.* `Del` and `DelTree` typed at the prompt or over SSH go to the Recycle Bin, with `*` too. `DelGood` and `DelTreeGood` delete for good, and programs delete as before.

- **What a person types** (`Del`, `DelTree` at the prompt, over SSH too): into the bin, and one line says so and how to get it back
- **What a program deletes by itself stays a real delete.** Temporary files, saves, builds and updates would fill the bin and the disk in no time. So the prompt needs its own way in, and `Del` inside a program keeps its meaning. A person's program run with F5 counts as a program
- *Suggested:* a way to delete for good on purpose (an extra word or flag), with the question first for a whole folder. Where a drive has no bin, it asks, as Files does
- Claude Code's own scripts over SSH should say which one they mean, so that the bins on the HP and the MacBook don't fill up
- *Suggested:* the bin gets a limit, a share of the drive, and says when it is large. It never empties itself without a yes
- The help for `Del` and the page about the bin say what goes where

**41. Your own cats.** *Steve, 31 Dec 11:48:* "I don't want to change much about it. The control panel applet for the cat: I want to be able to configure the number of cats, and what they look like. So that people can tune them to their own cats." With the new Control Panel (16b), its own page: Desktop cats.
- **How the cat behaves stays as it is.** He loves it: the chase, the climbing, the tail, the sleeping with its z's
- **How many:** from none to a few. *Suggested:* up to 5, so that a slow machine keeps up. Measure it
- **What each one looks like,** seen at once in a small picture on the page. *Suggested:* ready-made ones to start from (calico, tabby, black, white, tuxedo, orange, gray, Siamese), then the colors of fur, patches, paws, nose and eyes. A name for each, shown when the pointer rests on it
- *Read in the source:* the poses in `Cat.HC` are grids of letters, and `CatBox` turns a letter into a color. So another color is only another table for each cat. Another pattern, such as stripes or a white chest, needs letters for more places in the drawings. The `cat_` variables become one set for each cat
- **More than one:** they don't stand on the same spot, and don't all do the same at the same moment. *Suggested:* one chases, another sleeps
- **What they do together:** "The ways that the cats interact could be fun" (11:48). *Ideas, small and quiet:* they chase each other, touch noses when they meet, one curls up beside another that sleeps, one pushes another off a window's edge, they wash each other, one stalks another's tail. Now and then, not all the time. Show Steve two or three first
- Saved in the person's settings. The standard is one calico, on

**39. The Start menu's banner reads upward.** *Steve, 31 Dec 11:43:* the word CalicOS in the gray bar at the left of the Start menu is written from top to bottom. "It should be turned left 90 degrees, so that the C is towards the bottom of the screen and read upward." As in Windows 95. At the end of the operating system section, with 16b.
- *Read in the source:* `banner` in `Classic.HC` near line 714. The whole word is turned as one piece, letters lying on their left side, not upright letters under each other. It starts at the bottom of the bar. Steve remembers that Windows 95 used a ready-made picture for it. If you do that too, it must still grow with the font and the screen (11:44), so make the picture on the spot in the size needed
- Smooth letters like the rest, in the theme's colors, and it must fit when the menu is short, with larger text and with the taskbar at the top or a side

*Good news from the MacBook, 11:42:* the start-up picture, the progress bar and "press any key" work there. Steve: "It's perfect. It couldn't have worked better. I'm very pleased with this." The cats going away too early was on the HP; he hasn't looked there again yet.

**38. Computers that work together: a design, at the end of the core system.** *Steve, 31 Dec 11:36:* "We need more of a paradigm, more of a way that they communicate securely. We need another planning phase to keep it secure, keep it simple, and keep it functional." Roadmap item 16c, **not now**. The directive and the questions are in [PARTNERS.md](../PARTNERS.md).
- Builds on [SHARING.md](../SHARING.md), don't plan the pairing twice
- A thinking session of its own, like logging. No code before Steve's yes

**37. Logging: a design first, then build it.** **The design is approved, 31 Dec 15:45, with all five suggestions. Build it,** in the steps of the design, after the memory work and beginning with step 0: typed text must not get into the start-up log. Steve doesn't want to think about it: ask him only before deleting the old folder. *What stood here before:* *Steve, 31 Dec 11:31:* "I need a planning phase. I need Claude Code to plan it. Come up with which parts of the system write to which logs. Don't let logs fill up. Don't let crashes happen. Keep track of everything." His whole directive and the questions to answer are in [LOGGING.md](../LOGGING.md), roadmap item 9c.
- **When:** "Don't interrupt anything that it's working on now, but sneak logging in there higher up." *Changed at 15:11:* straight after the memory work, before the rest of ring 3
- **Debug mode is for you, now.** Steve wants the highest level to be useful to Claude while it builds CalicOS. Put in it what you would have needed for this week's faults
- **A thinking session of its own** makes the design. No code until Steve has read it and said yes
- **`C:/Logs` moves to `C:/System/Logs`.** This settles what was on hold in note 29. It belongs to neither system: the rule that shows A or B under `C:/System` must leave `Logs` alone, as it does `Library` on a Mac, and an update never touches it. The move can go with the changeover in note 29

**36. The Messages window is named Console.** *Steve, 31 Dec 11:31.* This replaces what stood here before, `dmesg` as the window's name (11:25). `dmesg` is the text you read; **Console** is the window: a terminal with everything since the start, live, and you can type in it. Part of the logging work, note 37. Ctrl-Alt-L stays.

**35. Start > Programs is rearranged, all games in one place.** *Steve, 31 Dec 11:22:* "We need to rearrange everything, and there are a lot of games that are not under the games folder." And about Games in the menu: it "gives me a terminal window with all the games in it. I think we need a redesign a little bit." **Don't start yet.** He wants to talk about links (shortcuts) first, as part of the desktop design. A suggestion for the groups is in [CONTROL-PANEL.md](../CONTROL-PANEL.md#the-start-menu).
- *Read in the source:* the menu is a fixed list in `Classic.HC` near line 612. Games is `Cd("::/Games");FileMgr;`. `C:/Games` holds 37 or so, and only Solitaire and Minesweeper are in the menu
- *When you get to the desktop design:* bring Steve your proposal for links and for this menu together, before you build it
- *11:45:* "There's a Programs folder, and then underneath that is Development. I think we should have a Games folder under Programs." Read by the planning chat as: **Games is an entry of its own in the Start menu, between Programs and Development.** Show him that in the proposal

**34. CalicOS Tools gets the standard window, and every window is checked.** *Steve, 31 Dec 11:22, on the MacBook:* "The CalicOS tools window doesn't have the same controls as the other windows. We need to double check that all windows are standardized. Well, not all, but most, where there's probably an exception list. But we gotta take that window off the exception list and get it standard controls." With the window work (roadmap 10). The list is in [WINDOW-STYLE.md](../WINDOW-STYLE.md#the-list-of-exceptions).
- *Read in the source:* it isn't a window. The desktop draws it (`CDPanels` in `Classic.HC` near line 1121), with one button, at a fixed place and in fixed sizes. So it can't be moved, resized or maximised, and has no menus
- **Make it a real window** with the standard frame: three buttons, menu row, status bar, moving, resizing, its own button on the taskbar like the rest. What it opens stays the same, and so do the keys (arrows, Enter, Esc). Sizes come from the font (note 25)
- **The same for the desktop's two other panels,** the Personal Menu and the guide: they are drawn the same way
- **Then check all of them:** open every window in CalicOS, take a picture of each, and compare the frame, buttons, menus, scroll bars and status bar. List what isn't standard and repair it. Something that should stay different goes to Steve as a question, not straight on the list
- Keep the check as a test, so that a new window can't slip through

**32. All kernel files into `C:/Boot`.** *Steve, 31 Dec 11:09, looking at the root of C on the MacBook:* he sees `Kernel.BIN.C`, `KernelB.BIN.C`, `KernelMain.BIN.C`, an old one, a previous one, "just a lot of kernel files. They can all be moved into the boot so we can't see them come and go from the C drive when we're operating the computer as a user." Part of note 29, do it in the same changeover.
- **All of them:** both systems' kernels, the one for a single try (`KernelNew.BIN.C`), and every spare copy. No update, build or repair puts a kernel in the root any more, not even for a moment
- **Small start-up files too, if you agree** *(my suggestion, Steve hasn't got to them yet)*: `TRYNEW`, `VIDEO.TXT`, `VIDEONEW.TXT`, `TOSLOAD.TXT`. They come and go in the same way
- **Spare copies made by hand,** like `KernelMain.BIN.C` from before a repair: ask Steve before deleting any. Say which ones are there and what each is for, and suggest how many to keep
- *Read in the source, please check, there may be more:* the UEFI loader has the names with the root in them (`LdrFiles.HC` lines 59 to 76, and `tools/uefi/loader.c`), the BIOS start and its installers (`BootHDIns.HC`, `BootDVDIns.HC`, `BootMHDIns.HC`), `DskUsb.HC` near line 1498 (it knows its own disk by its `Kernel.BIN.C`), `Update.HC`, `tools/build.sh`, `tools/loader_file.py`, `tools/make_update.py`, `tools/hp/HpUpd.HC`, the `efi_m*` tests. The build also puts a kernel on the small EFI partition
- `.C` on the end must stay: it means the file is in one piece
- **Changeover:** a new loader looks in `C:/Boot` first and then in the root, so a computer with the old layout still starts. The old kernels in the root go only when both systems have started from the new place. The watchdog is on for the first try, as always
- `mach_kernel` isn't one of these. It stays in the root on a Mac, hidden (Steve agreed, 11:08)

**31. Hidden files and folders.** *Steve, 31 Dec 11:08, looking at the root of C:* "We need to add the concept of hidden files and folders if it's not already in our file system." He wants a root with only folders in it that mean something to him. Goes with note 26.

*In main, 31 Dec 14:22, on the HP since 14:49 and the MacBook since 14:58.* The mark, `Dir` and Files work in QEMU. **For Steve:** which things in the root should be hidden? Nothing is hidden by itself yet, except the Recycle Bin's folder.

- *Read in the source:* the mark is there already. FAT has it, `RS_ATTR_HIDDEN` in `KernelA.HH`, and the Recycle Bin's folder gets it. Files and `Dir` don't seem to look at it yet
- **Files:** hidden things aren't shown. View > Show hidden files switches it, is remembered, and then they are drawn paler. Hidden can be set and taken away in a file's right-click menu
- **`Dir`** leaves them out too and says how many ("3 hidden"), with a way to list them
- **Nothing gets lost by it:** copying, moving or deleting a folder takes its hidden files along, and says so when deleting. The mark survives saving, copying and an update. Programs and the start-up find a hidden file by its name as always
- *Suggested to hide, Steve hasn't chosen yet:* `Boot`, `EFI`, the kernel files, `mach_kernel`, `RecycleBin`. Not `System`: that people can read it is the point of CalicOS
- `mach_kernel` is only needed on a Mac, so other computers don't have to have it
- Check that the start-up on all three ways (UEFI, BIOS, the MacBook's firmware) still finds its files when they are marked

**30. No leftovers from Windows.** *Steve, 31 Dec 11:06, looking at C on the MacBook:* there is a `System Volume Information` folder. "Make sure there's no system volume information. Or any relics or carryovers from Windows. We got to have a clean environment."
- *Where it probably came from, read in the source:* Windows makes that folder on every stick that is plugged into it, and the installers copy the whole stick: `CopyTree("C:/",...)` in `MacInstall.HC` line 133, `NvInstall.HC` line 550, `OSInstall.HC` line 4. Not checked on the MacBook
- **Installers and updates copy only what is on CalicOS's own list,** not everything they find. The names to refuse are in [ROADMAP.md](../../ROADMAP.md#the-layout), in case one gets in another way
- **Take it off the MacBook, and look on the HP,** with the next update. Only things with those exact names on CalicOS's own C and D; write what was in them into the progress notes first. Nothing on people's USB sticks: there they belong to Windows
- A test: a stick with these folders on it, install from it in QEMU, none may arrive. The built image must not have any either
- **Leftovers inside our own files too:** if you come across old Windows paths or names that serve no purpose, list them for Steve

**29. One System folder with A and B inside, and Boot without zeros.** *Steve, 31 Dec 11:06:* "How about if we name the folder system, and then inside the system folder we have system A and system B?" And `0000Boot` becomes `Boot`: the zeros look "a bit off". Goes with notes 26 and 27; all three change the root, so best done together, once. The layout is in [ROADMAP.md](../../ROADMAP.md#the-layout).

*Plan in [ROOT-LAYOUT.md](../ROOT-LAYOUT.md), 31 Dec 13:49. First step, a loader that understands both places, is written by Codex and being built. Nothing has moved.*


*System:*
- `C:/System/SystemA` and `C:/System/SystemB`. The update still works the same way: into the one that isn't running, one try, back by itself
- **Paths don't change.** `C:/System/Kernel/...` means the running one, as today. The rule is in `FileSysFAT.HC` near line 410: it now has to act one level lower, for everything in `C:/System` except `SystemA` and `SystemB` themselves. Listing `C:/System` shows the two folders
- Also to change: `Update.HC` (lines 691 and 692), `tools/first-update`, `tools/push_update.py`, the installers, the build, a single-system stick or D drive, `docs/UPDATE-SWAP.md`
- *Read in the source, please check:* the loader finds the systems by `Kernel.BIN.C` and `KernelB.BIN.C` in the root, not by the folders. They move to `C:/Boot`, see note 32
- **On a Mac, `C:/System/Library/CoreServices` must stay exactly there,** beside `SystemA` and `SystemB`, and `mach_kernel` in the root: the firmware looks for them by name (`MacInstall.HC` near line 149). So the rule above must leave `Library` alone too
- **The changeover is the risky part.** The old system knows only the old places, and the one to fall back to must stay able to start until the new layout has proven itself. Rehearse it in QEMU with both disk layouts, a failed try and a power cut in the middle, before the HP or the MacBook

*Boot:*
- `BOOT_DIR` in `BootMHDIns.HC` and `BootDVDIns.HC`, `NVR_BOOT_DIR` in the installers, the help pages. The BIOS start reads its second part by its place on the disk, so on a computer that has it the start-up must be installed again, not only renamed. Test with BIOS and with UEFI
- `EFI` keeps its name

*Settled, 11:31:* `C:/Logs` becomes `C:/System/Logs`, see note 37.

**26. One folder for backups, and a root that stays the same.** *Steve, 31 Dec 10:57, looking at C on the MacBook:* he sees the backups at the top of the drive. "We need a root level folder called backups", with the backups inside it. "It's just annoying when the root level grows and shrinks through system processes." Small; with the next change to the updater.
- **`C:/Backups/2026-12-28`** and so on, one folder for each. Not inside `C:/System`: an update of `System` must never reach the way back. In the layout in [ROADMAP.md](../../ROADMAP.md#the-layout)
- Everything that makes a backup uses it from now on: updates, installers, your own scripts
- On the HP and the MacBook, move `Backup-28Dec` and `Backup-30Dec` in there with the next update: a rename on the same drive, nothing deleted, checked before and after
- A backup never contains `Backups`. Programs in ring 3 can't read it, even after a yes: old `etc` and `ssh` folders are in there. `tools/tests/allow/Evil.HC` tests the old name, so change it along
- *Found by the planning chat, for you to judge:* `VIDEONEW.TXT` comes and goes in the root, and `TOSLOAD.TXT` and old loaders lie there too. What the start-up loader doesn't need there belongs in `C:/Temp`, `C:/Logs` or `C:/Backups`. `SystemB` and `KernelB.BIN.C` stay where the loader looks for them

**25. More room on the desktop and in the windows.** *Steve, 31 Dec 10:54, looking at a machine with today's version: "make that happen."* He likes where it is ("It's really good for now"), these are touch-ups. One small job, at the next good moment; the attack runs don't have to stop for it.

*Built and in main, 31 Dec 13:17:* everything below, with the scroll bar's size in the Mouse settings. Tried in QEMU at 640x480 and 1024x768. **Left to check:** several themes, the taskbar at the top and the sides, several USB drives, the real machines.

**The rule behind all of it** (*Steve, 10:55*): the letters are the size he likes, and the frame around them is too small. "Everything needs to be scaled around the font size." So don't make the letters smaller. Bars, rows, buttons and menus get their height **from the height of the font plus some room**, worked out in one place and used everywhere, instead of fixed numbers like 23, 16 and 15. Then it also stays right when the letters change size later.

*The desktop:*
- **USB icons on the left, under the Recycle Bin.** Today they are at the right edge (`CD_DRVX` in `Classic.HC`)
- **15 pixels free above the icons and 15 at the edge,** and a little more space between them. "Not drastically"
- Still right with the taskbar at the top or the left, and with several USB drives at 640x480

*Every window, My Computer as the example:*
- **Scroll bars: much larger.** "Oh my gosh, it's small." Today as wide as one letter, 8 pixels (`WinMgr.HC`, near line 771). He wants a more obvious, well-defined slider button. *Suggested:* 16 pixels like Windows 95, raised, with an arrow button at each end
- **Their size is a setting** he can change in the Control Panel. The text setting and a simple choice now; the real control comes with [CalML](../CALML.md)
- **Title bar:** the blue a couple of pixels higher and lower around the name (`WF_TITLE_H`)
- **Menu row:** a couple more gray pixels above File, Edit, View
- **The opened menus too,** the Start menu and right-click menus included: each line needs room above and below its words
- **Bottom line:** crowded, and it cuts off a few pixels of the letters. That is a mistake, not only taste
- **Buttons in Files** (Back, Up, Details, Refresh, Tree): the letters don't fit them. Make the buttons fit the letters, with room above and below. Only that: the buttons themselves are rethought with the new look (roadmap 16b), so don't redesign them now

*Check:* 640x480 and the MacBook's and the HP's own sizes, maximised windows, several themes, the terminal, games in windows. What the scroll bar and the bars take must not cover the text beside them. Pictures before and after in the progress notes, then Steve looks on the real machines.

**24. The web page's testing section, last part.** The section is in `docs/index.html` on the ThinkStation since 31 Dec. Left: when the compiler's holes are all repaired, update its last paragraph ("And yes, it finds things"). Web page changes come as notes here

**22. Two USB sticks at once.** *Found by the planning chat, 31 Dec, in QEMU.* Low priority, nothing is broken for Steve today. The new [cartridge readers](../../hardware/cartridge-readers/README.md) act as a USB stick, and two things showed:
- CalicOS keeps one USB disk (`usb_stor` in `DskUsb.HC`). Started from a stick, it never shows a second one
- An image made for a stick, started from an inside drive with another FAT32 stick plugged in, takes that stick as C and stops at "File not found: System". Better: only take a stick as C if it has a `System` folder. **This part is done, 31 Dec 01:40, in main**
- The readers themselves need nothing from you: they are drawings, and nobody has built one

**15. Now: update the MacBook and restart it.** *Steve's own words, 30 Dec 19:46, asked for you by name:* "The MacBook, the mouse is still frozen. Can you ask Claude Code to please update the MacBook and reboot it?" This is the answer MAIN.md was waiting for.
- It covers today's main on the MacBook's own disk, and one restart. Only the MacBook, not the HP
- The usual rules hold: check that it is the right disk, keep the version it runs now so it can go back, no USB control transfers over SSH
- Save the log from before the restart: the pointer is stuck right now, and that shows why
- *Suggested to look at afterwards:* does the pointer move (the trackpad repair), do the cats stay until the desktop (13), is the desktop clean (5, 7), is the date under the clock (8). What only he can see, ask him
- If the rules here or something in the way mean you need to hear it from him directly, ask him at once instead of waiting
- *State, 20:30:* updated 20:17, trackpad repaired 20:27. Steve: "mouse clicks ok i never saw splash screen". No cats because the MacBook still has the start-up loader of 28 Dec, from before there was a picture. The new loader has never run on Apple's firmware, so first a try from the stick; waiting for Steve's yes. Two-finger scrolling: next kernel tries three ways

**18. Any standard virtual machine.** **VMware's free pointer is in main (21:06), tried in QEMU, not in VMware.** *Steve, 30 Dec 20:01:* all the VMware drivers, and "I want anybody to be able to plug this USB stick into any type of VM and have it function", with standard settings. Plan and order in [VIRTUAL-MACHINES.md](../VIRTUAL-MACHINES.md). ES1371 sound and the free mouse pointer are good side jobs: small, and QEMU can test the pointer. After the MacBook and the desktop work.

**17. A development window with tabs.** *Steve, 30 Dec 19:57:* an IDE, "basic but usable", with the terminal as one of the tabs. Plan in [DEVELOPMENT.md](../DEVELOPMENT.md#first-version-one-window-with-tabs). Not now: it needs tabs in the standard window first. The chat program needs them too, so make them once.
- *State (22:42):* in main: tabs, F5, files at the left, output below the code, Undo on Ctrl+Z, unsaved text kept every minute. Left: a program that loops forever stops the system, until programs run in ring 3. To be seen on the HP after its next update
- *State, 22:02:* the tabs are in main. A first development window is in main too: files, terminal and output as tabs, F5, mistakes as links, crashes that end only the program. Left: files at the left, code and output side by side, the usual keys

**16. A speaker beside the clock.** *Steve, 30 Dec 19:52: "We need a speaker icon." "Only if the sound is enabled."* Click for a volume slider and mute. No icon at all when there is no working sound card or sound is off. Plan in [CONTROL-PANEL.md](../CONTROL-PANEL.md#the-start-menu). Small, and it goes well with the taskbar work (12). After the MacBook. He also wants **Bluetooth** and **Wi-Fi** icons there, but not visible until each works. So build the place for several icons, and now the **speaker** and the **wired network**; the **USB stick** with safe ejecting, the **battery** with ACPI (all chosen by Steve, 19:54). *"I want it to look cool out of the box":* draw the six as one matching set.
- *State, 20:35:* speaker (volume, wheel, mute) and wired network (address, no address, no cable) are in main, seen in QEMU, each only while it works. 21:51: USB stick with Eject, and the battery on Macs (not tried on the MacBook). Left: battery on other laptops (ACPI), Wi-Fi, Bluetooth; and a look at real hardware

**14. More small programs.** **Minesweeper is in main (21:18); Solitaire too (21:31). The desktop cat and the eyes too (21:51). Left: a news reader and weather, which wait for TLS.** *Steve, 30 Dec 18:23:* Solitaire, Minesweeper, a desktop cat that climbs on windows, eyes, a news reader and weather. In [ROADMAP.md, Fun from the first minute](../../ROADMAP.md#fun-from-the-first-minute), 4 to 8. Solitaire and Minesweeper need nothing else first, so they are good side jobs.

**13. A smooth start.** *Steve, 30 Dec 18:21, seen on the MacBook.* The cats go away after a second and a half, then text, a terminal and a small window. **Cause found, and a two-line repair is on the branch `fix/cats-stay`:** seen working in QEMU, not yet checked on real hardware, with BIOS, or with a start-up that fails. Please check and merge it. He also wants a clearer menu, and a progress bar if it is easy. Plan in [START-UP.md](../START-UP.md).
- *State, 21:51:* menu, countdown and progress bar are in main, tested in QEMU. Left: the new loader on the HP and the MacBook, then a look there
- *State:* The cats repair is merged (18:44). Open: the clearer menu, the progress bar, and a look at it on real hardware.

**11. The music player grew.** *Steve, 30 Dec 18:15: "make it interesting from day one."* MP3 files, visualizers, and screen savers that share the same drawing code. Plan in [MUSIC-PLAYER.md](../MUSIC-PLAYER.md). It replaces the first part of note 9. The name isn't chosen yet.

**9. Three new programs on the roadmap.** *Chosen by Steve, 30 Dec 18:08:* a music player, screen savers, and chat over IRC, in that order. Plan in [ROADMAP.md, Fun from the first minute](../../ROADMAP.md#fun-from-the-first-minute). No hurry: a good side job when an agent is free, after the desktop notes.
- **Changed by Steve, 30 Dec, late evening:** the IRC client should look like its own program, not like a part of the operating system. The tabs stay

**7. No CalicOS Tools at start-up.** *Steve, 30 Dec 17:51, for the second time:* he sees a window open that says CalicOS Tools when the computer starts, and wants a blank desktop.
- *State:* In main (18:44), done in QEMU; to be checked on the HP and the MacBook after their next update.
- In the source the window starts closed (`cdShow=FALSE`), and today's version started here in QEMU with it closed. So look at what the computer in front of him really does: which version it runs, and which disk it started from
- **The taskbar button is always there,** also when the window is closed (`CDPanel(...,cdShow)` near line 814), and it looks like an open program. That may be all he sees. Take the button away while the window is closed; the window stays in Start > Programs
- Done means: after a start nothing is open, and the taskbar has only Start and the clock. Check it on the HP and the MacBook, not only in QEMU

**5. A cleaner desktop.** *Decided by Steve, 30 Dec 17:50.*
- *State:* In main (19:10), done in QEMU, cut power included. To be looked at on the HP and the MacBook after their next update.
- Take away the seven icons on the left (Terminal, Files, Games, Music, Manual, System, Menu). Checked in `Classic.HC`: everything they open is in the Start menu too, Menu also with Ctrl+M
- In their place: **My Computer** and a **Recycle Bin**
- **My Computer** (Steve, 30 Dec 17:53: "nothing fancy, just function"): the file explorer we have, opened one level above the drives. Each drive is an icon with its letter and name. Double-click goes into it, and from there it is the normal Files window. **Up** from the top of a drive comes back to My Computer. Nothing else in it: no Control Panel, no extra panels. The same window and code as Files, not a second program
- **Recycle Bin:** what is deleted in Files goes there instead of being gone. Open it to see what is in it, put things back where they were, delete one, or empty it. The icon shows whether it is empty
- *Suggested for the bin, change what doesn't fit:* one hidden folder on each drive, so deleting is only a rename and needs no extra space; a small text list with the old place and the time; two files of the same name must both survive. Shift+Delete deletes for good, after a question. `Del` on the command line and programs keep deleting for good. If a drive can't be written or is too full, say so and ask, never delete silently. Updates and the system's own temporary files don't use the bin
- Test it with cut power, like the updates: a file must be in the old place or in the bin, never lost

**2. Merging.** *Steve said yes, 30 Dec 17:46.* ARM64 and SQLite may be merged into `main`, each when its tests and the normal start-up checks pass. Then the renaming (10b) can go on. SQLite is in `main` since 31 Dec; ARM64 is left.

**20. Files from Atari disks.** *Steve, 30 Dec 22:41:* he is making images of all his Atari 800XL disks and wants their files in his documents. Plan in [OLD-COMPUTERS.md](../OLD-COMPUTERS.md): Atari, Commodore 64 and 128 as modules. **Only its part 1 for Atari is a good side job now:** it needs nothing else first. The emulators are for later. His images stay private, never in the repository.
- **At the back since 30 Dec, 23:50** (Steve, in the ThinkStation chat): other work first
- *State (23:15):* in main, seen in QEMU: DOS 2.0, 2.5 and MyDOS. Open an `.atr` in Files, copy one disk or all in the folder to Documents. Left: a try with Steve's own images, SpartaDOS, the Modules page

## Done

**61. Shut down for the new disk, and carry on by itself.** Done, 1 Jan 13:40. Stopped and switched off at 12:53, the session opened by itself after the start. The Samsung SSD is `/ssd`, mounted by its UUID; the computer starts without it too. A full build takes 119 s on it and took 148 s before. The folders in use are moving there.

**27. A Tools folder, and no more Downloads.** Done, 31 Dec 15:22, in main and on both computers. `C:/Tools/Linux` has the tool that unpacks CalicOS files on Linux. The old `C:/Downloads` was deleted from both computers for good at 15:25, with Steve's yes.

**28. A pointer that goes where the finger goes.** Done, 31 Dec 13:47, in main and on the HP. A slow finger or mouse moves it one pixel at a time, a quick swipe crosses the screen, and it is drawn about 105 times a second. Mouse and trackpad have a speed each. **Still to try:** Steve on the MacBook (updated 14:58), and a mouse on the HP. The curve may need tuning. **Not finished after all: see note 50.**

**42. The Start menu lifts the cat up.** Done, 31 Dec 13:17, in main. The cat rides up on the menu and comes down when it closes. Seen in pictures from QEMU, not on the machines yet.

**40. The desktop cat is on by default.** Done, 31 Dec 13:17, in main. Whoever switched it off keeps it off.

**33. The Windows key opens the Start menu, and Terry's menu gets another key.** Done, 31 Dec 13:17, in main. Written by Codex. Tapping Windows or Command opens and closes the Start menu, holding it with another key does not. Terry's menu is on F12. Tried in QEMU with a PS/2 and a USB keyboard, not on a real one yet.

**1. SQLite at start-up.** Done, 31 Dec 11:45, in main. Loaded only when a program asks for it.

**23. The 90-second timer.** Done, 30 Dec 23:53: stopped, and it won't be started again. Steve had also said it directly in the other chat.

**21. Two branches to check and merge.** Done, 30 Dec 23:43, in main: `feat/gamepad` and `feat/old-themes`. Tested behind all four kinds of USB controller, EHCI too (`tools/tests/pad_vm.py`). Left: a real controller, the MacBook with this version, exact text colors in the Terminal.

**19. No more "PRESS A KEY", names instead of codes.** Done, 30 Dec 22:28, in main, seen in QEMU. The reports in Start > System say in plain words what there is; the codes are under Details. No text cursor in them. The installer was tried too. Not tried: the ping.

**12. A taskbar that can move.** Done, 30 Dec 20:49, in main, seen in QEMU: drag an empty part of it to any side, or Control Panel > Taskbar, where it can also be locked. Kept after a restart. Start menu, icons, windows and full-size windows keep clear of it. To be seen on the HP and the MacBook after their next update.

**10. Themes, with Hot Dog Stand.** Done, 30 Dec 20:00, in main, seen in QEMU: Control Panel > Themes, all 22 schemes, your own colors and patterns, Use and Go back at once. Left: a picture as background. To be seen on the HP and the MacBook after their next update.

**8. The date under the clock.** Done, 30 Dec 20:00: also seen at 1920x1080, and a click on the clock opens Date and time.

**3. The HP's memory.** 18:44: repaired in main, 503 MB instead of 153 MB in QEMU with the HP's memory map. The HP gets it with its next update. The 512 MB limit is a later step.

**6. The mouse on the HP.** 18:24: it works; every movement arrived when Steve moved it at 17:54. Log saved. *Question:* did he see the HP's pointer stuck, or was it the MacBook? The MacBook's is still open, see MAIN.md.

**4. Commands for these notes.** Done 30 Dec, 17:50: the watch runs in the background, and Steve was told.
