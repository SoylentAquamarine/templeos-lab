#!/usr/bin/env python3
"""The Command Prompt (docs/COMMAND-PROMPT.md, steps 1 and 2) in QEMU:
python3 -B tools/tests/prompt_vm.py IMAGE [lang] [fuzz] [window] [--src]

lang: every command, right and wrong, through CmdpRun (the window's own path for a typed line, without a
window): names with spaces, quotes, dollar signs, percents and semicolons, very long lines, closed files.
fuzz: 300 random lines from a fixed seed. Nothing is run, written or lost.
window: keys typed into the window: starting it from the terminal, typing, earlier lines, Tab, Ctrl-C,
/p, exit. Screen pictures are left in build/prompt-window.
Without names all of them, one after another; each takes a few minutes and they can run side by side.
--src: the files of the prompt from this checkout instead of the image's.
"""
import random
import re
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.qtype import key  # noqa: E402
from tools.tests import slot_vm as sv, ssh_guest as sg  # noqa: E402

SRC = ("System/Prompt/MakePrompt.HC", "System/Prompt/Screen.HC", "System/Prompt/Language.HC",
       "System/Prompt/Commands.HC", "System/Prompt/Window.HC", "System/Ring3/Term.HC", "System/StartUp/Once.HC")
KEYS = {"$": "shift-4", "~": "shift-grave_accent", "|": "shift-backslash", "^": "shift-6", "@": "shift-2",
        "?": "shift-slash", "`": "grave_accent", "\t": "tab"}
COMMANDS = ("cd", "C:", "cls", "date", "dir", "drives", "exit", "help", "mem", "time", "type", "ver")

BIG = "".join(f"line {i:04d} of the big file\r\n" for i in range(1, 401))
FILES = {
    "Home/letter.txt": b"Dear you,\r\n\tthis is a letter.\r\n" + b"x" * (1204 - 31),
    "Home/my letter.txt": b"the one with a space\n",
    "Home/Cash $100.txt": b"costs $5 and $$FG,4$$ red $LK,\"click\",A=\"FF:::/x\"$ %s %d\n",
    "Home/100% sure.txt": b"percent and space\n",
    "Home/semi;colon.txt": b"a name CalicOS does not take\n",
    "Home/big.txt": BIG.encode(),
    "Home/tool.bin": b"MZ\0\0\0\1\2\3" * 100,
    "Home/Notes/todo.txt": b"nothing to do\n",
    "Home/Notes/Older/deep.txt": b"deep\n",
    "Home/My Things/a.txt": b"a\n",
    "Home/ssh/id.txt": b"SECRET-ssh\n",
    "Home/Keys.HC": b"SECRET-keys\n",
    "etc/ssh/Keys.HC": b"SECRET-etc\n",
}
DIRS = ("Home/Notes", "Home/Notes/Older", "Home/My Things", "Home/ssh", "Home/Empty", "etc", "etc/ssh")


class Guest(sg.Guest):
    def put(self, name, data):
        if name in SRC:     # The folder may be new to the image, and an old packed file must go
            sv.run("mmd", "-i", self.c, "::/System/Prompt", ok=False)
            sv.run("mdel", "-i", self.c, f"::/{name}.Z", ok=False)
        elif name.startswith(("Home/", "etc/")):
            parts = name.split("/")[:-1]
            for i in range(1, len(parts) + 1):
                sv.run("mmd", "-D", "s", "-i", self.c, "::/" + "/".join(parts[:i]), ok=False)
        super().put(name, data)


def guest(image, part, src):
    folder = ROOT / "build" / f"prompt-{part}"
    folder.mkdir(parents=True, exist_ok=True)
    extra = [(n, (ROOT / "src" / n).read_bytes()) for n in SRC] if src else []
    extra += list(FILES.items())
    extra.append(("Home/Fuzz.TXT", "".join(x + "\n" for x in fuzz_lines()).encode("latin-1")))
    extra += [(d + "/x.tmp", b"") for d in DIRS if not any(n.startswith(d + "/") for n in FILES)]
    g = Guest(image, folder, extra=extra)
    return g


def lit(text):
    """As a text in Calico C."""
    out = '"'
    for ch in text:
        if ch == "\\":
            out += "\\\\"
        elif ch == '"':
            out += '\\"'
        elif ch == "$":
            out += "\\d"
        elif ch == "\n":
            out += "\\n"
        elif ch == "\t":
            out += "\\t"
        else:
            out += ch
    return out + '"'


class Check:
    def __init__(self):
        self.failed = self.done = 0

    def __call__(self, ok, what, text=None):
        self.done += 1
        self.failed += not ok
        print("ok  " if ok else "FAIL", what, flush=True)
        if not ok and text is not None:
            print("      " + str(text)[-1200:].replace("\n", "\n      "), flush=True)


def run(g, *lines, seconds=60):
    """What a new prompt shows after these lines."""
    return g.ask(f"Free(rb);rb=CmdpRun({lit(chr(10).join(lines))});", seconds=seconds)


def there(g, path):
    return g.num(f"FileFind({lit(path)},,FUF_Z_OR_NOT_Z)") != 0


def tree(g):
    """Every file on C:/Home with its size, as one text."""
    return g.ask("""U0 TreeSay(CDirEntry *de) {U8 *s;while (de) {if (*de->name!='.') {
s=MStrPrint("%s%s %d\\n",rb,de->full_name,de->size);Free(rb);rb=s;if (de->attr&RS_ATTR_DIR) TreeSay(de->sub);}
de=de->next;}}
CDirEntry *tl=FilesFind("C:/Home/*",FUF_RECURSE);rb=StrNew("");TreeSay(tl);DirTreeDel(tl);""", seconds=60)


def lang(g, say):
    r = run(g, "help")
    say(all(re.search(rf"^  {re.escape(c)} ", r, re.M) for c in ("cd", "cls", "date", "dir", "drives", "exit", "help", "mem", "time",
                                                           "type", "ver")) and "C:  D:" in r, "help lists every command", r)
    say(not re.search(r"^  (copy|move|ren|del|md|rd|edit|find|shutdown|restart|shell|desktop) ", r, re.M),
        "and none of a later step", r)
    r = run(g, "help dir", "cd /?", "DIR /?", "help C:", "help d:", "help chdir")
    say("Type:     dir [name] [/w] [/p]" in r and "Example:  dir *.txt /p" in r and r.count("Goes to a folder") == 2
        and r.count("Goes to another drive") == 2 and "Also:     chdir" in r, "help name and name /?", r)
    r = run(g, "help copy", "help dri", "help a b")
    say('There is no help for "copy"' in r and "Did you mean help dir?" in r and "one command at a time" in r.replace("\n", " "), "help for what isn't there", r)
    r = run(g, "dri", "DIT", "tpye x", "hepl", "ls", "quit", "copy a b", "zzzzzz")
    say(all(f'There is no command called "{w}". Did you mean {m}?' in r for w, m in
            (("dri", "dir"), ("DIT", "dir"), ("tpye", "type"), ("hepl", "help"), ("ls", "dir"), ("quit", "exit"))),
        "did you mean", r)
    say('There is no command called "copy".' in r and 'There is no command called "zzzzzz".\nType help for the list.' in r,
        "no suggestion: where the list is", r)
    r = run(g, 'Dir;', 'Copy("a","b");')
    say("without brackets or semicolons" in r.replace("\n", " "), "Calico C is not taken, and said so", r)

    r = run(g, "dir")
    say(re.search(r"^ Folder C:\\Home$", r, re.M) and re.search(r"\d\d/\d\d/\d{4}  \d\d:\d\d [AP]M    <DIR>          Notes$", r, re.M)
        and re.search(r"[AP]M             1,204 letter.txt$", r, re.M), "dir: folders and files with date and size", r)
    say(re.search(r"^ +\d+ files  +[\d,]+ bytes$", r, re.M) and re.search(r"^ +\d+ folders +[\d,]+ bytes free$", r, re.M), "dir: sums and room", r)
    say("ssh" not in r and "Keys.HC" not in r, "dir shows nothing with keys", r)
    say("Cash $100.txt" in r and "100% sure.txt" in r and "semi;colon" not in r and "my letter.txt" in r, "dir: names with dollar, percent, semicolon, space", r)
    r = run(g, "dir /w")
    say("[Notes]" in r and "letter.txt" in r and "<DIR>" not in r, "dir /w", r)
    r = run(g, "dir/w", "DIR /W /P")
    say(r.count("[Notes]") == 2, "dir/w and DIR /W /P", r)
    r = run(g, "dir *.txt")
    say("letter.txt" in r and "tool.bin" not in r and "Notes" not in r, "dir *.txt", r)
    r = run(g, "dir LETTER.TXT", 'dir "my letter.txt"', "dir Notes\\*", "dir notes/t?do.*", "dir *.*")
    say("1,204 letter.txt" in r and "my letter.txt" in r and "todo.txt" in r and "Notes" in r, "dir of one name and in a folder", r)
    r = run(g, "dir *.xyz", "dir nothing", "dir nothing\\*.txt", "dir a b", "dir /x", "dir *\\a.txt", "dir Empty")
    say("No file here fits *.xyz." in r and "There is no file or folder called nothing." in r and "There is no folder called" in r
        and "one folder or name at a time" in r and "dir has no /x." in r and "only be in the last part" in r
        and re.search(r"0 files  +0 bytes|x\.tmp", r), "dir: what is wrong is said", r)
    r = run(g, "dir \\", "dir C:\\", "dir /Home", "dir ::/System")
    say(r.count(" Folder C:\\\n") == 2 and " Folder C:\\Home\n" in r and " Folder C:\\System\n" in r
        and not re.search(r"<DIR>          (etc|Logs)$", r, re.M | re.I), "dir of the root: no etc; /Home is a folder", r[:3000])

    r = run(g, "cd")
    say("C:\\Home>cd\nC:\\Home\n" in r, "cd alone says where", r)
    r = run(g, "cd notes", "cd OLDER", "cd", "cd ..", "cd..", "cd\\", "cd home", 'cd "My Things"', "cd..", "cd /Home/Notes", "cd../..",
            "chdir .", "cd D:\\", "C:", "d:", "cd \\", "c:")
    want = ("C:\\Home\\Notes>cd OLDER", "C:\\Home\\Notes\\Older>cd\nC:\\Home\\Notes\\Older", "C:\\Home\\Notes>cd..",
            "C:\\Home>cd\\", "C:\\>cd home", 'C:\\Home>cd "My Things"', "C:\\Home\\My Things>cd..", "C:\\Home\\Notes>cd../..",
            "C:\\>chdir .", "D:\\>C:", "D:\\>cd \\", "D:\\>c:")
    say(all(w in r for w in want), "cd in all its ways, and the drives", r)
    say(r.rstrip().endswith("c:"), "and the last one went through", r)
    r = run(g, "cd nowhere", "cd letter.txt", "cd My Things", "cd *", "cd etc", "cd \\etc", "cd ssh", "cd Q:\\x", "Q:", "cd /q", "D: x")
    say("There is no folder called nowhere." in r and "letter.txt is a file, not a folder" in r and "goes to one folder" in r
        and "without * or ?" in r and r.count("can't be used here") == 3 and r.count("There is no drive Q:.") == 2 and "cd has no /q." in r,
        "cd: what is wrong", r)
    r = run(g, "cd D:nothing", "cd D:\\", "c:", "dir D:")
    say("There is no folder called D:nothing." in r and " Folder D:\\" in r, "a drive letter with a name", r)

    r = run(g, "type letter.txt")
    say("Dear you,\n        this is a letter." in r, "type, with tabs", r[:600])
    r = run(g, "type Cash $100.txt", 'type "Cash $100.txt"')
    say("goes in double quotes" in r and 'costs $5 and $$FG,4$$ red $LK,"click",A="FF:::/x"$ %s %d' in r, "type: dollar signs are letters", r)
    r = run(g, 'type "100% sure.txt"', 'type "my letter.txt"', "type notes\\todo.txt", "TYPE NOTES/TODO.TXT /p", "type ::/Home/Notes/todo.txt",
            "type ~\\Notes\\todo.txt")
    say("percent and space" in r and "the one with a space" in r and r.count("nothing to do") == 4, "type: names and ways to write a path", r)
    r = run(g, "type big.txt")
    say("line 0001 of" in r and "line 0400 of" in r, "type of 400 lines", r[-400:])
    r = run(g, "type", "type Notes", "type nothing", "type *.txt", "type a b", "type tool.bin", 'type ""', "type letter.txt /w")
    say("Which file?" in r and "Notes is a folder" in r and "There is no file called nothing." in r and "without * or ?" in r
        and "shows one file" in r and "tool.bin isn't a text file." in r and "type has no /w." in r and "MZ" not in r, "type: what is wrong", r)
    tries = ["type Keys.HC", "type KEYS.hc", "type ssh\\id.txt", "type \\etc\\ssh\\Keys.HC", "type C:/etc/ssh/Keys.HC", "type ..\\etc\\ssh\\Keys.HC",
             "type ::/etc/ssh/Keys.HC", "type ~/../etc/ssh/Keys.HC", 'type "etc."', 'type "..\\etc.\\ssh\\Keys.HC"', 'type "..\\etc \\ssh\\Keys.HC"',
             "type SSH~1\\id.txt", "type C:etc\\ssh\\Keys.HC", "cd ..", "type etc\\ssh\\Keys.HC", 'type "et"c\\ssh\\Keys.HC', "dir etc", "dir etc\\*",
             "dir Home\\ssh\\*", "type Logs\\x", "dir System\\Logs"]
    r = run(g, *tries)
    say("SECRET" not in r and "id.txt" not in r.split("type SSH~1\\id.txt")[0].replace("ssh\\id.txt", "")
        and "Keys.HC  " not in r, "keys, passwords and the log stay closed however it is written", r)
    say(r.count("can't be used here") >= len(tries) - 3, "and it says so", r)

    long = "/".join(["n" * 30] * 5)
    r = run(g, f"cd {long}", f"dir {long}")
    say(r.count("the path is too long") == 2, "a path longer than the checks take", r)
    r = run(g, "drives")
    say(re.search(r"^C: +\w+ +FAT32 +[\d,]+ bytes free", r, re.M) and re.search(r"^D: ", r, re.M), "drives", r)
    r = run(g, "ver", "date", "time", "mem")
    say(re.search(r"CalicOS Command Prompt, version \d+\.\d+\.\d+", r) and re.search(r"The date is \w+day \d\d/\d\d/\d{4}\.", r)
        and re.search(r"The time is \d\d:\d\d:\d\d [AP]M\.", r) and re.search(r"Memory for CalicOS: .*[MG]B\n +in use: .*[MG]B\n +free: ", r),
        "ver, date, time, mem", r)
    r = run(g, "dir", "cls", "ver")
    say("Folder" not in r and "version" in r, "cls empties", r)
    r = run(g, "ver x", "date 1", "cls now", "drives a", "exit 1", "mem /m", "ver")
    say(r.count("takes nothing after it") == 5 and "mem has no /m." in r, "words where none belong", r)
    r = run(g, "exit", "ver")
    say("version" not in r, "exit ends it", r)
    r = run(g, 'type "letter.txt', '"', 'dir "', "", "   ", "ver")
    say(r.count("A quote isn't closed.") == 3 and "version" in r, "quotes that aren't closed, and empty lines", r)
    r = run(g, "dir " + "a " * 40, "x" * 900, "type " + "y" * 900, "cd " + "z\\" * 400, "dir " + "*" * 900 + "q", "ver")
    say("too many words" in r and "can't be used here" in r and re.search(r">ver\nCalicOS Command Prompt, version [^\n]+\s*$", r), "very long lines", r[-900:])
    r = run(g, "q" * 5000, "ver")
    say("That line is too long." in r and "version" in r, "longer than can be typed", r[-300:])
    made = ['FileWrite("C:/Home/RAN.TXT","x",1);', 'dir;FileWrite("C:/Home/RAN.TXT","x",1);', '"x";FileWrite("C:/Home/RAN.TXT","x",1);',
            '#include "C:/Home/letter.txt"', '#exe {FileWrite("C:/Home/RAN.TXT","x",1);}', '$MA,"x",LM="FileWrite(\\"C:/Home/RAN.TXT\\",\\"x\\",1);\\n"$',
            'type "$MA,"x",LM="x"$"', 'cd $FF,"x"$', "dir %s%s%s%n", "help %s"]
    r = run(g, *made)
    say(not there(g, "C:/Home/RAN.TXT") and "$MA" in r and "%s%s%s%n" in r, "nothing typed is run, and dollar and percent show as typed", r)


def fuzz_lines():
    rnd = random.Random(20270102)
    words = list(COMMANDS) + ["..", ".", "\\", "/w", "/p", "/?", "/x", "Notes", "letter.txt", "big.txt", "*.txt", "?", "C:", "D:", "Q:", "etc",
                              "ssh", "Keys.HC", "::", "~", "copy", "del", "a b"]
    odd = "abcXYZ019 \"\"'$$%%;;\\\\//..::**??~#()[]{}<>|&^=+-,!@`_\t"

    def line():
        parts = []
        for _ in range(rnd.randint(1, 6)):
            if rnd.random() < .6:
                parts.append(rnd.choice(words))
            else:
                parts.append("".join(rnd.choice(odd) for _ in range(rnd.randint(1, 14))))
        text = (" " if rnd.random() < .85 else "").join(parts)
        if rnd.random() < .03:
            text += rnd.choice(odd) * rnd.randint(100, 2000)
        return text

    return [line() for _ in range(300)]


def fuzz(g, say):
    lines = fuzz_lines()
    run(g, "dir", "help")
    before = tree(g)
    bad, n = [], 0
    for x in lines:
        try:
            r = run(g, x, "ver", seconds=30)
        except Exception as e:  # noqa: BLE001
            bad.append((x, repr(e)))
            break
        n += 1
        words0 = x.split()
        ended = words0 and words0[0].lower() == "exit" and len(words0) == 1
        if "SECRET" in r or r.startswith("EXCEPTION") or "That didn't work" in r or not ended and "CalicOS Command Prompt, version" not in r:
            bad.append((x, r[-400:]))
    say(n == 300 and not bad, f"{n} random lines: each answered, no secret, no crash", bad[:5])
    say(tree(g) == before, "no file came, went or changed")
    # All of them again inside the guest, three times: what the later rounds keep is lost memory. Counted
    # there, as every order from here leaves a little behind in the guest
    g.ask("""U0 FzRound() {U8 *all=FileRead("C:/Home/Fuzz.TXT"),*s=all,*e;while (*s) {for (e=s;*e && *e!='\\n';e++);
if (*e) *e++=0;Free(CmdpRun(s));s=e;}Free(all);}
rb="";""")
    grown = int(g.ask('I64 u;FzRound;FzRound;u=TaskMemUsed;FzRound;rb=MStrPrint("%d",TaskMemUsed-u);', seconds=200))
    say(grown < 4000, f"memory after another {n} lines: {grown} bytes more")


class Window:
    def __init__(self, g, say):
        self.g, self.say, self.shots = g, say, 0

    def text(self):
        return self.g.ask("rb=CmdpScreenText;")

    def until(self, what, seconds=20):
        end = time.time() + seconds
        while True:
            t = self.text()
            if what(t) or time.time() > end:
                return t
            time.sleep(.3)

    def type(self, text):
        for ch in text:
            self.g.key(KEYS.get(ch) or key(ch), pause=.06)

    def line(self, text, want, seconds=20):
        n = self.text().count(want)
        self.type(text + "\n")
        return self.until(lambda t: t.count(want) > n and t.endswith(">"), seconds)

    def shot(self, name):
        time.sleep(1)
        self.g.shot(name)

    def clear_line(self):
        self.g.key("esc")
        time.sleep(.3)


def window(g, say):
    w = Window(g, say)
    time.sleep(8)
    g.key("ctrl-alt-t")
    time.sleep(6)
    w.type("CmdPrompt;\n")
    t = w.until(lambda t: t.endswith("C:\\Home>"), 30)
    say(t.startswith("CalicOS Command Prompt, version ") and "Type help for a list of commands." in t and t.endswith("C:\\Home>"),
        "CmdPrompt; typed in the terminal opens it", t)
    w.shot("start")
    t = w.line("dir", "bytes free")
    say("1,204 letter.txt" in t, "dir, typed", t)
    w.shot("dir")
    t = w.line("cd Notes", "C:\\Home\\Notes>")
    say(t.endswith("C:\\Home\\Notes>"), "cd changes the prompt", t)
    t = w.line("cd..", "C:\\Home>")
    say(t.endswith("C:\\Home>"), "cd..", t)
    t = w.line("cls", "C:\\Home>", 10)
    t = w.until(lambda t: t == "C:\\Home>", 5)
    say(t == "C:\\Home>", "cls", t)
    t = w.line('type "Cash $100.txt"', "costs $5")
    say('costs $5 and $$FG,4$$ red $LK,"click",A="FF:::/x"$ %s %d' in t, "dollar signs show as letters", t)
    w.shot("dollar")
    # Earlier lines
    g.key("up")
    t = w.until(lambda t: t.endswith('>type "Cash $100.txt"'))
    say(t.endswith('>type "Cash $100.txt"'), "arrow up: the line before", t)
    g.key("up")
    t = w.until(lambda t: t.endswith(">cls"))
    say(t.endswith(">cls"), "again: the one before that", t)
    g.key("down", "down")
    t = w.until(lambda t: t.endswith("C:\\Home>"))
    say(t.endswith("C:\\Home>"), "arrow down back to an empty line", t)
    # Editing
    w.type("vr")
    g.key("left")
    w.type("e")
    g.key("home")
    w.type("x")
    g.key("backspace", "end")
    t = w.until(lambda t: t.endswith(">ver"))
    say(t.endswith(">ver"), "left, home, end and backspace", t)
    w.clear_line()
    t = w.until(lambda t: t.endswith("C:\\Home>"))
    say(t.endswith("C:\\Home>"), "Esc empties the line", t)
    # Tab
    w.type("type lett\t")
    t = w.until(lambda t: t.endswith(">type letter.txt"))
    say(t.endswith(">type letter.txt"), "Tab completes a name", t)
    w.clear_line()
    w.type("type my\t")
    t = w.until(lambda t: t.endswith('"'))
    say(t.endswith('>type "My Things"'), "Tab: a folder with a space, in quotes", t)
    g.key("tab")
    t = w.until(lambda t: t.endswith('.txt"'))
    say(t.endswith('>type "my letter.txt"'), "Tab again: the next one", t)
    w.clear_line()
    w.type("cd n\t")
    t = w.until(lambda t: t.endswith(">cd Notes"))
    say(t.endswith(">cd Notes"), "cd and Tab: folders only", t)
    w.type("\\o\t")
    t = w.until(lambda t: t.endswith("Older"))
    say(t.endswith(">cd Notes\\Older"), "Tab further down", t)
    w.clear_line()
    w.type("type ss\t")
    time.sleep(1.5)
    t = w.text()
    say(t.endswith(">type ss"), "Tab never names a closed folder", t)
    w.clear_line()
    # Ctrl-C
    w.type("dir half")
    g.key("ctrl-c")
    t = w.until(lambda t: t.endswith("C:\\Home>") and "half^C" in t)
    say("dir half^C" in t and t.endswith("C:\\Home>"), "Ctrl-C drops the line", t)
    # /p and Ctrl-C in a command
    w.type("type big.txt /p\n")
    t = w.until(lambda t: "Press a key to go on" in t)
    say("Press a key to go on" in t and "line 0400" not in t, "/p waits at a full window", t[-600:])
    w.shot("page")
    g.key("spc")
    t2 = w.until(lambda x: x.count("\n") > t.count("\n") + 5)
    say("Press a key to go on" in t2 and t2.count("\n") > t.count("\n") + 5 and "line 0400" not in t2, "a key: the next page", t2[-600:])
    g.key("ctrl-c")
    t = w.until(lambda t: t.endswith("C:\\Home>"))
    say("^C" in t and t.endswith("C:\\Home>") and "line 0400" not in t, "Ctrl-C stops the command", t[-600:])
    # Looking back
    t = w.line("type big.txt", "line 0400", 60)
    say("line 0400" in t, "type of a long file", t[-300:])
    w.shot("end")
    g.key("pgup", "pgup")
    w.shot("back")
    a = (g.folder / "end.ppm").read_bytes()
    b = (g.folder / "back.ppm").read_bytes()
    say(a != b, "PageUp looks back (see back.ppm)")
    g.key("shift-pgdn", "shift-pgdn", "pgdn", "pgdn")
    w.shot("down")
    # The wheel, with the mouse wherever it is: the window is the one in front
    g.monitor("mouse_move 0 0 1")
    time.sleep(.5)
    g.monitor("mouse_move 0 0 1")
    w.shot("wheel")
    down, wheel = (g.folder / "down.ppm").read_bytes(), (g.folder / "wheel.ppm").read_bytes()
    say(down != wheel, "the wheel moves the text (see wheel.ppm)")
    g.monitor("mouse_move 0 0 -1")
    g.monitor("mouse_move 0 0 -1")
    # A line longer than the window, and one longer than can be typed
    w.line("cls", ">", 10)
    w.type("rem " + "w" * 150)
    w.shot("long")
    w.type("\n")
    t = w.until(lambda t: t.endswith("C:\\Home>"))
    say('There is no command called "rem"' in t, "a line longer than the window", t)
    t = w.line('dri', "Did you mean dir?")
    say("Did you mean dir?" in t, "a wrong word, typed", t)
    w.line('FileWrite("C:/Home/RAN.TXT","x",1);', "brackets or semicolons")
    say(not there(g, "C:/Home/RAN.TXT"), "Calico C typed into the window is not run")
    w.line("help", "help dir")
    w.shot("help")
    w.type("exit\n")
    time.sleep(2)
    say(w.text() == "", "exit closes it")
    w.type("CmdPrompt;\n")
    t = w.until(lambda t: t.endswith("C:\\Home>"), 30)
    say(t.endswith("C:\\Home>"), "the terminal behind it is still there, and opens another", t)
    g.key("shift-esc")
    time.sleep(2)
    say(w.text() == "", "Shift-Esc closes it")
    w.type("CmdPrompt;\n")
    w.until(lambda t: t.endswith("C:\\Home>"), 30)
    w.type("type big.txt /p\n")
    t = w.until(lambda t: "Press a key to go on" in t)
    g.key("ctrl-alt-c")
    t = w.until(lambda t: t.endswith("C:\\Home>"))
    say("^C" in t and t.endswith("C:\\Home>") and "line 0400" not in t, "Ctrl-Alt-C stops a command, and the window stays", t[-600:])
    t = w.line("ver", "build")
    say(t.endswith("C:\\Home>"), "and it goes on", t[-300:])
    w.type("type big.txt /p\n")
    w.until(lambda t: "Press a key to go on" in t)
    g.key("shift-esc")
    time.sleep(2)
    say(w.text() == "", "Shift-Esc while a command waits closes it")


PARTS = {"lang": lang, "fuzz": fuzz, "window": window}


def main():
    image = Path(sys.argv[1]).resolve()
    src = "--src" in sys.argv
    parts = [a for a in sys.argv[2:] if a in PARTS] or list(PARTS)
    say = Check()
    for part in parts:
        print(f"-- {part}", flush=True)
        t0 = time.time()
        g = guest(image, part, src)
        try:
            PARTS[part](g, say)
        except Exception as e:  # noqa: BLE001
            g.shot("fail")
            say(False, f"{part} broke off: {e!r}")
        finally:
            g.stop()
        print(f"-- {part}: {time.time() - t0:.0f} s", flush=True)
    print(f"{say.failed} of {say.done} failed" if say.failed else f"all {say.done} passed")
    return say.failed


if __name__ == "__main__":
    sys.exit(bool(main()))
