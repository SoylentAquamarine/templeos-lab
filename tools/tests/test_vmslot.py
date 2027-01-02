"""test_vmslot.py: the sign-up sheet (tools/vmslot.sh) on a sheet of its own. No virtual machine is started.
python3 -B -m unittest tools.tests.test_vmslot     (about 20 seconds)"""
import os, subprocess, tempfile, time, unittest

TOOL = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "vmslot.sh")
# Times that two tests look for by name afterwards: of this process's own, so that no other run looks the same
LEFT = (f"47.3{os.getpid():07d}", f"48.6{os.getpid():07d}")


class Sheet(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.env = dict(os.environ, VMSLOT_DIR=os.path.join(self.tmp.name, "sheet"), VMSLOT_TRIAL="1", VM_WHO="trial")
        for k in ("VM_LIMIT", "SLOT_LIMIT", "VMSLOT_HELD", "VM_PRIO"):
            self.env.pop(k, None)
        self.log = os.path.join(self.tmp.name, "log")
        open(self.log, "w").close()

    def tearDown(self):
        self.tmp.cleanup()

    def vm(self, *a, wait=True, **env):
        p = subprocess.Popen([TOOL, *a], env=dict(self.env, **env), stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             stdin=subprocess.DEVNULL, text=True)
        if not wait:
            return p
        out, err = p.communicate(timeout=60)
        return p.returncode, out, err

    def job(self, kind, name, secs, **env):
        return self.vm(kind, "bash", "-c", f"echo s{name} >> {self.log}; sleep {secs}; echo e{name} >> {self.log}", wait=False, **env)

    def lines(self):
        return open(self.log).read().split()

    def test_places(self):
        self.assertEqual(self.vm("places")[1].strip(), "2")
        self.assertEqual(self.vm("places", "3")[1].strip(), "3")
        for bad in ("0", "9", "x", "-1"):
            self.assertNotEqual(self.vm("places", bad)[0], 0, bad)
        self.assertEqual(self.vm("places")[1].strip(), "3")

    def test_runs_in_order_and_never_too_many(self):
        jobs = []
        for i in range(5):
            jobs.append(self.job("run", i, 1)); time.sleep(0.15)
        for j in jobs:
            j.communicate(timeout=60)
        running = most = 0
        for l in self.lines():
            running += 1 if l[0] == "s" else -1
            most = max(most, running)
        self.assertEqual(most, 2)
        self.assertEqual([l for l in self.lines() if l[0] == "s"], ["s0", "s1", "s2", "s3", "s4"])

    def test_a_wide_machine_takes_two_places(self):
        self.vm("places", "3")
        jobs = [self.job("run", "A", 4)]
        time.sleep(0.3)
        jobs.append(self.job("run", "W", 6, VM_PLACES="2"))      # two of three
        time.sleep(1.5)
        self.assertIn("place-2+3", self.vm("list")[1])
        jobs.append(self.job("run", "B", 0.2))
        for j in jobs:
            j.communicate(timeout=60)
        log = self.lines()
        self.assertLess(log.index("sW"), log.index("eA"))                      # beside A
        self.assertLess(log.index("sB"), log.index("eW"))                      # B had the place A gave back

    def test_two_places_where_there_is_one(self):
        self.vm("places", "1")
        self.assertEqual(self.vm("run", "true", VM_PLACES="2")[0], 0)

    def test_builds_one_at_a_time_in_order(self):
        jobs = []
        for i in range(3):
            jobs.append(self.job("build", i, 0.5)); time.sleep(0.15)
        for j in jobs:
            j.communicate(timeout=60)
        self.assertEqual(self.lines(), ["s0", "e0", "s1", "e1", "s2", "e2"])

    def test_all_waits_and_keeps_the_others_out(self):
        a = self.job("run", "R", 1.5); time.sleep(0.3)
        b = self.job("all", "A", 1.5); time.sleep(0.3)
        c = self.job("run", "S", 0.3); d = self.job("build", "B", 0.3)
        for j in (a, b, c, d):
            j.communicate(timeout=60)
        l = self.lines()
        self.assertEqual(l[:4], ["sR", "eR", "sA", "eA"], l)
        self.assertEqual(sorted(l[4:]), ["eB", "eS", "sB", "sS"], l)

    def test_side_work_waits_for_core_work(self):
        for kind in ("run", "build"):
            self.vm("places", "1")
            open(self.log, "w").close()
            jobs = [self.job(kind, "first", 1.5)]
            time.sleep(0.4)
            for name, prio in (("S1", "side"), ("S2", "side"), ("C1", "core"), ("C2", "core")):
                jobs.append(self.job(kind, name, 0.3, VM_PRIO=prio))
                time.sleep(0.2)
            self.assertIn(f"{kind} side: ", self.vm("list")[1])
            for j in jobs:
                j.communicate(timeout=60)
            self.assertEqual([l for l in self.lines() if l[0] == "s"], ["sfirst", "sC1", "sC2", "sS1", "sS2"], kind)

    def test_side_work_starts_when_nothing_waits(self):
        self.assertEqual(self.vm("run", "echo", "a", VM_PRIO="side")[1], "a\n")
        self.assertEqual(self.vm("build", "echo", "b", VM_PRIO="side")[1], "b\n")
        self.assertNotEqual(self.vm("run", "true", VM_PRIO="high")[0], 0)

    def test_result_and_input(self):
        self.assertEqual(self.vm("run", "bash", "-c", "exit 7")[0], 7)
        r, out, err = self.vm("run", "bash", "-c", "exit 124")
        self.assertEqual((r, err), (124, ""))
        r, out, err = self.vm("run", "echo", "a b", "c")
        self.assertEqual(out, "a b c\n")

    def test_time_limit_ends_everything(self):
        t = time.time()
        r, out, err = self.vm("run", "bash", "-c", f"bash -c 'trap \"\" TERM; sleep {LEFT[0]}' & wait", VM_LIMIT="1")
        self.assertEqual(r, 124)
        self.assertIn("time limit", err)
        self.assertLess(time.time() - t, 30)          # not the 47 s of the command
        self.assertNotEqual(subprocess.run(["pgrep", "-f", f"^sleep {LEFT[0]}$"], stdout=subprocess.DEVNULL).returncode, 0)
        for bad in ("0", "10m", ""):
            if bad:
                self.assertNotEqual(self.vm("run", "true", VM_LIMIT=bad)[0], 0, bad)

    def test_ended_tool_ends_its_command(self):
        p = self.vm("run", "sleep", LEFT[1], wait=False)
        time.sleep(1); p.terminate(); p.communicate(timeout=30)
        self.assertNotEqual(subprocess.run(["pgrep", "-f", f"^sleep {LEFT[1]}$"], stdout=subprocess.DEVNULL).returncode, 0)
        self.assertEqual(self.vm("run", "echo", "free")[1], "free\n")

    def test_killed_tool_keeps_its_place_until_the_command_ends(self):
        self.vm("places", "1")
        p = self.vm("run", "sleep", "4", wait=False)
        time.sleep(1); p.kill(); p.wait(timeout=30)          # the tool only: its command runs on
        t = time.time()
        self.assertEqual(self.vm("run", "true")[0], 0)
        self.assertGreater(time.time() - t, 1.5)
        p.communicate(timeout=30)

    def test_dead_tickets_are_passed(self):
        self.vm("places")
        d = self.env["VMSLOT_DIR"]
        open(os.path.join(d, "row.build", f"000000000000.{os.getpid()}.1"), "w").close()   # our number, not our start
        open(os.path.join(d, "row.run", "000000000000.1.1"), "w").close()
        self.assertEqual(self.vm("build", "true")[0], 0)
        self.assertEqual(self.vm("run", "true")[0], 0)
        self.assertEqual(os.listdir(os.path.join(d, "row.build")) + os.listdir(os.path.join(d, "row.run")), [])

    def test_no_lock_no_start(self):
        self.vm("places")
        os.mkdir(os.path.join(self.env["VMSLOT_DIR"], "build.lock"))
        r, out, err = self.vm("build", "echo", "started")
        self.assertNotEqual(r, 0)
        self.assertEqual(out, "")

    def test_inside_another_sign_up(self):
        r, out, err = self.vm("all", "bash", "-c", f"{TOOL} run echo one; {TOOL} build echo two; {TOOL} all echo three")
        self.assertEqual(out, "one\ntwo\n")
        self.assertIn("wait for itself", err)
        self.assertEqual(self.vm("build", TOOL, "build", "echo", "four")[1], "four\n")

    def test_list(self):
        p = self.vm("run", "sleep", "2", wait=False, VM_WHO="a|b c")
        time.sleep(0.7)
        out = self.vm("list")[1].splitlines()
        p.communicate(timeout=30)
        self.assertEqual(len(out), 2, out)
        self.assertEqual(out[1].split()[:2], ["a_b_c", "place-1"], out)
        self.assertEqual(len(self.vm("list")[1].splitlines()), 1)


if __name__ == "__main__":
    unittest.main()
