#!/usr/bin/env python3
"""The test worker (src/System/Worker, tools/worker.py) in QEMU: python3 -B tools/tests/worker_vm.py IMAGE [--inject] [--only PART,...]

off     nothing is set: it is off and calls nobody         kinds   jobs that pass, fail, throw, crash, print a lot, overrun
ring3   programs behind the walls, and a command line         page    what the Control Panel shows (pictures)
asks    a job that wants to ask a person something: nobody is asked, also if its window has the focus (--only asks,asksfree: it
        keeps the focus it gets by itself). A person's own program asks as always
switch  off in the middle of a job; the keyboard is used; somebody else has the computer
log     jobs that go well get one line together, any other all its lines; lines of others aren't touched
refuse  a wrong signature, another computer's job, an old job, the same answer twice, a changed file, no watchdog
debugger  between jobs and with the worker off it stays, as always
crash   a job that hangs the computer, one that ends in the debugger, a restart; three crashes in a row (7 minutes)
Only QEMU's own network is used, and keys made for this run. --inject: this checkout's worker in a copy of the image.
"""
import argparse
import fcntl
import os
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
FOLDER = ROOT / f"build/worker_vm-{os.getpid()}"  # its own: several can run in one worktree
os.environ.update(WORKER_DIR=str(FOLDER / "worker"), WORKER_LOCKS=str(FOLDER / "locks"))
from tools import worker  # noqa: E402
from tools.tests import slot_vm as sv  # noqa: E402
from tools.tests.ssh_guest import Guest  # noqa: E402

# What has to do with questions, for --inject
ASK_SRC = [f"Adam/DolDoc/{n}.HC" for n in ("DocForm", "DocEd", "DocPopUp")] + [
    f"Ring3/{n}.HC" for n in ("Allow", "AskRead", "Capture", "Host", "Picked", "Song", "Term")]
# Each kind of question: the program (after a pause, for the focus), and what it prints when the answer is no
ASKS = {
    "a box with OKAY": ('"got %d\\n",PopUpOk("Hello\\n");', "got 0"),
    "text in a window": ('"got %d\\n",StrLen(PopUpGetStr("Your name?\\n"));', "got 0"),
    "text in the program": ('U8 *st=GetStr("Name: ");\n"got %d\\n",StrLen(st);', "got 0"),
    "a number": ('"got %d\\n",PopUpGetI64("How many?\\n",7);', "got 7"),
    "a name for a file": ('"got %d\\n",PopUpFileName("a.TXT")!=NULL;', "got 0"),
    "a list": ('"got %d\\n",R3Pick("Choose\\n\\n",NULL,"one\\ntwo\\n");', "got -1"),
    "a message once": ('U8 once[8];\nMemSet(once,0,8);\n"got %d\\n",OneTimePopUp(once,0,"Hello\\n");', "got 0"),
    "a file to pick": ('"got %d\\n",PickFile>0;', "got 0"),
    "where to save": ('"got %d\\n",PickSave("a.TXT")>0;', "got 0"),
    "the network": ('#needs network "to test"\n"got %d\\n",NetAllowed;', "got 0"),
    "a folder by name": ('#needs read "C:/Home/AskDocs" "to test"\n"got %d\\n",FileRead("C:/Home/AskDocs/Asked.TXT")!=NULL;', "got 0"),
    "a folder without a name": ('"got %d\\n",FileRead("C:/Home/AskDocs/Asked.TXT")!=NULL;', "got 0"),
}
ASK_LINES = {
    "lines: copy": 'Copy("C:/Home/AskDocs/Asked.TXT","C:/Home/AskDocs/Asked2.TXT");',
    "lines: a whole folder": 'CopyTree("C:/Home/AskDocs","C:/Home/Copied");',
    "lines: delete": 'DelGood("C:/Home/AskDocs/*.TXT");',
    "lines: a program": 'R3App("C:/Home/AskOwn.HC");',
    "lines: full rights": "TermFull;",
    "lines: a page": 'Man("Dir");',
    "lines: a report": "RpMemory;",
    "lines: a window": "Settings;",
    "lines: an editor": 'Ed("C:/Home/AskDocs/Asked.TXT");',
}


class Trick:
    """A connection that changes what the server says"""
    def __init__(self, c, server):
        self.c, self.server = c, server

    def __getattr__(self, name):
        return getattr(self.c, name)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.c.close()

    def sendall(self, data):
        s = self.server
        if data.startswith(b"JOB "):
            if s.trick == "signature":
                at = data.index(b"\n") + 5
                data = data[:at] + bytes([data[at] ^ 1]) + data[at + 1:]
            elif s.trick == "file":
                data = data[:-3] + b"9;\n"
            elif s.trick == "again":
                data = s.last
            else:
                s.last = data
        self.c.sendall(data)


class Server(worker.Server):
    trick, last, calls, strange = None, b"", 0, 0

    def say(self, text):
        self.strange += "isn't known as" in text
        super().say(text)

    def next(self, c, name, nonce, dog, build):
        self.calls += 1
        if self.trick == "name":
            head = f"CalicOS-Job-1\nanswer {nonce}\nfor other\nnumber 900000\nkind ring0\nlimit 9\nharmless 1\nrun X.HC\nfiles 0\nend\n".encode()
            return c.sendall(b"JOB %d\n" % len(head) + self.key.sign(head) + head)
        if self.trick in ("old", "dog"):
            n, harmless = (1, 1) if self.trick == "old" else (900000, 0)
            head = f"CalicOS-Job-1\nanswer {nonce}\nfor {name}\nnumber {n}\nkind ring0\nlimit 9\nharmless {harmless}\nrun X.HC\nfiles 0\nend\n".encode()
            return c.sendall(b"JOB %d\n" % len(head) + self.key.sign(head) + head)
        return super().next(Trick(c, self), name, nonce, dog, build)


class Tests:
    def __init__(self, a):
        self.failed = 0
        for old in FOLDER.parent.glob("worker_vm-*"):  # of runs that are over
            if old == FOLDER or not Path("/proc", old.name.split("-")[1]).exists():
                shutil.rmtree(old, ignore_errors=True)
        (FOLDER / "locks").mkdir(parents=True)
        image = FOLDER / "image.raw"
        shutil.copyfile(a.image, image)
        c = f"{image}@@{sv.C*512}"
        extra = []
        if a.inject:
            sv.run("mmd", "-i", c, "::/System/Worker", ok=False)
            for f in [*sorted((ROOT / "src/System/Worker").glob("*")), *(ROOT / "src/System" / n for n in ASK_SRC)]:
                name = f.relative_to(ROOT / "src")
                sv.run("mdel", "-i", c, f"::/{name}.Z", ok=False)
                extra.append((str(name), f.read_bytes()))
        self.g = Guest(image, FOLDER, a.inject, extra=extra)
        image.unlink()

    def say(self, ok, what, more=""):
        self.failed += not ok
        print("ok  " if ok else "FAIL", what, "" if ok else str(more)[-1500:], flush=True)

    def rep(self):
        return self.g.ask('rb=MStrPrint("on %d set %d task %d|%s|%s|last %d run %d crashes %d",wk.on,wk.set,wk.task!=NULL,wk.state,wk.stop,wk.last,wk.run,wk.crashes);')

    def back(self, seconds=150):
        """After a restart the two tasks of the guest call again."""
        for s in self.g.tasks:
            s.close()
        self.g.tasks = []
        for ear in self.g.ears:
            ear.settimeout(seconds)
            self.g.tasks.append(ear.accept()[0])

    def serve(self):
        self.server = Server("127.0.0.1", 0)
        self.port = self.server.ear.getsockname()[1]
        threading.Thread(target=self.server.run, daemon=True).start()
        worker.write(worker.HOME / "computers.json", '{"vm": {"host": "vm", "ip": "127.0.0.1"}}')
        text = f"address 10.0.2.2 {self.port}\\nname vm\\nkey {worker.public_hex()}\\noff\\n"
        self.g.ask(f'U8 *wvt="{text}";FileWrite("::/etc/Worker.TXT",wvt,StrLen(wvt));')
        self.say(self.g.num("WkSwitch(ON)") == 1, "switched on", self.rep())

    def add(self, text, **more):
        return worker.add([("Run.HC", text.encode())], limit=more.pop("limit", 20), harmless=more.pop("harmless", True), **more)

    def told(self, want):
        """What the server knows about a pause, and that list shows it"""
        end = time.time() + 15
        while want not in (worker.load_says("vm")[0] or "") and time.time() < end:
            time.sleep(.5)
        r = subprocess.run([sys.executable, "-B", ROOT / "tools/worker.py", "list"], capture_output=True, text=True,
                           env={**os.environ, "WORKER_DIR": str(worker.HOME)}).stdout.split("\n")[0]
        self.say(f" {want}" in r and ", paused since " in r, f"the server was told: {want}", r)

    def quiet(self, what):
        """No packet of a connection is still tried after its firewall rule went"""
        n = self.g.num('StrMatch("Not let out: protocol 6",SysLogTxt)!=NULL')
        self.say(n == 0, f"{what}: no packet was refused on its way to the server", n)

    def names(self):
        return self.g.ask('CTask *wvk=adam_task;rb=StrNew("");do {rb=MStrPrint("%s%s\\n",rb,wvk->task_name);wvk=wvk->next_task;} while (wvk!=adam_task);')

    def wait(self, number, seconds=60, state="done"):
        end = time.time() + seconds
        while time.time() < end:
            job = worker.load(worker.HOME / "jobs" / str(number))
            if job["state"] == state:
                return job
            time.sleep(.3)
        return {"how": f"still {job['state']} after {seconds} s; {self.rep() if self.g.tasks else ''}"}

    def check(self, number, want, text="", seconds=60):
        job = self.wait(number, seconds)
        out = worker.HOME / "jobs" / str(number) / "out.txt"
        out = out.read_text("latin-1") if out.exists() else ""
        self.say(job["how"].startswith(want) and text in out, f"job {number}: {want} {text!r}", f"{job['how']}: {out}")
        return job

    def off(self):
        g = self.g
        log = g.log()
        self.say("Compile error" not in log and g.num('HashFind("WkRep",adam_task->hash_table,HTT_FUN)!=NULL') == 1, "the worker is there", log)
        r = self.rep()
        self.say(r.startswith("on 0 set 0 task 0|"), "off, without an address and a key", r)
        self.say(g.num("WkSwitch(ON)") == 0 and self.rep().startswith("on 0 set 0 task 0|"), "it can't be switched on like that", self.rep())
        g.ask('FileWrite("::/etc/Worker.TXT","address 10.0.2.2 9\\nname vm\\nkey 12\\non\\n",42);WkStart;')
        r = self.rep()
        self.say(r.startswith("on 0 set 0 task 0|"), "a key that makes no sense: off", r)

    def kinds(self):
        ok = self.add('"Hello $$FG$$5 dollars\\n";\nFileWrite("Note.TXT","a note",6);\n')
        job = self.check(ok, "ok", "Hello 5 dollars\n")
        note = worker.HOME / "jobs" / str(ok) / "note.txt"
        self.say(note.exists() and note.read_bytes() == b"a note" and len(job.get("build", "")) > 5, "its note and the build came too", job)
        jobs = [(self.add('"one\\n";\nNoSuchThing(5);\n'), "", "one"), (self.add('"FAIL 3 is 4\\n";\n'), "failed", ""),
                (self.add('"one\\n";\nExePutS("NoSuchThing(5);");\n"PASS\\n";\n'), "ok", "ERROR:"),
                (self.add('"before\\n";\nthrow(\'Oops\');\n'), "threw Oops", "before"),
                (self.add('U0 Bad()\n{\n  I64 *p=0x7F0000000000;\n  *p=1;\n}\n"before\\n";\nBad;\n'), "crashed: fault", "before"),
                (self.add('I64 i;\nfor (i=0;i<100000;i++) "line %d\\n",i;\n'), "ok", "line 99999\n"),
                (self.add('I64 i;\nfor (i=0;i<20000;i++) "line %d\\n",i;\n"FA";"IL\\n";\nfor (i=0;i<60000;i++) "line %d\\n",i;\n', limit=60), "failed", "line 59999\n")]
        loop = self.add('"before\\n";\nwhile (TRUE);\n', limit=8)
        sleep = self.add('"asleep\\n";\nSleep(1000000);\n', limit=3)
        children = self.add('U0 Child(I64) {"child\\n";while (TRUE) Sleep(10);}\nSpawn(&Child,NULL,"Child",,Fs);\nSleep(300);\n')
        for number, want, text in jobs:
            job = self.check(number, want, text)
        self.say(worker.load(worker.HOME / "jobs" / str(jobs[0][0]))["how"] != "ok", "a program that doesn't compile isn't ok")
        self.wait(loop, 60, "running")
        time.sleep(1)
        most = 0
        for _ in range(20):
            t = time.time()
            self.g.ask("")
            most = max(most, time.time() - t)
        busy = worker.load(worker.HOME / "jobs" / str(loop))["state"]
        self.say(most < .3 and busy == "running", f"while a job never yields, other tasks run (slowest answer {most:.2f} s)", busy)
        self.check(loop, "overran", "before")
        self.check(sleep, "overran", "asleep")
        self.check(children, "ok", "child")
        names = self.names()
        self.say("Child" not in names and "Test job" not in names and "Test worker" in names, "its tasks ended with it", names)
        self.say(self.g.num("cpu_structs[0].profiler_timer_irq!=NULL") == 0, "nothing stays in the timer's interrupt")
        self.say("Test worker" not in self.g.ask('I64 wvi;rb=StrNew("");for (wvi=0;wvi<fw.rule_num;wvi++) rb=MStrPrint("%s%s\\n",rb,fw_rules[wvi].why);'),
                 "no firewall rule stays")

    def soak(self):
        """The long job of worker_jobs.py, for 20 seconds, and that a wrong result in it is noticed"""
        from tools.tests import worker_jobs
        text = worker_jobs.soak(7, 20)[2]
        n = self.add(text, limit=90, title="random soak 7")
        self.check(n, "ok", "end of soak", 100)
        print("     " + (worker.HOME / "jobs" / str(n) / "out.txt").read_text("latin-1").strip().replace("\n", " | ")[-200:])
        bad = text.replace("if (FileWrite(name,b,n)) sk_size", "b[n/2]^=1;if (FileWrite(name,b,n)) sk_size")
        self.say(bad != text, "a second one changes one byte in each file")
        self.check(self.add(bad, limit=90, title="random soak 8"), "failed", "FAIL file is different", 100)

    def ring3(self):
        before = self.g.num("Fs->parent_task->data_heap->used_u8s")
        run = [(self.add('"Hello $$FG$$5 dollars\\n";\n"%d\\n",6*7;\n', kind="ring3"), "ok", "42"),
               (self.add('"before\\n";\nI64 *p=0x100000;\n*p=1;\n"after\\n";\n', kind="ring3"), "crashed in ring 3", "before"),
               (self.add('"FAIL 1\\n";\n', kind="ring3"), "failed", "FAIL 1"),
               (self.add('"before\\n";\nwhile (TRUE);\n', kind="ring3", limit=4), "overran", "before"),
               (worker.add([("Lines.TXT", b"I64 a=5;\n)(;\na*9;\n")], limit=20, harmless=True, kind="ring3"), "ok, all lines", "45")]
        for number, want, text in run:
            self.check(number, want, text)
        self.say(True, f"memory of the system: {before} before, {self.g.num("Fs->parent_task->data_heap->used_u8s")} after")

    def asks(self, force=True):
        """Nobody is asked. force: the job's window gets the focus, as by a click"""
        g = self.g
        g.ask('DirMk("C:/Home/AskDocs");FileWrite("C:/Home/AskDocs/Asked.TXT","asked",5);FileWrite("C:/Home/AskOwn.HC","PopUpOk(\\"Mine\\\\n\\");\\n",18);')
        windows = 'CTask *wvo=adam_task;I64 wvn=0;do {if (Bt(&wvo->display_flags,DISPLAYf_SHOW)) wvn++;wvo=wvo->next_task;} while (wvo!=adam_task);rb=MStrPrint("%d",wvn);'
        front = g.ask('rb=MStrPrint("%X",sys_focus_task);')
        before = g.ask(windows)
        runs = [(k, ("Run.HC", f"Sleep(2500);\n{text}\n".encode()), want) for k, (text, want) in ASKS.items()]
        runs += [(k, ("Lines.TXT", f"Sleep(2500);\n{text}\n6*7;\n".encode()), "42") for k, text in ASK_LINES.items()]
        for what, file, want in runs:
            number = worker.add([file], "ring3", limit=12, harmless=True)
            self.wait(number, 60, "running")
            g.ask('I64 wvw;for (wvw=0;wvw<300 && !wk.job;wvw++) Sleep(10);Sleep(700);')
            if force:
                g.ask("if (wk.job) {wk.job->win_inhibit&=~WIF_SELF_FOCUS;WinFocus(wk.job);}")
                self.say(g.num("wk.job!=NULL && sys_focus_task==wk.job") == 1, f"{what}: the job's window has the focus")
            else:
                self.say(g.ask('rb=MStrPrint("%X",sys_focus_task);') == front, f"{what}: the job leaves the focus where it was")
                if what == "a box with OKAY":
                    g.shot("job")
            job = self.wait(number, 60)
            out = worker.HOME / "jobs" / str(number) / "out.txt"
            out = out.read_text("latin-1") if out.exists() else ""
            self.say(job["how"].startswith("ok") and want in out and "A test job asks nobody" in out, f"{what}: nobody is asked, and it ends", f"{job['how']}: {out}")
        self.say(g.ask('rb=MStrPrint("%d%d",FileFind("C:/Home/AskDocs/Asked.TXT"),FileFind("C:/Home/AskDocs/Asked2.TXT"));') == "10", "no file was changed")
        self.say(g.ask(windows) == before, "no window is left", f"{before} before, {g.ask(windows)} now")
        number = worker.add([("Run.HC", b"Sleep(15000);\n")], "ring3", limit=20, harmless=True)
        self.wait(number, 60, "running")
        g.ask('CTask *wvp=User("R3App(\\"C:/Home/AskOwn.HC\\");\\n");Sleep(3000);')
        self.say(g.num("wk.job!=NULL && TaskValidate(wvp) && TaskValidate(wvp->popup_task)") == 1, "a person's own program asks as always, also while a job runs")
        g.shot("own")
        g.ask("if (TaskValidate(wvp)) Kill(wvp);")
        self.check(number, "ok")

    def asksfree(self):
        self.asks(False)

    def page(self):
        """What the Control Panel shows"""
        g = self.g
        g.order("WkOpen(0);")
        time.sleep(3)
        g.shot("page-on")
        g.key("esc")
        text = g.answer(0)
        self.say("EXCEPTION" not in text, "the page opens and closes", text)
        g.ask("WkSwitch(OFF);wk.set=FALSE;Move(\"::/etc/Worker.TXT\",\"::/etc/Worker.OLD\");")
        g.order("WkOpen(0);")
        time.sleep(3)
        g.shot("page-empty")
        g.key("esc")
        text = g.answer(0)
        self.say("EXCEPTION" not in text, "the page without a key opens and closes", text)
        self.say(not self.server.strange, "without settings it calls nobody", self.server.strange)
        g.ask("Move(\"::/etc/Worker.OLD\",\"::/etc/Worker.TXT\");WkSwitch(ON);wk.used_at=-1000000;")

    def switch(self):
        n = self.add('"long\\n";\nSleep(1000000);\n', limit=60)
        self.wait(n, 60, "running")
        time.sleep(1)
        t = time.time()
        self.g.ask("WkSwitch(OFF);")
        self.check(n, "stopped", "long", 5)
        self.say(time.time() - t < 5, f"off ends a job at once ({time.time() - t:.1f} s)")
        self.told("Switched off")
        self.g.ask("WkSwitch(ON);")
        n = self.add('"long\\n";\nSleep(1000000);\n', limit=2)
        self.wait(n, 60, "running")
        self.g.ask("Kill(wk.task,FALSE);Sleep(1000);")
        r = self.rep()
        self.say("task 0" in r and "run 0" in r and self.g.num("cpu_structs[0].profiler_timer_irq!=NULL") == 0 and "Test job" not in self.names(),
                 "the worker ended in the task manager: its job ended too, nothing stays", r)
        time.sleep(36)
        self.say(self.g.num("tS>60") == 1, "and no restart comes later")
        self.g.ask("WkSwitch(OFF);")
        n, calls = self.add('"later\\n";\n'), self.server.calls
        time.sleep(20)
        self.say(self.server.calls == calls and self.rep().startswith("on 0 set 1 task 0"), "off: nothing is asked for", self.rep())
        self.g.key("shift")
        self.g.ask("WkSwitch(ON);")
        time.sleep(7)
        self.g.key("shift")
        time.sleep(1)
        self.g.ask("wk.used_at=cnts.jiffies;")
        late = worker.load(worker.HOME / "jobs" / str(n))["state"]
        self.check(n, "ok", "later", 30) if late != "waiting" else None
        n = self.add('"after\\n";\n')
        self.g.key("a")
        time.sleep(20)
        r = self.rep()
        self.say("somebody uses" in r and worker.load(worker.HOME / "jobs" / str(n))["state"] == "waiting", "a key was pressed: no new job", r)
        self.told("somebody uses this computer")
        lock = open(FOLDER / "locks/box-vm.lock", "a")
        fcntl.flock(lock, fcntl.LOCK_EX)
        self.g.ask("wk.used_at=-1000000;")
        time.sleep(20)
        self.say(worker.load(worker.HOME / "jobs" / str(n))["state"] == "waiting", "somebody else has the computer: no job", self.rep())
        lock.close()
        self.check(n, "ok", "after")
        self.say(not worker.load_says("vm")[0], "and the pause is forgotten when it asks again")
        self.quiet("after all this")
        lock = open(FOLDER / "locks/box-vm.lock", "a")
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        self.say(True, "the lock is free after the job")
        lock.close()

    def log(self):
        self.g.ask("WkSum;")
        slow = self.add('ExePutS("NoSuchA(5);");\nSleep(4000);\n"PASS\\n";\n')
        self.wait(slow, 60, "running")
        time.sleep(2)
        self.g.ask('LogPut(LP_COMPILER,LL_WARNING,"somebody else 77");')
        self.check(slow, "ok", "PASS")
        lines = worker.add([("Lines.TXT", b'NoSuchB(5);\n6*7;\nLog("its own line 78");\n')], "ring3", harmless=True)
        self.check(lines, "ok, all lines", "")
        last = self.add('"ok\\n";\n')
        self.check(last, "ok", "ok")
        text = self.g.log()
        self.say(not any(x in text for x in ("NoSuchA", "NoSuchB", "line 78", f"job {slow}", f"job {lines}", f"job {last}")), "nothing in the log about jobs that went well")
        self.say("somebody else 77" in text, "but what somebody else wrote meanwhile is there")
        self.g.ask("wk.sum_at=cnts.jiffies-601*JIFFY_FREQ;")
        time.sleep(4)
        text = self.g.log()
        self.say(text.count(f"3 test jobs, all ok. The last one was {last}") == 1, "after ten minutes one line for all three", text[-600:])
        bad = self.add('ExePutS("NoSuchC(5);");\n"FA";"IL\\n";\nMAlloc(3000000,adam_task);\n')
        self.check(bad, "failed", "FAIL")
        flood = self.add('I64 i;\nfor (i=0;i<400;i++) LogPut(LP_COMPILER,LL_WARNING,"flood %d",i);\n"FA";"IL\\n";\n')
        self.check(flood, "failed", "FAIL")
        time.sleep(1)
        text = self.g.log()
        self.say(all(x in text for x in (f"job {bad} began at", f"Job {bad}, ", f"job {bad}: failed")) and "Undefined identifier" in text.split(f"Job {bad}, ", 1)[-1],
                 "a job that failed has all its lines", text[-900:])
        self.say(f"job {bad} left " in text, "memory that a job left behind is noted", text[-900:])
        self.say("these are the last 256" in text and f": flood 399" in text and ": flood 144" in text and ": flood 143" not in text and "left out" not in text.split(": flood 144")[-1],
                 "of very many lines the last 256")
        self.say(self.g.num("fp_log_aside!=NULL") == 0, "between jobs the log is as always")

    def refuse(self):
        last = self.g.num("wk.last")
        for trick, want in (("signature", "isn't signed with our key"), ("name", "for another computer"), ("old", "an old one"),
                            ("again", "an answer to another question"), ("file", "a file isn't what was signed"), ("dog", "no watchdog")):
            if trick not in ("name", "old", "dog"):
                self.add('"bad\\n";\nFileWrite("::/Home/BAD.TXT","x",1);\n1;\n')
            self.server.trick = trick
            r, end = "", time.time() + 50
            while want not in r and time.time() < end:
                time.sleep(.5)
                r = self.rep()
            self.say(want in r, f"refused: {want}", r)
        self.server.trick = None
        self.say(self.g.num("wk.last") == last and self.g.num('FileFind("::/Home/BAD.TXT")') == 0, "none of them ran")
        n = self.add('"strong\\n";\n', harmless=False)
        ok = self.add('"good\\n";\n')
        self.check(ok, "ok", "good")
        self.say(worker.load(worker.HOME / "jobs" / str(n))["state"] == "waiting", "what may hang isn't handed to a computer without a watchdog")
        shutil.rmtree(worker.HOME / "jobs" / str(n))

    def debugger(self):
        """Without a job of the worker the debugger waits for the person, as always"""
        for what, order in (("between jobs", ""), ("with the worker off", "WkSwitch(OFF);")):
            done = self.add('"ok\\n";\n')
            self.check(done, "ok", "ok")
            time.sleep(1)
            self.g.ask(order)
            time.sleep(1)
            r = self.rep()
            self.g.order("Dbg;", 1)
            try:
                self.g.answer(1, 5)
                there = False
            except TimeoutError:
                there = True
            self.g.ears[1].settimeout(40)
            try:
                self.g.ears[1].accept()
                stays = False
            except TimeoutError:
                stays = True
            self.g.shot("debugger-" + what.replace(" ", "-"))
            self.say(there and stays, f"{what}: the debugger stays, no restart", f"{there} {stays} {r}")
            self.g.monitor("system_reset")
            self.back()
            self.g.ask("WkSwitch(ON);")

    def record(self):
        """Jobs that stop the kernel itself: the result says so, with what the kernel noted"""
        def down(what, number, text, seconds=90):
            t = time.time()
            self.wait(number, 60, "running")
            self.back()
            job = self.check(number, "crashed the system: ", text, 120)
            self.say(time.time() - t < seconds, f"{what}: the restart came by itself ({time.time() - t:.0f} s)")
            return job
        # A page fault with interrupts off: the kernel doesn't make that an exception of the program
        fault = 'U0 Bad()\n{\n  I64 *p=0x7F0000000000;\n  CLI\n  *p=1;\n}\n"before\\n";\nBad;\n'
        job = down("a fault", self.add(fault), "called from")
        self.say("fault 14" in job["how"] and job["how"].endswith(", in Test_job"), "the result names the fault and the task", job["how"])
        self.say(self.g.num("WkRecord") == 1, "the record is from that start")
        for change, back in (("wk.run_start++;", "wk.run_start--;"), ("wk.run_us+=600000000;", "wk.run_us-=600000000;"),
                             ("log_crash_found=2;", "log_crash_found=1;")):
            self.g.ask(change)
            self.say(self.g.num("WkRecord") == 0, f"it isn't used after {change}")
            self.g.ask(back)
        self.check(self.add('"fine\\n";\n'), "ok", "fine")
        # Long, with much disk and with interrupts off for a while again and again: that is no hang
        long = self.add('U0 Off()\n{\n  PUSHFD\n  CLI\n  Busy(100000);\n  POPFD\n}\nI64 i,n=0;\nF64 t0=tS;\nU8 *b=CAlloc(0x80000);\nif (!cpu_structs[1].profiler_timer_irq) "FAIL not watched\\n";\n'
                        'while (tS<t0+28) {\n  FileWrite("Big.TXT",b,0x80000);\n  for (i=0;i<5;i++) {\n    Off;\n'
                        '    Yield;\n  }\n  n++;\n}\nDel("Big.TXT");\n"rounds %d\\n",n>5;\nif (!wk_lapic) "FAIL no timer of its own\\n";\n', limit=100)
        self.check(long, "ok", "rounds 1", 120)
        self.say(self.g.num("cpu_structs[1].profiler_timer_irq!=NULL") == 0, "nobody watches when no job runs")
        # In this start: a job in ring 3 that prints this word faults in the kernel
        trap = ('U0 TrapBad(){I64 *p=0x7F0000000000;CLI *p=1;} Bool TrapPutS(U8 *st)'
                '{if (wk.job && Fs==wk.job && !IsDbgMode && StrMatch("KernelTrap",st)) TrapBad;%s return FALSE;}'
                'Bool TrapKey(I64,I64){return FALSE;} KeyDevAdd(&TrapKey,&TrapPutS,0x10000001,FALSE);')
        for what, more in (("ring 3, a fault in the kernel", ""),
                           ("the debugger hangs before it has the callers", 'if (IsDbgMode && StrMatch("RIP:",st)) while (TRUE);'),
                           ("the debugger faults too", 'if (IsDbgMode && StrMatch("RIP:",st) && !trapped) {trapped=TRUE;TrapBad;}')):
            self.g.ask('Adam("Bool trapped=FALSE;' + (trap % more).replace("\\", "\\\\").replace('"', '\\"') + '");')
            n = worker.add([("Lines.TXT", b'"Kernel";"Trap\\n";\n"KernelTrap\\n";\n')], "ring3", limit=20, harmless=True)
            job = down(what, n, "Crash: fault 14")
            self.check(self.add('"fine\\n";\n'), "ok", "fine")
        out = (worker.HOME / "jobs" / str(n) / "out.txt").read_text("latin-1")
        self.say(all(" " <= x <= "~" or x == "\n" for x in out), "the record comes as plain text")

    def crash(self):
        hang = self.add('"before\\n";\nU0 Hang()\n{\n  CLI\n  while (TRUE);\n}\nHang;\n', limit=5)
        after = self.add('"after the hang\\n";\n')
        self.wait(hang, 60, "running")
        self.back()     # The second processor sees that the clock stands still
        self.check(hang, "the computer hung or restarted", "", 120)
        self.check(after, "ok", "after the hang")
        t = time.time()
        bad = [self.add(f'"{n}\\n";\nDbg;\n', limit=2) for n in range(3)]
        good = self.add('"good\\n";\n')
        for n in bad:
            self.wait(n, 60, "running")
            self.back()
            self.check(n, "the computer hung or restarted", "", 120)
        self.say(True, f"three times out of the debugger by itself ({time.time() - t:.0f} s)")
        time.sleep(20)
        r = self.rep()
        self.say("Several jobs in a row" in r and worker.load(worker.HOME / "jobs" / str(good))["state"] == "waiting", "after three crashes it stops", r)
        self.told("Stopped: Several jobs in a row")
        self.g.ask("WkSwitch(ON);")
        self.check(good, "ok", "good")
        n = worker.add([], kind="restart")
        again = self.add('"up %d\\n",tS<60;\n')
        self.wait(n, 60, "running")
        self.back()
        self.check(n, "ok", "", 120)
        self.check(again, "ok", "up 1")
        self.g.ask("wk.sum_at=cnts.jiffies-601*JIFFY_FREQ;")
        time.sleep(4)
        log = self.g.log()
        self.say("Test worker: on" in log and f"The last one was {again}" in log, "start and jobs are in the log", log)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("image", type=Path)
    p.add_argument("--inject", action="store_true")
    p.add_argument("--only", default="off,kinds,soak,ring3,asks,asksfree,log,page,switch,refuse,debugger,record,crash")
    a = p.parse_args()
    began = time.time()
    t = Tests(a)
    parts = a.only.replace("+", ",").split(",")
    try:
        if "off" in parts:
            t.off()
        t.serve()
        for part in parts:
            if part != "off":
                getattr(t, part)()
    except Exception as e:  # noqa: BLE001
        t.say(False, f"{type(e).__name__}: {e}")
        t.g.shot("end")
    finally:
        t.g.stop()
    print(f"{t.failed} failed" if t.failed else "all passed", f"in {time.time() - began:.0f} s - {FOLDER}")
    return t.failed


if __name__ == "__main__":
    sys.exit(bool(main()))
