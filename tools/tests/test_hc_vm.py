"""hc_vm.py's preparation of the disk, without a virtual machine: python3 -B -m unittest tools.tests.test_hc_vm"""
import os
import tempfile
import unittest
from pathlib import Path

from tools.tests import hc_vm, slot_vm as sv


class Clear(unittest.TestCase):
    def test_results_of_an_earlier_run_go(self):
        with tempfile.TemporaryDirectory() as d:
            raw = Path(d) / "disk.raw"
            raw.touch()
            os.truncate(raw, sv.C*512 + (20 << 20))
            c = f"{raw}@@{sv.C*512}"
            sv.run("mformat", "-i", c, "::")
            sv.run("mmd", "-i", c, "::/Home")
            names = [f"{name}.TXT" for name in (*hc_vm.TESTS, "HcDone")]
            for name in (*names, "Mine.TXT"):
                sv.run("mcopy", "-i", c, "-", "::/Home/" + name, data=b"done")
            hc_vm.clear(raw)
            left = sv.run("mdir", "-b", "-i", c, "::/Home").decode()
            self.assertEqual(left.split(), ["::/Home/Mine.TXT"])


if __name__ == "__main__":
    unittest.main()
