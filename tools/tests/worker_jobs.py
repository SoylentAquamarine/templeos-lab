#!/usr/bin/env python3
"""Jobs for the test worker (tools/worker.py): python3 -B tools/tests/worker_jobs.py codegen|random [--for NAME]

codegen  the compiler tests of tools/tests/codegen (bits.py, assign.py, constants.py): one job for each file
random   until ended: whenever a computer has nothing to do, a random program with a new seed. By turns
           sums   a program whose results are known here, compiled and run with full rights
           lines  broken lines for the command line in ring 3 (shell_fuzz.py): the system must go on
           soak   100 seconds of files and memory on all processors, each compared (soak.HC). This one keeps a computer busy
         One that passed is deleted after an hour (random.txt counts them). One that failed stays, with its source.
--seed N --show sums|lines   only print the one with this seed
--compiler FILE  not with the installed compiler, but with this one (a System/Compiler/Compiler.BIN.Z): for a computer
         whose system is older. It is loaded for the job only
Without --for, each computer that is known gets its own.
"""
import argparse
import random
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools import worker  # noqa: E402
from tools.calicos_compress import expand  # noqa: E402

COMPILER = []


def add(run, files, **more):
    """A job of a main program and other files, with the compiler that was asked for"""
    if not COMPILER:
        return worker.add([("Run.HC", run.encode("latin-1"))] + files, **more)
    return worker.add([("Run.HC", b'#include "NewCc"\nCcRun("Main.HC");\n'), ("NewCc.HC", (ROOT / "tools/tests/codegen/NewCc.HC").read_bytes()),
                       ("Cc.BIN", COMPILER[0]), ("Main.HC", run.encode("latin-1"))] + files, **more)

# The tests leave their report in a file, for lang.sh
RUN = '''#exe {Option(OPTf_WARN_UNUSED_VAR,OFF);};
if (FileFind("C:/Temp/Test.TXT")) Del("C:/Temp/Test.TXT");
#include "%s"
U8 *wj_txt=FileRead("C:/Temp/Test.TXT");
if (wj_txt) "%%s",wj_txt;
if (!wj_txt || !StrMatch("PASS",wj_txt)) "FAILED: no PASS\\n";
'''


def codegen(computers):
    with tempfile.TemporaryDirectory() as d:
        for maker in ("bits", "assign", "constants"):
            subprocess.run([sys.executable, "-B", ROOT / f"tools/tests/codegen/{maker}.py", d], check=True, stdout=subprocess.DEVNULL)
        files = sorted(Path(d).glob("*.HC"))
        for name in computers:
            first = last = None
            for f in files:
                last = add(RUN % f.stem, [(f.name, f.read_bytes())], limit=120, harmless=True, target=name, title=f"codegen {f.stem}")
                first = first or last
            print(f"{name}: jobs {first} to {last}")


INTS = {"U8": 8, "I8": -8, "U16": 16, "I16": -16, "U32": 32, "I32": -32, "U64": 64, "I64": -64}


def fit(t, v):
    """v as a variable of type t holds it"""
    n = abs(INTS[t])
    v %= 2**n
    return v - 2**n if INTS[t] < 0 and v >= 2**(n - 1) else v


def half(a, b):
    """Division as the processor does it: towards zero"""
    q = abs(a) // abs(b)
    return (q if (a < 0) == (b < 0) else -q), (abs(a) % abs(b)) * (-1 if a < 0 else 1)


class Sums:
    """Functions with variables of all types. Only what has one meaning is used: parts of a sum whose sign makes a
    difference (/ % >> < and so on) are variables of 64 bits, both with a sign or both without. Small ones are in memory:
    in a register they may hold more than their type (the compiler warns, and bits.py leaves them out too)."""
    def __init__(self, seed):
        self.r, self.seed = random.Random(f"sums {seed}"), seed

    def number(self):
        r = self.r
        return r.choice((0, 1, -1, r.randrange(-9, 300), 1 << r.randrange(63), (1 << r.randrange(63)) - 1, -(1 << r.randrange(63)),
                         r.getrandbits(64) - 2**63, r.getrandbits(32)))

    def term(self, depth):
        """Text and value of something where only the lowest 64 bits matter"""
        r = self.r
        k = r.randrange(12)
        if depth <= 0 or k < 2:
            if r.random() < .3:
                v = self.number()
                return f"0x{v % 2**64:X}", v
            n = r.choice(list(self.v))
            return n, self.v[n]
        a, x = self.term(depth - 1)
        if k == 2:
            return f"(~{a})", ~x
        if k == 3:
            return f"(-({a}))", -x
        if k == 4:
            n = r.randrange(64)
            return f"({a}<<{n})", x << n
        b, y = self.term(depth - 1)
        op, v = r.choice((("+", x + y), ("-", x - y), ("*", x * y), ("&", x & y), ("|", x | y), ("^", x ^ y)))
        return f"({a}{op}{b})", v

    def line(self):
        r = self.r
        to = r.choice(list(self.v))
        t = self.t[to]
        k = r.randrange(10)
        if k < 5:
            text, v = self.term(r.randrange(1, 5))
            self.v[to] = fit(t, v)
            return f"{to}={text};"
        if k < 7:
            text, v = self.term(r.randrange(1, 3))
            op = r.choice("+-*&|^")
            self.v[to] = fit(t, {"+": self.v[to] + v, "-": self.v[to] - v, "*": self.v[to] * v, "&": self.v[to] & v,
                                 "|": self.v[to] | v, "^": self.v[to] ^ v}[op])
            return f"{to}{op}={text};"
        pair = r.choice((("sa", "sb"), ("ua", "ub")))
        x, y = (self.v[n] for n in pair)
        if k == 7:
            n = r.randrange(64)
            self.v[to] = fit(t, x >> n)
            return f"{to}={pair[0]}>>{n};"
        if k == 8:
            if not y or x == -2**63:
                return f"{to}={to};"
            q, m = half(x, y)
            way = r.randrange(2)
            self.v[to] = fit(t, (q, m)[way])
            return f"{to}={pair[0]}{'/%'[way]}{pair[1]};"
        op, yes = r.choice((("<", x < y), (">", x > y), ("<=", x <= y), (">=", x >= y), ("==", x == y), ("!=", x != y)))
        text, v = self.term(2)
        if yes:
            self.v[to] = fit(t, v)
        return f"if ({pair[0]}{op}{pair[1]}) {to}={text};"

    def text(self, functions=250, lines=25):
        r, out, calls = self.r, [], []
        for f in range(functions):
            names = {"sa": "I64", "sb": "I64", "ua": "U64", "ub": "U64"}
            names.update({f"v{i}": r.choice(list(INTS)) for i in range(r.randrange(2, 9))})
            self.t, self.v, body = names, {}, []
            for n, t in names.items():
                self.v[n] = fit(t, self.number())
                place = r.choice(("", "", "noreg ", "reg ")) if INTS[t] in (64, -64) else "noreg "
                body.append(f"{t} {place}{n}=0x{self.v[n] % 2**64:X};")
            body += [self.line() for _ in range(r.randrange(5, lines))]
            body += [f'if ({n}!=0x{v % 2**64:X}) "FAIL F{f} {n}: %X, not {v % 2**64:X}\\n",{n};' for n, v in self.v.items()]
            out.append(f"U0 F{f}()\n{{\n" + "".join(f"  {x}\n" for x in body) + "}\n")
            calls.append(f"F{f};\n")
        return f"//worker_jobs.py --show sums --seed {self.seed}\n" + "".join(out + calls) + '"end of %d functions\\n",' + f"{functions};\n"


def sums(seed):
    return "Sums.HC", "ring0", Sums(seed).text()


def lines(seed):
    from tools.tests.shell_fuzz import made
    return "Lines.TXT", "ring3", "\n".join(x for x in made(random.Random(seed), 60) if "Man" not in x and "CopyTree" not in x) + "\n"
    # Man() shows a page until somebody closes it. CopyTree() asks if the job's window is in front (2 January 2027, on
    # the MacBook): it may come back when questions of test jobs are answered with No by themselves


SOAK = 100          # seconds: an update or another job waits no longer than that


def soak(seed, seconds=SOAK):
    return "Soak.HC", "ring0", (ROOT / "tools/tests/soak.HC").read_text() + f"Soak({seed},{seconds});\n"


RANDOM = {"sums": sums, "lines": lines, "soak": soak}


def tidy():
    """Random jobs that passed an hour ago are only counted"""
    count = worker.HOME / "random.txt"
    n = int(count.read_text()) if count.exists() else 0
    for _, folder, job in worker.all_jobs():
        if job["title"].startswith("random ") and job.get("how", "").startswith("ok") and time.time() > job["ended"] + 3600:
            shutil.rmtree(folder, ignore_errors=True)       # somebody else may be at it too
            n += 1
    worker.write(count, str(n))


def feed(computers):
    mark = worker.HOME / "last-seed"
    seed = int(mark.read_text()) if mark.exists() else int(time.time())
    while True:
        # also old ones: a computer may be away for hours
        waiting = [j for _, _, j in worker.all_jobs() if j["state"] == "waiting"]
        for name in computers:
            for what in RANDOM:
                if sum(j["for"] in (None, name) for j in waiting) < 4:
                    seed += 1
                    worker.write(mark, str(seed))
                    file, kind, text = RANDOM[what](seed)
                    more = {"limit": SOAK + 60 if what == "soak" else 60, "harmless": True, "target": name, "title": f"random {what} {seed}"}
                    if kind == "ring0":
                        add(text, [], **more)
                    else:
                        worker.add([(file, text.encode("latin-1"))], kind=kind, **more)
        tidy()
        time.sleep(5)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("what", choices=["codegen", "random"], nargs="?")
    p.add_argument("--for", dest="target", action="append", choices=list(worker.computers()))
    p.add_argument("--seed", type=int)
    p.add_argument("--compiler", type=Path)
    p.add_argument("--show", choices=list(RANDOM))
    a = p.parse_args()
    if a.compiler:
        data = a.compiler.read_bytes()
        COMPILER.append(expand(data) if a.compiler.suffix == ".Z" else data)
    if a.show:
        sys.stdout.buffer.write(RANDOM[a.show](a.seed)[2].encode("latin-1"))
    elif a.what:
        {"codegen": codegen, "random": feed}[a.what](a.target or list(worker.computers()))
    else:
        p.error("codegen or random?")


if __name__ == "__main__":
    main()
