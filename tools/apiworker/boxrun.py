#!/usr/bin/env python3
"""Runs in a place of the fleet (never started directly, AGENTS.md): a virtual machine inside a box without network.

    boxrun.py IMAGE test TREE SCRIPT [ARGS...]      a test of a job's tree, on a throwaway copy of it
    boxrun.py IMAGE guest FOLDER PARENT             the machine "qemu" of tools/calicos_mcp.py
    boxrun.py - logic TREE MODULE                   unit tests of a job's tree (no virtual machine, no fleet)

A test is Python with all the rights of its user; here those are a copy of the tree, the image and /dev/kvm."""
import os
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import box  # noqa: E402

TOOLS = Path(__file__).resolve().parents[1]
COPY = ("tar -C /tree --exclude=./.git --exclude=./build --exclude=__pycache__ -cf - . | tar -C /work -xf - "
        "&& mkdir -p /work/build && cd /work && exec \"$@\"")


def test(image, tree, argv, scratch, kvm):
    work = Path(scratch) / "work"
    work.mkdir()
    ro = [(tree, "/tree")] + ([(image, "/image.raw")] if image != "-" else [])
    # The copy is made inside the box: the job may still be at work in its tree, and a link it puts there
    # can lead nowhere in here.
    inner = ["/bin/sh", "-c", COPY, "sh", "/usr/bin/python3", "-B", *argv]
    return subprocess.call(box.command(scratch, inner, ro=ro, rw=[(work, "/work")], kvm=kvm, cwd="/work"),
                           stdin=subprocess.DEVNULL)


def guest(image, folder, parent, scratch):
    folder = Path(folder).resolve()
    inner = [ "/usr/bin/python3", "-B", "/app/tools/apiworker/guestbox.py", image, folder, "1"]
    p = subprocess.Popen(box.command(scratch, inner, ro=[(TOOLS, "/app/tools"), (image, image)],
                                     rw=[(folder, folder)], kvm=True), stdin=subprocess.DEVNULL)

    def watch():
        while p.poll() is None:
            try:
                os.kill(int(parent), 0)
            except OSError:
                (folder / "stop").touch()
                return
            time.sleep(1)

    threading.Thread(target=watch, daemon=True).start()
    return p.wait()


def main(argv):
    image, mode, *rest = argv
    if image != "-":
        image = str(Path(image).resolve())
    with tempfile.TemporaryDirectory(prefix="apiworker-box-") as scratch:
        if mode == "guest":
            return guest(image, rest[0], rest[1], scratch)
        if mode == "test":
            return test(image, rest[0], [rest[1], "/image.raw", *rest[2:]], scratch, True)
        if mode == "logic":
            return test("-", rest[0], ["-m", "unittest", rest[1]], scratch, False)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
