#!/usr/bin/env python3
"""All unit tests (test_*.py) side by side, no virtual machine: python3 -B tools/tests/units.py [IMAGE] [test_NAME...]

"gate" and "fleet" run it as one test that takes no place: fleet.py starts it here. With an IMAGE, the tests that
look at a build get that one. The slow files are cut into parts that run at the same time. Exit 0: all passed.
"""
import concurrent.futures
import os
import re
import subprocess
import sys
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# Files whose tests mostly wait: in how many parts. Each test of them has folders of its own
PARTS = {"test_fleetq": 8, "test_fleet": 6, "test_vmslot": 2, "test_apiworker": 2, "test_calicos_mcp": 2}
AT_ONCE = 8
LIMIT = 600


def ids(suite):
    for x in suite:
        if isinstance(x, unittest.TestSuite):
            yield from ids(x)
        else:
            yield x.id()


def parts(names):
    """-> [what one "python3 -m unittest" gets]"""
    out = []
    for name in names:
        n = PARTS.get(name, 1)
        if n == 1:
            out.append([f"tools.tests.{name}"])
            continue
        all_ = list(ids(unittest.defaultTestLoader.loadTestsFromName(f"tools.tests.{name}")))
        out += [all_[i::n] for i in range(n) if all_[i::n]]
    return sorted(out, key=lambda p: not any(".test_fleet" in x for x in p))  # the longest first


def run(part, env):
    try:
        p = subprocess.run([sys.executable, "-B", "-m", "unittest", *part], cwd=ROOT, env=env, capture_output=True,
                           text=True, errors="replace", timeout=LIMIT, stdin=subprocess.DEVNULL)
        return part, p.returncode, p.stderr + p.stdout
    except subprocess.TimeoutExpired:
        return part, 124, f"not finished after {LIMIT} s"


def main(argv):
    image = next((a for a in argv if a.endswith(".raw")), None)
    names = [a for a in argv if not a.endswith(".raw")] or sorted(f.stem for f in (ROOT / "tools/tests").glob("test_*.py"))
    # Who runs this has settings for its own machines. The tests make their own
    env = {k: v for k, v in os.environ.items() if not k.startswith(("VM_", "VMSLOT_", "FLEET_"))}
    if image:
        env["CALICOS_IMAGE"] = str(Path(image).resolve())
    sys.path.insert(0, str(ROOT))
    start = time.time()
    count, failed = 0, 0
    with concurrent.futures.ThreadPoolExecutor(AT_ONCE) as pool:
        for part, code, text in pool.map(lambda p: run(p, env), parts(names)):
            ran = re.search(r"^Ran (\d+) tests?", text, re.M)
            count += int(ran.group(1)) if ran else 0
            if code:
                failed += 1
                named = re.findall(r"^(?:FAIL|ERROR): (\w+) \((?:tools\.tests\.)?([\w.]+)\)", text, re.M)
                for test, where in named:
                    print(f"  FAIL {where}" if where.endswith(test) else f"  FAIL {where}.{test}")
                if not named:
                    print(f"  FAIL {part[0]}: exit {code}")
                print(text[-3000:], flush=True)
    print(f"units: {count} tests in {time.time() - start:.0f} s, " + (f"{failed} parts FAILED" if failed else "all passed"))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
