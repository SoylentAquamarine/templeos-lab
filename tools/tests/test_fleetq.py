"""test_fleetq.py: the queue and its service (tools/fleetq.py) with made-up computers, a made-up build and tests
that only wait and print. No virtual machine is started, nothing leaves this computer.
python3 -B -m unittest tools.tests.test_fleetq     (a few minutes)"""
import json
import os
import signal
import socket
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
from tests.test_fleet import FAKE_SSH, HOLD, PATIENCE  # noqa: E402
import fleet  # noqa: E402

# What the stuck build leaves running: times of this process's own, so that no other run of these tests looks the same
STUCK = (f"61.7{os.getpid():07d}", f"60.3{os.getpid():07d}")

BUILD = r'''#!/bin/bash
echo "stage one on $(basename "$HOME")"
mkdir -p "$OUT"
[ -e stuck ] && { (setsid sleep @A &); bash -c 'trap "" TERM; sleep @B'; }
[ -e broken ] && { echo "boom"; exit 1; }
[ -e slow ] && sleep "$(cat slow)"
echo "stage two"
printf IMAGE > "$OUT/calicos-$REV.raw"
'''

# IMAGE [mark=FILE] [sleep=S] [fail=1] [vanish=1]: every start is noted in FILE
TEST = r'''import os, sys, time
from pathlib import Path
opt = dict(a.split("=", 1) for a in sys.argv[2:] if "=" in a)
where = Path.home().name if Path.home().name == "box" else "here"
assert Path(sys.argv[1]).read_text() == "IMAGE"
if "mark" in opt:
    with open(opt["mark"], "a") as f:
        f.write(where + "\n")
print("running on", where, flush=True)
if opt.get("vanish") and where == "box":
    (Path.home() / "down").touch()       # no new connection, and the one that carries this test breaks
    chain, pid = [], os.getppid()        # everything from here to the "ssh" dies, so its pipes close
    while pid > 1:
        chain.append(pid)
        if b"/ssh\0-o" in Path(f"/proc/{pid}/cmdline").read_bytes():
            break
        pid = int(Path(f"/proc/{pid}/stat").read_text().rsplit(") ", 1)[1].split()[1])
    assert pid > 1
    for pid in reversed(chain):
        os.kill(pid, 9)
    os._exit(1)
time.sleep(float(opt.get("sleep", 0)))
if opt.get("fail"):
    print("  FAIL    as asked")
    sys.exit(3)
print("passed")
'''


class Queue(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.t = Path(self.tmp.name)
        for d in ("fake/box", "repo/tools/tests", "home", "me", "sheet", "locks"):
            (t / d).mkdir(parents=True)
        (t / "ssh").write_text(FAKE_SSH)
        (t / "ssh").chmod(0o755)
        self.hosts(1, 1)
        (t / "sheet/places").write_text("2\n")
        (t / "home/sched.json").write_text(json.dumps({"work": str(t / "work"), "boxes": [], "units": [], "worker": ""}))
        self.env = dict(os.environ, FLEET_HOSTS=str(t / "hosts.json"), FLEET_HOME=str(t / "home"), FLEET_POLL="0.3",
                        FLEET_SSH=str(t / "ssh"), FAKE=str(t / "fake"), VMSLOT_DIR=str(t / "sheet"), HOME=str(t / "me"),
                        FLEET_MEMWAIT="1", FLEET_MINDISK="1", FLEET_TICK="0.3", FLEET_ALIVE="1", FLEET_MINFREE="1",
                        FLEET_BUILDMEM="1", FLEET_BUILDDISK="1", FLEET_NOBODY="1", FLEET_PREEMPT="1", FLEET_LOADMAX="1000",
                        FLEET_BOXLOCKS=str(t / "locks"), GIT_CONFIG_GLOBAL="/dev/null", GIT_AUTHOR_NAME="t",
                        GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
        for k in ("VM_LIMIT", "VM_PRIO", "VM_WHO", "VMSLOT_HELD", "FLEET_CANT", "FLEET_STUCK"):
            self.env.pop(k, None)
        self.repo = t / "repo"
        self.git("init", "-q", "-b", "main")
        self.write(".gitignore", "/build/\n/ssh/Keys.HC\n")
        self.write("tools/build.sh", BUILD.replace("@A", STUCK[0]).replace("@B", STUCK[1]))
        (self.repo / "tools/build.sh").chmod(0o755)
        for name in ("t", "u", "shell_fuzz", "storage_vm", "clock_vm"):
            self.write(f"tools/tests/{name}.py", TEST)
        self.commit()
        self.started = []

    def tearDown(self):
        for p in self.started:
            if p.poll() is None:
                p.kill()
            p.communicate(timeout=PATIENCE)
        for f in [*self.t.glob("home/queue/*/steps/*.pid"), *self.t.glob("home/standing/run/*.pid")]:
            try:
                os.kill(json.loads(f.read_text())["step"], signal.SIGTERM)
            except (OSError, ValueError):
                pass
        time.sleep(1)
        self.tmp.cleanup()

    # ---- helpers ---------------------------------------------------------------------------

    def git(self, *a):
        return subprocess.run(["git", "-C", str(self.repo), *a], env=self.env, check=True, capture_output=True,
                              text=True).stdout.strip()

    def write(self, name, text):
        (self.repo / name).write_text(text)

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "x")

    def hosts(self, here, box):
        (self.t / "hosts.json").write_text(json.dumps(
            [{"name": "here", "places": here}, {"name": "box", "ssh": "box", "root": "calicos", "places": box, "retry": 2}]))

    def fleet(self, *a, ok=True, **env):
        p = subprocess.run([sys.executable, "-B", str(TOOLS / "fleet.py"), *a], env=dict(self.env, **env),
                           capture_output=True, text=True, timeout=PATIENCE)
        if ok:
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        return p.stdout + p.stderr

    def serve(self, **env):
        p = subprocess.Popen([sys.executable, "-B", str(TOOLS / "fleet.py"), "serve"], env=dict(self.env, **env),
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        self.started.append(p)
        return p

    def occupy(self, kind, seconds=None, box=False):
        """Somebody else's job, by hand with vmslot. Without "seconds" it ends as soon as another job waits for its
        place: then the tested job has seen the place taken, however long it needed to look."""
        sheet = self.t / ("fake/box/.vmslots" if box else "sheet")
        sheet.mkdir(exist_ok=True)
        if box:
            (sheet / "places").write_text("1\n")
        command = ["sleep", str(seconds)] if seconds else ["bash", "-c", HOLD, "hold", str(sheet)]
        p = subprocess.Popen(["bash", str(TOOLS / "vmslot.sh"), kind, *command],
                             env=dict(self.env, VMSLOT_DIR=str(sheet), VM_WHO="someone"))
        p.communicate = lambda timeout=None: p.wait(timeout)
        p.kill = p.terminate                  # vmslot must get to end its command
        self.started.append(p)
        self.wait_for(lambda: any(e["who"] == "someone" and e["state"] != "waiting"      # signed up, and it has the place
                                  for e in fleet.sheet_entries(sheet)))
        return p

    def wait_for(self, what, seconds=PATIENCE):
        end = time.time() + seconds
        while not what():
            self.assertLess(time.time(), end, "waited too long:\n" + self.fleet("queue", "--all") + self.news())
            time.sleep(0.1)

    def news(self):
        try:
            return (self.t / "home/news.txt").read_text()
        except OSError:
            return ""

    def done(self, n=1):
        self.wait_for(lambda: len(list(self.t.glob("home/done/*/summary.txt"))) >= n)
        return [p.read_text() for p in sorted(self.t.glob("home/done/*/summary.txt"))]

    def starts(self, name="mark"):
        try:
            return (self.t / name).read_text().split()
        except OSError:
            return []

    def mark(self, name="mark"):
        return f"mark={self.t / name}"

    # ---- tests -------------------------------------------------------------------------------

    def test_job_build_tests_summary(self):
        self.hosts(2, 0)                          # both tries here: a failure elsewhere would add a third run
        (self.repo / "ssh").mkdir()
        self.write("ssh/Keys.HC", "secret")
        out = self.fleet("add", "a job", str(self.repo), "--tests", f"t:{self.mark()},u:{self.mark('bad')} fail=1")
        self.assertIn("isn't running", out)
        self.assertEqual(list(self.t.glob("work/jobs/*/src/ssh/Keys.HC")), [])
        self.serve()
        summary = self.done()[0]
        self.assertIn("FAILED", summary)
        self.assertIn("2 passed, 1 failed", summary)
        d = next(self.t.glob("home/done/*"))
        outputs = "".join(f.read_text() for f in (d / "logs").glob("02-u*.txt"))
        self.assertEqual(outputs.count("FAIL    as asked"), 2, outputs)         # both tries kept
        self.assertEqual(len(self.starts("bad")), 2)
        rev = self.git("rev-parse", "--short", "HEAD")
        self.assertEqual((self.repo / f"build/calicos-{rev}.raw").read_text(), "IMAGE")
        self.assertTrue(list(self.t.glob("work/jobs/*/*.raw")))                 # failed: image kept, source gone
        self.assertEqual(list(self.t.glob("work/jobs/*/src")), [])
        self.assertIn("FAILED job 1 a_job: u", self.news())
        self.fleet("add", "good", str(self.repo), "--tests", "t")
        self.assertIn("PASSED", self.done(2)[1])
        self.assertFalse((self.t / "work/jobs/00002").exists())
        self.assertIn("nothing new", self.fleet("news") and self.fleet("news"))
        self.assertLessEqual(len(self.fleet("status").splitlines()), 15)

    def test_changes_must_be_committed(self):
        self.write("tools/tests/t.py", "x")
        self.assertIn("commit first", self.fleet("add", "a", str(self.repo), "--tests", "t", ok=False))

    def test_service_killed_in_the_middle(self):
        self.fleet("add", "a", str(self.repo), "--tests", f"t:{self.mark()} sleep=4")
        s = self.serve()
        self.wait_for(self.starts)
        s.kill()
        s.wait()
        self.serve()
        self.assertIn("PASSED", self.done()[0])
        self.assertEqual(len(self.starts()), 1)                                  # not started twice

    def test_only_one_service(self):
        self.serve()
        self.wait_for(lambda: (self.t / "home/heartbeat").exists())
        self.assertIn("running already", self.fleet("serve", ok=False))

    def test_restart_of_the_computer(self):
        self.fleet("add", "a", str(self.repo), "--tests", f"t:{self.mark()} sleep=3")
        s = self.serve()
        self.wait_for(self.starts)
        s.kill()
        s.wait()
        info = json.loads(next(self.t.glob("home/queue/*/steps/01.*.pid")).read_text())
        os.kill(info["run"], signal.SIGKILL)                 # the power goes: nothing writes a result
        os.kill(info["step"], signal.SIGKILL)
        for f in self.t.glob("home/queue/*/steps/01.*.result"):
            f.unlink()
        self.serve()
        self.assertIn("PASSED", self.done()[0])
        self.assertEqual(len(self.starts()), 2)
        self.assertIn("back in the row", self.news())

    def test_computer_gone_in_the_middle_is_no_failure(self):
        self.hosts(1, 1)
        (self.t / "sheet").mkdir(exist_ok=True)
        (self.t / "sheet/places").write_text("1\n")
        self.occupy("run")
        self.fleet("add", "a", str(self.repo), "--tests", f"t:{self.mark()} vanish=1")
        self.serve()
        self.assertIn("PASSED", self.done()[0])
        self.assertEqual(self.starts(), ["box", "here"])
        self.assertIn("computer box is gone", self.news())
        (self.t / "fake/box/down").unlink()
        self.wait_for(lambda: "computer box is back" in self.news())

    def test_a_computer_that_does_nothing_while_tests_wait(self):
        self.hosts(1, 1)
        (self.t / "fake/box/down").touch()
        self.occupy("run", PATIENCE)
        (self.t / "sheet/places").write_text("1\n")
        self.fleet("add", "a", str(self.repo), "--tests", f"t:{self.mark()}")
        self.serve(FLEET_IDLE="1")
        self.wait_for(lambda: "IDLE computer box does nothing while 1 tests wait: not connected" in self.news())
        self.assertEqual(self.news().count("IDLE"), 1)

    def test_two_jobs_with_the_same_name(self):
        for _ in range(2):
            self.fleet("add", "same", str(self.repo), "--tests", f"t:{self.mark()}")
        self.serve()
        s = self.done(2)
        self.assertEqual([x.split()[1] for x in s], ["1", "2"])
        self.assertEqual(len(self.starts()), 2)

    def test_full_disk_starts_nothing_and_says_so(self):
        self.fleet("add", "a", str(self.repo), "--tests", f"t:{self.mark()}")
        s = self.serve(FLEET_MINFREE="999999999")
        self.wait_for(lambda: "disk here is full" in self.news())
        time.sleep(1.5)
        self.assertEqual(self.starts(), [])
        self.assertEqual(self.news().count("disk here is full"), 1)
        s.kill()
        s.wait()
        self.serve()
        self.assertIn("PASSED", self.done()[0])

    def test_nobody_can_run_it(self):
        self.fleet("add", "a", str(self.repo), "--tests", f"t:{self.mark()}")
        (self.t / "sched-short").write_text("")
        s = self.serve(FLEET_MINDISK="999999999", FLEET_POLL="0.05")
        self.wait_for(lambda: "stuck: no computer can run it" in self.news())
        self.assertEqual(list(self.t.glob("home/done/*")), [])

    def test_broken_build(self):
        self.write("broken", "")
        self.commit()
        self.hosts(1, 0)
        self.fleet("add", "a", str(self.repo), "--tests", "t,u")
        self.serve()
        summary = self.done()[0]
        self.assertIn("0 passed, 1 failed, 2 not run", summary)

    def test_stuck_build(self):
        self.write("stuck", "")
        self.commit()
        self.fleet("add", "a", str(self.repo), "--tests", "t")
        self.serve(FLEET_STUCK="3")
        self.assertIn("1 failed, 1 not run", self.done()[0])
        d = next(self.t.glob("home/done/*"))
        logs = "".join(f.read_text() for f in (d / "logs").glob("00-build*.txt"))
        self.assertIn("It stood at: stage one", logs)
        self.assertEqual(logs.count("It stood at"), 1)          # no second try
        for left in (f"^sleep {STUCK[0]}$", f"^sleep {STUCK[1]}$"):
            self.assertNotEqual(subprocess.run(["pgrep", "-f", left], stdout=subprocess.DEVNULL).returncode, 0, left)
        self.assertNotIn("still held", logs)
        again = self.fleet("build", str(self.repo), ok=False, FLEET_STUCK="3")
        self.assertEqual(again.count("It stood at"), 1, again)                   # the turn is free

    def test_build_goes_where_no_build_runs(self):
        self.occupy("build", PATIENCE)
        out = self.fleet("build", str(self.repo))
        self.assertIn("built on box", out)
        rev = self.git("rev-parse", "--short", "HEAD")
        self.assertEqual((self.repo / f"build/calicos-{rev}.raw").read_text(), "IMAGE")
        self.assertEqual(list(self.t.glob("fake/box/calicos/b/*")), [])

    def test_build_here(self):
        self.hosts(1, 0)
        (self.t / "fake/box/down").touch()
        self.assertIn("built on here", self.fleet("build", str(self.repo)))
        self.assertEqual(list(self.t.glob("work/b/*")), [])

    def test_traces_of_a_failed_standing_test_are_kept(self):
        import fleetq
        build, to = self.t / "b", self.t / "kept"
        (build / "clock").mkdir(parents=True)
        for name, size in (("old.ppm", 5), ("new.ppm", 5), ("disk.raw", 200)):
            (build / "clock" / name).write_bytes(b"x" * size)
        os.utime(build / "clock/old.ppm", (1000, 1000))
        os.symlink("/etc/passwd", build / "clock/link")
        self.assertEqual(fleetq.keep_traces(build, 2000, to, biggest=100), 5)
        self.assertEqual([f.name for f in to.rglob("*") if f.is_file()], ["new.ppm"])

    def test_core_job_ends_standing_tests(self):
        self.hosts(2, 1)
        self.write("image", "x")
        self.commit()
        (self.t / "img.raw").write_text("IMAGE")
        self.fleet("standing", str(self.repo), str(self.t / "img.raw"))
        s = json.loads((self.t / "home/standing/state.json").read_text())
        s["tests"] = [["tools/tests/t.py", ["sleep=60", self.mark("side")]]]
        (self.t / "home/standing/state.json").write_text(json.dumps(s))
        self.serve()
        self.wait_for(lambda: len(self.starts("side")) >= 3)                    # every place is taken
        t = time.time()
        self.fleet("add", "core", str(self.repo), "--tests", f"t:{self.mark()}")
        self.assertIn("PASSED", self.done()[0])
        self.assertLess(time.time() - t, 55)          # a standing test sleeps 60 s
        self.assertNotIn("FAILED standing", self.news())
        self.fleet("standing", "off")

    def test_standing_tests_go_on_while_another_test_copies(self):
        self.hosts(2, 1)
        self.write("image", "x")
        self.commit()
        (self.t / "img.raw").write_text("IMAGE")
        self.fleet("standing", str(self.repo), str(self.t / "img.raw"))
        s = json.loads((self.t / "home/standing/state.json").read_text())
        s["tests"] = [["tools/tests/t.py", ["sleep=60", self.mark("side")]]]
        (self.t / "home/standing/state.json").write_text(json.dumps(s))
        (self.t / "home/jobs").mkdir(exist_ok=True)
        (self.t / f"home/jobs/{os.getpid()}.json").write_text(json.dumps(
            {"pid": os.getpid(), "prio": "side", "mem": 100, "t0": time.time(), "state": "copying", "host": "box",
             "bad": [], "signed": 0, "who": "other", "test": "x"}))
        self.serve()
        self.wait_for(lambda: len(self.starts("side")) >= 2)
        time.sleep(3)
        self.assertEqual(len(self.starts("side")), 2)                           # the third place is the other's
        self.fleet("standing", "off")

    def test_standing_tests_fill_a_computer_that_what_waits_cannot_use(self):
        self.hosts(1, 1)
        self.write("image", "x")
        self.commit()
        (self.t / "img.raw").write_text("IMAGE")
        self.fleet("standing", str(self.repo), str(self.t / "img.raw"))
        s = json.loads((self.t / "home/standing/state.json").read_text())
        s["tests"] = [["tools/tests/t.py", ["sleep=60", self.mark("side")]]]
        (self.t / "home/standing/state.json").write_text(json.dumps(s))
        (self.t / "home/jobs").mkdir(exist_ok=True)
        (self.t / f"home/jobs/{os.getpid()}.json").write_text(json.dumps(       # a repeat that waits for this computer
            {"pid": os.getpid(), "prio": "side", "mem": 100, "t0": time.time(), "state": "queued", "host": "here",
             "bad": ["box"], "signed": 0, "who": "other", "test": "x"}))
        self.serve()
        self.wait_for(lambda: self.starts("side"))
        time.sleep(3)
        self.assertEqual(self.starts("side"), ["box"])
        self.fleet("standing", "off")

    def test_no_standing_tests_on_an_overloaded_computer(self):
        self.hosts(2, 1)
        self.write("image", "x")
        self.commit()
        (self.t / "img.raw").write_text("IMAGE")
        self.fleet("standing", str(self.repo), str(self.t / "img.raw"))
        s = json.loads((self.t / "home/standing/state.json").read_text())
        s["tests"] = [["tools/tests/t.py", ["sleep=60", self.mark("side")]]]
        (self.t / "home/standing/state.json").write_text(json.dumps(s))
        self.serve(FLEET_LOADMAX="0")
        self.wait_for(lambda: (self.t / "home/heartbeat").exists())
        time.sleep(3)
        self.assertEqual(self.starts("side"), [])
        self.fleet("standing", "off")

    def test_the_service_ends_a_machine_left_behind(self):
        self.hosts(1, 1)
        p = subprocess.Popen(["qemu-system-x86_64", "-c", "import time; time.sleep(60)",
                              f"file={self.t}/fake/box/calicos/j/123-456/disk.raw"], executable=sys.executable)
        self.serve(FLEET_REAP="1")
        try:
            self.assertEqual(p.wait(timeout=30), -9)
        finally:
            p.kill()
        self.wait_for(lambda: "left behind on box" in self.news() + "".join(
            f.read_text() for f in self.t.glob("home/news*")))

    def test_cancel(self):
        self.fleet("add", "a", str(self.repo), "--tests", f"t:{self.mark()} sleep=60")
        self.serve()
        self.wait_for(self.starts)
        self.fleet("cancel", "1")
        self.assertIn("CANCELLED", self.done()[0])

    def test_the_boxes_get_one_connection_and_none_while_in_use(self):
        ear = socket.create_server(("127.0.0.1", 0))
        closed = socket.socket()
        closed.bind(("127.0.0.1", 0))
        addresses = {"hp": ear.getsockname(), "mac": closed.getsockname()}
        (self.t / "home/sched.json").write_text(json.dumps(
            {"work": str(self.t / "work"), "boxes": ["hp", "mac"], "units": [], "worker": ""}))
        env = dict(FLEET_BOXADDR=json.dumps(addresses), FLEET_BOXEVERY="0.5", FLEET_ALIVE="0.3")

        def boxes():
            try:
                return json.loads((self.t / "home/alive.json").read_text())["boxes"]
            except (OSError, ValueError, KeyError):
                return {}
        held = open(self.t / "locks/box-hp.lock", "w")
        import fcntl
        fcntl.flock(held, fcntl.LOCK_EX)
        self.serve(**env)
        self.wait_for(lambda: boxes().get("mac", {}).get("up") is False)
        self.assertGreaterEqual(boxes()["mac"]["fails"], 3)
        self.assertEqual(boxes()["hp"]["at"], 0)                                 # not while onbox has it
        held.close()
        self.wait_for(lambda: boxes()["hp"]["up"] is True)
        ear.close()
        self.wait_for(lambda: boxes()["hp"]["up"] is False)
        self.assertIn("hp is gone", self.news())
        closed.close()

    def test_a_missing_tool_sends_it_to_any_other_computer(self):
        self.write("tools/tests/t.py", "import sys\nfrom pathlib import Path\n"
                   "if Path.home().name == 'box':\n    print('running on box')\n"
                   "    sys.exit('missing: xorriso (see docs/BUILD.md)')\nprint('passed here')\n")
        self.commit()
        (self.t / "img.raw").write_text("IMAGE")
        blocker = self.occupy("run")
        (self.t / "sheet/places").write_text("1\n")
        out = self.fleet("run", "--mem", "1", str(self.repo), str(self.t / "img.raw"), "tools/tests/t.py")
        self.assertIn("box has no xorriso", out)
        self.assertIn("passed here", out)
        self.assertNotIn("once more on", out)
        blocker.wait()

    def test_a_job_waiting_for_memory_keeps_its_place(self):
        (self.t / "img.raw").write_text("IMAGE")
        out = self.fleet("run", "--mem", "1", str(self.repo), str(self.t / "img.raw"), "tools/tests/t.py",
                         self.mark(), FLEET_MINDISK="1", FLEET_POLL="0.05")
        self.assertIn("passed", out)
        self.assertEqual(len(self.starts()), 1)

    def test_what_a_test_needs_and_takes(self):
        import fleet
        import gate
        self.assertIn(("tmux",), fleet.needs("tools/tests/ssh_client_vm.py", ["--only", "screen,term,end"]))
        self.assertNotIn(("tmux",), fleet.needs("tools/tests/ssh_client_vm.py", ["--only", "run,bad"]))
        self.assertEqual(fleet.weight("tools/tests/video_vm.py", ["start"]), 2)
        self.assertEqual(fleet.weight("tools/tests/log_vm.py", ["typed"]), 1)
        for args, mb in ((["typed"], 1200), (["typed", "places_bios8g"], 8800), (["places_4g"], 4700), ([], 8800)):
            self.assertEqual(fleet.memory("tools/tests/log_vm.py", args), mb)
        self.assertEqual(fleet.memory("tools/tests/kern_vm.py"), 1200)
        self.assertEqual(gate.unlisted(TOOLS.parent), sorted(gate.unlisted(TOOLS.parent)))
        self.assertNotIn("vbox_vm", gate.unlisted(TOOLS.parent))
        self.assertEqual(gate.unlisted(TOOLS.parent), [], "a file in tools/tests that is on no list in gate.py")
        for name, script, _ in gate.jobs_of("full", TOOLS.parent):
            self.assertTrue(script, name)

    def test_what_is_written_and_a_disk_that_is_too_busy(self):
        import fleet
        import fleetq
        rows = [{"time": t, "computer": "a", "disk": "/x", "written": w, "busy_ms": b}
                for t, w, b in ((0, 0, 0), (1800, 2e9, 900000), (3600, 4e9, 1800000))]
        gb, busy = fleet.write_rates(rows)["a", "/x"]
        self.assertEqual((round(gb), round(busy, 2)), (4, 0.5))
        told = []

        class S(fleetq.Service):
            def __init__(self):
                self.busy, self.mem = {}, {"said": []}

            def once(self, key, text):
                if key not in self.mem["said"]:
                    self.mem["said"].append(key)
                    told.append(text)
        s = S()
        st = {"entries": [], "disks": {"/x": [0, 0]}}
        for now in range(0, 601, 60):
            s.states = {"a": (None, dict(st, now=now, disks={"/x": [0, now * 950]}))}
            s.busy_disks(now >= 360)
        self.assertEqual(len(told), 1, told)
        self.assertIn("95 % busy for 5 minutes", told[0])

    def test_a_key_stays_here(self):
        self.occupy("run")
        (self.t / "sheet/places").write_text("1\n")
        (self.t / "img.raw").write_text("IMAGE")
        self.fleet("run", "--mem", "1", str(self.repo), str(self.t / "img.raw"), "tools/tests/t.py",
                   self.mark(), "--key", "/nowhere")
        self.assertEqual(self.starts(), ["here"])


class PartsTest(unittest.TestCase):
    def test_dictionary_in_dictionary(self):
        import gate
        source = 'MORE = {"c": 3, "d": 4}\nTESTS = {"a": 1, **MORE, "b": 2, **unknown()}\n'
        self.assertEqual(gate.parts_of(source, "TESTS"), ["a", "c", "d", "b"])
        self.assertEqual(gate.parts_of(source, "NONE"), [])

    def test_all_parts_of_kern_vm(self):
        import gate
        import re
        tree = Path(gate.HERE).parent
        source = (tree / "tools/tests/kern_vm.py").read_text()
        jobs = gate.jobs_of("kern_vm", tree)
        self.assertGreater(len(jobs), 3)
        self.assertEqual(sorted(p for _, _, args in jobs for p in args), sorted(re.findall(r'^PARTS\["(\w+)"\]', source, re.M)))


if __name__ == "__main__":
    unittest.main()
