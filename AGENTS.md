**Step 1 on every reset or handoff, before housekeeping or tools:** Check the active model. The user's preferred setting is GPT 6.2 Sol (gpt-6.2-sol), medium reasoning. If different or unknown, immediately say "Please use /model to select GPT 6.2 Sol with medium reasoning and confirm before I continue." Pause until confirmed or explicitly overridden. If unavailable, tell the user and wait for their choice. Then check permissions and budget before recovery work.

# TempleOS session startup

After a reset, read [the handoff procedure](docs/HANDOFF_PROCESS.md) before operating the project. Then read the relevant task checkpoint once. Verify live state separately. Never make the user reconstruct information already recorded.

Answer questions immediately. If asked what you are running, report your own tasks, tool calls and subagents first. Distinguish other assistants, persistent services and VMs. Do not infer what another assistant is doing. Stop means stop. For a single power command, do only that action and verify it. A reset by itself authorizes no power changes, testing or disk writes.
