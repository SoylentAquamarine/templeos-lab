"""The dictionary in the source: ten words of our own, and both files are what Words.TXT says.
ACDictGen.HC makes them on CalicOS; tools/tests/dictionary_vm.py checks that it makes these bytes."""
import struct
import unittest
from pathlib import Path

FOLDER = Path(__file__).resolve().parents[2] / "src/System/Adam/AutoComplete"
BLOCK = 0x4000  # ACD_BLK_SIZE


def words():
    rows = [line.split("|") for line in (FOLDER / "Words.TXT").read_text("latin-1").splitlines()]
    return [(word, part, meaning) for word, part, meaning in rows]


def built(rows):
    """The two files, as ACDGen writes them"""
    defs, listed, last = bytearray(), bytearray(), None
    for word, part, meaning in rows:
        if word != last:
            listed += b"\1" + word.encode() + b"\0" + struct.pack("<H", len(defs)//BLOCK)
            defs += b"\1" + word.encode() + b"\0"
        defs += b"\4" + part.encode() + b"\0\2" + meaning.encode() + b"\0"
        last = word
    return bytes(defs + b"\0"), bytes(listed + b"\0")


class DictionaryTests(unittest.TestCase):
    def test_files_are_what_the_words_say(self):
        defs, listed = built(words())
        self.assertEqual((FOLDER / "ACDefs.DATA").read_bytes(), defs)
        self.assertEqual((FOLDER / "ACWords.DATA").read_bytes(), listed)

    def test_words(self):
        names = [word for word, _, _ in words()]
        self.assertEqual(len(set(names)), 10)
        self.assertEqual(names, sorted(names, key=str.upper))
        for word, _, meaning in words():
            with self.subTest(word):
                self.assertTrue(meaning.endswith("."))
                self.assertNotIn(word, meaning.lower().replace(",", " ").split())  # The quiz would give it away
                self.assertNotIn("$", meaning)


if __name__ == "__main__":
    unittest.main()
