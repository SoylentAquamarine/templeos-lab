#!/usr/bin/env python3
"""The terminals, as a person opens them, in QEMU: python3 -B tools/tests/term_vm.py IMAGE [--src]
--src: the files in SRC from this checkout instead of the image's.

Every way to open one (Ctrl-Alt-T, the Start menu, a new tab) must give a command line in ring 3. The one
with full rights must ask first, with No in front, and look different. Keys go in through QEMU's monitor;
a task in the guest writes down which window is in front and what it says.
"""
import re
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.qtype import key  # noqa: E402
from tools.tests import log_vm as lv, slot_vm as sv  # noqa: E402

SRC = ("System/Adam/AutoComplete/ACFill.HC", "System/Adam/AutoComplete/ACTask.HC", "System/Adam/Develop.HC",
       "System/Adam/DolDoc/DocPopUp.HC", "System/Adam/DolDoc/DocTerm.HC", "System/Adam/WinTabs.HC",
       "System/Desktop/Classic.HC", "System/Ring3/Host.HC", "System/Ring3/AskRead.HC", "System/Ring3/Term.HC", "System/Ring3/ShellLib.HC",
       "System/Ring3/ShellLoop.HC")
SPY = r"""
#define TM_DO "C:/Home/Ring3/Files/CommandLine/DO.TXT"
U0 TmOutput()
{//What the development window's Output tab says
  I64 i,size;
  U8 *st;
  for (i=0;i<wt_n;i++)
    if (TaskValidate(wt[i].task) && !StrCmp(wt[i].task->task_title,"Output") && DocPut(wt[i].task)) {
      st=DocSave(DocPut(wt[i].task),&size);
      FileWrite("::/Home/DEVOUT.TXT",st,size);
      Free(st);
    }
}

U0 TmSpy(I64)
{//Which window is in front, and its text. Only when something changed
  CTask *t;
  CDoc *doc;
  U8 *st,*res,*old=StrNew("");
  I64 size,r3;
  while (TRUE) {
    st=NULL;
    t=sys_focus_task;
    if (FileFind(TM_DO)) {	//Typed in a terminal: FileWrite. What is written from outside isn't seen here
      st=FileRead(TM_DO);
      Del(TM_DO,,,FALSE);
      if (!StrCmp(st,"tab")) Spawn(&WTNew,t,"Tab");	//As a click on the +
      else if (!StrCmp(st,"out")) TmOutput;
      else PopUpFile(st,FALSE);		//As F5 in Files
      Free(st);
      st=NULL;
      Sleep(1000);
    }
    try
      if (TaskValidate(t) && (doc=DocPut(t))) {
	st=DocSave(doc,&size);
	r3=0;
	if (t->r3_proc) r3=1;
	res=MStrPrint("%d|%d|%d|%d|%s\n%s\nEND",t->task_num,r3,t->text_attr,Bt(&t->task_flags,TASKf_CMD_LINE_PMT),t->task_title,st);
	if (StrCmp(res,old)) FileWrite("::/Home/SPY.TXT",res,StrLen(res));
	Free(old);
	old=res;
      }
    catch
      Fs->catch_except=TRUE;
    Free(st);
    Sleep(150);
  }
}
Spawn(&TmSpy,NULL,"Spy");
while (!desktop_drawn) Sleep(100);
Sleep(2500);
FileWrite("::/Home/UP.TXT","x",1);
"""
YELLOW_BLACK = 14*16
PROGRAMS = {
    "Home/Plain.HC": b'U0 Tell()\n{\n  U8 *s;\n  "plain in ring 3: %d\\n",R3Sys(R3S_TIME)>0;\n  s=GetStr("name:");\n  "so %s\\n",s;\n}\nTell;\n',
    "Home/Exe.HC": b'#exe {FileWrite("::/Home/EXE.TXT","ran",3);}\n"exe program\\n";\n',
    "Home/Miss.HC": b'"before\\n";\nDocSave(DocPut);\nFileWrite("::/Home/MISS.TXT","ran",3);\n',
    "Home/Wrong.HC": b'"before\\n";\nthis is wrong;\n',
    "System/SysT.HC": b'"system in ring %d\\n",3*(Fs->r3_proc!=NULL);\n',
    "Home/DevT.HC": b'"dev in ring 3: %d\\n",R3Sys(R3S_TIME)>0;\n',
    "Home/DevW.HC": b'"x";\nwrong here;\n',
    "Home/Look.HC": b'U8 *b=FileRead("Data1.TXT");\n"got %d\\n",b!=NULL;\nFileWrite("Out.TXT","x",1);\n',
    "Home/Data1.TXT": b"data",
    "Home/Look2.HC": b'"got %d\\n",FileFind("Q:/No$ID,2$.TXT");\n',
    "Home/Endless.HC": b'I64 i=0;\n"going on\\n";\nwhile (TRUE) i++;\n',
    "Games/BadG.HC": b'#exe {FileWrite("::/Home/GAME.TXT","ran",3);}\nDocSave(DocPut);\nFileWrite("::/Home/GAME.TXT","ran",3);\n',
    "Games/BadH.HC": b'"game here\\n";\nDocSave(DocPut);\nFileWrite("::/Home/GAME.TXT","ran",3);\n',
    "Home/Ring3/Files/Evil/Evil.HC": b'"evil here\\n";\nDocSave(DocPut);\nFileWrite("::/Home/EVIL.TXT","ran",3);\n',
    "Home/Ring3/Files/Evil/Evil2.HC": b'#exe {FileWrite("::/Home/EVIL.TXT","ran",3);}\n"evil here\\n";\n',
    "etc/Develop.TXT": b"C:/Home/DevT.HC\n*no file list\n",
}


class Front:
    """What is in front."""
    def __init__(self, text):
        head, _, body = text[:-4].partition("\n")
        num, r3, attr, prompt, self.title = head.split("|", 4)
        self.num, self.r3, self.attr, self.prompt = int(num), r3 == "1", int(attr), prompt == "1"
        self.raw = body
        text = re.sub(r'(?<!\$)\$(?:MA,(?:T=)?|LK,|TX,|TX\+CX,)"([^"]*)"(?:[^$"]|"[^"]*")*\$', r"\1", body)
        self.text = re.sub(r"(?<!\$)\$[A-Z][^$\n]*\$(?!\$)", "", text)
        self.asks = "with full rights, without walls" in self.text


class Terms(lv.VM):
    def front(self):
        for _ in range(20):
            self.wait(.3)
            text = self.text("Home/SPY.TXT")
            if text.endswith("\nEND"):
                return Front(text)
        return Front("0|0|0|0|nothing\n\nEND")

    def until(self, what, seconds=25):
        end = time.time() + seconds
        while True:
            f = self.front()
            if what(f) or time.time() > end:
                return f

    def press(self, *names):
        for name in names:
            self.say("sendkey " + name)
            time.sleep(.3)

    def type(self, text):
        for ch in text:
            self.say("sendkey " + key(ch))
            time.sleep(.08)

    def do(self, what):
        """Let the guest's task do something; typed in the usual terminal in front."""
        self.type(f'FileWrite("C:/Home/Ring3/Files/CommandLine/DO.TXT","{what}",{len(what)});\n')

    def line(self, text, want, seconds=25):
        """Type a line; the window's text behind it, once WANT is there and the prompt is back."""
        before = len(self.front().text)
        self.type(text + "\n")
        f = self.until(lambda f: want in f.text[before:] and f.prompt, seconds)
        return f.text[before:]


def programs(vm, say, usual):
    """F5 and Run on programs that aren't the system's."""
    def run(name, what):
        if not usual(vm.until(usual, 4)):
            vm.press("ctrl-alt-t")
            vm.until(usual)
        old = vm.front().num
        vm.do(name)
        return vm.until(lambda f: f.num != old and what(f), 30)
    f = run("C:/Home/Plain.HC", lambda f: "name:" in f.text)
    say(f.r3 and "plain in ring 3: 1" in f.text and "It looked for" not in f.text, "a person's program runs in ring 3, without a question", f)
    vm.type("Bo\n")
    f = vm.until(lambda f: "so Bo" in f.text)
    say("so Bo" in f.text, "and gets what is typed", f)
    vm.press("shift-esc")
    vm.wait(2)
    f = run("C:/Home/Exe.HC", lambda f: f.asks)
    say(f.asks, "#exe in a source: a question", f)
    vm.press("ret")
    vm.wait(3)
    f = vm.front()
    say(not vm.text("Home/EXE.TXT") and "exe program" not in f.text, "no: nothing of it ran", f)
    vm.press("shift-esc")
    vm.wait(2)
    f = run("C:/Home/Exe.HC", lambda f: f.asks)
    vm.wait(1.5)
    vm.press("right", "ret")
    f = vm.until(lambda f: "exe program" in f.text)
    say("exe program" in f.text and vm.text("Home/EXE.TXT") == "ran", "yes: it runs with full rights", f)
    vm.press("shift-esc")
    vm.wait(2)
    f = run("C:/Home/Miss.HC", lambda f: f.asks)
    say(f.asks, "a function that ring 3 doesn't have: a question", f)
    vm.press("ret")
    vm.wait(2)
    f = vm.front()
    say("DocSave" in f.text and not vm.text("Home/MISS.TXT"), "and it says which", f)
    vm.press("shift-esc")
    vm.wait(2)
    f = run("C:/Home/Wrong.HC", lambda f: f.asks)
    vm.press("ret")
    vm.wait(2)
    f = vm.front()
    say("Wrong.HC,2" in f.raw, "a mistake: with a link to its line", f)
    vm.press("shift-esc")
    vm.wait(2)
    f = run("C:/Home/Look.HC", lambda f: "wants to read files" in f.text)
    flat = " ".join(f.text.split())
    say("Look.HC wants to read files in this folder: C:/Home If you allow it" in flat, "a file beside the program: a question", f)
    vm.wait(1.5)
    vm.say(f"screendump {vm.folder}/ask.ppm")
    vm.press("ret")
    f = vm.until(lambda f: "got " in f.text and f.prompt)
    flat = " ".join(f.text.split())
    say("got 0" in flat and "It looked for Data1.TXT and didn't find it." in flat and "There is one here: C:/Home/Data1.TXT" in flat
        and "its own folder: C:/Home/Ring3/Files/Home-Look.HC" in flat and "What it wrote is in C:/Home/Ring3/Files/Home-Look.HC" in flat and not f.asks,
        "a file elsewhere that it can't see: where it looked, and how to go on", f)
    vm.press("shift-esc")
    vm.wait(2)
    f = run("C:/Home/Look2.HC", lambda f: "got " in f.text and f.prompt)
    say("It looked for Q:/No$$ID,2$$.TXT" in f.text and "There is one" not in f.text, "one on a drive that isn't there", f)
    vm.press("shift-esc")
    vm.wait(2)
    f = run("C:/Home/Endless.HC", lambda f: "going on" in f.text)
    vm.wait(2)
    going = vm.front().r3
    vm.press("ctrl-alt-c")
    f = vm.until(lambda f: f.prompt and not f.r3, 15)
    say(going and f.prompt and not f.r3 and not f.asks and "going on" in f.text, "Ctrl-Alt-C ends one without an end, and nothing is asked", f)
    vm.type("6*7;\n")
    f = vm.until(lambda f: "=42" in f.text, 15)
    say("=42" in f.text, "and its window goes on", f)
    vm.press("shift-esc")
    vm.wait(2)
    for name, mark, what in (("C:/Games/BadG.HC", "Home/GAME.TXT", "a game with #exe"),
                             ("C:/Games/BadH.HC", "Home/GAME.TXT", "a game that ring 3 can't run"),
                             ("C:/Home/Ring3/Files/Evil/Evil.HC", "Home/EVIL.TXT", "a file that a ring 3 program wrote"),
                             ("C:/Home/Ring3/Files/Evil/Evil2.HC", "Home/EVIL.TXT", "the same with #exe")):
        f = run(name, lambda f: f.asks or f.prompt and not f.r3)
        vm.wait(3)
        g = vm.front()
        say(not f.asks and not g.asks and g.prompt and not vm.text(mark) and not vm.until(lambda f: f.asks, 3).asks,
            what + ": never the question, and it did nothing", g)
        vm.press("shift-esc")
        vm.wait(2)
    f = run("C:/System/SysT.HC", lambda f: "system in ring" in f.text)
    say("system in ring 0" in f.text, "a source of the system runs as before", f)
    vm.press("shift-esc")
    vm.wait(2)
    vm.press("ctrl-alt-t")
    f = vm.until(usual)
    vm.type("Develop;\n")
    f = vm.until(lambda f: "dev in ring" in f.text)
    vm.wait(3)
    vm.press("f5")
    vm.wait(5)
    vm.press("ctrl-alt-t")
    vm.until(usual)
    vm.do("out")
    vm.wait(20, lambda: vm.text("Home/DEVOUT.TXT"))
    out = vm.text("Home/DEVOUT.TXT")
    say("dev in ring 3: 1" in out, "F5 in the development window: ring 3: " + repr(out[-200:]), f)
    vm.say(f"screendump {vm.folder}/develop.ppm")
    vm.wait(1)


def main():
    image = Path(sys.argv[1]).resolve()
    vm, failed = Terms(image, "term", SPY), 0
    if "--src" in sys.argv:
        for f in SRC:
            sv.run("mdel", "-i", vm.c, f"::/{f}.Z", ok=False)
            vm.write(f, (ROOT / "src" / f).read_bytes())
    sv.run("mmd", "-i", vm.c, "::/Home/Docs")
    for folder in ("Home/Ring3", "Home/Ring3/Files", "Home/Ring3/Files/Evil"):
        sv.run("mmd", "-i", vm.c, "::/" + folder, ok=False)
    for name, data in PROGRAMS.items():
        vm.write(name, data)

    def say(ok, what, f=None):
        nonlocal failed
        failed += not ok
        print("ok  " if ok else "FAIL", what, flush=True)
        if not ok and f:
            print(f"      {f.title!r} r3={f.r3} attr={f.attr} prompt={f.prompt}\n      " + f.text[-700:].replace("\n", "\n      "))
            vm.say(f"screendump {vm.folder}/fail{failed}.ppm")

    usual = lambda f: f.title == "Calico C Shell" and f.r3 and f.prompt  # noqa: E731
    full = lambda f: f.title == "Calico C Shell with full rights" and not f.r3 and f.attr == YELLOW_BLACK and f.prompt  # noqa: E731
    vm.start()
    try:
        if not vm.wait(120, lambda: vm.text("Home/UP.TXT")):
            print("FAIL the desktop didn't come")
            return 1
        vm.wait(8)
        vm.press("ctrl-alt-t")
        f = first = vm.until(usual)
        say(usual(f), "Ctrl-Alt-T opens the usual terminal, in ring 3", f)
        say("Docs" in f.text, "with what is in the folder")
        say("=42" in vm.line("6*7;", "=42"), "6*7;")
        vm.line('FileWrite("C:/RAN1.TXT","yes",3);', "ans=")
        say(not vm.text("RAN1.TXT"), "it can't write where the system is")
        vm.type('FileWrite("C:/Home/Docs/Wall.DD","doc",3);\n')
        wants = lambda f: f.title == "Permission" and "wants to write this file" in f.text and "C:/Home/Docs/Wall.DD" in f.text  # noqa: E731
        f = vm.until(wants)
        say(wants(f), "elsewhere it asks", f)
        say(not vm.text("Home/Docs/Wall.DD"), "and nothing is written before the answer")
        vm.wait(1.5)
        vm.press("right", "ret")
        vm.until(usual)
        vm.wait(3)
        say(vm.text("Home/Docs/Wall.DD") == "doc" and "Docs/Wall.DD" in vm.text("etc/Walled.TXT"), "and what it wrote is marked: shown as plain text only", vm.front())
        vm.line('Cd("Docs");', "=1")
        vm.type("TermFull;\n")
        f = vm.until(lambda f: f.asks)
        say(f.asks and "No" in f.raw, "TermFull; asks", f)
        vm.press("ret")
        f = vm.until(lambda f: not f.asks)
        vm.wait(2)
        f = vm.front()
        say(not full(f), "Enter at once means no", f)
        vm.press("ctrl-alt-shift-t")
        f = vm.until(lambda f: f.asks)
        say(f.asks, "Ctrl-Alt-Shift-T asks", f)
        vm.wait(1.5)
        vm.press("right", "ret")
        f = vm.until(full)
        say(full(f), "a yes opens one in ring 0 with another title and color", f)
        say("=42" in vm.line("6*7;", "=42"), "6*7; there")
        vm.line('FileWrite("C:/Home/RAN.TXT","yes",3);', "ans=")
        say(vm.text("Home/RAN.TXT") == "yes", "it may write where it likes")
        vm.press("shift-esc")
        f = vm.until(lambda f: not full(f))
        say(not full(f), "Shift-Esc closes it", f)
        # The Start menu. Up from nothing: the first line, then Shut Down, Command Prompt, Help, System,
        # Control Panel, Development
        vm.press("meta_l", "up", "up", "up", "ret")
        f = vm.until(lambda f: f.title == "Command Prompt")
        say(f.title == "Command Prompt", "Start > Command Prompt", f)
        vm.wait(2)
        vm.press("shift-esc")
        vm.until(lambda f: f.title != "Command Prompt")
        vm.press("meta_l", "up", "up", "up", "up", "up", "up", "up", "right", "down", "ret")
        f = menu = vm.until(lambda f: usual(f) and f.num != first.num)
        say(usual(f) and f.num != first.num, "Start > Development > Calico C Shell: in ring 3", f)
        vm.line('Cd("Docs");', "=1")
        vm.do("tab")
        f = vm.until(lambda f: usual(f) and f.num != menu.num)
        say(usual(f) and f.num != menu.num and "C:/Home/Docs>" in f.text, "a new tab: in ring 3, in the same folder", f)
        vm.type("exit\n")
        f = vm.until(lambda g: g.num != f.num)
        say(f.num == menu.num, "exit closes only that tab", f)
        vm.press("shift-esc")
        f = vm.until(lambda g: g.num != menu.num)
        say(f.num != menu.num, "Shift-Esc closes the usual one", f)
        vm.press("meta_l", "up", "up", "up", "up", "up", "right", "up", "ret")
        f = vm.until(lambda f: f.asks)
        say(f.asks, "Start > System > Calico C Shell, full rights, asks", f)
        vm.wait(1.5)
        vm.press("ret")
        f = vm.until(lambda f: not f.asks)
        vm.wait(2)
        f = vm.front()
        say(f.title != "Calico C Shell with full rights", "and no closes it", f)
        if "--short" not in sys.argv:
            programs(vm, say, usual)
    finally:
        vm.stop()
    print(f"{failed} failed" if failed else "all passed")
    return failed


if __name__ == "__main__":
    sys.exit(bool(main()))
