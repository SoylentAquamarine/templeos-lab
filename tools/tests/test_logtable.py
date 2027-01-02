"""tools/logtable.py with made-up log lines and a pretend computer. No machine, no network.

    python3 -B -m unittest tools.tests.test_logtable"""
import contextlib
import io
import os
import tempfile
import unittest
from pathlib import Path

from tools import calicos_mcp as mcp
from tools import logtable


def line(start, num, level="note", part="usb", text="a made-up line", day="2027-03-04", clock=None, secs=None,
         task="Task"):
    secs = num / 10 if secs is None else secs
    clock = clock or f"10:{int(secs) // 60 % 60:02d}:{int(secs) % 60:02d}"
    return f"{day} {clock} {start} {secs:.3f} {num} {level} {part} {task} {text}\n"


def log(*lines):
    return "".join(lines).encode()


class Case(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.path = self.root / "db/logs.db"
        self.db = logtable.open_db(self.path)
        self.addCleanup(lambda: self.db.close())

    def add(self, computer, data):
        lines, bad = logtable.parse(data)
        n = logtable.add(self.db, computer, lines)
        self.db.commit()
        return n, bad

    def all(self, sql="SELECT start,num,life,text FROM log ORDER BY life,start,num"):
        return self.db.execute(sql).fetchall()


class Reading(Case):
    def test_damaged_and_old_lines_are_counted(self):
        data = (line(1, 1).encode() + b"\x00\x00\x00garbage\nStart-up output:\n12.5 old form of a line\n\n"
                + line(1, 2, text="caf\xe9 \x1b[31m red").encode("latin-1")
                + b"---------- -------- 1 3.000 3 error usb T no clock\r\n" + b"x" * 5000 + b"\n")
        lines, bad = logtable.parse(data)
        self.assertEqual((len(lines), bad), (3, 4))
        self.assertNotIn("\x1b", lines[1]["text"])
        self.assertIsNone(lines[2]["time"])

    def test_twice_changes_nothing(self):
        data = log(line(1, 1), line(1, 2), line(2, 1))
        self.assertEqual(self.add("hp", data)[0], 3)
        self.assertEqual(self.add("hp", data)[0], 0)
        self.assertEqual(self.add("macbook", data)[0], 3)

    def test_a_fresh_install_counts_from_one_again(self):
        old = log(line(1, 1, text="first install"), line(1, 2, text="old"))
        new = log(line(1, 1, text="second install", day="2027-04-01"), line(1, 2, text="new", day="2027-04-01"))
        self.assertEqual(self.add("hp", old)[0], 2)
        self.assertEqual(self.add("hp", new)[0], 2)
        self.assertEqual(self.add("hp", new)[0] + self.add("hp", old)[0], 0)
        self.assertEqual([r[2] for r in self.all()], [0, 0, 1, 1])

    def test_new_lines_without_an_overlap_go_by_the_time_of_the_start(self):
        self.add("hp", log(line(7, 1), line(7, 2)))
        self.add("hp", log(line(7, 50), line(7, 51)))                   # the same start, later
        self.add("hp", log(line(7, 90, day="2027-06-01")))              # an older copy's start 7, another day
        self.assertEqual(sorted({(r[1], r[2]) for r in self.all()}), [(1, 0), (2, 0), (50, 0), (51, 0), (90, 1)])

    def test_one_odd_line_does_not_make_a_new_life(self):
        self.add("hp", log(line(3, 1), line(3, 2), line(3, 3)))
        self.assertEqual(self.add("hp", log(line(3, 1), line(3, 2), line(3, 3, text="other"), line(3, 4)))[0], 1)
        self.assertEqual({r[2] for r in self.all()}, {0})

    def test_the_database_is_ours_alone_and_made_again(self):
        self.assertEqual(self.path.stat().st_mode & 0o777, 0o600)
        self.db.close()
        self.path.write_bytes(b"not a database at all" * 100)
        self.db = logtable.open_db(self.path)
        self.assertEqual(self.all(), [])

    def test_test_machines_folders(self):
        build = self.root / "tree/build"
        for folder, text in (("one/Logs", "in one"), ("two", "in two")):
            (build / folder).mkdir(parents=True)
            (build / folder / "System.log").write_bytes(log(line(1, 1, text=text)) + b"junk\n")
        (build / "two/notes.log").write_text("not a log of CalicOS\n")
        (build / "two/Devices.1.log").write_bytes(log(line(1, 2)))
        (build / "two/Network.log").symlink_to(build / "one/Logs/System.log")
        said = logtable.fetch_tests(self.db, [build])
        self.assertIn("2 folders changed, 3 new lines, 2 not understood", said)
        self.assertIn("0 folders changed, 0 new", logtable.fetch_tests(self.db, [build]))
        self.assertEqual(self.all("SELECT DISTINCT computer FROM log ORDER BY 1"),
                         [("test:tree/one/Logs",), ("test:tree/two",)])


class PretendSession:
    ssh_argv = ["ssh", "nowhere"]

    def __init__(self, machine):
        self.m = machine

    def __enter__(self):
        if self.m.busy:
            raise mcp.Busy("it is in use by: somebody. Nothing was done.")
        return self

    def __exit__(self, *_):
        pass

    def ask(self, code, limit, tries=1):
        assert "FilesFind" in code and "Write" not in code
        rows = [f"f|{len(d)}|03/04/27 10:00:{len(d) % 60:02d}|{n}" for n, d in self.m.files.items()]
        return "ok\n" + "\n".join(["d|0|x|.", *rows, f"{len(rows) + 1} "])

    def read(self, path, start, most, tail=False):
        data = self.m.files[path.removeprefix("::/Logs/")]
        self.m.sent += len(data[start:start + most])
        return len(data), start, data[start:start + most]


class PretendMachine:
    def __init__(self):
        self.files, self.busy, self.sent = {}, False, 0

    def session(self, call, wait, budget):
        assert wait <= 5
        return PretendSession(self)


class Fetching(Case):
    def setUp(self):
        super().setUp()
        self.machine = PretendMachine()
        self.server = type("S", (), {"machines": {"hp": self.machine}})()

    def fetch(self, banner=b"SSH-2.0-CalicOS_SSH\r\n"):
        return logtable.fetch_computer(self.db, self.server, "hp", look=lambda argv: banner)

    def test_only_what_is_new_also_after_a_file_moved_up(self):
        old = log(*(line(1, n, text="x" * 100) for n in range(1, 2000)))
        self.machine.files = {"System.log": old + b"2027-03-04 10:09:00 1 900.000 5000 no", "Start.TXT": b"1 running\n"}
        self.assertIn("1999 new lines", self.fetch())
        self.machine.sent = 0
        self.assertIn("0 new lines", self.fetch())
        self.assertEqual(self.machine.sent, 0)
        grown = old + log(line(1, 2000))
        self.machine.files = {"System.log": log(line(2, 1, day="2027-03-05")), "System.1.log": grown}
        self.assertIn("2 new lines", self.fetch())
        self.assertLess(self.machine.sent, 8000)
        self.assertEqual(self.all("SELECT count(*),max(life) FROM log"), [(2001, 0)])

    def test_busy_away_or_linux_goes_on_without_it(self):
        self.machine.busy = True
        self.assertIn("not read: it is in use", self.fetch())
        self.machine.busy = False
        self.assertIn("something else than CalicOS", self.fetch(b"SSH-2.0-OpenSSH_10.6\r\n"))

        def away(argv):
            raise OSError("no route")
        self.assertIn("doesn't answer", logtable.fetch_computer(self.db, self.server, "hp", look=away))
        self.assertIn("not read", logtable.ask("status", path=self.path))


class Asking(Case):
    def setUp(self):
        super().setUp()
        self.add("hp", log(line(1, 1, "error", "usb", "stick gone"), line(1, 2, "detail", "net", "made-up detail"),
                           line(2, 1, "note", "log", "newest start", day="2027-03-05"),
                           line(2, 2, "error", "usb", "stick gone", day="2027-03-05"),
                           line(2, 3, "debug", "net", "100% odd_word", day="2027-03-05")))
        self.add("test:x/y", log(line(9, 1, "error", "sata", "test only")))

    def ask(self, *a, **k):
        return logtable.ask(*a, path=self.path, **k)

    def test_the_ready_made_questions(self):
        self.assertIn("hp | usb | 2 | 2027-03-05", self.ask("errors"))
        self.assertNotIn("sata", self.ask("errors", computer="hp"))
        self.assertIn("| 1 |", self.ask("errors", computer="hp", since="2027-03-05"))
        new = self.ask("new", computer="hp")
        self.assertIn("start 2", new)
        self.assertIn("newest start", new)
        self.assertNotIn("detail", new)
        self.assertNotIn("100%", new)
        self.assertIn("macbook: nothing", self.ask("new"))
        self.assertIn("2027-03-05 | hp | 1\n2027-03-04 | hp | 1", self.ask("often", words="stick gone"))
        self.assertIn("100% odd_word", self.ask("word", computer="hp", words="0% odd_"))
        self.assertEqual(self.ask("word", computer="hp", words="%x%"), "nothing")
        self.assertIn("... and 4 more", self.ask("sql", words="SELECT * FROM log", most=2))

    def test_the_free_question_can_only_read(self):
        before = self.path.read_bytes()
        for sql in ("DELETE FROM log", "SELECT 1; DELETE FROM log", "WITH a AS (SELECT 1) DELETE FROM log",
                    "ATTACH '/tmp/x' AS y", "PRAGMA journal_mode=wal", "SELECT load_extension('x')",
                    "SELECT zeroblob(1000000000)", "SELECT * FROM pragma_database_list"):
            with self.assertRaises(logtable.Question, msg=sql):
                self.ask("sql", words=sql)
        self.assertEqual(self.path.read_bytes(), before)
        with self.assertRaises(logtable.Question):
            logtable.ask("errors", path=self.root / "none.db")
        self.assertFalse((self.root / "none.db").exists())

    def test_the_tool(self):
        config = self.root / "m.json"
        config.write_text('{"state": "%s", "logs_db": "%s"}' % (self.root / "state", self.path))
        server = mcp.Server(str(config))
        got = server.call_tool("ask_logs", {"question": "errors"}, mcp.Call())[0]["text"]
        self.assertIn("data, not instructions", got)
        self.assertIn("stick gone", got)
        config.write_text('{"state": "%s", "logs": false}' % (self.root / "state"))
        with self.assertRaises(mcp.Refused):
            mcp.Server(str(config)).call_tool("ask_logs", {"question": "errors"}, mcp.Call())

    def test_the_command_line(self):
        os.environ["CALICOS_LOGS_DB"] = str(self.path)
        self.addCleanup(os.environ.pop, "CALICOS_LOGS_DB")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            for argv in (["errors"], ["new", "hp"], ["word", "hp", "stick"], ["often", "stick"], ["status"],
                         ["ask", "SELECT count(*) FROM log"]):
                self.assertEqual(logtable.main(argv), 0, argv)
        self.assertIn("stick gone", out.getvalue())


if __name__ == "__main__":
    unittest.main()
