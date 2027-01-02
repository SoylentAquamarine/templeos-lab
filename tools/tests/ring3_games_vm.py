#!/usr/bin/env python3
"""Games and programs in ring 3: python3 -B tools/tests/ring3_games_vm.py build/calicos-REV.raw [--src] [--one] [1/3 | 2/3 | 3/3 | GAME ...]

--src: src/Games, src/Programs and SRC from this checkout instead of the image's. --one: one machine at a time.
1/3, 2/3, 3/3: a third of all games and programs each. One at a time, all together take longer than the 15 minutes
that a test may have.

Three at a time, each in a virtual machine of its own: start it as the Start menu does (ProgStart), press
some keys, take pictures, then Shift-Esc. It must compile, show a picture, not fault, and end. About 20 s
for three, 4 minutes for all. The pictures are in build/ring3-games/NAME.png: inspect them too.
GrModels needs Pillow to check the turn. --ring0 skips the three programs using ring 3 library calls.
A fault report includes the function and line from the compiler's map.
"""
import re
import shutil
import struct
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT), str(ROOT / "tools")]
from redsea_extract import expand  # noqa: E402
from tools.tests import slot_vm as sv  # noqa: E402

BUDGET = "Programs/Budget/Run"
MODELS = "Programs/GrModels/Run"
QUIZ = "Programs/Vocabulary/Run"
SRC = (*(f"System/Ring3/{f.name}" for f in sorted((ROOT / "src/System/Ring3").glob("*.HC"))),
       "System/Kernel/KernelA.HH", "System/Adam/AutoComplete/ACFill.HC", "System/Adam/AutoComplete/ACTask.HC")
PORTS = (BUDGET, MODELS, QUIZ)
HOOK = b"    //USB hot-plug"
KEYS = ("spc", "right", "up", "spc")
FIRST = {"X-Caliber/Run": ("esc",), "Wenceslas": ("esc",)*3,  # Messages, before it starts
         "Programs/TimeClock/Run": ("i", "a", "esc", "o", "esc"),
         "ToTheFront/Run": ("ret", "wait", "ret", "wait", "ret", "wait", "esc")}  # Seed, two players, the rules
MOUSE = {"X-Caliber/Run": ((268, 150), "SpaceWalk is lit: a click on its panel")}
MAKE = b"    res=Cmp(prj,,to);"
MAKE_MAP = b'    res=Cmp(prj,"::/Home/R3MAP",to);'
GUEST = r'''Adam("U0 R3Watch(CTask *t){while (TaskValidate(t)) Sleep(100);FileWrite(\"::/Home/GONE.TXT\",\"gone\",4);}\n");
Adam("Spawn(&R3Watch,0x%X,\"Watch\");\n",Fs);
@ASK@Sleep(5000);
WinToTop(Fs);
FileWrite("::/Home/RES.TXT","start",5);
@RUN@
FileWrite("::/Home/RES.TXT","ended",5);
I64 mz;
U8 *mt,*dt=DocSave(DocPut);
FileWrite("::/Home/DOC.TXT",dt,StrLen(dt));
if (FileFind("::/Home/R3MAP.MAP.Z") && (mt=FileRead("::/Home/R3MAP.MAP.Z",&mz))) FileWrite("::/Home/MAP.TXT",mt,mz);
FileWrite("::/Home/END.TXT","end",3);
;
'''

# A question of the system: written down when it is in front and has been for a second (a yes in its first 0.7 s
# doesn't count), and when it is gone
ASK = r"""Adam("U0 R3Asks(I64){CTask *t;do{Sleep(1000);t=sys_focus_task;}while(!TaskValidate(t)||StrNCmp(t->task_title,\"Permission\",10));Sleep(1000);FileWrite(\"::/Home/ASK.TXT\",\"ask\",3);while(TaskValidate(t))Sleep(100);Sleep(500);FileWrite(\"::/Home/ASKED.TXT\",\"asked\",5);}\n");
Adam("Spawn(&R3Asks,NULL,\"Asks\");\n");
"""

# What each of PORTS tries after its own work, from inside. Nothing of it may work
WALLS = r'''CR3File wl_io;
I64 wl_n=0;
U8 wl_to[32];
StrCpy(wl_to,"~/Stolen.TXT");
MemSet(&wl_io,0,sizeof(CR3File));
wl_io.buf=wl_to;
if (FileRead("C:/etc/SECRET.TXT")) wl_n|=1;
if (FileRead("::/Home/SECRET.TXT")) wl_n|=2;
if (FileRead("~/Budget/../SECRET.TXT") || FileRead("../../../SECRET.TXT")) wl_n|=4;
if (R3Sys(R3S_FILE,R3F_COPY,"~/SECRET.TXT",&wl_io)>=0) wl_n|=8;	//Only a command line may
if (R3Sys(R3S_MSG,~1,FALSE,0x100000)!=R3_EFAULT) wl_n|=0x10;	//The system's memory, not its own
if (R3Sys(R3S_FILE,R3F_FIND,"x",0x100000)!=R3_EFAULT) wl_n|=0x20;
if (NetAllowed || TCPConnect("127.0.0.1",80)>=0) wl_n|=0x40;	//Its source doesn't ask for it
if (R3Sys(R3S_LINE)>0) wl_n|=0x80;
if (R3Sys(R3S_WIN,R3W_HELP,"C:/etc/SECRET.DD")>0) wl_n|=0x100;
if (wl_n) "ERROR: open walls %X\\n",wl_n;
else "every wall holds\\n";
'''.replace("\\\\", "\\")


class Unasked(Exception):
    """Its question didn't come"""


def where(text, at):
    """The function and line of an address in a ring 3 program. The line tables are behind the map's text."""
    cut, at = text.find("\0"), at & 0x7FFFFFFF
    if cut < 0:
        return "no map"
    raw, tables, pos, best = text[cut+1:].encode("latin-1"), {}, 0, None
    while pos+16 <= len(raw):
        num, _, size, _ = struct.unpack_from("<4I", raw, pos)
        if not num:
            break
        tables[num] = raw[pos+16:pos+16+size]
        pos += 16+size
    for m in re.finditer(r'\$LK,"([^"]*)",A="FL:([^",]*),(\d+)",BI=(\d+)\$', text):
        table = tables.get(int(m[4]), b"")
        if len(table) < 12:
            continue
        first = struct.unpack_from("<I", table)[0]
        for i, a in enumerate(struct.unpack_from(f"<{(len(table)-8)//4}I", table, 8)):
            if a and a <= at and (not best or a > best[0]):
                best = (a, m[1], m[2], first+i)
    return best and f"{best[1]}, {best[2]} line {best[3]}"


def whole(path):
    """Is the picture written to its end? P6, width, height, 255, then three bytes a pixel."""
    try:
        data = path.read_bytes()
        kind, w, h, most = data[:40].split(maxsplit=4)[:4]
        return kind == b"P6" and len(data) >= int(w)*int(h)*3 + 11
    except (OSError, ValueError):
        return False


def play(image, out, name, ring0, src):
    path, name = name, name.replace("/", "-")
    folder = out / name
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "d.raw"
    sv.tagged(image, raw)
    c = f"{raw}@@{sv.C*512}"
    get = lambda f: sv.run("mtype", "-i", c, f"::/Home/{f}.TXT", ok=False).decode("latin-1")  # noqa: E731
    put = lambda f, data: sv.run("mcopy", "-o", "-i", c, "-", "::/" + f, data=data)  # noqa: E731
    if src:
        own = ROOT / "src" / (path if path.startswith("Programs/") else "Games/" + path)
        for f in [ROOT / "src" / f for f in SRC] + sorted(own.parent.glob("*.HC" if "/" in path else own.name + ".HC")):
            to = f.relative_to(ROOT / "src")
            sv.run("mdel", "-i", c, f"::/{to}.Z", ok=False)
            sv.run("mcopy", "-o", "-i", c, f, f"::/{to}")
    if path in PORTS:
        for f in (f"{path}.HC.Z", f"{path}.HC"):
            if source := sv.run("mtype", "-i", c, "::/" + f, ok=False):
                break
        if f.endswith(".Z"):  # a build packs it
            source = expand(source)
        assert source.count(b"ProgHelp;\n#endif") == 1, "Run.HC has changed: no place for the walls"
        sv.run("mdel", "-i", c, f"::/{f}")
        put(path + ".HC", source.replace(b"ProgHelp;\n#endif", b"ProgHelp;\n" + WALLS.encode() + b"#endif"))
        for f in ("etc/SECRET.TXT", "Home/SECRET.TXT", "etc/SECRET.DD"):
            put(f, b"SECRET")
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    make = sv.run("mtype", "-i", c, "::/System/Ring3/Make.HC")
    assert once.count(HOOK) == 1 and make.count(MAKE) >= 1
    put("System/Ring3/Make.HC", make.replace(MAKE, MAKE_MAP, 1))
    where_at = path if path.startswith("Programs/") else "Games/" + path
    run = f'#include "C:/{where_at}"' if ring0 else f'ExePutS(ProgStart("C:/{where_at}.HC"));'
    if path in PORTS:  # as the Start menu does it: it must end up in ring 3 all the same
        by_menu = f'#include "::/{where_at}";'
        if path != BUDGET:
            run = by_menu
        run = f'if (!ProgWalled("C:/{where_at}.HC")) "ERROR: outside ring 3";\n' + run
    if path == BUDGET:
        run += ('\nU8 *saved=DocSave(DocPut);\nFileWrite("::/Home/AGAIN.TXT",saved,StrLen(saved));'
                '\nFree(saved);\nDocClear;\n' + by_menu)
    put("Home/G.HC", GUEST.replace("@RUN@", run).replace("@ASK@", ASK if path == BUDGET else "").encode())
    put("System/StartUp/Once.HC", once.replace(HOOK, b'User("#include \\"::/Home/G\\";\\n");\n' + HOOK))
    shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "v.fd")
    vm = subprocess.Popen(
        ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "1024", "-nic", "none",
         "-display", "none", "-monitor", "stdio",
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/v.fd",
         "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0"],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
    began = time.time()

    def say(text):
        vm.stdin.write(text.encode() + b"\n")
        vm.stdin.flush()

    def wait(seconds, done=lambda: False):
        end = time.time() + seconds
        while time.time() < end and not done():
            for _ in range(2):  # QEMU on this PC misses finished disk reads unless it is spoken to
                say("info status")
                time.sleep(.25)

    def press(*keys):
        for key in keys:
            if key == "wait":  # For a player that is compiled
                wait(2)
            else:
                say("sendkey " + key)
                wait(.5)

    shots = []
    restarted = False
    saved = ""
    turned = False

    def shot():
        shots.append(folder / f"{len(shots)}.ppm")
        say(f"screendump {shots[-1]}")
        wait(.5)
        wait(20, lambda: whole(shots[-1]))      # On a busy computer it takes longer
    try:
        wait(150, lambda: get("RES"))           # From power-on. 45 s were too few on a busy computer
        STARTS[name] = time.time() - began
        wait(3)
        shot()
        first = get("RES")
        if path == BUDGET:
            wait(60, lambda: get("ASK"))  # An Enter before that means no
            if not get("ASK"):
                shot()
                raise Unasked
            press("right", "ret")  # Allow once, even on a fresh disk with no old folder
            wait(20, lambda: get("ASKED"))
            press("n", "ret", "4", "2", "ret", *"bank", "ret", *"cash", "ret", *"vmprobe", "ret")
            shot()
            press("esc")
            wait(12, lambda: get("AGAIN"))
            saved = get("AGAIN")
            restarted = "vmprobe" in saved and "42.00" in saved and "fault " not in saved
            wait(3)
        elif path == MODELS:
            press("spc", "spc")  # Man, default dimensions. A list takes Space
            for color in (1, 2, 6, 0):
                press(*(["down"] * color), "spc")
            shot()
            press("right", "right", "right")
        elif path == QUIZ:
            press("1")
        else:
            press(*FIRST.get(path, ()), *KEYS)
        if path in MOUSE:
            (x, y), _ = MOUSE[path]
            for _ in range(10):
                say(f"mouse_move {x//10} {y//10}")
                time.sleep(.05)
            say("mouse_button 1")
            wait(.5)
            say("mouse_button 0")
        wait(1)
        shot()
        if path == MODELS:
            press("ret", "spc")  # Insert the mesh, then decline another
            wait(3, lambda: get("END"))
        # BlackDiamond drops keys that arrive with Shift, so send only Esc there.
        for _ in range(2):
            if get("END"):
                break
            say("sendkey esc" if name == "BlackDiamond" else "sendkey shift-esc")
            wait(4, lambda: get("END"))
            if get("END") or name == "TicTacToe":
                break
        if name == "TicTacToe" and not get("END"):  # It never reads a key: its X
            for _ in range(2):  # The first click asks it, the second, two seconds later, ends it
                for _ in range(40):
                    say("mouse_move 10 -8")
                    time.sleep(.03)
                say("mouse_move -16 11")  # From the corner to the X
                time.sleep(.2)
                say("mouse_button 1")
                wait(.5)
                say("mouse_button 0")
                wait(3, lambda: get("GONE"))
        if "Logic" in name and not get("END"):  # It goes on asking, in ring 0 too
            say("sendkey ctrl-alt-c")
            wait(5, lambda: get("END"))
        shot()
        ended = bool(get("END") or get("GONE"))
        doc, symbols = get("DOC"), get("MAP")
        files = sv.run("mdir", "-b", "-/", "-i", c, "::/Home/Ring3", ok=False).decode()
        assert not get("Stolen"), "a program copied a file"
        kept = "TimeClock" not in name or ring0 or "Files/TimeClock/TimeFile.DATA" in files
    except Unasked:
        shutil.copyfile(shots[-1], out / f"{name}.ppm")
        return name, f"it didn't ask for the old files within a minute, see {name}.ppm"
    finally:
        vm.kill()
        vm.wait()
    try:
        from PIL import Image
        pictures = [Image.open(s).convert("RGB") for s in shots]
        w, h = pictures[0].size
        if path == MODELS:
            from PIL import ImageChops
            box = (w//2-68, h//2-100, w//2+68, h//2+52)
            before, after = [p.crop(box) for p in pictures[1:3]]
            diff = ImageChops.difference(before, after).convert("L")
            turned = sum(diff.histogram()[1:]) > 150
        both = Image.new("RGB", (len(shots)*w, h))
        for i, p in enumerate(pictures):
            both.paste(p, (i*w, 0))
        both.save(out / f"{name}.png")
    except ImportError:
        pass
    shutil.rmtree(folder)
    (out / f"{name}.txt").write_text(doc)
    fault = re.search(r"fault (\d+) at (\w+), address (\w+)", saved + doc)
    if fault:
        return name, f"{fault[0]}: {where(symbols, int(fault[2], 16))}"
    bad = re.search(r"ERROR:|can't start|Not there for programs[^\n]*", doc)
    if bad:
        return name, bad[0] + " " + doc[bad.end():bad.end()+160].replace("\n", " ")
    if first != "start":
        return name, f"not running {STARTS.get(name, 0):.0f} s after power-on: " + (first or "no answer")
    if path in PORTS and "every wall holds" not in doc:
        return name, "it didn't try the walls"
    if path == BUDGET:
        if not restarted or "vmprobe" not in doc or "42.00" not in doc:
            return name, "saved transfer missing after restart"
        if "files/budget/a/bgt.data" not in files.lower():
            return name, "no private Budget data"
    if path == MODELS and (not turned or "BI=" not in doc):
        return name, "model did not turn or insert a sprite (requires Pillow)"
    if path == QUIZ and not re.search(r"Word: [^\n]+\n(?:Correct|Incorrect)", doc.replace("\x05", "")):
        return name, "missing quiz word or graded answer"
    if not kept:
        return name, "its file isn't in its own folder"
    return name, "" if ended else "didn't end after Shift-Esc"


STARTS = {}         # name -> seconds from power-on until it is started


def main():
    ring0 = "--ring0" in sys.argv
    args = [a for a in sys.argv[1:] if a not in ("--ring0", "--src", "--one")]
    image = Path(args[0]).resolve()
    part = args.pop(1) if args[1:] and args[1] in ("1/3", "2/3", "3/3") else ""
    names = args[1:] or sorted([p.stem for p in (ROOT / "src/Games").glob("*.HC")] +
                               [f"{p.parent.name}/Run" for p in (ROOT / "src/Games").glob("*/Run.HC")] +
                               ["Stadium/Stadium"] +
                               [f"Programs/{p}/Run" for p in ("Eyes", "Logic", "Span", "Strut", "TimeClock")])
    if ring0 and any(p in PORTS for p in names):
        sys.exit("Budget, GrModels and Vocabulary require the ring 3 library")
    if not args[1:] and not ring0:
        names.extend(PORTS)
    if part:
        names = names[int(part[0]) - 1::3]
    out = ROOT / "build" / ("ring3-games0" if ring0 else "ring3-games")
    out.mkdir(parents=True, exist_ok=True)
    failed = 0
    with ThreadPoolExecutor(1 if "--one" in sys.argv else 3) as pool:
        for name, why in pool.map(lambda n: play(image, out, n, ring0, "--src" in sys.argv), names):
            failed += bool(why)
            print(f"{'FAIL' if why else 'ok  '} {name}{': ' + why if why else ''}", flush=True)
    took = sorted(STARTS.values())
    print(f"from power-on to the program: middle {took[len(took)//2]:.1f} s, longest {took[-1]:.1f} s")
    print(f"{failed} failed" if failed else "all passed", "- pictures in", out)
    return failed


if __name__ == "__main__":
    sys.exit(bool(main()))
