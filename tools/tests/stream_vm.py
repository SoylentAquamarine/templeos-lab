#!/usr/bin/env python3
"""Sound handed over in pieces (SoundStreamNew in Drivers/Sound.HC): python3 -B tools/tests/stream_vm.py IMAGE [card...] [--load N] [--hog MS] [--odd KIND]

QEMU records what the sound card plays; every sample must be there, in order, once. About 20 seconds a card.
--hog MS: a program works MS without giving the others a turn, three times a second. With HDA a few short silences are
allowed, until CalicOS is far enough ahead. Nothing may come twice or be lost. It goes 139 to 145 ms ahead at most, and wants 12 of them left: when MS
comes near 125 there is a silence nearly each time, and the test fails. --odd KIND (HDA): the card's place is pretended
to be wrong now and then, as real cards do: back, zero, beyond (nothing may be heard of it), still (it stands still for
600 ms: silence only), lag (always 400 frames late: nothing to hear, with --hog silence only). --load N: N tasks that only count share QEMU's processor while it plays.
On a busy computer QEMU itself throws HDA's sound away. The test tells such a loss from CalicOS's own by the place, says so
and makes the recording once more, three in all.
"""
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv  # noqa: E402

AFTER = b"    //USB hot-plug"
FRAMES = 200000
LOAD = 0    # --load N
HOGS = 0    # --hog MS
ODD = ""    # --odd KIND
SRC = "--src" in sys.argv     # The drivers of this tree, not the image's
BUSY = 1.0  # Seconds QEMU's threads may wait for a processor before a late CalicOS is excused. A quiet computer: see the output
CARDS = {"ac97": ["-device", "AC97,audiodev=a"], "es1370": ["-device", "ES1370,audiodev=a"],
         "hda": ["-device", "intel-hda", "-device", "hda-duplex,audiodev=a"],
         "virtio": ["-device", "virtio-sound-pci,audiodev=a"]}
# --hog MS: a task on the sound task's processor works MS without a Yield, three times a second
HOG = r'''
Bool hg_end=FALSE;
I64 hg_n=0;
U0 Hog(I64 us)
{
  while (!hg_end) {
    Busy(us);
    hg_n++;
    Sleep(330);
  }
}
'''
# Two wrong ones in a row: one alone is asked again at once
ODDS = {"back": "if (od_n%9<2) p=(p-300)&16383;", "zero": "if (od_n%11<2) p=0;", "beyond": "if (od_n%13<2) p+=16384;",
        "still": "if (cnts.jiffies-od_t>1500) {od_t=cnts.jiffies; od_p=p;}\n  if (od_p>=0 && cnts.jiffies-od_t<600) p=od_p;",
        "lag": "p=(p-400)&16383;"}
ODDLY = r'''
I64 od_n=0,od_t=cnts.jiffies,od_p=-1;
I64 Odd()
{
  I64 p=HdaPlace;
  od_n++;
  @@
  return p;
}
'''
PROGRAM = r'''
U8 st[4096];
I64 sn,si,sk,sp,sfree,sbig;
I16 *sb=MAlloc(8192*4),*sr=MAlloc(4096*4);
CSoundStream *t;
*st=0;
Sleep(1500);
sfree=Fs->data_heap->used_u8s;
t=SoundStreamNew(8192);
t->pause=TRUE;
sn=0;
while (sn<%d) {
  sk=MinI64(%d-sn,RandU16%%5000+1);
  for (si=0;si<sk;si++) {
    sb[si*2]=((sn+si)*7919+12345)&0xFFFF;
    sb[si*2+1]=((sn+si)*104729+54321)&0xFFFF;
  }
  sp=0;
  while (sp<sk) {
    si=SoundPut(t,sb+sp*2,sk-sp);
    sp+=si;
    if (!si) {
      t->pause=FALSE;
      Sleep(5);
    }
  }
  sn+=sk;
}
t->ending=TRUE;
while (t->out<t->in) Sleep(5);
Sleep(50);
//PROBE END
CatPrint(st,"played %%d gaps %%d\n",t->out,t->gaps);
t->ending=FALSE;
MemSet(sb,0,8192*4);
SoundPut(t,sb,3000);
Sleep(300);
SoundPut(t,sb,3000);
Sleep(300);
CatPrint(st,"gaps %%d\n",t->gaps);
t->pause=TRUE;
SoundPut(t,sb,5000);
si=SoundRoom(t);
Sleep(100);
CatPrint(st,"paused %%d %%d\n",si,SoundRoom(t));
SoundFlush(t);
t->pause=FALSE;
Sleep(100);
CatPrint(st,"flushed %%d\n",SoundRoom(t));
CatPrint(st,"gaps %%d\n",t->gaps);
CatPrint(st,"recent %%d %%d\n",SoundRecent(sr,4096),SoundRecent(sr,5000));
SoundOff;
SoundStreamDel(t);
CatPrint(st,"refused %%d %%d\n",SoundStreamNew(5000),SoundStreamNew(512));
for (si=0;si<20;si++) {
  t=SoundStreamNew(8192);
  SoundStreamDel(t);
}
CatPrint(st,"voices %%d\n",SoundVoiceFree);
//PROBE SAYS
FileWrite("::/Home/StrT.TXT",st,StrLen(st));
''' % (FRAMES, FRAMES)
# One gap, not two: only running dry between samples counts. What was put in last ended, and the rest was flushed
WANT = [f"played {FRAMES} gaps 0", "gaps 1", "paused 3192 3192", "flushed 8192", "gaps 1", "recent 4096 0",
        "refused 0 0", "voices 0"]


def faults(got, want):
    """What happened to the recording, in frames: (where, how much, "again", "left out" or "of silence")."""
    out, g, w = [], 0, 0
    got = got[:len(want) * 2]
    while w < len(want) and g + 4 <= len(got) and len(out) < 12:
        if got[g:g + 4] == want[w:w + 4]:
            g, w = g + 4, w + 4
            continue
        start = g
        while g + 64 <= len(got) and got[g:g + 4] == bytes(4):
            g += 4
        if g > start:
            out.append((w // 4, (g - start) // 4, "of silence"))
        near = [k for k in range(max(0, w - 130000), min(len(want), w + 130000), 4) if want[k:k + 64] == got[g:g + 64]]    # It repeats after 65536 frames
        k = min(near, key=lambda x: abs(x - w), default=-1)
        if k < 0:
            out.append((w // 4, (len(want) - w) // 4, "left out"))     # Up to the end
            break
        if k != w:
            out.append((w // 4, abs(k - w) // 4, "again" if k < w else "left out"))
        w = k
    else:
        if w < len(want) and len(out) < 12:
            out.append((w // 4, (len(want) - w) // 4, "left out"))     # The recording ends too early
    return out


def run(image, card, hog=0):
    """(faults, losses of QEMU's own)"""
    folder = ROOT / "build/streamvm" / f"{image.stem}-{card}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "disk.raw"
    sv.tagged(image, raw)
    c = f"{raw}@@{sv.C*512}"
    if SRC:
        for f in ("HDA", "Sound", "ES1370"):
            sv.run("mcopy", "-o", "-i", c, ROOT / f"src/System/Drivers/{f}.HC", f"::/System/Drivers/{f}.HC")
    program = PROGRAM
    if LOAD:            # The start without load: the sound is the matter here
        program = program.replace("Sleep(1500);\n", 'FileWrite("::/Home/Go.TXT","x",1);\nSleep(6000);\n')
    begin, end = "t->pause=TRUE;\nsn=0;", "//PROBE END"
    if hog:
        program = HOG + program.replace(begin, f'Spawn(&Hog,{hog * 1000},"Hog");\n' + begin).replace(end, "hg_end=TRUE;\n" + end)
        program = program.replace("//PROBE SAYS", r'CatPrint(st,"hogged %d\n",hg_n);' + "\n//PROBE SAYS")
    if ODD:
        program = ODDLY.replace("@@", ODDS[ODD]) + program.replace(begin, "hda_place=&Odd;\n" + begin).replace(end, end + "\nhda_place=&HdaPlace;")
        program = program.replace("//PROBE SAYS", r'CatPrint(st,"odd %d still %d\n",hda_odd,hda_stalls);' + "\n//PROBE SAYS")
    if card == "hda" and b"HDA_AHEAD" in sv.run("mtype", "-i", c, "::/System/Drivers/HDA.HC", ok=False):
        program = program.replace(begin, "I64 dry=hda_dry;\n" + begin).replace(end, "dry=hda_dry-dry;")
        program = program.replace("//PROBE SAYS", r'CatPrint(st,"dry %d ahead %d\n",dry,hda_ahead);')
    sv.run("mcopy", "-o", "-i", c, "-", "::/Home/StrT.HC", data=program.encode())
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    assert once.count(AFTER) == 1, "Once.HC has changed: no place for the test"
    sv.run("mcopy", "-o", "-i", c, "-", "::/System/StartUp/Once.HC",
           data=once.replace(AFTER, b'Adam("#include \\"::/Home/StrT\\";");\n' + AFTER))
    shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "vars.fd")
    cpus, burn = [], []
    if LOAD:            # QEMU shares one processor of this computer with LOAD tasks that only count. The others feel nothing
        mine = sorted(os.sched_getaffinity(0))[-1:]
        cpus = ["taskset", "-c", ",".join(map(str, mine))]
    vm = subprocess.Popen(
        [*cpus, "qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "2048", "-nic", "none",
         "-display", "none", "-monitor", "stdio",
         "-audiodev", f"wav,id=a,path={folder}/out.wav,out.frequency=44100,out.format=s16", *CARDS[card],
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/vars.fd",
         "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0",
         *(["-trace", "hda_audio_overrun"] if card == "hda" else [])],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=(folder / "qemu.txt").open("wb"))

    def say(line):
        vm.stdin.write((line + "\n").encode())
        vm.stdin.flush()

    text = ""
    try:
        end = time.time() + 150      # On a full computer the start alone took a minute
        while time.time() < end and "voices" not in text and vm.poll() is None:
            for _ in range(8):
                say("info status")  # see slot_vm.start
                time.sleep(0.25)
            text = sv.run("mtype", "-i", c, "::/Home/StrT.TXT", ok=False).decode(errors="replace")
            if LOAD and not burn and sv.run("mtype", "-i", c, "::/Home/Go.TXT", ok=False):
                burn = [subprocess.Popen([*cpus, sys.executable, "-c", "while True: pass"]) for _ in range(LOAD)]
        kept_waiting = 0    # So many seconds its threads were ready and got no processor
        for f in Path(f"/proc/{vm.pid}/task").glob("*/schedstat"):
            kept_waiting += int(f.read_text().split()[1]) / 1e9
        say(f"screendump {folder}/end.ppm")
        time.sleep(0.5)
        say("quit")
        vm.wait(10)
    finally:
        vm.kill()
        vm.wait()
        for b in burn:
            b.kill()
            b.wait()
    raw.unlink()
    lines, bad = text.split("\n"), 0
    for i, w in enumerate(WANT):
        got = lines[i] if i < len(lines) else ""
        bad += got != w
        print("ok  " if got == w else "FAIL", card, got or "(nothing)", "" if got == w else f"instead of {w}")
    want = b"".join((((n * 7919 + 12345) & 0xFFFF) | ((n * 104729 + 54321) & 0xFFFF) << 16).to_bytes(4, "little")
                    for n in range(FRAMES))
    wav = (folder / "out.wav").read_bytes()[44:]
    at = wav.find(want[:64])
    same = 0
    if at >= 0:
        got = wav[at:at + len(want)]
        same = next((i for i in range(0, len(want), 4) if got[i:i + 4] != want[i:i + 4]), len(want)) // 4
    dry = re.search(r"^dry (\d+)", text, re.M)
    overrun = (folder / "qemu.txt").read_bytes().count(b"hda_audio_overrun")
    what = faults(wav[at:], want) if at >= 0 else [(0, FRAMES, "left out")]
    for line in lines:
        if line.startswith(("hogged", "dry", "odd")):
            print("    ", card, line)
    if ODD in ("back", "zero", "beyond", "still"):
        n = re.search(r"^odd (\d+) still (\d+)", text, re.M)
        seen = n and int(n[2 if ODD == "still" else 1])
        bad += not seen
        print("ok  " if seen else "FAIL", card, f"the driver noticed the pretended places ({ODD})")
    if card == "hda":
        print("    ", card, f"QEMU says {overrun} times that it threw sound away. Its threads waited {kept_waiting:.1f} s for a processor")
    if same == FRAMES or bad or card != "hda":
        bad += same != FRAMES
        print("ok  " if same == FRAMES else "FAIL", card, f"{same} of {FRAMES} frames recorded exactly, from {at}")
        return bad, False
    # CalicOS hands over 256 frames at a time, so its faults begin at a multiple of that. QEMU's begin anywhere
    ours = [x for x in what if x[0] % 256 == 0]
    for x in what:
        print("    ", card, f"at {x[0]}: {x[1]} {x[2]}:", "CalicOS" if x in ours else "QEMU")
    silent = dry and int(dry[1]) and all(x[2] == "of silence" for x in what)
    if (hog or ODD == "still") and all(x[2] == "of silence" for x in what):        # Held up, or nobody knows where the card is
        fine = len(what) <= 5
        print("ok  " if fine else "FAIL", card, f"{len(what)} times silence, nothing twice and nothing lost" if fine else "more than a few short silences")
        return int(not fine), False
    held = (hog or ODD == "still") and all(x[2] == "of silence" for x in ours)
    if overrun and len(ours) < len(what) and (held or not ours):    # It says so itself: the place alone proves nothing
        print("    ", card, "QEMU lost it, not CalicOS")
        return 0, True
    if silent and kept_waiting > BUSY:
        print("    ", card, "CalicOS came too late, but this computer kept it waiting")
        return 0, True
    print("FAIL", card, f"{same} of {FRAMES} frames recorded exactly, from {at}")
    return 1, False


def main():
    args, bad = [x for x in sys.argv[1:] if x != "--src"], 0
    for name in ("--load", "--hog", "--odd"):
        if name in args:
            i = args.index(name)
            globals()[{"--load": "LOAD", "--hog": "HOGS", "--odd": "ODD"}[name]] = args[i + 1] if name == "--odd" else int(args[i + 1])
            del args[i:i + 2]
    image = Path(args[0]).resolve()
    for card in args[1:] or CARDS:
        for left in (2, 1, 0):      # A recording without QEMU's own losses is needed in the end
            wrong, again = run(image, card, HOGS)
            if not again:
                break
            if not left:
                print("FAIL", card, "three recordings were spoiled: run this on a computer with less to do")
                wrong = 1
        bad += wrong
    print(f"{bad} failed" if bad else "all passed")
    sys.exit(bool(bad))


if __name__ == "__main__":
    main()
