#!/usr/bin/env python3
"""The Command Prompt (docs/COMMAND-PROMPT.md, steps 1 to 4) in QEMU:
python3 -B tools/tests/prompt_vm.py IMAGE [lang] [fuzz] [window] [change] [stick] [--src]

lang: every command, right and wrong, through CmdpRun (the window's own path for a typed line, without a
window): names with spaces, quotes, dollar signs, percents and semicolons, very long lines, closed files.
fuzz: 300 random lines from a fixed seed, half with yes to every question. Nothing closed or of the system
changes.
window: keys typed into the window: starting it from the terminal, typing, earlier lines, Tab, Ctrl-C,
/p, exit, pasting, the questions, edit, a program, Ctrl-C in a copy. Screen pictures are left in
build/prompt-window.
change: copy, ren, move, del, md, rd, find, edit and programs, with what is closed, and a full disk.
stick: a USB stick and a CD: between drives, a disk that can't be written to, a stick pulled out.
Without names all of them, one after another; each takes a few minutes and they can run side by side.
--src: the files of the prompt from this checkout instead of the image's.
"""
import random
import struct
import re
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.qtype import key  # noqa: E402
from tools.tests import slot_vm as sv, ssh_guest as sg  # noqa: E402

SRC = ("System/Prompt/MakePrompt.HC", "System/Prompt/Screen.HC", "System/Prompt/Language.HC",
       "System/Prompt/Commands.HC", "System/Prompt/Changes.HC", "System/Prompt/Open.HC",
       "System/Prompt/Window.HC", "System/Ring3/Term.HC", "System/StartUp/Once.HC", "System/StartUp/CmdStart.HC")
KEYS = {"$": "shift-4", "~": "shift-grave_accent", "|": "shift-backslash", "^": "shift-6", "@": "shift-2",
        "?": "shift-slash", "`": "grave_accent", "\t": "tab"}
COMMANDS = ("cd", "C:", "cls", "date", "dir", "drives", "exit", "help", "mem", "time", "type", "ver",
            "copy", "del", "md", "move", "rd", "ren", "edit", "find", "desktop", "restart", "shell", "shutdown")

sys.path.insert(0, str(ROOT / "tools"))
from calicos_compress import compress  # noqa: E402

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
    "Home/Work/one.dat": b"one\n",
    "Home/Work/two.dat": b"two\n",
    "Home/Work/three.log": b"three\n",
    "Home/Bang/!bang.txt": b"bang\n",
    "Home/Bang/other.txt": b"other\n",
    "Home/Box/a.txt": b"a\n",
    "Home/Box/In/b.txt": b"b: a needle in a box\n",
    "Home/packed.txt.Z": compress(b"packed text, packed text, packed text\n" * 20),
    "Home/hello.HC": b'"hello from a program\\n";\n',
    "Programs/Demos/wave.HC": b'"wave\\n";\n',
    "Home/Ring3/Files/CommandLine/made.txt": b"made by a program\n",
}
DIRS = ("Home/Notes", "Home/Notes/Older", "Home/My Things", "Home/ssh", "Home/Empty", "etc", "etc/ssh", "Home/Work",
        "Home/Bang", "Home/Box", "Home/Box/In", "Programs/Demos", "Home/Ring3", "Home/Ring3/Files",
        "Home/Ring3/Files/CommandLine")


# A file that takes a while to copy
BIG_MAKE = 'U8 *bm=CAlloc(40<<20);FileWrite("C:/Home/big.dat",bm,40<<20);Free(bm);rb="";'


class Guest(sg.Guest):
    def put(self, name, data):
        if name in SRC:     # The folder may be new to the image, and an old packed file must go
            sv.run("mmd", "-i", self.c, "::/System/Prompt", ok=False)
            sv.run("mdel", "-i", self.c, f"::/{name}.Z", ok=False)
        elif name.startswith(("Home/", "etc/", "Programs/")):
            parts = name.split("/")[:-1]
            for i in range(1, len(parts) + 1):
                sv.run("mmd", "-D", "s", "-i", self.c, "::/" + "/".join(parts[:i]), ok=False)
        super().put(name, data)


def guest(image, part, src, args=()):
    folder = ROOT / "build" / f"prompt-{part}"
    folder.mkdir(parents=True, exist_ok=True)
    extra = [(n, (ROOT / "src" / n).read_bytes()) for n in SRC] if src else []
    extra += list(FILES.items())
    extra.append(("Home/Fuzz.TXT", "".join(x + "\n" for x in fuzz_lines()).encode("latin-1")))
    extra += [(d + "/x.tmp", b"") for d in DIRS if not any(n.startswith(d + "/") for n in FILES)]
    g = Guest(image, folder, extra=extra, args=args)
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


def run(g, *lines, seconds=60, yes=False):
    """What a new prompt shows after these lines. Every question is answered with yes, and written down."""
    return g.ask(f"Free(rb);rb=CmdpRun({lit(chr(10).join(lines))},{int(yes)});", seconds=seconds)


def read(g, path):
    """A file's text, or None."""
    if not there(g, path):
        return None
    return g.ask(f"Free(rb);rb=FileRead({lit(path)});")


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
                                                           "type", "ver", "copy", "del", "md", "move", "rd", "ren", "edit",
                                                           "find")) and "C:  D:" in r, "help lists every command", r)
    say(all(re.search(rf"^  {c} ", r, re.M) for c in ("shutdown", "restart", "shell", "desktop")),
        "and the ones that start and end things", r)
    r = run(g, "help dir", "cd /?", "DIR /?", "help C:", "help d:", "help chdir")
    say("Type:     dir [name] [/w] [/p]" in r and "Example:  dir *.txt /p" in r and r.count("Goes to a folder") == 2
        and r.count("Goes to another drive") == 2 and "Also:     chdir" in r, "help name and name /?", r)
    r = run(g, "help format", "help dri", "help a b")
    say('There is no help for "format"' in r and "Did you mean help dir?" in r and "one command at a time" in r.replace("\n", " "), "help for what isn't there", r)
    r = run(g, "dri", "DIT", "tpye x", "hepl", "ls", "quit", "format", "zzzzzz")
    say(all(f'There is no command or program called "{w}". Did you mean {m}?' in r for w, m in
            (("dri", "dir"), ("DIT", "dir"), ("tpye", "type"), ("hepl", "help"), ("ls", "dir"), ("quit", "exit"))),
        "did you mean", r)
    say('There is no command or program called "format".' in r
        and 'There is no command or program called "zzzzzz".\nType help for the list.' in r,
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
                              "ssh", "Keys.HC", "::", "~", "copy", "del", "a b", "move", "ren", "md", "rd", "edit", "find", "/s", "/t",
                              "..\\etc", "C:\\", "C:\\System", "C:\\*", "Work", "*.dat", "hello", "!x"]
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


def kept(g):
    """The system's files and what is closed, with their sizes, as one text."""
    return g.ask("""U0 KeptSay(U8 *mask,I64 flags) {CDirEntry *l=FilesFind(mask,flags),*de;U8 *s;for (de=l;de;de=de->next)
if (*de->name!='.') {s=MStrPrint("%s%s %d\\n",rb,de->full_name,de->size);Free(rb);rb=s;}DirTreeDel(l);}
rb=StrNew("");KeptSay("C:/*",FUF_JUST_FILES);KeptSay("C:/System/*",FUF_RECURSE|FUF_FLATTEN_TREE|FUF_JUST_FILES);
KeptSay("C:/Home/Keys.HC",0);KeptSay("C:/Home/ssh/*",0);KeptSay("C:/etc/ssh/*",0);""", seconds=90)


def fuzz(g, say):
    lines = fuzz_lines()
    run(g, "dir", "help")
    before = kept(g)
    bad, n = [], 0
    for x in lines:
        try:
            r = run(g, x, "cd C:\\Home", "ver", seconds=90, yes=len(bad) == 0 and n % 2 == 1)
        except Exception as e:  # noqa: BLE001
            bad.append((x, repr(e)))
            break
        n += 1
        words0 = x.split()
        ended = words0 and words0[0].lower() == "exit" and len(words0) == 1
        if "SECRET" in r or r.startswith("EXCEPTION") or "That didn't work" in r or not ended and "CalicOS Command Prompt, version" not in r:
            bad.append((x, r[-400:]))
    say(n == 300 and not bad, f"{n} random lines: each answered, no secret, no crash", bad[:5])
    after = kept(g)
    say(after == before, "with half the questions answered yes: no system file and nothing closed came, went or changed",
        sorted(set(before.splitlines()) ^ set(after.splitlines()))[:20])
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
    say('There is no command or program called "rem"' in t, "a line longer than the window", t)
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
    # Pasting
    w.type("CmdPrompt;\n")
    w.until(lambda t: t.endswith("C:\\Home>"), 30)
    clip = 'DocDel(sys_clip_doc);sys_clip_doc=DocNew;DocPrint(sys_clip_doc,"%s",{});rb="";'
    g.ask(clip.format(lit("md Pasted\n")))
    g.key("ctrl-v")
    t = w.until(lambda t: t.endswith(">md Pasted"))
    time.sleep(1)
    say(t.endswith("C:\\Home>md Pasted") and not there(g, "C:/Home/Pasted") and "Only the first" not in t,
        "a pasted line waits for Enter", t[-300:])
    w.clear_line()
    g.ask(clip.format(lit("md One\nmd Two\nmd Three\n")))
    g.key("shift-insert")
    t = w.until(lambda t: t.endswith(">md One"))
    time.sleep(1)
    say("2 more lines were left out." in t and t.endswith(">md One") and not there(g, "C:/Home/One") and not there(g, "C:/Home/Two"),
        "of several pasted lines only the first, and it is said", t[-400:])
    w.type("\n")
    w.until(lambda t: t.endswith("C:\\Home>"))
    say(there(g, "C:/Home/One") and not there(g, "C:/Home/Two"), "Enter runs that one")
    # The question, by hand
    def asked(line):
        w.type(line + "\n")
        time.sleep(3)
    g.ask('FileWrite("C:/Home/One/a.q","1",1);FileWrite("C:/Home/One/b.q","2",1);rb="";')
    asked("del One\\*.q")
    w.shot("question")
    g.key("ret")
    t = w.until(lambda t: "Nothing was deleted." in t)
    say("Nothing was deleted." in t and there(g, "C:/Home/One/a.q"), "the question: Enter means No", t[-300:])
    asked("del One\\*.q")
    g.key("right", "ret")
    w.until(lambda t: t.endswith("C:\\Home>"))
    time.sleep(1)
    say(not there(g, "C:/Home/One/a.q") and not there(g, "C:/Home/One/b.q"), "Yes, chosen by hand, does it")
    g.ask('FileWrite("C:/Home/One/c.r","1",1);FileWrite("C:/Home/One/d.r","2",1);rb="";')
    g.ask(clip.format(lit("y\n")))
    asked("del One\\*.r")
    w.shot("question2")
    g.key("ctrl-v")
    time.sleep(1)
    say(there(g, "C:/Home/One/c.r") and "Nothing was" not in w.text().split("del One\\*.r")[-1], "pasting does not answer a question")
    g.key("esc")
    w.until(lambda t: "Nothing was deleted." in t.split("del One\\*.r")[-1])
    t = w.text().split("del One\\*.r")[-1]
    say(there(g, "C:/Home/One/c.r") and "Nothing was deleted." in t, "Esc is No", t)
    # New windows
    w.type("edit letter.txt\n")
    time.sleep(4)
    w.shot("edit")
    title = g.ask("Free(rb);rb=StrNew(sys_focus_task->task_title);")
    say("Question" not in title, "edit opens a window, without a warning about a lower-case .txt (see edit.ppm)", title)
    g.key("shift-esc")
    time.sleep(2)
    w.type("hello\n")
    time.sleep(6)
    w.shot("program")
    say(w.text().endswith(">"), "a program starts in a window of its own (see program.ppm)", w.text()[-300:])
    g.key("spc")
    time.sleep(2)
    # Ctrl-C in the middle of a big copy
    g.ask(BIG_MAKE, seconds=200)
    free = g.num("DrvUnused('C')")
    for _ in range(4):  # the copy takes under a second on a quick computer: a key that comes late is tried again
        w.type("cls\n")
        w.until(lambda t: t == "C:\\Home>")
        w.type("copy big.dat big2.dat")
        g.key("ret", pause=0)
        g.monitor("sendkey ctrl-c 800")
        w.until(lambda t: t.endswith("C:\\Home>") and "copy big.dat" in t, 120)
        time.sleep(3)
        t = w.text()
        if "1 file copied." not in t:
            break
        g.ask('Del("C:/Home/big2.dat");rb="";', seconds=60)
    stopped = "Stopped: 0 of 1 files were copied." in t
    # Not to the byte: the system's own log goes on growing, and may take one more cluster meanwhile
    now = g.num("DrvUnused('C')")
    left = there(g, "C:/Home/big2.dat")
    say(stopped and not left and now >= free - (64 << 10),
        "Ctrl-C in the middle of one big file: stopped, said, and its room is free again",
        f"file left: {left}, free {free} before, {now} after\n{t[-400:]}")


def change(g, say):
    home = "C:/Home/"

    def gone(path):
        return not there(g, path)

    # md, and what may not be made
    r = run(g, "md New", "mkdir New\\Deeper", "md New", "md letter.txt", "md no\\such", "md *", "md", "md a b")
    say(there(g, home + "New/Deeper") and r.count("is there already") == 2 and "The folder it should be in isn't there." in r, "md", r)
    r = run(g, "md C:\\Made", "md C:\\System\\Made", "md C:\\Boot\\Made", "md ..\\etc\\Made", "md ssh\\Made", "md Keys.x",
            "md \\Made", "md Ring3", "md RecycleBin", "md C:\\RecycleBin\\x", 'md "!x"', "md RunOnce.HC")
    say(all(gone(x) for x in ("C:/Made", "C:/System/Made", "C:/Boot/Made", "C:/etc/Made", "C:/Home/ssh/Made", "C:/Home/Keys.x",
                              "C:/Home/!x")), "md: nothing is made in the system's folders or under closed names", r)
    # copy
    r = run(g, "copy letter.txt New", "copy letter.txt New\\l2.txt", "copy hello.HC")
    say(read(g, home + "New/letter.txt") == read(g, home + "letter.txt") and there(g, home + "New/l2.txt")
        and r.count("1 file copied.") == 2 and "copied onto itself" in r and "[asks" not in r, "copy: into a folder and under a new name, without a question", r)
    r = run(g, 'copy "my letter.txt" New\\l2.txt')
    say("[asks: copy over a file |" in r and "Nothing was changed." in r and read(g, home + "New/l2.txt").startswith("Dear you"),
        "copy over a file asks, and No keeps it", r)
    r = run(g, 'copy "my letter.txt" New\\l2.txt', yes=True)
    say("[asks: copy over a file |" in r and read(g, home + "New/l2.txt") == "the one with a space\n", "and yes replaces it", r)
    r = run(g, "copy nothing x", "copy letter.txt no\\such", "copy letter.txt Notes\\Older\\x\\y", "copy", "copy a b c", "copy Keys.HC k.txt",
            "copy ssh\\id.txt id.txt", "copy ..\\etc\\ssh\\Keys.HC k.txt", "copy letter.txt C:\\x.txt", "copy letter.txt C:\\System",
            "copy letter.txt ::/System/StartUp/Once.HC", "copy letter.txt Keys.new", "copy letter.txt RunOnce.HC", "copy letter.txt ssh",
            "copy letter.txt Q:\\x", "copy letter.txt \"!x\"", yes=True)
    say("There is no file called nothing." in r and r.count("Nothing can be changed there") >= 3 and gone("C:/x.txt")
        and gone(home + "k.txt") and gone(home + "id.txt") and gone(home + "Keys.new") and gone(home + "RunOnce.HC")
        and gone("C:/System/letter.txt") and gone(home + "!x"), "copy: closed and system places, and what is wrong", r)
    r = run(g, "copy Work\\*.dat New\\Deeper")
    say("2 files copied." in r and there(g, home + "New/Deeper/one.dat") and gone(home + "New/Deeper/three.log"), "copy by a mask", r)
    r = run(g, "copy Work New\\Deeper")
    say(r.count("[asks:") == 1 and "replace 2 there" in r and "Nothing was changed." in r and gone(home + "New/Deeper/three.log"),
        "copy of a folder's files: one question for what would be replaced, No changes nothing", r)
    r = run(g, "copy Work New\\Deeper", yes=True)
    say("3 files copied." in r and there(g, home + "New/Deeper/three.log"), "and yes copies all", r)
    r = run(g, "copy *.nothing New", "copy Work\\* letter.txt", "copy Work\\* Work", "copy Wo* New /s")
    say("No file fits" in r and "to put them in" in r and "there already" in r and "the name of one folder" in r, "copy by a mask: what is wrong", r)
    r = run(g, "copy Box Boxed /s")
    say("2 files copied." in r and read(g, home + "Boxed/In/b.txt") == "b: a needle in a box\n", "copy /s with the folders in it", r)
    r = run(g, "copy Box Boxed /s", "copy Box Boxed\\In /s")
    say(there(g, home + "Boxed/Box/a.txt") and there(g, home + "Boxed/In/Box/In/b.txt"), "copy /s into a folder there is", r)
    r = run(g, "copy Box Boxed /s", "copy Box Box\\In /s", "copy Box C:\\Boxed /s", "copy ..\\Home H /s", "copy ..\\etc E /s", "copy . X /s", yes=True)
    say("needs a new name" in r and "into itself" in r and "keys or passwords" in r and gone("C:/Boxed") and gone(home + "H")
        and gone(home + "E"), "copy /s: refused where it should be", r)
    r = run(g, "copy packed.txt New\\plain.txt", "type New\\plain.txt", "copy packed.txt New", "type New\\packed.txt")
    say(r.count("packed text, packed text, packed text") >= 2, "a packed file is copied and reads the same", r[:800])
    r = run(g, "copy Ring3\\Files\\CommandLine\\made.txt New\\made.txt")
    say(g.num(f'DocWalled({lit(home + "New/made.txt")})') != 0, "what a program wrote stays marked in its copy", r)
    # ren
    r = run(g, "ren New\\l2.txt two.txt", "ren New\\two.txt TWO.txt", "dir New\\*two*")
    say(there(g, home + "New/TWO.txt") and gone(home + "New/l2.txt") and " TWO.txt" in r, "ren, also only the capitals", r)
    r = run(g, "ren New\\TWO.txt letter.txt", "ren New\\TWO.txt ..\\x", "ren New\\TWO.txt C:x", "ren *.txt x", "ren nothing x",
            "ren New\\TWO.txt Keys.x", "ren New\\TWO.txt ssh", 'ren New\\TWO.txt "!x"', "ren ssh open", "ren Keys.HC k.txt",
            "ren ..\\System Sys", "ren C:\\StartOS.HC x", "ren . x", yes=True)
    say(there(g, home + "New/TWO.txt") and "called letter.txt already" in r and "takes only a new name" in r and there(g, home + "ssh/id.txt")
        and there(g, home + "Keys.HC") and gone("C:/Sys") and there(g, "C:/StartOS.HC"), "ren replaces nothing and stays in bounds", r)
    r = run(g, "ren packed.txt p2.txt", "type p2.txt")
    say("packed text" in r and there(g, home + "p2.txt"), "ren of a packed file keeps it readable", r[:400])
    r = run(g, "ren Boxed Box2", "ren Box2 box2")
    say(there(g, home + "box2/In/b.txt") and gone(home + "Boxed"), "ren of a folder", r)
    # move
    r = run(g, "move New\\TWO.txt New\\Deeper", "move New\\Deeper\\TWO.txt .")
    say(there(g, home + "TWO.txt") and gone(home + "New/Deeper/TWO.txt") and r.count("1 file moved.") == 2, "move, on one drive", r)
    r = run(g, "move TWO.txt letter.txt")
    say("[asks: move a file over another |" in r and there(g, home + "TWO.txt") and read(g, home + "letter.txt").startswith("Dear you"),
        "move over a file asks, and No keeps both", r)
    r = run(g, "move TWO.txt New\\plain.txt", yes=True)
    say(gone(home + "TWO.txt") and read(g, home + "New/plain.txt") == "the one with a space\n", "and yes replaces it", r)
    r = run(g, "move New\\Deeper\\*.dat box2", "dir box2")
    say("2 files moved." in r and there(g, home + "box2/two.dat") and gone(home + "New/Deeper/two.dat"), "move by a mask", r)
    r = run(g, "move box2 New\\Deeper", "dir New\\Deeper")
    say("1 folder moved." in r and there(g, home + "New/Deeper/box2/In/b.txt") and gone(home + "box2"), "move of a folder", r)
    r = run(g, "cd New\\Deeper", "move ..\\Deeper ..\\..\\Elsewhere", "rd ..\\Deeper", "ren ..\\Deeper x")
    say(r.count("You are in that folder") >= 2 and there(g, home + "New/Deeper"), "the folder we are in is not moved away", r)
    r = run(g, "move ssh open", "move Keys.HC New", "move ..\\etc New", "move letter.txt C:\\", "move ..\\StartOS.HC .",
            "move New New\\Deeper", "move C:\\ x", "move Box", yes=True)
    say(there(g, home + "ssh/id.txt") and there(g, home + "Keys.HC") and there(g, home + "letter.txt") and there(g, "C:/StartOS.HC")
        and "into itself" in r, "move stays in bounds", r)
    # del
    r = run(g, "del New\\letter.txt")
    say("[asks" not in r and "1 file is in the Recycle Bin." in r and gone(home + "New/letter.txt"),
        "del of one file: into the Recycle Bin, without a question", r)
    say(g.ask('CDirEntry *l=FilesFind("C:/RecycleBin/*letter.txt");rb=MStrPrint("%d",l!=NULL);DirTreeDel(l);') == "1",
        "and it can be put back from there")
    r = run(g, "del Work\\*.dat")
    say("move 2 files that fit" in r and "Nothing was deleted." in r and there(g, home + "Work/one.dat"), "del of several asks, and No keeps them", r)
    r = run(g, "del Work\\*.dat", yes=True)
    say("move 2 files that fit" in r and "2 files are in the Recycle Bin." in r and gone(home + "Work/one.dat")
        and there(g, home + "Work/three.log"), "del by a mask: one question with the number", r)
    r = run(g, 'del "Bang\\!bang.txt"', yes=True)
    say(there(g, home + "Bang/other.txt") and there(g, home + "Bang/!bang.txt") and "Nothing can be changed" in r,
        "a name that begins with ! is never a mask for Del", r)
    r = run(g, "del Bang\\*", yes=True)
    say(there(g, home + "Bang/!bang.txt") and there(g, home + "Bang/other.txt"), "and a mask with such a file changes nothing", r)
    r = run(g, "del New", "del nothing", "del", "del a b", "del *.nothing", "del Keys.HC", "del ssh\\id.txt", "del ssh\\*",
            "del ..\\etc\\ssh\\Keys.HC", "del C:\\StartOS.HC", "del C:\\*", "del ..\\System\\*", "del /q x", yes=True)
    say(there(g, home + "Keys.HC") and there(g, home + "ssh/id.txt") and there(g, "C:/etc/ssh/Keys.HC") and there(g, "C:/StartOS.HC")
        and "rd removes an empty folder" in r and "del has no /q." in r, "del stays in bounds", r)
    r = run(g, "erase New\\plain.txt", yes=True)
    say(gone(home + "New/plain.txt"), "erase is del", r)
    # rd
    r = run(g, "rd New", "rd letter.txt", "rd nothing", "rd ssh", "rd C:\\System", "rd C:\\", "rd ..\\etc", yes=True)
    say("isn't empty" in r and there(g, home + "New") and there(g, home + "ssh/id.txt") and there(g, "C:/System"), "rd takes only an empty folder", r)
    r = run(g, "md Gone", "rd Gone", "md Gone2", "rmdir Gone2")
    say("[asks" not in r and gone(home + "Gone") and gone(home + "Gone2"), "rd of an empty folder: into the bin, without a question", r)
    # the older file under the other spelling goes, also for several files
    g.ask('DirMk("C:/Home/Spell");DirMk("C:/Home/SpellTo");FileWrite("C:/Home/Spell/a.txt","new a",5);'
          'FileWrite("C:/Home/Spell/b.txt","new b",5);FileWrite("C:/Home/SpellTo/a.txt.Z","old a",5);rb="";')
    r = run(g, "copy Spell\\*.txt SpellTo", yes=True)
    say("replace 1 there" in r and read(g, home + "SpellTo/a.txt") == "new a"
        and g.num(f"FileFind({lit(home + 'SpellTo/a.txt.Z')})") == 0
        and there(g, home + "SpellTo/b.txt"), "copy of several over a packed file: the old one doesn't stay beside the new", r)
    r = run(g, "copy Spell\\a.txt Spell\\a.txt.Z", "move Spell\\a.txt Spell\\a.txt.Z", yes=True)
    say(r.count("That is the same file") == 2 and read(g, home + "Spell/a.txt") == "new a", "a file and its packed spelling are one", r)
    # names beyond ASCII
    u = "Gr\x81\xe1e"    # CalicOS's own letters
    r = run(g, f"md {u}", f"copy letter.txt {u}\\{u}.txt", f"ren {u}\\{u}.txt \x84.txt", f"type {u}\\\x84.txt", f"dir {u}")
    say("Dear you" in r and "\x84.txt" in r, "names beyond ASCII", r)
    r = run(g, f"del {u}\\\x84.txt", f"rd {u}", yes=True)
    say(gone(home + u), "and they go again", r)
    r = run(g, "dir")
    say("1 name can't be used here" in r, "dir says how many names it can't show", r[-400:])
    # find
    r = run(g, "find letter")
    say("C:\\Home\\letter.txt\n" in r and "C:\\Home\\my letter.txt\n" in r and r.index("Home\\letter.txt") < r.index("my letter")
        and "found." in r, "find by name, the best first", r)
    r = run(g, "find LETTER my", "find *.log Work\\", "find txt letter C:\\Home\\", "find zzzqqq", "find", 'find ""')
    say("my letter.txt" in r and "Work\\three.log" in r and "Nothing found." in r and "Say what to look for" in r, "find: words, masks, a folder", r)
    r = run(g, "find Keys", "find id.txt", "find SECRET C:\\", "find Keys C:\\etc")
    say(not re.search(r"\\Keys\.HC|ssh\\id\.txt", r), "find names nothing closed", r)
    r = run(g, 'find /t "a needle"', "find /t needle box dir", "find /t SECRET", "find /t SECRET C:\\Home", "find /t zzzqqq")
    say("b.txt\n  1: b: a needle in a box" in r and "SECRET-" not in r and "Nothing found." in r, "find /t looks inside, never in closed files", r)
    r = run(g, 'find /t "letter this"', "find /t letter this")
    say(r.count("this is a letter.") == 1, "find /t: a quoted part stays together, words may stand in any order", r)
    # edit and programs: without a window only said
    r = run(g, "edit letter.txt", "edit new.txt", "edit Notes", "edit C:\\StartOS.HC", "edit Keys.HC", "edit no\\x", "edit", "edit ssh\\x",
            "edit C:\\new.txt")
    say("[editor: C:/Home/letter.txt]" in r and "[editor: C:/Home/new.txt]" in r and "Notes is a folder." in r and r.count("[editor") == 2, "edit", r)
    r = run(g, "letter.txt", "hello", "HELLO.hc", "wave", "maze", "solitaire", "C:\\Games\\Maze.HC", "C:\\Programs\\Demos\\wave", "..\\Games\\maze", "Programs\\wave")
    say("[editor: C:/Home/letter.txt]" in r and r.count("[program: C:/Home/hello.HC]") == 2 and r.count("[program: C:/Programs/Demos/wave.HC]") == 2
        and r.count("[program: C:/Games/Maze.HC") == 3 and re.search(r"\[program: C:/Games/solitaire/Run\.HC", r, re.I)
        and "There is no program or file called Programs\\wave." in r,
        "programs: this folder, Programs, Games, Demos; .HC need not be typed", r)
    r = run(g, "cd ..", "StartOS", "once", "StartOS.HC", "cd System", "StartUp\\Once", "Prompt\\MakePrompt")
    say("[program" not in r and r.count("isn't started from here") >= 3, "the system's own files are not started", r)
    r = run(g, "hello world", "hello /w", "Keys", "Keys.HC", "ssh\\id.txt", "..\\etc\\ssh\\Keys", "Notes")
    say("[program" not in r and "[editor" not in r and r.count("takes nothing after it") == 2 and "cd Notes" in r, "and nothing closed is opened", r)
    # a full disk
    free = g.num("DrvUnused('C')")
    g.ask(f'CFile *ff=FOpen("C:/Home/fill.BIN","wsn",{free // 512 - 8});rb="";', seconds=200)
    r = run(g, "copy big.txt full.txt", "copy big.txt Box")
    say(r.count("isn't enough room on drive C:") == 2 and gone(home + "full.txt") and gone(home + "Box/big.txt"),
        "a full disk is said, and nothing half is left", r)
    r = run(g, "copy big.txt letter.txt", yes=True)
    say("isn't enough room" in r and read(g, home + "letter.txt").startswith("Dear you"), "and a file that was to be replaced stays", r)
    g.ask('FClose(ff);Del("C:/Home/fill.BIN");rb="";', seconds=60)
    now = g.num("DrvUnused('C')")
    say(now >= free - (1 << 20), "the room comes back", f"{free} before, {now} after")


    # Broken off in the middle of one big file, as Ctrl-C does it: nothing of it stays
    g.ask(BIG_MAKE, seconds=200)
    g.ask('U0 Brk(CTask *t) {while (!t->fs_wr) Sleep(1);LBts(&t->task_flags,TASKf_PENDING_BREAK);}rb="";')
    free = g.num("DrvUnused('C')")
    r = g.ask(f'Spawn(&Brk,Fs,"Brk",,Fs);Free(rb);rb=CmdpRun({lit(chr(10).join(["copy big.dat big2.dat", "ver"]))});', seconds=120)
    say("Stopped: 0 of 1 files were copied." in r and "^C" in r and gone(home + "big2.dat") and "CalicOS Command Prompt, version" in r,
        "broken off in the middle of a file: said, and the prompt goes on", r)
    say(g.num("DrvUnused('C')") >= free - (1 << 20), "and the room of the unfinished file is free again")

    # A packed copy is written in one piece: a Ctrl-C then is acted on when it is whole, and it counts
    g.ask('U8 *mm=CAlloc(4<<20);FileWrite("C:/Home/mid.dat",mm,4<<20);Free(mm);rb="";', seconds=100)
    r = g.ask(f'Spawn(&Brk,Fs,"Brk",,Fs);Free(rb);rb=CmdpRun({lit(chr(10).join(["copy mid.dat mid2.dat.Z", "ver"]))});', seconds=120)
    say("1 file copied." in r and "Stopped" not in r and there(g, home + "mid2.dat.Z") and "CalicOS Command Prompt, version" in r,
        "Ctrl-C that comes when the file is already whole: said as copied, not as stopped", r)


STICK_MB = 200


def stick_args(folder):
    folder.mkdir(parents=True, exist_ok=True)
    stick, cd = folder / "stick.img", folder / "cd.iso"
    stick.unlink(missing_ok=True)
    with open(stick, "wb") as f:
        f.truncate((STICK_MB + 2) << 20)
    # One partition, FAT32
    mbr = bytearray(512)
    mbr[446:462] = struct.pack("<B3sB3sII", 0, b"\0\2\0", 0x0C, b"\xfe\xff\xff", 2048, STICK_MB * 2048)
    mbr[510:512] = b"\x55\xaa"
    with open(stick, "r+b") as f:
        f.write(mbr)
    sv.run("mkfs.fat", "-F", "32", "-s", "1", "--offset=2048", stick, str(STICK_MB * 1024))
    (folder / "cdfiles").mkdir(exist_ok=True)
    (folder / "cdfiles" / "onlyread.txt").write_text("on a CD\n")
    sv.run("xorriso", "-as", "mkisofs", "-quiet", "-J", "-R", "-o", cd, folder / "cdfiles")
    return ["-cdrom", str(cd), "-device", "qemu-xhci", "-drive", f"if=none,id=stick,format=raw,cache=unsafe,file={stick}",
            "-device", "usb-storage,id=us,drive=stick"]


def stick(g, say):
    time.sleep(8)
    r = run(g, "drives")
    usb = re.search(r"^([A-Z]): +USB ", r, re.M)
    cd = re.search(r"^([A-Z]): +CD ", r, re.M)
    say(usb and cd, "the stick and the CD have letters", r)
    if not (usb and cd):
        return
    u, c = usb[1], cd[1]
    r = run(g, f"md {u}:\\Stuff", f"copy letter.txt {u}:\\", f"copy Box {u}:\\Box /s", f"type {u}:\\Box\\In\\b.txt", f"md {u}:\\System")
    say(there(g, f"{u}:/letter.txt") and "a needle" in r and not there(g, f"{u}:/System"), "copy and md on a stick", r)
    r = run(g, f"move {u}:\\letter.txt Back.txt", f"move Back.txt {u}:\\Stuff", f"move {u}:\\Box Got-box", f"move Got-box {u}:\\Stuff", yes=True)
    say(there(g, f"{u}:/Stuff/Back.txt") and there(g, f"{u}:/Stuff/Got-box/In/b.txt") and not there(g, "C:/Home/Got-box")
        and not there(g, "C:/Home/Back.txt") and not there(g, f"{u}:/Box"), "move from one drive to another, files and folders", r)
    r = run(g, f"copy {c}:\\onlyread.txt cd.txt", f"copy letter.txt {c}:\\", f"md {c}:\\x", f"move {c}:\\onlyread.txt y.txt",
            f"del {c}:\\onlyread.txt", f"ren {c}:\\onlyread.txt z", f"edit {c}:\\new.txt", yes=True)
    say(there(g, "C:/Home/cd.txt") and not there(g, "C:/Home/y.txt") and r.count("can't be written to") >= 5,
        "a disk that can't be written to", r)
    # A drive without a Recycle Bin: deleting is for good there, and always asks
    g.ask(f"Fmt('{u}',TRUE,FALSE,FSt_REDSEA);Drv('C');rb=\"\";", seconds=120)
    say(g.num(f"BinDrive('{u}')") == 0, "the stick is a drive without a Recycle Bin now")
    g.ask(f'DirMk("{u}:/T");DirMk("{u}:/T/E");FileWrite("{u}:/T/one.txt","1",1);rb="";')
    r = run(g, f"del {u}:\\T\\one.txt", f"rd {u}:\\T\\E")
    say(r.count("[asks: delete") == 2 and there(g, f"{u}:/T/one.txt") and there(g, f"{u}:/T/E"),
        "del of one file and rd ask where it would be for good, and No keeps both", r)
    r = run(g, f"del {u}:\\T\\one.txt", f"rd {u}:\\T\\E", yes=True)
    say("1 file deleted." in r and not there(g, f"{u}:/T/one.txt") and not there(g, f"{u}:/T/E"), "and yes deletes them", r)
    g.ask(f"Fmt('{u}',TRUE,FALSE,FSt_FAT32);Drv('C');rb=\"\";", seconds=120)
    # Ctrl-Alt-C's way, without a window: the copy is broken off and its room is free again
    g.ask(BIG_MAKE, seconds=200)
    g.order(f'Free(rb);rb=CmdpRun("copy big.dat {u}:\\\\");', 1)
    time.sleep(1.5)
    r = g.answer(1, 200)
    say("1 file copied." in r, "40 MB go to the stick", r)
    g.ask(f'Del("{u}:/big.dat");rb="";', seconds=60)
    # Pulled out in the middle
    g.order(f'Free(rb);rb=CmdpRun("copy big.dat {u}:\\\\\\ncopy letter.txt {u}:\\\\\\nver");', 1)
    time.sleep(1.5)
    g.monitor("device_del us")
    r = g.answer(1, 200)
    say("1 file copied." not in r.split("ver")[0] and "CalicOS Command Prompt, version" in r, "a stick pulled out in the middle: said, and the prompt goes on", r)
    r = run(g, "dir", "copy letter.txt after.txt", f"dir {u}:")
    say("1 file copied." in r and there(g, "C:/Home/after.txt"), "and C: works as before", r[-600:])


# Names that mean something to a document, to Print or to a mask
ODD = ["$FG,4$.txt", "$$.txt", "%s%n%Q.txt", "a'b.txt", "-x.txt", "{curly}.txt", "#define.txt", "x & y.txt"]


def attack(g, say):
    """Names and lines made to do harm: they stay text."""
    for name in ODD:
        g.ask(f'FileWrite({lit("C:/Home/Odd/" + name)},"inside",6);rb="";') if name != ODD[0] else \
            g.ask(f'DirMk("C:/Home/Odd");FileWrite({lit("C:/Home/Odd/" + name)},"inside",6);rb="";')
    r = run(g, "cd Odd", "dir")
    say(all(n in r for n in ODD), "names with $, % and quotes are listed as they are", r)
    r = run(g, "cd Odd", *[f'type "{n}"' for n in ODD])
    say(r.count("inside") == len(ODD), "and shown", r)
    r = run(g, "cd Odd", *[f'copy "{n}" "2 {n}"' for n in ODD])
    say(r.count("1 file copied.") == len(ODD) and all(there(g, f"C:/Home/Odd/2 {n}") for n in ODD), "copied", r)
    for n in ODD[:3]:
        r = run(g, "cd Odd", f'find "{n}"')
        say(f"C:\\Home\\Odd\\{n}\n" in r and f"C:\\Home\\Odd\\2 {n}\n" in r and "2 found." in r,
            f"find names both files for {n}", r)
    r = run(g, "cd Odd", "del 2*", yes=True)
    say(not any(there(g, f"C:/Home/Odd/2 {n}") for n in ODD) and all(there(g, f"C:/Home/Odd/{n}") for n in ODD),
        "a mask takes what it says and no more", r)
    long = ["x" * 5000, "dir " + "a" * 5000, "del " + "b " * 1500, 'type "' + "c" * 3000, "cd " + "..\\" * 400,
            "md " + "d" * 300, "copy " + "e\\" * 200 + " f", "help " + "$" * 2000, "find " + "g " * 900, '"' * 999]
    before = tree(g)
    r = run(g, *long, "cd C:\\Home", "ver", seconds=120)
    say("CalicOS Command Prompt, version" in r and tree(g) == before, "very long lines: answered, and nothing changed", r[-900:])


# FileMove with one call, or two, made to fail: ren that changes only capitals goes by way of a second name
MOVE_HOOK = """I64 rv_calls,rv_mask;Bool (*rv_move)(U8 *src,U8 *dst);
Bool RvMove(U8 *src,U8 *dst) {if (Bt(&rv_mask,rv_calls++)) return FALSE;return (*rv_move)(src,dst);}
CHashFun *rv_f=HashFind("FileMove",Fs->hash_table,HTT_FUN);rv_move=rv_f->exe_addr;rv_f->exe_addr=&RvMove;rb="";"""


def review(g, say):
    """What a review of the code found."""
    home = "C:/Home/"

    def exact(path):    # this spelling, not the other one with or without .Z
        return g.num(f"FileFind({lit(home + path)})!=0") != 0

    def put(path, text):
        g.ask(f'FileWrite({lit(home + path)},{lit(text)},{len(text)});rb="";')

    g.ask('DirMk("C:/Home/Twin");DirMk("C:/Home/TwinTo");DirMk("C:/Home/Rv");rb="";')
    put("Twin/a.txt", "the plain one")
    put("Twin/a.txt.Z", "the packed one")
    put("TwinTo/a.txt", "the old one")
    r = run(g, "move Twin\\* TwinTo", "copy Twin\\* TwinTo", yes=True)
    say(r.count("would be one file") == 2 and exact("Twin/a.txt") and exact("Twin/a.txt.Z")
        and read(g, home + "TwinTo/a.txt") == "the old one",
        "a.txt and a.txt.Z are not moved or copied into one another", r + tree(g))

    g.ask('DirMk("C:/Home/del");DirMk("C:/Home/del/Home");rb="";')
    put("del/Home/report.txt", "one")
    put("report.txt", "two")
    r = run(g, "del\\Home\\report.txt", yes=True)
    say(exact("del/Home/report.txt") and exact("report.txt"), "a path that begins with a command's name deletes nothing", r)
    r = run(g, "dir/w", "cd..", "cd\\Home", "cd")
    say("[Notes]" in r and "C:\\Home>cd\nC:\\Home\n" in r, "dir/w, cd.. and cd\\Home still do their work", r[-400:])

    put("Rv/plain.txt", "plain words")
    r = run(g, "ren Rv\\plain.txt p.txt.Z", "move Rv\\plain.txt Rv\\q.txt.Z", "type Rv\\plain.txt")
    say(r.count("says that the file is packed") == 2 and "plain words" in r and exact("Rv/plain.txt"),
        "no file gets a .Z name without being packed", r)
    r = run(g, "copy Rv\\plain.txt Rv\\c.txt.Z", "type Rv\\c.txt")
    say("plain words" in r, "copy to a .Z name packs it", r)

    g.ask(MOVE_HOOK)
    put("Rv/case.txt", "case")
    r = g.ask(f'rv_calls=0;rv_mask=2;Free(rb);rb=CmdpRun({lit("ren Rv" + chr(92) + "case.txt CASE.txt")});')
    t = tree(g)
    say("couldn't be renamed" in r and "Rv/case.txt " in t and "CaseRename" not in t,
        "ren of capitals that fails half way: the old name is back", r + t)
    r = g.ask(f'rv_calls=0;rv_mask=6;Free(rb);rb=CmdpRun({lit("ren Rv" + chr(92) + "case.txt CASE.txt")});')
    t = tree(g)
    say("CaseRename.TMP" in r and "Rv/CaseRename.TMP " in t, "and if it can't go back, it is said where it is", r + t)
    g.ask('rv_f->exe_addr=rv_move;rb="";')

    # In a window
    w = Window(g, say)
    time.sleep(2)
    g.key("ctrl-alt-t")
    time.sleep(6)
    w.type("CmdPrompt;\n")
    w.until(lambda t: t.endswith("C:\\Home>"), 30)
    clip = 'DocDel(sys_clip_doc);sys_clip_doc=DocNew;DocPrint(sys_clip_doc,"%s",{});rb="";'
    put("a.txt", "a")
    put("a.txt.bak", "bak")
    g.ask(clip.format(lit("del " + " " * 1014 + "a.txt.bak")))
    w.type("ty")
    g.key("ctrl-v")
    time.sleep(2)
    t = w.text()
    say("Nothing was pasted." in t and t.endswith(">ty"), "a paste that doesn't fit is refused, and the line stays", t[-300:])
    w.clear_line()
    g.key("ctrl-v")
    time.sleep(2)
    w.type("\n")
    time.sleep(2)
    say(exact("a.txt") and exact("a.txt.bak"), "and no cut-off line is carried out", w.text()[-300:])
    w.clear_line()
    g.ask(clip.format(lit("type " + " " * 1012 + "lett")))
    g.key("ctrl-v")
    time.sleep(2)
    g.key("tab")
    time.sleep(2)
    t = w.text()
    say(t.endswith(" lett"), "Tab doesn't cut a name off at the end of the line", t[-100:])
    w.clear_line()

    g.ask('DirMk("C:/Home/Stale");DirMk("C:/Home/StaleTo");rb="";')
    put("Stale/a.q", "new a")
    put("Stale/b.q", "new b")
    put("StaleTo/a.q", "old a")
    w.type("copy Stale\\*.q StaleTo\n")
    time.sleep(4)
    put("StaleTo/b.q", "made meanwhile")
    g.key("right", "ret")
    w.until(lambda t: t.endswith("C:\\Home>"), 40)
    time.sleep(1)
    t = w.text()
    say(read(g, home + "StaleTo/b.q") == "made meanwhile" and "appeared" in t,
        "a file that appears while the question waits is not replaced", t[-400:])

    rows, cols = g.num("cmdp_front->rows"), g.num("cmdp_front->cols")
    put("wrap.txt", "TOP-MARK\n" + "s\n" * (rows - 3) + "z" * (3 * cols) + "\nEND-MARK\n")
    w.type("cls\n")
    w.until(lambda t: t == "C:\\Home>")
    w.type("type wrap.txt /p\n")
    t = w.until(lambda t: "Press a key to go on" in t)
    shown = sum(max(1, (len(x) + cols - 1) // cols) for x in t[t.find("TOP-MARK"):].rstrip("\n").split("\n"))
    w.shot("wrap")
    say("TOP-MARK" in t and shown <= rows, f"/p: {shown} rows up to the pause in a window of {rows}", t[-300:])
    g.key("spc")
    t = w.until(lambda t: t.endswith("C:\\Home>"))
    say(t.count("z") == 3 * cols and "END-MARK" in t, "and the rest follows, all of it", t[-300:])


PARTS = {"attack": attack, "lang": lang, "fuzz": fuzz, "window": window, "change": change, "stick": stick,
         "review": review}


def main():
    image = Path(sys.argv[1]).resolve()
    src = "--src" in sys.argv
    parts = [a for a in sys.argv[2:] if a in PARTS] or list(PARTS)
    say = Check()
    for part in parts:
        print(f"-- {part}", flush=True)
        t0 = time.time()
        g = guest(image, part, src, stick_args(ROOT / "build" / f"prompt-{part}") if part == "stick" else ())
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
