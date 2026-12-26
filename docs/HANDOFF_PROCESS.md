**Step 1 on every reset or handoff, before housekeeping or tools:** Check the active model. The user's preferred setting is GPT 6.2 Sol (gpt-6.2-sol), medium reasoning. If different or unknown, immediately say "Please use /model to select GPT 6.2 Sol with medium reasoning and confirm before I continue." Pause until confirmed or explicitly overridden. If unavailable, tell the user and wait for their choice. Then check permissions and budget before recovery work.

# TempleOS reset and handoff guide

This is a reusable procedure. Keep changing project status in the task checkpoint.

## Start a fresh session

Open PowerShell in the project so Codex finds its startup instructions.

    Set-Location C:\AI\GitHub\templeos-lab
    codex

If already in a session elsewhere, give this one instruction.

> Read C:\AI\GitHub\templeos-lab\AGENTS.md, follow the linked recovery guide and read the relevant task checkpoint once. Tell me the last verified result, what you are running and the next step. Wait for my direction before changing live state.

1. Follow the latest user instruction. Answer a question before resuming work. If asked to stop, stop. Do not turn a request for status into a repair.
2. Check the checkout, branch, git status and relevant local changes. Preserve untracked work. For NVMe read docs/NVME_HANDOFF.md. For hardware inventory look in the sibling AI-HQ/handoff directory. Read headings and relevant sections of large listings. Avoid whole-machine searches.
3. Separate the Windows source checkout, the runtime under ~/Projects/templeos on linuxbox and any mounted image. Compare versions or hashes before assuming the guest loaded a change.
4. Verify access and live state as needed. Report the last confirmed step, any blocker and a single next action. Do not repeatedly reread the handoff or ask the user to retell it.

## Permissions and SSH

Use this read-only check from Windows PowerShell when live access is needed.

    ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=6 linuxbox 'VBoxManage list runningvms'

An old preapproved SSH command may work while a new one fails. Check the current session's network and approval settings immediately. Request approval for the needed operation if available. When the session cannot prompt, tell the user right away.

> This session blocks the SSH command. In Codex enter /permissions and choose a mode that permits the needed network access and SSH configuration. Tell me when it changes.

Use the least access that works. Verbal approval alone cannot change the sandbox. Retry the check after permissions change and carry out the pending authorized action. Do not keep retrying the same blocked command.

If the alias fails, inspect ssh -G linuxbox locally for the resolved host and user. Check access to the owner's SSH configuration. Distinguish local permission denial, name resolution, authentication, timeout and host-key mismatch. Keep host-key checks enabled. Never paste keys or secrets. A local access failure does not establish that the VM is down.

For Windows error 1450 check available memory and committed memory before large reads. Limit command output and avoid closing other programs without permission.

## Identify the correct target

| User wording | Target | Interface |
| --- | --- | --- |
| Main, Classic, Live screen | TempleClassic | Roku TempleOS → Live screen, view-only feed on 18095 |
| Development, driver test | TempleDrivers | Roku TempleOS → Development, interactive noVNC on 6081 |
| Other guests | TempleOS and TempleNet | Separate machines. Leave alone unless requested |
| What are you running? | This assistant | Report current commands, background jobs, builds, tests and subagents. Separate persistent services. |

The commands below run on linuxbox as the normal SSH user. Read the state before acting.

    VBoxManage list runningvms
    VBoxManage showvminfo TempleClassic --machinereadable | grep '^VMState='
    VBoxManage showvminfo TempleDrivers --machinereadable | grep -E '^VMState=|^"IDE-|^"NVMe-'
    systemctl --user list-units --state=running --no-legend 'temple-*' 'classic-boot*'

## Main VM

For an authorized start from poweroff, start the boot menu watcher, launch the VM and start the Roku feed. The watcher selects the known Drive C menu. It does not itself start the VM.

    systemctl --user start classic-boot.service
    VBoxManage startvm TempleClassic --type headless
    systemctl --user start temple-view.service
    VBoxManage showvminfo TempleClassic --machinereadable | grep '^VMState='

For graceful shutdown use VBoxManage controlvm TempleClassic acpipowerbutton and check state for a bounded time. Report a timeout. A hard power-off loses unsaved work. Only for an explicit power-off or cold cycle of the running main VM use the following.

    systemctl --user stop classic-boot.service
    VBoxManage controlvm TempleClassic poweroff
    VBoxManage showvminfo TempleClassic --machinereadable | grep '^VMState='

Stop there for power-off alone. For a cold cycle verify poweroff before starting. If already off, start directly. Never discard a saved state on assumption. Running confirms power. Check the guest screen to verify boot.

## White screen or stale Roku picture

A movable cursor can belong to the viewer. Trace the guest, feed, hub browser and TV separately. Use a private temporary directory.

    work=$(mktemp -d)
    VBoxManage controlvm TempleClassic screenshotpng "$work/guest.png"
    curl -fsS http://127.0.0.1:18095/frame.png -o "$work/feed.png"
    curl -fsS http://127.0.0.1:8091/api/browser/state
    curl -fsS http://127.0.0.1:8090/browser/frame.jpg -o "$work/roku.jpg"

1. Inspect the actual pictures. A successful HTTP response may contain a blank image. If the guest is at a boot menu, verify the choices and check journalctl --user -u classic-boot -n 20 before any input.
2. If the guest looks good but the feed fails, check journalctl --user -u temple-view -n 20. For an authorized feed repair restart temple-view.service with systemctl --user restart. Preserve the running guest.
3. Confirm the shared browser is actually on the requested viewer. If Live screen is stale and the user wants it restored, refresh that page with the command below. Do not refresh an unrelated page.

       curl -fsS -d '{}' http://127.0.0.1:8091/api/browser/reload

4. Allow several seconds, fetch the hub JPEG again and inspect it. If it shows the correct desktop but the TV is stale, press Back and reopen TempleOS → Live screen. Distinguish the image sent by the hub from what the user confirmed on the TV.

## Development and mouse input

    curl -fsS http://127.0.0.1:8090/roku/menu-templeos.json
    systemctl --user is-active temple-drivers-{xvfb,gui,vnc,web,view}.service
    curl -fsS -o /dev/null http://127.0.0.1:6081/vnc.html

When asked to start development and the VM is off, use systemctl --user start for temple-drivers-xvfb.service, then temple-drivers-gui.service, temple-drivers-vnc.service and temple-drivers-web.service. The GUI service starts TempleDrivers on display :11. Avoid a second headless launch. Inspect a fresh screenshot. Only if the verified boot selector shows 1 for Drive C, use VBoxManage controlvm TempleDrivers keyboardputscancode 02 82. Check the next screen before sending input.

The service on 18096 provides screenshots only. Mouse clicks require the interactive viewer on 6081. Coordinate with the user before sending clicks or keys. Verify a harmless focus change in the guest. Keep passwordless consoles private.

For a missing card inspect /srv/stevenet-hub/config.json on linuxbox under menus.templeos.buttons. Back up the live file before authorized edits. Preserve unrelated settings and keep one of each entry in this order.

    Live screen    browser:http://127.0.0.1:18095/
    Development    browser:http://127.0.0.1:6081/vnc.html?autoconnect=1&resize=scale&view_only=0

After an authorized edit regenerate the menu and inspect the actual served response.

    cd /srv/stevenet-hub
    HUB_BASE=$PWD python bin/update_status.py
    curl -fsS http://127.0.0.1:8090/roku/menu-templeos.json

Back out and reopen TempleOS to refresh the cards. Verify visibility, connection and clicks separately. To roll back restore the saved config and regenerate the menu.

## Blank handoff template

Copy into the appropriate task notes when a checkpoint is requested. Leave unknowns explicit. Keep this guide independent of individual sessions.

    Date, time zone, author and latest user instruction
    Objective, exclusions, stop conditions and pending authorization
    Local checkout, branch, changed and untracked files to preserve
    Remote runtime, deployed build identifier and mounted image
    Access check, permissions needed and exact blocker if any
    Target VM, observed power state, boot disk and protected disks
    Roku entry, service state, guest and hub pictures, click verification
    What the user confirmed seeing
    Assistant jobs and subagents, separate from persistent services
    Active job owner, PID, logs and whether safe to interrupt
    Last verified result, failed command and exact error
    Changes, backups, rollback and remaining assumptions
    Next action, expected result, fallback and completion criteria

Do not publish private configuration or push local work without authorization. After a reset, verify mutable facts once and resume only within the latest instructions.
