"""The Command Prompt's language on the host: a line taken apart, masks, search words and "did you mean"
(tools/tests/codegen/PromptLang.HC, run by host.py with CalicOS's own compiler). No virtual machine, but a
finished build: CALICOS_IMAGE, or the newest build/calicos-*.raw. Without one the test is skipped."""
import os
import shutil
import subprocess
import sys
import unittest
from pathlib import Path

TOP = Path(__file__).resolve().parents[2]
CODEGEN = TOP / "tools/tests/codegen"


def image():
    if os.environ.get("CALICOS_IMAGE"):
        return Path(os.environ["CALICOS_IMAGE"])
    built = sorted(TOP.glob("build/calicos-*.raw"), key=lambda p: p.stat().st_mtime)
    return built[-1] if built else None


class PromptLang(unittest.TestCase):
    def test_language(self):
        img = image()
        if not img or not img.exists():
            self.skipTest("no built image")
        if not shutil.which("gcc") or not shutil.which("mcopy"):
            self.skipTest("needs gcc and mtools")
        p = subprocess.run([sys.executable, "-B", CODEGEN / "host.py", img, CODEGEN / "PromptLang.HC"],
                           capture_output=True, text=True, timeout=120)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)


if __name__ == "__main__":
    unittest.main()
