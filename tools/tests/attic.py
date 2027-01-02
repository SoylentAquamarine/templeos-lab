#!/usr/bin/env python3
"""The examples that no longer come with CalicOS (attic/Examples), for tests that run them.

    python3 -B tools/tests/attic.py IMAGE COPY      # COPY: IMAGE with them in C:/Programs/Examples

put() writes them packed, as tools/build.sh did when they were part of the image.
"""
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "tools"))
from calicos_compress import compress  # noqa: E402
from tools.tests import slot_vm as sv  # noqa: E402

FOLDER = ROOT / "attic/Examples"


def put(disk, names=None):
    """Into the C: drive DISK (mtools' image@@offset): NAMES, paths in attic/Examples; without them all"""
    files = [FOLDER / n for n in names] if names else sorted(p for p in FOLDER.rglob("*") if p.is_file())
    with tempfile.TemporaryDirectory() as d:
        for f in files:
            to = Path(d) / (str(f.relative_to(FOLDER)) + ".Z")
            to.parent.mkdir(parents=True, exist_ok=True)
            to.write_bytes(compress(f.read_bytes()))
        sv.run("mcopy", "-s", "-o", "-Q", "-i", disk, *sorted(Path(d).iterdir()), "::/Programs/Examples/")


def image(source, copy):
    """A copy of the image SOURCE with all of them"""
    sv.run("cp", "--sparse=always", source, copy)
    put(f"{copy}@@{sv.C*512}")
    return Path(copy)


if __name__ == "__main__":
    image(*sys.argv[1:3])
