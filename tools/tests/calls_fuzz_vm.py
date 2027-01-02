#!/usr/bin/env python3
"""System calls of ring 3 with random values: python3 -B tools/tests/calls_fuzz_vm.py IMAGE [--seed N] [--runs N] [--calls N] [--each]
A program without a yes to anything calls everything there is: with addresses of the kernel, at the edge of its memory,
or that can't be, with sizes below zero, names outside its folder, and records full of such values. Each run is a seed.
After that a program of a person's own looks into a hundred folders, a thousand times: three times no is enough.
Then: the system goes on, the kernel's memory is as it was, and no file has changed but the program's own. About two minutes.
--each: the program writes down every call before it makes it, to find the one that went wrong (slow). In QEMU.
--src: src/System/Ring3 comes from this checkout. --same: every run has the same seed, to see whether memory gets lost.
"""
import argparse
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

HOOK = b"    //USB hot-plug"
OWN = "::/Home/Ring3/Files/CallFuzz"
GUEST = r'''
U0 Put(U8 *name,U8 *fmt,...)
{
  U8 *st=StrPrintJoin(NULL,fmt,argc,argv),*to=MStrPrint("::/Home/OUT/%s.TXT",name);
  FileWrite(to,st,StrLen(st));
  Free(st);
  Free(to);
}
U0 Runs()
{
  I64 k,c,res,go[4],mem=0;
  U8 *canary=MAlloc(0x10000),st[16];
  MemSet(canary,0xA5,0x10000);
  Sleep(8000);
  WinToTop(Fs);
  DirMk("::/Home/OUT");
  for (k=0;k<@RUNS@;k++) {
    go[0]=@SEED@+k*@STEP@;
    go[1]=@CALLS@;
    go[2]=canary;
    go[3]=@EACH@;
    FileWrite("@OWN@/go.TXT",go,sizeof(go));
    res=R3App("::/Programs/CallFuzz/Run.HC");
    Sleep(1000);	//Its memory goes back
    for (c=0;c<0x10000 && canary[c]==0xA5;c++);
    if (k==1) mem=sys_code_bp->used_u8s;	//The first one leaves tables that stay
    StrPrint(st,"h%d",k);
    Put(st,"window %d, desktop %d KB",Fs->data_heap->used_u8s/1024,adam_task->data_heap->used_u8s/1024);
    StrPrint(st,"r%d",k);
    Put(st,"%d %d %d",res,c==0x10000,(sys_code_bp->used_u8s-mem)/1024);
    DocClear;
  }
  R3App("C:/Home/Many/Many.HC");	//A thousand questions, if it could
  WinToTop(Fs);
  Put("END","x");
}
Runs;
'''


def main():
    a = argparse.ArgumentParser()
    a.add_argument("image", type=Path)
    a.add_argument("--seed", type=int, default=1)
    a.add_argument("--runs", type=int, default=4)
    a.add_argument("--calls", type=int, default=3000)
    a.add_argument("--each", action="store_true")
    a.add_argument("--src", action="store_true")
    a.add_argument("--same", action="store_true")
    o = a.parse_args()
    folder = ROOT / f"build/calls-fuzz-{o.seed}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    raw = folder / "d.raw"
    sv.tagged(o.image.resolve(), raw)
    c = f"{raw}@@{sv.C*512}"
    get = lambda f: sv.run("mtype", "-i", c, f, ok=False).decode("latin-1")  # noqa: E731
    put = lambda f, data: sv.run("mcopy", "-o", "-i", c, "-", "::/" + f, data=data)  # noqa: E731
    if o.src:
        for f in sorted((ROOT / "src/System/Ring3").glob("*.HC")):
            sv.run("mcopy", "-o", "-i", c, f, f"::/System/Ring3/{f.name}")
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    assert once.count(HOOK) == 1
    for d in ("Programs/CallFuzz", "Programs/CallFuzz/Parts", "Home/Ring3", "Home/Ring3/Files", "Home/Ring3/Files/CallFuzz"):
        sv.run("mmd", "-i", c, "::/" + d, ok=False)
    put("Programs/CallFuzz/Run.HC", (ROOT / "tools/tests/calls_fuzz/Run.HC").read_bytes())
    put("Programs/CallFuzz/Parts/Good.HC", b"I64 Good() {return 5;}\n;\n")
    sv.run("mmd", "-i", c, "::/Home/Many")
    put("Home/Many/Many.HC", (ROOT / "tools/tests/calls_fuzz/Many.HC").read_bytes())
    for k in range(20):
        sv.run("mmd", "-i", c, f"::/Home/Many/d{k}")
        put(f"Home/Many/d{k}/a.TXT", b"x")
    guest = GUEST
    for k, v in (("RUNS", o.runs), ("SEED", o.seed), ("STEP", int(not o.same)), ("CALLS", o.calls), ("EACH", int(o.each)), ("OWN", OWN)):
        guest = guest.replace(f"@{k}@", str(v))
    put("Home/G.HC", guest.encode())
    put("System/StartUp/Once.HC", once.replace(HOOK, b'User("#include \\"::/Home/G\\";\\n");\n' + HOOK))

    def files():
        """Name and sum of every file that the program may not touch. (C:/Documents: Enter can mean Save. StartTime: the
        desktop notes how long the start took.)"""
        top = folder / "tree"
        sv.run("mcopy", "-s", "-Q", "-n", "-i", c, "::/", top, ok=False)
        res = {str(f.relative_to(top)): f.read_bytes() for f in top.rglob("*") if f.is_file()}
        shutil.rmtree(top)
        return {f: hash(d) for f, d in res.items() if not re.match(r"Home/Ring3/|Home/OUT/|Logs/|TOSLOAD|Documents/|etc/StartTime", f)}
    before = files()
    shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", folder / "v.fd")
    vm = subprocess.Popen(
        ["qemu-system-x86_64", "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "1024", "-nic", "none",
         "-display", "none", "-monitor", "stdio", "-audiodev", "none,id=a", "-device", "intel-hda", "-device", "hda-output,audiodev=a",
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/v.fd",
         "-drive", f"id=d,if=none,format=raw,cache=unsafe,file={raw}", "-device", "ide-hd,drive=d,bus=ide.0"],
        stdin=subprocess.PIPE, stdout=subprocess.DEVNULL)

    def say(text):
        vm.stdin.write(text.encode() + b"\n")
        vm.stdin.flush()
    began = moved = time.time()
    last, done = "", 0
    stuck = [2, 6]
    try:
        while time.time() - moved < 90 and (done < o.runs or not get("::/Home/OUT/END.TXT")):
            for _ in range(3):  # QEMU on this PC misses finished disk reads unless it is spoken to
                say("info status")
                time.sleep(.25)
            # No key before the first program runs: Enter would open things on the desktop
            if time.time() - began < 150 and not get(f"{OWN}/go.TXT"):
                moved = time.time()
                continue
            # The person says no to everything. But a question for a line of text waits for Enter, as it should
            say("sendkey esc" if time.time() - moved < 8 else "sendkey ret")
            now = get(f"{OWN}/at.TXT") + str(done)
            if now != last:
                last, moved = now, time.time()
                stuck = [2, 6]
            # Nothing moves: a picture before Enter covers what is written there, if it is the kernel's last words
            while stuck and time.time() - moved > stuck[0]:
                n = stuck.pop(0)
                say(f"screendump {folder}/stuck{n}.ppm")
                if n == 6 and os.environ.get("FUZZ_MEM"):  # All memory, to look at a crash afterwards
                    say(f'pmemsave 0 {os.environ["FUZZ_MEM"]} "{folder}/mem.bin"')
            while get(f"::/Home/OUT/r{done}.TXT"):
                say(f"screendump {folder}/r{done}.ppm")
                done += 1
        say(f"screendump {folder}/end.ppm")
        time.sleep(1)
    finally:
        vm.kill()
        vm.wait()
    failed = 0

    def check(ok, what):
        nonlocal failed
        failed += not ok
        print("ok  " if ok else "FAIL", what, flush=True)
    for k in range(o.runs):
        res = get(f"::/Home/OUT/r{k}.TXT").split()
        if len(res) != 3:
            check(False, f"seed {o.seed+k}: it didn't come back. The last call written down: {get(f'{OWN}/at.TXT').strip()}")
            break
        more = f"; {res[2]} KB more in use than after the second" if k > 1 else ""
        more += "; " + get(f"::/Home/OUT/h{k}.TXT")
        check(res[:2] == ["0", "1"], f"seed {o.seed+k*(not o.same)}: result {res[0]}, the kernel's memory as it was: {res[1]}{more}")
    last = get(f"{OWN}/done.TXT").split()
    check(len(last) == 3 and last[0] == str(o.calls), f"the last program made all its calls: {last[:1]}, {int(last[1], 16) if len(last) == 3 else 0} of them answered")
    many = get("::/Home/Ring3/Files/Home-Many-Many.HC/done.TXT")
    check(many == "1000 0", "a thousand looks into other folders: " + repr(many))
    after = files()
    new = sorted(f for f in after if f not in before)
    gone = sorted(f for f in before if f not in after)
    changed = sorted(f for f in after if f in before and after[f] != before[f])
    # The system's own note on faster drawing, from the first start with it (Adam/Gr/FbWc.HC). Only with what it writes
    note = "etc/ScrnWc.TXT"
    if note in new and re.fullmatch(r"(ok|try) [^\n]+\n", get("::/" + note)):
        new.remove(note)
    # The loader's list of what this computer can start, from the first UEFI start (Boot/UEFI/LdrNext.HC)
    note = "etc/BOOTLIST.TXT"
    if note in new and re.fullmatch(r"([* ] [0-9A-F]{4} [^\n]*\n)+", get("::/" + note)):
        new.remove(note)
    check(not new and not gone and not changed, f"files outside the program's folder: new {new[:8]}, gone {gone[:8]}, changed {changed[:8]}")
    print(f"{failed} failed" if failed else "all passed", f"in {time.time()-began:.0f} s - pictures in", folder)
    if not failed:
        raw.unlink()
    return failed


if __name__ == "__main__":
    sys.exit(bool(main()))
