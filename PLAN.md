# TempleOS lab — research roadmap

24 December 2026, ChatGPT handoff proposal. Preserve the existing source-study scope; no fork or redistribution of the ISO is planned.

## Recorded baseline

README, docs/ANALYSIS.md, docs/RUNNING.md and docs/stats.json record 526 HolyC/header files and 121,021 lines, a working TempleOS 5.03 VM, successful unmodified kernel/compiler rebuild and reboot, Fibonacci and file I/O tests, and a reproduced documented 16-bit OR code generation defect. These are prior recorded experiments, not independently rerun here. Source archive commit c26482b is the analysis baseline.

## Ordered work

1. Reproducibility: record VM configuration, snapshot, source revision, exact commands, expected outputs and observed results. Keep networking disabled and experiments in disposable snapshots.
2. Compiler: map optimizer passes 3–9, trace representative expressions from parser to machine code, create a small regression corpus including the documented width defect. Compare disassembly and adjacent-memory sentinel values in the VM; propose a minimal fix only after identifying the responsible pass. Preserve original behavior as a baseline.
3. DolDoc: map document representation, parser, editor and command-line integration; create small examples and a format reference.
4. Graphics: trace bitmap, sprite and drawing primitives; document how the 640x480 display is composed. Build a small demonstrator rather than a new OS.
5. Scheduler and multicore: document startup and cooperative scheduling; compare one- and two-vCPU experiments with bounded workloads in snapshots.
6. Optional later avenues: a host-side HolyC syntax/source browser, call graph and searchable annotated source index; a small portable DolDoc viewer. Evaluate one prototype at a time before creating a separate repository. Keep original source provenance and clearly distinguish analysis from modifications.

## Handoff and acceptance

Each task should state source paths, hypothesis, experiment, expected versus actual results, and limitations. Keep a short dated log; never mark a VM test passed without execution. Review the compiler milestone before starting a new avenue. No new schedules, hardware spending, host changes or public deployment changes are part of this proposal. The cloud reviewer cannot directly access the existing Arch VM; local execution is a separate task.


## Owner-directed modernization tracks (supersedes ordering above)

First establish a pristine 5.03 snapshot and verify rollback. Inventory downloaded third-party programs with origin, version, expected behavior and baseline pass/fail. Rebuild unchanged source and repeat the suite. Make one change per commit/snapshot, rerun baseline tests, record regressions and roll back failures. Keep stock TempleOS as reference; use forks as research, not replacements.

### Side quest 1 — Networking (first)
Compare Shrine (https://github.com/minexew/Shrine) and ZealOS (https://github.com/Zeal-Operating-System/ZealOS). Shrine is a historical TCP/IP lead; ZealOS documents network drivers and a stack. Inventory driver dependencies and licensing, identify the smallest compatible VirtualBox NIC implementation, then test Ethernet, ARP, IPv4, ICMP, UDP and TCP incrementally. Start with an isolated host-only/internal network, no public exposure; TempleOS lacks process isolation. First acceptance: ping a controlled peer, then a TCP echo exchange, with baseline tests passing. Do not assume a fork's code is drop-in compatible.

### Side quest 2 — Graphics
TinkerOS (https://github.com/tinkeros/TinkerOS) documents VBE linear framebuffer, expanded indexed palette and legacy 16-color compatibility. ZealOS documents variable-resolution 32-bit VBE. Compare approaches; first preserve 640x480 and original palette indices while introducing optional expanded colors. Test legacy sprites, DolDoc, games and direct VGA access separately; TinkerOS explicitly warns some direct-VGA apps break.

### Side quest 3 — Audio
Stock TempleOS has PC speaker sound. TinkerOS documents extended sample sound (https://tinkeros.github.io/WbGit/Doc/Charter.html). Inspect implementation and virtual hardware support; compare emulated AC97 or HDA as candidate drivers, not verified ports. First acceptance: play a known PCM tone while preserving legacy sound API and timing.

### Side quest 4 — UI
Study ZealOS's documented 60 FPS and variable-resolution graphics, and TinkerOS's compatibility-oriented interface. Map stock window manager, mouse events and DolDoc. Prototype one change at a time: cursor responsiveness, redraw/flicker, window dragging, then optional theme and font changes. Measure responsiveness and preserve keyboard workflows and existing apps. No wholesale desktop replacement.

Research status: initial upstream documentation reviewed, not source-level port validation or VM testing. Next deliverable per track: upstream revision, relevant files, license, dependencies, minimal patch design and test cases. Networking takes implementation priority; other tracks remain research-only until baseline and networking milestones are reviewed.
