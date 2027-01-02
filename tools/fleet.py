#!/usr/bin/env python3
"""fleet.py: spread CalicOS's tests over several computers, so that none stands idle. See AGENTS.md.

    fleet run [--mem MB] [--here] [--prio core|side] WORKTREE IMAGE TEST [ARGS...]
    fleet list                  every computer: places, who runs and waits, load, free memory
    fleet off NAME | on NAME    take a computer out (waiting tests move elsewhere) or put it back
    fleet log [--install]       one line per computer into ~/.fleet/log.csv (--install: a timer, once a minute)
    fleet report [HOURS]        how busy each computer was and what tests waited for
    fleet build WORKTREE        a full build of the committed state on whichever computer is free
    fleet add | queue | cancel | status | news | standing | serve      the queue and its service (fleetq.py)
    fleet hp [auto | off | stay calicos|arch [HOURS]]     when the HP changes between CalicOS and Arch

"run" waits for a place on any computer, runs TEST there with IMAGE as its first argument, and gives back its
output and exit code. IMAGE and TEST are relative to WORKTREE. What a failed test left in build/NAME on another
computer comes back as build/NAME.on-COMPUTER.
The unit tests (tools/tests/units.py) start no virtual machine: "run" starts them here at once, without a place.
Exit 75: no computer could run it. No server: each "run" looks for itself. Every computer keeps its own
vmslot sheet, so the people on it see who runs. VM_WHO and VM_LIMIT work as with vmslot.
"""
import base64
import contextlib
import csv
import fcntl
import hashlib
import json
import os
import re
import shlex
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time
from collections import namedtuple
from pathlib import Path

# The computers. Adding one is one line, removing one too ("fleet off NAME" takes one out for a while).
# The one without an ssh name is this one and comes first. Nothing may exist only on another computer.
#   name, ssh name, our folder there (relative: in the home folder), places, nice, seconds before a computer
#   that didn't answer is tried again
# A new computer needs: an ssh name without a password, and from pacman qemu-full edk2-ovmf python python-pillow
# python-cryptography python-numpy mtools dosfstools exfatprogs e2fsprogs rsync zstd openssh xorriso
# cap: MB a test may use there, held by systemd-run. Without it a test that wants too much makes Linux end programs,
# and in WSL that takes everything down, Steve's window too: five times on 1 and 2 January 2027
# flip (not used yet, off everywhere): a computer that may be changed between CalicOS, where the worker server gives it
# jobs, and Arch, where it is one of these. The service would keep its state ("calicos" or "arch") with the queue.
# ram: on this computer a test's working folder is made there (a tmpfs), so that its disks aren't written to the SSD.
# ramkeep: MB of memory that must stay free beside the test (0: 3000). ramonly: a test that doesn't fit in memory that
# way isn't run there at all, rather than written to that computer's disk
Host = namedtuple("Host", "name ssh root places nice retry flip cap ram ramkeep ramonly",
                  defaults=(None, "calicos", 2, 0, 60, False, 0, "", 0, False))
HOSTS = [
    Host("thinkstation", places=6, ram="/dev/shm/calicos-fleet"),
    Host("linuxbox", "linuxbox", places=3),
    Host("asus", "asus", "calicos", places=1, nice=15, retry=25, cap=2900,
         ram="/dev/shm/calicos", ramkeep=4096, ramonly=True),    # Steve's own laptop: comes and goes. 3.7 GB
]

# What a test needs besides qemu and mtools: test file -> groups of tools, one of each group. A computer that lacks
# one isn't given the test
NEEDS = {"smoke.py": [("xorriso", "genisoimage"), ("mke2fs",), ("e2fsck",), ("sfdisk",), ("mkfs.fat",)],
         "ssh_client_vm.py": [("sshd",), ("ssh-keygen",)], "ssh_server_vm.py": [("ssh",), ("ssh-keygen",)],
         "clock_vm.py": [("gcc",)], "storage_vm.py": [("mkfs.fat",), ("sfdisk",)],
         "disk_error_vm.py": [("mkfs.fat",), ("sfdisk",)], "cut_cache_vm.py": [("mkfs.fat",), ("sfdisk",)],
         "efi_slot.py": [("mkfs.fat",), ("sfdisk",)],
         **{f"efi_m{n}.py": [("clang",), ("lld-link",)] for n in (4, 5, 6)}}
EVERY_TEST = [("qemu-system-x86_64",), ("mcopy",)]
TOOLS = sorted({t for groups in [EVERY_TEST, *NEEDS.values()] for g in groups for t in g} | {"tmux"})
# A run that says a tool isn't there: "missing: xorriso", "sh: line 1: xorriso: command not found", Python's own
LACKS = re.compile(rb"^missing: ([\w.-]+)|(?:^|: )([\w.-]+): command not found|"
                   rb"No such file or directory: '([\w.-]+)'", re.M)


def needs(test, args=()):
    name, args = Path(test).name, list(args)
    more = []
    if name == "ssh_client_vm.py":       # only these parts compare the screen with tmux
        parts = args[args.index("--only") + 1].split(",") if "--only" in args[:-1] else None
        if parts is None or {"screen", "term", "end"} & set(parts):
            more = [("tmux",)]
    return EVERY_TEST + NEEDS.get(name, []) + more


def weight(test, args=()):
    """Places a test takes: 2 for one whose machine has four processors."""
    name = Path(test).name
    if name == "video_vm.py" and {"wc", "start", "clock"} & set(args):
        return 2
    if name == "log_vm.py" and ("memory" in args or not args):
        return 2
    return 1


def memory(test, args=()):
    """MB a test takes, if nobody said: 1200 is enough for most, but some have a machine with much memory that
    CalicOS fills. A computer with less is not given the test."""
    if Path(test).name == "log_vm.py":
        if not args or {"places_8g", "places_bios8g"} & set(args):
            return 8800
        if "places_4g" in args:
            return 4700
    if Path(test).name == "mem_vm.py":          # it fills the memory that it gives the machine
        return 4700 if args and "holes-16" not in args else 16500
    if Path(test).name == "hw_test_vm.py":
        return 2500
    return 1200


def missing_tools():
    path = f"{os.environ.get('PATH', '/usr/bin:/bin')}:{Path.home()}/bin:/usr/sbin:/sbin"
    return [t for t in TOOLS if not shutil.which(t, path=path)]


def lacking(output):
    for m in LACKS.finditer(output):
        name = next(g for g in m.groups() if g).decode()
        if name in TOOLS:
            return name


# Tests that can't run somewhere: (computer, test file, argument or None) -> why
CANT = {
    ("asus", "smoke.py", None): "no xorriso there",
    # Found 1 Jan 2027: there QEMU ends at once and the test says "No such file". Very likely its QEMU has no
    # USB redirection (usb-redir); the ASUS was closed, so that is not confirmed
    ("asus", "storage_vm.py", "flush"): "its QEMU can't run the fault stick (usb-redir)",
    ("asus", "storage_vm.py", "flush2"): "its QEMU can't run the fault stick (usb-redir)",
    ("asus", "usb_watch_vm.py", None): "its QEMU can't run the fault stick (usb-redir)",
    ("asus", "away.py", "full.py"): "no Python clang there",       # SQLite's full tests translate the original first
}

HOME = Path(os.environ.get("FLEET_HOME") or Path.home() / ".fleet")
SHEET = Path(os.environ.get("VMSLOT_DIR") or Path.home() / ".vmslots")
SELF = Path(__file__).resolve()
NOROOM, NOHOST = 77, 75           # a job's "this computer is short"; "nobody could run it"
POLL = float(os.environ.get("FLEET_POLL", 3))
SHORT = re.compile(rb"No space left on device|Cannot allocate memory|^MemoryError", re.M)


def say(text):
    print(f"fleet: {text}", file=sys.stderr, flush=True)


def hosts():
    """HOSTS, changed by ~/.fleet/hosts.json: {"name": {"root": ..., "places": ...}}, for instance another folder."""
    f = os.environ.get("FLEET_HOSTS")      # for the tests
    if f:
        return [Host(**h) for h in json.loads(Path(f).read_text())]
    try:
        more = json.loads((HOME / "hosts.json").read_text())
    except FileNotFoundError:
        return HOSTS
    known = [h._replace(**more.pop(h.name, {})) for h in HOSTS]
    return known + [Host(name, **h) for name, h in more.items()]


def is_off(host):
    return (HOME / "off" / host.name).exists()


def cant_table():
    f = os.environ.get("FLEET_CANT")
    if not f:
        return CANT
    return {(h, t, a): why for h, t, a, why in json.loads(Path(f).read_text())}


def cant(host, test, args):
    for (h, t, a), why in cant_table().items():
        if h == host.name and t == Path(test).name and (a is None or a in args):
            return why


# ---- on the computer that runs the test ----------------------------------------------------

def sheet_entries(sheet):
    """The living entries of a vmslot sheet."""
    out = []
    for f in sheet.glob("sheet/[0-9]*"):
        try:
            who, state, since, start, cmd = f.read_text().rstrip("\n").split("|", 4)
            stat = Path(f"/proc/{f.name}/stat").read_text().rsplit(") ", 1)[1].split()
            if stat[19] == start and stat[0] != "Z":
                out.append({"who": who, "state": state, "since": int(since), "cmd": cmd})
        except (OSError, ValueError, IndexError):
            continue
    return sorted(out, key=lambda e: e["since"])


def meminfo(key):
    for line in open("/proc/meminfo"):
        if line.startswith(key + ":"):
            return int(line.split()[1]) // 1024
    return 0


def pressure(what):
    try:
        return float(re.search(r"avg60=([\d.]+)", Path(f"/proc/pressure/{what}").read_text()).group(1))
    except (OSError, AttributeError):
        return None


def disks(mounts="/proc/mounts", sys="/sys/dev/block"):
    """Written bytes and busy time of each disk that is mounted here, by the first folder it is mounted on."""
    out, seen = {}, set()
    with contextlib.suppress(OSError):
        for line in sorted(Path(mounts).read_text().splitlines(), key=lambda x: len(x.split()[1])):
            dev, mount = line.split()[:2]
            if not dev.startswith("/dev/") or dev.startswith("/dev/loop") or mount.startswith("/boot"):
                continue
            with contextlib.suppress(OSError, IndexError):
                n = os.stat(mount).st_dev
                if n not in seen:
                    seen.add(n)
                    f = Path(f"{sys}/{os.major(n)}:{os.minor(n)}/stat").read_text().split()
                    out[mount] = [int(f[6]) * 512, int(f[9])]
    return out


def write_rates(rows):
    """Rows of disks.csv -> {(computer, disk): (GB written per hour, part of the time it was busy)}."""
    by = {}
    for r in rows:
        by.setdefault((r["computer"], r["disk"]), []).append((num(r["time"]), num(r["written"]), num(r["busy_ms"])))
    out = {}
    for key, seen in by.items():
        seen.sort()
        secs = written = busy = 0
        for (t0, w0, b0), (t1, w1, b1) in zip(seen, seen[1:]):
            if w1 >= w0 and b1 >= b0 and t1 > t0:       # not across a restart
                secs, written, busy = secs + t1 - t0, written + w1 - w0, busy + b1 - b0
        if secs:
            out[key] = (written / secs * 3600 / 1e9, min(1.0, busy / 1000 / secs))
    return out


def disk_log(since):
    try:
        with open(HOME / "disks.csv", newline="") as f:
            return [r for r in csv.DictReader(f) if num(r["time"]) >= since]
    except OSError:
        return []


def prune(folder, days=None, gb=None):
    """What failed tests left is kept for a few days (FLEET_KEEPDAYS) and up to some GB of really used bytes
    (FLEET_KEEPGB); the newest stays whatever it takes. -> (MB kept, lines about what was removed in the last day)."""
    days = float(os.environ.get("FLEET_KEEPDAYS", 3)) if days is None else days
    limit = int(float(os.environ.get("FLEET_KEEPGB", 10) if gb is None else gb) * 1024)
    note = folder.parent / f"{folder.name}.removed.log"
    total = 0
    try:
        entries = sorted((d for d in folder.iterdir()), key=lambda d: -d.lstat().st_mtime)
    except OSError:
        entries = []
    for i, d in enumerate(entries):
        with contextlib.suppress(OSError):
            mb = used_mb(d)
            old = time.time() - d.lstat().st_mtime > days * 86400
            if old or (i and total + mb > limit):
                shutil.rmtree(d) if d.is_dir() and not d.is_symlink() else d.unlink()
                with open(note, "a") as f:
                    f.write(f"{int(time.time())} {d.name} ({mb} MB, {'too old' if old else 'over the limit'})\n")
            else:
                total += mb
    removed = []
    with contextlib.suppress(OSError, ValueError):
        removed = [x.split(" ", 1)[1] for x in note.read_text().splitlines() if time.time() - int(x.split()[0]) < 86400]
    return total, removed


def with_kept(st, folders):
    """A computer's status with what is kept there of failed tests."""
    for f in folders:
        mb, removed = prune(f)
        st["kept_mb"] = st.get("kept_mb", 0) + mb
        st["removed"] = st.get("removed", []) + removed
    return st


def status(root, sheet):
    d = root
    while not d.exists():
        d = d.parent
    try:
        places = int((sheet / "places").read_text())
    except (OSError, ValueError):
        places = 2
    return {"places": places, "entries": sheet_entries(sheet), "load": os.getloadavg()[0], "cores": os.cpu_count(),
            "mem": meminfo("MemAvailable"), "memtotal": meminfo("MemTotal"), "disk": shutil.disk_usage(d).free >> 20,
            "cpu_psi": pressure("cpu"), "mem_psi": pressure("memory"), "io_psi": pressure("io"), "now": time.time(),
            "missing": missing_tools(), "disks": disks()}


@contextlib.contextmanager
def locked(path, mode=fcntl.LOCK_EX):
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    with open(path, "a") as f:
        fcntl.flock(f, mode)
        yield f


def remote_prepare(root, key, name, places):
    """Folders, the sheet's places if never set, old images cleared away. Prints whether the image is there."""
    for d in ("img", "w", "j", "tmp"):
        (root / d).mkdir(parents=True, exist_ok=True)
    SHEET.mkdir(parents=True, exist_ok=True)
    if not (SHEET / "places").exists():
        (SHEET / "places").write_text(f"{places}\n")
    for d in (root / "w").iterdir():     # trees of worktrees that weren't tested for days
        if d.is_dir() and time.time() - d.stat().st_ctime > 3 * 86400:
            shutil.rmtree(d, ignore_errors=True)
    mine = root / "img" / key
    old = sorted((d for d in (root / "img").iterdir() if d.is_dir() and d != mine), key=lambda d: -d.stat().st_mtime)
    for d in old[3:]:
        with contextlib.suppress(OSError), locked(str(d) + ".lock", fcntl.LOCK_EX | fcntl.LOCK_NB):  # Not in use
            shutil.rmtree(d)
            os.unlink(str(d) + ".lock")
    if (mine / name).is_file():
        os.utime(mine)
    print(json.dumps({"there": (mine / name).is_file(), "disk": shutil.disk_usage(root).free >> 20}))


def remote_putimg(root, key, name):
    d = root / "img" / key
    d.mkdir(parents=True, exist_ok=True)
    tmp = d / f"{name}.tmp.{os.getpid()}"
    try:
        r = subprocess.run(["zstd", "-d", "-q", "-f", "--sparse", "-o", str(tmp)]).returncode
        if r == 0:
            tmp.rename(d / name)
        return r
    finally:
        tmp.unlink(missing_ok=True)


def fetch_max():
    """Bytes of what a failed test left that are brought back (really used ones: holes are free)."""
    return int(os.environ.get("FLEET_FETCH_MAX", 2048)) << 20


def within(files, limit):
    """files: (used, size, path). -> (those brought back, smallest first, those that stay where they are)."""
    take, stay, total = [], [], 0
    for used, size, path in sorted(files):
        if total + used <= limit:
            total += used
            take.append(path)
        else:
            stay.append(path)
    return take, stay


def sizes_below(top):
    """(bytes used, size, path relative to top) of every file and link in top; top itself may be a file."""
    out = []
    for f in [top] if top.is_file() else (Path(d) / n for d, dirs, names in os.walk(top)
                                          for n in names + [x for x in dirs if os.path.islink(os.path.join(d, x))]):
        with contextlib.suppress(OSError):
            st = f.lstat()
            out.append((st.st_blocks * 512, st.st_size, "." if f == top else str(f.relative_to(top))))
    return out


def sparse_copy(src, dst):
    """The folder or file src as dst, its holes still holes. -> the paths that were over the limit and not copied."""
    take, stay = within(sizes_below(src), fetch_max())
    cp = ["cp", "-d", "--sparse=always", "--preserve=mode,timestamps"]
    if src.is_file():
        if take:
            subprocess.run([*cp, str(src), str(dst)], check=True)
        return stay
    dst.mkdir(parents=True, exist_ok=True)
    for i in range(0, len(take), 200):
        subprocess.run([*cp, "--parents", "--remove-destination", "-t", str(dst.resolve()), "--", *take[i:i + 200]],
                       cwd=src, check=True)
    return stay


DISKS = (".raw", ".qcow2", ".img", ".vdi", ".part")


def used_mb(top):
    return sum(u for u, _, _ in sizes_below(top)) >> 20 if top.is_dir() else 0


def sizes_read():
    try:
        return json.loads((HOME / "sizes.json").read_text())
    except (OSError, ValueError):
        return {}


def size_of(key):
    """MB a test's working folder is expected to take: what it took before, and a quarter more."""
    known = sizes_read()
    mb = known.get(key, known.get(key.split()[0]))
    return int(os.environ.get("FLEET_RAMFIRST", 1000)) if mb is None else int(mb * 1.25) + 100


def size_note(key, mb):
    with locked(HOME / "sizes.lock"):
        known = sizes_read()
        for k in (key, key.split()[0]):
            known[k] = max(mb, int(known.get(k, 0) * 0.7))
        tmp = HOME / "sizes.json.tmp"
        tmp.write_text(json.dumps(known))
        tmp.replace(HOME / "sizes.json")


def shadow_tree(source, dest):
    """The worktree as a test sees it from another folder: tools/ copied (tests find the tree from their own place),
    an empty build/, and everything else a link to the original."""
    dest.mkdir(parents=True)
    for e in source.iterdir():
        if e.name == "tools":
            shutil.copytree(e, dest / e.name, symlinks=True, ignore=shutil.ignore_patterns("__pycache__"))
        elif e.name not in ("build", "__pycache__"):
            (dest / e.name).symlink_to(e)
    (dest / "build").mkdir()


def work_folder(w, mem):
    """Inside the place: where this test works. In memory if there is room for it beside what others have reserved,
    else on the large disk (FLEET_HOME)."""
    ram, token = Path(w["ram"]), w["token"]
    need = w["need"]
    folder = None if w.get("ramonly") else Path(w["dir"])
    try:
        (ram / "reserved").mkdir(parents=True, exist_ok=True)
        with locked(ram / ".lock"):
            outstanding = 0
            for f in (ram / "reserved").iterdir():
                try:
                    r = json.loads(f.read_text())
                    os.kill(r["pid"], 0)
                    outstanding += max(0, r["mb"] - used_mb(Path(r["dir"])))
                except ProcessLookupError:               # it was killed: nobody else clears it away
                    shutil.rmtree(r["dir"], ignore_errors=True)
                    f.unlink(missing_ok=True)
                except (OSError, ValueError, KeyError):
                    pass
            keep = int(os.environ.get("FLEET_RAMKEEP", w.get("ramkeep") or 3000))
            if (need <= int(os.environ.get("FLEET_RAMMAX", 4000))
                    and meminfo("MemAvailable") - outstanding - mem - need >= keep
                    and (shutil.disk_usage(ram).free >> 20) - outstanding - need >= 500):
                folder = ram / "jobs" / token
                (ram / "reserved" / token).write_text(json.dumps({"pid": w["pid"], "mb": need, "dir": str(folder)}))
    except OSError:
        pass
    if folder is None:
        return None
    Path(w["dir"] + ".where").write_text(str(folder))
    shadow_tree(Path(w["source"]), folder)
    return folder


def work_end(w, code, ended, peak=0):
    """After a test: its small results into the caller's tree, everything of a failed one to the large disk, and the
    working folder away."""
    where = Path(w["dir"] + ".where")
    try:
        folder = Path(where.read_text())
    except OSError:
        return
    for p in of_folder(folder):                  # a machine it left behind
        with contextlib.suppress(OSError):
            os.kill(p, signal.SIGKILL)
    build, ram = folder / "build", Path(w["ram"])
    remote = w.get("remote")                     # its caller is elsewhere: nothing is noted or kept here
    if build.is_dir() and not ended:
        peak = max(peak, used_mb(folder))
        if code and not remote and folder.is_relative_to(ram) and shutil.disk_usage(ram).free >> 20 < 200:
            peak = 99999                         # it filled the memory: on the disk from now on
        if remote:
            with contextlib.suppress(OSError):
                print(f"\n@@fleet:{w['token']} peak {peak}", file=sys.stderr, flush=True)
        else:
            size_note(w["key"], peak)
        dest = Path(w["source"]) / "build"
        dest.mkdir(exist_ok=True)
        take, _ = within([f for f in sizes_below(build)
                          if Path(f[2]).suffix not in DISKS and f[1] < 50 << 20], fetch_max())
        if take:
            for i in range(0, len(take), 200):
                subprocess.run(["cp", "-d", "--sparse=always", "--parents", "--remove-destination", "-t",
                                str(dest.resolve()), "--", *take[i:i + 200]], cwd=build)
            if not remote:
                say(f"what it wrote in build/ is in {dest} (without disks)")
        if code and not remote and any(build.iterdir()):
            failed = HOME / "failed" / f"{time.strftime('%m%d-%H%M%S')}-{Path(w['key'].split()[0]).stem}-{w['token']}"
            failed.parent.mkdir(parents=True, exist_ok=True)
            if subprocess.run(["cp", "-a", "--sparse=always", str(build), str(failed)]).returncode == 0:
                say(f"what it left, disks too, is in {failed}")
            else:
                say(f"what it left couldn't be copied to {failed}: it stays in {folder}")
                return
    shutil.rmtree(folder, ignore_errors=True)
    where.unlink(missing_ok=True)
    (ram / "reserved" / w["token"]).unlink(missing_ok=True)
    if remote:                                   # nothing of ours stays in memory there
        with contextlib.suppress(OSError):
            for d in (ram / "jobs", ram / "reserved"):
                d.rmdir()
            (ram / ".lock").unlink()
            ram.rmdir()


def copy_tree(source, dest):
    """A job's own tree: hard links, without build/ and .git of a folder."""
    def skip(folder, names):
        top = Path(folder) == source
        return [n for n in names if n == "__pycache__" or (top and n == "build") or (top and n == ".git" and (source / n).is_dir())]

    def link(a, b):
        try:
            os.link(a, b)
        except OSError:
            shutil.copy2(a, b)
    shutil.copytree(source, dest, symlinks=True, ignore=skip, copy_function=link)
    (dest / "build").mkdir(exist_ok=True)
    os.utime(dest)                       # the copy keeps the source's times, and old folders are cleared away


def job(spec):
    """Runs one test under vmslot here. Ends it when our input ends (the caller is gone or wants to move it)."""
    mark = f"@@fleet:{spec['token']}"
    if spec.get("tree"):                 # a tree of its own: from another computer, or a second one of the same test
        mine = Path(spec["dir"])
        mine.parent.mkdir(parents=True, exist_ok=True)
        for d in mine.parent.iterdir():  # what died long ago
            if time.time() - d.stat().st_mtime > 6 * 3600:
                shutil.rmtree(d, ignore_errors=True)
        with locked(spec["tree"].rstrip("/") + ".lock" if spec.get("shared") else mine.parent / ".copy.lock", fcntl.LOCK_SH):
            copy_tree(Path(spec["tree"]), mine)
    folder = Path(spec["dir"])
    work = None
    if spec.get("ram"):                  # the folder is made inside the place: see work_folder
        remote = bool(spec.get("shared"))            # then the tree copy in dir is what the test's folder shadows
        work = {"ram": spec["ram"], "source": spec["dir"] if remote else spec["source"], "dir": spec["dir"],
                "token": spec["token"], "key": spec["key"], "need": spec.get("need") or size_of(spec["key"]), "pid": os.getpid(), "remote": remote,
                "ramkeep": spec.get("ramkeep"), "ramonly": spec.get("ramonly")}
        if not remote:
            folder.parent.mkdir(parents=True, exist_ok=True)
            folder = Path(spec["source"])
    env = dict(os.environ, VM_WHO=spec["who"], VM_PRIO=spec["prio"], PYTHONUNBUFFERED="1")
    env.pop("VMSLOT_HELD", None)
    env.pop("FLEET_WORK", None)
    env["FLEET_RUN"] = spec["token"]              # everything the run starts carries it
    if work:
        env["FLEET_WORK"] = json.dumps(work)
    env["VM_SHOW"] = shlex.join(spec["argv"])
    env["VM_PLACES"] = str(spec.get("places", 1))
    if spec.get("limit"):
        env["VM_LIMIT"] = spec["limit"]
    if spec.get("sheet"):
        env["VMSLOT_DIR"] = spec["sheet"]
    if spec.get("tmp"):
        env["TMPDIR"] = spec["tmp"]
        env["PATH"] = f"{env.get('PATH', '/usr/bin:/bin')}:{Path.home()}/bin"
    start = time.time()
    image_lock = None
    if spec.get("imagelock"):
        image_lock = open(spec["imagelock"], "a")
        fcntl.flock(image_lock, fcntl.LOCK_SH)
    if spec.get("build"):
        env.update(REV=spec["build"], OUT=str(folder / "build"))
        env["VM_SHOW"] = f"fleet build {spec['build']}"
        argv = ["bash", str(SELF.parent / "vmslot.sh"), "build", sys.executable, str(SELF), "_build", spec["token"]]
    else:
        argv = [sys.executable, str(SELF), "_exec", spec["token"], str(spec["mem"]), *spec["argv"]]
        argv = ["bash", str(SELF.parent / "vmslot.sh"), "run", *argv]
    if spec.get("cap"):
        argv = ["systemd-run", "--scope", "--quiet", "--collect", "-p", f"MemoryMax={spec['cap']}M", "-p", "MemorySwapMax=512M",
                *argv]
    if spec["nice"]:
        argv = ["nice", "-n", str(spec["nice"]), *argv]
    p = subprocess.Popen(argv, cwd=folder, env=env, stdin=subprocess.DEVNULL)
    ended = []

    def watch():
        while os.read(0, 4096):
            pass
        ended.append(True)
        p.terminate()
    threading.Thread(target=watch, daemon=True).start()
    peak, over, starved = [0], threading.Event(), []

    def gone(*_):                        # the connection or the session closed: end the test and clear up
        ended.append(True)
        p.terminate()
    for sig in (signal.SIGHUP, signal.SIGTERM):
        signal.signal(sig, gone)

    def measure():                       # a test deletes its disks before it ends: the most it had is what counts
        while not over.wait(float(os.environ.get("FLEET_MEASURE", 3))):
            with contextlib.suppress(OSError):
                peak[0] = max(peak[0], used_mb(Path(Path(work["dir"] + ".where").read_text())))
            if work["ramonly"] and not starved and meminfo("MemAvailable") < int(os.environ.get("FLEET_RAMFLOOR", 600)):
                starved.append(meminfo("MemAvailable"))
                p.terminate()
    if work:
        threading.Thread(target=measure, daemon=True).start()
    r = p.wait()
    over.set()
    left = kill_left(spec["token"])
    if left:
        say(f"ended what the run left behind here: {', '.join(left)}")
    r = 128 - r if r < 0 else r
    if spec.get("build"):                    # nothing of it may stay and hold the build turn
        for left in of_folder(folder):
            with contextlib.suppress(OSError):
                os.kill(left, signal.SIGKILL)
        held = build_turn_held(Path(env.get("VMSLOT_DIR") or SHEET))
        if held:
            with contextlib.suppress(OSError):
                print("fleet: the build turn here is still held by " + "; ".join(held), file=sys.stderr, flush=True)
    results = []
    if work:
        try:
            work_end(work, r, bool(ended), peak[0])
        except (OSError, subprocess.SubprocessError) as e:
            say(f"clearing up after the test failed: {e}")
    if starved:
        with contextlib.suppress(OSError):
            print(f"\n{mark} short memory got short ({starved[0]} MB free): the test was ended", file=sys.stderr, flush=True)
    with contextlib.suppress(OSError):
        results = [] if work and not work["remote"] else [e.name for e in (folder / "build").iterdir()
                   if e.name != "fleet" and not e.name.startswith("work-") and e.stat().st_mtime >= start - 1]
    if ended and spec.get("tree"):       # nobody will fetch anything
        shutil.rmtree(folder, ignore_errors=True)
    with contextlib.suppress(OSError):
        print(f"\n{mark} exit {r} {json.dumps(results)}", file=sys.stderr, flush=True)
    return 0


def execute(token, mem, argv):
    """Inside the place: is there room? Then the test."""
    mark = f"@@fleet:{token}"
    print(f"{mark} placed", file=sys.stderr, flush=True)    # we have a place: no moving to another computer now
    for _ in range(int(os.environ.get("FLEET_MEMWAIT", 30))):
        if meminfo("MemAvailable") >= int(mem):
            break
        time.sleep(2)
    free = shutil.disk_usage(".").free >> 20
    if meminfo("MemAvailable") < int(mem) or free < int(os.environ.get("FLEET_MINDISK", 800)):
        print(f"{mark} short {meminfo('MemAvailable')} MB of memory, {free} MB of disk free", file=sys.stderr, flush=True)
        sys.exit(NOROOM)
    print(f"{mark} started", file=sys.stderr, flush=True)
    os.environ.pop("VM_SHOW", None)
    w = os.environ.pop("FLEET_WORK", None)
    if w:
        w = json.loads(w)
        folder = work_folder(w, int(mem))
        if folder is None:
            print(f"{mark} short no room in memory, and nothing is written to the disk here", file=sys.stderr, flush=True)
            sys.exit(NOROOM)
        if w["remote"]:                      # temporary files, QEMU's too, stay off its disk
            (folder / "tmp").mkdir()
            os.environ["TMPDIR"] = str(folder / "tmp")
        os.chdir(folder)
    os.execvp(argv[0], argv)


def descendants(pid):
    kids = {}
    for f in Path("/proc").glob("[0-9]*/stat"):
        with contextlib.suppress(OSError, ValueError, IndexError):
            kids.setdefault(int(f.read_text().rsplit(") ", 1)[1].split()[1]), []).append(int(f.parent.name))
    out = [pid]
    for p in out:
        out += kids.get(p, [])
    return out[1:]


def screendump(monitor, picture):
    """A picture of a QEMU's screen through its monitor socket, if it has one."""
    with contextlib.suppress(OSError), socket.socket(socket.AF_UNIX) as s:
        s.settimeout(10)
        s.connect(str(monitor))
        s.send(f"screendump {picture}\n".encode())
        time.sleep(1.5)


def of_folder(folder):
    """Processes of a build in this folder: those that work in it or name it."""
    mine, out = {os.getpid(), os.getppid()}, []
    for d in Path("/proc").glob("[0-9]*"):
        with contextlib.suppress(OSError):
            if int(d.name) not in mine and (f"{folder}/".encode() in (d / "cmdline").read_bytes()
                                            or f"{os.readlink(d / 'cwd')}/".startswith(f"{folder}/")):
                out.append(int(d.name))
    return out


def end_build(out, pid):
    """The whole build: its group, everything below it, and what left both (its QEMU runs on by itself)."""
    below = descendants(pid)
    with contextlib.suppress(OSError):
        os.killpg(pid, signal.SIGKILL)
    for p in [*below, pid, *of_folder(out.parent)]:
        with contextlib.suppress(OSError):
            os.kill(p, signal.SIGKILL)


def kill_left(token):
    """Ends what a run left behind: every process that inherited the run's mark. A test that dies without ending its
    machine leaves it running, in no folder and on no sheet. -> names of those ended."""
    mark, ended = f"FLEET_RUN={token}".encode(), []
    for d in Path("/proc").glob("[0-9]*"):
        with contextlib.suppress(OSError):
            if int(d.name) != os.getpid() and mark in (d / "environ").read_bytes().split(b"\0"):
                name = (d / "cmdline").read_bytes().split(b"\0")[0].decode(errors="replace")
                os.kill(int(d.name), signal.SIGKILL)
                ended.append(os.path.basename(name))
    return ended


def live_runs():
    """The tokens of the runs that are looked after here: those with a living "_job" process."""
    out = set()
    for d in Path("/proc").glob("[0-9]*"):
        with contextlib.suppress(OSError, ValueError, KeyError):
            argv = (d / "cmdline").read_bytes().split(b"\0")
            if b"_job" in argv[:5]:
                out.add(json.loads(base64.b64decode(argv[argv.index(b"_job") + 1]))["token"])
    return out


def reap(places):
    """Machines of ours whose run is gone: a qemu-system whose command line names a job folder below one of places.
    No other machine is touched. -> [(pid, token)] of those ended."""
    pattern = re.compile("(?:%s)/(\\d+-\\d+)/" % "|".join(re.escape(str(p).rstrip("/")) for p in places))
    found = []
    for d in Path("/proc").glob("[0-9]*"):
        with contextlib.suppress(OSError):
            argv = (d / "cmdline").read_bytes().split(b"\0")
            if os.path.basename(argv[0]).startswith(b"qemu-system"):
                m = pattern.search(b" ".join(argv).decode(errors="replace"))
                if m:
                    found.append((int(d.name), m.group(1)))
    live, ended = live_runs(), []                # looked up after: a run that just started is there by now
    for pid, token in found:
        if token not in live:
            with contextlib.suppress(OSError):
                os.kill(pid, signal.SIGKILL)
                ended.append((pid, token))
    return ended


def our_places(root, ram=""):
    """Where job folders of ours are on a computer. root: its folder for jobs from elsewhere."""
    return [root / "j", HOME / "work", "build/fleet"] + ([f"{ram}/jobs"] if ram else [])


def build_turn_held(sheet):
    """After a build: who still holds the build turn although nobody is signed up as building. [] if free or taken by
    the next one."""
    for _ in range(20):
        try:
            with locked(sheet / "build.lock", fcntl.LOCK_EX | fcntl.LOCK_NB):
                return []
        except BlockingIOError:
            if any(e["state"] in ("building", "all") or e["cmd"].startswith(("build", "all"))
                   for e in sheet_entries(sheet)):
                return []
        time.sleep(0.5)
    holders = []
    for d in Path("/proc").glob("[0-9]*"):
        with contextlib.suppress(OSError):
            if any(os.readlink(f) == str(sheet / "build.lock") for f in (d / "fd").iterdir()):
                holders.append(f"{d.name} {(d / 'cmdline').read_bytes()[:80].decode(errors='replace')}")
    return holders


def build_watched(token):
    """Inside the build turn: tools/build.sh. One that prints nothing new for 4 minutes is stuck: picture, end it."""
    mark = f"@@fleet:{token}"
    out = Path(os.environ["OUT"])
    print(f"{mark} started", file=sys.stderr, flush=True)
    os.environ.pop("VM_SHOW", None)
    p = subprocess.Popen(["nice", "tools/build.sh"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         start_new_session=True)
    last = [b"", time.time()]

    def read():
        for line in iter(p.stdout.readline, b""):
            if line != last[0]:
                last[:] = line, time.time()
            with contextlib.suppress(OSError):
                sys.stdout.buffer.write(line)
                sys.stdout.flush()

    def stop(*_):
        end_build(out, p.pid)
        os._exit(143)
    signal.signal(signal.SIGTERM, stop)
    t = threading.Thread(target=read, daemon=True)
    t.start()
    limit = float(os.environ.get("FLEET_STUCK", 240))
    while p.poll() is None:
        time.sleep(0.2)
        if time.time() - last[1] >= limit:
            for work in sorted(out.glob("work-*"), key=lambda d: -d.stat().st_mtime)[:1]:
                screendump(work / "mon.sock", out / "stuck.ppm")
            end_build(out, p.pid)
            line = last[0].decode(errors="replace").strip()
            print(f"{mark} stuck {line}", file=sys.stderr, flush=True)
            sys.exit(9)
    t.join(10)
    sys.exit(p.returncode if p.returncode >= 0 else 128 - p.returncode)


def remote_putsrc(root, ident):
    """A source tree as a tar on our input, into a folder for one build."""
    d = root / "b" / ident
    for old in (root / "b").glob("*"):
        if time.time() - old.stat().st_mtime > 6 * 3600:
            shutil.rmtree(old, ignore_errors=True)
    d.mkdir(parents=True)
    (root / "tmp").mkdir(exist_ok=True)
    return subprocess.run(["tar", "-x", "-C", str(d)]).returncode


def remote_forget(root, tree, image):
    """The copies of a job that is finished."""
    for d in (root / "w" / tree, root / "img" / image):
        if d.parent.name in ("w", "img") and d.name not in ("", ".", ".."):
            with contextlib.suppress(OSError), locked(str(d) + ".lock", fcntl.LOCK_EX | fcntl.LOCK_NB):
                shutil.rmtree(d, ignore_errors=True)
                os.unlink(str(d) + ".lock")


# ---- the caller ----------------------------------------------------------------------------

class Gone(Exception):
    """The computer didn't answer."""


class Short(Exception):
    """The computer answers but has no room."""


class Link:
    """How we talk to one computer."""

    def __init__(self, host):
        self.host = host
        self.code = [SELF.read_bytes(), (SELF.parent / "vmslot.sh").read_bytes()]
        self.version = hashlib.sha256(b"".join(self.code)).hexdigest()[:12]
        self.bin = f"{host.root}/bin/{self.version}"

    def ssh(self):
        return [os.environ.get("FLEET_SSH", "ssh"), "-o", "BatchMode=yes", "-o", "ConnectTimeout=6",
                "-o", "ServerAliveInterval=10", "-o", "ServerAliveCountMax=3"]

    def command(self, *a):
        """The argv that runs our own file there with arguments a."""
        if not self.host.ssh:
            return [sys.executable, str(SELF), *a]
        line = " ".join(shlex.quote(x) for x in ("python3", "-B", f"{self.bin}/fleet.py", *a))
        return [*self.ssh(), self.host.ssh, line]

    def run(self, cmd, timeout=30, data=None):
        try:
            return subprocess.run(cmd, input=data, capture_output=True, timeout=timeout,
                                  stdin=subprocess.DEVNULL if data is None else None)
        except subprocess.TimeoutExpired:
            raise Gone(f"{self.host.name} didn't answer in {timeout} s")

    def install(self):
        files = f"mkdir -p {shlex.quote(self.bin)} && cd {shlex.quote(self.bin)}"
        for name, data in zip(("vmslot.sh", "fleet.py"), self.code[::-1]):
            r = self.run([*self.ssh(), self.host.ssh, f"{files} && cat > {name}.$$ && mv {name}.$$ {name}"], data=data)
            if r.returncode:
                raise Gone(f"can't install on {self.host.name}: {r.stderr.decode(errors='replace').strip()}")

    def call(self, *a, timeout=30):
        """Our own file there: its output, installing it first if this version isn't there yet."""
        r = self.run(self.command(*a), timeout)
        if self.host.ssh and r.returncode == 2 and b"fleet.py" in r.stderr:
            self.install()
            r = self.run(self.command(*a), timeout)
        if r.returncode:
            raise Gone(f"{self.host.name}: exit {r.returncode} {r.stderr.decode(errors='replace').strip()[-300:]}")
        return r.stdout

    def status(self, fresh=POLL):
        """Its status, from the cache if new enough. Gone if it didn't answer (and is left alone a while)."""
        if not self.host.ssh:
            return with_kept(status(Path.home(), SHEET), [HOME / "kept", HOME / "failed"])
        cache = HOME / "status" / f"{self.host.name}.json"
        with locked(str(cache) + ".lock"):
            try:
                old = json.loads(cache.read_text())
            except (OSError, ValueError):
                old = None
            if old:
                age = time.time() - old["at"]
                if "gone" in old and age < self.host.retry:
                    raise Gone(old["gone"])
                if "gone" not in old and age < fresh:
                    return old
            try:
                at = time.time()
                new = json.loads(self.call("_status", self.host.root, timeout=20))
                new["at"] = at
            except (Gone, ValueError) as e:
                cache.write_text(json.dumps({"at": time.time(), "gone": str(e)}))
                raise Gone(str(e))
            cache.write_text(json.dumps(new))
            return new

    def lost(self, why):
        if self.host.ssh:
            cache = HOME / "status" / f"{self.host.name}.json"
            cache.parent.mkdir(parents=True, exist_ok=True)
            cache.write_text(json.dumps({"at": time.time(), "gone": why}))

    def forget(self):
        """The cached status is out of date (a "gone" one stays)."""
        f = HOME / "status" / f"{self.host.name}.json"
        with contextlib.suppress(OSError, ValueError):
            if "gone" not in json.loads(f.read_text()):
                f.unlink()


def claims():
    """The living "fleet run"s of this computer."""
    out = []
    for f in (HOME / "jobs").glob("*.json"):
        try:
            c = json.loads(f.read_text())
            os.kill(c["pid"], 0)
        except ProcessLookupError:
            f.unlink(missing_ok=True)
            continue
        except (OSError, ValueError, KeyError):
            continue
        out.append(c)
    return out


def held_by_all(st):
    """"all" holds the computer, or has the next turn for it: nobody else gets a place."""
    building = any(e["state"] == "building" for e in st["entries"])
    return any(e["state"] == "all" or (e["state"] == "waiting" and e["cmd"].startswith("all") and not building)
               for e in st["entries"])


def places_used(st, host, others, places, prio="core"):
    """Places taken or spoken for: the sheet's entries, and our own not yet on it."""
    if held_by_all(st):
        return places
    used = 0
    for e in st["entries"]:
        # who waits for a place counts, except side work when we are core work: we go before it
        if e["state"].startswith("place-") or (e["state"] == "waiting" and e["cmd"].startswith("run")
                                                and not (prio == "core" and e["cmd"].startswith("run side"))):
            used += 2 if "+" in e["state"] or " x2" in e["cmd"].split(":")[0] else 1
    at = st.get("at", st["now"])
    for c in others:
        if c["host"] == host.name and (c["state"] == "copying" or (c["state"] == "queued" and c["signed"] > at - 2)):
            used += c.get("weight", 1)
    return used


def could_run(c, h, st):
    """Could the run c (a claim) go to the computer h, whose status is st, if it had a free place there?"""
    if h.name in c.get("bad", []) or (st.get("memtotal") or 0) < c.get("mem", 0):
        return False
    if any(set(g) <= set(st.get("missing", [])) for g in c.get("needs", [])):
        return False
    return not h.ramonly or st["mem"] >= c.get("mem", 0) + c.get("need", 0) + h.ramkeep


def rank(c):
    return (c["prio"] != "core", c["t0"], c["pid"])


def overloaded(st):
    """More to do than its processors can: no random tests there now. They would slow builds down, and make tests
    that measure time fail by chance (2 January 2027)."""
    return (st.get("load") or 0) > float(os.environ.get("FLEET_LOADMAX", 1.5)) * (st.get("cores") or 1)


def choose(links, me, states):
    """links: the computers this job may use, here first. states: name -> status of those reached.
    -> (host name, free now) or (None, False). A free place: here if free, else the one with the most.
    None free: the shortest queue. Older and more urgent jobs of ours go first."""
    others = [c for c in claims() if c["pid"] != me["pid"]]
    best, queue = None, None
    for i, link in enumerate(links):
        h = link.host
        st = states.get(h.name)
        if st is None or (st.get("memtotal") or 0) < me["mem"]:
            continue
        if any(set(group) <= set(st.get("missing", [])) for group in me.get("needs", [])):
            continue
        if h.ramonly and st["mem"] < me["mem"] + me.get("need", 0) + h.ramkeep:
            continue                                 # it would have to be written to that computer's disk
        places = min(h.places, st["places"])
        if places < 1:
            continue
        used = places_used(st, h, others, places, me["prio"])
        ahead = sum(c.get("weight", 1) for c in others if rank(c) < rank(me) and h.name not in c["bad"] and c["mem"] <= st["mem"] and
                    (c["state"] == "choosing" or (c["state"] == "queued" and c["host"] != h.name)))
        free = places - used - ahead
        late = me.get("who") == "standing" and overloaded(st)
        if st["mem"] < me["mem"] or late:
            free = 0
        if free >= min(me.get("weight", 1), places):
            key = (h.ssh is not None, -free / places, i)
            if best is None or key < best[0]:
                best = (key, h.name)
        key = (late, (max(0, used - places) + 1) / places, h.ssh is not None, i)
        if queue is None or key < queue[0]:
            queue = (key, h.name)
    if best:
        return best[1], True
    return (queue[1], False) if queue else (None, False)


class Run:
    def __init__(self, worktree, image, test, args, mem=None, here=False, prio=None):
        self.tree = Path(worktree).resolve()
        self.image = self.check_image(self.tree / image)
        inside = str(self.tree) + "/"
        self.test, self.args = test[len(inside):] if test.startswith(inside) else test, list(args)
        mem = mem or memory(self.test, self.args)
        self.extra = {}                       # images among the arguments: index -> path
        for i, a in enumerate(self.args):
            if re.search(r"\.(raw|img|qcow2|vdi)$", a) and (self.tree / a).is_file():
                self.extra[i] = self.check_image(self.tree / a)
        prio = prio or ("side" if os.environ.get("VM_PRIO") == "side" else "core")
        # a test that is given a key stays here: keys don't leave this computer
        self.mem, self.here, self.prio = mem, here or any(a.split("=")[0] == "--key" for a in self.args), prio
        self.who = os.environ.get("VM_WHO") or self.tree.name
        self.me = {"pid": os.getpid(), "prio": prio, "mem": mem, "t0": time.time(), "state": "choosing",
                   "host": None, "bad": [], "why": "--here" if self.here else "", "signed": 0, "who": self.who, "test": " ".join([self.test, *self.args]),
                   "tree": str(self.tree), "needs": needs(self.test, self.args),
                   "weight": weight(self.test, self.args)}
        self.me["need"] = size_of(self.me["test"])
        self.links = [Link(h) for h in hosts()]
        self.proc = None
        self.waited = self.ran = 0.0

    @staticmethod
    def check_image(path):
        path = path.resolve()
        if not path.is_file():
            sys.exit(f"fleet: no image {path}")
        images = str(Path.home() / "images") + "/"
        if re.search(r"stick|boot2|templeos-", str(path)) or str(path).startswith(images):
            sys.exit(f"fleet: this image may hold keys: {path}")
        return path

    def record(self, **k):
        self.me.update(k)
        f = HOME / "jobs" / f"{self.me['pid']}.json"
        f.parent.mkdir(parents=True, exist_ok=True)
        tmp = f.with_suffix(".tmp")
        tmp.write_text(json.dumps(self.me))
        tmp.replace(f)

    def states(self, links):
        out = {}
        for link in links:
            if not is_off(link.host):
                with contextlib.suppress(Gone):
                    out[link.host.name] = link.status()
        return out

    def usable(self, tried):
        out = []
        for link in self.links:
            h = link.host
            if h.name in tried or is_off(h) or (self.here and h.ssh) or (h.ssh and cant(h, self.test, self.args)):
                continue
            out.append(link)
        only = os.environ.get("FLEET_ONLY")          # a standing test: the computer whose place it is to fill
        if only and not tried:
            out = [x for x in out if x.host.name == only] or out
        return out

    def pick(self, again):
        """Wait until there is a computer to sign up on, and claim it. None: none of them answers. again: gives the
        computers this job may use now, as one can be switched on or come back while we wait."""
        while True:
            links = again()
            states = self.states(links)
            lacks = [(n, g) for n, st in states.items() for g in self.me["needs"] if set(g) <= set(st.get("missing", []))]
            if states and len({n for n, _ in lacks}) == len(states):
                say("a tool is missing everywhere: " + ", ".join(f"{g[0]} on {n}" for n, g in lacks))
                return None
            if states and all((st.get("memtotal") or 0) < self.mem or min(st["places"], x.host.places) < 1
                              or (x.host.ramonly and st["memtotal"] < self.mem + self.me["need"] + x.host.ramkeep)
                              for x in links if (st := states.get(x.host.name))):
                say(f"no computer has {self.mem} MB of memory")
                return None
            with locked(HOME / "lock"):
                name, free = choose(links, self.me, states)
                if name:
                    self.record(host=name, state="copying")
                    return next(x for x in links if x.host.name == name)
            if not states:
                return None
            time.sleep(POLL)

    def better(self, link, links):
        """While we queue: another computer with a place free now, or any other if ours was switched off."""
        rest = [x for x in links if x.host.name != link.host.name]
        states = self.states(rest)
        with locked(HOME / "lock"):
            name, free = choose(rest, self.me, states)
        return name if free or (name and is_off(link.host)) else None

    def repeat_on(self, local, tried):
        """Where a test that failed elsewhere is run again: on any computer where it hasn't run (tried) and may run,
        this one being one of them. Not one that "all" holds. If there is none: here, if it hasn't run here."""
        others = self.usable(tried)
        states = self.states(others)
        others = [x for x in others if (s := states.get(x.host.name)) and not held_by_all(s)
                  and min(s["places"], x.host.places) >= 1 and could_run(dict(self.me, bad=[]), x.host, s)]
        return others or [x for x in self.usable(tried) if x is local]

    # ---- copying ---------------------------------------------------------------------------

    def send(self, link):
        """The tree and the images to another computer. -> (its folder, tree there, images there, their locks)"""
        h = link.host
        key = f"{self.tree.name}-{hashlib.sha256(str(self.tree).encode()).hexdigest()[:6]}"
        root = h.root
        if not root.startswith("/"):
            r = link.run([*link.ssh(), h.ssh, "pwd"])
            if r.returncode:
                raise Gone(f"{h.name} didn't answer")
            root = f"{r.stdout.decode().strip()}/{root}"
        paths, locks = [], []
        with locked(HOME / f"copy-{h.name}.lock"):
            for image in [self.image, *self.extra.values()]:
                ikey = f"{image.stem}-{int(image.stat().st_mtime)}"
                st = json.loads(link.call("_prepare", h.root, ikey, image.name, str(h.places)))
                if not st["there"]:
                    need = image.stat().st_blocks * 512 // (1 << 20) + 1500
                    if st["disk"] < need:
                        raise Short(f"{st['disk']} MB of disk free, {need} wanted")
                    self.put_image(link, ikey, image)
                paths.append(f"{root}/img/{ikey}/{image.name}")
                locks.append(f"{root}/img/{ikey}.lock")
            tree = f"{root}/w/{key}"
            r = link.run(["rsync", "-a", "--sparse", "--delete", "--delete-excluded", "--exclude", ".git", "--exclude", "/build",
                          "--exclude", "__pycache__", "--exclude", "Keys.HC", "--exclude", "*.raw",
                          "--exclude", "*.img", "--exclude", "*.qcow2", "--exclude", "*.vdi",
                          "-e", shlex.join(link.ssh()), f"--rsync-path=flock {shlex.quote(tree + '.lock')} rsync",
                          f"{self.tree}/", f"{h.ssh}:{tree}/"], timeout=600)
            if r.returncode:
                raise Gone(f"copying to {h.name} failed: {r.stderr.decode(errors='replace').strip()[-300:]}")
        return root, tree, paths, locks

    def put_image(self, link, ikey, image):
        z = subprocess.Popen(["zstd", "-3", "-T2", "-q", "-c", str(image)], stdout=subprocess.PIPE)
        try:
            r = subprocess.run(link.command("_putimg", link.host.root, ikey, image.name), stdin=z.stdout,
                               capture_output=True, timeout=900)
        except subprocess.TimeoutExpired:
            raise Gone(f"copying the image to {link.host.name} took too long")
        finally:
            z.stdout.close()
            z.kill()
            z.wait()
        if r.returncode:
            raise Gone(f"copying the image to {link.host.name} failed: {r.stderr.decode(errors='replace').strip()[-300:]}")

    # ---- one try on one computer -----------------------------------------------------------

    def attempt(self, link, again):
        """-> ("done", exit code) | ("gone", why) | ("broken", why) | ("short", why) | ("move", None)"""
        h = link.host
        token = f"{os.getpid()}-{int(time.time() * 1000) % 10 ** 9}"
        spec = {"token": token, "who": self.who, "prio": self.prio, "mem": self.mem, "nice": h.nice, "cap": h.cap, "places": self.me["weight"],
                "limit": os.environ.get("VM_LIMIT")}
        args = list(self.args)
        if h.ssh:
            root, tree, paths, locks = self.send(link)
            for i, p in zip(self.extra, paths[1:]):
                args[i] = p
            spec.update(tree=tree, shared=True, dir=f"{root}/j/{token}", tmp=f"{root}/tmp", imagelock=locks[0])
            image = paths[0]
            args = [spec["dir"] + a[len(str(self.tree)):] if a.startswith(f"{self.tree}/") else a for a in args]
            if h.ram and "--again" not in args:
                spec.update(ram=h.ram, ramkeep=h.ramkeep, ramonly=h.ramonly, key=self.me["test"], need=self.me["need"])
        else:
            image, folder = str(self.image), str(self.tree)
            twin = any(c["pid"] != self.me["pid"] and c["host"] == h.name and c["tree"] == str(self.tree)
                       and c["test"].split()[0] == self.test for c in claims())
            if twin:                    # the same test is at work in this tree: it would use the same folders
                folder = str(self.tree / "build" / "fleet" / token)
                spec.update(tree=str(self.tree))
            spec.update(dir=folder, sheet=str(SHEET))
            if h.ram and "--again" not in args:         # --again reads what the last run left in the tree
                spec.pop("tree", None)
                spec.update(ram=h.ram, source=str(self.tree), dir=str(HOME / "work" / token), key=self.me["test"],
                            need=self.me["need"], ramkeep=h.ramkeep)
                args = [str(self.tree / a) if not a.startswith(("/", "-")) and (self.tree / a).is_file() else a
                        for a in args]
        spec["argv"] = ["python3", "-B", self.test, image, *args]
        blob = base64.b64encode(json.dumps(spec).encode()).decode()
        mark = f"@@fleet:{token} ".encode()
        seen = {"placed": False, "started": None, "short": None, "exit": None, "tail": b""}
        self.proc = p = subprocess.Popen(link.command("_job", blob), stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                         stderr=subprocess.PIPE, start_new_session=True)
        signed = time.time()
        self.record(state="queued", signed=signed)

        def pump(pipe, out):
            blank = False
            for line in iter(pipe.readline, b""):
                if line.startswith(mark):
                    what, _, rest = line[len(mark):].rstrip(b"\n").partition(b" ")
                    if what == b"placed":
                        seen["placed"] = True
                    elif what == b"started":
                        seen["started"] = time.time()
                    elif what == b"peak":
                        size_note(self.me["test"], int(rest))
                    elif what == b"short":
                        seen["short"] = rest.decode(errors="replace")
                    elif what == b"exit":
                        code, _, names = rest.partition(b" ")
                        seen["exit"] = (int(code), json.loads(names))
                    blank = False
                    continue
                if out is sys.stderr:               # the exit marker has a line end of its own before it
                    if blank:
                        out.buffer.write(b"\n")
                    blank = line == b"\n"
                    if blank:
                        continue
                seen["tail"] = (seen["tail"] + line)[-20000:]
                out.buffer.write(line)
                out.flush()
        threads = [threading.Thread(target=pump, args=a, daemon=True)
                   for a in ((p.stdout, sys.stdout), (p.stderr, sys.stderr))]
        for t in threads:
            t.start()
        move, looked, running = None, time.time(), False
        while p.poll() is None:
            time.sleep(0.2)
            if seen["started"] and not running:
                running = True
                self.record(state="running", since=seen["started"])
                link.forget()
            if not running and not move and not seen["placed"] and time.time() - looked >= POLL:
                looked = time.time()
                move = self.better(link, again())
                if move and not seen["placed"]:
                    with contextlib.suppress(OSError):
                        p.stdin.close()
        for t in threads:
            t.join(30)
        with contextlib.suppress(OSError):
            p.stdin.close()
        self.proc = None
        link.forget()
        now = time.time()
        self.waited += (seen["started"] or now) - signed
        self.ran += now - (seen["started"] or now)
        if move and not seen["placed"]:
            self.drop(link, spec)
            return "move", None
        if seen["exit"] is None:     # 255: ssh lost it. Anything else: our own file there failed
            if h.ssh and p.returncode == 255:
                return "gone", "the connection ended"
            return "broken", f"the job ended without a result (exit {p.returncode})"
        code, results = seen["exit"]
        if seen["short"]:
            self.drop(link, spec)
            return "short", seen["short"]
        tool = code and lacking(seen["tail"])
        if tool:
            self.drop(link, spec)
            return "lacks", tool
        m = code and SHORT.search(seen["tail"])
        short = m.group().decode() if m else None
        if code == 137 and b"time limit" not in seen["tail"]:
            short = "the test was killed (out of memory?)"
        if not ((code or not h.ssh) and self.fetch_results(link, spec, results)):
            self.drop(link, spec)
        if short:
            return "short", short
        return "done", code

    def fetch_results(self, link, spec, results):
        """build/NAME of a job that had a tree of its own, into the caller's tree. From another computer it is
        build/NAME.on-COMPUTER: what is in build/NAME here is never moved or written over by it.
        -> True if something was too big to bring: the job's folder must then stay."""
        stays = []
        if "tree" not in spec:
            return False
        (self.tree / "build").mkdir(exist_ok=True)
        for name in results:
            if "/" in name or name.startswith("."):
                continue
            src = Path(spec["dir"]) / "build" / name
            if not link.host.ssh:
                dst = self.tree / "build" / name
                stays += [f"{name}/{x}" if x != "." else name for x in sparse_copy(src, dst)]
                continue
            dst = self.tree / "build" / f"{name}.on-{link.host.name}"
            if dst.is_dir():
                shutil.rmtree(dst)                   # ours, from an earlier try
            with contextlib.suppress(Gone):
                found = link.run([*link.ssh(), link.host.ssh,
                                  f"find {shlex.quote(str(src))} -type f -printf '%b %s %y %P\\0'"], timeout=120)
                if found.returncode:
                    continue
                files, huge = [], []
                for rec in found.stdout.split(b"\0")[:-1]:
                    blocks, size, _, path = rec.decode(errors="surrogateescape").split(" ", 3)
                    if Path(path or name).suffix in (".raw", ".qcow2", ".img", ".vdi"):
                        continue                     # disks stay out, as before
                    if int(size) > 4 << 30:          # rsync would read all of it
                        huge.append(path or name)
                    else:
                        files.append((int(blocks) * 512, int(size), path))
                take, stay = within(files, fetch_max())
                stays += [f"{name}/{x}" if x else name for x in huge + stay]
                if not take:
                    continue
                is_dir = take != [""]
                r = link.run(["rsync", "-a", "--sparse", "-e", shlex.join(link.ssh()),
                              *(["--files-from=-", "--from0"] if is_dir else []),
                              f"{link.host.ssh}:{src}" + ("/" if is_dir else ""), f"{dst}" + ("/" if is_dir else "")],
                             timeout=600, data="\0".join(take).encode(errors="surrogateescape") if is_dir else None)
                if r.returncode == 0:
                    say(f"results fetched to {dst}")
        if stays:
            self.kept(link, spec, stays)
        return bool(stays)

    def kept(self, link, spec, stays):
        """Too big to bring: the folder is set aside where it is (a rename, nothing is written)."""
        old, new = spec["dir"], f"{os.path.dirname(os.path.dirname(spec['dir']))}/kept/{spec['token']}"
        where = old
        if link.host.ssh:
            with contextlib.suppress(Gone):
                q = shlex.quote
                if link.run([*link.ssh(), link.host.ssh,
                             f"mkdir -p {q(os.path.dirname(new))} && mv {q(old)} {q(new)} && touch {q(new)}"]).returncode == 0:
                    where = new
        else:
            new = HOME / "kept" / spec["token"]
            new.parent.mkdir(parents=True, exist_ok=True)
            if subprocess.run(["cp", "-a", "--sparse=always", old, str(new)]).returncode == 0:
                os.utime(new)
                shutil.rmtree(old, ignore_errors=True)
                where = new
        say(f"more than {fetch_max() >> 20} MB used: {', '.join(stays[:4])}{' and more' if len(stays) > 4 else ''} "
            f"not brought back; they stay on {link.host.name} in {where}/build")

    def drop(self, link, spec):
        if "tree" not in spec:
            return
        if link.host.ssh:
            with contextlib.suppress(Gone):
                link.run([*link.ssh(), link.host.ssh, f"rm -rf {shlex.quote(spec['dir'])}"])
        else:
            shutil.rmtree(spec["dir"], ignore_errors=True)

    # ---- the whole job ---------------------------------------------------------------------

    def go(self):
        tried, full, results, repeat, decide = set(), set(), [], False, False
        local = next(x for x in self.links if not x.host.ssh)
        for link in self.links:
            why = link.host.ssh and cant(link.host, self.test, self.args)
            if why:
                say(f"{link.host.name} can't run this test: {why}")
        shortages = 0
        while True:
            ran = {n for n, _ in results}
            def candidates():
                if decide:                   # the two runs disagree: this computer says which of them it is
                    return [local] if local.host.name not in tried | full else []
                return self.repeat_on(local, tried | full | ran) if repeat else self.usable(tried | full)
            links = candidates()
            if not links and full and shortages < 10:    # short of room may pass: ask again in a while
                time.sleep(10 * POLL)
                full.clear()
                continue

            def again():
                now = candidates()
                bad = sorted({x.host.name for x in self.links} - {x.host.name for x in now})
                why = "repeat" if repeat else "--here" if self.here else ""
                if bad != self.me["bad"] or why != self.me["why"]:
                    self.record(bad=bad, why=why)
                return now
            self.record(state="choosing", host=None)
            again()
            link = self.pick(again) if links else None
            if link is None:
                gone = sorted(tried | full)
                say("no computer can run this test now" + (f" (tried: {', '.join(gone)})" if gone else ""))
                return self.done(results[-1][1] if results else NOHOST, results)
            name = link.host.name
            try:
                what, value = self.attempt(link, again)
            except Short as e:
                what, value = "short", str(e)
            except (Gone, OSError, ValueError) as e:
                what, value = "gone" if link.host.ssh else "broken", str(e)
            if what == "move":
                continue
            if what == "lacks":                      # not a failure of the test: any other computer, not only here
                tried.add(name)
                say(f"{name} has no {value}: running on another computer")
                continue
            if what == "short":
                full.add(name)
                shortages += 1
                say(f"{name} is short of room ({value}), running again" + ("" if repeat else " on another one"))
                if repeat and shortages >= 3:
                    return self.done(results[-1][1], results)
                continue
            if what in ("gone", "broken"):
                if what == "gone":
                    link.lost(value)
                tried.add(name)
                say(f"{name}: " + ("the computer vanished" if what == "gone" else "the job broke") + f": {value}"
                    ", running again on another one")
                continue
            results.append((name, value))
            if value and not repeat and link.host.ssh and self.repeat_on(local, tried | full | {name}):
                say(f"failed on {name} (exit {value}), once more on another computer: its tools may be the reason")
                repeat = True
                continue
            if (repeat and not decide and not value and local.host.places > 0
                    and local.host.name not in tried | full | {n for n, _ in results}):
                say(f"failed on {results[0][0]} and passed on {name}: once more on {local.host.name}, which decides")
                decide = True
                continue
            return self.done(value, results)

    def done(self, code, results):
        where = results[-1][0] if results else "nowhere"
        if len(results) > 1:
            say("results: " + ", ".join(f"{n} exit {c}" for n, c in results))
        say(f"done: exit {code} on {where}, waited {self.waited:.0f} s, ran {self.ran:.0f} s")
        with locked(HOME / "lock"):
            new = not (HOME / "jobs.csv").exists()
            with open(HOME / "jobs.csv", "a", newline="") as f:
                w = csv.writer(f)
                if new:
                    w.writerow(["time", "who", "test", "computer", "exit", "waited", "ran", "prio"])
                w.writerow([int(time.time()), self.who, self.me["test"], where, code, round(self.waited),
                            round(self.ran), self.prio])
        return code

    def main(self):
        def stop(*_):
            p = self.proc
            if p and p.poll() is None:
                with contextlib.suppress(OSError):
                    p.stdin.close()
                with contextlib.suppress(subprocess.TimeoutExpired):
                    p.wait(40)
            (HOME / "jobs" / f"{os.getpid()}.json").unlink(missing_ok=True)
            os._exit(143)
        for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            signal.signal(s, stop)
        try:
            return self.go()
        finally:
            (HOME / "jobs" / f"{os.getpid()}.json").unlink(missing_ok=True)


# ---- list, log, report ---------------------------------------------------------------------

def gather(fresh=0):
    out = []
    for h in hosts():
        if is_off(h):
            out.append((h, None, "off"))
            continue
        try:
            out.append((h, Link(h).status(fresh), None))
        except Gone as e:
            out.append((h, None, str(e)))
    return out


def counts(st):
    run = [e for e in st["entries"] if e["state"] != "waiting"]
    return run, [e for e in st["entries"] if e["state"] == "waiting"]


def ago(s):
    return f"{int(s) // 60}m{int(s) % 60:02d}s"


def why_waits(entry, host, mine):
    """"repeat" or "--here" for a waiting line of a sheet, from the claim of ours that it is. "" if it is neither."""
    words = entry["cmd"].split(": ", 1)[-1].split()
    if "python3" in words:
        words = words[words.index("python3") + 1:]
        words = words[1:] if words[:1] == ["-B"] else words
    for c in mine:
        want = c["test"].split()
        # on the sheet the image comes after the test's name
        if c["who"] == entry["who"] and c["host"] == host and words[:1] == want[:1] and words[2:] == want[1:]:
            return c.get("why", "")
    return ""


def cmd_list():
    print(f"{'computer':13} {'places':>6} {'run':>4} {'wait':>4} {'load':>6} {'free MB':>8} {'disk MB':>8}")
    lines, mine = [], claims()
    for h, st, why in gather():
        if st is None:
            print(f"{h.name:13} {h.places:>6}  " + ("switched off (fleet on)" if why == "off" else "not connected"))
            continue
        run, wait = counts(st)
        print(f"{h.name:13} {min(h.places, st['places']):>6} {len(run):>4} {len(wait):>4} {st['load']:>6.2f} "
              f"{st['mem']:>8} {st['disk']:>8}")
        for e in run + wait:
            why = why_waits(e, h.name, mine) if e["state"] == "waiting" else ""
            lines.append(f"  {h.name:13} {e['who'][:14]:14} {e['state']:9} {ago(st['now'] - e['since']):>7}  "
                         f"{f'[{why}] ' if why else ''}{e['cmd'][:90]}")
    for c in claims():
        if c["state"] in ("choosing", "copying"):
            lines.append(f"  {'-':13} {c['who'][:14]:14} {c['state']:9} {ago(time.time() - c['t0']):>7}  {c['test'][:90]}")
    if lines:
        print()
        print("\n".join(lines))


def cmd_switch(name, off):
    if name not in [h.name for h in hosts() if h.ssh]:
        sys.exit("fleet: one of " + ", ".join(h.name for h in hosts() if h.ssh))
    f = HOME / "off" / name
    f.parent.mkdir(parents=True, exist_ok=True)
    if off:
        f.touch()
    else:
        f.unlink(missing_ok=True)
        (HOME / "status" / f"{name}.json").unlink(missing_ok=True)


FIELDS = ["time", "computer", "up", "places", "running", "waiting", "cores", "load", "mem_free_mb", "disk_free_mb",
          "cpu_psi", "mem_psi", "io_psi", "fleet_waiting"]


def cmd_log():
    waiting = sum(1 for c in claims() if c["state"] != "running")
    now = int(time.time())
    rows = []
    seen = gather()
    for h, st, why in seen:
        if why == "off":
            continue
        if st is None:
            rows.append([now, h.name, 0, h.places, "", "", "", "", "", "", "", "", "", waiting])
        else:
            run, wait = counts(st)
            rows.append([now, h.name, 1, min(h.places, st["places"]), len(run), len(wait), st["cores"], st["load"],
                         st["mem"], st["disk"], st["cpu_psi"], st["mem_psi"], st["io_psi"], waiting])
    log = HOME / "log.csv"
    with locked(HOME / "lock"):
        new = not (HOME / "disks.csv").exists()
        with open(HOME / "disks.csv", "a", newline="") as f:
            w = csv.writer(f)
            if new:
                w.writerow(["time", "computer", "disk", "written", "busy_ms"])
            for h, st, why in seen:
                for mount, (written, busy) in ((st or {}).get("disks") or {}).items():
                    w.writerow([now, h.name, mount, written, busy])
        new = not log.exists()
        with open(log, "a", newline="") as f:
            w = csv.writer(f)
            if new:
                w.writerow(FIELDS)
            w.writerows(rows)


def install_timer():
    unit = Path.home() / ".config/systemd/user"
    unit.mkdir(parents=True, exist_ok=True)
    fleet = Path.home() / "bin/fleet"
    (unit / "fleet-log.service").write_text(
        f"[Unit]\nDescription=One line per computer of the test fleet\n[Service]\nType=oneshot\n"
        f"ExecStart=/usr/bin/python3 -B {fleet} log\nNice=10\n")
    (unit / "fleet-log.timer").write_text(
        "[Unit]\nDescription=fleet log, once a minute\n[Timer]\nOnBootSec=60\nOnUnitActiveSec=60\nAccuracySec=5\n"
        "[Install]\nWantedBy=timers.target\n")
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
    subprocess.run(["systemctl", "--user", "enable", "--now", "fleet-log.timer"], check=True)


def num(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return 0.0


def report(rows, jobs, hours):
    """The lines of "fleet report" from the log's rows (dicts) and the finished jobs."""
    if not rows:
        return ["nothing logged yet: fleet log --install"]
    times = sorted({r["time"] for r in rows})
    # A test waited at this moment: on some sheet, or a fleet run that had not started yet
    waited = {r["time"] for r in rows if num(r["waiting"]) > 0 or num(r["fleet_waiting"]) > 0}
    out = [f"last {hours:g} h: {len(times)} samples, tests were waiting in {100 * len(waited) / len(times):.0f} % of them"]

    def share(test, of):
        return 100 * sum(1 for r in of if test(r)) / len(of) if of else 0
    for name in dict.fromkeys(r["computer"] for r in rows):
        mine = [r for r in rows if r["computer"] == name]
        up = [r for r in mine if r["up"] == "1"]
        if not up:
            out.append(f"{name}: never connected")
            continue
        n = len(up)
        busy = 100 * sum(min(num(r["running"]), num(r["places"])) for r in up) / max(1, sum(num(r["places"]) for r in up))
        idle = share(lambda r: num(r["running"]) == 0, up)
        out.append(f"{name}: connected {100 * n / len(mine):.0f} % of the time, places in use {busy:.0f} %, "
                   f"nothing running {idle:.0f} % of it, load {sum(num(r['load']) for r in up) / n:.1f} on "
                   f"{int(num(up[-1]['cores']))} cores, least free memory {min(num(r['mem_free_mb']) for r in up):.0f} MB")
        w = [r for r in up if r["time"] in waited]
        if w:
            full = share(lambda r: num(r["running"]) >= num(r["places"]), w)
            cpu = share(lambda r: num(r["load"]) > num(r["cores"]) * 1.2 or num(r["cpu_psi"]) > 40, w)
            mem = share(lambda r: num(r["mem_free_mb"]) < 1200 or num(r["mem_psi"]) > 10, w)
            disk = share(lambda r: num(r["io_psi"]) > 20, w)
            out.append(f"    while tests waited: places all taken {full:.0f} %, processor short {cpu:.0f} %, "
                       f"memory short {mem:.0f} %, disk slow {disk:.0f} %")
    if jobs:
        w, r = sum(num(j["waited"]) for j in jobs), sum(num(j["ran"]) for j in jobs)
        out.append(f"fleet ran {len(jobs)} tests, {sum(j['exit'] != '0' for j in jobs)} failed: "
                   f"{r / 60:.0f} min of testing, {w / 60:.0f} min of waiting for a place")
    return out


def cmd_report(hours):
    since = time.time() - hours * 3600

    def read(name):
        try:
            with open(HOME / name, newline="") as f:
                return [r for r in csv.DictReader(f) if num(r["time"]) >= since]
        except OSError:
            return []
    print("\n".join(report(read("log.csv"), read("jobs.csv"), hours)))
    for (name, mount), (gb, busy) in sorted(write_rates(disk_log(since)).items()):
        print(f"{name} disk {mount}: {gb:.1f} GB written per hour, busy {100 * busy:.0f} % of the time")


def no_machine(worktree, image, test, *args):
    """A test without a virtual machine: nothing to wait for and nothing to copy."""
    start = time.time()
    r = subprocess.run([sys.executable, "-B", test, image, *args], cwd=worktree, stdin=subprocess.DEVNULL).returncode
    say(f"done: exit {r} on here, waited 0 s, ran {time.time() - start:.0f} s")
    return r


def main(argv):
    cmd, rest = (argv[0], argv[1:]) if argv else ("help", [])
    if cmd in ("build", "add", "queue", "cancel", "serve", "status", "news", "standing", "_step", "hp", "_hp"):
        sys.path.insert(0, str(SELF.parent))
        import fleetq
        return fleetq.main(cmd, rest)
    if cmd == "_build":
        build_watched(rest[0])
    if cmd == "_putsrc":
        return remote_putsrc(Path(rest[0]).resolve(), rest[1])
    if cmd == "_sum":
        with open(rest[0], "rb") as f:
            print(hashlib.file_digest(f, "sha256").hexdigest())
        return 0
    if cmd == "_forget":
        remote_forget(Path(rest[0]).resolve(), rest[1], rest[2])
        return 0
    if cmd == "_reap":
        print(json.dumps(reap(our_places(Path(rest[0]).expanduser().resolve(), rest[1] if len(rest) > 1 else ""))))
        return 0
    if cmd == "_job":
        return job(json.loads(base64.b64decode(rest[0])))
    if cmd == "_exec":
        execute(rest[0], rest[1], rest[2:])
    if cmd == "_status":
        root = Path(rest[0]).expanduser()
        print(json.dumps(with_kept(status(root, SHEET), [root / "kept"])))
    elif cmd == "_prepare":
        remote_prepare(Path(rest[0]).resolve(), rest[1], rest[2], int(rest[3]))
    elif cmd == "_putimg":
        return remote_putimg(Path(rest[0]).resolve(), rest[1], rest[2])
    elif cmd == "run":
        opt = {}
        while rest and rest[0].startswith("--"):
            o = rest.pop(0)
            if o == "--here":
                opt["here"] = True
            elif o == "--mem" and rest:
                opt["mem"] = int(rest.pop(0))
            elif o == "--prio" and rest and rest[0] in ("core", "side"):
                opt["prio"] = rest.pop(0)
            else:
                sys.exit(f"fleet: unknown option {o}")
        if len(rest) < 3:
            sys.exit("fleet run [--mem MB] [--here] [--prio core|side] WORKTREE IMAGE TEST [ARGS...]")
        if rest[2].endswith("tools/tests/units.py"):
            return no_machine(*rest)
        return Run(rest[0], rest[1], rest[2], rest[3:], **opt).main()
    elif cmd == "list":
        cmd_list()
    elif cmd in ("off", "on") and len(rest) == 1:
        cmd_switch(rest[0], cmd == "off")
    elif cmd == "log":
        install_timer() if rest == ["--install"] else cmd_log()
    elif cmd == "report":
        cmd_report(float(rest[0]) if rest else 24)
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
