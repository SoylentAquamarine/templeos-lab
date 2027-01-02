#!/usr/bin/env python3
"""The shutdown path (docs/SHUTDOWN.md) in QEMU: python3 -B tools/tests/shutdown_vm.py IMAGE [part ...]

Each part starts a copy of the image, drives it with keys as a person would, and afterwards reads the
disk from outside.
off:      Start > Shut Down > power off. The screen dims and a box counts down; the machine is off after
          about 5 s; the log has who asked, what the steps did and "Clean stop"; the disk check is clean; the
          next start doesn't say "without a clean stop".
restart:  the same with a restart.
cancel:   Esc and the Cancel button stop it, and it is in the log; "now" skips the wait.
write:    a program writes files without a pause while the machine is shut down: every file on the disk is
          whole, and the disk check is clean.
editor:   an editor with text that isn't saved: the box names the window and doesn't count down.
ring3:    two ring 3 programs that never look at a key or end by themselves don't hold it up.
ssh:      Spawn(&Reboot,..) over SSH restarts without a wait; a logged-in session hears of a shutdown.
program:  a task calls Reboot, as the updater's test does: the same path, without a wait.
updater:  the line the updater restarts with, in a task.
keys:     Ctrl-Alt-Del asks first; pressed twice it resets at once as before.
hold:     Ctrl-Alt-Del held down so that it repeats: the box, never the reset.
both:     a program's Reboot and one Ctrl-Alt-Del while the box is open, then Cancel: nothing restarts.
child:    a window that closes when asked, and the task it started is in the middle of a file.
background: a writer without a window that nobody ends.
kill:     a task ended in the middle of a file on an ordinary day: the kernel's count, and the disk.
held:     unsaved text, and the program that asks for the restart holds the disk.
tabs:     unsaved text in a tab that doesn't show.
slowtabs: the same on a slow disk: the window gets the time to put its text aside.
acpi:     the numbers for "off" are read from right and wrong ACPI tables made for the test.
stuck:    unsaved text on a disk whose reads never come back: the box comes all the same.
keep:     the unsaved text of a development window can't be kept aside: the log and the box say so.
must:     a restart that the system needs isn't lost when a person cancels another request.
enter:    a repeat of the Enter that was held when the box opened is no answer.
gate:     the gate for new files: who begins one waits and isn't counted, a write inside a write goes on.
lost:     the shutdown's own task is ended: the box goes, and a new shutdown can be asked for.
textonly: the start without a desktop: the power button switches off, and with the setting "do nothing" it is left alone.
finish:   the shutdown's own task is ended after programs were: the computer is switched off all the same.
refuses:  a second disk can't put down what it was given: the log and the box name it.
holder:   which disk counts for the shutdown after its holder was ended (the choice alone, flags set by hand).
second:   a program holds a second disk with an unflushed block and asks for power off: the disk is written out.
heldonly: the asker holds the start-up disk and nothing else touches it: it is written out and named.
late:     a disk needs 14 s to empty its cache: the power stays on until it has answered.
turn:     three slow disks use up the time for all disks: the healthy fourth still gets its try.
rests:    a disk task that waits as the SATA and NVMe drivers do isn't called a file that is still being written.
wake:     a disk task that was left behind comes back during the last steps, at ten moments: each restart comes.
bootfail: the start-up disk says no to its flush: the restart comes, the next start says the stop wasn't clean.
button, button_uefi: the power button (QEMU's system_powerdown), started by BIOS and by UEFI.
settings: the Control Panel's Power page with the keyboard; the button restarts, asks or does nothing.
blank:    the screen goes dark after a minute without input and comes back with a key.
control:  off and write on an image from before this work must fail: python3 ... OLDIMAGE control
Without names: all parts but control. Two minutes a part or less.
"""
import json
import re
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.qtype import key  # noqa: E402
from tools.tests import log_vm as lv, slot_vm as sv, storage_vm as st  # noqa: E402

UP = r"""
while (!desktop_drawn) Sleep(100);
Sleep(2500);
FileWrite("::/Home/UP.TXT","x",1);
"""
FILE_SIZE = 0x180000


class VM(lv.VM):
    """log_vm's machine, with a network card or UEFI when asked for."""

    def __init__(self, image, name, code=UP, nic="none", uefi=False, files=()):
        super().__init__(image, "sd-" + name, code)
        self.folder_name = name
        for where, data in files:
            self.write(where, data)
        self.nic, self.uefi, self.began = nic, uefi, 0

    def start(self):
        flash = []
        if self.uefi:
            shutil.copyfile(sv.FW / "OVMF_VARS.4m.fd", self.folder / "vars.fd")
            flash = ["-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
                     "-drive", f"if=pflash,format=raw,cache=unsafe,file={self.folder}/vars.fd"]
        sv.run("mdel", "-i", self.c, "::/Home/UP.TXT", ok=False)
        self.vm = subprocess.Popen(
            ["qemu-system-x86_64", "-name", self.folder.name, "-machine", "q35", "-accel", "kvm", "-smp", "2", "-m", "2048",
             "-nic", self.nic, "-display", "none", "-monitor", "stdio", "-serial", f"file:{self.folder}/serial", *flash,
             *self.drives], stdin=subprocess.PIPE, stdout=open(self.folder / "monitor", "wb"))
        self.began = time.time()

    def say(self, text):
        try:
            super().say(text)
        except (BrokenPipeError, OSError):
            pass

    def alive(self):
        return self.vm is not None and self.vm.poll() is None

    def up(self, seconds=120):
        """Until the desktop is there and quiet."""
        ok = self.wait(seconds, lambda: self.text("Home/UP.TXT"))
        if ok:
            self.wait(4)
        return ok

    def press(self, *names, pause=.5):
        for n in names:
            self.say("sendkey " + n)
            self.wait(pause)

    def type(self, text):
        for ch in text:
            self.say("sendkey " + key(ch))
            self.wait(.15)

    def picture(self, name):
        path = self.folder / f"{name}.ppm"
        path.unlink(missing_ok=True)
        self.say(f"screendump {path}")
        for _ in range(20):
            self.wait(.25)
            if path.exists() and path.stat().st_size > 1000:
                break
        return path

    def off_within(self, seconds):
        """Seconds until QEMU ended because the machine switched itself off, or None."""
        t = time.time()
        self.wait(seconds)
        return None if self.alive() else time.time() - t

    def log(self):
        return "".join(self.text("Logs/" + n) for n in sorted(self.names("Logs")) if n.startswith("System"))

    def wait_log(self, pattern, seconds=60):
        """Notes reach the file within half a minute."""
        return self.wait(seconds, lambda: re.search(pattern, self.log()))

    def fsck(self):
        part = self.folder / "c.part"
        sv.run("dd", f"if={self.raw}", f"of={part}", "bs=512", f"skip={sv.C}", "count=307200", "status=none")
        said = sv.run("fsck.fat", "-n", str(part), ok=False).decode("latin-1")
        part.unlink()
        return said

    def stop(self, picture="end"):
        if self.vm and self.vm.poll() is None:
            self.picture(picture)
            self.vm.kill()
        if self.vm:
            self.vm.wait()
            try:
                self.vm.stdin.close()
            except (BrokenPipeError, OSError):
                pass
        self.vm = None

    def done(self):
        self.stop()
        self.raw.unlink(missing_ok=True)


def dark(path):
    """The share of black dots, between 0 and 1. A dimmed screen has every second one black."""
    from PIL import Image
    try:
        img = Image.open(path).convert("RGB")
    except (OSError, SyntaxError):
        return -1.0
    data = img.tobytes()
    n = len(data)//3
    black = sum(1 for i in range(0, len(data), 3*7) if data[i] == 0 and data[i+1] == 0 and data[i+2] == 0)
    return black/(n/7)


def save_png(path):
    from PIL import Image
    try:
        Image.open(path).save(path.with_suffix(".png"))
    except (OSError, SyntaxError):
        pass


def menu(vm, choice=0, go=True):
    """Start > Shut Down, then the line CHOICE of its question (0 power off, 1 restart), and Yes."""
    vm.press("meta_l", "up", "up", "ret", pause=.6)
    for _ in range(choice):
        vm.press("down")
    if go:
        vm.press("ret")


def clean_disk(vm, bad):
    said = vm.fsck()
    last = said.strip().splitlines()[-1] if said.strip() else "no answer"
    print("    disk check:", last)
    for word in ("lost", "Bad ", "bad ", "share ", "Unused", "orphan", "Reclaim", "beyond"):
        if word in said:
            bad.append("the disk check: " + said[-400:])
            break


def next_start(vm, number, bad, clean=True):
    """Start it again: the line of start NUMBER comes, with or without the warning."""
    if not vm.alive():
        vm.start()
    if not vm.wait_log(rf" {number} \S+ \d+ note start \S+ Start {number}:", 150):
        bad.append(f"start {number} isn't in the log")
        return
    vm.wait(3)
    warned = re.search(rf" {number} \S+ \d+ warning start \S+ The start before this one ended without a clean stop", vm.log())
    if clean and warned:
        bad.append(f"start {number} says the stop before it wasn't clean")
    if not clean and not warned:
        bad.append(f"start {number} doesn't say that the stop before it wasn't clean")


def lines(vm, *patterns, bad, what=""):
    text = vm.log()
    for p in patterns:
        if not re.search(p, text):
            bad.append(f"{what}the log has no line like: {p}")
    return text


def off(image, name="off", choice=0):
    vm, bad = VM(image, name), []
    word = "Restart" if choice else "Power off"
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        menu(vm, choice)
        t = time.time()
        vm.wait(1.5)
        pic = vm.picture("box")
        share = dark(pic)
        save_png(pic)
        print(f"    black dots in the picture of the box: {share:.0%}")
        if not .25 < share < .7:
            bad.append(f"the screen isn't dimmed behind a box ({share:.0%} black, see {pic.with_suffix('.png')})")
        if choice:
            if not vm.wait_log(r" 2 \S+ \d+ note start \S+ Start 2:", 150):
                bad.append("it didn't restart")
            print(f"    start 2 is in the log {time.time()-t:.0f} s after Yes")
        else:
            took = vm.off_within(25)
            if took is None:
                bad.append("the machine is still on 25 s after Yes")
                save_png(vm.picture("still-on"))
            else:
                took = time.time() - t
                print(f"    off {took:.1f} s after Yes")
                if not 4 < took < 14:
                    bad.append(f"off after {took:.1f} s, not after about 5")
        if not choice:
            vm.stop()
            if "stopped" not in vm.text("Logs/Start.TXT"):
                bad.append("Start.TXT doesn't say stopped: " + vm.text("Logs/Start.TXT").strip())
            clean_disk(vm, bad)
        lines(vm, rf" 1 \S+ \d+ note start ShutDown {word} asked for by the Start menu, wait 5 s",
              rf"note start ShutDown Shutdown begins: {word}", r"start ShutDown Shutdown steps: \d+ programs closed.*disks written out: .*C",
              r" 1 \S+ \d+ note start \S+ Clean stop", bad=bad)
        next_start(vm, 2, bad)
    finally:
        vm.done()
    return bad


def restart(image):
    return off(image, "restart", 1)


def cancel(image):
    vm, bad = VM(image, "cancel"), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        menu(vm)
        vm.wait(1.5)
        vm.press("esc")
        vm.wait(1)
        share = dark(vm.picture("after-esc"))
        if share > .3:
            bad.append(f"after Esc the screen is still dimmed ({share:.0%} black)")
        vm.wait(7)
        if not vm.alive():
            return bad + ["the machine went off after Esc"]
        menu(vm)
        vm.wait(1)
        vm.press("tab", "ret")       # The Cancel button
        vm.wait(7)
        if not vm.alive():
            return bad + ["the machine went off after the Cancel button"]
        share = dark(vm.picture("after-cancel"))
        if share > .3:
            bad.append(f"after Cancel the screen is still dimmed ({share:.0%} black)")
        vm.wait_log(r"(?s)Power off cancelled at the desktop.*Power off cancelled at the desktop", 50)
        n = len(re.findall(r"note start ShutDown Power off cancelled at the desktop", vm.log()))
        if n != 2:
            bad.append(f"{n} lines about a cancelled power off in the log, not 2")
        if "Shutdown begins" in vm.log():
            bad.append("a cancelled shutdown began all the same")
        menu(vm)
        t = time.time()
        vm.wait(.7)
        vm.press("ret")              # "Shut down now"
        took = vm.off_within(12)
        if took is None:
            bad.append("after 'now' the machine is still on 12 s later")
        else:
            print(f"    'now': off {time.time()-t:.1f} s after Yes")
            if time.time() - t > 4.5:
                bad.append(f"'now' took {time.time()-t:.1f} s")
    finally:
        vm.done()
    return bad


WRITE = r"""
U8 *wr_b=MAlloc(%d);
I64 wr_i=0;
U0 WrFill(I64 n)
{//Each file says its number in every 8 bytes
  I64 j,*q=wr_b;
  for (j=0;j<%d/8;j++) q[j]=n<<32+j;
}
U0 WrGo()
{
  U8 name[64];
  DirMk("::/Home/W");
  while (!desktop_drawn) Sleep(100);
  Sleep(2500);
  FileWrite("::/Home/UP.TXT","x",1);
  while (TRUE) {
    WrFill(wr_i);
    StrPrint(name,"::/Home/W/F%%02d.BIN",wr_i%%12);
    FileWrite(name,wr_b,%d);
    wr_i++;
  }
}
WrGo;
""" % (FILE_SIZE, FILE_SIZE, FILE_SIZE)


def write(image, name="write"):
    """The writer is the hidden terminal's own task: a program with a window that never looks at a key."""
    vm, bad = VM(image, name, WRITE), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        menu(vm)
        t = time.time()
        took = vm.off_within(30)
        if took is None:
            bad.append("the machine is still on 30 s after Yes: switched off from outside, as a person would")
        else:
            print(f"    off {time.time()-t:.1f} s after Yes")
        vm.stop()
        whole_files(vm, bad)
        clean_disk(vm, bad)
        lines(vm, r"warning start ShutDown Shutdown: ended without its answer", r"Clean stop", bad=bad)
    finally:
        vm.done()
    return bad


def show_steps(text):
    for line in text.splitlines():
        if "ShutDown Shutdown" in line and ("steps:" in line or " warning " in line):
            print("    log:", line.split(" ShutDown ", 1)[1][:200])


def whole_files(vm, bad):
    """Every file the writer left is the text of one write, from its first byte to its last."""
    names = vm.names("Home/W")
    whole = 0
    for n in names:
        data = vm.read("Home/W/" + n)
        if len(data) != FILE_SIZE:
            bad.append(f"{n} has {len(data)} bytes, not {FILE_SIZE}")
            continue
        number = int.from_bytes(data[4:8], "little")
        if data == b"".join(((number << 32) + j).to_bytes(8, "little") for j in range(FILE_SIZE//8)):
            whole += 1
        else:
            bad.append(f"{n} isn't the text of one write")
    print(f"    {len(names)} files, {whole} whole")
    if len(names) < 3:
        bad.append(f"only {len(names)} files were written: no test")


# A writer that isn't the window's own task. Its code and memory are Adam's, so that they stay when the window
# that started it closes. %s: how it is started
WRITER = WRITE.replace("WrGo;\n", "CTask *wr_task=NULL;\n").replace("MAlloc(", "AMAlloc(").replace(
    '  while (!desktop_drawn) Sleep(100);\n  Sleep(2500);\n  FileWrite("::/Home/UP.TXT","x",1);\n', "")
# UP.TXT first: while the writer runs, no other task gets the disk between two of its files
AROUND = r"""
DirMk("::/Home/W");
while (!desktop_drawn) Sleep(100);
Sleep(2500);
Adam("#include \"::/Home/WR\";");
FileWrite("::/Home/UP.TXT","x",1);
Sleep(1000);
%s
"""
COUNT = r"""
U0 Count(I64)
{//What the kernel counts: file writes going on, and writes that were cut
  CHashExport *e1=HashFind("fs_writes",adam_task->hash_table,HTT_EXPORT_SYS_SYM),
	*e2=HashFind("fs_cut",adam_task->hash_table,HTT_EXPORT_SYS_SYM);
  I64 *w=NULL,*c=NULL,cut=-1;
  U8 *st;
  if (e1) w=e1->val;
  if (e2) c=e2->val;
  Sleep(5000);
  Kill(wr_task,FALSE);
  Sleep(7000);	//The kernel lets a task finish its file, 5 s at most
  if (c) cut=*c;
  if (w) st=MStrPrint("writes %d cut %d alive %d\n",*w,cut,TaskValidate(wr_task));
  else st=MStrPrint("no counter\n");
  FileWrite("::/Home/COUNT.TXT",st,StrLen(st));
}
"""


def writer(image, name, start, code="", keys=None, check=None, forced=None):
    """Shut down with a writer that is no window, and look at its files and the disk."""
    vm, bad = VM(image, name, AROUND % start, files=[("Home/WR.HC", (WRITER + code).encode())]), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        if check:
            check(vm, bad)
        menu(vm)
        t = time.time()
        if keys:
            vm.wait(.7)
            vm.press(*keys)
        took = vm.off_within(40)
        if took is None:
            bad.append("the machine is still on 40 s after Yes: switched off from outside, as a person would")
        else:
            print(f"    off {time.time()-t:.1f} s after Yes")
        vm.stop()
        whole_files(vm, bad)
        clean_disk(vm, bad)
        text = lines(vm, r"Shutdown steps: .*disks written out: .*C", r"Clean stop", bad=bad)
        show_steps(text)
        if forced is False and "ended without its answer" in text:
            bad.append("the window was ended although it closes by itself")
    finally:
        vm.done()
    return bad


def child(image):
    """The window closes when it is asked, and its end ends the task it started: that one is in the middle of a
    file. (The hidden terminal is the window. The writer is its child.)"""
    return writer(image, "child", 'wr_task=Spawn(&WrGo,NULL,"WrChild",,Fs);', keys=["ret"], forced=False)


def background(image):
    """A task without a window, started by nobody who ends: it writes on while the disks are written out."""
    return writer(image, "background", 'wr_task=Spawn(&WrGo,NULL,"WrBack");', keys=["ret"])


def kill(image):
    """A task is ended in the middle of a file, as Kill or a closed window does it any day. The count of writes
    going on must be 0 afterwards, and the disk whole."""
    def check(vm, bad):
        vm.wait(14)
        said = vm.text("Home/COUNT.TXT").strip()
        print("    after Kill in the middle of a file:", said or "nothing written")
        if not said.startswith("writes 0 cut 0 alive 0"):
            bad.append("after the Kill the kernel's count isn't 'writes 0 cut 0 alive 0': " + (said or "nothing"))
    return writer(image, "kill", 'wr_task=Spawn(&WrGo,NULL,"WrBack");\nSpawn(&Count,NULL,"Count");',
                  COUNT, keys=["ret"], check=check)


HELD = r"""
U0 Holder(I64)
{//A program that has disk C for itself and asks for a restart: it never gives the disk back
  while (!desktop_drawn) Sleep(100);
  Sleep(30000);
  BlkDevLock(Let2BlkDev('C'));
  Reboot;
}
Spawn(&Holder,NULL,"Holder");
"""


def held(image):
    """Text that isn't saved, and the program that asks for the restart holds the disk the text's file is on."""
    vm, bad = VM(image, "held", UP + HELD), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.press("ctrl-alt-t")
        vm.wait(4)
        vm.type('Ed("Note.TXT");\n')
        vm.wait(3)
        vm.type("unsaved words")
        save_png(vm.picture("editor"))
        t = time.time()
        if not vm.wait_log(r" 2 \S+ \d+ note start \S+ Start 2:", 110):
            bad.append("no restart within 110 s: the shutdown waits for the disk its asker holds")
            save_png(vm.picture("stuck"))
            return bad
        print(f"    start 2 is in the log {time.time()-t:.0f} s after the text was typed (the program asks 30 s after the desktop)")
        show_steps(lines(vm, r" 1 \S+ \d+ note start ShutDown Restart asked for by a program \(task Holder\), wait 0 s",
                         r" 1 \S+ \d+ warning start ShutDown Shutdown: unsaved text in 1 windows",
                         r" 1 \S+ \d+ \S+ start ShutDown Shutdown steps: .*disks written out: .*C",
                         r" 1 \S+ \d+ note start \S+ Clean stop", bad=bad))
        next_start(vm, 2, bad)
    finally:
        vm.done()
    return bad


def heldonly(image):
    """The program that asks for the restart holds the start-up disk, and nothing makes the log write at once
    (no warning, as in `held`). The shutdown ends the program, the disk then looks unused, and nobody touches it
    before the disks' turn. It must be written out and named all the same."""
    vm, bad = VM(image, "heldonly", UP + HELD), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        if not vm.wait_log(r" 2 \S+ \d+ note start \S+ Start 2:", 150):
            return ["no restart within 150 s"]
        show_steps(lines(vm, r" 1 \S+ \d+ note start ShutDown Restart asked for by a program \(task Holder\), wait 0 s",
                         r" 1 \S+ \d+ \S+ start ShutDown Shutdown steps: .*disks written out: .*C",
                         r" 1 \S+ \d+ note start \S+ Clean stop", bad=bad))
        next_start(vm, 2, bad)
    finally:
        vm.done()
    return bad


def tabs(image, name="tabs", writes=0):
    """A development window with two files. Text is typed in one, and then the other tab is shown.
    writes: the disk takes only so many a second from "Shut down anyway" on."""
    files = [("etc/Develop.TXT", b"C:/Home/TabA.HC\nC:/Home/TabB.HC\n*no file list\n"),
             ("Home/TabA.HC", b"//A\n"), ("Home/TabB.HC", b"//B\n")]
    vm, bad = VM(image, name, files=files), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.press("ctrl-alt-t")
        vm.wait(4)
        vm.type("Develop;\n")
        vm.wait(8)
        save_png(vm.picture("develop"))
        vm.type("unsaved")
        vm.wait(1)
        save_png(vm.picture("typed"))
        vm.press("ctrl-tab")
        vm.wait(2)
        save_png(vm.picture("other-tab"))
        menu(vm)
        vm.wait(2)
        pic = vm.picture("box")
        save_png(pic)
        share = dark(pic)
        if not .25 < share < .7:
            bad.append(f"no box on a dimmed screen ({share:.0%} black)")
        vm.wait(9)
        if not vm.alive():
            return bad + ["it went off without a word about the unsaved text in the tab that didn't show"]
        if not .25 < dark(vm.picture("box-later")) < .7:
            bad.append("the box didn't wait for an answer")
        vm.press("tab")
        if writes:
            vm.say(f"block_set_io_throttle d 0 0 0 0 0 {writes}")
        vm.press("ret")              # "Shut down anyway"
        limit = 60 if writes else 25
        took = vm.off_within(limit)
        if took is None:
            bad.append(f"'Shut down anyway' didn't switch off within {limit} s")
        else:
            print(f"    off {took:.1f} s after 'Shut down anyway'")
        vm.stop()
        show_steps(vm.log())
        kept = [n for n in vm.names("etc/Develop") if n.upper().endswith(".TXT")]
        print(f"    kept aside for the next start: {len(kept)} files")
        if len(kept) != 1 or b"unsaved" not in vm.read("etc/Develop/" + kept[0]):
            bad.append("the text of the tab that didn't show wasn't kept aside")
        said = lines(vm, r"Shutdown: going on with unsaved text in 1 windows", r"Clean stop", bad=bad)
        if "skipped: keeping the unsaved text" in said:
            bad.append("the log says that the text wasn't kept in time")
        clean_disk(vm, bad)
    finally:
        vm.done()
    return bad


def slowtabs(image):
    """As `tabs`, and the disk is slow: 2 writes a second. The window makes the folder first and then the file. It may not be
    ended between the two: its text would be lost."""
    return tabs(image, "slowtabs", 2)


HOLD = r"""
U0 (*hk_kb)(U8 raw,Bool in_irq,U8 *last,I64 *sc);
U8 hk_last1=0,hk_last2=0;
I64 hk_sc1=0,hk_sc2=0;
U0 HoldByte(I64 b)
{//As a PS/2 keyboard's byte: first the interrupt's way, then the window manager's
  (*hk_kb)(b,TRUE,&hk_last1,&hk_sc1);
  (*hk_kb)(b,FALSE,&hk_last2,&hk_sc2);
}
U0 HoldKeys(I64)
{//Ctrl-Alt-Delete held down for two seconds: Delete comes again ten times a second, and is let
//go only at the end
  CHashExport *e=HashFind("KbdBuildSC",adam_task->hash_table,HTT_EXPORT_SYS_SYM);
  I64 i;
  if (!e) return;
  hk_kb=e->val;
  Sleep(8000);
  HoldByte(0x1D);
  HoldByte(0x38);
  for (i=0;i<20;i++) {
    HoldByte(0xE0);
    HoldByte(0x53);
    Sleep(100);
  }
  HoldByte(0xE0);
  HoldByte(0xD3);
  HoldByte(0xB8);
  HoldByte(0x9D);
  FileWrite("::/Home/KEYS.TXT","x",1);
}
Spawn(&HoldKeys,NULL,"HoldKeys");
"""


def hold(image):
    """Ctrl-Alt-Delete held down: the box, and never the reset. The keys are fed to the kernel from inside,
    because QEMU's monitor can't hold a key so that it repeats."""
    vm, bad = VM(image, "hold", UP + HOLD, files=[("etc/Settings.TXT", b"shut_secs=25\n")]), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        if not vm.wait(25, lambda: .25 < dark(vm.picture("box")) < .7):
            bad.append("no box after Ctrl-Alt-Delete")
        vm.wait(5)                   # The keys are let go by now
        if not vm.text("Home/KEYS.TXT") or re.search(r"Start 2:", vm.log()):
            bad.append("holding Ctrl-Alt-Delete reset the computer")
            return bad
        if not .25 < dark(vm.picture("box-held")) < .7:
            bad.append("the box is gone while nobody cancelled")
        vm.press("esc")
        vm.wait_log(r"Restart cancelled at the desktop", 45)
        vm.wait(4)
        text = vm.log()
        if "Restart cancelled at the desktop" not in text or re.search(r"Start 2:", text) or not vm.alive():
            bad.append("Esc after the keys were let go didn't cancel")
        if dark(vm.picture("after")) > .25:
            bad.append("a box is there again after the cancel")
    finally:
        vm.done()
    return bad


BOTH = r"""
U0 Other(I64)
{//A program that asks for a restart while a person looks at the box
  while (!sd_busy) Sleep(100);
  Sleep(1500);
  FileWrite("::/Home/OTHER.TXT","x",1);
  Reboot;
  FileWrite("::/Home/BACK.TXT","x",1);
}
Spawn(&Other,NULL,"Other");
"""


def both(image):
    """The box is open, a program calls Reboot, Ctrl-Alt-Del is pressed once, and then the person cancels:
    nothing may restart."""
    vm, bad = VM(image, "both", UP + BOTH, files=[("etc/Settings.TXT", b"shut_secs=25\n")]), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        menu(vm, 1)
        vm.wait(4)
        vm.press("ctrl-alt-delete")
        vm.wait(1.5)
        if not vm.alive() or not .25 < dark(vm.picture("box")) < .7:
            return bad + ["the box isn't there any more after Reboot in a program and one Ctrl-Alt-Del"]
        vm.press("esc")
        vm.wait(12)
        text = vm.log()
        share = dark(vm.picture("after"))
        print(f"    12 s after Esc: {'on' if vm.alive() else 'off'}, {share:.0%} black, the program's Reboot "
              f"{'came back' if vm.text('Home/BACK.TXT') else 'did not come back'}")
        if not vm.text("Home/OTHER.TXT"):
            bad.append("the program didn't call Reboot: no test")
        if re.search(r"Start 2:", text) or not vm.alive() or "Shutdown begins" in text:
            bad.append("it restarted after the person cancelled")
        if share > .25:
            bad.append("a box is there again after the cancel")
        if not vm.text("Home/BACK.TXT"):
            bad.append("the program's Reboot didn't come back after the cancel")
        vm.wait_log(r"Restart cancelled at the desktop", 45)
        lines(vm, r"Restart cancelled at the desktop", bad=bad)
        # And the computer can still be restarted
        vm.press("ctrl-alt-t")
        vm.wait(4)
        vm.type("Reboot;\n")
        next_start(vm, 2, bad)
    finally:
        vm.done()
    return bad


def editor(image):
    vm, bad = VM(image, "editor"), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.press("ctrl-alt-t")
        vm.wait(4)
        vm.type('Ed("Note.TXT");\n')
        vm.wait(3)
        vm.type("unsaved words")
        vm.wait(1)
        save_png(vm.picture("editor"))
        menu(vm)
        vm.wait(2)
        pic = vm.picture("blocked")
        save_png(pic)
        share = dark(pic)
        print(f"    black dots in the picture of the box: {share:.0%}")
        if not .25 < share < .7:
            bad.append(f"no box on a dimmed screen ({share:.0%} black)")
        vm.wait(9)
        if not vm.alive():
            return bad + ["it went off with unsaved text, without an answer"]
        share = dark(vm.picture("blocked-later"))
        if not .25 < share < .7:
            bad.append("the box didn't wait for an answer")
        vm.press("ret")              # Enter is Cancel here
        vm.wait(6)
        if not vm.alive():
            return bad + ["Enter in the box with unsaved text went on instead of cancelling"]
        vm.wait_log(r"Power off cancelled at the desktop", 45)
        text = vm.log()
        if "Power off cancelled at the desktop" not in text or "Shutdown begins" in text:
            bad.append("the cancel isn't in the log, or it began all the same")
        menu(vm)
        vm.wait(1.5)
        vm.press("tab", "ret")       # "Shut down anyway"
        took = vm.off_within(20)
        if took is None:
            bad.append("'Shut down anyway' didn't switch off within 20 s")
            save_png(vm.picture("still-on"))
        vm.stop()
        lines(vm, r"warning start ShutDown Shutdown: going on with unsaved text in 1 windows", r"Clean stop", bad=bad)
        if "Note.TXT" in vm.names("Home"):
            bad.append("Note.TXT was saved without being asked")
    finally:
        vm.done()
    return bad


RING3 = r"""
U8 *r3_src="U0 Forever() { while (TRUE); }\n\"deaf\\n\";\nForever;\n;\n";
FileWrite("::/Home/Deaf.HC",r3_src,StrLen(r3_src));
while (!desktop_drawn) Sleep(100);
Sleep(2500);
if (!R3Make("::/Home/Deaf.HC","::/Home/Deaf")) {
  if (R3SpawnFile("::/Home/Deaf.BIN.Z","Deaf2",-1,TRUE))
    FileWrite("::/Home/R3A.TXT","x",1);
}
Sleep(500);
FileWrite("::/Home/UP.TXT","x",1);
R3App("::/Home/Deaf.HC");
"""


def ring3(image):
    vm, bad = VM(image, "ring3", RING3), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        if not vm.text("Home/R3A.TXT"):
            bad.append("the ring 3 program without a window didn't start: half a test")
        vm.wait(3)
        menu(vm)
        t = time.time()
        vm.wait(.7)
        vm.press("ret")
        took = vm.off_within(25)
        if took is None:
            bad.append("two deaf ring 3 programs kept the machine on for 25 s")
            save_png(vm.picture("still-on"))
        else:
            print(f"    off {time.time()-t:.1f} s after Yes")
            if time.time() - t > 12:
                bad.append(f"it took {time.time()-t:.1f} s")
        vm.stop()
        text = lines(vm, r"Shutdown steps: \d+ programs closed", r"Clean stop", bad=bad)
        m = re.search(r"Shutdown steps: (\d+) programs closed(, (\d+) in ring 3 stopped)?(, (\d+) ended without their answer)?", text)
        if m:
            print(f"    {m[1]} programs, {m[3] or 0} in ring 3 had to be stopped, {m[5] or 0} ended without their answer")
            if int(m[1]) < 2 or not m[3]:
                bad.append("the programs weren't seen, or none had to be stopped")
        clean_disk(vm, bad)
    finally:
        vm.done()
    return bad


def ssh_vm(image, name):
    from tools.tests.ssh_server_vm import keys_file
    with socket.create_server(("127.0.0.1", 0)) as s:
        port = s.getsockname()[1]
    folder = ROOT / "build" / f"log-sd-{name}"
    vm = VM(image, name, nic=f"user,model=e1000,hostfwd=tcp:127.0.0.1:{port}-:22")
    vm.write("etc/ssh/Keys.HC", keys_file(vm.folder))       # Keys made for this run only

    def ssh(*command, seconds=40, popen=False):
        args = ["ssh", "-F", "none", "-p", str(port), "-i", folder / "user", "-o", "IdentitiesOnly=yes", "-o", "IdentityAgent=none",
                "-o", f"UserKnownHostsFile={folder}/known", "-o", "GlobalKnownHostsFile=none", "-o", "HostKeyAlias=calicos",
                "-o", "StrictHostKeyChecking=yes", "-o", "BatchMode=yes", "-o", "LogLevel=ERROR", "-o", "ConnectTimeout=5",
                "temple@127.0.0.1", *command]
        if popen:
            return subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        try:
            return subprocess.run(args, capture_output=True, text=True, timeout=seconds, encoding="latin-1",
                                  stdin=subprocess.DEVNULL).stdout
        except subprocess.TimeoutExpired:
            return ""

    def answers(seconds):
        end = time.time() + seconds
        while time.time() < end and vm.alive():
            vm.say("info status")
            if "ssh-up" in ssh('"ssh-up\\n";', seconds=8):
                return True
            vm.wait(1)
        return False
    return vm, ssh, answers


def ssh(image):
    vm, call, answers = ssh_vm(image, "ssh")
    bad = []
    vm.start()
    try:
        if not vm.up() or not answers(90):
            return ["the desktop or the SSH server didn't come"]
        t = time.time()
        call('Spawn(&Reboot,NULL,"Reboot");')       # What tools/hw_test.py and tools/push_update.py send
        vm.wait(3)
        if answers(2):
            bad.append("3 s after Reboot over SSH the old system still answers")
        if not answers(90):
            bad.append("it doesn't answer SSH again within 90 s")
        took = time.time() - t
        print(f"    SSH answers again {took:.0f} s after Spawn(&Reboot,..)")
        if took > 45:
            bad.append(f"SSH back after {took:.0f} s: tools/hw_test.py expects about 30")
        vm.wait_log(r" 2 \S+ \d+ note start \S+ Start 2:", 60)
        text = lines(vm, r" 1 \S+ \d+ note start ShutDown Restart asked for by SSH \(task Reboot\), wait 0 s",
                     r"Shutdown steps: .*SSH stopped.*disks written out: .*C", r" 1 \S+ \d+ note start \S+ Clean stop", bad=bad)
        m = re.search(r" 1 (\d+\.\d+) \d+ note start ShutDown Restart asked.*\n(?:.*\n)*?.* 1 (\d+\.\d+) \d+ note start \S+ Clean stop", text)
        if m:
            print(f"    from the request to 'Clean stop': {float(m[2])-float(m[1]):.2f} s")
        next_start(vm, 2, bad)
        # A session that is logged in, and someone shuts down at the desktop
        if not answers(60):
            bad.append("after the restart SSH doesn't answer")
        session = call("-tt", popen=True)
        vm.wait(6)
        menu(vm, 1)
        vm.wait(.7)
        vm.press("ret")
        try:
            out = session.communicate(timeout=25)[0].decode("latin-1")
        except subprocess.TimeoutExpired:
            session.kill()
            out = session.communicate()[0].decode("latin-1") + " (no end within 25 s)"
        if "\nCalicOS is shutting down." not in out or "disconnect" in out:
            bad.append("the session wasn't told in a line of its own: " + repr(out[-200:]))
        else:
            print("    the session read: CalicOS is shutting down.")
        next_start(vm, 3, bad)
    finally:
        vm.done()
    return bad


PROGRAM = r"""
U0 PrGo(I64)
{//As tools/tests/update_vm.py and the updater's own test do it: a task calls Reboot
  while (!desktop_drawn) Sleep(100);
  Sleep(2500);
  FileWrite("::/Home/UP.TXT","x",1);
  if (!FileFind("::/Home/ONCE.TXT")) {
    FileWrite("::/Home/ONCE.TXT","x",1);
    Sleep(8000);
    Reboot;
  }
}
Spawn(&PrGo,NULL,"TestUpd");
"""


def updater(image):
    """The updater's own line, in a task as its page runs it. Its whole way needs a signed package:
    tools/tests/update_vm.py."""
    return program(image, "updater", 'ShutDown(SD_RESTART|SDF_PERSON,0,"the updater");', r"the updater")


def program(image, name="program", line="Reboot;", who=r"a program \(task TestUpd\)"):
    vm, bad = VM(image, name, PROGRAM.replace("Reboot;", line)), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.wait(5)
        t = time.time()
        next_start(vm, 2, bad)
        print(f"    start 2 is in the log {time.time()-t:.0f} s after the call in a task")
        lines(vm, r" 1 \S+ \d+ note start ShutDown Restart asked for by " + who + r", wait 0 s",
              r" 1 \S+ \d+ note start ShutDown Shutdown steps: ", r" 1 \S+ \d+ note start \S+ Clean stop", bad=bad)
    finally:
        vm.done()
    return bad


def keys(image):
    vm, bad = VM(image, "keys"), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.press("ctrl-alt-delete")
        vm.wait(2)
        pic = vm.picture("box")
        save_png(pic)
        share = dark(pic)
        if not .25 < share < .7:
            bad.append(f"Ctrl-Alt-Del: no box on a dimmed screen ({share:.0%} black)")
        vm.press("esc")
        vm.wait_log(r"Restart cancelled at the desktop", 45)
        if not vm.alive() or re.search(r"Start 2:", vm.log()):
            bad.append("it restarted although Esc was pressed")
        lines(vm, r"note start ShutDown Restart asked for by Ctrl-Alt-Del, wait 5 s", r"Restart cancelled at the desktop", bad=bad)
        # Twice: the way out when something hangs, at once and without saving, as it always was
        vm.press("ctrl-alt-delete")
        vm.wait(1.5)
        share = dark(vm.picture("box2"))
        if not .25 < share < .7:
            bad.append(f"Ctrl-Alt-Del after a cancel: no box ({share:.0%} black)")
        t = time.time()
        vm.press("ctrl-alt-delete")
        next_start(vm, 2, bad, clean=False)
        print(f"    pressed twice: start 2 in the log {time.time()-t:.0f} s later, and it says the stop wasn't clean")
        if re.search(r" 1 .*Shutdown begins", vm.log()):
            bad.append("pressed twice, the orderly shutdown began all the same")
        # Once, and left alone
        if not vm.up():
            bad.append("the desktop didn't come after the reset")
        vm.press("ctrl-alt-delete")
        next_start(vm, 3, bad)
        lines(vm, r" 2 \S+ \d+ note start ShutDown Shutdown begins: Restart", r" 2 \S+ \d+ note start \S+ Clean stop", bad=bad)
    finally:
        vm.done()
    return bad


def button(image, uefi=False, name="button"):
    vm, bad = VM(image, name, uefi=uefi), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.wait(4)                   # The button is watched from 3 s after Adam
        vm.say("system_powerdown")
        t = time.time()
        vm.wait(2)
        pic = vm.picture("box")
        save_png(pic)
        share = dark(pic)
        print(f"    black dots in the picture of the box: {share:.0%}")
        if not .25 < share < .7:
            bad.append(f"no box on a dimmed screen after the power button ({share:.0%} black)")
        took = vm.off_within(25)
        if took is None:
            bad.append("the machine is still on 27 s after the power button")
        else:
            print(f"    off {time.time()-t:.1f} s after the button")
        vm.stop()
        lines(vm, r"note start ShutDown Power off asked for by the power button, wait 5 s", r"Shutdown steps:", r"Clean stop", bad=bad)
        clean_disk(vm, bad)
        next_start(vm, 2, bad)
    finally:
        vm.done()
    return bad


def button_uefi(image):
    return button(image, True, "button_uefi")


def settings(image):
    bad = []
    # The page, with the keyboard only
    vm = VM(image, "settings")
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.press("ctrl-alt-shift-t")    # Full rights: the usual terminal doesn't have this one
        vm.wait(4)
        vm.press("right", "ret")
        vm.wait(4)
        vm.type("SetPowerOpen(0);\n")
        vm.wait(3)
        save_png(vm.picture("page"))
        vm.press("down", "down", "ret")      # "Power button: restart"
        vm.wait(2)
        vm.press("down", "down", "down", "down", "down", "down", "ret")      # "Wait shorter"
        vm.wait(2)
        save_png(vm.picture("page-after"))
        vm.press("esc")
        vm.wait(2)
        saved = vm.text("etc/Settings.TXT")
        print("    saved:", " ".join(x for x in saved.split() if x.split("=")[0] in ("power_button", "shut_secs", "blank_minutes")))
        if "power_button=1" not in saved or "shut_secs=4" not in saved:
            bad.append("the page didn't save 'restart' and a wait of 4 s with the keyboard: " + saved)
        vm.say("system_powerdown")
        vm.wait(2)
        share = dark(vm.picture("box"))
        if not .25 < share < .7:
            bad.append(f"no box after the power button ({share:.0%} black)")
        next_start(vm, 2, bad)
        lines(vm, r"note start ShutDown Restart asked for by the power button, wait 4 s", bad=bad)
    finally:
        vm.done()
    # Do nothing, and ask
    for value, word in ((3, "nothing"), (2, "ask")):
        vm = VM(image, f"settings{value}", files=[("etc/Settings.TXT", f"power_button={value}\n".encode())])
        vm.start()
        try:
            if not vm.up():
                bad.append("the desktop didn't come")
                continue
            vm.wait(4)
            vm.say("system_powerdown")
            vm.wait(9)
            pic = vm.picture(word)
            save_png(pic)
            if not vm.alive():
                bad.append(f"'{word}': the machine went off")
                continue
            if dark(pic) > .3:
                bad.append(f"'{word}': the screen is dimmed")
            if value == 2:
                vm.press("ret")      # The Start menu's question is open: Yes to "power off"
                took = vm.off_within(25)
                if took is None:
                    bad.append("'ask': Yes in the question didn't switch off")
                vm.stop()
                lines(vm, r"Power off asked for by the Start menu", bad=bad, what="'ask': ")
            else:
                vm.wait(25)
                if "asked for" in vm.log():
                    bad.append("'nothing': a shutdown was asked for")
        finally:
            vm.done()
    return bad


def blank(image):
    vm, bad = VM(image, "blank", files=[("etc/Settings.TXT", b"blank_minutes=1\n")]), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.wait(30)
        if dark(vm.picture("half")) > .9:
            bad.append("dark after half a minute")
        vm.wait(40)
        pic = vm.picture("dark")
        save_png(pic)
        share = dark(pic)
        print(f"    after 75 s without input: {share:.0%} black")
        if share < .99:
            bad.append(f"the screen isn't dark after a minute ({share:.0%} black)")
        vm.press("shift")
        vm.wait(1.5)
        share = dark(vm.picture("back"))
        if share > .3:
            bad.append(f"a key didn't bring the screen back ({share:.0%} black)")
    finally:
        vm.done()
    return bad


def control(image):
    """An image from before this work: the checks must find that it doesn't do these things."""
    bad = []
    for name, part in (("control-off", lambda i: off(i, "control-off")), ("control-write", lambda i: write(i, "control-write"))):
        found = part(image)
        print(f"  {name}: {len(found)} things found, as they should be:" if found else f"  {name}: nothing found")
        for line in found:
            print("     -", line[:160].replace("\n", " "))
        if not found:
            bad.append(f"{name} found nothing wrong on the old image: the test proves nothing")
    return bad


STUCK = r"""
U0 Stuck(I64)
{//Disk C's drive is taken and never given back: reading a file there doesn't come back
  CDrv *dv=Let2Drv('C');
  while (!desktop_drawn) Sleep(100);
  Sleep(30000);
  while (LBts(&dv->locked_flags,DVlf_LOCKED)) Yield;
  dv->owning_task=Fs;
  while (TRUE) Sleep(1000);
}
Spawn(&Stuck,NULL,"Stuck");
"""


def stuck(image):
    """Unsaved text, and its disk is free but reads from it never come back. The box must come all the same.
    The power button asks, because the Start menu may need the disk."""
    vm, bad = VM(image, "stuck", UP + STUCK), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.press("ctrl-alt-t")
        vm.wait(4)
        vm.type('Ed("Note.TXT");\n')
        vm.wait(3)
        vm.type("unsaved words")
        vm.wait(16)                  # The drive is taken 30 s after the desktop
        save_png(vm.picture("editor"))
        vm.say("system_powerdown")
        t = time.time()
        if not vm.wait(15, lambda: .25 < dark(vm.picture("box")) < .7):
            save_png(vm.picture("box"))
            return bad + ["no box within 15 s of the power button: the check of the unsaved text waits for the disk"]
        print(f"    the box came {time.time()-t:.1f} s after the power button")
        save_png(vm.picture("box"))
        vm.wait(7)
        if not vm.alive() or not .25 < dark(vm.picture("box-later")) < .7:
            bad.append("the box didn't wait for an answer about the unsaved text")
        vm.press("ret")              # Enter is Cancel here
        vm.wait(3)
        if not vm.alive() or dark(vm.picture("after")) > .25:
            bad.append("Cancel didn't take the box away")
        vm.say("system_powerdown")   # And once more: nothing of the first check is in the way
        if not vm.wait(15, lambda: .25 < dark(vm.picture("box2")) < .7):
            bad.append("no box the second time")
    finally:
        vm.done()
    return bad


def keep(image):
    """A development window with unsaved text, and the place where it is kept aside can't be written (a file
    has the folder's name). 'Shut down anyway' must say that the text wasn't kept."""
    files = [("etc/Develop.TXT", b"C:/Home/TabA.HC\n*no file list\n"), ("Home/TabA.HC", b"//A\n"),
             ("etc/Develop", b"in the way\n")]
    vm, bad = VM(image, "keep", files=files), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.press("ctrl-alt-t")
        vm.wait(4)
        vm.type("Develop;\n")
        vm.wait(8)
        vm.type("unsaved")
        vm.wait(1)
        save_png(vm.picture("typed"))
        menu(vm)
        vm.wait(2)
        if not .25 < dark(vm.picture("box")) < .7:
            bad.append("no box about the unsaved text")
        vm.press("tab", "ret")       # "Shut down anyway"
        if vm.off_within(45) is None:
            bad.append("'Shut down anyway' didn't switch off within 45 s")
        vm.stop()
        if vm.read("etc/Develop") != b"in the way\n":
            bad.append("the text could be kept after all: no test")
        show_steps(lines(vm, r"Shutdown: skipped: keeping the unsaved text of 1 development windows", r"Clean stop", bad=bad))
    finally:
        vm.done()
    return bad


MUST = r"""
U0 Must(I64)
{//What the updater does when a new system failed its trial, while a person looks at another box
  while (!sd_busy) Sleep(100);
  Sleep(1500);
  FileWrite("::/Home/OTHER.TXT","x",1);
  ShutDown(SD_RESTART|0x200,0,"a test (a restart the system needs)");
}
Spawn(&Must,NULL,"Must");
"""


def must(image):
    """The box of a person's power off is open, a restart that the system needs comes, and the person cancels:
    the needed restart must still happen."""
    vm, bad = VM(image, "must", UP + MUST, files=[("etc/Settings.TXT", b"shut_secs=25\n")]), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        menu(vm)
        vm.wait(5)
        if not vm.text("Home/OTHER.TXT") or not .25 < dark(vm.picture("box")) < .7:
            return bad + ["the box isn't open, or the other request didn't come: no test"]
        vm.press("esc")
        t = time.time()
        if not vm.wait_log(r" 2 \S+ \d+ note start \S+ Start 2:", 75):
            return bad + ["no restart within 75 s of the Cancel: the restart that the system needs was lost"]
        print(f"    start 2 is in the log {time.time()-t:.0f} s after the Cancel")
        lines(vm, r" 1 \S+ \d+ note start ShutDown Power off cancelled at the desktop",
              r" 1 \S+ \d+ note start ShutDown Restart asked for by a test \(a restart the system needs\), wait 0 s",
              r" 1 \S+ \d+ note start \S+ Clean stop", bad=bad)
    finally:
        vm.done()
    return bad


ENTER = r"""
U0 EnterAsk(I64)
{
  ShutDown(SD_RESTART,25,"a test (Enter held down)");
}
U0 EnterKeys(I64)
{//Enter is down when the box opens. Then it repeats once and is let go, so close together that
//the box's task sees both at its next look. The bytes go where a USB keyboard puts them
  while (!desktop_drawn) Sleep(100);
  Sleep(9000);
  FifoU8Ins(kbd.fifo2,0x1C);
  Sleep(300);
  Spawn(&EnterAsk,NULL,"EnterAsk");
  Sleep(1500);
  FifoU8Ins(kbd.fifo2,0x1C);
  FifoU8Ins(kbd.fifo2,0x9C);
  Sleep(500);
  FileWrite("::/Home/KEYS.TXT","x",1);
}
Spawn(&EnterKeys,NULL,"EnterKeys");
"""


def enter(image):
    """A repeat of the Enter that was held when the box opened is no answer, also when Enter was let go before
    the box's task looked."""
    vm, bad = VM(image, "enter", UP + ENTER), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        if not vm.wait(20, lambda: vm.text("Home/KEYS.TXT")):
            # The hook writes that file after the keys. If the restart began at once, it never gets there
            if vm.wait_log(r"Restart asked for by a test \(Enter held down\)", 45):
                return bad + ["the repeat of the held Enter was taken as 'now': the restart began at once"]
            return bad + ["the keys weren't sent: no test"]
        vm.wait(5)
        share = dark(vm.picture("box"))
        text = vm.log()
        if "Shutdown begins" in text or re.search(r"Start 2:", text) or not .25 < share < .7:
            bad.append(f"the repeat of the held Enter was taken as 'now' ({share:.0%} black)")
            return bad
        vm.press("esc")
        if not vm.wait_log(r"Restart cancelled at the desktop", 45):
            bad.append("Esc didn't cancel afterwards")
    finally:
        vm.done()
    return bad


GATE = r"""
U0 GateWriter(I64)
{
  FileWrite("::/Home/G1.TXT","x",1);
}
U0 GateTest()
{//The gate as the shutdown shuts it. A task that begins a file waits and isn't counted. A write
//inside another write of the same task goes through.
  CHashExport *e=HashFind("fs_writes",adam_task->hash_table,HTT_EXPORT_SYS_SYM);
  I64 *w=e->val,held,count=99,nested,after,left=99,i;
  U8 *st;
  SdGateSet(TRUE);
  Spawn(&GateWriter,NULL,"GateWriter");
  Sleep(1500);
  held=!FileFind("::/Home/G1.TXT");
  for (i=0;i<10;i++) {	//The lowest of ten looks: the log may write a file of its own just now
    count=MinI64(count,*w);
    Sleep(20);
  }
  Fs->fs_wr=1;	//As if this task were inside a write
  FileWrite("::/Home/G2.TXT","x",1);
  Fs->fs_wr=0;
  nested=FileFind("::/Home/G2.TXT");
  SdGateSet(FALSE);
  Sleep(1000);
  after=FileFind("::/Home/G1.TXT");
  for (i=0;i<10;i++) {
    left=MinI64(left,*w);
    Sleep(20);
  }
  st=MStrPrint("held %d count %d nested %d after %d left %d\n",held,count,nested,after,left);
  FileWrite("::/Home/GATE.TXT",st,StrLen(st));
}
GateTest;
"""


def gate(image):
    """The gate for new files, as the shutdown uses it, tried by hand."""
    vm, bad = VM(image, "gate", UP + GATE), []
    want = "held 1 count 0 nested 1 after 1 left 0"
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.wait(4)
        said = vm.text("Home/GATE.TXT").strip()
        print("    " + (said or "nothing written"))
        if said != want:
            bad.append("expected: " + want)
    finally:
        vm.done()
    return bad


LOST = r"""
U0 Lost(I64)
{//Somebody ends the shutdown's own task while its box is open
  while (!sd_busy) Sleep(100);
  Sleep(2500);
  Kill(sd_task,FALSE);
  FileWrite("::/Home/OTHER.TXT","x",1);
}
Spawn(&Lost,NULL,"Lost");
"""


def lost(image):
    """The shutdown's task is ended while the box is open: after some seconds the box is gone, and a new
    shutdown can be asked for."""
    vm, bad = VM(image, "lost", UP + LOST, files=[("etc/Settings.TXT", b"shut_secs=25\n")]), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        menu(vm)
        vm.wait(4)
        if not vm.text("Home/OTHER.TXT"):
            return bad + ["the task wasn't ended: no test"]
        vm.wait(9)
        share = dark(vm.picture("after"))
        print(f"    13 s after Yes: {share:.0%} black")
        if share > .25 or not vm.alive():
            return bad + ["the box of the ended task is still there"]
        menu(vm, 1)
        vm.wait(2)
        if not .25 < dark(vm.picture("box2")) < .7:
            bad.append("no new shutdown can be asked for")
        vm.press("esc")
        vm.wait_log(r"Restart cancelled at the desktop", 45)
        lines(vm, r"error start .*The shutdown's task is gone\. Power off is dropped", r"Restart cancelled at the desktop", bad=bad)
    finally:
        vm.done()
    return bad


FINISH = r"""
U0 Lost2(I64)
{//Somebody ends the shutdown's own task when it has begun to end the programs
  while (sd_state!=2) Sleep(1);
  Kill(sd_task,FALSE);
}
Spawn(&Lost2,NULL,"Lost2");
"""


def finish(image):
    """The shutdown's task is ended after the point of no return: the computer is switched off all the same,
    with its disks written out and the log stopped."""
    vm, bad = VM(image, "finish", UP + FINISH), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        menu(vm)
        t = time.time()
        took = vm.off_within(60)
        if took is None:
            return bad + ["not off within 60 s of Yes: nobody finished the shutdown"]
        print(f"    off {time.time()-t:.0f} s after Yes")
        vm.stop()
        clean_disk(vm, bad)
        lines(vm, r"error start .*The shutdown's task is gone\. Power off is finished without it",
              r" 1 \S+ \d+ note start \S+ Clean stop", bad=bad)
        next_start(vm, 2, bad)
    finally:
        vm.done()
    return bad


HOLDER = r"""
U0 HolderTest()
{//What a disk looks like after the task that held it was ended: not "initialized", and it was
//written to without a flush. The flags are put back before any other task runs.
  CBlkDev *bd=Let2BlkDev('C');
  CDrv *dv;
  I64 old,a,b,c,k,j,held=1,i=(bd(I64)-blkdev.blkdevs(I64))/sizeof(CBlkDev);
  U8 *st;
  for (k=0;k<300 && held;k++) {	//Not while another task has a table block of this disk held back
    held=0;
    for (j=0;j<DRVS_NUM;j++) {
      dv=&blkdev.drvs[j];
      if (dv->dv_signature==DRV_SIGNATURE_VAL && dv->bd==bd) {
	if (Bt(&dv->fat_blk_dirty,0)) held=1;
      }
    }
    if (held) Sleep(10);
  }
  old=bd->flags;
  sd_disk[i].was=FALSE;
  bd->flags=old&~BDF_INITIALIZED|0x800;
  a=SdBdUse(bd);
  bd->flags=old&~(BDF_INITIALIZED|0x1800);
  b=SdBdUse(bd);
  sd_disk[i].was=TRUE;	//As if a shutdown had been asked for while the disk was in use
  c=SdBdUse(bd);
  sd_disk[i].was=FALSE;
  bd->flags=old;
  st=MStrPrint("unwritten %d nothing %d was in use %d\n",a,b,c);
  if (held) st=MStrPrint("a table block was held back for 3 s: no test\n");
  FileWrite("::/Home/HOLDER.TXT",st,StrLen(st));
}
HolderTest;
"""


def holder(image):
    """A disk whose holder was ended counts for the shutdown if it has something unwritten, or if it was in use
    when the shutdown was asked for (the shutdown itself ends the holder then); else not.
    Only the choice is tried, with the flags set by hand: no second disk is in this machine."""
    vm, bad = VM(image, "holder", UP + HOLDER), []
    want = "unwritten 1 nothing 0 was in use 1"
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.wait(3)
        said = vm.text("Home/HOLDER.TXT").strip()
        print("    " + (said or "nothing written"))
        if said != want:
            bad.append("expected: " + want)
    finally:
        vm.done()
    return bad


def more_disks(vm, n):
    """N more SATA disks, each with one FAT32 partition that has FATMARK.TXT."""
    from tools.tests import storage_vm as st
    for i in range(n):
        path = vm.folder / f"x{i}.raw"
        st.test_disk(path, False)
        vm.drives += ["-drive", f"id=x{i},if=none,format=raw,cache=unsafe,file={path}",
                      "-device", f"ide-hd,drive=x{i},bus=ide.{i+1}"]


def sx(go):
    """Hook code: the added disks' letters in sx_let, and up to three disks whose answer to "empty your cache"
    the test changes, for the shutdown's disk tasks only: late by sx_ms (bits in sx_slow), or no (bits in sx_no)."""
    text = "U8 sx_let[8];\nI64 sx_n=0,sx_ms=0,sx_slow=0,sx_no=0,sx_once=0,sx_rest=0,sx_seen=0,*sx_w=NULL;\n"
    for i in range(3):
        text += f"""Bool (*sx_real{i})(U8 *buf,I64 blk,I64 cnt,Bool wr);
Bool SxXfer{i}(U8 *buf,I64 blk,I64 cnt,Bool wr)
{{
  Bool r;
  I64 k;
  if (wr==TRUE && !StrCmp(Fs->task_name,"ShutDown disk")) {{
    if (sx_no&{1 << i}) {{
      if (cnt>0) (*sx_real{i})(buf,blk,cnt,2);
      return FALSE;
    }}
    r=(*sx_real{i})(buf,blk,cnt,wr);
    if (sx_slow&{1 << i}) {{
      if (sx_once) sx_slow&=~{1 << i};	//Slow the first time only
      OutU8(0xE9,'A'+{i});	//"Asked", for the test
      if (sx_rest && sx_w) {{	//It waits as the SATA and NVMe drivers do: the task counts as writing a file
	if (!Fs->fs_wr) Fs->fs_wr_end=0;
	Fs->fs_wr++;
	lock (*sx_w)++;
	for (k=0;k<sx_ms;k+=20) {{
	  Sleep(20);
	  if (!sx_seen) {{
	    if (StrFind("still being written",sd_skip)) {{
	      sx_seen=1;
	      OutU8(0xE9,'W');	//The box calls this task a file
	    }}
	  }}
	}}
	Fs->fs_wr--;
	lock (*sx_w)--;
      }} else
      Sleep(sx_ms);	//After the disk's own work. The disk's lock is held, as with a slow disk
      OutU8(0xE9,'a'+{i});	//"Answered", for the test: QEMU's debug port, if it has one
    }}
    return r;
  }}
  return (*sx_real{i})(buf,blk,cnt,wr);
}}
U0 SxHook{i}(U8 l)
{{
  CBlkDev *bd=Let2BlkDev(l);
  sx_real{i}=bd->RAM_dsk;
  bd->RAM_dsk=&SxXfer{i};
}}
"""
    return text + r"""U0 SxFind()
{
  U8 l,nm[32];
  for (l='D';l<='S';l++) {
    StrPrint(nm,"%c:/FATMARK.TXT",l);
    if (Let2Drv(l,FALSE)) {
      if (FileFind(nm) && sx_n<8) sx_let[sx_n++]=l;
    }
  }
  if (sx_n) FileWrite("::/Home/SX.TXT",sx_let,sx_n);
  else FileWrite("::/Home/SX.TXT","-",1);
}
U0 SxDo()
{
""" + go + r"""}
U0 SxGo(I64)
{
  while (!desktop_drawn) Sleep(100);
  Sleep(4000);
  SxFind;
  SxDo;
}
Spawn(&SxGo,NULL,"SxGo");
"""


def sx_vm(image, name, go):
    """The hook code goes into Adam's own memory: the shutdown ends the terminal that a test's code usually
    runs in, and its memory with it, and the disks would then call into nothing."""
    return VM(image, name, UP + 'Adam("#include \\"::/Home/Sx\\";");\n', files=[("Home/Sx.HC", sx(go).encode())])


def sx_letters(vm, n, seconds=40):
    vm.wait(seconds, lambda: vm.text("Home/SX.TXT"))
    found = vm.text("Home/SX.TXT").strip()
    return found if len(found) == n and found != "-" else ""


SECOND = r"""  CDrv *dv;
  U8 *b=MAlloc(512);
  CHashExport *e=HashFind("BlkWriteLater",adam_task->hash_table,HTT_EXPORT_SYS_SYM);
  Bool (*later)(CDrv *dv,U8 *buf,I64 blk,I64 cnt);
  if (!sx_n || !e) return;
  later=e->val;
  dv=Let2Drv(sx_let[0]);
  DrvLock(dv);	//A program that holds the second disk, has written a block without a flush, and asks
  BlkRead(dv,b,dv->drv_offset,1);
  (*later)(dv,b,dv->drv_offset,1);
  FileWrite("::/Home/ASK.TXT","x",1);
  ShutDown(SD_OFF,0,"a test (a program that holds a disk)");
"""


def second(image):
    """A program holds a second disk, has written a block to it without a flush, and asks for power off. The
    shutdown ends it first; the disk then looks unused. It must be written out and named all the same."""
    vm, bad = sx_vm(image, "second", SECOND), []
    more_disks(vm, 1)
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        letter = sx_letters(vm, 1)
        vm.wait(20, lambda: vm.text("Home/ASK.TXT"))      # The machine may be off by now: look once more
        if not letter or not vm.text("Home/ASK.TXT"):
            return ["the second disk wasn't found, or the block wasn't written: no test"]
        if vm.off_within(45) is None:
            bad.append("not off within 45 s")
        vm.stop()
        text = lines(vm, r"asked for by a test \(a program that holds a disk\)", bad=bad)
        steps = re.findall(r"Shutdown steps: [^\n]*", text)
        print("    log:", (steps or ["no line with the steps"])[-1][:230])
        if not steps or not re.search(rf"disks written out:[ A-Z]* {letter}\b", steps[-1]):
            bad.append(f"disk {letter} isn't named as written out")
        if f"disk {letter}" in (steps or [""])[-1].split("skipped:")[-1] and "skipped:" in steps[-1]:
            bad.append(f"disk {letter} is named as skipped")
    finally:
        vm.done()
    return bad


LATE = r"""  if (!sx_n) return;
  SxHook0(sx_let[0]);
  sx_slow=1;
  sx_ms=14000;
  FileWrite("::/Home/ASK.TXT","x",1);
  ShutDown(SD_OFF,0,"a test (a disk that is slow to empty its cache)");
"""


def late(image):
    """A second disk needs 14 s to empty its cache. The shutdown goes on after 5 s and says so, but the power
    stays on until the disk has answered."""
    vm, bad = sx_vm(image, "late", LATE), []
    more_disks(vm, 1)
    port = vm.folder / "port"
    vm.drives += ["-debugcon", f"file:{port}", "-global", "isa-debugcon.iobase=0xe9"]
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        letter = sx_letters(vm, 1)
        if not letter or not vm.wait(20, lambda: vm.text("Home/ASK.TXT")):
            return ["the second disk wasn't found, or nothing was asked: no test"]
        t = time.time()
        vm.wait(9)
        save_png(vm.picture("waiting"))
        took = vm.off_within(50)
        if took is None:
            return bad + ["not off within 60 s"]
        print(f"    off {time.time()-t:.1f} s after the request")      # The machine's own seconds can be shorter
        vm.stop()
        if not port.exists() or b"a" not in port.read_bytes():
            bad.append("the power went before the disk had answered (14 s of the machine's own time)")
        lines(vm, rf"skipped: [^\n]*disk {letter} doesn't answer", r"note start \S+ Clean stop", bad=bad)
    finally:
        vm.done()
    return bad


RESTS = r"""  if (!sx_n) return;
  SxHook0(sx_let[0]);
  sx_slow=1;
  sx_rest=1;
  sx_w=SdKernel("fs_writes");
  sx_ms=30000;	//Longer than the shutdown takes: the task is in its wait at every later step
  FileWrite("::/Home/ASK.TXT","x",1);
  ShutDown(SD_RESTART,0,"a test (a disk task that counts as a writer)");
"""


def rests(image):
    """A disk doesn't answer, and its task waits the way the SATA and NVMe drivers wait: it counts as a task
    that writes a file (DskRest in the kernel). The shutdown names the disk. It must not say as well that a
    file is still being written: that count is for the programs' files."""
    vm, bad = sx_vm(image, "rests", RESTS), []
    more_disks(vm, 1)
    port = vm.folder / "port"
    vm.drives += ["-debugcon", f"file:{port}", "-global", "isa-debugcon.iobase=0xe9"]
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        letter = sx_letters(vm, 1)
        if not letter or not vm.wait(20, lambda: vm.text("Home/ASK.TXT")):
            return ["the second disk wasn't found, or nothing was asked: no test"]
        if vm.wait_log(r" 1 \S+ \d+ \S+ start ShutDown Shutdown steps:", 60):
            save_png(vm.picture("box"))
        if not vm.wait_log(r" 2 \S+ \d+ note start \S+ Start 2:", 120):
            return ["no restart within 120 s"]
        seen = port.read_bytes() if port.exists() else b""
        print(f"    the debug port: {seen.decode('latin-1')}")
        if b"A" not in seen or b"a" in seen:
            bad.append("the disk's task wasn't in its wait during the last steps: no test")
        if b"W" in seen:
            bad.append("the box called the shutdown's own disk task a file that is still being written")
        lines(vm, rf"skipped: [^\n]*disk {letter} doesn't answer", r"note start \S+ Clean stop", bad=bad)
        text = vm.log()
        if "NOT counted as written out" in text:
            bad.append("the log says the disks don't count as written out")
    finally:
        vm.done()
    return bad


TURN = r"""  if (sx_n!=3) return;
  SxHook0('C');
  SxHook1(sx_let[0]);
  SxHook2(sx_let[1]);
  sx_slow=7;
  sx_ms=13000;
  ShutDown(SD_RESTART,0,"a test (three slow disks and a healthy one)");
"""


def turn(image):
    """Three disks are slow and use up the 12 s for all disks. The fourth is healthy: it must get its try and be
    named as written out, not as busy."""
    vm, bad = sx_vm(image, "turn", TURN), []
    more_disks(vm, 3)
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        found = sx_letters(vm, 3)
        if not found:
            return ["the three disks weren't found: no test"]
        last = found[2]
        if vm.wait_log(r" 1 \S+ \d+ \S+ start ShutDown Shutdown steps:", 90):
            save_png(vm.picture("box"))                 # The box names three disks then: more than one line
        if not vm.wait_log(r" 2 \S+ \d+ note start \S+ Start 2:", 150):
            return ["no restart within 150 s"]
        text = vm.log()
        steps = re.findall(r"Shutdown steps: [^\n]*", text)
        print("    log:", (steps or ["no line with the steps"])[-1][:300])
        if not steps:
            return ["the log has no line with the steps"]
        done, _, skipped = steps[-1].partition("skipped:")
        if not re.search(rf"disks written out:[ A-Z]* {last}\b", done):
            bad.append(f"the healthy disk {last} isn't named as written out")
        if f"disk {last}" in skipped:
            bad.append(f"the healthy disk {last} is named as skipped")
        if skipped.count("doesn't answer") != 3:
            bad.append("the three slow disks aren't all named as not answering")
    finally:
        vm.done()
    return bad


WAKES = 10
WAKE = r"""  U8 *st=NULL;
  I64 n=0;
  if (!sx_n) return;
  if (FileFind("::/Home/WAKE.TXT")) st=FileRead("::/Home/WAKE.TXT");
  if (st) n=*st-'a'+1;
  if (n>=%d) return;
  st=MStrPrint("%%c",'a'+n);
  FileWrite("::/Home/WAKE.TXT",st,1);
  SxHook0(sx_let[0]);
  sx_slow=1;
  sx_once=1;	//When the disk is asked once more in the last pass it answers at once
  sx_ms=5100+n*450;	//From just after the disk is given up (5 s) until after the reset
  ShutDown(SD_RESTART,0,"a test (a disk task that wakes late)");
""" % WAKES


def wake(image):
    """A disk's task that was left behind comes back during the last steps: while the log stops, while the disks
    are locked, while the box shows what was skipped, and just before the reset. Ten restarts, each with the
    disk 0.45 s later. Every restart must come."""
    vm, bad = sx_vm(image, "wake", WAKE), []
    more_disks(vm, 1)
    port = vm.folder / "port"
    vm.drives += ["-debugcon", f"file:{port}", "-global", "isa-debugcon.iobase=0xe9"]
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        if not sx_letters(vm, 1):
            return ["the second disk wasn't found: no test"]
        last = WAKES + 1
        if not vm.wait_log(rf" {last} \S+ \d+ note start \S+ Start {last}:", 75*WAKES):
            starts = len(re.findall(r"note start \S+ Start \d+:", vm.log()))
            save_png(vm.picture("stuck"))
            bad.append(f"only {starts} of {last} starts came")
        said = port.read_bytes() if port.exists() else b""
        print(f"    the disk was asked {said.count(b'A')} times and had answered before the reset {said.count(b'a')} times")
        if said.count(b"A") != WAKES:
            bad.append(f"the slow disk was asked {said.count(b'A')} times, not {WAKES}")
        if not 0 < said.count(b"a") < WAKES:
            bad.append("the answers don't fall on both sides of the reset: the test doesn't cover the last steps")
        text = vm.log()
        if len(re.findall(r"skipped: [^\n]*doesn't answer", text)) < WAKES:
            bad.append("the disk wasn't given up as not answering each time")
    finally:
        vm.done()
    return bad


BOOTFAIL = r"""  SxHook0('C');
  sx_no=1;
  FileWrite("::/Home/ASK.TXT","x",1);
  ShutDown(SD_RESTART,0,"a test (the start-up disk says no to its flush)");
"""


def bootfail(image):
    """The start-up disk says no when the shutdown tells it to empty its cache. Nothing more is written to it, so
    the log's last lines are lost and the next start says "without a clean stop". The restart comes all the same."""
    vm, bad = sx_vm(image, "bootfail", BOOTFAIL), []
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        if not vm.wait(30, lambda: vm.text("Home/ASK.TXT")):
            return ["nothing was asked: no test"]
        next_start(vm, 2, bad, clean=False)
        if re.search(r" 1 \S+ \d+ note start \S+ Clean stop", vm.log()):
            bad.append("'Clean stop' is in the log, though the disk was closed: the test didn't do what it says")
    finally:
        vm.done()
    return bad


REFUSES = r"""
U0 RfGo()
{
  U8 l,b[512];
  CDrv *dv;
  CHashExport *e=HashFind("BlkWriteLater",Fs->hash_table,HTT_EXPORT_SYS_SYM);
  Bool (*later)(CDrv *dv,U8 *buf,I64 blk,I64 cnt);
  later=e->val;
  for (l='D';l<='S';l++)
    if ((dv=Let2Drv(l,FALSE)) && dv->bd!=Let2BlkDev('C') && FileFind(MStrPrint("%C:/FATMARK.TXT",l))) {
      MemSet(b,'x',512);
      (*later)(dv,b,dv->drv_offset+20,1);
      FileWrite("::/Home/LET.TXT",&l,1);
    }
}
RfGo;
"""


def refuses(image):
    """Something waits in a second disk's memory, and the disk fails each flush"""
    vm, bad = VM(image, "refuses", UP + REFUSES), []
    extra, cfg = vm.folder / "extra.raw", vm.folder / "errors.txt"
    st.test_disk(extra, False)
    cfg.write_text('[inject-error]\nevent = "none"\niotype = "flush"\nerrno = "5"\n')
    graph = {"driver": "blkdebug", "node-name": "bad", "config": str(cfg),
             "image": {"driver": "raw", "file": {"driver": "file", "filename": str(extra)}}}
    vm.drives = [*vm.drives, "-blockdev", json.dumps(graph), "-device", "ide-hd,drive=bad,bus=ide.1"]
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.wait(4)
        let = vm.text("Home/LET.TXT")
        if not let:
            return ["the second disk wasn't found"]
        menu(vm)
        end, last = time.time() + 30, None
        while vm.alive() and time.time() < end:      # What the box says last
            pic = vm.picture("step")
            if vm.alive() and pic.exists() and pic.stat().st_size > 1000 and .25 < dark(pic) < .7:
                last = pic.replace(pic.with_name("box.ppm"))
        if vm.alive():
            bad.append("the machine is still on 30 s after Yes")
        if last:
            save_png(last)      # For people: "This couldn't be finished: disk ..."
        text = vm.log()
        show_steps(text)
        if not re.search(rf"warning start ShutDown Shutdown: skipped: disk {let}: its cache couldn't be emptied", text):
            bad.append(f"the log doesn't say that disk {let} failed")
        if re.search(rf"disks written out:[ A-Z]* {let}[ ;]", text):
            bad.append(f"the log says that disk {let} was written out")
        if not re.search(r"disks written out:[ A-Z]* C", text):
            bad.append("the log doesn't say that disk C was written out")
        if not re.search(r"Clean stop", text):
            bad.append("no clean stop of the log, which is on another disk")
    finally:
        vm.done()
        extra.unlink(missing_ok=True)
    return bad


def loader_menu(vm):
    """Is the loader's start menu drawn? Orange lines on cream, as tools/tests/efi_m4.py looks for it."""
    from PIL import Image
    try:
        im = Image.open(vm.picture("menu")).convert("RGB")
    except (OSError, SyntaxError):
        return False
    colors = {im.getpixel((x, y)) for x in (4, im.width // 2) for y in range(0, im.height, 4)}
    return {(255, 246, 231), (240, 160, 80)} <= colors


def button_on(vm, seconds=90):
    """Until CalicOS has the power button noted in the hardware: bit 8 of the register at 602h. Within a fifth of a second."""
    end = time.time() + seconds
    while time.time() < end and vm.alive():
        vm.say("i /1xh 0x602")
        time.sleep(.2)
        found = re.findall(rb"portw\[0x0*602\] = 0x(\w+)", (vm.folder / "monitor").read_bytes())
        if found and int(found[-1], 16) != 0xFFFF and int(found[-1], 16) & 0x100:   # FFFF: nothing answers yet
            return True
    return False


def textonly(image):
    """The Command Prompt without a desktop: the power button goes by its setting there. It switches off in order, also
    when it is pressed before the settings are loaded, and with "do nothing" its hardware is left alone.
    Ctrl-Alt-Del restarts there as soon as the settings are loaded."""
    bad = []
    for name, value, early in (("textonly", 0, False), ("textonly-early", 0, True), ("textonly-nothing", 3, False),
                               ("textonly-ask", 2, False), ("textonly-keys", 0, False)):
        vm = VM(image, name, uefi=True, files=[("etc/Settings.TXT", f"power_button={value}\n".encode())])
        vm.start()
        try:
            if not vm.wait(60, lambda: loader_menu(vm)):
                return bad + [f"{name}: the loader's menu didn't come: no test"]
            vm.say("sendkey 2")
            if early:       # As soon as QEMU's register says that the button is looked at: long before the settings
                if not button_on(vm):
                    return bad + [f"{name}: the power button's hardware isn't set up"]
            elif not vm.wait_log(r"Start \d+: CalicOS .*command prompt", 120):
                return bad + [f"{name}: no start without a desktop: no test"]
            vm.wait(.3 if early else 25 if value else 4)
            t = time.time()
            if name == "textonly-keys":
                vm.say("sendkey ctrl-alt-delete")
                lines_after = vm.wait(40, lambda: loader_menu(vm))
                print(f"    {name}: the start menu again after {time.time()-t:.0f} s")
                if not lines_after:
                    bad.append(f"{name}: no restart 40 s after Ctrl-Alt-Del")
                vm.stop()
                lines(vm, r"note start ShutDown Restart asked for by Ctrl-Alt-Del", r"Shutdown steps:", r"Clean stop",
                      bad=bad, what=name + ": ")
                continue
            vm.say("system_powerdown")
            off = vm.off_within(40 if early else 15)
            vm.stop()
            text = vm.log()
            if not value:
                if off is None:
                    bad.append(f"{name}: the machine is still on after the power button")
                else:
                    print(f"    {name}: off {time.time()-t:.0f} s after the button")
                lines(vm, r"Power: .*button watched: 1", r"note start ShutDown Power off asked for by the power button",
                      r"Shutdown steps:", r"Clean stop", bad=bad, what=name + ": ")
                clean_disk(vm, bad)
                at = [re.search(rf" \d+ (\d+\.\d+) \d+ \S+ \S+ \S+ {w}", text) for w in ("Power: .*watched", "The power button was")]
                if all(at):
                    a, b = (float(m[1]) for m in at)
                    print(f"    {name}: watched {a} s after the start, the press was dealt with at {b} s")
                    if early and b - a < 2:     # It was pressed within a second after the first
                        bad.append(f"{name}: the settings came too soon: a press before them was not tried")
            else:
                if off is not None or "asked for by the power button" in text:
                    bad.append(f"{name}: the power button switched off, although its setting is {value}")
                if value == 2:      # Ask: nobody can be asked there. The press is noted and nothing else
                    lines(vm, r"Power: .*button watched: 1", r"without a desktop there is no question: nothing done", bad=bad, what=name + ": ")
                    continue
                found = re.search(r"Power: .*button watched: \d", text)
                if found:
                    bad.append(f"{name}: the log says: " + found.group(0))
        finally:
            vm.done()
    return bad


ACPI = r"""
U8 ac_out[512];
U0 AcOne(U8 *name,U8 *body,I64 n,I64 pad)
{//A table that holds only this, and pad empty bytes after it
  U8 *d=CAlloc(36+n+pad+64);
  U32 *len=d+4;
  I64 a=acpi.slp_a,b=acpi.slp_b;
  Bool r;
  MemCpy(d,"DSDT",4);
  *len=36+n+pad;
  MemCpy(d+36,body,n);
  acpi.slp_a=acpi.slp_b=-1;
  r=PwS5(d);
  CatPrint(ac_out,"%s=%d,%d,%d ",name,r,acpi.slp_a,acpi.slp_b);
  acpi.slp_a=a;
  acpi.slp_b=b;
  Free(d);
}
U8 ac_short[11]={0x08,'_','S','5','_',0x12,0x05,0x02,0x01,0x0A,0x05};
U8 ac_words[16]={0x08,'_','S','5','_',0x12,0x0A,0x02,0x0B,0x05,0x00,0x0C,0x07,0x00,0x00,0x00};
U8 ac_root[12]={0x08,0x5C,'_','S','5','_',0x12,0x05,0x02,0x01,0x0A,0x05};
U8 ac_cut[12]={0x08,'_','S','5','_',0x12,0x03,0x02,0x0A,0x05,0x0A,0x05};
U8 ac_one[10]={0x08,'_','S','5','_',0x12,0x04,0x01,0x0A,0x05};
U8 ac_text[13]={0x08,'_','S','5','_',0x12,0x07,0x02,0x0D,0x41,0x00,0x0A,0x05};
U8 ac_loose[11]={0x00,'_','S','5','_',0x12,0x05,0x02,0x01,0x0A,0x05};
U8 ac_big[11]={0x08,'_','S','5','_',0x12,0x05,0x02,0x0A,0x09,0x01};
*ac_out=0;
AcOne("short",ac_short,11,0);
AcOne("words",ac_words,16,16);
AcOne("root",ac_root,12,16);
AcOne("cut",ac_cut,12,16);
AcOne("one",ac_one,10,16);
AcOne("text",ac_text,13,16);
AcOne("loose",ac_loose,11,16);
AcOne("big",ac_big,11,16);
CatPrint(ac_out,"far=%d",PwMapped(0x7FFFFFFFFFFFF000,0x2000));
FileWrite("::/Home/ACPI.TXT",ac_out,StrLen(ac_out));
"""


def acpi(image):
    """The two numbers for "off" are read from tables made for the test: three that are right, also one that
    ends with the table, and five that must be refused. Nothing is written to a power register."""
    vm, bad = VM(image, "acpi", UP + ACPI), []
    want = "short=1,1,5 words=1,5,7 root=1,1,5 cut=0,-1,-1 one=0,-1,-1 text=0,-1,-1 loose=0,-1,-1 big=0,-1,-1 far=0"
    vm.start()
    try:
        if not vm.up():
            return ["the desktop didn't come"]
        vm.wait(3)
        said = vm.text("Home/ACPI.TXT").strip()
        print("    found (name=understood,first,second):", said or "nothing")
        if said != want:
            bad.append("expected: " + want)
    finally:
        vm.done()
    return bad


PARTS = {"off": off, "restart": restart, "cancel": cancel, "write": write, "editor": editor, "ring3": ring3, "ssh": ssh,
         "program": program, "updater": updater, "keys": keys,
         "child": child, "background": background, "kill": kill, "held": held, "tabs": tabs, "slowtabs": slowtabs, "hold": hold, "both": both, "acpi": acpi,
         "stuck": stuck, "keep": keep, "must": must, "enter": enter, "gate": gate, "lost": lost,
         "textonly": textonly, "holder": holder, "second": second, "late": late, "turn": turn, "wake": wake, "heldonly": heldonly, "rests": rests, "bootfail": bootfail, "finish": finish, "refuses": refuses, "button": button, "button_uefi": button_uefi, "settings": settings, "blank": blank, "control": control}


def main():
    image = Path(sys.argv[1]).resolve()
    names = sys.argv[2:] or [n for n in PARTS if n != "control"]
    failed = 0
    for name in names:
        print(f"{name}:", flush=True)
        t = time.time()
        bad = PARTS[name](image)
        for line in bad:
            print("  FAIL", line, flush=True)
        print(f"  {'FAILED' if bad else 'passed'} in {time.time()-t:.0f} s", flush=True)
        failed += bool(bad)
    print(f"{failed} of {len(names)} parts failed" if failed else f"all {len(names)} parts passed")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
