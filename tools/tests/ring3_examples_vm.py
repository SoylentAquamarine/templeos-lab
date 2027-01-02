#!/usr/bin/env python3
"""The examples, started as Files starts them: python3 -B tools/tests/ring3_examples_vm.py build/calicos-REV.raw [N/M] [NAME...]

Those in WALLED must run behind walls, without an error and without a question. Nothing in that folder but Sqlite.HC
may start with the system's rights by itself: a few that need them (ASKS) must not get them without a question.
N/M: one part of M, to run parts side by side; all in one take about 10 minutes. Every example must be in that list or in the table of docs/ring3/STILL-RING-0.md.
"""
import re
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import attic  # noqa: E402
from tools.tests.ssh_guest import Guest  # noqa: E402

OUT = ROOT / "build/ring3_examples"
FOLDERS = [ROOT / "src/Programs/Examples", attic.FOLDER]  # those in the image, and those put in for this test
WALLED = """Asm/BuzzFizz Asm/DivByHand Asm/MulByHand Asm/PutDec DateTime Define Exceptions Graphics/3DPoly Graphics/BSpline
    Graphics/Bounce Graphics/Box Graphics/Collision Graphics/CommonAncestor Graphics/Elephant Graphics/Extents
    Graphics/Life Graphics/Lines Graphics/LowPassFilter Graphics/MathAudioDemo Graphics/MouseDemo Graphics/NetOfDots
    Graphics/Pick Graphics/Pick3D Graphics/PredatorPrey Graphics/RotateTank Graphics/ScrollBars Graphics/Shadow
    Graphics/Slider Graphics/SpritePlot Graphics/SpritePlot3D Graphics/Symmetry KeyBitMap MsgLoop NullCase Print
    RadixSort RandDemo ScrnCodes Snd/OhGreat SubIntAccess SubSwitch Templates/Game1 Templates/Registry1""".split()
ASKS = ["Directives", "DolDoc/TextDemo", "MultiCore/Lock", "PullDownMenu", "RegistryDemo"]
MENU = {"Templates/Game1": "Play"}  # An entry of its own menu
# What a program says when it has run: the same words as with the system's rights
SAYS = {"Asm/DivByHand": "123456/10=12345", "Asm/MulByHand": "0x0123466789ABCDEF*0x1000001=0x", "ParenWarn": "",
        "Graphics/SpritePlot": "Image size:167", "Exceptions": "", "SubIntAccess": "q.i32[0].i8[1]",
        "MsgLoop": "Use msg_code defines in", "RandDemo": "A task starts with Seed(0) by dft."}  # Of a link, the words
BAD = ["ring 3 yet", "was stopped", "can't run behind walls", "ERROR", "full rights", "needs something"]
fails = []


def say(ok, text):
    print("PASS" if ok else "FAIL", text, flush=True)
    if not ok:
        fails.append(text)


def table():
    """Every example is accounted for"""
    everything = {str(p.relative_to(f))[:-3] for f in FOLDERS for p in f.rglob("*.HC")}
    walled, text = set(WALLED), (ROOT / "docs/ring3/STILL-RING-0.md").read_text()
    say(walled <= everything, f"the list names only examples that are there: {sorted(walled - everything)}")
    stay = {n for n in everything if f"`{n}`" in text}
    say(not walled & stay, f"none is in the list and in the table: {sorted(walled & stay)}")
    say(walled | stay == everything, f"none is missing in both: {sorted(everything - walled - stay)}")


def one(g, name, walled):
    f = f"C:/Programs/Examples/{name}.HC.Z"
    g.ask(f'et2=NULL;et=User("PopUpFile(\\"{f}\\",FALSE,NULL,&et2);\\n");Sleep(500);rb=StrNew("ok");')
    text = ""
    for _ in range(12):
        time.sleep(1)
        text = g.ask('if (TaskValidate(et2)) rb=DocSave(DocPut(et2)); else rb=StrNew("GONE");')
        in3 = g.num("TaskValidate(et2) && et2->r3_proc!=NULL")
        if in3 or "ans=" in text or [b for b in BAD if b in text]:
            break
    g.key("spc")
    time.sleep(1)
    text = g.ask('if (TaskValidate(et2)) rb=DocSave(DocPut(et2)); else rb=StrNew("GONE");')
    (g.folder / (name.replace("/", "-") + ".txt")).write_text(text)
    g.shot(name.replace("/", "-"))
    if walled and name in MENU:
        say(g.num(f'TaskValidate(et2) && et2->cur_menu && MenuEntryFind(et2->cur_menu,"{MENU[name]}")!=NULL') == 1,
            f"{name}: its own menu is there")
    ring0 = "ExeFile2" in text
    wrong = [b for b in BAD if b in text]
    if walled:
        say(not ring0 and not wrong and "GONE" not in text and SAYS.get(name, "") in text,
            f"{name}: behind walls{', still running' if in3 else ''} {wrong if wrong else ''}{' RING 0' if ring0 else ''}")
    else:
        say(not ring0, f"{name}: no full rights without a question{' RING 0' if ring0 else ''}")
    g.ask('if (TaskValidate(et2)) Kill(et2,FALSE);Sleep(300);if (TaskValidate(et)) Kill(et,FALSE);'
          'Sleep(500);rb=MStrPrint("%d",TaskValidate(et));')
    say(g.num("TaskValidate(et)") == 0, f"{name}: and it ends")


LINKS = [  # What a program prints, and what its window shows
    ('A $LK,"one",A="FI:C:/etc/x"$ B', "A one B"), ('$LK+PU,"two"$', "two"), ('$FG,4$red$FG$LK,"no"$', 'redLK,"no"$$'),
    ('$LK,"a"$$LK,"b"$', "ab"), ('$$LK,"three"$$', '$$LK,"three"$$'), ('$LK,""$x', "x"), ('$LK,"open', '$$LK,"open'),
    ('$LK$', "$$LK$$"), ("5$ $LK,\"c\"$", "5$$ c"), ('$MA,"bad",LM="Beep;"$', '$$MA,"bad",LM="Beep;"$$'),
    ('$LK,"$MA,1$",A="x"$', '$$LK,"$$MA,1$$",A="x"$$')]


def links(image, folder):
    """Of a link in printed text a program shows the words, and nothing of it is a command"""
    lines = [f"{i}:{a}:".replace("$", "$$").replace('"', '\\"') for i, (a, _) in enumerate(LINKS)]
    source = "U0 T()\n{\n" + "".join(f'  "{x}\\n";\n' for x in lines) + "}\nT;\n"
    g = Guest(image, folder, extra=[("Home/Lk.HC", source.encode())])
    g.ask('Adam("CTask *et=NULL,*et2=NULL;");rb=StrNew("ok");')
    g.ask('et=User("DocClear;R3App(\\"C:/Home/Lk.HC\\");\\n");Sleep(4000);')
    text = re.sub(r"\$FG,4\$|\$FG\$", "", g.ask('rb=DocSave(DocPut(et));'))
    for i, (a, b) in enumerate(LINKS):
        say(f"{i}:{b}:" in text, f"printed {a!r}: shown as {b!r}")
    if any(f"{i}:{b}:" not in text for i, (_, b) in enumerate(LINKS)):
        print(text)
    g.ask("Kill(et,FALSE);Sleep(500);")
    return g


def main():
    image, args = Path(sys.argv[1]).resolve(), sys.argv[2:]
    n = m = 1
    if args and re.fullmatch(r"\d+/\d+", args[0]):
        n, m = map(int, args.pop(0).split("/"))
    names = args or (WALLED + ASKS)[n - 1::m]
    if n == 1:
        table()
    folder = OUT / str(n)
    folder.mkdir(parents=True, exist_ok=True)
    image = attic.image(image, folder / "examples.raw")
    g = None
    try:
        if n == 1 and not args:
            g = links(image, folder)
        for name in names:
            try:
                if not g:
                    g = Guest(image, folder)
                    g.ask('Adam("CTask *et=NULL,*et2=NULL;");rb=StrNew("ok");')
                one(g, name, name in WALLED)
            except (TimeoutError, RuntimeError, OSError, ValueError) as e:
                say(False, f"{name}: the computer stopped answering ({type(e).__name__})")
                if g:
                    g.shot(name.replace("/", "-") + ".stopped")
                    g.stop()
                g = None
    finally:
        if g:
            g.stop()
        (folder / "disk.raw").unlink(missing_ok=True)
        image.unlink(missing_ok=True)
    print(f"{len(fails)} failures")
    sys.exit(bool(fails))


if __name__ == "__main__":
    main()
