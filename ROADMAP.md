# Roadmap

What Steve has asked for, in the order we plan to build it. Updated 25 December 2026.

An item is ticked only when it works and is tested. Each one gets a design first, and a review after.

## Rules for every part

- The code is heavily commented: what it does, why, and what can go wrong.
- It comes with a help page inside TempleOS (`Guide;` or the Help icon in Settings) and a guide in this project. A part without them isn't finished.

## Done

- [x] Classic desktop
- [x] Sound: Sound Blaster 16 and AC97
- [x] Network: Intel card, automatic addresses, name lookups, ping
- [x] Connections (TCP), outgoing only, and safe display of text from outside
- [x] Settings folder with icons
- [x] Help pages for Settings, network, sound and drivers

## Next, in this order

1. [ ] **Firewall**, with its own icon in Settings. Replaces the temporary fence. A second one on the laptop. See [network/FIREWALL.md](network/FIREWALL.md).
2. [ ] **Senior Claude review** of all network code. Nothing goes on the internet before this.
3. [ ] **Clock from the network (NTP).** Small, and a good first use of the network. Encryption also needs the right time.
4. [ ] **Walls between programs (memory protection).** See below. Decide the design before the browser, because the browser needs it most.
5. [ ] **Encryption (TLS).** Port a small, proven library. We don't invent our own.
6. [ ] **Web browser**, simple: text, links, pictures.
7. [ ] **Email.** Needs encryption, because it uses passwords.

## Hardware, alongside

- [ ] **USB**: keyboard, mouse, memory sticks. Modern computers have little else.
- [ ] **Storage**: NVMe raw I/O verified in a VM. Recover the isolated IDE test boot, then integrate and test FAT32 storage and disk tools. NVMe boot and AHCI are deferred. See [current checkpoint](docs/NVME_HANDOFF.md).
- [ ] Intel HD Audio
- [ ] More network cards: virtio, AMD PCnet, VMware, Realtek
- [ ] Load a driver only when its hardware is present
- [ ] Try it on a real computer
- [ ] Chipset and power (ACPI): proper switch-off and power settings. On hold until we use real hardware

## Running programs written in C

Steve wants TempleOS to be able to use more existing software. HolyC is its own language, so C programs need a real C compiler.

- [ ] **A C compiler.** First choice: chibicc. Small, readable, C11, and its MIT licence allows this. It only writes assembly text, for Linux. So it also needs an assembler step, a memory limit (it never gives memory back) and TempleOS's way of calling functions
- [ ] **A basic C library**: files, text, memory, maths. Without it hardly any C program compiles
- [ ] Try one small program, then choose bigger ones. Large Linux programs such as GParted stay out of reach: they need far more than a compiler. For disks, extend TempleOS's own partition tool instead
- [ ] Keep [THIRD-PARTY.md](THIRD-PARTY.md) up to date: every borrowed piece, its licence, and what it asks

## Tools and help

- [ ] Reach our help pages from F1. That page is Terry's file, so an installer would have to add a link to it
- [ ] A short guide for each part, for people who use it rather than program it
- [ ] Look at which everyday tools are missing. TempleOS already has an editor, file manager, assembler, disassembler, debugger, drawing tool, file compression and CD image maker
- [ ] CD burning. TempleOS makes CD images but doesn't burn discs, as far as we know. Low priority
- [ ] A Settings icon on the classic desktop. That file belongs to the ChatGPT branch
- [ ] An installer that puts all our parts on the hard disk

## Walls between programs

Today every program can read and change everything. One bad program can stop the machine, and a break-in means losing all of it. Terry chose that on purpose: one person, no network, nothing in the way.

A network changes that. But walls everywhere would mean replacing the kernel, and no existing program would run. Choices to look at in the design:

1. **Leave the old world alone and put a wall around risky programs only.** The browser and email run in a closed box that can ask for a few things and reach nothing else. Old programs run as before.
2. **Wall in every program.** The strongest and by far the most work. It would no longer be TempleOS.
3. **Keep relying on the virtual machine** as the only wall.

The first looks like the best fit. It isn't decided.

Steve said on 25 December 2026 that this has to be done once there is networking. So the design must be settled before the browser and email are built.

## Memory leaks and stability

- [ ] A test that runs each part for hours and checks that memory use doesn't grow
- [ ] Our parts use fixed memory where strangers can reach them. Keep it that way
- [ ] Run Terry's own programs again after every large change

## Main OS goal

The long-term goal is to install TempleOS on a laptop and use it as the owner's primary operating system. Design new graphics, sound, networking, storage, USB, and application work with that deployment target in mind. Prioritize boot reliability, usable keyboard and pointer input, supported laptop hardware, recoverability, and everyday tools. Keep the classic HolyC environment available while the desktop grows. Claude Code and Codex inside standalone TempleOS are later application goals that depend on networking, TLS, authentication, and a suitable runtime.

## Integrity checks

Work toward a file integrity checker as system update and driver changes provide an opening. Store expected hashes in a versioned manifest, identify the hash algorithm and file version, and report mismatches without silently replacing files. Start with project build artifacts and generated boot or driver files, then extend to installed system files. Keep the manifest itself reviewable and version controlled.
