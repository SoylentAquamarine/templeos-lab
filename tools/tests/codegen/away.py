#!/usr/bin/env python3
"""Language tests (lang.sh) on any computer, through fleet (AGENTS.md).

    fleet run WORKTREE IMAGE tools/tests/codegen/away.py [--show] TEST.HC...

fleet starts it as "away.py IMAGE [--show] TEST.HC...". The tests run with IMAGE's own compiler, one after another, each in
a VM of its own. TEST.HC is a path from the top of the worktree; made tests go into tools/tests/codegen/sent/, which
git ignores. With --show the exit code is 0 also when a test fails: for asking an older compiler.
"""
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOP = HERE.parents[2]


def main():
    args = sys.argv[1:]
    show = "--show" in args
    args = [a for a in args if a != "--show"]
    if len(args) < 2:
        sys.exit(__doc__)
    image, tests = os.path.abspath(args[0]), args[1:]
    work = TOP / "build" / f"cg-{os.getpid()}"
    work.mkdir(parents=True)
    base, compiler = work / "base.raw", work / "C.BIN.Z"
    env = dict(os.environ, SQ_WORK=str(work), SQ_FREE=os.environ.get("SQ_FREE", "2"), MTOOLS_SKIP_CHECK="1")
    try:
        subprocess.run(["bash", HERE.parent / "sqlite" / "vm.sh", "base", image, base], check=True, env=env)
        subprocess.run(["mcopy", "-o", "-i", f"{base}@@{63 * 512}", "::/System/Compiler/Compiler.BIN.Z", compiler],
                       check=True, env=env)
        code = subprocess.run(["bash", HERE / "lang.sh", base, compiler, *tests], cwd=TOP, env=env).returncode
        for test in tests:		# a compile error or an exception is only in the terminal's text
            name = Path(test).stem
            job = work / "lang" / f"{name}.job"
            if not (work / "lang" / f"{name}.TXT").exists() and job.exists():
                print(f"{name}: no result, the terminal said:\n{job.read_text('latin-1')[-900:]}")
    finally:
        for p in work.glob("*.raw"):
            p.unlink()
    return 0 if show else code


if __name__ == "__main__":
    sys.exit(main())
