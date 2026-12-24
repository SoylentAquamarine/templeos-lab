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
