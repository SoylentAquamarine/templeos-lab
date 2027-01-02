"""test_hpflip.py: when the HP changes between CalicOS and Arch (fleetq.hp_decide, fleetq.HP) and how
(tools/hpswitch.py), with made-up states and a pretend HP. Nothing is started, nothing leaves this computer.
python3 -B -m unittest tools.tests.test_hpflip"""
import contextlib
import fcntl
import io
import json
import os
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import fleet  # noqa: E402
import fleetq  # noqa: E402
import hpswitch  # noqa: E402

NOW = 100000.0


def state(**k):
    f = {"now": NOW, "mode": "auto", "side": "calicos", "since": NOW - 7200, "broken": None, "job": None, "held": None,
         "waiting": 20, "soon": 5, "waiting_since": NOW - 700, "empty_since": None}
    f.update(k)
    return f


def in_arch(**k):
    return state(**{"side": "arch", "waiting": 0, "waiting_since": None, "empty_since": NOW - 1000, **k})


class Deciding(unittest.TestCase):
    def to(self, f):
        return fleetq.hp_decide(f)[0]

    def test_to_arch(self):
        self.assertEqual(self.to(state()), "arch")
        self.assertIsNone(self.to(state(waiting=5, waiting_since=None)))          # the others finish as many soon
        self.assertIsNone(self.to(state(waiting_since=NOW - 300)))                # not for long yet
        self.assertIsNone(self.to(state(job="worker job 7")))
        self.assertIsNone(self.to(state(held="an agent")))
        self.assertIsNone(self.to(state(since=NOW - 1000)))

    def test_back(self):
        self.assertEqual(self.to(in_arch()), "calicos")
        self.assertIsNone(self.to(in_arch(empty_since=NOW - 100)))
        self.assertIsNone(self.to(in_arch(empty_since=None, waiting=3)))
        self.assertIsNone(self.to(in_arch(since=NOW - 1000)))                     # 30 minutes
        self.assertEqual(self.to(in_arch(since=NOW - 10, job="an update", empty_since=None)), "calicos")

    def test_off_broken_unknown(self):
        for f in (state(mode="off"), state(broken="x"), state(side=None), state(mode="arch", broken="x")):
            self.assertIsNone(self.to(f))
        self.assertIn("switched off", fleetq.hp_decide(state(mode="off"))[1])
        self.assertIn("fleet hp auto", fleetq.hp_decide(state(broken="x"))[1])

    def test_told_to_stay(self):
        self.assertEqual(self.to(state(mode="arch", since=NOW - 1, waiting=0, waiting_since=None)), "arch")
        self.assertEqual(self.to(in_arch(mode="calicos", since=NOW - 1, empty_since=None)), "calicos")
        self.assertIsNone(self.to(state(mode="arch", held="an agent")))
        self.assertIsNone(self.to(state(mode="calicos")))
        self.assertIsNone(self.to(in_arch(mode="arch", job="an update")))
        self.assertIn("an update", fleetq.hp_decide(in_arch(mode="arch", job="an update"))[1])


class Pretend(hpswitch.Switch):
    """The HP: which loader it has, what runs, and what goes wrong."""

    def __init__(self, cfg, **wrong):
        super().__init__(cfg)
        self.wrong, self.side, self.log, self.events = wrong, wrong.pop("side", "calicos"), [], []
        stage = Path(cfg["stage"])
        self.disk = {"BOOTX64.EFI": (stage / "CALICOS.EFI").read_bytes()}

    def sleep(self, seconds):
        pass

    def say(self, text):
        self.log.append(text)

    def fleet(self, on):
        self.events.append("fleet on" if on else "fleet off")

    def worker(self, what):
        self.events.append(what)
        return 0, ""

    def banner(self):
        return "SSH-2.0-CalicOS_SSH" if self.side == "calicos" else ""

    def run(self, argv, timeout):
        if argv[0].endswith("boxget"):
            if self.wrong.get("boxget"):
                return 1, "0 of 4 files"
            for f in argv[3:]:
                self.disk[Path(f).name] = Path(f).read_bytes()
            return 0, "4 of 4 files"
        host, code = argv[-2], argv[-1]
        if host == "cal":
            if code.startswith("I64 sa"):
                a, b = (x.split("/")[-1] for x in code.split('"')[1:4:2])
                x, y = self.disk.get(a, b""), self.disk.get(b, b"")
                n = next((i for i, (p, q) in enumerate(zip(x, y)) if p != q), min(len(x), len(y)))
                return 0, f"sizes {len(x)} {len(y)} same {n}\n"
            if code.startswith("Copy("):
                source = code.split('"')[1].split("/")[-1]
                if not (source == "SWITCH.EFI" and self.wrong.get("copy")) and \
                        not (source == "CALICOS.EFI" and self.wrong.get("restore")):
                    self.disk["BOOTX64.EFI"] = self.disk[source]
                else:
                    self.disk["BOOTX64.EFI"] = b"half"
                return 0, ""
            assert code == "Reboot;"
            self.events.append("reboot")
            self.side = None if self.wrong.get("noboot") else "arch"
            return 124, ""
        assert host == "arx"
        if self.side != "arch":
            return 255, "no route"
        if code.startswith("pgrep"):
            return 1, f"{self.wrong.get('qemu', 0)}\n"
        if "systemctl reboot" in code:
            self.events.append("reboot")
            self.side = None if self.wrong.get("noboot") else "calicos"
            return 0, ""
        if code == "true":
            return 0, ""
        assert code.startswith("set -e")
        if self.wrong.get("arch"):
            return 1, "cmp: differ"
        self.disk["BOOTX64.EFI"] = self.disk["CALICOS.EFI"]
        return 0, "Arch is up, the next restart is CalicOS\n"


def stage(folder):
    (folder / "files").mkdir(parents=True)
    (folder / "CALICOS.EFI").write_bytes(b"loader" * 20)
    (folder / "files/SWITCH.EFI").write_bytes(b"grub" * 100)
    (folder / "files/GRUB.CFG").write_text("cfg")
    (folder / "files/GRUBENV.ARC").write_text("env")
    return {"calicos": "cal", "arch": "arx", "stage": str(folder), "host": "hp", "worker": "hp", "boxget": "/x/boxget",
            "partition": "/dev/x1"}


class Switching(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.cfg = stage(Path(self.tmp.name) / "stage")

    def tearDown(self):
        self.tmp.cleanup()

    def go(self, target, **wrong):
        hp = Pretend(self.cfg, **wrong)
        return hp.main(target), hp

    def test_to_arch(self):
        code, hp = self.go("arch")
        self.assertEqual((code, hp.side, hp.events), (0, "arch", ["hold", "reboot", "fleet on"]), hp.log)
        self.assertEqual(hp.disk["BOOTX64.EFI"], hp.disk["CALICOS.EFI"])

    def test_nothing_restarts_unless_every_check_passed(self):
        for wrong, says in (({"boxget": 1}, "copying"), ({"copy": 1}, "the loader is back")):
            code, hp = self.go("arch", **wrong)
            self.assertEqual((code, hp.events), (1, ["hold", "release"]), hp.log)
            self.assertIn(says, hp.log[-1])
        hp = Pretend(self.cfg)
        hp.disk["BOOTX64.EFI"] = b"another"
        self.assertEqual((hp.main("arch"), hp.events, hp.disk["BOOTX64.EFI"]), (1, ["hold", "release"], b"another"))
        (Path(self.cfg["stage"]) / "files/GRUB.CFG").unlink()
        self.assertEqual(hp.main("arch"), 1)
        self.assertNotIn("reboot", hp.events)

    def test_loader_not_back(self):
        code, hp = self.go("arch", copy=1, restore=1)
        self.assertEqual((code, hp.events), (1, ["hold"]), hp.log)      # the hold stays
        self.assertIn("NOT BACK", hp.log[-1])

    def test_arch_does_not_come(self):
        for wrong in ({"noboot": 1}, {"arch": 1}):
            code, hp = self.go("arch", **wrong)
            self.assertEqual((code, hp.events), (1, ["hold", "reboot"]), hp.log)

    def test_to_calicos(self):
        code, hp = self.go("calicos", side="arch")
        self.assertEqual((code, hp.side, hp.events), (0, "calicos", ["fleet off", "reboot", "release"]), hp.log)
        code, hp = self.go("calicos", side="arch", qemu=1)
        self.assertEqual((code, hp.events), (1, ["fleet off", "fleet on"]), hp.log)
        code, hp = self.go("calicos", side="arch", noboot=1)
        self.assertEqual((code, hp.events), (1, ["fleet off", "reboot"]), hp.log)


class Service(unittest.TestCase):
    """fleetq.HP: the state on disk, the lock of onbox, and one start of a change."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = self.t = Path(self.tmp.name)
        for d in ("home/hp", "worker/jobs", "locks"):
            (t / d).mkdir(parents=True)
        (t / "home/hp.json").write_text(json.dumps(stage(t / "stage")))
        self.side, self.started = "calicos", []
        self.patches = [mock.patch.object(fleet, "HOME", t / "home"), mock.patch.object(fleetq, "HOME", t / "home"),
                        mock.patch.object(hpswitch, "WORKER_DIR", t / "worker"),
                        mock.patch.object(hpswitch, "where", lambda cfg: self.side),
                        mock.patch.object(fleetq, "spawn", lambda fd, base, cmd, log, env, more: self.started.append(
                            (cmd[-1], os.dup(fd), os.dup(more[0])))),
                        mock.patch.dict(os.environ, FLEET_BOXLOCKS=str(t / "locks"), FLEET_HPEVERY="0",
                                        FLEET_PROCLOCKS=str(t / "proclocks"))]
        for p in self.patches:
            p.start()
        self.hp = fleetq.HP()

    def tearDown(self):
        self.hp.release(hpswitch.config())
        for _, *fds in self.started:
            for fd in fds:
                with contextlib.suppress(OSError):
                    os.close(fd)
        for p in self.patches:
            p.stop()
        self.tmp.cleanup()

    def tell(self, *a):
        with contextlib.redirect_stdout(io.StringIO()):
            fleetq.cmd_hp(list(a))

    def st(self):
        return json.loads((self.t / "home/hp/state.json").read_text())

    def age(self, **k):
        """As if these had been so for an hour."""
        st = self.st()
        for key in k:
            st[key] = time.time() - 3600
        (self.t / "home/hp/state.json").write_text(json.dumps(st))

    def tick(self, steps=0):
        self.hp.tick({}, steps)

    def end(self, code, line="12:00:00 done"):
        to, *fds = self.started[-1]
        (self.t / "home/hp/switch.log").write_text(line + "\n")
        (self.t / "home/hp/switch.result").write_text(json.dumps({"code": code}))
        for fd in fds:
            os.close(fd)

    def held(self):
        fd = fleetq.lock_free(self.t / "locks/box-cal.lock")
        if fd is not None:
            os.close(fd)
        return fd is None

    def test_off_does_nothing(self):
        self.tick(50)
        self.assertEqual((self.started, self.held()), ([], False))
        self.assertIn("switched off", self.st()["line"])

    def test_there_and_back(self):
        self.tell("auto")
        self.tick(50)
        self.assertEqual(self.started, [])                      # 30 minutes first
        self.age(since=1, waiting_since=1)
        self.tick(50)
        self.assertEqual([x[0] for x in self.started], ["arch"])
        self.assertTrue((self.t / "worker/hold-hp").exists())
        self.tick(50)
        self.assertIn("changing to Arch", self.st()["line"])
        self.side = "arch"
        self.end(0)
        self.tick(5)
        self.assertEqual(self.st()["side"], "arch")
        self.assertTrue(self.held())                            # onbox callers wait, and are seen
        inode = os.stat(self.t / "locks/box-cal.lock").st_ino
        (self.t / "proclocks").write_text(f"1: -> FLOCK ADVISORY WRITE 9 08:01:{inode} 0 EOF\n")
        self.tick(5)                                            # no 30 minutes for a real job
        self.assertEqual([x[0] for x in self.started], ["arch", "calicos"])
        self.side = "calicos"
        self.end(0)
        (self.t / "proclocks").write_text("")
        self.tick()
        self.assertFalse(self.held())

    def test_never_while_onbox_has_it(self):
        self.tell("stay", "arch")
        with open(self.t / "locks/box-cal.lock", "a") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            (self.t / "locks/box-cal.who").write_text("an agent, since 12:00\n")
            self.tick()
            self.assertEqual(self.started, [])
        self.tick()
        self.assertEqual([x[0] for x in self.started], ["arch"])

    def test_random_job_is_waited_for(self):
        job = self.t / "worker/jobs/5"
        job.mkdir()
        (job / "job.json").write_text(json.dumps({"number": 5, "title": "random sums 1", "state": "running", "on": "hp",
                                                  "for": "hp", "harmless": True}))
        self.tell("stay", "arch")
        with open(self.t / "locks/box-cal.lock", "a") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            (self.t / "locks/box-cal.who").write_text("test worker, job 5, since 12:00\n")
            self.tick()
            self.assertTrue((self.t / "worker/hold-hp").exists())
            self.assertEqual(self.started, [])
        self.tick()
        self.assertEqual([x[0] for x in self.started], ["arch"])

    def test_a_failure_stops_it_until_somebody_looked(self):
        self.tell("stay", "arch")
        self.tick()
        self.end(1, "12:00:00 failed: Arch isn't there")
        self.side = None
        self.tick()
        self.assertIn("Arch isn't there", self.st()["broken"])
        self.assertIn("Arch isn't there", (self.t / "home/news.txt").read_text())
        self.side = "calicos"
        self.tick()
        self.assertEqual((len(self.started), self.held()), (1, False))
        time.sleep(0.01)
        self.tell("stay", "arch")
        self.tick()
        self.assertEqual(len(self.started), 2)

    def test_jobs_that_count(self):
        (self.t / "worker/computers.json").write_text(json.dumps({"hp": {}, "mac": {}}))
        (self.t / "worker/seen-mac").touch()
        cfg = hpswitch.config()
        job = self.t / "worker/jobs/7"
        job.mkdir()
        for title, target, harmless, counts in (("random sums 3", "hp", True, False), ("drivers", "hp", True, True),
                                                ("drivers", "mac", True, False), ("drivers", None, True, False),
                                                ("ring0", None, False, True)):
            (job / "job.json").write_text(json.dumps({"number": 7, "title": title, "for": target, "harmless": harmless,
                                                      "state": "waiting"}))
            self.assertEqual(bool(self.hp.job(cfg)), counts, (title, target, harmless))

    def test_the_change_is_really_started(self):
        """Through "fleet _hp", which stops at its first step here: no computer "hp" is known to the worker."""
        self.patches[-2].stop()             # spawn
        del self.patches[-2]
        with mock.patch.dict(os.environ, FLEET_HOME=str(self.t / "home"), WORKER_DIR=str(self.t / "worker")):
            self.tell("stay", "arch")
            self.tick()
            end = time.time() + 30
            while not self.st().get("broken"):
                self.assertLess(time.time(), end)
                time.sleep(0.2)
                self.tick()
        self.assertTrue(self.st()["broken"].startswith("failed: the test worker can't be held"), self.st()["broken"])
        self.assertFalse(self.held())

    def test_stay_ends(self):
        self.tell("auto")
        self.tell("stay", "calicos", "2")
        self.assertEqual(fleetq.hp_mode()[0], "calicos")
        self.assertEqual(fleetq.hp_mode(time.time() + 7300)[0], "auto")
        with self.assertRaises(SystemExit):
            self.tell("stay", "windows")


if __name__ == "__main__":
    unittest.main()
