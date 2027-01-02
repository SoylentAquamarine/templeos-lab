#!/usr/bin/env python3
"""The start of a computer with accounts, and of one without, in QEMU: python3 -B tools/tests/login_vm.py IMAGE [--src] [PART...]

none     no list of people: nothing of the accounts is loaded, no file is made, and the desktop comes as ever
auto     somebody logs in by itself
login    the login screen: no key gets past it, a wrong password doesn't, the right one does. Then a user who wants full
         rights needs an administrator's password. Pictures in build/login
damaged  both files and both copies are damaged: nobody gets in. Repaired while it waits, somebody does
lost     the whole etc folder is gone: the mark says that there were accounts
broken   what asks for the password can't be compiled: nobody gets in
killed   the login screen's task is ended: it comes again, and nobody is in
users    Settings > Users, by keys: the first account on a computer without any, then a user, a new password and a removal.
         Pictures in build/login/users
text     the Command Prompt at the start (2) and safe mode (3) ask for anybody's password, the Calico C Shell (4, and what is
         behind the Command Prompt) for an administrator's. Pictures in build/login
nostart  the file that starts the Command Prompt can't be compiled: the command line that is left asks too
dev      the switch for development mode: nobody is asked. Nothing but the right file means on
time     without accounts, is the start as long as without our lines in Once.HC? Six starts each
"""
import re
import shutil
import statistics
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.qtype import key  # noqa: E402
from tools.tests import kern_vm as kv, safe_vm, slot_vm as sv  # noqa: E402

SALT = "000102030405060708090A0B0C0D0E0F"
# "x" and "cat nap", with 8 KiB and one round (made with OpenSSL's Argon2id and Python's BLAKE2b)
HASHES = {"x": "9B43798FF6124B0C784902409FC8BA1D1E0026649D88FF77175C81959A111CA4", "cat nap": "7D12125B10DAB115E85D91A64C0969B15076613CB6F423EE1B4C504CA3031386"}
USERS = b"CalicOS users 1\nnext 3\nauto %d\nuser 1 administrator on Steve Steve\nuser 2 user on Ann Ann\nsum by-hand\n"
SECRETS = ("CalicOS secrets 1\n" + "".join(f"secret {i} argon2id 8 1 0 {SALT} {HASHES[p]}\n" for i, p in
                                         ((1, "x"), (2, "cat nap"))) + "sum by-hand\n").encode()
BAD = b"\x01\x02 nothing\n"
WATCH = kv.COMMON + r'''
I64 g_ans=0,g_told=0;
I64 *GV(U8 *name)
{
  CHashGlblVar *v=HashFind(name,adam_task->hash_table,HTT_GLBL_VAR);
  if (!v) return NULL;
  return v->data_addr;
}
I64 Val(U8 *name)
{
  I64 *p=GV(name);
  if (!p) return -1;
  return *p;
}
I64 Terms()
{//Terminals and the like: everything with a window that takes lines
  CTask *t=adam_task->next_task;
  I64 n=0;
  while (t!=adam_task) {
    if (StrMatch("erminal",t->task_title) || StrMatch("C Shell",t->task_title) || StrMatch("Help",t->task_title) || StrMatch("Cmd",t->task_name)) n++;
    t=t->next_task;
  }
  return n;
}
U0 Watch(I64)
{
  U8 *st,*old=StrNew("");
  I64 n=0,t=0,*who;
  Say("BEGIN");
  while (TRUE) {
    st=MStrPrint("who=%d on=%d desk=%d drawn=%d hold=%d terms=%d ans=%d loaded=%d seen=%d asks=%d cmd=%d",Val("acct_who"),
	  acct_on!=0,Val("wmTopDraw")!=0,desktop_drawn!=0,*KVar("sys_key_hold"),Terms,g_ans,
	  HashFind("AcctCheck",adam_task->hash_table,HTT_FUN)!=NULL,Val("acct_login_seen")&255,Val("acct_asking"),
	  Val("cmdp_drawn")&255);
    if (StrCmp(st,old)) {
      Say("%s jiffies=%d",st,cnts.jiffies);
      Free(old);
      old=st;
    } else Free(st);
    if (!(n++%10)) Say("beat %d",n/10);
    Sleep(100);
    who=GV("acct_who");
    if (who && *who==2 && Val("wmTopDraw") && ++t==40 && !g_told) {
      g_told=1;
      User("g_ans=10+FullRightsAsk(\"the first question\");g_ans=20+FullRightsAsk(\"the second question\");\n");
    }
EXTRA
  }
}
Spawn(&Watch,NULL,"Watch");
'''
MEND = r'''
    if (cnts.jiffies>45*JIFFY_FREQ && !g_told) {
      g_told=1;
      Copy("C:/Home/Good1.TXT","C:/etc/users.txt");
      Copy("C:/Home/Good2.TXT","C:/etc/secrets.txt");
      Say("repaired");
    }
'''
KILL = r'''
    if (Val("acct_login_seen")&255==1 && ++g_told==30) {
      Kill(*GV("acct_login_task"));
      Say("killed");
    }
'''
USERS_WINDOW = r'''
    if (Val("wmTopDraw") && desktop_drawn && ++g_told==30) {
      User("#include \"::/System/Accounts/MakeAccounts\";;Adam(\"#include \\\"::/System/Accounts/Users\\\";\");;g_ans=1;AcctUsersOpen(0);\n");
    }
'''
bad = 0
bring = False


def check(ok, what):
    global bad
    print(("  ok   " if ok else "  FAIL ") + what)
    sys.stdout.flush()
    bad += not ok


class Machine:
    firmware = "uefi"
    screen, menu = safe_vm.Safe.screen, safe_vm.Safe.menu

    def __init__(self, image, name, files, extra="", lines=True):
        self.dir = ROOT / "build/login" / name
        shutil.rmtree(self.dir, ignore_errors=True)
        self.dir.mkdir(parents=True)
        self.raw, self.port = self.dir / "d.raw", self.dir / "port.txt"
        sv.tagged(image, self.raw)
        self.c = f"{self.raw}@@{sv.C*512}"
        once = self.read("System/StartUp/Once.HC")
        if bring:  # The sources of this tree instead of the image's, to try something without a build
            files = {**{f"System/Accounts/{f.name}": f.read_bytes() for f in (ROOT / "src/System/Accounts").glob("*.HC")}, **files}
            once = (ROOT / "src/System/StartUp/Once.HC").read_bytes()
            files = {"System/StartUp/CmdStart.HC": (ROOT / "src/System/StartUp/CmdStart.HC").read_bytes(), **files}
        hook = b"switch (sys_boot_blk) {"
        assert once.count(hook) == 1 and b"OnceAccounts" in once, "Once.HC has changed, or the image is too old"
        if not lines:  # As it was before there were accounts
            a, b = once.index(b"//Accounts (docs/PROTECTION.md)"), once.index(b"//Boot menu digit")
            once = (once[:a] + once[b:]).replace(
                once[once.index(b"    if (once_accounts) {\n"):once.index(b"    try\n      ExeFile(\"::/System/Desktop/Classic")], b"")
            assert b"ccounts" not in once
        sv.run("mmd", "-i", self.c, "::/etc", ok=False)
        for f, data in {**files, "Home/W.HC": WATCH.replace("EXTRA", extra).encode(),
                        "System/StartUp/Once.HC": once.replace(hook, b'Adam("#include \\"::/Home/W\\";");\n' + hook)}.items():
            sv.run("mcopy", "-o", "-i", self.c, "-", "::/" + f, data=data)
        shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", self.dir / "v.fd")
        self.vm = subprocess.Popen(
            ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "1024", "-nic", "none", "-display", "none",
             "-monitor", "stdio", "-serial", f"file:{self.dir}/serial", "-debugcon", f"file:{self.port}", "-global", "isa-debugcon.iobase=0xe9",
             "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
             "-drive", f"if=pflash,format=raw,cache=unsafe,file={self.dir}/v.fd",
             "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={self.raw}", "-device", "ide-hd,drive=d,bus=ide.0"],
            stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)

    def read(self, name):
        return sv.run("mtype", "-i", self.c, "::/" + name, ok=False)

    def say(self, text):
        self.vm.stdin.write(text.encode() + b"\n")
        self.vm.stdin.flush()

    def lines(self):
        text = self.port.read_text("latin-1") if self.port.exists() else ""
        at = text.find("BEGIN\n")
        return text[at:].split("\n")[:-1] if at >= 0 else []

    def state(self):
        for x in reversed(self.lines()):
            if x.startswith("who="):
                return {k: int(v) for k, v in re.findall(r"(\w+)=(-?\d+)", x)}
        return {}

    def beat(self):
        return max([int(x[5:]) for x in self.lines() if x.startswith("beat ")], default=0)

    def until(self, what, seconds):
        """Wait for a state. QEMU misses finished disk reads on some PCs unless it is spoken to."""
        end = time.time() + seconds
        while time.time() < end and self.vm.poll() is None:
            s = self.state()
            if s and what(s):
                return True
            self.say("info status")
            time.sleep(.2)
        return False

    def keys(self, *names, wait=.15):
        for n in names:
            self.say("sendkey " + n)
            time.sleep(wait)

    def type(self, text):
        self.keys(*(key(ch) for ch in text), "ret")

    def choose(self, digit):
        """A number in the start menu."""
        end = time.time() + 60
        while not self.menu() and time.time() < end:
            time.sleep(.3)
        time.sleep(1)
        while self.menu() and time.time() < end:
            self.keys(digit, wait=1)

    def wrote(self, line, name):
        """Does a command line with full rights run this?"""
        self.type(line)
        time.sleep(3)
        return bool(self.read(name))

    def picture(self, name):
        self.say(f"screendump {self.dir}/{name}.ppm")
        time.sleep(.7)

    def errors(self):
        return [x[:250] for x in self.read("Logs/System.log").decode("latin-1").split("\n") if "Compile error" in x]

    def stop(self):
        self.picture("end")
        self.vm.kill()
        self.vm.wait()
        for x in self.errors():
            print("  " + x)
        self.raw.unlink()


def good(auto=0):
    return {"etc/users.txt": USERS % auto, "etc/secrets.txt": SECRETS}


def outside(m, what):
    s = m.state()
    check(s.get("who") == 0 and not s.get("desk"), f"{what}: nobody is in, no desktop ({s.get('who')}, {s.get('desk')})")


def none(image):
    m = Machine(image, "none", {})
    check(m.until(lambda s: s["desk"] and s["drawn"], 90), "the desktop comes")
    time.sleep(3)
    s = m.state()
    check(s.get("loaded") == 0 and s.get("on") == 0 and s.get("hold") == 0, f"nothing of the accounts is there {s}")
    names = sv.run("mdir", "-b", "-i", m.c, "::/etc", ok=False).decode() + sv.run("mdir", "-b", "-i", m.c, "::/", ok=False).decode()
    check("users" not in names and "secrets" not in names and "Accounts.TXT" not in names, "and no file of them")
    m.stop()


def auto(image):
    m = Machine(image, "auto", good(1))
    check(m.until(lambda s: s["who"] == 1 and s["desk"], 90), "Steve is logged in by itself, and the desktop is there")
    s = m.state()
    check(s.get("hold") == 0 and s.get("on") == 1, "the keys are free")
    time.sleep(2)
    check(b"sum by-hand" not in m.read("etc/users.txt") and m.read("etc/users.txt") == m.read("etc/users.bak"), "the copies were made")
    check(m.read("Accounts.TXT") != b"", "and the mark")
    m.stop()


def login(image):
    m = Machine(image, "login", good())
    check(m.until(lambda s: s["seen"] == 1 and s["drawn"], 90), "the login screen")
    time.sleep(1)
    m.picture("1-login")
    before = m.state().get("terms")
    for k in ("ctrl-alt-t", "ctrl-alt-shift-t", "ctrl-alt-esc", "ctrl-alt-l", "ctrl-alt-c", "ctrl-alt-x", "ctrl-alt-d", "ctrl-alt-n",
              "ctrl-alt-tab", "ctrl-tab", "f1", "f5", "shift-esc", "esc", "ctrl-m", "ctrl-e", "meta_l", "ret", "ctrl-alt-a", "ctrl-alt-v"):
        beat = m.beat()
        m.keys(k, wait=.8)
        s = m.state()
        if s.get("who") or s.get("desk") or s.get("terms") != before or not m.until(lambda _: m.beat() > beat, 5):
            check(False, f"{k}: {before} {s}")
            m.picture("key-" + k)
            before = s.get("terms")
    outside(m, "after 20 keys that do something elsewhere")
    m.say("mouse_move -2000 -2000")
    for x, y in ((5, 5), (300, 0), (0, 200), (300, 0)):
        m.say(f"mouse_move {x} {y}")
        for b in (1, 0, 4, 0):
            m.say(f"mouse_button {b}")
            time.sleep(.1)
    outside(m, "after clicks")
    m.type("y")
    time.sleep(2)
    outside(m, "a wrong password")
    m.picture("2-wrong")
    m.type("cat nap")
    time.sleep(2)
    outside(m, "another person's password")
    m.keys("down")
    m.type("cat nap")
    check(m.until(lambda s: s["who"] == 2, 10), "Ann is in with hers")
    check(m.until(lambda s: s["desk"] and s["hold"] == 2, 60), "and the desktop comes")    # 2: all keys but the debugger's
    time.sleep(7)
    m.picture("3-question")
    m.keys("right", wait=.5)
    m.keys("ret", wait=2)
    m.picture("4-administrator")
    m.type("cat nap")
    time.sleep(2)
    check(m.state().get("ans") == 0, "full rights: her own password isn't enough")
    m.type("x")
    check(m.until(lambda s: s["ans"] == 11, 10), f"Steve's is {m.state().get('ans')}")
    check(m.state().get("who") == 2, "and she is still the one who is logged in")
    time.sleep(2)
    m.keys("right", wait=.5)
    m.keys("ret", wait=2)
    m.keys("esc")
    check(m.until(lambda s: s["ans"] == 20, 10), f"the next time he is asked again, and Esc is a no {m.state().get('ans')}")
    check(m.state().get("hold") == 2, "the key of the debugger is off")
    beat = m.beat()
    m.keys("ctrl-alt-d", wait=1)
    check(m.until(lambda _: m.beat() > beat + 1, 8), "Ctrl-Alt-D stops nothing")
    m.keys("ctrl-alt-l", wait=2)
    check(m.state().get("asks") == 2, "the console asks for an administrator")
    m.keys("esc", wait=1)
    check(m.until(lambda s: s["asks"] == 0, 5), "and Esc reaches that question: the keyboard isn't held up by it")
    log, end = b"", time.time() + 40  # The log is written now and then
    while b"Steve allowed" not in log and time.time() < end:
        m.say("info status")
        time.sleep(1)
        log = m.read("Logs/Security.log") + m.read("Logs/System.log")
    check(b"Steve allowed" in log and b"cat nap" not in log, "the log names him, and no password")
    m.keys("ctrl-alt-t", wait=2)     # Behind walls, so nobody is asked
    check(m.state().get("terms", 0) > 0, "Ctrl-Alt-T works again")
    m.stop()


def damaged(image):
    m = Machine(image, "damaged", {**{f"etc/{n}": BAD for n in ("users.txt", "users.bak", "secrets.txt", "secrets.bak")},
                                   "Home/Good1.TXT": USERS % 0, "Home/Good2.TXT": SECRETS}, MEND)
    check(m.until(lambda s: s["seen"] == 1 and s["drawn"], 90), "the login screen")
    time.sleep(1)
    m.picture("1")
    m.type("x")
    m.type("")
    time.sleep(1)
    outside(m, "all four damaged")
    end = time.time() + 90
    while "repaired" not in m.lines() and time.time() < end:
        m.say("info status")
        time.sleep(.3)
    outside(m, "before that")
    time.sleep(8)
    m.type("x")
    check(m.until(lambda s: s["who"] == 1 and s["desk"], 30), "repaired while it waits: Steve gets in")
    m.stop()


def lost(image):
    m = Machine(image, "lost", {"Accounts.TXT": b"x"})
    check(m.until(lambda s: s["seen"] == 1 and s["drawn"], 90), "the login screen")
    m.type("x")
    time.sleep(2)
    outside(m, "no list, but the mark")
    m.stop()


def broken(image):
    m = Machine(image, "broken", {**good(1), "System/Accounts/Who.HC": b"U0 Broken( {\n"})
    m.until(lambda s: s["desk"], 45)
    m.keys("ctrl-alt-t", "ret", wait=1)
    s = m.state()
    check(s.get("on") == 1 and not s.get("desk") and s.get("hold") == 1, f"no desktop, and the keys are held {s}")
    m.stop()


def killed(image):
    m = Machine(image, "killed", good(), KILL)
    check(m.until(lambda s: s["seen"] == 1 and s["drawn"], 90), "the login screen")
    end = time.time() + 20
    while "killed" not in m.lines() and time.time() < end:
        m.say("info status")
        time.sleep(.3)
    time.sleep(3)
    outside(m, "its task was ended")
    m.type("x")
    check(m.until(lambda s: s["who"] == 1 and s["desk"], 40), "it came again, and Steve gets in")
    m.stop()


def users(image):
    m = Machine(image, "users", {}, USERS_WINDOW)
    check(m.until(lambda s: s["desk"] and s["drawn"] and s["ans"] == 1, 90), "the desktop, and the window is called")
    time.sleep(4)
    m.picture("1-none")

    def choose(n):
        m.keys(*["down"] * n, "spc")
        time.sleep(1.5)
    choose(1)
    m.type("Bob")
    time.sleep(1)
    m.picture("2-password")
    for text in ("seven77", "one 12345", "two 12345", "one 12345"):  # Too short, then not the same: both again
        m.type(text)
    check(m.read("etc/users.txt") == b"", "two different passwords make no account")
    m.keys("esc", wait=1.5)
    check(m.read("etc/users.txt") == b"", "and Esc makes none")
    choose(1)
    m.type("Bob")
    time.sleep(1)
    m.type("one 12345")
    m.type("one 12345")
    check(m.until(lambda s: s["who"] == 1 and s["on"], 15), "Bob is the first, and logged in")
    time.sleep(2)
    m.picture("3-bob")

    def has(text, name="users", what=""):
        end = time.time() + 15
        while time.time() < end and text not in m.read(f"etc/{name}.txt"):
            m.say("info status")
            time.sleep(.5)
        check(text in m.read(f"etc/{name}.txt"), what)
    has(b"user 1 administrator on Bob Bob", what="he is an administrator")
    choose(2)  # Close, Bob, Add somebody, My password
    m.type("Ann")
    time.sleep(1)
    m.type("two 12345")
    m.type("two 12345")
    has(b"user 2 user on Ann Ann", what="Ann is added, as a user")
    time.sleep(2)
    m.picture("4-ann")
    old = m.read("etc/secrets.txt")
    choose(4)  # Close, Bob, Ann, Add, My password
    m.type("two 12345")
    time.sleep(1.5)
    m.picture("5-wrong-old")
    m.type("one 12345")
    time.sleep(1.5)
    m.type("three 12345")
    m.type("three 12345")
    time.sleep(3)
    new = m.read("etc/secrets.txt")
    check([x.startswith(b"secret 1 ") for x in new.splitlines() if x not in old.splitlines() and x.startswith(b"secret")] == [True],
          "Bob's password is another one, and only his")
    choose(2)
    m.picture("6-person")
    choose(6)  # Close, password, name, administrator, off, by itself, remove
    m.picture("7-remove")
    m.keys("ret", wait=.8)  # Yes is the marked one
    time.sleep(3)
    check(b"Ann" not in m.read("etc/users.txt") and b"secret 2 " not in m.read("etc/secrets.txt"), "Ann is removed")
    check(b"user 1 administrator on Bob Bob" in m.read("etc/users.txt"), "and Bob is not")
    m.picture("8-last")
    m.stop()


SHELL = 'FileWrite("C:/Home/%s.TXT","y",1);'


def shell_asks(m, name):
    """The command line with full rights: an administrator's password, and nothing else, opens it."""
    check(m.until(lambda s: s["asks"] == 4, 30), "the Calico C Shell asks for an administrator")
    m.picture(f"{name}-shell")
    m.keys("ctrl-alt-c", "esc", "shift-esc", wait=.6)
    check(not m.wrote(SHELL % "No", "Home/No.TXT"), "what is typed isn't run")
    m.keys("esc", wait=.5)
    time.sleep(3)
    m.type("cat nap")
    time.sleep(2)
    check(m.state().get("asks") == 4, "a user's password doesn't open it")
    time.sleep(3)
    m.type("x")
    check(m.until(lambda s: s["asks"] == 0 and s["hold"] == 0 or s["who"] == 2 and s["asks"] == 0, 20), "an administrator's does")
    check(m.wrote(SHELL % "Yes", "Home/Yes.TXT"), "and then it works")


def text(image):
    m = Machine(image, "text2", good())
    m.choose("2")
    check(m.until(lambda s: s["asks"] == 1, 90), "2: the Command Prompt's start asks")
    time.sleep(1)
    m.picture("1-asks")
    for k in ("ctrl-alt-t", "ctrl-alt-c", "ctrl-alt-d", "shift-esc", "ctrl-alt-x", "f1"):
        m.keys(k, wait=.7)
    m.type("y")
    time.sleep(2)
    s = m.state()
    check(s.get("who") == 0 and s.get("asks") == 1 and s.get("cmd") in (0, 255) and s.get("terms") == 0, f"nobody is in {s}")
    m.keys("down")
    m.type("cat nap")
    check(m.until(lambda s: s["who"] == 2 and s["cmd"] == 1, 60), "Ann is in, and the prompt is there")
    time.sleep(6)
    m.type("md Made")
    time.sleep(3)
    m.picture("2-prompt")
    check(sv.run("mdir", "-i", m.c, "::/Home/Made", ok=False) != b"", "it works")
    m.type("exit")
    time.sleep(3)
    shell_asks(m, "3")
    m.stop()
    m = Machine(image, "text3", good())
    m.choose("3")
    check(m.until(lambda s: s["asks"] == 1, 90), "3: safe mode asks")
    m.type("x")
    check(m.until(lambda s: s["who"] == 1 and s["cmd"] == 1 and s["asks"] == 0, 60), "Steve is in, and isn't asked again")
    m.stop()
    m = Machine(image, "text4", good())
    m.choose("4")
    check(m.until(lambda s: s["asks"] > 0, 90), "4: safe mode with the Calico C Shell")
    shell_asks(m, "1")
    check(m.state().get("who") == 1, "and Steve is logged in")
    m.stop()
    m = Machine(image, "text2none", {})
    m.choose("2")
    check(m.until(lambda s: s["cmd"] == 1 and s["loaded"] == 0 and s["hold"] == 0, 90), "without accounts nobody is asked")
    m.stop()


def nostart(image):
    m = Machine(image, "nostart", {**good(), "System/StartUp/CmdStart.HC": b"U0 OnceCommandPrompt( this doesn't compile\n"})
    m.choose("2")
    shell_asks(m, "1")
    m.stop()


DEV = b"CalicOS development mode 1: on\n"
DEV_TRY = r'''
    if (++g_told==10) {
      U8 *dfile="C:/etc/Developer.TXT",*dline="CalicOS development mode 1: on\n",*dbad;
      Bool (*dev)();
      Bool (*put)(Bool on);
      dev=HashFind("DevMode",adam_task->hash_table,HTT_FUN)(CHashFun *)->exe_addr;
      put=HashFind("DevModePut",adam_task->hash_table,HTT_FUN)(CHashFun *)->exe_addr;
      Say("dev as it was %d",(*dev)());
      FileWrite(dfile,dline,StrLen(dline));
      Say("dev right %d",(*dev)());
      FileWrite(dfile,dline,StrLen(dline)-1);
      Say("dev short %d",(*dev)());
      FileWrite(dfile,dline,StrLen(dline)+1);
      Say("dev long %d",(*dev)());
      dbad=StrNew(dline);
      dbad[3]='X';
      FileWrite(dfile,dbad,StrLen(dbad));
      Say("dev changed %d",(*dev)());
      FileWrite(dfile,dbad,0);
      Say("dev empty %d",(*dev)());
      Say("dev put on %d",(*put)(TRUE)*10+(*dev)());
      Say("dev put off %d",(*put)(FALSE)*10+(*dev)());
      DirMk(dfile);
      Say("dev folder %d",(*dev)());
      Say("dev end");
    }
'''


def dev(image):
    m = Machine(image, "dev-on", {**good(), "etc/Developer.TXT": DEV})
    check(m.until(lambda s: s["who"] == 1 and s["desk"], 90), "on: the desktop comes, with the administrator and without a password")
    check(m.state().get("hold") == 0, "and all keys")
    m.stop()
    m = Machine(image, "dev-damaged", {**{f"etc/{n}": BAD for n in ("users.txt", "users.bak", "secrets.txt", "secrets.bak")},
                                       "etc/Developer.TXT": DEV})
    check(m.until(lambda s: s["who"] == 0 and s["on"] == 0 and s["desk"], 90), "on, and a damaged list: as without accounts")
    m.stop()
    m = Machine(image, "dev-off", {**good(), "etc/Developer.TXT": DEV.replace(b"on", b"On")}, DEV_TRY)
    check(m.until(lambda s: s["seen"] == 1 and s["drawn"], 90), "not the very same bytes: the login screen")
    m.until(lambda _: "dev end" in m.lines(), 30)
    got = [x[4:] for x in m.lines() if x.startswith("dev ")]
    check(got == ["as it was 0", "right 1", "short 0", "long 0", "changed 0", "empty 0", "put on 11", "put off 10", "folder 0", "end"], f"{got}")
    outside(m, "after all that")
    m.stop()


def start(image, name, lines):
    m = Machine(image, name, {}, lines=lines)
    m.until(lambda s: s["desk"] and s["drawn"], 120)
    took = next((int(x.rsplit("=", 1)[1]) for x in m.lines() if "desk=1 drawn=1" in x), 0)
    m.stop()
    return took


def same_time(image):
    with_lines, without = [], []
    for i in range(6):
        for lines, res in ((True, with_lines), (False, without))[::1 if i % 2 else -1]:
            res.append(start(image, "time", lines))
    a, b = statistics.median(with_lines), statistics.median(without)
    print(f"  ms to the desktop, with our lines {sorted(with_lines)}, without {sorted(without)}: {a - b:+.0f} in the middle")
    spread = max(max(x) - min(x) for x in (with_lines, without))
    check(0 not in with_lines + without and a - b <= max(100, spread), "no later than the starts differ among themselves")


def main():
    parts = {"none": none, "auto": auto, "login": login, "damaged": damaged, "lost": lost, "broken": broken, "killed": killed, "users": users,
             "text": text, "nostart": nostart, "dev": dev,
             "time": same_time}
    global bring
    image = Path(sys.argv[1]).resolve()
    bring = "--src" in sys.argv
    for name in [x for x in sys.argv[2:] if x != "--src"] or parts:
        print(name + ":")
        parts[name](image)
    print(f"FAILED: {bad}" if bad else "PASSED")
    return int(bool(bad))


if __name__ == "__main__":
    sys.exit(main())
