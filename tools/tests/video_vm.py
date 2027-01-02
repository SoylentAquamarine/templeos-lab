#!/usr/bin/env python3
"""The screen in QEMU: python3 -B tools/tests/video_vm.py IMAGE [--src] TEST [SIZE...]

time    tools/hp/DrawTime.HC at each size: how long one picture takes
same    every dot on the screen compared with what should be there: random changes, full colour, the pointer,
        windows, a program that ends. Then two pictures from outside, the second after a forced redraw
pick    PopUpPickFile: seconds until its list is there
own     no size chosen: which one does the loader take? With monitors of several sizes, a broken one and none
wc      tools/hp/ScrnRep.HC and ScrnWc.HC with 1 and 4 cores: every dot right while write combining is on, and
        everything back afterwards. QEMU can't show what it brings
new     tools/hp/newdraw.py: this checkout's drawing beside that of the image, and ScrnRep, DrawTime and
        ScrnWc in the same session, in an order in which each was loaded before
start   write combining as part of the start: on, switched off, after starts that brought no desktop, with 1 and 4
        cores. And the clock: it must never go back, with the old timer in place of the HPET
clock   only the clock, longer
modes   the command line (2) and safe mode (3) in the start menu are without write combining, and can take a line
edid    the same with made-up monitors (MockFw.HC) and the loader of this checkout, also one for a slow screen
trial   a size on trial: kept after a yes, gone after 20 seconds without an answer and after a power cut
page    the Display page, with the slider on the size that is twice as large: a picture to look at
--src: with the display driver of this checkout. A SIZE is 1024x768, "scaled", a size the
firmware doesn't have: then the picture is enlarged. Without one: the three usual ones. Pictures and disks are in build/video.
"""
import re
import struct
import sys
import time
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.qemu.desktop import is_desktop  # noqa: E402
from tools.tests import slot_vm as sv  # noqa: E402
from tools.tests.efi_vm import compile_jobs  # noqa: E402
from tools.tests.ssh_guest import Guest  # noqa: E402

SIZES = ("640x480", "1024x768", "1920x1080")
SRC = ("System/Adam/Gr/GrDisp.HC",)
WORK = ROOT / "build/video"


def plain(text):
    return re.sub(r"\$[^$]*\$", "", text).replace("\r", "")


class Screen(Guest):
    """own: nobody has chosen a size. slot_vm.tagged writes one, take it away again."""
    own = False

    def put(self, name, data):
        if self.own:
            sv.run("mdel", "-i", self.c, "::/VIDEO.TXT", ok=False)
        sv.run("mdel", "-i", self.c, f"::/{name}.Z", ok=False)  # the packed one in the image
        super().put(name, data)


class Own(Screen):
    own = True


def guest(image, size, src, files=(), args=(), name=None):
    """A desktop at SIZE. None: no size chosen."""
    folder = WORK / re.sub(r"\W", "-", name or size or "none")
    folder.mkdir(parents=True, exist_ok=True)
    extra = list(files)
    if size:
        extra.append(("VIDEO.TXT", size.encode()))
    if src:
        extra += [(name, (ROOT / "src" / name).read_bytes()) for name in SRC]
    return (Screen if size else Own)(image, folder, extra=extra, args=args)


def times(image, sizes, src):
    bad = 0
    tool = (ROOT / "tools/hp/DrawTime.HC").read_bytes()
    for size in sizes:
        g = guest(image, size, src, [("Home/DrawTime.HC", tool)])
        try:
            g.do("WinMax;Sleep(3000);")
            said = plain(g.do('ExeFile("C:/Home/DrawTime.HC");', 90))
            print(f"--- {size}\n{said.strip()}", flush=True)
            bad += "DrawTime: done" not in said or "REP MOVSQ" not in said
            g.shot("after")
        finally:
            g.stop()
    return bad


def same(image, sizes, src):
    bad = 0
    tool = (ROOT / "tools/tests/video/Same.HC").read_bytes()
    for size in sizes:
        g = guest(image, size, src, [("Home/Same.HC", tool)])
        try:
            g.do("Sleep(3000);")
            g.do('ExeFile("C:/Home/Same.HC");')
            said = plain(g.do('VsRandom(300);VsDesktop;"screen %d %d drawn %d %d\\n",'
                              'efi_fb->width,efi_fb->height,GR_WIDTH,GR_HEIGHT;', 300))
            good = len(re.findall(r": 0 wrong of [1-9]", said)) == 3
            g.order("VsTwice;")
            time.sleep(0.7)
            one = g.shot("one").read_bytes()
            time.sleep(1.8)
            two = g.shot("two").read_bytes()
            g.answer(0)
            pictures = len(one) > 640*480*3 and one == two
            print(f"--- {size}: {'ok' if good and pictures else 'FAIL'}, pictures equal: {pictures}\n{said.strip()}", flush=True)
            bad += not (good and pictures)
        finally:
            g.stop()
    return bad


def wc(image, sizes, src):
    bad = 0
    files = [(f"Home/{n}.HC", (ROOT / f"tools/hp/{n}.HC").read_bytes()) for n in ("DrawTime", "ScrnRep", "ScrnWc")]
    files.append(("Home/Same.HC", (ROOT / "tools/tests/video/Same.HC").read_bytes()))
    state = '"state %X %X %X %d;",ScRdMsr(0x277),efi_fb_base,ScWalk(dev.mem64_ptr),ScUses;'
    for size in sizes:
        for cores in (1, 4):
            g = guest(image, size, src, files, args=("-smp", str(cores)), name=f"wc-{size}-{cores}")
            try:
                g.do("Sleep(3000);")
                said = plain(g.do('ExeFile("C:/Home/ScrnWc.HC");', 120))
                g.do('ExeFile("C:/Home/Same.HC");')
                first = plain(g.do(state))
                for _ in range(3):  # more than once: nothing may be used up
                    on = plain(g.do('"on %d ",ScWcOn;"pages %d;",ScUses;VsRandom(60);VsDesktop;', 200))
                    off = plain(g.do('"off %d;",ScWcOff;VsRandom(20);', 60))
                    good = len(re.findall(r": 0 wrong of [1-9]", on)) == 3 and "on 1 pages" in on and "pages 0" not in on
                    good = good and "off 1" in off and ": 0 wrong of 20" in off
                    if not good:
                        break
                last = plain(g.do(state))
                good = good and "ScrnWc: done" in said and "all put back: 1" in said and "state" in first
                same = re.findall("state.*?;", first) == re.findall("state.*?;", last)
                print(f"--- {size}, {cores} cores: {'ok' if good and same else 'FAIL'}\n{said.strip()}\n{on.strip()}\n{off.strip()}\n{first.strip()} then {last.strip()}", flush=True)
                bad += not (good and same)
                g.shot("after")
            finally:
                g.stop()
    return bad


def new(image, sizes, src):
    sys.path.insert(0, str(ROOT / "tools/hp"))
    import newdraw
    bad = 0
    files = [(f"Home/{n}.HC", (ROOT / f"tools/hp/{n}.HC").read_bytes()) for n in ("DrawTime", "ScrnRep", "ScrnWc")]
    files.append(("Home/NewDraw.HC", newdraw.text().encode("latin-1")))
    for size in sizes:
        g = guest(image, size, src, files, name=f"new-{size.replace('/', '-')}")
        try:
            g.do("Sleep(3000);")
            runs = [f'ExeFile("C:/Home/{n}.HC");' for n in ("ScrnRep", "DrawTime", "ScrnWc", "NewDraw", "ScrnRep")]
            said = plain(g.do("".join(runs), 240))
            good = len(re.findall(": 0 wrong of [1-9]", said)) == 2 and said.count("all put back: 1") == 2
            good = good and [len(re.findall(f"{n}: done", said)) for n in ("ScrnRep", "DrawTime", "NewDraw", "ScrnWc")] == [3, 3, 1, 1]
            print(f"--- {size}: {'ok' if good else 'FAIL'}\n{said.strip()}", flush=True)
            bad += not good
            g.shot("after")
        finally:
            g.stop()
    return bad


# name: ScrnWc.TXT before (KEY: this computer), on or off, ScrnWc.TXT afterwards, cores
START = {
    "first": (None, 1, "ok KEY", 1),
    "first-4": (None, 1, "ok KEY", 4),
    "known": ("ok KEY", 1, "ok KEY", 4),
    "other-computer": ("ok 1-2-3", 1, "ok KEY", 1),
    "off": ("off", 0, "off", 1),
    "no-desktop": ("try KEY", 0, "wait KEY", 1),
    "second-try": ("wait KEY", 1, "ok KEY", 1),
    "twice-no-desktop": ("last KEY", 0, "off", 1),
    # Starts that really end before the desktop, by a reset: after one, and after three
    "dies-once": (1, 0, "wait KEY", 2),
    "dies-3-times": (3, 0, "off", 2),
}
CLOCK = """I64 ClockBack(I64 n)
{
  I64 back=0,i;
  F64 t,last=0;
  for (i=0;i<n;i++) {
    t=tS;
    if (t<last) back++;
    last=t;
    if (!(i&255)) Yield;
  }
  return back;
}
"""


DIE = """
extern U0 RebootNow();	//Not in the headers: without this the line below does nothing
U0 DieNow()
{
  I64 i;
  U8 buf[64],*st,*st2;
  for (i=0;i<8;i++) {
    StrPrint(buf,"::/Home/DIE%d.TXT",i);
    if (FileFind(buf)) {
      Del(buf);
      st=NULL;
      if (FileFind("::/etc/ScrnWc.TXT")) st=FileRead("::/etc/ScrnWc.TXT");
      if (!st) st=StrNew("no file");
      StrPrint(buf,"::/Home/DIED%d.TXT",i);
      st2=MStrPrint("wc %d, %s; file %s",efi_wc,fw_why,st);
      FileWrite(buf,st2,StrLen(st2));
      Sleep(2000);
      RebootNow;
    }
  }
}
DieNow;
"""


def clock(image, sizes, src):
    g = guest(image, "640x480", src, [("Home/Clock.HC", CLOCK.encode())], args=("-smp", "4"), name="clock")
    try:
        g.do('ExeFile("C:/Home/Clock.HC");')
        said = plain(g.do('cnts.HPET_freq=0;"back %d of 2000000;",ClockBack(2000000);', 200)).strip()
        print(said, flush=True)
        return int("back 0 of" not in said)
    finally:
        g.stop()


def modes(image, sizes, src):
    from tools.tests import safe_vm
    bad = 0
    for digit, mode, want in (("2", "2", "command prompt"), ("4", "3", "safe mode")):
        vm = safe_vm.Safe(image, "uefi-sata-plain")
        try:
            got = ""
            if vm.until(vm.menu, 60):
                time.sleep(1)
                for _ in range(5):
                    if vm.menu():
                        vm.say("sendkey " + digit)
                        vm.until(lambda: not vm.menu(), 1)
                time.sleep(15)
                if digit == "2":  # The prompt takes no Calico C: leave it for the shell behind it
                    vm.type("exit\n")
                    time.sleep(3)
                got = vm.typed('U8 *t=MStrPrint("%d,%d,%X,%s",sys_boot_blk,efi_wc,FwPatGet,fw_why);FileWrite("/W.TXT",t,StrLen(t));', "W.TXT", 90)
            vm.picture("mode" + digit)
            fine = got.startswith(mode + ",0,7040600070406,") and not vm.wrote("etc/ScrnWc.TXT")
            print("ok  " if fine else "FAIL", f"{digit}, {want}: {got!r}", flush=True)
            bad += not fine
        finally:
            vm.stop()
    return bad


def start(image, names, src):
    bad, key = 0, "?"
    for name in names:
        before, on, after, cores = START[name]
        files = [("Home/Clock.HC", CLOCK.encode())]
        if isinstance(before, int):
            files += [(f"Home/DIE{n}.TXT", b"x") for n in range(before)]
            # Right behind the display driver. In Home/HomeSys.HC the desktop is there already
            files.append((SRC[0], (ROOT / "src" / SRC[0]).read_bytes() + DIE.encode()))
        elif before:
            files.append(("etc/ScrnWc.TXT", before.replace("KEY", key).encode() + b"\n"))
        g = guest(image, "640x480", src, files, args=("-smp", str(cores)), name="start-" + name)
        try:
            g.do("Sleep(5000);")
            said = plain(g.do('"wc %d pat %X pages %d key %s: %s;",efi_wc,FwPatGet,FwUses,fw_key,fw_why;'))
            got = re.search(r"wc (\d) pat (\w+) pages (\d+) key (\S+): (.*?);", said)
            left = [n for n in range(8) if g.get(f"Home/DIE{n}.TXT")]
            key = got[4]
            file = g.get("etc/ScrnWc.TXT").decode("latin-1").strip()
            g.do('ExeFile("C:/Home/Clock.HC");')
            clock = plain(g.do('"hpet %d;",cnts.HPET_freq;cnts.HPET_freq=0;"back %d;",ClockBack(300000);', 100)).strip()
            fine = int(got[1]) == on and (int(got[3]) > 0) == bool(on) and ("40100070406" in got[2]) == bool(on)
            fine = fine and file == after.replace("KEY", key) and "back 0;" in clock and not left
            print("ok  " if fine else "FAIL", f"{name}: {got[0]} file '{file}'; clock {clock}; starts left {left}", flush=True)
            for n in range(8):
                if died := g.get(f"Home/DIED{n}.TXT").decode("latin-1").strip():
                    print(f"       start {n+1}, ended there: {died}", flush=True)
            bad += not fine
            g.shot("desktop")
        finally:
            g.stop()
    return bad


def pick(image, sizes, src):
    bad = 0
    for size in sizes:
        g = guest(image, size, src, [("Home/PickT.HC", (ROOT / "tools/tests/video/Pick.HC").read_bytes())])
        try:
            g.do("Sleep(4000);")
            g.do('ExeFile("C:/Home/PickT.HC");')
            said = plain(g.do('VpTime;', 500))
            print(f"--- {size}\n{said.strip()}", flush=True)
            bad += said.count("list there") != 3
        finally:
            g.stop()
    return bad


def screen(w, h):
    """QEMU's screen with a monitor that is made for W x H."""
    return ("-vga", "none", "-device", f"VGA,edid=on,xres={w},yres={h},vgamem_mb=64")


# name: QEMU's screen, VIDEO.TXT, then what must come: screen, drawing size. None: whatever, but it must work
OWN = {
    "1920x1080": (screen(1920, 1080), None, (1920, 1080), (1920, 1080)),
    "1440x900": (screen(1440, 900), None, (1440, 900), (1440, 896)),
    "800x600": (screen(800, 600), None, (800, 600), (800, 600)),
    "2560x1080": (screen(2560, 1080), None, (2560, 1080), (1280, 536)),  # larger than can be drawn: half
    "no-edid": (("-vga", "none", "-device", "VGA,edid=off"), None, None, None),
    "ramfb": (("-vga", "none", "-device", "ramfb"), None, None, None),
    "chosen": (screen(1920, 1080), "1024x768", (1024, 768), (1024, 768)),
    "chosen-small": (screen(1920, 1080), "640x480", (640, 480), (640, 480)),
    "scaled": (screen(1920, 1080), "scaled", (640, 480), (640, 480)),
    "nonsense": (screen(1920, 1080), "hello", (640, 480), (640, 480)),
    "half": (screen(1920, 1080), "1920x1080/2", (1920, 1080), (960, 536)),
}


HD, K4, HP = (1920, 1080), (3840, 2160), [(3840, 2160), (640, 480), (800, 600), (1024, 768), (1280, 1024), (1400, 1050),
                                          (1600, 1200), (1280, 960)]
SMALL = [(640, 480), (800, 600), (1024, 768), (1280, 1024)]


def edid(w, h, broken=None):
    """The data of a monitor made for W x H."""
    b = bytearray(128)
    b[0:8] = b"\0\xff\xff\xff\xff\xff\xff\0"
    b[18:20] = 1, 4
    b[54:72] = bytes([1, 29, w & 255, 24, w >> 8 << 4, h & 255, 45, h >> 8 << 4, 88, 44, 69, 0, 9, 37, 33, 0, 0, 30])
    if broken == "interlaced":
        b[71] |= 0x80
    elif broken == "text":
        b[54:56] = 0, 0
    b[127] = -sum(b) & 255
    if broken == "sum":
        b[127] ^= 1
    return bytes(b)


# name: modes of the firmware, the one set now, monitors, screen and drawing size that must come, where from
EDID = {
    "monitor": (SMALL + [(1680, 1050), HD], 1, [edid(*HD)], HD, HD, "monitor"),
    "real-modes": ([], 0, [edid(1440, 900)], (1440, 900), (1440, 896), "monitor"),
    "4k-has-hd": (SMALL + [HD, K4], 5, [edid(*K4)], HD, HD, "monitor"),
    "hp": (HP, 0, [edid(*K4)], K4, HD, "monitor"),
    "hp-no-edid": (HP, 0, [], K4, HD, "firmware"),
    "not-offered": (SMALL, 1, [edid(*HD)], (1280, 1024), (1280, 1024), "monitor"),
    "two-monitors": (SMALL + [HD], 2, [edid(*HD), edid(800, 600)], (1024, 768), (1024, 768), "firmware"),
    "bad-sum": (SMALL + [HD], 2, [edid(1920, 1080, "sum")], (1024, 768), (1024, 768), "firmware"),
    "interlaced": (SMALL + [HD], 2, [edid(1920, 540, "interlaced")], (1024, 768), (1024, 768), "firmware"),
    "text": (SMALL + [HD], 2, [edid(1920, 1080, "text")], (1024, 768), (1024, 768), "firmware"),
    # A slow screen: the loader is compiled to allow only so many milliseconds
    "slow": (SMALL + [HD], 4, [edid(*HD)], (640, 480), (640, 480), "monitor"),
}


def edids(image, names, src):
    """Made-up monitors, from MockFw.HC. The loader is this checkout's."""
    work = WORK / "edid"
    work.mkdir(parents=True, exist_ok=True)
    uefi = ROOT / "src/System/Boot/UEFI"
    text = (uefi / "LdrOwn.HC").read_text()
    limit = "return LDR_OWN_TRY*LDR_OWN_TIME*ms/(t2-t1);"
    assert text.count(limit) == 1
    (work / "LdrOwnSlow.HC").write_text(text.replace(limit, "return 300000;"))
    (work / "LdrVideoSlow.HC").write_text((uefi / "LdrVideo.HC").read_text().replace("UEFI/LdrOwn.HC", "UEFI/LdrOwnSlow.HC"))
    (work / "LoaderSlow.HC").write_text((uefi / "Loader.HC").read_text().replace("UEFI/LdrVideo.HC", "UEFI/LdrVideoSlow.HC"))
    there = "::/System/Boot/UEFI/"
    files = [(work / n, there + n) for n in ("LdrOwnSlow.HC", "LdrVideoSlow.HC", "LoaderSlow.HC")]
    files.append((ROOT / "tools/tests/uefi/MockFw.HC", "::/Temp/MockFw.HC"))
    jobs = [("loader", there + "Loader.HC", "efi_main"), ("slow", there + "LoaderSlow.HC", "efi_main"),
            ("mock", "::/Temp/MockFw.HC", "EFI_MAIN")]
    for name, (code, log) in compile_jobs(image, work, jobs, files).items():
        if code != 0:
            sys.exit(f"{name} did not compile: {log[-1500:]}")
    bad = 0
    for name in names:
        modes, now, monitors, wide, drawn, source = EDID[name]
        numbers = [len(monitors), len(modes), now, *[n for m in modes for n in m]]
        extra = [("SCREEN.BIN", struct.pack(f"<{len(numbers)}H", *numbers) + b"".join(monitors)), ("MOCK.BIN", bytes(4)),
                 ("LOADER.EFI", (work / ("slow.EFI" if name == "slow" else "loader.EFI")).read_bytes()),
                 ("EFI/BOOT/BOOTX64.EFI", (work / "mock.EFI").read_bytes())]
        said = work / f"{name}.txt"  # what the mock says
        g = guest(image, None, src, extra, args=(*screen(1280, 800), "-debugcon", f"file:{said}"), name="edid-" + name)
        try:
            got = [int(n) for n in re.findall(r"\d+", plain(g.do('"%d %d %d %d\\n",efi_fb->width,efi_fb->height,GR_WIDTH,GR_HEIGHT;')))[:4]]
            log = g.get("TOSLOAD.TXT").decode("latin-1")
            line = " / ".join(x.strip() for x in log.splitlines() if x.startswith(("Screen's own", "Using", "That size")))
            fine = got == [wide[0], wide[1], drawn[0] & ~7, drawn[1] & ~7] and f"from the {source}" in line
            print("ok  " if fine else "FAIL", f"{name}: {got}; {line}; {[x for x in said.read_text(errors='replace').splitlines() if 'EDID' in x]}", flush=True)
            bad += not fine
        finally:
            g.stop()
    return bad


def own(image, names, src):
    bad = 0
    for name in names:
        args, video, wide, drawn = OWN[name]
        g = guest(image, video, src, args=args, name="own-" + name)
        try:
            g.do("Sleep(3000);")
            said = plain(g.do('"screen %d %d drawn %d %d\\n",efi_fb->width,efi_fb->height,GR_WIDTH,GR_HEIGHT;'))
            got = [int(n) for n in re.search(r"screen (\d+) (\d+) drawn (\d+) (\d+)", said).groups()]
            shot = Image.open(g.shot("desktop")).convert("RGB")
            log = g.get("TOSLOAD.TXT").decode("latin-1")
            line = " / ".join(x.strip() for x in log.splitlines() if x.startswith(("Screen's own", "Using", "That size", "GOP modes (c")))
            fine = (wide in (None, tuple(got[:2]))) and (drawn in (None, tuple(got[2:]))) and shot.size == tuple(got[:2])
            fine = fine and ("Screen's own" in log) == (video is None)
            print("ok  " if fine else "FAIL", f"{name}: screen and drawing {got}, picture {shot.size}; {line}", flush=True)
            bad += not fine
        finally:
            g.stop()
    return bad


# name: VIDEO.TXT, VIDEONEW.TXT, what happens, VIDEO.TXT afterwards, screen afterwards
TRIAL = {
    "yes": ("1024x768", "1920x1080/2", "y", "1920x1080/2", (1920, 1080)),
    "yes-larger-mode": ("1024x768", "1000x700", "y", "1000x700", (1024, 768)),
    "silence": ("1024x768", "800x600", None, "1024x768", (1024, 768)),
    "silence-own": (None, "800x600", None, "", (1600, 900)),
    "power-cut": ("1024x768", "800x600", "cut", "1024x768", (1024, 768)),
}


def trial(image, names, src):
    bad = 0
    for name in names:
        video, new, what, kept, wide = TRIAL[name]
        g = guest(image, video, src, [("VIDEONEW.TXT", new.encode())], args=screen(1600, 900) if not video else (), name="trial-" + name)
        try:
            began = time.time()
            size = tuple(int(n) for n in new.split("/")[0].split("x"))
            g.do("Sleep(5000);")
            asked = Image.open(g.shot("asked"))
            gone = not g.get("VIDEONEW.TXT")
            if what == "y":
                g.key("y")
                time.sleep(3)
            elif what == "cut":
                g.monitor("system_reset")
            while time.time() - began < 120:  # until the desktop is there in the size that must come
                last = Image.open(g.shot("last")).convert("RGB")
                if last.size == wide and is_desktop(last) and (what == "y" or time.time() - began > 15):
                    break
                time.sleep(2)
            left = g.get("VIDEO.TXT").decode().strip()
            fine = gone and left == kept and last.size == wide and asked.width >= size[0]
            print("ok  " if fine else "FAIL", f"{name}: tried {asked.size}, deleted before: {gone}; then {last.size}, VIDEO.TXT {left!r}, {time.time()-began:.0f} s", flush=True)
            bad += not fine
        finally:
            g.stop()
    return bad


def page(image, sizes, src):
    g = guest(image, "1920x1080", src, name="page")
    try:
        g.do("Sleep(3000);")
        g.ask('User("WinTallNew;WinHorz(20,75);WinVert(20,60);DispWin;\\n");rb=NULL;')
        time.sleep(3)
        g.shot("page1")
        for n in range(1, 30):  # from the top down to the one that is twice as large
            g.key("left")
            time.sleep(0.2)
            if g.num("dw_div[dw_sel]") > 1:
                break
        g.shot("page2")
        print("chosen:", g.num("dw_w[dw_sel]"), g.num("dw_div[dw_sel]"), "- pictures in", g.folder)
        return int(g.num("dw_div[dw_sel]") != 2)
    finally:
        g.stop()


def main():
    words = [a for a in sys.argv[1:] if a != "--src"]
    image, test, sizes = Path(words[0]).resolve(), words[1], words[2:] or tuple({"own": OWN, "start": START, "edid": EDID, "trial": TRIAL}.get(words[1], SIZES))
    bad = {"time": times, "same": same, "pick": pick, "own": own, "wc": wc, "new": new, "start": start, "clock": clock, "modes": modes, "edid": edids, "trial": trial, "page": page}[test](image, sizes, "--src" in sys.argv)
    print(f"{bad} failed" if bad else "all passed")
    return int(bool(bad))


if __name__ == "__main__":
    sys.exit(main())
