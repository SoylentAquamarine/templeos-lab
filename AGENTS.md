# CalicOS

Develop on the ThinkStation (Arch Linux, steve). The main checkout is ~/Projects/CalicOS and images live in ~/images. Codex works in separate Git worktrees. Check the branch and working tree before editing and preserve local changes.

Edit the OS in src/. Build offline with tools/build.sh from the repository root. See docs/BUILD.md and tools/qemu/sweep.sh.

- Arm the watchdog before running new code on the HP.
- Never issue USB control transfers over SSH on the Mac.
- Never commit ssh/Keys.HC or share images containing keys.
- Verify the target before writing disks. A reset alone authorizes no power changes, tests or disk writes. Stop when asked.

## Builds, virtual machines and tests

Read docs/TEST-TOOLS.md before you run any of them. In short:

- Tests: `VM_WHO=job fleet run WORKTREE IMAGE TEST`. Builds: `VM_WHO=job fleet build WORKTREE`. Finished branch: `gate WORKTREE --tests short`. They sign up by themselves.
- Anything fleet can't start goes through `tools/vmslot.sh`. Never start QEMU, VirtualBox or a build directly.

## Spend few tokens

- Every message sends the whole conversation again. Keep output small: long output goes into a file, show its end.
- Find the place with `git grep -n`, then read those lines. Never read docs/progress/MAIN.md, NOTES-OLDER.md, docs/ROADMAP-ITEMS.md or docs/ROADMAP-BACKGROUND.md from end to end.
- Helpers: work from your job's text. Don't read notes or the roadmap unless it names a place in them. Answer with the result in a few lines.
- Don't wait for a build or a test by looking again and again. Let it wake you.
- Test results: read only the short pass/fail summary from `fleet` or `gate`, never whole logs. When a test fails, look only at its own error lines (`grep`, `tail`), and read more only if they don't explain it.
- The overseeing session starts with: the first 40 lines of docs/progress/MAIN.md, ROADMAP.md, `tools/notes.sh`, docs/TOKENS.md. Then it works.

## Notes

Notes from Steve's planning chat are in docs/progress/NOTES.md. Only the overseeing Claude Code session looks, with `tools/notes.sh`, when it starts and after each step, without a timer. It shows only what is new. Other agents leave them alone.
