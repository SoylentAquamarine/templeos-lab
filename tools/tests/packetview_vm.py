#!/usr/bin/env python3
"""The Packet Viewer behind walls: python3 -B tools/tests/packetview_vm.py build/calicos-REV.raw [--src]

Files and filters as test_packetview.py expects them, in ring 3. The question before a capture: No is ready, a
yes ends with the window. Frames are listed, and are gone from the system's memory afterwards. Programs that may
not see frames get none. About 5 minutes. Pictures in build/packetview: look at them too.
--mouse: only the clicks, the wheel and the scroll bars.
--src: the sources of the viewer and of the system's side from this checkout, not those of the image.
"""
import re
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv  # noqa: E402
from tools.tests import test_packetview as tp  # noqa: E402
from tools.tests.ssh_guest import Guest  # noqa: E402

OUT = ROOT / "build/packetview"
SRC = [f"System/Network/{n}.HC" for n in ("CapLib", "NetCapture", "PktView", "PacketView", "NetPkt", "Net")] + [
    f"System/Ring3/{n}.HC" for n in ("Capture", "Host", "Allow", "GrLib")] + ["System/Kernel/KernelA.HH"]
NEEDS = '#needs packets "to test"\n'
TRY = '''U0 Say(U8 *name,I64 val) {"%s=%d\\n",name,val;}
U8 *f=CAlloc(4096);
Say("last",R3Sys(R3S_CAPTURE,R3C_LAST));
Say("read",R3Sys(R3S_CAPTURE,R3C_READ,1,f));
Say("start",R3Sys(R3S_CAPTURE,R3C_START));
'''
EDGE = '''Sleep(3000);
Say("some",R3Sys(R3S_CAPTURE,R3C_LAST)>0);
Say("good",R3Sys(R3S_CAPTURE,R3C_READ,1,f));
I64 i,bad=0;
for (i=f(I64 *)[2];i<2048;i++) if (f[25+i]) bad++;
Say("rest",bad);
Say("null",R3Sys(R3S_CAPTURE,R3C_READ,1,0));
Say("kernel",R3Sys(R3S_CAPTURE,R3C_READ,1,0x100000));
Say("high",R3Sys(R3S_CAPTURE,R3C_READ,1,-0x1000));
Say("none",R3Sys(R3S_CAPTURE,R3C_READ,0,f));
Say("minus",R3Sys(R3S_CAPTURE,R3C_READ,-5,f));
Say("later",R3Sys(R3S_CAPTURE,R3C_READ,1000000,f));
Say("what",R3Sys(R3S_CAPTURE,99,1,f));
'''
NO = {"last": -13, "read": -13, "start": -13}
# Where it is, its source, whether the person is asked (and says yes), what it gets
PROGS = {
    "person": ("Home/Cap1.HC", NEEDS + TRY, False, NO),
    "silent": ("System/Cap2.HC", TRY, False, NO),
    "network": ("System/Cap3.HC", NEEDS + '#needs network "to send"\n' + TRY + 'Say("net",NetAllowed);\n', False, {**NO, "net": 0}),
    "games": ("Games/Cap4.HC", NEEDS + TRY, False, NO),
    # Its name is System-Cap6, but it isn't in C:/System
    "alike": ("Programs/System/Cap6/Run.HC", NEEDS + TRY, False, NO),
    "yes": ("System/Cap5.HC", NEEDS + TRY + EDGE, True,
            {"last": -13, "read": -13, "start": 1, "some": 1, "good": 1, "rest": 0, "null": -14, "kernel": -14, "high": -14,
             "none": 0, "minus": 0, "later": 0, "what": -38}),
}
fails = []


def say(ok, text):
    print("PASS" if ok else "FAIL", text, flush=True)
    if not ok:
        fails.append(text)


class Viewer(Guest):
    def put(self, name, data):
        if name == "Home/Gu.HC":
            for n in SRC if "--src" in sys.argv else ():
                Guest.put(self, n, (ROOT / "src" / n).read_bytes())
                sv.run("mdel", "-i", self.c, "::/" + n + ".Z", ok=False)
            folder = "Home/Ring3/Files/System-Network-PvTest.HC"
            sv.run("mmd", "-i", self.c, "::/Home/Ring3", "::/Home/Ring3/Files", "::/" + folder, ok=False)
            for n, d in tp.files().items():
                Guest.put(self, f"{folder}/{n}", d)
                Guest.put(self, "Home/" + n, d)
            Guest.put(self, "System/Network/PvTest.HC", tp.guest().encode("latin-1"))
            sv.run("mmd", "-i", self.c, "::/Programs/System", "::/Programs/System/Cap6", ok=False)
            for where, source, _, _ in PROGS.values():
                Guest.put(self, where, source.encode())
        Guest.put(self, name, data)

    def run(self, line):
        """A window of its own; its number is in pt"""
        line = line.replace("\\", "\\\\").replace('"', '\\"')
        self.ask(f'pt=User("DocClear;{line}\\n");Sleep(500);rb=StrNew("ok");')

    def text(self):
        return self.ask('if (TaskValidate(pt)) rb=DocSave(DocPut(pt)); else rb=StrNew("GONE");')

    def asked(self):
        return self.num("TaskValidate(pt) && TaskValidate(pt->popup_task)") == 1

    def until(self, what, seconds=30):
        end = time.time() + seconds
        while time.time() < end:
            if self.num(what):
                return True
            time.sleep(.5)
        return False

    def close(self):
        self.ask('if (TaskValidate(pt)) Kill(pt,FALSE);Sleep(700);rb=StrNew("ok");')

    def wiped(self):
        """Nothing of a capture is left in the system"""
        return self.num("!cap_on && !cap_owner && !cap_seq && !cap_ring[0].size && !cap_ring[0].data[0](I64) && !cap_ring[5].size") == 1


def programs(g):
    for name, (where, _, yes, want) in PROGS.items():
        g.run(f'R3App("C:/{where}");')
        if yes:
            say(g.until("TaskValidate(pt->popup_task)"), f"{name}: the person is asked")
            g.shot("question")
            time.sleep(1)
            g.key("right", pause=.3)
            g.key("ret")
        for _ in range(14):  # Each of these goes over the network
            time.sleep(.5)
            g.num("1")
        if not yes:
            say(not g.asked(), f"{name}: nobody is asked")
        text = g.text()
        got = dict(re.findall(r"(\w+)=(-?\d+)$", text, re.M))
        got = {k: got.get(k) for k in want}
        say(got == {k: str(v) for k, v in want.items()}, f"{name}: {got}")
        g.close()
        say(g.wiped(), f"{name}: nothing is left")


def viewer(g):
    g.run('PacketView;"back\\n";')
    say(g.until("pt->r3_proc!=NULL && pt->cur_menu!=NULL"), "the viewer runs in ring 3")
    time.sleep(1.5)
    g.shot("empty")
    g.key("f5")
    say(g.until("TaskValidate(pt->popup_task)"), "Start asks")
    time.sleep(1)
    g.key("ret")  # What is ready: No
    time.sleep(1)
    say(not g.asked() and g.num("cap_on") == 0, "Enter is No: nothing is captured")
    g.shot("no")
    g.key("f5")
    g.until("TaskValidate(pt->popup_task)")
    time.sleep(1)
    g.key("right", pause=.3)
    g.key("ret")
    say(g.until("cap_on && cap_owner==pt"), "after a yes it captures")
    for _ in range(6):
        time.sleep(.5)
        g.num("1")
    say(g.num("cap_seq") > 3, "frames come in")
    g.key("home", pause=.3)
    g.shot("frames")
    g.key("f6")
    time.sleep(1)
    say(g.num("cap_on") == 0, "Stop")
    g.key("f5")
    time.sleep(1.5)
    say(not g.asked() and g.num("cap_on") == 1, "Start again in the same window: no second question")
    g.key("ctrl-f", pause=.3)
    g.type("udp")
    g.key("ret")
    time.sleep(1)
    g.shot("filter")
    g.key("ctrl-f", pause=.3)
    for _ in range(3):
        g.key("backspace")
    g.key("ret")
    g.key("ctrl-s")
    time.sleep(2)
    g.shot("save")
    g.key("ret")
    time.sleep(3)
    g.shot("saved")
    g.key("shift-esc")
    time.sleep(2)
    say("back" in g.text(), "closed, and the terminal is back")
    say(g.wiped(), "the system's copy is wiped")
    where = g.ask('CDirEntry *ce=FilesFind("C:/capture.pcap",FUF_RECURSE|FUF_JUST_FILES|FUF_FLATTEN_TREE);'
                  'if (ce) rb=MStrPrint("%s %d",ce->full_name,ce->size); else rb=StrNew("-");', 60)
    say(where != "-" and int(where.split()[-1]) > 100, f"saved: {where}")
    g.close()
    if where != "-":  # The file, as others read it
        g.run(f'PacketView("{where.rsplit(" ", 1)[0]}");')
        time.sleep(4)
        g.shot("reopened")
        g.close()
    g.run("PacketView;")
    g.until("pt->r3_proc!=NULL && pt->cur_menu!=NULL")
    time.sleep(1.5)
    g.key("f5")
    say(g.until("TaskValidate(pt->popup_task)"), "a new window asks again")
    time.sleep(1)
    g.key("right", pause=.3)
    g.key("ret")
    say(g.until("cap_on && cap_seq"), "it captures")
    g.ask('Kill(pt,FALSE);Sleep(1500);rb=StrNew("ok");')
    say(g.wiped(), "its window was ended from outside: nothing is left")


def opened(g):
    for name in ("sample.pcap", "cutoff.pcap", "junk.pcap"):
        g.run(f'PacketView("C:/Home/{name}");')
        g.until("pt->r3_proc!=NULL && pt->cur_menu!=NULL")
        time.sleep(2)
        g.key("down", pause=.3)
        for _ in range(9):
            g.key("down", pause=.1)
        time.sleep(.5)
        g.shot(name[:-5])
        say(not g.asked() and g.num("TaskValidate(pt) && pt->r3_proc!=NULL") == 1, f"{name}: opened without a question")
        g.key("shift-esc")
        time.sleep(1)
        g.close()


def point(g, x, y):
    """The arrow to a place on the screen (640 * 480)"""
    for _ in range(40):
        mx, my = map(int, g.ask('rb=MStrPrint("%d %d",ms.pos.x,ms.pos.y);').split())
        if abs(mx - x) < 3 and abs(my - y) < 3:
            return True
        g.monitor("mouse_move %d %d" % tuple(max(-30, min(30, d // 2 or (d > 0) - (d < 0))) for d in (x - mx, y - my)))
        time.sleep(.15)
    return False


def press(g, x, y):
    ok = point(g, x, y)
    g.monitor("mouse_button 1")
    time.sleep(.3)
    g.monitor("mouse_button 0")
    time.sleep(.7)
    return ok


def lines(g, name, top, bottom):
    """A part of the window as a picture, without the arrow's column"""
    g.shot(name)
    data = (OUT / f"{name}.ppm").read_bytes()
    w, h = map(int, data.split(None, 4)[1:3])
    pixels = data[-3 * w * h:]
    return b"".join(pixels[3 * w * y:3 * (w * y + 250)] for y in range(top, bottom))


def mouse(g):
    """Clicks, the wheel and the scroll bars, with the 13 frames of sample.pcap"""
    LIST, DETAIL = (105, 205), (222, 304)
    g.run('PacketView("C:/Home/sample.pcap");')
    g.until("pt->r3_proc!=NULL && pt->cur_menu!=NULL")
    time.sleep(2)
    g.key("home", pause=.5)
    top, first = lines(g, "mouse0", *LIST), lines(g, "mouse0", *DETAIL)
    say(press(g, 300, 149), "the arrow gets to the third line")
    say(lines(g, "mouse1", *DETAIL) != first, "a click chooses a frame")
    g.key("home", pause=.5)
    say(lines(g, "mouse2", *LIST) == top, "Home: as at the start")
    point(g, 300, 149)
    for _ in range(2):
        g.monitor("mouse_move 0 0 -1")
        time.sleep(.3)
    wheel = lines(g, "mouse3", *LIST)
    g.monitor("mouse_move 0 0 1")
    time.sleep(.3)
    g.monitor("mouse_move 0 0 1")
    time.sleep(.7)
    say(wheel != top or lines(g, "mouse4", *LIST) != top, "the wheel moves the list")
    g.key("home", pause=.5)
    press(g, 616, 214)
    say(lines(g, "mouse5", *LIST) != top, "the arrow of the scroll bar")
    g.key("home", pause=.5)
    point(g, 616, 120)
    g.monitor("mouse_button 1")
    time.sleep(.3)
    for _ in range(12):
        g.monitor("mouse_move 0 6")
        time.sleep(.1)
    g.monitor("mouse_button 0")
    time.sleep(.7)
    dragged = lines(g, "mouse6", *LIST)
    say(dragged != top, "the scroll bar follows the arrow")
    press(g, 157, 58)
    say(lines(g, "mouse7", *LIST) != dragged, "a click on Clear")
    press(g, 37, 58)
    say(g.until("TaskValidate(pt->popup_task)"), "a click on Start asks")
    g.key("ret")
    g.close()



def main():
    image = Path(sys.argv[1]).resolve()
    OUT.mkdir(parents=True, exist_ok=True)
    g = Viewer(image, OUT)
    try:
        g.ask('Adam("CTask *pt=NULL;");rb=StrNew("ok");')
        if "--mouse" in sys.argv:
            return mouse(g)
        g.run('R3App("C:/System/Network/PvTest.HC");')
        end = time.time() + 30
        while time.time() < end and "DONE" not in g.text():
            time.sleep(1)
        text = g.text()
        (OUT / "pvtest.txt").write_text(text)
        say("DONE 0 failed" in text, f"files and filters in ring 3: {text.count('PASS')} right, {text.count('FAIL')} wrong")
        g.close()
        programs(g)
        opened(g)
        mouse(g)
        viewer(g)
        say(g.num("1+1") == 2, "the system goes on")
    except (TimeoutError, RuntimeError, OSError, ValueError) as e:
        g.shot("stopped")
        say(False, f"the computer stopped answering ({type(e).__name__})")
    finally:
        g.stop()
        (OUT / "disk.raw").unlink(missing_ok=True)
        print(f"{len(fails)} failures - pictures in {OUT}", flush=True)
    sys.exit(bool(fails))


if __name__ == "__main__":
    main()
    sys.exit(bool(fails))
