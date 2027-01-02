"""Exercise the signed format on tiny in-memory FAT inventories."""
import argparse
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from cryptography.hazmat.primitives import serialization as ser
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

from tools import make_update as update
from tools.calicos_compress import compress


class UpdateTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(dir="/tmp")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.key = Ed25519PrivateKey.generate()
        self.public = self.key.public_key()
        seed = self.root / "seed"
        seed.write_bytes(self.key.private_bytes(ser.Encoding.Raw, ser.PrivateFormat.Raw,
                                                ser.NoEncryption()))
        self.args = argparse.Namespace(key=seed, image=None, previous=None, loader=False,
                                       notes=None, version="1.0.0", date="2026-12-30",
                                       allow_missing_notes=True, directory=self.root / "one")
        self.tree = {path: b"binary" for path in update.REQUIRED}
        self.tree["System/Compiler/Compiler.BIN.Z"] = compress(b"binary")
        self.tree["StartOS.HC.Z"] = compress(b"// What it is: Startup\n// What changed: Faster\n" * 5)
        self.tree["Games/A/File.HC"] = b"one"
        self.tree["Programs/B/File.HC"] = b"two"

    def make(self):
        with patch.object(update, "image_files", return_value=self.tree.items()):
            return update.pack(self.args)

    def test_rebuild(self):
        first = self.args.directory
        doc = self.make()
        self.assertEqual(doc["files"]["StartOS.HC.Z"]["what"], "Startup")
        self.assertEqual(doc["files"]["Games/A/File.HC"]["part"], "Games/A")
        self.args.directory = self.root / "two"
        self.tree = dict(reversed(list(self.tree.items())))
        self.make()

        def snapshot(folder):
            return {p.relative_to(folder): p.read_bytes() for p in folder.rglob("*") if p.is_file()}
        self.assertEqual(snapshot(first), snapshot(self.args.directory))

    def test_delta(self):
        first = self.args.directory
        self.make()
        self.args.previous = first / update.MANIFEST
        self.args.directory = self.root / "delta"
        del self.tree["Games/A/File.HC"]
        self.tree["Tools/Linux/CALICOSZ"] = b"tool"
        self.tree["System/New"] = b"new"
        self.tree["Programs/B/File.HC"] = b"edit"
        with self.assertRaisesRegex(ValueError, "increase"):
            self.make()
        self.args.version = "1.0.1"
        doc = self.make()
        self.assertEqual(doc["files"]["Tools/Linux/CALICOSZ"]["part"], "Tools/Linux")
        self.assertEqual(doc["removed"], {"Games/A/File.HC": ""})
        self.assertEqual({p for p, r in doc["files"].items() if r["send"]},
                         {"System/New", "Programs/B/File.HC", "Tools/Linux/CALICOSZ"})
        update.verify(self.args.directory, self.public, self.args.previous)
        self.assertFalse((self.args.directory / "files/Kernel.BIN.C").exists())
        (first / update.SIGNATURE).write_bytes(b"bad")
        with self.assertRaisesRegex(ValueError, "signature"):
            update.verify(self.args.directory, self.public, self.args.previous)

    def test_signed_inconsistent_delta(self):
        self.make()
        self.args.previous = self.args.directory / update.MANIFEST
        self.args.directory = self.root / "delta"
        self.args.version = "1.0.1"
        doc = self.make()
        self.assertFalse(any(row["send"] for row in doc["files"].values()))
        doc["files"]["Kernel.BIN.C"]["size"] += 1
        raw = update.encode(doc)
        (self.args.directory / update.MANIFEST).write_bytes(raw)
        (self.args.directory / update.SIGNATURE).write_bytes(self.key.sign(raw))
        with self.assertRaisesRegex(ValueError, "size differs"):
            update.verify(self.args.directory, self.public, self.args.previous)

    def test_notes(self):
        self.args.allow_missing_notes = False
        with self.assertRaisesRegex(ValueError, "missing notes"):
            self.make()
        self.assertFalse(self.args.directory.exists())
        self.args.notes = self.root / "notes"
        self.args.notes.write_bytes(update.encode({p: dict(what="Test", change="New")
                                                   for p in self.tree if p != "StartOS.HC.Z"}))
        self.make()

    def test_tampering(self):
        self.make()
        out = self.args.directory

        def reject():
            with self.assertRaises(ValueError):
                update.verify(out, self.public)
        with self.assertRaisesRegex(ValueError, "signature"):
            update.verify(out, Ed25519PrivateKey.generate().public_key())
        extra = out / "extra"
        extra.touch()
        reject()
        extra.unlink()
        payload = out / "files/Games/A/File.HC"
        for data in (b"two", b"longer"):
            payload.write_bytes(data)
            reject()
        payload.unlink()
        reject()
        outside = self.root / "outside"
        outside.write_bytes(b"one")
        payload.symlink_to(outside)
        reject()
        payload.unlink()
        payload.write_bytes(b"one")
        manifest = out / update.MANIFEST
        manifest.write_bytes(manifest.read_bytes() + b" ")
        reject()

    def test_signed_hostile_paths(self):
        doc = self.make()
        out = self.args.directory
        row = doc["files"].pop("Games/A/File.HC")
        for path in ("../etc", "System/../etc", "System//x", "System/./x", "System/a.",
                     "System/..\\Home", "/System/x", "C:/etc/a", "etc/x", "uSeRs/a",
                     "Home/x", "Logs/x", "System/a:b", update.LOADER):
            with self.subTest(path=path):
                doc["files"][path] = row
                raw = update.encode(doc)
                (out / update.MANIFEST).write_bytes(raw)
                (out / update.SIGNATURE).write_bytes(self.key.sign(raw))
                with self.assertRaises(ValueError):
                    update.verify(out, self.public)
                del doc["files"][path]

    def test_repo_key_refused_before_read(self):
        self.args.key = update.ROOT / "tools/make_update.py"
        with self.assertRaisesRegex(ValueError, "outside repositories"):
            self.make()

    def test_fat_selection_and_secret_refusal(self):
        managed = update.REQUIRED | {"Tools/Linux/CALICOSZ", "Tools/Linux/make_calicosz"}
        listing = sorted(managed | {update.LOADER, "etc/config", "Home/a",
                                            "Logs/a", "Users/a", "Temp/x", "Downloads/x"})
        def fake(command, image, sector, names):
            if command == "mdir":
                return "".join("::/" + p + "\n" for p in listing).encode()
            self.assertIn(names[0][3:], managed | {update.LOADER})
            return b"body"
        with patch.object(update, "mtools", side_effect=fake):
            self.assertEqual(set(dict(update.image_files(Path(__file__), False))), managed)
            self.assertEqual(dict(update.image_files(Path(__file__), True)), {update.LOADER: b"body"})
            listing.append("ETC/Ssh/KEYS.hc")
            with self.assertRaisesRegex(ValueError, "SSH keys"):
                list(update.image_files(Path(__file__), False))


if __name__ == "__main__":
    unittest.main()
