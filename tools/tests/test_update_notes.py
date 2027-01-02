"""Check the finished system inventory without building or reading an image."""
import json
import unittest
from pathlib import Path

from tools.make_update import STARTUP


ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "src"
NOTES = ROOT / "tools/update_notes.json"
GENERATED = {
    "Kernel.BIN.C",
    "System/Kernel/Kernel.MAP.Z",
    "System/Compiler/Compiler.BIN.Z",
    "System/Compiler/Compiler.MAP.Z",
}


def managed_paths():
    # build.sh packs these files before copying them to the system drive.
    packed = {line.strip() for line in (SRC / "PACKED.TXT").read_text().splitlines()
              if line.strip() and not line.startswith("#")}
    paths = GENERATED.copy()
    for file in SRC.rglob("*"):
        name = file.relative_to(SRC).as_posix()
        if not file.is_file() or not (name.startswith(("Games/", "Programs/", "System/", "Tools/"))
                                      or name.removesuffix(".Z") in STARTUP):
            continue
        if name in packed:
            name += ".Z"
        paths.add(name)
    return paths


class UpdateNotesTests(unittest.TestCase):
    def test_notes(self):
        def unique_object(pairs):
            # Normal JSON decoding silently keeps the last duplicate.
            obj = {}
            for key, value in pairs:
                self.assertNotIn(key, obj, f"Repeated key {key}")
                obj[key] = value
            return obj

        raw = NOTES.read_bytes().decode("utf-8")
        notes = json.loads(raw, object_pairs_hook=unique_object)
        self.assertIsInstance(notes, dict)
        self.assertEqual(list(notes), sorted(notes))
        self.assertEqual(set(notes), managed_paths())
        self.assertTrue(raw.endswith("\n"))
        lines = raw.splitlines()
        self.assertEqual(len(lines), len(notes) + 2)
        seen = {}
        for line, (name, entry) in zip(lines[1:-1], notes.items(), strict=True):
            with self.subTest(path=name):
                self.assertEqual(json.loads("{" + line.rstrip(",") + "}"), {name: entry})
                self.assertIsInstance(entry, dict)
                self.assertEqual(set(entry), {"what"})
                what = entry["what"]
                self.assertIsInstance(what, str)
                self.assertEqual(what, " ".join(what.split()))
                self.assertTrue(4 <= len(what.split()) <= 14, what)
                self.assertFalse(what.endswith("."))
                self.assertNotIn(what.casefold(), seen, f"Also used by {seen.get(what.casefold())}")
                seen[what.casefold()] = name


if __name__ == "__main__":
    unittest.main()
