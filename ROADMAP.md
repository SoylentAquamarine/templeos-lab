# Roadmap

What Steve has asked for, in the order we plan to build it. Updated 25 December 2026.

An item is ticked only when it works and is tested. Each one gets a design first, and a review after.

## Rules for every part

- The code is heavily commented: what it does, why, and what can go wrong.
- It comes with a help page inside TempleOS (F1) and a guide in this project. A part without them isn't finished.
- Network, sound and Settings were built before the help rule. They still need their help pages.

## Done

- [x] Classic desktop
- [x] Sound: Sound Blaster 16 and AC97
- [x] Network: Intel card, automatic addresses, name lookups, ping
- [x] Settings folder with icons

## Next, in this order

1. [ ] **Connections (TCP).** Everything on the internet needs them.
2. [ ] **Firewall**, with its own icon in Settings. Replaces the temporary fence. A second one on the laptop. See [network/FIREWALL.md](network/FIREWALL.md).
3. [ ] **Senior Claude review** of all network code. Nothing goes on the internet before this.
4. [ ] **Clock from the network (NTP).** Small, and a good first use of the network. Encryption also needs the right time.
5. [ ] **Walls between programs (memory protection).** See below. Decide the design before the browser, because the browser needs it most.
6. [ ] **Encryption (TLS).** Port a small, proven library. We don't invent our own.
7. [ ] **Web browser**, simple: text, links, pictures.
8. [ ] **Email.** Needs encryption, because it uses passwords.

## Hardware, alongside

- [ ] **USB**: keyboard, mouse, memory sticks. Modern computers have little else.
- [ ] **Storage**: AHCI (SATA) first, then NVMe. TempleOS only knows older IDE disks and CD drives.
- [ ] Intel HD Audio
- [ ] More network cards: virtio, AMD PCnet, VMware, Realtek
- [ ] Load a driver only when its hardware is present
- [ ] Try it on a real computer
- [ ] Chipset and power (ACPI): proper switch-off and power settings. On hold until we use real hardware

## Tools and help

- [ ] **Help.** TempleOS already has a help system: F1, a searchable index, and documents with links. Ours should appear in it. The `#help_index` lines in our files already put our functions there.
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
