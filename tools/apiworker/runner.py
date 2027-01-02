"""The queue, one job from start to report, and the loop of the service."""
import fcntl
import json
import os
import re
import selectors
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from . import box, config, tree
from .config import APP, MODELS, Refused
from .gatetools import Tools
from .ledger import Ledger
from .proxy import Gate, Server

JOBS = APP / "tools/apiworker/jobs"
FIELDS = {"title", "prompt", "model", "write", "vm", "tests", "usd", "effort", "tests_may_fail"}
LOGIC = re.compile(r"tools\.tests\.test_[a-z0-9_]+")
VM = re.compile(r"[a-z0-9_]+")
FAILURES = 3
stop_asked = False


class Stopped(Exception):
    pass


def stop_file():
    return config.state_dir() / "STOP"


def halt_file():
    return config.state_dir() / "HALT"


def halt(reason):
    halt_file().write_text(reason + "\n")


def check_stop():
    if stop_asked or stop_file().exists():
        raise Stopped


# ---- the queue

def check_job(job):
    if not isinstance(job, dict) or set(job) - FIELDS - {"id"}:
        raise Refused(f"a job has only: {', '.join(sorted(FIELDS))}")
    if not all(isinstance(job.get(k), str) and job[k].strip() for k in ("title", "prompt")):
        raise Refused("a job needs a title and a prompt")
    if job.get("model", "haiku") not in MODELS:
        raise Refused(f"a job's model is one of {', '.join(MODELS)}")
    if not all(isinstance(t, str) and (LOGIC.fullmatch(t) or VM.fullmatch(t)) for t in job.get("tests", [])):
        raise Refused("a test is tools.tests.test_NAME (no virtual machine) or the name of one in tools/tests")
    usd = job.get("usd", 1)
    if not isinstance(usd, (int, float)) or not 0 < usd <= 100:
        raise Refused("usd is the most dollars for the job")
    if job.get("effort", "medium") not in ("low", "medium", "high"):
        raise Refused("effort is low, medium or high")
    return job


def read_job(path):
    try:
        job = check_job(json.loads(path.read_text()))
    except (OSError, ValueError) as e:
        raise Refused(f"{path.name}: {e}")
    return {**job, "id": path.stem}


def queue(conf, ledger):
    """What waits, in order: what was added by hand, the jobs that came with the program, then the standing list."""
    done = {r["job"] for r in ledger.all("SELECT job FROM runs WHERE state IN ('done','failed')")}
    for folder in (config.state_dir() / "queue", JOBS):
        for path in sorted(folder.glob("[0-9]*.json")):
            if path.stem not in done:
                yield read_job(path)
    standing = JOBS / "standing.json"
    if standing.exists():
        files = None
        for template in json.loads(standing.read_text()):
            files = files or list(tree.listing(conf["repo"], conf["base"]))
            for name in files:
                ident = f"{template['id']}:{name}"
                if re.fullmatch(template["files"], name) and ident not in done:
                    job = {k: v for k, v in template.items() if k not in ("id", "files")}
                    job["title"] = job["title"].replace("{file}", name)
                    job["prompt"] = job["prompt"].replace("{file}", name)
                    yield {**check_job(job), "id": ident}


# ---- one job

def image_of(conf):
    if conf["image"]:
        found = Path(conf["image"])
    else:
        builds = sorted(Path(conf["repo"], "build").glob("calicos-*.raw"), key=lambda f: f.stat().st_mtime)
        found = builds[-1] if builds else None
    return found.resolve() if found and found.is_file() else None


def follow(p, deadline, halted):
    """The lines of a box until it ends. Stop, the time limit and a halt end it at once."""
    with selectors.DefaultSelector() as sel:
        sel.register(p.stdout, selectors.EVENT_READ)
        rest = b""
        while True:
            check_stop()
            if time.monotonic() > deadline:
                raise TimeoutError
            if halted():
                return
            if not sel.select(0.2):
                continue
            data = os.read(p.stdout.fileno(), 65536)
            if not data:
                return
            *full, rest = (rest + data).split(b"\n")
            yield from full
            if len(rest) > 1 << 22:
                raise TimeoutError


def talk(conf, gate, job, folder, work, image, tiny=False):
    """The model at work in its box. -> (its result or None, its last words, an error text, timed out)"""
    gate_dir = folder / "gate"
    gate_dir.mkdir()
    venv = Path(conf["venv"])
    if not (venv / "bin/python").exists():
        raise Refused("the Agent SDK is not installed (command: setup)")
    # The path of a Unix socket may only be short.
    short = Path(tempfile.mkdtemp(prefix="apiworker-"))
    server = tools = p = None
    result, texts, error, timed_out = None, [], "", False
    try:
        server = Server(short / "api.sock", gate)
        if job.get("vm"):
            tools = Tools(conf, short / "tools.sock", folder, work, image)
        argv = box.command(gate_dir, ["/venv/bin/python", "-B", "/app/inbox.py"], cwd="/work",
                           ro=[(venv, "/venv"), (APP / "tools/apiworker", "/app"), (short, "/run/gate")],
                           rw=[(work, "/work")])
        with open(folder / "box.log", "wb") as errors:
            p = subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=errors,
                                 env={"PATH": "/usr/bin"}, start_new_session=True)
        order = {"prompt": job["prompt"], "model": MODELS[job.get("model", "haiku")], "write": job.get("write", False),
                 "vm": bool(job.get("vm")), "effort": job.get("effort", "medium"), "tiny": tiny, "git": not tiny,
                 "max_turns": conf["max_turns"], "max_out": 300 if tiny else 16000,
                 "small_model": MODELS["haiku"]}
        try:
            p.stdin.write(json.dumps(order).encode())
            p.stdin.close()
        except BrokenPipeError:
            pass
        try:
            for line in follow(p, time.monotonic() + conf["max_minutes"] * 60, lambda: gate.halt):
                try:
                    r = json.loads(line)
                    if r["t"] == "text":
                        texts = [r["text"]]
                    elif r["t"] == "result":
                        result = r
                    elif r["t"] == "error":
                        error = error or r["text"]
                except (ValueError, KeyError, TypeError):
                    pass
        except TimeoutError:
            timed_out = True
        check_stop()
    finally:
        if p:
            if p.poll() is None:
                p.kill()                    # the box ends with it, and everything in it
            p.wait()
            p.stdout.close()
        if server:
            server.close()
        if tools:
            tools.close()
        shutil.rmtree(short, ignore_errors=True)
    if not result and not error:
        tail = (folder / "box.log").read_bytes()[-300:].decode("utf-8", "replace").strip()
        error = f"the box ended without a result (code {p.returncode}) {tail}"
    words = (result or {}).get("text") or (texts[-1] if texts else "")
    return result, words, error, timed_out


def run_test(conf, name, work, image, log):
    """PASS, FAIL or why it didn't run. The test is the job's own code: it runs in a box without network."""
    runner = APP / "tools/apiworker/boxrun.py"
    if LOGIC.fullmatch(name):
        argv = [sys.executable, "-B", str(runner), "-", "logic", str(work), name]
    elif not image:
        return "not run (no image)"
    elif not (work / f"tools/tests/{name}.py").is_file():
        return "not run (no such test)"
    else:
        argv = [conf["fleet"], "run", "--here", "--prio", "side", "--mem", "2500", str(APP), str(image),
                "tools/apiworker/boxrun.py", "test", str(work), f"tools/tests/{name}.py"]
    env = dict(os.environ, VM_WHO="apiworker", VM_LIMIT="900")
    with open(log, "ab") as out:
        p = subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=out, stderr=out, env=env, start_new_session=True)
        try:
            until = time.monotonic() + 3600
            while p.poll() is None:
                check_stop()
                if time.monotonic() > until:
                    return "not done after an hour"
                time.sleep(0.2)
        finally:
            if p.poll() is None:
                try:
                    os.killpg(p.pid, signal.SIGTERM)
                    p.wait(10)
                except (OSError, subprocess.TimeoutExpired):
                    os.killpg(p.pid, signal.SIGKILL)
                    p.wait()
    check_stop()
    return "PASS" if p.returncode == 0 else f"FAIL (exit {p.returncode})"


def one_line(text, most=160):
    return "".join(c if c.isprintable() else " " for c in text).strip()[:most]


def report_of(job, state, why, branch, found, left, tests, words, cost, model, folder):
    lines = [f"{job['id']}: {one_line(job['title'], 90)}: {state.upper()}"]
    if why:
        lines.append("why: " + one_line(why))
    if found:
        lines.append(one_line(f"branch {branch}: {len(found)} file(s): {', '.join(sorted(found))}"))
    else:
        lines.append("no change")
    if left:
        lines.append(one_line(f"left out: {', '.join(left)}"))
    if tests:
        lines.append(one_line("tests: " + ", ".join(f"{n} {r}" for n, r in tests), 200))
    said = [one_line(s) for s in words.split("\n") if s.strip()][-4:]
    lines += ["it says: " + s for s in said[:max(0, 9 - len(lines))]]
    lines.append(one_line(f"cost ${cost:.4f}, {model}, details in {folder}", 200))
    return "\n".join(lines[:10])


def do_job(conf, ledger, job, key, upstream=None):
    """-> (state, report). state: done, failed, stopped, offline, halted or waiting (for money)."""
    model = MODELS[job.get("model", "haiku")]
    usd = min(job.get("usd", conf["job_usd"]), conf["job_usd"])
    money = ledger.money(conf)
    need = max(min(usd, 0.8 * money["day_limit"]), 0.01)
    if min(money["day_left"], money["month_left"]) < need:
        return "waiting", "today's money is used up"
    image = image_of(conf)
    if job.get("vm") and not image:
        return "waiting", "no image for a virtual machine"
    run = ledger.begin(job["id"], model)
    slug = re.sub(r"[^A-Za-z0-9]+", "-", job["id"]).strip("-")[:60]
    folder = config.state_dir() / "jobs" / f"{run:04d}-{slug}"
    work = folder / "tree"
    work.mkdir(parents=True)
    gate = Gate(conf, ledger, run, usd, key, upstream)
    branch = f"claude/api-job-{run:04d}-{slug}"
    found, left, tests, words, why, state = {}, [], [], "", "", "failed"
    try:
        base = tree.git(conf["repo"], "rev-parse", "--verify", conf["base"] + "^{commit}").decode().strip()
        tree.export(conf["repo"], base, work)
        result, words, error, timed_out = talk(conf, gate, job, folder, work, image)
        good = result and result["subtype"] == "success" and not result["is_error"] and result["stop"] != "refusal"
        if gate.halt:
            state, why = "halted", gate.halt
        elif gate.limit in ("day", "month"):
            state, why = "waiting", f"the money limit of the {gate.limit} was reached in the middle"
        elif gate.limit == "job":
            why = f"the ${usd:.2f} of this job were not enough"
        elif timed_out:
            why = f"not done after {conf['max_minutes']} minutes"
        elif gate.offline and not good:
            state, why = "offline", "the API can't be reached"
        elif not good:
            why = error or "; ".join((result or {}).get("errors", [])) or (result or {}).get("subtype", "no result")
            if result and result["stop"] == "refusal":
                why = "the model declined the job"
        else:
            state = "done"
        if state in ("done", "failed"):
            found, left = tree.changes(work, tree.listing(conf["repo"], base), key)
            if not job.get("write"):
                left += [f"{p} (a job that only reads)" for p in sorted(found)]
                found = {}
        if state == "done":
            for name in job.get("tests", []):
                tests.append((name, run_test(conf, name, work, image, folder / "tests.log")))
            if not job.get("tests_may_fail") and any(r != "PASS" for _, r in tests):
                state, why = "failed", "its tests did not pass"
        if found:
            message = (f"API worker: {job['title']}\n\nJob {job['id']}, {state}. Not reviewed.\n\n"
                       "Co-Authored-By: Claude <noreply@anthropic.com>\n")
            tree.commit(conf["repo"], base, branch, found, message, folder)
    except Stopped:
        state, why = "stopped", "stopped by hand"
    except (Refused, OSError, subprocess.CalledProcessError) as e:
        why = str(e)
    finally:
        cost = ledger.job_spent(run)
        report = report_of(job, state, why, branch, found, left, tests, words, cost, model, folder)
        report = report.replace(key, "[key]")
        ledger.end(run, state, report)
        (folder / "report.txt").write_text(report + "\n")
        (folder / "answer.txt").write_text(words.replace(key, "[key]"))
        shutil.rmtree(work, ignore_errors=True)
        shutil.rmtree(folder / "gate", ignore_errors=True)
        shutil.rmtree(folder / "mcp", ignore_errors=True)
    return state, report


def too_many_failures(ledger):
    try:
        looked = int((config.state_dir() / "looked").read_text())
    except (OSError, ValueError):
        looked = 0
    last = ledger.all("SELECT state FROM runs WHERE id>? AND state IN ('done','failed') ORDER BY id DESC LIMIT ?",
                      looked, FAILURES)
    return len(last) == FAILURES and all(r["state"] == "failed" for r in last)


def nap(seconds):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        check_stop()
        time.sleep(0.2)


def serve(once=False, upstream=None):
    """The service: one job after the other until it is stopped or something stops it."""
    global stop_asked
    stop_asked = False

    def ask(*_):
        global stop_asked
        stop_asked = True

    old = {s: signal.signal(s, ask) for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}
    state_dir = config.state_dir()
    state_dir.mkdir(mode=0o700, parents=True, exist_ok=True)
    stop_file().unlink(missing_ok=True)
    only = open(state_dir / "lock", "w")
    said = ""
    try:
        try:
            fcntl.flock(only, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            raise Refused("a worker runs already")
        while True:
            check_stop()
            if halt_file().exists():
                print("stopped until looked at: " + halt_file().read_text().strip(), flush=True)
                return 3
            conf, ledger, key = config.load(), Ledger(), config.read_key()
            if too_many_failures(ledger):
                halt(f"{FAILURES} jobs failed in a row")
                continue
            job = next((j for j in queue(conf, ledger) if not j.get("vm") or image_of(conf)), None)
            if job is None:
                if once:
                    return 0
                nap(600)
                continue
            state, report = do_job(conf, ledger, job, key, upstream)
            if report != said:
                print(report, flush=True)
            said = report
            if state == "halted":
                halt(report.split("\n")[1].removeprefix("why: "))
            if once:
                return 0 if state == "done" else 1
            if state in ("waiting", "offline"):
                nap(300)
    except Stopped:
        print("stopped", flush=True)
        return 130
    finally:
        only.close()
        for s, handler in old.items():
            signal.signal(s, handler)
