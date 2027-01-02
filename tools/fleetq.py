#!/usr/bin/env python3
"""fleetq.py: builds on any computer, a queue of jobs on disk, and the service that keeps it all going.
Used through fleet.py (see AGENTS.md):

    fleet build WORKTREE                    a full build of the committed state on whichever computer is free
    fleet add NAME WORKTREE --tests LIST [--prio side] [--image IMAGE]
                                            a job: build, then its tests side by side (gate's lists), then a summary
    fleet queue [--all]                     the jobs and their steps
    fleet cancel NUMBER
    fleet status                            everything in at most 15 lines
    fleet news                              what happened since the last look
    fleet standing WORKTREE IMAGE | off     long random tests that fill free places; they give way to all other work
    fleet hp [auto | off | stay calicos|arch [HOURS]]   when the HP changes between CalicOS and Arch (hpswitch.py)
    fleet serve [--install]                 the service (--install: write its unit, without starting it)

The queue is folders in ~/.fleet/queue (done ones move to ~/.fleet/done). job.json never changes; state.json is
replaced whole. A step is recorded as running before it starts, and holds a lock while it lives.
"""
import base64
import contextlib
import importlib.util
import fcntl
import hashlib
import json
import os
import random
import shlex
import shutil
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import fleet  # noqa: E402
import gate  # noqa: E402
import hpswitch  # noqa: E402

HOME = fleet.HOME
FLEET = HERE / "fleet.py"
BOOT = Path("/proc/sys/kernel/random/boot_id").read_text().strip()
TERMINAL = ("passed", "failed", "skipped")


def env_num(name, default):
    return float(os.environ.get(name, default))


def config():
    c = {"work": str(HOME / "work"), "boxes": ["templeos", "templemac"], "units": ["fleet-log.timer"],
         "worker": "tools/worker.py serve", "keep_mb": 20000}
    with contextlib.suppress(FileNotFoundError):
        c.update(json.loads((HOME / "sched.json").read_text()))
    return c


def save(path, data):
    """All of it or nothing, also when the power goes."""
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f"{path.name}.tmp.{os.getpid()}")
    try:
        with open(tmp, "w") as f:
            f.write(json.dumps(data, indent=1))
            f.flush()
            os.fsync(f.fileno())
        tmp.replace(path)
    finally:
        tmp.unlink(missing_ok=True)


def load(path, default=None):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, ValueError):
        return default


def news(text):
    with fleet.locked(HOME / "news.lock"):
        with open(HOME / "news.txt", "a") as f:
            f.write(f"{time.strftime('%d %b %H:%M')} {text}\n")


def export(worktree, dest):
    """The committed state, without ignored files and so without keys."""
    dest.mkdir(parents=True)
    a = subprocess.Popen(["git", "-C", str(worktree), "archive", "HEAD"], stdout=subprocess.PIPE)
    r = subprocess.run(["tar", "-x", "-C", str(dest)], stdin=a.stdout).returncode
    a.stdout.close()
    if a.wait() or r:
        sys.exit(f"fleet: can't take a copy of {worktree}")
    (dest / "ssh" / "Keys.HC").unlink(missing_ok=True)


def committed(worktree):
    """The short name of HEAD; the tracked files must be as committed."""
    if gate.git(worktree, "status", "--porcelain", "--untracked-files=no").stdout:
        sys.exit(f"fleet: commit first: {worktree} has changes")
    rev = gate.git(worktree, "rev-parse", "--short", "HEAD").stdout.strip()
    if not rev:
        sys.exit(f"fleet: {worktree} is no git tree")
    return rev


# ---- fleet build ---------------------------------------------------------------------------

def build_claims():
    out = []
    for f in (HOME / "builds").glob("*.json"):
        c = load(f)
        if c and Path(f"/proc/{c['pid']}").exists():
            out.append(c)
        elif c:
            f.unlink(missing_ok=True)
    return out


def choose_build(links, states, me):
    """-> (host name, builds ahead of us there). The fewest ahead, then the least busy."""
    others = [c for c in build_claims() if c["pid"] != me]
    best = None
    for i, link in enumerate(links):
        h, st = link.host, states.get(link.host.name)
        if st is None or st["memtotal"] < env_num("FLEET_BUILDMEM", 6000) or st["mem"] < env_num("FLEET_BUILDMEM", 6000) / 3 \
                or st["disk"] < env_num("FLEET_BUILDDISK", 3000):
            continue
        sheet = sum(1 for e in st["entries"] if e["state"] in ("building", "all")
                    or (e["state"] == "waiting" and e["cmd"].split()[0].rstrip(":") in ("build", "all")))
        unsigned = sum(1 for c in others if c["host"] == h.name and c["signed"] > st.get("at", st["now"]) - 2)
        key = (sheet + unsigned, st["load"] / st["cores"], i)
        if best is None or key < best[0]:
            best = (key, h.name)
    return (best[1], best[0][0]) if best else (None, 0)


class Build:
    def __init__(self, source, rev, image, log, prio, who):
        self.source, self.rev, self.image, self.log = Path(source), rev, Path(image), Path(log)
        self.prio, self.who = prio, who
        self.links = [fleet.Link(h) for h in fleet.hosts()]
        self.claim = HOME / "builds" / f"{os.getpid()}.json"
        self.proc = None

    def states(self, links):
        out = {}
        for link in links:
            if not fleet.is_off(link.host):
                with contextlib.suppress(fleet.Gone):
                    out[link.host.name] = link.status()
        return out

    def claim_host(self, name, signed):
        save(self.claim, {"pid": os.getpid(), "host": name, "signed": signed})

    def source_tar(self):
        return subprocess.Popen(["tar", "-c", "-C", str(self.source), "--exclude=./build", "--exclude=./.git",
                                 "--exclude=Keys.HC", "."], stdout=subprocess.PIPE)

    def attempt(self, link, links):
        """-> ("done", code) | ("stuck", line) | ("gone", why) | ("short", why) | ("move", None)"""
        h = link.host
        token = f"{os.getpid()}-{int(time.time() * 1000) % 10 ** 9}"
        if h.ssh:
            root = h.root
            if not root.startswith("/"):
                r = link.run([*link.ssh(), h.ssh, "pwd"])
                if r.returncode:
                    raise fleet.Gone(f"{h.name} didn't answer")
                root = f"{r.stdout.decode().strip()}/{root}"
            link.call("_prepare", h.root, "none", "none", str(h.places))
            tar = self.source_tar()
            r = subprocess.run(link.command("_putsrc", h.root, token), stdin=tar.stdout, capture_output=True, timeout=600)
            tar.stdout.close()
            if tar.wait() or r.returncode:
                raise fleet.Gone(f"copying the source to {h.name} failed: {r.stderr.decode(errors='replace')[-300:]}")
            folder, tmp = f"{root}/b/{token}", f"{root}/tmp"
        else:
            folder = str(Path(config()["work"]) / "b" / token)
            Path(folder).mkdir(parents=True)
            tar = self.source_tar()
            subprocess.run(["tar", "-x", "-C", folder], stdin=tar.stdout, check=True)
            tar.stdout.close()
            tar.wait()
            tmp = None
        spec = {"token": token, "who": self.who, "prio": self.prio, "mem": 0, "nice": h.nice, "dir": folder, "tmp": tmp,
                "build": self.rev, "limit": os.environ.get("VM_LIMIT"), "argv": ["build", self.rev],
                "sheet": None if h.ssh else str(fleet.SHEET)}
        try:
            return self.watch(link, links, spec)
        finally:
            self.drop(link, folder)

    def drop(self, link, folder):
        if link.host.ssh:
            with contextlib.suppress(fleet.Gone):
                link.run([*link.ssh(), link.host.ssh, f"rm -rf -- {shlex.quote(folder)}"], timeout=120)
        else:
            shutil.rmtree(folder, ignore_errors=True)

    def watch(self, link, links, spec):
        h, token, folder = link.host, spec["token"], spec["dir"]
        mark = f"@@fleet:{token} ".encode()
        seen = {"started": None, "stuck": None, "exit": None, "short": None}
        blob = base64.b64encode(json.dumps(spec).encode()).decode()
        self.proc = p = subprocess.Popen(link.command("_job", blob), stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                         stderr=subprocess.PIPE, start_new_session=True)
        signed = time.time()
        self.claim_host(h.name, signed)
        out = open(self.log, "wb")

        def pump(pipe):
            for line in iter(pipe.readline, b""):
                if line.startswith(mark):
                    what, _, rest = line[len(mark):].rstrip(b"\n").partition(b" ")
                    if what == b"started":
                        seen["started"] = time.time()
                        print(f"building {self.rev} on {h.name}", flush=True)
                    elif what == b"stuck":
                        seen["stuck"] = rest.decode(errors="replace")
                    elif what == b"short":
                        seen["short"] = rest.decode(errors="replace")
                    elif what == b"exit":
                        seen["exit"] = int(rest.split()[0])
                    continue
                out.write(line)
                out.flush()
        threads = [threading.Thread(target=pump, args=(x,), daemon=True) for x in (p.stdout, p.stderr)]
        for t in threads:
            t.start()
        move, looked = None, time.time()
        while p.poll() is None:
            time.sleep(0.2)
            if not seen["started"] and not move and time.time() - looked >= 5 * fleet.POLL:
                looked = time.time()
                rest = [x for x in links if x.host.name != h.name]
                name, ahead = choose_build(rest, self.states(rest), os.getpid())
                if name and (ahead == 0 or fleet.is_off(h)) and not seen["started"]:
                    move = name
                    with contextlib.suppress(OSError):
                        p.stdin.close()
        for t in threads:
            t.join(30)
        out.close()
        with contextlib.suppress(OSError):
            p.stdin.close()
        self.proc = None
        if move and not seen["started"]:
            return "move", None
        if seen["stuck"] is not None:
            self.fetch(link, f"{folder}/build/stuck.ppm", self.log.with_suffix(".stuck.ppm"))
            return "stuck", seen["stuck"]
        if seen["exit"] is None:
            return "gone", f"the connection to {h.name} ended (exit {p.returncode})"
        if seen["short"]:
            return "short", seen["short"]
        if seen["exit"]:
            return "done", seen["exit"]
        return self.take(link, f"{folder}/build/calicos-{self.rev}.raw")

    def fetch(self, link, there, here):
        if not link.host.ssh:
            if Path(there).is_file():
                subprocess.run(["cp", "--sparse=always", there, str(here)], check=True)
            return
        with contextlib.suppress(fleet.Gone):
            link.run(["rsync", "--sparse", "-e", shlex.join(link.ssh()), f"{link.host.ssh}:{there}", str(here)], timeout=300)

    def take(self, link, there):
        """The image, here, with the same sum as there."""
        part = self.image.with_name(self.image.name + ".part")
        self.image.parent.mkdir(parents=True, exist_ok=True)
        if link.host.ssh:
            want = link.call("_sum", there, timeout=600).decode().strip()
            r = link.run(["rsync", "-S", "-e", shlex.join(link.ssh()), f"{link.host.ssh}:{there}", str(part)], timeout=900)
            if r.returncode:
                return "gone", "fetching the image failed"
        else:
            if not Path(there).is_file():
                return "done", 1
            with open(there, "rb") as f:
                want = hashlib.file_digest(f, "sha256").hexdigest()
            subprocess.run(["cp", "--sparse=always", there, str(part)], check=True)
        with open(part, "rb") as f:
            got = hashlib.file_digest(f, "sha256").hexdigest()
        if got != want:
            part.unlink()
            return "gone", "the copy of the image differs"
        part.replace(self.image)
        return "done", 0

    def go(self):
        tried, repeat, t0 = set(), False, time.time()
        local = next(x for x in self.links if not x.host.ssh)
        while True:
            links = [local] if repeat else [x for x in self.links if x.host.name not in tried and not fleet.is_off(x.host)]
            states = self.states(links)
            with fleet.locked(HOME / "lock"):
                name, _ = choose_build(links, states, os.getpid())
                if name:
                    self.claim_host(name, time.time())
            if not name:
                print("fleet: no computer can build now", file=sys.stderr)
                return fleet.NOHOST
            link = next(x for x in links if x.host.name == name)
            try:
                what, value = self.attempt(link, links)
            except (fleet.Gone, OSError, subprocess.SubprocessError) as e:
                what, value = "gone", str(e)
            if what == "move":
                continue
            if what in ("gone", "short"):
                if what == "gone":
                    link.lost(value)
                print(f"fleet: {name}: {value}, building elsewhere", file=sys.stderr, flush=True)
                tried.add(name)
                continue
            if what == "stuck":
                print(f"fleet: the build on {name} printed nothing new for a while and was ended. It stood at: {value}\n"
                      f"fleet: picture: {self.log.with_suffix('.stuck.ppm')}", file=sys.stderr)
                return 9
            if value:
                print("".join(self.log.read_text(errors="replace").splitlines(True)[-8:]), end="")
                if link.host.ssh and local.host.name not in tried:
                    print(f"fleet: the build failed on {name} (exit {value}), once more here", file=sys.stderr, flush=True)
                    self.log.replace(self.log.with_suffix(f".on-{name}.log"))
                    repeat = True
                    continue
                return value
            print(f"== done: {self.image} (built on {name} in {time.time() - t0:.0f} s)", flush=True)
            return 0

    def main(self):
        def stop(*_):
            if self.proc and self.proc.poll() is None:
                with contextlib.suppress(OSError):
                    self.proc.stdin.close()
                with contextlib.suppress(subprocess.TimeoutExpired):
                    self.proc.wait(40)
            self.claim.unlink(missing_ok=True)
            os._exit(143)
        for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            signal.signal(s, stop)
        try:
            return self.go()
        finally:
            self.claim.unlink(missing_ok=True)


def cmd_build(argv):
    """fleet build WORKTREE, or for the queue: --source FOLDER --rev REV --out IMAGE --log FILE."""
    opt = {}
    while argv and argv[0].startswith("--"):
        o = argv.pop(0)
        if o not in ("--prio", "--source", "--rev", "--out", "--log") or not argv:
            sys.exit(f"fleet build: unknown option {o}")
        opt[o[2:]] = argv.pop(0)
    prio = opt.get("prio") or ("side" if os.environ.get("VM_PRIO") == "side" else "core")
    if "source" in opt:
        return Build(opt["source"], opt["rev"], opt["out"], opt["log"], prio, os.environ.get("VM_WHO", "queue")).main()
    if len(argv) != 1:
        sys.exit("fleet build WORKTREE [--prio side]")
    tree = Path(argv[0]).resolve()
    rev = committed(tree)
    work = Path(config()["work"]) / "b"
    work.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=work) as tmp:
        src = Path(tmp) / "src"
        export(tree, src)
        (tree / "build").mkdir(exist_ok=True)
        return Build(src, rev, tree / "build" / f"calicos-{rev}.raw", tree / "build" / "build.log", prio,
                     os.environ.get("VM_WHO") or tree.name).main()


# ---- the queue -----------------------------------------------------------------------------

def jobs(where="queue"):
    out = []
    for d in sorted((HOME / where).glob("[0-9]*")):
        job, state = load(d / "job.json"), load(d / "state.json")
        if job and state:
            out.append((d, job, state))
    return out


def next_number():
    with fleet.locked(HOME / "seq.lock"):
        n = load(HOME / "seq", 0) + 1
        save(HOME / "seq", n)
    return n


def gate_of(tree):
    """gate.py of the tree that is tested: which parts a test has, and how they are split, belongs to it. Ours had
    an older list, and a test that no longer fits into 15 minutes ran in one piece."""
    path = tree / "tools/gate.py"
    if not path.is_file() or "def jobs_of(" not in path.read_text():
        return gate
    spec = importlib.util.spec_from_file_location("gate_of_tree", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def cmd_add(argv):
    import argparse
    p = argparse.ArgumentParser(prog="fleet add")
    p.add_argument("name")
    p.add_argument("worktree", type=Path)
    p.add_argument("--tests", required=True)
    p.add_argument("--prio", choices=("core", "side"), default="core")
    p.add_argument("--image", type=Path, help="test this image; no build")
    a = p.parse_args(argv)
    tree = a.worktree.resolve()
    rev = committed(tree)
    name = "".join(c if c.isalnum() or c in "._-" else "_" for c in a.name)[:40]
    n = next_number()
    new = HOME / "queue" / f".new-{n}"
    work = Path(config()["work"]) / "jobs" / f"{n:05d}"       # the big things: source and image
    shutil.rmtree(new, ignore_errors=True)
    new.mkdir(parents=True)
    export(tree, work / "src")
    tests = gate_of(work / "src").jobs_of(a.tests, work / "src")
    missing = [t for t, script, _ in tests if not script]
    if missing or not tests:
        shutil.rmtree(work)
        shutil.rmtree(new)
        sys.exit("fleet add: no such test: " + ", ".join(missing))
    image = work / f"calicos-{rev}.raw"
    steps = []
    if a.image:
        given = fleet.Run.check_image(a.image if a.image.is_absolute() else tree / a.image)
        subprocess.run(["cp", "--sparse=always", "--preserve=timestamps", str(given), str(image)], check=True)
    else:
        steps.append({"id": "00", "kind": "build", "name": "build"})
    steps += [{"id": f"{i:02d}", "kind": "test", "name": t, "script": s, "args": args}
              for i, (t, s, args) in enumerate(tests, 1)]
    save(new / "job.json", {"n": n, "name": name, "prio": a.prio, "worktree": str(tree), "rev": rev,
                            "work": str(work), "image": str(image), "added": time.time(), "steps": steps})
    save(new / "state.json", {"state": "waiting", "steps": {s["id"]: {"state": "waiting", "tries": 0} for s in steps}})
    new.rename(HOME / "queue" / f"{n:05d}-{name}")
    print(f"job {n} ({name}): {rev}, {len(steps)} steps" + ("" if alive_daemon() else "; NOTE: fleet serve isn't running"))
    return 0


def find_job(n):
    for where in ("queue", "done"):
        for d, job, state in jobs(where):
            if job["n"] == n:
                return d, job, state
    return None


def cmd_queue(argv):
    for where in ("queue", *(["done"] if "--all" in argv else [])):
        for d, job, state in jobs(where):
            print(f"{job['n']:>4} {job['name']:20} {job['prio']:4} {job['rev']} {state['state']:8} {d}")
            for s in job["steps"]:
                st = state["steps"][s["id"]]
                print(f"       {st['state']:8} {s['name']}" + (f"  (try {st['tries']})" if st["tries"] > 1 else "")
                      + (f"  {st['note']}" if st.get("note") else ""))
    return 0


def cmd_cancel(argv):
    found = find_job(int(argv[0])) if argv and argv[0].isdigit() else None
    if not found or found[0].parent.name != "queue":
        sys.exit("fleet cancel NUMBER (of a job in the queue)")
    (found[0] / "cancel").touch()          # the service does it: only it writes the state
    print(f"job {argv[0]} will be cancelled")
    return 0


# ---- a step: started by the service, lives on when the service ends ------------------------

def cmd_step(argv):
    result, pidfile, fd = Path(argv[0]), Path(argv[1]), int(argv[2])
    cmd = argv[4:]
    os.set_inheritable(fd, True)
    stopping = []
    signal.signal(signal.SIGTERM, lambda *_: stopping.append(True))
    p = subprocess.Popen(cmd, pass_fds=(fd,), stdin=subprocess.DEVNULL)
    with contextlib.suppress(OSError):
        save(pidfile, {"step": os.getpid(), "run": p.pid, "since": time.time()})
    told = False
    while p.poll() is None:
        time.sleep(0.3)
        if stopping and not told:
            p.terminate()
            told = True
    code = p.returncode if p.returncode >= 0 else 128 - p.returncode
    while True:                          # a full disk must not lose the result
        try:
            save(result, {"code": 143 if stopping else code, "end": time.time()})
            return 0
        except OSError:
            time.sleep(10)


def lock_free(path):
    """A descriptor that holds the step's lock, or None if the step lives."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o644)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return fd
    except BlockingIOError:
        os.close(fd)


def spawn(fd, base, cmd, log, env, more=()):
    """Starts a step that holds the lock fd (and more, if given). base: its files' path without the ending."""
    log.parent.mkdir(parents=True, exist_ok=True)
    with open(log, "ab") as out:
        subprocess.Popen([sys.executable, "-B", str(FLEET), "_step", f"{base}.result", f"{base}.pid", str(fd), "--", *cmd],
                         pass_fds=(fd, *more), stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT,
                         start_new_session=True, env=env)


# ---- the HP: when CalicOS, when Arch -------------------------------------------------------

STAY = 1800        # seconds each side stays at least
WAITED = 600       # tests have waited this long for places
SOON = 600         # what the others finish within this isn't worth a change
EMPTY = 900        # nothing to test this long: back
NAMES = {"calicos": "CalicOS", "arch": "Arch", None: "an unknown state (it doesn't answer)"}


def hp_decide(f):
    """-> (the side to change to, or None; why). f: now; mode (off, auto, or calicos or arch: stay there); side (what
    runs: calicos, arch, None); since (on this side); broken (why a change failed); job (a CalicOS job that only
    it can do); held (onbox has it); waiting (tests that wait for places) and soon (how many the other computers
    finish soon); waiting_since (more wait than that); empty_since (no test waits, none runs there)."""
    now, mode, side = f["now"], f["mode"], f["side"]
    if f.get("broken"):
        return None, f"off after a failed change: {f['broken']}. Look, then: fleet hp auto"
    if mode == "off":
        return None, "switched off"
    if side is None:
        return None, "it doesn't answer"
    stay = mode in ("calicos", "arch")
    if stay and side == mode:
        return None, "stays as told" + (f" (waiting for it: {f['job']})" if f.get("job") and side == "arch" else "")
    target = mode if stay else "calicos" if side == "arch" else "arch"
    real = not stay and side == "arch" and f.get("job")
    if f.get("held"):
        return None, f"onbox has it: {f['held']}"
    if stay:
        return target, "told to stay there"
    if real:
        return "calicos", f["job"]
    if target == "arch" and f.get("job"):
        return None, f"a CalicOS job waits: {f['job']}"
    left = f["since"] + STAY - now
    if left > 0:
        return None, f"stays {left / 60:.0f} min more at least"
    if side == "arch":
        if f.get("empty_since") is not None and now - f["empty_since"] >= EMPTY:
            return "calicos", f"no test waited for {(now - f['empty_since']) / 60:.0f} min"
        return None, f"runs tests ({f['waiting']} wait)"
    if f.get("waiting_since") is None:
        return None, f"{f['waiting']} tests wait, the others finish about {f['soon']:.0f} soon"
    if now - f["waiting_since"] < WAITED:
        return None, f"{f['waiting']} tests wait, for {(now - f['waiting_since']) / 60:.0f} min only"
    return "arch", f"{f['waiting']} tests wait, the others finish about {f['soon']:.0f} soon"


def hp_mode(now=None):
    """-> (mode, when it was told). A "stay" with hours falls back to what was before."""
    m = load(HOME / "hp" / "mode.json", {})
    mode = m.get("mode", "off")
    if m.get("until") and (now or time.time()) >= m["until"]:
        return m.get("back", "off"), m["until"]
    return mode, m.get("set", 0)


def cmd_hp(argv):
    if not hpswitch.config():
        sys.exit(f"fleet hp: {HOME / 'hp.json'} isn't there or says too little (see tools/hpswitch.py)")
    if argv:
        now, before = time.time(), load(HOME / "hp" / "mode.json", {})
        was, _ = hp_mode(now)
        if argv in (["auto"], ["off"]):
            m = {"mode": argv[0], "set": now}
        elif argv[0] == "stay" and len(argv) in (2, 3) and argv[1] in ("calicos", "arch"):
            try:
                hours = float(argv[2]) if len(argv) == 3 else None
            except ValueError:
                hours = 0
            if hours is not None and not 0 < hours <= 1000:
                sys.exit("fleet hp stay calicos|arch [HOURS]")
            back = was if was in ("auto", "off") else before.get("back", "off")
            m = {"mode": argv[1], "set": now, "until": hours and now + hours * 3600, "back": back}
        else:
            sys.exit("fleet hp [auto | off | stay calicos|arch [HOURS]]")
        save(HOME / "hp" / "mode.json", m)
    st = load(HOME / "hp" / "state.json", {})
    print(f"hp: told {hp_mode()[0]}" + ("" if alive_daemon() else "; NOTE: fleet serve isn't running"))
    if st.get("line"):
        print(f"{st['line']}  (as of {time.strftime('%H:%M', time.localtime(st.get('at', 0)))})")
    return 0


def lock_waiters(path):
    """How many wait for this lock (onbox callers, in /proc/locks a line with "->")."""
    try:
        inode = str(os.stat(path).st_ino)
        lines = Path(os.environ.get("FLEET_PROCLOCKS", "/proc/locks")).read_text().splitlines()
    except OSError:
        return 0
    return sum(1 for x in (line.split() for line in lines) if len(x) > 6 and x[1] == "->" and x[6].split(":")[-1] == inode)


def mean_test_seconds():
    try:
        with open(HOME / "jobs.csv", "rb") as f:
            f.seek(max(0, os.fstat(f.fileno()).st_size - 20000))
            rows = f.read().decode(errors="replace").splitlines()[1:]
        ran = [float(r.split(",")[-2]) for r in rows[-200:] if r.count(",") >= 7]
        return max(30.0, sum(ran) / len(ran))
    except (OSError, ValueError, ZeroDivisionError):
        return 300.0


class HP:
    """The service's part: looks, decides (hp_decide), and starts hpswitch. Its state is ~/.fleet/hp/state.json,
    what was told with "fleet hp" is mode.json."""

    def __init__(self):
        self.lock = None        # the lock of onbox, while we keep others off the computer
        self.looked = 0.0

    # ---- the lock of onbox ----------------------------------------------------------------------

    def box(self, cfg):
        return Path(os.environ.get("FLEET_BOXLOCKS", Path.home() / ".vmslots")) / f"box-{cfg['calicos']}.lock"

    def take(self, cfg):
        if self.lock is None:
            self.lock = lock_free(self.box(cfg))
            if self.lock is None:
                return False
            self.box(cfg).with_suffix(".who").write_text(
                f"fleet: the HP is in Arch or on its way (fleet hp stay calicos brings it back), "
                f"since {time.strftime('%H:%M')}\n")
        return True

    def release(self, cfg):
        if self.lock is not None:
            self.box(cfg).with_suffix(".who").unlink(missing_ok=True)
            os.close(self.lock)
            self.lock = None

    def holder(self, cfg):
        """Who else has the computer: None if nobody, or only the test worker for a random job."""
        if self.lock is not None:
            return None
        fd = lock_free(self.box(cfg))
        if fd is not None:
            os.close(fd)
            return None
        try:
            who = self.box(cfg).with_suffix(".who").read_text().strip()
        except OSError:
            who = "somebody"
        number = who.partition("test worker, job ")[2].partition(",")[0]
        job = load(hpswitch.WORKER_DIR / "jobs" / number / "job.json") if number.isdigit() else None
        return None if job and job["title"].startswith("random ") else who

    # ---- what is known ---------------------------------------------------------------------------

    def job(self, cfg):
        """A CalicOS job that only this computer can do, not a random one."""
        me, heard = cfg["worker"], []
        for name in load(hpswitch.WORKER_DIR / "computers.json", {}):
            with contextlib.suppress(OSError):
                if name != me and time.time() - (hpswitch.WORKER_DIR / f"seen-{name}").stat().st_mtime < 400:
                    heard.append(name)
        for f in (hpswitch.WORKER_DIR / "jobs").glob("*/job.json"):
            j = load(f)
            if not j or j["state"] not in ("waiting", "running") or j["title"].startswith("random "):
                continue
            # for any: only ours if no other is there, or it needs a watchdog (not every computer has one)
            mine = j.get("on") == me if j["state"] == "running" else \
                j["for"] == me or (j["for"] is None and (not j["harmless"] or not heard))
            if mine:
                return f"worker job {j['number']} ({j['title'][:40]})"
        return None

    def facts(self, cfg, st, mode, states, steps):
        now = time.time()
        f = {"now": now, "mode": mode, "side": st.get("side"), "since": st.get("since", now),
             "broken": st.get("broken"), "job": self.job(cfg), "held": self.holder(cfg)}
        if f["side"] == "arch":
            waiters = lock_waiters(self.box(cfg))
            if f["held"] or waiters:      # somebody wants CalicOS there: that is a job for it
                f["job"] = f["job"] or f["held"] or f"{waiters} wait for it in onbox"
            f["held"] = None
        claims = [c for c in fleet.claims() if c["who"] != "standing"]
        waiting = sum(c["state"] in ("queued", "choosing") and c["mem"] <= 4000 for c in claims) + steps
        running = sum(c["state"] == "running" and c["host"] == cfg["host"] for c in claims)
        places = sum(min(h.places, x["places"]) for n, (h, x) in states.items() if n != cfg["host"])
        soon = places * SOON / mean_test_seconds()
        for key, is_so in (("waiting_since", waiting > soon), ("empty_since", not waiting and not running)):
            st[key] = (st.get(key) or now) if is_so else None
        f.update(waiting=waiting, soon=soon, waiting_since=st["waiting_since"], empty_since=st["empty_since"])
        return f

    # ---- a change --------------------------------------------------------------------------------

    def hold(self, cfg, st, on):
        """The test worker gets no new jobs there. Only a hold of our own is taken away again."""
        mark = hpswitch.WORKER_DIR / f"hold-{cfg['worker']}"
        if on and not mark.exists():
            mark.parent.mkdir(parents=True, exist_ok=True)
            mark.touch()
            st["ours"] = True
        elif not on and st.pop("ours", False):
            mark.unlink(missing_ok=True)

    def start(self, cfg, st, to):
        base = HOME / "hp" / "switch"
        fd = lock_free(HOME / "hp" / "switch.lock")
        if fd is None:
            return
        try:
            Path(f"{base}.result").unlink(missing_ok=True)
            st.update(switching=to, pending=None)
            save(HOME / "hp" / "state.json", st)      # recorded before it starts
            spawn(fd, base, [sys.executable, "-B", str(FLEET), "_hp", to], HOME / "hp" / "switch.log",
                  dict(os.environ), (self.lock,))
        finally:
            os.close(fd)

    def ended(self, cfg, st):
        """A change that was started: True while it runs."""
        fd = lock_free(HOME / "hp" / "switch.lock")
        if fd is None:
            return True
        os.close(fd)
        to, result = st.pop("switching"), load(HOME / "hp" / "switch.result")
        now = time.time()
        st.pop("ours", None)               # the change released the hold, or it stays until somebody has looked
        if result and result["code"] == 0:
            st.update(side=to, known=to, since=now, waiting_since=None, empty_since=None, ours=to == "arch")
            news(f"the HP is in {NAMES[to]} now: {st.get('why', '')}")
        else:
            try:
                last = (HOME / "hp" / "switch.log").read_text(errors="replace").strip().splitlines()[-1]
            except (OSError, IndexError):
                last = "         it ended without a word"
            st.update(broken=last[9:][:300], broken_at=now, side=None)
            news(f"FAILED the HP's change to {NAMES[to]}: {last[9:]} ({HOME / 'hp' / 'switch.log'}). Nothing more is "
                 "tried until somebody has looked (fleet hp auto)")
        return False

    def tick(self, states, steps):
        """states: the computers' status; steps: tests of the queue that wait to be started."""
        cfg = hpswitch.config()
        if not cfg:
            return
        path = HOME / "hp" / "state.json"
        st = load(path, {})
        now = time.time()
        st.setdefault("since", now)
        mode, told = hp_mode(now)
        if st.get("switching"):
            to = st["switching"]
            if self.ended(cfg, st):
                st.update(at=now, line=f"hp: changing to {NAMES[to]}: {st.get('why', '')}")
                save(path, st)
                return
            self.looked = 0
        if st.get("broken") and told > st.get("broken_at", 0):
            st.pop("broken")
        if mode == "off" or st.get("broken"):
            if not st.get("broken") and st.get("known") != "arch":
                self.hold(cfg, st, False)
            self.release(cfg)
            st.update(pending=None, waiting_since=None, empty_since=None, at=now,
                      line="hp: " + hp_decide({"now": now, "mode": mode, "side": None, "broken": st.get("broken")})[1])
            save(path, st)
            return
        if now - self.looked < env_num("FLEET_HPEVERY", 30) and not st.get("pending") and told <= st.get("at", 0):
            return
        self.looked = now
        if self.holder(cfg) is None:                    # nobody else talks to it over SSH now
            st["side"] = side = hpswitch.where(cfg)
            if side and side != st.get("known"):        # changed by hand, or seen for the first time
                st.update(since=now, waiting_since=None, empty_since=None, known=side)
        to, why = hp_decide(self.facts(cfg, st, mode, states, steps))
        if to and now < st.get("not_before", 0):
            to, why = None, "it didn't come free; waiting a while"
        pending = st.get("pending")
        if to:
            if not pending or pending["to"] != to:
                pending = st["pending"] = {"to": to, "since": now}
            st["why"] = why
            if to == "arch":
                self.hold(cfg, st, True)                # no new jobs; the one that runs ends
            if self.take(cfg):
                self.start(cfg, st, to)
                why = f"changing to {NAMES[to]}: {why}"
            elif now - pending["since"] > 900:
                st.update(pending=None, not_before=now + 600)
                if to == "arch":
                    self.hold(cfg, st, False)
                why = "it didn't come free"
            else:
                why = f"waits until it is free, then {NAMES[to]}: {why}"
        else:
            if pending:
                st["pending"] = None
                if pending["to"] == "arch":
                    self.hold(cfg, st, False)
            if st.get("known") == "arch" and mode == "auto":
                self.take(cfg)                          # who wants CalicOS waits, and we see that somebody does
            else:
                self.release(cfg)
        st.update(at=now, line=f"hp: in {NAMES[st.get('side')]}, {mode}: {why}")
        save(path, st)


# ---- the service ---------------------------------------------------------------------------

class Service:
    def __init__(self):
        self.mem = load(HOME / "alive.json", {"hosts": {}, "boxes": {}, "units": {}, "said": []})
        self.states = {}
        self.busy = {}
        self.last = {"alive": 0.0, "preempt": {}}
        self.hp = HP()

    def once(self, key, text):
        """News that is told once until the matter is over (forget)."""
        if key not in self.mem["said"]:
            self.mem["said"].append(key)
            news(text)

    def forget(self, key):
        if key in self.mem["said"]:
            self.mem["said"].remove(key)

    # ---- computers ---------------------------------------------------------------------------

    def look(self):
        """The computers' status (fleet's cache keeps this cheap). Gone and back are news."""
        self.states = {}
        for h in fleet.hosts():
            if fleet.is_off(h):
                continue
            up = True
            try:
                self.states[h.name] = (h, fleet.Link(h).status())
            except fleet.Gone:
                up = False
            before = self.mem["hosts"].get(h.name)
            if before is not None and before != up:
                news(f"computer {h.name} is " + ("back" if up else "gone"))
            self.mem["hosts"][h.name] = up

    def removed(self):
        """What was removed of the kept failures (age or size) is never removed silently."""
        for name, (h, st) in self.states.items():
            for line in st.get("removed", []):
                self.once(f"removed {name} {line}", f"removed on {name} what a failed test left: {line}")

    def strays(self):
        """Every few minutes (FLEET_REAP): on each computer, end machines of ours whose run no longer exists."""
        if time.time() - self.last.get("reap", 0) < env_num("FLEET_REAP", 240):
            return
        self.last["reap"] = time.time()
        for name, (h, st) in self.states.items():
            try:
                if h.ssh:
                    ended = json.loads(fleet.Link(h).call("_reap", h.root, str(h.ram or ""), timeout=60))
                else:
                    ended = fleet.reap(fleet.our_places(Path.home() / h.root, h.ram))
            except (fleet.Gone, ValueError):
                continue
            for pid, token in ended:
                news(f"ended a virtual machine left behind on {name}: pid {pid} of run {token}, which is gone")

    def busy_disks(self, work_waits):
        """A disk over 90 % busy for 5 minutes (FLEET_BUSY) while work waits: news, once."""
        span = env_num("FLEET_BUSY", 300)
        for name, (h, st) in self.states.items():
            waiting = work_waits or any(e["state"] == "waiting" for e in st["entries"])
            now = st.get("at", st["now"])
            for mount, (_, busy) in (st.get("disks") or {}).items():
                key = f"{name} {mount}"
                seen = self.busy.setdefault(key, [])
                if seen and now <= seen[-1][0]:
                    continue
                seen.append((now, busy))
                while len(seen) > 2 and now - seen[1][0] >= span:
                    seen.pop(0)
                dt = now - seen[0][0]
                if dt < span:
                    continue
                part = (busy - seen[0][1]) / 1000 / dt
                if part > 0.9 and waiting:
                    self.once(f"disk busy {key}", f"the disk {mount} of {name} has been {100 * min(part, 1):.0f} % busy "
                              f"for {dt / 60:.0f} minutes with work waiting (fleet report)")
                elif part < 0.7:
                    self.forget(f"disk busy {key}")

    def idle(self):
        """Tests wait while a computer does nothing: switched off in fleet, or not connected. Said after FLEET_IDLE
        seconds, and again every hour as long as it is so."""
        waiting = sum(c.get("state") in ("queued", "choosing") for c in fleet.claims())
        since = self.mem.setdefault("idle", {})
        for h in fleet.hosts():
            why = "switched off (fleet on)" if fleet.is_off(h) else "not connected" if h.name not in self.states else None
            if not why or not waiting:
                since.pop(h.name, None)
                continue
            x = since.setdefault(h.name, {"at": time.time(), "said": 0})
            if time.time() - x["at"] >= env_num("FLEET_IDLE", 600) and time.time() - x["said"] >= 3600:
                x["said"] = time.time()
                news(f"IDLE computer {h.name} does nothing while {waiting} tests wait: {why}, for "
                     f"{(time.time() - x['at']) / 60:.0f} minutes")

    def boxes(self):
        """The HP and the MacBook: a connection to port 22 and nothing more, rarely, and not while onbox has them."""
        c = config()
        locks = Path(os.environ.get("FLEET_BOXLOCKS", Path.home() / ".vmslots"))
        locks.mkdir(parents=True, exist_ok=True)
        for name in c["boxes"]:
            box = self.mem["boxes"].setdefault(name, {"at": 0, "fails": 0, "up": None})
            if time.time() - box["at"] < env_num("FLEET_BOXEVERY", 300):
                continue
            with open(locks / f"box-{name}.lock", "a") as lock:
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                except BlockingIOError:
                    continue
                box["at"] = time.time()
                try:
                    socket.create_connection(box_address(name), timeout=5).close()
                    ok = True
                except OSError:
                    ok = False
            box["fails"] = 0 if ok else box["fails"] + 1
            up = True if ok else False if box["fails"] >= 3 else box["up"]
            if box["up"] is not None and up != box["up"]:
                news(f"{name} is " + ("back" if up else "gone (no answer on port 22 three times)"))
            box["up"] = up

    def units(self):
        """Our own services only; three starts an hour at most."""
        for unit in config()["units"]:
            r = subprocess.run(["systemctl", "--user", "is-active", unit], capture_output=True, text=True)
            u = self.mem["units"].setdefault(unit, {"starts": [], "state": ""})
            u["state"] = r.stdout.strip() or "unknown"
            if u["state"] == "active":
                self.forget(f"unit {unit}")
                continue
            u["starts"] = [t for t in u["starts"] if time.time() - t < 3600]
            if len(u["starts"]) >= 3:
                self.once(f"unit {unit}", f"service {unit} is {u['state']} and three starts in an hour didn't keep it up")
                continue
            u["starts"].append(time.time())
            subprocess.run(["systemctl", "--user", "start", unit], capture_output=True)
            news(f"service {unit} was {u['state']}: started it")

    def worker(self):
        """The test worker's server: only said, unless it is a unit in "units"."""
        want = config()["worker"]
        if not want:
            return
        found = False
        for f in Path("/proc").glob("[0-9]*/cmdline"):
            with contextlib.suppress(OSError):
                if want in f.read_bytes().replace(b"\0", b" ").decode(errors="replace"):
                    found = True
                    break
        before = self.mem.get("worker")
        if before is not None and before != found:
            news("the worker server is " + ("running again" if found else "not running"))
        self.mem["worker"] = found

    # ---- the queue ---------------------------------------------------------------------------

    def step_files(self, d, job, step, st):
        base = d / "steps" / f"{step['id']}.{st['tries']}"
        safe = "".join(c if c.isalnum() or c in "._+-" else "_" for c in step["name"])[:60]
        return base, d / "logs" / f"{step['id']}-{safe}.{st['tries']}.txt"

    def reconcile(self, d, job, state):
        """Every step that was started: still alive, finished, or lost."""
        changed = False
        for step in job["steps"]:
            st = state["steps"][step["id"]]
            if st["state"] != "running":
                continue
            fd = lock_free(d / "steps" / f"{step['id']}.lock")
            if fd is None:
                self.silent(d, job, step, st)
                continue
            base, log = self.step_files(d, job, step, st)
            result = load(f"{base}.result")
            os.close(fd)
            changed = True
            if (d / "cancel").exists():
                st.update(state="skipped", note="cancelled")
                continue
            if result is None or result["code"] == 143:      # the computer restarted, or somebody ended it
                if st.get("boot") == BOOT:
                    st["lost"] = st.get("lost", 0) + 1
                st["state"] = "waiting"
                if st.get("lost", 0) >= 3:
                    st.update(state="failed", note="three times it ended without a result")
                news(f"job {job['n']} {job['name']}: {step['name']} ended without a result, "
                     + ("given up" if st["state"] == "failed" else "back in the row"))
                continue
            self.finished(job, state, step, st, result["code"], log)
        return changed

    def finished(self, job, state, step, st, code, log):
        what = f"job {job['n']} {job['name']}: {step['name']}"
        text = log.read_text(errors="replace") if log.exists() else ""
        st.pop("note", None)
        if code == 0:
            st["state"] = "passed"
            if st.get("fails"):
                st["note"] = "passed on the second try"
                news(f"{what} passed on the second try; the first: {log.parent}")
            self.forget(f"nobody {job['n']} {step['id']}")
        elif code == fleet.NOHOST:                      # not a failure: back in the row
            st.update(state="waiting", not_before=time.time() + env_num("FLEET_NOBODY", 120))
            self.once(f"nobody {job['n']} {step['id']}", f"{what} is stuck: no computer can run it now ({log})")
        elif step["kind"] == "test" and not st.get("fails") and "fleet: results:" not in text:
            st.update(state="waiting", fails=1)
        else:
            st.update(state="failed", note=f"exit {code}, {log}")
            news(f"FAILED {what}, exit {code}: {log}")
            if step["kind"] == "build":
                for other in state["steps"].values():
                    if other["state"] == "waiting":
                        other.update(state="skipped", note="not run: the build failed")

    def silent(self, d, job, step, st):
        """A running test without output for long: told once, with a picture if its QEMU can be asked."""
        base, log = self.step_files(d, job, step, st)
        info = load(f"{base}.pid")
        if not info or step["kind"] != "test" or not log.exists():
            return
        claim = next((c for c in fleet.claims() if c["pid"] == info["run"]), None)
        quiet = time.time() - max(log.stat().st_mtime, claim.get("since", 0) if claim else 0)
        key = f"silent {job['n']} {step['id']} {st['tries']}"
        if not claim or claim["state"] != "running" or quiet < env_num("FLEET_SILENT", 600) or key in self.mem["said"]:
            return
        picture = d / "logs" / f"{step['id']}-silent.ppm"
        for pid in fleet.descendants(info["run"]):
            with contextlib.suppress(OSError):
                args = Path(f"/proc/{pid}/cmdline").read_bytes().decode(errors="replace").split("\0")
                for i, a in enumerate(args[:-1]):
                    if a == "-monitor" and args[i + 1].startswith("unix:"):
                        path = args[i + 1][5:].split(",")[0]
                        fleet.screendump(Path(os.readlink(f"/proc/{pid}/cwd")) / path, picture)
        self.once(key, f"job {job['n']} {job['name']}: {step['name']} on {claim['host']} has printed nothing for "
                       f"{quiet:.0f} s" + (f", picture {picture}" if picture.exists() else ""))

    def waiting_steps(self, all_jobs):
        """(prio, number, dir, job, state, step) of every step that could start now."""
        out = []
        for d, job, state in all_jobs:
            build = next((state["steps"][s["id"]] for s in job["steps"] if s["kind"] == "build"), None)
            for s in job["steps"]:
                st = state["steps"][s["id"]]
                if st["state"] != "waiting" or st.get("not_before", 0) > time.time():
                    continue
                if s["kind"] == "test" and build and build["state"] != "passed":
                    continue
                out.append((job["prio"] != "core", job["n"], s["id"], d, job, state, s))
        return sorted(out, key=lambda x: x[:3])

    def start(self, all_jobs):
        """Core first, then in the order the jobs came. fleet does the placing; we only keep enough of it going."""
        free = shutil.disk_usage(HOME).free >> 20
        if free < env_num("FLEET_MINFREE", 2000):
            self.once("disk", f"the disk here is full ({free} MB free): nothing new is started")
            return
        self.forget("disk")
        tests = sum(min(h.places, st["places"]) for h, st in self.states.values()) + 2
        builds = max(1, sum(1 for h, st in self.states.values() if st["memtotal"] >= env_num("FLEET_BUILDMEM", 6000)))
        running = {("build", False): 0, ("build", True): 0, ("test", False): 0, ("test", True): 0}
        for d, job, state in all_jobs:
            for s in job["steps"]:
                if state["steps"][s["id"]]["state"] == "running":
                    running[s["kind"], job["prio"] != "core"] += 1
        for side, n, ident, d, job, state, step in self.waiting_steps(all_jobs):
            kind = step["kind"]
            cap = builds if kind == "build" else tests
            if running[kind, False] + (running[kind, True] if side else 0) >= cap:
                continue
            st = state["steps"][ident]
            fd = lock_free(d / "steps" / f"{ident}.lock")
            if fd is None:
                continue
            try:
                st.update(state="running", tries=st["tries"] + 1, boot=BOOT, since=time.time())
                state["state"] = "running"
                save(d / "state.json", state)            # recorded before it starts
                base, log = self.step_files(d, job, step, st)
                work = Path(job["work"])
                env = dict(os.environ, VM_WHO=job["name"])
                env.pop("VM_PRIO", None)
                if kind == "build":
                    cmd = ["build", "--prio", job["prio"], "--source", str(work / "src"), "--rev", job["rev"],
                           "--out", job["image"], "--log", str(d / "logs" / f"build.{st['tries']}.log")]
                else:
                    cmd = ["run", "--prio", job["prio"], str(work / "src"), job["image"], step["script"], *step["args"]]
                spawn(fd, base, [sys.executable, "-B", str(FLEET), *cmd], log, env)
                running[kind, side] += 1
            finally:
                os.close(fd)

    def cancel(self, d, job, state):
        for step in job["steps"]:
            st = state["steps"][step["id"]]
            if st["state"] == "running":
                base, _ = self.step_files(d, job, step, st)
                info = load(f"{base}.pid")
                if info and lock_free_then_close(d / "steps" / f"{step['id']}.lock") is False:
                    os.kill(info["step"], signal.SIGTERM)
                    continue                              # next round, when it has ended. The others now
            if st["state"] not in TERMINAL:
                st.update(state="skipped", note="cancelled")

    def finish(self, d, job, state):
        """All steps have ended: summary, then the copies go."""
        count = {k: sum(1 for s in state["steps"].values() if s["state"] == k) for k in TERMINAL}
        good = count["passed"] == len(state["steps"])
        state["state"] = "passed" if good else "cancelled" if (d / "cancel").exists() else "failed"
        lines = [f"job {job['n']} {job['name']}: {state['state'].upper()}, commit {job['rev']} of {job['worktree']}",
                 f"{count['passed']} passed, {count['failed']} failed, {count['skipped']} not run"]
        for s in job["steps"]:
            st = state["steps"][s["id"]]
            lines.append(f"{st['state']:7} {s['name']}" + (f"  {st['note']}" if st.get("note") else ""))
        (d / "summary.txt").write_text("\n".join(lines) + "\n")
        save(d / "state.json", state)
        work, image = Path(job["work"]), Path(job["image"])
        src = work / "src"
        if not good and (src / "build").is_dir():          # what failed tests left stays with the job
            with contextlib.suppress(OSError):
                # on the same disk: a move to another one copied 12 GB, and the queue stood still for 4 minutes
                (src / "build").rename(work / "results")
                (d / "results").symlink_to(work / "results")
        if image.is_file():                                # the worktree gets its build, as after any build
            with contextlib.suppress(OSError):
                out = Path(job["worktree"]) / "build" / image.name
                if not out.exists():
                    out.parent.mkdir(exist_ok=True)
                    subprocess.run(["cp", "--sparse=always", "--preserve=timestamps", str(image), str(out)], check=True)
            self.mem.setdefault("cleanup", []).extend(
                {"host": h.name, "tree": tree_key(src), "image": f"{image.stem}-{int(image.stat().st_mtime)}"}
                for h in fleet.hosts() if h.ssh)
        shutil.rmtree(src, ignore_errors=True)
        if good:
            shutil.rmtree(work, ignore_errors=True)
        (HOME / "done").mkdir(exist_ok=True)
        d.rename(HOME / "done" / d.name)
        news(f"finished: job {job['n']} {job['name']} {state['state']} "
             f"({count['passed']} of {len(state['steps'])}), {HOME / 'done' / d.name / 'summary.txt'}")
        self.limit()

    def limit(self):
        """What is kept of failed jobs has an upper limit. Above it we say so; nothing is deleted."""
        work = Path(config()["work"]) / "jobs"
        used = 0
        for f in work.rglob("*") if work.is_dir() else []:
            with contextlib.suppress(OSError):
                used += f.lstat().st_blocks * 512
        self.mem["kept_mb"] = used >> 20
        if used >> 20 > config()["keep_mb"]:
            self.once("keep", f"images of failed jobs take {used >> 20} MB, more than the limit of "
                              f"{config()['keep_mb']} MB: look at {work} and delete what isn't needed")
        else:
            self.forget("keep")

    def cleanup(self):
        """Finished jobs' copies on other computers. One that is away is asked again when it is back."""
        left = []
        for c in self.mem.get("cleanup", []):
            if c["host"] not in self.states:
                left.append(c)
                continue
            h = self.states[c["host"]][0]
            try:
                fleet.Link(h).call("_forget", h.root, c["tree"], c["image"], timeout=60)
            except fleet.Gone:
                left.append(c)
        self.mem["cleanup"] = left

    # ---- standing tests ----------------------------------------------------------------------

    def standing(self, all_jobs):
        base = HOME / "standing"
        s = load(base / "state.json")
        if not s:
            return
        for ident, r in list(s["running"].items()):
            fd = lock_free(base / "run" / f"{ident}.lock")
            if fd is None:
                continue
            os.close(fd)
            result = load(base / "run" / f"{ident}.result")
            log = base / "run" / f"{ident}.txt"
            code = result["code"] if result else None
            if code not in (None, 0, 143, fleet.NOHOST):
                (base / "failed").mkdir(exist_ok=True)
                if log.exists():
                    log.replace(base / "failed" / log.name)
                if r.get("tree"):               # before the next test of this kind writes over it
                    keep_traces(Path(r["tree"]) / "build", r["since"], base / "failed" / ident)
                s["failed"] += 1
                news(f"FAILED standing test {r['what']} (exit {code}): {base / 'failed' / log.name}")
            elif code == 0:
                s["passed"] += 1
            for f in (base / "run").glob(f"{ident}.*"):
                f.unlink(missing_ok=True)
            del s["running"][ident]
            save(base / "state.json", s)
        self.preempt(s)
        if s["off"] or shutil.disk_usage(HOME).free >> 20 < env_num("FLEET_MINFREE", 2000):
            return
        claims = fleet.claims()
        running = {c["pid"] for c in claims if c["state"] == "running"}
        others = [c for c in claims if c["who"] != "standing"]
        # one that copies its image has its place
        waiting = [c for c in claims if c["who"] != "standing" and c["state"] not in ("running", "copying")]
        steps = [x for x in self.waiting_steps(all_jobs) if x[-1]["kind"] == "test"]
        script, args = s["tests"][(s["n"] + 1) % len(s["tests"])]
        for name, (h, st) in self.states.items():
            if steps or fleet.overloaded(st):            # a test of the queue may go anywhere
                continue
            if any(e["state"] == "waiting" and e["who"] != "standing" for e in st["entries"]):
                continue
            if any(fleet.could_run(c, h, st) for c in waiting):
                continue
            mine = {"mem": fleet.memory(script, args), "needs": fleet.needs(script, args),
                    "need": fleet.size_of(" ".join([script, *args]))}
            if not fleet.could_run(mine, h, st) or (h.ssh and fleet.cant(h, script, args)):
                continue
            free = min(h.places, st["places"]) - fleet.places_used(st, h, others, min(h.places, st["places"]), "side")
            # started and not yet on a sheet
            free -= sum(1 for ident, r in s["running"].items()
                        if r.get("host") == name and run_pid(base / "run" / ident) not in running)
            for _ in range(max(0, int(free))):
                self.start_standing(s, name)

    def start_standing(self, s, host):
        base = HOME / "standing"
        s["n"] += 1
        kinds = s["tests"]
        script, args = kinds[s["n"] % len(kinds)]
        args = [a.replace("{seed}", str(1000 + s["n"])) for a in args]
        ident = f"{s['n']:06d}"
        fd = lock_free(base / "run" / f"{ident}.lock")
        what = " ".join([Path(script).name, *args])
        try:
            s["running"][ident] = {"what": what, "since": time.time(), "tree": s["tree"], "host": host}
            save(base / "state.json", s)
            env = dict(os.environ, VM_WHO="standing", FLEET_ONLY=host)
            env.pop("VM_PRIO", None)
            cmd = [sys.executable, "-B", str(FLEET), "run", "--prio", "side", s["tree"], s["image"], script, *args]
            spawn(fd, base / "run" / ident, cmd, base / "run" / f"{ident}.txt", env)
        finally:
            os.close(fd)

    def preempt(self, s):
        """Other work waits for a place that a standing test has: the youngest one there is ended."""
        claims = {c["pid"]: c for c in fleet.claims()}
        for name, (h, st) in self.states.items():
            others = [e for e in st["entries"] if e["state"] == "waiting" and e["who"] != "standing"
                      and e["cmd"].split()[0].rstrip(":") in ("run", "all")]
            if not others or time.time() - self.last["preempt"].get(name, 0) < env_num("FLEET_PREEMPT", 20):
                continue
            mine = []
            for ident, r in s["running"].items():
                info = load(HOME / "standing" / "run" / f"{ident}.pid")
                if info and info["run"] in claims and claims[info["run"]]["host"] == name:
                    mine.append((r["since"], ident, info["step"]))
            if mine:
                _, ident, pid = max(mine)
                with contextlib.suppress(OSError):
                    os.kill(pid, signal.SIGTERM)
                    self.last["preempt"][name] = time.time()

    # ---- rounds ------------------------------------------------------------------------------

    def tick(self):
        with contextlib.suppress(OSError):               # a full disk mustn't stop the round
            save(HOME / "heartbeat", {"pid": os.getpid(), "at": time.time()})
        self.look()
        all_jobs = []
        for d, job, state in jobs():
            before = json.dumps(state)
            self.reconcile(d, job, state)
            if (d / "cancel").exists():
                self.cancel(d, job, state)
            if json.dumps(state) != before:
                save(d / "state.json", state)
            if all(s["state"] in TERMINAL for s in state["steps"].values()):
                self.finish(d, job, state)
            else:
                all_jobs.append((d, job, state))
        self.start(all_jobs)
        self.standing(all_jobs)
        try:
            self.hp.tick(self.states, sum(x[6]["kind"] == "test" for x in self.waiting_steps(all_jobs)))
        except (OSError, ValueError, KeyError, TypeError) as e:     # the queue goes on without it
            self.once(f"hp {type(e).__name__}", f"fleet serve can't look after the HP: {type(e).__name__}: {e}")
        if time.time() - self.last["alive"] >= env_num("FLEET_ALIVE", 60):
            self.last["alive"] = time.time()
            self.idle()
            self.busy_disks(bool(self.waiting_steps(all_jobs))
                            or any(c.get("state") in ("queued", "choosing") for c in fleet.claims()))
            self.removed()
            self.strays()
            self.boxes()
            self.units()
            self.worker()
            self.cleanup()
        save(HOME / "alive.json", self.mem)

    def serve(self):
        HOME.mkdir(parents=True, exist_ok=True)
        lock = open(HOME / "serve.lock", "a")
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            sys.exit("fleet serve: one is running already")
        signal.signal(signal.SIGCHLD, signal.SIG_DFL)
        while True:
            try:
                self.tick()
            except Exception as e:                       # a full disk, an odd file: said, and on with the next round
                print(f"fleet serve: {type(e).__name__}: {e}", file=sys.stderr, flush=True)
                with contextlib.suppress(OSError):
                    self.once(f"error {type(e).__name__}", f"fleet serve has trouble: {type(e).__name__}: {e}")
            with contextlib.suppress(ChildProcessError):
                while os.waitpid(-1, os.WNOHANG)[0]:
                    pass
            time.sleep(env_num("FLEET_TICK", 5))


def lock_free_then_close(path):
    fd = lock_free(path)
    if fd is None:
        return False
    os.close(fd)
    return True


def run_pid(base):
    info = load(f"{base}.pid")
    return info["run"] if info else None


def tree_key(tree):
    return f"{tree.name}-{hashlib.sha256(str(tree).encode()).hexdigest()[:6]}"


def box_address(name):
    given = os.environ.get("FLEET_BOXADDR")
    if given:
        return tuple(json.loads(given)[name])
    out = subprocess.run(["ssh", "-G", name], capture_output=True, text=True, stdin=subprocess.DEVNULL).stdout
    conf = dict(line.split(" ", 1) for line in out.splitlines() if " " in line)
    return conf.get("hostname", name), int(conf.get("port", 22))


def alive_daemon():
    b = load(HOME / "heartbeat")
    return bool(b) and time.time() - b["at"] < 120 and Path(f"/proc/{b['pid']}").exists()


UNIT = """[Unit]
Description=CalicOS test fleet: queue, builds, computers
After=network.target

[Service]
ExecStart=/usr/bin/python3 -B %h/bin/fleet serve
# a restart of the service leaves running builds and tests alone
KillMode=process
Restart=always
RestartSec=10
Nice=5

[Install]
WantedBy=default.target
"""


def cmd_serve(argv):
    if argv == ["--install"]:
        unit = Path.home() / ".config/systemd/user/fleet-serve.service"
        unit.parent.mkdir(parents=True, exist_ok=True)
        unit.write_text(UNIT)
        print(f"wrote {unit}, not started. To start it: systemctl --user daemon-reload && "
              "systemctl --user enable --now fleet-serve")
        return 0
    Service().serve()


# ---- status, news, standing -----------------------------------------------------------------

def cmd_status(argv):
    mem = load(HOME / "alive.json", {})
    lines = ["service: " + ("running" if alive_daemon() else "NOT RUNNING")]
    rates = fleet.write_rates(fleet.disk_log(time.time() - 3600))
    left = []
    for h, st, why in fleet.gather(fleet.POLL):
        if st is None:
            lines.append(f"{h.name}: " + ("switched off" if why == "off" else "not connected"))
            continue
        run, wait = fleet.counts(st)
        if st.get("kept_mb", 0) >= 1:
            left.append(f"{h.name} {st['kept_mb']} MB")
        lines.append(f"{h.name}: {len(run)}/{min(h.places, st['places'])} run, {len(wait)} wait, load {st['load']:.1f}, "
                     f"{st['disk'] // 1024} GB free" +
                     "".join(f", {gb:.0f} GB/h written to {mount}" for (name, mount), (gb, _) in sorted(rates.items())
                             if name == h.name and gb >= 1))
    lines = lines[:6]
    boxes = [f"{n} " + {True: "up", False: "GONE", None: "?"}[b["up"]] for n, b in mem.get("boxes", {}).items()]
    units = [f"{n} {u['state']}" for n, u in mem.get("units", {}).items()]
    if "worker" in mem:
        units.append("worker " + ("running" if mem["worker"] else "NOT RUNNING"))
    if boxes or units:
        lines.append(", ".join(boxes + units))
    if hpswitch.config():
        st = load(HOME / "hp" / "state.json", {})
        lines.append(st.get("line") if hp_mode()[0] != "off" and st.get("line") else
                     "hp: changing by itself is switched off (fleet hp auto)")
    queue = jobs()
    lines.append(f"queue: {len(queue)} jobs")
    s = load(HOME / "standing" / "state.json")
    last = []
    if s:
        last.append(f"standing: {'off' if s['off'] else str(len(s['running'])) + ' running'}, {s['passed']} passed, "
                    f"{s['failed']} failed")
    if left:
        last.append("kept of failed tests: " + ", ".join(left))
    if mem.get("kept_mb", 0) > config()["keep_mb"]:
        last.append(f"kept images: {mem['kept_mb']} MB, OVER the limit")
    with contextlib.suppress(OSError):
        last.append(f"news: {len((HOME / 'news.txt').read_text().splitlines())} lines unread (fleet news)")
    room = 15 - len(lines) - len(last)
    rows = []
    for d, job, state in queue:
        st = [x["state"] for x in state["steps"].values()]
        stuck = sum(1 for x in state["steps"].values() if x.get("not_before", 0) > time.time())
        rows.append(f"  {job['n']} {job['name']} {job['prio']}: {st.count('passed')}/{len(st)} passed, "
                    f"{st.count('running')} running, {st.count('failed')} failed" + (f", {stuck} STUCK" if stuck else ""))
    if len(rows) > room:
        rows = rows[:room - 1] + [f"  and {len(rows) - room + 1} jobs more (fleet queue)"]
    print("\n".join((lines + rows + last)[:15]))
    return 0


def cmd_news(argv):
    with fleet.locked(HOME / "news.lock"):
        try:
            text = (HOME / "news.txt").read_text()
        except FileNotFoundError:
            text = ""
        print(text or "nothing new\n", end="")
        with open(HOME / "news.old", "a") as f:
            f.write(text)
        (HOME / "news.txt").unlink(missing_ok=True)
    return 0


# Script, arguments; {seed} is new every time
STANDING = [["tools/tests/shell_fuzz.py", ["--seed", "{seed}"]], ["tools/tests/storage_vm.py", []],
            ["tools/tests/calls_fuzz_vm.py", ["--seed", "{seed}"]], ["tools/tests/clock_vm.py", []],
            ["tools/tests/shell_fuzz.py", ["--seed", "{seed}"]], ["tools/tests/disk_error_vm.py", []]]


def keep_traces(build, since, to, biggest=8 << 20, most=200 << 20):
    """What a failed standing test left (pictures, serial logs): files written since it began, without disk images.
    Tests that ran beside it may have files among them."""
    total = 0
    for folder, _, names in os.walk(build):
        for name in names:
            f = Path(folder) / name
            try:
                st = f.lstat()
                if not stat.S_ISREG(st.st_mode) or st.st_mtime < since or st.st_size > biggest or total + st.st_size > most:
                    continue
                dst = to / f.relative_to(build)
                dst.parent.mkdir(parents=True, exist_ok=True)
                subprocess.run(["cp", "--sparse=always", "--preserve=timestamps", str(f), str(dst)], check=True)
                total += st.st_size
            except OSError:                     # gone meanwhile
                continue
    return total


def cmd_standing(argv):
    base = HOME / "standing"
    s = load(base / "state.json") or {"n": 0, "running": {}, "passed": 0, "failed": 0, "off": True}
    if argv == ["off"]:
        s["off"] = True
        save(base / "state.json", s)
        print("standing tests off; the ones running end by themselves")
        return 0
    if len(argv) != 2:
        sys.exit("fleet standing WORKTREE IMAGE | off")
    tree = Path(argv[0]).resolve()
    rev = committed(tree)
    image = Path(argv[1])
    image = fleet.Run.check_image(image if image.is_absolute() else tree / image)
    new = Path(config()["work"]) / "standing" / f"{rev}-{random.randrange(10 ** 6):06d}"
    export(tree, new / "src")
    subprocess.run(["cp", "--sparse=always", "--preserve=timestamps", str(image), str(new / image.name)], check=True)
    tests = [t for t in STANDING if (new / "src" / t[0]).is_file()]
    if not tests:
        sys.exit("fleet standing: none of the standing tests is in this tree")
    old = s.get("dir")
    s.update(off=False, dir=str(new), tree=str(new / "src"), image=str(new / image.name), tests=tests)
    save(base / "state.json", s)
    if old and not s["running"]:
        shutil.rmtree(old, ignore_errors=True)
    print(f"standing tests on, {rev}: {len(tests)} kinds" + ("" if alive_daemon() else "; NOTE: fleet serve isn't running"))
    return 0


def main(cmd, argv):
    return {"build": cmd_build, "add": cmd_add, "queue": cmd_queue, "cancel": cmd_cancel, "serve": cmd_serve,
            "status": cmd_status, "news": cmd_news, "standing": cmd_standing, "_step": cmd_step, "hp": cmd_hp,
            "_hp": hpswitch.main}[cmd](argv)
