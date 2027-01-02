# CalicOS

Develop on the ThinkStation (Arch Linux, steve). The main checkout is ~/Projects/CalicOS and images live in ~/images. Codex works in separate Git worktrees. Check the branch and working tree before editing and preserve local changes.

Edit the OS in src/. Build offline with tools/build.sh from the repository root. See docs/BUILD.md and tools/qemu/sweep.sh.

- Arm the watchdog before running new code on the HP.
- Never issue USB control transfers over SSH on the Mac.
- Never commit ssh/Keys.HC or share images containing keys.
- Verify the target before writing disks. A reset alone authorizes no power changes, tests or disk writes. Stop when asked.

## Sign-up sheet for virtual machines and builds

Several agents share each computer. Every virtual machine and every full build goes through `tools/vmslot.sh`, on whichever computer it runs. Never start QEMU, VirtualBox or a build directly.

- `tools/vmslot.sh list` shows who runs and who waits. Look before you plan a long test.
- `tools/vmslot.sh run COMMAND...` waits for a free place and runs a command that starts one virtual machine. A test that starts several at once signs up once for each.
- `tools/vmslot.sh build COMMAND...` waits for the build lock. One full build at a time on a computer.
- `tools/vmslot.sh all COMMAND...` takes the whole computer (VirtualBox runs, timing tests). Use it rarely.
- Set `VM_WHO` to your job's name. It is first come, first served. A place is freed when the command ends, and a command is ended after 15 minutes (30 for builds and `all`), so split long tests. `VM_LIMIT=seconds` changes that for one command.
- Ending the tool ends its command. A command inside `all` needs no sign-up of its own: `run` and `build` start at once there.
- Don't raise the number of places (`vmslot.sh places`, 1 to 8) to get in sooner. Steve or the overseeing session sets it.
- Each computer keeps its own sheet in `~/.vmslots`. A session signs up on the computer it works on and stays off the others; `fleet` does that for it.
- A machine with four processors takes two places: `VM_PLACES=2 tools/vmslot.sh run ...` (fleet knows which tests do).
- `VM_PRIO=side` (side projects) makes `run` and `build` wait until no core job waits.
- A full build need not run here: `fleet build WORKTREE` takes whichever computer is free (see below).
- The tool has its own test, which starts no virtual machine: `python3 -B -m unittest tools.tests.test_vmslot`. Run it after any change to the tool.

## Tests on several computers: fleet and gate

Use `~/bin/fleet` for single tests, so that no computer stands idle. It waits for a place on any of them, copies the tree and the image there, and gives back the output and exit code.

- `VM_WHO=job fleet run WORKTREE IMAGE TEST [ARGS...]`, for instance `fleet run . build/calicos-1234567.raw tools/tests/doc_vm.py`. The image is put after the test's name. `VM_LIMIT` works as with vmslot.
- `--prio side` for side projects, `--here` to stay on this computer, `--mem MB` if a test needs more than 1200 MB.
- To spare the SSD, a test run through fleet on this computer works in a folder in memory (a copy of `tools/`, an empty `build/`, the rest linked). Small files come back to `build/NAME`; a failed test's whole folder, disks too, goes to `~/.fleet/failed/`. What failures leave there, and in `kept/` (too big to bring back), is removed after 3 days or over 10 GB, with a news line. `fleet report` and `fleet status` say what is written to each disk. So run tests through fleet (`--here` to stay), not straight through vmslot; `tools/build.sh` also works in memory when there is room.
- On the ASUS (Steve's own laptop) the only thing outside `~/calicos` that may be used is `/dev/shm/calicos` in WSL, which is memory: a test's folder is made there and removed after it, one test at a time, no settings changed, no secret keys. A test is only sent there if 4 GB of WSL's memory would stay free beside it (`ramkeep` in `HOSTS`); it is never written to that disk instead.
- One virtual machine for each run (`smoke.py --jobs 1`). When a test fails elsewhere, what it left in `build/NAME` comes back as `build/NAME.on-COMPUTER`. A failure elsewhere is run once more here; both outputs are shown. Exit 75: nothing could run it.
- `fleet list` shows every computer. `fleet off linuxbox` and `fleet on linuxbox` take one out and put it back. The computers are the list `HOSTS` in `tools/fleet.py`, one line each (another folder or number of places on this network: `~/.fleet/hosts.json`); tests that can't run somewhere are in `CANT` below it. No file may exist only on another computer.
- `fleet report [HOURS]` says how busy each computer was and what tests waited for. A systemd user timer (`fleet log --install`) writes `~/.fleet/log.csv`.
- A test that failed elsewhere is run once more here, or while "all" holds this computer on another one where it hasn't run.
- A run ends what it leaves behind on its computer, and the service ends a `qemu-system` of ours whose run is gone (one that names a job folder; no other machine is touched) and writes a news line. A test should still stop its machines in `finally`.
- `VM_WHO=job fleet build WORKTREE`: a full build of the committed state on a free computer; the image comes back as `build/calicos-REV.raw`. A build that prints nothing for 4 minutes is ended, with a picture.
- Rather than a shell script of tests in a row, queue a job: `fleet add NAME WORKTREE --tests short [--prio side]` (build, tests side by side, summary). It runs without your session. A test that fails is run once more. `fleet queue`, `fleet cancel N`, `fleet status`, `fleet news`.
- The HP can change between CalicOS and Arch by itself (`tools/hpswitch.py` how, `fleetq.py` when; off until told). `fleet hp auto|off`, `fleet hp stay calicos|arch [HOURS]`, `fleet hp` and `fleet status` say what it does and why. With `auto`, to Arch when tests have waited 10 minutes, more than the others finish in 10, and no CalicOS job needs the HP; back for such a job, or after 15 minutes without tests; 30 minutes on each side at least. Never while `onbox` holds the HP. While it is in Arch the fleet holds that lock: `onbox templeos` waits, and that brings the HP back. A failed change stops it until `fleet hp auto` (see `fleet news`).
- `fleet standing WORKTREE IMAGE` keeps random tests going in free places; they are ended when other work waits.
- The queue needs the service (`fleet serve --install` writes the unit). A finished job's source copy goes; logs stay, and the images of failed jobs.
- A finished branch: `gate WORKTREE --tests short` (or `full`, or names: `smoke,kern_vm`). It merges main into the branch, builds once, runs the tests side by side and ends with READY or NOT READY. It never touches main.
- Logic tests without virtual machines: `python3 -B -m unittest tools.tests.test_fleet tools.tests.test_fleetq`.

Notes from Steve's planning chat are in docs/progress/NOTES.md. The overseeing Claude Code session checks them with tools/notes.sh when it starts and after each step. It does not keep a timer running for this (Steve, 30 December 2026). Other agents leave them alone.
