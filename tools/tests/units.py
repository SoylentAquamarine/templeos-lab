#!/usr/bin/env python3
"""All unit tests (test_*.py) side by side, no virtual machine: python3 -B tools/tests/units.py [IMAGE] [test_NAME...]

"gate" and "fleet" run it as one test that takes no place: fleet.py starts it here. With an IMAGE, the tests that
look at a build get that one. The slow files are cut into parts that run at the same time. VM_LIMIT=seconds is a
limit for all of it. Exit 0: every test of every file in units.list ran and passed. A test that was skipped makes it
fail, unless ALLOWED below says why that is right.
"""
import concurrent.futures
import json
import os
import re
import subprocess
import sys
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LIST = ROOT / "tools/tests/units.list"       # every test_*.py: one that is gone or new is noticed
# Files whose tests mostly wait: in how many parts. Each test of them has folders of its own
PARTS = {"test_fleetq": 8, "test_fleet": 6, "test_vmslot": 2, "test_apiworker": 2, "test_calicos_mcp": 2}
AT_ONCE = 8
LIMIT = 600


def no_git(image):
    return not (ROOT / ".git").exists()


def no_image(image):
    return not image


def always(image):
    return True


# Skips that are right: (test, its reason, when). Anything else that is skipped fails the step
ALLOWED = [
    # A queued job of fleet tests a copy without git (git archive). The same commit ran them in its worktree or not
    ("test_apiworker.ToolFilter.test_what_is_started_by_name_can_be_started", "needs the git tree", no_git),
    ("test_apiworker.Jobs.test_the_jobs_that_come_with_it", "needs the git tree", no_git),
    ("test_release.Planted.test_each_kind", "needs the git tree", no_git),
    # By hand without an image. gate and fleet always name one
    ("test_release.Planted.", "RELEASE_IMAGE names no image", no_image),
    ("test_prompt_lang.", "no built image", no_image),
    ("test_codegen.", "no built image", no_image),
    # A second opinion from another maker's program, which not every computer has
    ("test_udf.", "install 7zip", always),
    ("test_udf.", "mkudffs not installed", always),
    ("test_udf.", "genisoimage not installed", always),
]


def ids(suite):
    for x in suite:
        if isinstance(x, unittest.TestSuite):
            yield from ids(x)
        else:
            yield x.id()


def one_part(names):
    """In a process of its own: run these tests and say at the end what became of them."""
    sys.argv = ["units"]
    suite = unittest.defaultTestLoader.loadTestsFromNames(names)
    r = unittest.TextTestRunner().run(suite)
    sys.stderr.flush()
    print("\nUNITS " + json.dumps({"ran": r.testsRun, "skipped": [[t.id(), why] for t, why in r.skipped]}), flush=True)
    return 0 if r.wasSuccessful() else 1


def descendants(pid):
    out = []
    for f in Path("/proc").glob("[0-9]*/stat"):
        try:
            if int(f.read_text().rsplit(") ", 1)[1].split()[1]) == pid:
                out += [*descendants(int(f.parent.name)), int(f.parent.name)]
        except (OSError, ValueError, IndexError):
            continue
    return out


def run(part, env, end):
    left = min(LIMIT, end - time.time())
    if left <= 0:
        return part, 124, "not started: the time was up"
    p = subprocess.Popen([sys.executable, "-B", __file__, "--part", *part], cwd=ROOT, env=env, text=True,
                         errors="replace", stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    try:
        text = p.communicate(timeout=left)[0]
        return part, p.returncode, text
    except subprocess.TimeoutExpired:
        for pid in [*descendants(p.pid), p.pid]:
            try:
                os.kill(pid, 9)
            except OSError:
                pass
        p.communicate()
        return part, 124, f"not finished after {left:.0f} s"


def finished(part, code, text, image):
    """-> (tests that ran, [what is wrong], [skips that are right])"""
    said = re.search(r"^UNITS (\{.*\})$", text, re.M)
    if not said:
        return 0, [f"{part[0]}: exit {code}, and it never said that its tests had ended"], []
    said = json.loads(said[1])
    wrong, right = [], []
    for test, where in re.findall(r"^(?:FAIL|ERROR): (\w+) \((?:tools\.tests\.)?([\w.]+)\)", text, re.M):
        wrong.append(where if where.endswith(test) else f"{where}.{test}")
    for test, why in said["skipped"]:
        name = test.removeprefix("tools.tests.")
        ok = any(name.startswith(t) and why == reason and when(image) for t, reason, when in ALLOWED)
        (right if ok else wrong).append(f"{name} skipped: {why}")
    if said["ran"] != len(part):
        wrong.append(f"{part[0]}: {said['ran']} of {len(part)} tests ran")
    if code and not wrong:
        wrong.append(f"{part[0]}: exit {code}")
    return said["ran"], wrong, right


def main(argv):
    start = time.time()
    named = [a for a in argv if a.startswith("test_")]
    images = [a for a in argv if a not in named]
    wrong = []
    # Who runs this has settings for its own machines. The tests make their own
    limit = os.environ.get("VM_LIMIT")
    for k in [k for k in os.environ if k.startswith(("VM_", "VMSLOT_", "FLEET_"))]:
        del os.environ[k]
    image = None
    if images:
        image = Path(images[0]).resolve()
        if len(images) > 1 or not image.is_file():
            print(f"  FAIL no such image: {' '.join(images)}")
            return 1
        os.environ["CALICOS_IMAGE"] = os.environ["RELEASE_IMAGE"] = str(image)
    names = named
    if not names:
        names = LIST.read_text().split() if LIST.is_file() else []
        found = {f.stem for f in (ROOT / "tools/tests").glob("test_*.py")}
        wrong += [f"{n}: in units.list, but there is no such file" for n in names if n not in found]
        wrong += [f"{n}: not in units.list" for n in sorted(found - set(names))]
        names = [n for n in names if n in found]
        if not names:
            wrong.append("units.list and tools/tests give no test file")
    sys.path.insert(0, str(ROOT))
    parts = []
    for name in names:
        all_ = list(ids(unittest.defaultTestLoader.loadTestsFromName(f"tools.tests.{name}")))
        broken = [x for x in all_ if x.startswith("unittest.loader.")]
        if broken or not all_:
            wrong.append(f"{name}: " + ("it can't be loaded" if broken else "no test in it"))
            continue
        n = PARTS.get(name, 1)
        parts += [all_[i::n] for i in range(n) if all_[i::n]]
    parts.sort(key=lambda p: not any(x in p[0] for x in ("test_release", "test_fleet")))  # the longest first
    end = start + float(limit) if limit else float("inf")
    count, skipped = 0, []
    with concurrent.futures.ThreadPoolExecutor(AT_ONCE) as pool:
        for part, code, text in pool.map(lambda p: run(p, dict(os.environ), end), parts):
            ran, bad, right = finished(part, code, text, image)
            count += ran
            skipped += right
            if bad:
                wrong += bad
                print(text[-3000:], flush=True)
    for line in skipped:
        print(f"  left out: {line}")
    for line in wrong:
        print(f"  FAIL {line}")
    print(f"units: {count} tests in {time.time() - start:.0f} s, {len(skipped)} skipped as listed, "
          + (f"{len(wrong)} FAILED" if wrong else "all passed"))
    return 1 if wrong else 0


if __name__ == "__main__":
    if sys.argv[1:2] == ["--part"]:
        sys.path.insert(0, str(ROOT))
        sys.exit(one_part(sys.argv[2:]))
    sys.exit(main(sys.argv[1:]))
