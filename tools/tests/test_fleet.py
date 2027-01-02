"""test_fleet.py: tools/fleet.py with made-up computers. A fake ssh runs the "other computer" in a folder of its
own, with its own sheet. No virtual machine is started, nothing leaves this computer.
python3 -B -m unittest tools.tests.test_fleet     (about a minute)"""
import base64
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import fleet  # noqa: E402
import gate  # noqa: E402

FAKE_SSH = r'''#!/usr/bin/env python3
import os, signal, subprocess, sys, time
a = sys.argv[1:]
while a and a[0] in ("-o", "-l"):
    a = a[2:]
host, cmd = a[0], " ".join(a[1:])
home = os.path.join(os.environ["FAKE"], host)
if os.path.exists(os.path.join(home, "down")):
    sys.exit(255)
env = dict(os.environ, HOME=home)
env.pop("VMSLOT_DIR", None)
if os.path.exists(os.path.join(home, "env")):
    env.update(l.split("=", 1) for l in open(os.path.join(home, "env")).read().split())
p = subprocess.Popen(["sh", "-c", cmd], cwd=home, env=env, start_new_session=True)
while p.poll() is None:
    if os.path.exists(os.path.join(home, "vanish")):
        os.rename(os.path.join(home, "vanish"), os.path.join(home, "down"))
        os.killpg(p.pid, signal.SIGKILL)
        sys.exit(255)
    time.sleep(0.05)
sys.exit(p.returncode if p.returncode >= 0 else 255)
'''

# How long a test waits before it calls something hung. Far more than it takes, also on a computer that is very busy
PATIENCE = 300

# Somebody's command that holds a place until $0 says so: $1 is a file that must appear, or a sheet on which someone
# must be waiting. A fixed time would be too short on a loaded computer and too long on a free one
HOLD = ('n=0; until [ -f "$1" ] || grep -qs "^[^|]*|waiting|[^|]*|[^|]*|run" "$1"/sheet/[0-9]* || [ $n -ge 6000 ]; '
        'do sleep 0.05; n=$((n+1)); done')

# The "test" of the made-up worktree: IMAGE [sleep=S] [fail-on=NAME] [vanish=NAME] [result] [say=WORD]
TEST = r'''import os, sys, time
from pathlib import Path
here = Path.home().name
opt = dict(a.split("=", 1) if "=" in a else (a, "") for a in sys.argv[2:])
where = here if here in ("box", "other") else "here"
assert Path(sys.argv[1]).read_text() == "IMAGE"
print("running on", where, flush=True)
Path("build/res").mkdir(parents=True, exist_ok=True)
Path("build/res/where").write_text(where)
if opt.get("vanish") == where:
    (Path.home() / "vanish").touch()
    time.sleep(30)
time.sleep(float(opt.get("sleep", 0)))
Path("build/res/end").write_text(where)
if opt.get("fail-on") in (where, "all"):
    print("  FAIL    something on", where)
    sys.exit(3)
print("passed on", where)
'''


class Made(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.t = Path(self.tmp.name)
        for d in ("fake/box", "fake/other", "work/tools", "work/build", "home", "me"):
            (t / d).mkdir(parents=True)
        (t / "ssh").write_text(FAKE_SSH)
        (t / "ssh").chmod(0o755)
        (t / "work/t.py").write_text(TEST)
        (t / "work/build/i.raw").write_text("IMAGE")
        self.hosts(box=1)
        self.env = dict(os.environ, FLEET_HOSTS=str(t / "hosts.json"), FLEET_HOME=str(t / "home"), FLEET_POLL="0.3",
                        FLEET_SSH=str(t / "ssh"), FAKE=str(t / "fake"), VMSLOT_DIR=str(t / "sheet"), VM_WHO="trial",
                        HOME=str(t / "me"), FLEET_MEMWAIT="1", FLEET_MINDISK="1")
        for k in ("VM_LIMIT", "VM_PRIO", "VMSLOT_HELD", "FLEET_CANT"):
            self.env.pop(k, None)
        (t / "sheet").mkdir()
        (t / "sheet/places").write_text("1\n")
        self.started = []

    def tearDown(self):
        for p in self.started:
            if p.poll() is None:
                p.terminate()
            p.communicate(timeout=PATIENCE)
        self.tmp.cleanup()

    def hosts(self, **others):
        h = [{"name": "here", "places": 1}]
        h += [{"name": n, "ssh": n, "root": "calicos", "places": p, "retry": 60} for n, p in others.items()]
        (self.t / "hosts.json").write_text(json.dumps(h))

    def start(self, *a, opts=(), **env):
        p = subprocess.Popen([sys.executable, "-B", str(TOOLS / "fleet.py"), "run", "--mem", "1", *opts,
                              str(self.t / "work"), "build/i.raw", "t.py", *a], env=dict(self.env, **env),
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        self.started.append(p)
        return p

    def end(self, p):
        out, err = p.communicate(timeout=PATIENCE)
        return p.returncode, out, err

    def run_(self, *a, **k):
        return self.end(self.start(*a, **k))

    def occupy(self, seconds=None, sheet=None, until=None):
        """A job of someone else's on a sheet, as with vmslot. It ends after "seconds", or when the file "until" is
        there, or, with neither, as soon as another job waits for its place: then the tested job has seen it taken."""
        sheet = sheet or self.t / "sheet"
        command = ["sleep", str(seconds)] if seconds else ["bash", "-c", HOLD, "hold", str(until or sheet)]
        p = subprocess.Popen(["bash", str(TOOLS / "vmslot.sh"), "run", *command],
                             env=dict(self.env, VMSLOT_DIR=str(sheet)))
        self.started.append(p)
        self.wait_for(lambda: any(e["state"].startswith("place-") for e in
                                  fleet.sheet_entries(Path(sheet))))
        p.communicate = lambda timeout=None: p.wait(timeout)
        return p

    def wait_for(self, what, seconds=PATIENCE):
        end = time.time() + seconds
        while not what():
            self.assertLess(time.time(), end, "waited too long")
            time.sleep(0.05)

    def box_runs(self):
        return [e for e in fleet.sheet_entries(self.t / "fake/box/.vmslots") if e["state"].startswith("place-")]

    # ---- the whole tool --------------------------------------------------------------------

    def test_unit_tests_take_no_place(self):
        (self.t / "work/tools/tests").mkdir()
        (self.t / "work/tools/tests/units.py").write_text("import sys\nprint('ran', sys.argv[1])\nsys.exit(3)\n")
        self.occupy(PATIENCE)
        p = subprocess.run([sys.executable, "-B", str(TOOLS / "fleet.py"), "run", str(self.t / "work"), "build/i.raw",
                            "tools/tests/units.py"], env=self.env, capture_output=True, text=True, timeout=PATIENCE)
        self.assertEqual((p.returncode, p.stdout), (3, "ran build/i.raw\n"), p.stderr)
        self.assertEqual(gate.judge(p.returncode, p.stdout + p.stderr)[0], "here")

    def test_here_when_free(self):
        r, out, err = self.run_()
        self.assertEqual((r, "passed on here" in out), (0, True), err)
        self.assertEqual(list(self.t.glob("fake/box/calicos/w/*")), [])    # nothing copied there

    def test_other_computer_when_here_is_full(self):
        self.occupy(PATIENCE)
        r, out, err = self.run_("say=a b'c")
        self.assertEqual((r, out), (0, "running on box\npassed on box\n"), err)
        self.assertIn("done: exit 0 on box", err)
        self.assertEqual(list((self.t / "fake/box/calicos/j").glob("[0-9]*")), [])
        self.assertFalse((self.t / "work/build/res").exists())          # passed: nothing fetched
        self.assertEqual((self.t / "fake/box/.vmslots/places").read_text(), "1\n")

    def test_failure_elsewhere_is_repeated_here(self):
        self.occupy()
        (self.t / "work/build/res").mkdir()
        (self.t / "work/build/res/earlier").write_text("someone's")       # stays where it is
        r, out, err = self.run_("fail-on=box")
        self.assertEqual(r, 0, err)
        self.assertIn("FAIL    something on box", out)
        self.assertIn("passed on here", out)
        self.assertIn("once more on another computer", err)
        self.assertIn("box exit 3, here exit 0", err)
        self.assertEqual((self.t / "work/build/res.on-box/where").read_text(), "box")
        self.assertEqual((self.t / "work/build/res/where").read_text(), "here")
        self.assertEqual((self.t / "work/build/res/earlier").read_text(), "someone's")
        self.assertFalse((self.t / "work/build/res.on-box/earlier").exists())

    def test_repeated_elsewhere_while_this_computer_is_taken(self):
        self.hosts(box=1, other=1)
        blocker = self.occupy(12)
        r, out, err = self.run_("fail-on=box")
        self.assertIn("passed on other", out)                          # the repeat didn't wait for this computer
        self.assertIn("once more on here, which decides", err)
        self.assertIn("box exit 3, other exit 0, here exit 0", err)
        self.assertEqual(r, 0, err)
        blocker.wait()

    def test_two_failures_elsewhere_never_wait_for_this_computer(self):
        self.hosts(box=1, other=1)
        p = subprocess.Popen(["bash", str(TOOLS / "vmslot.sh"), "all", "sleep", str(PATIENCE)], env=dict(self.env, VMSLOT_TRIAL="1"))
        self.started.append(p)
        self.wait_for(lambda: any(e["state"] == "all" for e in fleet.sheet_entries(self.t / "sheet")))
        p.communicate = lambda timeout=None: p.wait(timeout)
        r, out, err = self.run_("fail-on=all")
        self.assertEqual((r, out.count("running on")), (3, 2), err)
        self.assertIsNone(p.poll())

    def test_the_list_says_why_a_run_waits_here(self):
        self.occupy(15)
        p = self.start("sleep=0", opts=("--here",))
        self.wait_for(lambda: "[--here] " in subprocess.run(
            [sys.executable, "-B", str(TOOLS / "fleet.py"), "list"], env=self.env, capture_output=True,
            text=True).stdout)
        self.assertEqual(self.end(p)[0], 0)

    def test_what_comes_back_stays_sparse_and_within_the_limit(self):
        src, dst = self.t / "left", self.t / "back"
        (src / "d").mkdir(parents=True)
        with open(src / "d/disk.bin", "wb") as f:           # 1 GB long, 4 KB used
            f.write(b"x")
            f.truncate(1 << 30)
        (src / "log").write_text("log")
        (src / "big").write_bytes(b"y" * (3 << 20))
        os.environ["FLEET_FETCH_MAX"] = "2"
        try:
            self.assertEqual(fleet.sparse_copy(src, dst), ["big"])
        finally:
            del os.environ["FLEET_FETCH_MAX"]
        self.assertEqual((dst / "log").read_text(), "log")
        self.assertEqual((dst / "d/disk.bin").stat().st_size, 1 << 30)
        self.assertLess((dst / "d/disk.bin").stat().st_blocks * 512, 1 << 20)
        self.assertFalse((dst / "big").exists())

    def test_what_is_too_big_stays_on_the_other_computer(self):
        (self.t / "work/big.py").write_text(
            "import sys\nfrom pathlib import Path\nd = Path(__file__).parent / 'build/left'\n"
            "d.mkdir(parents=True, exist_ok=True)\n(d / 'log').write_text('log')\n"
            "(d / 'big').write_bytes(b'y' * (3 << 20))\n"
            "sys.exit(Path.home().name == 'box')\n")
        self.occupy()
        p = subprocess.run([sys.executable, "-B", str(TOOLS / "fleet.py"), "run", "--mem", "1", str(self.t / "work"),
                            "build/i.raw", "big.py"], env=dict(self.env, FLEET_FETCH_MAX="2"), capture_output=True,
                           text=True, timeout=PATIENCE)
        self.assertIn("left/big not brought back", p.stdout + p.stderr)
        back = self.t / "work/build/left.on-box"
        self.assertEqual(sorted(f.name for f in back.iterdir()), ["log"])
        self.assertEqual(len(list((self.t / "fake/box/calicos/kept").glob("*/build/left/big"))), 1)

    def in_memory(self, *a, **env):
        """A test with a working folder of its own. It writes a log and a disk into build/left."""
        (self.t / "work/tools/w.py").write_text(
            "import sys\nfrom pathlib import Path\nROOT = Path(__file__).resolve().parents[1]\n"
            "d = ROOT / 'build/left'\nd.mkdir(parents=True)\n(d / 'log').write_text('log')\n"
            "(d / 'disk.raw').write_bytes(b'x' * 4096)\nimport time\n(d / 'gone').write_bytes(b'x' * (5 << 20))\n"
            "time.sleep(1)\n(d / 'gone').unlink()\nprint('IN', ROOT)\nprint((ROOT / 'src/s').read_text())\n"
            "sys.exit(int(sys.argv[2]))\n")
        (self.t / "work/src").mkdir(exist_ok=True)
        (self.t / "work/src/s").write_text("source")
        (self.t / "hosts.json").write_text(json.dumps([{"name": "here", "places": 1, "ram": str(self.t / "ram")}]))
        p = subprocess.run([sys.executable, "-B", str(TOOLS / "fleet.py"), "run", "--mem", "1", str(self.t / "work"),
                            "build/i.raw", "tools/w.py", *a],
                           env=dict(self.env, FLEET_RAMKEEP="1", FLEET_RAMFIRST="1", FLEET_MEASURE="0.2", **env), capture_output=True,
                           text=True, timeout=PATIENCE)
        self.assertEqual(list((self.t / "ram").glob("jobs/*")), [], p.stderr)
        self.assertEqual(list((self.t / "ram").glob("reserved/*")), [])
        self.assertEqual(list((self.t / "home/work").iterdir()), [])
        return p

    def test_a_test_works_in_memory_and_brings_back_only_the_small_things(self):
        p = self.in_memory("0")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn(f"IN {self.t / 'ram/jobs'}", p.stdout)
        self.assertIn("source", p.stdout)
        self.assertEqual([f.name for f in (self.t / "work/build/left").iterdir()], ["log"])
        self.assertFalse((self.t / "home/failed").exists())

    def test_what_a_failed_test_left_moves_to_the_large_disk(self):
        p = self.in_memory("3")
        self.assertEqual(p.returncode, 3, p.stdout + p.stderr)
        kept = next((self.t / "home/failed").iterdir())
        self.assertEqual(sorted(f.name for f in (kept / "left").iterdir()), ["disk.raw", "log"])
        self.assertIn(str(kept), p.stderr)
        self.assertEqual([f.name for f in (self.t / "work/build/left").iterdir()], ["log"])

    def test_without_room_in_memory_a_test_works_on_the_large_disk(self):
        p = self.in_memory("0", FLEET_RAMMAX="0")
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn(f"IN {self.t / 'home/work'}", p.stdout)
        self.assertGreaterEqual(json.loads((self.t / "home/sizes.json").read_text())["tools/w.py"], 5)   # the most

    def test_what_failures_left_has_an_age_and_a_size_limit(self):
        top = self.t / "failed"
        for name, mb, age in (("new", 2, 0), ("older", 2, 1), ("ancient", 0, 5)):
            (top / name).mkdir(parents=True)
            (top / name / "f").write_bytes(b"x" * (mb << 20))
            then = time.time() - age * 86400
            os.utime(top / name, (then, then))
        mb, removed = fleet.prune(top, days=3, gb=3 / 1024)
        self.assertEqual([d.name for d in top.iterdir()], ["new"])
        self.assertEqual(mb, 2)
        self.assertEqual(len(removed), 2, removed)
        self.assertEqual(fleet.prune(top, days=3, gb=0)[0], 2)           # the newest stays

    def memory_box(self, ramkeep, code=0, **env):
        """The other computer keeps its tests in memory only. This one's only place is taken."""
        (self.t / "work/tools/m.py").write_text(
            "import os, sys, time\nfrom pathlib import Path\nROOT = Path(__file__).resolve().parents[1]\n"
            "d = ROOT / 'build/left'\nd.mkdir(parents=True)\n(d / 'log').write_text('log')\n"
            "(d / 'disk.raw').write_bytes(b'x' * (5 << 20))\ntime.sleep(float(sys.argv[3]))\n"
            "print('IN', ROOT, os.environ.get('TMPDIR'), flush=True)\nsys.exit(Path.home().name == 'box' and int(sys.argv[2]))\n")
        (self.t / "hosts.json").write_text(json.dumps([{"name": "here", "places": 1},
            {"name": "box", "ssh": "box", "root": "calicos", "places": 1, "ram": str(self.t / "ram"),
             "ramkeep": ramkeep, "ramonly": True}]))
        self.occupy(15)
        return subprocess.run([sys.executable, "-B", str(TOOLS / "fleet.py"), "run", "--mem", "1", str(self.t / "work"),
                               "build/i.raw", "tools/m.py", str(code), env.pop("SECONDS", "1")],
                              env=dict(self.env, FLEET_RAMFIRST="1", FLEET_MEASURE="0.2", **env), capture_output=True,
                              text=True, timeout=90)

    def test_on_a_computer_that_keeps_tests_in_memory(self):
        p = self.memory_box(1, code=3)
        self.assertIn(f"IN {self.t / 'ram/jobs'}", p.stdout)
        self.assertIn("/tmp\n", p.stdout)
        self.assertEqual([f.name for f in (self.t / "work/build/left.on-box").iterdir()], ["log"])
        self.assertFalse((self.t / "ram").exists(), p.stderr)                    # nothing stays there
        self.assertEqual(list((self.t / "fake/box/calicos/j").glob("*.where")), [])
        self.assertFalse((self.t / "fake/box/.fleet/sizes.json").exists())
        self.assertGreaterEqual(json.loads((self.t / "home/sizes.json").read_text())["tools/m.py"], 5)

    def test_it_gets_no_test_that_would_not_fit_in_memory(self):
        p = self.memory_box(10 ** 9)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("done: exit 0 on here", p.stdout + p.stderr)
        self.assertFalse((self.t / "fake/box/calicos/j").exists())              # nothing was even sent

    def test_a_test_ends_cleanly_when_memory_gets_short_there(self):
        p = self.memory_box(1, SECONDS="6", FLEET_RAMFLOOR=str(10 ** 9))
        self.assertIn("memory got short", p.stdout + p.stderr)
        self.assertIn("done: exit 0 on here", p.stdout + p.stderr)
        self.assertFalse((self.t / "ram").exists(), p.stderr)

    def test_a_caller_started_before_an_update_still_gets_its_test_run(self):
        """The file a job runs is read when it starts, the caller's when it began: keys may be missing."""
        (self.t / "work/tools").mkdir(exist_ok=True)
        (self.t / "sheet/places").write_text("1\n")
        spec = {"token": "1-2", "who": "t", "prio": "core", "mem": 1, "nice": 0, "key": "t.py",
                "ram": str(self.t / "ram"), "source": str(self.t / "work"), "dir": str(self.t / "home/work/1-2"),
                "sheet": str(self.t / "sheet"), "argv": ["python3", "-c", "print('ran')"]}
        p = subprocess.run([sys.executable, "-B", str(TOOLS / "fleet.py"), "_job",
                            base64.b64encode(json.dumps(spec).encode()).decode()], env=self.env, input="",
                           capture_output=True, text=True, timeout=60)
        self.assertNotIn("Traceback", p.stderr)

    def alive(self, pid):
        try:
            return Path(f"/proc/{pid}/stat").read_text().rsplit(") ", 1)[1][0] != "Z"
        except OSError:
            return False

    def test_what_a_run_leaves_behind_is_ended(self):
        (self.t / "work/left.py").write_text(
            "import subprocess, sys\n"
            "p = subprocess.Popen(['sleep', '60'], start_new_session=True, stdin=subprocess.DEVNULL,\n"
            "                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n"
            "open(sys.argv[2], 'w').write(str(p.pid))\n"
            "raise RuntimeError('the test breaks and forgets its machine')\n")
        for name, opts in (("here", ("--here",)), ("box", ())):
            if name == "box":
                self.occupy(15)
            p = subprocess.run([sys.executable, "-B", str(TOOLS / "fleet.py"), "run", "--mem", "1", *opts,
                                str(self.t / "work"), "build/i.raw", "left.py", str(self.t / f"pid-{name}")],
                               env=self.env, capture_output=True, text=True, timeout=90)
            self.assertIn("ended what the run left behind here: sleep", p.stdout + p.stderr)
            self.assertFalse(self.alive(int((self.t / f"pid-{name}").read_text())), name)

    def test_only_our_machines_without_a_run_are_ended(self):
        def machine(*args):
            p = subprocess.Popen(["qemu-system-x86_64", "-c", "import time; time.sleep(60)", *args],
                                 executable=sys.executable)
            self.started.append(p)
            return p
        stray = machine(f"file={self.t}/fake/box/calicos/j/123-456/build/x/disk.raw")
        looked_after = machine(f"file={self.t}/fake/box/calicos/j/77-88/build/x/disk.raw")
        other = machine("file=/data/vms/windows/disk.qcow2", f"{self.t}/elsewhere/j/1-2/x")
        job = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(60)", "_job",
                                base64.b64encode(json.dumps({"token": "77-88"}).encode()).decode()])
        self.started.append(job)
        time.sleep(0.5)
        ended = fleet.reap(fleet.our_places(self.t / "fake/box/calicos", "/dev/shm/calicos"))
        self.assertEqual(ended, [(stray.pid, "123-456")])
        self.assertEqual(stray.wait(timeout=10), -9)
        self.assertIsNone(looked_after.poll())
        self.assertIsNone(other.poll())

    def test_failing_on_both_computers_ends_there(self):
        self.hosts(box=1, other=1)
        p = subprocess.Popen(["bash", str(TOOLS / "vmslot.sh"), "all", "sleep", str(PATIENCE)], env=dict(self.env, VMSLOT_TRIAL="1"))
        self.started.append(p)
        self.wait_for(lambda: any(e["state"] == "all" for e in fleet.sheet_entries(self.t / "sheet")))
        p.communicate = lambda timeout=None: p.wait(timeout)
        r, out, err = self.run_("fail-on=all")
        self.assertEqual((r, out.count("running on")), (3, 2), err)

    def test_failure_here_is_not_repeated(self):
        r, out, err = self.run_("fail-on=all")
        self.assertEqual((r, out.count("running on")), (3, 1), err)

    def test_vanished_computer(self):
        self.occupy()
        r, out, err = self.run_("vanish=box")
        self.assertEqual(r, 0, err)
        self.assertIn("the computer vanished", err)
        self.assertIn("passed on here", out)

    def test_unreachable_computer_is_left_alone(self):
        (self.t / "fake/box/down").touch()
        self.occupy()
        r, out, err = self.run_()
        self.assertEqual((r, "passed on here" in out), (0, True), err)
        (self.t / "fake/box/down").unlink()
        self.occupy()
        r, out, err = self.run_()                                         # within "retry": not asked again
        self.assertIn("passed on here", out)

    def test_short_of_room_goes_elsewhere(self):
        (self.t / "fake/box/env").write_text("FLEET_MINDISK=999999999\n")
        self.occupy()
        r, out, err = self.run_()
        self.assertEqual((r, "passed on here" in out), (0, True), err)
        self.assertIn("box is short of room", err)

    def test_waiting_job_moves_to_a_place_that_frees(self):
        self.occupy(PATIENCE)
        (self.t / "fake/box/.vmslots").mkdir()
        (self.t / "fake/box/.vmslots/places").write_text("1\n")
        theirs = self.occupy(3, self.t / "fake/box/.vmslots")
        a = self.start("sleep=1")
        r, out, err = self.end(a)
        self.assertEqual((r, "passed on box" in out), (0, True), err)
        self.assertIsNotNone(theirs.poll())

    def test_switched_off(self):
        subprocess.run([sys.executable, str(TOOLS / "fleet.py"), "off", "box"], env=self.env, check=True)
        self.occupy()
        r, out, err = self.run_()
        self.assertIn("passed on here", out)
        self.assertFalse((self.t / "fake/box/calicos").exists())

    def test_switched_off_while_queued(self):
        (self.t / "fake/box/.vmslots").mkdir()
        (self.t / "fake/box/.vmslots/places").write_text("1\n")
        self.occupy(until=self.t / "go")
        self.occupy(PATIENCE, self.t / "fake/box/.vmslots")
        self.occupy_waiting()                                             # here has the longer queue
        a = self.start()
        self.wait_for(lambda: any(e["state"] == "waiting" for e in
                                  fleet.sheet_entries(self.t / "fake/box/.vmslots")))
        subprocess.run([sys.executable, str(TOOLS / "fleet.py"), "off", "box"], env=self.env, check=True)
        (self.t / "go").touch()
        r, out, err = self.end(a)
        self.assertEqual((r, "passed on here" in out), (0, True), err)

    def test_switched_on_while_queued(self):
        on = [sys.executable, str(TOOLS / "fleet.py")]
        subprocess.run([*on, "off", "box"], env=self.env, check=True)
        self.occupy(PATIENCE)
        a = self.start()
        self.wait_for(lambda: any(e["state"] == "waiting" for e in fleet.sheet_entries(self.t / "sheet")))
        subprocess.run([*on, "on", "box"], env=self.env, check=True)
        r, out, err = self.end(a)
        self.assertEqual((r, "passed on box" in out), (0, True), err)

    def test_memory_limit_of_a_computer(self):
        hosts = json.loads((self.t / "hosts.json").read_text())
        hosts[1]["cap"] = 321
        (self.t / "hosts.json").write_text(json.dumps(hosts))
        (self.t / "bin").mkdir(exist_ok=True)
        fake = self.t / "bin/systemd-run"                                 # says its limits, then runs the command
        fake.write_text('#!/bin/bash\necho "limits $*" >&2\nwhile [ "$1" != nice ] && [ "$1" != bash ]; do shift; done\nexec "$@"\n')
        fake.chmod(0o755)
        self.occupy(PATIENCE)
        r, out, err = self.run_(PATH=f"{self.t / 'bin'}:{os.environ['PATH']}")
        self.assertEqual((r, "passed on box" in out, "MemoryMax=321M" in err), (0, True, True), err)

    def occupy_waiting(self):
        p = subprocess.Popen(["bash", str(TOOLS / "vmslot.sh"), "run", "true"], env=self.env)
        self.started.append(p)
        p.communicate = lambda timeout=None: p.wait(timeout)
        self.wait_for(lambda: any(e["state"] == "waiting" for e in fleet.sheet_entries(self.t / "sheet")))

    def test_cant_run_there(self):
        (self.t / "cant.json").write_text(json.dumps([["box", "t.py", None, "no such tool"]]))
        self.occupy()
        r, out, err = self.run_(FLEET_CANT=str(self.t / "cant.json"))
        self.assertIn("box can't run this test: no such tool", err)
        self.assertIn("passed on here", out)

    def test_here_only(self):
        self.occupy()
        r, out, err = self.run_(opts=("--here",))
        self.assertIn("passed on here", out)

    def test_ended_caller_ends_the_test_there(self):
        self.occupy(PATIENCE)
        a = self.start("sleep=30")
        self.wait_for(self.box_runs)
        a.terminate()
        self.end(a)
        self.assertEqual(a.returncode, 143)
        self.wait_for(lambda: not self.box_runs())
        self.assertEqual(list((self.t / "home/jobs").glob("*.json")), [])

    def test_killed_caller_ends_the_test_there(self):
        self.occupy(PATIENCE)
        a = self.start("sleep=30")
        self.wait_for(self.box_runs)
        a.kill()
        self.wait_for(lambda: not self.box_runs())

    def test_the_same_test_twice_in_one_tree(self):
        (self.t / "sheet/places").write_text("2\n")
        h = json.loads((self.t / "hosts.json").read_text())
        h[0]["places"] = 2
        (self.t / "hosts.json").write_text(json.dumps(h))
        a = self.start("sleep=2", "fail-on=all")
        self.wait_for(lambda: (self.t / "work/build/res/where").exists())
        b = self.start("sleep=0.2", "fail-on=all")
        for p in (a, b):
            r, out, err = self.end(p)
            self.assertEqual(r, 3, err)
        self.assertEqual(list((self.t / "work/build/fleet").glob("[0-9]*")), [])

    def test_images_with_keys_are_refused(self):
        (self.t / "me/images").mkdir()
        for bad in (self.t / "work/build/stick.raw", self.t / "work/build/templeos-1.raw", self.t / "me/images/x.raw"):
            bad.write_text("IMAGE")
            p = subprocess.run([sys.executable, str(TOOLS / "fleet.py"), "run", str(self.t / "work"), str(bad), "t.py"],
                               env=self.env, capture_output=True, text=True)
            self.assertIn("may hold keys", p.stderr, bad)
            self.assertEqual(p.returncode, 1)

    def test_list_log_report(self):
        self.occupy(PATIENCE)
        def fl(*a):
            return subprocess.run([sys.executable, str(TOOLS / "fleet.py"), *a], env=self.env, capture_output=True,
                                  text=True, check=True).stdout
        out = fl("list")
        self.assertRegex(out, r"here +1 +1 +0")
        self.assertRegex(out, r"box +1 +0 +0")
        (self.t / "fake/box/down").touch()
        (self.t / "home/status/box.json").unlink()
        self.assertRegex(fl("list"), r"box +1 +not connected")
        fl("log")
        fl("log")
        out = fl("report", "1")
        self.assertIn("here: connected 100 % of the time", out)
        self.assertIn("box: never connected", out)


class Choosing(unittest.TestCase):
    """choose() alone: no processes."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.old, fleet.HOME = fleet.HOME, Path(self.tmp.name)
        hosts = [fleet.Host("here", places=2), fleet.Host("box", "box", places=2), fleet.Host("big", "big", places=4)]
        self.links = [fleet.Link(h) for h in hosts]
        self.me = self.claim(os.getpid(), state="choosing")

    def tearDown(self):
        fleet.HOME = self.old
        self.tmp.cleanup()

    def claim(self, pid, **k):
        return dict({"pid": pid, "prio": "core", "mem": 100, "t0": 100.0, "state": "choosing", "host": None,
                     "bad": [], "signed": 0}, **k)

    def other(self, **k):
        c = self.claim(os.getppid(), **k)
        (fleet.HOME / "jobs").mkdir(exist_ok=True)
        (fleet.HOME / "jobs" / f"{c['pid']}.json").write_text(json.dumps(c))

    def state(self, run=0, wait=0, places=8, mem=4000, side=0, whole=False):
        e = [{"state": f"place-{i}", "cmd": "run: x"} for i in range(run)]
        e += [{"state": "waiting", "cmd": "run: x"}] * wait + [{"state": "waiting", "cmd": "run side: x"}] * side
        e += [{"state": "all", "cmd": "all: x"}] * whole + [{"state": "building", "cmd": "build: x"}]
        return {"places": places, "entries": e, "mem": mem, "memtotal": 8000, "now": 1000.0}

    def choose(self, here, box, big, **k):
        states = {n: s for n, s in (("here", here), ("box", box), ("big", big)) if s}
        return fleet.choose(self.links, dict(self.me, **k), states)

    def test_here_first(self):
        self.assertEqual(self.choose(self.state(1), self.state(), self.state()), ("here", True))

    def test_random_tests_spare_an_overloaded_computer(self):
        busy, free = dict(self.state(), load=7.0, cores=4), dict(self.state(), load=3.0, cores=4)
        self.assertEqual(self.choose(busy, free, None, who="standing"), ("box", True))
        self.assertEqual(self.choose(busy, free, None, who="core job"), ("here", True))
        self.assertEqual(self.choose(busy, None, None, who="standing"), ("here", False))

    def test_the_emptiest_of_the_others(self):
        self.assertEqual(self.choose(self.state(2), self.state(1), self.state(1)), ("big", True))

    def test_the_shortest_queue(self):
        self.assertEqual(self.choose(self.state(2, 3), self.state(2, 2), self.state(4, 1)), ("big", False))
        self.assertEqual(self.choose(self.state(2), self.state(2), self.state(4, 2)), ("here", False))

    def test_unreachable_and_whole_and_short_of_memory(self):
        self.assertEqual(self.choose(self.state(whole=True), None, self.state()), ("big", True))
        self.assertEqual(self.choose(self.state(mem=50), self.state(), None), ("box", True))
        self.assertEqual(self.choose(None, None, None), (None, False))
        st = self.state()
        st["entries"] = [{"state": "waiting", "cmd": "all: x"}]             # it has the next turn
        self.assertEqual(self.choose(st, self.state(), None), ("box", True))

    def test_places_of_the_sheet_count_if_fewer(self):
        self.assertEqual(self.choose(self.state(1, places=1), self.state(), None), ("box", True))

    def test_core_goes_before_side(self):
        full = self.state(2, side=3)
        self.assertEqual(self.choose(self.state(1, side=1), full, None), ("here", True))
        self.assertEqual(self.choose(self.state(1, side=1), None, None, prio="side"), ("here", False))
        self.other(prio="core", t0=200.0, state="queued", host="box", signed=999.0)
        self.assertEqual(self.choose(self.state(1), self.state(2), None, prio="side"), ("here", False))
        self.assertEqual(self.choose(self.state(1), self.state(2), None), ("here", True))

    def test_an_older_waiting_job_goes_first(self):
        self.other(t0=50.0, state="queued", host="here", signed=1.0)
        self.assertEqual(self.choose(self.state(2, 1), self.state(1), None), ("box", False))    # queues, not "free"
        self.assertEqual(self.choose(self.state(2, 1), self.state(0), None), ("box", True))

    def test_a_job_on_its_way_takes_its_place(self):
        self.other(state="copying", host="box", t0=200.0)
        self.assertEqual(self.choose(self.state(2), self.state(1), self.state(4, 2)), ("here", False))


class Gate(unittest.TestCase):
    """gate.py on a made-up repository: a fake build, tests that only print. "Other computers": none."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.t = Path(self.tmp.name)
        for d in ("repo/tools/tests", "home/bin", "sheet"):
            (t / d).mkdir(parents=True)
        os.symlink(TOOLS / "vmslot.sh", t / "home/bin/vmslot")
        (t / "home/build-watched.sh").write_text(
            '#!/bin/bash\ncd "$1"; [ -e broken ] && exit 1; mkdir -p build; echo IMAGE > build/calicos-$(git rev-parse --short=9 HEAD).raw\n')
        (t / "home/build-watched.sh").chmod(0o755)
        (t / "hosts.json").write_text(json.dumps([{"name": "here", "places": 2}]))
        self.env = dict(os.environ, HOME=str(t / "home"), FLEET_HOSTS=str(t / "hosts.json"),
                        FLEET_HOME=str(t / "fleet"), VMSLOT_DIR=str(t / "sheet"), FLEET_POLL="0.3",
                        FLEET_MINDISK="1", GIT_CONFIG_GLOBAL="/dev/null", GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t",
                        GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
        for k in ("VM_LIMIT", "VM_PRIO", "VM_WHO", "VMSLOT_HELD"):
            self.env.pop(k, None)
        self.repo = t / "repo"
        self.git("init", "-q", "-b", "main")
        self.write(".gitignore", "/build/\n")
        self.write("file.txt", "one\n")
        self.write("tools/tests/good.py", "print('ok   fine')\n")
        self.write("tools/tests/bad.py", "print('  FAIL    it broke'); raise SystemExit(1)\n")
        self.write("tools/tests/shutdown_vm.py", "import sys\nPARTS = {'a': 1, 'b': 2, 'control': 0, 'c': 3, 'd': 4, 'e': 5}\n"
                                                 "print(*sys.argv[2:])\n")
        self.commit("start")
        self.git("checkout", "-q", "-b", "work")

    def tearDown(self):
        self.tmp.cleanup()

    def git(self, *a):
        return subprocess.run(["git", "-C", str(self.repo), *a], env=self.env, check=True, capture_output=True,
                              text=True).stdout

    def write(self, name, text):
        (self.repo / name).write_text(text)

    def commit(self, why):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", why)

    def gate(self, tests, *a):
        p = subprocess.run([sys.executable, "-B", str(TOOLS / "gate.py"), str(self.repo), "--tests", tests, *a],
                           env=self.env, capture_output=True, text=True, timeout=PATIENCE)
        return p.returncode, p.stdout + p.stderr

    def test_ready(self):
        self.git("checkout", "-q", "main")
        self.write("new.txt", "in main\n")
        self.commit("main moves on")
        self.git("checkout", "-q", "work")
        r, out = self.gate("good,shutdown_vm")
        self.assertEqual(r, 0, out)
        self.assertTrue((self.repo / "new.txt").exists())          # main was merged
        self.assertIn("ok   shutdown_vm:a+b+c+d", out)
        self.assertIn("ok   shutdown_vm:e", out)
        self.assertIn("READY: commit " + self.git("rev-parse", "HEAD")[:12], out)
        self.assertIn("3 of 3 runs passed", out)
        self.assertNotIn("built ", self.gate("good", "--reuse")[1])
        self.assertEqual(self.git("log", "--oneline", "main").count("\n"), 2)   # main untouched

    def test_without_merging(self):
        self.git("checkout", "-q", "main")
        self.write("new.txt", "in main\n")
        self.commit("main moves on")
        self.git("checkout", "-q", "work")
        r, out = self.gate("good", "--no-merge")
        self.assertEqual(r, 0, out)
        self.assertFalse((self.repo / "new.txt").exists())
        self.assertIn("main NOT merged, it has 1 commits more", out.splitlines()[-1])

    def test_not_ready(self):
        r, out = self.gate("good,bad")
        self.assertEqual(r, 1, out)
        self.assertRegex(out, r"FAIL bad .* here  exit 1\n +FAIL    it broke")
        self.assertIn("NOT READY", out)
        self.assertIn("1 of 2 runs passed; not passed: bad", out)

    def test_nothing_runs_on_a_dirty_tree_a_broken_build_or_a_missing_test(self):
        self.write("file.txt", "changed\n")
        self.assertIn("isn't clean", self.gate("good")[1])
        self.write("broken", "")
        self.commit("broken")
        r, out = self.gate("good")
        self.assertEqual((r, "build of" in out), (2, True), out)
        self.assertIn("no such test: nothing", self.gate("nothing")[1])

    def test_conflict(self):
        self.write("file.txt", "ours\n")
        self.commit("ours")
        self.git("checkout", "-q", "main")
        self.write("file.txt", "theirs\n")
        self.commit("theirs")
        self.git("checkout", "-q", "work")
        r, out = self.gate("good")
        self.assertEqual(r, 2, out)
        self.assertIn("file.txt at line 1", out)
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_lists(self):
        self.write("tools/tests/ssh_client_vm.py", "")
        self.assertEqual(gate.jobs_of("ssh_client_vm:--only run+bad,good", self.repo),
                         [("ssh_client_vm:--only run+bad", "tools/tests/ssh_client_vm.py", ["--only", "run,bad"]),
                          ("good", "tools/tests/good.py", [])])
        self.assertEqual(gate.judge(0, "fleet: failed on box (exit 3), once more here\n"
                                       "fleet: done: exit 0 on here, waited 0 s, ran 1 s\n"),
                         ("here", [], "failed on box first"))


if __name__ == "__main__":
    unittest.main()
