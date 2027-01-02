# Spending few tokens

For the overseeing Claude Code session, and for Steve. Written by the planning chat on 2 January 2027. *Steve, 14:28:* "design a system that works for the ideal token usage over time." It takes the place of the rules in notes 53, 58 and 66 about models and saving. Notes 66 and 75 come first. What helpers need is in AGENTS.md, so they don't read this page.

## Where the tokens go

Every message sends the whole conversation again, at a lower price as long as it is remembered (cached). So the size of the conversation, times the number of steps, is the cost. *Measured with `/context` by Steve, 2 January 14:27, about an hour after the session had begun:*

| Part | Tokens |
|---|---|
| The conversation itself | 125,200 |
| Skills (79) | 10,000 |
| Claude Code's own tools | 9,900 |
| Connector and other MCP tools (490), names only | 6,800 |
| What those servers say about themselves | 5,700 |
| Memory files (3, AGENTS.md is one) | 6,400 |
| System prompt | 3,200 |

So about 42,000 were there before the first word, and the conversation was three times that. *At 15:45 it stood at 266,800. After the connectors were turned off, a new session began with 33,300.*

## The system

**1. One session for one milestone.** Steve starts a new one with each version (note 72). In between, offer him a fresh start when a big job is finished and the conversation is over about 200,000 tokens.

**2. The state is in files, so that a new session starts cheaply.** It reads these, in this order, and nothing else until a job needs it. Together they are about 7,000 tokens:
1. "Now" in [MAIN.md](progress/MAIN.md), at most 40 lines: what runs, what is next. Read 40 lines, not the file
2. [ROADMAP.md](../ROADMAP.md), the whole page. It is short on purpose
3. `tools/notes.sh`, which shows only what is new
4. This page, once in a session

Then the plan of the one line it works on, and there only the part it needs.

**3. Files stay short.**

| File | Holds | Moves to |
|---|---|---|
| AGENTS.md | What every helper needs, under 50 lines | A page in `docs/` that it names |
| MAIN.md | "Now", and the log of today and yesterday | `LOG-YEAR-MONTH-DAY.md`, by the overseeing session, each morning |
| NOTES.md | Notes that are open | [NOTES-OLDER.md](progress/NOTES-OLDER.md), by the planning chat |
| ROADMAP.md | The goal, what is left, questions, rules. One page, under 120 lines | [ROADMAP-ITEMS.md](ROADMAP-ITEMS.md), by the planning chat. A finished line is taken out, its item there is ticked |

**4. Helpers keep the noise out of the main conversation.** What prints much (tests, logs, long searches, web pages) goes to a helper or a script, and only the result comes back. A helper gets its job, the files it may touch and the few lines it needs. It answers in at most ten lines and writes the rest into a file.

**5. The cheapest model that can do the job.** Name it at every start. A fork always has your own model, so not for routine work.

| Model | Jobs |
|---|---|
| **None** | Starting tests, waiting, trying again, collecting, counting. `fleet` and scripts do it and wake you |
| **Haiku, low effort** | Long logs, sorting failed tests, finding places in the source, records, lists, links |
| **Sonnet** | Tests, help pages, tools, programs that aren't part of the system, clear repairs with a test |
| **Opus** | Kernel, compiler, memory, storage, USB, loader, updater, walls, security, designs, a fault nobody understands, the last look before a merge |
| **Codex** | What it can do. It has its own quota |
| **API worker** | Haiku and Sonnet jobs, once the key is there ([API-WORKER.md](API-WORKER.md)) |

What a cheaper one gets wrong twice goes one step up, with what was found. **Quality stays:** the same tests, the same last look.

**Computers never idle, helpers only when needed.** Steve's word that no computer stands still is about processors and memory. Tests and builds can run day and night without a model. For helpers the rule is **one thing at a time** (note 75): each one begins by loading about 30,000 tokens of its own, and what several bring back has to be read and merged.

**6. Fewer rounds.** Each round of a build costs reading, whether it has one change or twenty: one a day with everything that is ready. One thorough look before a merge, two only for storage, memory, loader and security. No looking every few minutes whether something is done. High effort only for designs and faults nobody understands.

## Settings on the ThinkStation

They are Steve's. Ask him before you change them.

- `"disableClaudeAiConnectors": true` in `~/.claude/settings.json`. **Set on 2 January, Steve said yes.** His mail, Dropbox, WordPress and the others come from his Claude account into every session, and CalicOS needs none of them. They are most of the 490 tools. The CalicOS tools are set up on the computer itself and stay. They stay in his chats too. It works from the next session on ([how](https://code.claude.com/docs/en/mcp#disable-claude-ai-connectors))
- `CLAUDE_CODE_SUBAGENT_MODEL=sonnet`, without the FORCE switch. He said yes (Q24)
- `/autocompact 200k` makes a long conversation shorten itself earlier; the usual value is 400k. *A suggestion to try for a few days.* Shortening loses details, so the state has to be in MAIN.md first ([how](https://code.claude.com/docs/en/model-config#set-the-auto-compact-window))

## Is it working?

`/usage`, then `d` for a day or `w` for a week, shows what went to helpers, skills and servers, and suggests changes. Once a week, write into the log: how much of the week was used, what the biggest part was, and what was changed. What saves nothing goes out of this page again.
