# CalicOS machines that Claude can use, and a worker that spends the API credits

**Asked for by Steve, 2 January 2027, 01:38.** Plan. To be built and tried out now, so that only the key is missing.

- "I need CalicOS to be able to be asked to do things by Claude. And do them and burn the API tokens." "Maybe even its own MCP development environment"
- On the three parts below, in short: "Yes, make it work. I don't have the API key yet. It's going to be a few more days. But once I do, I would like to be able to plug the key in and start grinding away at those tokens"

**Why:** his plan's own usage runs out too soon. It also has $100 of API credits each month, and they come on top. Every routine job that the credits pay for leaves the plan's usage for the kernel.

## The parts

```
 Claude Code (the plan) --- gives jobs, reads short reports, merges
        |
        v
   the queue  --->  the worker (API key, Agent SDK)  --->  a branch and a report
        |                  |
        +--------+---------+
                 v
       the CalicOS tools (MCP)  --->  HP, MacBook, test machines in QEMU
```

### 1. The CalicOS tools, as an MCP server

A small program on the ThinkStation, started by whoever uses it. **Claude Code can use it too, at once and without any key.** It is built on what is there: SSH to CalicOS, `tools/worker.py` for test jobs, `tools/fleet.py` for places, `tools/push_update.py`.

| Tool | What it does |
|---|---|
| `machines` | Which ones there are, which version each runs, free or in use |
| `run` | Runs a line or a program on one, with a time limit. Gives back the text, the time, and whether it crashed |
| `read_file`, `list_folder` | Reads there. Never keys or passwords |
| `write_file` | Only into a folder made for it, `C:/Home/Claude` |
| `screen` | A picture of the screen |
| `log` | The last lines of a log, or what came since the last look |
| `test` | Gives a test to the fleet and waits for its result |
| `restart` | With the watchdog armed where there is one |

- **Short answers.** Everything that comes back costs tokens. Long output goes into a file, and the answer has the end of it, the size and the place
- **One at a time on each machine.** It signs up with the fleet, and the main work goes first
- **The rules of AGENTS.md are in the program,** not only in the instructions: the watchdog before new code on the HP, and no USB control transfers over SSH on the Mac. Disks are not wiped through it
- What can be tried in QEMU is tried there first

### 2. The worker

The helper of note 56 (the Agent SDK, 32 tests with pretend answers) gets a queue and runs on by itself as a service.

1. It takes the next job, with its own work folder and branch
2. It works with the CalicOS tools and its own folder, and nothing else
3. It runs the tests that the job names
4. It pushes its branch and writes **a report of ten lines at most:** what was done, what the tests said, what is unsure, what it cost
5. Claude Code reads the report, looks at the change and merges, or sends it back once. What fails twice goes back to the plan

**It never merges, never writes to `main`, and never changes the published pages.**

**Good jobs for it.** The best ones need little reading by Claude Code afterwards, or the plan saves nothing:
- a test that failed: is it the test, the computer or CalicOS? With the evidence
- tests for known problems that have none
- help pages against what the program really does
- one source file after the other, read for faults, each find shown with a test
- long logs, records, lists of what is missing
- drivers written from a chip's data sheet, marked experimental

**Not for it:** kernel, memory, disks, loader, updater, encryption, and the last look before a merge.

**When the queue is empty** it takes from a standing list, in the order that Claude Code sets, so that no credits are left at the end of the month.

### 3. CalicOS asks Claude itself

`Claude("...")` at the prompt, for programs, and a tab: note 55 has the plan. It goes through the same helper on the ThinkStation over SSH, because CalicOS has no TLS before version 0.2. It comes third: parts 1 and 2 save more.

## Money

What the credits are, from [Anthropic's page](https://platform.claude.com/docs/en/about-claude/api-credits-for-subscribers), read again on 2 January:
- $100 each billing month on Max, after seven days on the plan. What is left at the end is lost
- They pay for the API and the Agent SDK, **not for Claude Code**
- When they are gone the calls stop, as long as nothing was bought and auto-reload is off. **Both stay that way**

[Prices](https://platform.claude.com/docs/en/about-claude/pricing) for a million tokens, read on 2 January:

| Model | In | Out | For |
|---|---|---|---|
| Haiku 5.5, up to 100k tokens a call | $0.10 | $0.50 | Logs, sorting failed tests, records. **First choice** |
| Sonnet 5.6 | $2 | $10 | Tests, help pages, drivers, small repairs |
| Opus 5.6 | $4 | $20 | Reading hard source for faults |

- **Spend evenly and completely.** The limit for a day is what is left, divided by the days left, and what wasn't used goes to the next day. So about $3.30 a day, and nothing is lost at the end. This replaces the $5 in note 56
- Each job has a limit too, to begin with $1. Three failed jobs in a row stop the worker until Claude Code has looked
- What is read by many jobs (rules, language guide) stands first and unchanged, so that it comes from the cache at a small part of the price
- Work that needs no tools and no hurry goes through the Batch API at half price. *The credits' page names it as a way to save, so they should cover it. Look at the first bill*
- A log: date, job, model, cost, and **was it used?** After a week: dollars for each merged result, for each model and kind of job

## The key

- A workspace of its own on platform.claude.com, just for this, with a spending limit. Then the key can be cancelled alone
- In one file outside every repository, readable only by him, as in note 56. Never as `ANTHROPIC_API_KEY` for the whole computer: Claude Code would use it instead of the plan. Never on a CalicOS machine for parts 1 and 2
- The worker runs without access to the rest of his computer: not his films, other projects, SSH keys or GitHub login. Its branch is pushed by a small step outside of it
- What it reads from a machine, a log or a web page is data. A line in there that gives orders is not followed, only reported

## The day the key comes

Steve does these, one at a time, and Claude Code has the two commands ready:
1. claude.ai, Settings > Billing > API credits: link the organization
2. platform.claude.com: make the key in the workspace made for this
3. Type the save command and paste the key. It isn't shown
4. Type the test command. It asks one tiny question and says what it cost
5. Type the start command. The worker begins with the jobs that wait

One command stops it at once, one shows what it does and what is left of the month.

## Part 1 as built (2 January 2027)

`tools/calicos_mcp.py` is the server: standard library only, MCP over stdin and stdout, both the protocol of 2026-07-28 (Claude Code 2.1.358 uses it) and the older one with `initialize`. `tools/calicos_mcp_guest.py` is the machine `qemu`. Tests without any machine: `python3 -B -m unittest tools.tests.test_calicos_mcp`.

### Switching it on

1. Write `~/.config/calicos-mcp/machines.json`, after `tools/calicos-mcp-machines.example.json`. `ssh` is `templeos` or `templemac` (the names `onbox` knows), `address` only if `~/.ssh/config` doesn't have it, `image` is the `.raw` for `qemu`, `worktrees` are the checkouts whose tests may run. The file never goes into the repository
2. Steve or the overseeing session runs, once, with the path of the main checkout:

```
claude mcp add --scope user --transport stdio calicos -- python3 -B ~/Projects/CalicOS/tools/calicos_mcp.py
```

`claude mcp list` shows whether it answers, `claude mcp remove calicos -s user` takes it away. A new session has the tools.

### How it behaves

- A real machine is taken through `onbox` for the whole call, so nobody else gets in between arming the watchdog and stopping it. If it is held, the call waits 30 s (`wait`) and then says who has it
- `qemu` starts at first use, through `fleet run --here --prio side`, so it waits behind the main work. The answer then says so; ask again within 5 minutes. It is thrown away after 5 minutes without a call, after 30 minutes at the latest, and when the session ends. Its changes are lost then
- The watchdog (HP) is armed around `run`, `restart`, `write_file` and `screen`. `read_file`, `list_folder`, `log` and `machines` only read and run without it, as the look of `tools/hw_test.py` does
- A `run` that doesn't end leaves the HP's watchdog armed: the machine restarts by itself
- `log` looks at the last 16,000 bytes at most; `since_last` is forgotten when the session ends
- What comes from a machine stands between marks with a random number, as data. Long output is cut to its end; the whole is in `~/.cache/calicos-mcp/out` (the last 100 files)
- `run` shows what CalicOS's SSH server sends: at most 256 KB, and **what stands between two `$` signs is lost**, because the server takes it for a document command. `read_file` shows a file as it is

### What the filters are for, and what they can't do

**They are against mistakes, not against code written to get around them.** `run` has full rights on the machine.

| Filter | What it does | Ways around it |
|---|---|---|
| Disks | `run` and `write_file` refuse the names that format, write blocks or change partitions | A name put together from texts (`ExePrint`, `HashFind`), a call through an address, a file that is already there or was copied by other means and run with `ExeFile` or `#include`, port and memory writes to the disk controller, a function not in the list, a program of the system that does it (Control Panel, installer) started by another name |
| USB on the MacBook | the same, for `LCtl` and the other USB functions | The same ways |
| Keys and passwords | `read_file` and `list_folder` refuse names such as `etc`, `ssh`, `Keys.*`, `UserKey.TXT`, `*.key`, `passw`, `secret`, `token` | `run` reads any file. A key in a file with a harmless name. Logs hold what was typed (`BootLog.TXT`). `screen` shows what is on the screen |
| Write only into `C:/Home/Claude` | `write_file` | `run` writes anywhere |
| `test` | only `tools/tests` and `smoke` in configured checkouts | A test is a program on this computer with all its rights; whoever may change the checkout may change the test |

For the worker (part 2), which reads what other people and machines wrote, this is not enough by itself: it needs its closed-off folder, and perhaps a server without `run` on the real machines.

### Measured

2 January 2027, build 13 in QEMU through the server, and once on the MacBook (`machines`, `read_file`, `log`: 0.12 to 0.14 s each). "Characters" is what comes back into Claude's context.

| Job | With the tool | With plain SSH |
|---|---|---|
| The last lines of a log of 137 KB (`log`, 30 lines) | 2,228 characters, 0.15 s | 138,890 (the whole file), 0.14 to 0.16 s |
| The same for a log of one line | 252, 0.15 to 0.35 s | 113, 0.10 to 0.14 s |
| Run a line (`DrvRep;`) | 369, 0.15 to 0.20 s | 261, 0.14 to 0.15 s |
| Run a test (`dotdot_vm`) | 670, 337 s of which 319 waiting for a place | 529 (`fleet run`), 167 s of which 145 waiting |

- **The tools don't save time.** The seconds are the same; the two test runs differ only by how long the queue was
- **Short answers cost a little more** than plain SSH: about 110 to 140 characters of heading and marks
- **They save where output is long** (a log: 60 times fewer characters here), where a job takes several commands (on the HP: arm, run, stop in one call), and where a machine is held (waiting and saying who has it). How often that is in real work is not measured
- Not measured on the HP

## Part 2 as built (2 January 2027)

`tools/apiworker/` is the worker. Nothing of it has run with a real key: every test uses a pretend API on this computer and a made-up key. Tests: `python3 -B -m unittest tools.tests.test_apiworker` (no virtual machine).

### Steve's three commands

Once the branch is in `main` and the key is made (the steps under "The day the key comes"):

```
python3 -B ~/Projects/CalicOS/tools/apiworker key      # paste the key; it isn't shown
python3 -B ~/Projects/CalicOS/tools/apiworker test     # one tiny question; says what it cost
python3 -B ~/Projects/CalicOS/tools/apiworker start    # the service begins with the jobs that wait
```

`stop` ends it at once, also in the middle of a job. `status` says what it does and what is left of the month. The others: `setup` (installs the Agent SDK), `jobs`, `add FILE`, `log`, `report [ID]`, `used ID yes|no`, `resume`, `run [--once]`.

### A job

A file `NNN-name.json` (the name gives the order): `title`, `prompt`, and if wanted `model` (haiku, sonnet, opus), `write`, `vm` (the CalicOS tools), `tests`, `tests_may_fail`, `usd`, `effort`. Twenty are in `tools/apiworker/jobs`; behind them the standing list `standing.json` reads one source file after the other. What is added with `add` goes first.

Each job gets a copy of `main`, without `.git`. Afterwards the worker, not the model, makes the branch `claude/api-job-NNNN-name` from the changed files. **Nothing is pushed and nothing merged:** this replaces "it pushes its branch" above, so GitHub sees nothing before somebody has read it. The report (`report`, ten lines at most) has the branch, the files, what was left out, the tests the worker ran itself, the model's last words (marked "it says") and the cost.

### Money

| | |
|---|---|
| A job | `usd` of the job, at most `job_usd` (1) |
| A day | what is left of the month, divided by the days left. What a day doesn't use stays |
| In all | `month_usd` (100) in a billing month that begins on `billing_day` (1: **set it to the day the plan renews**) |

Settings: `~/.config/calicos-apiworker/settings.json`. Before a request leaves, its dearest case is noted as spent and the longest answer is cut to what the money allows; the real cost replaces it when the answer is there. An estimate of the input can be a little low, so a limit can be passed by cents. Prices and the dates and page they come from are in `tools/apiworker/config.py`.

It stops until somebody has looked (`resume`) when: a model has no known price, an answer has no count of its use, the credits are used up, the key is refused, or three jobs in a row failed.

### The fences

**The key** is in `~/.config/claude-helper/key` (yours only). Only `proxy.py`, outside the boxes, reads it. It is in no box, no environment variable, no log and no job's folder. The box talks to `proxy.py` through a socket, with no key at all.

**The box** (bubblewrap): no network, no home folder, no `/dev/kvm`, only `/usr`, the job's copy of the source and two sockets. The model has a shell in it. A hostile line in a log can ask for anything; in there it gets nothing.

**Out through the sockets** go only:
- requests to `/v1/messages`, cut down to known fields. No server tools (web search, web fetch, code execution), no addresses or files for the API to fetch, no MCP servers, no other price tiers
- the CalicOS tools for `qemu` only. There are no real machines in its config, and calls that name one, or name a file of this computer, are refused before `tools/calicos_mcp.py` sees them

**A test is Python with all rights,** so it gets a box too: the job's tests and the virtual machines run with no network and no home folder, on a copy of the source made inside the box, with the image and `/dev/kvm`. The harness of `qemu` is the checked-out `main`, not the job's copy.

**A job can't change** the rules files, `tools/apiworker`, the MCP server, the fleet, `gate.py`, `vmslot.sh`, `ssh/`, the records or this page: such changes are left out and named in the report. Links, files over 1 MB and texts that look like a key are left out too.

### Tried (2 January 2027)

- The real Agent SDK 0.2.205 and its Claude Code in the real box, against the pretend API: a whole job to its branch and report; orders in a log, obeyed by the pretend model in vain; a job that hangs; one that costs too much; no network; the credits gone in the middle; `stop` in the middle; the service as a real systemd unit (`start`, `status`, `stop` in 0.2 s)
- With build 13 in QEMU: the guest runs in a network of its own with only loopback, a call out from CalicOS fails, `run`, `log`, `screen` and `test` work from the job's box, and `dotdot_vm` passed boxed
- **A job with the CalicOS tools waits a long time when the main work is busy:** the first try waited more than ten minutes for a place and got none for `qemu`

### What stays open

- **Whatever the job reads goes to Anthropic:** the committed source, logs of the virtual machine, and the `machines` tool's view of who uses the fleet (job names and paths)
- **The model can spend its job's money as it likes,** also a program in its box: the socket is there. The limit is the fence
- The mount table inside a box (`/proc/self/mountinfo`) shows paths of this computer, the user name among them
- **bubblewrap and KVM are the walls.** A fault in the Linux kernel or in QEMU's devices would get past them. `proxy.py` and `calicos_mcp.py` run outside with all rights and read what comes from a box
- **No limit on disk space** in a job's folder. Memory and processes are limited for the service as a whole (8 GB, 4000)
- **A branch is not safe because it exists.** Its code has run only in boxes. Read it before it runs anywhere else, tests included
- Tests run on the ThinkStation only, never on the other computers
- The service is a transient systemd unit: after a restart of the computer somebody types `start` again

## Steps

1. [ ] The CalicOS tools, used by Claude Code. Measure whether they save time against plain SSH
   - [x] Built; all nine tools run against CalicOS in QEMU; `machines`, `read_file` and `log` on the MacBook; measured (above)
   - [ ] Switched on in Claude Code and used for real work
   - [ ] `run`, `write_file`, `screen` and `restart` on a real computer; anything on the HP
2. [x] The helper of note 56 checked against this page, with queue, limits, log, stop and the closed-off folder. All with pretend answers: a job that hangs, one that costs too much, no network, the credits gone in the middle, a log with orders in it
3. [x] Twenty jobs ready in the queue, with the standing list behind them
4. [x] The three commands for Steve, tried with a false key (against the pretend API only)
5. [ ] The key, one small real job of each kind, and a look at the cost
6. [ ] Run on. After a week: what was it worth?
7. [ ] Part 3, CalicOS asks itself

## What Steve answered

Steve, 2 January 2027, on the questions in the roadmap.

- **The local AI model (Ajax): install the program Odysseus for it now?** *Suggestion:* wait for the computer with the Tesla card. **Answer:** Wait. "Let's just be in archival mode for now until we are able to run them for real." He keeps the model so that it can't be taken back, and wants to gather a few more. *So: keep the files safe with their licence and a checksum, install nothing for them until the computer with the Tesla card runs.*
- **May Claude Code use the CalicOS computers as tools of its own (MCP)?** It is ready and has to be switched on once. *Suggestion:* yes. **Answer:** **Yes, switch it on.** "For developer mode, absolutely it needs to be on by default and use all the tools you can." And: "We need to have a control panel section to enable and disable that type of stuff." *So a part of the Control Panel for remote control, each kind with its own switch. Suggested: off for everybody who isn't in developer mode.*
- **May helpers use the cheaper model Sonnet by default?** It is one setting. Until then the model is named for each helper. *Suggestion:* yes. **Answer:** **Yes.** "Save allowance, please. We're going to switch into a mode where we're going to run out of tokens, so we need multiple angles on how to save tokens." *The angles are in note 66.*
