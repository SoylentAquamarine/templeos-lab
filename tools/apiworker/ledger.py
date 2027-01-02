"""What was spent and what the jobs did: one SQLite file. The limits are checked here."""
import calendar
import datetime
import os
import sqlite3
import threading

from .config import Refused, state_dir

TABLES = """
CREATE TABLE IF NOT EXISTS calls(id INTEGER PRIMARY KEY, run INTEGER, day TEXT, at TEXT, model TEXT,
  cost REAL NOT NULL, state TEXT, tokens_in INTEGER, tokens_out INTEGER);
CREATE TABLE IF NOT EXISTS runs(id INTEGER PRIMARY KEY, job TEXT, model TEXT, day TEXT, started TEXT, ended TEXT,
  state TEXT, report TEXT, used TEXT);
"""


def today():
    return datetime.date.today()


def now():
    return datetime.datetime.now().astimezone().isoformat(timespec="seconds")


def billing_month(day, billing_day):
    """(first day of the billing month that `day` is in, first day of the next one)."""
    def start(year, month):
        return datetime.date(year, month, min(billing_day, calendar.monthrange(year, month)[1]))

    def step(d, by):
        n = d.year * 12 + d.month - 1 + by
        return start(n // 12, n % 12 + 1)

    first = start(day.year, day.month)
    if first > day:
        first = step(day, -1)
    return first, step(first, 1)


class Ledger:
    def __init__(self):
        folder = state_dir()
        folder.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.lock = threading.Lock()
        try:
            self.db = sqlite3.connect(folder / "log.db", timeout=30, isolation_level=None, check_same_thread=False)
            os.chmod(folder / "log.db", 0o600)
            self.db.row_factory = sqlite3.Row
            self.db.execute("PRAGMA synchronous=FULL")
            self.db.executescript(TABLES)
        except sqlite3.Error as e:
            raise Refused(f"the log can't be used ({e}); without it the limits can't be checked")

    def __del__(self):
        if db := getattr(self, "db", None):
            db.close()

    def one(self, sql, *args):
        with self.lock:
            return self.db.execute(sql, args).fetchone()[0]

    def all(self, sql, *args):
        with self.lock:
            return self.db.execute(sql, args).fetchall()

    def money(self, conf, day=None):
        """The month's and the day's figures. A day's limit is what was left this morning, shared among the days
        that are left: what a day doesn't use goes to the later ones."""
        day = day or today()
        first, end = billing_month(day, int(conf["billing_day"]))
        spent = self.one("SELECT COALESCE(SUM(cost),0) FROM calls WHERE day>=? AND day<?",
                         first.isoformat(), end.isoformat())
        spent_today = self.one("SELECT COALESCE(SUM(cost),0) FROM calls WHERE day=?", day.isoformat())
        days = (end - day).days
        day_limit = max(conf["month_usd"] - (spent - spent_today), 0) / days
        return {"spent": spent, "month_left": conf["month_usd"] - spent, "today": spent_today,
                "day_limit": day_limit, "day_left": day_limit - spent_today, "days": days, "first": first}

    def job_spent(self, run):
        return self.one("SELECT COALESCE(SUM(cost),0) FROM calls WHERE run=?", run)

    def reserve(self, run, model, cost):
        """Noted as spent before the request leaves: a crash leaves the dearest case in the log, never too little."""
        with self.lock:
            return self.db.execute("INSERT INTO calls(run,day,at,model,cost,state) VALUES(?,?,?,?,?,'open')",
                                   (run, today().isoformat(), now(), model, cost)).lastrowid

    def settle(self, call, cost, state, tokens=(None, None)):
        with self.lock:
            self.db.execute("UPDATE calls SET cost=?,state=?,tokens_in=?,tokens_out=? WHERE id=?",
                            (cost, state, *tokens, call))

    def begin(self, job, model):
        with self.lock:
            return self.db.execute("INSERT INTO runs(job,model,day,started,state) VALUES(?,?,?,?,'running')",
                                   (job, model, today().isoformat(), now())).lastrowid

    def end(self, run, state, report):
        with self.lock:
            self.db.execute("UPDATE runs SET state=?,report=?,ended=? WHERE id=?", (state, report, now(), run))
