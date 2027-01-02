"""Run from the repository root with python3 -B -m unittest tools.tests.test_power_cut."""

from pathlib import Path
import shlex
import signal
import struct
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

if __package__:
    from . import power_cut as pc
else:
    import power_cut as pc


def header(*values):
    return struct.pack("<4Q", *values).ljust(512, b"\0")


def record(sector, data, flags=0):
    return header(sector, len(data), flags, 0) + b"".join(
        bytes([value]) * 512 for value in data)


def log_bytes(*records):
    return header(0x6a736677736872, 1, len(records), 512) + b"".join(records)


class PowerCut(unittest.TestCase):
    def setUp(self):
        root = Path(__file__).resolve().parents[2] / "build" / "vm"
        root.mkdir(parents=True, exist_ok=True)
        temp = tempfile.TemporaryDirectory(dir=root)
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)
        self.base = self.work / "base raw"
        self.log = self.work / "log"
        self.original = b"x" * (512 * 512)
        self.base.write_bytes(self.original)
        self.log.write_bytes(log_bytes(
            record(1, b"abcd"), header(0, 0, pc.FLUSH, 0),
            header(0, 0, pc.MARK, 3)[:32] + b"tag".ljust(480, b"\0"),
            header(2, 1, pc.DISCARD, 0), record(3, b"ef", pc.FUA)))

    def tearDown(self):
        self.assertEqual(self.base.read_bytes(), self.original)

    def replay(self, n, blocks=0, seed=None):
        out = self.work / "out"
        entries = pc.read_log(self.log, len(self.original))
        pc.make(self.base, self.log, entries, pc.Cut(n, blocks), out, seed)
        data = out.read_bytes()
        out.unlink()
        return data

    def cli(self, *args):
        return subprocess.run([sys.executable, "-B", pc.__file__, *args],
                              capture_output=True, text=True, timeout=8)

    def test_flags_and_partial(self):
        self.assertEqual(self.replay(0), self.original)
        self.assertEqual(self.replay(0, 2)[::512][:6], b"xabxxx")
        self.assertEqual(self.replay(4, 1)[::512][:6], b"xa\0edx")
        self.assertEqual(self.replay(5)[::512][:6], b"xa\0efx")
        listing = self.cli("list", self.log)
        for flag in ("flush", "FUA", "mark", "discard"):
            self.assertIn(flag, listing.stdout)
        self.assertEqual(self.cli("points", self.log, "--every", "2").stdout.split(),
                         ["0+1", "1", "3", "4+1"])

    def test_invalid_cuts_and_alias(self):
        for n, k in ((-1, 0), (0, 4), (1, 1), (3, 1), (5, 1), (6, 0)):
            with self.assertRaises(ValueError):
                self.replay(n, k)
        alias = self.work / "alias"
        alias.hardlink_to(self.base)
        self.assertEqual(self.cli("make", self.base, self.log, "1", alias).returncode, 2)

    def test_damage(self):
        valid = self.log.read_bytes()
        for bad in (valid[:20], valid[:513], valid[:-1], valid + b"x",
                    b"x" + valid[1:], header(pc.MAGIC, 2, 0, 512),
                    header(pc.MAGIC, 1, 0, 4096), log_bytes(record(512, b"a")),
                    log_bytes(header(0, 0, pc.MARK, 481)),
                    log_bytes(record(0, b"a", 128)), log_bytes(header(0, 0, 0, 0))):
            self.log.write_bytes(bad)
            with self.assertRaises(ValueError):
                pc.read_log(self.log, len(self.original))

    def test_dropped_writes(self):
        self.log.write_bytes(log_bytes(
            record(0, b"a"), header(0, 0, pc.FLUSH, 0), record(1, b"b"),
            header(0, 0, pc.FLUSH, 0), record(2, b"c", pc.FUA),
            *(record(i, b"d") for i in range(3, 35)), header(0, 0, pc.FLUSH, 0)))
        data = self.replay(37, seed=42)
        self.assertEqual(data, self.replay(37, seed=42))
        self.assertNotEqual(data, self.replay(37, seed=43))
        self.assertEqual(data[:1536:512], b"abc")
        self.assertEqual(set(data[1536:35*512:512]), set(b"dx"))
        self.assertEqual(self.replay(38, seed=42), self.replay(38))

    def runner(self, code):
        return ["run", self.base, self.log, "--work", self.work / "checks",
                "--check", shlex.join([sys.executable, "-B", "-c", code, "{disk}"])]

    def test_runner(self):
        result = self.cli(*self.runner("import sys; print(open(sys.argv[1], 'rb').read(1)); sys.exit(3)"),
                          "--jobs", "2", "--points", "0+1", "2", "5")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.count("b'x'"), 3)
        self.assertIn("3 checks, 3 failed", result.stdout)
        result = self.cli(*self.runner("import time; time.sleep(5)"),
                          "--points", "1", "--timeout", ".1")
        self.assertIn("FAIL 1 timeout", result.stdout)
        self.assertFalse(list((self.work / "checks").iterdir()))

    def test_free_space(self):
        argv = ["power_cut", *map(str, self.runner("raise AssertionError")), "--jobs", "2"]
        usage = mock.Mock(free=len(self.original))
        with mock.patch.object(sys, "argv", argv), mock.patch.object(
                pc.shutil, "disk_usage", return_value=usage), mock.patch(
                "argparse.ArgumentParser.error", side_effect=ValueError("no space")) as error:
            with self.assertRaises(ValueError):
                pc.main()
            self.assertIn("insufficient space", error.call_args.args[0])

    def test_interrupt(self):
        ready = self.work / "ready"
        code = f"import time; open({str(ready)!r}, 'w').close(); time.sleep(6)"
        # What a shell starts in the background ignores Ctrl-C, and its children would too
        with subprocess.Popen([sys.executable, "-B", pc.__file__, *self.runner(code)],
                              preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL)) as child:
            try:
                for _ in range(100):
                    if ready.exists():
                        break
                    time.sleep(.02)
                self.assertTrue(ready.exists())
                child.send_signal(signal.SIGINT)
                self.assertEqual(child.wait(timeout=2), 130)
            finally:
                if child.poll() is None:
                    child.kill()
        self.assertFalse(list((self.work / "checks").iterdir()))

    def test_qemu_io(self):
        overlay = self.work / "overlay"
        log = self.work / "real log"
        args = pc.qemu_args(self.base, overlay, log, "nvme")
        # Use exactly the printed graph. A full cluster discard lets qcow2
        # unmap the cluster even when the backing file has nonzero data.
        subprocess.run(["qemu-io", "json:" + args[1],
                        "-c", "write -P 0x11 512 4096", "-c", "flush",
                        "-c", "write -P 0xaa 1024 512",
                        "-c", "write -P 0xbb 65536 65536",
                        "-c", "discard 65536 65536"],
                       check=True, stdout=subprocess.PIPE, timeout=8)
        expected = self.work / "expected"
        subprocess.run(["qemu-img", "convert", "-f", "qcow2", "-O", "raw",
                        overlay, expected], check=True, timeout=8)
        entries = pc.read_log(log)
        self.assertTrue(any(e.flags & pc.FLUSH for e in entries))
        self.assertTrue(any(e.flags & pc.DISCARD for e in entries))
        self.assertGreaterEqual(sum(bool(e.write) for e in entries), 3)
        out = self.work / "actual"
        result = self.cli("make", self.base, log, str(len(entries)), out)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(out.read_bytes(), expected.read_bytes())


if __name__ == "__main__":
    unittest.main()
