[Current NVMe checkpoint](docs/NVME_HANDOFF.md) | [Changelog](CHANGELOG.md) | [Reset procedure](docs/HANDOFF_PROCESS.md)

# templeos-lab

Reading the TempleOS source code, and running it in VirtualBox.

Website: https://soylentaquamarine.github.io/templeos-lab/

TempleOS is a 64-bit operating system written by Terry A. Davis, including its own language (HolyC), compiler, file system, editor and graphics. He released it into the public domain. This project studies it. It is not a fork, and it does not contain a copy of the source or the disc image.

## What is here

| Path | What it is |
|---|---|
| [docs/ANALYSIS.md](docs/ANALYSIS.md) | How the system fits together, with pointers to the source files |
| [docs/RUNNING.md](docs/RUNNING.md) | How it was installed in VirtualBox, step by step |
| [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md) | Test results for 18 programs written by other people |
| [CONTRIBUTING.md](CONTRIBUTING.md) | How changes are made, tested and undone |
| [docs/stats.json](docs/stats.json) | Line, function and class counts for every source file |
| [tools/analyze.py](tools/analyze.py) | Script that produced the counts |
| [tools/templeos-vm.sh](tools/templeos-vm.sh) | Creates, starts, stops and screenshots the VM on Linux |

## Status

- TempleOS V5.03 boots, installs to a virtual disk and starts from that disk in VirtualBox 7.2.8 on Arch Linux.
- A small HolyC program was compiled, run and disassembled inside it.
- The analysis covers boot, scheduler, memory, compiler entry points, file system and the "God" feature. The later optimizer passes, graphics and DolDoc have been counted but not yet read in detail.

## Quick start (Linux)

```bash
git clone https://github.com/SoylentAquamarine/templeos-lab
cd templeos-lab
bash tools/templeos-vm.sh create   # downloads the ISO, checks it, makes the VM
bash tools/templeos-vm.sh start
```

Then follow [docs/RUNNING.md](docs/RUNNING.md) for the install questions.

## Sources

- TempleOS site: https://templeos.org/
- Source archive studied here: https://github.com/cia-foundation/TempleOS (commit `c26482b`)
