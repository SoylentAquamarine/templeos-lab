#!/usr/bin/env python3
"""gate.py: is a finished branch ready for main? No merging into main, no pushing. See AGENTS.md.

    gate BRANCH-WORKTREE --tests LIST [--prio side] [--reuse] [--no-merge] [--dry-run]

Checks that the tree is clean, merges main into the branch (stops at a conflict and says where), does one full
build, runs the tests side by side through fleet.py, and ends with READY or NOT READY, the commit and the build.
LIST: "short", "full" or names, joined by commas. A name is a file in tools/tests without .py ("smoke" is
tools/qemu/smoke.py); words after a colon are its arguments: "shell_fuzz:--seed 51". shutdown_vm and log_vm
without arguments are split into parts. "units" is every test_*.py at once, without a virtual machine; "short" and
"full" run it. For ssh_client_vm write "+" for the commas of --only. --reuse: don't build again if this commit's
image is there. --no-merge: leave main out.
Each test's output is in WORKTREE/build/gate/. Exit 0: READY, 1: NOT READY, 2: no tests were run.
"""
import argparse
import ast
import concurrent.futures
import os
import re
import shlex
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent

SHORT = "units,smoke,ccfix_vm,kern_vm,shell_vm,ring3_vm,doc_vm,allow_vm,bin_vm"
# What was run for build 9, by hand (the longest first, so that the computers stay busy to the end),
# and what came since. A .py file in tools/tests that is not here, in BY_HAND or in HELPERS is named by gate (unit
# tests, test_*.py, aside), so that none is forgotten
FULL = ["units", "shutdown_vm", "log_vm", "storage_vm", *(f"ssh_client_vm:--only {p}" for p in
        ("run+bad+copy+put", "card+use+large", "left+dead+cable", "screen+term+end")),
        "smoke", "ccfix_vm", "kern_vm", "shell_vm", "ring3_vm", "calls_fuzz_vm", "press_vm", "esc_vm", "doc_vm", "allow_vm", "pick_vm",
        "song_vm", "efi_vm", "efi_slot", "bios_slot", "safe_vm", "bin_vm", "parts_vm", "ring3_core_vm", "ring3_disk_vm", "net_vm",
        "ssh_server_vm", "ring3_sound_vm", "ring3_games_vm", "stream_vm", "music_player_vm", "mod_vm", "games_vm",
        "old_disks_vm", "usb_watch_vm", "slot_vm", "update_cut", *(f"shell_fuzz:--seed {s}" for s in range(51, 57)),
        "shell_fuzz:--constants", "shell_fuzz:--after-errors",
        "usb_plug_vm", "term_vm", "ring3_lines_vm", "dotdot_vm",
        *(f"worker_vm:--only {p}" for p in ("off+kinds+soak+ring3", "asks+asksfree", "log+page+switch+refuse", "debugger+record", "crash")), "video_vm", "disk_error_vm", "clock_vm",
        "dir_cut_vm", "damaged_vm", "next_vm", "letters_vm:copies hybrid lost", "rtc_utc_vm", *(f"login_vm:{p}" for p in
        ("none auto login", "damaged lost broken killed", "users text nostart dev")), "accounts_vm", "beside_vm:install start renew", "hw_test_vm", "mem_vm", "cut_cache_vm", "amd_vm", "disk_writes_vm",
        "pad_vm", "boot_vm", "hc_vm", "bios_record_vm", "popup_vm", "high_screen_vm", "battery_vm", "last_block_vm", "prompt_vm", "packetview_vm", "macros_vm", "pictures_vm", "ring3_examples_vm", "dictionary_vm", "efi_m4", "efi_m5", "efi_m6", "efi_m7"]
BY_HAND = {"vbox_vm", "arch_beside_vm", "raid_mode_vm", "update_vm"}      # VirtualBox, an Arch image, a kernel of its own, the key
# Files in tools/tests that are no tests: used by tests, or tools. (test_*.py are unit tests: no virtual machine)
HELPERS = {"attic", "apiworker_fake_api", "exfat_reference", "hfs_reference",                      # used by test_*.py
           "ext_partitions", "ext_reference",                                              # used by make_ext_images.sh
           "power_cut", "slot_rec", "ssh_bad_server", "ssh_guest", "usb_fault_stick", "usb_pad", "vbox_mouse",  # by tests
           "slot_rec_vectors", "worker_jobs"}                                              # tools: cases, jobs
# Test -> (the dictionary in it that names its parts, or the parts; parts that are left out; parts in one run).
# A part that is a list itself is a run with these parts. kern_vm: each run stays under about 7 minutes
SPLIT = {"shutdown_vm": ("PARTS", {"control"}, 4), "log_vm": ("TESTS", set(), 3), "clock_vm": ("CASES", set(), 3),
         "usb_plug_vm": (["ehci", "ehci-comp", "ohci", "uhci", "xhci", "ehci-comp-hub", "ohci-hub", "uhci-hub",
                          "xhci-hub", "boot-in", "boot-in-ohci"], set(), 1),
         "usb_watch_vm": (["inside", "mount", "swap", "start"], set(), 1),
         "disk_error_vm": (["ahci", "nvme", "ide", "usb"], set(), 1),
         "video_vm": (["start", "trial", "page"], set(), 1),
         "ring3_examples_vm": (["1/3", "2/3", "3/3"], set(), 1),
         "hw_test_vm": ([["all"], ["trial", "stop"], ["poor", "broken"]], set(), 1),
         "ring3_games_vm": (["1/3", "2/3", "3/3"], set(), 1),
         # Without holes-16: it takes 15 GB. By hand, when the computer does nothing else
         "mem_vm": (["plain-4", "holes-4", "holes-safe", "twice-4", "odd-4", "far-4", "vast-4", "full-4"], set(), 1),
         "boot_vm": ([["uefi2", "uefi3", "uefi4", "uefi6"], ["bios2", "bios3", "bios4"], ["sata2", "nvme2", "usb2"],
                      ["broken", "crash", "nostart", "desktop", "ends"]], set(), 1),
         "prompt_vm": ([["lang", "fuzz"], "change", "stick", "window"], set(), 1),
         "macros_vm": (["ask", ["walls", "file"], ["keep", "system"]], set(), 1),
         "popup_vm": (["uefi-2-1", "uefi-2-2", "uefi-3-1", "uefi-3-2", "bios-2-1", "bios-2-2", "bios-3-1", "bios-3-2"], set(), 2),
         "pictures_vm": (["sizes", "slow", ["songs", "keep"], "shipped", "random"], set(), 1),
         "dir_cut_vm": (["fat", "red", "causes-fat", "causes-red", ["usb", "nvme", "ide", "two-fix", "two-part"]], set(), 1),
         "damaged_vm": ([["start-compiler", "start-opcodes", "start-startos", "start-header", "start-adam"],
                         ["start-wallpaper", "start-map", "start-words", "start-registry4", "start-once"],
                         ["start-help", "start-registry", "slot-map", "slot-words"], ["slot-help", "slot-registry"],
                         ["open-type", "open-ed", "open-include", "open-ring3", "open-find", "open-copy", "open-picture",
                          "files", "border"]], set(), 1),
         "kern_vm": ([["breakread", "killread", "filter", "gap"], ["messages", "popmsgs"],
                      ["dying", "master", "count", "write", "menu", "menuwait"],
                      ["wakes", "family", "texts", "orphans"],
                      ["longwait", "longbreak", "order"], ["dead", "seth", "popjob", "servant", "gone", "dyingap"],
                      ["uncaught", "uncaughtbad", "uncaughtdoc", "uncaughtlock", "diskerr", "onebit"],
                      ["ownspawn", "ownjob", "owntext"], ["openfile", "locks", "services"], ["trial", "soundes", "soundhda", "soundvio"],
                      ["spawn", "spawncpu", "nospawn", "notext", "shortmem", "negative", "stkgrow", "heapend", "crashplace", "lasttext", "newfilter"]], set(), 1)}


def parts_of(source, name):
    """The keys of the dictionary "name = {...}" in a test's source, also of dictionaries taken in with **OTHER."""
    for node in ast.parse(source).body:
        if isinstance(node, ast.Assign) and isinstance(node.value, ast.Dict) and \
                any(getattr(t, "id", None) == name for t in node.targets):
            out = []
            for k, v in zip(node.value.keys, node.value.values):
                if k is not None:
                    out.append(k.value)
                elif isinstance(v, ast.Name) and v.id != name:
                    out += parts_of(source, v.id)
            return out
    return []


def unlisted(tree):
    """The tests in tools/tests that "full" doesn't run and that aren't run by hand: every .py file there that is
    not a unit test (test_*) or in HELPERS."""
    listed = {x.partition(":")[0] for x in FULL} | BY_HAND | HELPERS
    return sorted(f.stem for f in (tree / "tools/tests").glob("*.py")
                  if f.stem not in listed and not f.stem.startswith(("test_", "__")))


def jobs_of(spec, tree):
    """The list given with --tests -> [(name, script, [arguments])]. A missing test has script None."""
    names = []
    for item in spec.split(","):
        item = item.strip()
        if item == "full":
            names += FULL
        elif item == "short":
            names += SHORT.split(",")
        elif item:
            names.append(item)
    out = []
    for item in dict.fromkeys(names):
        name, _, rest = item.partition(":")
        args = shlex.split(rest)
        if name == "ssh_client_vm":            # its --only takes commas, which separate tests here
            args = [x.replace("+", ",") for x in args]
        script = "tools/qemu/smoke.py" if name == "smoke" else f"tools/tests/{name}.py"
        if not (tree / script).is_file():
            out.append((item, None, []))
            continue
        if name == "smoke":
            args = ["--jobs", "1", *args]      # one virtual machine for one place
        parts = []
        if name in SPLIT and not args:
            table, skip, size = SPLIT[name]
            found = table if isinstance(table, list) else parts_of((tree / script).read_text(), table)
            parts = [p for p in found if isinstance(p, list) or p not in skip]
        if parts:
            for i in range(0, len(parts), size):
                some = [x for p in parts[i:i + size] for x in (p if isinstance(p, list) else [p])]
                out.append((f"{name}:{'+'.join(some)}", script, some))
        else:
            out.append((item, script, args))
    return out


def judge(code, text):
    """A finished "fleet run": (computer, lines to quote, remark)."""
    done = re.findall(r"^fleet: done: exit -?\d+ on (\S+),", text, re.M)
    where = done[-1] if done else "nowhere"
    quote = []
    remark = ""
    first = re.search(r"^fleet: failed on (\S+) \(exit (\d+)\)", text, re.M)
    if first:
        remark = f"failed on {first.group(1)} first"
    if code:
        quote = [x.strip() for x in re.findall(r"^ *FAIL.*$", text, re.M)][:6]
        if not quote:
            quote = [x for x in text.splitlines() if x.strip() and not x.startswith("fleet: done")][-4:]
    return where, quote, remark


def git(tree, *a):
    return subprocess.run(["git", "-C", str(tree), *a], capture_output=True, text=True)


def image_of(tree, head, since=0):
    """The image of this commit in WORKTREE/build, or None. The build names it by git's short form of the commit,
    which is 7 letters or more and can grow while a job waits."""
    found = [f for f in (tree / "build").glob("calicos-*.raw")
             if len(f.stem) >= 15 and head.startswith(f.stem[len("calicos-"):]) and f.stat().st_mtime >= since]
    return max(found, key=lambda f: f.stat().st_mtime, default=None)


def stop(text):
    print(f"NOT READY: {text}")
    sys.exit(2)


def prepare(tree, merge=True):
    """A clean branch with main in it. Returns the branch."""
    branch = git(tree, "symbolic-ref", "--short", "-q", "HEAD").stdout.strip()
    if not branch or branch == "main":
        stop(f"{tree} is not on a branch of its own")
    dirty = git(tree, "status", "--porcelain").stdout
    if dirty:
        stop("the tree isn't clean:\n" + dirty.rstrip())
    if not merge:
        return branch
    r = git(tree, "merge", "--no-edit", "main")
    if r.returncode:
        files = git(tree, "diff", "--name-only", "--diff-filter=U").stdout.split()
        where = []
        for f in files:
            try:
                lines = [i for i, x in enumerate((tree / f).read_text(errors="replace").splitlines(), 1)
                         if x.startswith("<<<<<<< ")]
            except OSError:
                lines = []
            where.append(f"  {f}" + (f" at line {', '.join(map(str, lines))}" if lines else ""))
        git(tree, "merge", "--abort")
        stop("merging main conflicts (the merge is undone) in:\n" + "\n".join(where) if files else
             "merging main failed: " + (r.stderr or r.stdout).strip())
    return branch


def main(argv):
    p = argparse.ArgumentParser(prog="gate", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("worktree", type=Path)
    p.add_argument("--tests", required=True)
    p.add_argument("--prio", choices=("core", "side"), default="core")
    p.add_argument("--reuse", action="store_true")
    p.add_argument("--no-merge", action="store_true", help="test the branch as it is, without today's main")
    p.add_argument("--dry-run", action="store_true", help="only say which runs the list makes")
    a = p.parse_args(argv)
    tree = a.worktree.resolve()
    forgotten = unlisted(tree)
    if forgotten:
        print(f"on no list, so \"full\" doesn't run them: {', '.join(forgotten)}", flush=True)
    if a.dry_run:
        for name, script, args in jobs_of(a.tests, tree):
            print(name, "->", "NO SUCH TEST" if not script else shlex.join([script, *args]))
        return 0
    branch = prepare(tree, not a.no_merge)
    head = git(tree, "rev-parse", "HEAD").stdout.strip()
    rev = git(tree, "rev-parse", "--short", "HEAD").stdout.strip()
    jobs = jobs_of(a.tests, tree)
    missing = [n for n, s, _ in jobs if not s]
    if missing:
        stop("no such test: " + ", ".join(missing))
    out = tree / "build/gate"
    out.mkdir(parents=True, exist_ok=True)
    image = image_of(tree, head) if a.reuse else None
    env = dict(os.environ, VM_WHO=os.environ.get("VM_WHO") or f"gate-{tree.name}", VM_PRIO=a.prio)
    main_in = "main merged"
    if a.no_merge:
        n = git(tree, "rev-list", "--count", "HEAD..main").stdout.strip()
        main_in = f"main NOT merged, it has {n} commits more" if n != "0" else "main is in it"
    print(f"{branch} at {rev}, {main_in}", flush=True)
    if not image:
        t = time.time()
        with open(out / "build.txt", "w") as f:
            r = subprocess.run([str(Path.home() / "bin/vmslot"), "build", str(Path.home() / "build-watched.sh"), str(tree)],
                               env=env, stdout=f, stderr=subprocess.STDOUT).returncode
        image = None if r else image_of(tree, head, t - 2)
        if not image:
            print("\n".join((out / "build.txt").read_text(errors="replace").splitlines()[-8:]))
            stop((f"the build of {rev} failed (exit {r})" if r else f"the build left no image of {rev}") +
                 f", see {tree}/build/build.log")
        print(f"built {image.name} in {time.time() - t:.0f} s", flush=True)
    print(f"{len(jobs)} runs", flush=True)

    def one(job):
        name, script, args = job
        log = out / (re.sub(r"[^A-Za-z0-9_.+-]+", "_", name) + ".txt")
        t = time.time()
        with open(log, "w") as f:
            r = subprocess.run([sys.executable, "-B", str(HERE / "fleet.py"), "run", "--prio", a.prio, str(tree),
                                str(image), script, *args], env=env, stdout=f, stderr=subprocess.STDOUT,
                               stdin=subprocess.DEVNULL).returncode
        where, quote, remark = judge(r, log.read_text(errors="replace"))
        print(f"{'FAIL' if r else 'ok  '} {name}  {time.time() - t:.0f} s  {where}"
              + (f"  exit {r}" if r else "") + (f"  ({remark})" if remark else "")
              + "".join(f"\n       {x[:180]}" for x in quote), flush=True)
        return name, r

    with concurrent.futures.ThreadPoolExecutor(16) as pool:   # fleet does the queueing
        results = list(pool.map(one, jobs))
    bad = [n for n, r in results if r]
    if git(tree, "rev-parse", "HEAD").stdout.strip() != head or git(tree, "status", "--porcelain").stdout:
        bad.append("the tree changed while the tests ran")
    print(f"{'NOT READY' if bad else 'READY'}: commit {head[:12]} of {branch}, build {image}, "
          f"{len(results) - sum(1 for _, r in results if r)} of {len(results)} runs passed"
          + (f"; not passed: {', '.join(bad)}" if bad else "") + (f"; {main_in}" if a.no_merge else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
