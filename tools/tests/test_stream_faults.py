"""What stream_vm.py makes of a recording. Starts no virtual machine: python3 -B -m unittest tools.tests.test_stream_faults"""
import struct
import unittest

from tools.tests.stream_vm import faults

WANT = b"".join(struct.pack("<HH", (i * 7919 + 12345) & 0xFFFF, (i * 104729 + 54321) & 0xFFFF) for i in range(20000))


def cut(a, b):
    return WANT[a * 4:b * 4]


class Faults(unittest.TestCase):
    def test_exact(self):
        self.assertEqual(faults(WANT + bytes(4000), WANT), [])

    def test_silence_and_one_frame_lost(self):
        got = cut(0, 256) + bytes(32 * 4) + cut(256, 1001) + cut(1002, 20000) + bytes(4000)
        self.assertEqual(faults(got, WANT), [(256, 32, "of silence"), (1001, 1, "left out")])

    def test_end_missing(self):
        got = cut(0, 256) + bytes(32 * 4) + cut(256, 19999)
        self.assertEqual(faults(got, WANT), [(256, 32, "of silence"), (19999, 1, "left out")])
        self.assertIn("left out", [x[2] for x in faults(got + bytes(4000), WANT)])

    def test_again(self):
        self.assertEqual(faults(cut(0, 4096) + cut(2048, 20000), WANT), [(4096, 2048, "again")])


if __name__ == "__main__":
    unittest.main()
