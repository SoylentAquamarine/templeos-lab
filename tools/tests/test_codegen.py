"""Compiler tests of tools/tests/codegen that run on the host, with a build's own compiler (host.py). No virtual
machine, but a finished build, as test_prompt_lang.py. Without one they are skipped.

Not here: assign.py, bits.py and constants.py only write test programs, to be run by hand."""
import shutil
import subprocess
import sys
import unittest

from tools.tests.test_prompt_lang import CODEGEN, image


class Codegen(unittest.TestCase):
    def run_one(self, name):
        img = image()
        if not img or not img.exists():
            self.skipTest("no built image")
        if not shutil.which("gcc") or not shutil.which("mcopy"):
            self.skipTest("needs gcc and mtools")
        p = subprocess.run([sys.executable, "-B", CODEGEN / "host.py", img, CODEGEN / name], capture_output=True,
                           text=True, timeout=300)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_continue(self):
        self.run_one("Continue.HC")

    def test_and_or_warning(self):
        self.run_one("AndOrWarn.HC")


if __name__ == "__main__":
    unittest.main()
