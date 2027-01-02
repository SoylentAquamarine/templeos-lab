"""No link or #include in src/ names something under Programs/Examples that isn't there.

python3 -B -m unittest tools.tests.test_examples_links
"""
import re
import unittest
from pathlib import Path

SRC = Path(__file__).resolve().parents[2] / "src"
# A string in quotes, also \" inside a menu's command, that names a path there: links, #include, Cd(), menus.
# Plain text, as in the change log, is no link.
NAMED = re.compile(rb'"([A-Za-z:]*/?Programs/Examples(?:/[^"\\\n]*)?)(?=\\?")')


def missing(data, src=SRC):
    """The paths named in DATA that aren't in SRC"""
    out = []
    for m in NAMED.finditer(data):
        path = m[1].decode("latin-1")
        rest = path[path.index("Programs/Examples"):].split(",")[0].split(";")[0].rstrip("/")
        parts = rest.split("/")
        if "*" in parts[-1] or "?" in parts[-1]:  # a mask: its folder
            rest = "/".join(parts[:-1])
        rest = rest.removesuffix(".Z")  # on the disk the sources are packed
        if not any((src / (rest + end)).exists() for end in ("", ".HC")):  # #include may leave .HC off
            out.append(path)
    return out


class ExamplesLinks(unittest.TestCase):
    def test_src(self):
        wrong = {str(p.relative_to(SRC)): m for p in sorted(SRC.rglob("*"))
                 if p.is_file() and (m := missing(p.read_bytes()))}
        self.assertEqual(wrong, {})

    def test_finds(self):
        for line in (b'$LK,"::/Programs/Examples/Gone.HC"$', b'$LK,"x",A="FF:::/Programs/Examples/Gone/Data.HC,doc_e"$',
                     b'#include "::/Programs/Examples/Gone"', b'$MA,LM="Cd(\\"::/Programs/Examples/Gone\\");Dir;\\n"$'):
            self.assertTrue(missing(line), line)
        for line in (b'#include "::/Programs/Examples/Sqlite"', b'Cd("::/Programs/Examples");',
                     b'$LK,"x",A="FI:::/Programs/Examples/Sqlite.HC.Z"$'):
            self.assertEqual(missing(line), [], line)


if __name__ == "__main__":
    unittest.main()
