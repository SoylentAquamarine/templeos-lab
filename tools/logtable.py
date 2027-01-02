#!/usr/bin/env python3
"""The log lines of all our computers in one SQLite table on this computer (docs/SEARCH-INDEX.md, step 1).

A tool for development, not a part of CalicOS. The logs on the computers stay the truth: the database can be
deleted at any time and is made again from what is still there.

    logtable.py fetch [hp] [macbook] [tests]   read what is new (all of them without a name)
    logtable.py errors [--computer C] [--since 7d]    errors for each computer and part
    logtable.py new [C]                        the newest start: errors, warnings and notes
    logtable.py often "part of a message"      how often it came on each day
    logtable.py word C WORD                    every line of one computer with a word
    logtable.py ask "SELECT ..."               any SELECT (table "log"), read only
    logtable.py status                         what is in it and when it was read

The real computers are only read, through onbox, without waiting long. Nothing is written or restarted there.
Test machines: the Logs files left in the build folders of the checkouts."""
import argparse
import datetime
import os
import re
import socket
import sqlite3
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from tools import calicos_mcp as mcp  # noqa: E402

COMPUTERS = {"hp": "templeos", "macbook": "templemac"}          # the names onbox knows
FILES = re.compile(r"(System|Devices|Storage|Network|Security|Updates|Programs|Crashes)(\.\d)?\.log")
LINE = re.compile(r"(\d{4}-\d\d-\d\d|-{10}) (\d\d:\d\d:\d\d|-{8}) (\d{1,10}) (\d{1,10})\.(\d{3}) (\d{1,12}) "
                  r"(error|warning|note|detail|debug) ([a-z0-9]{1,16}) (\S{0,64}) (.*)")
SAME_BOOT = 12 * 3600           # seconds two readings of one start's clock may differ
PIECE, OVERLAP = 100000, 2000
TABLES = """
CREATE TABLE IF NOT EXISTS log(computer TEXT NOT NULL, start INTEGER NOT NULL, num INTEGER NOT NULL,
  life INTEGER NOT NULL, time TEXT, seconds REAL NOT NULL, level TEXT, part TEXT, task TEXT, text TEXT,
  PRIMARY KEY(computer, start, num, life));
CREATE INDEX IF NOT EXISTS by_level ON log(level, computer, part);
CREATE TABLE IF NOT EXISTS files(computer TEXT, first TEXT, done INTEGER, PRIMARY KEY(computer, first));
CREATE TABLE IF NOT EXISTS seen(computer TEXT, name TEXT, mark TEXT, PRIMARY KEY(computer, name));
CREATE TABLE IF NOT EXISTS sources(computer TEXT PRIMARY KEY, at TEXT, result TEXT, bad INTEGER NOT NULL DEFAULT 0);
"""


def database():
    return Path(os.environ.get("CALICOS_LOGS_DB") or Path.home() / ".local/share/calicos-logs/logs.db")


def open_db(path=None):
    """For writing. Readable by its owner only. One that is damaged is thrown away and made again."""
    path = Path(path or database())
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    for again in (False, True):
        os.close(os.open(path, os.O_RDWR | os.O_CREAT, 0o600))
        os.chmod(path, 0o600)
        db = sqlite3.connect(path, timeout=30)
        try:
            db.executescript(TABLES)
            if db.execute("PRAGMA quick_check").fetchone()[0] != "ok":
                raise sqlite3.DatabaseError("damaged")
            return db
        except sqlite3.OperationalError:
            raise                       # busy or no room: nothing wrong with what is in it
        except sqlite3.DatabaseError:
            db.close()
            if again:
                raise
            path.unlink()


# ---------------------------------------------------------------- reading lines

def parse(data):
    """(lines as dicts, how many weren't understood) of a piece of a log file."""
    lines, bad = [], 0
    for raw in data.split(b"\n"):
        raw = raw.rstrip(b"\r")
        if not raw:
            continue
        text = raw.decode("latin-1")
        m = LINE.fullmatch(text) if len(text) < 1000 else None
        if not m:
            bad += 1
            continue
        day, clock, start, sec, ms, num, level, part, task, said = m.groups()
        when = None if day[0] == "-" or clock[0] == "-" else f"{day} {clock}"
        lines.append(dict(start=int(start), num=int(num), time=when, seconds=int(sec) + int(ms) / 1000, level=level,
                          part=part, task=task, text=mcp.plain(said)))
    return lines, bad


def boot_of(time_, seconds):
    try:
        return datetime.datetime.fromisoformat(time_).timestamp() - seconds
    except (TypeError, ValueError, OverflowError, OSError):
        return None


def middle(values):
    values = sorted(v for v in values if v is not None)
    return values[len(values) // 2] if values else None


def identity(line):
    return (round(line["seconds"], 3), line["level"], line["part"], line["task"], line["text"])


def add(db, computer, lines):
    """Put the lines of one reading in. -> how many are new.

    A start's number can come a second time: a fresh install counts from 1 again, and so does an older copy of
    the disk from its own number. So each start number has "lives": lines belong to one that has the same lines,
    or, with nothing to compare, that started at about the same time. Else they begin a new one."""
    new = 0
    starts = {}
    for line in lines:
        starts.setdefault(line["start"], []).append(line)
    for start, group in starts.items():
        mine = {}
        for line in group:
            mine.setdefault(line["num"], line)
        lives = {}
        for row in db.execute("SELECT life,num,time,seconds,level,part,task,text FROM log WHERE computer=? AND start=?",
                              (computer, start)):
            lives.setdefault(row[0], {})[row[1]] = dict(zip(
                ("time", "seconds", "level", "part", "task", "text"), row[2:]))
        boot = middle(boot_of(x["time"], x["seconds"]) for x in mine.values())
        best, most = None, 0
        for life, had in lives.items():
            both = mine.keys() & had.keys()
            same = sum(identity(mine[n]) == identity(had[n]) for n in both)
            if same > len(both) - same and same > most:
                best, most = life, same
            elif not both and best is None:
                old = middle(boot_of(x["time"], x["seconds"]) for x in had.values())
                if boot is None or old is None or abs(boot - old) < SAME_BOOT:
                    best = life
        if best is None:
            best = max(lives, default=-1) + 1
        for num, line in mine.items():
            new += db.execute("INSERT OR IGNORE INTO log VALUES(?,?,?,?,?,?,?,?,?,?)",
                              (computer, start, num, best, line["time"], line["seconds"], line["level"], line["part"],
                               line["task"], line["text"])).rowcount
    return new


def noted(db, computer, result, bad, more=True):
    now = datetime.datetime.now().isoformat(" ", "seconds")
    db.execute("INSERT INTO sources VALUES(?,?,?,?) ON CONFLICT(computer) DO UPDATE SET at=excluded.at, "
               "result=excluded.result, bad=" + ("bad+excluded.bad" if more else "excluded.bad"),
               (computer, now, result, bad))


# ---------------------------------------------------------------- the test machines

def build_folders():
    got = subprocess.run(["git", "-C", str(ROOT), "worktree", "list", "--porcelain"], capture_output=True, text=True)
    trees = [Path(x[9:]) for x in got.stdout.splitlines() if x.startswith("worktree ")] or [ROOT]
    return [t / "build" for t in trees]


def fetch_tests(db, roots):
    """Every folder with log files is a computer of its own."""
    folders = new = bad = 0
    for root in map(Path, roots):
        for folder, _, names in os.walk(root):
            logs = sorted(n for n in names if FILES.fullmatch(n))
            if not logs:
                continue
            computer = f"test:{root.parent.name}/{os.path.relpath(folder, root)}"
            found = []
            for name in logs:
                path = Path(folder, name)
                try:
                    if path.is_symlink() or path.stat().st_size > 16 << 20:
                        continue
                    found.append((name, f"{path.stat().st_size} {path.stat().st_mtime_ns}", path))
                except OSError:
                    pass
            had = dict(db.execute("SELECT name,mark FROM seen WHERE computer=?", (computer,)))
            if all(had.get(name) == mark for name, mark, _ in found):
                continue
            lines, wrong = [], 0
            for name, mark, path in found:              # all of them: what they share tells the lives apart
                try:
                    got, b = parse(path.read_bytes())
                except OSError:
                    continue
                lines += got
                wrong += b
                db.execute("INSERT OR REPLACE INTO seen VALUES(?,?,?)", (computer, name, mark))
            new += add(db, computer, lines)
            noted(db, computer, "read", wrong, more=False)
            folders += 1
            bad += wrong
            db.commit()
    return f"test machines: {folders} folders changed, {new} new lines" + (f", {bad} not understood" if bad else "")


# ---------------------------------------------------------------- the real computers

def banner(argv_of_ssh):
    """What answers on the computer's SSH port: nothing is sent to it."""
    got = subprocess.run([argv_of_ssh[0], "-G", *argv_of_ssh[1:]], capture_output=True, text=True, timeout=10)
    conf = dict(x.split(" ", 1) for x in got.stdout.splitlines() if " " in x)
    with socket.create_connection((conf["hostname"], int(conf.get("port", 22))), timeout=4) as s:
        s.settimeout(4)
        return s.recv(64)


def read_from(session, path, start, until):
    """The bytes of a file from `start`, to its end or until the time is up."""
    data = b""
    while time.monotonic() < until:
        size, _, piece = session.read(path, start + len(data), PIECE)
        data += piece
        if not piece or start + len(data) >= size:
            break
    return data


def fetch_computer(db, server, name, wait=3, budget=120, look=banner):
    """-> one line that says what happened. Never waits long, and what is missing comes with the next time."""
    machine = server.machines[name]
    new = bad = 0
    said = ""
    try:
        with machine.session(mcp.Call(), wait, budget + 60) as s:
            try:
                greeting = look(s.ssh_argv)
            except (OSError, subprocess.SubprocessError, KeyError, ValueError):
                raise mcp.Refused(f"{name} doesn't answer (off, or away)")
            if b"CalicOS" not in greeting:
                raise mcp.Refused(f"{name} runs something else than CalicOS (Linux?)")
            until = time.monotonic() + budget
            listing = s.ask(mcp.q_list("::/Logs"), 60, tries=1)
            for row in listing.split("\n"):
                parts = row.split("|", 3)
                if len(parts) != 4 or parts[0] != "f" or not FILES.fullmatch(parts[3]):
                    continue
                file, mark = parts[3], f"{parts[1]} {parts[2]}"
                if db.execute("SELECT 1 FROM seen WHERE computer=? AND name=? AND mark=?", (name, file, mark)).fetchone():
                    continue
                if time.monotonic() > until:
                    said = "; the time ran out, the rest comes next time"
                    break
                path = "::/Logs/" + file
                head = s.read(path, 0, 600)[2]
                first = head.split(b"\n")[0].decode("latin-1")     # the same after the file moved up a number
                row_ = db.execute("SELECT done FROM files WHERE computer=? AND first=?", (name, first)).fetchone()
                done = row_[0] if row_ else 0
                back = max(done - OVERLAP, 0)                       # lines we have tell which start's life it is
                data = read_from(s, path, back, until)
                end = data.rfind(b"\n") + 1                         # a line that is still being written waits
                if back:
                    cut = data.find(b"\n", 0, end) + 1
                    old, fresh = data[cut:done - back], data[done - back:end]
                else:
                    old, fresh = b"", data[:end]
                lines, wrong = parse(fresh)
                new += add(db, name, parse(old)[0] + lines)
                bad += wrong
                if head.find(b"\n") >= 0:
                    db.execute("INSERT OR REPLACE INTO files VALUES(?,?,?)", (name, first, max(done, back + end)))
                if back + len(data) >= int(parts[1]):
                    db.execute("INSERT OR REPLACE INTO seen VALUES(?,?,?)", (name, file, mark))
                db.commit()
        result = f"{new} new lines" + (f", {bad} not understood" if bad else "") + said
    except (mcp.Refused, mcp.Busy, mcp.Cancelled, OSError, ValueError, IndexError) as e:
        why = str(e).split("\n")[0][:200]
        result = f"not read: {why}" + (f" ({new} new lines before that)" if new else "")
    noted(db, name, result, bad)
    db.commit()
    return f"{name}: {result}"


def fetch(names, roots=None, db_path=None):
    names = names or [*COMPUTERS, "tests"]
    db = open_db(db_path)
    out = []
    with tempfile.TemporaryDirectory(prefix="logtable-") as temp:
        if set(names) & set(COMPUTERS):
            server = mcp.Server()
            server.state = Path(temp)
            server.out = Path(temp)
            for name, ssh in COMPUTERS.items():
                if name not in server.machines:
                    server.machines[name] = mcp.Machine(server, name, {"kind": name, "ssh": ssh})
        for name in names:
            if name == "tests":
                out.append(fetch_tests(db, build_folders() if roots is None else roots))
            else:
                out.append(fetch_computer(db, server, name))
    db.close()
    return out


# ---------------------------------------------------------------- questions

class Question(Exception):
    pass


def reader(path=None):
    """A connection that can only read the table, and gives up after some seconds."""
    path = Path(path or database())
    if not path.is_file():
        raise Question("there is no database yet: tools/logtable.py fetch")
    db = sqlite3.connect(f"{path.resolve().as_uri()}?mode=ro", uri=True, timeout=10)
    allow = {sqlite3.SQLITE_SELECT, sqlite3.SQLITE_READ, sqlite3.SQLITE_FUNCTION, sqlite3.SQLITE_RECURSIVE}

    def may(action, a, b, *_):
        bad = action not in allow or (action == sqlite3.SQLITE_FUNCTION and b in ("load_extension", "zeroblob",
                                                                                  "randomblob", "printf", "format"))
        return sqlite3.SQLITE_DENY if bad else sqlite3.SQLITE_OK

    db.set_authorizer(may)
    db.setlimit(sqlite3.SQLITE_LIMIT_LENGTH, 1 << 20)
    until = time.monotonic() + 10
    db.set_progress_handler(lambda: time.monotonic() > until, 10000)
    return db


def rows(db, sql, args=(), most=30):
    """The first `most` rows as lines of text, and how many more there are."""
    try:
        cur = db.execute(sql, args)
        shown, more = [], 0
        for row in cur:
            if len(shown) < most:
                shown.append(mcp.plain(" | ".join("-" if v is None else str(v) for v in row))[:300].replace("\n", " "))
            else:
                more += 1
        head = " | ".join(d[0] for d in cur.description or [])
    except (sqlite3.Error, sqlite3.Warning, OverflowError) as e:
        raise Question(f"that can't be asked: {e}")
    if not shown:
        return "nothing"
    return "\n".join([head, *shown] + ([f"... and {more} more"] if more else []))


def like(word):
    return "%" + word.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"


def since_day(text):
    m = re.fullmatch(r"(\d{1,5})d|(\d{4}-\d\d-\d\d)", text)
    if not m:
        raise Question('"since" is a number of days such as 7d, or a date')
    return m[2] or (datetime.date.today() - datetime.timedelta(days=int(m[1]))).isoformat()


def ask(question, computer=None, words=None, since=None, most=30, path=None):
    """The ready-made questions and the free one, for the command line and the MCP tool."""
    db = reader(path)
    try:
        where, args = [], []
        if computer:
            where.append("computer=?")
            args.append(computer)
        if since:
            where.append("time>=?")
            args.append(since_day(since))
        if question == "errors":
            where.append("level='error'")
            return rows(db, "SELECT computer,part,count(*) AS errors,max(time) AS last,text AS newest FROM log WHERE "
                        + " AND ".join(where) + " GROUP BY computer,part ORDER BY errors DESC", args, most)
        if question == "new":
            names = [computer] if computer else list(COMPUTERS)
            parts = []
            for name in names:
                last = db.execute("SELECT start,life FROM log WHERE computer=? ORDER BY coalesce(time,'') DESC, "
                                  "rowid DESC LIMIT 1", (name,)).fetchone()
                if not last:
                    parts.append(f"{name}: nothing")
                    continue
                parts.append(f"{name}, start {last[0]}:\n" + rows(
                    db, "SELECT time,seconds,level,part,task,text FROM log WHERE computer=? AND start=? AND life=? "
                    "AND level IN ('error','warning','note') ORDER BY num", (name, *last), most))
            return "\n".join(parts)
        if question in ("often", "word") and not words:
            raise Question("give the words to look for")
        if question == "often":
            where.append("text LIKE ? ESCAPE '\\'")
            return rows(db, "SELECT substr(time,1,10) AS day,computer,count(*) AS times FROM log WHERE "
                        + " AND ".join(where) + " GROUP BY day,computer ORDER BY day DESC,computer",
                        [*args, like(words)], most)
        if question == "word":
            if not computer:
                raise Question("give the computer")
            where.append("(text LIKE ? ESCAPE '\\' OR part=? OR task LIKE ? ESCAPE '\\')")
            return rows(db, "SELECT time,start,num,level,part,task,text FROM log WHERE " + " AND ".join(where)
                        + " ORDER BY coalesce(time,'') DESC,start DESC,num DESC", [*args, like(words), words, like(words)],
                        most)
        if question == "sql":
            if not words or not re.match(r"\s*(SELECT|WITH)\b", words, re.I):
                raise Question("only a SELECT")
            return rows(db, words, (), most)
        if question == "status":
            return rows(db, "SELECT s.computer,s.at AS read_at,s.result,s.bad AS not_understood,(SELECT count(*) FROM log "
                        "l WHERE l.computer=s.computer) AS lines FROM sources s ORDER BY s.computer", (), most)
        raise Question("the questions are errors, new, often, word, sql and status")
    finally:
        db.close()


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="what", required=True)
    f = sub.add_parser("fetch")
    f.add_argument("names", nargs="*", help="hp, macbook, tests")
    f.add_argument("--tests-in", action="append", help="a build folder to look in (default: those of the checkouts)")
    for name, needs in (("errors", ()), ("new", ("?computer",)), ("often", ("words",)), ("word", ("computer", "words")),
                        ("ask", ("words",)), ("status", ())):
        q = sub.add_parser(name)
        for n in needs:
            q.add_argument(n.lstrip("?"), nargs="?" if n.startswith("?") else None)
        if name in ("errors", "often"):
            q.add_argument("--computer")
        if name in ("errors", "often", "word"):
            q.add_argument("--since")
        q.add_argument("--most", type=int, default=30)
    a = p.parse_args(argv)
    if a.what == "fetch" and (unknown := set(a.names) - {*COMPUTERS, "tests"}):
        p.error(f"no computer {', '.join(sorted(unknown))}; there are: {', '.join(COMPUTERS)}, tests")
    try:
        if a.what == "fetch":
            print("\n".join(fetch(a.names, a.tests_in)))
        else:
            print(ask("sql" if a.what == "ask" else a.what, getattr(a, "computer", None), getattr(a, "words", None),
                      getattr(a, "since", None), max(1, min(a.most, 500))))
    except Question as e:
        print(f"logtable: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
