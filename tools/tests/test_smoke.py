"""Host tests for tools/qemu/smoke.py. Run with python3 -B -m unittest tools.tests.test_smoke."""
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'qemu'))
import smoke  # noqa: E402


class Parse(unittest.TestCase):
    def test_pass_fail_done(self):
        text = ('firmware noise SMOKE|START\r\nSMOKE|BEGIN|a\nSMOKE|PASS|a\nother\n'
                'SMOKE|BEGIN|b\nSMOKE|FAIL|b|size 3 | not 4\nSMOKE|DONE\n')
        self.assertEqual(smoke.parse(text),
                         (True, {'a': (True, ''), 'b': (False, 'size 3 | not 4')}, None, True))

    def test_running_and_half_written_line(self):
        started, results, running, done = smoke.parse('SMOKE|START\nSMOKE|BEGIN|a\nSMOKE|PASS|a')
        self.assertEqual((started, results, running, done), (True, {}, 'a', False))

    def test_nothing(self):
        self.assertEqual(smoke.parse(''), (False, {}, None, False))
        self.assertEqual(smoke.parse('SMOKE|STA'), (False, {}, None, False))

    def test_first_result_wins(self):
        results = smoke.parse('SMOKE|FAIL|a|x\nSMOKE|PASS|a\n')[1]
        self.assertEqual(results, {'a': (False, 'x')})


class Report(unittest.TestCase):
    def statuses(self, results, running, why):
        return [r[1] for r in smoke.report(['a', 'b', 'c'], results, running, why)]

    def test_all_pass(self):
        self.assertEqual(self.statuses({n: (True, '') for n in 'abc'}, None, ''), ['PASS'] * 3)

    def test_missing_result_is_not_a_pass(self):
        self.assertEqual(self.statuses({'a': (True, '')}, None, ''), ['PASS', 'NOT RUN', 'NOT RUN'])

    def test_timeout_is_blamed_on_the_running_check(self):
        self.assertEqual(self.statuses({'a': (False, 'x')}, 'b', 'time limit of 5 s'),
                         ['FAIL', 'TIMEOUT', 'NOT RUN'])

    def test_timeout_before_the_first_check(self):
        self.assertEqual(self.statuses({}, None, 'time limit of 5 s waiting for the desktop'),
                         ['TIMEOUT', 'NOT RUN', 'NOT RUN'])

    def test_qemu_ended(self):
        self.assertEqual(self.statuses({}, 'a', 'QEMU ended'), ['NOT RUN'] * 3)


class Disks(unittest.TestCase):
    def test_tag_offsets_skip_the_efi_partition(self):
        mbr = bytearray(512)
        struct.pack_into('<B3xI', mbr, 450, 0xEF, 4)
        image = bytearray(mbr) + bytearray(512 * 7)
        image[600:616] = image[2100:2116] = smoke.USB_TAG
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'i.raw'
            path.write_bytes(image)
            self.assertEqual(smoke.sata_tag_offsets(path), [600])
            path.write_bytes(bytes(mbr) + bytes(512 * 7))
            with self.assertRaises(RuntimeError):
                smoke.sata_tag_offsets(path)

    @unittest.skipUnless(all(shutil.which(c) for c in ('mkfs.fat', 'mcopy', 'mmd', 'mtype',
                                                       'fsck.fat')), 'needs mtools, dosfstools')
    def test_fat_check_on_the_host(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            disk = smoke.fixture('fat', tmp)
            ok, reason = smoke.check_fat_on_host(disk, tmp)
            self.assertFalse(ok)        # the guest never wrote its file
            self.assertIn('KEEP.BIN', reason)
            keep = tmp / 'KEEP.BIN'
            keep.write_bytes(bytes((n + 3) & 255 for n in range(5000)))
            for start in (2048, 6144):
                subprocess.run(['mcopy', '-i', '%s@@%d' % (disk, start * 512), keep, '::/'],
                               check=True)
            self.assertEqual(smoke.check_fat_on_host(disk, tmp), (True, ''))
            with disk.open('r+b') as f:     # damage the first FAT of the first volume
                f.seek(2049 * 512)
                f.write(b'\xff' * 64)
            self.assertFalse(smoke.check_fat_on_host(disk, tmp)[0])


class Script(unittest.TestCase):
    def test_every_check_is_run_and_named(self):
        for group in smoke.GROUPS.values():
            text = smoke.checks.script(group.checks)
            for i, (name, _) in enumerate(group.checks):
                self.assertIn('SmRun("%s",&SmCheck%d);' % (name, i), text)
            self.assertTrue(text.endswith(';;\n'))
            self.assertNotIn('$', text.replace('$$', ''))     # DolDoc command character; two are one dollar sign
            self.assertNotIn('continue', text)


if __name__ == '__main__':
    unittest.main()
