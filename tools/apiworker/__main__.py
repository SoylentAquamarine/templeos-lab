"""The API worker (docs/API-WORKER.md, part 2): jobs for Claude through the API, paid with the plan's credits.

    python3 -B tools/apiworker key        put in the API key (it is not shown)
    python3 -B tools/apiworker test       one tiny question; says what it cost
    python3 -B tools/apiworker start      the service begins with the jobs that wait
    python3 -B tools/apiworker stop       ends it at once
    python3 -B tools/apiworker status     what it does and what is left of the month

Also: setup (install the Agent SDK), jobs, add FILE, log, report [ID], used ID yes|no, resume, run [--once]."""
import argparse
import getpass
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.apiworker import box, config, runner  # noqa: E402
from tools.apiworker.config import APP, MODELS, Refused  # noqa: E402
from tools.apiworker.ledger import Ledger  # noqa: E402
from tools.apiworker.proxy import Gate  # noqa: E402

UNIT = "calicos-apiworker"


def active():
    return subprocess.run(["systemctl", "--user", "is-active", "--quiet", UNIT]).returncode == 0


def ready(conf):
    """Everything a start needs, tried without any money."""
    config.read_key()
    if not (Path(conf["venv"]) / "bin/python").exists():
        raise Refused("the Agent SDK is not installed: python3 -B tools/apiworker setup")
    with tempfile.TemporaryDirectory() as folder:
        argv = box.command(folder, ["/venv/bin/python", "-c", "import claude_agent_sdk"],
                           ro=[(conf["venv"], "/venv")])
        if subprocess.run(argv, capture_output=True).returncode:
            raise Refused("the Agent SDK doesn't start in the box (is bubblewrap allowed?)")


def cmd_setup(args, conf):
    venv = Path(conf["venv"])
    subprocess.run([sys.executable, "-m", "venv", str(venv)], check=True)
    subprocess.run([str(venv / "bin/pip"), "install", "--quiet", f"claude-agent-sdk=={config.SDK_VERSION}"], check=True)
    print(f"claude-agent-sdk {config.SDK_VERSION} is in {venv}. Nothing else was changed.")


def cmd_key(args, conf):
    if not sys.stdin.isatty():
        raise Refused("start this in a terminal: the key is only taken from the keyboard")
    config.save_key(getpass.getpass("API key (it is not shown): ").strip())
    print(f"Saved in {config.key_path()}, readable only by you. Next: python3 -B tools/apiworker test")


def cmd_test(args, conf, upstream=None):
    ready(conf)
    runner.stop_file().unlink(missing_ok=True)      # of an earlier "stop"
    ledger = Ledger()
    run = ledger.begin("test", MODELS["haiku"])
    gate = Gate(conf, ledger, run, 0.05, config.read_key(), upstream)
    job = {"title": "test", "prompt": "Say the word: ready"}
    folder = Path(tempfile.mkdtemp(prefix="apiworker-test-"))
    state, words, error = "failed", "", ""
    try:
        (folder / "tree").mkdir()
        result, words, error, _ = runner.talk(conf, gate, job, folder, folder / "tree", None, tiny=True)
        if result and not result["is_error"] and result["subtype"] == "success" and not gate.halt:
            state = "done"
    except runner.Stopped:
        error = "stopped by hand"
    finally:
        shutil.rmtree(folder, ignore_errors=True)
        cost = ledger.job_spent(run)
        # "test" is not "done" or "failed" in the log: it counts for money, not as a job.
        ledger.end(run, "test", f"test: {state}, ${cost:.4f}")
    print(f"answer: {runner.one_line(words)}" if state == "done" else
          f"why: {runner.one_line(gate.halt or error or words or 'no answer', 300)}")
    print(f"cost: ${cost:.6f}")
    print("The key works." if state == "done" else "The test did NOT succeed.")
    return 0 if state == "done" else 1


def cmd_start(args, conf):
    ready(conf)
    if runner.halt_file().exists():
        raise Refused(f"it stopped because: {runner.halt_file().read_text().strip()} (after a look: resume)")
    if active():
        raise Refused("it runs already")
    subprocess.run(["systemd-run", "--user", "--unit", UNIT, "--collect", "--quiet", "-p", "TimeoutStopSec=20",
                    # the worker ends its own; what is left after that is killed. The limits hold for all of it
                    "-p", "KillMode=mixed", "-p", "MemoryMax=8G", "-p", "TasksMax=4000",
                    "-p", f"StandardOutput=append:{config.state_dir()}/service.log",
                    "-p", f"StandardError=append:{config.state_dir()}/service.log",
                    sys.executable, "-B", str(APP / "tools/apiworker"), "run"], check=True)
    print("Started. Stop: python3 -B tools/apiworker stop. Look: python3 -B tools/apiworker status")


def cmd_stop(args, conf):
    config.state_dir().mkdir(mode=0o700, parents=True, exist_ok=True)
    runner.stop_file().write_text("stop\n")         # also ends a "run" in a terminal
    if active():
        subprocess.run(["systemctl", "--user", "stop", UNIT], check=True)
    print("Stopped.")


def cmd_status(args, conf):
    ledger = Ledger()
    m = ledger.money(conf)
    running = ledger.all("SELECT job FROM runs WHERE state='running' ORDER BY id DESC LIMIT 1")
    print(f"service: {'running' if active() else 'not running'}"
          + (f", at job {running[0]['job']}" if running and active() else ""))
    if runner.halt_file().exists():
        print(f"stopped until looked at: {runner.halt_file().read_text().strip()} (resume)")
    print(f"month since {m['first']}: ${m['spent']:.4f} spent, ${m['month_left']:.2f} of ${conf['month_usd']:.0f} left, "
          f"{m['days']} days to go")
    print(f"today: ${m['today']:.4f} spent, ${max(m['day_left'], 0):.2f} left")
    waiting = [j for j in runner.queue(conf, ledger)]
    own = sum(":" not in j["id"] for j in waiting)
    print(f"waiting: {own} jobs, then {len(waiting) - own} of the standing list")
    for r in ledger.all("SELECT id,job,state,used FROM runs WHERE job!='test' ORDER BY id DESC LIMIT 5")[::-1]:
        print(f"  {r['id']:>4}  {r['state']:<8} {r['job']}" + (f"  used: {r['used']}" if r["used"] else ""))


def cmd_jobs(args, conf):
    for n, job in enumerate(runner.queue(conf, Ledger())):
        if n == args.count:
            break
        print(f"{job['id']}  [{job.get('model', 'haiku')}] {job['title']}")


def cmd_add(args, conf):
    path = Path(args.file)
    runner.read_job(path)
    if not path.name[0].isdigit():
        raise Refused("the name of a job's file begins with a digit: it gives the order")
    to = config.state_dir() / "queue" / path.name
    to.parent.mkdir(parents=True, exist_ok=True)
    if to.exists():
        raise Refused(f"there is a job {path.stem} already")
    shutil.copyfile(path, to)
    print(f"added {path.stem}")


def cmd_log(args, conf):
    rows = Ledger().all("SELECT r.id,r.day,r.job,r.model,r.state,r.used,COALESCE(SUM(c.cost),0) AS cost FROM runs r "
                        "LEFT JOIN calls c ON c.run=r.id GROUP BY r.id ORDER BY r.id DESC LIMIT ?", args.count)
    print("  id  date        cost      model              state    used  job")
    for r in rows[::-1]:
        print(f"{r['id']:>4}  {r['day']}  ${r['cost']:<8.4f} {r['model']:<18} {r['state']:<8} {r['used'] or '-':<5} {r['job']}")


def cmd_report(args, conf):
    rows = Ledger().all("SELECT report FROM runs WHERE report IS NOT NULL AND (id=? OR ? IS NULL) "
                        "ORDER BY id DESC LIMIT 1", args.id, args.id)
    print(rows[0]["report"] if rows else "no report")


def cmd_used(args, conf):
    ledger = Ledger()
    if not ledger.all("SELECT 1 FROM runs WHERE id=?", args.id):
        raise Refused("there is no such run")
    with ledger.lock:
        ledger.db.execute("UPDATE runs SET used=? WHERE id=?", (args.answer, args.id))


def cmd_resume(args, conf):
    ledger = Ledger()
    (config.state_dir() / "looked").write_text(str(ledger.one("SELECT COALESCE(MAX(id),0) FROM runs")))
    runner.halt_file().unlink(missing_ok=True)
    print("May run again. Start it with: python3 -B tools/apiworker start")


def main(argv=None):
    p = argparse.ArgumentParser(prog="apiworker", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="what", required=True)
    for name in ("setup", "key", "test", "start", "stop", "status", "resume"):
        sub.add_parser(name).set_defaults(do=globals()[f"cmd_{name}"])
    g = sub.add_parser("jobs")
    g.add_argument("count", nargs="?", type=int, default=30)
    g.set_defaults(do=cmd_jobs)
    g = sub.add_parser("add")
    g.add_argument("file")
    g.set_defaults(do=cmd_add)
    g = sub.add_parser("log")
    g.add_argument("count", nargs="?", type=int, default=30)
    g.set_defaults(do=cmd_log)
    g = sub.add_parser("report")
    g.add_argument("id", nargs="?", type=int)
    g.set_defaults(do=cmd_report)
    g = sub.add_parser("used")
    g.add_argument("id", type=int)
    g.add_argument("answer", choices=["yes", "no"])
    g.set_defaults(do=cmd_used)
    g = sub.add_parser("run")
    g.add_argument("--once", action="store_true")
    g.set_defaults(do=lambda a, conf: runner.serve(a.once))
    args = p.parse_args(argv)
    try:
        return args.do(args, config.load()) or 0
    except Refused as e:
        print(f"apiworker: {e}", file=sys.stderr)
        return 3
    except (KeyboardInterrupt, EOFError):
        return 130


if __name__ == "__main__":
    sys.exit(main())
