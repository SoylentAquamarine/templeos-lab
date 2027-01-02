# The update manager

Asked for by Steve, 30 December 2026. Roadmap item 9b. A design to think about and change. What is built today is listed below; the rest isn't.

## What Steve wants

- To know exactly what an update is: files, pieces of the system, drivers?
- An update that goes wrong is undone by itself, with a watchdog timer
- Now: a button on the HP and the MacBook that updates from the build machine (the ThinkStation)
- Later: updates from GitHub, for everyone

## What an update is

**A numbered version of the whole system, sent as only the files that changed.**

Each version has a list, the **manifest**: every file, its size and its checksum (SHA-256). The computer compares the list with what it has and fetches only what is different. So the small download comes by itself, and nobody has to say which files changed.

The files are grouped in **parts**:

| Part | What | Changes |
|---|---|---|
| **System** | Kernel, compiler, drivers, network, desktop, help, start-up files (`C:/System`, the kernel files) | **Always all together, one version** |
| Loader | `EFI/BOOT/BOOTX64.EFI` | Seldom, and only by itself, because a bad one stops the computer from starting |
| Each program, each game | Its own folder | One at a time, any time |

**Why the system is one part, drivers included:** a new kernel with old system files crashed the HP on 30 December (the [Memory page](progress/MAIN.md)). The parts call each other directly and are compiled together at start-up, so a mix of versions can break anything. Because only changed files travel, one part doesn't mean a big download: fixing one driver sends one driver.

**Never touched by an update:** `C:/etc`, `C:/Users`, `C:/Home`, the logs (`C:/Logs`, later `C:/System/Logs`), and what programs store.

## How it is put in place

Nothing in the running system is changed. The new one is made beside it.

1. **Fetch** the manifest and check its signature. Then fetch the changed files into `C:/Update`
2. **Build** a complete new system folder there: the fetched files, and copies of the ones that stay. All of `src/` is about 13 MB, so this is cheap
3. **Check every file** against the manifest. One wrong: stop, nothing has happened
4. **Copy the settings** (`C:/etc`) to one side, because a new version may write them differently
5. **Restart** into the new system, as a try
6. **Keep or go back.** See below

The old system stays on the disk until the next update. "Go back to the version before" is a button too.

## Going back by itself

| What goes wrong | What brings it back |
|---|---|
| The power goes while files are being fetched or copied | Nothing to undo: the running system wasn't touched |
| The new system doesn't start, or hangs | The try is marked on the disk **before** it starts. The next start sees a try that never reported in, and takes the old one |
| It hangs and nobody is there | The **watchdog timer** in the chipset restarts the computer after 5 minutes. Then the line above |
| It starts, but something is broken | It must report in: desktop up, disk can be written, network up if it was up before, no crash for 2 minutes. If not, it restarts into the old one |
| It works, but you don't like it | The go back button |
| Both are broken | D, the rescue copy, or the USB stick |

**What we have already:**

- [x] The loader's try-once: with `TRYNEW` on the disk it starts `KernelNew.BIN.C` one time, with the watchdog running, and the usual kernel after that. **The kernel only**
- [x] The watchdog, on the HP's AMD chipset. The MacBook and other computers have a different one, or none that we can use yet. There a hang needs the power button once, and then the old system starts
- [x] SHA-256 and checking Ed25519 signatures, in Calico C, in our SSH server
- [x] A script that copies one file and checks it (`tools/calicos-put.sh`), and one that updates the HP from a stick (`tools/hp/HpUpd.HC`)

**What is missing:** the same for the system folder, not only the kernel. Kernel and folder must switch together, or we get the mix that crashed the HP. The swap is a few renames, and the power can go between any two. So each step is written down first, and the start-up finishes it or undoes it. That is the piece to design with the most care, and to test by pulling the plug at every step, in QEMU, automatically.

## Where updates come from

| Source | When | Notes |
|---|---|---|
| **The ThinkStation**, on the home network | First | A small web server with the manifest and the files. Plain HTTP is good enough, because the signature protects the files, not the connection |
| **A USB stick** | Next | The same files. Works for anyone, without a network |
| **GitHub** | After TLS (16) | GitHub only answers over HTTPS, which CalicOS can't do yet. Until then people fetch it on another computer and use a stick |

GitHub Pages holds up to 1 GB, with about 100 GB of downloads a month ([its limits](https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits)). A few versions of 13 MB fit easily. If it gets too much, GitHub's Releases hold the files.

All three have the same files and are checked in the same way.

**Two tracks:** *development*, every build that passed its tests, for the HP and the MacBook; and *release*, for everyone else, only when Steve says so.

## Only real updates

Whoever can send an update owns the computer. So:

- [ ] The manifest is signed. CalicOS has the public keys built in, and refuses anything else, whichever way it came
- [ ] **Two keys.** The development key is on the ThinkStation, so builds go out by themselves. The release key is Steve's, on an encrypted stick ([key backup](ENCRYPTION.md#backing-up-the-keys)), never on the ThinkStation, in the repository or in a chat
- [ ] A computer on the release track doesn't accept the development key
- [ ] A spare key is built in as well, for when the first is lost or stolen
- [ ] An older version isn't accepted as an update, so nobody can bring back a hole we closed. The go back button uses only the copy that is already on the disk
- [ ] The manifest has a date. If nothing new was seen for a long time, the window says so, because someone may be holding updates back
- [x] Nothing larger than the manifest says is fetched, so a false server can't fill the disk
- [ ] Checked against the known [attacks on update systems](https://theupdateframework.io/security/)
- [ ] The updater fetches as text and data. Nothing in an update runs before it is checked
- [ ] The TPM hears of the new version before the restart ([encryption](ENCRYPTION.md#things-to-watch))

## The window: Control Panel > Updates

- [ ] The version now, the version before, when it was last looked for
- [ ] **Look for updates**, what is new in plain words, the size, **Update and restart**
- [x] Go back to the version before
- [ ] Where from: ThinkStation, stick, GitHub. Which track
- [ ] **A setting for updating by itself** (Steve, 30 December 2026), which only an administrator can change:
  - **Off: only when I click.** This is what a new CalicOS starts with
  - Look for updates and tell me, but don't install
  - Install by itself, at a time you choose, such as 3 at night. Not while someone is working or a program has unsaved work. It goes back by itself like any other update, and an update that went back isn't tried again
- [ ] Off means off: CalicOS doesn't even look. Nothing goes out to the network
- [ ] After the restart it says what happened: updated, or went back and why. The same goes into the log and the [hardware report](drivers/COVERAGE.md#the-hardware-report)

## See what you are getting

Steve, 30 December 2026: the window tells the person which file is new and what it does, and shows its source right there. Few systems can do this. CalicOS can, because nearly everything in it is source code already.

> **CalicOS 0.4.2** is ready. You have 0.4.1. 6 files, 48 KB.
>
> | File | What it is | What changed |
> |---|---|---|
> | `Drivers/HDA.HC` | Sound on nearly every PC | Switches to headphones when you plug them in |
> | `Desktop/Classic.HC` | The desktop | The clock no longer jumps |
>
> **Update and restart** · Later · Skip this version

- [ ] Click a file: **what it is**, **what changed** and why, and its **source**. The changed lines are marked, old beside new
- [ ] All of it can be read before anything is installed. The files are fetched and checked first, and are only text until then
- [ ] The kernel and the compiler travel ready-made, because nothing runs without them. The window shows the source they were made from. Building them again from that source and getting the same file would prove it; whether that works is [not checked yet](BUILD.md)
- [ ] The history: every version this computer has had, with the same view

**Where the words come from:** *What it is* is one line at the top of each file, which most files need to get. *What changed* is written when the change is made, in plain words, for the person and not for the programmer. `make_update.py` refuses a build when one of the two is missing.

**Since 30 December 2026** the *what it is* lines are in `tools/update_notes.json`, all 854 of them, instead of at the top of each file: no source file had to change for it. A new file needs a line there; `tools/tests/test_update_notes.py` fails when one is missing. Pass it with `--notes`. *What changed* still has to be written for each update.

**One click takes the whole version, not one system file.** You can look at each file by itself, but the system files are made to work with each other, and a mix is what crashed the HP. Programs and games can be updated one by one. Someone who wants only one change of the system can still copy that file by hand; the version then says "changed by hand", and the next update puts it back or asks.

## Making a development update on Linux

Use Python 3 with cryptography and mtools. Supply a separate development Ed25519 seed
(32 raw bytes outside any checkout) and its trusted public key (32 raw bytes).
The version and ISO date are explicit. The output directory must be new.

```sh
python3 tools/make_update.py make build/calicos-REV.raw build/v1 \
  --version 0.4.1 --date 2026-12-30 --key "$DEV_SEED" --allow-missing-notes
python3 tools/make_update.py verify build/v1 --public-key "$DEV_PUBLIC"
```

For the next version add `--previous build/v1/manifest.json` to both commands.
Keep the adjacent raw Ed25519 `manifest.sig`. It signs the exact sorted JSON bytes,
including the final newline. The manifest records every managed file in the new
version. Only entries marked `send` appear under `files/`. The signed `removed`
map names deletions. With the previous signed manifest, verification also checks
the base digest, increasing version, deletions and which files should travel.
Standalone verification checks the signed inventory and shipped bytes only.

System covers C's System tree, kernel and startup files. Programs, Games and Tools use
one part per top-level folder or standalone file. Only use finished, clean builds.
Older updaters reject the entire list if it includes a Tools path. First ship a
signed full update containing the new updater without Tools files. Boot that
version before applying the next signed full update with Tools included.
Keep the intermediate version available for machines that missed it.

Use `--loader` on make for a separate loader series, with its own previous manifest.
The C and EFI loader copies must agree.

Put `// What it is: ...` and `// What changed: ...` in the first two lines
of the source, or supply `--notes notes.json` with overrides keyed by exact image
path, e.g. `{"Kernel.BIN.C":{"what":"Kernel","change":"Starts faster"}}`.
Descriptions are required for all files. Change notes are required for new,
changed and removed files. Use only `change` for removals. Omit
`--allow-missing-notes` to enforce these checks.

## Order

1. [ ] (the tool is done, 30 December 2026; the *what it is* lines too; left: the version in the system and on the About page, and the *what changed* lines) `tools/make_update.py`: from a finished build, the manifest and the files, signed with the development key. The version number is in the system, and the About page shows it
2. [ ] The safe swap of kernel and system folder together, with going back. Works in QEMU with UEFI (30 December 2026). Left: cutting the power at every step of a whole update, BIOS start-up, and the files in the root of C (`StartOS.HC`, `Once.HC`, `Home*.HC`), which both systems still share. If one of those is new, the updater refuses and says to install from a stick
3. [ ] (works in QEMU, 30 December 2026: `tools/update_server.py` on the ThinkStation, Control Panel > Updates; not on the HP or the MacBook yet, which need the new loader once) Fetching from the ThinkStation, and a plain **Update** button. **Now the HP and the MacBook update with one click**
4. [ ] The whole window: every file with what it is, what changed and its source; the go back button; the history
5. [ ] From a USB stick
6. [ ] Programs and games one at a time
7. [ ] The release key and the release track
8. [ ] GitHub, after TLS

Until step 3 works, Claude Code updates both computers as it does now.

## For Steve

- ~~Should the HP and the MacBook update by themselves?~~ Decided 30 December 2026: a setting in the Control Panel, off to begin with
- How many old versions to keep? Suggested: one, and the rescue copy on D
