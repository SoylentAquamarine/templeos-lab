# Handoff for the planning chat

Written on 2 January 2027, 13:15, by the planning chat that ran from 27 December. It had become long, and Steve starts a fresh one to save tokens. **A new chat reads this page first, and then only what the question needs.** When this page is out of date, rewrite it, don't add to it. This repository is public: no keys, addresses or private things in here.

## Who does what

- **Steve** decides. He talks by voice, and his words arrive as text
- **The planning chat (you)** looks things up, answers him, and writes plans and notes: `ROADMAP.md`, `docs/*.md`, `docs/progress/NOTES.md`. Nothing else. *Steve, 31 December:* "You can't take direct action. You need to tell Claude Code what to do. You're not the executor. You're the planner." So no source, no builds, not the web page `docs/index.html`
- **Claude Code** on the ThinkStation does all the work, with helpers and Codex. It reads `NOTES.md` whenever it pulls, and writes its log into `MAIN.md`

## How he wants to be talked to

- Short and plain, for the ear. The answer first. No recap, "unless there's a problem". When he asks for a number, just the number
- **One question or step at a time.** Let him finish thinking. Don't run ahead and don't take over: "I'm in charge"
- Say what was only read in the source or guessed, and what was measured. Look things up before answering
- Don't make him a tester. Claude Code tests over the network
- His words about how something looks go on the GUI list, not into the core

## Where things stand

- The newest state is at the top of [MAIN.md](MAIN.md), "Now". **Read only the first 40 lines:** the file is very long
- Build 15 of 0.1.4 is tested and on all computers. Then 0.1.5, which needs the Command Prompt (finished today, he says)
- **Order:** the core, then windows and GUI, then everything else. Left in the core: accounts and login (13), the IPv4 upgrade (15a), settings files (12), the last of the walls (16a). My guess on 2 January: one to two weeks
- **Version 0.2:** drive encryption, WireGuard, TLS. **Very last:** autocomplete (27). **Dream list:** a picture on the TV without a cable
- **Tokens (note 66):** full speed until Sunday, 3 January, 7 pm Eastern, because usage counts half until then. After that moderate, with the list of ways to save
- About 4 January he can claim $100 of API credits a month. The steps for that day are in [API-WORKER.md](../API-WORKER.md#the-day-the-key-comes): take him through them one by one. He types the key on the ThinkStation, never in a chat. Whether he takes the $200 plan he decides after that
- **The release stays private until he says go.** Before it: his new video, and a clean code base with its history (notes 68 and 70, Q18, Q19)

## Open with Steve

1. **His roadmap questions are all answered** (Q11 and Q25 on 2 January, 13:20). Claude Code carries them over when it pulls. **The report to lwIP (Q25)** is for him and the planning chat, once Claude Code has explained the faults to the planning chat (note 71: the answer under Done in NOTES.md, the details in the private AI-HQ, `handoff/lwip-faults.md`). No details in this repository
2. **Computers that choose one among them** to gather everyone's logs and lists of shared files. Tentative, he says: for development mode for now, and the details have to be worked out with him. Written down at the end of [PARTNERS.md](../PARTNERS.md)
3. The plan for the clean history (note 68), when Claude Code has written it: he reads it and names the day
4. The network icon (note 69), and where Terry's old menu goes (F12 now): GUI time

## On their way

Three used i7 computers, a server board, and a Tesla card with 48 GB for a local AI. Each goes to Claude Code when it arrives. He wants a Raspberry Pi 400 or 500 as a showcase, after ARM64. He collects AI models for later and installs none now

## Rules that don't change

- His own word is needed for: wiping disks (given for the HP and the MacBook, and for thumb sticks in development computers), anything public, keys, spending money
- **Never rewrite Git history,** with one exception: the cleaning before the release, on his day
- Commits use his private GitHub address. Nothing is posted or uploaded for him
- CalicOS is for every computer, not for the HP and the MacBook (note 59)
- The Atari disk images are his and stay private

## Writing a note, the cheap way

```
git fetch -q && git checkout -q -B docs/NAME origin/main
# edit; NOTES.md, ROADMAP.md and others have Windows line ends: keep them
git commit -qam "..." && git push -q -u origin docs/NAME
gh api repos/SoylentAquamarine/CalicOS/pulls -f title=... -f head=docs/NAME -f base=main -f body=... --jq .number
gh api -X PUT repos/SoylentAquamarine/CalicOS/pulls/N/merge -f merge_method=merge -f sha=$(git rev-parse HEAD) --jq .merged
```

- "true" at the end is enough. Each pull request makes two long automatic messages; they need no answer, and each one read costs tokens
- A new note gets the next free number and stands near the top of "Open". **Collect several small things and write them together**
- Search with `git grep` and read the lines you need. Since 2 January, 14:45, the long files are split: older notes in NOTES-OLDER.md, the roadmap's items in full in `docs/ROADMAP-ITEMS.md`, their background in `docs/ROADMAP-BACKGROUND.md`. Keep `ROADMAP.md` and `NOTES.md` short: what is done or only background moves over. How all of it saves tokens: [TOKENS.md](../TOKENS.md)
- **Keep a note short.** Claude Code reads every new or changed note in full
