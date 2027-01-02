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

**77. First of all: Claude with the API key, on CalicOS.** *Steve, 2 Jan 16:07:* "The very first thing on the list needs to be that CalicOS API key thing where we can talk back and forth and ask CalicOS to use the API key. ... So that needs to be first, and that needs to be a functional thing." It stands above logging now.
- **What is there already,** by your log: the worker on the ThinkStation with twenty jobs (only the key is missing), and the SSH client in CalicOS. So what is left is Part 3 of [API-WORKER.md](../API-WORKER.md) and the details in note 55
- **Done means:** on a CalicOS machine a person types to Claude and gets an answer, several times in one conversation. And you can hand that machine a job and get the result back as a file
- **Everything up to the key works with pretend answers now.** The key comes about 4 January, and only Steve puts it in. No call that costs money before that
- **Begin with the worker when the key is there:** it uses the credits at once, without waiting for the rest
- The safety rules for the key in note 55 hold, word for word

**78. Second: tests that use no tokens, confirmed from end to end.** *Steve, 2 Jan 16:09:* "Confirm that it has a true testing subsystem where it's able to hand off the testing items into a script or a folder ... to queue them up, and then an automated script runs the testing and dumps the results without Claude using tokens. And then somehow Claude is able to read the results. We got to cut down the token usage by using automation. And that's one of our targets."
- **The planning chat read the source** (`fleetq.py`, `gate.py`), and it is there: `fleet add` puts a job into `~/.fleet/queue`, the service runs it on any computer, repeats what failed, writes `summary.txt`, and `fleet news` tells of it. No model takes part
- **Missing, as read there:**
   1. `summary.txt` has a line for every test, also for the 170 that passed. Print the counts and **only what failed,** with its last three error lines and where its log is. Ten lines at most, the full list in a second file
   2. Is every kind of test in the queue? The real computers, VirtualBox and a build's whole round (build, series, VirtualBox, computers) should be **one command** that ends with one summary
   3. The script wakes you when a job has ended or failed. Then the look once an hour can go too, unless it finds what the script can't
- **Confirm it by measuring:** one full round with `/context` before and after. Write down what it cost. The aim: under 2,000 tokens for a round that passes

**76. A new order for the core list.** *Steve, 2 Jan 16:00:* "Do logging first. Logging is important. Do the compiler second. The compiler is important. Do users next. The users make a difference. Finish any Ring 3 work. Finish any USB work. Finish any video work." Then the network code, settings files, serious problems and the renaming. It stands in [ROADMAP.md](../../ROADMAP.md).
- **No work towards a release:** "We don't need to worry so much about finishing the release. It's not going to gain us anything. I want the OS finished." So no 0.1.5 for now, and no records or image for it. Build 17 finishes its checks and goes on the computers, because it carries finished work
- **The update manager and the network review wait for 0.2** (16:01)
- **The Control Panel in CalML (16b) belongs to this version** (16:04), as the last line of the list. So don't make new text pages on the way there
- **The installer is the first thing after the version is declared** (16:03)
- **A program that wants the wrong ring gets an error** (16:04, for the line Ring 3): "Those demo files that aren't converted yet, I want them to just give an error. If anybody writes a program that tries to use the wrong ring, it should give an error. So until they're converted, the system needs to kick back on them."
   - It holds for Terry's unconverted examples, if somebody has or gets them, and for every program a person writes. It doesn't start, or stops at that place, and the message says what it tried, where, and that it has to be changed for ring 3. Nothing else is harmed
   - **The question "run with full rights?" stays** where it is asked today. *Steve, 16:06:* "That's fine as long as there's a functioning way to acknowledge that and they don't just launch wrong." So: with a clear yes it runs with full rights, with a no or without an answer it gets the error and doesn't start. Never half, and never with the wrong ring without a word. A test for each of the three

**75. NOW: one thing at a time, no agents side by side.** *Steve, 2 Jan 15:54:* "Optimize token usage big picture, by doing things serial, not parallel. ... Not to run multiple agents, just to focus on that one task at hand and then work it through to completion and then do the next one. And work down the OS part" of the roadmap like that. He knows that the whole list may take longer: "that's okay." This replaces the side jobs of note 53 and the full speed of note 66.
- **Stop all that run now.** *Steve, 15:55:* "Stop all currently running threads and then just pick them up one at a time as they get up in the priority." Each commits and pushes what it has first, so that nothing is lost. Write one line for each under "Now" in MAIN.md: its branch, where it stands, and which line of the core list it belongs to. It goes on when that line is on top, not before
- **Then the top line of the core list,** to the end: built, tested, its help page, in main, ticked. Then the next line
- **You do the work yourself.** One helper at a time is allowed for a piece of the same line, when it is cheaper that way, such as Haiku reading a long log. *That exception is the planning chat's suggestion*
- **While a test or a build runs,** go on with the same line. If nothing is left to do there, wait to be woken. Waiting costs nothing
- **Tests and builds without a model** may still run on all computers at once: they use no tokens
- A serious fault that loses data or stops the system may interrupt the line

**74. The pick-up pages are short now.** *Steve, 2 Jan 15:49,* to the planning chat: "I want you to trim it down to where it's very efficiently working towards the goal." He let it change these files itself.
- **[ROADMAP.md](../../ROADMAP.md) is one page:** the goal, what is left of the core from top to bottom, what waits, the questions and the rules. Start at the top of "The core, what is left"
- **The planning chat took the states from your log, not from the source.** Where a line is wrong, correct it when you get there
- Other notes moved to [NOTES-OLDER.md](NOTES-OLDER.md), word for word. What still holds is in the roadmap and in [TOKENS.md](../TOKENS.md)

**72. A new code chat with each version.** *Steve, 2 Jan 13:23:* "As we hit a new version, I should close out the code chat and start a new one." So when a version is finished (0.1.5, 0.1.6 and so on), commit everything, bring "Now" in [MAIN.md](MAIN.md) up to date so that a new session can go on from it, and tell him that it is a good moment to change. He closes the chat and starts the new one himself.

**66. The week's quota, and every helper on the cheapest model that can do its job.** *Steve, 2 Jan 10:33 and 10:36.* The rules are in [TOKENS.md](../TOKENS.md) now, together with the ones from notes 53 and 58.
- **One thing at a time, also before Sunday, 7 pm** (note 75). Usage counts half until then, and that is a saving, not a reason for more helpers
- One line in the log in the morning and in the evening: how much of the week is used

**60. The HP and the MacBook work too, as you see fit.** *Steve, 1 Jan 12:31:* "The Mac and the HP are also to be used for development. In any way possible that saves us time, their compute power, their processing, their memory. ... But these are just tools to be used at the discretion of Claude Code."
- **You decide** what runs there and when, without asking: compiling, the compiler's tests, random programs, long runs. Your log says that tests there don't wait for a virtual machine
- **It changes one line of note 53:** a side job may use them too, when the main work doesn't need them. One job at a time on each, and both are free again when a build has to be tried
- What gets built for this stays a tool of ours and no part of the image (note 59)
- **Another system and the disks too.** *Steve, 12:33,* when the planning chat had written that this still needs his word: "No, they can do that. If Claude wants to install something like Arch Linux on the HP and run a big task and then take it off, it is more than welcome to do that. These are tools that are completely at the discretion of Claude." So the internal disks of the HP and the MacBook may be wiped and filled again without asking. This is his word for these two computers and for nothing else: not the ThinkStation, his laptops, or a stick or disk of his that is plugged in
- **Before a disk is wiped** (*suggestions, how is up to you*): be sure it is the right computer and the right disk. Copy what isn't in the repository, such as settings, keys and the working loader, to a place outside it. Have a way back that needs nobody at the machine. The MacBook has no watchdog, so the HP is the better one for this. Put CalicOS back afterwards, because both are needed for the hardware tests of a build
- **Is it worth it?** Linux on the HP could carry virtual machines and builds away from the ThinkStation's slow disk. But then no build can be tried on it. Starting Linux from a stick or the network would leave its disk alone
- **Unchanged:** the watchdog before new CalicOS code on the HP, and no USB control transfers over SSH on the Mac

## Done

**71. Explain the faults in lwIP.** Done, 2 Jan 13:55. The explanation is ready in `handoff/lwip-faults.md` in Steve's private repository AI-HQ: 12 faults, each with version, place, cause, a program that shows it and a repair, an order for reporting, and the way lwIP takes private reports. All 12 were run again today on the last release and on the newest source. Nothing has been sent to lwIP. No released CalicOS contains lwIP.

Earlier ones are at the end of [NOTES-OLDER.md](NOTES-OLDER.md).
