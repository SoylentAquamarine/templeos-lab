#!/usr/bin/env python3
"""One packed file damaged at a time: python3 -B tools/tests/damaged_vm.py build/calicos-REV.raw [NAME...]

start-NAME: a file that the start-up loads. The computer starts without it if it can. If it can't, the screen names it.
open-NAME: a file that a person opens, in a program of the system: it says which one is damaged, and goes on.
slot-NAME: the same file damaged in a new system B that is tried: B must stay, A isn't needed.
border: a packed file is unpacked with its tables across a 4 GB border. Without names: everything, about 25 minutes.
Each in a virtual machine of its own, one after the other. Pictures in build/damaged.
"""
import shutil
import struct
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT), str(ROOT / "tools")]
from calicos_compress import compress  # noqa: E402
from tools.tests import slot_vm as sv  # noqa: E402
from tools.tests.ssh_guest import Guest  # noqa: E402

OUT = ROOT / "build/damaged"
HOOK = b"    //USB hot-plug"
TEXT = b"".join(b"Line %d of a text that somebody wrote.\n" % i for i in range(300))
SOURCE = b'"before\\n";\n' + b'"hello from a program\\n";\n' * 60
# name: the file, and whether the computer can start without it
START = {
    "compiler": ("System/Compiler/Compiler.BIN.Z", False), "opcodes": ("System/Compiler/OpCodes.DD.Z", False),
    "startos": ("StartOS.HC.Z", False), "header": ("System/Kernel/KernelA.HH.Z", False),
    "adam": ("System/Adam/AMath.HC.Z", False), "wallpaper": ("System/Adam/WallPaper.HC.Z", False),
    "map": ("System/Kernel/Kernel.MAP.Z", True), "words": ("System/Adam/AutoComplete/ACWords.DATA.Z", True),
    "registry4": ("Home/Registry.HC.Z", True),  # three damaged ones have been kept already
    "once": ("Once.HC.Z", True), "help": ("System/Help/Start.DD.Z", True), "registry": ("Home/Registry.HC.Z", True),
}
FILES = {"Aa.DD.Z": TEXT, "Bb.TXT.Z": TEXT, "Cc.HC.Z": SOURCE}
GOOD = {"Good.TXT.Z": b"needle first\n" + TEXT, "Zz.TXT.Z": b"needle last\n" + TEXT}
# name: what a window is given, keys after that, the damaged file, and what the window shows besides
OPEN = {
    "type": (r'Type("C:/Home/Dm/Aa.DD.Z");"went on\n";', (), "Aa.DD.Z", "went on"),
    "ed": (r'Ed("C:/Home/Dm/Aa.DD.Z");', (), "Aa.DD.Z", ""),
    "include": (r'#include "C:/Home/Dm/Cc"', (), "Cc.HC.Z", ""),
    "ring3": (r'R3App("C:/Home/Dm/Cc.HC.Z");', (), "Cc.HC.Z", ""),
    # As F5 and Files start it. The question for full rights would wait there: it mustn't come
    "run": (r'if (R3RunFile("C:/Home/Dm/Cc.HC.Z")) "full rights\n"; else "went on\n";', (), "Cc.HC.Z", "went on"),
    "find": (r'F("needle","C:/Home/Dm/*");', (), "Aa.DD.Z", "Zz.TXT"),
    "copy": (r'Copy("C:/Home/Dm/*.TXT.Z","C:/Home/Dm2/");Copy("C:/Home/Dm/Bb.TXT.Z","C:/Home/Dm2/Bb.TXT");"went on\n";', (), "Bb.TXT.Z", "went on"),
    "picture": (r'Type("C:/Home/Dm/Pic.GR.Z");', (), "Pic.GR.Z", ""),
}
BORDER = r'''
I64 Border(I64 at)
{//Packs in ordinary memory, unpacks with the tables at at. How many letters come back right
  I64 i,n=200000;
  U8 *a=MAlloc(n),*b=CAlloc(n+1);
  CArcCompress *arc;
  CArcCtrl *c=at,*d;
  Seed(5);
  for (i=0;i<n;i++) a[i]=65+RandU16%20;
  arc=CompressBuf(a,n);
  d=ArcCtrlNew(TRUE,arc->compression_type);
  MemCpy(c,d,sizeof(CArcCtrl));
  c->next_entry=&c->compress[d->next_entry-&d->compress[0]];
  c->src_size=arc->compressed_size<<3;
  c->src_pos=sizeof(CArcCompress)<<3;
  c->src_buf=arc;
  c->dst_size=n;
  c->dst_buf=b;
  ArcExpandBuf(c);
  for (i=0;i<c->dst_pos && a[i]==b[i];i++);
  ArcCtrlDel(d);
  Free(a); Free(b); Free(arc);
  return i;
}
I64 bi,bn=0;
for (bi=0x200000000-0x40000;bi<0x200000000+0x40000;bi+=8) if (*bi(I64 *)) bn++;
if (bn) rb=StrNew("the memory there is in use");
else rb=MStrPrint("%d %d %d",Border(0x200001000),Border(0x200000000-0x3000),Border(0x200000000-0xF000));
'''
KEPT = {1: "RegistryDamaged.HC.Z", 2: "RegistryDamaged2.HC.Z", 3: "RegistryDamaged3.HC.Z"}
bad = 0


def say(ok, text):
    global bad
    bad += not ok
    print("ok  " if ok else "FAIL", text, flush=True)


def damage(packed):
    """As if its last clusters were lost: zeros"""
    keep = 17 + (len(packed) - 17)*2//5
    return packed[:keep] + bytes(len(packed) - keep)


def start(image, name):
    file, can = START[name]
    folder = OUT / f"start-{name}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "disk.raw"
    sv.tagged(image, raw)
    c = f"{raw}@@{sv.C*512}"
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    assert once.count(HOOK) == 1
    report = b'''U0 DmRep(I64)
{
  U8 *s;
  while (!desktop_drawn) Sleep(200);
  Sleep(7000);
  if (TaskValidate(dkw_task) && dkw_task->popup_task) {	//DiskWatch's window
    s=DocSave(dkw_task->popup_task->put_doc);
    FileWrite("::/Home/Window.TXT",s,StrLen(s));
  }
  s=SysLogTxt;
  FileWrite("::/Home/Log.TXT",s,StrLen(s));
}
Spawn(&DmRep,NULL,"DmRep");
'''
    sv.run("mcopy", "-o", "-i", c, "-", "::/Home/DmRep.HC", data=report)
    sv.run("mcopy", "-o", "-i", c, "-", "::/System/StartUp/Once.HC",
           data=once.replace(HOOK, b'    Adam("#include \\"::/Home/DmRep\\";");\n' + HOOK))
    data = (compress(b'$TR,"Adam"$\n$ID,2$//somebody\'s registry\n$ID,-2$' * 30) if name.startswith("registry")
            else sv.run("mtype", "-i", c, "::/" + file))
    broken = damage(data)
    before = {1: b"first", 2: b"second", 3: b"third"} if name == "registry4" else {1: b"first"} if name == "registry" else {}
    for i, b in before.items():
        sv.run("mcopy", "-o", "-i", c, "-", "::/Home/" + KEPT[i], data=compress(b * 50))
    sv.run("mcopy", "-o", "-i", c, "-", "::/" + file, data=broken)
    shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "vars.fd")
    vm = subprocess.Popen(
        ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "1024", "-nic", "none",
         "-display", "none", "-monitor", "stdio",
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/vars.fd",
         "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0"],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)
    log, began, memory = "", time.time(), folder / "screen.bin"
    try:
        while time.time() - began < (90 if can else 40) and not log and vm.poll() is None:
            for _ in range(8):
                vm.stdin.write(b"info status\n")  # see slot_vm.start
                vm.stdin.flush()
                time.sleep(0.25)
            log = sv.run("mtype", "-i", c, "::/Home/Log.TXT", ok=False).decode("latin-1")
        # the quotation marks: a / after a number would divide it
        vm.stdin.write(f"screendump {folder}/end.ppm\npmemsave 0 0x40000000 \"{memory}\"\n".encode())
        vm.stdin.flush()
        for _ in range(60):
            time.sleep(1)
            if memory.exists() and memory.stat().st_size >= 0x40000000:
                break
        else:
            print("the memory wasn't saved", memory.exists() and memory.stat().st_size)
    finally:
        vm.kill()
        vm.wait()
    told = f"C:/{file} is damaged".encode()
    short = told.replace(b".Z is", b" is")  # some are asked for without .Z
    saved = memory.read_bytes() if memory.exists() else b""
    in_memory = told in saved or short in saved
    kept = {i: sv.run("mtype", "-i", c, "::/Home/" + n, ok=False) for i, n in KEPT.items()}
    window = sv.run("mtype", "-i", c, "::/Home/Window.TXT", ok=False).decode("latin-1")
    now = sv.run("mtype", "-i", c, "::/" + file, ok=False)
    (folder / "log.txt").write_text(log)
    for f in (memory, raw):
        f.unlink(missing_ok=True)
    if can:
        say(log != "", f"start-{name}: the computer starts without {file}")
        say(told.decode() in log, f"start-{name}: the log names it")
        if name.startswith("registry"):
            place = 3 if name == "registry4" else 2
            say(kept[place] == broken, f"start-{name}: the damaged one is kept, byte for byte, as {KEPT[place]}")
            say(all(kept[i] == compress(b * 50) for i, b in before.items() if i != place), f"start-{name}: earlier ones stay")
            say("one is kept in C:/Home/" + KEPT[place] in log, f"start-{name}: the log says where")
            say("Your settings were damaged" in window and KEPT[place] in window, f"start-{name}: and a window on the desktop")
            say(now not in (b"", broken), f"start-{name}: a new one is begun")
        else:
            say(not window, f"start-{name}: no window about settings")
    else:
        say(log == "", f"start-{name}: it can't start without {file}")
        say(in_memory, f"start-{name}: the log in memory names it (the screen: {folder}/end.ppm)")


class Home(Guest):
    def put(self, name, data):
        if name == "Home/Gu.HC":
            sv.run("mmd", "-i", self.c, "::/Home/Dm", "::/Home/Dm2", ok=False)
            for n, b in FILES.items():
                Guest.put(self, "Home/Dm/" + n, damage(compress(b)))
            for n, b in GOOD.items():
                Guest.put(self, "Home/Dm/" + n, compress(b))
        Guest.put(self, name, data)


PICTURE = '''CDC *dc=DCNew(128,128);I64 px;for (px=0;px<128*128;px++) dc->body[px]=RandU16&3;
GRWrite("C:/Home/Dm/Pic.GR.Z",dc);DCDel(dc);CFile *pf=FOpen("C:/Home/Dm/Pic.GR.Z","w+");I64 pn=FSize(pf)>>9;
U8 *pb=CAlloc(512);for (px=pn/2;px<pn;px++) FBlkWrite(pf,pb,px,1);FClose(pf);rb=MStrPrint("%d",pn);'''


def opened(image, name):
    code, keys, file, more = OPEN[name]
    folder = OUT / f"open-{name}"
    folder.mkdir(parents=True, exist_ok=True)
    g = Home(image, folder)
    try:
        if name == "picture":
            say(int(g.ask(PICTURE)) > 4, "open-picture: a picture of more than 2 KB, its second half is zeros")
        text = code.replace("\\", "\\\\").replace('"', '\\"')
        g.ask(f'CTask *ot=User("{text}\\n");Sleep(4000);rb=DocSave(ot->put_doc);', 40)
        shown = g.ask('rb=DocSave(ot->put_doc);', 20)
        (folder / "window.txt").write_text(shown)
        g.shot("end")
        say(f"C:/Home/Dm/{file}\n" in shown and ("This picture" if name == "picture" else "This file") + " is damaged" in shown, f"open-{name}: the window says that {file} is damaged")
        if more:
            say(more in shown.split("damaged")[-1], f"open-{name}: and goes on: {more}")
        say(g.num("1+1") == 2, f"open-{name}: the system goes on")
        say(g.num("TaskValidate(ot)") == 1, f"open-{name}: its window is still there")
    except (TimeoutError, RuntimeError, OSError, ValueError) as e:
        g.shot("end")
        say(False, f"open-{name}: the computer stopped ({type(e).__name__})")
    finally:
        g.stop()
        (folder / "disk.raw").unlink(missing_ok=True)


def files(image):
    """Files, the window: it stays open. And what is lost when a damaged file is read again and again"""
    folder = OUT / "files"
    folder.mkdir(parents=True, exist_ok=True)
    g = Home(image, folder)
    try:
        g.ask('CTask *ft=User("Explorer(\\"C:/Home/Dm\\");Exit;\\n");Sleep(3000);rb=StrNew("ok");')
        g.key("spc")
        time.sleep(3)
        g.shot("end")
        say(g.num("TaskValidate(ft)") == 1, "files: the window stays open")
        say(g.num("TaskValidate(ft) && ft->popup_task!=NULL") == 1, "files: it says so in a box")
        g.key("esc")
        time.sleep(1)
        say(g.num("TaskValidate(ft) && !ft->popup_task") == 1, "files: and goes on after that")
        unsaved = g.ask('CDoc *ud=DocRead("C:/Home/Dm/Good.TXT.Z");ud->undo_cnt=1;StrCpy(ud->filename.name,"C:/Home/Dm/Aa.DD.Z");I64 ur=-1;'
                        'try ur=DocUnsaved(ud); catch Fs->catch_except=TRUE;rb=MStrPrint("%d",ur);')
        say(unsaved == "1", f"files: text whose file was damaged meanwhile counts as unsaved: {unsaved}")
        for what in ('Free(FileRead("C:/Home/Dm/Aa.DD.Z"))', 'DocDel(DocRead("C:/Home/Dm/Aa.DD.Z"))', 'DocDel(DocReadOrNone("C:/Home/Dm/Aa.DD.Z"))'):
            once = f"try {what}; catch Fs->catch_except=TRUE;"
            lost = int(g.ask(f"I64 li,lu;Silent;for (li=0;li<60;li++) {{if (li==10) lu=Fs->data_heap->used_u8s;{once}}}"
                             'Silent(OFF);rb=MStrPrint("%d",Fs->data_heap->used_u8s-lu);'))
            say(lost < 2000, f"files: 50 times {what.split('(')[1]} loses {lost} bytes")
    except (TimeoutError, RuntimeError, OSError, ValueError) as e:
        g.shot("end")
        say(False, f"files: the computer stopped ({type(e).__name__})")
    finally:
        g.stop()
        (folder / "disk.raw").unlink(missing_ok=True)


def slot(image, name):
    """B is tried with the damaged file. It can start without it, so it must report in and stay"""
    file = START[name][0]
    folder = OUT / f"slot-{name}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "disk.raw"
    sv.prepare(image, raw, False)
    c = f"{raw}@@{sv.C*512}"
    place = "::/" + file.replace("System/", "SystemB/", 1)
    data = (compress(b'$TR,"Adam"$\n$ID,2$//somebody\'s registry\n$ID,-2$' * 30) if name.startswith("registry")
            else sv.run("mtype", "-i", c, place))
    sv.run("mcopy", "-o", "-i", c, "-", place, data=damage(data))
    took = sv.start(raw, folder, 260, lambda s, w: s == ("B", "settled"))
    got = sv.state(raw), sv.who(raw)
    raw.unlink()
    say(got == (("B", "settled"), "B"), f"slot-{name}: B stays without {place[3:]}: {got} after {took:.0f} s")


def border(image):
    folder = OUT / "border"
    folder.mkdir(parents=True, exist_ok=True)
    g = Guest(image, folder, args=("-m", "9216"))  # memory from 4 to 11 GB: little of it is ever used
    try:
        said = g.ask(BORDER, 60)
        say(said == "200000 200000 200000", f"border: letters that come back right, beside it and across it: {said}")
    finally:
        g.stop()
        (folder / "disk.raw").unlink(missing_ok=True)


def main():
    image = Path(sys.argv[1]).resolve()
    everything = [*(f"start-{n}" for n in START), *(f"open-{n}" for n in OPEN), "files", "border",
                  *(f"slot-{n}" for n in ("map", "words", "help", "registry"))]
    OUT.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[2:] or everything:
        if name.startswith("start-"):
            start(image, name[6:])
        elif name.startswith("slot-"):
            slot(image, name[5:])
        elif name.startswith("open-"):
            opened(image, name[5:])
        else:
            {"files": files, "border": border}[name](image)
    print(f"{bad} failed, see {OUT}" if bad else "all passed")
    return bool(bad)


if __name__ == "__main__":
    sys.exit(main())
