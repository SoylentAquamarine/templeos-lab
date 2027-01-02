"""units.py on made-up trees: a skipped, missing or unfinished test is never "passed". No virtual machine.
python3 -B -m unittest tools.tests.test_units"""
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent

GOOD = "import unittest\nclass T(unittest.TestCase):\n    def test_a(self):\n        pass\n"


def test(body):
    return "import os, time, unittest\nclass T(unittest.TestCase):\n    def test_a(self):\n        " + body + "\n"


class Units(unittest.TestCase):
    def run_(self, files, listed=None, args=(), **env):
        with tempfile.TemporaryDirectory() as d:
            tests = Path(d) / "tools/tests"
            tests.mkdir(parents=True)
            shutil.copy(HERE / "units.py", tests)
            for name, text in files.items():
                (tests / f"{name}.py").write_text(text)
            (tests / "units.list").write_text("\n".join(files if listed is None else listed))
            (Path(d) / "a.raw").write_text("x")
            p = subprocess.run([sys.executable, "-B", str(tests / "units.py"), *args], cwd=d, capture_output=True,
                               text=True, env=dict(os.environ, **env), timeout=300)
            return p.returncode, p.stdout

    def failed(self, said, *a, **k):
        code, out = self.run_(*a, **k)
        self.assertEqual(code, 1, out)
        self.assertIn(said, out)

    def test_all_well(self):
        code, out = self.run_({"test_a": GOOD, "test_b": GOOD})
        self.assertEqual(code, 0, out)
        self.assertIn("units: 2 tests", out)

    def test_a_skip_is_named_and_fails(self):
        self.failed("test_a.T.test_a skipped: no tool", {"test_a": test("self.skipTest('no tool')")})

    def test_a_listed_skip_is_said_and_passes(self):
        text = test("self.skipTest('install 7zip')")
        code, out = self.run_({"test_udf": text})
        self.assertEqual(code, 0, out)
        self.assertIn("left out: test_udf.T.test_a skipped: install 7zip", out)
        self.failed("test_a.T.test_a skipped", {"test_a": text})        # listed for another file
        self.failed("skipped: no built image", {"test_codegen": test("self.skipTest('no built image')")},
                    args=["a.raw"])                                      # right only without an image

    def test_a_file_that_is_gone_or_new(self):
        self.failed("test_b: in units.list, but there is no such file", {"test_a": GOOD}, ["test_a", "test_b"])
        self.failed("test_a: not in units.list", {"test_a": GOOD}, [])
        self.failed("give no test file", {}, [])
        self.failed("test_a: no test in it", {"test_a": "import unittest\n"})
        self.failed("test_a: it can't be loaded", {"test_a": "import no_such_module\n"})

    def test_a_process_that_ends_early(self):
        self.failed("never said that its tests had ended", {"test_a": test("os._exit(0)")})

    def test_the_image(self):
        self.failed("no such image", {"test_a": GOOD}, args=["gone.raw"])
        both = test("self.assertEqual([os.environ[k][-5:] for k in ('CALICOS_IMAGE', 'RELEASE_IMAGE')], ['a.raw']*2)")
        code, out = self.run_({"test_a": both}, args=["a.raw"])
        self.assertEqual(code, 0, out)

    def test_the_time_limit(self):
        start = time.time()
        self.failed("never said", {"test_a": test("time.sleep(200)")}, VM_LIMIT="2")
        self.assertLess(time.time() - start, 150)


if __name__ == "__main__":
    unittest.main()
